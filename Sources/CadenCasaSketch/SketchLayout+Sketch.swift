import CadenCasaCore
import CoreGraphics
import Foundation

private typealias G = SketchGeometry

extension SketchScale {
    func page(_ x: Double, _ y: Double) -> PagePoint { PagePoint(originX + x * perFoot, originY - y * perFoot) }
}

// The plain page for a job that was drawn in the sketcher. PLACEHOLDER, like the rest of the page (brief section 12).
extension SketchLayout {
    func panels(for doc: SketchDoc, _ report: SketchReport) -> [Panel] {
        doc.layers.compactMap { sheet in
            let areas = doc.onLayer(sheet.id), all = areas.flatMap(\.points)
            guard !areas.isEmpty else { return nil }
            return Panel(title: sheet.name, minX: all.map(\.x).min()!, minY: all.map(\.y).min()!, maxX: all.map(\.x).max()!, maxY: all.map(\.y).max()!) { g in
                drawing(of: areas, rooms: doc.rooms().filter { $0.label.layer == sheet.id }, doc, report, g)
            }
        }
    }

    private func drawing(of areas: [SketchArea], rooms: [(label: SketchLabel, text: String)], _ doc: SketchDoc, _ report: SketchReport, _ g: SketchScale) -> [SketchElement] {
        let net = report.relations.net
        var out: [SketchElement] = [], done = Set<EdgeKey>()
        for a in areas {
            for (p, q) in G.walls(a.points) where p.hidden { done.insert(EdgeKey(Point2D(p.x, p.y), Point2D(q.x, q.y))) }
        }
        let walls = areas.flatMap { SketchScene.stretches($0.points.map(g.screen), closed: true) }
        var taken = rooms.map { r in
            let p = g.screen(r.label.point)
            return SketchScene.Box(x: p.x, y: p.y, w: Double(r.text.count) * style.dimensionTextSize * 0.55, h: style.dimensionTextSize + 2)
        }
        for r in rooms {
            let p = g.page(r.label.x, r.label.y)
            out.append(.text(r.text, at: PagePoint(p.x, p.y + style.dimensionTextSize / 3), size: style.dimensionTextSize, bold: false, alignment: .center, rotationDegrees: 0))
        }
        for a in areas {
            let living = report.livingIDs.contains(a.id)
            let outline = Polygon2D(a.points.map { Point2D($0.x, $0.y) })
            out.append(.path(points: a.points.map { g.page($0.x, $0.y) }, closed: true, lineWidth: living ? style.glaLineWidth : style.otherLineWidth, dashed: !living, gray: 0))
            out += dimensions(outline, dimensioned: &done) { g.page($0.x, $0.y) }
            let size = SketchFormat.area(net[a.id] ?? 0) + " sq ft", h = style.labelTextSize + style.dimensionTextSize + 3
            let w = max(Double(a.name.count) * style.labelTextSize, Double(size.count) * style.dimensionTextSize) * 0.55
            let box = SketchScene.seat(a.points, cuts: doc.cuts(in: a), w, h, g, walls, taken).box
            taken.append(box)
            out.append(.text(a.name, at: PagePoint(box.x, box.y - h / 2 + style.labelTextSize), size: style.labelTextSize, bold: living, alignment: .center, rotationDegrees: 0))
            out.append(.text(size, at: PagePoint(box.x, box.y + h / 2 - 1), size: style.dimensionTextSize, bold: false, alignment: .center, rotationDegrees: 0))
        }
        return out
    }

    func tableRows(for doc: SketchDoc, _ report: SketchReport, _ declarations: [Declaration] = []) -> [TableRow] {
        let m = style.margin, right = style.pageWidth - style.margin
        let colLevel = m + 150, colCalc = m + 270
        var rows = [TableRow(cells: [("Area", m, .left), ("Level", colLevel, .left), ("Calculation", colCalc, .left), ("Sq ft", right, .right)], bold: true, rule: true)]
        for part in report.parts where !part.rows.isEmpty {
            rows.append(TableRow(cells: [(part.group.title, m, .left)], bold: true, rule: true))
            for r in part.rows {
                let gross = Polygon2D(r.area.points.map { Point2D($0.x, $0.y) })
                var calc = AreaCalculator.calculation(for: gross)
                let inside = gross.area - r.squareFeet
                if inside > 0.005 { calc.append("less \(SketchFormat.area(inside)) drawn inside it") }
                // a name or a type that is too long for its column goes on below, never into the next column
                let name = wrap(r.area.name, width: colLevel - m - 12), detail = wrap(r.detail, width: colCalc - colLevel - 6)
                let lines = (0..<max(1, name.count, detail.count, calc.count)).map { i in
                    [(name, m, "  "), (detail, colLevel, ""), (calc, colCalc, "")].compactMap { i < $0.0.count ? (text: $0.2 + $0.0[i], x: $0.1) : nil }
                }
                rows.append(TableRow(cells: lines[0].map { ($0.text, $0.x, .left) } + [(SketchFormat.area(r.squareFeet), right, .right)], extraLines: Array(lines.dropFirst())))
            }
            rows.append(TableRow(cells: [("  Total", m, .left), (ANSIRules.roundSquareFeet(part.total).formatted(.number), right, .right)], bold: true))
        }
        rows.append(TableRow(cells: [], rule: true))
        func say(_ t: String) { for line in wrap(t, width: right - m) { rows.append(TableRow(cells: [(line, m, .left)])) } }
        if !doc.labels.isEmpty {
            say("Rooms in the GLA: " + report.roomCounts + ".")
            if !report.otherRoomCounts.isEmpty { say(report.otherRoomCounts) }
        }
        for d in declarations { say("ANSI Z765 declaration: " + d.text) }
        say(ANSIRules.roundingStatement)
        for note in doc.sourceNotes { say(note) }
        if !report.warnings.isEmpty {
            rows.append(TableRow(cells: [("Flags", m, .left)], bold: true))
            // on the page the totals are above this note
            for w in report.warnings { say("• " + w.title + ". " + w.detail.replacingOccurrences(of: "any total below", with: "any total")) }
        }
        return rows
    }
}
