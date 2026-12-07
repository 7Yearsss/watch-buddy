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
        case star, heart, lock, check, plus, question, flag

        fileprivate var rows: [String] {
            switch self {
            case .star: ["...#...", "...#...", "..###..", "#######", ".#####.", "..###..", ".##.##."]
            case .heart: [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."]
            case .lock: ["..###..", ".#...#.", ".#...#.", "#######", "###.###", "###.###", "#######"]
            case .check: ["......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."]
            case .plus: ["..#..", "..#..", "#####", "..#..", "..#.."]
            case .question: [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."]
            case .flag: ["##.....", "####...", "#####..", "####...", "#......", "#......", "#......"]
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
