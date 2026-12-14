import PulselingKit
import SwiftUI

/// The inside of the tent (docs/design/28): one small room on one screen, drawn from the world's own tiles at three
/// points to the pixel. The pet walks about in it (tap the floor), and each piece of furniture is a way into
/// something that already exists: the desk is the notice board (work, study, travel), the shelf is the keepsakes,
/// the stove is the pocket's food, the letter box is the friends' gifts, the window shows the real hour and
/// weather, the bed is where it sleeps (at night it is already there), the door goes back out.
struct Room: View {
    let look: PetFigure.Look
    /// Out on an outing or a trip: the room is empty and the bed made.
    var away = false
    /// Friends' gifts waiting in the letter box.
    var mail = 0
    /// How it slept last night (the morning card's line), shown over the bed while it sleeps there.
    var slept: String?
    /// The souvenirs it has brought back from trips (up to two stand on top of the shelf).
    var keepsakes: [String] = []
    /// Something from the pocket to eat: it falls from above, the pet hops and a heart rises.
    var fed: RoomFeed?
    /// The server's world (the room's furniture, the beans) and a way to ask it for something; true if it was done.
    var world: WorldState?
    var act: (WorldAction) async -> Bool = { _ in false }
    var onBoard: () -> Void
    var onShelf: () -> Void
    var onKitchen: () -> Void
    var onPost: () -> Void
    var onLeave: () -> Void
    /// The bands taken by controls floating over the room (the top bar, the book): its own stay clear of them.
    var chrome = EdgeInsets()

    @State private var walk = RoomWalk(at: RoomPlan.stand(.door))
    @State private var face = 1.0
    @State private var sleeping = false
    @State private var looking = false
    @State private var bumped: RoomPlan.Piece?
    /// Bumped by every new errand, so an older walk's arrival does nothing.
    @State private var errand = 0
    /// The same quiet effects as the world (they honour Settings' sound switch).
    @State private var sound = WorldSound()
    @State private var biteItem: String?
    @State private var biteAt = Date.distantPast
    /// The stamps it has earned (Firsts), hung on the wall.
    @AppStorage(Firsts.key) private var firsts = ""
    @State private var sky: String?
    @State private var night = WorldEngine.timeOfDay(.now) == .night
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Moving the furniture about (the button in the corner), with the piece in hand and the ones just put down.
    @State private var editing = false
    @State private var selected: Int?
    @State private var drag: RoomDrag?
    @State private var settle: [Int: RoomSettle] = [:]
    @State private var born: [Int: Date] = [:]
    @State private var bumpedPiece: Int?
    @State private var shopShown = false
    @State private var selectAfterPut = false
    @State private var dropTick = 0
    @State private var fullTick = 0
    /// Using a piece that looks after a low need (board ㉔): that need's icon floats over it for a moment.
    @State private var caring: String?

