import CadenCasaCore
import CadenCasaSketch
import SwiftUI

// The building blocks of the approved look: pills, plates, fields. Sizes come from the mockups.

extension View {
    /// Text at the design's size. Grows with the reader's text size on the iPhone.
    func type(_ size: CGFloat, _ weight: Font.Weight = .regular, _ color: Color = Look.ink) -> some View {
        modifier(Type(size: size, weight: weight)).foregroundStyle(color)
    }

    /// A white (or tinted) plate with a thin ring and the right amount of shadow.
    func plate(_ radius: CGFloat, _ lift: Lift = .key, fill: Color = .white, ring: Color? = nil) -> some View {
        background {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            shape.fill(fill)
                .shadow(color: .black.opacity(lift == .pop ? 0.14 : lift == .none ? 0 : 0.05), radius: lift == .pop ? 14 : 1, y: lift == .pop ? 8 : 1)
                .overlay(shape.strokeBorder(ring ?? (lift == .none ? .clear : lift == .key ? Look.line2 : Look.line), lineWidth: 1))
        }
    }

    func card() -> some View { frame(maxWidth: .infinity, alignment: .leading).plate(14, .row) }

    /// The look of a text field. `tap`: puts the cursor in it, also from its edge.
    func fieldLook(_ focused: Bool, height: CGFloat = Metrics.field, amber: Bool = false, tap: (() -> Void)? = nil) -> some View {
        padding(.horizontal, 12)
            .frame(minHeight: height)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                shape.fill(focused ? .white : amber ? Look.warnSoft : Look.field)
                    .overlay(shape.strokeBorder(focused ? Look.action : amber ? Look.warnDot : .black.opacity(0.04), lineWidth: amber && !focused ? 1.5 : 1))
                    .background(shape.inset(by: -3).fill(Look.action.opacity(focused ? 0.15 : 0)))
                    .onTapGesture { tap?() }
                    // a button that looks like a field keeps its own taps
                    .allowsHitTesting(tap != nil)
                    .accessibilityHidden(true)
            }
            .textFieldStyle(.plain)
    }
}

enum Lift { case none, row, key, pop }

enum Metrics {
    #if os(macOS)
    static let button: CGFloat = 32, field: CGFloat = 36, fieldText: CGFloat = 14, dateWidth: CGFloat = 220
    #else
    static let button: CGFloat = 44, field: CGFloat = 44, fieldText: CGFloat = 16, dateWidth: CGFloat = 370
    #endif
}

private struct Type: ViewModifier {
    @ScaledMetric private var scale: CGFloat = 1
    var size: CGFloat, weight: Font.Weight

    func body(content: Content) -> some View { content.font(.system(size: size * scale, weight: weight)) }
}

/// Everything you press gives a little.
struct Press: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .offset(y: configuration.isPressed && !still ? 1 : 0)
            .scaleEffect(configuration.isPressed && !still ? 0.985 : 1)
            .opacity(configuration.isPressed && still ? 0.7 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// A button with only an icon.
struct IconButton: View {
    var icon: String, says: String, size: CGFloat = 15, side: CGFloat = 32, tint = Look.ink2
    var action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: icon).type(size, .medium, tint).frame(width: side, height: side) }
            .buttonStyle(Press()).accessibilityLabel(says)
    }
}

struct Pill: View {
    enum Kind { case primary, white, ghost }

    var title: String, icon: String?, kind: Kind, height: CGFloat, size: CGFloat, tint: Color, fills: Bool, lift: Lift
    var action: () -> Void

    init(_ title: String, _ icon: String? = nil, _ kind: Kind = .white, height: CGFloat = Metrics.button, size: CGFloat = 14, tint: Color = Look.ink,
         fills: Bool = false, lift: Lift = .key, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.height = height
        self.size = size
        self.tint = tint
        self.fills = fills
        self.lift = lift
        self.action = action
    }

    var body: some View { Button(action: action) { PillLabel(title, icon, kind, height: height, size: size, tint: tint, fills: fills, lift: lift) }.buttonStyle(Press()) }
}

/// The pill on its own, for share links and menus.
struct PillLabel: View {
    var title: String, icon: String?, kind: Pill.Kind, height: CGFloat, size: CGFloat, tint: Color, fills: Bool, lift: Lift

