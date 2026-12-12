import Foundation
import CadenCasaCore

#if canImport(CoreGraphics) && canImport(CoreText)
import CoreGraphics
import CoreText

/// Draws `SketchPage`s into a PDF with Core Graphics. Apple platforms only.
public enum PDFRenderer {
    public static func pdfData(for job: Job, layout: SketchLayout = SketchLayout()) -> Data {
        pdfData(pages: layout.pages(for: job), title: job.address)
    }

    public static func pdfData(pages: [SketchPage], title: String = "Sketch") -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return Data() }
        var box = CGRect(x: 0, y: 0, width: pages.first?.width ?? 612, height: pages.first?.height ?? 792)
        let info: [CFString: Any] = [kCGPDFContextTitle: title, kCGPDFContextCreator: "CadenCasa"]
        guard let ctx = CGContext(consumer: consumer, mediaBox: &box, info as CFDictionary) else { return Data() }
        for page in pages {
            var mediaBox = CGRect(x: 0, y: 0, width: page.width, height: page.height)
            let pageInfo: [CFString: Any] = [kCGPDFContextMediaBox: NSData(bytes: &mediaBox, length: MemoryLayout<CGRect>.size)]
            ctx.beginPDFPage(pageInfo as CFDictionary)
            draw(page, in: ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }

    /// Draws one page into any Core Graphics context whose origin is bottom-left (PDF, bitmap).
    public static func draw(_ page: SketchPage, in ctx: CGContext) {
        func flip(_ p: PagePoint) -> CGPoint { CGPoint(x: p.x, y: page.height - p.y) }
        for element in page.elements {
            switch element {
            case let .path(points, closed, lineWidth, dashed, gray):
                guard let first = points.first else { continue }
                ctx.saveGState()
                ctx.setLineWidth(lineWidth)
                ctx.setStrokeColor(CGColor(gray: gray, alpha: 1))
                ctx.setLineJoin(.miter)
                if dashed { ctx.setLineDash(phase: 0, lengths: [4, 2]) }
                ctx.move(to: flip(first))
                for p in points.dropFirst() { ctx.addLine(to: flip(p)) }
                if closed { ctx.closePath() }
                ctx.strokePath()
                ctx.restoreGState()

            case let .text(string, at, size, bold, alignment, rotation):
                let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
                let attrs: [NSAttributedString.Key: Any] = [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
                ]
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attrs))
                let width = CTLineGetTypographicBounds(line, nil, nil, nil)
                let dx: Double = switch alignment {
                case .left: 0
                case .center: -width / 2
                case .right: -width
                }
                ctx.saveGState()
                ctx.setFillColor(CGColor(gray: 0, alpha: 1))
                let origin = flip(at)
                ctx.translateBy(x: origin.x, y: origin.y)
                // Page rotation is clockwise-positive with y down; CG is counter-clockwise with y up.
                ctx.rotate(by: -rotation * .pi / 180)
                ctx.textPosition = CGPoint(x: dx, y: 0)
                CTLineDraw(line, ctx)
                ctx.restoreGState()
            }
        }
    }
}
#endif
