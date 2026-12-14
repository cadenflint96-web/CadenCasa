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
    private var found = FoundRoom()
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
        // a table, and later the walls one by one
        var table = matrix_identity_float4x4
        table.columns.3 = [0.05, 0.375, -1.6, 1]
        found = FoundRoom(things: [.init(place: table, size: [1.1, 0.75, 0.6])])
        turns?.cancel()
        walk?.cancel()
        walk = Task { [weak self] in
            if self?.needsPlace == true { self?.onEvent?(.finding); try? await Task.sleep(for: .seconds(2)) }
            if Task.isCancelled { return }
            self?.needsPlace = false
            self?.onEvent?(.scanning)
            self?.lookAround()
            for n in 1...4 {
                try? await Task.sleep(for: .seconds(0.7))
                if Task.isCancelled { return }
                let o = r.outline
                let up = SIMD3<Float>(0, Float(r.ceiling * 0.3048), 0), ends = (0..<n).map { (Self.at(o[$0], r), Self.at(o[($0 + 1) % o.count], r)) }
                self?.net.outline(ends.map { [$0, $1, $1 + up, $0 + up] })
                self?.find(ends, up)
                self?.onEvent?(.sees(RoomPieces(walls: (0..<n).map { .init(a: o[$0], b: o[($0 + 1) % o.count], height: r.ceiling, topSeen: r.ceilingSeen != false) }, saw: r.saw)))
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

    /// The walls between these ends, the second one with an opening a yard wide in it, and the floor between them.
    private func find(_ ends: [(SIMD3<Float>, SIMD3<Float>)], _ up: SIMD3<Float>) {
        func wall(_ a: SIMD3<Float>, _ b: SIMD3<Float>, width: Float? = nil) -> FoundRoom.Box {
            let side = simd_normalize(b - a), m = (a + b + up) / 2
            return FoundRoom.Box(place: simd_float4x4([side.x, side.y, side.z, 0], [0, 1, 0, 0], SIMD4(simd_cross(side, [0, 1, 0]), 0), [m.x, m.y, m.z, 1]), size: [width ?? simd_distance(a, b), up.y, 0])
        }
        found.walls = ends.map { wall($0, $1) }
        found.holes = ends.dropFirst().prefix(1).map { wall($0, $1, width: 0.9) }
        found.things = found.things.prefix(1) + [FoundRoom.Box(floorUnder: ends.flatMap { [$0, $1] })].compactMap { $0 }
    }

    /// In the plan of the house, where the middle of the room is not at 0.
    private func pose(_ t: simd_float4x4) -> ScanPose? {
        guard let o = room?.outline, !o.isEmpty else { return nil }
        let z = t.columns.2, y = t.columns.1
        var p = ScanPose(place: [t.columns.3.x, t.columns.3.y, t.columns.3.z], looking: -[z.x, z.y, z.z], top: [y.x, y.y, y.z])
        p.at.x += o.map(\.x).reduce(0, +) / Double(o.count)
        p.at.y += o.map(\.y).reduce(0, +) / Double(o.count)
        return p
    }

    /// Turns on the spot, once around in 14 seconds, and looks ten times a second.
    private func lookAround() {
        turn = 0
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
                if n % 6 == 0 { onEvent?(.at(pose(place))) }
                if n % 6 == 0 { net.add { [found, place] in found.look(width: 144, height: 192, focal: [150, 150], middle: [71.5, 95.5], place: place) } }
            }
        }
    }
}
#endif
