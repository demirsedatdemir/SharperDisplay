import XCTest
@testable import DisplaySedo

final class SanityTests: XCTestCase {
    func testTestsRunHostedInAppBundle() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.sedo.DisplaySedo")
    }
}
