import XCTest
@testable import DisplaySedo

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
}
