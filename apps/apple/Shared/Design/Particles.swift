import SwiftUI

/// A small particle system drawn with Canvas, so it runs on iPhone and Watch alike and costs one draw pass a frame.
/// Every particle is a pure function of time and its index (no per-frame state), which keeps it smooth, cheap and
/// interruptible. A burst replays whenever `trigger` changes; a stream runs while it's on screen. Hidden entirely
/// when Reduce Motion is on.
struct Particles: View {
    enum Shape { case sparkle, confetti, mote, heart, star, drop }

    struct Style {
        var shape: Shape
        var count: Int
        var colors: [Color]
        /// Where they come from, in unit coordinates of the view.
        var origin: UnitPoint = .center
        /// Initial speed range in points per second, and the angle range in degrees (0 = right, -90 = up).
        var speed: ClosedRange<Double> = 80...220
        var angle: ClosedRange<Double> = -180...0
        /// Points per second², positive pulls down.
        var gravity: Double = 160
        var life: ClosedRange<Double> = 0.9...1.6
        var size: ClosedRange<Double> = 4...9
        var spin: Double = 6
        /// Pull toward the origin instead of away (gathering light before an evolution).
        var inward = false
        /// Continuous stream instead of a one-off burst.
        var stream = false
        /// Spread the origins across this fraction of the width (rain and snow fall from the whole sky).
        var spread: Double = 0
    }

    let style: Style
    var trigger: Int = 0

    @State private var start = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            Color.clear.allowsHitTesting(false)
        } else {
            TimelineView(.animation) { context in
                Canvas { ctx, size in
                    let now = context.date.timeIntervalSinceReferenceDate
                    let elapsed = now - start.timeIntervalSinceReferenceDate
                    for i in 0..<style.count {
                        draw(i, now: now, elapsed: elapsed, in: &ctx, size: size)
                    }
                }
            }
            .allowsHitTesting(false)
            .onAppear { start = .now }
            .onChange(of: trigger) { start = .now }
            .accessibilityHidden(true)
        }
    }

    private func draw(_ i: Int, now: Double, elapsed: Double, in ctx: inout GraphicsContext, size: CGSize) {
        let r = { (salt: Double) in Self.random(i, salt) }
        let life = lerp(style.life, r(1))
        var t: Double
        if style.stream {
            t = (now + r(2) * life).truncatingRemainder(dividingBy: life)
        } else {
            t = elapsed - r(2) * 0.12
            guard t >= 0, t <= life else { return }
        }
        let p = t / life
        let angle = lerp(style.angle, r(3)) * .pi / 180
        let speed = lerp(style.speed, r(4))
        let o = CGPoint(x: style.origin.x * size.width, y: style.origin.y * size.height)
        var x: Double, y: Double
        if style.inward {
            let d = speed * life * (1 - p)
            x = o.x + cos(angle) * d
            y = o.y + sin(angle) * d
        } else {
            x = o.x + cos(angle) * speed * t
            y = o.y + sin(angle) * speed * t + 0.5 * style.gravity * t * t
        }
        if style.shape == .mote { x += sin(now * 2 + Double(i)) * 6 }
        x += (r(7) - 0.5) * style.spread * size.width
        let s = lerp(style.size, r(5)) * (style.shape == .sparkle ? (1 - abs(p * 2 - 1) * 0.6) : 1)
        let alpha = style.inward ? min(1, p * 3) : (1 - p * p)
        let color = style.colors[i % max(1, style.colors.count)]
        var layer = ctx
        layer.opacity = alpha
        layer.translateBy(x: x, y: y)
        layer.rotate(by: .radians(style.spin * t * (r(6) - 0.5) * 2))
        switch style.shape {
        case .sparkle, .star:
            layer.fill(Self.star(s, points: style.shape == .sparkle ? 4 : 5), with: .color(color))
        case .confetti:
            layer.fill(Path(roundedRect: CGRect(x: -s / 2, y: -s * 0.3, width: s, height: s * 0.6), cornerRadius: 1), with: .color(color))
        case .mote:
            layer.addFilter(.blur(radius: s * 0.3))
            layer.fill(Path(ellipseIn: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)), with: .color(color))
        case .heart:
            layer.fill(Self.heart(s), with: .color(color))
        case .drop:
            var streak = Path()
            streak.move(to: .zero)
            streak.addLine(to: CGPoint(x: cos(angle) * s, y: sin(angle) * s))
            layer.stroke(streak, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        }
    }

    private func lerp(_ range: ClosedRange<Double>, _ t: Double) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * t
    }

    /// A stable 0…1 value per particle and purpose.
    static func random(_ i: Int, _ salt: Double) -> Double {
        let v = sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }

    static func star(_ r: Double, points: Int) -> Path {
        var p = Path()
        let inner = points == 4 ? r * 0.28 : r * 0.45
        for k in 0..<(points * 2) {
            let a = Double(k) * .pi / Double(points) - .pi / 2
            let rr = k.isMultiple(of: 2) ? r : inner
            let pt = CGPoint(x: cos(a) * rr, y: sin(a) * rr)
            k == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }

    static func heart(_ s: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: s * 0.35))
        p.addCurve(to: CGPoint(x: -s * 0.5, y: -s * 0.1), control1: CGPoint(x: -s * 0.15, y: s * 0.2), control2: CGPoint(x: -s * 0.5, y: s * 0.15))
        p.addArc(center: CGPoint(x: -s * 0.25, y: -s * 0.12), radius: s * 0.25, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addArc(center: CGPoint(x: s * 0.25, y: -s * 0.12), radius: s * 0.25, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addCurve(to: CGPoint(x: 0, y: s * 0.35), control1: CGPoint(x: s * 0.5, y: s * 0.15), control2: CGPoint(x: s * 0.15, y: s * 0.2))
        return p
    }
}

