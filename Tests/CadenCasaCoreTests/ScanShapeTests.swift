import XCTest
@testable import CadenCasaCore

/// The outline of a scanned floor. Every expected number was worked out by hand from the inside faces in `SampleHouse`.
final class ScanShapeTests: XCTestCase {
    typealias P = SketchPoint

    static func scan(_ level: Int, _ home: HomeKind = .detached, _ wall: Double = 5.5, _ answer: GapAnswer.Answer? = nil, rooms: Int? = nil) -> LevelScan {
        let spot = level == 1 ? P(15.2, 17.3) : P(17, 16.2)
        return LevelScan(level: level, home: home, wall: wall, rooms: Array(SampleHouse.rooms(level: level).prefix(rooms ?? 99)),
                         answers: answer.map { [GapAnswer(spot: spot, answer: $0)] } ?? [])
    }

    static func share(_ scan: inout LevelScan, _ test: (ScanShape.Wall) -> Bool) {
        let s = ScanShape(scan)!
        for w in s.parts.flatMap(\.walls) where test(w) { scan.shared.append(s.sharedWall(w)) }
    }

    private func sides(_ s: ScanShape) -> [String] { Set(SketchGeometry.walls(s.parts[0].corners).map { SketchFormat.length(SketchGeometry.dist($0.a, $0.b)) }).sorted() }

    // 21.52 + 2 × 5.5/12 = 22.437 → 22.4; 35.08 + 0.917 = 35.997 → 36.0
    func testDetachedGetsTheFullWallAllAround() {
        let s = ScanShape(Self.scan(2, .detached, 5.5, .stairs))!
        XCTAssertEqual(s.parts.count, 1)
        XCTAssertEqual(s.parts[0].corners.count, 4)
        XCTAssertEqual(sides(s), ["22.4'", "36'"])
        XCTAssertEqual(s.squareFeet, 806.4, accuracy: 1e-6)
        XCTAssertTrue(s.open.isEmpty)
        XCTAssertEqual(s.parts[0].rooms.count, 7)
    }

    // 21.52 → 21.5; 35.08 → 35.1
    func testCondoIsMeasuredInside() {
        let s = ScanShape(Self.scan(2, .condo, 0, .closet))!
        XCTAssertEqual(sides(s), ["21.5'", "35.1'"])
        XCTAssertEqual(s.squareFeet, 754.65, accuracy: 1e-6)
    }

    // one shared: 21.52 + 0.458 + 0.229 = 22.207 → 22.2; both: 21.52 + 0.458 = 21.978 → 22.0
    func testTownhomeGetsHalfOfASharedWall() {
        var one = Self.scan(2, .townhome, 5.5, .stairs), both = one
        Self.share(&one) { $0.out.x < -0.9 }
        Self.share(&both) { abs($0.out.x) > 0.9 }
        XCTAssertEqual(ScanShape(one)!.squareFeet, 22.2 * 36, accuracy: 1e-6)
        XCTAssertEqual(ScanShape(both)!.squareFeet, 792, accuracy: 1e-6)
        XCTAssertEqual(ScanShape(both)!.parts[0].walls.map(\.added.rawValue).sorted(), ["full", "full", "half", "half"])
        // the same scan as a detached house: the marks are kept, but nothing is halved
        both.home = .detached
        XCTAssertEqual(ScanShape(both)!.squareFeet, 806.4, accuracy: 1e-6)
    }

    // the hole is 8.9 × 3.5 between its own walls: x 12.61…21.52 (no room right of it), y 14.42…17.92
    func testASpaceNobodyScannedIsPointedOut() {
        let s = ScanShape(Self.scan(2))!
        XCTAssertEqual(s.open.count, 1)
        let g = s.open[0]
        XCTAssertEqual(SketchFormat.length(g.width), "8.9'")
        XCTAssertEqual(SketchFormat.length(g.height), "3.5'")
        XCTAssertTrue(g.isAtEdge)
        XCTAssertEqual(Array(g.beside.prefix(2)), [4, 1])
        // x 12.83…17.62 without walls, y 15…19.62
        let t = ScanShape(Self.scan(1))!
        XCTAssertEqual(t.open.count, 1)
        XCTAssertEqual([t.open[0].width, t.open[0].height].map(SketchFormat.length), ["4.8'", "4.6'"])
        XCTAssertFalse(t.open[0].isAtEdge)
        XCTAssertEqual(Set(t.open[0].beside.prefix(2)), [2, 3])
    }

