import SwiftUI

/// The pet's five stats as bars (docs/design/27, 六): what each is for (an icon), how far along it is (five
/// segments, one per tier; the colour deepens with the tier and the top one sparkles), a star mark for the whole,
/// and the strongest one glowing. No words: tap a row and the everyday things that grow it light up; hold it and
/// the number shows for a moment.
struct StatBars: View {
    typealias Axis = StatRadar.Axis

    let axes: [Axis]
    let color: Color
    /// False until the page has settled in; flipping it fills the bars.
    let shown: Bool
    /// What one tier is worth: five of them reach the top.
    static let tier = 30.0

    @State private var open: String?
    @State private var peek: String?
    /// What each stat was when the page was last looked at ("hp=40;attack=35"): the bars start from there and grow
    /// to now, and the ones that rose carry an arrow until the page has been seen.
    @AppStorage("stats.seen") private var seen = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func before(_ id: String) -> Int? {
        for pair in seen.split(separator: ";") {
            let kv = pair.split(separator: "=")
            if kv.count == 2, kv[0] == id { return Int(kv[1]) }
        }
        return nil
    }

    private func rose(_ axis: Axis) -> Bool { shown && (before(axis.id).map { $0 < axis.value } ?? false) }

    private var best: String? {
        guard let top = axes.max(by: { $0.value < $1.value }), top.value > 0 else { return nil }
        return axes.filter { $0.value == top.value }.count == 1 ? top.id : nil
    }

    /// 0…4 stars: the average tier of the five.
    private var stars: Int {
        guard !axes.isEmpty else { return 0 }
        let avg = Double(axes.reduce(0) { $0 + $1.value }) / Double(axes.count)
        return min(4, max(0, Int((avg / (Self.tier * 5) * 4).rounded())))
    }

    var body: some View {
        VStack(spacing: 14) {
            summary
            VStack(spacing: 10) {
                ForEach(Array(axes.enumerated()), id: \.element.id) { i, axis in
                    row(axis, index: i)
                }
            }
        }
        .animation(reduceMotion ? nil : Motion.base, value: open)
        .task(id: shown) {
            // seen for a moment: from now on that is the "before"
            guard shown else { return }
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(Motion.exit) { seen = axes.map { "\($0.id)=\($0.value)" }.joined(separator: ";") }
        }
    }

    private var summary: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    Image(systemName: i < stars ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(i < stars ? .yellow : Palette.faint)
                        .symbolEffect(.bounce, options: .nonRepeating, value: shown)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("\(stars) 星"))
            Spacer()
            MiniShape(values: axes.map { min(1, Double($0.value) / (Self.tier * 5)) }, progress: shown || reduceMotion ? 1 : 0)
                .fill(color.opacity(0.3))
                .overlay { MiniShape(values: axes.map { min(1, Double($0.value) / (Self.tier * 5)) }, progress: shown || reduceMotion ? 1 : 0).stroke(color, lineWidth: 1.5) }
                .frame(width: 44, height: 44)
                .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.3).delay(0.15), value: shown)
                .accessibilityHidden(true)
        }
    }

    private func row(_ axis: Axis, index: Int) -> some View {
        let tier = min(5, max(0, Int((Double(axis.value) / Self.tier).rounded(.up))))
        let tone = color.opacity(0.4 + 0.15 * Double(max(0, tier - 1)))
        let isBest = axis.id == best
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: StatRadar.symbol(axis.id))
                    .font(.body.weight(.bold))
                    .foregroundStyle(color)
                    .frame(width: 26)
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { s in
                        let level = shown || reduceMotion ? axis.value : (before(axis.id) ?? 0)
                        let part = min(1, max(0, (Double(level) - Double(s) * Self.tier) / Self.tier))
                        Capsule().fill(Palette.line.opacity(0.5))
                            .overlay(alignment: .leading) {
                                GeometryReader { g in
                                    Capsule().fill(tone)
                                        .frame(width: g.size.width * part)
                                        .animation(reduceMotion ? nil : .smooth(duration: 0.6).delay(0.1 + Double(index) * 0.06 + Double(s) * 0.05), value: shown)
                                }
                            }
                            .frame(height: 14)
                    }
                }
                .shadow(color: isBest ? color.opacity(0.65) : .clear, radius: 7)
                ZStack {
                    if tier == 5 {
                        Image(systemName: "sparkles").foregroundStyle(.yellow)
                            .symbolEffect(.bounce, options: .nonRepeating, value: shown)
                    }
                    if rose(axis) && peek != axis.id {
                        Image(systemName: "arrow.up").font(.caption.weight(.heavy)).foregroundStyle(Palette.good)
                            .symbolEffect(.bounce, options: .nonRepeating, value: shown)
                            .transition(.scale.combined(with: .opacity))
                    }
                    if peek == axis.id {
                        Text("\(axis.value)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Palette.card, in: .capsule)
                            .overlay { Capsule().strokeBorder(Palette.line, lineWidth: 1) }
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .frame(width: 34)
            }
            if open == axis.id {
                HStack(spacing: 14) {
                    ForEach(Self.sources[axis.id] ?? [], id: \.self) { name in
                        Image(systemName: name).font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 36)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { open = open == axis.id ? nil : axis.id }
        .onLongPressGesture(minimumDuration: 0.3) {
            withAnimation(Motion.pop) { peek = axis.id }
            Task {
                try? await Task.sleep(for: .seconds(2.2))
                withAnimation(Motion.exit) { if peek == axis.id { peek = nil } }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: peek)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(axis.name) \(axis.value)"))
    }

    /// The everyday things that grow each stat (see docs/design/27).
    private static let sources: [String: [String]] = [
        "hp": ["figure.walk"],
        "recovery": ["moon.zzz.fill", "waveform.path.ecg"],
        "attack": ["flame.fill", "dumbbell.fill"],
        "speed": ["figure.run", "bolt.heart.fill"],
        "defense": ["calendar", "figure.stairs"],
    ]
}

/// The five stats' outline, small: this pet's shape.
private struct MiniShape: Shape {
    let values: [Double]
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), radius = min(r.width, r.height) / 2
        for (i, v) in values.enumerated() {
            let pt = RadarGeometry.point(i, of: values.count, center: c, radius: radius * CGFloat(max(0.12, v) * progress))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}
