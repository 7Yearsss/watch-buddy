import Pow
import PulselingKit
import SwiftUI

/// 小队 (合作 Boss): this week's big boss with the squad's HP bar, the members (a ring if they've been in today), three
/// slots that fill with friends, your own hits as seven bars, and the chest when it's beaten. Nobody is ranked: only
/// your own numbers are shown. Invites waiting for you sit above it.
struct SquadCard: View {
    @Bindable var model: AppModel
    let squad: SquadView
    let friends: [Friend]
    @State private var shownHP = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "小队")
            ForEach(squad.invites, id: \.squadId) { inv in
                HStack(spacing: 12) {
                    PetFigure(look: .pet(starter: inv.starter, stage: inv.stage, variant: inv.variant, shiny: false), size: 44)
                    Text(inv.fromName).font(.headline)
                    Image(systemName: "person.2.fill").foregroundStyle(Palette.muted)
                    Spacer()
                    Button { Task { await model.declineSquad(inv.squadId) } } label: {
                        Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain).foregroundStyle(Palette.muted).background(Palette.chip, in: .circle)
                    .accessibilityLabel(Text("不了"))
                    Button { Task { await model.joinSquad(inv.squadId) } } label: {
                        Image(systemName: "checkmark").font(.headline).frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain).foregroundStyle(.white).background(Palette.good.gradient, in: .circle)
                    .accessibilityLabel(Text("加入"))
                }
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
    }

    private var boss: some View {
        let s = squad.squad!
        let left = 1 - Double(s.damage) / Double(max(1, s.hp))
        return VStack(spacing: 14) {
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Palette.type(s.bossType).opacity(0.55), Palette.type(s.bossType).opacity(0.12)], startPoint: .top, endPoint: .bottom)
                    .clipShape(.rect(cornerRadius: 20, style: .continuous))
                PetFigure(look: .wild(id: s.bossSpecies, caught: true), size: 150)
                    .scaleEffect(x: -1)
                    .saturation(s.cleared ? 0 : 1)
                    .opacity(s.cleared ? 0.45 : 1)
                    .conditionalEffect(.repeat(.glow(color: Palette.type(s.bossType), radius: 26), every: 2.4), condition: !s.cleared)
                    .padding(.bottom, 26)
                VStack(spacing: 6) {
                    HStack {
                        Text(s.bossName).font(.headline.weight(.heavy))
                        Spacer()
                        Text("\(s.hp - s.damage)").font(.subheadline.weight(.bold).monospacedDigit()).contentTransition(.numericText())
                    }
                    ProgressBar(value: shownHP, color: Color(red: 1, green: 0.42, blue: 0.38), height: 10)
                }
                .padding(14)
            }
            .frame(height: 230)

            slots(
                s.members.map { Slot(id: $0.id, look: .pet(starter: $0.starter, stage: $0.stage, variant: $0.variant, shiny: false), topper: $0.topper, inToday: $0.inToday, me: $0.me, pending: false) }
                    + s.pending.map { Slot(id: $0.id, look: .pet(starter: $0.starter, stage: $0.stage, variant: $0.variant, shiny: false), inToday: false, me: false, pending: true) }
            )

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
                Button { Task { await model.claimSquad() } } label: {
                    Image(systemName: s.claimed ? "flag.checkered" : "gift.fill")
                        .font(.title2.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentTransition(.symbolEffect(.replace))
                }
                .primaryButton()
                .tint(Color(red: 0.96, green: 0.72, blue: 0.25))
                .disabled(s.claimed || model.busy == "squad-claim")
                .changeEffect(.spray(origin: .center) { Image(systemName: "star.fill").foregroundStyle(.yellow) }, value: s.claimed)
                .sound(.chest, trigger: s.claimed)
                .accessibilityLabel(s.claimed ? Text("已领取") : Text("领取"))
            }
        }
        .surface(padding: 12)
        .contextMenu {
            Button("离开小队", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { Task { await model.leaveSquad() } }
        }
        .onAppear { withAnimation(.smooth(duration: 1.1).delay(0.2)) { shownHP = left } }
        .onChange(of: s.damage) { withAnimation(.smooth(duration: 0.8)) { shownHP = left } }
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
    /// with a friend.
    private func slots(_ filled: [Slot]) -> some View {
        let taken = Set(filled.map(\.id))
        let free = friends.filter { !taken.contains($0.id) }
        return HStack(spacing: 14) {
            ForEach(filled) { m in
                PetFigure(look: m.look, size: 52)
                    .topper(m.topper, size: 52)
                    .frame(width: 64, height: 64)
                    .background(Palette.chip, in: .circle)
                    .opacity(m.pending ? 0.45 : 1)
                    .overlay(Circle().stroke(m.inToday ? Palette.good : .clear, lineWidth: 3))
                    .overlay(alignment: .bottomTrailing) {
                        if m.me { Circle().fill(Palette.accent).frame(width: 12, height: 12).overlay(Circle().stroke(Palette.card, lineWidth: 2)) }
                        if m.pending { Image(systemName: "hourglass").font(.caption.weight(.bold)).foregroundStyle(Palette.muted) }
                    }
                    .transition(.movingParts.pop(Palette.good))
            }
            ForEach(0..<max(0, 3 - filled.count), id: \.self) { _ in
                Menu {
                    ForEach(free, id: \.id) { f in
                        Button(f.name) { Task { await model.inviteToSquad(f.id) } }
                    }
                } label: {
                    Image(systemName: "plus").font(.title3.weight(.bold))
                        .frame(width: 64, height: 64)
                        .foregroundStyle(Palette.muted)
                        .overlay(Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).foregroundStyle(Palette.faint))
                }
                .disabled(free.isEmpty)
                .accessibilityLabel(Text("邀请"))
            }
            Spacer(minLength: 0)
        }
    }
}
