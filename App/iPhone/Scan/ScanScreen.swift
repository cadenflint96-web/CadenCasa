#if os(iOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

/// Scanning one floor: the camera, then the check page. The room and the pause are sheets over it.
struct ScanScreen: View {
    @State private var flow: ScanFlow
    @Binding var setup: Sketcher.ScanSetup?

    init(store: SketchStore, setup: Binding<Sketcher.ScanSetup?>, save: @escaping () -> Void, leave: @escaping (Bool) -> Void) {
        _flow = State(initialValue: ScanFlow(store, save: save, leave: leave))
        _setup = setup
    }

    var body: some View {
        Group {
            if flow.step == .check || (flow.step == .room && !flow.isNew) { CheckPage(flow: flow, setup: $setup) } else { LivePage(flow: flow) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onAppear { flow.begin() }
        .onDisappear { flow.end() }
        .sheet(isPresented: Binding(get: { flow.step == .room || flow.step == .paused }, set: { if !$0, flow.step == .room, !flow.isNew { flow.checkLevel() } })) {
            if flow.sheet == .room { RoomSheet(flow: flow).interactiveDismissDisabled(flow.isNew) } else { PausedSheet(flow: flow).interactiveDismissDisabled() }
        }
    }
}

// MARK: The camera

private struct LivePage: View {
    var flow: ScanFlow

    var body: some View {
        ZStack {
            Color(Look.hex(0x15171a)).ignoresSafeArea()
            CameraPicture(view: flow.cameraView).ignoresSafeArea().accessibilityHidden(true)
            VStack(spacing: 0) {
                LinearGradient(colors: [shade(0.75), shade(0)], startPoint: .top, endPoint: .bottom).frame(height: 190)
                Spacer()
                LinearGradient(stops: [.init(color: shade(0), location: 0), .init(color: shade(0.92), location: 0.45)], startPoint: .top, endPoint: .bottom).frame(height: 330)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            if flow.step == .live { controls }
        }
        .statusBarHidden()
    }

    private func shade(_ o: Double) -> Color { Look.hex(0x101216, o) }

    private var controls: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Text(flow.title).type(15, .semibold, .white).fixedSize().accessibilityAddTraits(.isHeader)
                Text(flow.savedText).type(12, .regular, .white).monospacedDigit().lineLimit(1)
            }
            .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
            .frame(height: 44)
            .padding(.top, 8)
            HStack(spacing: 8) {
                if flow.camera != .scanning { ProgressView().tint(.white).controlSize(.small) }
                Text(flow.tip).type(15, .medium, .white).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 9).padding(.horizontal, 16)
            .background(shade(0.72), in: .rect(cornerRadius: 20))
            .frame(maxWidth: 340)
            .padding(.top, 12)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
            .animation(.easeOut(duration: 0.15), value: flow.tip)
            Spacer()
            MapCard(flow: flow).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            HStack(spacing: 14) {
                Button { flow.pause() } label: {
                    Image(systemName: "pause.fill").type(22, .medium, .white).frame(width: 58, height: 58)
                        .background(shade(0.8), in: .circle).overlay(Circle().strokeBorder(.white.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(Press()).accessibilityLabel("Pause the scan")
                Button { flow.finishRoom() } label: {
                    Text("Finish room").type(17, .semibold, flow.isClosed ? .white : Look.ink).frame(maxWidth: .infinity).frame(height: 58)
                        .background(flow.isClosed ? Look.action : .white, in: .capsule)
                }
                .buttonStyle(Press())
                .disabled(!flow.canFinish)
                .opacity(flow.canFinish ? 1 : 0.45)
            }
            .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 12)
        }
    }
}

/// The floor plan as it is being built, with where the phone is and points. A tap makes it bigger.
private struct MapCard: View {
    var flow: ScanFlow
    @Environment(\.accessibilityReduceMotion) private var still

    private var walls: String {
        switch flow.live.walls.count {
        case 0: "Finding walls"
        case 1: "1 wall"
        case let n: "\(n) walls"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous), isBig = flow.mapIsBig
        Button { withAnimation(still ? nil : .easeOut(duration: 0.2)) { flow.mapIsBig.toggle() } } label: {
            VStack(spacing: 0) {
                ScanMap(saved: flow.mapRooms, live: flow.live, pose: flow.pose)
                    .frame(height: isBig ? 280 : 114)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: isBig ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").type(12, .semibold, .white)
                            .shadow(color: .black.opacity(0.6), radius: 2).padding(9)
                    }
                HStack(spacing: 6) {
                    Image(systemName: flow.isClosed ? "checkmark.circle.fill" : "viewfinder").type(12, .semibold, flow.isClosed ? Look.hex(0x65ffc1) : .white)
                    Text(walls).type(12, .semibold, .white).monospacedDigit().lineLimit(1)
                }
                .frame(maxWidth: .infinity).frame(height: 30)
                .background(.black.opacity(0.25))
            }
            .frame(maxWidth: isBig ? .infinity : 144)
            .background(Look.hex(0x182026, 0.86))
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.3), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(Press())
        .accessibilityLabel("Map of the scan, \(walls)" + (flow.isClosed ? ", all closed" : ""))
        .accessibilityHint(isBig ? "Makes it smaller" : "Makes it bigger")
    }
}

/// Holds the camera's own view. It is made once and only moves in here.
private struct CameraPicture: UIViewRepresentable {
    var view: UIView?

