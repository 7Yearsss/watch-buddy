import SwiftUI

/// Capture (docs/design/07 §3): the wild one floats in its own colour, a ball flies up beneath it and pops open, the
/// monster turns to light and is drawn inside, the lid snaps shut; the ball wobbles three times, a knock in the hand
/// each time and its button glowing brighter, then clicks shut in a spray of stars and the name arrives. About four
/// seconds; tap to skip to the click, tap again to close. With Reduce Motion it shows the shut ball and the name.
struct CaptureCeremony: View {
    let wildID: String
    let name: String
    let badge: String
    let tint: Color
    var size: CGFloat = 170
    let done: () -> Void

    enum Step: Int, Comparable {
        case arrive, open, shut, clicked
        static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    @State private var step = Step.arrive
    @State private var ballIn = false
    /// 0 shut, 1 open.
    @State private var lid = 0.0
    /// The monster turning to light before it's drawn in.
    @State private var whiten = 0.0
    @State private var pulled = false
    @State private var wobble = 0
    @State private var glow = 0.0
    @State private var flash = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ballSize: CGFloat { size * 0.62 }
    private var ballY: CGFloat { size * 0.5 }
    private var monsterY: CGFloat { -size * 0.35 }

    /// Stars thrown up out of the ball when it clicks.
    private static let stars = Particles.Style(
        shape: .star, count: 16, colors: [Color(red: 1, green: 0.85, blue: 0.4), .white],
        speed: 140...280, angle: -160 ... -20, gravity: 320, life: 0.8...1.3, size: 7...13, spin: 4
    )

