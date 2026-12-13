#if os(macOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

/// The keyboard belongs to the sketch unless the cursor is in a text field.
@MainActor
final class MacKeys {
    private var monitor: Any?
    private var pair = ArrowPair()
    private var clock: Task<Void, Never>?
    private weak var ui: MacUI?
    private weak var library: JobLibrary?

    func start(_ ui: MacUI, _ library: JobLibrary) {
        self.ui = ui
        self.library = library
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .leftMouseDown]) { [weak self] e in
            nonisolated(unsafe) let event = e
            let used = MainActor.assumeIsolated { self?.take(event) ?? false }
            return used ? nil : e
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// True when the key did its work here.
    private func take(_ e: NSEvent) -> Bool {
        guard let ui, let window = ui.window, e.window === window, window.attachedSheet == nil else { return false }
        switch e.type {
        case .leftMouseDown: clicked(e, ui, window); return false
        case .keyUp: if Self.arrow(e) != nil { arrowIsOver() }; return false
        default: return keyDown(e, ui, window)
        }
    }

    /// A click anywhere but in a field gives the keyboard back to the sketch.
    private func clicked(_ e: NSEvent, _ ui: MacUI, _ window: NSWindow) {
        guard ui.isTyping else { return }
        var v = window.contentView?.superview?.hitTest(e.locationInWindow)
        while let view = v {
            if view is NSTextField || view is NSTextView { return }
            v = view.superview
        }
        ui.letGoOfText()
    }

    private func keyDown(_ e: NSEvent, _ ui: MacUI, _ window: NSWindow) -> Bool {
        let held = e.modifierFlags.intersection([.command, .control, .option]), typing = ui.isTyping
        let c = e.charactersIgnoringModifiers ?? ""
        if held == .command, !typing, let store = library?.sketch {
            if c == "=" { store.run { $0.zoom(by: 1.25) }; return true }
            if c == "c", store.s.selectedArea != nil, store.s.mode == .modify, store.s.question == nil { store.run { $0.askingCopy = true; $0.input = "" }; return true }
        }
        if !held.isEmpty { return false }
        if typing {
            guard e.keyCode == 53 else { return false }
            if ui.spot == .find { ui.find = "" }
            ui.letGoOfText()
            return true
        }
        if c == "?" || c == "/" { ui.showsKeys.toggle(); return true }
        if ui.showsKeys, e.keyCode == 53 { ui.showsKeys = false; return true }
        guard let store = library?.sketch else { return false }
        if let a = Self.arrow(e) {
            if !e.isARepeat { arrow(a) }
            return true
        }
        arrowIsOver()
        let press: Sketcher.Press
        switch e.keyCode {
        case 51, 117:
            // holding the key down on a typed number must not go on to the picked area
            if e.isARepeat, store.s.input.isEmpty, store.s.selectedArea != nil { return true }
            press = .delete
        case 36, 76: press = .enter
        case 53: press = .escape
        case 48: press = .tab(back: e.modifierFlags.contains(.shift))
        default:
            guard let ch = c.first, c.count == 1 else { return false }
            press = .character(ch)
        }
        // a button reached with Tab does its own thing
        if NSApp.isFullKeyboardAccessEnabled, press == .enter || press == .character(" "), let r = window.firstResponder, r !== window, !(r is Mouse.Pad) { return false }
        var used = false
        let was = store.s.mode
        store.run { used = $0.key(press) }
        if store.s.mode == .labels, was != .labels { ui.wanted = .label }
        return used
    }

    private static func arrow(_ e: NSEvent) -> Double? {
        switch e.keyCode {
        case 124: 0
        case 126: 90
        case 123: 180
        case 125: 270
        default: nil
        }
    }

    /// Two arrows within a moment of each other make the slanted one between them.
    private func arrow(_ degrees: Double) {
        clock?.cancel()
        if let now = pair.press(degrees) { library?.sketch?.run { $0.arrowKey(now) } }
        guard pair.waiting != nil else { return }
        clock = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(110))
            if !Task.isCancelled { self?.arrowIsOver() }
        }
    }

    private func arrowIsOver() {
        clock?.cancel()
        if let a = pair.release() { library?.sketch?.run { $0.arrowKey(a) } }
    }
}

