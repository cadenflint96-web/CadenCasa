import CadenCasaCore
import SwiftUI

private typealias G = SketchGeometry

extension Path {
    fileprivate static func outlines(_ all: [[SketchPoint]], _ g: SketchScale) -> Path {
        Path { p in for o in all where o.count > 2 { p.addLines(o.map(g.screen)); p.closeSubpath() } }
    }
}

/// The plan on the check page: the rooms, the walls around them, what was missed and what is shared with a neighbor.
/// A working picture on the iPhone, not the sketch page.
public struct ScanPlan: View {
    public enum Spot: Sendable { case room(Int), wall(ScanShape.Wall) }

    var check: ScanCheck, padding: Double, pick: (Spot) -> Void

    public init(_ check: ScanCheck, padding: Double = 26, pick: @escaping (Spot) -> Void) {
        self.check = check
        self.padding = padding
        self.pick = pick
    }

    public var body: some View {
        GeometryReader { geo in
            if let g = Self.scale(check, geo.size, padding) {
                let tags = Self.tags(check, g)
                ZStack(alignment: .topLeading) {
                    Canvas { c, _ in draw(c, g) }.accessibilityHidden(true)
                    ForEach(tags) { t in
                        VStack(spacing: 0) {
                            ForEach(Array(t.lines.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.system(size: t.font, weight: .semibold)).foregroundStyle(t.isOpen ? Look.warn : t.room == nil ? Look.muted : Look.ink)
                            }
                            if !t.size.isEmpty { Text(t.size).font(.system(size: 11)).monospacedDigit().foregroundStyle(Look.muted) }
                        }
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel((t.title.isEmpty ? "Room without a label" : t.title) + (t.size.isEmpty ? "" : ", " + t.size))
                        .accessibilityAddTraits(t.room == nil ? [] : .isButton)
                        .accessibilityAction { if let i = t.room { pick(.room(i)) } }
                        .position(t.at)
                        .allowsHitTesting(false)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { p in if let s = Self.spot(at: p, check, g) { pick(s) } }
            }
        }
    }

    private func draw(_ c: GraphicsContext, _ g: SketchScale) {
        let shape = check.shape, rooms = check.scan.rooms
        let outline = Path.outlines(shape.parts.map(\.exact), g)
        c.fill(outline, with: .color(Look.ink2))
        c.stroke(outline, with: .color(Look.ink2), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        func some(_ f: (ScannedRoom) -> Bool) -> Path { .outlines(rooms.indices.filter { f(rooms[$0]) }.map { shape.rooms[$0] }, g) }
        func gaps(_ a: Set<GapAnswer.Answer>) -> Path { .outlines(shape.answered.filter { a.contains($0.answer) }.map(\.gap.outline), g) }
        func asks(_ r: ScannedRoom) -> Bool { r.asksAboutCeiling && r.low == nil }
        c.fill(some { !$0.isGarage && !asks($0) }, with: .color(.white))
        c.fill(some(\.isGarage), with: .color(Look.g100))
        c.fill(gaps([.stairs, .closet]), with: .color(Look.g100))
        c.fill(gaps([.open]), with: .color(.white))
        c.stroke(gaps([.open]), with: .color(Look.subtle), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        c.fill(some(asks), with: .color(Look.warnSoft))
        let missed = Path.outlines(shape.open.map(\.outline), g)
        c.fill(missed, with: .color(Look.warnSoft))
        c.stroke(missed, with: .color(Look.warn), style: StrokeStyle(lineWidth: 1.75, dash: [6, 4]))
        let shared = Path { p in
            for w in shape.parts.flatMap(\.walls) where w.added == .half {
                func out(_ q: SketchPoint) -> CGPoint { g.screen(SketchPoint(q.x + w.out.x * w.feet, q.y + w.out.y * w.feet)) }
                p.move(to: out(w.a))
                p.addLine(to: out(w.b))
            }
        }
        c.stroke(shared, with: .color(Look.action), style: StrokeStyle(lineWidth: 6, lineCap: .round))
    }

    // MARK: Where things are

    /// `lines` is the name as it fits: smaller, on two lines, or left out where not even that works.
    struct Tag: Identifiable {
        var id: Int, title: String, lines: [String], font: Double, size: String, at: CGPoint, room: Int?, isOpen: Bool
    }

    /// One letter is about 0.58 of the type size wide.
    static func fit(_ name: String, width: Double, height: Double) -> (lines: [String], font: Double) {
        if name.isEmpty { return ([], 11) }
        func size(_ lines: [String]) -> Double { min(11, (width - 4) / (Double(lines.map(\.count).max() ?? 1) * 0.58), (height - 4) / (Double(lines.count) * 1.25)) }
        var best = (lines: [name], font: size([name]))
        let words = name.split(separator: " ").map(String.init)
        if best.font < 10, words.count > 1 {
            for i in 1..<words.count {
                let two = [words[..<i].joined(separator: " "), words[i...].joined(separator: " ")], f = size(two)
                if f > best.font { best = (two, f) }
            }
        }
        return best.font < 7.5 ? ([], 11) : best
    }

    static func scale(_ check: ScanCheck, _ size: CGSize, _ padding: Double) -> SketchScale? {
        SketchScale(fitting: check.shape.parts.flatMap(\.exact) + check.shape.rooms.flatMap { $0 }, in: size, padding: padding)
    }

    static func tags(_ check: ScanCheck, _ g: SketchScale) -> [Tag] {
        var out: [Tag] = []
        func box(_ o: [SketchPoint]) -> (w: Double, h: Double) {
            let x = o.map(\.x), y = o.map(\.y)
            return ((x.max() ?? 0) - (x.min() ?? 0), (y.max() ?? 0) - (y.min() ?? 0))
        }
        func fits(_ t: String, _ o: [SketchPoint]) -> Bool { let b = box(o); return Double(t.count) * 5.9 < b.w * g.perFoot && b.h * g.perFoot > 28 }
        func add(_ title: String, _ size: String, _ o: [SketchPoint], room: Int?, isOpen: Bool) {
            let b = box(o), f = fit(title, width: b.w * g.perFoot, height: b.h * g.perFoot)
            out.append(Tag(id: out.count, title: title, lines: f.lines, font: f.font, size: size, at: middle(o), room: room, isOpen: isOpen))
        }
        func middle(_ o: [SketchPoint]) -> CGPoint { let m = G.centroid(o); return g.screen(m) }
        for (i, o) in check.shape.rooms.enumerated() {
            let b = box(o), size = "\(SketchFormat.length(b.w)) × \(SketchFormat.length(b.h))", name = check.names[i] == ScannedRoom.noLabel ? "" : check.names[i], r = check.scan.rooms[i]
            add(name, fits(size, o) && fits(name, o) ? size : "", o, room: i, isOpen: r.asksAboutCeiling && r.low == nil)
        }
        for k in check.shape.open { add(k.isWide ? "Missed?" : "Missed", "", k.outline, room: nil, isOpen: true) }
        for k in check.shape.answered where k.answer != .outside {
            let long = k.answer == .stairs ? "Stairs" : k.answer.title, short = k.answer == .stairs ? "Stairs" : k.answer == .closet ? "Counted" : "Open"
            add(fits(long, k.gap.outline) ? long : short, "", k.gap.outline, room: nil, isOpen: false)
        }
        return out
    }

    /// In a townhome the outside walls can be tapped, too, and they come first.
    static func spot(at p: CGPoint, _ check: ScanCheck, _ g: SketchScale) -> Spot? {
        let f = g.feet(p)
        if check.scan.home == .townhome {
            let near = check.shape.parts.flatMap(\.walls).map { (w: $0, d: G.distSeg(f, $0.a, $0.b) * g.perFoot) }.min { $0.d < $1.d }
            if let near, near.d < 18 { return .wall(near.w) }
        }
        // where rooms overlap: the one whose name is nearest the finger, of two in the same spot the newest
        let rooms = check.shape.rooms
        return rooms.indices.reversed().filter { G.inside(f, rooms[$0]) }.min { G.dist(f, G.centroid(rooms[$0])) < G.dist(f, G.centroid(rooms[$1])) }.map(Spot.room)
    }
}

/// Saved rooms, small. `last`: the one to go back to, in blue.
public struct RoomsPicture: View {
    var rooms: [[SketchPoint]], last: Bool, padding: Double

    public init(_ rooms: [[SketchPoint]], last: Bool = false, padding: Double = 12) {
        self.rooms = rooms
        self.last = last
        self.padding = padding
    }

    public var body: some View {
        Canvas { c, size in
            guard let g = SketchScale(fitting: rooms.flatMap { $0 }, in: size, padding: padding) else { return }
            let line = last ? 1.5 : 2.0, rest = Path.outlines(last ? Array(rooms.dropLast()) : rooms, g)
            c.fill(rest, with: .color(.white))
            c.stroke(rest, with: .color(last ? Look.ink2 : Look.ink), style: StrokeStyle(lineWidth: line, lineJoin: .round))
            if last, let blue = rooms.last {
                let p = Path.outlines([blue], g)
                c.fill(p, with: .color(Look.accentSoft2))
                c.stroke(p, with: .color(Look.accent), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The small model over the camera: the saved rooms flat, the walls of this one standing. White on the picture.
public struct ScanModel: View {
    var saved: [[SketchPoint]], live: RoomPieces

    public init(saved: [[SketchPoint]], live: RoomPieces) {
        self.saved = saved
        self.live = live
    }

    public var body: some View {
        Canvas { c, size in
            /// Seen from above at an angle.
            func ob(_ p: SketchPoint, _ z: Double) -> CGPoint { CGPoint(x: p.x + p.y * 0.42, y: -(p.y * 0.5) - z * 0.62) }
            let floor = live.outline ?? []
            let all = (saved.flatMap { $0 } + floor).map { ob($0, 0) } + live.walls.flatMap { w in [ob(w.a, 0), ob(w.b, 0), ob(w.a, w.height), ob(w.b, w.height)] }
            guard let x0 = all.map(\.x).min(), let x1 = all.map(\.x).max(), let y0 = all.map(\.y).min(), let y1 = all.map(\.y).max() else { return }
            let k = min((size.width * 0.7) / max(x1 - x0, 1), (size.height - 16) / max(y1 - y0, 1), 7.5)
            func at(_ p: SketchPoint, _ z: Double = 0) -> CGPoint { let q = ob(p, z); return CGPoint(x: size.width / 2 + (q.x - (x0 + x1) / 2) * k, y: size.height / 2 + (q.y - (y0 + y1) / 2) * k) }
            func shape(_ o: [CGPoint]) -> Path { Path { p in p.addLines(o); p.closeSubpath() } }
            func put(_ p: Path, _ fill: Double, _ line: Double, _ width: Double) {
                c.fill(p, with: .color(.white.opacity(fill)))
                c.stroke(p, with: .color(.white.opacity(line)), style: StrokeStyle(lineWidth: width, lineJoin: .round))
            }
            for o in saved where o.count > 2 { put(shape(o.map { at($0) }), 0.1, 0.45, 1) }
            if floor.count > 2 { put(shape(floor.map { at($0) }), 0.22, 1, 1.5) }
            for w in live.walls { put(shape([at(w.a), at(w.b), at(w.b, w.height), at(w.a, w.height)]), 0.16, 1, 1.5) }
        }
        .accessibilityHidden(true)
    }
}
