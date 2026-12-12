import Foundation

/// One floor of a structure (first floor, second floor, basement…).
public struct Level: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var source: CaptureSource
    public var gradeStatus: GradeStatus
    /// Visual placement over other levels in the drawing. Never affects area.
    public var alignment: LevelAlignment
    /// Exterior outline. Scanned levels get it by offsetting the interior footprint
    /// (build step 2). Manual levels are taped on the outside, so their GLA areas
    /// already are exterior polygons and this stays nil.
    public var exteriorOutline: Polygon2D?
    public var areas: [Area]
    public var walls: [Wall]
    public var openings: [Opening]
    public var stairs: [Stair]
    /// Openings to the floor below (two-story foyers, open stairwells). Deducted from this level.
    public var openToBelow: [OpenToBelow]
    public var flags: [Flag]

    public init(
        id: UUID = UUID(),
        name: String,
        source: CaptureSource = .manual,
        gradeStatus: GradeStatus = .aboveGrade,
        alignment: LevelAlignment = .identity,
        exteriorOutline: Polygon2D? = nil,
        areas: [Area] = [],
        walls: [Wall] = [],
        openings: [Opening] = [],
        stairs: [Stair] = [],
        openToBelow: [OpenToBelow] = [],
        flags: [Flag] = []
    ) {
        self.id = id
        self.name = name
        self.source = source
        self.gradeStatus = gradeStatus
        self.alignment = alignment
        self.exteriorOutline = exteriorOutline
        self.areas = areas
        self.walls = walls
        self.openings = openings
        self.stairs = stairs
        self.openToBelow = openToBelow
        self.flags = flags
    }
}

public struct LevelAlignment: Codable, Hashable, Sendable {
    public var offset: Vector2D
    public var rotationDegrees: Double

    public init(offset: Vector2D = Vector2D(0, 0), rotationDegrees: Double = 0) {
        self.offset = offset
        self.rotationDegrees = rotationDegrees
    }

    public static let identity = LevelAlignment()

    public func apply(_ p: Point2D) -> Point2D {
        let r = rotationDegrees * .pi / 180
        let x = p.x * cos(r) - p.y * sin(r)
        let y = p.x * sin(r) + p.y * cos(r)
        return Point2D(x + offset.dx, y + offset.dy)
    }

    public func apply(_ polygon: Polygon2D) -> Polygon2D { Polygon2D(polygon.vertices.map(apply)) }
}

/// One measured area on a level: a room (scanned) or a sketch area (hand entry).
public struct Area: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var label: String
    public var type: AreaType
    public var polygon: Polygon2D
    public var basis: MeasurementBasis
    public var ceiling: CeilingInfo?
    /// How a finished area is reached from the rest of the dwelling. Drives the
    /// nonstandard / noncontinuous lines of the report.
    public var access: FinishedAccess
    /// Forces this area onto a specific report line (e.g. a low ceiling that is only under
    /// beams or ducts). Shown on the output with `overrideNote`.
    public var reportCategoryOverride: ReportCategory?
    public var overrideNote: String?
    public var source: CaptureSource
    /// The hand-entry lines that produced the polygon (e.g. ["R 42.5", "D 28", …]), kept for editing and audit.
    public var entryLines: [String]?
    /// Where the perimeter walk starts, so re-editing the sides keeps the shape in place.
    public var entryStart: Point2D?
    public var aiSuggestion: AILabelSuggestion?
    public var userConfirmed: Bool
    public var photoFileNames: [String]

    public init(
        id: UUID = UUID(),
        label: String,
        type: AreaType,
        polygon: Polygon2D,
        basis: MeasurementBasis = .exterior,
        ceiling: CeilingInfo? = nil,
        access: FinishedAccess = .direct,
        reportCategoryOverride: ReportCategory? = nil,
        overrideNote: String? = nil,
        source: CaptureSource = .manual,
        entryLines: [String]? = nil,
        entryStart: Point2D? = nil,
        aiSuggestion: AILabelSuggestion? = nil,
        userConfirmed: Bool = true,
        photoFileNames: [String] = []
    ) {
        self.id = id
        self.label = label
        self.type = type
        self.polygon = polygon
        self.basis = basis
        self.ceiling = ceiling
        self.access = access
        self.reportCategoryOverride = reportCategoryOverride
        self.overrideNote = overrideNote
        self.source = source
        self.entryLines = entryLines
        self.entryStart = entryStart
        self.aiSuggestion = aiSuggestion
        self.userConfirmed = userConfirmed
        self.photoFileNames = photoFileNames
    }
}

public enum MeasurementBasis: String, Codable, Hashable, Sendable {
    /// Measured to the exterior finished surface (taped outside, or offset from a scan). Used for GLA.
    case exterior
    /// Interior wall surfaces (a scanned room). Display only; never summed into GLA directly.
    case interior
}

