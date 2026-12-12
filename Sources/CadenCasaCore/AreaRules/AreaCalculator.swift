import Foundation

/// One line of the area table, with its working shown.
public struct AreaLine: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var label: String
    public var levelName: String
    public var category: ReportCategory
    public var source: CaptureSource
    /// Working, e.g. ["42.5 × 28.0 = 1,190.0", "12.0 × 10.0 = 120.0"]. Deductions are negative lines.
    public var calculation: [String]
    /// Unrounded square feet (negative for deductions such as open-to-below).
    public var squareFeet: Double
    public var perimeter: Double
    public var isDeduction: Bool
    public var note: String?
}

/// A structure's area lines and totals.
public struct StructureAreaReport: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: StructureKind
    public var lines: [AreaLine]

    /// Unrounded total per category.
    public var rawTotals: [ReportCategory: Double] {
        lines.reduce(into: [:]) { $0[$1.category, default: 0] += $1.squareFeet }
    }

    /// Whole square feet per category, rounded once from the unrounded sum.
    public var totals: [ReportCategory: Int] { rawTotals.mapValues(ANSIRules.roundSquareFeet) }

    /// Categories present, in table order.
    public var categories: [ReportCategory] {
        let present = Set(lines.map(\.category))
        return ReportCategory.allCases.filter(present.contains)
    }
}

/// Everything the area table, PDF and summary need for a job.
public struct AreaReport: Hashable, Sendable {
    public var structures: [StructureAreaReport]
    public var flags: [Flag]
    public var roundingStatement: String
    public var measurementMethodStatement: String

    /// GLA of the main dwelling(s), whole sq ft. Detached structures (including ADUs) are never in it.
    public var gla: Int {
        let raw = structures.filter { $0.kind == .mainDwelling }
            .reduce(0.0) { $0 + ($1.rawTotals[.finishedAboveGrade] ?? 0) }
        return ANSIRules.roundSquareFeet(raw)
    }

    /// Main-dwelling total for one category, whole sq ft.
    public func mainDwellingTotal(_ category: ReportCategory) -> Int {
        let raw = structures.filter { $0.kind == .mainDwelling }
            .reduce(0.0) { $0 + ($1.rawTotals[category] ?? 0) }
        return ANSIRules.roundSquareFeet(raw)
    }
}

/// Turns a job into an ANSI area report. Pure, deterministic, no AI.
public enum AreaCalculator {
    public static func report(for job: Job) -> AreaReport {
        var flags: [Flag] = []
        var structureReports: [StructureAreaReport] = []
        var scannedLabels: [String] = [], manualLabels: [String] = []

        for structure in job.structures {
            var structureLines: [AreaLine] = []
            for level in structure.levels {
                let result = lines(for: level)
                structureLines += result.lines
                flags += result.flags
                let tag = "\(structure.name) \(level.name)"
                if level.areas.contains(where: { $0.source == .scanned }) { scannedLabels.append(tag) }
                if level.areas.contains(where: { $0.source == .manual }) { manualLabels.append(tag) }
            }
            structureReports.append(StructureAreaReport(id: structure.id, name: structure.name, kind: structure.kind, lines: structureLines))
        }

        return AreaReport(
            structures: structureReports,
            flags: flags,
            roundingStatement: ANSIRules.roundingStatement,
            measurementMethodStatement: methodStatement(scanned: scannedLabels, manual: manualLabels)
        )
    }

    static func methodStatement(scanned: [String], manual: [String]) -> String {
        var parts: [String] = []
        if !manual.isEmpty { parts.append("Hand-measured (exterior tape): " + manual.joined(separator: ", ") + ".") }
        if !scanned.isEmpty { parts.append("LiDAR-scanned, exterior wall thickness added: " + scanned.joined(separator: ", ") + ".") }
        return parts.isEmpty ? "No measured areas." : parts.joined(separator: " ")
    }

