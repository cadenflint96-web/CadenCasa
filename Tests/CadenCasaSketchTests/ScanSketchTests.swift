import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch

/// A whole scan, from the first question to the walls of the area in the sketch. The house is `SampleHouse`; every number
/// was worked out by hand (see docs/SKETCH-DESIGN.md, Round 8).
extension SketchBench {
    var check: ScanCheck { ScanCheck(doc, own: s.ownLabels)! }
    var top: SketchArea { doc.areas.first { $0.hasScannedWalls }! }
    var checkArea: String { SketchFormat.area(check.squareFeet) }

    /// Scans a level of the made-up house, taking every suggested name.
    @discardableResult func scan(_ level: Int, _ home: HomeKind, _ wall: Double? = 5.5, rooms: Int = 99, name: String = "Office") -> SketchBench {
        var u = s.newScan
        u.level = level
        u.home = home
        if home != .condo { u.wall = wall }
        s.use(u)
        for r in SampleHouse.rooms(level: level).prefix(rooms) {
            var r = r
            r.kind = r.guess.kind.isEmpty ? name : r.guess.kind
            s.addRoom(r)
        }
        return self
    }

    /// Presses a button on the check page.
    @discardableResult func say(_ title: String, file: StaticString = #filePath, line: UInt = #line) -> SketchBench {
        let c = check
        guard let a = c.cards.flatMap(\.picks).first(where: { $0.title == title })?.action else { XCTFail("no button \(title)", file: file, line: line); return self }
        s.answer(a, c)
        return self
    }

    @discardableResult func share(_ test: (ScanShape.Wall) -> Bool) -> SketchBench {
        for w in check.shape.parts.flatMap(\.walls).filter(test) { s.toggleShared(w, check.shape) }
        return self
    }

    @discardableResult func place() -> SketchBench { s.placeScan(); s.saveAnswer(); return self }
    func pickTop(_ test: (SketchGeometry.Face) -> Bool) {
        s.setMode(.modify)
        s.selectedSide = .init(area: top.id, wall: SketchGeometry.faces(top.points).firstIndex(where: test)!)
    }
    func rewall(_ home: HomeKind, _ wall: Double) {
        var u = s.wallSetup(area: top.id)!
        u.home = home
        if wall > 0 { u.wall = wall }
        s.use(u)
    }
    /// The sides in order, as they are printed.
    var sides: [String] { SketchGeometry.walls(top.points).map { String(format: "%.1f", SketchGeometry.dist($0.a, $0.b)) } }
}

final class ScanSketchTests: XCTestCase {
    /// A taped 22 × 32 first floor.
    static var taped: SketchDoc {
        SketchDoc(areas: [SketchArea(id: 1, layer: "L1", points: SketchDoc.points([[0, 0], [22, 0], [22, 32], [0, 32]]), scope: .above, finish: .finished, level: 1, name: "First Floor")])
    }

    private func upstairs(_ home: HomeKind = .detached, _ wall: Double = 5.5) -> SketchBench { SketchBench(Self.taped).scan(2, home, wall) }

    func testTheQuestionsBeforeAScan() {
        let b = SketchBench()
        var u = b.s.newScan
        XCTAssertEqual(u.level, 1)
        XCTAssertEqual(u.stillNeeded, "Still needed: kind of home")
        b.s.use(u)
        XCTAssertNil(b.doc.scan)
        u.home = .detached
        XCTAssertEqual(u.stillNeeded, "Still needed: wall thickness")
        u.type("8.")
        XCTAssertEqual(u.wall, 8)
        u.type("8.2.5x")
        XCTAssertEqual(u.typed, "8.25")
        u.type("99")
        XCTAssertEqual(u.stillNeeded, "Still needed: wall thickness")
        u.home = .condo
        XCTAssertEqual(u.stillNeeded, "")
        u.home = .detached
        u.pick(7.5)
        b.s.use(u)
        XCTAssertEqual(b.doc.scan?.wall, 7.5)
        // the first floor is drawn: the next one up is offered, and the answers are remembered
        let c = SketchBench(Self.taped)
        XCTAssertEqual(c.s.newScan.level, 2)
        XCTAssertEqual(c.s.scanLevels, [1, 2])
        XCTAssertEqual(c.s.scanNote(level: 1), "Level 1 already has a sketch. The scan goes next to it, and nothing is replaced.")
        XCTAssertEqual(c.s.scanNote(level: 2), "")
        c.scan(2, .detached, 8)
        c.say("Stairs down").say("Nonstandard").place()
        XCTAssertEqual([c.s.newScan.home?.title, c.s.newScan.typed], ["Detached", "8"])
    }

