#if os(iOS)
import CadenCasaCore
import SceneKit
import UIKit

/// What is drawn on the camera picture: a fine green net over everything the LiDAR has reached, so a bare spot was not
/// scanned yet, and white lines around the walls the room scanner found. It sits in the same scene as the picture, so both
/// always move together. Only something to look at: no measurement comes from it.
@MainActor final class ScanNet {
    let node = SCNNode()
    private let walls = SCNNode()
    private var pieces: [SIMD3<Int32>: SCNNode] = [:]
    private var weaver = Weaver(), isWeaving = false
    /// For the note in the scan's folder.
    private(set) var looks = 0
    private(set) var slowest = Duration.zero

    var count: Int { pieces.count }

    init() { node.addChildNode(walls) }

    /// Adds one look. A look that comes while the last one is still being woven in is skipped.
    func add(_ look: @escaping @Sendable () -> DepthLook) {
        guard !isWeaving else { return }
        isWeaving = true
        let w = weaver
        Task {
            let start = ContinuousClock.now, new = await w.add(look)
            isWeaving = false
            guard w === weaver else { return }
            looks += 1
            slowest = max(slowest, ContinuousClock.now - start)
            for p in new { put(p) }
        }
    }

    func clear() {
        weaver = Weaver()
        for n in pieces.values { n.removeFromParentNode() }
        pieces = [:]
        outline([])
    }

    private func put(_ p: SurfaceNet.Piece) {
        guard !p.corners.isEmpty else { pieces.removeValue(forKey: p.id)?.removeFromParentNode(); return }
        let n = pieces[p.id] ?? {
            let body = SCNNode(), lines = SCNNode(), n = SCNNode()
            body.renderingOrder = -1
            lines.opacity = 0
            lines.runAction(.fadeIn(duration: 0.25))
            n.addChildNode(body)
            n.addChildNode(lines)
            node.addChildNode(n)
            pieces[p.id] = n
            return n
        }()
        n.childNodes[0].geometry = Self.shape(p.points, p.corners, Self.body)
        n.childNodes[1].geometry = Self.shape(p.points, p.corners, Self.lines)
    }

    /// The edges of walls, doors and windows, each given by its corners in order.
    func outline(_ faces: [[SIMD3<Float>]]) {
        var points: [Float] = [], corners: [UInt32] = []
        for f in faces {
            for (a, b) in zip(f, f.dropFirst() + f.prefix(1)) where simd_distance(a, b) > 0.01 {
                // a thin square rod, just under half an inch
                let d = simd_normalize(b - a), u = simd_normalize(simd_cross(d, abs(d.y) < 0.9 ? [0, 1, 0] : [1, 0, 0])) * 0.005, v = simd_cross(d, u), first = UInt32(points.count / 3)
                for p in [a, b] { for c in [p + u + v, p - u + v, p - u - v, p + u - v] { points += [c.x, c.y, c.z] } }
                for i in 0..<UInt32(4) { let j = (i + 1) % 4; corners += [first + i, first + j, first + i + 4, first + j, first + j + 4, first + i + 4] }
            }
        }
        walls.geometry = corners.isEmpty ? nil : Self.shape(points, corners, Self.rods)
    }

    private static func shape(_ points: [Float], _ corners: [UInt32], _ m: SCNMaterial) -> SCNGeometry {
        let s = SCNGeometrySource(data: points.withUnsafeBytes { Data($0) }, semantic: .vertex, vectorCount: points.count / 3, usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        let g = SCNGeometry(sources: [s], elements: [SCNGeometryElement(data: corners.withUnsafeBytes { Data($0) }, primitiveType: .triangles, primitiveCount: corners.count / 3, bytesPerIndex: 4)])
        g.materials = [m]
        return g
    }

    /// Can't be seen, but hides the net behind it: a sofa covers the wall at its back.
    private static let body: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.colorBufferWriteMask = []
        m.isDoubleSided = true
        return m
    }()

    private static let lines: SCNMaterial = {
        let m = closer(0.985)
        m.diffuse.contents = UIColor(red: 0.55, green: 0.88, blue: 0.79, alpha: 0.7)
        m.fillMode = .lines
        return m
    }()

    /// Further out than the net: a wall's true edge is a little behind its baseboard.
    private static let rods: SCNMaterial = {
        let m = closer(0.95)
        m.diffuse.contents = UIColor(white: 1, alpha: 0.9)
        return m
    }()

    /// Drawn a hair closer to the eye than it is, or it would sink into the surface it lies on here and there.
    private static func closer(_ by: Double) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        m.shaderModifiers = [.geometry: """
        float4 v = scn_node.modelViewTransform * _geometry.position;
        v.xyz *= \(by);
        _geometry.position = scn_node.inverseModelViewTransform * v;
        """]
        return m
    }
}

/// Weaves away from the main thread, one look at a time.
private actor Weaver {
    private var net = SurfaceNet()
    func add(_ look: @Sendable () -> DepthLook) -> [SurfaceNet.Piece] { net.add(look()); return net.changes() }
}
#endif
