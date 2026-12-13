import Foundation
import CadenCasaCore

/// Lays out the sketch page(s) for a job: title block, drawing, area table.
/// PLACEHOLDER layout until brief section 12 is decided.
public struct SketchLayout {
    public var style: SketchStyle

    public init(style: SketchStyle = .placeholder) {
        self.style = style
    }

    public func pages(for job: Job, report: AreaReport? = nil) -> [SketchPage] {
        if let doc = job.sketch {
            let r = SketchReport(doc)
            return pages(for: job, gla: ANSIRules.roundSquareFeet(r.gla), panels: panels(for: doc, r), rows: tableRows(for: doc, r, job.declarations ?? []))
        }
        let report = report ?? AreaCalculator.report(for: job)
        return pages(for: job, gla: report.gla, panels: panels(for: job), rows: tableRows(for: report))
    }

    private func pages(for job: Job, gla: Int, panels: [Panel], rows: [TableRow]) -> [SketchPage] {
        var pages: [SketchPage] = []
        var page = SketchPage(width: style.pageWidth, height: style.pageHeight)
        var y = style.margin

        // Title block
        page.elements.append(.text(job.address.isEmpty ? "Untitled job" : job.address,
                                   at: PagePoint(style.margin, y), size: style.titleTextSize, bold: true, alignment: .left, rotationDegrees: 0))
        if !job.orderNumber.isEmpty {
            page.elements.append(.text("Order \(job.orderNumber)", at: PagePoint(style.pageWidth - style.margin, y),
                                       size: style.tableTextSize, bold: false, alignment: .right, rotationDegrees: 0))
        }
        y += style.titleTextSize + 4
        page.elements.append(.text("GLA \(gla.formatted(.number)) sq ft (ANSI Z765-2021)",
                                   at: PagePoint(style.margin, y), size: style.tableTextSize + 1, bold: true, alignment: .left, rotationDegrees: 0))
        y += style.tableTextSize + 10

        // Drawing
        let printableHeight = style.pageHeight - 2 * style.margin
        let drawingRect = (x: style.margin, y: y, w: style.pageWidth - 2 * style.margin, h: printableHeight * style.drawingFraction)
        page.elements += drawing(panels, in: drawingRect)
        y = drawingRect.y + drawingRect.h + 12

        // Area table (continues onto more pages as needed)
        let rowHeight = style.tableTextSize + 3
        for row in rows {
            // line by line: a long calculation goes on at the top of the next page
            for line in 0..<row.lineCount {
                if y + rowHeight > style.pageHeight - style.margin {
                    pages.append(page)
                    page = SketchPage(width: style.pageWidth, height: style.pageHeight)
                    y = style.margin
                }
                page.elements += row.elements(line: line, at: y, style: style)
                y += rowHeight
            }
        }
        pages.append(page)
        return pages
    }

    /// Just the drawing, no title or table. Used for on-screen previews.
    public func drawingPage(for job: Job, width: Double, height: Double, inset: Double = 8) -> SketchPage {
        SketchPage(width: width, height: height,
                   elements: drawing(job.sketch.map { panels(for: $0, SketchReport($0)) } ?? panels(for: job), in: (x: inset, y: inset, w: width - 2 * inset, h: height - 2 * inset)))
    }

    // MARK: Drawing

    struct Panel {
        var title: String
        var minX: Double, minY: Double, maxX: Double, maxY: Double
        var width: Double { maxX - minX }
        var height: Double { maxY - minY }
        var draw: (SketchScale) -> [SketchElement]
    }

    func panels(for job: Job) -> [Panel] {
        var result: [Panel] = []
        for structure in job.structures {
            for level in structure.levels {
                let measured = level.areas.filter { $0.basis == .exterior && $0.polygon.count >= 3 }
                guard !measured.isEmpty else { continue }
                let lineResult = AreaCalculator.lines(for: level)
                let glaIDs = Set(lineResult.lines.filter { $0.category.isGLA }.map(\.id))
                let polys = measured.map { (area: $0, polygon: level.alignment.apply($0.polygon), isGLA: glaIDs.contains($0.id)) }
                let holes = level.openToBelow.map { level.alignment.apply($0.polygon) }
                let all = polys.flatMap(\.polygon.vertices)
                result.append(Panel(
                    title: "\(structure.name): \(level.name)",
                    minX: all.map(\.x).min()!, minY: all.map(\.y).min()!,
                    maxX: all.map(\.x).max()!, maxY: all.map(\.y).max()!) { g in
                        func map(_ p: Point2D) -> PagePoint { g.page(p.x, p.y) }
                        var out: [SketchElement] = [], dimensioned = Set<EdgeKey>()
                        for item in polys { out += areaElements(item.area, polygon: item.polygon, isGLA: item.isGLA, dimensioned: &dimensioned, map: map) }
                        for hole in holes {
                            out.append(.path(points: hole.vertices.map(map), closed: true, lineWidth: style.otherLineWidth, dashed: true, gray: 0.4))
                            out.append(.text("Open to below", at: map(hole.centroid), size: style.dimensionTextSize, bold: false, alignment: .center, rotationDegrees: 0))
                        }
                        return out
                    })
            }
        }
        return result
    }

