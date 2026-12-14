import XCTest
@testable import CadenCasaCore

/// From the scanner's loose walls to one closed room.
final class RoomPiecesTests: XCTestCase {
    typealias Wall = RoomPieces.Wall
    private func p(_ x: Double, _ y: Double) -> SketchPoint { SketchPoint(x, y) }
    private func wall(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ h: Double = 8, _ low: Double? = nil) -> Wall { Wall(a: p(x0, y0), b: p(x1, y1), height: h, lowest: low) }
    private func size(_ r: [SketchPoint]?) -> Double { abs(SketchGeometry.signedArea(r ?? [])) }

    // 1 m ahead is 3.28 ft up the plan, 1 m to the right is 3.28 ft right. It must never come out mirrored.
    func testStraightAheadIsUp() {
        XCTAssertEqual(RoomPieces.plan(SIMD3(0, 0, -1)).y, 3.2808, accuracy: 1e-4)
        XCTAssertEqual(RoomPieces.plan(SIMD3(1, 2.4, 0)).x, 3.2808, accuracy: 1e-4)
        XCTAssertEqual(RoomPieces.plan(SIMD3(0, 2.4, 0)).y, 0, accuracy: 1e-9)
    }

    // 12 × 10 with ends that miss each other by a few inches, in any order and direction: the corners are where the faces meet
    func testLooseWallsMeetInTheirCorners() {
        let r = RoomPieces(walls: [wall(0.2, 0, 11.7, 0), wall(12, 9.8, 12, 0.3), wall(0, 0.1, 0, 10.2), wall(12.1, 10, 0.4, 10)])
        XCTAssertEqual(r.loop?.count, 4)
        XCTAssertEqual(size(r.outline), 120, accuracy: 1e-6)
        XCTAssertGreaterThan(SketchGeometry.signedArea(r.outline!), 0)
        XCTAssertEqual(r.room?.sizeText, "12' × 10'")
    }

    func testAMissingWallUsesTheFloor() {
        var r = RoomPieces(walls: [wall(0, 0, 12, 0), wall(12, 0, 12, 10), wall(0, 10, 0, 0)])
        XCTAssertNil(r.loop)
        XCTAssertNil(r.room)
        r.floor = [p(0, 0), p(0, 10), p(12, 10), p(12, 0)]
        XCTAssertEqual(size(r.room?.outline), 120, accuracy: 1e-6)
        XCTAssertGreaterThan(SketchGeometry.signedArea(r.outline!), 0)
    }

    // an L: 20 × 10 less 8 × 4
    func testAnLShape() {
        let r = RoomPieces(walls: [wall(0, 0, 20, 0), wall(20, 0, 20, 6), wall(20, 6, 12, 6), wall(12, 6, 12, 10), wall(12, 10, 0, 10), wall(0, 10, 0, 0)])
        XCTAssertEqual(r.loop?.count, 6)
        XCTAssertEqual(size(r.outline), 168, accuracy: 1e-6)
    }

    // one wall seen as two pieces, 2" out of line: nothing is lost, the squaring takes the step out later
    func testAWallInTwoPieces() {
        let r = RoomPieces(walls: [wall(0, 0, 6, 0), wall(6.1, 0.15, 12, 0.15), wall(12, 0.15, 12, 10), wall(12, 10, 0, 10), wall(0, 10, 0, 0)])
        XCTAssertEqual(r.loop?.count, 6)
        XCTAssertEqual(ScanSquare.straight(r.outline!, squaring: true).count, 4)
    }

    // a counter is not a wall, and a short wall that stands in the room is left out
    func testThingsInTheRoomAreNotItsOutline() {
        let box = [wall(0, 0, 12, 0), wall(12, 0, 12, 10), wall(12, 10, 0, 10), wall(0, 10, 0, 0)]
        XCTAssertEqual(size(RoomPieces(walls: box + [wall(4, 4, 8, 4, 3.5)]).outline), 120, accuracy: 1e-6)
        XCTAssertEqual(size(RoomPieces(walls: box + [wall(5, 3, 5, 7)]).outline), 120, accuracy: 1e-6)
        XCTAssertEqual(RoomPieces(walls: box + [wall(4, 4, 8, 4, 3.5)]).ceiling?.highest, 8)
    }

    func testCeilings() {
        func box(_ h: Double, _ low: Double) -> RoomPieces { RoomPieces(walls: [wall(0, 0, 12, 0, h, low), wall(12, 0, 12, 10, h), wall(12, 10, 0, 10, h, low), wall(0, 10, 0, 0, low)]) }
        XCTAssertEqual(box(8, 7.8).ceiling?.highest, 8)
        XCTAssertNil(box(8, 7.8).ceiling?.lowest) // a few inches are the scanner's
        XCTAssertEqual(box(9, 5.2).ceiling?.lowest, 5.2)
        XCTAssertEqual(box(9, 5.2).room?.asksAboutCeiling, true)
        XCTAssertEqual(box(8, 8).room?.asksAboutCeiling, false)
        XCTAssertEqual(box(6.9, 6.9).room?.asksAboutCeiling, true)
    }