    func testUpstairsOverATapedFloor() {
        let b = upstairs(), c = b.check
        XCTAssertEqual([c.title, c.subtitle, c.stillNeeded], ["Level 2", "7 rooms scanned", "Still needed: 2 answers"])
        XCTAssertEqual(c.cards.map(\.title), ["A space nobody scanned", "Closet has a 6.8' ceiling"])
        XCTAssertEqual(c.cards[0].detail, "About 8.9' × 3.5', next to Bath 2 and Bath 1. What is it?")
        XCTAssertEqual(c.cards[0].picks.map(\.title), ["Scan it now", "Stairs down", "Closet or wall", "Open to below", "Outside"])
        XCTAssertEqual(c.squareFeetNote, "so far, walls included")
        // nothing goes in the sketch before the answers are there
        b.s.placeScan()
        XCTAssertEqual(b.doc.areas.count, 1)
        XCTAssertEqual(b.warnings, ["The scan of Level 2 isn’t finished"])
        b.say("Stairs down").say("Count it as finished")
        XCTAssertEqual(b.checkArea, "806.4")
        XCTAssertEqual(b.check.said.map(\.title), ["Stairs down: counted on this level", "Closet, 6.8' ceiling: finished"])
        b.s.placeScan()
        XCTAssertEqual(b.s.toast, "Placed over Level 1. Drag it to line it up.")
        XCTAssertEqual(b.s.question?.why, "From the scan: 7 rooms. Check these answers, then Done.")
        XCTAssertEqual([b.s.question?.scope == .above, b.s.question?.finish == .finished, b.s.question?.level == 2, b.top.scope == nil], [true, true, true, true])
        b.s.saveAnswer()
        XCTAssertEqual([b.top.name, b.doc.layer.name], ["Second Floor", "Level 2"])
        XCTAssertEqual(b.corners(b.top.id).sorted { ($0[0], $0[1]) < ($1[0], $1[1]) }, [[0, 0], [0, 36], [22.4, 0], [22.4, 36]])
        XCTAssertEqual(b.gla, "1,510.4") // 704 + 806.4
        XCTAssertEqual(b.warnings, [])
        XCTAssertEqual(b.doc.rooms().map(\.text), ["Bedroom 1", "Bath 1", "Closet", "Living Room", "Bath 2", "Bedroom 2", "Office"])
        XCTAssertTrue(b.doc.labels.allSatisfy { SketchGeometry.inside($0.point, b.top.points) })
        XCTAssertEqual(b.report.parts[0].rows.map(\.detail), ["Level 1 · Finished", "Level 2 · Finished · scanned"])
    }

    /// Two wings and a room between them at the back: the wide space in front of it is asked about once.
    func testTheQuestionAboutAMissedRoom() {
        func bench(_ level: Int) -> SketchBench {
            let b = SketchBench().scan(level, .condo, 0)
            b.s.changeScan { s in
                s.rooms = [[0, 0, 10, 30], [10.4, 18, 24, 30], [24.4, 0, 34.4, 30]].map { r in
                    ScannedRoom(outline: [SketchPoint(r[0], r[1]), SketchPoint(r[2], r[1]), SketchPoint(r[2], r[3]), SketchPoint(r[0], r[3])], ceiling: 8, kind: "Bedroom")
                }
            }
            return b
        }
        let b = bench(1)
        XCTAssertEqual(b.check.cards.map(\.title), ["Nothing scanned here"])
        XCTAssertEqual(b.check.cards[0].detail, "About 13.6' × 17.6', next to Bedroom 1 and Bedroom 3. Outside, or a room you missed?")
        XCTAssertEqual(b.check.cards[0].picks.map(\.title), ["Scan it now", "Outside"])
        XCTAssertEqual(b.check.stillNeeded, "Still needed: 1 answer")
        b.say("Outside")
        XCTAssertEqual([b.check.stillNeeded, b.checkArea], ["", "772.8"]); XCTAssertEqual(b.check.said.map(\.title), ["Outside: left out"])
        XCTAssertEqual(bench(2).check.cards[0].picks.map(\.title), ["Scan it now", "Outside", "Open to below"])
    }

    func testTownhomeWaitsForTheSharedWalls() {
        let b = upstairs(.townhome).say("Stairs down").say("Count it as finished")
        XCTAssertEqual(b.check.stillNeeded, "Still needed: the shared walls")
        XCTAssertEqual(b.check.sharedTitle, "Tap the walls you share with a neighbor.")
        b.share { abs($0.out.x) > 0.9 }
        XCTAssertEqual(b.check.sharedTitle, "2 shared walls. Each gets half: 2.75″.")
        XCTAssertEqual(b.checkArea, "792.0")
        b.share { $0.out.x > 0.9 } // takes the mark off again
        XCTAssertEqual(b.checkArea, "799.2")
        b.share { $0.out.x > 0.9 }.place()
        XCTAssertEqual(b.net(b.top.id), 792, accuracy: 1e-6)
        XCTAssertEqual(b.top.points.compactMap { $0.scanned?.added.rawValue }.sorted(), ["full", "full", "half", "half"])
    }

