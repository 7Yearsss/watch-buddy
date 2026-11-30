import Pow
import PulselingKit
import SwiftUI

/// 宠物: the pet large on its own sky, where it's heading (adult forms as a carousel you swipe through, each drawn in
/// its real sprite, a silhouette until its conditions are met), its stats and rarity.
struct PetScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var statsShown = false

    private var d: PetDisplay { view.display }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero
                evolution.padding(.horizontal, 16)
                if let battle = view.battle { lastBattle(battle).padding(.horizontal, 16) }
                stats.padding(.horizontal, 16)
                rarity.padding(.horizontal, 16)
            }
            .padding(.bottom, 32)
        }
        .background(Palette.bg)
        .ignoresSafeArea(.container, edges: .top)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.15)) { statsShown = true } }
    }

    private var hero: some View {
        ZStack(alignment: .bottom) {
            SkyMesh(type: d.starter.rawValue)
            Hill().fill(Palette.bg).frame(height: 90)
            VStack(spacing: 10) {
                LivePet(look: .init(d), size: 180)
                    .shimmer(d.shiny || d.rarityStars >= 3)
                    .background {
                        if d.evolution.ready { MagicRing().frame(width: 260, height: 260) }
                    }
                Text(title).font(.largeTitle.weight(.bold))
                HStack(spacing: 6) {
                    ForEach(Array(d.typeNames.enumerated()), id: \.offset) { i, name in
                        Pill(text: name, color: Palette.type(d.types[i]))
                    }
                    Pill(text: d.personalityName.localizedCapitalized)
                    if d.shiny { Pill(text: String(localized: "闪光"), color: .orange) }
                }
            }
            .padding(.bottom, 4)
        }
        .frame(height: 420)
    }

    private var title: String {
        if let variant = d.variantName, d.stage == .adult { return "\(d.stageName.localizedCapitalized) · \(variant)" }
        return d.stageName.localizedCapitalized
    }

    // MARK: Evolution

    @ViewBuilder
    private var evolution: some View {
        let e = d.evolution
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "进化", trailing: e.nextStageName.map { String(localized: "下一阶段：\($0.localizedCapitalized)") })
            if e.nextStage != nil {
                VStack(alignment: .leading, spacing: 8) {
                    ProgressBar(value: statsShown ? e.progress : 0, color: Palette.good, height: 10)
                    Text(note(ready: e.ready, barFull: e.barFull, days: e.daysInStage, minDays: e.minDays))
                        .font(.subheadline).foregroundStyle(Palette.muted)
                }
                .surface()
            } else {
                Text("已经是最终形态。").foregroundStyle(Palette.muted).surface()
            }
            if d.stage == .juvenile {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(e.options, id: \.variant) { option in
                            FormCard(
                                starter: d.starter.rawValue, variant: option.variant, name: option.name, met: option.met,
                                isTarget: e.target == option.variant, canEvolve: e.ready && option.met, busy: model.busy != nil
                            ) { aim in
                                Task { await model.setTarget(aim ? option.variant : nil) }
                            } evolve: {
                                Task { await model.evolve(option.variant) }
                            }
                            .containerRelativeFrame(.horizontal, count: 5, span: 3, spacing: 12)
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .scaleEffect(phase.isIdentity ? 1 : 0.9)
                                    .opacity(phase.isIdentity ? 1 : 0.55)
                                    .rotation3DEffect(.degrees(phase.value * -12), axis: (x: 0, y: 1, z: 0))
                            }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .padding(.horizontal, -16)
            }
        }
    }

    private func note(ready: Bool, barFull: Bool, days: Int, minDays: Int) -> String {
        if ready { return String(localized: "可以进化了") }
        if barFull { return String(localized: "进度满了，再陪它 \(max(0, minDays - days)) 天") }
        return String(localized: "已经 \(days) 天（最少 \(minDays) 天）")
    }

    // MARK: Stats

    private var stats: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "属性")
            VStack(spacing: 14) {
                ForEach(Array(d.stats.enumerated()), id: \.element.id) { i, stat in
                    HStack(spacing: 12) {
                        Text(stat.name).font(.subheadline.weight(.medium)).frame(width: 56, alignment: .leading)
                        ProgressBar(value: statsShown ? Double(stat.value) / 150 : 0, color: Palette.type(d.starter.rawValue), height: 10)
                            .animation(.smooth(duration: 0.9).delay(Double(i) * 0.06), value: statsShown)
                        Text("\(statsShown ? stat.value : 0)").font(.subheadline.weight(.semibold).monospacedDigit())
                            .contentTransition(.numericText(value: Double(statsShown ? stat.value : 0)))
                            .frame(width: 36, alignment: .trailing)
                    }
                }
                Text("状态加成 ×\(view.condition.formatted(.number.precision(.fractionLength(2))))，最近睡得好、动得多会更高，只加不减。")
                    .font(.caption).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .surface()
        }
    }

