import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch

/// Drawing, the angle page, the dots, the cursor and closing. Answers worked out by hand (docs/SKETCH-DESIGN.md).
final class SketchDrawingTests: XCTestCase {
    func testTwoTapedLegsMakeOneWall() {
        let b = SketchBench()
        b.wall(20, right); b.leg(10, down); b.leg(9, left)
        XCTAssertEqual(b.waiting, "13.5'") // √(10² + 9²)
        XCTAssertEqual(Array(b.tags.filter { $0.contains("'") }.prefix(2)), ["10'", "9'"])
        XCTAssertEqual(b.chain.count, 2, "nothing is drawn before enter")
        b.s.enter()
        XCTAssertEqual(b.chain[2], SketchPoint(11, -10))
        b.leg(3, right); b.leg(4, right)
        XCTAssertEqual(b.waiting, "7'", "the same way adds")
        b.leg(2, left)
        XCTAssertEqual(b.waiting, "5'", "the other way takes off")
        b.s.press(.delete)
        XCTAssertEqual(b.waiting, "7'", "del takes back one leg")
        b.s.undo()
        XCTAssertNil(b.waiting)
        XCTAssertEqual(b.chain.count, 3, "undo drops the waiting wall only")
    }

    func testBendOntoACorner() {
        let b = SketchBench()
        b.wall(10, right); b.wall(10, down); b.wall(9, left); b.s.arrow(up)
        XCTAssertEqual(b.waiting, "10'")
        b.s.arrow(left)
        XCTAssertEqual(b.waiting, "10'")
        XCTAssertTrue(b.tags.contains("84°"))
        b.s.enter()
        near(b.net(b.last.id), 95) // 10 x 10 less a 1 x 10 triangle
        let c = SketchBench()
        c.wall(10, right); c.wall(10, down); c.wall(9, left); c.leg(10, up); c.s.arrow(left); c.s.enter()
        near(c.net(c.last.id), 95)
    }

    func testAnglePage() {
        let b = SketchBench()
        b.wall(10, right); b.type(10); b.s.press(.angle)
        XCTAssertEqual(b.s.turn, 30); XCTAssertEqual(b.s.flippedTurn, 150)
        b.s.enter()
        XCTAssertNil(b.waiting, "enter does not guess a side")
        b.s.pickTurn(left: true)
        XCTAssertEqual(b.chain.count, 2)
        XCTAssertEqual(b.s.wayBack, "5' ↓   18.7' ←")
        b.s.enter()
        XCTAssertEqual([cent(b.chain[2].x), cent(b.chain[2].y)], [18.66, 5]) // 10 + 10·cos 30, 10·sin 30
        let c = SketchBench()
        c.wall(10, right); c.type(10); c.s.press(.angle); c.s.flipTurn(); c.s.pickTurn(left: false); c.s.enter()
        XCTAssertEqual([cent(c.chain[2].x), cent(c.chain[2].y)], [1.34, -5])
        let d = SketchBench()
        d.wall(10, up); d.type(8); d.s.press(.angle); d.type(90); d.s.pickTurn(left: true); d.s.enter()
        XCTAssertEqual(d.chain[2], SketchPoint(-8, 10))
    }

    func testRedDotWaitsAndTheStartCloses() {
        let b = SketchBench()
        b.wall(10, right); b.wall(6, up); b.tap(feet: 0, 6, off: 3)
        XCTAssertEqual(b.waiting, "10'"); XCTAssertEqual(b.chain.count, 3)
        b.s.enter()
        XCTAssertEqual(b.chain[3], SketchPoint(0, 6))
        b.tap(feet: 0, 0)
        XCTAssertEqual(b.s.hint, "Meets the start: enter closes it.")
        b.s.enter()
        near(b.net(b.last.id), 60)
    }

