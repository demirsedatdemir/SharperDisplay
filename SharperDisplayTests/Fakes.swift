import CoreGraphics
@testable import SharperDisplay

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
    var frames: [CGDirectDisplayID: CGRect] = [:]
    private(set) var setOriginsCalls: [[CGDirectDisplayID: CGPoint]] = []

    func displayOrigins() -> [CGDirectDisplayID: CGPoint] { origins }

    func displayFrames() -> [CGDirectDisplayID: CGRect] { frames }

    func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws {
        setOriginsCalls.append(origins)
    }
}

final class FakeVirtualDisplayService: VirtualDisplayServicing {
    var isAvailable = true
    var nextDisplayID: CGDirectDisplayID = 900
    var mirrorError: Error?
    private(set) var calls: [String] = []

    func createDisplay(name: String, pointSizes: [HiDPIOption], refreshRate: Double) throws -> CGDirectDisplayID {
        calls.append("create(\(pointSizes.count))")
        return nextDisplayID
    }

    var onMirror: (() -> Void)?
    var attachSucceeds = true

    func attachOnce(virtualID: CGDirectDisplayID, to physical: CGDirectDisplayID) -> Bool {
        guard attachSucceeds else {
            calls.append("attachFail(\(virtualID)->\(physical))")
            return false
        }
        calls.append("attach(\(virtualID)->\(physical))")
        onMirror?()
        return true
    }

    func destroyDisplay(_ id: CGDirectDisplayID) {
        calls.append("destroy(\(id))")
    }
}
