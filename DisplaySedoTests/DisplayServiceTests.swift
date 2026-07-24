import AppKit
import XCTest
@testable import DisplaySedo

final class DisplayServiceTests: XCTestCase {
    func testActiveDisplaysMatchesAttachedScreens() {
        let service = DisplayService()
        XCTAssertEqual(service.activeDisplays().isEmpty, NSScreen.screens.isEmpty)
    }

    func testMainDisplayHasCurrentModeAndModeList() {
        let service = DisplayService()
        guard let main = service.activeDisplays().first else { return }
        XCTAssertNotNil(service.currentMode(for: main.id))
        XCTAssertFalse(service.modes(for: main.id).isEmpty)
        XCTAssertGreaterThan(main.pixelWidth, 0)
    }
}
