import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch

/// Types, totals, changing walls and areas, gaps, copies and measurements. Answers worked out by hand.
final class SketchEditingTests: XCTestCase {
    func testWhatIsThisArea() {
        let b = SketchBench()
        b.house(30, 20); b.start(12, 0); b.wall(8, down); b.wall(12, right); b.wall(8, up)
        XCTAssertEqual(b.s.question?.stillNeeded, "Still needed: where it is")
        b.s.saveAnswer(); XCTAssertEqual(b.s.sheet, .question, "Done does nothing yet")
        b.s.answer(scope: .porch); XCTAssertEqual(b.s.question?.missing, [.kind]); XCTAssertEqual(SketchScope.porch.kinds.count, 16)
        b.s.answer(scope: .below); XCTAssertEqual(b.s.question?.missing, [.level, .finish]); XCTAssertEqual(b.s.question?.levels, 1...5)
        b.s.answer(scope: .outbuilding); XCTAssertEqual(SketchScope.outbuilding.kinds.count, 18)
        b.s.answer { $0.kind = SketchKind.other }; XCTAssertEqual(b.s.question?.stillNeeded, "Still needed: a description")
        b.s.answer { $0.name = "Ramada"; $0.named = true }; b.s.saveAnswer(); XCTAssertEqual(b.last.name, "Ramada")
    }

    /// 600 - 100 - 20 - 12 = 468
    func testTotals() {
        var b = SketchBench()
        b.house(30, 20); b.start(10, 0); b.wall(10, up); b.wall(10, left); b.answer(.garage, "Garage")
        b.start(18, 8); b.wall(5, right); b.wall(4, up); b.wall(5, left); b.wall(4, down)
        XCTAssertNil(b.s.question?.scope, "a box on the ground floor is not guessed"); b.answer(.misc, "Open to Below")
        b.start(24, 14); b.wall(4, right); b.wall(3, up); b.wall(4, left); b.wall(3, down)
        XCTAssertEqual(b.warnings, ["One area has no type yet: 12.0 sq ft"]); XCTAssertEqual(b.gla, "468.0", "already cut out")
        b.s.leaveQuestion(); XCTAssertTrue(b.scene.names.contains { $0.lines.joined(separator: " ") == "No type yet" })
        b.s.askType(of: b.last.id); b.answer(.misc, "Storage")
        XCTAssertEqual(b.gla, "468.0"); XCTAssertEqual(b.warnings, [])
        XCTAssertEqual(b.report.parts.map { $0.group.title + " " + SketchFormat.area($0.total) },
                       ["Living area (GLA) 468.0", "Not living area 112.0", "Cut out, not floor area 20.0"])

        b = SketchBench()
        b.house(30, 20); b.s.pick(.modify); b.s.addLayer(); XCTAssertEqual(b.s.mode, .draw, "an empty floor has nothing to modify"); b.house(30, 20); XCTAssertEqual(b.last.name, "Second Floor")
        b.start(10, 5); b.wall(5, right); b.wall(4, up); b.wall(5, left); b.wall(4, down)
        XCTAssertEqual(b.s.question?.kind, "Open to Below", "offered upstairs, and it still asks"); XCTAssertNotEqual(b.s.question?.why, "")
        b.s.saveAnswer(); XCTAssertEqual(b.gla, "1,180.0") // 600 + 580

        b = SketchBench()
        b.house(30, 20); b.start(25, 5); b.wall(10, right); b.wall(6, up); b.wall(10, left); XCTAssertNil(b.s.sheet); b.wall(6, down); b.answer(.porch, "Deck")
        XCTAssertEqual(b.warnings, ["Deck is partly inside First Floor"])
        XCTAssertEqual(b.report.warnings[0].detail, "30.0 of its 60.0 sq ft lie over it. That part is taken out of First Floor. Check the walls.")
        near(b.net(b.doc.areas[0].id), 570)
    }

