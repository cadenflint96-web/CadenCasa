@testable import CadenCasaCore
import simd
import XCTest

final class SurfaceNetTests: XCTestCase {
    /// A camera at `z` looking along -z, or +z when turned around. 128 × 96 dots, half as far across as it is away to each side.
    private func look(z: Float = 0, turned: Bool = false, trust: UInt8 = 2, _ depth: (Int, Int) -> Float) -> DepthLook {
        var place = turned ? simd_float4x4(diagonal: [-1, 1, -1, 1]) : matrix_identity_float4x4
        place.columns.3 = [0, 0, z, 1]
        return DepthLook(width: 128, height: 96, meters: (0..<96).flatMap { y in (0..<128).map { depth($0, y) } }, trust: Array(repeating: trust, count: 128 * 96),
                         focal: [128, 128], middle: [63.5, 47.5], place: place)
    }

    private func all(_ n: inout SurfaceNet, _ l: DepthLook, times: Int = 6) -> [SurfaceNet.Piece] {
        for _ in 0..<times { n.add(l) }
        return n.changes(.max)
    }

    private func points(_ p: [SurfaceNet.Piece]) -> [SIMD3<Float>] { p.flatMap { p in stride(from: 0, to: p.points.count, by: 3).map { SIMD3(p.points[$0], p.points[$0 + 1], p.points[$0 + 2]) } } }

    /// Of the triangles with their middle in there.
    private func area(_ p: [SurfaceNet.Piece], within: (SIMD3<Float>) -> Bool = { _ in true }) -> Float {
        p.map { p in
            let q = points([p])
            return stride(from: 0, to: p.corners.count, by: 3).map { i in
                let a = q[Int(p.corners[i])], b = q[Int(p.corners[i + 1])], c = q[Int(p.corners[i + 2])]
                return within((a + b + c) / 3) ? simd_length(simd_cross(b - a, c - a)) / 2 : 0
            }.reduce(0, +)
        }.reduce(0, +)
    }

    /// A wall 2 m away: the picture is 128/128 × 2 = 2 m wide and 96/128 × 2 = 1.5 m high, so 3 sq m.
    func testWallStraightAhead() {
        var n = SurfaceNet()
        let net = all(&n, look { _, _ in 2 })
        for p in points(net) { XCTAssertEqual(p.z, -2, accuracy: 0.002) }
        // the mesh can stop a little over one cell short of each edge
        XCTAssertEqual(area(net), 3, accuracy: 2 * (2 + 1.5) * SurfaceNet.cell)
        let x = points(net).map(\.x), y = points(net).map(\.y)
        XCTAssertEqual(x.max()! - x.min()!, 2, accuracy: 0.15)
        XCTAssertEqual(y.max()! - y.min()!, 1.5, accuracy: 0.15)
    }

    /// A floor about 1.5 m below the camera, seen at a flat angle. The middle of the picture is 10 dots above its edge, so in
    /// dot row y the floor is at depth 1.5 × 128 / (y + 10), from 1.83 m in the lowest row on. The piece from 2.4 to 4.2 m away
    /// and 0.6 m to each side is 1.8 × 1.2 = 2.16 sq m, without a hole wherever the floor lies between two cells.
    func testFloorAtAFlatAngleHasNoHoles() {
        for h: Float in [1.5, 1.485, 1.47, 1.455] {
            var n = SurfaceNet()
            var l = look { _, y in h * 128 / (Float(y) + 10) }
            l.middle.y = -10
            let net = all(&n, l)
            for p in points(net) { XCTAssertEqual(p.y, -h, accuracy: 0.03) }
            XCTAssertEqual(area(net) { abs($0.x) < 0.6 && $0.z < -2.4 && $0.z > -4.2 }, 2.16, accuracy: 0.1, "\(h)")
        }
    }