    // 6.96 ft is 6 ft 11.5 in: 7.0 to a tenth, but under the 7 ft that finished area needs. 6.996 ft is 7.00 to an eighth of an inch.
    func testACeilingJustUnderSevenFeetIsAskedAndSaysItsHeight() {
        func box(_ h: Double, _ low: Double) -> ScannedRoom? { RoomPieces(walls: [wall(0, 0, 12, 0, h, low), wall(12, 0, 12, 10, h), wall(12, 10, 0, 10, h, low), wall(0, 10, 0, 0, low)]).room }
        XCTAssertEqual(box(6.96, 6.96)?.asksAboutCeiling, true)
        XCTAssertEqual(box(6.96, 6.96)?.ceilingText, "6.96'")
        XCTAssertEqual(box(6.96, 6.96)?.lowNote, "The ceiling is 6.96', under 7′. You decide how it counts at the end.")
        XCTAssertEqual(box(6.94, 6.94)?.ceilingText, "6.9'")
        for h in [6.996, 7, 7.04] {
            XCTAssertEqual(box(h, h)?.asksAboutCeiling, false, "\(h)")
            XCTAssertEqual(box(h, h)?.ceilingText, "7'", "\(h)")
        }
        // walls that read 6.8 and 7.2 are 0.4 apart, which is the scanner's between 8.0 and 8.4, but not across 7
        XCTAssertEqual(box(7.2, 6.8)?.lowest, 6.8)
        XCTAssertEqual(box(7.2, 6.8)?.asksAboutCeiling, true)
        XCTAssertEqual(box(7.2, 6.8)?.ceilingText, "6.8' to 7.2'")
        XCTAssertNil(box(8.4, 8)?.lowest)
        XCTAssertNil(box(6.8, 6.4)?.lowest)
        XCTAssertEqual(box(6.8, 6.4)?.asksAboutCeiling, true)
    }

    // A wall the scanner never followed up to the ceiling ends where the camera stopped looking. 12 × 10 = 120 sq ft either way.
    func testACeilingThatWasNotScannedIsNotALowOne() {
        func w(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ h: Double, _ seen: Bool, low: Double? = nil) -> Wall {
            Wall(a: p(x0, y0), b: p(x1, y1), height: h, lowest: low, topSeen: seen)
        }
        func box(_ h: [Double], _ seen: [Bool], low: Double? = nil) -> RoomPieces {
            RoomPieces(walls: [w(0, 0, 12, 0, h[0], seen[0], low: low), w(12, 0, 12, 10, h[1], seen[1]), w(12, 10, 0, 10, h[2], seen[2]), w(0, 10, 0, 0, h[3], seen[3])])
        }
        // no top seen, the walls end at 6.2 ft and one at 5.9: nothing is known about the ceiling, and nothing is asked
        let none = box([6.2, 6.2, 5.9, 6.2], [false, false, false, false]).room!
        XCTAssertEqual(none.ceilingSeen, false)
        XCTAssertEqual([none.isLow, none.asksAboutCeiling], [false, false])
        XCTAssertEqual([none.ceilingText, none.lowNote], ["not scanned", ""])
        XCTAssertEqual(none.squareFeet, 120, accuracy: 1e-6)
        // the same walls with their tops seen: a ceiling of 6.2 ft that comes down to 5.9, as it was before
        let all = box([6.2, 6.2, 5.9, 6.2], [true, true, true, true]).room!
        XCTAssertNil(all.ceilingSeen)
        XCTAssertEqual([all.isLow, all.asksAboutCeiling], [true, true])
        XCTAssertEqual(all.ceilingText, "6.2'")
        // one top seen at 8 ft, the others cut off at 6 ft: the ceiling is 8 ft, flat, and not low
        let one = box([6, 8, 6, 6], [false, true, false, false])
        XCTAssertEqual(one.ceiling?.highest, 8)
        XCTAssertNil(one.ceiling?.lowest)
        XCTAssertEqual([one.room?.ceilingSeen, one.room?.isLow], [nil, false])
        // a slope seen from 5.2 to 9 ft is still asked about, and a wall cut off at 4.5 ft doesn't make it lower
        let slope = box([9, 9, 9, 4.5], [true, true, true, false], low: 5.2)
        XCTAssertEqual(slope.ceiling?.lowest, 5.2)
        XCTAssertEqual(slope.room?.ceilingText, "5.2' to 9'")
        XCTAssertEqual(slope.room?.asksAboutCeiling, true)
        // a ceiling that was seen and is low stays low next to a wall that was cut off higher up: 6.8 to 7.4 ft
        let low = box([6.8, 6.8, 6.8, 7.4], [true, true, true, false])
        XCTAssertEqual(low.ceiling?.lowest, 6.8)
        XCTAssertEqual(low.room?.asksAboutCeiling, true)
    }