    func testMovingAWall() {
        var b = SketchBench()
        b.house(8, 10); b.push(b.last.id, 2, down, flat(0)); near(b.net(b.last.id), 96) // as in TOTAL
        XCTAssertEqual(b.chain.count, 1, "still closed")
        b.leg(2, left); near(b.net(b.last.id), 96); XCTAssertEqual(b.s.toast, "That arrow runs along the wall. Use one that goes across it.")
        b.s.press(.delete); b.leg(12, up); near(b.net(b.last.id), 96, "folding over is refused")

        b = SketchBench(.sample)
        b.s.setMode(.modify); b.s.selectedSide = .init(area: 1, wall: 12); b.s.arrow(up); XCTAssertEqual(b.s.toast, "Type how far first, then the arrow")

        b = SketchBench() // next to an angled wall, that wall keeps its slant
        b.wall(20, right); b.leg(10, up); b.leg(5, left); b.s.enter(); b.wall(15, left); b.s.closeStraight(); b.s.saveAnswer()
        b.push(b.last.id, 2, up, flat(10)); XCTAssertEqual(b.corners(b.last.id), [[0, 0], [20, 0], [14, 12], [0, 12]])

        b = SketchBench()
        b.house(30, 20); b.pick(wallOf: b.last.id, flat(0)); b.leg(5, 45)
        near(b.net(b.last.id), 600); XCTAssertEqual(b.s.toast, "Use an arrow that goes straight across the wall")
        b.pick(area: b.last.id); b.leg(10, 45); XCTAssertEqual([cent(b.last.points[0].x), cent(b.last.points[0].y)], [7.07, 7.07])
    }

    func testANewLengthOpensTheShape() {
        let b = SketchBench()
        b.house(30, 20); b.pick(wallOf: b.last.id, flat(0)); b.type(32); b.s.enter()
        XCTAssertEqual(b.doc.areas.count, 0); XCTAssertEqual(b.chain.count, 4, "nothing is closed by guessing")
        b.s.selectedSide = .init(area: nil, wall: 2); b.type(32); b.s.enter(); b.s.setMode(.draw); b.s.closeStraight()
        XCTAssertEqual(b.last.name, "First Floor", "it is the same area again"); XCTAssertNil(b.s.sheet); near(b.net(b.last.id), 640)
    }

    func testMovingAreas() {
        let b = SketchBench()
        b.house(30, 20); b.start(12, 0); b.wall(8, down); b.wall(12, right); b.wall(8, up); b.answer(.porch, "Porch")
        b.start(5, 5); b.wall(5, right); b.wall(4, up); b.wall(5, left); b.wall(4, down); b.answer(.misc, "Storage")
        let id = b.doc.areas.map(\.id), was = id.map { b.corners($0)[0] }
        func at(_ i: Int) -> [Double] { b.corners(id[i])[0] }
        b.pick(area: id[1]); XCTAssertEqual(b.doc.group(of: id[1], alone: false).count - b.s.movingAreas.count, 2)
        b.s.alone = false; b.leg(3, right); XCTAssertEqual([at(0), at(1), at(2)], was.map { [$0[0] + 3, $0[1]] }); b.s.undo()
        b.pick(area: id[1]); b.leg(3, down); XCTAssertEqual([at(0), at(1)], [was[0], [was[1][0], -3]]); b.s.undo()
        b.pick(area: id[2]); b.leg(2, up); XCTAssertEqual([at(0), at(2)], [was[0], [was[2][0], was[2][1] + 2]], "a box inside moves by itself")
    }