    var body: some View {
        ZStack {
            stage
            if editing { tray.transition(.move(edge: .bottom).combined(with: .opacity)) }
            editButton
        }
        .overlay(alignment: .topLeading) {
            // The fish it has caught at night (board ㊽), in a tank by the wall; out of the way while moving furniture.
            if let tank = world?.tank, !tank.isEmpty, !editing {
                VStack(alignment: .leading, spacing: 3) {
                    FishTank(fish: tank)
                    // Its name and how many kinds so far.
                    Text("鱼缸 \(tank.count)/\(Fish.all.count)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                        .accessibilityHidden(true)
                }
                    .padding(.top, chrome.top + 10).padding(.leading, 14)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : Motion.base, value: editing)
        .sheet(isPresented: $shopShown) { RoomShop(world: world, act: act) }
        .sensoryFeedback(.impact(weight: .light), trigger: dropTick)
        .sensoryFeedback(.warning, trigger: fullTick)
        .sensoryFeedback(.selection, trigger: drag?.ok)
        .onChange(of: pieceIDs) { old, new in
            let fresh = Set(new).subtracting(old)
            for id in fresh { born[id] = Date() }
            if selectAfterPut, let id = fresh.first {
                selectAfterPut = false
                selected = id
            }
        }
        .onChange(of: away) { _, gone in if gone { editing = false } }
    }

    private var stage: some View {
        GeometryReader { g in
            let s = max(2, min(g.size.width / RoomPlan.width, g.size.height / RoomPlan.height).rounded(.down))
            ZStack {
                // The room is drawn at a whole-pixel scale, so on a tall phone there's room left above and below:
                // the wall carries on up in shadow and the floor down, instead of black bands.
                VStack(spacing: 0) {
                    Color(red: 0.42, green: 0.36, blue: 0.28)
                    Color(red: 0.36, green: 0.25, blue: 0.14)
                }
                .overlay {
                    LinearGradient(colors: [.black.opacity(0.45), .clear, .clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                }
                scene(s)
                    .frame(width: RoomPlan.width * s, height: RoomPlan.height * s)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .ignoresSafeArea()
        .task { await arrive() }
        .task { sky = await SkyReader.shared.kind() }
        .animation(reduceMotion ? nil : Motion.pop, value: sleeping)
        .onChange(of: fed) { _, f in
            guard let f else { return }
            wake()
            let at = Date()
            biteItem = f.item
            biteAt = at
            Task {
                try? await Task.sleep(for: .seconds(0.35))
                if biteAt == at { sound.play("eat", volume: 0.45) }
                try? await Task.sleep(for: .seconds(1.8))
                if biteAt == at { biteItem = nil }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { onLeave() }
    }

    // MARK: the picture

    private func scene(_ s: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let back = RoomArt.backdrop() {
                Image(decorative: back, scale: 1).interpolation(.none).resizable()
            }
            TimelineView(.animation) { tl in
                let here = walk.at(tl.date)
                furniture(s, pet: here.point, moving: here.moving, now: tl.date)
            }
            if editing {
                editLayer(s)
            } else {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(count: 1, coordinateSpace: .local) { floorTap($0, s) }
                ForEach(RoomPlan.Piece.allCases.filter(\.tappable), id: \.self) { p in
                    hotspot(p, s)
                }
            }
            if sleeping, let slept {
                let f = RoomPlan.frame(.bed)
                Label(slept, systemImage: "moon.zzz.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Paper.ink)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Paper.card, in: .capsule)
                    .overlay { Capsule().strokeBorder(ChipPaper.rim, lineWidth: 1.5) }
                    .fixedSize()
                    .position(x: max(70, f.midX * s), y: (f.minY - 12) * s)
                    .transition(.scale(scale: 0.8, anchor: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: "room")
    }

    private func furniture(_ s: CGFloat, pet: CGPoint, moving: Bool, now: Date) -> some View {
        let age = now.timeIntervalSince(biteAt)
        let eating = biteItem != nil && age < 1.6
        // it hops once when the food lands
        let hop = eating && !reduceMotion && age > 0.35 && age < 0.75 ? sin((age - 0.35) / 0.4 * .pi) * 5 : 0
        return ZStack(alignment: .topLeading) {
            ForEach(RoomPlan.Piece.allCases, id: \.self) { p in piece(p, s) }
            ForEach(pieces) { p in placed(p, s, now) }
            if !away {
                let z = RoomPlan.bedZone.contains(pet) ? 131 : Double(pet.y)
                Ellipse().fill(Color.black.opacity(0.16))
                    .frame(width: 22 * s, height: 6 * s)
                    .position(x: pet.x * s, y: pet.y * s)
                    .zIndex(z - 0.1)
                let cell = RoomArt.cell(look)
                PetFigure(look: look, size: cell * s, action: sleeping ? .sleep : (moving || looking || eating) ? .happy : .idle)
                    .scaleEffect(x: face, y: 1)
                    .position(x: pet.x * s, y: (pet.y - RoomArt.foot(look) + cell / 2 - hop) * s)
                    .zIndex(z)
                if let caring, !moving {
                    CareIcon(kind: caring, size: 7 * s)
                        .padding(1.5 * s)
                        .pixelBox(fill: Paper.card, border: Paper.ink, notch: s)
                        .position(x: pet.x * s, y: (pet.y - 50) * s)
                        .transition(.scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
                        .zIndex(z + 0.2)
                        .accessibilityHidden(true)
                }
                if eating, let item = biteItem, let sheet = WorldArt.sheet("world-i-\(item)") {
                    if age < 0.35 {
                        let q = reduceMotion ? 1 : age / 0.35
                        Image(decorative: sheet, scale: 1).interpolation(.none).resizable()
                            .frame(width: Double(sheet.width) * s, height: Double(sheet.height) * s)
                            .position(x: pet.x * s, y: (pet.y - 52 + 30 * q) * s)
                            .zIndex(z + 0.1)
                    } else {
                        let r = min(1, (age - 0.35) / 1.2)
                        Image(systemName: "heart.fill")
                            .font(.system(size: 5 * s)).foregroundStyle(Color(red: 0.93, green: 0.35, blue: 0.4))
                            .position(x: pet.x * s, y: (pet.y - 44 - 14 * r) * s)
                            .opacity(1 - r)
                            .zIndex(z + 0.1)
                    }
                }
            }
            if mail > 0 {
                let f = RoomPlan.frame(.post)
                Circle().fill(Color(red: 0.86, green: 0.27, blue: 0.25))
                    .frame(width: 3.5 * s, height: 3.5 * s)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1))
                    .position(x: f.maxX * s, y: f.minY * s)
                    .zIndex(960)
                    .transition(.scale.combined(with: .opacity))
            }
            // night: everything but the window sits in the dark
            Color(red: 0.04, green: 0.06, blue: 0.22).opacity(night ? 0.36 : 0)
                .allowsHitTesting(false)
                .zIndex(900)
        }
        .animation(Motion.pop, value: mail)
    }

    @ViewBuilder
    private func piece(_ p: RoomPlan.Piece, _ s: CGFloat) -> some View {
        let f = RoomPlan.frame(p)
        if let img = RoomArt.image(p, night: night, sky: sky, extra: p == .shelf ? keepsakes.prefix(2).joined(separator: ",") : p == .frames ? framed : "") {
            Image(decorative: img, scale: 1).interpolation(.none).resizable()
                .frame(width: f.width * s, height: f.height * s)
                .scaleEffect(bumped == p ? 1.06 : 1, anchor: .bottom)
                .position(x: f.midX * s, y: f.midY * s)
                .zIndex(p == .window ? 950 : RoomPlan.depth(p))
        }
    }

    /// An invisible button over a piece, never smaller than a finger.
    private func hotspot(_ p: RoomPlan.Piece, _ s: CGFloat) -> some View {
        let f = RoomPlan.frame(p)
        return Button { tap(p) } label: {
            Color.clear.frame(width: max(f.width * s, 44), height: max(f.height * s, 44)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(p.label)
        .position(x: f.midX * s, y: f.midY * s)
    }

    /// The earned firsts, in the order they are on the stamp shelf.
    private var framed: String {
        let have = Firsts.earned(firsts)
        return Firsts.Kind.allCases.filter(have.contains).map(\.rawValue).joined(separator: ",")
    }

    // MARK: what it does

    private func arrive() async {
        guard !away else { return }
        if night { toBed() } else if !useCare() { goTo(RoomPlan.start) }
    }

    /// Low on something a piece in the room looks after (docs/design/28, board ㉔): it goes to that piece on its own
    /// and stays by it a moment with the need's icon over its head. The lowest need first; false if nothing to do.
    private func useCare() -> Bool {
        guard let w = world else { return false }
        let n = Needs(w)
        let low = [("mood", n.mood), ("clean", n.clean), ("full", n.full)].filter { $0.1 < 50 }.sorted { $0.1 < $1.1 }
        for (kind, _) in low {
            guard let item = careHelper(w, kind), let p = pieces.first(where: { $0.item == item }) else { continue }
            let f = RoomPlan.floor
            let spot = CGPoint(x: min(max(p.x + 12, f.minX), f.maxX), y: min(max(p.y + 3, f.minY), f.maxY))
            goTo(spot) {
                withAnimation(reduceMotion ? Motion.fast : Motion.pop) { caring = kind }
                Task {
                    try? await Task.sleep(for: .seconds(2.6))
                    withAnimation(Motion.exit) { if caring == kind { caring = nil } }
                }
            }
            return true
        }
        return false
    }

    private func floorTap(_ at: CGPoint, _ s: CGFloat) {
        wake()
        // a tap on a piece of furniture gives it a little bump
        let spot = CGPoint(x: at.x / s, y: at.y / s)
        if let hit = pieces.filter({ p in
            guard let f = RoomFurniture.of(p.item), !f.flat else { return false }
            return RoomPlan.footprint(f, p.point).contains(spot)
        }).max(by: { $0.y < $1.y }) {
            sound.play("boop", volume: 0.3)
            withAnimation(Motion.pop) { bumpedPiece = hit.id }
            Task {
                try? await Task.sleep(for: .milliseconds(180))
                withAnimation(Motion.pop) { if bumpedPiece == hit.id { bumpedPiece = nil } }
            }
        }
        let f = RoomPlan.floor
        goTo(CGPoint(x: min(max(at.x / s, f.minX), f.maxX), y: min(max(at.y / s, f.minY), f.maxY)))
    }

    private func tap(_ p: RoomPlan.Piece) {
        sound.play(p == .door ? "swoosh" : "pop", volume: 0.3)
        withAnimation(Motion.pop) { bumped = p }
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(Motion.pop) { if bumped == p { bumped = nil } }
        }
        if p == .bed && sleeping { wake(); return }
        wake()
        let stand = RoomPlan.stand(p)
        switch p {
        case .bed: toBed()
        case .desk: goTo(stand) { onBoard() }
        case .shelf: goTo(stand) { onShelf() }
        case .kitchen: goTo(stand) { onKitchen() }
        case .post: goTo(stand) { if mail > 0 { onPost() } }
        case .door: goTo(stand) { onLeave() }
        case .window:
            goTo(stand) {
                looking = true
                Task {
                    try? await Task.sleep(for: .seconds(1.4))
                    looking = false
                }
            }
        case .frames: break
        }
    }

    /// Walks to `point` (at once, with reduce motion) and then does `then`, unless something newer was asked first.
    private func goTo(_ point: CGPoint, then: @escaping () -> Void = {}) {
        errand += 1
        if caring != nil { withAnimation(Motion.exit) { caring = nil } }
        let mine = errand
        guard !away else { then(); return }
        let now = Date()
        let here = walk.at(now).point
        if abs(point.x - here.x) > 1 { face = point.x < here.x ? -1 : 1 }
        let d = walk.go(to: point, now: now, speed: reduceMotion ? 0 : 46)
        // footsteps on the boards, every few strides
        Task {
            var t = 0.1, n = 0
            while t < d - 0.1, mine == errand {
                sound.play("step-dirt-\(n % 5)", volume: 0.2, rate: 1.25)
                n += 1
                t += 0.28
                try? await Task.sleep(for: .seconds(0.28))
            }
        }
        Task {
            if d > 0 { try? await Task.sleep(for: .seconds(d)) }
            guard mine == errand else { return }
            then()
        }
    }

    /// Climbs onto the bed and goes to sleep.
    private func toBed() {
        goTo(RoomPlan.stand(.bed)) {
            _ = walk.go(to: RoomPlan.bedTop, now: Date(), speed: reduceMotion ? 0 : 30)
            sleeping = true
        }
    }

    private func wake() {
        guard sleeping else { return }
        sleeping = false
        _ = walk.go(to: RoomPlan.stand(.bed), now: Date(), speed: 0)
    }

    // MARK: the furniture (docs/design/28)

    /// What stands in the room: the server's list, or the starter room before it has sent one.
    private var pieces: [RoomPlan.Placed] {
        guard let list = world?.room?.pieces else { return RoomPlan.starter }
        return list.map { RoomPlan.Placed(id: $0.id, item: $0.item, x: $0.x, y: $0.y) }
    }

    private var pieceIDs: [Int] { pieces.map(\.id) }
    private var slots: Int { world?.room?.slots ?? 5 }

    /// Bought but not standing: what the tray holds.
    private var spare: [(item: String, left: Int)] {
        let standing = Dictionary(grouping: pieces, by: \.item).mapValues(\.count)
        return (world?.room?.owned ?? []).compactMap { o in
            let left = o.count - (standing[o.item] ?? 0)
            return left > 0 ? (item: o.item, left: left) : nil
        }
    }

    /// Where a piece is drawn right now: in the hand, settling to where it was let go, or where it stands.
    private func position(_ p: RoomPlan.Placed, _ now: Date) -> CGPoint {
        if let d = drag, d.id == p.id { return d.at }
        if let st = settle[p.id] { return st.at(now) }
        return p.point
    }

    @ViewBuilder
    private func placed(_ p: RoomPlan.Placed, _ s: CGFloat, _ now: Date) -> some View {
        if let f = RoomFurniture.of(p.item), let img = RoomArt.furniture(p.item) {
            let at = position(p, now)
            let lifted = drag?.id == p.id
            let bad = lifted && drag?.ok == false
            let age = now.timeIntervalSince(born[p.id] ?? .distantPast)
            let q = min(1, age / 0.3)
            let pop: Double = reduceMotion || age > 0.3 ? 1 : 0.75 + 0.25 * q + 0.14 * sin(q * .pi)
            let scale: Double = lifted || bumpedPiece == p.id ? 1.06 : pop
            let z: Double = f.flat ? 1 : f.wall ? 2 : lifted ? 500 : Double(at.y)
            Image(decorative: img, scale: 1).interpolation(.none).resizable()
                .frame(width: f.size.width * s, height: f.size.height * s)
                .colorMultiply(bad ? Color(red: 1, green: 0.55, blue: 0.5) : .white)
                .shadow(color: .black.opacity(lifted ? 0.3 : 0), radius: 0, x: 0, y: lifted ? 3 * s : 0)
                .scaleEffect(scale, anchor: .bottom)
                .position(x: at.x * s, y: (f.wall ? at.y : at.y - f.size.height / 2) * s)
                .zIndex(z)
        }
    }

    /// While moving things about: the room dims a little, what can't be built over is marked, and every piece can be dragged.
    private func editLayer(_ s: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.16)
                .contentShape(Rectangle())
                .onTapGesture { selected = nil }
            ForEach(RoomPlan.blocks.indices, id: \.self) { i in
                let r = RoomPlan.blocks[i]
                Rectangle().fill(Color.red.opacity(0.16))
                    .overlay { Rectangle().strokeBorder(Color.red.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
                    .frame(width: r.width * s, height: r.height * s)
                    .position(x: r.midX * s, y: r.midY * s)
                    .allowsHitTesting(false)
            }
            TimelineView(.animation) { tl in
                ZStack(alignment: .topLeading) {
                    // the ones in front last, so they are the ones a finger finds
                    ForEach(byDepth) { p in handle(p, s, tl.date) }
                    if let sel = pieces.first(where: { $0.id == selected }) { selection(sel, s, tl.date) }
                }
            }
        }
    }

    private var byDepth: [RoomPlan.Placed] { pieces.sorted { depth($0) < depth($1) } }

    private func depth(_ p: RoomPlan.Placed) -> Double {
        guard let f = RoomFurniture.of(p.item) else { return 0 }
        return f.flat ? 1 : f.wall ? 2 : p.y
    }

    @ViewBuilder
    private func handle(_ p: RoomPlan.Placed, _ s: CGFloat, _ now: Date) -> some View {
        if let f = RoomFurniture.of(p.item) {
            let box = RoomPlan.footprint(f, position(p, now))
            Color.clear
                .frame(width: max(box.width * s, 44), height: max(box.height * s, 44))
                .contentShape(Rectangle())
                .gesture(dragGesture(p, f, s))
                .position(x: box.midX * s, y: box.midY * s)
                .accessibilityLabel(Text("家具"))
        }
    }

    @ViewBuilder
    private func selection(_ p: RoomPlan.Placed, _ s: CGFloat, _ now: Date) -> some View {
        if let f = RoomFurniture.of(p.item) {
            let box = RoomPlan.footprint(f, position(p, now))
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(Color(red: 0.88, green: 0.48, blue: 0.17), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                .frame(width: box.width * s + 8, height: box.height * s + 8)
                .position(x: box.midX * s, y: box.midY * s)
                .allowsHitTesting(false)
            if drag == nil {
                Button { stow(p) } label: {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Paper.ink))
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(Text("收起"))
                .position(x: min(max(box.midX * s, 22), RoomPlan.width * s - 22), y: max(box.minY * s - 22, 22))
                .transition(.scale.combined(with: .opacity))
            }
        }
    }

    private func dragGesture(_ p: RoomPlan.Placed, _ f: RoomFurniture, _ s: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("room"))
            .onChanged { v in
                if drag?.id != p.id {
                    let from = settle[p.id]?.to ?? p.point
                    settle[p.id] = nil
                    drag = RoomDrag(id: p.id, from: from, at: from, ok: true)
                    selected = p.id
                    sound.play("pop", volume: 0.3)
                }
                guard let d = drag else { return }
                let raw = CGPoint(x: d.from.x + v.translation.width / s, y: d.from.y + v.translation.height / s)
                let at = RoomPlan.clamp(f, raw)
                let ok = RoomPlan.fits(f, at)
                if at != d.at || ok != d.ok {
                    drag?.at = at
                    drag?.ok = ok
                }
            }
            .onEnded { _ in drop(p) }
    }

    /// Let go: where it is allowed it stays (and the server is told), where it is not it slides back.
    private func drop(_ p: RoomPlan.Placed) {
        guard let d = drag, d.id == p.id else { return }
        drag = nil
        guard hypot(d.at.x - d.from.x, d.at.y - d.from.y) > 1 else { return }
        let now = Date()
        if d.ok {
            settle[p.id] = RoomSettle(from: d.at, to: d.at, start: now)
            dropTick += 1
            sound.play("boop", volume: 0.3)
            Task {
                _ = await act(.move(id: p.id, x: d.at.x, y: d.at.y))
                settle[p.id] = nil
            }
        } else {
            settle[p.id] = RoomSettle(from: d.at, to: d.from, start: now)
            fullTick += 1
            Task {
                try? await Task.sleep(for: .milliseconds(220))
                settle[p.id] = nil
            }
        }
    }

    private func stow(_ p: RoomPlan.Placed) {
        selected = nil
        sound.play("pop", volume: 0.3)
        Task { _ = await act(.stow(id: p.id)) }
    }

    /// A bought piece from the tray goes down at the free spot nearest the middle, and is the one in hand.
    private func put(_ item: String) {
        guard let f = RoomFurniture.of(item), pieces.count < slots, let at = RoomPlan.spot(for: f, among: pieces) else {
            fullTick += 1
            return
        }
        selectAfterPut = true
        sound.play("pop", volume: 0.3)
        Task {
            let done = await act(.furnish(item: item, x: at.x, y: at.y))
            if !done { selectAfterPut = false }
        }
    }

    // MARK: the controls

    private var editButton: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    editing.toggle()
                    selected = nil
                    drag = nil
                    sound.play("pop", volume: 0.3)
                } label: {
                    Image(systemName: editing ? "checkmark" : "sofa")
                        .font(.system(size: 17, weight: .bold)).foregroundStyle(Paper.ink)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .background(Paper.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 2) }
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(editing ? Text("完成") : Text("摆放"))
                .chrome("room.edit", shown: !away)
            }
            Spacer()
        }
        .padding(12)
        .padding(.top, chrome.top)
        .opacity(away ? 0 : 1)
        .allowsHitTesting(!away)
    }

    /// What was bought and is not standing, the shop, and how many pieces the room holds (the dots).
    private var tray: some View {
        VStack {
            Spacer()
            HStack(spacing: 10) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(spare, id: \.item) { t in
                            Button { put(t.item) } label: { trayTile(t.item, t.left) }
                                .buttonStyle(PressScale())
                                .accessibilityLabel(Text("家具"))
                                .accessibilityHint(Text("摆进屋里"))
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.hidden)
                Button { shopShown = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .heavy)).foregroundStyle(Paper.ink)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Paper.well.opacity(0.45)))
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(Text("小店"))
                HStack(spacing: 3) {
                    ForEach(0..<slots, id: \.self) { i in
                        Circle().fill(i < pieces.count ? Paper.ink : Color.clear)
                            .overlay { Circle().strokeBorder(Paper.ink, lineWidth: 1.5) }
                            .frame(width: 7, height: 7)
                    }
                }
                .fixedSize()
                .accessibilityElement()
                .accessibilityLabel(Text("\(pieces.count)/\(slots)"))
            }
            .padding(10)
            .background(Paper.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 2) }
            .chrome("room.tray")
            .padding(.horizontal, 12)
            .padding(.bottom, 4 + chrome.bottom)
        }
    }

    private func trayTile(_ item: String, _ left: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            FurnitureTile(item: item, size: 44)
                .overlay(alignment: .topLeading) {
                    if let care = world?.room?.catalog.first(where: { $0.item == item })?.care?.rawValue {
                        CareBadge(kind: care).scaleEffect(0.85).offset(x: -6, y: -6)
                    }
                }
            if left > 1 {
                Text(verbatim: "\(left)").font(.caption2.weight(.heavy).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(Paper.fire))
                    .offset(x: 4, y: -4)
            }
        }
    }
}