    func testCondoIsInsideOnly() {
        let b = upstairs(.condo).say("Closet or wall").say("Count it as finished")
        XCTAssertEqual([b.checkArea, b.check.walls, b.check.squareFeetNote], ["754.7", "Measured inside, no wall added", "measured inside"])
    }

    // 806.4 − 8.9 × 3.5 = 775.25; the closet out to the middle of its walls and the outside: 8.6 × 5.7
    func testOpenToBelowAndNonstandardAreCutOut() {
        let b = upstairs().say("Open to below").say("Nonstandard")
        XCTAssertEqual(b.checkArea, "775.3")
        b.place()
        let open = b.doc.areas.first { $0.kind == SketchKind.openToBelow }!, low = b.doc.areas.first { $0.finish == .nonstandard }!
        XCTAssertEqual(b.net(open.id), 31.15, accuracy: 1e-6)
        XCTAssertEqual(b.net(low.id), 49.02, accuracy: 1e-6)
        XCTAssertEqual(low.name, "Closet")
        XCTAssertEqual(b.report.gla, 704 + 806.4 - 31.15 - 49.02, accuracy: 1e-6)
        XCTAssertFalse(b.doc.labels.contains { $0.kind == "Closet" })
        XCTAssertEqual(b.warnings, [])
    }

    func testOutsideIsANotch() {
        let b = upstairs().say("Outside").say("Count it as finished")
        XCTAssertEqual(b.checkArea, SketchFormat.area(806.4 - 9.3 * 3.4))
        b.place()
        XCTAssertEqual(b.top.points.count, 8)
    }

    func testDownstairsWithASpaceInTheMiddle() {
        let b = SketchBench().scan(1, .condo), c = b.check
        XCTAssertEqual(c.names, ["Living Room", "Kitchen", "Bedroom 1", "Bedroom 2", "Bath 1"])
        XCTAssertEqual(c.cards[0].detail, "About 4.8' × 4.6', next to Bedroom 1 and Bedroom 2. What is it?")
        XCTAssertEqual(c.cards[0].picks.map(\.title), ["Scan it now", "Stairs down", "Closet or wall", "Open to below"])
        // scanning the closet answers the question
        b.s.addRoom(ScannedRoom(outline: c.shape.open[0].outline.map(c.shape.raw), ceiling: 9, kind: "Closet"))
        XCTAssertEqual([b.check.cards.count, b.check.needs.count], [0, 0])
        XCTAssertEqual([b.check.subtitle, b.checkArea], ["6 rooms scanned", "737.1"])
        b.place()
        XCTAssertEqual(b.gla, "737.1")
    }

    // 28 × 28.2 around it all; the garage is 12.43 + 0.458 = 12.9 by 12.31 + 0.458 = 12.7, up to its own side of the house wall
    func testAGarageIsItsOwnArea() {
        let b = SketchBench().scan(1, .detached).say("Closet or wall")
        XCTAssertEqual(b.checkArea, "789.6")
        b.s.nameRoom(b.doc.scan!.rooms[3].id, ScannedRoom.garage)
        XCTAssertEqual([b.checkArea, b.check.squareFeetNote], [SketchFormat.area(789.6 - 163.83), "without the garage"])
        b.place()
        let g = b.doc.areas.first { $0.kind == "Garage" }!
        XCTAssertEqual(b.net(g.id), 163.83, accuracy: 1e-6)
        XCTAssertEqual(b.report.gla, 789.6 - 163.83, accuracy: 1e-6)
        XCTAssertEqual(b.doc.labels.filter { $0.kind == "Garage" }.count, 0)
        XCTAssertEqual(b.doc.labels.filter { $0.kind == "Bedroom" }.count, 1)
        XCTAssertEqual(b.warnings, [])
        // thicker walls all around: the garage goes along to the new outside, its house walls stay
        b.rewall(.detached, 9.5)
        let t = b.doc.areas.first { $0.kind == "Garage" }!
        XCTAssertEqual(b.warnings, [])
        XCTAssertEqual(t.scan?.wall, 9.5)
        // 12.43 + 0.792 = 13.2; 12.31 + 0.792 = 13.1
        XCTAssertEqual(t.size, 13.2 * 13.1, accuracy: 0.2)
    }

    // MARK: Walls of a scanned area

