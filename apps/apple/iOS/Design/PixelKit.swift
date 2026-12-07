import ImageIO
import SwiftUI
import UIKit

// The journal's own small parts, so its pages stop borrowing the system's look: pixel icons in place of SF Symbols,
// a few glyphs drawn on a grid, a bar made of segments, a box with stepped corners and a heading with a rule.

/// One of the Ninja Adventure icons (CC0, JournalIcons/pi-*), drawn without smoothing.
struct PixelIcon: View {
    let name: String
    var size: CGFloat = 24
    /// What goes before the name in the file's name (the journal's own tab icons pass their full name and "").
    var prefix = "pi-"

    var body: some View {
        Group {
            if let ui = UIImage(named: prefix + name) {
                Image(uiImage: ui).interpolation(.none).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Small shapes drawn on a pixel grid (a star, a heart, a lock...), in one colour.
struct PixelGlyph: View {
    enum Kind {
        case star, heart, lock, check, plus, question, flag, cross, skip, up, down, level, arrow

        fileprivate var rows: [String] {
            switch self {
            case .star: ["...#...", "...#...", "..###..", "#######", ".#####.", "..###..", ".##.##."]
            case .heart: [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."]
            case .lock: ["..###..", ".#...#.", ".#...#.", "#######", "###.###", "###.###", "#######"]
            case .check: ["......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."]
            case .plus: ["..#..", "..#..", "#####", "..#..", "..#.."]
            case .question: [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."]
            case .flag: ["##.....", "####...", "#####..", "####...", "#......", "#......", "#......"]
            case .cross: ["##...##", "###.###", ".#####.", "..###..", ".#####.", "###.###", "##...##"]
            case .up: ["..#..", ".###.", "#####", "..#..", "..#.."]
            case .down: ["..#..", "..#..", "#####", ".###.", "..#.."]
            case .level: ["#####", ".....", "#####"]
            case .arrow: ["...#...", "....#..", "#######", "....#..", "...#..."]
            case .skip: ["#....#", "##...#", "###..#", "####.#", "###..#", "##...#", "#....#"]
            }
        }
    }

    let kind: Kind
    var color: Color = Paper.ink
    /// False draws only the outline (an empty star, say).
    var filled = true
    var size: CGFloat = 14

    var body: some View {
        let rows = kind.rows
        let cols = rows.map(\.count).max() ?? 1
        Canvas { ctx, area in
            let cell = max(1, (min(area.width / CGFloat(cols), area.height / CGFloat(rows.count))).rounded(.down))
            let dx = (area.width - cell * CGFloat(cols)) / 2
            let dy = (area.height - cell * CGFloat(rows.count)) / 2
            let on = rows.map { Array($0).map { $0 == "#" } }
            func lit(_ r: Int, _ c: Int) -> Bool { r >= 0 && r < on.count && c >= 0 && c < on[r].count && on[r][c] }
            for r in 0..<on.count {
                for c in 0..<on[r].count where on[r][c] {
                    let edge = !(lit(r - 1, c) && lit(r + 1, c) && lit(r, c - 1) && lit(r, c + 1))
                    guard filled || edge else { continue }
                    ctx.fill(Path(CGRect(x: dx + CGFloat(c) * cell, y: dy + CGFloat(r) * cell, width: cell, height: cell)), with: .color(color))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A rectangle whose corners are cut in steps instead of rounded.
struct NotchRect: Shape {
    var notch: CGFloat = 4

    func path(in r: CGRect) -> Path {
        let n = min(notch, r.width / 2, r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + n, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.minY + n))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + n))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + n, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + n, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + n))
        p.addLine(to: CGPoint(x: r.minX + n, y: r.minY + n))
        p.closeSubpath()
        return p
    }
}

extension View {
    /// A pixel box: a 2-point border and a fill, the corners stepped.
    func pixelBox(fill: Color, border: Color = Paper.ink, notch: CGFloat = 4) -> some View {
        background {
            ZStack {
                NotchRect(notch: notch).fill(border)
                NotchRect(notch: max(2, notch - 2)).fill(fill).padding(2)
            }
        }
    }
}

/// A bar of little blocks. `value` (0...1) is how many are lit; with `from`, the lit blocks past it are paler (what
/// this week added). Grows as `value` changes.
struct PixelBar: View {
    var value: Double
    var from: Double?
    var color: Color = Paper.good
    var segments = 20
    var height: CGFloat = 12

    var body: some View {
        ZStack {
            Blocks(segments: segments, lit: 1).fill(Paper.well.opacity(0.55))
            Blocks(segments: segments, lit: value).fill(color.opacity(from == nil ? 1 : 0.4))
            if let from { Blocks(segments: segments, lit: min(from, value)).fill(color) }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }

    /// The first `lit` share of the blocks (at least one while anything is lit); the share animates.
    private struct Blocks: Shape {
        let segments: Int
        var lit: Double

        var animatableData: Double {
            get { lit }
            set { lit = newValue }
        }

        func path(in r: CGRect) -> Path {
            var p = Path()
            let gap: CGFloat = 2
            let w = (r.width - gap * CGFloat(segments - 1)) / CGFloat(segments)
            let clamped = min(1, max(0, lit))
            let count = clamped <= 0 ? 0 : max(1, Int((clamped * Double(segments)).rounded(.down)))
            for i in 0..<count {
                p.addRect(CGRect(x: r.minX + CGFloat(i) * (w + gap), y: r.minY, width: w, height: r.height))
            }
            return p
        }
    }
}

/// A heading on a page: a pixel icon, the title in the pixel font, a dotted rule out to the margin, and a figure.
struct PixelHead: View {
    let icon: String
    var title: Text?
    var right: String?

    var body: some View {
        HStack(spacing: 8) {
            PixelIcon(name: icon, size: 24)
            if let title {
                title.font(PixelFont.font(16)).foregroundStyle(Paper.ink).lineLimit(1).accessibilityAddTraits(.isHeader)
            }
            DottedRule()
            if let right {
                Text(verbatim: right).font(PixelFont.font(16)).monospacedDigit().foregroundStyle(Paper.soft)
            }
        }
        .padding(.horizontal, 4)
    }
}

extension TacticLook {
    /// The pixel icon of a tactic (see PixelIcon).
    static func pixel(_ t: String) -> String {
        switch t {
        case "assault": "Fireball"
        case "ambush": "Shuriken"
        default: "Guard"
        }
    }
}

/// A small label in a pixel box (a type, a personality, a day count).
struct PixelPill: View {
    let text: String
    var color: Color = Paper.well

    var body: some View {
        Text(verbatim: text)
            .font(PixelFont.font(12))
            .foregroundStyle(Paper.ink)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .pixelBox(fill: color.opacity(0.28), border: Paper.soft.opacity(0.55), notch: 2)
    }
}

extension View {
    /// A card of the journal's own: paper fill, a stepped-corner border.
    func pixelCard(padding: CGFloat = 12) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelBox(fill: Paper.card, border: Paper.soft.opacity(0.6), notch: 6)
    }
}

/// The pixel icon of a skill (the engine's ids, packages/engine/src/skills.ts).
enum SkillLook {
    static func pixel(_ id: String) -> String {
        let table: [String: String] = [
            "tackle": "Punch", "guard": "Guard", "rest": "Heal", "chill": "Snow",
            "leaf-cut": "BookPlant", "tide-push": "BookWater", "ember-bite": "BookFire", "static-jolt": "BookThunder",
            "rock-stomp": "BookRock", "iron-fist": "BookFighting", "gust-dive": "BookGust", "night-fang": "BookDarkness", "wyrm-claw": "Cut",
            "bloom-storm": "OrbPlant", "tidal-crash": "WaterCanon", "blaze-burst": "OrbFire", "sky-strike": "Arrow",
            "titan-blow": "Explosion", "dragon-roar": "Fireball", "thunder-dash": "Kunai", "quake": "RockSpike", "eclipse": "OrbDarkness",
        ]
        return table[id] ?? "OrbLight"
    }
}

/// The leather button of the journal in a pixel box (a main action in the book).
struct LeatherLabel: View {
    var icon: String? = nil
    let text: Text

    var body: some View {
        HStack(spacing: 8) {
            if let icon { PixelIcon(name: icon, size: 22) }
            text.font(.subheadline.weight(.heavy))
        }
        .foregroundStyle(Color(red: 1, green: 0.94, blue: 0.8))
        .frame(maxWidth: .infinity, minHeight: 42)
        .pixelBox(fill: Color(red: 0.55, green: 0.29, blue: 0.2), border: Color(red: 0.29, green: 0.14, blue: 0.09), notch: 4)
    }
}

/// A hit's burst, played once each time `trigger` changes: the frames of a CC0 pixel-FX sheet (OpenGameArt, 7×7 cells
/// of 100 px, Shared/Sprites/fx-burst.png), no smoothing. `cool` turns its warm colours blue (the pet is the one hit).
struct PixelBurst: View {
    var trigger: Int
    var cool = false
    var size: CGFloat = 190
    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let duration = 0.55
    /// The sheet's cells 1...45 are the burst; the rest is empty.
    private static let last = 45
    /// With Reduce Motion: one still cell, shown for the same moment.
    private static let still = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: start == nil)) { context in
            if let start, let image = cellImage(at: context.date.timeIntervalSince(start)) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: size, height: size)
                    .hueRotation(.degrees(cool ? 180 : 0))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .onChange(of: trigger) { start = .now }
        .task(id: start) {
            guard start != nil else { return }
            try? await Task.sleep(for: .seconds(Self.duration + 0.05))
            start = nil
        }
        .accessibilityHidden(true)
    }

    private func cellImage(at t: Double) -> CGImage? {
        guard t >= 0, t < Self.duration else { return nil }
        let n = reduceMotion ? Self.still : 1 + Int(t / Self.duration * Double(Self.last))
        return BurstSheet.cell(min(n, Self.last))
    }
}

/// Loads the burst sheet once and cuts its cells.
@MainActor
private enum BurstSheet {
    private static var sheet: CGImage?
    private static var cells: [Int: CGImage] = [:]

    static func cell(_ n: Int) -> CGImage? {
        if let cached = cells[n] { return cached }
        if sheet == nil, let url = Bundle.main.url(forResource: "fx-burst", withExtension: "png"),
           let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            sheet = CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard let cut = sheet?.cropping(to: CGRect(x: (n % 7) * 100, y: (n / 7) * 100, width: 100, height: 100)) else { return nil }
        cells[n] = cut
        return cut
    }
}

/// The pixel icon of each of the eight types' echoes (what grows it: steps, sleep, deep sleep, energy, strength, cardio,
/// intervals, active days).
enum EchoLook {
    static func pixel(_ type: String) -> String {
        let table: [String: String] = [
            "grass": "Boot", "water": "Moon", "shadow": "OrbDarkness", "fire": "Fireball",
            "fighting": "Punch", "flying": "BookWind", "electric": "BookThunder", "ground": "RockSpike",
        ]
        return table[type] ?? "OrbLight"
    }
}

/// A skill's stars (docs/design/33): five small gold stars, lit up to `n`. Only the type skills can gain them;
/// `nil` keeps the row's height with nothing in it, so tiles line up.
struct SkillStars: View {
    let n: Int?
    var size: CGFloat = 9

    var body: some View {
        HStack(spacing: 2) {
            if let n {
                ForEach(0..<5, id: \.self) { i in
                    PixelGlyph(kind: .star, color: i < n ? ItemLook.gold : Paper.soft.opacity(0.28), size: size)
                }
            }
        }
        .frame(height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(n.map { _ in Text("星级") } ?? Text(""))
        .accessibilityValue(n.map { Text(verbatim: "\($0)/5") } ?? Text(""))
        .accessibilityHidden(n == nil)
    }
}

/// One skill in the journal (the picker, board ㉓): its book in a pixel box, its name and stars. A square in the
/// pet's colour when it's of the pet's own type, an up/down mark when its type hits this week's boss hard or
/// weakly, a gold edge at five stars.
struct SkillTile: View {
    let skill: String
    let name: String
    let stars: Int?
    /// The pet's colour when the skill is of its own type.
    let own: Color?
    let edge: Int
    var size: CGFloat = 54

    private var full: Bool { stars == 5 }

    var body: some View {
        VStack(spacing: 5) {
            PixelIcon(name: SkillLook.pixel(skill), size: size * 0.6)
                .frame(width: size, height: size)
                .pixelBox(fill: Paper.well.opacity(0.35), border: full ? ItemLook.gold : Paper.ink, notch: 4)
                .shadow(color: full ? ItemLook.gold.opacity(0.7) : .clear, radius: 5)
                .overlay(alignment: .topLeading) {
                    if let own {
                        Color.clear.frame(width: 10, height: 10)
                            .pixelBox(fill: own, border: Paper.ink, notch: 1)
                            .offset(x: -5, y: -5)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if edge != 0 {
                        PixelGlyph(kind: edge > 0 ? .up : .down, color: .white, size: 9)
                            .padding(3)
                            .pixelBox(fill: edge > 0 ? Paper.good : Paper.fire, border: Paper.ink, notch: 2)
                            .offset(x: 6, y: -6)
                    }
                }
            Text(name)
                .font(.caption.weight(.heavy))
                .foregroundStyle(Paper.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            SkillStars(n: stars)
        }
        .padding(.horizontal, 2)
        .accessibilityElement(children: .combine)
        .accessibilityHint(own != nil ? Text("本属性") : Text(""))
    }
}
