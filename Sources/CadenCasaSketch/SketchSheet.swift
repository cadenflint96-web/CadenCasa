import CadenCasaCore
import SwiftUI

/// The working sheet. It only draws: every place and size was worked out by `SketchScene`.
public struct SketchSheet: View {
    var scene: SketchScene
    var hover: SketchScene.Outline

    /// `hover`: the wall under the mouse (Mac).
    public init(_ scene: SketchScene, hover: SketchScene.Outline = []) {
        self.scene = scene
        self.hover = hover
    }

    public var body: some View {
        Canvas { c, _ in
            let s = scene, big = s.writing > 1
            func path(_ outlines: [SketchScene.Outline], closed: Bool = true) -> Path {
                Path { p in for o in outlines where o.count > 1 { p.addLines(o); if closed { p.closeSubpath() } } }
            }
            func line(_ w: Double, _ dash: [Double] = [], round: Bool = false) -> StrokeStyle {
                StrokeStyle(lineWidth: w, lineCap: round ? .round : .butt, lineJoin: .round, dash: dash.map { CGFloat($0) })
            }
            func fill(_ o: [SketchScene.Outline], _ color: Color) { if !o.isEmpty { c.fill(path(o), with: .color(color)) } }
            func stroke(_ o: [SketchScene.Outline], _ color: Color, _ style: StrokeStyle, closed: Bool = false) {
                if !o.isEmpty { c.stroke(path(o, closed: closed), with: .color(color), style: style) }
            }

            stroke(s.otherFloors, Look.g300, line(1.5, [4, 3]), closed: true)
            fill(s.living, .white)
            fill(s.notLiving, Look.g100)
            fill(s.untyped, Look.warnSoft)
            fill([s.preview], Look.g200.opacity(0.6))
            fill(s.alongside, Look.accentSoft)
            if !s.picked.isEmpty { c.fill(path(s.picked), with: .color(Look.accentSoft2), style: FillStyle(eoFill: true)) }
            if big { fill([s.asked], Look.accentSoft2) }
            stroke(s.living + s.notLiving, Look.ink, line(2), closed: true)
            stroke(s.untyped, Look.warn, line(2, [7, 4]), closed: true)
            stroke(s.waysBack, Look.okDot, line(2.2, [0.1, 6], round: true))
            stroke([s.repeatLine], Look.action.opacity(0.4), line(2, [3, 5], round: true))
            stroke(s.open, Look.ink, line(2, round: true))
            stroke([hover], Look.accentLine, line(5, round: true))
            stroke(s.turns, Look.action, line(2.5, [6, 4], round: true))
            stroke([s.side], Look.action, line(5, round: true))
            if let w = s.waiting {
                stroke([w.legs], Look.subtle, line(1.2, [3, 3]))
                stroke([w.corner], Look.dot, line(1.5))
                stroke([w.line], Look.action, line(2.5, [6, 4], round: true))
            }

            func disc(_ p: CGPoint, _ d: Double, _ color: Color) {
                c.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(color))
            }
            func ring(_ p: CGPoint, _ d: Double, _ w: Double, _ color: Color, _ inside: Color = .white) {
                disc(p, d, inside)
                c.stroke(Path(ellipseIn: CGRect(x: p.x - (d - w) / 2, y: p.y - (d - w) / 2, width: d - w, height: d - w)), with: .color(color), lineWidth: w)
            }
            for d in s.dots {
                switch d.kind {
                case .inLine: disc(d.at, 7, Look.dotLight)
                case .corner: disc(d.at, 8, Look.dot)
                case .smallCorner: disc(d.at, 5, Look.dot)
                }
            }
            if let r = s.repeatDot { disc(r, 22, Look.action.opacity(0.2)); disc(r, 14, Look.action) }

            func write(_ t: String, _ size: Double, _ weight: Font.Weight, _ color: Color, at p: CGPoint, box: Color? = nil, pad: CGSize = .zero, round: Double = 4) {
                let text = c.resolve(Text(t).font(.system(size: size, weight: weight)).monospacedDigit().foregroundStyle(color))
                let m = text.measure(in: CGSize(width: 1000, height: 100))
                if let box {
                    let r = CGRect(x: p.x - m.width / 2 - pad.width, y: p.y - m.height / 2 - pad.height, width: m.width + 2 * pad.width, height: m.height + 2 * pad.height)
                    c.fill(Path(roundedRect: r, cornerRadius: min(round, r.height / 2)), with: .color(box))
                }
                c.draw(text, at: p)
            }
            let small = big ? 12.5 : 11.0
            for d in s.dimensions {
                write(d.text, small, .medium, d.isPicked ? .white : Look.ink2, at: d.box.center, box: d.isPicked ? Look.accent : nil, pad: CGSize(width: 3, height: 0))
            }
            for t in s.tags {
                switch t.kind {
                case .leg: write(t.text, small, .semibold, Look.muted, at: t.box.center)
                case .angle: write(t.text, small, .semibold, Look.ink2, at: t.box.center, box: Look.g100.opacity(0.95), pad: CGSize(width: 3, height: 0))
                case .wayBack: write(t.text, small, .semibold, Look.ok, at: t.box.center, box: .white, pad: CGSize(width: 3, height: 0))
                }
            }
            for a in s.names {
                let step = 14 * s.writing, n = a.lines.count + (a.note.isEmpty ? 1 : 2), color = a.hasType ? Look.ink : Look.warn
                var rows = a.lines.map { ($0, big ? 13.5 : 11.5, Font.Weight.semibold, color) } + [(a.squareFeet, small, .regular, color)]
                if !a.note.isEmpty { rows.append((a.note, small, .semibold, Look.warn)) }
                c.drawLayer { layer in
                    // a white glow keeps the name readable where a wall runs close by
                    for _ in 0..<2 { layer.addFilter(.shadow(color: .white, radius: 1.5)) }
                    for (i, r) in rows.enumerated() {
                        layer.draw(Text(r.0).font(.system(size: r.1, weight: r.2)).monospacedDigit().foregroundStyle(r.3),
                                   at: CGPoint(x: a.box.x, y: a.box.y + (Double(i) - Double(n - 1) / 2) * step))
                    }
                }
            }
            for r in s.rooms {
                write(r.text, small, .medium, r.isPicked ? .white : Look.g700, at: r.box.center, box: r.isPicked ? Look.accent : Look.g100, pad: CGSize(width: 6, height: 2), round: 6)
            }

            for p in s.openEnds { ring(p, 12, 2, Look.okDot) }
            for t in s.turns { ring(t[t.count - 1], 14, 2.5, Look.action) }
            if let w = s.waiting {
                ring(w.line[1], 14, 2.5, Look.action)
                write(w.text, 12, .semibold, .white, at: w.label, box: Look.accent, pad: CGSize(width: 7, height: 1.5), round: 99)
            }
            if let p = s.pen { ring(p, 20, 2.5, Look.okDot, Look.okDot.opacity(0.16)) }
            if let p = s.cursor {
                let cross = Path { k in k.addLines([CGPoint(x: p.x, y: p.y - 13), CGPoint(x: p.x, y: p.y + 13)]); k.addLines([CGPoint(x: p.x - 13, y: p.y), CGPoint(x: p.x + 13, y: p.y)]) }
                c.stroke(cross, with: .color(.white), lineWidth: 6)
                c.stroke(cross, with: .color(Look.ink), lineWidth: 2.5)
            }
        }
    }
}
