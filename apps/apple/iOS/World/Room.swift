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
    var onBoard: () -> Void
    var onShelf: () -> Void
    var onKitchen: () -> Void
    var onPost: () -> Void
    var onLeave: () -> Void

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

    var body: some View {
        GeometryReader { g in
            let s = max(2, min(g.size.width / RoomPlan.width, g.size.height / RoomPlan.height).rounded(.down))
            ZStack {
                Color(red: 0.13, green: 0.09, blue: 0.07)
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
            Color.clear.contentShape(Rectangle())
                .onTapGesture(count: 1, coordinateSpace: .local) { floorTap($0, s) }
            ForEach(RoomPlan.Piece.allCases.filter(\.tappable), id: \.self) { p in
                hotspot(p, s)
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
    }

    private func furniture(_ s: CGFloat, pet: CGPoint, moving: Bool, now: Date) -> some View {
        let age = now.timeIntervalSince(biteAt)
        let eating = biteItem != nil && age < 1.6
        // it hops once when the food lands
        let hop = eating && !reduceMotion && age > 0.35 && age < 0.75 ? sin((age - 0.35) / 0.4 * .pi) * 5 : 0
        return ZStack(alignment: .topLeading) {
            ForEach(RoomPlan.Piece.allCases, id: \.self) { p in piece(p, s) }
            if !away {
                let z = RoomPlan.bedZone.contains(pet) ? 131 : Double(pet.y)
                Ellipse().fill(Color.black.opacity(0.16))
                    .frame(width: 22 * s, height: 6 * s)
                    .position(x: pet.x * s, y: pet.y * s)
                    .zIndex(z - 0.1)
                PetFigure(look: look, size: 48 * s, action: sleeping ? .sleep : (moving || looking || eating) ? .happy : .idle)
                    .scaleEffect(x: face, y: 1)
                    .position(x: pet.x * s, y: (pet.y - RoomArt.foot(look) + 24 - hop) * s)
                    .zIndex(z)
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
        if night { toBed() } else { goTo(RoomPlan.start) }
    }

    private func floorTap(_ at: CGPoint, _ s: CGFloat) {
        wake()
        let f = RoomPlan.floor
        goTo(CGPoint(x: min(max(at.x / s, f.minX), f.maxX), y: min(max(at.y / s, f.minY), f.maxY)))
    }

    private func tap(_ p: RoomPlan.Piece) {
        sound.play(p == .door ? "swoosh" : p == .plant || p == .stool ? "boop" : "pop", volume: 0.3)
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
        case .plant, .stool, .frames: break
        }
    }

    /// Walks to `point` (at once, with reduce motion) and then does `then`, unless something newer was asked first.
    private func goTo(_ point: CGPoint, then: @escaping () -> Void = {}) {
        errand += 1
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
}

// MARK: the plan

/// Where everything stands, in room pixels (the room is 128 × 176; the wall is the top 80).
enum RoomPlan {
    static let width: CGFloat = 128, height: CGFloat = 176

    enum Piece: CaseIterable, Hashable {
        case frames, shelf, plant, window, post, door, bed, stool, desk, kitchen

        var tappable: Bool { self != .plant && self != .stool && self != .frames }

        var label: LocalizedStringKey {
            switch self {
            case .frames: ""
            case .shelf: "架子"
            case .plant: "盆栽"
            case .window: "窗"
            case .post: "信箱"
            case .door: "门"
            case .bed: "床"
            case .stool: "凳子"
            case .desk: "书桌"
            case .kitchen: "灶台"
            }
        }
    }

    static func frame(_ p: Piece) -> CGRect {
        switch p {
        case .frames: CGRect(x: 4, y: 4, width: 120, height: 16)
        case .shelf: CGRect(x: 6, y: 36, width: 32, height: 44)
        case .plant: CGRect(x: 40, y: 48, width: 16, height: 32)
        case .window: CGRect(x: 58, y: 20, width: 24, height: 28)
        case .post: CGRect(x: 86, y: 66, width: 10, height: 15)
        case .door: CGRect(x: 100, y: 42, width: 20, height: 38)
        case .bed: CGRect(x: 4, y: 110, width: 48, height: 22)
        case .stool: CGRect(x: 68, y: 126, width: 16, height: 12)
        case .desk: CGRect(x: 90, y: 98, width: 32, height: 40)
        case .kitchen: CGRect(x: 4, y: 140, width: 32, height: 23)
        }
    }

    /// The row a piece's base is on: what is lower on the screen is drawn in front.
    static func depth(_ p: Piece) -> Double {
        switch p {
        case .shelf, .plant, .door: 80
        case .window, .frames: 0
        case .post: 81
        case .bed: 130
        case .stool: 138
        case .desk: 138
        case .kitchen: 163
        }
    }

    /// Where the pet's feet go to use a piece.
    static func stand(_ p: Piece) -> CGPoint {
        switch p {
        case .frames: CGPoint(x: 64, y: 94)
        case .shelf: CGPoint(x: 22, y: 96)
        case .plant: CGPoint(x: 48, y: 96)
        case .window: CGPoint(x: 70, y: 94)
        case .post: CGPoint(x: 92, y: 94)
        case .door: CGPoint(x: 110, y: 92)
        case .bed: CGPoint(x: 28, y: 133)
        case .stool: CGPoint(x: 76, y: 146)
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
        case .plant:
            c.draw(el(0, 112, 16, 32), 0, 0)
        case .stool:
            c.draw(el(80, 119, 16, 12), 0, 0)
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
        c.draw(WorldArt.cut("world-element", CGRect(x: 208, y: 64, width: 47, height: 48)), 44, 120)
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
    let board: () -> Void
    let shelf: () -> Void
    let kitchen: () -> Void
    let post: () -> Void

    func body(content: Content) -> some View {
        content
            .overlay {
                if shown {
                    Room(look: look, away: away, mail: mail, slept: slept, keepsakes: keepsakes, fed: fed,
                         onBoard: board, onShelf: shelf, onKitchen: kitchen, onPost: post,
                         onLeave: { shown = false })
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .animation(Motion.base, value: shown)
    }
}
