import Pow
import PulselingKit
import SwiftUI

/// 宠物: the pet large on its own sky, where it's heading (adult forms as a carousel you swipe through, each drawn in
/// its real sprite, a silhouette until its conditions are met), its stats and rarity.
struct PetScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var statsShown = false
    @Namespace private var duo

    private var d: PetDisplay { view.display }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero
                evolution.padding(.horizontal, 16)
                if !view.partnerChoices.isEmpty { partnerEggs.padding(.horizontal, 16) }
                if let battle = view.battle { lastBattle(battle).padding(.horizontal, 16) }
                if view.album.count > 1 || d.stage != .adult { album.padding(.horizontal, 16) }
                stats.padding(.horizontal, 16)
                rarity.padding(.horizontal, 16)
                toppers.padding(.horizontal, 16)
                badgeGrid.padding(.horizontal, 16)
                if !view.memories.isEmpty { memories.padding(.horizontal, 16) }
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
                HStack(alignment: .bottom, spacing: -24) {
                    LivePet(look: .init(d), size: 180, moves: view.moves)
                        .topper(view.topper, size: 180)
                        .shimmer(d.shiny || d.rarityStars >= 3)
                        .background {
                            if d.evolution.ready { MagicRing().frame(width: 260, height: 260) }
                        }
                        .matchedGeometryEffect(id: d.starter.rawValue, in: duo)
                    // The second companion stands beside it, smaller; tap to put it out front.
                    if let p = view.partner {
                        Button { Task { await model.swapPartner() } } label: {
                            PetFigure(look: .pet(starter: p.starter, stage: p.stage, variant: p.variant, shiny: p.shiny), size: 96)
                        }
                        .buttonStyle(PressScale())
                        .matchedGeometryEffect(id: p.starter, in: duo)
                        .accessibilityLabel(Text("换它出场"))
                        .transition(.movingParts.pop(Palette.type(p.starter)))
                    }
                }
                .animation(.spring(duration: 0.55, bounce: 0.3), value: d.starter)
                .sensoryFeedback(.impact(weight: .medium), trigger: d.starter)
                Text(view.petName ?? title).font(.largeTitle.weight(.bold))
                HStack(spacing: 6) {
                    ForEach(Array(d.typeNames.enumerated()), id: \.offset) { i, name in
                        Pill(text: name, color: Palette.type(d.types[i]))
                    }
                    if view.petName != nil { Pill(text: title) }
                    Pill(text: d.personalityName.localizedCapitalized)
                    if d.shiny { Pill(text: String(localized: "闪光"), color: .orange) }
                }
            }
            .padding(.bottom, 4)
        }
        .frame(height: 420)
        .overlay(alignment: .topTrailing) {
            ShareCardButton(view: view, kind: .pet)
                .foregroundStyle(.white)
                .glassCircle()
                .padding(.trailing, 16)
                .padding(.top, 58) // below the status bar: this page runs under it
        }
    }

    /// 30 active days in: the other two eggs, wobbling. Tap one and it hatches.
    private var partnerEggs: some View {
        HStack(spacing: 24) {
            ForEach(view.partnerChoices, id: \.self) { starter in
                Button { Task { await model.adoptPartner(starter) } } label: {
                    PetFigure(look: .egg(starter), size: 96)
                        .phaseAnimator([0.0, -6, 6, 0]) { content, angle in
                            content.rotationEffect(.degrees(angle), anchor: .bottom)
                        } animation: { _ in .easeInOut(duration: 0.18).delay(1.2) }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PressScale())
                .disabled(model.busy == "partner")
                .accessibilityLabel(Text(OnboardingView.typeName(Starter(rawValue: starter) ?? .water)))
            }
        }
        .padding(.vertical, 8)
        .surface()
        .conditionalEffect(.repeat(.glow(color: .yellow, radius: 18), every: 2.5), condition: true)
    }

    /// Milestones: earned ones in colour, the rest as a ring filling around a faint symbol.
    private var badgeGrid: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "徽章", trailing: "\(view.badges.filter { $0.progress >= 1 }.count)/\(view.badges.count)")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 12)], spacing: 16) {
                ForEach(view.badges, id: \.id) { b in
                    let earned = b.progress >= 1
                    let secret = b.hidden == true && !earned
                    let worn = view.title == b.id
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(Palette.faint.opacity(0.35), style: StrokeStyle(lineWidth: secret ? 2 : 4, dash: secret ? [4, 5] : []))
                            Circle().trim(from: 0, to: statsShown ? b.progress : 0)
                                .stroke(earned ? Color.yellow : Palette.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: secret ? "questionmark" : BadgeLook.symbol(b.id))
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(earned ? AnyShapeStyle(.white) : AnyShapeStyle(Palette.faint))
                                .frame(width: 50, height: 50)
                                .background { if earned { Circle().fill(Color.orange.gradient) } }
                                .symbolEffect(.bounce, options: .nonRepeating, value: statsShown && earned)
                                .shimmer(b.hidden == true && earned)
                        }
                        .frame(width: 62, height: 62)
                        .animation(.smooth(duration: 0.9), value: statsShown)
                        // Worn as a title: a little crown on top.
                        .overlay(alignment: .top) {
                            if worn {
                                Image(systemName: "crown.fill").font(.caption.weight(.bold)).foregroundStyle(.yellow)
                                    .offset(y: -10)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        Text(secret ? "？？？" : b.name).font(.caption2.weight(.semibold)).foregroundStyle(earned ? Palette.ink : Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
                        if !earned && !secret { Text("\(b.have)/\(b.need)").font(.caption2.monospacedDigit()).foregroundStyle(Palette.faint) }
                    }
                    .accessibilityElement(children: .combine)
                    .contentShape(.rect)
                    .onTapGesture {
                        guard earned else { return }
                        Task { await model.setTitle(worn ? nil : b.id) }
                    }
                    .accessibilityAddTraits(earned ? .isButton : [])
                    .animation(Motion.pop, value: worn)
                }
            }
            .surface()
            .sensoryFeedback(.selection, trigger: view.title)
        }
    }

    /// Things it remembers, newest first: a quiet timeline.
    /// Head toppers: the unlocked ones to try on (tap the worn one to take it off), the rest still dashed circles,
    /// one more for each badge earned.
    private var toppers: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "头饰", trailing: "\(view.toppers.count)/\(view.allToppers.count)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(view.allToppers, id: \.self) { id in
                        let open = view.toppers.contains(id)
                        let worn = view.topper == id
                        Button {
                            Task { await model.setTopper(worn ? nil : id) }
                        } label: {
                            Group {
                                if open {
                                    Topper(id: id, size: 150)
                                } else {
                                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(Palette.faint)
                                }
                            }
                            .frame(width: 58, height: 58)
                            .background(worn ? AnyShapeStyle(Palette.accent.opacity(0.18)) : AnyShapeStyle(Palette.chip), in: .circle)
                            .overlay {
                                Circle().strokeBorder(worn ? Palette.accent : .clear, lineWidth: 2)
                            }
                            .overlay {
                                if !open { Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])).foregroundStyle(Palette.faint) }
                            }
                        }
                        .buttonStyle(PressScale())
                        .disabled(!open)
                        .animation(Motion.pop, value: worn)
                    }
                }
                .padding(.vertical, 4)
            }
            .surface()
            .sensoryFeedback(.selection, trigger: view.topper)
        }
    }

    /// Every form so far, left to right with the day it came; the next one waits as a shadow.
    private var album: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "相册")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Array(view.album.enumerated()), id: \.offset) { i, page in
                        if i > 0 {
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Palette.faint).padding(.bottom, 34)
                        }
                        VStack(spacing: 6) {
                            PetFigure(look: .pet(starter: d.starter.rawValue, stage: page.stage, variant: page.variant, shiny: false), size: 64)
                                .frame(width: 76, height: 76)
                                .background(Palette.chip, in: .rect(cornerRadius: 18))
                            Text(page.date.dropFirst(5).replacingOccurrences(of: "-", with: "/"))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Palette.muted)
                        }
                        .scaleEffect(statsShown ? 1 : 0.6)
                        .opacity(statsShown ? 1 : 0)
                        .animation(Motion.pop.delay(Double(i) * 0.08), value: statsShown)
                    }
                    if let next = d.evolution.nextStage {
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Palette.faint).padding(.bottom, 34)
                        VStack(spacing: 6) {
                            PetFigure(look: .pet(starter: d.starter.rawValue, stage: next.rawValue, variant: next == .adult ? "pure" : nil, shiny: false), size: 64, dim: true)
                                .frame(width: 76, height: 76)
                                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])).foregroundStyle(Palette.faint))
                            Text(verbatim: "?").font(.caption.weight(.heavy)).foregroundStyle(Palette.faint)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .surface()
        }
    }

    private var memories: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "回忆")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(view.memories.prefix(12).enumerated()), id: \.offset) { i, m in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 0) {
                            Circle().fill(i == 0 ? Palette.accent : Palette.faint).frame(width: 9, height: 9).padding(.top, 5)
                            if i < min(12, view.memories.count) - 1 { Rectangle().fill(Palette.line).frame(width: 2).frame(maxHeight: .infinity) }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.date.dropFirst(5).replacingOccurrences(of: "-", with: "/")).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.muted)
                            Text(m.text).font(.subheadline)
                        }
                        .padding(.bottom, 14)
                    }
                }
            }
            .surface()
        }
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
            SectionHeader(title: "进化", trailing: e.nextStageName.map { "→ \($0.localizedCapitalized)" })
            if e.nextStage != nil {
                // Two things to fill, no words: the bar (growth) and one dot per day it has to spend in this stage.
                VStack(alignment: .leading, spacing: 10) {
                    ProgressBar(value: statsShown ? e.progress : 0, color: Palette.good, height: 10)
                        .conditionalEffect(.repeat(.glow(color: Palette.good, radius: 12), every: 1.8), condition: e.ready)
                    DayDots(days: e.daysInStage, needed: e.minDays, shown: statsShown)
                }
                .surface()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(Int((e.progress * 100).rounded()))%，\(e.daysInStage)/\(e.minDays) 天"))
            } else {
                ProgressBar(value: statsShown ? 1 : 0, color: .yellow, height: 10)
                    .surface()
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
                if view.condition > 1.001 {
                    Label("×\(view.condition.formatted(.number.precision(.fractionLength(2))))", systemImage: "arrow.up.right")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Palette.good)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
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
                Label("\(d.activeDays) 天", systemImage: "flame.fill").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.muted)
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
            Image(systemName: met ? "checkmark.circle.fill" : "circle.dotted")
                .font(.body.weight(.semibold))
                .foregroundStyle(met ? Palette.good : Palette.muted)
                .symbolEffect(.bounce, value: met)
                .accessibilityLabel(met ? Text("已达标") : Text("还没达标"))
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