// MARK: the plan

/// Where everything stands, in room pixels (the room is 128 × 176; the wall is the top 80).
enum RoomPlan {
    static let width: CGFloat = 128, height: CGFloat = 176

    enum Piece: CaseIterable, Hashable {
        case frames, shelf, window, post, door, bed, desk, kitchen

        var tappable: Bool { self != .frames }

        var label: LocalizedStringKey {
            switch self {
            case .frames: ""
            case .shelf: "架子"
            case .window: "窗"
            case .post: "信箱"
            case .door: "门"
            case .bed: "床"
            case .desk: "书桌"
            case .kitchen: "灶台"
            }
        }
    }

    static func frame(_ p: Piece) -> CGRect {
        switch p {
        case .frames: CGRect(x: 4, y: 4, width: 120, height: 16)
        case .shelf: CGRect(x: 6, y: 36, width: 32, height: 44)
        case .window: CGRect(x: 58, y: 20, width: 24, height: 28)
        case .post: CGRect(x: 86, y: 66, width: 10, height: 15)
        case .door: CGRect(x: 100, y: 42, width: 20, height: 38)
        case .bed: CGRect(x: 4, y: 110, width: 48, height: 22)
        case .desk: CGRect(x: 90, y: 98, width: 32, height: 40)
        case .kitchen: CGRect(x: 4, y: 140, width: 32, height: 23)
        }
    }