/// What kind of space an area is. Drives which line of the area table it lands on.
public enum AreaType: String, Codable, Hashable, Sendable, CaseIterable {
    /// Finished living area. Above-grade on an above-grade level (GLA); reported separately below grade.
    case finished
    case garage
    case carport
    /// Arizona room. Reported on its own line, not in GLA. Change to `.finished` if it qualifies.
    case azRoom
    case porch
    case patio
    case balcony
    case unfinished
    case otherNonGLA

    public var displayName: String {
        switch self {
        case .finished: "Finished living area"
        case .garage: "Garage"
        case .carport: "Carport"
        case .azRoom: "AZ room"
        case .porch: "Porch"
        case .patio: "Patio"
        case .balcony: "Balcony"
        case .unfinished: "Unfinished"
        case .otherNonGLA: "Other (non-GLA)"
        }
    }

    public var isFinished: Bool { self == .finished }
}

/// How a finished area connects to the rest of the dwelling.
public enum FinishedAccess: String, Codable, Hashable, Sendable, CaseIterable {
    /// Reached through finished space. Normal case.
    case direct
    /// Reached only through unfinished space (unfinished hall, room or stair): nonstandard finished area.
    case throughUnfinished
    /// Attached but with no direct interior access (e.g. a casita off the garage): noncontinuous finished area.
    case noInteriorAccess

    public var displayName: String {
        switch self {
        case .direct: "Direct interior access"
        case .throughUnfinished: "Accessed through unfinished area"
        case .noInteriorAccess: "No direct interior access"
        }
    }
}

public struct CeilingInfo: Codable, Hashable, Sendable {
    /// Typical (flat) ceiling height in feet.
    public var heightFeet: Double
    /// Sloped ceilings: the portions of this area's floor (sq ft) under ceilings below 5 ft
    /// and at or above 7 ft. Entered by hand or computed from a scan later.
    public var sloped: SlopedCeiling?

    public init(heightFeet: Double, sloped: SlopedCeiling? = nil) {
        self.heightFeet = heightFeet
        self.sloped = sloped
    }
}

public struct SlopedCeiling: Codable, Hashable, Sendable {
    public var areaUnder5FeetSqFt: Double
    public var areaAtLeast7FeetSqFt: Double

    public init(areaUnder5FeetSqFt: Double, areaAtLeast7FeetSqFt: Double) {
        self.areaUnder5FeetSqFt = areaUnder5FeetSqFt
        self.areaAtLeast7FeetSqFt = areaAtLeast7FeetSqFt
    }
}

/// Placeholder for build step 4 (Claude labels). Never applied without the user confirming.
public struct AILabelSuggestion: Codable, Hashable, Sendable {
    public var label: String
    public var confidence: Double
    public var alternatives: [String]

    public init(label: String, confidence: Double, alternatives: [String]) {
        self.label = label
        self.confidence = confidence
        self.alternatives = alternatives
    }
}

public struct Wall: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var start: Point2D
    public var end: Point2D
    public var isExterior: Bool
    /// Overrides the job's exterior wall thickness for this wall (e.g. where siding meets stucco).
    public var exteriorThicknessOverrideInches: Double?

    public init(id: UUID = UUID(), start: Point2D, end: Point2D, isExterior: Bool, exteriorThicknessOverrideInches: Double? = nil) {
        self.id = id
        self.start = start
        self.end = end
        self.isExterior = isExterior
        self.exteriorThicknessOverrideInches = exteriorThicknessOverrideInches
    }
}

public struct Opening: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Hashable, Sendable { case door, window, opening }
    public var id: UUID
    public var kind: Kind
    public var start: Point2D
    public var end: Point2D

    public init(id: UUID = UUID(), kind: Kind, start: Point2D, end: Point2D) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
    }
}

public struct Stair: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var footprint: Polygon2D
    /// True when the stair goes down from this level. Stairs count on the level they descend from.
    public var descendsFromThisLevel: Bool

    public init(id: UUID = UUID(), footprint: Polygon2D, descendsFromThisLevel: Bool) {
        self.id = id
        self.footprint = footprint
        self.descendsFromThisLevel = descendsFromThisLevel
    }
}

public struct OpenToBelow: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var label: String
    public var polygon: Polygon2D

    public init(id: UUID = UUID(), label: String = "Open to below", polygon: Polygon2D) {
        self.id = id
        self.label = label
        self.polygon = polygon
    }
}

/// A warning on a level, from geometry checks, area rules or (later) AI. Dismissible.
public struct Flag: Codable, Hashable, Sendable, Identifiable {
    public enum Severity: String, Codable, Hashable, Sendable { case info, warning }
    public enum Origin: String, Codable, Hashable, Sendable { case geometry, areaRule, ai }

    public var id: UUID
    public var code: String
    public var message: String
    public var severity: Severity
    public var origin: Origin
    public var areaID: UUID?
    public var dismissed: Bool

    public init(id: UUID = UUID(), code: String, message: String, severity: Severity = .warning, origin: Origin, areaID: UUID? = nil, dismissed: Bool = false) {
        self.id = id
        self.code = code
        self.message = message
        self.severity = severity
        self.origin = origin
        self.areaID = areaID
        self.dismissed = dismissed
    }
}
