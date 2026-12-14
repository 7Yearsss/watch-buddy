import SwiftUI

/// The pet's five stats as fine bars (docs/design/27, 六 and the design the user picked, "A"): each on one scale from
/// 0 to 150 so the lengths compare, a faint mark every 30 for reference (not segments), the number and this week's
/// gain on the right, the gain drawn as a hatched stretch at the end of the bar, the strongest one glowing, and the
/// total on top. No words: tap a row and the everyday things that grow it light up.
struct StatBars: View {
    typealias Axis = StatRadar.Axis

    let axes: [Axis]
    let color: Color
    /// False until the page has settled in; flipping it fills the bars.
    let shown: Bool
    /// The pet's page shows the stats as one shape above the bars (docs/design/52 §4).
    var radar = false
    /// The value at the end of the bar.
    static let top = 150.0

    @State private var open: String?
    /// What each stat was when the page was last looked at ("hp=40;attack=35"): the bars grow from there to now.
    @AppStorage("stats.seen") private var seen = ""
    /// What each stat was when this week began, as far as the app saw: "2026-49|hp=40;attack=35". The hatched part of a
    /// bar and the "+N" are the difference from it.
    @AppStorage("stats.week") private var weekBase = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func values(_ text: String) -> [String: Int] {
        var out: [String: Int] = [:]
        for pair in text.split(separator: ";") {
            let kv = pair.split(separator: "=")
            if kv.count == 2, let v = Int(kv[1]) { out[String(kv[0])] = v }
        }
        return out
    }

    private var weekID: String {
        let cal = Calendar(identifier: .iso8601)
        return "\(cal.component(.yearForWeekOfYear, from: .now))-\(cal.component(.weekOfYear, from: .now))"
    }

    private var current: String { axes.map { "\($0.id)=\($0.value)" }.joined(separator: ";") }

    /// This week's starting values; empty when the saved ones are from another week (then nothing has "risen" yet).
    private var base: [String: Int] {
        let parts = weekBase.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == weekID else { return [:] }
        return values(parts[1])
    }

    private func gain(_ axis: Axis) -> Int { max(0, axis.value - (base[axis.id] ?? axis.value)) }

    private var best: String? {
        guard let top = axes.max(by: { $0.value < $1.value }), top.value > 0 else { return nil }
        return axes.filter { $0.value == top.value }.count == 1 ? top.id : nil
    }

    var body: some View {
        VStack(spacing: 10) {
            if radar, axes.count >= 3 {
                StatRadar(axes: axes, color: color, shown: shown, base: axes.map { base[$0.id] ?? $0.value }, best: best)
                    .padding(.bottom, 4)
            }
            summary
            ForEach(Array(axes.enumerated()), id: \.element.id) { i, axis in
                row(axis, index: i)
            }
        }
        .animation(reduceMotion ? nil : Motion.base, value: open)
        .task(id: shown) {
            guard shown else { return }
            // a new week starts from what was last seen; the bars then grow from it
            if weekBase.split(separator: "|").first.map(String.init) != weekID {
                weekBase = weekID + "|" + (seen.isEmpty ? current : seen)
            }
            // seen for a moment: from now on that is the "before"
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(Motion.exit) { seen = current }
        }
    }

