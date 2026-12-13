#if os(iOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

/// A sheet with a title bar and a foot, as tall as what is in it.
private struct Panel<Content: View, Foot: View>: View {
    var title: String, sub: String, close: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var foot: Foot
    @State private var tall: CGFloat = 560

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).type(15, .semibold).accessibilityAddTraits(.isHeader)
                    Text(sub).type(12, .regular, Look.muted).monospacedDigit()
                }
                Spacer()
                Button(action: close) { Image(systemName: "xmark").type(15, .medium, Look.muted).frame(width: 44, height: 44) }.buttonStyle(Press()).accessibilityLabel("Close")
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 8)
            .overlay(alignment: .bottom) { Hairline() }
            ScrollView { content.padding(16).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 } }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            foot.padding(.horizontal, 16).padding(.vertical, 12).background(Look.canvas.ignoresSafeArea(edges: .bottom)).overlay(alignment: .top) { Hairline() }
        }
        .background(.white)
        .presentationDetents([.height(tall + 61 + 69)])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(20)
        .presentationBackground(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .preferredColorScheme(.light)
    }
}

struct QuestionSheet: View {
    var store: SketchStore
    /// Kept while the sheet slides away.
    @State private var last: Sketcher.Question?
    @FocusState private var spot: Spot?

    var body: some View {
        let q = store.s.question ?? last
        Group {
            if let q {
                Panel(title: "What is this area?", sub: SketchFormat.area(store.report.relations.net[q.id] ?? 0) + " sq ft") { store.run { $0.leaveQuestion() } } content: {
                    QuestionForm(store: store, q: q, focus: $spot)
                } foot: { QuestionFoot(store: store, q: q) }
            }
        }
        .onChange(of: store.s.question, initial: true) { _, new in if let new { last = new } }
    }
}

struct TotalsSheet: View {
    var store: SketchStore, street: String

    var body: some View {
        let r = store.report, doc = store.s.doc
        Panel(title: "Area totals", sub: street, close: close) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(r.warnings) { w in WarningRow(title: w.title, detail: w.detail, button: w.button) { store.run { $0.sheet = nil; $0.follow(w.target) } } }
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Living area (GLA)").type(12.5, .regular, Look.muted)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(SketchFormat.area(r.gla)).type(30, .semibold).monospacedDigit()
                            Text("sq ft").type(14, .regular, Look.muted)
                        }
                    }
                    Spacer()
                    Text(doc.roomCounts).type(12, .regular, Look.muted).padding(.bottom, 6)
                }
                ForEach(r.parts.filter { !$0.rows.isEmpty }) { part in
                    VStack(spacing: 0) {
                        if part.group != .living {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(part.group.title).type(13, .semibold)
                                    if !part.group.note.isEmpty { Text(part.group.note).type(12, .regular, Look.muted) }
                                }
                                Spacer()
                                Text(SketchFormat.area(part.total)).type(14, .semibold).monospacedDigit()
                            }
                            .padding(.vertical, 10).padding(.horizontal, 12).background(Look.canvas)
                        }
                        ForEach(part.rows) { row in
                            if part.group != .living || row.id != part.rows.first?.id { Hairline() }
                            HStack(spacing: 12) {
                                AreaPicture(row.area, cuts: doc.cuts(in: row.area)).frame(width: 40, height: 40)
                                VStack(alignment: .leading, spacing: 0) { Text(row.area.name).type(14); Text(row.detail).type(12, .regular, Look.muted) }
                                Spacer()
                                Text(SketchFormat.area(row.squareFeet)).type(14).monospacedDigit()
                            }
                            .padding(.vertical, 8).padding(.leading, 8).padding(.trailing, 12)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Look.line))
                }
            }
        } foot: {
            HStack { Spacer(); Pill("Done", "checkmark", .primary, action: close) }
        }
    }

    private func close() { store.run { $0.sheet = nil } }
}

/// Takes the keypad's place while labels are being put down.
struct LabelsPanel: View {
    var store: SketchStore
    var focus: FocusState<Spot?>.Binding

    var body: some View {
        LabelPicker(store: store, focus: focus)
            // with the keyboard up there is less room: the sheet keeps its share
            .frame(height: focus.wrappedValue == .label ? 190 : 296)
            .background(Look.canvas.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Hairline(color: Look.line2) }
    }
}
#endif