    func testTurnFlipAndCopy() {
        var b = SketchBench(.sample)
        let rel = b.report.relations.net
        for i in 0..<8 {
            b.pick(area: 1, alone: false); b.s.spin(.turn45)
            if i == 0 { for k in [1, 2, 3] { XCTAssertEqual(b.net(k), rel[k]!, accuracy: 0.01) } }
        }
        for (p, q) in zip(b.area(1).points, SketchDoc.sample.areas[0].points) { XCTAssertLessThan(SketchGeometry.dist(p, q), 0.0001) }
        b.s.spin(.leftRight); near(b.net(1), rel[1]!)
        XCTAssertTrue(b.doc.labels.allSatisfy { l in b.doc.areas.contains { SketchGeometry.inside(l.point, $0.points) } }, "labels come along")

        b = SketchBench(.sample)
        b.pick(area: 1); b.s.startCopy(outlineOnly: false); b.s.addLayer(); XCTAssertNotNil(b.s.placing, "still waiting upstairs")
        XCTAssertEqual(b.s.mode, .modify, "the copy is put down with Modify")
        b.s.placeCopy(at: nil, b.s.scale())
        XCTAssertEqual(b.doc.areas.filter { $0.layer != "L1" }.map(\.name), ["Second Floor"]); near(b.report.gla, 2 * rel[1]!)

        b = SketchBench()
        b.house(30, 20); b.pick(area: b.last.id); b.s.startCopy(outlineOnly: true); b.tap(feet: 60, 10)
        XCTAssertNil(b.last.scope); XCTAssertEqual(b.warnings.count, 1, "an outline copy has no type")
    }

    /// A copy lies exactly over its original: the newer one counts, the older one counts nothing. Turning either must not swap that.
    func testACopyOverItsOriginal() {
        let b = SketchBench()
        b.house(30.3, 20.7); b.pick(area: b.last.id); let old = b.last.id
        b.s.startCopy(outlineOnly: false); b.s.placeCopy(at: nil, b.s.scale()); let new = b.last.id
        near(b.net(old), 0); near(b.net(new), 627.21) // 30.3 x 20.7
        for id in [old, new, old] {
            for _ in 0..<8 { b.pick(area: id); b.s.spin(.turn45) }
            near(b.net(old), 0); near(b.net(new), 627.21)
        }
    }

    func testHiddenMeasurements() {
        let b = SketchBench()
        b.house(30, 20); b.start(0, 0); b.wall(8, down); b.wall(30, right); b.wall(8, up); b.answer(.porch, "Porch")
        func thirties() -> Int { b.dims.filter { $0 == "30'" }.count }
        XCTAssertEqual(thirties(), 3, "the shared wall prints once")
        b.s.setHidden(.init(area: b.doc.areas[0].id, wall: 0), true); XCTAssertEqual(thirties(), 2); XCTAssertEqual(b.scene.hiddenCount, 1)
        b.s.showAllMeasurements(); XCTAssertEqual(thirties(), 3)
    }

    func testLabels() {
        let b = SketchBench()
        b.house(30, 20); b.s.setMode(.labels); b.s.search = "wet bar"; XCTAssertTrue(b.s.canUseOwnWords); b.s.useOwnWords()
        b.tap(feet: 10, 10); b.tap(feet: 22, 10); XCTAssertEqual(b.scene.rooms.map(\.text), ["wet bar", "wet bar"], "never numbered")
        b.s.arm("Bedroom"); b.tap(feet: 10, 16); XCTAssertEqual(b.scene.rooms.last?.text, "Bedroom 1")
        b.s.arm("Den"); b.tap(feet: 22, 16); XCTAssertEqual(b.scene.rooms.last?.text, "Den"); b.tap(feet: 10, 4)
        XCTAssertEqual(b.scene.rooms.suffix(2).map(\.text), ["Den 1", "Den 2"])
        XCTAssertEqual(b.doc.roomCounts, "1 bedroom · 0.0 baths")
        b.tap(feet: 10, 4); XCTAssertNotNil(b.s.selectedLabel); b.s.deleteLabel(); XCTAssertEqual(b.doc.labels.count, 4)
    }