    private var summary: some View {
        let total = axes.reduce(0) { $0 + $1.value }
        let up = axes.reduce(0) { $0 + gain($1) }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            if !axes.isEmpty {
                // the whole pet in one word, on the same ladder as each stat (its average stat)
                Text(StatJudge.word(total / axes.count))
                    .font(PixelFont.font(14)).foregroundStyle(color)
                    .contentTransition(.opacity)
            }
            Spacer()
            Text("合计 \(total)")
                .font(PixelFont.font(16)).monospacedDigit().foregroundStyle(Paper.ink)
                .contentTransition(.numericText())
            if up > 0 {
                Text(verbatim: "+\(up)").font(PixelFont.font(12)).monospacedDigit().foregroundStyle(Paper.good)
            }
        }
        .animation(reduceMotion ? nil : Motion.base, value: total)
    }

    private func row(_ axis: Axis, index: Int) -> some View {
        let up = gain(axis)
        let now = shown || reduceMotion ? axis.value : (values(seen)[axis.id] ?? 0)
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                PixelIcon(name: Self.pixel(axis.id), size: 24)
                    .frame(width: 26)
                StatBar(color: color, now: now, solid: min(now, max(0, axis.value - up)), glow: axis.id == best, index: index, reduceMotion: reduceMotion)
                HStack(spacing: 4) {
                    Text("\(axis.value)").font(PixelFont.font(16)).monospacedDigit().foregroundStyle(Paper.ink).contentTransition(.numericText())
                    Text(verbatim: up > 0 ? "+\(up)" : " ").font(PixelFont.font(12)).monospacedDigit().foregroundStyle(Paper.good)
                }
                .frame(width: 64, alignment: .trailing)
            }
            if open == axis.id {
                HStack(spacing: 14) {
                    Text(StatJudge.word(axis.value)).font(PixelFont.font(12)).foregroundStyle(color)
                    ForEach(Self.sources[axis.id] ?? [], id: \.self) { name in
                        PixelIcon(name: name, size: 22)
                    }
                    if up > 0 {
                        Spacer()
                        Text(verbatim: "\(axis.value - up) → \(axis.value)").font(PixelFont.font(12)).monospacedDigit().foregroundStyle(Paper.soft)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 36)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { open = open == axis.id ? nil : axis.id }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(axis.name) \(axis.value)"))
        .accessibilityValue(Text(StatJudge.word(axis.value)))
    }

    /// The pixel icon of a stat.
    static func pixel(_ id: String) -> String {
        let table: [String: String] = ["hp": "Heal", "recovery": "Potion", "attack": "AttackUpgrade", "speed": "Boot", "defense": "DefenseUpgrade"]
        return table[id] ?? "OrbLight"
    }

    /// The everyday things that grow each stat (see docs/design/27), as pixel icons.
    private static let sources: [String: [String]] = [
        "hp": ["Boot"],
        "recovery": ["Moon", "Heal"],
        "attack": ["Fireball", "AttackUpgrade"],
        "speed": ["BookWind", "Explosion"],
        "defense": ["Sun", "DefenseUpgrade"],
    ]
}

/// One bar: the length from 0 to 150, the part up to `solid` filled, the stretch from there to `now` hatched (what rose
/// this week), and a faint mark every 30 to read it against.
private struct StatBar: View {
    let color: Color
    let now: Int
    let solid: Int
    let glow: Bool
    let index: Int
    let reduceMotion: Bool

    private func share(_ value: Int) -> CGFloat { CGFloat(min(1, max(0, Double(value) / StatBars.top))) }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Rectangle().fill(Paper.well.opacity(0.55))
                Rectangle().fill(color).frame(width: w * share(solid))
                gainStretch(width: w * (share(now) - share(solid))).offset(x: w * share(solid))
                marks(width: w)
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.7).delay(0.1 + Double(index) * 0.06), value: now)
        }
        .frame(height: 14)
        .shadow(color: glow ? color.opacity(0.6) : .clear, radius: 6)
    }

    private func gainStretch(width: CGFloat) -> some View {
        Rectangle().fill(color.opacity(0.5))
            .overlay { Hatch().stroke(Color.white.opacity(0.65), lineWidth: 2) }
            .frame(width: max(0, width))
            .clipped()
    }

    private func marks(width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            ForEach(1..<5, id: \.self) { k in
                Rectangle().fill(Paper.ink.opacity(0.25)).frame(width: 2).offset(x: width * CGFloat(k) / 5 - 0.5)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Diagonal stripes, every 6 points.
private struct Hatch: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = -r.height
        while x < r.width {
            p.move(to: CGPoint(x: x, y: r.height))
            p.addLine(to: CGPoint(x: x + r.height, y: 0))
            x += 6
        }
        return p
    }
}
