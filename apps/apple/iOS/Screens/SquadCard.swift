import Pow
import PulselingKit
import SwiftUI

/// 小队 (合作 Boss): this week's big boss in an arena, the squad's pets lined up facing it (bobbing when they've been in
/// today, asleep when not), one big shared HP bar (your own share of the damage tinted in it), slots that fill with
/// friends, your own hits as seven bars, and the chest when it's beaten. Nobody is ranked: only your own numbers are
/// shown. Invites waiting for you sit above it, the inviter's pet hopping to get your attention.
struct SquadCard: View {
    @Bindable var model: AppModel
    let squad: SquadView
    let friends: [Friend]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Bumps each time the squad's damage goes up while you watch: the boss flinches, sparks fly, a tap in the hand.
    @State private var hits = 0
    /// Bumps when the boss falls (or is found fallen with the chest still shut): everyone jumps, confetti.
    @State private var party = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "小队")
            ForEach(squad.invites, id: \.squadId) { inv in
                HStack(spacing: 12) {
                    PetFigure(look: .pet(starter: inv.starter, stage: inv.stage, variant: inv.form ?? inv.variant, shiny: false), size: 52)
                        .conditionalEffect(.repeat(.jump(height: 10), every: 3.2), condition: !reduceMotion)
                        .frame(width: 60, height: 60)
                        .background(Palette.type(inv.starter).opacity(0.16), in: .circle)
                    Text(inv.fromName).font(.headline).lineLimit(1)
                    PixelIcon(name: "Invite", size: 22)
                    Spacer(minLength: 4)
                    inviteButton(squadID: inv.squadId, join: false)
                    inviteButton(squadID: inv.squadId, join: true)
                }
                .disabled(model.busy == "squad-join" || model.busy == "squad-decline")
                .surface(padding: 12)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
            if squad.squad != nil {
                boss
            } else {
                slots([])
                    .surface()
            }
        }
        .animation(Motion.slow, value: squad.squad?.members.count)
        .animation(Motion.slow, value: squad.invites.count)
        .sensoryFeedback(.success, trigger: squad.squad?.id) { old, new in old == nil && new != nil }
    }

    /// The decline (a cross) or join (a tick) button of an invite. Its own function so the body stays quick to type-check.
    private func inviteButton(squadID: String, join: Bool) -> some View {
        Button { Task { if join { await model.joinSquad(squadID) } else { await model.declineSquad(squadID) } } } label: {
            PixelGlyph(kind: join ? .check : .cross, color: join ? Color.white : Palette.muted, size: 16).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .background { Circle().fill(join ? AnyShapeStyle(Palette.good.gradient) : AnyShapeStyle(Tone.chip)) }
        .accessibilityLabel(join ? Text("加入") : Text("不了"))
    }

    /// The chest button once the boss is down: a gold coin until taken, then the charm.
    private func claimButton(claimed: Bool) -> some View {
        Button { Task { await model.claimSquad() } } label: {
            PixelIcon(name: claimed ? "Amulet" : "Money", size: 30)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .mainButton()
        .tint(Color(red: 0.96, green: 0.72, blue: 0.25))
        .disabled(claimed || model.busy == "squad-claim")
        .changeEffect(.spray(origin: .center) { PixelGlyph(kind: .star, color: ItemLook.gold, size: 16) }, value: claimed, isEnabled: claimed && !reduceMotion)
        .sound(.chest, trigger: claimed)
        .accessibilityLabel(claimed ? Text("已领取") : Text("领取"))
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }

    private var boss: some View {
        let s = squad.squad!
        let left = 1 - Double(s.damage) / Double(max(1, s.hp))
        let myShare = Double(min(s.mine.reduce(0, +), s.damage)) / Double(max(1, s.hp))
        let tint = Palette.type(s.bossType)
        return VStack(spacing: 14) {
            ZStack {
                LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.12)], startPoint: .top, endPoint: .bottom)
                    .clipShape(.rect(cornerRadius: 20, style: .continuous))
                VStack(spacing: 10) {
                    HStack {
                        Text(s.bossName).font(.headline.weight(.heavy)).lineLimit(1)
                        Spacer()
                        Text("\(max(0, s.hp - s.damage))").font(.subheadline.weight(.bold).monospacedDigit()).contentTransition(.numericText())
                    }
                    ZStack(alignment: .bottom) {
                        lineup
                            .frame(maxWidth: .infinity, alignment: .leading)
                        foe(tint: tint)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    BossBar(left: left, mine: myShare)
                }
                .padding(14)
                if party > 0 {
                    ConfettiBurst(trigger: party)
                        .clipShape(.rect(cornerRadius: 20, style: .continuous))
                }
            }
            .frame(height: 240)

            let filled: [Slot] = s.members.map { Slot(id: $0.id, look: .pet(starter: $0.starter, stage: $0.stage, variant: $0.form ?? $0.variant, shiny: false), topper: $0.topper, inToday: $0.inToday, me: $0.me, pending: false) }
                + s.pending.map { Slot(id: $0.id, look: .pet(starter: $0.starter, stage: $0.stage, variant: $0.form ?? $0.variant, shiny: false), inToday: false, me: false, pending: true) }
            // The members already stand in the arena; here only the invited and the empty seats.
            if filled.count < 3 || !s.pending.isEmpty {
                slots(filled, showMembers: false)
            }

            // Only your own hits, Monday to Sunday.
            HStack(alignment: .bottom, spacing: 6) {
                let top = Double(max(1, s.mine.max() ?? 1))
                ForEach(Array(s.mine.enumerated()), id: \.offset) { _, hit in
                    Capsule()
                        .fill(hit > 0 ? Palette.accent.gradient : Palette.chip.gradient)
                        .frame(width: 10, height: max(4, 34 * Double(hit) / top))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 34)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(s.mine.reduce(0, +))"))

            if s.cleared {
                claimButton(claimed: s.claimed)
            }
        }
        .animation(Motion.pop, value: s.cleared)
        .surface(padding: 12)
        .contextMenu {
            Button("离开小队", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { Task { await model.leaveSquad() } }
        }
        .onAppear { if s.cleared && !s.claimed && party == 0 { party += 1 } }
        .onChange(of: s.damage) { old, new in if new > old { hits += 1 } }
        .onChange(of: s.cleared) { old, new in if new && !old { party += 1 } }
        .sensoryFeedback(.impact(weight: .medium), trigger: hits)
        .sensoryFeedback(.success, trigger: party)
    }

    /// The squad's pets side by side, facing the boss: each bobs on its own beat when it's been in today and naps when
    /// not; when the boss falls they jump one after another.
    private var lineup: some View {
        let s = squad.squad!
        return HStack(alignment: .bottom, spacing: -8) {
            ForEach(Array(s.members.enumerated()), id: \.element.id) { i, m in
                let awake = m.inToday
                VStack(spacing: -4) {
                    PetFigure(look: .pet(starter: m.starter, stage: m.stage, variant: m.form ?? m.variant, shiny: false), size: 60, action: s.cleared ? .happy : awake ? .idle : .sleep)
                        .topper(m.topper, size: 60)
                        .opacity(awake || s.cleared ? 1 : 0.7)
                        .phaseAnimator([0.0, -4.0]) { [reduceMotion] content, y in
                            content.offset(y: awake && !reduceMotion ? y : 0)
                        } animation: { _ in .easeInOut(duration: 0.8 + Double(i) * 0.14) }
                        .keyframeAnimator(initialValue: 0.0, trigger: party) { [reduceMotion] content, y in
                            content.offset(y: reduceMotion ? 0 : y)
                        } keyframes: { _ in
                            LinearKeyframe(0, duration: 0.15 + Double(i) * 0.09)
                            SpringKeyframe(-30, duration: 0.18)
                            SpringKeyframe(0, duration: 0.3)
                            SpringKeyframe(-12, duration: 0.14)
                            SpringKeyframe(0, duration: 0.28)
                        }
                    Ellipse()
                        .fill(m.me ? Palette.accent.opacity(0.55) : .black.opacity(0.14))
                        .frame(width: 40, height: 7)
                }
                .transition(.movingParts.pop(Palette.good))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(s.members.map(\.name).joined(separator: ", ")))
    }

    /// The boss, facing the squad: it flinches and throws sparks when a hit lands, and keels over grey when beaten.
    private func foe(tint: Color) -> some View {
        let s = squad.squad!
        return PetFigure(look: .wild(id: s.bossSpecies, caught: true), size: 128)
            .scaleEffect(x: -1)
            .conditionalEffect(.repeat(.glow(color: tint, radius: 26), every: 2.4), condition: !s.cleared && !reduceMotion)
            .keyframeAnimator(initialValue: 0.0, trigger: hits) { [reduceMotion] content, x in
                content.offset(x: reduceMotion ? 0 : x)
            } keyframes: { _ in
                SpringKeyframe(10, duration: 0.07)
                SpringKeyframe(-6, duration: 0.09)
                SpringKeyframe(0, duration: 0.2)
            }
            .overlay { HitSparks(trigger: hits) }
            .saturation(s.cleared ? 0 : 1)
            .opacity(s.cleared ? 0.45 : 1)
            .rotationEffect(.degrees(s.cleared && !reduceMotion ? 14 : 0), anchor: .bottom)
            .scaleEffect(s.cleared ? 0.88 : 1, anchor: .bottom)
            .animation(.spring(duration: 0.6, bounce: 0.25), value: s.cleared)
    }

    private struct Slot: Identifiable {
        let id: String
        let look: PetFigure.Look
        var topper: String? = nil
        let inToday: Bool
        let me: Bool
        let pending: Bool
    }

    /// Three slots: members (a green ring when in today), the invited (faded, an hourglass), and empty ones you can fill
    /// with a friend. With `showMembers` off the members keep their seats but aren't drawn (they're in the arena).
    private func slots(_ filled: [Slot], showMembers: Bool = true) -> some View {
        let taken = Set(filled.map(\.id))
        let free = friends.filter { !taken.contains($0.id) }
        return HStack(spacing: 14) {
            ForEach(filled.filter { showMembers || $0.pending }) { m in
                PetFigure(look: m.look, size: 52)
                    .topper(m.topper, size: 52)
                    .frame(width: 64, height: 64)
                    .background(Tone.chip, in: .circle)
                    .opacity(m.pending ? 0.45 : 1)
                    .overlay(Circle().stroke(m.inToday ? Palette.good : .clear, lineWidth: 3))
                    .overlay(alignment: .bottomTrailing) {
                        if m.me { Circle().fill(Palette.accent).frame(width: 12, height: 12).overlay(Circle().stroke(Tone.card, lineWidth: 2)) }
                        if m.pending { PixelGlyph(kind: .question, color: Palette.muted, size: 12) }
                    }
                    .transition(.movingParts.pop(Palette.good))
            }
            ForEach(0..<max(0, 3 - filled.count), id: \.self) { _ in
                Menu {
                    ForEach(free, id: \.id) { f in
                        Button(f.name) { Task { await model.inviteToSquad(f.id) } }
                    }
                } label: {
                    PixelGlyph(kind: .plus, color: Palette.muted, size: 20)
                        .frame(width: 64, height: 64)
                        .foregroundStyle(Tone.muted)
                        .overlay(Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).foregroundStyle(Palette.faint))
                }
                .disabled(free.isEmpty)
                .accessibilityLabel(Text("邀请"))
            }
            Spacer(minLength: 0)
        }
    }
}

/// The squad's one big HP bar. What's left is red; a hit drains it at once and a pale trail follows a beat later, so
/// you see how big the bite was; the stretch you yourself knocked off sits just past the red in your colour.
private struct BossBar: View {
    /// Fraction of HP left, 0...1.
    let left: Double
    /// Your own damage as a fraction of the boss's full HP.
    let mine: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 1.0
    @State private var trail = 1.0

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(.black.opacity(0.22))
            Rectangle().fill(Palette.accent.opacity(0.75))
                .scaleEffect(x: max(0.001, min(1, shown + mine)), y: 1, anchor: .leading)
            Rectangle().fill(.white.opacity(0.85))
                .scaleEffect(x: max(0.001, min(1, trail)), y: 1, anchor: .leading)
            Rectangle().fill(LinearGradient(colors: [Color(red: 1, green: 0.5, blue: 0.42), Color(red: 0.9, green: 0.3, blue: 0.3)], startPoint: .top, endPoint: .bottom))
                .scaleEffect(x: max(0.001, min(1, shown)), y: 1, anchor: .leading)
        }
        .frame(height: 16)
        .clipShape(.capsule)
        .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
        .accessibilityHidden(true)
        .onAppear { drain(to: left, first: true) }
        .onChange(of: left) { drain(to: left, first: false) }
    }

    private func drain(to value: Double, first: Bool) {
        if reduceMotion {
            withAnimation(Motion.base) { shown = value; trail = value }
            return
        }
        withAnimation(.smooth(duration: first ? 1.1 : 0.4).delay(first ? 0.2 : 0)) { shown = value }
        withAnimation(.smooth(duration: 0.7).delay(first ? 0.9 : 0.45)) { trail = value }
    }
}