    /// The row a piece's base is on: what is lower on the screen is drawn in front.
    static func depth(_ p: Piece) -> Double {
        switch p {
        case .shelf, .door: 80
        case .window, .frames: 0
        case .post: 81
        case .bed: 130
        case .desk: 138
        case .kitchen: 163
        }
    }

    /// Where the pet's feet go to use a piece.
    static func stand(_ p: Piece) -> CGPoint {
        switch p {
        case .frames: CGPoint(x: 64, y: 94)
        case .shelf: CGPoint(x: 22, y: 96)
        case .window: CGPoint(x: 70, y: 94)
        case .post: CGPoint(x: 92, y: 94)
        case .door: CGPoint(x: 110, y: 92)
        case .bed: CGPoint(x: 28, y: 133)
        case .desk: CGPoint(x: 84, y: 144)
        case .kitchen: CGPoint(x: 22, y: 171)
        }
    }

    /// Lying on the bed, and the strip of floor it takes up (in front of the bed's own row while the pet is on it).
    static let bedTop = CGPoint(x: 28, y: 127)
    static let bedZone = CGRect(x: 4, y: 116, width: 48, height: 18)
    static let start = CGPoint(x: 66, y: 150)
    static let floor = CGRect(x: 10, y: 92, width: 108, height: 80)
}