    // a quarter circle of 6 ft radius in many small pieces, on a 12 × 12 room: 144 − 36 + 9π = 136.27
    func testARoundWallBecomesAFewStraightOnes() {
        let round = stride(from: 0.0, through: 90, by: 2).map { a in p(6 + 6 * cos(a * .pi / 180), 6 + 6 * sin(a * .pi / 180)) }
        let f = [p(0, 0), p(12, 0)] + round + [p(0, 12)]
        let r = RoomPieces(walls: [Wall(a: p(12, 6), b: p(6, 12), height: 8, isCurved: true), wall(0, 0, 12, 0)], floor: f)
        XCTAssertNil(r.loop)
        XCTAssertLessThan(r.outline!.count, 16) // out of 48
        XCTAssertEqual(size(r.outline), 136.27, accuracy: 0.8)
        let s = ScanShape(LevelScan(level: 1, home: .condo, wall: 0, rooms: [r.room!]))!
        XCTAssertEqual(s.squareFeet, 136.27, accuracy: 3)
    }

    func testNothingMuchIsNoRoom() {
        XCTAssertNil(RoomPieces().room)
        XCTAssertNil(RoomPieces(walls: [wall(0, 0, 1, 0), wall(1, 0, 1, 1), wall(1, 1, 0, 1), wall(0, 1, 0, 0)]).room)
    }

    func testARoomOver30FeetIsPointedOut() {
        func room(_ w: Double) -> ScannedRoom { RoomPieces(walls: [wall(0, 0, w, 0), wall(w, 0, w, 10), wall(w, 10, 0, 10), wall(0, 10, 0, 0)]).room! }
        XCTAssertFalse(room(30).isTooLong)
        XCTAssertTrue(room(33).isTooLong)
        XCTAssertFalse(SampleHouse.rooms(level: 1).contains(where: \.isTooLong))
    }

    /// A 20 × 10 room: what the scanner draws straight across is pointed out, a doorway is not.
    func testAnOutlineWithoutAWallIsPointedOut() {
        let floor = [p(0, 0), p(20, 0), p(20, 10), p(0, 10)]
        func room(_ walls: [Wall]) -> ScannedRoom { RoomPieces(walls: walls, floor: floor).room! }
        let three = [wall(0, 0, 20, 0), wall(20, 0, 20, 10), wall(0, 10, 0, 0)]
        // the whole far side, 20 ft
        XCTAssertEqual(room(three).unseen, 20)
        // seen from 0 to 5 and from 8.5 to 20: a doorway of 3.5 ft
        XCTAssertNil(room(three + [wall(5, 10, 0, 10), wall(20, 10, 8.5, 10)]).unseen)
        // seen from 0 to 5 and from 12.5 to 20: 7.5 ft is more than a doorway
        XCTAssertEqual(room(three + [wall(5, 10, 0, 10), wall(20, 10, 12.5, 10)]).unseen, 7.5)
        XCTAssertTrue(room(three + [wall(5, 10, 0, 10), wall(20, 10, 12.5, 10)]).unseenNote.hasPrefix("7.5' of this outline has no wall behind it."))
        // every wall seen, with loose corners
        XCTAssertNil(RoomPieces(walls: [wall(0.2, 0, 11.7, 0), wall(12, 9.8, 12, 0.3), wall(0, 0.1, 0, 10.2), wall(12.1, 10, 0.4, 10)]).room!.unseen)
    }

    /// The walls of a room with an open doorway never close, and it is done all the same.
    func testARoomIsClosedWhenOnlyDoorwaysAreOpen() {
        let floor = [p(0, 0), p(20, 0), p(20, 10), p(0, 10)], three = [wall(0, 0, 20, 0), wall(20, 0, 20, 10), wall(0, 10, 0, 0)]
        XCTAssertTrue(RoomPieces(walls: three + [wall(20, 10, 0, 10)]).isClosed)
        let door = RoomPieces(walls: three + [wall(5, 10, 0, 10), wall(20, 10, 8.5, 10)], floor: floor)
        XCTAssertNil(door.loop)
        XCTAssertTrue(door.isClosed)
        XCTAssertFalse(RoomPieces(walls: three, floor: floor).isClosed)
        XCTAssertFalse(RoomPieces(walls: [wall(0, 0, 20, 0)]).isClosed)
    }

    /// A job saved before this was noticed still opens.
    func testARoomSavedEarlierOpens() throws {
        var r = ScannedRoom(outline: [p(0, 0), p(20, 0), p(20, 10)], ceiling: 8)
        let old = try JSONEncoder().encode(r)
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("unseen"))
        XCTAssertEqual(try JSONDecoder().decode(ScannedRoom.self, from: old), r)
        r.unseen = 6.5
        XCTAssertEqual(try JSONDecoder().decode(ScannedRoom.self, from: JSONEncoder().encode(r)).unseen, 6.5)
    }
}