    /// 2(1 + √2) · 10² = 482.8
    func testBlueDotMakesAnOctagon() {
        let b = SketchBench()
        b.wall(10, right); b.type(10); b.s.press(.angle); b.type(45); b.s.pickTurn(left: true); b.s.enter()
        var taps = 0
        while b.s.sheet == nil, taps < 10, let d = b.doc.repeatDot { b.tap(feet: d.x, d.y); XCTAssertNotNil(b.waiting); b.s.enter(); taps += 1 }
        XCTAssertEqual(taps, 6)
        near(b.net(b.last.id), 482.84)
        XCTAssertEqual(b.last.points.count, 8)
        let c = SketchBench()
        c.wall(10, right); c.wall(10, up)
        XCTAssertNil(c.doc.repeatDot, "not after a square corner")
    }

    func testTheScreenWhileDrawing() {
        let b = SketchBench()
        b.wall(10, right); b.wall(6, up); b.wall(4, left)
        XCTAssertEqual(b.tags, ["8.5'"]) // √(6² + 6²), and no angle on square corners
        XCTAssertEqual(b.s.wayBack, "6' ↓   6' ←")
    }

    func testCursor() {
        let b = SketchBench()
        b.house(30, 20); near(b.net(b.last.id), 600)
        b.s.enter(); XCTAssertEqual(b.s.mode, .cursor)
        b.leg(5.5, right); XCTAssertEqual(b.s.cursor, SketchPoint(5.5, 0))
        b.leg(2, up); XCTAssertEqual(b.s.cursor, SketchPoint(5.5, 2))
        b.type(3); b.s.enter()
        XCTAssertEqual(b.s.mode, .cursor, "a leftover number does not switch"); XCTAssertEqual(b.s.cursor, SketchPoint(5.5, 2))
        b.s.press(.delete); b.s.arrow(left); XCTAssertEqual(b.s.cursor, SketchPoint(0, 0), "an arrow alone: the next corner")
        b.s.enter(); XCTAssertEqual(b.s.mode, .draw)
    }

    func testWallsThatAreAlreadyThereClose() {
        var b = SketchBench()
        b.house(30, 20); b.start(10, 0); b.wall(10, up); b.leg(10, left)
        XCTAssertEqual(b.s.hint, "Meets the First Floor wall: enter closes it.")
        b.s.enter()
        XCTAssertEqual(b.s.sheet, .question); XCTAssertEqual(b.last.points.count, 4); near(b.net(b.last.id), 100)
        b.answer(.garage, "Garage"); near(b.net(b.doc.areas[0].id), 500)
        b.start(12, 0); b.wall(8, down); b.wall(12, right); b.wall(8, up); near(b.net(b.last.id), 96)
        b.answer(.porch, "Covered Porch"); near(b.net(b.doc.areas[0].id), 500)

        b = SketchBench() // a porch round a corner: 8 x 18 + 20 x 8
        b.house(30, 20); b.start(0, 10); b.wall(8, left); b.wall(18, down); b.wall(28, right); b.wall(8, up); near(b.net(b.last.id), 304)
        b = SketchBench() // a house round a garage: 40 x 40 - 20 x 20
        b.house(20, 20); b.start(20, 0); b.wall(20, right); b.wall(40, up); b.wall(40, left); b.wall(20, down); near(b.net(b.last.id), 1200)
        b = SketchBench()
        b.house(30, 20); b.wall(30, right); XCTAssertNil(b.s.sheet, "tracing a wall closes nothing"); b.wall(10, up); XCTAssertNil(b.s.sheet)
    }

    func testTypedLengthsNeverDrift() {
        let b = SketchBench()
        for (n, way) in [("10.1", right), ("9.9", up), ("10.1", left), ("9.9", down)] { b.wall(n, way) }
        b.s.saveAnswer()
        XCTAssertEqual(b.dims, ["10.1'", "10.1'", "9.9'", "9.9'"])
        XCTAssertEqual(b.net(b.last.id), 99.99, accuracy: 0.0001)
    }

    func testTheShapeTriedInAivre() {
        let b = SketchBench()
        b.wall(10, right); b.leg(5, 45); b.s.enter(); b.wall(8, up); b.wall(13.5, left); b.s.closeStraight()
        XCTAssertEqual(b.net(b.last.id).rounded(), 150)
    }

    // MARK: Caden's garage: 35 x 50 house less a 20 x 20 corner

