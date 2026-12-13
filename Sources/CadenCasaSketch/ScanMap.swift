import CadenCasaCore
import SwiftUI

/// The small map over the camera: the rooms that are saved, the walls of this one as they are found, and where the phone is
/// and points. Made after the picture Caden sent on 2026-12-13.
public struct ScanMap: View {
    static let mint = Look.hex(0x65ffc1), blue = Look.hex(0x3b8cff)

    var saved: [[SketchPoint]], live: RoomPieces, pose: ScanPose?

    /// `pose`: nil while the phone doesn't know its place.
    public init(saved: [[SketchPoint]], live: RoomPieces, pose: ScanPose?) {
        self.saved = saved
        self.live = live
        self.pose = pose
    }

    public var body: some View {
        GeometryReader { geo in
            let w = Self.window(saved.flatMap { $0 } + live.walls.flatMap { [$0.a, $0.b] }, around: pose?.at)
            if let g = SketchScale(fitting: w, in: geo.size, padding: 8) {
                ZStack(alignment: .topLeading) {
                    Lines(saved: saved, live: live, window: w).equatable()
                    if let pose {
                        ViewCone().frame(width: 56, height: 56).rotationEffect(.degrees(pose.heading)).position(g.screen(pose.at))
                        Circle().fill(Self.blue).strokeBorder(.white, lineWidth: 2).frame(width: 12, height: 12).position(g.screen(pose.at))
                    }
                }
                // the phone says where it is about ten times a second
                .animation(.linear(duration: 0.1), value: pose)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    /// Two corners of what the map shows: everything there is, and at least 8 ft around the phone. In steps of 4 ft, so the
    /// map stands still while someone walks around a room.
    static func window(_ pts: [SketchPoint], around here: SketchPoint?) -> [SketchPoint] {
        let all = pts + (here.map { [SketchPoint($0.x - 8, $0.y - 8), SketchPoint($0.x + 8, $0.y + 8)] } ?? [])
        guard let x0 = all.map(\.x).min(), let x1 = all.map(\.x).max(), let y0 = all.map(\.y).min(), let y1 = all.map(\.y).max() else { return [SketchPoint(-8, -8), SketchPoint(8, 8)] }
        func down(_ v: Double) -> Double { (v / 4).rounded(.down) * 4 }
        func up(_ v: Double) -> Double { (v / 4).rounded(.up) * 4 }
        return [SketchPoint(down(x0), down(y0)), SketchPoint(up(x1), up(y1))]
    }

    /// Drawn again only when there is something new, not each time the phone moves.
    private struct Lines: View, Equatable {
        var saved: [[SketchPoint]], live: RoomPieces, window: [SketchPoint]

        var body: some View {
            Canvas { c, size in
                guard let g = SketchScale(fitting: window, in: size, padding: 8) else { return }
                // a line each foot, or each 2, 4, 8 … where they would come too close
                var step = 1.0
                while step * g.perFoot < 10 { step *= 2 }
                let a = g.feet(CGPoint(x: 0, y: size.height)), b = g.feet(CGPoint(x: size.width, y: 0))
                var grid = Path()
                for x in stride(from: (a.x / step).rounded(.up) * step, through: b.x, by: step) {
                    let p = g.screen(SketchPoint(x, 0)).x
                    grid.move(to: CGPoint(x: p, y: 0)); grid.addLine(to: CGPoint(x: p, y: size.height))
                }
                for y in stride(from: (a.y / step).rounded(.up) * step, through: b.y, by: step) {
                    let p = g.screen(SketchPoint(0, y)).y
                    grid.move(to: CGPoint(x: 0, y: p)); grid.addLine(to: CGPoint(x: size.width, y: p))
                }
                c.stroke(grid, with: .color(.white.opacity(0.13)), lineWidth: 0.5)

                func shape(_ o: [SketchPoint]) -> Path { Path { p in p.addLines(o.map(g.screen)); p.closeSubpath() } }
                for o in saved where o.count > 2 {
                    c.fill(shape(o), with: .color(.white.opacity(0.14)))
                    c.stroke(shape(o), with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
                if let o = live.loop { c.fill(shape(o), with: .color(ScanMap.mint.opacity(0.16))) }
                let walls = Path { p in for w in live.walls { p.move(to: g.screen(w.a)); p.addLine(to: g.screen(w.b)) } }
                c.stroke(walls, with: .color(ScanMap.mint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
        }
    }

    /// What the camera sees: a slice that fades out, pointing up.
    private struct ViewCone: View {
        var body: some View {
            Canvas { c, size in
                let m = CGPoint(x: size.width / 2, y: size.height / 2), r = size.width / 2
                let slice = Path { p in
                    p.move(to: m)
                    p.addArc(center: m, radius: r, startAngle: .degrees(-120), endAngle: .degrees(-60), clockwise: false)
                    p.closeSubpath()
                }
                c.fill(slice, with: .radialGradient(Gradient(colors: [.white.opacity(0.85), .white.opacity(0.08)]), center: m, startRadius: 0, endRadius: r))
            }
        }
    }
}