    /// A 12′ × 10′ patio on the phone is narrower than its name: two lines, in the middle of it.
    func testANameTooWideForItsArea() {
        let b = SketchBench(.sample), g = b.s.scale()
        let name = b.scene.names.first { $0.lines.first == "Covered" }
        XCTAssertEqual(name?.lines, ["Covered", "Patio"])
        let p = b.doc.areas.first { $0.name == "Covered Patio" }!.points.map(g.screen)
        let left = p.map(\.x).min()!, right = p.map(\.x).max()!, top = p.map(\.y).min()!, bottom = p.map(\.y).max()!
        XCTAssertEqual(name?.box.x ?? 0, (left + right) / 2, accuracy: 1)
        XCTAssertEqual(name?.box.y ?? 0, (top + bottom) / 2, accuracy: 4)
    }

    // MARK: The garage becomes its own space

    private func caden() -> SketchBench {
        let b = SketchBench()
        b.wall(35, right); b.wall(50, down); b.wall(20, left); b.wall(20, up); b.wall(15, left); b.wall(30, up)
        b.s.saveAnswer(); b.start(15, -30); b.leg(20, right)
        return b
    }

    func testTheGarageTakesItsSpaceOutOfTheHouse() {
        let b = caden()
        XCTAssertEqual(b.s.hint, "Meets the First Floor wall: enter closes it."); b.s.enter(); near(b.last.size, 400); b.answer(.garage, "Garage")
        let house = b.doc.areas[0].id, garage = b.last.id
        near(b.area(house).size, 1050) // 35 x 30: the house's own outline
        XCTAssertEqual(Set(b.corners(house)), [[0, 0], [35, 0], [35, -30], [15, -30], [0, -30]])
        XCTAssertEqual(b.dims, ["15'", "20'", "20'", "20'", "20'", "30'", "30'", "35'"], "the 50' is gone")
        XCTAssertEqual(b.gla, "1,050.0"); XCTAssertEqual(b.warnings, [])

        let was = b.corners(garage)
        func ys(_ id: Int) -> [Double] { b.corners(id).map { $0[1] } }
        b.pick(area: house); b.leg(10, up); XCTAssertEqual(b.corners(garage), was, "the garage stays")
        XCTAssertEqual([ys(house).min()!, ys(house).max()!], [-20, 10]); near(b.net(house), 1050); near(b.net(garage), 400); b.s.undo()
        b.pick(area: garage); b.leg(5, right); XCTAssertEqual(b.corners(garage).map { $0[0] }.min(), 20); near(b.area(house).size, 1050); b.s.undo()
        b.pick(area: house, alone: false); b.leg(10, up); XCTAssertEqual([ys(house).max()!, ys(garage).max()!], [10, -20]); b.s.undo()
        b.pick(area: garage); b.leg(4, up); XCTAssertTrue(b.report.warnings[0].detail.hasPrefix("80.0 of its 400.0 sq ft lie over it.")); near(b.net(house), 970); b.s.undo()
        b.pick(area: garage); b.s.deleteArea(); XCTAssertEqual(b.gla, "1,050.0"); XCTAssertEqual(b.s.toast, "Deleted. The areas next to it keep their shape."); b.s.undo()
        XCTAssertEqual(b.doc.areas.count, 2); b.s.undo(); b.s.undo(); near(b.area(house).size, 1450, "undo gives the space back")
    }