    private func caden() -> SketchBench {
        let b = SketchBench()
        b.wall(35, right); b.wall(50, down); b.wall(20, left); b.wall(20, up); b.wall(15, left); b.wall(30, up); near(b.last.size, 1450)
        b.s.saveAnswer(); b.start(15, -30); b.leg(20, right)
        return b
    }

    /// The same walls were drawn in TOTAL (2026-12-13) and these are the dots it showed at each step: the next lined-up
    /// spot each way from the end of the line, and nothing else.
    func testOnlyTheNextDotEachWayShows() {
        let b = SketchBench()
        func pale() -> [SketchPoint] { b.s.dots(end: b.s.waitingEnd).inLine }
        b.wall(10, up); b.leg(5, right); b.leg(10, down); b.s.enter() // corners (0,0) (0,10) (5,0)
        XCTAssertEqual(pale(), [SketchPoint(5, 10)], "straight up, level with the top corner")
        b.s.arrow(up); b.leg(5, right) // one wall waiting, from (5,0) to (10,10)
        XCTAssertEqual(b.end, [10, 10])
        XCTAssertEqual(pale(), [SketchPoint(5, 10), SketchPoint(10, 0)], "from the end of the waiting wall only")
        b.s.enter(); b.wall(3, down) // the end of the line is (10,7)
        XCTAssertEqual(pale(), [SketchPoint(5, 7), SketchPoint(10, 0)], "not (0,7) as well: only the next one each way")
        b.wall(2, right) // (12,7). To the left the next stop is the real corner (10,7), so nothing pale that way.
        XCTAssertEqual(pale(), [SketchPoint(12, 10), SketchPoint(12, 0)])
        // ↙ from (12,7) runs exactly into the corner (5,0): 7 · √2 = 9.9. ↖ runs into nothing.
        b.s.arrow(225); XCTAssertEqual(b.end, [5, 0]); XCTAssertEqual(b.waiting, "9.9'")
        b.s.press(.delete); b.s.arrow(135); XCTAssertNil(b.waiting)
    }

    /// The blue dot is for bay windows and octagons. After a sharp turn it would double back across the drawing.
    func testBlueDotOnlyAfterAGentleTurn() {
        func turned(_ degrees: Int) -> SketchBench {
            let b = SketchBench()
            b.wall(10, right); b.type(10); b.s.press(.angle); b.type(degrees); b.s.pickTurn(left: true); b.s.enter()
            return b
        }
        // 60° left: the wall ends at (15, 8.66). Repeated it heads 120°: 15 − 5 = 10, 8.66 + 8.66 = 17.32
        let d = turned(60).doc.repeatDot
        near(d?.x ?? 0, 10); near(d?.y ?? 0, 17.32)
        XCTAssertNotNil(turned(45).doc.repeatDot)
        XCTAssertNil(turned(135).doc.repeatDot, "sharper than a square corner")
        XCTAssertNil(turned(120).doc.repeatDot)
        // Caden's recording: 10' up, then one wall 4.9' across and 10' down. That corner turns 154°.
        let c = SketchBench()
        c.wall(10, up); c.leg(4.9, right); c.leg(10, down); c.s.enter()
        XCTAssertEqual(c.chain.count, 3)
        XCTAssertNil(c.doc.repeatDot)
        XCTAssertNil(c.s.offeredRepeat); XCTAssertEqual(c.s.hint, "", "no blue-dot hint either")
    }

