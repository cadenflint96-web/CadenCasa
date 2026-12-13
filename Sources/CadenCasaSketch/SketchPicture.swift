import CadenCasaCore
import SwiftUI

private typealias G = SketchGeometry

/// A small picture of one floor for the lists, with area names only where they fit.
public struct SketchPicture: View {
    var doc: SketchDoc, layer: String, padding: Double, names: Bool, lineWidth: Double

    public init(_ doc: SketchDoc, layer: String, padding: Double, names: Bool = false, lineWidth: Double = 1.5) {
        self.doc = doc
        self.layer = layer
        self.padding = padding
        self.names = names
        self.lineWidth = lineWidth
    }

    public var body: some View {
        Canvas { c, size in
            let all = doc.onLayer(layer)
            guard let g = SketchScale(fitting: all.flatMap(\.points), in: size, padding: padding) else { return }
            func path(_ f: (SketchArea) -> Bool) -> Path {
                Path { p in for a in all where f(a) { p.addLines(a.points.map(g.screen)); p.closeSubpath() } }
            }
            let solid = StrokeStyle(lineWidth: lineWidth, lineJoin: .round), apart = doc.strays().apart
            func living(_ a: SketchArea) -> Bool { a.isGLA && !apart.contains(a.id) }
            for (p, color) in [(path(living), Color.white), (path { $0.scope != nil && !living($0) }, Look.g200)] {
                c.fill(p, with: .color(color))
                c.stroke(p, with: .color(Look.ink), style: solid)
            }
            let open = path { $0.scope == nil }
            c.fill(open, with: .color(Look.warnSoft))
            c.stroke(open, with: .color(Look.warn), style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round, dash: [lineWidth * 3.4, lineWidth * 2.2]))
            if names {
                for n in Self.names(doc, layer, g) {
                    c.draw(Text(n.text).font(.system(size: 12, weight: .medium)).foregroundStyle(n.hasType ? Look.ink : Look.warn), at: n.box.center)
                }
            }
        }
        .accessibilityHidden(true)
    }

    struct Name { var text: String, hasType: Bool, box: SketchScene.Box }

    static func names(_ doc: SketchDoc, _ layer: String, _ g: SketchScale) -> [Name] {
        let all = doc.onLayer(layer), walls = all.flatMap { SketchScene.stretches($0.points.map(g.screen), closed: true) }
        var taken: [SketchScene.Box] = []
        return all.compactMap { a in
            let cuts = doc.cuts(in: a), m = g.screen(G.centroid(a.points)), f = G.centroid(a.points)
            let mid = SketchScene.Box(x: m.x, y: m.y, w: Double(a.name.count) * 6.6 + 4, h: 16)
            // the plain middle when it fits there, else the best free spot, else no name
            var box = mid
            if !G.inside(f, a.points) || walls.contains(where: mid.isCrossed) || cuts.contains(where: { G.inside(f, $0) }) || taken.contains(where: { $0.overlap(mid) > 0 }) {
                let at = SketchScene.seat(a.points, cuts: cuts, mid.w, mid.h, g, walls, taken)
                if at.cost >= 600 { return nil }
                box = at.box
            }
            taken.append(box)
            return Name(text: a.name, hasType: a.scope != nil, box: box)
        }
    }
}

/// One area on its own, next to its row in the totals.
public struct AreaPicture: View {
    var area: SketchArea, cuts: [[SketchPoint]], isLiving: Bool

    public init(_ area: SketchArea, cuts: [[SketchPoint]], isLiving: Bool) {
        self.area = area
        self.isLiving = isLiving
        self.cuts = cuts
    }

    public var body: some View {
        Canvas { c, size in
            guard let g = SketchScale(fitting: area.points, in: size, padding: 3) else { return }
            func path(_ o: [[SketchPoint]]) -> Path { Path { p in for k in o { p.addLines(k.map(g.screen)); p.closeSubpath() } } }
            c.fill(path([area.points]), with: .color(isLiving ? .white : Look.g100))
            c.stroke(path([area.points]), with: .color(Look.ink), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            c.fill(path(cuts), with: .color(.white))
            c.stroke(path(cuts), with: .color(Look.subtle), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
        }
        .accessibilityHidden(true)
    }
}

extension SketchScale {
    /// Nil when there is nothing to show.
    init?(fitting pts: [SketchPoint], in size: CGSize, padding: Double) {
        guard let x0 = pts.map(\.x).min(), let x1 = pts.map(\.x).max(), let y0 = pts.map(\.y).min(), let y1 = pts.map(\.y).max() else { return nil }
        let s = min((size.width - 2 * padding) / max(x1 - x0, 1), (size.height - 2 * padding) / max(y1 - y0, 1))
        guard s > 0 else { return nil }
        self.init(perFoot: s, originX: size.width / 2 - s * (x0 + x1) / 2, originY: size.height / 2 + s * (y0 + y1) / 2)
    }
}