    init(_ title: String, _ icon: String? = nil, _ kind: Pill.Kind = .white, height: CGFloat = Metrics.button, size: CGFloat = 14, tint: Color = Look.ink,
         fills: Bool = false, lift: Lift = .key) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.height = height
        self.size = size
        self.tint = tint
        self.fills = fills
        self.lift = lift
    }

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).type(size, .medium, kind == .primary ? .white : tint == Look.ink ? Look.g500 : tint) }
            Text(title).type(size, .medium, kind == .primary ? .white : kind == .ghost ? Look.ink2 : tint).monospacedDigit().lineLimit(1)
        }
        .padding(.leading, icon == nil ? height * 0.4 : height * 0.29)
        .padding(.trailing, height * 0.4)
        .frame(maxWidth: fills ? .infinity : nil)
        .frame(height: height)
        .background {
            switch kind {
            case .primary: Capsule().fill(Look.action).shadow(color: .black.opacity(0.1), radius: 1, y: 1)
            case .white: Color.clear.plate(height / 2, lift)
            case .ghost: Color.clear
            }
        }
    }
}

/// A choice in a question. The chosen one gets a blue ring.
struct Choice: View {
    var title: String, on: Bool, height: CGFloat = Metrics.field, size: CGFloat = 14, key: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let key { Cap(key) }
                Text(title).type(size, .medium).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .plate(10, on ? .none : .key, fill: on ? Look.accentSoft : .white, ring: on ? Look.accent : nil)
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A key on the keyboard.
struct Cap: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).type(11, .medium, Look.muted)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .plate(5, .none, fill: Look.g100, ring: Look.line2)
    }
}

/// Two or more ways, one is on.
struct Segments<T: Hashable>: View {
    var choices: [(value: T, title: String)], on: T, height: CGFloat = 32, size: CGFloat = 13, fills = false
    var pick: (T) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.value) { c in
                Button { pick(c.value) } label: {
                    Text(c.title).type(size, .medium, c.value == on ? Look.ink : Look.muted).lineLimit(1)
                        .padding(.horizontal, fills ? 4 : 12)
                        .frame(maxWidth: fills ? .infinity : nil)
                        .frame(height: height)
                        .background { if c.value == on { Color.clear.plate(10, .key) } }
                }
                .buttonStyle(Press())
                .accessibilityAddTraits(c.value == on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Look.g100, in: .rect(cornerRadius: 12))
    }
}

/// Something that needs a look, with the button that takes you there.
struct WarningRow: View {
    /// No button: there is nothing to press here.
    var title: String, detail: String, button: String?, small = false
    var action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").type(14, .medium, Look.warn).padding(.top, 2).accessibilityLabel("Check this")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).type(small ? 13 : 14, .medium, Look.warn)
                Text(detail).type(12, .regular, Look.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            if let button { Pill(button, height: small ? 28 : 36, size: small ? 12.5 : 13, action: action) }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .plate(12, .none, fill: Look.warnSoft, ring: Look.warnLine)
    }
}

struct Hairline: View {
    var color = Look.line
    var body: some View { Rectangle().fill(color).frame(height: 1) }
}

/// The short message at the top of the sheet.
struct ToastView: View {
    var text: String, tone: Sketcher.Tone, width: CGFloat = 320

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: tone == .good ? "checkmark.circle" : tone == .look ? "exclamationmark.triangle" : "info.circle")
                .type(15, .medium, tone == .good ? Look.ok : tone == .look ? Look.warn : Look.muted)
            Text(text).type(13, .medium).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .plate(14, .pop)
        .frame(maxWidth: width)
        .allowsHitTesting(false)
    }
}

