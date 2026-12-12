#if canImport(SwiftUI)
import SwiftUI
import CadenCasaCore

/// Draws a `SketchPage` on screen, scaled to fit. Same primitives as the PDF, so the
/// preview matches the export. PLACEHOLDER style (brief section 12).
public struct SketchCanvasView: View {
    public var page: SketchPage

    public init(page: SketchPage) {
        self.page = page
    }

    public var body: some View {
        Canvas { context, size in
            let scale = min(size.width / page.width, size.height / page.height)
            let ox = (size.width - page.width * scale) / 2
            let oy = (size.height - page.height * scale) / 2
            func map(_ p: PagePoint) -> CGPoint { CGPoint(x: ox + p.x * scale, y: oy + p.y * scale) }

            for element in page.elements {
                switch element {
                case let .path(points, closed, lineWidth, dashed, gray):
                    guard let first = points.first else { continue }
                    var path = Path()
                    path.move(to: map(first))
                    for p in points.dropFirst() { path.addLine(to: map(p)) }
                    if closed { path.closeSubpath() }
                    let style = StrokeStyle(lineWidth: max(lineWidth * scale, 0.5), lineJoin: .miter,
                                            dash: dashed ? [4 * scale, 2 * scale] : [])
                    context.stroke(path, with: .color(Color(white: gray)), style: style)

                case let .text(string, at, size, bold, alignment, rotation):
                    let anchor: UnitPoint = switch alignment {
                    case .left: .bottomLeading
                    case .center: .bottom
                    case .right: .bottomTrailing
                    }
                    let text = Text(string).font(.system(size: max(size * scale, 4), weight: bold ? .bold : .regular))
                    var ctx = context
                    let pt = map(at)
                    ctx.translateBy(x: pt.x, y: pt.y)
                    ctx.rotate(by: .degrees(rotation))
                    ctx.draw(text, at: .zero, anchor: anchor)
                }
            }
        }
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}
#endif