    func testDotJump() {
        let b = caden(); b.s.enter(); b.answer(.garage, "Garage"); b.start(0, 0); b.leg(10, 315); b.s.enter()
        b.s.arrow(up); XCTAssertEqual(b.end, [7.07, 0], "the top wall"); XCTAssertEqual(b.waiting, "7.1'")
        b.s.arrow(right); XCTAssertEqual(b.end, [15, 0], "in line with the garage corner")
        b.s.arrow(right); XCTAssertEqual(b.end, [35, 0]); XCTAssertEqual(b.waiting, "28.8'")
        b.s.arrow(down); XCTAssertEqual(b.end, [35, -7.07]); XCTAssertEqual(b.waiting, "27.9'")
        b.s.arrow(down); XCTAssertEqual(b.end, [35, -30]); XCTAssertEqual(b.waiting, "36.1'")
        b.s.arrow(left); XCTAssertEqual(b.end, [15, -30])
        b.s.arrow(up); XCTAssertEqual(b.end, [15, -7.07])
        b.s.press(.delete); XCTAssertEqual(b.end, [15, -30], "del takes back one jump")
        b.s.undo(); XCTAssertNil(b.waiting); XCTAssertEqual(b.chain.count, 2)
        b.s.arrow(up); b.s.arrow(down); XCTAssertNil(b.waiting); XCTAssertEqual(b.s.toast, "Back at the corner. Nothing is waiting.")
        // every jump lands on a dot that was showing
        var tries = 0
        for way in [right, 45, up, 135, left, 225, down, 315, right, right, down, 45, down, down, left, 315, up, up, 135] {
            let d = b.s.dots(end: b.s.waitingEnd), before = b.s.waiting
            b.s.arrow(way)
            guard let e = b.s.waitingEnd, b.s.waiting != before else { continue }
            tries += 1
            XCTAssertTrue((d.corners + d.inLine).contains { SketchGeometry.dist($0, e) < 0.1 })
        }
        XCTAssertGreaterThan(tries, 10)
    }

    func testSlantedArrows() {
        var b = caden(); b.s.enter(); b.answer(.garage, "Garage"); b.start(0, 0)
        // 30 · √2. No stop at (15, −15): that spot is only level with the garage corner, nothing is there.
        b.s.arrow(315); XCTAssertEqual(b.end, [30, -30]); XCTAssertEqual(b.waiting, "42.4'")
        XCTAssertEqual(b.s.hint, "Meets the First Floor wall: enter closes it.")
        b.s.enter(); near(b.last.size, 450) // 30 x 30 / 2
        b = SketchBench()
        let none = "No red dot that way. Type a number to go further."
        b.wall(20, right); b.s.arrow(45); XCTAssertNil(b.waiting); XCTAssertEqual(b.s.toast, none)
        // ↙ from (20, 12) passes (8, 0) on the outline's own first wall. That closes nothing, so it is no dot.
        b.wall(12, up); b.s.arrow(225); XCTAssertNil(b.waiting); XCTAssertEqual(b.s.toast, none)
        b.leg(5, 45); XCTAssertEqual(b.end, [23.54, 15.54], "a number is still exact") // 20 + 5/√2, 12 + 5/√2
        // ↙ from (20, 20) runs exactly into the start: 20 · √2 = 28.3, and the triangle is 20 x 20 / 2
        b = SketchBench()
        b.wall(20, right); b.wall(20, up); b.s.arrow(225)
        XCTAssertEqual(b.end, [0, 0]); XCTAssertEqual(b.waiting, "28.3'"); XCTAssertEqual(b.s.hint, "Meets the start: enter closes it.")
        b.s.enter(); near(b.last.size, 200)
        b = SketchBench(.sample)
        b.start(11, 45); b.s.arrow(up); b.s.arrow(up); XCTAssertEqual(b.end, [11, 51], "stops on the slanted bay wall")
    }

    // MARK: Fingers

    func testSwipesTapsAndFit() {
        let b = SketchBench()
        b.type(20); b.swipe(80, 3); b.s.enter(); XCTAssertEqual(b.chain[1], SketchPoint(20, 0))
        b.type(10); b.swipe(40, -44); XCTAssertEqual(b.end, [27.07, 7.07], "a slanted swipe is a 45° arrow")
        b.s.undo()
        // a double tap shows the whole sketch, and its first tap never happened
        b.s.zoom(by: 2)
        let q = b.s.scale().screen(SketchPoint(0, 0)), before = b.s.waiting
        b.s.touchDown(1, at: q); b.s.touchUp(1, at: q, time: 100); XCTAssertNotNil(b.s.waiting)
        b.s.touchDown(1, at: q); b.s.touchUp(1, at: q, time: 100.2)
        XCTAssertNil(b.s.zoom); XCTAssertEqual(b.s.waiting, before)
        // a pinch keeps the spot between the fingers where it is
        b.s.touchDown(1, at: CGPoint(x: 100, y: 300)); b.s.touchDown(2, at: CGPoint(x: 200, y: 300))
        let f = b.s.scale().feet(CGPoint(x: 150, y: 300)), was = b.s.scale().perFoot
        b.s.touchMoved(1, to: CGPoint(x: 50, y: 300)); b.s.touchMoved(2, to: CGPoint(x: 250, y: 300))
        near(b.s.scale().perFoot, was * 2)
        let g = b.s.scale().feet(CGPoint(x: 150, y: 300)); near(f.x, g.x); near(f.y, g.y)
    }