    func testOtherCuts() {
        var b = SketchBench()
        b.house(30, 20); b.start(10, 0); b.wall(10, up); b.wall(10, left); XCTAssertEqual(b.doc.areas[0].points.count, 6); near(b.doc.areas[0].size, 500)
        b = SketchBench()
        b.house(30, 20); b.start(10, 0); b.wall(8, up); b.wall(12, right); b.wall(8, down); near(b.doc.areas[0].size, 504); XCTAssertEqual(b.doc.areas[0].points.count, 8)
        b = SketchBench() // a box that touches nothing: the outline stays 600, 580 counts
        b.house(30, 20); b.start(10, 5); b.wall(5, right); b.wall(4, up); b.wall(5, left); b.wall(4, down); b.answer(.misc, "Open to Below")
        near(b.doc.areas[0].size, 600); near(b.net(b.doc.areas[0].id), 580)
        b = SketchBench()
        b.house(30, 20); b.start(0, 10); b.wall(30, right); XCTAssertEqual(b.doc.areas.map(\.size), [300, 300])
        b = SketchBench() // a slanted wall: 600 - 5.657 x (12 + 6.343) / 2
        b.house(30, 20); b.start(30, 12); b.wall(8, 225); b.s.arrow(down); b.s.enter(); XCTAssertEqual(cent(b.doc.areas[0].size), 548.12)
        b = SketchBench() // the garage first, the house round it: 30 x 50 - 400
        b.wall(20, right); b.wall(20, up); b.wall(20, left); b.wall(20, down); b.answer(.garage, "Garage")
        b.start(0, -10); b.wall(30, right); b.wall(50, up); b.wall(30, left); b.wall(50, down); near(b.last.size, 1100)
        b = SketchBench() // a garage right through the middle leaves the house in two parts of 600
        b.wall(30, right); b.wall(10, up); b.wall(30, left); b.wall(10, down); b.answer(.garage, "Garage")
        b.start(0, -20); b.wall(30, right); b.wall(50, up); b.wall(30, left); b.wall(50, down); b.answer(.above, .finished)
        XCTAssertEqual(b.doc.areas.dropFirst().map(\.size), [600, 600]); XCTAssertEqual(b.doc.areas.dropFirst().map(\.name), ["First Floor", "First Floor"])
        XCTAssertEqual(b.gla, "1,200.0"); XCTAssertEqual(b.warnings, [])
        b = SketchBench(.sample); near(b.area(1).size, 1456); near(b.net(1), 1456)
    }

    // MARK: A moved wall leaves the porch, and says so. House 30 x 20, porch 12 x 8 below it from 12 to 24

    private func porch() -> (b: SketchBench, house: Int, porch: Int) {
        let b = SketchBench()
        b.house(30, 20); b.start(12, 0); b.wall(8, down); b.wall(12, right); b.wall(8, up); b.answer(.porch, "Porch")
        return (b, b.doc.areas[0].id, b.doc.areas[1].id)
    }

    func testGaps() {
        var (b, h, p) = porch()
        let was = b.corners(p)
        b.push(h, 2, up, flat(0)); XCTAssertEqual(b.corners(p), was); near(b.net(h), 540); near(b.net(p), 96)
        XCTAssertEqual(b.s.toast, "Porch stayed put. There is now a 2' gap."); XCTAssertEqual(b.notes, ["2' gap"])
        XCTAssertEqual(b.warnings, ["2' gap between First Floor and Porch"])
        XCTAssertEqual(b.report.warnings[0].detail, "A wall of First Floor moved and Porch stayed where it was. The gap runs along 12'. Check the walls.")
        b.push(h, 1.5, up, flat(2)); XCTAssertEqual(b.warnings, ["3.5' gap between First Floor and Porch"]); XCTAssertEqual(b.s.toast, "Porch stayed put. There is now a 3.5' gap.")
        b.s.toast = ""; b.push(h, 1, down, flat(3.5)); XCTAssertEqual(b.warnings, ["2.5' gap between First Floor and Porch"]); XCTAssertEqual(b.s.toast, "", "narrower: no new message")
        b.push(h, 2.5, down, flat(2.5)); XCTAssertEqual(b.warnings, []); XCTAssertEqual(b.notes, [])
        b.s.undo(); XCTAssertEqual(b.warnings.count, 1); b.s.undo(); b.s.undo(); b.s.undo(); XCTAssertEqual(b.warnings, []); near(b.net(h), 600)

        (b, h, p) = porch()
        b.push(h, 2, up, flat(0)); b.pick(area: p); b.leg(2, up); XCTAssertEqual(b.warnings, [], "porch moved up to the house")
        b.pick(area: p); b.leg(5, down); XCTAssertEqual(b.warnings, [], "moved away on purpose")
        (b, h, p) = porch()
        b.push(h, 2, up, flat(0)); b.push(p, 2, up, flat(0)); XCTAssertEqual(b.warnings, []); near(b.net(p), 120)
        (b, h, p) = porch()
        b.push(h, 2, down, flat(0)); XCTAssertEqual(b.warnings, ["Porch is partly inside First Floor"]); near(b.net(h), 636) // 30 x 22 - 24
        b.push(h, 5, up, flat(-2)); XCTAssertEqual(b.warnings, ["3' gap between First Floor and Porch"])
        (b, h, p) = porch()
        b.push(h, 2, up, flat(20)); XCTAssertEqual(b.warnings, []); b.push(h, 2, right, upright(30)); XCTAssertEqual(b.warnings, [])
        (b, h, p) = porch()
        b.push(p, 1, down, flat(0)); XCTAssertEqual(b.warnings, ["1' gap between Porch and First Floor"]); XCTAssertEqual(b.s.toast, "First Floor stayed put. There is now a 1' gap."); XCTAssertEqual(b.notes, ["1' gap"])
        (b, h, p) = porch()
        b.push(h, 2, up, flat(0)); b.pick(area: p); b.s.deleteArea(); XCTAssertEqual(b.warnings, [])
        (b, h, p) = porch()
        b.push(h, 2, up, flat(0)); b.start(12, 0); b.wall(2, up); b.wall(12, right); b.wall(2, down); if b.s.sheet != nil { b.answer(.porch, "Deck") }
        near(b.last.size, 24); XCTAssertEqual(b.warnings, [], "a deck in the gap fills it")
        (b, h, p) = porch()
        b.push(h, 2, up, flat(0)); b.pick(area: h); b.leg(4, right); XCTAssertEqual(b.warnings, ["2' gap between First Floor and Porch"])
    }