    // the notch: 8.91 + 0.40 wide (12.21…21.52) → 9.3; 14.02…18.32 = 4.30 less a wall on each side (0.917) → 3.4
    func testOutsideIsLeftOut() {
        let s = ScanShape(Self.scan(2, .detached, 5.5, .outside))!
        XCTAssertEqual(s.parts[0].corners.count, 8)
        XCTAssertEqual(s.squareFeet, 806.4 - 9.3 * 3.4, accuracy: 1e-6)
        XCTAssertTrue(s.open.isEmpty)
    }

    func testLevelOne() {
        XCTAssertEqual(ScanShape(Self.scan(1, .condo, 0, .closet))!.squareFeet, 27 * 27.3, accuracy: 1e-6)
        XCTAssertEqual(ScanShape(Self.scan(1, .detached, 5.5, .closet))!.squareFeet, 28 * 28.2, accuracy: 1e-6)
        // 27.04 + 1.333 = 28.373 → 28.4; 27.31 + 1.333 = 28.643 → 28.6
        XCTAssertEqual(ScanShape(Self.scan(1, .detached, 8, .closet))!.squareFeet, 28.4 * 28.6, accuracy: 1e-6)
        // a space with rooms all around it can't be outside: the answer is not taken
        XCTAssertEqual(ScanShape(Self.scan(1, .detached, 5.5, .outside))!.open.count, 1)
    }

    func testStoppingAfterAnyRoomGivesOneClosedOutline() {
        for level in [1, 2] {
            for home in HomeKind.allCases {
                for n in 1...SampleHouse.rooms(level: level).count {
                    let scan = Self.scan(level, home, home == .condo ? 0 : 5.5, rooms: n), s = ScanShape(scan)!
                    XCTAssertEqual(s.parts.count, 1)
                    let pts = s.parts[0].corners
                    XCTAssertFalse(SketchGeometry.selfCrosses(pts, closed: true))
                    XCTAssertGreaterThan(s.squareFeet, 0)
                    for v in pts.flatMap({ [$0.x, $0.y] }) { XCTAssertEqual(v * 10, (v * 10).rounded(), accuracy: 1e-6) }
                    for i in scan.rooms.indices { XCTAssertTrue(SketchGeometry.inside(s.middle(i), pts)) }
                }
            }
        }
    }

    /// The phone is never held square to the house, and the scanner's walls wobble by an inch. The numbers must not move.
    func testACrookedScanGivesTheSameHouse() {
        for (level, home, wall, answer, area) in [(2, HomeKind.detached, 5.5, GapAnswer.Answer.stairs, 806.4), (1, .condo, 0, .closet, 737.1)] {
            for turn in [-37.0, -12, 3.3, 30] {
                var scan = Self.scan(level, home, wall, answer)
                func put(_ p: P) -> P { let q = ScanSquare.turned(p, turn); return P(q.x + 40, q.y - 12) }
                scan.rooms = scan.rooms.map { var r = $0; r.outline = r.outline.map(put); return r }
                scan.answers = scan.answers.map { GapAnswer(spot: put($0.spot), answer: $0.answer) }
                let s = ScanShape(scan)!
                XCTAssertEqual(s.squareFeet, area, accuracy: 1e-6, "turned \(turn)")
                XCTAssertEqual(s.turn, turn, accuracy: 0.01)
            }
        }
    }

    private func room(_ y: Double, kind: String = "Bedroom", turn: Double = 0) -> ScannedRoom {
        ScannedRoom(outline: [P(0, y), P(10, y), P(10, y + 10), P(0, y + 10)].map { ScanSquare.turned($0, turn) }, ceiling: 8, kind: kind)
    }