    /// Area lines and rule flags for one level.
    public static func lines(for level: Level) -> (lines: [AreaLine], flags: [Flag]) {
        var lines: [AreaLine] = []
        var flags: [Flag] = []

        // Only exterior-basis polygons are measured areas. Interior (scanned room) polygons are display only.
        let measured = level.areas.filter { $0.basis == .exterior }

        for area in measured {
            let poly = area.polygon
            if poly.count < 3 || poly.area < 0.01 {
                flags.append(Flag(code: "area.empty", message: "\(area.label) has no area.", origin: .geometry, areaID: area.id))
                continue
            }
            if !poly.isSimple {
                flags.append(Flag(code: "area.selfIntersecting", message: "\(area.label)'s outline crosses itself. Check the sides.", origin: .geometry, areaID: area.id))
            }

            let gross = poly.area
            let ceiling = area.type.isFinished ? ANSIRules.ceiling(area.ceiling, grossArea: gross) : ANSIRules.ceiling(nil, grossArea: gross)
            let category = ANSIRules.category(for: area, gradeStatus: level.gradeStatus, meetsCeiling: ceiling.meetsStandard)

            var note: String? = area.overrideNote
            if area.reportCategoryOverride != nil {
                flags.append(Flag(code: "area.override", message: "\(area.label) is set to \(category.displayName) by hand. \(area.overrideNote ?? "")".trimmingCharacters(in: .whitespaces), severity: .info, origin: .areaRule, areaID: area.id))
            } else if let reason = ceiling.reason {
                flags.append(Flag(code: "ceiling", message: "\(area.label): \(reason) Reported as \(category.displayName).", origin: .areaRule, areaID: area.id))
                note = reason
            }
            if area.type.isFinished && area.access != .direct && area.reportCategoryOverride == nil {
                flags.append(Flag(code: "access", message: "\(area.label): \(area.access.displayName.lowercased()). Reported as \(category.displayName).", severity: .info, origin: .areaRule, areaID: area.id))
            }

            lines.append(AreaLine(
                id: area.id, label: area.label, levelName: level.name, category: category, source: area.source,
                calculation: calculation(for: poly), squareFeet: gross, perimeter: poly.perimeter,
                isDeduction: false, note: note
            ))
            if ceiling.excludedUnder5Feet > 0 {
                lines.append(AreaLine(
                    id: UUID(), label: "\(area.label): ceiling under 5 ft", levelName: level.name, category: category, source: area.source,
                    calculation: [String(format: "-%.1f (sloped ceiling under 5 ft, excluded)", ceiling.excludedUnder5Feet)],
                    squareFeet: -ceiling.excludedUnder5Feet, perimeter: 0, isDeduction: true, note: nil
                ))
            }
        }

        // ANSI: openings to the floor below are not included. Deduct each from the area it sits in.
        for hole in level.openToBelow {
            let c = hole.polygon.centroid
            guard let host = measured.first(where: { $0.polygon.contains(c) }),
                  let hostLine = lines.first(where: { $0.id == host.id }) else {
                flags.append(Flag(code: "openToBelow.unplaced", message: "\(hole.label) on \(level.name) isn't inside any area, so nothing was deducted.", origin: .geometry))
                continue
            }
            lines.append(AreaLine(
                id: hole.id, label: hole.label, levelName: level.name, category: hostLine.category, source: host.source,
                calculation: calculation(for: hole.polygon).map { "less " + $0 },
                squareFeet: -hole.polygon.area, perimeter: hole.polygon.perimeter, isDeduction: true,
                note: "Open to below, not counted (ANSI)."
            ))
        }

        flags += overlapFlags(measured, levelName: level.name)
        return (lines, flags)
    }

    /// Flags measured areas that overlap (would double count).
    static func overlapFlags(_ areas: [Area], levelName: String) -> [Flag] {
        var flags: [Flag] = []
        for i in areas.indices {
            for j in areas.indices where j > i {
                let shared = areas[i].polygon.intersectionArea(with: areas[j].polygon)
                if shared > 0.5 {
                    flags.append(Flag(
                        code: "area.overlap",
                        message: String(format: "%@ and %@ on %@ overlap by %.1f sq ft.", areas[i].label, areas[j].label, levelName, shared),
                        origin: .geometry, areaID: areas[i].id))
                }
            }
        }
        return flags
    }

    /// The working for one polygon: rectangles for rectilinear shapes, otherwise the side count.
    public static func calculation(for polygon: Polygon2D) -> [String] {
        if let rects = polygon.rectangleDecomposition(), !rects.isEmpty {
            return rects.map { r in
                "\(fmt(ANSIRules.roundDimension(r.width))) × \(fmt(ANSIRules.roundDimension(r.height))) = \(fmtArea(r.area))"
            }
        }
        return ["\(polygon.count)-sided polygon (coordinate method) = \(fmtArea(polygon.area))"]
    }

    static func fmt(_ v: Double) -> String { String(format: "%.1f", v) }
    static func fmtArea(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 1
        f.maximumFractionDigits = 1
        f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.1f", v)
    }
}
