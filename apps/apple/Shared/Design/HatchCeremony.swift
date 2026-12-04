import SwiftUI

/// Hatching (docs/design/07 §3, 孵化): the egg wobbles three times, each sooner than the last; a white flash; the pet's
/// shadow; colour floods in with a hop and confetti; then its stars light one by one (white light, more for rarer).
/// About six seconds; tap to skip to the end. With Reduce Motion it goes straight to the pet.
struct HatchCeremony: View {
    let egg: String
    let pet: PetFigure.Look
    var stars = 1
    var size: CGFloat = 170
    let done: () -> Void

    enum Step: Int, Comparable {
        case wobble, flash, shadow, colour, stars
        static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }

    @State private var step = Step.wobble
    @State private var wobble = 0
    @State private var flash = 0.0
    @State private var hop = false
    @State private var lit = 0
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.clear
            if step >= .colour { ConfettiBurst(trigger: burst).ignoresSafeArea() }
            VStack(spacing: 26) {
                ZStack {
                    if step < .flash {
                        PetFigure(look: .egg(egg), size: size)
                            .keyframeAnimator(initialValue: 0.0, trigger: wobble) { content, angle in
                                content.rotationEffect(.degrees(angle), anchor: .bottom)
                            } keyframes: { _ in
                                KeyframeTrack {
                                    SpringKeyframe(-9, duration: 0.09)
                                    SpringKeyframe(9, duration: 0.12)
                                    SpringKeyframe(-5, duration: 0.1)
                                    SpringKeyframe(0, duration: 0.18, spring: .bouncy)
                                }
                            }
                            .transition(.scale(scale: 1.15).combined(with: .opacity))
                    } else {
                        PetFigure(look: pet, size: size, action: step >= .colour ? .happy : .idle)
                            .colorMultiply(step == .shadow ? .black : .white)
                            .opacity(step == .shadow ? 0.85 : 1)
                            .offset(y: hop ? -size * 0.12 : 0)
                            .transition(.opacity)
                    }
                }
                .frame(height: size * 1.2)
                HStack(spacing: 8) {
                    ForEach(0..<max(1, stars), id: \.self) { i in
                        Image(systemName: "star.fill")
                            .font(.title2)
                            .foregroundStyle(i < lit ? Color.yellow : Color.primary.opacity(0.12))
                            .scaleEffect(i < lit ? 1 : 0.6)
                            .shadow(color: .white.opacity(i < lit ? 0.9 : 0), radius: 8)
                    }
                }
                .opacity(step == .stars ? 1 : 0)
            }
            Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onTapGesture { step == .stars && lit >= stars ? done() : finish() }
        .sensoryFeedback(.impact(weight: .light), trigger: wobble)
        .sensoryFeedback(.success, trigger: step == .colour)
        .sensoryFeedback(.impact(weight: .medium), trigger: lit)
        .sound(.crack, trigger: step == .flash)
        .sound(.reveal, trigger: step == .colour)
        .sound(.star, trigger: lit, volume: 0.45)
        .task { await play() }
        .accessibilityElement()
        .accessibilityLabel(Text("孵化"))
    }

    private func play() async {
        if reduceMotion { finish(); return }
        // Three wobbles, each sooner than the last.
        for gap in [0.9, 0.6, 0.35] {
            try? await Task.sleep(for: .seconds(gap))
            wobble += 1
        }
        try? await Task.sleep(for: .seconds(0.55))
        guard step < .flash else { return }
        withAnimation(.easeOut(duration: 0.12)) { flash = 1; step = .flash }
        try? await Task.sleep(for: .seconds(0.15))
        withAnimation(.easeOut(duration: 0.6)) { flash = 0; step = .shadow }
        try? await Task.sleep(for: .seconds(0.7))
        guard step < .colour else { return }
        colour()
        try? await Task.sleep(for: .seconds(0.8))
        withAnimation(.smooth) { step = .stars }
        for i in 1...max(1, stars) {
            try? await Task.sleep(for: .seconds(0.35))
            withAnimation(.spring(duration: 0.35, bounce: 0.5)) { lit = i }
        }
        try? await Task.sleep(for: .seconds(1.2))
        done()
    }

    private func colour() {
        withAnimation(.smooth(duration: 0.5)) { step = .colour }
        burst += 1
        withAnimation(.spring(duration: 0.28, bounce: 0.5)) { hop = true }
        Task {
            try? await Task.sleep(for: .milliseconds(280))
            withAnimation(.spring(duration: 0.4, bounce: 0.4)) { hop = false }
        }
    }

    private func finish() {
        flash = 0
        colour()
        withAnimation(.smooth) { step = .stars; lit = stars }
    }
}