    func testFullHalfAndNone() {
        let b = upstairs().say("Stairs down").say("Nonstandard").place()
        b.pickTop { $0.out.x > 0.9 }
        XCTAssertEqual([b.s.addedText, b.s.scannedWall?.wall.added.title], ["5.5″", "Full"])
        b.s.setAdded(.half) // 22.2
        XCTAssertEqual(b.top.size, 22.2 * 36, accuracy: 1e-6)
        XCTAssertEqual(b.s.addedText, "2.75″")
        XCTAssertEqual(b.warnings, [])
        // the closet lies against that wall, so it goes along: 8.4 × 5.7
        XCTAssertEqual(b.net(b.doc.areas.first { $0.finish == .nonstandard }!.id), 47.88, accuracy: 1e-6)
        b.s.setAdded(.none)
        XCTAssertEqual(b.top.size, 792, accuracy: 1e-6)
        XCTAssertEqual(b.s.addedText, "None")
        b.s.setAdded(.full)
        XCTAssertEqual(b.top.size, 806.4, accuracy: 1e-6)
        for _ in 0..<3 { b.s.undo() }
        XCTAssertEqual(b.top.size, 806.4, accuracy: 1e-6)
    }

    func testTapeAgainstScan() {
        let b = upstairs().say("Stairs down").say("Nonstandard").place()
        b.pickTop { $0.out.y < -0.9 }
        b.type(22); b.s.enter()
        XCTAssertEqual(b.s.tapeWords?.title, "Tape 22' · Scan 22.4'")
        XCTAssertEqual(b.s.tapeWords?.detail, "Your tape is 0.4' shorter than the scan.")
        XCTAssertEqual(b.s.tapeWords?.keep, "Keep scan")
        XCTAssertEqual(b.top.size, 806.4, accuracy: 1e-6)
        b.s.keepScan()
        XCTAssertNil(b.s.tapeWords)
        b.type(22); b.s.enter(); b.s.useTape()
        XCTAssertEqual(b.top.size, 792, accuracy: 1e-6)
        XCTAssertEqual(b.top.points.count, 4)
        XCTAssertFalse(b.doc.layer.chain.isOpen)
        XCTAssertEqual(b.s.scanSaid, "Taped. The scan said 22.4'.")
        XCTAssertEqual(b.warnings, [])
        b.s.nudge(0.1)
        XCTAssertEqual(b.top.size, 22.1 * 36, accuracy: 1e-6)
        b.type(22.4); b.s.enter()
        XCTAssertEqual([b.s.tapeWords?.detail, b.s.tapeWords?.keep], ["Your tape is the same.", "Keep 22.1'"])
        b.s.keepScan()
        // thicker walls keep the correction: 22.1 + 0.333 = 22.4 or 22.5 by 36.3
        b.rewall(.detached, 7.5)
        XCTAssertEqual(b.top.size, 22.45 * 36.3, accuracy: 4)
        XCTAssertEqual(b.top.scan?.title, "Scanned, 7.5″ walls")
    }

    func testThePageSaysHowItWasMeasured() {
        XCTAssertEqual(SketchDoc().sourceNotes, [])
        let b = upstairs().say("Stairs down").say("Nonstandard").place()
        // the taped floor below, and everything that came out of the scan
        XCTAssertEqual(b.doc.sourceNotes.count, 2)
        XCTAssertTrue(b.doc.sourceNotes[0].hasPrefix("Hand-measured (exterior tape): "), b.doc.sourceNotes[0])
        XCTAssertTrue(b.doc.sourceNotes[1].hasPrefix("Scanned from the inside with an iPhone (LiDAR), plus 5.5″ outside walls: "), b.doc.sourceNotes[1])
        b.pickTop { $0.out.y < -0.9 }
        b.type(22); b.s.enter(); b.s.useTape()
        XCTAssertEqual(b.doc.sourceNotes.last, "1 wall of the scan was set by tape.")
        let c = SketchBench().scan(1, .condo).say("Closet or wall").place()
        XCTAssertEqual(c.doc.sourceNotes, ["Scanned from the inside with an iPhone (LiDAR), no wall added."])
        let plain = "Scanned from the inside with an iPhone (LiDAR), plus 5.5″ outside walls."
        XCTAssertEqual(SketchBench().scan(1, .detached).say("Closet or wall").place().doc.sourceNotes, [plain])
        XCTAssertEqual(SketchBench().scan(1, .townhome).say("Closet or wall").share { $0.out.x > 0.9 }.place().doc.sourceNotes, [plain, "A wall shared with a neighbor got half of that."])
    }

