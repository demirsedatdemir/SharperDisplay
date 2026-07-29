import XCTest
@testable import SharperDisplay

final class BrightnessMathTests: XCTestCase {
    func testStepUpMovesOneSixteenth() {
        XCTAssertEqual(BrightnessMath.stepped(0.5, direction: 1), 0.5 + 1.0 / 16.0, accuracy: 0.0001)
    }

    func testStepDownSnapsToGrid() {
        let result = BrightnessMath.stepped(0.53, direction: -1)
        XCTAssertEqual(result, 0.5, accuracy: 0.0001)
    }

    func testNeverGoesBelowMinimum() {
        var level = 0.2
        for _ in 0..<10 {
            level = BrightnessMath.stepped(level, direction: -1)
        }
        XCTAssertEqual(level, BrightnessMath.minimum, accuracy: 0.0001)
    }

    func testNeverExceedsMaximum() {
        var level = 0.9
        for _ in 0..<10 {
            level = BrightnessMath.stepped(level, direction: 1)
        }
        XCTAssertEqual(level, 1.0, accuracy: 0.0001)
    }

    func testPercentageRounds() {
        XCTAssertEqual(BrightnessMath.percentage(0.9375), 94)
    }
}

final class CursorRoutingTests: XCTestCase {
    private let external: CGRect = .init(x: 0, y: 0, width: 2560, height: 1440)
    private let builtin: CGRect = .init(x: 651, y: 1440, width: 1710, height: 1112)

    func testPointInsideExternalPicksExternal() {
        let frames: [CGDirectDisplayID: CGRect] = [2: external, 1: builtin]
        XCTAssertEqual(CursorRouting.display(at: CGPoint(x: 100, y: 100), in: frames), 2)
    }

    func testPointInsideBuiltinPicksBuiltin() {
        let frames: [CGDirectDisplayID: CGRect] = [2: external, 1: builtin]
        XCTAssertEqual(CursorRouting.display(at: CGPoint(x: 700, y: 1500), in: frames), 1)
    }

    func testPointOutsideAllFallsBackToNearest() {
        let frames: [CGDirectDisplayID: CGRect] = [2: external, 1: builtin]
        XCTAssertEqual(CursorRouting.display(at: CGPoint(x: 5000, y: 5000), in: frames), 1)
    }

    func testEmptyFramesReturnsNil() {
        XCTAssertNil(CursorRouting.display(at: .zero, in: [:]))
    }

    func testCursorOnExternalConvertsToExternal() {
        let frames: [CGDirectDisplayID: CGRect] = [2: external, 1: builtin]
        let converted = CursorRouting.cgPoint(fromCocoa: CGPoint(x: 100, y: 100), mainDisplayHeight: external.height)
        XCTAssertEqual(CursorRouting.display(at: converted, in: frames), 2)
    }

    func testCursorOnBuiltinBelowMainConvertsToBuiltin() {
        let frames: [CGDirectDisplayID: CGRect] = [2: external, 1: builtin]
        let converted = CursorRouting.cgPoint(fromCocoa: CGPoint(x: 700, y: -500), mainDisplayHeight: external.height)
        XCTAssertEqual(CursorRouting.display(at: converted, in: frames), 1)
    }
}
