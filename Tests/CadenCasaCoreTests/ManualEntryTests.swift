import XCTest
@testable import CadenCasaCore

final class ManualEntryTests: XCTestCase {
    func testLengthParser() {
        XCTAssertEqual(LengthParser.feet(from: "42.5"), 42.5)
        // "inf" and "nan" are numbers to Swift, not lengths
        for word in ["inf", "infinity", "nan", "inf'", "inf\"", "1e400"] { XCTAssertNil(LengthParser.feet(from: word), word) }
        XCTAssertEqual(LengthParser.feet(from: "42'6\""), 42.5)
        XCTAssertEqual(LengthParser.feet(from: "42' 6\""), 42.5)
        XCTAssertEqual(LengthParser.feet(from: "42'6"), 42.5)
        XCTAssertEqual(LengthParser.feet(from: "42'"), 42)
        XCTAssertEqual(LengthParser.feet(from: "6\""), 0.5)
        XCTAssertEqual(LengthParser.feet(from: "12\u{2019}3\u{201D}"), 12.25)   // iOS smart quotes
        XCTAssertNil(LengthParser.feet(from: "12'13\""))
        XCTAssertNil(LengthParser.feet(from: "abc"))
        XCTAssertNil(LengthParser.feet(from: "-4"))
    }

    func testLengthFormat() {
        XCTAssertEqual(LengthParser.format(42.5), "42.5'")
        XCTAssertEqual(LengthParser.format(42.5, style: .feetInches), "42'6\"")
        XCTAssertEqual(LengthParser.format(11.999, style: .feetInches), "12'0\"")
    }

    func testRectangleWalkCloses() throws {
        let walk = try PerimeterWalk.parse("R 40\nU 30\nL 40\nD 30").get()
        XCTAssertTrue(walk.closure().isClosed)
        XCTAssertEqual(walk.closure().message, "Closes.")
        let poly = try XCTUnwrap(walk.polygon())
        XCTAssertEqual(poly.count, 4)
        XCTAssertEqual(poly.area, 1200, accuracy: 1e-9)
    }

    func testCompactAndCommaSeparatedEntry() throws {
        let walk = try PerimeterWalk.parse("R40, U18, L10, U12, L30, D30").get()
        XCTAssertEqual(try XCTUnwrap(walk.polygon()).area, 1080, accuracy: 1e-9)
    }

    func testFeetInchesEntry() throws {
        let walk = try PerimeterWalk.parse("R 20'6\"\nU 10'\nL 20'6\"\nD 10'").get()
        XCTAssertEqual(try XCTUnwrap(walk.polygon()).area, 205, accuracy: 1e-9)
    }

    func testCompassLettersAndComments() throws {
        let walk = try PerimeterWalk.parse("E 10 # front\nN 10\nW 10\n\nS 10").get()
        XCTAssertEqual(walk.sides.count, 4)
        XCTAssertTrue(walk.closure().isClosed)
    }

    func testDiagonalByRiseAndRun() throws {
        // Bay: R 10, then a 45° side up-right, etc. U 3 R 4 is a 5 ft side.
        let walk = try PerimeterWalk.parse("U 3 R 4").get()
        XCTAssertEqual(walk.sides[0].length, 5, accuracy: 1e-9)
        XCTAssertEqual(walk.end, Point2D(4, 3))
    }

    func testAngledSide() throws {
        let walk = try PerimeterWalk.parse("A 90 10").get()
        XCTAssertEqual(walk.end.x, 0, accuracy: 1e-9)
        XCTAssertEqual(walk.end.y, 10, accuracy: 1e-9)
    }

    func testAngledShapeArea() throws {
        // Right triangle 30 × 40 with a 50 ft hypotenuse entered as rise/run.
        let walk3 = try PerimeterWalk.parse("R 40\nU 30\nD 30 L 40").get()
        XCTAssertEqual(try XCTUnwrap(walk3.polygon()).area, 600, accuracy: 1e-9)
    }

