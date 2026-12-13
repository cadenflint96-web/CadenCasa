import CadenCasaCore
import CadenCasaSketch
import SwiftUI

#if os(macOS)
private let isMac = true
#else
private let isMac = false
#endif

/// "What is this area?" The same boxes on both devices; the Mac shows which number answers the open one.
struct QuestionForm: View {
    var store: SketchStore, q: Sketcher.Question
    var focus: FocusState<Spot?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !q.why.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle").type(14, .medium, Look.accent).padding(.top, 1)
                    Text(q.why).type(13).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 10).padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plate(12, .none, fill: Look.accentSoft, ring: Look.accent.opacity(0.2))
            }
            box("Where it is", open: q.missing.contains(.scope)) {
                grid(2, SketchScope.allCases, key: .scope) { $0.title } on: { q.scope == $0 } pick: { v in store.run { $0.answer(scope: v) } }
            }
            if let scope = q.scope, scope.isGraded {
                box("Finish", open: q.missing.contains(.finish)) {
                    VStack(spacing: 8) {
                        grid(2, [.finished, .unfinished], key: .finish) { $0.title } on: { q.finish == $0 } pick: { v in store.run { $0.answer { $0.finish = v } } }
                        grid(1, [SketchFinish.nonstandard], key: .finish, from: 3) { $0.title } on: { q.finish == $0 } pick: { v in store.run { $0.answer { $0.finish = v } } }
                    }
                }
                box("Level", "Unit 1 / Building 1", open: q.missing.contains(.level)) {
                    grid(5, Array(q.levels), key: .level, caps: false) { (scope == .below ? "B" : "") + "\($0)" } on: { q.level == $0 } pick: { v in store.run { $0.answer { $0.level = v } } }
                }
            } else if let scope = q.scope {
                box("Type", isMac && asking == .kind ? "Or type its first letter" : "", open: q.missing.contains(.kind)) {
                    grid(2, scope.kinds, key: nil) { $0 } on: { q.kind == $0 } pick: { v in store.run { $0.answer { $0.kind = v } } }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(q.kind == SketchKind.other ? "Describe it" : "Name on the sketch").type(12.5, .regular, Look.muted)
                TextField("", text: Binding(get: { q.shownName }, set: { v in if v != q.shownName { store.run { $0.answer { $0.name = v; $0.named = true } } } }))
                    .type(Metrics.fieldText)
                    .focused(focus, equals: .areaName)
                    .fieldLook(focus.wrappedValue == .areaName, amber: q.missing.contains(.words)) { focus.wrappedValue = .areaName }
                    .submitLabel(.done)
                    .onSubmit { focus.wrappedValue = nil; if isMac { store.run { $0.saveAnswer() } } }
                    .accessibilityLabel("Name on the sketch")
            }
        }
    }

    private var asking: Sketcher.Asking { store.s.asking }

    private func box(_ title: String, _ note: String = "", open: Bool, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(title); Spacer(); Text(note) }.type(12.5, .regular, Look.muted).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(6)
        .background { if open { Color.clear.plate(14, .none, fill: Look.warnSoft, ring: Look.warnDot) } }
        .padding(-6)
    }

    private func grid<T: Hashable>(_ columns: Int, _ all: [T], key: Sketcher.Asking?, from: Int = 1, caps: Bool = true, title: @escaping (T) -> String,
                                   on: @escaping (T) -> Bool, pick: @escaping (T) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            ForEach(Array(all.enumerated()), id: \.element) { i, v in
                Choice(title: title(v), on: on(v), size: isMac ? 13 : 14, key: isMac && caps && key == asking ? "\(i + from)" : nil) { pick(v) }
            }
        }
    }
}

/// Later, and Done.
struct QuestionFoot: View {
    var store: SketchStore, q: Sketcher.Question

    var body: some View {
        HStack(spacing: 8) {
            Text(q.stillNeeded).type(12, .medium, Look.warn).frame(maxWidth: .infinity, alignment: .leading)
            Pill("Later") { store.run { $0.leaveQuestion() } }
            Pill("Done", "checkmark", .primary) { store.run { $0.saveAnswer() } }.opacity(q.missing.isEmpty ? 1 : 0.5).disabled(!q.missing.isEmpty)
        }
    }
}

/// Room labels: search, your own words, favourites.
struct LabelPicker: View {
    var store: SketchStore
    var focus: FocusState<Spot?>.Binding

    var body: some View {
        let s = store.s, picked = s.selectedLabel.flatMap { id in s.doc.rooms().first { $0.label.id == id }?.text }, chips = s.labelChoices
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").type(isMac ? 13 : 16, .medium, Look.g500)
                    TextField("", text: Binding(get: { s.search }, set: { v in if v != s.search { store.run { $0.search = v } } }), prompt: .hint("Search, or type your own"))
                        .type(Metrics.fieldText)
                        .focused(focus, equals: .label)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(submit)
                        .accessibilityLabel("Search labels or type your own")
                }
                .fieldLook(focus.wrappedValue == .label) { focus.wrappedValue = .label }
                if !isMac, let picked { delete(picked).fixedSize() }
            }
            if isMac, let picked { delete("Delete \(picked)") }
            if s.canUseOwnWords {
                Pill("Use “\(s.ownWords)” as your own label", nil, isMac && !chips.isEmpty ? .white : .primary, size: isMac ? 13 : 14, fills: true) { store.run { $0.useOwnWords() }; focus.wrappedValue = nil }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(chips, id: \.self) { chip($0) }
                }
                .padding(.horizontal, 12).padding(.top, 2).padding(.bottom, 20)
            }
            .padding(.horizontal, -12)
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
    }

    private func submit() {
        store.run { s in
            if s.searchIsEmpty { return }
            if let first = s.labelChoices.first { s.arm(first); s.search = "" } else { s.useOwnWords() }
        }
        focus.wrappedValue = nil
    }

    private func delete(_ title: String) -> some View { Pill(title, "trash", size: isMac ? 13 : 14, tint: Look.danger, fills: isMac) { store.run { $0.deleteLabel() } } }

    private func chip(_ k: String) -> some View {
        let on = store.s.armedLabel == k, fav = store.s.favorites.contains(k)
        return HStack(spacing: 0) {
            Button { store.run { $0.arm(k) } } label: {
                Text(k).type(isMac ? 13 : 14, .medium).lineLimit(1).minimumScaleFactor(0.85).padding(.leading, 12)
                    .frame(maxWidth: .infinity, minHeight: Metrics.field, alignment: .leading)
            }
            .buttonStyle(Press())
            .accessibilityAddTraits(on ? .isSelected : [])
            Button { store.run { $0.toggleFavorite(k) } } label: {
                Image(systemName: fav ? "star.fill" : "star").type(isMac ? 12 : 14, .regular, fav ? Look.accent : Look.g500).frame(width: isMac ? 32 : 40, height: Metrics.field)
            }
            .buttonStyle(Press())
            .accessibilityLabel(fav ? "Remove \(k) from favorites" : "Add \(k) to favorites")
        }
        .plate(10, on ? .none : .key, fill: on ? Look.accentSoft : .white, ring: on ? Look.accent : nil)
    }
}
