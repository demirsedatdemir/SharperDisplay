import AppKit
import Combine
import CoreGraphics

@MainActor
final class HiDPIController: ObservableObject {
    private struct MirrorSession {
        let virtualID: CGDirectDisplayID
        let origins: [CGDirectDisplayID: CGPoint]
    }

    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var activeOptions: [String: HiDPIOption] = [:]
    @Published private(set) var preparing: Set<String> = []
    @Published var lastError: String?

    var attachAttemptLimit = 90
    var attachRetryNanoseconds: UInt64 = 2_000_000_000

    private var mirrorSessions: [String: MirrorSession] = [:]
    private var originals: [String: ModeInfo] = [:]
    private var pendingOptions: [String: HiDPIOption] = [:]
    private var prepareTasks: [String: Task<Void, Never>] = [:]
    private var screenObserver: NSObjectProtocol?
    private var terminationObserver: NSObjectProtocol?
    private let displayService: DisplayServicing
    private let virtualService: VirtualDisplayServicing
    private let store: PreferenceStore

    init(displayService: DisplayServicing, virtualService: VirtualDisplayServicing, store: PreferenceStore) {
        self.displayService = displayService
        self.virtualService = virtualService
        self.store = store
    }

    func refresh() {
        displays = displayService.activeDisplays().filter { !$0.isVirtual }
    }