/// A piece in the hand while the furniture is being moved: where it came from, where it is, and whether it may go there.
struct RoomDrag {
    let id: Int
    let from: CGPoint
    var at: CGPoint
    var ok: Bool
}

/// A piece easing from one spot to another after it was let go.
struct RoomSettle {
    let from: CGPoint
    let to: CGPoint
    let start: Date

    func at(_ now: Date) -> CGPoint {
        let q = min(1, max(0, now.timeIntervalSince(start) / 0.18))
        let e = 1 - pow(1 - q, 3)
        return CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e)
    }
}

/// Moves a point in a straight line at a steady pace; read at any time, so the picture follows the display.
final class RoomWalk {
    private var from: CGPoint, to: CGPoint
    private var start = Date.distantPast
    private var duration = 0.0

    init(at p: CGPoint) {
        from = p
        to = p
    }

    func at(_ date: Date) -> (point: CGPoint, moving: Bool) {
        guard duration > 0 else { return (to, false) }
        let q = date.timeIntervalSince(start) / duration
        if q >= 1 { return (to, false) }
        let k = CGFloat(max(0, q))
        return (CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k), true)
    }

    /// Sets off for `p` from wherever it is; with a `speed` of 0 it is there at once. Returns how long it takes (seconds).
    func go(to p: CGPoint, now: Date, speed: Double) -> Double {
        let here = at(now).point
        from = here
        to = p
        start = now
        duration = speed > 0 ? Double(hypot(p.x - here.x, p.y - here.y)) / speed : 0
        return duration
    }
}