    func drawing(_ panels: [Panel], in rect: (x: Double, y: Double, w: Double, h: Double)) -> [SketchElement] {
        guard !panels.isEmpty else {
            return [.text("No areas entered yet.", at: PagePoint(rect.x + rect.w / 2, rect.y + rect.h / 2),
                          size: style.labelTextSize, bold: false, alignment: .center, rotationDegrees: 0)]
        }
        // Space around each panel for dimensions (points) and between panels (feet are scaled).
        let pad = 22.0, titleSpace = 14.0

        // Try 1…n rows; keep the arrangement with the largest uniform scale (points per foot).
        var best: (scale: Double, rows: [[Int]]) = (0, [])
        for rowCount in 1...panels.count {
            let perRow = Int((Double(panels.count) / Double(rowCount)).rounded(.up))
            let rows = stride(from: 0, to: panels.count, by: perRow).map { Array($0..<min($0 + perRow, panels.count)) }
            var scale = Double.infinity
            var fixedH = 0.0, feetH = 0.0
            for row in rows {
                let feetW = row.reduce(0) { $0 + panels[$1].width }
                let fixedW = Double(row.count) * 2 * pad
                scale = min(scale, (rect.w - fixedW) / max(feetW, 0.01))
                feetH += row.map { panels[$0].height }.max() ?? 0
                fixedH += 2 * pad + titleSpace
            }
            scale = min(scale, (rect.h - fixedH) / max(feetH, 0.01))
            if scale > best.scale { best = (scale, rows) }
        }
        let scale = min(best.scale, 12)   // don't blow small sketches up past 1" = 6 ft

        var elements: [SketchElement] = []
        var y = rect.y
        for row in best.rows {
            var x = rect.x
            let rowH = (row.map { panels[$0].height }.max() ?? 0) * scale
            for index in row {
                let panel = panels[index]
                let ox = x + pad, oy = y + titleSpace + pad
                elements.append(.text(panel.title, at: PagePoint(ox, y), size: style.labelTextSize, bold: true, alignment: .left, rotationDegrees: 0))
                elements += panel.draw(SketchScale(perFoot: scale, originX: ox - panel.minX * scale, originY: oy + panel.maxY * scale))
                x += panel.width * scale + 2 * pad
            }
            y += rowH + 2 * pad + titleSpace
        }
        return elements
    }

    /// An edge regardless of direction, to avoid dimensioning a shared wall twice.
    struct EdgeKey: Hashable {
        var a: [Int], b: [Int]
        init(_ e: Polygon2D.Edge) { self.init(e.start, e.end) }
        init(_ s: Point2D, _ e: Point2D) {
            let p = [Int((s.x * 100).rounded()), Int((s.y * 100).rounded())]
            let q = [Int((e.x * 100).rounded()), Int((e.y * 100).rounded())]
            (a, b) = p.lexicographicallyPrecedes(q) ? (p, q) : (q, p)
        }
    }

    func areaElements(_ area: Area, polygon: Polygon2D, isGLA: Bool, dimensioned: inout Set<EdgeKey>, map: (Point2D) -> PagePoint) -> [SketchElement] {
        var out: [SketchElement] = []
        out.append(.path(points: polygon.vertices.map(map), closed: true,
                         lineWidth: isGLA ? style.glaLineWidth : style.otherLineWidth,
                         dashed: !isGLA, gray: 0))
        let c = map(polygon.centroid)
        out.append(.text(area.label, at: c, size: style.labelTextSize, bold: isGLA, alignment: .center, rotationDegrees: 0))
        out.append(.text(String(format: "%.1f sq ft", polygon.area), at: PagePoint(c.x, c.y + style.labelTextSize + 1),
                         size: style.dimensionTextSize, bold: false, alignment: .center, rotationDegrees: 0))

        out += dimensions(polygon, dimensioned: &dimensioned, map: map)
        return out
    }