    func options(for display: DisplayInfo) -> [HiDPIOption] {
        let system = ModeSelection.hiDPIModes(in: displayService.modes(for: display.id))
            .map { HiDPIOption(pointWidth: $0.pointWidth, pointHeight: $0.pointHeight) }
        let candidates = ModeSelection.candidateResolutions(panelWidth: display.pixelWidth, panelHeight: display.pixelHeight)
        var seen = Set<String>()
        return (system + candidates)
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.pointWidth > $1.pointWidth }
    }

    func currentPointSize(for display: DisplayInfo) -> HiDPIOption? {
        displayService.currentMode(for: display.id).map {
            HiDPIOption(pointWidth: $0.pointWidth, pointHeight: $0.pointHeight)
        }
    }

    func apply(_ option: HiDPIOption, to display: DisplayInfo) {
        if originals[display.uuid] == nil, let original = resolvedOriginal(on: display) {
            originals[display.uuid] = original
        }
        if let mode = ModeSelection.bestMode(pointWidth: option.pointWidth, pointHeight: option.pointHeight, in: displayService.modes(for: display.id)) {
            do {
                try displayService.setMode(mode, on: display.id)
                activeOptions[display.uuid] = option
                let method: DisplayPreference.Method = mirrorSessions[display.uuid] != nil ? .virtualMirror : .systemMode
                store.set(preference(for: option, method: method, original: originals[display.uuid]), for: display.uuid)
                lastError = nil
            } catch {
                lastError = error.localizedDescription
            }
            return
        }
        if mirrorSessions[display.uuid] != nil {
            lastError = DisplayServiceError.modeUnavailable.localizedDescription
            return
        }
        pendingOptions[display.uuid] = option
        startPreparing(display)
    }

    func revert(_ display: DisplayInfo) {
        pendingOptions[display.uuid] = nil
        do {
            try restoreMode(originals[display.uuid], on: display)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        activeOptions[display.uuid] = nil
        store.set(nil, for: display.uuid)
    }

    func start() {
        refresh()
        for display in displays where !display.isBuiltin {
            startPreparing(display)
        }
        reapplySavedPreferences()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleDisplaysChanged()
            }
        }
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleTermination()
            }
        }
    }

    func handleDisplaysChanged() {
        let online = Set(displayService.activeDisplays().map(\.uuid))
        for (uuid, session) in mirrorSessions where !online.contains(uuid) {
            virtualService.destroyDisplay(session.virtualID)
            mirrorSessions[uuid] = nil
            activeOptions[uuid] = nil
            originals[uuid] = nil
            pendingOptions[uuid] = nil
        }
        for (uuid, task) in prepareTasks where !online.contains(uuid) {
            task.cancel()
        }
        refresh()
        for display in displays where !display.isBuiltin && mirrorSessions[display.uuid] == nil {
            startPreparing(display)
        }
        reapplySavedPreferences()
    }

    func handleTermination() {
        for task in prepareTasks.values {
            task.cancel()
        }
        for display in displays {
            let uuid = display.uuid
            guard mirrorSessions[uuid] != nil || activeOptions[uuid] != nil else { continue }
            dismantleMirror(on: display)
        }
        for session in mirrorSessions.values {
            virtualService.destroyDisplay(session.virtualID)
        }
        mirrorSessions = [:]
        activeOptions = [:]
        originals = [:]
        pendingOptions = [:]
    }

    func awaitPreparation(for uuid: String) async {
        await prepareTasks[uuid]?.value
    }

    private func startPreparing(_ display: DisplayInfo) {
        guard mirrorSessions[display.uuid] == nil, prepareTasks[display.uuid] == nil else { return }
        preparing.insert(display.uuid)
        prepareTasks[display.uuid] = Task { [weak self] in
            await self?.prepareMirror(on: display)
        }
    }

    private func prepareMirror(on display: DisplayInfo) async {
        defer {
            prepareTasks[display.uuid] = nil
            preparing.remove(display.uuid)
        }
        let origins = displayService.displayOrigins()
        let ladder = options(for: display)
        guard let virtualID = try? virtualService.createDisplay(name: display.name, pointSizes: ladder, refreshRate: 60) else {
            lastError = VirtualDisplayError.creationFailed.localizedDescription
            pendingOptions[display.uuid] = nil
            return
        }
        var attached = false
        for attempt in 0..<attachAttemptLimit {
            if Task.isCancelled {
                virtualService.destroyDisplay(virtualID)
                return
            }
            if attempt > 0 {
                try? await Task.sleep(nanoseconds: attachRetryNanoseconds)
            }
            if virtualService.attachOnce(virtualID: virtualID, to: display.id) {
                attached = true
                break
            }
        }
        guard attached else {
            virtualService.destroyDisplay(virtualID)
            lastError = VirtualDisplayError.mirrorFailed.localizedDescription
            pendingOptions[display.uuid] = nil
            return
        }
        try? displayService.setOrigins(origins)
        mirrorSessions[display.uuid] = MirrorSession(virtualID: virtualID, origins: origins)
        if let pending = pendingOptions.removeValue(forKey: display.uuid) {
            apply(pending, to: display)
        }
    }

    private func dismantleMirror(on display: DisplayInfo) {
        if let session = mirrorSessions[display.uuid] {
            virtualService.destroyDisplay(session.virtualID)
            try? restoreMode(originals[display.uuid], on: display)
            try? displayService.setOrigins(session.origins)
            mirrorSessions[display.uuid] = nil
        } else {
            try? restoreMode(originals[display.uuid], on: display)
        }
        activeOptions[display.uuid] = nil
        originals[display.uuid] = nil
    }

    private func reapplySavedPreferences() {
        for display in displays where activeOptions[display.uuid] == nil && pendingOptions[display.uuid] == nil {
            guard let preference = store.preference(for: display.uuid) else { continue }
            apply(HiDPIOption(pointWidth: preference.pointWidth, pointHeight: preference.pointHeight), to: display)
        }
    }

    private func resolvedOriginal(on display: DisplayInfo) -> ModeInfo? {
        if let stored = store.preference(for: display.uuid)?.original {
            let candidate = ModeInfo(pointWidth: stored.pointWidth, pointHeight: stored.pointHeight, pixelWidth: stored.pixelWidth, pixelHeight: stored.pixelHeight, refreshRate: stored.refreshRate, cgMode: nil)
            if let match = displayService.modes(for: display.id).first(where: { $0 == candidate }) {
                return match
            }
        }
        return displayService.currentMode(for: display.id)
    }

    private func restoreMode(_ original: ModeInfo?, on display: DisplayInfo) throws {
        guard let original else { return }
        if (try? displayService.setMode(original, on: display.id)) != nil { return }
        let live = displayService.modes(for: display.id)
        if let match = live.first(where: { $0 == original }), (try? displayService.setMode(match, on: display.id)) != nil {
            return
        }
        if let native = ModeSelection.nativeScanoutMode(in: live) {
            try displayService.setMode(native, on: display.id)
            return
        }
        throw DisplayServiceError.modeUnavailable
    }

    private func preference(for option: HiDPIOption, method: DisplayPreference.Method, original: ModeInfo?) -> DisplayPreference {
        var preference = DisplayPreference(method: method, pointWidth: option.pointWidth, pointHeight: option.pointHeight)
        preference.original = original.map {
            DisplayPreference.OriginalMode(pointWidth: $0.pointWidth, pointHeight: $0.pointHeight, pixelWidth: $0.pixelWidth, pixelHeight: $0.pixelHeight, refreshRate: $0.refreshRate)
        }
        return preference
    }
}