    // Two 10 × 10 rooms that don't touch, with 12 in walls, their left walls on one line. Only the wall that was marked is
    // shared: 11.5 × 12 + 12 × 12 = 282. Both: 2 × 138 = 276. And the mark comes off the wall it was put on, not off the other.
    func testASharedWallIsOneWallNotEveryWallOnItsLine() throws {
        for angle in [0.0, 27] {
            var s = Sketcher(doc: SketchDoc())
            s.doc.scan = LevelScan(level: 1, home: .townhome, wall: 12, rooms: [room(0, turn: angle), room(20, turn: angle)])
            let shape = try XCTUnwrap(ScanShape(s.doc.scan!))
            let walls = shape.parts.compactMap { $0.walls.first { $0.out.x < -0.99 } }
            XCTAssertEqual(walls.count, 2)
            guard walls.count == 2 else { return }
            XCTAssertEqual(shape.squareFeet, 288, accuracy: 1e-6)
            s.toggleShared(walls[0], shape)
            XCTAssertEqual(ScanShape(s.doc.scan!)!.squareFeet, 282, accuracy: 1e-6, "\(angle)")
            XCTAssertEqual(ScanShape(s.doc.scan!)!.parts.map { $0.walls.filter { $0.added == .half }.count }, [1, 0])
            s.toggleShared(walls[1], shape)
            XCTAssertEqual(ScanShape(s.doc.scan!)!.squareFeet, 276, accuracy: 1e-6, "\(angle)")
            s.toggleShared(walls[0], shape)
            XCTAssertEqual(s.doc.scan?.shared, [shape.sharedWall(walls[1])])
            XCTAssertEqual(ScanShape(s.doc.scan!)!.squareFeet, 282, accuracy: 1e-6, "\(angle)")
        }
    }

    // Two garages that stand apart, scanned with nothing else: both go in the sketch, 2 × 12 × 12 = 288 sq ft, none of it GLA.
    func testTwoGaragesAndNothingElseArePlaced() throws {
        var s = Sketcher(doc: SketchDoc())
        s.doc.scan = LevelScan(level: 1, home: .detached, wall: 12, rooms: [room(0, kind: ScannedRoom.garage), room(20, kind: ScannedRoom.garage)])
        s.placeScan()
        XCTAssertNil(s.doc.scan)
        XCTAssertEqual(s.doc.areas.map(\.scope), [.garage, .garage])
        XCTAssertEqual(s.doc.areas.map { abs(SketchGeometry.signedArea($0.points)) }, [144, 144])
        XCTAssertEqual(s.selectedArea, s.doc.areas.first?.id)
        XCTAssertNil(s.question)
    }
}

/// Rooms that are not neat rectangles, and scans that are not neat either.
final class ScanRoughTests: XCTestCase {
    typealias P = SketchPoint
    typealias G = SketchGeometry

