import XCTest
@testable import SharperDisplay

final class VirtualDisplayServiceTests: XCTestCase {
    func testPrivateClassesAreAvailable() {
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplay"))
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplayDescriptor"))
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplaySettings"))
        XCTAssertNotNil(NSClassFromString("CGVirtualDisplayMode"))
        XCTAssertTrue(VirtualDisplayService().isAvailable)
    }
}