    var body: some View {
        ZStack {
            LinearGradient(colors: [tint, tint.mix(with: .black, by: 0.6)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 22) {
                stage
                VStack(spacing: 6) {
                    Text(badge).font(.caption.weight(.heavy)).padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.white.opacity(0.2), in: .capsule)
                    Text(name).font(.largeTitle.weight(.black))
                }
                .foregroundStyle(.white)
                .opacity(step == .clicked ? 1 : 0)
                .scaleEffect(step == .clicked ? 1 : 0.8)
                .offset(y: step == .clicked ? 0 : 10)
            }
            Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onTapGesture { step == .clicked ? done() : settle() }
        .sensoryFeedback(trigger: step) { _, s in
            switch s {
            case .open: return .impact(flexibility: .soft, intensity: 0.6)
            case .shut: return .impact(weight: .medium, intensity: 0.8)
            case .clicked: return .success
            case .arrive: return nil
            }
        }
        // Each wobble knocks a little harder.
        .sensoryFeedback(trigger: wobble) { _, n in
            n > 0 ? .impact(flexibility: .rigid, intensity: min(1, 0.45 + 0.2 * Double(n))) : nil
        }
        .sound(.tap, trigger: wobble, volume: 0.35)
        .sound(.star, trigger: step == .clicked)
        .task { await play() }
        .hidingStatusBar()
    }

    private var stage: some View {
        ZStack {
            Rays(color: .white)
                .frame(width: size * 2.4, height: size * 2.4)
                .scaleEffect(step == .clicked ? 1 : 0.4)
                .opacity(step == .clicked ? 0.8 : 0)
                .offset(y: ballY)
            monster
            if step == .open {
                Particles(style: .gather(.white))
                    .frame(width: size * 1.6, height: size * 1.6)
                    .offset(y: ballY)
                    .transition(.opacity)
            }
            Ellipse().fill(.black.opacity(0.22))
                .frame(width: ballSize * 0.8, height: ballSize * 0.16)
                .offset(y: ballY + ballSize * 0.56)
                .opacity(ballIn ? 1 : 0)
            CeremonyBall(color: tint, lid: lid, glow: glow, diameter: ballSize)
                .keyframeAnimator(initialValue: 0.0, trigger: wobble) { content, angle in
                    content.rotationEffect(.degrees(angle), anchor: .bottom)
                } keyframes: { _ in
                    KeyframeTrack {
                        SpringKeyframe(-16, duration: 0.12)
                        SpringKeyframe(14, duration: 0.16)
                        SpringKeyframe(-6, duration: 0.12)
                        SpringKeyframe(0, duration: 0.2, spring: .bouncy)
                    }
                }
                .rotationEffect(.degrees(ballIn ? 0 : -540))
                .offset(y: ballIn ? ballY : size * 3)
            if step == .clicked {
                Particles(style: Self.stars)
                    .frame(width: size * 2.4, height: size * 2.4)
                    .offset(y: ballY)
            }
        }
        .frame(height: size * 1.9)
    }

    /// The wild one in colour, with a white copy on top that fades in as it turns to light.
    private var monster: some View {
        let figure = PetFigure(look: .wild(id: wildID, caught: true), size: size)
        return ZStack {
            figure
            figure.colorMultiply(.black).colorInvert().opacity(whiten)
        }
        .shadow(color: .white.opacity(whiten * 0.8), radius: 16 * whiten)
        .scaleEffect(pulled ? 0.05 : 1)
        .offset(y: pulled ? ballY : monsterY)
        .opacity(pulled ? 0 : 1)
        .accessibilityHidden(true)
    }

    /// Sleeps, then says whether the ceremony should go on (not skipped, not closed).
    private func wait(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled && step < .clicked
    }

    private func play() async {
        if reduceMotion { settle(); return }
        guard await wait(0.25) else { return }
        withAnimation(.spring(duration: 0.6, bounce: 0.25)) { ballIn = true }
        guard await wait(0.7) else { return }
        // It pops open, the monster turns to light and is pulled inside.
        withAnimation(.spring(duration: 0.3, bounce: 0.4)) { lid = 1; step = .open }
        withAnimation(.easeOut(duration: 0.25)) { whiten = 1 }
        guard await wait(0.3) else { return }
        withAnimation(.easeIn(duration: 0.4)) { pulled = true }
        guard await wait(0.42) else { return }
        withAnimation(.spring(duration: 0.22, bounce: 0.2)) { lid = 0; step = .shut }
        guard await wait(0.5) else { return }
        // Three wobbles, the button glowing a little brighter each time.
        for k in 1...3 {
            wobble = k
            withAnimation(.easeOut(duration: 0.12)) { glow = 0.4 + 0.2 * Double(k) }
            guard await wait(0.22) else { return }
            withAnimation(.easeIn(duration: 0.3)) { glow = 0.1 }
            guard await wait(0.43) else { return }
        }
        click()
    }

    private func click() {
        withAnimation(.easeOut(duration: 0.08)) { flash = 0.7; glow = 1 }
        withAnimation(.spring(duration: 0.5, bounce: 0.35)) { step = .clicked }
        Task {
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(.easeOut(duration: 0.6)) { flash = 0; glow = 0 }
        }
    }

    /// Straight to the end: the ball shut with the monster inside, the name showing.
    private func settle() {
        guard step < .clicked else { return }
        if reduceMotion {
            ballIn = true; lid = 0; whiten = 1; pulled = true; step = .clicked
            return
        }
        withAnimation(.smooth(duration: 0.35)) { ballIn = true; lid = 0; whiten = 1; pulled = true }
        click()
    }
}

/// The capture ball, big: the lid in the monster's colour hinged at the back, a band and a button that can glow.
private struct CeremonyBall: View {
    let color: Color
    /// 0 shut, 1 open.
    let lid: Double
    let glow: Double
    let diameter: CGFloat
    private let ink = Color(white: 0.12)
    private let shell = Color(white: 0.96)

    var body: some View {
        let line = diameter * 0.05
        ZStack {
            HalfDisc(top: false).fill(shell)
            HalfDisc(top: false).stroke(ink, lineWidth: line)
            ZStack {
                HalfDisc(top: true).fill(color.mix(with: .white, by: 0.1))
                HalfDisc(top: true).stroke(ink, lineWidth: line)
            }
            .rotationEffect(.degrees(-70 * lid), anchor: .leading)
            Rectangle().fill(ink).frame(height: line * 1.4).opacity(1 - lid)
            Circle().fill(shell)
                .overlay { Circle().fill(color.mix(with: .white, by: 0.6)).padding(line * 1.4).opacity(glow) }
                .overlay { Circle().stroke(ink, lineWidth: line) }
                .frame(width: diameter * 0.28, height: diameter * 0.28)
                .shadow(color: .white.opacity(glow), radius: 10 * glow)
                .opacity(1 - lid)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// Half a disc, closed along its flat edge: the top half (the lid) or the bottom.
private struct HalfDisc: Shape {
    let top: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        p.addArc(center: c, radius: r, startAngle: .degrees(top ? 180 : 0), endAngle: .degrees(top ? 360 : 180), clockwise: false)
        p.closeSubpath()
        return p
    }
}
