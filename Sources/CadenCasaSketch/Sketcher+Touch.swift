import CadenCasaCore
import CoreGraphics
import Foundation

private typealias G = SketchGeometry

// Fingers and the mouse. They need to know where the measurements are written, so they live next to the scene.

extension Sketcher {
    private var scene: SketchScene { SketchScene(self, report: SketchReport(shown)) }

    private func twoFingers() -> (distance: Double, middle: CGPoint) {
        let p = Array(pointer.spots.values)
        return (max(hypot(p[0].x - p[1].x, p[0].y - p[1].y), 1), CGPoint(x: (p[0].x + p[1].x) / 2, y: (p[0].y + p[1].y) / 2))
    }

    public mutating func touchDown(_ id: Int, at p: CGPoint) {
        pointer.spots[id] = p
        if pointer.spots.count == 2 {
            let t = twoFingers(), g = scale()
            pointer.pinch = (t.distance, g.perFoot, g.feet(t.middle))
            pointer.down = nil
            pointer.grab = nil
            drag = nil
            return
        }
        if pointer.spots.count > 2 || pointer.pinch != nil { return }
        pointer.down = p
        pointer.grab = nil
        if mode != .modify || placing != nil || question != nil { return }
        // on the phone a swipe is an arrow for the number that was typed
        if device == .phone, !input.isEmpty { return }
        let g = scale()
        if let s = side, isOn(s, p, g) { pointer.grab = (.side, g) }
        else if let a = doc.area(selectedArea), G.inside(g.feet(p), a.points) { pointer.grab = (.area(movingAreas), g) }
    }

    private func isOn(_ s: SideInfo, _ p: CGPoint, _ g: SketchScale) -> Bool {
        let a = g.screen(s.a), b = g.screen(s.b)
        return G.distSeg(SketchPoint(p.x, p.y), SketchPoint(a.x, a.y), SketchPoint(b.x, b.y)) < reach(22)
    }

    public mutating func touchMoved(_ id: Int, to p: CGPoint) {
        guard pointer.spots[id] != nil else { return }
        pointer.spots[id] = p
        if let pinch = pointer.pinch {
            if pointer.spots.count == 2 {
                let t = twoFingers()
                zoom(to: pinch.perFoot * t.distance / pinch.distance, keeping: pinch.feet, at: t.middle)
            }
            return
        }
        guard let from = pointer.down else { return }
        let dx = p.x - from.x, dy = p.y - from.y
        if let grab = pointer.grab {
            if drag == nil, hypot(dx, dy) < 7 { return }
            return dragging(grab.what, grab.scale, dx: dx / grab.scale.perFoot, dy: -dy / grab.scale.perFoot)
        }
        // a drag on empty space moves the view (on the phone a swipe is an arrow; on the Mac those are on the keyboard)
        guard device == .mac, pointer.pan != nil || hypot(dx, dy) >= 5 else { return }
        let g = pointer.pan ?? scale()
        pointer.pan = g
        pan(from: g, dx: dx, dy: dy)
    }

    /// `time` in seconds, from any clock.
    public mutating func touchUp(_ id: Int, at p: CGPoint, time: Double) {
        guard pointer.spots.removeValue(forKey: id) != nil else { return }
        if pointer.pinch != nil { if pointer.spots.isEmpty { pointer.pinch = nil }; return }
        guard let from = pointer.down else { return }
        pointer.down = nil
        pointer.grab = nil
        if pointer.pan != nil { pointer.pan = nil; pointer.tap = nil; return }
        if drag != nil { return dropDrag() }
        if question != nil { return } // the question comes first
        let dx = p.x - from.x, dy = p.y - from.y
        if hypot(dx, dy) > 28 {
            // a swipe acts like the arrow pad
            pointer.tap = nil
            if mode == .labels || placing != nil || (mode == .modify && selectedSide == nil && selectedArea == nil) { return }
            let a = (atan2(-dy, dx) * 180 / .pi / 45).rounded() * 45
            return arrow((a + 360).truncatingRemainder(dividingBy: 360))
        }
        if let t = pointer.tap, time - t.at < 0.32, hypot(p.x - t.spot.x, p.y - t.spot.y) < 26 {
            // double-tap: back to the whole sketch, and the first tap never happened
            pointer.tap = nil
            if zoom != nil { snapshot = t.before; zoom = nil }
            return
        }
        pointer.tap = .init(at: time, spot: p, before: snapshot)
        tap(at: p)
    }

    public mutating func touchCancelled(_ id: Int) {
        pointer.spots[id] = nil
        pointer.down = nil
        pointer.grab = nil
        pointer.pan = nil
        if pointer.spots.isEmpty { pointer.pinch = nil }
        drag = nil
    }

    mutating func tap(at p: CGPoint) {
        let g = scale()
        if placing != nil { return placeCopy(at: g.feet(p), g) }
        switch mode {
        case .draw:
            if device == .mac {
                if angleOpen {
                    // a click picks the way on that side of the last wall
                    let f = g.feet(p), u = G.unit(heading)
                    return pickTurn(left: u.x * (f.y - doc.pen.y) - u.y * (f.x - doc.pen.x) >= 0)
                }
                // a click on a wall or an area is for changing it, so Modify comes by itself; a red dot still aims a wall
                if isIdle, !isNearDot(p, g), side(at: p, g) != nil || area(at: g.feet(p)) != nil { setMode(.modify); return tap(at: p) }
            }
            tapInDraw(p, g, dimension: scene.dimension(at: p, slop: true))
        case .modify:
            let s = scene
            tapInModify(p, g, on: s.dimension(at: p, slop: false), around: s.dimension(at: p, slop: true))
        case .cursor: placeCursor(p, g)
        case .labels: tapInLabels(p, g)
        }
    }

    /// Nothing started: no waiting wall, no number, no open outline.
    var isIdle: Bool { mode == .draw && waiting == nil && input.isEmpty && !angleOpen && placing == nil && !doc.layer.chain.isOpen }

    // MARK: The mouse

    public enum Pointing: Sendable { case plain, hand, cross, move, leftRight, upDown, grabbing }

    /// What the mouse is over: the wall that would be picked, and the pointer to show.
    public func hover(at p: CGPoint, in scene: SketchScene) -> (side: Side?, pointing: Pointing) {
        if question != nil { return (nil, .plain) }
        if pointer.pan != nil { return (nil, .grabbing) }
        guard placing == nil, mode == .modify || isIdle else { return (nil, .cross) }
        let g = scene.scale
        if mode == .modify, let s = side, isOn(s, p, g) {
            return (nil, abs(s.b.x - s.a.x) < G.snap ? .leftRight : abs(s.b.y - s.a.y) < G.snap ? .upDown : .move)
        }
        if mode == .draw, isNearDot(p, g) { return (nil, .cross) }
        if scene.dimension(at: p, slop: false) != nil { return (nil, .hand) }
        if let wall = side(at: p, g) { return (wall, .hand) }
        if let id = area(at: g.feet(p)) { return (nil, id == selectedArea ? .move : .hand) }
        return (nil, mode == .draw ? .cross : .plain)
    }

    /// Two fingers on the trackpad, or the wheel.
    public mutating func scroll(dx: Double, dy: Double) { pan(from: scale(), dx: dx, dy: dy) }

    /// A pinch on the trackpad.
    public mutating func magnify(by f: Double, at p: CGPoint) {
        let g = scale()
        zoom(to: g.perFoot * f, keeping: g.feet(p), at: p)
    }
}
