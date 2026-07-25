import AppKit
import Combine
import CoreGraphics

@MainActor
final class HiDPIController: ObservableObject {
    private enum ActiveState {
        case systemMode(original: ModeInfo?)
        case virtualMirror(virtualID: CGDirectDisplayID, original: ModeInfo?, origins: [CGDirectDisplayID: CGPoint])

        var original: ModeInfo? {
            switch self {
            case .systemMode(let original): original
            case .virtualMirror(_, let original, _): original
            }
        }
    }

    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var activeOptions: [String: HiDPIOption] = [:]
    @Published var lastError: String?

    private var activeStates: [String: ActiveState] = [:]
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
        do {
            let existing = activeStates[display.uuid]
            let original = existing?.original ?? resolvedOriginal(on: display)
            if let mode = ModeSelection.bestMode(pointWidth: option.pointWidth, pointHeight: option.pointHeight, in: displayService.modes(for: display.id)) {
                try displayService.setMode(mode, on: display.id)
                switch existing {
                case .virtualMirror(let virtualID, _, let origins):
                    activeStates[display.uuid] = .virtualMirror(virtualID: virtualID, original: original, origins: origins)
                    store.set(preference(for: option, method: .virtualMirror, original: original), for: display.uuid)
                default:
                    activeStates[display.uuid] = .systemMode(original: original)
                    store.set(preference(for: option, method: .systemMode, original: original), for: display.uuid)
                }
            } else {
                if let existing {
                    teardown(existing, on: display)
                    activeStates[display.uuid] = nil
                }
                try engage(option, on: display, original: original)
            }
            activeOptions[display.uuid] = option
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func engage(_ option: HiDPIOption, on display: DisplayInfo, original: ModeInfo?) throws {
        let origins = displayService.displayOrigins()
        let ladder = options(for: display)
        let virtualID = try virtualService.createDisplay(name: display.name, pointSizes: ladder, refreshRate: 60)
        do {
            try virtualService.mirror(physical: display.id, onto: virtualID)
        } catch {
            virtualService.destroyDisplay(virtualID)
            throw error
        }
        var desired = origins
        desired.removeValue(forKey: display.id)
        desired[virtualID] = origins[display.id] ?? .zero
        try? displayService.setOrigins(desired)
        if let mode = ModeSelection.bestMode(pointWidth: option.pointWidth, pointHeight: option.pointHeight, in: displayService.modes(for: display.id)) {
            try? displayService.setMode(mode, on: display.id)
        }
        activeStates[display.uuid] = .virtualMirror(virtualID: virtualID, original: original, origins: origins)
        store.set(preference(for: option, method: .virtualMirror, original: original), for: display.uuid)
    }

    func revert(_ display: DisplayInfo) {
        guard let state = activeStates[display.uuid] else { return }
        teardown(state, on: display)
        activeStates[display.uuid] = nil
        activeOptions[display.uuid] = nil
        store.set(nil, for: display.uuid)
    }

    func handleTermination() {
        for (uuid, state) in activeStates {
            guard let display = displays.first(where: { $0.uuid == uuid }) else { continue }
            teardown(state, on: display)
        }
        activeStates = [:]
        activeOptions = [:]
    }

    private func teardown(_ state: ActiveState, on display: DisplayInfo) {
        do {
            switch state {
            case .systemMode(let original):
                try restoreMode(original, on: display)
            case .virtualMirror(let virtualID, let original, let origins):
                defer { virtualService.destroyDisplay(virtualID) }
                try virtualService.unmirror(physical: display.id)
                try restoreMode(original, on: display)
                try? displayService.setOrigins(origins)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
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

    func start() {
        refresh()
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
        for (uuid, state) in activeStates where !online.contains(uuid) {
            if case .virtualMirror(let virtualID, _, _) = state {
                virtualService.destroyDisplay(virtualID)
            }
            activeStates[uuid] = nil
            activeOptions[uuid] = nil
        }
        refresh()
        reapplySavedPreferences()
    }

    private func reapplySavedPreferences() {
        for display in displays where activeStates[display.uuid] == nil {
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

    private func preference(for option: HiDPIOption, method: DisplayPreference.Method, original: ModeInfo?) -> DisplayPreference {
        var preference = DisplayPreference(method: method, pointWidth: option.pointWidth, pointHeight: option.pointHeight)
        preference.original = original.map {
            DisplayPreference.OriginalMode(pointWidth: $0.pointWidth, pointHeight: $0.pointHeight, pixelWidth: $0.pixelWidth, pixelHeight: $0.pixelHeight, refreshRate: $0.refreshRate)
        }
        return preference
    }
}
