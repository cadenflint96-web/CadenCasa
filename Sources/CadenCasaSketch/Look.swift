import SwiftUI

/// The app's colours (Order Desk's look, as approved in the mockups). Light only.
public enum Look {
    public static func hex(_ v: UInt32, _ opacity: Double = 1) -> Color {
        Color(.sRGB, red: Double(v >> 16 & 0xff) / 255, green: Double(v >> 8 & 0xff) / 255, blue: Double(v & 0xff) / 255, opacity: opacity)
    }

    public static let canvas = hex(0xf7f8f9), ink = hex(0x1f2124), ink2 = hex(0x45484d), muted = hex(0x62656b), subtle = hex(0x9a9da3)
    public static let line = hex(0xecedef), line2 = hex(0xe0e2e5), field = hex(0xf2f2f3)
    public static let g100 = hex(0xf2f3f5), g200 = hex(0xe5e7eb), g300 = hex(0xd1d5dc), g500 = hex(0x6a7282), g700 = hex(0x364153)
    /// Blue: what is picked, and what a tap would do. `accentLine` is the wall under the mouse.
    public static let accent = hex(0x0070dd), accentSoft = hex(0xe9f3ff), accentSoft2 = hex(0xdbeafe), accentLine = hex(0x8ec5ff), action = hex(0x0185ff)
    public static let danger = hex(0xc10007), dotLight = hex(0xffa2a2), dot = hex(0xe7000b)
    public static let ok = hex(0x008236), okDot = hex(0x00a63e)
    /// Amber: needs a look.
    public static let warn = hex(0xbb4d00), warnSoft = hex(0xfffbeb), warnLine = hex(0xfee685), warnDot = hex(0xfe9a00)
}
