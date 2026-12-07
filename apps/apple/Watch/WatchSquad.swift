import PulselingKit
import SwiftUI
import WatchKit

/// The squad's big boss on the wrist, like the phone's arena: the squad's pets lined up facing the boss (bobbing when
/// they've been in today, napping when not; yours stands on your colour), one shared HP bar that drains to where the
/// squad has got it (your own share tinted in it), and your own hits this week as seven small bars. Opening the page
/// the bar drains and the boss flinches with a tap on the wrist; once it's beaten it topples grey, the pets jump and
/// the chest bounces (taken on the phone). Reduce Motion lands it all at once; Always On keeps it still and dim.
struct WatchSquadPage: View {
    let squad: SquadView
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed
    /// Bumps when a hit lands while you look (the opening drain, or the damage going up): flinch, sparks, a tap.
    @State private var hits = 0
    /// Bumps when the boss is found beaten or falls: everyone jumps.
    @State private var party = 0
    /// The beaten boss has toppled over.
    @State private var fallen = false
    @State private var played = false

    var body: some View {
        if let s = squad.squad {
            let left = 1 - Double(s.damage) / Double(max(1, s.hp))
            let mine = Double(min(s.mine.reduce(0, +), s.damage)) / Double(max(1, s.hp))
            VStack(spacing: 6) {
                ZStack(alignment: .bottom) {
                    lineup
                        .frame(maxWidth: .infinity, alignment: .leading)
                    foe
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(height: 68)
                HStack(spacing: 6) {
                    SquadBar(left: left, mine: mine)
                    Text(verbatim: "\(max(0, s.hp - s.damage))")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .contentTransition(.numericText(value: Double(max(0, s.hp - s.damage))))
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(dimmed ? 0.6 : 1)
                }
                HStack(alignment: .bottom, spacing: 4) {
                    let top = Double(max(1, s.mine.max() ?? 1))
                    ForEach(Array(s.mine.enumerated()), id: \.offset) { _, hit in
                        Capsule().fill(hit > 0 ? Palette.accent : .white.opacity(0.15))
                            .frame(width: 6, height: max(3, 16 * Double(hit) / top))
                    }
                }
                .frame(height: 16)
                .opacity(dimmed ? 0.6 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(s.mine.reduce(0, +))"))
            }
            .padding(.horizontal, 8)
            .navigationTitle(Text(s.bossName))
            .containerBackground(Palette.type(s.bossType).opacity(0.3).gradient, for: .tabView)
            .animation(.smooth(duration: 0.4), value: dimmed)
            .task { await open(cleared: s.cleared, damage: s.damage) }
            .onChange(of: s.damage) { old, new in
                guard new > old else { return }
                hits += 1
                WKInterfaceDevice.current().play(.click)
            }
            .onChange(of: s.cleared) { old, new in if new && !old { fall() } }
        }
    }

    /// The squad's pets side by side, facing the boss: each bobs on its own beat when it's been in today and naps when
    /// not; yours stands on a spot of your colour; when the boss falls they jump one after another.
    private var lineup: some View {
        let s = squad.squad!
        return HStack(alignment: .bottom, spacing: -6) {
            ForEach(Array(s.members.enumerated()), id: \.element.id) { i, m in
                let awake = m.inToday
                let bob = awake && !reduceMotion && !dimmed
                let jump = !reduceMotion
                VStack(spacing: -3) {
                    PetFigure(look: .pet(starter: m.starter, stage: m.stage, variant: m.form ?? m.variant, shiny: false), size: 34, action: s.cleared ? .happy : awake ? .idle : .sleep)
                        .topper(m.topper, size: 34, drop: 0.3)
                        .opacity(awake || s.cleared ? 1 : 0.65)
                        .phaseAnimator([0.0, -3.0]) { [bob] content, y in
                            content.offset(y: bob ? y : 0)
                        } animation: { _ in .easeInOut(duration: 0.8 + Double(i) * 0.14) }
                        .keyframeAnimator(initialValue: 0.0, trigger: party) { [jump] content, y in
                            content.offset(y: jump ? y : 0)
                        } keyframes: { _ in
                            LinearKeyframe(0, duration: 0.12 + Double(i) * 0.09)
                            SpringKeyframe(-16, duration: 0.16)
                            SpringKeyframe(0, duration: 0.26)
                            SpringKeyframe(-7, duration: 0.12)
                            SpringKeyframe(0, duration: 0.24)
                        }
                    Ellipse()
                        .fill(m.me ? Palette.accent.opacity(dimmed ? 0.3 : 0.7) : .black.opacity(0.2))
                        .frame(width: 24, height: 5)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: s.members.map(\.name).joined(separator: ", ")))
    }

    /// The boss, facing the squad: it flinches and throws sparks when a hit lands, and keels over grey when beaten,
    /// the chest bouncing where it stood.
    private var foe: some View {
        let s = squad.squad!
        let tint = Palette.type(s.bossType)
        let down = s.cleared && (fallen || reduceMotion || dimmed)
        return ZStack(alignment: .bottom) {
            PetFigure(look: .wild(id: s.bossSpecies, caught: true), size: 60)
                .scaleEffect(x: -1)
                .shadow(color: tint.opacity(s.cleared || dimmed ? 0 : 0.9), radius: 8)
                .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : hits) { content, x in
                    content.offset(x: x)
                } keyframes: { _ in
                    SpringKeyframe(7, duration: 0.07)
                    SpringKeyframe(-4, duration: 0.09)
                    SpringKeyframe(0, duration: 0.2)
                }
                .overlay { if !dimmed { HitSparks(trigger: hits).frame(width: 90, height: 90) } }
                .saturation(down ? 0 : 1)
                .opacity(down ? 0.45 : 1)
                .rotationEffect(.degrees(down && !reduceMotion ? 14 : 0), anchor: .bottom)
                .scaleEffect(down ? 0.88 : 1, anchor: .bottom)
            if down {
                Image(systemName: "gift.fill").font(.title3).foregroundStyle(.yellow)
                    .symbolEffect(.bounce, options: .repeating.speed(0.5))
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .accessibilityHidden(true)
    }

    /// Opening the page (once): a beat, then the squad's damage lands on the boss; a beaten boss then topples.
    private func open(cleared: Bool, damage: Int) async {
        guard !played else { return }
        played = true
        if reduceMotion || dimmed {
            fallen = cleared
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        if damage > 0 {
            hits += 1
            WKInterfaceDevice.current().play(.click)
        }
        if cleared {
            try? await Task.sleep(for: .milliseconds(650))
            fall()
        }
    }

    /// The boss falls: it topples grey, the chest pops up, everyone jumps.
    private func fall() {
        withAnimation(.spring(duration: 0.6, bounce: 0.25)) { fallen = true }
        party += 1
        WKInterfaceDevice.current().play(.success)
    }
}

/// The squad's one shared HP bar, the watch's cut of the phone's: what's left is red; a hit drains it at once and a
/// pale trail follows a beat later, so you see how big the bite was; your own share sits just past the red in your
/// colour. Opening the page it drains from full to where the squad has got it.
private struct SquadBar: View {
    /// Fraction of HP left, 0...1.
    let left: Double
    /// Your own damage as a fraction of the boss's full HP.
    let mine: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var shown = 1.0
    @State private var trail = 1.0

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(.white.opacity(0.18))
            Rectangle().fill(Palette.accent.opacity(0.8))
                .scaleEffect(x: max(0.001, min(1, shown + mine)), y: 1, anchor: .leading)
            Rectangle().fill(.white.opacity(0.85))
                .scaleEffect(x: max(0.001, min(1, trail)), y: 1, anchor: .leading)
            Rectangle().fill(Color(red: 1, green: 0.42, blue: 0.38))
                .scaleEffect(x: max(0.001, min(1, shown)), y: 1, anchor: .leading)
        }
        .frame(height: 7)
        .clipShape(.capsule)
        .opacity(dimmed ? 0.6 : 1)
        .accessibilityHidden(true)
        .onAppear { drain(first: true) }
        .onChange(of: left) { drain(first: false) }
    }

    private func drain(first: Bool) {
        if reduceMotion || dimmed {
            shown = left
            trail = left
            return
        }
        withAnimation(.smooth(duration: first ? 0.9 : 0.4).delay(first ? 0.35 : 0)) { shown = left }
        withAnimation(.smooth(duration: 0.6).delay(first ? 0.9 : 0.45)) { trail = left }
    }
}
