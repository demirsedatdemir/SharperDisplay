import XCTest
@testable import SharperDisplay

final class ModeSelectionTests: XCTestCase {
    private func mode(_ pw: Int, _ ph: Int, px: Int, py: Int, hz: Double = 60) -> ModeInfo {
        ModeInfo(pointWidth: pw, pointHeight: ph, pixelWidth: px, pixelHeight: py, refreshRate: hz, cgMode: nil)
    }

    func testHiDPIModesFiltersScaledModesOnly() {
        let lowRes = mode(1920, 1080, px: 1920, py: 1080)
        let hiDPI = mode(1920, 1080, px: 3840, py: 2160)
        XCTAssertEqual(ModeSelection.hiDPIModes(in: [lowRes, hiDPI]), [hiDPI])
    }

    func testBestModePicksMatchingSizeWithHighestRefreshRate() {
        let m60 = mode(1920, 1080, px: 3840, py: 2160, hz: 60)
        let m120 = mode(1920, 1080, px: 3840, py: 2160, hz: 120)
        let other = mode(2560, 1440, px: 5120, py: 2880, hz: 120)
        XCTAssertEqual(ModeSelection.bestMode(pointWidth: 1920, pointHeight: 1080, in: [m60, m120, other]), m120)
    }

    func testBestModeReturnsNilWhenNoHiDPIMatch() {
        let lowRes = mode(1920, 1080, px: 1920, py: 1080)
        XCTAssertNil(ModeSelection.bestMode(pointWidth: 1920, pointHeight: 1080, in: [lowRes]))
    }

    func testNativePanelSizeIgnoresHiDPIBackingModes() {
        let hidpi = mode(2560, 1440, px: 5120, py: 2880, hz: 75)
        let native = mode(2560, 1440, px: 2560, py: 1440, hz: 75)
        let smaller = mode(1920, 1080, px: 1920, py: 1080)
        let size = ModeSelection.nativePanelSize(in: [hidpi, native, smaller])
        XCTAssertEqual(size?.width, 2560)
        XCTAssertEqual(size?.height, 1440)
    }

    func testNativePanelSizeFallsBackToAllModesWhenOnlyHiDPIExists() {
        let hidpi = mode(1280, 800, px: 2560, py: 1600)
        let size = ModeSelection.nativePanelSize(in: [hidpi])
        XCTAssertEqual(size?.width, 2560)
    }

    func testNativeScanoutModePicksHighestRefreshAtPanelSize() {
        let native75 = mode(2560, 1440, px: 2560, py: 1440, hz: 75)
        let native60 = mode(2560, 1440, px: 2560, py: 1440, hz: 60)
        let hidpi = mode(2560, 1440, px: 5120, py: 2880, hz: 75)
        XCTAssertEqual(ModeSelection.nativeScanoutMode(in: [native60, hidpi, native75]), native75)
    }
}