// MARK: the art

/// The room's pictures, drawn once with the world's PixelCanvas from the same tiles as the world (Ninja Adventure,
/// CC0) and a few rectangles of its own.
@MainActor
enum RoomArt {
    private struct Key: Hashable { let piece: RoomPlan.Piece; let night: Bool; let weather: String; let extra: String }
    private static var made: [Key: CGImage] = [:]
    private static var back: CGImage?

    /// The row of a pet sheet's feet (so the sprite stands with its feet at a point).
    static func foot(_ look: PetFigure.Look) -> Double {
        Double(WorldArt.footY(WorldEngine.sheetBase(look) + "-idle"))
    }

    /// How many room pixels its frame takes: 48, or 64 for an adult form (drawn as in the world).
    static func cell(_ look: PetFigure.Look) -> Double {
        let name = WorldEngine.sheetBase(look) + "-idle"
        return Double(WorldArt.cell(name)) * WorldArt.scale(name)
    }

    static func image(_ p: RoomPlan.Piece, night: Bool, sky: String?, extra: String = "") -> CGImage? {
        let window = p == .window
        let key = Key(piece: p, night: window && night, weather: window ? (sky ?? "") : "", extra: extra)
        if let img = made[key] { return img }
        let f = RoomPlan.frame(p)
        guard let c = PixelCanvas(width: Int(f.width), height: Int(f.height)) else { return nil }
        let ink = CGColor.hex("#2a2418")
        func el(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> CGImage? {
            WorldArt.cut("world-element", CGRect(x: x, y: y, width: w, height: h))
        }
        switch p {
        case .frames:
            let ink2 = CGColor.hex("#4a2f1d")
            let art = [Firsts.Kind.work.rawValue: "letter", Firsts.Kind.find.rawValue: "shell", Firsts.Kind.boss.rawValue: "star",
                       Firsts.Kind.grow.rawValue: "seed", Firsts.Kind.friend.rawValue: "clover", Firsts.Kind.trip.rawValue: "scroll"]
            for (i, kind) in extra.split(separator: ",").enumerated() {
                let x = Double(i * 17)
                c.rect(x, 0, 16, 16, ink2)
                c.rect(x + 1, 1, 14, 14, .hex("#fdf3dc"))
                if let name = art[String(kind)], let sheet = WorldArt.sheet("world-i-\(name)") {
                    c.draw(WorldArt.cut("world-i-\(name)", CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height)), x + 2, 2, width: 12, height: 12)
                } else {
                    // the A of a first grade, in pixels
                    let red = CGColor.hex("#d9534f")
                    for (r, row) in ["010", "101", "111", "101", "101"].enumerated() {
                        for (q, ch) in row.enumerated() where ch == "1" { c.rect(x + 5 + Double(q) * 2, 3 + Double(r) * 2, 2, 2, red) }
                    }
                }
            }
        case .shelf:
            c.draw(el(128, 112, 32, 32), 0, 12)
            // what it has brought back, standing on top
            for (i, name) in extra.split(separator: ",").enumerated() {
                guard let sheet = WorldArt.sheet("world-i-\(name)") else { continue }
                let w = sheet.width, h = sheet.height
                c.draw(WorldArt.cut("world-i-\(name)", CGRect(x: 0, y: 0, width: w, height: h)), Double(3 + i * 15), Double(12 - h))
            }
        case .post:
            c.draw(el(212, 1, 10, 15), 0, 0)
        case .kitchen:
            c.draw(el(112, 27, 16, 21), 0, 2)
            c.draw(el(112, 27, 16, 21), 16, 2, flip: true)
        case .desk:
            c.draw(el(112, 146, 16, 11), 8, 0)                                  // the notice banner on the wall
            c.draw(el(96, 121, 32, 25), 0, 15)
            c.rect(4, 13, 9, 3, ink); c.rect(5, 12, 7, 3, .hex("#fdf3dc"))      // papers on it
            c.draw(WorldArt.cut("world-i-cup", CGRect(x: 0, y: 0, width: 9, height: 11)), 21, 5)
        case .bed:
            c.draw(el(32, 162, 48, 13), 0, 9)                                    // a bench, made up as a bed
            c.rect(3, 4, 14, 9, ink); c.rect(4, 5, 12, 7, .hex("#fdf3dc")); c.rect(4, 5, 12, 1, .hex("#ffffff"))
            c.rect(15, 6, 32, 8, ink); c.rect(16, 7, 30, 6, .hex("#d9534f")); c.rect(16, 9, 30, 1, .hex("#e8776f"))
            c.rect(16, 12, 30, 1, .hex("#a63a37"))
        case .door:
            c.rect(0, 0, 20, 38, .hex("#4a2f1d"))
            c.rect(2, 2, 16, 36, .hex("#b57a43"))
            c.rect(2, 2, 16, 1, .hex("#cf9559"))
            for (x, y, h) in [(4, 5, 12), (11, 5, 12), (4, 20, 14), (11, 20, 14)] { c.rect(Double(x), Double(y), 5, Double(h), .hex("#9a6633")) }
            c.rect(14, 22, 2, 2, .hex("#f2c94c"))
        case .window:
            drawWindow(c, night: night, sky: sky)
        }
        let img = c.image()
        made[key] = img
        return img
    }