    func testClosureErrorReported() throws {
        let walk = try PerimeterWalk.parse("R 40\nU 30\nL 38.5\nD 30").get()
        let check = walk.closure()
        XCTAssertFalse(check.isClosed)
        XCTAssertEqual(check.distance, 1.5, accuracy: 1e-9)
        XCTAssertEqual(check.message, "Doesn't close: off by 1.50'. Needs L 1.50 to close.")
        XCTAssertNil(walk.polygon())
        // Auto-close adds the missing L 1.5 back along the bottom: 38.5 × 30.
        let closed = try XCTUnwrap(walk.polygon(autoClose: true))
        XCTAssertEqual(closed.area, 1155, accuracy: 1e-9)
    }

    func testSmallClosureErrorWithinTolerance() throws {
        let walk = try PerimeterWalk.parse("R 40\nU 30\nL 39.95\nD 30").get()
        XCTAssertTrue(walk.closure().isClosed)
    }

    func testParseErrorsNameTheLine() {
        guard case let .failure(err) = PerimeterWalk.parse("R 40\nQ 30") else { return XCTFail() }
        XCTAssertEqual(err.lineNumber, 2)
        guard case .failure = PerimeterWalk.parse("R forty") else { return XCTFail() }
        guard case .failure = PerimeterWalk.parse("R 3 L 4") else { return XCTFail() }   // same axis twice
        guard case .failure = PerimeterWalk.parse("A 45") else { return XCTFail() }
    }

    func testQuickRectangle() {
        XCTAssertEqual(QuickShapes.rectangle(width: 24.5, depth: 22).area, 539, accuracy: 1e-9)
    }

    func testQuickLShapeEveryCorner() {
        for corner in QuickShapes.Corner.allCases {
            let l = QuickShapes.lShape(width: 40, depth: 30, notchWidth: 10, notchDepth: 12, notchAt: corner)!
            XCTAssertEqual(l.area, 1080, accuracy: 1e-9, "\(corner)")
            XCTAssertTrue(l.isCounterClockwise, "\(corner)")
            XCTAssertTrue(l.isSimple, "\(corner)")
        }
        XCTAssertNil(QuickShapes.lShape(width: 40, depth: 30, notchWidth: 40, notchDepth: 12))
    }

    func testBumpOutAddsArea() throws {
        let base = QuickShapes.rectangle(width: 40, depth: 30)
        // Front (bottom) wall, 10 ft in, 12 wide, 4 deep: +48.
        let bumped = try XCTUnwrap(QuickShapes.addBumpOut(to: base, edgeIndex: 0, offset: 10, width: 12, depth: 4))
        XCTAssertEqual(bumped.area, 1248, accuracy: 1e-9)
        XCTAssertEqual(bumped.count, 8)
        XCTAssertEqual(bumped.boundingBox.min.y, -4, accuracy: 1e-9)
        // Recess on the right wall: −48.
        let recessed = try XCTUnwrap(QuickShapes.addBumpOut(to: base, edgeIndex: 1, offset: 5, width: 12, depth: -4))
        XCTAssertEqual(recessed.area, 1152, accuracy: 1e-9)
        // Flush with a corner still works.
        let flush = try XCTUnwrap(QuickShapes.addBumpOut(to: base, edgeIndex: 0, offset: 0, width: 10, depth: 5))
        XCTAssertEqual(flush.area, 1250, accuracy: 1e-9)
        XCTAssertNil(QuickShapes.addBumpOut(to: base, edgeIndex: 0, offset: 35, width: 10, depth: 4))   // doesn't fit
    }
}

final class WalkFromPolygonTests: XCTestCase {
    func testRoundTrip() throws {
        let l = QuickShapes.lShape(width: 40, depth: 30, notchWidth: 10.5, notchDepth: 12)!
        let walk = PerimeterWalk(polygon: l)
        XCTAssertEqual(walk.lines, ["R 40", "U 18", "L 10.5", "U 12", "L 29.5", "D 30"])
        let reparsed = try PerimeterWalk.parse(walk.lines.joined(separator: "\n"), start: walk.start).get()
        XCTAssertEqual(try XCTUnwrap(reparsed.polygon()).area, l.area, accuracy: 1e-9)
    }

    func testAngledSidesUseRiseAndRun() {
        let t = Polygon2D([Point2D(0, 0), Point2D(40, 0), Point2D(40, 30)])
        XCTAssertEqual(PerimeterWalk(polygon: t).lines, ["R 40", "U 30", "D 30 L 40"])
    }
}
