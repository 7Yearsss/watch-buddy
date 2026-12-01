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

/// Rarity up (docs/design/07 §3): the old stars are already lit, a pause, then the new one flares in with a white
/// flash and fireworks; the pet shines. Only ever up, never a take-back. Tap to close once it has landed.
struct RarityCeremony: View {
    let pet: PetFigure.Look
    let from: Int
    let to: Int
    var size: CGFloat = 170
    let done: () -> Void

    @State private var lit = 0
    @State private var flash = 0.0
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.2, green: 0.2, blue: 0.35), Color(red: 0.04, green: 0.05, blue: 0.1)], center: .init(x: 0.5, y: 0.42), startRadius: 10, endRadius: 520)
                .ignoresSafeArea()
            if landed { Fireworks().ignoresSafeArea().transition(.opacity) }
            VStack(spacing: 30) {
                PetFigure(look: pet, size: size, action: landed ? .happy : .idle)
                    .shimmer(landed, period: 1.4)
                HStack(spacing: 10) {
                    ForEach(0..<max(1, to), id: \.self) { i in
                        Image(systemName: "star.fill")
                            .font(.largeTitle)
                            .foregroundStyle(i < lit ? Color.yellow : Color.white.opacity(0.15))
                            .scaleEffect(i < lit ? (i >= from ? 1.15 : 1) : 0.7)
                            .shadow(color: .white.opacity(i < lit && i >= from ? 1 : 0), radius: 12)
                    }
                }
            }
            Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onTapGesture { if landed { done() } }
        .sensoryFeedback(.impact(weight: .light), trigger: lit)
        .sensoryFeedback(.success, trigger: landed)
        .sound(.star, trigger: lit, volume: 0.45)
        .sound(.win, trigger: landed)
        .hidingStatusBar()
        .task {
            if reduceMotion { lit = to; landed = true; return }
            for i in 1...max(1, from) {
                try? await Task.sleep(for: .seconds(0.25))
                withAnimation(.spring(duration: 0.3, bounce: 0.4)) { lit = i }
            }
            try? await Task.sleep(for: .seconds(1.0)) // the beat before the new star
            for i in (from + 1)...max(from + 1, to) {
                withAnimation(.easeOut(duration: 0.1)) { flash = 0.9 }
                withAnimation(.spring(duration: 0.45, bounce: 0.55)) { lit = i }
                withAnimation(.easeOut(duration: 0.7).delay(0.1)) { flash = 0 }
                try? await Task.sleep(for: .seconds(0.6))
            }
            withAnimation(.smooth) { landed = true }
        }
    }
}