    func makeUIView(context: Context) -> UIView { let v = UIView(); v.clipsToBounds = true; v.isUserInteractionEnabled = false; return v }

    func updateUIView(_ v: UIView, context: Context) {
        guard v.subviews.first !== view else { return }
        for s in v.subviews { s.removeFromSuperview() }
        guard let view else { return }
        view.frame = v.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.addSubview(view)
    }
}

// MARK: One room

private struct RoomSheet: View {
    var flow: ScanFlow
    @State private var removing = false

    var body: some View {
        if let room = flow.room { Panel(title: flow.roomTitle, sub: "", side: ("Scan again", { flow.scanAgain() })) { content(room) } foot: { foot }
            .alert("Remove \(flow.roomTitle)?", isPresented: $removing) {
                Button("Remove", role: .destructive) { flow.removeRoom() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("To get it back, you would have to scan it again.") }
        }
    }

    private func content(_ r: ScannedRoom) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                RoomsPicture([r.squared]).frame(width: 96, height: 96).background(Look.canvas, in: .rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.sizeText).type(20, .semibold).monospacedDigit()
                    Text("\(SketchFormat.area(r.squareFeet)) sq ft inside · ceiling \(r.ceilingText)")
                        .type(13, .regular, Look.muted).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            if flow.isNew, !flow.note.isEmpty { amber(flow.note) }
            if r.unseen != nil { amber(r.unseenNote) }
            if r.isTooLong { amber("Over 30′ long. The scanner is less exact there: scan it in two parts, or tape its walls.") }
            if r.isLow, flow.picked != ScannedRoom.garage { amber(r.lowNote) }
            AskBox("Label on the sketch", flow.roomWhy, open: flow.picked.isEmpty) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(flow.labels, id: \.self) { k in Choice(title: k, on: flow.picked == k) { flow.picked = k } }
                    if !flow.showsAll {
                        Button { flow.showsAll = true } label: { Text("More labels").type(14, .medium, Look.accent).frame(maxWidth: .infinity).frame(height: Metrics.field) }.buttonStyle(Press())
                    }
                }
            }
        }
    }

    private func amber(_ t: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").type(14, .medium, Look.warn).padding(.top, 1).accessibilityLabel("Check this")
            Text(t).type(13).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10).padding(.horizontal, 12)
        .plate(12, .none, fill: Look.warnSoft, ring: Look.warnLine)
    }

    private var foot: some View {
        let off = flow.picked.isEmpty
        return HStack(spacing: 8) {
            if flow.asksWhatNext {
                Pill("Done with level", height: 48, size: 15, fills: true) { flow.doneWithLevel() }.opacity(off ? 0.5 : 1).disabled(off)
                Pill("Next room", nil, .primary, height: 48, size: 15, fills: true) { flow.nextRoom() }.opacity(off ? 0.5 : 1).disabled(off)
            } else {
                if !flow.isNew { Pill("Remove", "trash", height: 48, size: 15, tint: Look.danger) { removing = true } }
                Pill("Done", "checkmark", .primary, height: 48, size: 15, fills: true) { flow.doneWithLevel() }.opacity(off ? 0.5 : 1).disabled(off)
            }
        }
    }
}

// MARK: Paused

private struct PausedSheet: View {
    var flow: ScanFlow

    var body: some View {
        let any = !flow.rooms.isEmpty
        Panel(title: "Scan paused", sub: flow.pausedSub) {
            VStack(alignment: .leading, spacing: 16) {
                if !flow.note.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle").type(14, .medium, Look.accent).padding(.top, 1)
                        Text(flow.note).type(13).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 10).padding(.horizontal, 12)
                    .plate(12, .none, fill: Look.accentSoft, ring: Look.accent.opacity(0.2))
                }
                if any {
                    HStack(spacing: 14) {
                        RoomsPicture(flow.scan.flatMap { ScanShape($0)?.rooms } ?? [], last: true, padding: 8).frame(width: 120, height: 96).background(Look.canvas, in: .rect(cornerRadius: 10))
                        Text(flow.pausedText).type(14, .regular, Look.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(spacing: 8) {
                    if flow.isLost {
                        Pill("Check the level", nil, .primary, height: 48, size: 15, fills: true) { flow.checkLevel() }
                    } else {
                        Pill("Keep scanning", nil, .primary, height: 48, size: 15, fills: true) { flow.keepScanning() }
                        if any { Pill("No more rooms, check the level", height: 48, size: 15, fills: true) { flow.checkLevel() } }
                    }
                    if any { Pill("Finish it later", nil, .ghost, height: 48, size: 15, fills: true) { flow.finishLater() } }
                    else { Pill("Stop, nothing to keep", height: 48, size: 15, fills: true) { flow.dropScan() } }
                }
            }
        } foot: { EmptyView() }
    }
}

// MARK: The check page

private struct CheckPage: View {
    var flow: ScanFlow
    @Binding var setup: Sketcher.ScanSetup?
    /// Worked out once per change, not once per frame.
    @State private var check: ScanCheck?