    /// An inside wall of 4.5 inches (0.114 m), seen from both sides: its two faces stay apart.
    func testBothSidesOfAThinWall() {
        var n = SurfaceNet()
        for _ in 0..<6 { n.add(look { _, _ in 2 }) }
        let net = all(&n, look(z: -4.114, turned: true) { _, _ in 2 })
        let z = points(net).map(\.z)
        XCTAssertFalse(z.isEmpty)
        XCTAssertEqual(z.max()!, -2, accuracy: 0.01)
        XCTAssertEqual(z.min()!, -2.114, accuracy: 0.01)
        XCTAssertTrue(z.allSatisfy { abs($0 + 2) < 0.01 || abs($0 + 2.114) < 0.01 })
    }

    /// Someone stood 1 m away and left: the net of them goes, the wall behind at 3 m comes.
    func testWhatMovesAwayGoesAway() {
        var n = SurfaceNet()
        let before = all(&n, look { x, _ in x < 64 ? 1 : 3 })
        XCTAssertTrue(points(before).contains { abs($0.z + 1) < 0.01 })
        var pieces = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        for _ in 0..<3 { for p in all(&n, look { _, _ in 3 }, times: 20) { pieces[p.id] = p } }
        XCTAssertFalse(points(Array(pieces.values)).contains { abs($0.z + 1) < 0.05 })
    }

    func testGuessesAndFarThingsDrawNothing() {
        var n = SurfaceNet()
        XCTAssertTrue(all(&n, look(trust: 0) { _, _ in 2 }).isEmpty)
        XCTAssertTrue(all(&n, look { _, _ in 5.5 }).isEmpty)
        XCTAssertTrue(all(&n, look { _, _ in .nan }).isEmpty)
        // one look alone is not enough
        XCTAssertTrue(all(&n, look { _, _ in 2 }, times: 1).isEmpty)
    }

    /// Every triangle's points are there, and a piece only comes again when it changed.
    func testPieces() {
        var n = SurfaceNet()
        let net = all(&n, look { _, _ in 2 })
        XCTAssertTrue(net.allSatisfy { p in p.corners.allSatisfy { Int($0) < p.points.count / 3 } && p.corners.count % 3 == 0 })
        XCTAssertTrue(all(&n, look { _, _ in 2 }, times: 1).isEmpty)
    }

    // Twenty stops along a hallway, 4 m apart, with room for 32 blocks: never more than 32 are kept or drawn, the net at the
    // start is taken off the picture, and it comes back when the camera looks there again.
    func testAVeryLongScanKeepsOnlyTheNewestBlocks() {
        var n = SurfaceNet(blocks: 32)
        var drawn = Set<SIMD3<Int32>>(), first = Set<SIMD3<Int32>>()
        for stop in 0..<20 {
            for p in all(&n, look(z: Float(stop * 4)) { _, _ in 2 }, times: 3) {
                if p.corners.isEmpty { drawn.remove(p.id) } else { drawn.insert(p.id) }
            }
            if stop == 0 { first = drawn }
            XCTAssertLessThanOrEqual(n.blockCount, 32)
            XCTAssertLessThanOrEqual(drawn.count, 32)
        }
        XCTAssertFalse(first.isEmpty)
        XCTAssertTrue(drawn.isDisjoint(with: first))
        XCTAssertTrue(all(&n, look { _, _ in 2 }, times: 3).contains { first.contains($0.id) && !$0.corners.isEmpty })
        // a house never gets there: the same hallway with the usual room keeps everything
        var whole = SurfaceNet()
        var kept = Set<SIMD3<Int32>>()
        for stop in 0..<20 { for p in all(&whole, look(z: Float(stop * 4)) { _, _ in 2 }, times: 3) where !p.corners.isEmpty { kept.insert(p.id) } }
        XCTAssertTrue(first.isSubset(of: kept))
    }

    func testSpeed() {
        var n = SurfaceNet()
        let l = DepthLook(width: 256, height: 192, meters: (0..<192).flatMap { y in (0..<256).map { x in 2.5 + Float(x) / 256 } }, trust: Array(repeating: 2, count: 256 * 192), focal: [210, 210], middle: [127.5, 95.5], place: matrix_identity_float4x4)
        let t = ContinuousClock.now
        for _ in 0..<20 { n.add(l); _ = n.changes() }
        print("SurfaceNet: \((ContinuousClock.now - t) / 20) a look")
    }
}
