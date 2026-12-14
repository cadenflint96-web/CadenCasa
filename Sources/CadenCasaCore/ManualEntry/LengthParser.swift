import Foundation

/// Parses a taped length into decimal feet.
///
/// Accepted: `42.5` (feet), `42'6"`, `42' 6"`, `42'6`, `42'`, `6"`, `42'6.5"`.
/// Curly quotes from the iOS keyboard are accepted too.
public enum LengthParser {
    public static func feet(from raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        s = s.replacingOccurrences(of: "\u{2019}", with: "'")   // ’
            .replacingOccurrences(of: "\u{2032}", with: "'")    // ′
            .replacingOccurrences(of: "\u{201D}", with: "\"")   // ”
            .replacingOccurrences(of: "\u{2033}", with: "\"")   // ″
            .replacingOccurrences(of: "''", with: "\"")
        guard !s.isEmpty else { return nil }

        if let apostrophe = s.firstIndex(of: "'") {
            let feetPart = s[..<apostrophe].trimmingCharacters(in: .whitespaces)
            var inchPart = s[s.index(after: apostrophe)...].trimmingCharacters(in: .whitespaces)
            if inchPart.hasSuffix("\"") { inchPart.removeLast() }
            inchPart = inchPart.trimmingCharacters(in: .whitespaces)
            guard let ft = Double(feetPart), ft.isFinite, ft >= 0 else { return nil }
            if inchPart.isEmpty { return ft }
            guard let inches = Double(inchPart), inches >= 0, inches < 12 else { return nil }
            return ft + inches / 12
        }
        if s.hasSuffix("\"") {
            guard let inches = Double(s.dropLast().trimmingCharacters(in: .whitespaces)), inches.isFinite, inches >= 0 else { return nil }
            return inches / 12
        }
        guard let ft = Double(s), ft.isFinite, ft >= 0 else { return nil }
        return ft
    }

    /// Formats decimal feet for display, e.g. `42.5'` or `42'6"`.
    public static func format(_ feet: Double, style: Style = .decimalFeet) -> String {
        switch style {
        case .decimalFeet:
            return String(format: "%.1f'", feet)
        case .feetInches:
            var whole = Int(feet.rounded(.down))
            var inches = ((feet - Double(whole)) * 12).rounded()
            if inches >= 12 { whole += 1; inches = 0 }
            return "\(whole)'\(Int(inches))\""
        }
    }

    public enum Style: String, Codable, Sendable { case decimalFeet, feetInches }
}
