import SwiftUI
import ImageIO

// The moves' effects (docs/design/50): pixel strips (Shared/Sprites/fx-*.png, CC0, LICENSE-fx.txt) played frame by
// frame, and how each move uses them: a dash that lands, a shot that flies, a rock that drops, or something on itself.

/// One strip of frames: fx-<name>.png, `frames` cells side by side.
struct FxSheet: Equatable {
    let name: String
    let frames: Int
    /// How long one play takes.
    var duration: Double = 0.45
    /// Played over and over while it lives (a shot in flight), else once.
    var loops = false

    static let fire = FxSheet(name: "fire", frames: 6, loops: true)
    static let firebomb = FxSheet(name: "firebomb", frames: 6, loops: true)
    static let blaze = FxSheet(name: "blaze", frames: 9, duration: 0.5)
    static let water = FxSheet(name: "water", frames: 6, loops: true)
    static let waterblast = FxSheet(name: "waterblast", frames: 6, loops: true)
    static let leaf = FxSheet(name: "leaf", frames: 6, loops: true)
    static let wind = FxSheet(name: "wind", frames: 6, loops: true)
    static let dark = FxSheet(name: "dark", frames: 6, loops: true)
    static let darkorb = FxSheet(name: "darkorb", frames: 6, loops: true)
    static let light = FxSheet(name: "light", frames: 6, loops: true)
    static let icespear = FxSheet(name: "icespear", frames: 6, loops: true)
    static let rock = FxSheet(name: "rock", frames: 1, loops: true)
    static let splash = FxSheet(name: "splash", frames: 6, duration: 0.42)
    static let thunder = FxSheet(name: "thunder", frames: 8, duration: 0.5)
    static let slash = FxSheet(name: "slash", frames: 9, duration: 0.36)
    static let shield = FxSheet(name: "shield", frames: 6, duration: 0.6)
    static let sparks = FxSheet(name: "sparks", frames: 6, duration: 0.6)
}

/// How a move is played: its way, what flies (if anything), and what blooms where it lands.
struct MoveFx {
    enum Way { case dash, shoot, drop, onSelf }
    let way: Way
    var shot: FxSheet? = nil
    /// How many shots (a storm sends three).
    var count = 1
    /// What blooms on the target (nil: the plain burst alone).
    var hit: FxSheet? = nil
    /// A bigger bloom (the heavy moves).
    var big = false

    /// What it sounds like as it leaves (a shot), and as it lands.
    var launchSound: Sound? {
        switch shot?.name {
        case "fire", "firebomb", "blaze": .fxFire
        case "leaf", "wind": .fxWind
        case "dark", "darkorb", "light", "icespear": .fxSpell
        default: nil
        }
    }

    var hitSound: Sound? {
        if shot?.name == "rock" { return .fxRock }
        return switch hit?.name {
        case "slash": .fxSlash
        case "thunder": .fxZap
        case "splash": .fxWater
        case "shield", "sparks": .fxSpell
        default: nil
        }
    }

    static func of(_ skill: String) -> MoveFx {
        switch skill {
        case "tackle", "iron-fist", "wyrm-claw": MoveFx(way: .dash, hit: .slash)
        case "titan-blow": MoveFx(way: .dash, hit: .slash, big: true)
        case "thunder-dash": MoveFx(way: .dash, hit: .thunder, big: true)
        case "rock-stomp": MoveFx(way: .drop, shot: .rock)
        case "quake": MoveFx(way: .drop, shot: .rock, count: 3, big: true)
        case "leaf-cut": MoveFx(way: .shoot, shot: .leaf)
        case "bloom-storm": MoveFx(way: .shoot, shot: .leaf, count: 3, big: true)
        case "tide-push": MoveFx(way: .shoot, shot: .water, hit: .splash)
        case "tidal-crash": MoveFx(way: .shoot, shot: .waterblast, hit: .splash, big: true)
        case "ember-bite": MoveFx(way: .shoot, shot: .fire)
        case "blaze-burst": MoveFx(way: .shoot, shot: .firebomb, big: true)
        case "dragon-roar": MoveFx(way: .shoot, shot: .blaze, big: true)
        case "static-jolt": MoveFx(way: .shoot, shot: .light, hit: .thunder)
        case "gust-dive": MoveFx(way: .shoot, shot: .wind, hit: .slash)
        case "sky-strike": MoveFx(way: .shoot, shot: .wind, count: 2, hit: .slash, big: true)
        case "night-fang": MoveFx(way: .shoot, shot: .dark)
        case "eclipse": MoveFx(way: .shoot, shot: .darkorb, big: true)
        case "chill": MoveFx(way: .shoot, shot: .icespear, hit: .sparks)
        case "guard": MoveFx(way: .onSelf, hit: .shield)
        case "rest": MoveFx(way: .onSelf, hit: .sparks)
        default: MoveFx(way: .dash, hit: .slash)
        }
    }
}

/// One effect on the stage: a shot flying from one side to the other, or a bloom over one side.
struct FxItem: Identifiable, Equatable {
    enum Kind: Equatable {
        /// From the pet (else the foe) to the other; `drop`: falls from above onto the target. `lane` spreads a volley.
        case flight(fromPet: Bool, drop: Bool, lane: Int, duration: Double)
        case bloom(onPet: Bool)
    }
    let id: Int
    let kind: Kind
    let sheet: FxSheet
    /// On-screen height of one frame.
    let height: CGFloat
}

/// Where the two fighters stand on the stage (the same spots BattleReplayView puts them).
enum StageSpot {
    static func pet(_ size: CGSize) -> CGPoint { CGPoint(x: size.width * 0.3, y: size.height * 0.66) }
    static func foe(_ size: CGSize) -> CGPoint { CGPoint(x: size.width * 0.68, y: size.height * 0.3) }
}

