import Foundation

/// Writes `SketchPage`s as SVG. Works on every platform (used for previews in tests,
/// and a starting point for the PNG export).
public enum SVGRenderer {
    public static func svg(for page: SketchPage) -> String {
        var out = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(page.width)\" height=\"\(page.height)\" viewBox=\"0 0 \(page.width) \(page.height)\">\n"
        out += "<rect width=\"100%\" height=\"100%\" fill=\"white\"/>\n"
        for element in page.elements {
            switch element {
            case let .path(points, closed, lineWidth, dashed, gray):
                let d = points.enumerated().map { "\($0.offset == 0 ? "M" : "L")\(f($0.element.x)) \(f($0.element.y))" }.joined(separator: " ") + (closed ? " Z" : "")
                let g = Int(gray * 255)
                out += "<path d=\"\(d)\" fill=\"none\" stroke=\"rgb(\(g),\(g),\(g))\" stroke-width=\"\(lineWidth)\" stroke-linejoin=\"miter\"\(dashed ? " stroke-dasharray=\"4 2\"" : "")/>\n"
            case let .text(string, at, size, bold, alignment, rotation):
                let anchor = switch alignment { case .left: "start"; case .center: "middle"; case .right: "end" }
                let transform = rotation != 0 ? " transform=\"rotate(\(f(rotation)) \(f(at.x)) \(f(at.y)))\"" : ""
                out += "<text x=\"\(f(at.x))\" y=\"\(f(at.y))\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"\(size)\"\(bold ? " font-weight=\"bold\"" : "") text-anchor=\"\(anchor)\"\(transform)>\(escape(string))</text>\n"
            }
        }
        return out + "</svg>\n"
    }

    static func f(_ v: Double) -> String { String(format: "%.2f", v) }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
}