extension Sketcher {
    /// Another tool while the question is open: the area keeps "No type yet" and its amber note.
    mutating func leaveAndPick(_ m: Mode) {
        if question != nil { leaveQuestion() }
        pick(m)
    }
}

/// The mouse and the trackpad on the sheet.
struct Mouse: NSViewRepresentable {
    var store: SketchStore

    func makeNSView(context: Context) -> Pad { let v = Pad(); v.store = store; return v }
    func updateNSView(_ v: Pad, context: Context) { v.store = store }

    final class Pad: NSView {
        weak var store: SketchStore?

        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self))
        }

        private func at(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

        override func mouseDown(with e: NSEvent) { let p = at(e); store?.run { $0.touchDown(0, at: p) }; point(p) }
        override func mouseDragged(with e: NSEvent) { let p = at(e); store?.run { $0.touchMoved(0, to: p) }; point(p) }
        override func mouseUp(with e: NSEvent) { let p = at(e), t = e.timestamp; store?.run { $0.touchUp(0, at: p, time: t) }; point(p) }
        override func cursorUpdate(with e: NSEvent) { over(e) }
        override func mouseMoved(with e: NSEvent) { over(e) }
        override func mouseEntered(with e: NSEvent) { over(e) }
        override func mouseExited(with e: NSEvent) { store?.point(at: nil); NSCursor.arrow.set() }

        override func scrollWheel(with e: NSEvent) {
            let k = e.hasPreciseScrollingDeltas ? 1.0 : 10, dx = e.scrollingDeltaX * k, dy = e.scrollingDeltaY * k
            if dx != 0 || dy != 0 { store?.run { $0.scroll(dx: dx, dy: dy) } }
        }

        override func magnify(with e: NSEvent) { let p = at(e), f = 1 + e.magnification; if f > 0.2 { store?.run { $0.magnify(by: f, at: p) } } }

        /// Buttons lie on top of the sheet: over those the mouse is theirs.
        private func over(_ e: NSEvent) {
            guard let frame = window?.contentView?.superview, frame.hitTest(e.locationInWindow) === self else { store?.point(at: nil); return NSCursor.arrow.set() }
            point(at(e))
        }

        private func point(_ p: CGPoint) {
            guard let store else { return }
            let h = store.s.hover(at: p, in: store.scene)
            store.point(at: h.side)
            switch h.pointing {
            case .plain: NSCursor.arrow.set()
            case .hand: NSCursor.pointingHand.set()
            case .cross: NSCursor.crosshair.set()
            case .move: NSCursor.openHand.set()
            case .leftRight: NSCursor.resizeLeftRight.set()
            case .upDown: NSCursor.resizeUpDown.set()
            case .grabbing: NSCursor.closedHand.set()
            }
        }
    }
}

/// A tall title bar with the window's own buttons in the middle of it, over our bar.
struct WindowSetup: NSViewRepresentable {
    var ui: MacUI

    func makeNSView(context: Context) -> Finder { let v = Finder(); v.ui = ui; return v }
    func updateNSView(_ v: Finder, context: Context) {}

    final class Finder: NSView {
        weak var ui: MacUI?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            ui?.window = window
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.styleMask.insert(.fullSizeContentView)
            let bar = NSToolbar(identifier: "bar")
            bar.showsBaselineSeparator = false
            window.toolbar = bar
            window.toolbarStyle = .unified
            // keys go to the sketch, not to the first field
            DispatchQueue.main.async { [weak window] in window?.makeFirstResponder(nil) }
        }
    }
}
#endif
