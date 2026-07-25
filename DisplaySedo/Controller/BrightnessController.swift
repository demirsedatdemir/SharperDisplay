import AppKit
import Combine
import CoreGraphics
import os

@MainActor
final class BrightnessController: ObservableObject {
    private static let log = Logger(subsystem: "com.sedo.DisplaySedo", category: "brightness")

    @Published private(set) var levels: [String: Double] = [:]
    @Published private(set) var keysEnabled = false
    @Published private(set) var keyTakeoverEnabled = true

    private var displays: [DisplayInfo] = []
    private let displayService: DisplayServicing
    private let brightnessService: BrightnessServicing
    private let systemBrightness: SystemBrightnessControlling
    private let keyRemap: KeyRemapping
    private let osd: OSDPresenting
    private let store: PreferenceStore
    private let cursorDisplayResolver: (() -> CGDirectDisplayID?)?
    private var keyMonitor: MediaKeyMonitor?
    private var keyRetryTask: Task<Void, Never>?
    private var screenObserver: NSObjectProtocol?
    private var terminationObserver: NSObjectProtocol?

    init(
        displayService: DisplayServicing,
        brightnessService: BrightnessServicing,
        systemBrightness: SystemBrightnessControlling,
        keyRemap: KeyRemapping,
        osd: OSDPresenting,
        store: PreferenceStore,
        cursorDisplayResolver: (() -> CGDirectDisplayID?)? = nil
    ) {
        self.displayService = displayService
        self.brightnessService = brightnessService
        self.systemBrightness = systemBrightness
        self.keyRemap = keyRemap
        self.osd = osd
        self.store = store
        self.cursorDisplayResolver = cursorDisplayResolver
    }

    func level(for display: DisplayInfo) -> Double {
        levels[display.uuid] ?? store.brightness(for: display.uuid) ?? BrightnessMath.maximum
    }

    func backend(for display: DisplayInfo) -> BrightnessBackend {
        brightnessService.backend(for: display.id)
    }

    func setLevel(_ level: Double, for display: DisplayInfo) {
        let clamped = BrightnessMath.clamp(level)
        levels[display.uuid] = clamped
        store.setBrightness(clamped, for: display.uuid)
        brightnessService.setLevel(clamped, on: display.id)
    }

    func step(_ direction: Int, for display: DisplayInfo) {
        setLevel(BrightnessMath.stepped(level(for: display), direction: direction), for: display)
    }

    func start() {
        refreshDisplays()
        keyTakeoverEnabled = store.keyTakeoverEnabled
        startKeyCapture()
        applyKeyTakeover()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDisplays()
            }
        }
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.resetAll()
                self?.keyRemap.remove()
            }
        }
    }

    func setKeyTakeover(_ enabled: Bool) {
        keyTakeoverEnabled = enabled
        store.keyTakeoverEnabled = enabled
        applyKeyTakeover()
    }

    private func applyKeyTakeover() {
        if keyTakeoverEnabled, keysEnabled {
            keyRemap.install()
        } else {
            keyRemap.remove()
        }
    }

    func refreshDisplays() {
        displays = displayService.activeDisplays().filter { !$0.isVirtual }
        for display in displays {
            guard let stored = store.brightness(for: display.uuid) else { continue }
            levels[display.uuid] = stored
        }
        reapply()
    }

    func reapply() {
        for display in displays {
            let level = level(for: display)
            guard level < BrightnessMath.maximum else { continue }
            brightnessService.setLevel(level, on: display.id)
        }
    }

    func resetAll() {
        for display in displays {
            brightnessService.reset(display.id)
        }
    }

    private func startKeyCapture() {
        let monitor = MediaKeyMonitor { [weak self] key in
            self?.handle(key) ?? false
        }
        keyMonitor = monitor
        if !monitor.isTrusted {
            monitor.requestPermission()
        }
        keysEnabled = monitor.start()
        scheduleKeyRetryIfNeeded()
    }

    func retryKeyCapture() {
        guard !keysEnabled else { return }
        guard let monitor = keyMonitor else {
            startKeyCapture()
            return
        }
        if !monitor.isTrusted {
            monitor.requestPermission()
        }
        keysEnabled = monitor.start()
        scheduleKeyRetryIfNeeded()
    }

    private func scheduleKeyRetryIfNeeded() {
        guard !keysEnabled, keyRetryTask == nil else { return }
        keyRetryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard let self, let monitor = self.keyMonitor else { return }
                guard monitor.isTrusted else { continue }
                if monitor.start() {
                    self.keysEnabled = true
                    self.keyRetryTask = nil
                    self.applyKeyTakeover()
                    return
                }
            }
        }
    }

    func handle(_ key: MediaKey) -> Bool {
        guard let display = displayUnderCursor() else {
            Self.log.notice("no display resolved under cursor")
            return false
        }
        let direction = key == .brightnessUp ? 1 : -1
        if display.isBuiltin {
            return stepSystemBrightness(direction, on: display)
        }
        step(direction, for: display)
        let level = level(for: display)
        osd.showBrightness(level, displayName: display.name, on: display.id)
        Self.log.notice("adjusted \(display.name, privacy: .public) to \(BrightnessMath.percentage(level))%")
        return true
    }

    private func stepSystemBrightness(_ direction: Int, on display: DisplayInfo) -> Bool {
        guard systemBrightness.canControl(display.id), let current = systemBrightness.level(of: display.id) else {
            Self.log.notice("system brightness unavailable for builtin, passing key through")
            return false
        }
        let target = min(max(current + Double(direction) * BrightnessMath.step, 0), 1)
        guard systemBrightness.setLevel(target, on: display.id) else { return false }
        osd.showBrightness(target, displayName: display.name, on: display.id)
        Self.log.notice("adjusted builtin to \(Int((target * 100).rounded()))%")
        return true
    }

    private func displayUnderCursor() -> DisplayInfo? {
        if let cursorDisplayResolver {
            return cursorDisplayResolver().flatMap { resolve(displayID: $0) }
        }
        let cursor = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(cursor, $0.frame, false) }),
           let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
           let match = resolve(displayID: number) {
            return match
        }
        let frames = displayService.displayFrames()
        let mainHeight = frames[CGMainDisplayID()]?.height ?? 0
        let converted = CursorRouting.cgPoint(fromCocoa: cursor, mainDisplayHeight: mainHeight)
        guard let id = CursorRouting.display(at: converted, in: frames) else { return nil }
        return resolve(displayID: id)
    }

    private func resolve(displayID: CGDirectDisplayID) -> DisplayInfo? {
        if let direct = displays.first(where: { $0.id == displayID }) {
            return direct
        }
        let master = CGDisplayMirrorsDisplay(displayID)
        guard master != kCGNullDirectDisplay else { return nil }
        return displays.first { $0.id == master }
    }
}