/// The house presets, so the same kind of moment looks the same everywhere.
extension Particles.Style {
    /// Sparkles flying out of something that just appeared or changed (evolution reveal, capture).
    static func sparkles(_ colors: [Color] = [.white, Color(red: 1, green: 0.85, blue: 0.4)]) -> Self {
        .init(shape: .sparkle, count: 28, colors: colors, speed: 90...260, angle: -180...180, gravity: 40, life: 0.8...1.4, size: 5...12)
    }

    /// Celebration: confetti falling from above (workout done, wish kept).
    static func confetti() -> Self {
        .init(
            shape: .confetti, count: 46,
            colors: [Color(red: 1, green: 0.84, blue: 0.42), Color(red: 0.55, green: 0.7, blue: 1), Color(red: 0.24, green: 0.84, blue: 0.6), .white, Color(red: 1, green: 0.45, blue: 0.45)],
            origin: .init(x: 0.5, y: -0.05), speed: 40...160, angle: 20...160, gravity: 260, life: 1.4...2.4, size: 5...9, spin: 10
        )
    }

    /// Light gathering into the pet before it evolves.
    static func gather(_ color: Color) -> Self {
        .init(shape: .mote, count: 36, colors: [color, .white], speed: 90...150, angle: -180...180, gravity: 0, life: 1.0...1.6, size: 3...7, inward: true, stream: true)
    }

    /// Hearts rising from the pet when it's petted.
    static func hearts() -> Self {
        .init(
            shape: .heart, count: 8, colors: [Color(red: 1, green: 0.42, blue: 0.5), Color(red: 1, green: 0.62, blue: 0.68)],
            origin: .init(x: 0.5, y: 0.35), speed: 50...90, angle: -120 ... -60, gravity: -10, life: 1.0...1.5, size: 10...16, spin: 1
        )
    }

    /// Rain falling across the whole sky, slanting a little.
    static func rain() -> Self {
        .init(shape: .drop, count: 70, colors: [.white.opacity(0.55), Color(red: 0.75, green: 0.85, blue: 1).opacity(0.6)], origin: .init(x: 0.5, y: -0.05), speed: 520...700, angle: 98...102, gravity: 0, life: 0.9...1.4, size: 10...18, spin: 0, stream: true, spread: 1.3)
    }

    /// A sunny day: warm specks of light drifting slowly across the sky.
    static func sunlight() -> Self {
        .init(shape: .mote, count: 22, colors: [Color(red: 1, green: 0.9, blue: 0.55), .white], origin: .init(x: 0.5, y: 0.25), speed: 6...16, angle: -30...30, gravity: 0, life: 6...10, size: 4...9, spin: 0, stream: true, spread: 1.1)
    }

    /// Snow drifting down slowly, swaying.
    static func snow() -> Self {
        .init(shape: .mote, count: 50, colors: [.white], origin: .init(x: 0.5, y: -0.05), speed: 26...52, angle: 80...100, gravity: 3, life: 7...11, size: 3...6, spin: 0, stream: true, spread: 1.15)
    }

    /// Soft drifting motes around the pet's scene, always on.
    static func ambient(_ color: Color) -> Self {
        .init(shape: .mote, count: 10, colors: [.white, color], origin: .init(x: 0.5, y: 0.9), speed: 8...20, angle: -110 ... -70, gravity: -4, life: 4...7, size: 3...6, stream: true)
    }
}
