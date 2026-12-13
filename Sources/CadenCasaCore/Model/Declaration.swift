import Foundation

/// When a house could not be measured the usual way, ANSI Z765 asks for a statement that says so, and UAD 3.6 wants it with
/// the sketch. The words are this app's own (ANSI-VERIFY #16): compare them with the standard before relying on them.
public enum Declaration: String, Codable, Hashable, Sendable, CaseIterable {
    case notInspected, fromPlans, estimated

    public var title: String {
        switch self {
        case .notInspected: "Inside not seen"
        case .fromPlans: "From plans"
        case .estimated: "Estimated"
        }
    }

    public var text: String {
        switch self {
        case .notInspected: "The inside of this house was not inspected. The finished square footage comes from outside measurements only. It may include unfinished areas, and floor openings that are larger than the stairs."
        case .fromPlans: "The finished square footage was worked out from building plans only. The house as it was built may differ from them."
        case .estimated: "This house could not be measured directly. The finished square footage rests on estimated dimensions. It may include unfinished areas, and floor openings that are larger than the stairs."
        }
    }
}

extension Job {
    /// Always in the same order, so the same answers make the same file.
    public mutating func toggle(_ d: Declaration) {
        let now = declarations ?? [], new = Declaration.allCases.filter { now.contains($0) != ($0 == d) }
        declarations = new.isEmpty ? nil : new
    }
}