/// One segment per day the stage needs, sharing the width (so any number fits); the days spent fill in one by one.
private struct DayDots: View {
    let days: Int
    let needed: Int
    let shown: Bool

    var body: some View {
        HStack(spacing: needed > 20 ? 2 : 4) {
            ForEach(0..<max(1, needed), id: \.self) { i in
                Capsule()
                    .fill(shown && i < days ? Palette.good : Palette.faint.opacity(0.5))
                    .frame(maxWidth: 14, minHeight: 6, maxHeight: 6)
                    .animation(.smooth(duration: 0.3).delay(Double(i) * 0.02), value: shown)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum BadgeLook {
    static func symbol(_ id: String) -> String {
        [
            "place.wind-hill": "wind", "place.rock-camp": "tent.fill", "place.thunder-peak": "cloud.bolt.fill",
            "treasure": "map.fill", "challenges": "flag.checkered", "dex": "book.closed.fill", "boss": "bolt.shield.fill",
            "spar": "figure.boxing", "squad": "person.3.fill", "active": "calendar", "adult": "sparkles",
            "climber": "figure.stairs", "half-marathon": "figure.run", "twenty-k": "shoeprints.fill",
            "good-sleep-week": "moon.zzz.fill", "stand-tall": "figure.stand", "fruit": "basket.fill",
        ][id] ?? "star.fill"
    }
}
