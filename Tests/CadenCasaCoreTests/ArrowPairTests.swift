import CadenCasaCore
import XCTest

final class ArrowPairTests: XCTestCase {
    func testOneArrowWaitsForItsMoment() {
        var p = ArrowPair()
        XCTAssertNil(p.press(90))
        XCTAssertEqual(p.release(), 90)
        XCTAssertNil(p.release())
    }

    func testTwoTogetherMakeTheOneBetween() {
        // right 0, up 90, left 180, down 270
        for (a, b, slant) in [(0.0, 90.0, 45.0), (90, 180, 135), (180, 270, 225), (270, 0, 315)] {
            for (first, second) in [(a, b), (b, a)] {
                var p = ArrowPair()
                XCTAssertNil(p.press(first))
                XCTAssertEqual(p.press(second), slant)
                XCTAssertNil(p.waiting)
            }
        }
    }

    func testOppositeAndEqualArrowsStayApart() {
        var p = ArrowPair()
        XCTAssertNil(p.press(0))
        XCTAssertEqual(p.press(180), 0)
        XCTAssertEqual(p.press(180), 180)
        XCTAssertEqual(p.release(), 180)
    }
}
