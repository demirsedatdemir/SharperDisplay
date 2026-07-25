import XCTest
@testable import DisplaySedo

final class FakeBrightnessService: BrightnessServicing {
    var backendByDisplay: [CGDirectDisplayID: BrightnessBackend] = [:]
    var applied: [(level: Double, display: CGDirectDisplayID)] = []
    private(set) var resets: [CGDirectDisplayID] = []

    func backend(for displayID: CGDirectDisplayID) -> BrightnessBackend {
        backendByDisplay[displayID] ?? .software
    }

    func setLevel(_ level: Double, on displayID: CGDirectDisplayID) {
        applied.append((level, displayID))
    }

    func reset(_ displayID: CGDirectDisplayID) {
        resets.append(displayID)
    }
}

@MainActor
final class BrightnessControllerTests: XCTestCase {
    private var displayService: FakeDisplayService!
    private var brightnessService: FakeBrightnessService!
    private var store: PreferenceStore!
    private var controller: BrightnessController!
    private let external = DisplayInfo(id: 2, uuid: "uuid-ext", name: "LEN", pixelWidth: 2560, pixelHeight: 1440, isVirtual: false, isBuiltin: false)
    private let builtin = DisplayInfo(id: 1, uuid: "uuid-int", name: "Built-in", pixelWidth: 3420, pixelHeight: 2224, isVirtual: false, isBuiltin: true)

    override func setUp() {
        super.setUp()
        displayService = FakeDisplayService()
        brightnessService = FakeBrightnessService()
        let defaults = UserDefaults(suiteName: "BrightnessControllerTests")!
        defaults.removePersistentDomain(forName: "BrightnessControllerTests")
        store = PreferenceStore(defaults: defaults)
        displayService.displays = [external, builtin]
        displayService.frames = [
            2: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            1: CGRect(x: 651, y: 1440, width: 1710, height: 1112),
        ]
        controller = BrightnessController(displayService: displayService, brightnessService: brightnessService, store: store)
        controller.refreshDisplays()
    }

    func testDefaultLevelIsFull() {
        XCTAssertEqual(controller.level(for: external), 1.0, accuracy: 0.0001)
    }

    func testSetLevelAppliesAndPersists() {
        controller.setLevel(0.5, for: external)
        XCTAssertEqual(brightnessService.applied.last?.level, 0.5)
        XCTAssertEqual(brightnessService.applied.last?.display, 2)
        XCTAssertEqual(store.brightness(for: "uuid-ext"), 0.5)
    }

    func testStepDownReducesByOneStep() {
        controller.setLevel(1.0, for: external)
        controller.step(-1, for: external)
        XCTAssertEqual(controller.level(for: external), 1.0 - 1.0 / 16.0, accuracy: 0.0001)
    }

    func testLevelClampsAtMinimum() {
        controller.setLevel(0.0, for: external)
        XCTAssertEqual(controller.level(for: external), BrightnessMath.minimum, accuracy: 0.0001)
    }

    func testRefreshRestoresStoredLevels() {
        store.setBrightness(0.4, for: "uuid-ext")
        controller.refreshDisplays()
        XCTAssertEqual(controller.level(for: external), 0.4, accuracy: 0.0001)
        XCTAssertTrue(brightnessService.applied.contains { $0.display == 2 && $0.level == 0.4 })
    }

    func testReapplySkipsFullBrightness() {
        brightnessService.applied.removeAll()
        controller.reapply()
        XCTAssertTrue(brightnessService.applied.isEmpty)
    }

    func testResetAllResetsEveryDisplay() {
        controller.resetAll()
        XCTAssertEqual(Set(brightnessService.resets), [1, 2])
    }

    func testBackendReflectsService() {
        brightnessService.backendByDisplay[2] = .hardware
        XCTAssertEqual(controller.backend(for: external), .hardware)
        XCTAssertEqual(controller.backend(for: builtin), .software)
    }
}