/// The last boss fight in one row; tap to replay it.
    private func lastBattle(_ b: BattleReplay) -> some View {
        Button { model.showBattle = true } label: {
            HStack(spacing: 14) {
                PetFigure(look: .wild(id: view.roster.first { $0.element == b.opponentType }?.id ?? "pebble", caught: true), size: 52)
                    .scaleEffect(x: -1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(b.opponentName).font(.subheadline.weight(.bold))
                    (b.won ? Text("赢了 · \(b.turns) 回合") : Text("差一点 · \(b.turns) 回合"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(b.won ? Palette.good : Palette.muted)
                }
                Spacer()
                Label("回放", systemImage: "play.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent)
            }
            .surface(padding: 14)
        }
        .buttonStyle(PressScale())
    }

    private var rarity: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "稀有度", trailing: d.rarityName.localizedCapitalized)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        Image(systemName: i < d.rarityStars ? "star.fill" : "star")
                            .font(.title3)
                            .foregroundStyle(i < d.rarityStars ? .yellow : Palette.faint)
                            .symbolEffect(.bounce, options: .nonRepeating, value: statsShown)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("\(d.rarityStars) 星"))
                Text("累计活跃 \(d.activeDays) 天。养成好习惯，进化时稀有度会升一档。").font(.caption).foregroundStyle(Palette.muted)
            }
            .surface()
        }
    }
}

/// One adult form in the carousel: its real sprite (a silhouette until met), name, and aim / evolve.
private struct FormCard: View {
    let starter: String
    let variant: String
    let name: String
    let met: Bool
    let isTarget: Bool
    let canEvolve: Bool
    let busy: Bool
    let setTarget: (Bool) -> Void
    let evolve: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            PetFigure(look: .pet(starter: starter, stage: "adult", variant: variant, shiny: false), size: 104, dim: !met)
                .padding(.top, 8)
            Text(name).font(.headline)
            Label(met ? LocalizedStringKey("已达标") : LocalizedStringKey("还没达标"), systemImage: met ? "checkmark.circle.fill" : "circle.dotted")
                .font(.caption.weight(.medium))
                .foregroundStyle(met ? Palette.good : Palette.muted)
            if canEvolve {
                Button("现在进化", action: evolve).primaryButtonSmall().disabled(busy)
                    .changeEffect(.shine(duration: 1.2).delay(0.4), value: canEvolve)
            } else {
                Button {
                    setTarget(!isTarget)
                } label: {
                    Label(isTarget ? LocalizedStringKey("目标") : LocalizedStringKey("设为目标"), systemImage: isTarget ? "scope" : "plus")
                        .contentTransition(.symbolEffect(.replace))
                }
                .secondaryButtonSmall()
                .disabled(busy)
                .sensoryFeedback(.selection, trigger: isTarget)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(isTarget ? Palette.accent.opacity(0.12) : Palette.card)
                .overlay {
                    if isTarget {
                        RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Palette.accent, lineWidth: 2)
                    }
                }
        }
        .animation(.snappy, value: isTarget)
        .changeEffect(.spray(origin: .top) { Image(systemName: "sparkle").foregroundStyle(Palette.accent) }, value: isTarget, isEnabled: isTarget)
        .changeEffect(.ping(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), count: 2), value: isTarget, isEnabled: isTarget)
    }
}

extension View {
    @ViewBuilder
    func primaryButtonSmall() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent).controlSize(.regular)
        } else {
            buttonStyle(.borderedProminent).controlSize(.regular)
        }
    }
}
