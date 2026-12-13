import CadenCasaCore
import simd
import XCTest

final class FoundRoomTests: XCTestCase {
    private func at(_ x: Float, _ y: Float, _ z: Float, turned: Float = 0) -> simd_float4x4 {
        var m = simd_float4x4(simd_quatf(angle: turned, axis: [0, 1, 0]))
        m.columns.3 = [x, y, z, 1]
        return m
    }

    /// 129 × 97 dots, so there is one exactly in the middle. 64 dots to the side is half as far across as it is away.
    private func look(_ r: FoundRoom, from place: simd_float4x4? = nil) -> DepthLook {
        r.look(width: 129, height: 97, focal: [128, 128], middle: [64, 48], place: place ?? at(0, 0, 0))
    }
    private func dot(_ l: DepthLook, _ x: Int, _ y: Int) -> Float? { l.trust[y * 129 + x] > 0 ? l.meters[y * 129 + x] : nil }

    /// A wall 4 m wide and 2 m high, 3 m straight ahead. At 3 m a dot is 3 / 128 m: 1 m up is 42.67 dots, so row 6 is above
    /// the wall (0.984 m up is row 6: 42 × 3 / 128) and row 5 (43 × 3 / 128 = 1.008 m) misses it.
    func testWall() {
        let l = look(FoundRoom(walls: [.init(place: at(0, 0, -3), size: [4, 2, 0])]))
        XCTAssertEqual(dot(l, 64, 48)!, 3, accuracy: 0.002)
        // straight ahead, not along the ray: the same at the side
        XCTAssertEqual(dot(l, 128, 48)!, 3, accuracy: 0.002)
        XCTAssertNotNil(dot(l, 64, 6))
        XCTAssertNil(dot(l, 64, 5))
    }

    /// Nothing behind the camera or that it stands in.
    func testOnlyWhatIsAhead() {
        XCTAssertNil(dot(look(FoundRoom(walls: [.init(place: at(0, 0, 3), size: [4, 2, 0])])), 64, 48))
        XCTAssertNil(dot(look(FoundRoom(things: [.init(place: at(0, 0, 0), size: [1, 1, 1])])), 64, 48))
        XCTAssertNil(dot(look(FoundRoom()), 64, 48))
    }

    /// A wall on the left, running away from the camera 1 m to the side: 64 dots to the left it is 2 m ahead (64 / 128 × 2 = 1).
    func testWallAtTheSide() {
        let l = look(FoundRoom(walls: [.init(place: at(-1, 0, -3, turned: .pi / 2), size: [6, 2, 0])]))
        XCTAssertEqual(dot(l, 0, 48)!, 2, accuracy: 0.005)
        XCTAssertEqual(dot(l, 32, 48)!, 4, accuracy: 0.01)
        XCTAssertNil(dot(l, 100, 48))
    }

    /// A sofa 0.8 m deep with its middle 2 m away: its front is at 1.6 m, and it hides the wall.
    func testFurnitureIsInFront() {
        let r = FoundRoom(walls: [.init(place: at(0, 0, -3), size: [4, 2, 0])], things: [.init(place: at(0, -0.5, -2), size: [1, 1, 0.8])])
        let l = look(r)
        XCTAssertEqual(dot(l, 64, 60)!, 1.6, accuracy: 0.002)
        XCTAssertEqual(dot(l, 64, 20)!, 3, accuracy: 0.002)
    }

    /// Through an opening 1 m wide the camera sees the wall of the next room, 4.5 m away. At 3 m, half a meter is 21.3 dots.
    func testOpening() {
        let r = FoundRoom(walls: [.init(place: at(0, 0, -3), size: [4, 2, 0]), .init(place: at(0, 0, -4.5), size: [9, 3, 0])],
                          holes: [.init(place: at(0, 0, -3.05), size: [1, 2, 0])])
        let l = look(r)
        XCTAssertEqual(dot(l, 64, 48)!, 4.5, accuracy: 0.002)
        XCTAssertEqual(dot(l, 64 + 20, 48)!, 4.5, accuracy: 0.002)
        XCTAssertEqual(dot(l, 64 + 23, 48)!, 3, accuracy: 0.002)
    }

    /// The camera is 1.5 m up and looks level. 48 dots down the floor is 1.5 × 128 / 48 = 4 m ahead.
    func testFloor() {
        let corners: [SIMD3<Float>] = [[-3, 0, 1], [3, 0, 1], [3, 2.4, -6], [-3, 2.4, -6]]
        let l = look(FoundRoom(things: [.init(floorUnder: corners)!]), from: at(0, 1.5, 0))
        XCTAssertEqual(dot(l, 64, 96)!, 4, accuracy: 0.02)
        XCTAssertNil(dot(l, 64, 40))
        // one wall alone has no floor yet
        XCTAssertNil(FoundRoom.Box(floorUnder: [[0, 0, 0], [4, 0, 0.1]]))
    }

    /// Woven into a net, the wall ends up where it is, and the part the camera never saw stays bare: at 3 m it sees 3 m of a
    /// wall 8 m long, from -1.5 to 1.5.
    func testNetOnlyWhereTheCameraLooked() {
        let r = FoundRoom(walls: [.init(place: at(0, 0, -3), size: [8, 2, 0])])
        var n = SurfaceNet()
        for _ in 0..<6 { n.add(look(r)) }
        let p = n.changes(.max).flatMap { p in stride(from: 0, to: p.points.count, by: 3).map { SIMD3(p.points[$0], p.points[$0 + 1], p.points[$0 + 2]) } }
        XCTAssertFalse(p.isEmpty)
        for q in p { XCTAssertEqual(q.z, -3, accuracy: 0.01) }
        XCTAssertEqual(p.map(\.x).max()!, 1.5, accuracy: 0.1)
        XCTAssertEqual(p.map(\.x).min()!, -1.5, accuracy: 0.1)
    }
}
