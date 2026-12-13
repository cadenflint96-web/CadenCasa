import Foundation

private typealias G = SketchGeometry

// Which areas are part of the house. UAD 3.6: a building of its own is an outbuilding and never GLA, whatever it was called,
// and finished area that can only be reached through a garage or an unfinished part is not GLA either (ANSI-VERIFY #6, #8).

extension SketchArea {
    /// It has a floor plan of its own with walls around it, so it can tie two parts of a house together.
    fileprivate var isEnclosed: Bool {
        switch scope {
        case nil, .above, .below: true
        case .garage: kind == "Garage"
        case .porch: ["Enclosed Porch", "Enclosed Patio", "3 Season Room"].contains(kind)
        case .misc: kind == "Storage" || kind == "Undefined Area"
        case .outbuilding: false
        }
    }

    /// Finished, or not known yet.
    fileprivate var isPassage: Bool { scope == nil || scope?.isGraded == true && finish != .unfinished }
}

extension SketchDoc {
    /// Above grade, finished, and still not simply part of the house.
    public struct Strays: Hashable, Sendable {
        /// The building stands by itself. It is not in the GLA.
        public var apart: Set<Int> = []
        /// Only a garage or an unfinished part ties it to the rest. It counts, but someone has to look at it.
        public var behind: Set<Int> = []
    }

    /// Two outlines this close are meant to touch. A gap between them has a warning of its own.
    static let beside = 1.0

    /// The house is the group of areas with the most living area. On one floor, areas belong together when their walls meet;
    /// on different floors, when one lies over the other or right next to it.
    public func strays() -> Strays {
        let living = areas.filter(\.isGLA)
        if living.count < 2 { return Strays() }
        // an area that is open right now, because a wall got a new length, is still there
        let all = (areas + layers.flatMap { [$0.chain] + $0.parked }.compactMap(\.reopened)).filter(\.isEnclosed)
        let boxes = all.map { a in (a.points.map(\.x).min()!, a.points.map(\.y).min()!, a.points.map(\.x).max()!, a.points.map(\.y).max()!) }
        var near = Array(repeating: [Int](), count: all.count)
        for i in all.indices {
            for j in all.indices.dropFirst(i + 1) {
                let a = boxes[i], b = boxes[j], k = Self.beside
                if a.0 > b.2 + k || b.0 > a.2 + k || a.1 > b.3 + k || b.1 > a.3 + k { continue }
                if Self.isBeside(all[i].points, all[j].points) { near[i].append(j); near[j].append(i) }
            }
        }
        func reach(from start: Int, _ fits: (SketchArea) -> Bool) -> Set<Int> {
            var seen: Set<Int> = [start], next = [start]
            while let i = next.popLast() { for j in near[i] where fits(all[j]) && seen.insert(j).inserted { next.append(j) } }
            return seen
        }
        func size(_ ids: Set<Int>) -> Double { ids.reduce(0) { $0 + (all[$1].isGLA ? all[$1].size : 0) } }
        var rest = Set(all.indices.filter { all[$0].isGLA }), house: Set<Int> = []
        while let i = rest.min() {
            let group = reach(from: i, \.isPassage)
            if size(group) > size(house) + 0.01 { house = group }
            rest.subtract(group)
        }
        guard let one = house.first else { return Strays() }
        let attached = reach(from: one) { _ in true }
        var out = Strays()
        for i in all.indices where all[i].isGLA && !house.contains(i) {
            if attached.contains(i) { out.behind.insert(all[i].id) } else { out.apart.insert(all[i].id) }
        }
        return out
    }

    static func isBeside(_ a: [SketchPoint], _ b: [SketchPoint]) -> Bool {
        let x = G.walls(a), y = G.walls(b)
        return a.contains { p in y.contains { G.distSeg(p, $0.a, $0.b) <= beside } } || b.contains { p in x.contains { G.distSeg(p, $0.a, $0.b) <= beside } }
            || shared(a, b) > 0.1
    }

    /// Does this area stand by itself, with a house on the same floor?
    func standsApart(_ a: SketchArea) -> Bool {
        let others = onLayer(a.layer).filter { $0.id != a.id }
        return others.contains(where: \.isGLA) && !others.contains { Self.isBeside($0.points, a.points) }
    }
}
