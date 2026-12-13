import Foundation

extension SketchDoc {
    /// How the areas were measured, for the sketch page: one line per way. It never calls a scanned area hand-measured.
    public var sourceNotes: [String] {
        if areas.isEmpty { return [] }
        let ways = areas.reduce(into: [String]()) { out, a in let w = Self.source(a); if !out.contains(w) { out.append(w) } }
        let mixed = ways.count > 1
        var out = ways.map { w in mixed ? w + ": " + areas.filter { Self.source($0) == w }.map(\.name).joined(separator: ", ") + "." : w + "." }
        if areas.contains(where: { $0.points.contains { $0.scanned?.added == .half } }) { out.append("A wall shared with a neighbor got half of that.") }
        let taped = areas.reduce(0) { $0 + $1.points.count { $0.scanned?.taped != nil } }
        if taped > 0 { out.append(taped == 1 ? "1 wall of the scan was set by tape." : "\(taped) walls of the scan were set by tape.") }
        return out
    }

    private static func source(_ a: SketchArea) -> String {
        guard let s = a.scan else { return "Hand-measured (exterior tape)" }
        return s.home == .condo ? "Scanned from the inside with an iPhone (LiDAR), no wall added" : "Scanned from the inside with an iPhone (LiDAR), plus \(WallPreset.text(s.wall)) outside walls"
    }
}