    /// Names on the check page stay inside their room: smaller, on two lines, or not at all.
    func testNamesFitTheirRoom() {
        XCTAssertEqual(ScanPlan.fit("Bedroom 1", width: 80, height: 60).lines, ["Bedroom 1"])
        XCTAssertEqual(ScanPlan.fit("Bedroom 1", width: 80, height: 60).font, 11)
        // 9 letters on 45 points: 41 / (9 × 0.58) = 7.9; "Bedroom" alone: 41 / (7 × 0.58) = 10.1
        XCTAssertEqual(ScanPlan.fit("Bedroom 1", width: 45, height: 60).lines, ["Bedroom", "1"])
        XCTAssertEqual(ScanPlan.fit("Bedroom 1", width: 45, height: 60).font, 10.1, accuracy: 0.01)
        XCTAssertEqual(ScanPlan.fit("Closet", width: 20, height: 60).lines, [])
        let b = SketchBench().scan(1, .detached)
        b.s.addRoom(ScannedRoom(outline: [SketchPoint(45, 0), SketchPoint(65, 0), SketchPoint(65, 21), SketchPoint(45, 21)], ceiling: 9, kind: "Garage"))
        let g = ScanPlan.scale(b.check, CGSize(width: 366, height: 304), 26)!
        for t in ScanPlan.tags(b.check, g) where t.room != nil {
            let x = b.check.shape.rooms[t.room!].map(\.x), wide = (x.max()! - x.min()!) * g.perFoot
            XCTAssertLessThanOrEqual(Double(t.lines.map(\.count).max() ?? 0) * 0.58 * t.font, wide - 3.9, t.title)
        }
    }

    /// The garage stands 5.5′ from the bonus room: the bonus room's 15.5′ must not be printed inside the garage.
    func testALengthIsNeverPrintedInAnotherArea() {
        let b = SketchBench().scan(1, .detached)
        b.s.addRoom(ScannedRoom(outline: [SketchPoint(45, 0), SketchPoint(65, 0), SketchPoint(65, 21), SketchPoint(45, 21)], ceiling: 9, kind: "Garage"))
        b.s.addRoom(ScannedRoom(outline: [SketchPoint(27.44, 0), SketchPoint(39, 0), SketchPoint(39, 14.6), SketchPoint(27.44, 14.6)], ceiling: 9, lowest: 5.2, kind: "Bonus Room"))
        // the corner behind the bonus room has the house, the bonus room and the garage around it
        XCTAssertEqual(b.check.cards.map(\.title), ["A space nobody scanned", "Nothing scanned here", "Bonus Room has a ceiling from 5.2' to 9'"])
        b.say("Closet or wall").say("Outside").say("Nonstandard").place()
        let garage = b.doc.areas.first { $0.scope == .garage }!, g = b.s.scale()
        let inside = b.scene.dimensions.filter { SketchGeometry.inside(g.feet(CGPoint(x: $0.box.x, y: $0.box.y)), garage.points) }.map(\.text)
        XCTAssertFalse(inside.contains("15.5'"), "\(inside)")
        XCTAssertTrue(b.dims.contains("15.5'"))
    }

    /// The closet scanned a second time.
    func testTheCheckPageSaysWhichRoomsOverlap() {
        let b = SketchBench().scan(1, .detached)
        XCTAssertEqual(b.check.overlaps, [])
        b.s.addRoom(ScannedRoom(outline: [SketchPoint(1, 1), SketchPoint(6, 1), SketchPoint(6, 5), SketchPoint(1, 5)], ceiling: 9, kind: "Den"))
        XCTAssertEqual(b.check.overlaps, ["Living Room and Den overlap by 20.0 sq ft"])
        // each name opens its own room, also the one lying inside another
        let g = ScanPlan.scale(b.check, CGSize(width: 366, height: 304), 26)!
        for t in ScanPlan.tags(b.check, g) where t.room != nil {
            guard case let .room(i)? = ScanPlan.spot(at: t.at, b.check, g) else { XCTFail(t.title); continue }
            XCTAssertEqual(i, t.room, t.title)
        }
        // it warns, and stops nothing
        XCTAssertEqual(b.check.needs, ["1 answer"])
    }

    /// "Scan again" puts the new measurements in the place of the old ones.
    func testScanningARoomAgainReplacesIt() {
        let b = SketchBench().scan(1, .detached), old = b.doc.scan!.rooms
        let was = b.check.squareFeet
        var again = old[1]
        again.id = UUID()
        again.ceiling = 9.5
        b.s.replaceRoom(old[1].id, with: again)
        XCTAssertEqual(b.doc.scan!.rooms.map(\.id), old.map(\.id))
        XCTAssertEqual(b.doc.scan!.rooms[1].ceiling, 9.5)
        XCTAssertEqual(b.check.squareFeet, was, accuracy: 0.001)
        XCTAssertEqual(b.check.overlaps, [])
    }

    func testAllWallsAtOnce() {
        let b = upstairs().say("Stairs down").say("Count it as finished").place()
        XCTAssertEqual(b.top.scan?.title, "Scanned, 5.5″ walls")
        b.rewall(.detached, 7.5) // 21.52 + 1.25 = 22.77, 35.08 + 1.25 = 36.33
        XCTAssertEqual(b.top.size, 22.8 * 36.3, accuracy: 1e-6)
        b.s.selectedSide = .init(area: b.top.id, wall: 0)
        XCTAssertEqual(b.s.scanSaid, "") // thicker walls are not a tape
        b.rewall(.condo, 0)
        XCTAssertEqual(b.top.size, 21.5 * 35.1, accuracy: 1e-6)
        XCTAssertEqual(b.top.scan?.title, "Scanned, no wall added")
        b.rewall(.detached, 5.5)
        XCTAssertEqual(b.top.size, 806.4, accuracy: 1e-6)
    }