    private static func drawWindow(_ c: PixelCanvas, night: Bool, sky: String?) {
        let wood = CGColor.hex("#5b3a24")
        let rainy = sky == "rain" || sky == "storm", snowy = sky == "snow", dull = sky != nil && sky != "clear"
        c.rect(0, 0, 24, 26, wood)
        c.rect(2, 2, 20, 22, .hex(night ? "#1d2750" : dull ? "#a9b8c4" : "#9fd6f2"))
        if night {
            for (x, y) in [(5, 5), (15, 4), (9, 12), (18, 14), (6, 19), (13, 20)] { c.rect(Double(x), Double(y), 1, 1, .hex("#fdf6d8")) }
            c.rect(15, 6, 4, 4, .hex("#fdf6d8"))
            c.rect(17, 6, 2, 3, .hex("#1d2750"))
        } else if !dull {
            c.rect(15, 5, 4, 4, .hex("#ffe27a"))
        }
        if dull {
            c.rect(4, 5, 9, 3, .hex("#e8eef2")); c.rect(6, 4, 5, 1, .hex("#e8eef2"))
            c.rect(12, 8, 8, 3, .hex("#dfe7ec"))
        }
        if rainy {
            for (x, y) in [(5, 11), (9, 14), (13, 11), (17, 15), (7, 18), (15, 19)] { c.rect(Double(x), Double(y), 1, 3, .hex("#5f98c8")) }
        }
        if snowy {
            for (x, y) in [(5, 11), (9, 15), (13, 12), (17, 17), (7, 20), (15, 21)] { c.rect(Double(x), Double(y), 1, 1, .hex("#ffffff")) }
        }
        c.rect(11, 2, 2, 22, wood)
        c.rect(2, 12, 20, 2, wood)
        c.rect(0, 26, 24, 2, .hex("#c9a36a"))
    }

