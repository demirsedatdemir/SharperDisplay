import CoreGraphics
@testable import DisplaySedo

final class FakeDisplayService: DisplayServicing {
    var displays: [DisplayInfo] = []
    var modesByDisplay: [CGDirectDisplayID: [ModeInfo]] = [:]
    var currentByDisplay: [CGDirectDisplayID: ModeInfo] = [:]
    var setModeError: Error?
    var failModes: [ModeInfo] = []
    private(set) var setModes: [(mode: ModeInfo, display: CGDirectDisplayID)] = []

    func activeDisplays() -> [DisplayInfo] { displays }

    func modes(for displayID: CGDirectDisplayID) -> [ModeInfo] { modesByDisplay[displayID] ?? [] }

    func currentMode(for displayID: CGDirectDisplayID) -> ModeInfo? { currentByDisplay[displayID] }

    func setMode(_ mode: ModeInfo, on displayID: CGDirectDisplayID) throws {
        if let setModeError { throw setModeError }
        if failModes.contains(mode) { throw DisplayServiceError.modeUnavailable }
        setModes.append((mode, displayID))
        currentByDisplay[displayID] = mode
    }

    var origins: [CGDirectDisplayID: CGPoint] = [:]
    private(set) var setOriginsCalls: [[CGDirectDisplayID: CGPoint]] = []

    func displayOrigins() -> [CGDirectDisplayID: CGPoint] { origins }

    func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws {
        setOriginsCalls.append(origins)
    }
}

final class FakeVirtualDisplayService: VirtualDisplayServicing {
    var isAvailable = true
    var nextDisplayID: CGDirectDisplayID = 900
    var mirrorError: Error?
    var unmirrorError: Error?
    private(set) var calls: [String] = []

    func createDisplay(name: String, pointSizes: [HiDPIOption], refreshRate: Double) throws -> CGDirectDisplayID {
        calls.append("create(\(pointSizes.count))")
        return nextDisplayID
    }

    var onMirror: (() -> Void)?

    func mirror(physical: CGDirectDisplayID, onto virtualID: CGDirectDisplayID) throws {
        if let mirrorError { throw mirrorError }
        calls.append("mirror(\(physical)->\(virtualID))")
        onMirror?()
    }

    func unmirror(physical: CGDirectDisplayID) throws {
        if let unmirrorError { throw unmirrorError }
        calls.append("unmirror(\(physical))")
    }

    func destroyDisplay(_ id: CGDirectDisplayID) {
        calls.append("destroy(\(id))")
    }
}