    func testMoreGaps() {
        var b = caden(); b.s.enter(); b.answer(.garage, "Garage")
        let h = b.doc.areas[0].id
        b.push(h, 3, up) { $0.y == -30 && $1.y == -30 && max($0.x, $1.x) == 35 }
        XCTAssertEqual(b.warnings, ["3' gap between First Floor and Garage"]); XCTAssertTrue(b.report.warnings[0].detail.contains("along 20'")); near(b.net(h), 990)
        b = SketchBench()
        b.house(30, 20); b.start(30, 10); b.wall(6, right); b.wall(16, down); b.wall(20, left); b.wall(6, up); b.answer(.porch, "Wraparound")
        let w = b.doc.areas[0].id
        b.push(w, 2, left, upright(30)); XCTAssertEqual(b.warnings, ["2' gap between First Floor and Wraparound"]); XCTAssertTrue(b.report.warnings[0].detail.contains("along 10'"))
        b.push(w, 1, up, flat(0)); XCTAssertEqual(b.warnings.sorted(), ["1' gap between First Floor and Wraparound", "2' gap between First Floor and Wraparound"])
        b = SketchBench()
        b.wall(20, right); b.leg(10, up); b.leg(10, right); b.s.enter(); b.wall(10, up); b.wall(30, left); b.wall(20, down); if b.s.sheet != nil { b.s.saveAnswer() }
        near(b.net(b.last.id), 550) // 30 x 20 less a 10 x 10 triangle
    }

    /// The mockup forgot the gap here; the app must not. House 30 x 20 shortened to 18 deep, porch below it.
    func testAGapSurvivesANewLength() {
        let (b, h, p) = porch()
        // shorten the left wall, then close it straight: the bottom wall is now 2' further up
        b.pick(wallOf: h, flat(20)); b.type(30); b.s.enter(); XCTAssertEqual(b.doc.areas.count, 2, "the same length changes nothing")
        b.pick(wallOf: h, upright(0)); b.type(18); b.s.enter(); XCTAssertEqual(b.doc.areas.count, 1)
        XCTAssertFalse(b.doc.gapNotes.isEmpty, "remembered while the outline is open")
        // walls now run from the top left: 18 down, 30 right, 20 up, 30 left, and end 2' off the start
        b.s.selectedSide = .init(area: nil, wall: 2); b.type(18); b.s.enter(); b.s.setMode(.draw); if b.s.straightClose != nil || b.chain.count == 4 { b.s.closeStraight() }
        near(b.net(h), 540)
        XCTAssertEqual(b.warnings, ["2' gap between First Floor and Porch"]); near(b.net(p), 96)
    }

