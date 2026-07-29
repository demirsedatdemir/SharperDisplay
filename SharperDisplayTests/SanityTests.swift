import XCTest
@testable import SharperDisplay

final class SanityTests: XCTestCase {
    func testTestsRunHostedInAppBundle() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.sedo.SharperDisplay")
    }
}
