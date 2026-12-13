import CadenCasaCore
import CadenCasaSketch
import Observation
import SwiftUI

/// One open sketch: the drawing rules, and what they look like right now.
@MainActor @Observable
final class SketchStore {
    private(set) var s: Sketcher
    private(set) var report: SketchReport
    private(set) var scene: SketchScene
    /// The mouse (Mac): the wall it is over.
    private(set) var hover: Sketcher.Side?

    @ObservationIgnored private let changed: (SketchDoc) -> Void
    @ObservationIgnored private var toastTimer: Task<Void, Never>?

    init(_ doc: SketchDoc, device: Sketcher.Device, changed: @escaping (SketchDoc) -> Void) {
        var s = Sketcher(device: device)
        s.open(doc)
        let d = UserDefaults.standard
        if let own = d.stringArray(forKey: "ownLabels") { s.ownLabels = own }
        if let favorites = d.stringArray(forKey: "favoriteLabels") { s.favorites = favorites }
        let report = SketchReport(doc)
        self.s = s
        self.report = report
        scene = SketchScene(s, report: report)
        self.changed = changed
    }

    /// Every change goes through here.
    func run(_ change: (inout Sketcher) -> Void) {
        var new = s
        change(&new)
        let old = s
        if new.shown != old.shown { report = SketchReport(new.shown) }
        scene = SketchScene(new, report: report)
        s = new
        if let h = hover, Sketcher.info(new.doc, h) == nil { hover = nil }
        if new.doc != old.doc { changed(new.doc) }
        if new.ownLabels != old.ownLabels { UserDefaults.standard.set(new.ownLabels, forKey: "ownLabels") }
        if new.favorites != old.favorites { UserDefaults.standard.set(new.favorites, forKey: "favoriteLabels") }
        if new.toastCount != old.toastCount { showToast(new) }
    }

    private func showToast(_ new: Sketcher) {
        toastTimer?.cancel()
        AccessibilityNotification.Announcement(new.toast).post()
        toastTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            if !Task.isCancelled { self?.run { $0.toast = "" } }
        }
    }

    func resize(_ size: CGSize) {
        if size != s.canvas, size.width > 0, size.height > 0 { run { $0.canvas = size } }
    }

    func point(at side: Sketcher.Side?) { if side != hover { hover = side } }

    /// The wall under the mouse, unless it is the picked one.
    var hoverLine: [CGPoint] {
        guard let hover, hover != s.selectedSide, s.drag == nil, let i = Sketcher.info(s.doc, hover) else { return [] }
        return [scene.scale.screen(i.a), scene.scale.screen(i.b)]
    }

    /// Warnings as the sketch shows them: the outline being drawn is not one yet.
    var warnings: [SketchReport.Warning] { s.warnings(report, whileDrawing: true) }
}
