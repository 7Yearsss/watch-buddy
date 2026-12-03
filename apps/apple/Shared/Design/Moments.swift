import SwiftUI

/// Evolution (docs/design/07 §3, design board "大事件"): the screen dims, light gathers into the pet, it turns into a
/// white silhouette, spins narrow and comes back as the new form in a white flash, sparkles fly out and the name
/// arrives. About five seconds; tap to skip to the reveal. With Reduce Motion it fades straight to the result.
struct EvolutionCeremony: View {
    let from: PetFigure.Look
    let to: PetFigure.Look
    let tint: Color
    let headline: String
    let title: String
    let reason: String
    var size: CGFloat = 180
    let done: () -> Void

    enum Step: Int, Comparable {
        case gather, silhouette, flip, reveal
        static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    @State private var step = Step.gather
    @State private var turn: CGFloat = 1
    @State private var flash = 0.0
    @State private var burst = 0
    @State private var rays = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RadialGradient(colors: [tint.mix(with: .black, by: 0.45), Color(red: 0.04, green: 0.05, blue: 0.1)], center: .init(x: 0.5, y: 0.42), startRadius: 10, endRadius: 520)
                .ignoresSafeArea()
            Rays(color: Color(red: 1, green: 0.9, blue: 0.6))
                .frame(width: size * 2.2, height: size * 2.2)
                .rotationEffect(.degrees(rays))
                .opacity(step >= .silhouette ? 0.9 : 0.3)
                .offset(y: -size * 0.3)
            if step == .reveal {
                Fireworks().transition(.opacity)
            }
            if step < .reveal {
                Particles(style: .gather(tint.mix(with: .white, by: 0.5)))
                    .frame(width: size * 2.4, height: size * 2.4)
                    .offset(y: -size * 0.3)
                    .transition(.opacity)
            }
            VStack(spacing: 28) {
                ZStack {
                    figure
                        .scaleEffect(x: turn, y: 1)
                    Particles(style: .sparkles(), trigger: burst)
                        .frame(width: size * 2.2, height: size * 2.2)
                }
                .frame(height: size * 1.3)
                if step == .reveal {
                    VStack(spacing: 8) {
                        Text(headline).font(.subheadline.weight(.bold)).foregroundStyle(Color(red: 1, green: 0.9, blue: 0.6))
                        Text(title).font(.largeTitle.weight(.black))
                        Text(reason).font(.callout).multilineTextAlignment(.center).opacity(0.8)
                    }
                    .padding(.horizontal, 32)
                    .transition(AnyTransition(.blurReplace).combined(with: .offset(y: 10)))
                }
            }
            .foregroundStyle(.white)
            Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onTapGesture { step == .reveal ? done() : skip() }
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.6), trigger: step == .silhouette)
        .sensoryFeedback(.success, trigger: step == .reveal)
        .task { await play() }
        .hidingStatusBar()
    }

    @ViewBuilder
    private var figure: some View {
        let look = step >= .reveal || (step == .flip && turn > 0.5 && showingNew) ? to : from
        let white = step == .silhouette || (step == .flip && !(turn > 0.5 && showingNew))
        PetFigure(look: look, size: size, action: step == .reveal ? .happy : .idle)
            .colorMultiply(white ? .black : .white)
            .colorInvert(white)
            .shimmer(step == .reveal, period: 1.6)
    }

    @State private var showingNew = false

    private func play() async {
        if reduceMotion { withAnimation(.easeInOut(duration: 0.5)) { step = .reveal }; return }
        withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { rays = 360 }
        try? await Task.sleep(for: .seconds(1.6))
        guard step < .reveal else { return }
        withAnimation(.easeInOut(duration: 0.4)) { step = .silhouette }
        try? await Task.sleep(for: .seconds(0.7))
        guard step < .reveal else { return }
        step = .flip
        for k in 0..<3 {
            withAnimation(.easeIn(duration: 0.14)) { turn = 0.05 }
            try? await Task.sleep(for: .seconds(0.14))
            if k == 2 { showingNew = true }
            withAnimation(.easeOut(duration: 0.14)) { turn = 1 }
            try? await Task.sleep(for: .seconds(0.14))
        }
        guard step < .reveal else { return }
        reveal()
    }

    private func reveal() {
        withAnimation(.easeOut(duration: 0.12)) { flash = 0.95 }
        showingNew = true
        turn = 1
        withAnimation(.smooth(duration: 0.5)) { step = .reveal }
        burst += 1
        withAnimation(.easeOut(duration: 0.9).delay(0.12)) { flash = 0 }
    }

    private func skip() { reveal() }
}