    func testDragging() {
        let (b, h, p) = porch()
        b.pick(wallOf: h, flat(20)); b.drag(from: SketchPoint(15, 20), by: 0, 5); near(b.net(h), 750)
        b.s.undo(); near(b.net(h), 600)
        b.pick(area: p); b.drag(from: SketchPoint(18, -4), by: 6.2, 0); XCTAssertEqual(b.corners(p).map { $0[0] }.max(), 30, "snaps to the house's corner")
    }

    /// No two pieces of writing on each other, on awkward sketches, on both screens.
    func testWritingNeverOverlaps() {
        for device in [Sketcher.Device.phone, .mac] {
            func check(_ what: String, _ b: SketchBench) {
                let c = b.scene, size = 6.0 * c.writing
                func w(_ t: String) -> Double { Double(t.count) * size }
                // two room names can touch: they sit where the appraiser put them
                let rooms = Set(c.rooms.map(\.text))
                var all = c.dimensions.map { ($0.text, SketchScene.Box(x: $0.box.x, y: $0.box.y, w: w($0.text), h: 11)) }
                all += c.rooms.map { ($0.text, SketchScene.Box(x: $0.box.x, y: $0.box.y, w: w($0.text) + 10, h: 15)) }
                all += c.tags.map { ($0.text, SketchScene.Box(x: $0.box.x, y: $0.box.y, w: w($0.text), h: 12)) }
                all += c.names.map { ($0.lines.joined(separator: " "), SketchScene.Box(x: $0.box.x, y: $0.box.y, w: $0.box.w - 4, h: $0.box.h - 2)) }
                for (i, p) in all.enumerated() {
                    for q in all[(i + 1)...] where !(rooms.contains(p.0) && rooms.contains(q.0)) { XCTAssertEqual(p.1.overlap(q.1), 0, "\(device) \(what): \(p.0) on \(q.0)") }
                    XCTAssertTrue(p.1.x - p.1.w / 2 >= 0 && p.1.x + p.1.w / 2 <= c.size.width && p.1.y >= 5 && p.1.y <= c.size.height - 5, "\(device) \(what): \(p.0) runs off")
                }
            }
            var b = SketchBench(.sample, device)
            check("sample", b)
            for i in 1...8 { b.pick(area: 1); b.s.spin(.turn45); check("turned \(i * 45)", b) }
            b = SketchBench(SketchDoc(), device)
            b.house(30, 20); b.start(10, 0); b.wall(10, up); b.wall(10, left); b.answer(.garage, "Garage")
            b.start(18, 8); b.wall(5, right); b.wall(4, up); b.wall(5, left); b.wall(4, down); b.answer(.misc, "Open to Below")
            b.start(24, 14); b.wall(4, right); b.wall(3, up); b.wall(4, left); b.wall(3, down); b.answer(.misc, "Storage"); check("468 house", b)
            b.start(12, 0); b.wall(8, down); b.wall(12, right); b.wall(8, up); b.answer(.porch, "Covered Porch"); check("468 house with porch", b)
            b = SketchBench(SketchDoc(), device)
            b.wall(10, right); b.leg(10, down); b.leg(9, left); check("legs", b); b.s.enter(); check("after legs", b)
            b = SketchBench(SketchDoc(), device)
            b.wall(10, right)
            for i in 0..<6 { b.type(10); b.s.press(.angle); b.type(45); b.s.pickTurn(left: true); check("octagon waiting \(i)", b); b.s.enter(); check("octagon \(i)", b) }
            b = SketchBench(SketchDoc(), device)
            b.house(30, 20); b.start(25, 5); b.wall(10, right); b.wall(6, up); b.wall(10, left); b.wall(6, down); b.answer(.porch, "Deck"); check("partly inside", b)
        }
    }
}
