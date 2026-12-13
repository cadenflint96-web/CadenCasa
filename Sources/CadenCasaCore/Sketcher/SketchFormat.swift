import Foundation

/// How numbers read on the sketch: lengths to 0.1 ft, areas to 0.1 sq ft (ANSI-VERIFY #9).
public enum SketchFormat {
    /// 13.5' or 20'
    public static func length(_ v: Double) -> String {
        let r = SketchGeometry.round0((v + 1e-5) * 10) / 10
        return plain(r) + "'"
    }

    /// 1,450.0
    public static func area(_ v: Double) -> String {
        let tenths = Int(SketchGeometry.round0((v + 1e-7) * 10))
        var whole = String(abs(tenths) / 10), out = ""
        while whole.count > 3 { out = "," + whole.suffix(3) + out; whole.removeLast(3) }
        return (tenths < 0 ? "-" : "") + whole + out + ".\(abs(tenths) % 10)"
    }

    /// 30 or 22.5
    public static func plain(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(v) }
}
