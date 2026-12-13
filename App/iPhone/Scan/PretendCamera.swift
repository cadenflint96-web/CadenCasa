#if os(iOS) && targetEnvironment(simulator)
import CadenCasaCore
import SceneKit
import UIKit

/// The simulator has no LiDAR, so it walks through the made-up house instead. Never part of the app on the iPhone.
final class PretendCamera: RoomCamera {
    var view: UIView { picture }
    var onEvent: ((CameraEvent) -> Void)?

    private let picture = SCNView(frame: .zero, options: nil), eye = SCNNode(), net = ScanNet()
    private var turns: Task<Void, Never>?
    /// How often it has turned around in the middle of the room.
    private var turn = 0.0

    private let next: () -> ScannedRoom
    private var walk: Task<Void, Never>?
    private var room: ScannedRoom?
    private var needsPlace: Bool

    init(hasRooms: Bool, next: @escaping () -> ScannedRoom) {
        needsPlace = hasRooms
        self.next = next
        picture.scene = SCNScene()
        picture.scene?.background.contents = UIColor(white: 0.42, alpha: 1)
        picture.antialiasingMode = .none
        eye.camera = SCNCamera()
        eye.camera?.zNear = 0.05
        eye.camera?.fieldOfView = 66
        picture.scene?.rootNode.addChildNode(eye)
        picture.pointOfView = eye
        picture.scene?.rootNode.addChildNode(net.node)
    }

    func scan(afresh: Bool) {
        let r = next()
        room = r
        net.clear()
        turns?.cancel()
        walk?.cancel()
        walk = Task { [weak self] in
            if self?.needsPlace == true { self?.onEvent?(.finding); try? await Task.sleep(for: .seconds(2)) }
            if Task.isCancelled { return }
            self?.needsPlace = false
            self?.onEvent?(.scanning)
            self?.lookAround(r)
            for n in 1...4 {
                try? await Task.sleep(for: .seconds(0.7))
                if Task.isCancelled { return }
                let o = r.outline
                self?.net.outline((0..<n).map { i in
                    let a = Self.at(o[i], r), b = Self.at(o[(i + 1) % o.count], r), up = SIMD3<Float>(0, Float(r.ceiling * 0.3048), 0)
                    return [a, b, b + up, a + up]
                })
                self?.onEvent?(.sees(RoomPieces(walls: (0..<n).map { .init(a: o[$0], b: o[($0 + 1) % o.count], height: r.ceiling) }, saw: r.saw)))
            }
        }
    }

    func finish() {
        walk?.cancel()
        turns?.cancel()
        let r = room
        Task { try? await Task.sleep(for: .seconds(0.8)); onEvent?(.finished(r, note: "")) }
    }

    func drop() { walk?.cancel(); turns?.cancel() }
    func end() { drop(); onEvent = nil }

    // MARK: A LiDAR for the made-up room

    /// Meters, with the middle of the room at 0.
    private static func at(_ p: SketchPoint, _ r: ScannedRoom) -> SIMD3<Float> {
        let n = Double(r.outline.count), x = r.outline.map(\.x).reduce(0, +) / n, y = r.outline.map(\.y).reduce(0, +) / n
        return SIMD3(Float((p.x - x) * 0.3048), 0, Float((y - p.y) * 0.3048))
    }

    /// Turns on the spot, once around in 14 seconds, and looks ten times a second.
    private func lookAround(_ r: ScannedRoom) {
        turn = 0
        let corners = r.outline.map { Self.at($0, r) }, ceiling = Float(r.ceiling * 0.3048)
        turns = Task { [weak self] in
            var n = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.016))
                guard let self, !Task.isCancelled else { return }
                turn += 0.016 / 14
                var place = simd_float4x4(simd_quatf(angle: Float(-turn * 2 * .pi), axis: [0, 1, 0]) * simd_quatf(angle: -0.35, axis: [1, 0, 0]))
                place.columns.3 = [0, 1.5, 0, 1]
                eye.simdTransform = place
                n += 1
                if n % 6 == 0 { net.add(await Self.look(corners, ceiling, place)) }
            }
        }
    }

    /// How far it is from here to the walls, the floor, the ceiling and a table, give or take a third of an inch.
    nonisolated private static func look(_ corners: [SIMD3<Float>], _ ceiling: Float, _ place: simd_float4x4) async -> DepthLook {
        let w = 144, h = 192, focal: Float = 150, from = SIMD3(place.columns.3.x, place.columns.3.y, place.columns.3.z)
        let low = SIMD3<Float>(-0.5, 0, -1.9), high = SIMD3<Float>(0.6, 0.75, -1.3)
        var meters: [Float] = []
        for y in 0..<h { for x in 0..<w {
            let q = place * SIMD4((Float(x) - 71.5) / focal, (95.5 - Float(y)) / focal, -1, 0), d = SIMD3(q.x, q.y, q.z)
            var t = d.y < 0 ? -from.y / d.y : (ceiling - from.y) / d.y
            for i in corners.indices {
                let a = corners[i] - from, s = corners[(i + 1) % corners.count] - corners[i], n = d.x * s.z - d.z * s.x
                guard abs(n) > 1e-6 else { continue }
                let far = (a.x * s.z - a.z * s.x) / n, along = (a.x * d.z - a.z * d.x) / n
                if far > 0, along >= 0, along <= 1 { t = min(t, far) }
            }
            let p = (low - from) / d, o = (high - from) / d, near = simd_min(p, o).max(), away = simd_max(p, o).min()
            if near > 0, near < away { t = min(t, near) }
            meters.append(t + .random(in: -0.008...0.008))
        } }
        return DepthLook(width: w, height: h, meters: meters, trust: Array(repeating: 2, count: w * h), focal: [focal, focal], middle: [71.5, 95.5], place: place)
    }
}
#endif
