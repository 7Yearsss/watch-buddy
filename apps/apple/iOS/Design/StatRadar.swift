import SwiftUI

/// The pet's stats as one shape (docs/design/52 §4, the Pokémon hexagon): a spoke per stat, rings every 30 to the
/// 150 at the rim (the bars' own marks), the shape in the pet's type colour growing out of the centre. Where a stat
/// rose this week, the week's starting shape stays faint underneath, so the growth reads as the shape pushing out.
/// Each corner carries the stat's pixel icon and its number; the strongest corner glows.
struct StatRadar: View {
    struct Axis: Identifiable {
        let id: String
        let name: String
        let value: Int
    }

    let axes: [Axis]
    let color: Color
    /// False until the page has settled in; flipping it grows the shape.
    let shown: Bool
    /// Each stat as this week began (the same order); drawn faint under the shape when any stat has risen since.
    var base: [Int] = []
    /// The strongest stat's id, if one stands alone.
    var best: String? = nil
    /// The value that reaches the rim.
    var maxValue: Double = 150

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let webFraction: CGFloat = 0.64
    private let labelFraction: CGFloat = 0.88

    private func share(_ v: Int) -> Double { min(1, max(0, Double(v) / maxValue)) }

    var body: some View {
        let values = axes.map { share($0.value) }
        let before = base.count == axes.count ? base.map(share) : []
        let rose = !before.isEmpty && zip(before, values).contains { $0 < $1 }
        let grown = shown || reduceMotion
        ZStack {
            RadarWeb(count: axes.count, rings: 5, fraction: webFraction)
                .stroke(Paper.ink.opacity(0.16), lineWidth: 1)
            if rose {
                RadarPolygon(values: before, fraction: webFraction, progress: grown ? 1 : 0)
                    .stroke(Paper.soft.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, lineJoin: .miter, dash: [3, 3]))
                    .animation(reduceMotion ? nil : .smooth(duration: 0.6).delay(0.1), value: grown)
            }
            RadarPolygon(values: values, fraction: webFraction, progress: grown ? 1 : 0)
                .fill(color.opacity(0.3))
                .overlay {
                    RadarPolygon(values: values, fraction: webFraction, progress: grown ? 1 : 0)
                        .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineJoin: .miter))
                }
                .shadow(color: color.opacity(best == nil ? 0 : 0.35), radius: 6)
                .animation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.3).delay(0.2), value: grown)
            GeometryReader { geo in
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let radius = min(geo.size.width, geo.size.height) / 2 * labelFraction
                ForEach(Array(axes.enumerated()), id: \.element.id) { i, axis in
                    VStack(spacing: 0) {
                        PixelIcon(name: StatBars.pixel(axis.id), size: 22)
                            .shadow(color: axis.id == best ? color.opacity(0.8) : .clear, radius: 5)
                        Text(verbatim: "\(grown ? axis.value : 0)")
                            .font(PixelFont.font(13)).monospacedDigit()
                            .foregroundStyle(Paper.ink)
                            .contentTransition(.numericText(value: Double(grown ? axis.value : 0)))
                            .animation(reduceMotion ? nil : .smooth(duration: 0.9).delay(0.2 + Double(i) * 0.06), value: grown)
                    }
                    .fixedSize()
                    .position(RadarGeometry.point(i, of: axes.count, center: center, radius: radius))
                }
            }
        }
        .frame(height: 220)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(axes.map { "\($0.name) \($0.value)" }.formatted()))
    }
}

/// One fixed set of words for how strong a stat is, the same everywhere (docs/design/52 §4, after the Pokémon stats
/// judge): a step every 30 on the 0–150 scale, matching the bars' marks.
enum StatJudge {
    static func word(_ v: Int) -> LocalizedStringKey {
        switch v {
        case ..<30: "还行"
        case 30..<60: "不错"
        case 60..<90: "很好"
        case 90..<120: "非常好"
        case 120..<150: "了不起"
        default: "顶尖"
        }
    }
}

enum RadarGeometry {
    /// The i-th of n spokes, starting straight up and going clockwise.
    static func point(_ i: Int, of n: Int, center: CGPoint, radius: CGFloat) -> CGPoint {
        let angle = -Double.pi / 2 + 2 * Double.pi * Double(i) / Double(max(1, n))
        return CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle)))
    }
}

/// The rings and spokes behind the shape.
private struct RadarWeb: Shape {
    let count: Int
    let rings: Int
    let fraction: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard count >= 3 else { return p }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 * fraction
        for ring in 1...rings {
            let r = radius * CGFloat(ring) / CGFloat(rings)
            for i in 0..<count {
                let pt = RadarGeometry.point(i, of: count, center: center, radius: r)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
        for i in 0..<count {
            p.move(to: center)
            p.addLine(to: RadarGeometry.point(i, of: count, center: center, radius: radius))
        }
        return p
    }
}

/// The stats' shape, scaled by `progress` from the centre (0) to full size (1).
private struct RadarPolygon: Shape {
    let values: [Double]
    let fraction: CGFloat
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count >= 3 else { return p }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 * fraction
        for (i, v) in values.enumerated() {
            let pt = RadarGeometry.point(i, of: values.count, center: center, radius: radius * CGFloat(v * progress))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}
