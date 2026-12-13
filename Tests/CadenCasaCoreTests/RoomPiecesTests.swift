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
        XCTAssertEqual(box(6.96, 6.96).room?.asksAboutCeiling, false) // 7.0 to a tenth
        XCTAssertEqual(box(6.9, 6.9).room?.asksAboutCeiling, true)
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
}
