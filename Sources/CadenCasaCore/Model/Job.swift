import Foundation

/// One appraisal assignment. Saved as one JSON file (see `JobFolder`).
public struct Job: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var address: String
    public var orderNumber: String
    public var inspectionDate: Date?
    public var notes: String
    /// Exterior wall thickness in inches, taped at a door jamb. Applied only to scanned levels.
    public var defaultExteriorWallThicknessInches: Double
    public var wallThicknessPresets: [WallThicknessPreset]
    /// Levels and rooms from a scan, and from the first version's forms. The sketcher works on `sketch`.
    public var structures: [Structure]
    /// What was drawn in the sketcher. Nil until a job from the first version is converted or anything is drawn.
    public var sketch: SketchDoc?
    /// Nil: none applies, as for nearly every house.
    public var declarations: [Declaration]?

    public init(
        id: UUID = UUID(),
        address: String = "",
        orderNumber: String = "",
        inspectionDate: Date? = nil,
        notes: String = "",
        defaultExteriorWallThicknessInches: Double = 6,
        wallThicknessPresets: [WallThicknessPreset] = WallThicknessPreset.starterSet,
        structures: [Structure] = [],
        sketch: SketchDoc? = nil
    ) {
        self.id = id
        self.address = address
        self.orderNumber = orderNumber
        self.inspectionDate = inspectionDate
        self.notes = notes
        self.defaultExteriorWallThicknessInches = defaultExteriorWallThicknessInches
        self.wallThicknessPresets = wallThicknessPresets
        self.structures = structures
        self.sketch = sketch
    }

    public var defaultExteriorWallThicknessFeet: Double { defaultExteriorWallThicknessInches / 12 }

    /// The first part of the address, which is what a job is called everywhere.
    public var street: String {
        let t = address.split(separator: ",", maxSplits: 1).first.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        return t.isEmpty ? "New job" : t
    }

    /// What comes after the street.
    public var city: String {
        guard let comma = address.firstIndex(of: ",") else { return "" }
        return address[address.index(after: comma)...].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Nobody has put anything in it yet.
    public var isBlank: Bool {
        address.isEmpty && orderNumber.isEmpty && notes.isEmpty && structures.isEmpty && sketch?.isStarted != true && (sketch?.labels.isEmpty ?? true) && sketch?.scan == nil && declarations == nil
    }
}

/// A named wall thickness the user picks from on site.
public struct WallThicknessPreset: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var inches: Double

    public init(id: UUID = UUID(), name: String, inches: Double) {
        self.id = id
        self.name = name
        self.inches = inches
    }

    /// Placeholders only, until Caden sets real values from field measurements.
    public static let starterSet: [WallThicknessPreset] = [
        WallThicknessPreset(name: "Frame/stucco 2x4", inches: 5.5),
        WallThicknessPreset(name: "Frame/stucco 2x6", inches: 7.5),
        WallThicknessPreset(name: "Block", inches: 9.5),
    ]
}

/// A building on the site: the main house, a detached garage, a casita, a shed…
public struct Structure: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: StructureKind
    public var levels: [Level]

    public init(id: UUID = UUID(), name: String, kind: StructureKind, levels: [Level] = []) {
        self.id = id
        self.name = name
        self.kind = kind
        self.levels = levels
    }
}

public enum StructureKind: String, Codable, Hashable, Sendable, CaseIterable {
    case mainDwelling
    case detachedGarage
    case guestQuarters
    case shed
    case other

    public var displayName: String {
        switch self {
        case .mainDwelling: "Main dwelling"
        case .detachedGarage: "Detached garage"
        case .guestQuarters: "Guest quarters / casita"
        case .shed: "Shed"
        case .other: "Other structure"
        }
    }
}

public enum CaptureSource: String, Codable, Hashable, Sendable {
    case scanned
    case manual
}

public enum GradeStatus: String, Codable, Hashable, Sendable {
    case aboveGrade
    /// Wholly or partly below grade.
    case belowGrade
}