    private func points(_ p: [[Double]]) -> [P] { p.map { P($0[0], $0[1]) } }
    private func room(_ p: [[Double]], _ ceiling: Double = 8, _ kind: String = "Bedroom") -> ScannedRoom { ScannedRoom(outline: points(p), ceiling: ceiling, kind: kind) }
    private func box(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> [[Double]] { [[x0, y0], [x1, y0], [x1, y1], [x0, y1]] }
    private func shape(_ rooms: [ScannedRoom], _ home: HomeKind = .condo, _ wall: Double = 0) -> ScanShape { ScanShape(LevelScan(level: 1, home: home, wall: wall, rooms: rooms))! }

    // a 2" step, a wall that leans 2°, and a little cut-off corner: none of it is the house's
    func testRoomsOnTopOfEachOtherArePointedOut() {
        // 10 × 10 at 0 and at 6: both hold the 4 × 10 in the middle = 40, and the floor is 16 × 10 = 160
        let s = shape([room(box(0, 0, 10, 10)), room(box(6, 0, 16, 10))])
        XCTAssertEqual(s.overlaps.map(\.squareFeet), [40])
        XCTAssertEqual(s.overlaps.map { [$0.a, $0.b] }, [[0, 1]])
        XCTAssertEqual(abs(SketchGeometry.signedArea(s.parts[0].corners)), 160, accuracy: 0.01)
        // the same room twice: all of its 100
        XCTAssertEqual(shape([room(box(0, 0, 10, 10)), room(box(0, 0, 10, 10))]).overlaps.map(\.squareFeet), [100])
        // a closet 5 × 4 that was scanned as part of the bedroom too
        XCTAssertEqual(shape([room(box(0, 0, 10, 10)), room(box(0, 0, 5, 4))]).overlaps.map(\.squareFeet), [20])
        // a wall between them, or a corner 0.2 × 10 = 2 in: fine
        XCTAssertTrue(shape([room(box(0, 0, 10, 10)), room(box(10.4, 0, 20, 10))]).overlaps.isEmpty)
        XCTAssertTrue(shape([room(box(0, 0, 10, 10)), room(box(9.8, 0, 20, 10))]).overlaps.isEmpty)
        for level in [1, 2] { XCTAssertTrue(ScanShape(ScanShapeTests.scan(level))!.overlaps.isEmpty) }
    }

    func testSmallStepsAreStraightened() {
        let s = shape([room([[0, 0], [9.9, 0.12], [10.02, 0.2], [10.05, 6], [10.2, 6], [10.2, 12.02], [0.1, 11.95]])])
        XCTAssertEqual(s.parts[0].corners.count, 4)
        XCTAssertEqual(s.squareFeet, 10.1 * 11.9, accuracy: 1.2)
    }

    // a real 1 ft step stays: 12 × 10 and 6 × 1 on top
    func testRealStepsStay() {
        let s = shape([room([[0, 0], [12, 0], [12, 10], [6, 10], [6, 11], [0, 11]])])
        XCTAssertEqual(s.parts[0].corners.count, 6)
        XCTAssertEqual(s.squareFeet, 126, accuracy: 1e-6)
    }

    // a bay: 3 × 3 cut off at 45°. Inside 12 × 10 − 4.5 = 115.5. With 6" walls 13 × 11, and the cut corner is
    // 3 + 1 − 0.5·√2 = 3.2929 → 3.3 on each side
    func testAnAngledWall() {
        let bay = [[0.0, 0.0], [12, 0], [12, 7], [9, 10], [0, 10]]
        XCTAssertEqual(shape([room(bay)]).squareFeet, 115.5, accuracy: 1e-6)
        let s = shape([room(bay)], .detached, 6)
        XCTAssertEqual(s.parts[0].corners.count, 5)
        XCTAssertEqual(s.squareFeet, 13 * 11 - 3.3 * 3.3 / 2, accuracy: 1e-6)
        // the added wall is measured straight across the angled wall, before the corners are rounded
        for w in s.parts[0].walls { XCTAssertEqual(w.feet, 0.5) }
        let slant = G.walls(s.parts[0].exact).first { abs($0.a.x - $0.b.x) > 1e-6 && abs($0.a.y - $0.b.y) > 1e-6 }!
        XCTAssertEqual(G.distSeg(P(10.5, 8.5), slant.a, slant.b), 0.5, accuracy: 1e-6)
    }

    // changing the walls of an area with an angled wall is a fresh scan too
    func testAnAngledWallKeepsItsInsideFace() {
        let bay = [[0.0, 0.0], [12.13, 0], [12.13, 7.06], [9.02, 10.17], [0, 10.17]]
        for (from, to) in [(5.5, 9.5), (9.5, 5.5), (6, 7.5), (7.5, 12)] {
            func placed(_ w: Double) -> Sketcher {
                var s = Sketcher()
                var u = s.newScan
                u.home = .detached
                u.wall = w
                s.use(u)
                s.addRoom(room(bay))
                s.placeScan()
                s.saveAnswer()
                return s
            }
            var a = placed(from)
            let b = placed(to), id = a.doc.areas[0].id
            var u = a.wallSetup(area: id)!
            u.wall = to
            a.use(u)
            for (p, q) in zip(G.walls(a.doc.areas[0].points), G.walls(b.doc.areas[0].points)) { XCTAssertEqual(G.dist(p.a, p.b), G.dist(q.a, q.b), accuracy: 1e-6, "\(from) to \(to)") }
            XCTAssertTrue(SketchReport(a.doc).warnings.isEmpty)
        }
    }

    // an L-shaped room around a closet, and a wall at 30° that is not at 45°
    func testRoomsThatAreNotBoxes() {
        let s = shape([room([[0, 0], [20, 0], [20, 8], [10, 8], [10, 16], [0, 16]]), room(box(10.4, 8.4, 20, 16))])
        XCTAssertEqual(s.parts[0].corners.count, 4)
        XCTAssertEqual(s.squareFeet, 320, accuracy: 1e-6)
        XCTAssertTrue(s.open.isEmpty)
        let t = shape([room([[0, 0], [20, 0], [20, 5], [11.34, 10], [0, 10]])])
        XCTAssertEqual(t.parts[0].corners.count, 5)
        XCTAssertEqual(t.squareFeet, 200 - 8.66 * 5 / 2, accuracy: 0.6)
    }

    // the same wall seen from two rooms, 2" apart or 2" over each other
    func testRoomsThatOverlapALittle() {
        let s = shape([room(box(0, 0, 10, 12)), room(box(9.85, 0.1, 20, 12.1))])
        XCTAssertEqual(s.parts.count, 1)
        XCTAssertEqual(s.parts[0].corners.count, 4)
        XCTAssertEqual(s.squareFeet, 240, accuracy: 3)
    }

    // two rooms that differ by 2" along the back: one straight wall, the longer one counts more
    func testNeighborsAlmostInLine() {
        let s = shape([room(box(0, 0, 14, 12)), room(box(14.4, 0, 20, 11.83))])
        XCTAssertEqual(s.parts[0].corners.count, 4)
    }

    func testAHallBetweenRoomsIsPointedOut() {
        // a 3.6 ft hall nobody walked, between two rows of rooms: 30 × 3.6 less its walls
        let s = shape([room(box(0, 0, 14.8, 12)), room(box(15.2, 0, 30, 12)), room(box(0, 16.4, 14.8, 28)), room(box(15.2, 16.4, 30, 28))])
        XCTAssertEqual(s.open.count, 1)
        XCTAssertEqual(s.open[0].height, 3.6, accuracy: 1e-6)
        XCTAssertEqual(s.open[0].width, 30, accuracy: 0.9)
        XCTAssertTrue(s.open[0].isAtEdge)
    }

    /// A 10 × 30 wing on the left and on the right, and a room 13.6 wide between them at the back. Between the wings, 14.4 × 18
    /// with the walls around it, is nothing. `back`: how deep the room in the middle is.
    private func wings(_ back: Double = 12) -> [ScannedRoom] { [room(box(0, 0, 10, 30)), room(box(10.4, 30 - back, 24, 30)), room(box(24.4, 0, 34.4, 30))] }

    func testAMissedRoomAtTheEdge() {
        let s = shape(wings())
        XCTAssertEqual(s.open.count, 1)
        let g = s.open[0]
        XCTAssertTrue(g.isWide && g.isAtEdge)
        XCTAssertEqual(g.region.squareFeet, 259.2, accuracy: 1e-6) // 14.4 × 18
        XCTAssertEqual([g.width, g.height].map(SketchFormat.length), ["13.6'", "17.6'"]) // less 0.4 for each wall next to it
        XCTAssertEqual(Set(g.beside), [0, 1, 2])
        // nothing is added by itself: 10 × 30 twice, 14.4 × 12 between them
        XCTAssertEqual(s.squareFeet, 772.8, accuracy: 1e-6)
        // the room that was missed: the whole 34.4 × 30, and nothing left to ask
        let all = shape(wings() + [room(box(10.4, 0, 24, 17.6))])
        XCTAssertTrue(all.open.isEmpty)
        XCTAssertEqual(all.squareFeet, 1032, accuracy: 1e-6)
        // turned any way, and crooked as a scan is
        XCTAssertEqual(shape(wings().map { r in var r = r; r.outline = r.outline.map { ScanSquare.turned($0, 33) }; return r }).open.filter(\.isWide).count, 1)
    }

    /// A step in the front of the house and the corner of an L are no missed rooms.
    func testWhatIsNotAMissedRoom() {
        XCTAssertTrue(shape(wings(27)).open.isEmpty, "3 ft back")
        XCTAssertEqual(shape(wings(25)).open.count, 1, "5 ft back")
        XCTAssertTrue(shape(Array(wings().prefix(2))).open.isEmpty, "rooms on two sides only")
    }

    /// Outside is left out. Open to below belongs to the floor's outline and is cut out of it: 34.4 × 30 less 13.6 × 17.6.
    func testAnswersAboutAWideSpace() {
        func floor(_ rooms: [ScannedRoom], _ a: GapAnswer) -> (ScanShape, Double) {
            let l = LevelScan(level: 2, home: .condo, wall: 0, rooms: rooms, answers: [a]), s = ScanShape(l)!
            return (s, s.squareFeet(l))
        }
        let (out, feet) = floor(wings(), GapAnswer(spot: P(17, 9), answer: .outside, size: 259.2))
        XCTAssertTrue(out.open.isEmpty); XCTAssertEqual(out.answered.map(\.answer), [.outside]); XCTAssertEqual(feet, 772.8, accuracy: 1e-6)
        let (below, less) = floor(wings(), GapAnswer(spot: P(17, 9), answer: .open, size: 259.2))
        XCTAssertTrue(below.open.isEmpty); XCTAssertEqual(less, 792.64, accuracy: 1e-6)
        // an answer about a closet that was there, before a room was taken away: asked again, and not counted
        for old in [GapAnswer(spot: P(17, 9), answer: .closet, size: 60), GapAnswer(spot: P(17, 9), answer: .closet), GapAnswer(spot: P(17, 9), answer: .outside, size: 60)] {
            let (s, feet) = floor(wings(), old)
            XCTAssertEqual(s.open.count, 1); XCTAssertEqual(feet, 772.8, accuracy: 1e-6)
        }
    }

    /// The whole made-up house, with every corner off by up to an inch and a half and the phone at any angle.
    func testAWobblyScanStaysOneNeatHouse() {
        var g = SeededNumbers(state: 7)
        for level in [1, 2] {
            for n in 0..<12 {
                var scan = ScanShapeTests.scan(level, .detached, 5.5, level == 1 ? .closet : .stairs)
                let turn = Double.random(in: -44...44, using: &g)
                func put(_ p: P, _ off: Double) -> P {
                    let q = P(p.x + Double.random(in: -off...off, using: &g), p.y + Double.random(in: -off...off, using: &g))
                    return ScanSquare.turned(q, turn)
                }
                scan.rooms = scan.rooms.map { var r = $0; r.outline = r.outline.map { put($0, 0.12) }; return r }
                scan.answers = scan.answers.map { GapAnswer(spot: put($0.spot, 0), answer: $0.answer) }
                let s = ScanShape(scan)!, what = "level \(level), try \(n)"
                XCTAssertEqual(s.parts.count, 1, what)
                XCTAssertTrue(s.open.isEmpty, what)
                XCTAssertFalse(G.selfCrosses(s.parts[0].corners, closed: true), what)
                XCTAssertTrue(G.walls(s.parts[0].corners).allSatisfy { $0.a.x == $0.b.x || $0.a.y == $0.b.y }, what)
                XCTAssertEqual(s.squareFeet, level == 1 ? 789.6 : 806.4, accuracy: 10, what)
                for i in scan.rooms.indices { XCTAssertTrue(G.inside(s.middle(i), s.parts[0].corners), what) }
            }
        }
    }
}

struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
