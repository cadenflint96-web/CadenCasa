#if os(iOS)
import SceneKit
import UIKit

/// The fine green net over everything the LiDAR has reached, drawn on top of the camera picture: where there is no net,
/// nothing was scanned yet. It is only something to look at. No measurement comes from it.
@objc(CadenCasaNet) @MainActor final class ScanNet: NSObject {
    /// A piece of the net, about a yard wide. The scanner sends it again whenever it knows better.
    struct Patch {
        var id: UUID
        /// Where it is in the room.
        var place: simd_float4x4
        /// x, y, z of each point as floats, in meters.
        var points: Data
        /// The three points of each triangle as UInt32.
        var corners: Data
    }

    let view = SCNView(frame: .zero, options: nil)
    private let eye = SCNNode()
    private var patches: [UUID: SCNNode] = [:]
    private var link: CADisplayLink?
    private let onFrame: () -> Void

    /// `onFrame` runs before each picture: the time to say where the camera is.
    init(onFrame: @escaping () -> Void) {
        self.onFrame = onFrame
        super.init()
        view.scene = SCNScene()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.antialiasingMode = .none
        eye.camera = SCNCamera()
        view.scene?.rootNode.addChildNode(eye)
        view.pointOfView = eye
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func tick() { onFrame() }

    /// Has to be called at the end: the clock holds on to the net.
    func end() { link?.invalidate(); link = nil }

    /// The net only fits the picture when it is seen with the same eye.
    func look(from place: simd_float4x4, through lens: simd_float4x4) {
        eye.simdTransform = place
        eye.camera?.projectionTransform = SCNMatrix4(lens)
    }

    func put(_ p: Patch) {
        let n = p.corners.count / 12
        guard n > 0 else { return drop(p.id) }
        let points = SCNGeometrySource(data: p.points, semantic: .vertex, vectorCount: p.points.count / 12, usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        func shape(_ m: SCNMaterial) -> SCNGeometry {
            let g = SCNGeometry(sources: [points], elements: [SCNGeometryElement(data: p.corners, primitiveType: .triangles, primitiveCount: n, bytesPerIndex: 4)])
            g.materials = [m]
            return g
        }
        let node = patches[p.id] ?? {
            let body = SCNNode(), lines = SCNNode()
            body.renderingOrder = -1
            lines.opacity = 0
            lines.runAction(.fadeIn(duration: 0.25))
            let node = SCNNode()
            node.addChildNode(body)
            node.addChildNode(lines)
            view.scene?.rootNode.addChildNode(node)
            patches[p.id] = node
            return node
        }()
        node.simdTransform = p.place
        node.childNodes[0].geometry = shape(Self.body)
        node.childNodes[1].geometry = shape(Self.lines)
    }

    /// The scanner corrects where things are as it goes.
    func move(_ id: UUID, to place: simd_float4x4) { patches[id]?.simdTransform = place }

    func drop(_ id: UUID) { patches.removeValue(forKey: id)?.removeFromParentNode() }

    var ids: Set<UUID> { Set(patches.keys) }

    /// Can't be seen, but hides the net behind it: a sofa covers the wall at its back.
    private static let body: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.colorBufferWriteMask = []
        m.isDoubleSided = true
        return m
    }()

    private static let lines: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = UIColor(red: 0.3, green: 0.7, blue: 0.6, alpha: 0.5)
        m.fillMode = .lines
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        // a hair closer to the eye than the surface it lies on, or it would sink into it here and there
        m.shaderModifiers = [.geometry: """
        float4 v = scn_node.modelViewTransform * _geometry.position;
        v.xyz *= 0.985;
        _geometry.position = scn_node.inverseModelViewTransform * v;
        """]
        return m
    }()
}
#endif
