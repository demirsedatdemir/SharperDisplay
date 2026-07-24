import XCTest
@testable import DisplaySedo

final class VirtualDisplayServiceTests: XCTestCase {
    func testPrivateClassesAreAvailable() {
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplay"))
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplayDescriptor"))
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplaySettings"))
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplayMode"))
        XCTAssertTrue(VirtualDisplayService().isAvailable)
    }
}
