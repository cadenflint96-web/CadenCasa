import Foundation

/// The line of the area table an area is reported on. Follows ANSI Z765-2021 as
/// summarized by Fannie Mae's "Standardizing Property Measuring Guidelines" (UAD 3.6).
///
/// VERIFY against the ANSI Z765-2021 text: category names and boundaries.
public enum ReportCategory: String, Codable, Hashable, Sendable, CaseIterable {
    /// Above-grade finished area that meets ANSI: the GLA.
    case finishedAboveGrade
    /// Above-grade finished area that fails the ceiling rules or is reached through unfinished space.
    case finishedAboveGradeNonstandard
    case finishedBelowGrade
    case finishedBelowGradeNonstandard
    case unfinishedAboveGrade
    case unfinishedBelowGrade
    /// Attached above-grade finished area with no direct interior access. Not in GLA or room counts.
    case noncontinuousFinished
    case garage
    case carport
    case azRoom
    case porch
    case patio
    case balcony
    case other

    public var displayName: String {
        switch self {
        case .finishedAboveGrade: "GLA (finished above grade)"
        case .finishedAboveGradeNonstandard: "Finished above grade, nonstandard"
        case .finishedBelowGrade: "Finished below grade"
        case .finishedBelowGradeNonstandard: "Finished below grade, nonstandard"
        case .unfinishedAboveGrade: "Unfinished above grade"
        case .unfinishedBelowGrade: "Unfinished below grade"
        case .noncontinuousFinished: "Noncontinuous finished"
        case .garage: "Garage"
        case .carport: "Carport"
        case .azRoom: "AZ room"
        case .porch: "Porch"
        case .patio: "Patio"
        case .balcony: "Balcony"
        case .other: "Other"
        }
    }

    /// Only this category is GLA.
    public var isGLA: Bool { self == .finishedAboveGrade }

    /// The table heading for this category in a given structure. A detached structure's
    /// finished above-grade area (e.g. a casita) is never part of the dwelling's GLA, so it
    /// must not be labeled GLA.
    public func displayName(in kind: StructureKind) -> String {
        (isGLA && kind != .mainDwelling) ? "Finished above grade (not in dwelling GLA)" : displayName
    }
}

/// The deterministic ANSI rules. Every function here is pure and unit tested.
public enum ANSIRules {
    /// ANSI: finished areas need a ceiling of at least 7 ft.
    /// VERIFY: the standard's exceptions (e.g. under beams, ducts and other obstructions) are not modelled;
    /// use `Area.reportCategoryOverride` with a note when one applies.
    public static let minimumCeilingFeet = 7.0
    /// ANSI: in a sloped-ceiling room, no portion under 5 ft counts as finished area.
    public static let slopedMinimumCeilingFeet = 5.0
    /// ANSI: in a sloped-ceiling room, at least half the finished area must be 7 ft or more.
    /// VERIFY: the denominator here is the room's area excluding the under-5-ft portion.
    public static let slopedRequiredFractionAtLeast7Feet = 0.5

    public struct CeilingResult: Hashable, Sendable {
        /// Square feet that count (area minus any sloped portion under 5 ft).
        public var countedArea: Double
        /// Square feet excluded because the sloped ceiling there is under 5 ft.
        public var excludedUnder5Feet: Double
        public var meetsStandard: Bool
        public var reason: String?
    }

    /// Applies the ceiling-height rules to one finished area of `grossArea` sq ft.
    public static func ceiling(_ info: CeilingInfo?, grossArea: Double) -> CeilingResult {
        guard let info else {
            return CeilingResult(countedArea: grossArea, excludedUnder5Feet: 0, meetsStandard: true, reason: nil)
        }
        if let sloped = info.sloped {
            let under5 = min(max(sloped.areaUnder5FeetSqFt, 0), grossArea)
            let counted = grossArea - under5
            let atLeast7 = min(max(sloped.areaAtLeast7FeetSqFt, 0), counted)
            let fraction = counted > 0 ? atLeast7 / counted : 0
            let meets = fraction + 1e-9 >= slopedRequiredFractionAtLeast7Feet
            var reasons: [String] = []
            if under5 > 0 { reasons.append(String(format: "%.1f sq ft under 5 ft excluded", under5)) }
            if !meets { reasons.append(String(format: "only %.0f%% of the area is 7 ft or higher (needs 50%%)", fraction * 100)) }
            return CeilingResult(countedArea: counted, excludedUnder5Feet: under5, meetsStandard: meets,
                                 reason: reasons.isEmpty ? nil : "Sloped ceiling: " + reasons.joined(separator: "; ") + ".")
        }
        if info.heightFeet + 1e-9 < minimumCeilingFeet {
            return CeilingResult(countedArea: grossArea, excludedUnder5Feet: 0, meetsStandard: false,
                                 reason: String(format: "Ceiling %.2f ft is under 7 ft.", info.heightFeet))
        }
        return CeilingResult(countedArea: grossArea, excludedUnder5Feet: 0, meetsStandard: true, reason: nil)
    }

    /// Which report line an area belongs on.
    /// - Parameters:
    ///   - meetsCeiling: result of `ceiling(_:grossArea:)` for finished areas.
    public static func category(for area: Area, gradeStatus: GradeStatus, meetsCeiling: Bool) -> ReportCategory {
        if let forced = area.reportCategoryOverride { return forced }
        let below = gradeStatus == .belowGrade
        switch area.type {
        case .finished:
            if area.access == .noInteriorAccess && !below { return .noncontinuousFinished }
            // VERIFY: how ANSI treats below-grade finished space with no interior access.
            let nonstandard = !meetsCeiling || area.access != .direct
            if below { return nonstandard ? .finishedBelowGradeNonstandard : .finishedBelowGrade }
            return nonstandard ? .finishedAboveGradeNonstandard : .finishedAboveGrade
        case .unfinished: return below ? .unfinishedBelowGrade : .unfinishedAboveGrade
        case .garage: return .garage
        case .carport: return .carport
        case .azRoom: return .azRoom
        case .porch: return .porch
        case .patio: return .patio
        case .balcony: return .balcony
        case .otherNonGLA: return .other
        }
    }

    /// ANSI: final square footage is reported to the nearest whole square foot.
    /// Halves round up (away from zero). VERIFY: the standard's tie rule.
    /// The tiny bit that is added is for exact halves: 20.1 × 25 can come out of a computer as 502.4999999999.
    public static func roundSquareFeet(_ sqft: Double) -> Int {
        Int((sqft + 1e-6).rounded(.toNearestOrAwayFromZero))
    }

    /// ANSI: sketch dimensions are reported to the nearest tenth of a foot.
    public static func roundDimension(_ feet: Double) -> Double {
        ((feet + 1e-6) * 10).rounded(.toNearestOrAwayFromZero) / 10
    }

    /// Printed on every area table.
    public static let roundingStatement =
        "Measured to the nearest inch or 0.1 ft. Dimensions shown to 0.1 ft. Line areas shown to 0.1 sq ft; totals are the unrounded sum, rounded to the nearest whole sq ft."
}
