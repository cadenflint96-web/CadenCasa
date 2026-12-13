#if os(iOS) && targetEnvironment(simulator)
import CadenCasaCore
import SwiftUI
import UIKit
import simd

/// The simulator has no LiDAR, so it walks through the made-up house instead. Never part of the app on the iPhone.
final class PretendCamera: RoomCamera {
    let view: UIView = {
        let v = UIView(), l = CAGradientLayer()
        l.colors = [UIColor(white: 0.5, alpha: 1).cgColor, UIColor(white: 0.36, alpha: 1).cgColor, UIColor(white: 0.28, alpha: 1).cgColor]
        l.frame = CGRect(x: 0, y: 0, width: 1000, height: 2000)
        v.layer.addSublayer(l)
        v.clipsToBounds = true
        return v
    }()
    var onEvent: ((CameraEvent) -> Void)?

    private var net: ScanNet?
    /// Where it looks, in turns around the room, and the pieces of the net it has still to come by.
    private var turn = 0.0, ahead: [(turn: Double, patch: ScanNet.Patch)] = []
    private var isWalking = false

    private let next: () -> ScannedRoom
    private var walk: Task<Void, Never>?
    private var room: ScannedRoom?
    private var needsPlace: Bool

    init(hasRooms: Bool, next: @escaping () -> ScannedRoom) {
        needsPlace = hasRooms
        self.next = next
        let net = ScanNet { [weak self] in self?.follow() }
        net.view.frame = view.bounds
        net.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(net.view)
        self.net = net
    }

    /// Turns on the spot in the middle of the room, once around in 12 seconds.
    private func follow() {
        guard let net, net.view.bounds.height > 0 else { return }
        if isWalking { turn += 1 / 720.0 }
        for a in ahead where a.turn < turn + 0.06 { net.put(a.patch) }
        ahead.removeAll { $0.turn < turn + 0.06 }
        let side = simd_quatf(angle: Float(-turn * 2 * .pi), axis: [0, 1, 0]), down = simd_quatf(angle: -0.35, axis: [1, 0, 0])
        var place = simd_float4x4(side * down)
        place.columns.3 = [0, 1.5, 0, 1]
        let h = Float(1 / tan(0.62)), w = h * Float(net.view.bounds.height / net.view.bounds.width)
        net.look(from: place, through: simd_float4x4(rows: [[w, 0, 0, 0], [0, h, 0, 0], [0, 0, -1, -0.1], [0, 0, -1, 0]]))
    }

    /// A net like the LiDAR's for a made-up room with a table in it: small triangles, never quite even.
    private func weave(_ r: ScannedRoom) {
        for id in net?.ids ?? [] { net?.drop(id) }
        ahead = []
        turn = 0
        let m = 0.3048, o = r.outline, c = SketchPoint(o.map(\.x).reduce(0, +) / Double(o.count), o.map(\.y).reduce(0, +) / Double(o.count))
        func sheet(_ a: SIMD3<Float>, _ u: SIMD3<Float>, _ v: SIMD3<Float>, _ keep: (SIMD3<Float>) -> Bool = { _ in true }) {
            let cell: Float = 0.065, w = Int(simd_length(u) / cell), h = Int(simd_length(v) / cell)
            for left in stride(from: 0, to: w, by: 14) {
                let right = min(left + 14, w), across = right - left + 1
                var points: [Float] = [], corners: [UInt32] = [], middle = SIMD3<Float>()
                for y in 0...h { for x in left...right {
                    let along: SIMD3<Float> = u * (Float(x) / Float(w)), up: SIMD3<Float> = v * (Float(y) / Float(h)), p = a + along + up
                    let off = { Float.random(in: -0.007...0.007) }
                    middle += p / Float(across * (h + 1))
                    points += [p.x + off(), p.y + off(), p.z + off()]
                    guard x < right, y < h, keep(p) else { continue }
                    let i = UInt32(y * across + x - left), n = UInt32(across)
                    corners += Bool.random() ? [i, i + 1, i + n, i + 1, i + n + 1, i + n] : [i, i + 1, i + n + 1, i, i + n + 1, i + n]
                } }
                let t = Double(atan2(middle.x, -middle.z)) / (2 * .pi)
                ahead.append((t < -0.05 ? t + 1 : t, .init(id: UUID(), place: matrix_identity_float4x4, points: points.withUnsafeBytes { Data($0) }, corners: corners.withUnsafeBytes { Data($0) })))
            }
        }
        func at(_ p: SketchPoint, _ y: Double) -> SIMD3<Float> { SIMD3(Float((p.x - c.x) * m), Float(y), Float((c.y - p.y) * m)) }
        for i in o.indices {
            let a = at(o[i], 0), b = at(o[(i + 1) % o.count], 0)
            sheet(a, b - a, [0, Float(r.ceiling * m), 0])
        }
        let xs = o.map { at($0, 0).x }, zs = o.map { at($0, 0).z }, low = SIMD3(xs.min()!, 0, zs.min()!)
        sheet(low, [xs.max()! - low.x, 0, 0], [0, 0, zs.max()! - low.z]) { p in SketchGeometry.inside(SketchPoint(Double(p.x) / m + c.x, c.y - Double(p.z) / m), o) }
        let t = SIMD3<Float>(-0.5, 0, -1.9), w = SIMD3<Float>(1.1, 0, 0), d = SIMD3<Float>(0, 0, 0.6), h = SIMD3<Float>(0, 0.75, 0)
        for (a, u, v) in [(t + h, w, d), (t + d, w, h), (t, d, h), (t + w, d, h)] { sheet(a, u, v) }
    }

    func scan() {
        let r = next()
        room = r
        weave(r)
        walk?.cancel()
        walk = Task { [weak self] in
            if self?.needsPlace == true { self?.onEvent?(.finding); try? await Task.sleep(for: .seconds(2)) }
            if Task.isCancelled { return }
            self?.needsPlace = false
            self?.onEvent?(.scanning)
            self?.isWalking = true
            for n in 1...4 {
                try? await Task.sleep(for: .seconds(0.7))
                if Task.isCancelled { return }
                let o = r.outline
                self?.onEvent?(.sees(RoomPieces(walls: (0..<n).map { .init(a: o[$0], b: o[($0 + 1) % o.count], height: r.ceiling) }, saw: r.saw)))
            }
        }
    }

    func finish() {
        walk?.cancel()
        isWalking = false
        let r = room
        Task { try? await Task.sleep(for: .seconds(0.8)); onEvent?(.finished(r, note: "")) }
    }

    func drop() { walk?.cancel(); isWalking = false }
    func end() { walk?.cancel(); onEvent = nil; net?.end() }
}
#endif