    /// Every answer, every kind of home, every thickness: changing the walls in the sketch is the same as scanning again.
    func testNewWallsGiveWhatAFreshScanWould() {
        func run(_ answer: String, _ home: HomeKind, _ wall: Double) -> SketchBench {
            let b = upstairs(home, wall).say(answer).say("Nonstandard")
            if home == .townhome { b.share { abs($0.out.x) > 0.9 && ($0.a.x < 1 || $0.a.x > 21) } }
            return b.place()
        }
        for answer in ["Stairs down", "Outside", "Open to below"] {
            for from in [(HomeKind.detached, 5.5), (.condo, 0), (.detached, 9.5), (.townhome, 7.5)] {
                for to in [(HomeKind.detached, 5.5), (.detached, 7.5), (.condo, 0), (.detached, 6.3), (.detached, 12)] {
                    let a = run(answer, from.0, from.1), b = run(answer, to.0, to.1)
                    a.rewall(to.0, to.1)
                    XCTAssertEqual(a.sides, b.sides, "\(answer), \(from) to \(to)")
                    XCTAssertEqual(a.warnings, [])
                    // the other areas of the scan, too
                    for (p, q) in zip(a.doc.areas, b.doc.areas) { XCTAssertEqual(p.size, q.size, accuracy: 0.9, "\(answer), \(from) to \(to), \(p.name)") }
                }
            }
        }
    }

    /// A garage side that only happens to be in line with an outside wall of the house is inside, and stays where it is.
    /// Living 24.5 × 8.5, garage 19.5 × 19.1 above it with 0.4 ft of wall between them.
    func testThickerWallsLeaveTheGarageItsOwnSide() {
        func placed(_ wall: Double) -> SketchBench {
            let b = SketchBench()
            b.s.use(.init(purpose: .start, level: 1, home: .detached, wall: wall))
            b.s.addRoom(ScannedRoom(outline: SketchDoc.points([[0, 0], [24.5, 0], [24.5, 8.5], [0, 8.5]]), ceiling: 8, kind: "Living Room"))
            b.s.addRoom(ScannedRoom(outline: SketchDoc.points([[0, 8.9], [19.5, 8.9], [19.5, 28], [0, 28]]), ceiling: 8, kind: ScannedRoom.garage))
            return b.place()
        }
        func garage(_ b: SketchBench) -> Double { b.doc.areas.first { $0.scope == .garage }!.size }
        // 5.5″ is 0.4583 ft. Its side: 8.9 + 0.4583 = 9.4. The house's wall next to it: 8.5 + 2 × 0.4583 = 9.4 as well.
        let b = placed(5.5)
        // 9.5″ is 0.7917 ft. Wide 19.5 + 2 × 0.7917 = 21.1; from 8.9 + 0.7917 = 9.7 up to 28 + 2 × 0.7917 = 29.6: 21.1 × 19.9
        near(garage(placed(9.5)), 419.89)
        b.rewall(.detached, 9.5)
        near(garage(b), 419.89)
        near(b.report.gla, placed(9.5).report.gla)
    }

    // MARK: Stopping, undo, other things on the floor

    func testAnUnfinishedScanWaitsWithTheJob() throws {
        let b = upstairs(.townhome, 5.5)
        b.s.dropRoom(b.doc.scan!.rooms[6].id)
        XCTAssertEqual(b.report.warnings.map(\.detail), ["6 rooms saved. It is in no total yet."])
        XCTAssertEqual(b.gla, "704.0")
        // it survives the file
        let back = try JSONDecoder().decode(SketchDoc.self, from: JSONEncoder().encode(b.doc))
        XCTAssertEqual(back, b.doc)
        XCTAssertEqual(back.scan?.rooms.count, 6)
        // drawing something and taking it back does not touch it
        b.s.setMode(.draw)
        b.wall(5, right)
        b.s.dropRoom(b.doc.scan!.rooms[5].id)
        b.s.undo()
        XCTAssertEqual(b.doc.scan?.rooms.count, 5)
        b.s.dropScan()
        XCTAssertNil(b.doc.scan)
        XCTAssertFalse(Job(sketch: upstairs().doc).isBlank)
    }

