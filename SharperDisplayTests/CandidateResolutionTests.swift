import XCTest
@testable import SharperDisplay

final class CandidateResolutionTests: XCTestCase {
    func testSixteenNinePanelGetsStandardSteps() {
        let result = ModeSelection.candidateResolutions(panelWidth: 2560, panelHeight: 1440)
        XCTAssertEqual(result, [
            HiDPIOption(pointWidth: 2560, pointHeight: 1440),
            HiDPIOption(pointWidth: 2048, pointHeight: 1152),
            HiDPIOption(pointWidth: 1920, pointHeight: 1080),
            HiDPIOption(pointWidth: 1600, pointHeight: 900),
            HiDPIOption(pointWidth: 1280, pointHeight: 720),
        ])
    }

    func testStepsAbovePanelSizeAreExcluded() {
        let result = ModeSelection.candidateResolutions(panelWidth: 1920, panelHeight: 1080)
        XCTAssertFalse(result.contains(HiDPIOption(pointWidth: 2560, pointHeight: 1440)))
        XCTAssertEqual(result.first, HiDPIOption(pointWidth: 1920, pointHeight: 1080))
    }

    func testSixteenTenPanelGetsSixteenTenSteps() {
        let result = ModeSelection.candidateResolutions(panelWidth: 1920, panelHeight: 1200)
        XCTAssertTrue(result.contains(HiDPIOption(pointWidth: 1440, pointHeight: 900)))
        XCTAssertFalse(result.contains(HiDPIOption(pointWidth: 1920, pointHeight: 1080)))
    }

    func testUnknownAspectFallsBackToFractions() {
        let result = ModeSelection.candidateResolutions(panelWidth: 3440, panelHeight: 1440)
        XCTAssertEqual(result.first, HiDPIOption(pointWidth: 3440, pointHeight: 1440))
        XCTAssertTrue(result.contains(HiDPIOption(pointWidth: 1720, pointHeight: 720)))
    }
}
