import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch

/// Square feet that could be wrong without anybody noticing. Every number was worked out by hand.
final class AreaTruthTests: XCTestCase {
    private func house(_ p: [[Double]], id: Int = 1, _ name: String = "First Floor") -> SketchArea {
        SketchArea(id: id, layer: "L1", points: SketchDoc.points(p), scope: .above, finish: .finished, level: 1, name: name)
    }
    private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [[Double]] { [[x, y], [x + w, y], [x + w, y + h], [x, y + h]] }

    // MARK: Outlines that lie over themselves

    /// 20 × 20 and 15 × 15 that only meet at a corner, drawn in one go: 400 + 225 = 625, but walked the other way the second
    /// one counts against the first (400 − 225 = 175). It can't be trusted, so it is said.
    func testAnOutlineThatMeetsItselfAtACornerIsPointedOut() {
        let r = SketchReport(SketchDoc(areas: [house([[0, 0], [20, 0], [20, 20], [20, 35], [35, 35], [35, 20], [20, 20], [0, 20]])]))
        XCTAssertEqual(r.warnings.map(\.title), ["First Floor crosses over itself"])
    }

    /// 30 right, 20 up, 20 left, 10 down, 20 right, 20 up, 30 left, 30 down: 1,100 inside a 30 × 30 square (900).
    func testAnOutlineThatRunsOverItselfIsPointedOut() {
        let r = SketchReport(SketchDoc(areas: [house([[0, 0], [30, 0], [30, 20], [10, 20], [10, 10], [30, 10], [30, 30], [0, 30]])]))
        XCTAssertEqual(r.warnings.map(\.title), ["First Floor crosses over itself"])
    }

    func testOrdinaryOutlinesAreNotPointedOut() {
        // an L, a U, and an L with a slanted wall
        for p in [[[0, 0], [40, 0], [40, 20], [20, 20], [20, 35], [0, 35]], [[0, 0], [40, 0], [40, 30], [30, 30], [30, 10], [10, 10], [10, 30], [0, 30]],
                  [[0, 0], [40, 0], [40, 20], [30, 30], [20, 30], [20, 35], [0, 35]]] as [[[Double]]] {
            XCTAssertEqual(SketchReport(SketchDoc(areas: [house(p)])).warnings, [])
        }
    }

    // MARK: Halves

    /// 20.1 × 25 = 502.5, which is 503, wherever on the sheet it was drawn.
    func testExactHalvesRoundUp() {
        for (x, y) in [(0.0, 0.0), (12.3, 7.1), (0.7, 33.3), (-8.1, 4.9)] {
            XCTAssertEqual(ANSIRules.roundSquareFeet(SketchReport(SketchDoc(areas: [house(box(x, y, 20.1, 25))])).gla), 503, "\(x), \(y)")
        }
    }

    /// Two walls typed as 12.25 read the same: 12.3'.
    func testTheSameLengthReadsTheSameEverywhere() {
        for start in [0.0, 7.8, 12.25, 20.05, 33.35, 101.15] {
            XCTAssertEqual(SketchFormat.length((start + 12.25) - start), "12.3'", "\(start)")
            XCTAssertEqual(ANSIRules.roundDimension((start + 12.25) - start), 12.3, "\(start)")
        }
    }

    /// 40.5 × 30.5 = 1,235.25: 1,235.3 in the calculation as well as behind it.
    func testTheCalculationSaysTheSameAsItsRow() {
        for (w, h, says) in [(40.5, 30.5, "1,235.3"), (20.5, 10.5, "215.3"), (33.5, 12.5, "418.8")] {
            let a = house(box(0, 0, w, h))
            XCTAssertEqual(SketchFormat.area(a.size), says)
            XCTAssertEqual(AreaCalculator.calculation(for: Polygon2D(a.points.map { Point2D($0.x, $0.y) })), [String(format: "%.1f × %.1f = ", w, h) + says])
        }
    }

    // MARK: Areas over each other

    /// A patio drawn exactly over the house takes all of its floor: GLA 0. That is never meant.
    func testAnAreaWithNothingLeftIsPointedOut() {
        let patio = SketchArea(id: 2, layer: "L1", points: SketchDoc.points(box(0, 0, 40, 25)), scope: .porch, kind: "Patio", name: "Patio")
        let r = SketchReport(SketchDoc(areas: [house(box(0, 0, 40, 25)), patio]))
        near(r.gla, 0)
        XCTAssertEqual(r.warnings.map(\.title), ["Nothing is left of First Floor"])
        XCTAssertEqual(r.warnings.first?.detail, "Other areas lie over all of its 1,000.0 sq ft, so it counts for nothing. Check the walls.")
    }

    /// A 60 × 40 house with a 40 × 20 garage 0.049 ft (half an inch) off its wall: 2,400 − 800 = 1,600.
    func testAGarageAlmostAgainstTheWallTakesOnlyItsOwnFloor() {
        var d = SketchDoc(areas: [house(box(0, 0, 60, 40))])
        let garage = SketchDoc.points(box(0.049, 0.049, 40, 20))
        d.carve(1, garage)
        d.areas.append(SketchArea(id: 2, layer: "L1", points: garage, scope: .garage, kind: "Garage", name: "Garage"))
        near(SketchReport(d).gla, 1600)
        // right against it, the house gives the corner up for good
        var e = SketchDoc(areas: [house(box(0, 0, 60, 40))])
        e.carve(1, SketchDoc.points(box(0, 0, 40, 20)))
        near(e.areas[0].size, 1600)
        XCTAssertEqual(e.areas[0].points.count, 6)
    }
}
