import XCTest
@testable import SharperDisplay

final class FakeSystemBrightness: SystemBrightnessControlling {
    var controllable: Set<CGDirectDisplayID> = []
    var levels: [CGDirectDisplayID: Double] = [:]
    private(set) var setCalls: [(level: Double, display: CGDirectDisplayID)] = []

    func canControl(_ displayID: CGDirectDisplayID) -> Bool { controllable.contains(displayID) }

    func level(of displayID: CGDirectDisplayID) -> Double? { levels[displayID] }

    @discardableResult
    func setLevel(_ level: Double, on displayID: CGDirectDisplayID) -> Bool {
        setCalls.append((level, displayID))
        levels[displayID] = level
        return true
    }
}

final class FakeKeyRemap: KeyRemapping {
    private(set) var installs = 0
    private(set) var removals = 0

    @discardableResult
    func install() -> Bool { installs += 1; return true }

    @discardableResult
    func remove() -> Bool { removals += 1; return true }
}

@MainActor
final class FakeOSD: OSDPresenting {
    private(set) var shown: [(level: Double, name: String, display: CGDirectDisplayID)] = []

    func showBrightness(_ level: Double, displayName: String, on displayID: CGDirectDisplayID) {
        shown.append((level, displayName, displayID))
    }
}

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
    private var systemBrightness: FakeSystemBrightness!
    private var keyRemap: FakeKeyRemap!
    private var osd: FakeOSD!
    private var store: PreferenceStore!
    private var controller: BrightnessController!
    private var cursorDisplay: CGDirectDisplayID? = 2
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
        systemBrightness = FakeSystemBrightness()
        keyRemap = FakeKeyRemap()
        osd = FakeOSD()
        cursorDisplay = 2
        controller = BrightnessController(
            displayService: displayService,
            brightnessService: brightnessService,
            systemBrightness: systemBrightness,
            keyRemap: keyRemap,
            osd: osd,
            store: store,
            cursorDisplayResolver: { [weak self] in self?.cursorDisplay }
        )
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

    func testBuiltinKeyUsesSystemBrightness() {
        systemBrightness.controllable = [1]
        systemBrightness.levels[1] = 0.5
        cursorDisplay = 1
        XCTAssertTrue(controller.handle(.brightnessDown))
        XCTAssertEqual(systemBrightness.setCalls.last?.display, 1)
        XCTAssertEqual(systemBrightness.setCalls.last?.level ?? 0, 0.5 - 1.0 / 16.0, accuracy: 0.0001)
    }

    func testBuiltinKeyPassesThroughWhenSystemCannotControl() {
        cursorDisplay = 1
        XCTAssertFalse(controller.handle(.brightnessUp))
        XCTAssertTrue(systemBrightness.setCalls.isEmpty)
    }

    func testExternalKeyAdjustsOurBrightness() {
        cursorDisplay = 2
        controller.setLevel(1.0, for: external)
        XCTAssertTrue(controller.handle(.brightnessDown))
        XCTAssertEqual(controller.level(for: external), 1.0 - 1.0 / 16.0, accuracy: 0.0001)
        XCTAssertTrue(systemBrightness.setCalls.isEmpty)
    }

    func testMirroredVirtualDisplayResolvesToPhysical() {
        cursorDisplay = 999
        XCTAssertFalse(controller.handle(.brightnessUp))
    }

    func testExternalKeyShowsOSDOnThatDisplay() {
        cursorDisplay = 2
        controller.setLevel(1.0, for: external)
        _ = controller.handle(.brightnessDown)
        XCTAssertEqual(osd.shown.last?.display, 2)
        XCTAssertEqual(osd.shown.last?.name, "LEN")
        XCTAssertEqual(osd.shown.last?.level ?? 0, 1.0 - 1.0 / 16.0, accuracy: 0.0001)
    }

    func testBuiltinKeyShowsOSDOnBuiltin() {
        cursorDisplay = 1
        systemBrightness.controllable = [1]
        systemBrightness.levels[1] = 0.5
        _ = controller.handle(.brightnessUp)
        XCTAssertEqual(osd.shown.last?.display, 1)
        XCTAssertEqual(osd.shown.last?.level ?? 0, 0.5 + 1.0 / 16.0, accuracy: 0.0001)
    }

    func testNoOSDWhenKeyPassesThrough() {
        cursorDisplay = 1
        _ = controller.handle(.brightnessUp)
        XCTAssertTrue(osd.shown.isEmpty)
    }

    func testDisablingTakeoverRemovesRemap() {
        controller.setKeyTakeover(false)
        XCTAssertEqual(keyRemap.removals, 1)
        XCTAssertFalse(store.keyTakeoverEnabled)
    }

    func testBackendReflectsService() {
        brightnessService.backendByDisplay[2] = .hardware
        XCTAssertEqual(controller.backend(for: external), .hardware)
        XCTAssertEqual(controller.backend(for: builtin), .software)
    }
}