/// Rarity up (docs/design/07 §3): the stars it already had take their places, a beat, then each new star flies in
/// from above, spinning, and slots into its empty place with a knock, a spark and a flash; once the last lands, the
/// pet shines under fireworks. Only ever up, never a take-back. About three seconds; tap to skip, tap again to close.
struct RarityCeremony: View {
    let pet: PetFigure.Look
    let from: Int
    let to: Int
    var size: CGFloat = 170
    let done: () -> Void

    /// Stars sent to their places (the new ones are still in flight until `seated` catches up).
    @State private var lit = 0
    /// Stars that have arrived.
    @State private var seated = 0
    @State private var flash = 0.0
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var total: Int { max(1, to) }
    private var old: Int { min(max(0, from), total) }

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.2, green: 0.2, blue: 0.35), Color(red: 0.04, green: 0.05, blue: 0.1)], center: .init(x: 0.5, y: 0.42), startRadius: 10, endRadius: 520)
                .ignoresSafeArea()
            if landed { Fireworks().ignoresSafeArea().transition(.opacity) }
            VStack(spacing: 30) {
                PetFigure(look: pet, size: size, action: landed ? .happy : .idle)
                    .shimmer(landed, period: 1.4)
                HStack(spacing: 10) {
                    ForEach(0..<total, id: \.self) { i in
                        slot(i)
                    }
                }
            }
            Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onTapGesture { landed ? done() : finish() }
        // The old stars tick in lightly; each new one lands with a heavy knock.
        .sensoryFeedback(trigger: seated) { [old = self.old] _, n in
            guard n > 0 else { return nil }
            return n > old ? .impact(weight: .heavy, intensity: 1) : .impact(weight: .light, intensity: 0.5)
        }
        .sensoryFeedback(.success, trigger: landed)
        .sound(.star, trigger: seated, volume: 0.45)
        .sound(.win, trigger: landed)
        .hidingStatusBar()
        .task { await play() }
    }

    /// One place in the row: an empty socket, the star itself (flying in from above if it's new), and a spark
    /// where a new one lands.
    private func slot(_ i: Int) -> some View {
        let isNew = i >= old
        let sent = i < lit
        let arrived = i < seated
        // New stars wait above the screen, big and turned, a little to the side they'll come in from.
        let side = CGFloat(i) - CGFloat(total - 1) / 2
        return ZStack {
            Image(systemName: "star.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.white.opacity(0.12))
            Image(systemName: "star.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.yellow)
                .shadow(color: .white.opacity(isNew && arrived ? 1 : 0), radius: 12)
                .scaleEffect(sent ? (isNew && arrived ? 1.15 : 1) : (isNew ? 2.6 : 0.5))
                .rotationEffect(.degrees(sent || !isNew ? 0 : -200))
                .offset(sent || !isNew ? .zero : CGSize(width: side * 70, height: -size * 2.2))
                .opacity(sent ? 1 : 0)
        }
        .overlay {
            // Outside the layout, so the spark can spread past the row without pushing the stars apart.
            if isNew && arrived {
                Particles(style: .sparkles([.white, .yellow]))
                    .frame(width: 220, height: 220)
            }
        }
    }

    /// Sleeps, then says whether the ceremony should go on (not skipped, not closed).
    private func wait(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled && !landed
    }

    private func play() async {
        if reduceMotion { lit = total; seated = total; landed = true; return }
        for i in stride(from: 1, through: old, by: 1) {
            guard await wait(0.16) else { return }
            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { lit = i; seated = i }
        }
        guard await wait(0.6) else { return } // the beat before the new stars
        for i in stride(from: old + 1, through: total, by: 1) {
            withAnimation(.spring(duration: 0.55, bounce: 0.3)) { lit = i }
            guard await wait(0.4) else { return } // in flight
            withAnimation(.easeOut(duration: 0.08)) { flash = 0.5 }
            withAnimation(.spring(duration: 0.3, bounce: 0.5)) { seated = i }
            guard await wait(0.08) else { flash = 0; return }
            withAnimation(.easeOut(duration: 0.5)) { flash = 0 }
            guard await wait(0.3) else { return }
        }
        withAnimation(.smooth) { landed = true }
    }

    private func finish() {
        flash = 0
        withAnimation(.smooth) { lit = total; seated = total; landed = true }
    }
}
