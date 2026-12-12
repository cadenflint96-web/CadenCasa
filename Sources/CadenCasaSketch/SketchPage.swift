import Foundation

// PLACEHOLDER STYLE. The sketch page design (brief section 12) is not decided yet.
// Everything visual lives in this module: `SketchStyle` for weights and fonts,
// `SketchLayout` for placement, and the renderers that draw `SketchPage`s.
// The model and area math never depend on it, so it can be redesigned freely.

/// A point on the page, in PDF points (1/72 inch). Origin top-left, y grows downward.
public struct PagePoint: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// Drawing primitives. Renderers (PDF, SwiftUI preview, PNG) only need to know these.
public enum SketchElement: Hashable, Sendable {
    case path(points: [PagePoint], closed: Bool, lineWidth: Double, dashed: Bool, gray: Double)
    case text(String, at: PagePoint, size: Double, bold: Bool, alignment: TextAlignment, rotationDegrees: Double)
}

public enum TextAlignment: String, Hashable, Sendable { case left, center, right }

public struct SketchPage: Hashable, Sendable {
    public var width: Double
    public var height: Double
    public var elements: [SketchElement]

    public init(width: Double, height: Double, elements: [SketchElement] = []) {
        self.width = width
        self.height = height
        self.elements = elements
    }

    public var texts: [String] {
        elements.compactMap { if case let .text(s, _, _, _, _, _) = $0 { return s } else { return nil } }
    }
}

/// Placeholder visual settings. Change these, not the layout code, for quick tweaks.
public struct SketchStyle: Hashable, Sendable {
    public var pageWidth = 612.0        // US Letter. VERIFY: page size/margins Aivre expects.
    public var pageHeight = 792.0
    public var margin = 36.0
    public var glaLineWidth = 1.5
    public var otherLineWidth = 0.75
    public var dimensionTextSize = 7.0
    public var labelTextSize = 8.0
    public var tableTextSize = 8.0
    public var titleTextSize = 12.0
    /// Fraction of the printable height given to the drawing on page 1.
    public var drawingFraction = 0.55

    public init() {}
    public static let placeholder = SketchStyle()
}
