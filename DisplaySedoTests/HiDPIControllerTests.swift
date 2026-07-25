import XCTest
@testable import DisplaySedo

@MainActor
final class HiDPIControllerTests: XCTestCase {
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
        let defaults = UserDefaults(suiteName: "HiDPIControllerTests")!
        defaults.removePersistentDomain(forName: "HiDPIControllerTests")
        store = PreferenceStore(defaults: defaults)
        displayService.displays = [panel]
        controller = HiDPIController(displayService: displayService, virtualService: virtualService, store: store)
    }

    private var systemHiDPIMode: ModeInfo {
        ModeInfo(pointWidth: 1920, pointHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 60, cgMode: nil)
    }

    func testApplyPrefersSystemHiDPIMode() {
        displayService.modesByDisplay[1] = [systemHiDPIMode]
        controller.apply(option, to: panel)
        XCTAssertEqual(displayService.setModes.count, 1)
        XCTAssertTrue(virtualService.calls.isEmpty)
        XCTAssertEqual(controller.activeOptions["uuid-1"], option)
        XCTAssertEqual(store.preference(for: "uuid-1")?.method, .systemMode)
    }

    private var unlocked1080: ModeInfo {
        ModeInfo(pointWidth: 1920, pointHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 75, cgMode: nil)
    }

    func testApplyFallsBackToVirtualMirror() {
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        controller.apply(option, to: panel)
        XCTAssertEqual(virtualService.calls, ["create(5)", "mirror(1->900)"])
        XCTAssertEqual(store.preference(for: "uuid-1")?.method, .virtualMirror)
    }

    func testApplyReportsErrorWhenUnlockYieldsNoMatchingMode() {
        controller.apply(option, to: panel)
        XCTAssertEqual(virtualService.calls, ["create(5)", "mirror(1->900)"])
        XCTAssertNotNil(controller.lastError)
        XCTAssertNil(controller.activeOptions["uuid-1"])
    }

    func testMirrorFailureDestroysCreatedDisplayAndReportsError() {
        virtualService.mirrorError = VirtualDisplayError.mirrorFailed
        controller.apply(option, to: panel)
        XCTAssertEqual(virtualService.calls, ["create(5)", "destroy(900)"])
        XCTAssertNotNil(controller.lastError)
        XCTAssertNil(controller.activeOptions["uuid-1"])
        XCTAssertNil(store.preference(for: "uuid-1"))
    }

    func testEngageAppliesTargetModeAfterUnlock() {
        let unlocked = ModeInfo(pointWidth: 1920, pointHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 75, cgMode: nil)
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [unlocked] }
        controller.apply(option, to: panel)
        XCTAssertEqual(virtualService.calls, ["create(5)", "mirror(1->900)"])
        XCTAssertEqual(displayService.setModes.last?.mode, unlocked)
        XCTAssertEqual(store.preference(for: "uuid-1")?.method, .virtualMirror)
    }

    func testResolutionSwitchWhileEngagedKeepsMirror() {
        let unlocked1080 = ModeInfo(pointWidth: 1920, pointHeight: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRate: 75, cgMode: nil)
        let unlocked900 = ModeInfo(pointWidth: 1600, pointHeight: 900, pixelWidth: 3200, pixelHeight: 1800, refreshRate: 75, cgMode: nil)
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [unlocked1080, unlocked900] }
        controller.apply(option, to: panel)
        let callsAfterEngage = virtualService.calls
        controller.apply(HiDPIOption(pointWidth: 1600, pointHeight: 900), to: panel)
        XCTAssertEqual(virtualService.calls, callsAfterEngage)
        XCTAssertEqual(displayService.setModes.last?.mode, unlocked900)
        XCTAssertEqual(store.preference(for: "uuid-1")?.method, .virtualMirror)
        XCTAssertEqual(controller.activeOptions["uuid-1"], HiDPIOption(pointWidth: 1600, pointHeight: 900))
    }

    func testEngageRestoresOriginsWithVirtualAtPhysicalPosition() {
        displayService.origins = [1: .zero, 7: CGPoint(x: 651, y: 1440)]
        controller.apply(option, to: panel)
        XCTAssertEqual(displayService.setOriginsCalls.first, [900: .zero, 7: CGPoint(x: 651, y: 1440)])
    }

    func testTerminationRestoresCapturedOrigins() {
        displayService.origins = [1: .zero, 7: CGPoint(x: 651, y: 1440)]
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        controller.refresh()
        controller.apply(option, to: panel)
        controller.handleTermination()
        XCTAssertEqual(displayService.setOriginsCalls.last, [1: .zero, 7: CGPoint(x: 651, y: 1440)])
    }

    func testToggleOnOffOnReusesMirrorWithoutRebuild() {
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        displayService.currentByDisplay[1] = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 75, cgMode: nil)
        controller.apply(option, to: panel)
        let callsAfterEngage = virtualService.calls
        controller.revert(panel)
        controller.apply(option, to: panel)
        XCTAssertEqual(virtualService.calls, callsAfterEngage)
        XCTAssertEqual(displayService.setModes.last?.mode, unlocked1080)
        XCTAssertEqual(controller.activeOptions["uuid-1"], option)
    }

    func testRevertSystemModeRestoresOriginalMode() {
        let original = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60, cgMode: nil)
        displayService.currentByDisplay[1] = original
        displayService.modesByDisplay[1] = [systemHiDPIMode]
        controller.apply(option, to: panel)
        controller.revert(panel)
        XCTAssertEqual(displayService.setModes.last?.mode, original)
        XCTAssertNil(controller.activeOptions["uuid-1"])
        XCTAssertNil(store.preference(for: "uuid-1"))
    }

    func testRevertKeepsMirrorAlive() {
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        controller.apply(option, to: panel)
        let callsAfterEngage = virtualService.calls
        controller.revert(panel)
        XCTAssertEqual(virtualService.calls, callsAfterEngage)
        XCTAssertNil(store.preference(for: "uuid-1"))
        XCTAssertNil(controller.activeOptions["uuid-1"])
    }

    func testOptionsMergeSystemModesAndCandidates() {
        displayService.modesByDisplay[1] = [systemHiDPIMode]
        let options = controller.options(for: panel)
        XCTAssertEqual(options.filter { $0 == option }.count, 1)
        XCTAssertTrue(options.contains(HiDPIOption(pointWidth: 2560, pointHeight: 1440)))
        XCTAssertEqual(options.map(\.pointWidth), options.map(\.pointWidth).sorted(by: >))
    }

    func testRevertVirtualMirrorRestoresOriginalMode() {
        let hidpiCurrent = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 5120, pixelHeight: 2880, refreshRate: 75, cgMode: nil)
        displayService.modesByDisplay[1] = [hidpiCurrent]
        displayService.currentByDisplay[1] = hidpiCurrent
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [hidpiCurrent, self.unlocked1080] }
        controller.apply(option, to: panel)
        controller.revert(panel)
        XCTAssertEqual(displayService.setModes.last?.mode, hidpiCurrent)
    }

    func testVirtualMirrorStoresOriginalInPreference() {
        let hidpiCurrent = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 5120, pixelHeight: 2880, refreshRate: 75, cgMode: nil)
        displayService.modesByDisplay[1] = [hidpiCurrent]
        displayService.currentByDisplay[1] = hidpiCurrent
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [hidpiCurrent, self.unlocked1080] }
        controller.apply(option, to: panel)
        XCTAssertEqual(store.preference(for: "uuid-1")?.original?.pixelWidth, 5120)
    }

    func testRevertFallsBackToNativeScanoutWhenOriginalGone() {
        let hidpiCurrent = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 5120, pixelHeight: 2880, refreshRate: 75, cgMode: nil)
        let native75 = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 75, cgMode: nil)
        displayService.modesByDisplay[1] = [hidpiCurrent, native75]
        displayService.currentByDisplay[1] = hidpiCurrent
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [native75, self.unlocked1080] }
        controller.apply(option, to: panel)
        displayService.failModes = [hidpiCurrent]
        controller.revert(panel)
        XCTAssertEqual(displayService.setModes.last?.mode, native75)
        XCTAssertNil(controller.lastError)
    }

    func testTerminationCleanupRestoresDisplayAndKeepsPreference() {
        let hidpiCurrent = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 5120, pixelHeight: 2880, refreshRate: 75, cgMode: nil)
        displayService.modesByDisplay[1] = [hidpiCurrent]
        displayService.currentByDisplay[1] = hidpiCurrent
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [hidpiCurrent, self.unlocked1080] }
        controller.refresh()
        controller.apply(option, to: panel)
        controller.handleTermination()
        XCTAssertEqual(Array(virtualService.calls.suffix(2)), ["unmirror(1)", "destroy(900)"])
        XCTAssertNotNil(store.preference(for: "uuid-1"))
        XCTAssertNil(controller.activeOptions["uuid-1"])
    }

    func testCurrentPointSizeReflectsCurrentMode() {
        displayService.currentByDisplay[1] = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 5120, pixelHeight: 2880, refreshRate: 75, cgMode: nil)
        XCTAssertEqual(controller.currentPointSize(for: panel), HiDPIOption(pointWidth: 2560, pointHeight: 1440))
    }

    func testRefreshExcludesVirtualDisplays() {
        let virtualInfo = DisplayInfo(id: 900, uuid: "uuid-v", name: "Sanal", pixelWidth: 3840, pixelHeight: 2160, isVirtual: true)
        displayService.displays = [panel, virtualInfo]
        controller.refresh()
        XCTAssertEqual(controller.displays, [panel])
    }

    func testTerminationStillDestroysWhenUnmirrorFails() {
        virtualService.onMirror = { self.displayService.modesByDisplay[1] = [self.unlocked1080] }
        controller.refresh()
        controller.apply(option, to: panel)
        virtualService.unmirrorError = VirtualDisplayError.mirrorFailed
        controller.handleTermination()
        XCTAssertEqual(virtualService.calls.last, "destroy(900)")
        XCTAssertNil(controller.activeOptions["uuid-1"])
    }

    func testReapplyAtTargetPreservesStoredOriginalForRevert() {
        let original = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60, cgMode: nil)
        displayService.modesByDisplay[1] = [systemHiDPIMode, original]
        displayService.currentByDisplay[1] = systemHiDPIMode
        var preference = DisplayPreference(method: .systemMode, pointWidth: 1920, pointHeight: 1080)
        preference.original = DisplayPreference.OriginalMode(pointWidth: 2560, pointHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60)
        store.set(preference, for: "uuid-1")
        controller.apply(option, to: panel)
        controller.revert(panel)
        XCTAssertEqual(displayService.setModes.last?.mode, original)
    }

    func testApplyStoresOriginalModeInPreference() {
        let original = ModeInfo(pointWidth: 2560, pointHeight: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRate: 60, cgMode: nil)
        displayService.currentByDisplay[1] = original
        displayService.modesByDisplay[1] = [systemHiDPIMode]
        controller.apply(option, to: panel)
        XCTAssertEqual(store.preference(for: "uuid-1")?.original?.pointWidth, 2560)
    }
}
