import CadenCasaCore
import CadenCasaSketch
import SwiftUI

#if os(macOS)
private let isMac = true
#else
private let isMac = false
#endif

/// A question with its answers. It turns amber while nothing is picked.
struct AskBox<Content: View>: View {
    var title: String, note: String, open: Bool
    @ViewBuilder var content: Content

    init(_ title: String, _ note: String = "", open: Bool, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.open = open
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) { Text(title); Spacer(minLength: 0); Text(note).multilineTextAlignment(.trailing) }
                .type(12.5, .regular, Look.muted).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            content
        }
        .padding(6)
        .background { if open { Color.clear.plate(14, .none, fill: Look.warnSoft, ring: Look.warnDot) } }
        .padding(-6)
    }
}

extension Sketcher.ScanSetup: @retroactive Identifiable { public var id: Purpose { purpose } }

/// Level, kind of home and wall thickness: before a scan, and to change the walls afterwards. The same on both devices.
struct ScanSetupForm: View {
    var sketch: Sketcher
    @Binding var u: Sketcher.ScanSetup
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: isMac ? 12 : 18) {
            if u.purpose == .start {
                box("Level", open: false) {
                    grid(3) { ForEach(sketch.scanLevels, id: \.self) { n in Choice(title: "Level \(n)", on: u.level == n) { u.level = n } } }
                    note(sketch.scanNote(level: u.level))
                }
            }
            box("Kind of home", open: u.purpose == .start && u.home == nil) {
                grid(3) { ForEach(HomeKind.allCases, id: \.self) { k in Choice(title: k.title, on: u.home == k, height: isMac ? 32 : Metrics.field, size: isMac ? 13 : 14) { u.home = k } } }
                note(u.homeNote)
            }
            if u.asksWall {
                box("Outside wall thickness", open: u.home != nil && u.wall == nil) {
                    // a lazy grid would drop the field while the keyboard comes up
                    let all = WallPreset.all
                    if isMac {
                        HStack(spacing: 8) { ForEach(all, id: \.inches) { preset($0) } }
                        HStack(spacing: 8) { field.frame(width: 92); Text("inches").type(13, .regular, Look.muted) }
                    } else {
                        HStack(spacing: 8) { ForEach(all.dropLast(), id: \.inches) { preset($0) } }
                        HStack(spacing: 8) {
                            preset(all.last!)
                            field.overlay(alignment: .trailing) { Text("inches").type(13, .regular, Look.muted).padding(.trailing, 12).allowsHitTesting(false).accessibilityHidden(true) }
                        }
                    }
                }
            }
        }
    }

    private func preset(_ w: (inches: Double, name: String)) -> some View {
        let on = u.wall == w.inches && u.typed.isEmpty
        return Button { typing = false; u.pick(w.inches) } label: {
            VStack(spacing: 0) {
                Text(WallPreset.text(w.inches)).type(isMac ? 13 : 15, .semibold).monospacedDigit()
                Text(w.name).type(isMac ? 11 : 12, .regular, Look.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: isMac ? 44 : 52)
            .plate(10, on ? .none : .key, fill: on ? Look.accentSoft : .white, ring: on ? Look.accent : nil)
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var field: some View {
        TextField("", text: Binding(get: { u.typed }, set: { if $0 != u.typed { u.type($0) } }), prompt: .hint("Taped"))
            .type(Metrics.fieldText)
            .focused($typing)
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .fieldLook(typing, height: isMac ? 36 : 52) { typing = true }
            .accessibilityLabel("Taped thickness in inches")
    }

    private func box(_ title: String, open: Bool, @ViewBuilder _ content: () -> some View) -> some View { AskBox(title, open: open) { VStack(alignment: .leading, spacing: 8, content: content) } }
    private func grid(_ n: Int, @ViewBuilder _ content: () -> some View) -> some View { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: n), spacing: 8, content: content) }
    @ViewBuilder private func note(_ t: String) -> some View { if !t.isEmpty { Text(t).type(12, .regular, Look.ink2).fixedSize(horizontal: false, vertical: true) } }
}