/// Saves the address, the date and the notes of a job; the same fields on both devices.
struct JobDetails: View {
    @Environment(JobLibrary.self) private var library
    var job: JobFolder.Entry
    var focus: FocusState<Spot?>.Binding
    @State private var pickingDate = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Details").type(13, .semibold).accessibilityAddTraits(.isHeader)
            labeled("Property address") { field("Street, city", \.address, .address) }
            HStack(alignment: .top, spacing: 12) {
                labeled("Order number") { field("Add number", \.orderNumber, .order) }
                labeled("Inspected") {
                    Button { pickingDate = true } label: {
                        Text(job.job.inspectionDate?.formatted(date: .abbreviated, time: .omitted) ?? "Add date")
                            .type(Metrics.fieldText, .regular, job.job.inspectionDate == nil ? Look.g500 : Look.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fieldLook(pickingDate)
                            .contentShape(.rect)
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel("Inspection date")
                    #if os(macOS)
                    .popover(isPresented: $pickingDate, arrowEdge: .top) { date }
                    #else
                    // a popover has no room for a whole month low on the screen
                    .sheet(isPresented: $pickingDate) {
                        date.frame(maxHeight: .infinity, alignment: .top).padding(.top, 12)
                            .presentationDetents([.height(480)]).presentationDragIndicator(.visible).presentationBackground(.white)
                    }
                    #endif
                }
            }
            labeled("Declaration on the PDF, only if one applies") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        ForEach(Declaration.allCases, id: \.self) { d in
                            Choice(title: d.title, on: job.job.declarations?.contains(d) == true, height: Metrics.field, size: 13) { library.edit(job.id) { $0.toggle(d) } }
                        }
                    }
                    ForEach(job.job.declarations ?? [], id: \.self) { Text($0.text).type(12, .regular, Look.muted).fixedSize(horizontal: false, vertical: true) }
                }
            }
            labeled("Notes") {
                TextField("", text: text(\.notes), prompt: .hint("Add a note"), axis: .vertical)
                    .lineLimit(3...10)
                    .type(Metrics.fieldText)
                    .padding(.vertical, 9)
                    .focused(focus, equals: .notes)
                    .fieldLook(focus.wrappedValue == .notes) { focus.wrappedValue = .notes }
                    .accessibilityLabel("Notes")
            }
        }
    }

    private var date: some View {
        VStack(spacing: 8) {
            DatePicker("Inspection date", selection: Binding(get: { job.job.inspectionDate ?? .today }, set: { new in library.edit(job.id) { $0.inspectionDate = new.wholeDay } }),
                       displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                if job.job.inspectionDate != nil {
                    Pill("Clear", nil, .ghost) { library.edit(job.id) { $0.inspectionDate = nil }; pickingDate = false }
                }
                Spacer()
                Pill("Done", "checkmark", .primary) {
                    if job.job.inspectionDate == nil { library.edit(job.id) { $0.inspectionDate = .today } }
                    pickingDate = false
                }
            }
        }
        .padding(16)
        // the Mac's calendar is much smaller than the iPhone's
        .frame(idealWidth: Metrics.dateWidth, maxWidth: Metrics.dateWidth)
        .tint(Look.action)
    }

    private func text(_ path: WritableKeyPath<Job, String>) -> Binding<String> {
        // both platforms write a field's value back when it appears: an unchanged job must stay unchanged
        Binding(get: { job.job[keyPath: path] }, set: { new in if new != job.job[keyPath: path] { library.edit(job.id) { $0[keyPath: path] = new } } })
    }

    private func field(_ hint: String, _ path: WritableKeyPath<Job, String>, _ spot: Spot) -> some View {
        TextField("", text: text(path), prompt: .hint(hint))
            .type(Metrics.fieldText)
            .focused(focus, equals: spot)
            .fieldLook(focus.wrappedValue == spot) { focus.wrappedValue = spot }
            .autocorrectionDisabled()
            .capitalWords()
            .accessibilityLabel(spot == .address ? "Property address" : "Order number")
            .onSubmit { focus.wrappedValue = nil }
    }

    private func labeled(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).type(12.5, .regular, Look.muted)
            content()
        }
    }
}

extension Text {
    /// The words in an empty field: darker than the system's, so they can be read outside.
    static func hint(_ words: String) -> Text { Text(words).foregroundStyle(Look.g500) }
}

extension View {
    func capitalWords() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.words)
        #else
        self
        #endif
    }
}

/// The text fields of the app, so a key or a button can put the cursor in one.
enum Spot: Hashable { case find, address, order, notes, label, areaName }

extension Date {
    /// Noon, so a date stays the same date in another time zone nearby.
    var wholeDay: Date { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: self) ?? self }
    static var today: Date { Date().wholeDay }
}

extension Sketcher.Mode {
    var icon: String {
        switch self {
        case .draw: "pencil"
        case .modify: "cursorarrow"
        case .cursor: "plus.viewfinder"
        case .labels: "tag"
        }
    }
}
