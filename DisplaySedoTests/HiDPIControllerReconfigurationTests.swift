import XCTest
@testable import DisplaySedo

@MainActor
final class HiDPIControllerReconfigurationTests: XCTestCase {
    private var displayService: FakeDisplayService!
    private var virtualService: FakeVirtualDisplayService!
    private var store: PreferenceStore!
    private var controller: HiDPIController!
    private let panel = DisplayInfo(id: 1, uuid: "uuid-1", name: "LG", pixelWidth: 2560, pixelHeight: 1440, isVirtual: false)
    private let option = HiDPIOption(pointWidth: 1920, pointHeight: 1080)

    override func setUp() {
        super.setUp()
        displayService = FakeDisplayService()
        virtualService = FakeVirtualDisplayService()
        let defaults = UserDefaults(suiteName: "HiDPIControllerReconfigurationTests")!
        defaults.removePersistentDomain(forName: "HiDPIControllerReconfigurationTests")
        store = PreferenceStore(defaults: defaults)
        displayService.displays = [panel]
        controller = HiDPIController(displayService: displayService, virtualService: virtualService, store: store)
    }

    private var unlocked1080: ModeInfo {
        ModeInfo(pointWidth: 1920, pointHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 75, cgMode: nil)
    }

    func testDisconnectCleansUpVirtualDisplayAndKeepsPreference() {
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        controller.apply(option, to: panel)
        displayService.displays = []
        controller.handleDisplaysChanged()
        XCTAssertEqual(virtualService.calls.last, "destroy(900)")
        XCTAssertNil(controller.activeOptions["uuid-1"])
        XCTAssertNotNil(store.preference(for: "uuid-1"))
    }

    func testReconnectReappliesSavedPreference() {
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        store.set(DisplayPreference(method: .virtualMirror, pointWidth: 1920, pointHeight: 1080), for: "uuid-1")
        controller.handleDisplaysChanged()
        XCTAssertEqual(virtualService.calls, ["create(5)", "mirror(1->900)"])
        XCTAssertEqual(controller.activeOptions["uuid-1"], option)
    }

    func testStartAppliesSavedPreferences() {
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        store.set(DisplayPreference(method: .virtualMirror, pointWidth: 1920, pointHeight: 1080), for: "uuid-1")
        controller.start()
        XCTAssertEqual(virtualService.calls, ["create(5)", "mirror(1->900)"])
    }
}