    /// The app is closed on the page that asks for the label: the room is still there, and in no total.
    func testARoomWithoutALabelYetIsInTheFile() throws {
        let b = SketchBench()
        b.scan(1, .detached, rooms: 1)
        let rooms = SampleHouse.rooms(level: 1)
        b.s.holdRoom(rooms[1])
        let back = try JobFolder.job(from: JobFolder.data(of: Job(sketch: b.doc))).sketch!
        XCTAssertEqual(back.scan?.unnamed, UnnamedRoom(room: rooms[1]))
        XCTAssertEqual(back.scan?.roomCount, "1 room")
        XCTAssertEqual(b.report.warnings.map(\.detail), ["1 room saved, one more needs a label. It is in no total yet."])
        b.s.addRoom(rooms[1])
        XCTAssertNil(b.doc.scan?.unnamed)
        XCTAssertEqual(b.doc.scan?.rooms.count, 2)
        // scanned again: it takes the place of the old one
        let first = b.doc.scan!.rooms[0].id
        b.s.holdRoom(rooms[2], replacing: first)
        b.s.replaceRoom(first, with: rooms[2])
        XCTAssertNil(b.doc.scan?.unnamed)
        XCTAssertEqual(b.doc.scan?.rooms.map(\.squareFeet), [rooms[2].squareFeet, rooms[1].squareFeet])
    }

    func testUndoBringsTheScanBack() {
        let b = SketchBench().scan(1, .condo).say("Closet or wall").place()
        b.s.undo(); b.s.undo()
        XCTAssertTrue(b.doc.areas.isEmpty)
        XCTAssertEqual(b.warnings, ["The scan of Level 1 isn’t finished"])
        b.s.redo()
        XCTAssertNil(b.doc.scan)
        XCTAssertEqual(b.doc.areas.count, 1)
        // an answer taken back after an undo: the old way forward is gone
        b.s.undo()
        b.s.answer(b.check.said[0].undo, b.check)
        XCTAssertFalse(b.s.canRedo)
        XCTAssertEqual(b.check.needs, ["1 answer"])
    }

    func testNextToWhatIsThere() {
        let b = SketchBench(SketchDoc.sample).scan(1, .condo).say("Closet or wall").place()
        XCTAssertEqual(b.top.points.map(\.x).min(), 44)
        XCTAssertEqual(b.top.points.map(\.y).min(), 0)
    }

    func testUpstairsIsTurnedToFit() {
        // the same floor, scanned with the phone facing another way at the start
        let b = upstairs()
        b.s.changeScan { s in for i in s.rooms.indices { s.rooms[i].outline = s.rooms[i].outline.map { SketchPoint(-$0.y, $0.x) } } }
        b.say("Stairs down").say("Count it as finished").s.placeScan()
        b.s.saveAnswer()
        XCTAssertEqual(b.s.toast, "Placed over Level 1 and turned to fit it. Drag it to line it up.")
        XCTAssertEqual([b.top.points.map(\.x).max(), b.top.points.map(\.y).max()], [22.4, 36])
        XCTAssertTrue(b.doc.labels.allSatisfy { SketchGeometry.inside($0.point, b.top.points) })
    }

    func testRoomsThatDontTouchAreNotLost() {
        let b = SketchBench().scan(1, .detached, rooms: 2)
        b.s.addRoom(ScannedRoom(outline: SketchDoc.points([[40, 0], [60, 0], [60, 20], [40, 20]]), ceiling: 9, kind: "Garage"))
        XCTAssertEqual(b.check.apart, ["Garage"])
        b.s.addRoom(ScannedRoom(outline: SketchDoc.points([[80, 0], [90, 0], [90, 10], [80, 10]]), ceiling: 8, kind: "Bedroom"))
        XCTAssertEqual(b.check.apart, ["Bedroom 1", "Garage"]) // a garage comes last
        // 28 × 15.5, 10.9 × 10.9; the garage 20.9 × 20.9 is not part of it
        XCTAssertEqual(b.check.squareFeet, 28 * 15.5 + 10.9 * 10.9, accuracy: 1.5)
        b.place()
        XCTAssertEqual(b.doc.areas.map(\.kind), ["", "", "Garage"])
        XCTAssertEqual(b.doc.areas.map { $0.scope == nil }, [false, true, false])
        XCTAssertEqual(b.warnings.count, 1) // the bedroom on its own still needs a type
    }

    func testNames() {
        func room(_ saw: Set<Sighting>, _ w: Double = 12, _ called: String? = nil) -> ScannedRoom {
            ScannedRoom(outline: SketchDoc.points([[0, 0], [w, 0], [w, 10], [0, 10]]), ceiling: 8, saw: saw, called: called)
        }
        XCTAssertEqual([room([.toilet, .tub]), room([.toilet]), room([.stove, .refrigerator]), room([.bed, .tv]), room([.sofa, .tv]), room([], 4), room([], 20), room([], 12, "Dining Room")].map(\.guess.kind),
                       ["Full Bath", "Half Bath", "Kitchen", "Bedroom", "Living Room", "Closet", "", "Dining Room"])
        XCTAssertEqual(room([.stove, .refrigerator]).guess.why, "It saw a stove and a refrigerator.")
        XCTAssertEqual(room([.stove]).guess.why, "It saw a stove.")
        XCTAssertEqual(room([.bed]).labelChoices(all: false, own: [], picked: "Bedroom"), ["Bedroom", "Bonus Room", "Office", "No label"])
        XCTAssertEqual(room([.bed]).labelChoices(all: true, own: ["Casita"], picked: "").suffix(2), ["Garage", "No label"])
    }

