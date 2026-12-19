import PulselingKit
import SwiftUI

/// A milestone's morning (docs/design/39 §2.2): the pet holding a number balloon, one word under it, confetti falling,
/// and a share button that saves the moment as a picture. Tap anywhere to close.
struct MilestoneMoment: View {
    let id: String
    let n: Int
    let look: PetFigure.Look
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var shown = false
    @State private var picture: Image?

    static func word(_ id: String) -> LocalizedStringKey {
        if id.hasPrefix("day-") { return "天" }
        if id.hasPrefix("streak-") { return "连续周" }
        if id.hasPrefix("bond-") { return "默契" }
        switch id {
        case "guide-week": return "达标周"
        case "vo2": return "心肺纪录"
        case "juvenile": return "少年"
        case "adult": return "成年"
        default: return "里程碑"
        }
    }

    static func tint(_ id: String) -> Color {
        if id.hasPrefix("day-") { return Color(red: 0.93, green: 0.36, blue: 0.45) }
        if id.hasPrefix("streak-") || id == "guide-week" { return Paper.fire }
        if id == "vo2" || id.hasPrefix("bond-") { return Paper.night }
        return Paper.good
    }

    var body: some View {
        ZStack {
            Paper.card.ignoresSafeArea()
            if !reduceMotion { Confetti(running: shown).ignoresSafeArea().allowsHitTesting(false) }
            VStack(spacing: 18) {
                Spacer()
                scene
                Spacer()
                if let picture {
                    ShareLink(item: picture, preview: SharePreview(Text(Self.word(id)), image: picture)) {
                        Label("分享", systemImage: "square.and.arrow.up").font(.headline)
                            .padding(.horizontal, 22).padding(.vertical, 12)
                            .background(Capsule().fill(Paper.ink))
                            .foregroundStyle(Paper.card)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.bottom, 40)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
        .sensoryFeedback(.success, trigger: shown)
        .task {
            if reduceMotion { shown = true } else { withAnimation(.spring(duration: 0.8, bounce: 0.35)) { shown = true } }
            let r = ImageRenderer(content: scene.padding(30).background(Paper.card).environment(\.colorScheme, .light))
            r.scale = displayScale
            if let ui = r.uiImage { withAnimation(Motion.base) { picture = Image(uiImage: ui) } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    /// The balloon on its string, the pet holding it, the word.
    private var scene: some View {
        VStack(spacing: 0) {
            ZStack {
                Ellipse().fill(Self.tint(id).gradient).frame(width: 150, height: 170)
                Ellipse().fill(.white.opacity(0.35)).frame(width: 26, height: 40).offset(x: -40, y: -42)
                Text(verbatim: "\(n)").font(PixelFont.font(n >= 100 ? 48 : 64).monospacedDigit()).foregroundStyle(.white)
            }
            Triangle().fill(Self.tint(id)).frame(width: 14, height: 10)
            Rectangle().fill(Paper.soft).frame(width: 1.5, height: 70)
            PetFigure(look: look, size: 110, action: .happy)
                .offset(y: -10)
            Text(Self.word(id)).font(PixelFont.font(26)).foregroundStyle(Paper.ink)
        }
        .scaleEffect(shown ? 1 : 0.6)
        .offset(y: shown ? 0 : 120)
        .opacity(shown ? 1 : 0)
    }

    private struct Triangle: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.midX - r.width / 2, y: r.maxY))
            p.addLine(to: CGPoint(x: r.midX + r.width / 2, y: r.maxY))
            p.addLine(to: CGPoint(x: r.midX, y: r.minY))
            p.closeSubpath()
            return p
        }
    }
}

/// Paper confetti drifting down once, each piece its own speed and sway.
private struct Confetti: View {
    let running: Bool
    @State private var start = Date.now
    private static let colors: [Color] = [Paper.fire, Paper.good, Paper.night, Color(red: 0.93, green: 0.36, blue: 0.45), Color(red: 0.95, green: 0.75, blue: 0.2)]
    private let pieces: [(x: Double, speed: Double, sway: Double, size: Double, color: Int, delay: Double)] = (0..<40).map { _ in
        (Double.random(in: 0...1), Double.random(in: 120...220), Double.random(in: 10...30), Double.random(in: 5...9), Int.random(in: 0..<5), Double.random(in: 0...0.8))
    }

    var body: some View {
        TimelineView(.animation(paused: !running)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSince(start)
                for p in pieces {
                    let age = t - p.delay
                    guard age > 0 else { continue }
                    let y = -20 + age * p.speed
                    guard y < size.height + 20 else { continue }
                    let x = p.x * size.width + sin(age * 3 + p.x * 10) * p.sway
                    ctx.fill(Path(CGRect(x: x, y: y, width: p.size, height: p.size * 0.6)), with: .color(Self.colors[p.color]))
                }
            }
        }
        .onAppear { start = .now }
    }
}
