import AppKit
import Combine
import CoreGraphics

@MainActor
final class HiDPIController: ObservableObject {
    private enum ActiveState {
        case systemMode(original: ModeInfo?)
        case virtualMirror(virtualID: CGDirectDisplayID)
    }

    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var activeOptions: [String: HiDPIOption] = [:]
    @Published var lastError: String?

    private var activeStates: [String: ActiveState] = [:]
    private var screenObserver: NSObjectProtocol?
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

    func apply(_ option: HiDPIOption, to display: DisplayInfo) {
        revert(display)
        do {
            if let mode = ModeSelection.bestMode(pointWidth: option.pointWidth, pointHeight: option.pointHeight, in: displayService.modes(for: display.id)) {
                let original = originalMode(before: mode, on: display)
                try displayService.setMode(mode, on: display.id)
                activeStates[display.uuid] = .systemMode(original: original)
                var preference = DisplayPreference(method: .systemMode, pointWidth: option.pointWidth, pointHeight: option.pointHeight)
                preference.original = original.map {
                    DisplayPreference.OriginalMode(pointWidth: $0.pointWidth, pointHeight: $0.pointHeight, pixelWidth: $0.pixelWidth, pixelHeight: $0.pixelHeight, refreshRate: $0.refreshRate)
                }
                store.set(preference, for: display.uuid)
            } else {
                let virtualID = try virtualService.createDisplay(name: display.name, pointWidth: option.pointWidth, pointHeight: option.pointHeight, refreshRate: 60)
                do {
                    try virtualService.mirror(physical: display.id, onto: virtualID)
                } catch {
                    virtualService.destroyDisplay(virtualID)
                    throw error
                }
                activeStates[display.uuid] = .virtualMirror(virtualID: virtualID)
                store.set(DisplayPreference(method: .virtualMirror, pointWidth: option.pointWidth, pointHeight: option.pointHeight), for: display.uuid)
            }
            activeOptions[display.uuid] = option
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func revert(_ display: DisplayInfo) {
        guard let state = activeStates[display.uuid] else { return }
        do {
            switch state {
            case .systemMode(let original):
                if let original {
                    try displayService.setMode(original, on: display.id)
                }
            case .virtualMirror(let virtualID):
                defer { virtualService.destroyDisplay(virtualID) }
                try virtualService.unmirror(physical: display.id)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        activeStates[display.uuid] = nil
        activeOptions[display.uuid] = nil
        store.set(nil, for: display.uuid)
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
    }

    func handleDisplaysChanged() {
        let online = Set(displayService.activeDisplays().map(\.uuid))
        for (uuid, state) in activeStates where !online.contains(uuid) {
            if case .virtualMirror(let virtualID) = state {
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

    private func originalMode(before target: ModeInfo, on display: DisplayInfo) -> ModeInfo? {
        guard let current = displayService.currentMode(for: display.id) else { return nil }
        guard current == target else { return current }
        guard let stored = store.preference(for: display.uuid)?.original else { return nil }
        let candidate = ModeInfo(pointWidth: stored.pointWidth, pointHeight: stored.pointHeight, pixelWidth: stored.pixelWidth, pixelHeight: stored.pixelHeight, refreshRate: stored.refreshRate, cgMode: nil)
        return displayService.modes(for: display.id).first { $0 == candidate }
    }
}