/// The effects layer: every item in flight or blooming, drawn over the fighters.
struct FxLayer: View {
    let items: [FxItem]
    let size: CGSize

    var body: some View {
        ZStack {
            ForEach(items) { item in
                switch item.kind {
                case let .flight(fromPet, drop, lane, duration):
                    let to = fromPet ? StageSpot.foe(size) : StageSpot.pet(size)
                    let spread = CGFloat(lane) * 34
                    let from = drop
                        ? CGPoint(x: to.x + spread - 40, y: -60)
                        : (fromPet ? StageSpot.pet(size) : StageSpot.foe(size))
                    FxFlight(sheet: item.sheet, height: item.height, from: from,
                             to: CGPoint(x: to.x + (drop ? spread : 0), y: to.y + (drop ? 0 : spread * 0.5)),
                             arc: drop ? 0 : 46 + CGFloat(lane) * 10, duration: duration)
                case let .bloom(onPet):
                    FxStrip(sheet: item.sheet, height: item.height)
                        .position(onPet ? StageSpot.pet(size) : StageSpot.foe(size))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A shot: it travels from `from` to `to` on a shallow arc, turned along its way, quickening as it goes
/// (it leaves the hand, then strikes), and is gone the moment it lands. With Reduce Motion it isn't drawn: the bloom
/// on the target says enough.
private struct FxFlight: View {
    let sheet: FxSheet
    let height: CGFloat
    let from: CGPoint
    let to: CGPoint
    let arc: CGFloat
    let duration: Double
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation) { context in
                let raw = context.date.timeIntervalSince(start) / duration
                if raw < 1 {
                    // ease in: slow off the hand, fast into the target
                    let t = CGFloat(raw * raw)
                    let p = point(t), q = point(min(1, t + 0.02))
                    FxStrip(sheet: sheet, height: height)
                        .rotationEffect(.radians(Double(atan2(q.y - p.y, q.x - p.x))))
                        .position(p)
                }
            }
        }
    }

    private func point(_ s: CGFloat) -> CGPoint {
        CGPoint(x: from.x + (to.x - from.x) * s, y: from.y + (to.y - from.y) * s - arc * 4 * s * (1 - s))
    }
}

/// A strip played from its first frame (once, or over and over), no smoothing. With Reduce Motion: its middle frame,
/// held, then gone.
struct FxStrip: View {
    let sheet: FxSheet
    let height: CGFloat
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let aspect = FxSheets.aspect(sheet)
        TimelineView(.animation(minimumInterval: 1.0 / 24)) { context in
            let t = context.date.timeIntervalSince(start)
            if let n = cellIndex(at: t), let image = FxSheets.cell(sheet, n) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: height * aspect, height: height)
            } else {
                Color.clear.frame(width: height * aspect, height: height)
            }
        }
        .allowsHitTesting(false)
    }

    private func cellIndex(at t: Double) -> Int? {
        if reduceMotion { return t < sheet.duration ? sheet.frames / 2 : nil }
        let n = Int(t / sheet.duration * Double(sheet.frames))
        if sheet.loops { return n % sheet.frames }
        return n < sheet.frames ? n : nil
    }
}

/// Loads each strip once and cuts its frames.
@MainActor
enum FxSheets {
    private static var sheets: [String: CGImage] = [:]
    private static var cells: [String: CGImage] = [:]

    private static func sheet(_ name: String) -> CGImage? {
        if let s = sheets[name] { return s }
        guard let url = Bundle.main.url(forResource: "fx-\(name)", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        sheets[name] = image
        return image
    }

    /// Width over height of one frame.
    static func aspect(_ s: FxSheet) -> CGFloat {
        guard let image = sheet(s.name) else { return 1 }
        return CGFloat(image.width / s.frames) / CGFloat(image.height)
    }

    static func cell(_ s: FxSheet, _ n: Int) -> CGImage? {
        let key = "\(s.name)#\(n)"
        if let c = cells[key] { return c }
        guard let image = sheet(s.name) else { return nil }
        let w = image.width / s.frames
        guard let cut = image.cropping(to: CGRect(x: n * w, y: 0, width: w, height: image.height)) else { return nil }
        cells[key] = cut
        return cut
    }
}

/// The ground a fighter stands on: a stepped pixel oval, darker below and lit along its top rim, in whatever colour the
/// field is (it only darkens and lightens what's under it).
struct PixelPlatform: View {
    let width: CGFloat
    /// One pixel of the oval, in points.
    private let cell: CGFloat = 4

    var body: some View {
        let height = width * 0.24
        Canvas { context, size in
            let cols = Int(size.width / cell), rows = Int(size.height / cell)
            let cx = CGFloat(cols) / 2, cy = CGFloat(rows) / 2
            for r in 0..<rows {
                let dy = (CGFloat(r) + 0.5 - cy) / cy
                let half = cx * (1 - dy * dy).squareRoot()
                let from = Int((cx - half).rounded()), to = Int((cx + half).rounded())
                guard to > from else { continue }
                let rect = CGRect(x: CGFloat(from) * cell, y: CGFloat(r) * cell, width: CGFloat(to - from) * cell, height: cell)
                // the top two rows catch the light; the rest is the shade under the fighter
                let lit = r < 2
                context.fill(Path(rect), with: .color(lit ? .white.opacity(0.32) : .black.opacity(0.16 + 0.1 * Double(r) / Double(rows))))
            }
            // a darker rim along the bottom edge, one pixel thick
            let edge = CGRect(x: cx * cell * 0.4, y: CGFloat(rows - 1) * cell, width: cx * cell * 1.2, height: cell)
            context.fill(Path(edge), with: .color(.black.opacity(0.22)))
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