    func testOpenOutlinesAreNeverThrownAway() {
        let b = SketchBench()
        b.wall(20, right); b.wall(10, up); b.start(40, 0)
        XCTAssertEqual(b.doc.layer.parked.count, 1); XCTAssertEqual(b.warnings, ["An outline on Level 1 isn’t closed"])
        b.wall(5, right)
        b.start(0, 0); XCTAssertEqual(b.s.toast, "Picked up the open outline again")
        XCTAssertEqual(b.chain.last, SketchPoint(0, 0), "the pen carries on from that end"); XCTAssertEqual(b.doc.layer.parked.count, 1)
        b.wall(10, up); b.s.arrow(right); b.s.enter(); near(b.last.size, 200)
    }

    // MARK: The Mac's keyboard

    func testMacKeys() {
        let b = SketchBench(SketchDoc(), .mac)
        func keys(_ t: String) { for c in t { _ = b.s.key(.character(c)) } }
        keys("30"); b.s.arrowKey(right); _ = b.s.key(.enter); keys("20"); b.s.arrowKey(up); _ = b.s.key(.enter); keys("30"); b.s.arrowKey(left); _ = b.s.key(.enter)
        XCTAssertEqual(b.s.hint, "Space closes it with one straight wall."); keys(" ")
        XCTAssertEqual(b.s.question?.scope, .above); _ = b.s.key(.enter); near(b.net(b.last.id), 600)
        keys("c"); b.s.cursor = SketchPoint(12, 0); _ = b.s.key(.enter)
        for (n, way) in [("8", down), ("12", right), ("8", up)] { keys(n); b.s.arrowKey(way); _ = b.s.key(.enter) }
        XCTAssertEqual(b.s.asking, .scope); keys("3"); XCTAssertEqual(b.s.question?.scope, .porch)
        keys("c"); XCTAssertEqual(b.s.question?.kind, "Covered Porch"); keys("c"); XCTAssertEqual(b.s.question?.kind, "Covered Patio")
        XCTAssertEqual(b.s.hint, "Return saves it as Covered Patio."); _ = b.s.key(.enter); XCTAssertEqual(b.last.name, "Covered Patio")
        keys("m"); _ = b.s.key(.tab(back: false)); XCTAssertEqual(b.s.selectedArea, b.doc.areas[0].id)
        _ = b.s.key(.tab(back: false)); XCTAssertEqual(b.s.selectedArea, b.last.id)
        keys("2"); b.s.arrowKey(down); XCTAssertEqual(b.corners(b.last.id).map { $0[1] }.max(), -2)
        _ = b.s.key(.escape); XCTAssertNil(b.s.selectedArea)
        // the angle key: the arrow nearest the way it turns
        keys("d"); b.start(50, 0); keys("10"); b.s.arrowKey(right); _ = b.s.key(.enter); keys("10a"); XCTAssertTrue(b.s.angleOpen)
        b.s.arrowKey(up); XCTAssertEqual(b.end, [68.66, 5])
    }

    func testMacClicksPickAndEmptySpaceDrags() {
        let b = SketchBench(.sample, .mac)
        b.tap(feet: 10, 10); XCTAssertEqual(b.s.mode, .modify, "a click on an area is for changing it"); XCTAssertEqual(b.s.selectedArea, 2)
        b.s.letGo()
        let g = b.s.scale()
        b.drag(from: SketchPoint(60, 30), by: 5, 0)
        near(b.s.scale().originX, g.originX + 5 * g.perFoot); XCTAssertEqual(b.doc, .sample)
    }
}
