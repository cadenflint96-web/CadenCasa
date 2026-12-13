import Foundation

extension SketchDoc {
    /// The sketch for a job made with the first version's forms: one sheet per level, the main house first.
    /// A detached building gets its own sheets, because it was entered on its own and would land on top of the house.
    /// Nil when nothing was entered.
    public init?(structures: [Structure]) {
        let used = structures.map { s in (s, s.levels.filter { l in !l.openToBelow.isEmpty || l.areas.contains { $0.basis == .exterior && $0.polygon.count >= 3 } }) }
            .filter { !$0.1.isEmpty }
        guard !used.isEmpty else { return nil }
        self.init(layers: [])
        for (s, levels) in used {
            var above = 0, below = 0
            for l in levels {
                let under = l.gradeStatus == .belowGrade
                if under { below += 1 } else { above += 1 }
                let sheet = SketchLayer(id: "L\(newID())", name: s.kind == .mainDwelling ? l.name : s.name + (levels.count > 1 ? ", " + l.name : ""),
                                        level: under ? below : above)
                layers.append(sheet)
                for a in l.areas where a.basis == .exterior && a.polygon.count >= 3 {
                    add(l.alignment.apply(a.polygon), to: sheet, name: a.label, type: Self.type(of: a, in: s, under))
                }
                for hole in l.openToBelow where hole.polygon.count >= 3 {
                    add(l.alignment.apply(hole.polygon), to: sheet, name: "", type: (.misc, nil, SketchKind.openToBelow))
                }
            }
        }
    }

    private mutating func add(_ p: Polygon2D, to sheet: SketchLayer, name: String, type: (scope: SketchScope, finish: SketchFinish?, kind: String)?) {
        var a = SketchArea(id: newID(), layer: sheet.id, points: p.vertices.map { SketchPoint(SketchGeometry.r6($0.x), SketchGeometry.r6($0.y)) },
                           scope: type?.scope, finish: type?.finish, level: type?.scope.isGraded == true ? sheet.level : nil, kind: type?.kind ?? "",
                           name: SketchArea.untyped)
        if type != nil {
            let own = name.trimmingCharacters(in: .whitespacesAndNewlines)
            a.name = own.isEmpty ? Sketcher.Question(a).autoName : own
        }
        areas.append(a)
    }

    /// Nil where the old type has no clear match in the sketcher's lists: that area is asked again instead of guessed.
    private static func type(of a: Area, in s: Structure, _ under: Bool) -> (scope: SketchScope, finish: SketchFinish?, kind: String)? {
        let grade: SketchScope = under ? .below : .above
        let line = ANSIRules.category(for: a, gradeStatus: under ? .belowGrade : .aboveGrade,
                                      meetsCeiling: ANSIRules.ceiling(a.ceiling, grossArea: a.polygon.area).meetsStandard)
        switch line {
        case .garage: return (.garage, nil, "Garage")
        case .carport: return (.garage, nil, "Carport")
        case .porch: return (.porch, nil, "Porch")
        case .patio: return (.porch, nil, "Patio")
        case .balcony: return (.porch, nil, "Balcony")
        case .other: return (.misc, nil, "Undefined Area")
        case .azRoom, .noncontinuousFinished: return nil
        default: break
        }
        switch s.kind {
        case .guestQuarters: return (.outbuilding, nil, "Guest House")
        case .shed: return (.outbuilding, nil, "Shed")
        case .detachedGarage, .other: return nil
        case .mainDwelling: break
        }
        switch line {
        case .finishedAboveGrade, .finishedBelowGrade: return (grade, .finished, "")
        case .unfinishedAboveGrade, .unfinishedBelowGrade: return (grade, .unfinished, "")
        default: return (grade, .nonstandard, "")
        }
    }
}