    /// The bath of the made-up house was not scanned up to the ceiling: its walls end at 6.2 ft. Nothing is asked, it counts like
    /// any room, and the check page says it in one line.
    func testACeilingThatWasNotScannedAsksNothing() throws {
        let b = SketchBench().scan(1, .condo).say("Closet or wall")
        XCTAssertEqual(b.doc.scan!.rooms[4].ceilingSeen, false)
        XCTAssertEqual([b.check.cards.count, b.check.needs.count], [0, 0])
        XCTAssertEqual(b.check.noCeiling, "Ceiling not scanned in Bath 1: the height was not checked there.")
        let size = b.checkArea
        // had its top been seen, the same 6.2 ft would be a low ceiling and asked about; the area is the same either way
        b.s.changeScan { $0.rooms[4].ceilingSeen = nil }
        XCTAssertEqual(b.check.cards.map(\.title), ["Bath 1 has a 6.2' ceiling"])
        XCTAssertEqual([b.check.noCeiling, b.checkArea], ["", size])
        b.s.changeScan { $0.rooms[4].ceilingSeen = false }

        // an app from before would take it for a low ceiling, so it must not open the file; the room comes back as it was
        let job = Job(address: "1 A St", sketch: b.doc)
        XCTAssertTrue(String(decoding: try JobFolder.data(of: job), as: UTF8.self).contains("\"format\" : 3"))
        XCTAssertEqual(try JobFolder.job(from: JobFolder.data(of: job)).sketch?.scan?.rooms[4].ceilingSeen, false)

        b.place()
        XCTAssertEqual(b.doc.areas.filter { $0.finish == .nonstandard }.count, 0)
        XCTAssertTrue(b.doc.labels.contains { $0.kind == "Full Bath" })
        XCTAssertEqual(b.gla, size)
        // once it is in the sketch nothing of the scan's rooms is kept, and the file is an ordinary one again
        XCTAssertTrue(String(decoding: try JobFolder.data(of: Job(address: "1 A St", sketch: b.doc)), as: UTF8.self).contains("\"format\" : 1"))
    }

    /// One sentence, however many rooms. A garage is no living area, so its ceiling is nobody's question.
    func testTheLineAboutCeilingsThatWereNotScanned() {
        let b = SketchBench().scan(1, .condo).say("Closet or wall")
        b.s.changeScan { $0.rooms[2].ceilingSeen = false }
        XCTAssertEqual(b.check.noCeiling, "Ceiling not scanned in Bedroom 1 and Bath 1: the height was not checked there.")
        b.s.changeScan { s in for i in s.rooms.indices { s.rooms[i].ceilingSeen = false } }
        XCTAssertEqual(b.check.noCeiling, "Ceiling not scanned in any room: the height was not checked there.")
        b.s.changeScan { s in for i in s.rooms.indices { s.rooms[i].ceilingSeen = nil }; s.rooms[0].kind = ScannedRoom.garage; s.rooms[0].ceilingSeen = false }
        XCTAssertEqual(b.check.noCeiling, "")
    }

    // The question says the height that was measured, not 7'.
    func testACeilingJustUnderSevenFeetIsAskedOnTheCheckPage() {
        let b = SketchBench().scan(1, .condo).say("Closet or wall")
        b.s.changeScan { $0.rooms[2].ceiling = 6.96 }
        XCTAssertEqual(b.check.cards.map(\.title), ["Bedroom 1 has a 6.96' ceiling"])
        b.say("Count it as finished")
        XCTAssertEqual(b.check.said.map(\.title).last, "Bedroom 1, 6.96' ceiling: finished")
        XCTAssertTrue(b.check.needs.isEmpty)
        b.s.changeScan { $0.rooms[2].ceiling = 7 }
        XCTAssertTrue(b.check.cards.isEmpty)
    }

    func testASlopedCeilingIsAsked() {
        let b = SketchBench().scan(1, .condo).say("Closet or wall")
        b.s.changeScan { $0.rooms[2].lowest = 5.2 }
        XCTAssertEqual(b.check.cards.map(\.title), ["Bedroom 1 has a ceiling from 5.2' to 9'"])
        b.say("Nonstandard").place()
        XCTAssertEqual(b.doc.areas.filter { $0.finish == .nonstandard }.map(\.name), ["Bedroom"])
    }
}
