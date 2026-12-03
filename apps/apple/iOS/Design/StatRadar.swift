import SwiftUI

/// The pet's stats as a spider web: one spoke per stat, the shape filled in the pet's type colour, growing out of the
/// centre when it first shows. Each spoke is labelled with a symbol and the number, no words.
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
    /// The value that reaches the rim.
    var maxValue: Double = 150

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let webFraction: CGFloat = 0.62
    private let labelFraction: CGFloat = 0.85

    var body: some View {
        let values = axes.map { min(1, max(0, Double($0.value) / maxValue)) }
        ZStack {
            RadarWeb(count: axes.count, fraction: webFraction)
                .stroke(Palette.line, lineWidth: 1)
            RadarPolygon(values: values, fraction: webFraction, progress: shown || reduceMotion ? 1 : 0)
                .fill(color.opacity(0.28))
                .overlay {
                    RadarPolygon(values: values, fraction: webFraction, progress: shown || reduceMotion ? 1 : 0)
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
                .opacity(shown ? 1 : 0)
                .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.7, bounce: 0.3).delay(0.15), value: shown)
            GeometryReader { geo in
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let radius = min(geo.size.width, geo.size.height) / 2 * labelFraction
                ForEach(Array(axes.enumerated()), id: \.element.id) { i, axis in
                    VStack(spacing: 1) {
                        Image(systemName: Self.symbol(axis.id))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(color)
                        Text("\(shown ? axis.value : 0)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Palette.ink)
                            .contentTransition(.numericText(value: Double(shown ? axis.value : 0)))
                            .animation(.smooth(duration: 0.9).delay(Double(i) * 0.06), value: shown)
                    }
                    .fixedSize()
                    .position(RadarGeometry.point(i, of: axes.count, center: center, radius: radius))
                }
            }
        }
        .frame(height: 240)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(axes.map { "\($0.name) \($0.value)" }.formatted()))
    }

    static func symbol(_ id: String) -> String {
        [
            "hp": "heart.fill", "recovery": "cross.case.fill", "attack": "burst.fill",
            "speed": "hare.fill", "defense": "shield.fill",
        ][id] ?? "circle.fill"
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
    let fraction: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard count >= 3 else { return p }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 * fraction
        for ring in 1...3 {
            let r = radius * CGFloat(ring) / 3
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