    /// The wall, the floor with its boards, the straw rug, and the room's edge (the tent is cut open at the front).
    static func backdrop() -> CGImage? {
        if let b = back { return b }
        guard let c = PixelCanvas(width: Int(RoomPlan.width), height: Int(RoomPlan.height)) else { return nil }
        let w = Double(RoomPlan.width), h = Double(RoomPlan.height)
        c.rect(0, 0, w, 80, .hex("#f2e2bf"))
        for x in stride(from: 8.0, to: w, by: 16) { c.rect(x, 0, 2, 80, .hex("#ead4a8")) }
        c.rect(0, 80, w, 4, .hex("#8a5a33"))
        c.rect(0, 84, w, h - 84, .hex("#dba868"))
        c.rect(0, 84, w, 2, .hex("#b98a52"))
        var row = 0
        for y in stride(from: 96.0, to: h, by: 12) {
            c.rect(0, y, w, 1, .hex("#c58f52"))
            let off = Double(row % 2) * 20
            for x in stride(from: off + 14, to: w, by: 40) { c.rect(x, y - 11, 1, 11, .hex("#c58f52")) }
            row += 1
        }
        let edge = CGColor.hex("#4a2f1d")
        c.rect(0, 0, w, 4, edge)
        c.rect(0, 0, 3, h, edge)
        c.rect(w - 3, 0, 3, h, edge)
        c.rect(0, h - 3, w, 3, edge)
        back = c.image()
        return back
    }
}

/// Something fed to the pet from the room's stove; a new one each time.
struct RoomFeed: Equatable {
    let id = UUID()
    let item: String
}

/// Opens the room over the home screen: the tent's door was tapped.
struct RoomOverlay: ViewModifier {
    @Binding var shown: Bool
    let look: PetFigure.Look
    let away: Bool
    let mail: Int
    var slept: String?
    var keepsakes: [String] = []
    var fed: RoomFeed?
    var world: WorldState?
    var act: (WorldAction) async -> Bool = { _ in false }
    let board: () -> Void
    let shelf: () -> Void
    let kitchen: () -> Void
    let post: () -> Void
    var chrome = EdgeInsets()

    func body(content: Content) -> some View {
        content
            .overlay {
                if shown {
                    Room(look: look, away: away, mail: mail, slept: slept, keepsakes: keepsakes, fed: fed, world: world, act: act,
                         onBoard: board, onShelf: shelf, onKitchen: kitchen, onPost: post,
                         onLeave: { shown = false }, chrome: chrome)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .animation(Motion.base, value: shown)
    }
}