    /// A dimension on every side, outside the shape.
    func dimensions(_ polygon: Polygon2D, dimensioned: inout Set<EdgeKey>, map: (Point2D) -> PagePoint) -> [SketchElement] {
        var out: [SketchElement] = []
        for edge in polygon.counterClockwise.edges where edge.length >= 0.5 {
            guard dimensioned.insert(EdgeKey(edge)).inserted else { continue }
            let mid = map(edge.midpoint)
            let n = edge.vector.normalized.rightNormal          // outward, in plan coordinates
            let offset = 7.0
            let at = PagePoint(mid.x + n.dx * offset, mid.y - n.dy * offset + style.dimensionTextSize / 3)
            let vertical = abs(edge.vector.dx) < abs(edge.vector.dy)
            let text = String(format: "%.1f'", ANSIRules.roundDimension(edge.length))
            out.append(.text(text, at: at, size: style.dimensionTextSize, bold: false, alignment: .center,
                             rotationDegrees: vertical ? -90 : 0))
        }
        return out
    }

    // MARK: Area table

    struct TableRow {
        var cells: [(text: String, x: Double, alignment: TextAlignment)]
        /// Each of them can have text in more than one column.
        var extraLines: [[(text: String, x: Double)]] = []
        var bold = false
        var rule = false
        var lineCount: Int { 1 + extraLines.count }

        /// Line 0 is the row itself, the others are its extra lines.
        func elements(line: Int, at y: Double, style: SketchStyle) -> [SketchElement] {
            let baseline = y + style.tableTextSize
            if line > 0 {
                return extraLines[line - 1].map { .text($0.text, at: PagePoint($0.x, baseline), size: style.tableTextSize, bold: false, alignment: .left, rotationDegrees: 0) }
            }
            var e: [SketchElement] = []
            if rule {
                e.append(.path(points: [PagePoint(style.margin, y - 2), PagePoint(style.pageWidth - style.margin, y - 2)],
                               closed: false, lineWidth: 0.5, dashed: false, gray: 0))
            }
            for c in cells {
                e.append(.text(c.text, at: PagePoint(c.x, baseline), size: style.tableTextSize, bold: bold, alignment: c.alignment, rotationDegrees: 0))
            }
            return e
        }
    }

    func tableRows(for report: AreaReport) -> [TableRow] {
        let m = style.margin, right = style.pageWidth - style.margin
        let colArea = m, colLevel = m + 150, colCalc = m + 240, colSource = right - 90
        var rows: [TableRow] = []
        rows.append(TableRow(cells: [("Area", colArea, .left), ("Level", colLevel, .left), ("Calculation", colCalc, .left),
                                     ("Method", colSource, .left), ("Sq ft", right, .right)], bold: true, rule: true))
        for s in report.structures {
            rows.append(TableRow(cells: [("\(s.name) (\(s.kind.displayName))", colArea, .left)], bold: true, rule: true))
            for category in s.categories {
                let name = category.displayName(in: s.kind)
                rows.append(TableRow(cells: [(name, colArea, .left)], bold: true))
                for line in s.lines where line.category == category {
                    var calc = line.calculation
                    let first = calc.isEmpty ? "" : calc.removeFirst()
                    var extra = calc.map { (text: $0, x: colCalc) }
                    if let note = line.note { extra.append((text: "Note: \(note)", x: colCalc)) }
                    rows.append(TableRow(
                        cells: [("  " + line.label, colArea, .left), (line.levelName, colLevel, .left), (first, colCalc, .left),
                                (line.isDeduction ? "" : (line.source == .scanned ? "LiDAR" : "Tape"), colSource, .left),
                                (String(format: "%.1f", line.squareFeet), right, .right)],
                        extraLines: extra.map { [$0] }))
                }
                rows.append(TableRow(cells: [("  Total \(name)", colArea, .left),
                                             ((s.totals[category] ?? 0).formatted(.number), right, .right)], bold: true))
            }
        }
        rows.append(TableRow(cells: [], rule: true))
        for statement in [report.roundingStatement, report.measurementMethodStatement] {
            for chunk in wrap(statement, width: right - m) {
                rows.append(TableRow(cells: [(chunk, m, .left)]))
            }
        }
        let warnings = report.flags.filter { !$0.dismissed && $0.severity == .warning }
        if !warnings.isEmpty {
            rows.append(TableRow(cells: [("Flags", m, .left)], bold: true))
            for f in warnings {
                for chunk in wrap("• " + f.message, width: right - m) { rows.append(TableRow(cells: [(chunk, m, .left)])) }
            }
        }
        return rows
    }

    /// Rough word wrap using an average glyph width. Good enough for the placeholder.
    func wrap(_ text: String, width: Double) -> [String] {
        let maxChars = max(20, Int(width / (style.tableTextSize * 0.5)))
        var lines: [String] = [], current = ""
        for word in text.split(separator: " ") {
            if current.count + word.count + 1 > maxChars, !current.isEmpty {
                lines.append(current)
                current = ""
            }
            current += current.isEmpty ? String(word) : " " + word
        }
        if !current.isEmpty { lines.append(current) }
        return lines
    }
}