private extension View {
    @ViewBuilder
    func colorInvert(_ on: Bool) -> some View {
        if on { colorInvert() } else { self }
    }
}

/// Soft light rays behind a big moment.
struct Rays: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2
            for k in 0..<12 {
                let a = Double(k) / 12 * 2 * .pi
                var p = Path()
                p.move(to: c)
                p.addArc(center: c, radius: r, startAngle: .radians(a - 0.09), endAngle: .radians(a + 0.09), clockwise: false)
                p.closeSubpath()
                ctx.fill(p, with: .radialGradient(Gradient(colors: [color.opacity(0.35), color.opacity(0)]), center: c, startRadius: 0, endRadius: r))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A new species for the dex: shadow → white flash → colour, a ring spreading out, sparkles, and a "new" badge.
struct CaptureMoment: View {
    let wildID: String
    let name: String
    let badge: String
    let tint: Color
    var size: CGFloat = 170

    @State private var lit = false
    @State private var ring = false
    @State private var burst = 0
    @State private var flash = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().stroke(.white.opacity(ring ? 0 : 0.9), lineWidth: 4)
                    .frame(width: size, height: size)
                    .scaleEffect(ring ? 2.2 : 0.4)
                PetFigure(look: .wild(id: wildID, caught: true), size: size)
                    .colorMultiply(lit ? .white : .black)
                    .opacity(lit ? 1 : 0.5)
                    .shimmer(lit, period: 1.8)
                Circle().fill(.white).frame(width: size, height: size).blur(radius: 30).opacity(flash)
                Particles(style: .sparkles([.white, tint.mix(with: .white, by: 0.4)]), trigger: burst)
                    .frame(width: size * 2.2, height: size * 2.2)
            }
            .frame(height: size * 1.2)
            if lit {
                VStack(spacing: 6) {
                    Text(badge).font(.caption.weight(.heavy)).padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.white.opacity(0.2), in: .capsule)
                    Text(name).font(.largeTitle.weight(.black))
                }
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .foregroundStyle(.white)
        .sensoryFeedback(.success, trigger: lit)
        .task {
            if reduceMotion { lit = true; return }
            try? await Task.sleep(for: .seconds(0.9))
            withAnimation(.easeOut(duration: 0.12)) { flash = 0.9 }
            withAnimation(.spring(duration: 0.5, bounce: 0.35)) { lit = true }
            withAnimation(.easeOut(duration: 0.9)) { ring = true }
            burst += 1
            withAnimation(.easeOut(duration: 0.7).delay(0.1)) { flash = 0 }
        }
    }
}

/// After a workout: confetti over the pet jumping for joy.
struct CheerBurst: View {
    let look: PetFigure.Look
    var size: CGFloat = 120
    @State private var jump = false
    @State private var burst = 0

    var body: some View {
        ZStack {
            ConfettiBurst(trigger: burst)
            PetFigure(look: look, size: size, action: .happy)
                .offset(y: jump ? -10 : 0)
                .animation(.easeInOut(duration: 0.32).repeatForever(autoreverses: true), value: jump)
        }
        .onAppear {
            jump = true
            burst += 1
        }
        .sensoryFeedback(.success, trigger: burst)
    }
}

extension View {
    /// Full-screen moments hide the status bar on the phone; the watch has none to hide.
    @ViewBuilder
    func hidingStatusBar() -> some View {
        #if os(iOS)
        statusBarHidden()
        #else
        self
        #endif
    }
}