    var body: some View {
        VStack(spacing: 0) {
            if let check {
                bar(check)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ScanPlan(check) { spot in
                            switch spot {
                            case let .room(i): flow.open(i)
                            case let .wall(w): flow.share(w, check)
                            }
                        }
                        .frame(height: 304)
                        .card()
                        .clipShape(.rect(cornerRadius: 14))
                        if check.scan.home == .townhome { shared(check) }
                        if !check.overlaps.isEmpty { warning(check.overlaps, "The overlap counts once. If a room is in the wrong place, tap it on the plan and scan it again or remove it.") }
                        if !check.unseen.isEmpty { warning(check.unseen, "The scanner drew the outline straight across there. Fine where a room is open to the next one. If there is a wall, tap the room and scan it again.") }
                        if !check.apart.isEmpty {
                            warning(check.apart.map { "\($0): not next to the other rooms" }, "It goes in the sketch as an area of its own. If a room between them is missing, scan it first.")
                        }
                        ForEach(check.cards) { card($0, check) }
                        answers(check)
                        if !check.noCeiling.isEmpty { Text(check.noCeiling).type(12, .regular, Look.muted).padding(.horizontal, 4) }
                        Text("Tap a room to rename it, scan it again or remove it.").type(12, .regular, Look.muted).padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 20)
                }
                foot(check)
            }
        }
        .background(Look.canvas.ignoresSafeArea())
        .onChange(of: flow.store.s.doc, initial: true) { _, doc in if let new = ScanCheck(doc, own: flow.store.s.ownLabels) { check = new } }
    }

    private func bar(_ c: ScanCheck) -> some View {
        HStack(spacing: 6) {
            Button { flow.finishLater() } label: { Image(systemName: "chevron.left").type(18, .medium, Look.ink2).frame(width: 40, height: 44) }
                .buttonStyle(Press()).accessibilityLabel("Back to the job").padding(.trailing, -4)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.title).type(14, .semibold).accessibilityAddTraits(.isHeader)
                Text(c.subtitle).type(12, .regular, Look.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 4) { Text(SketchFormat.area(c.squareFeet)).type(15, .semibold).monospacedDigit(); Text("sq ft").type(12, .regular, Look.muted) }
                Text(c.squareFeetNote).type(12, .regular, Look.muted)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.leading, 4).padding(.trailing, 12)
        .frame(height: 56)
        .background(.white)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func shared(_ c: ScanCheck) -> some View {
        let done = c.sharedWalls > 0
        return VStack(alignment: .leading, spacing: 2) {
            Text(c.sharedTitle).type(14, .medium, done ? Look.ink : Look.warn)
            Text(c.sharedDetail).type(12, .regular, Look.ink2)
        }
        .padding(.vertical, 10).padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plate(12, .none, fill: done ? .white : Look.warnSoft, ring: done ? Look.line : Look.warnLine)
        .accessibilityElement(children: .combine)
    }

    /// Something to look at that needs no answer.
    private func warning(_ lines: [String], _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(lines, id: \.self) { Text($0).type(14, .medium, Look.warn) }
            Text(detail).type(12, .regular, Look.ink2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 10).padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plate(12, .none, fill: Look.warnSoft, ring: Look.warnLine)
        .accessibilityElement(children: .combine)
    }

    private func card(_ w: ScanCheck.Card, _ c: ScanCheck) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle").type(14, .medium, Look.warn).padding(.top, 2).accessibilityLabel("Check this")
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.title).type(14, .medium, Look.warn)
                    Text(w.detail).type(12, .regular, Look.ink2)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(w.picks, id: \.title) { p in Choice(title: p.title, on: false) { flow.press(p.action, c) } }
            }
        }
        .padding(12)
        .plate(12, .none, fill: Look.warnSoft, ring: Look.warnLine)
    }

    private func answers(_ c: ScanCheck) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(c.scan.home.title).type(14, .medium)
                    Text(c.walls).type(12, .regular, Look.muted)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                change { setup = flow.store.s.waitingSetup }
            }
            .frame(minHeight: 56)
            ForEach(c.said) { w in
                Hairline()
                HStack(spacing: 12) {
                    Text(w.title).type(13).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    change { flow.press(w.undo, c) }
                }
                .frame(minHeight: 48)
            }
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .card()
    }

    private func change(_ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text("Change").type(13, .medium, Look.accent).padding(.horizontal, 10).frame(height: 44) }.buttonStyle(Press())
    }

    private func foot(_ c: ScanCheck) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !c.needs.isEmpty { Text(c.stillNeeded).type(12, .medium, Look.warn) }
            HStack(spacing: 8) {
                Pill("Scan more", "viewfinder", size: 15, fills: true) { flow.scanMore() }
                Pill("Put in sketch", "checkmark", .primary, size: 15, fills: true) { flow.place() }.opacity(c.needs.isEmpty ? 1 : 0.5).disabled(!c.needs.isEmpty)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.white.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Hairline() }
    }
}
#endif
