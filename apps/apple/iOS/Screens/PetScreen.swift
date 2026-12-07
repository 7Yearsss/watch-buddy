import Pow
import PulselingKit
import SwiftUI

/// 宠物: the pet large on its own sky, where it's heading (adult forms as a carousel you swipe through, each drawn in
/// its real sprite, a silhouette until its conditions are met), its stats and rarity.
struct PetScreen: View {
    /// Out of the journal it's all one page; in it (docs/design/20), "它" is the pet itself (and its fights), and what
    /// it has collected is the keepsakes page.
    enum Part { case all, me, keepsakes }

    /// "它" is long, so it opens on how it looks and the other two are a tap away (not a swipe: the book's own page turn
    /// is the swipe): what it can do, and how it has fought.
    enum Facet: CaseIterable {
        case look, power, record
        var symbol: String {
            switch self {
            case .look: "sparkles"
            case .power: "bolt.heart.fill"
            case .record: "flag.2.crossed.fill"
            }
        }
        var name: LocalizedStringKey {
            switch self {
            case .look: "外貌"
            case .power: "能力"
            case .record: "战绩"
            }
        }
    }

    @Bindable var model: AppModel
    let view: PetView
    var part: Part = .all
    @State private var statsShown = false
    @State private var facet = Facet.look
    /// The album page tapped (nil: the newest), and a bump each tap so it hops.
    @State private var albumPick: Int?
    @State private var albumHop = 0
    /// A locked topper the pet is trying on for a moment, and a bump each try.
    @State private var tryOn: String?
    @State private var tryCount = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var duo
    @Environment(\.inJournal) private var inJournal

    private var d: PetDisplay { view.display }

    var body: some View {
        if part == .me { meBody } else { page }
    }

    /// "它" in the journal (docs/design/27): one page that scrolls, its three parts one under another, and the chips
    /// that name them stay at the top once the picture has gone by; tap one to go there, and the one you are in is lit.
    private var meBody: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 28, pinnedViews: [.sectionHeaders]) {
                    hero
                    Section {
                        facetBlock(.look)
                        facetBlock(.power)
                        facetBlock(.record)
                    } header: {
                        FacetPicker(facet: $facet) { f in
                            withAnimation(reduceMotion ? nil : Motion.slow) { proxy.scrollTo(f, anchor: UnitPoint(x: 0.5, y: 0.09)) }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Tone.bg)
                    }
                }
                .padding(.bottom, 32)
            }
            .coordinateSpace(name: "petScroll")
            .onPreferenceChange(FacetTops.self) { tops in
                // the last part whose top has come up under the chips
                let now = Array(Facet.allCases.enumerated()).last { tops[$0.offset].map { $0 < 150 } ?? false }?.element ?? .look
                if now != facet { withAnimation(reduceMotion ? nil : Motion.fast) { facet = now } }
            }
            .background(Tone.bg)
            .ignoresSafeArea(.container, edges: inJournal ? [] : .top)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.15)) { statsShown = true } }
        }
    }

    @ViewBuilder
    private func facetBlock(_ f: Facet) -> some View {
        VStack(spacing: 28) {
            switch f {
            case .look:
                evolution.padding(.horizontal, 16)
                if !view.partnerChoices.isEmpty { partnerEggs.padding(.horizontal, 16) }
                rarity.padding(.horizontal, 16)
            case .power:
                stats.padding(.horizontal, 16)
                growth.padding(.horizontal, 16)
            case .record:
                JournalBattle(model: model, view: view).padding(.horizontal, 16)
            }
        }
        .id(f)
        .background {
            GeometryReader { g in
                Color.clear.preference(key: FacetTops.self, value: [Facet.allCases.firstIndex(of: f) ?? 0: g.frame(in: .named("petScroll")).minY])
            }
        }
    }

    private var page: some View {
        ScrollView {
            VStack(spacing: 28) {
                if part == .keepsakes { PageSceneSlot(gap: 28) }
                if part != .keepsakes { hero }
                if part != .keepsakes && shows(.look) {
                    evolution.padding(.horizontal, 16).transition(.opacity)
                    if !view.partnerChoices.isEmpty { partnerEggs.padding(.horizontal, 16).transition(.opacity) }
                }
                if part == .all, view.album.count > 1 || d.stage != .adult { album.padding(.horizontal, 16) }
                if part != .keepsakes {
                    if shows(.power) { stats.padding(.horizontal, 16).transition(.opacity) }
                    if shows(.look) { rarity.padding(.horizontal, 16).transition(.opacity) }
                }
                if part == .me {
                    if shows(.power) { growth.padding(.horizontal, 16).transition(.opacity) }
                    if shows(.record) { JournalBattle(model: model, view: view).padding(.horizontal, 16).transition(.opacity) }
                }
                if part == .keepsakes {
                    StampShelf().padding(.horizontal, 16)
                    PostcardShelf(model: model).padding(.horizontal, 16)
                    DiaryShelf().padding(.horizontal, 16)
                    RememberShelf(model: model).padding(.horizontal, 16)
                    if !view.album.isEmpty { album.padding(.horizontal, 16) }
                    if !view.memories.isEmpty { memories.padding(.horizontal, 16) }
                }
                if part != .me {
                    toppers.padding(.horizontal, 16)
                    badgeGrid.padding(.horizontal, 16)
                }
                if part == .all, !view.memories.isEmpty { memories.padding(.horizontal, 16) }
            }
            .padding(.bottom, 32)
        }
        .background(Tone.bg)
        // Out of the journal the sky runs up under the status bar; on the page it stays inside the paper's frame.
        .ignoresSafeArea(.container, edges: inJournal ? [] : .top)
        .toolbar(part == .keepsakes ? .automatic : .hidden, for: .navigationBar)
        .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.15)) { statsShown = true } }
    }

    /// What the last two weeks grew it by (moved here from the data page: it's the pet's story, not the phone's).
    /// The whole page outside the journal; in it, the facet picked.
    private func shows(_ f: Facet) -> Bool { part != .me || facet == f }

    private var growth: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "最近 14 天的成长", trailing: String(localized: "合计 \(view.growth.reduce(0) { $0 + $1.gain })"))
            GrowthChart(days: view.growth.map { .init(date: $0.date, gain: $0.gain, worn: $0.worn) })
                .frame(height: 160)
                .surface()
        }
    }

    private var hero: some View {
        ZStack(alignment: .bottom) {
            if !inJournal {
                SkyMesh(type: d.starter.rawValue).accessibilityHidden(true)
                Hill().fill(Tone.bg).frame(height: 90).accessibilityHidden(true)
            }
            VStack(spacing: 10) {
                HStack(alignment: .bottom, spacing: -24) {
                    LivePet(look: .init(d), size: 180, moves: view.moves)
                        .topper(view.topper, size: 180)
                        .shimmer(d.shiny || d.rarityStars >= 3)
                        .background {
                            if d.evolution.ready { MagicRing().frame(width: 260, height: 260).accessibilityHidden(true) }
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
                Text(view.petName ?? title).font(inJournal ? PixelFont.font(32) : .largeTitle.weight(.bold))
                HStack(spacing: 6) {
                    ForEach(Array(d.typeNames.enumerated()), id: \.offset) { i, name in
                        Pill(text: name, color: Palette.type(d.types[i]))
                    }
                    if view.petName != nil { Pill(text: title) }
                    Pill(text: d.personalityName.localizedCapitalized)
                    Pill(text: String(localized: "第 \(d.activeDays) 天"))
                    if d.shiny { Pill(text: String(localized: "闪光"), color: .orange) }
                }
            }
            .padding(.bottom, 4)
        }
        .frame(height: inJournal ? 360 : 420)
        .overlay(alignment: .topTrailing) {
            ShareCardButton(view: view, kind: .pet)
                .glassCircle()
                .padding(.trailing, 16)
                .padding(.top, inJournal ? 4 : 58) // out of the journal, below the status bar: the page runs under it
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
                    .accessibilityAddTraits(worn ? .isSelected : [])
                    .animation(Motion.pop, value: worn)
                }
            }
            .surface()
            .sensoryFeedback(.selection, trigger: view.title)
        }
    }

    /// Head toppers beside the pet wearing one: tap to put it on (tap the worn one to take it off). Locked ones are
    /// their own shadows, marked with what earns them (one topper per badge): the next carries the badge closest to
    /// done as a filling ring, later ones how many badges away. Tap a locked one and the pet tries it on for a moment.
    private var toppers: some View {
        let earned = view.badges.filter { $0.progress >= 1 }.count
        let nearest = view.badges.filter { $0.progress < 1 && $0.hidden != true }.max { $0.progress < $1.progress }
            .map { (id: $0.id, name: $0.name, progress: $0.progress) }
        let still = reduceMotion
        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "头饰", trailing: "\(view.toppers.count)/\(view.allToppers.count)")
            HStack(spacing: 8) {
                // The pet itself, right here: what it wears changes on it, with a little bounce.
                PetFigure(look: .init(d), size: 84)
                    .topper(view.topper, size: 84)
                    .overlay(alignment: .top) {
                        if let tryOn {
                            Topper(id: tryOn, size: 84)
                                .colorMultiply(.black).opacity(0.3)
                                .offset(y: 84 * 0.12)
                                .id(tryOn)
                                .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                        }
                    }
                    .keyframeAnimator(initialValue: 1.0, trigger: view.topper) { content, s in
                        content.scaleEffect(x: still ? 1 : 1 / s, y: still ? 1 : s, anchor: .bottom)
                    } keyframes: { _ in
                        SpringKeyframe(0.9, duration: 0.1)
                        SpringKeyframe(1.08, duration: 0.14)
                        SpringKeyframe(1.0, duration: 0.25)
                    }
                    // Trying on one it can't wear yet: a small shake of the head.
                    .keyframeAnimator(initialValue: 0.0, trigger: tryCount) { content, a in
                        content.rotationEffect(.degrees(still ? 0 : a), anchor: .bottom)
                    } keyframes: { _ in
                        SpringKeyframe(-6, duration: 0.12)
                        SpringKeyframe(6, duration: 0.14)
                        SpringKeyframe(-3, duration: 0.14)
                        SpringKeyframe(0, duration: 0.18)
                    }
                    .frame(width: 92, height: 104, alignment: .bottom)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(view.allToppers.enumerated()), id: \.element) { i, id in
                            let open = view.toppers.contains(id)
                            let worn = view.topper == id
                            let away = i + 1 - earned
                            Button {
                                if open {
                                    withAnimation(Motion.fast) { tryOn = nil }
                                    Task { await model.setTopper(worn ? nil : id) }
                                } else {
                                    withAnimation(Motion.pop) { tryOn = id }
                                    tryCount += 1
                                }
                            } label: {
                                Topper(id: id, size: 150)
                                    .colorMultiply(open ? .white : .black)
                                    .opacity(open ? 1 : 0.28)
                                    .frame(width: 58, height: 58)
                                    .background(worn ? AnyShapeStyle(Palette.accent.opacity(0.18)) : AnyShapeStyle(Palette.chip), in: .circle)
                                    .overlay {
                                        Circle().strokeBorder(worn ? Palette.accent : .clear, lineWidth: 2)
                                    }
                                    .overlay(alignment: .bottomTrailing) {
                                        if !open { unlockMark(away: away, nearest: nearest).offset(x: 4, y: 4) }
                                    }
                            }
                            .buttonStyle(PressScale())
                            // The topper drawn is all there is on screen: its name, and while locked what earns it.
                            .accessibilityLabel(Self.topperName(id))
                            .accessibilityValue(open ? Text(verbatim: "") : away <= 1 && nearest != nil ? Text(nearest?.name ?? "") : Text("还差 \(max(1, away)) 个徽章"))
                            .accessibilityAddTraits(worn ? .isSelected : [])
                            .animation(Motion.pop, value: worn)
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.trailing, 4)
                }
            }
            .surface()
            .sensoryFeedback(.selection, trigger: view.topper)
            .sensoryFeedback(.impact(weight: .light), trigger: tryCount)
            // A try-on is only a moment: it comes off by itself.
            .task(id: tryCount) {
                guard tryOn != nil else { return }
                try? await Task.sleep(for: .seconds(1.6))
                guard !Task.isCancelled else { return }
                withAnimation(Motion.exit) { tryOn = nil }
            }
        }
    }

    /// What a locked topper waits for. The next one: the badge closest to earned, its ring filling. Further ones: a
    /// rosette with how many badges away.
    @ViewBuilder
    private func unlockMark(away: Int, nearest: (id: String, name: String, progress: Double)?) -> some View {
        if away <= 1, let b = nearest {
            ZStack {
                Circle().fill(Tone.card)
                Circle().stroke(Palette.faint.opacity(0.35), lineWidth: 2.5)
                Circle().trim(from: 0, to: statsShown ? b.progress : 0)
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.smooth(duration: 0.9), value: statsShown)
                Image(systemName: BadgeLook.symbol(b.id))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Tone.muted)
            }
            .frame(width: 26, height: 26)
            .accessibilityLabel(Text(b.name))
        } else {
            HStack(spacing: 1) {
                Image(systemName: "rosette").font(.system(size: 9, weight: .bold))
                Text(max(1, away), format: .number).font(.system(size: 10, weight: .bold).monospacedDigit())
            }
            .foregroundStyle(Tone.muted)
            .padding(.horizontal, 5)
            .frame(height: 20)
            .background(Tone.card, in: .capsule)
            .overlay { Capsule().strokeBorder(Palette.line, lineWidth: 1) }
        }
    }

    /// Every form so far, each a step higher than the last with the day it came on its step; the next one waits as a
    /// shadow on the step above. Opens on the newest; tap one and it stands up big with a hop.
    private var album: some View {
        let pick = min(albumPick ?? view.album.count - 1, view.album.count - 1)
        let still = reduceMotion
        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "相册")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(view.album.enumerated()), id: \.offset) { i, page in
                        let picked = i == pick
                        let hops = picked && !still
                        Button {
                            withAnimation(Motion.pop) { albumPick = i }
                            albumHop += 1
                        } label: {
                            albumStep(i, delay: Double(i) * 0.08) {
                                PetFigure(look: .pet(starter: d.starter.rawValue, stage: page.stage, variant: page.variant, shiny: false), size: 64)
                                    .scaleEffect(picked ? 1.45 : 1, anchor: .bottom)
                                    .keyframeAnimator(initialValue: 0.0, trigger: albumHop) { content, y in
                                        content.offset(y: hops ? y : 0)
                                    } keyframes: { _ in
                                        SpringKeyframe(-20, duration: 0.16)
                                        SpringKeyframe(0, duration: 0.32)
                                    }
                            } mark: {
                                Text(page.date.dropFirst(5).replacingOccurrences(of: "-", with: "/"))
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(picked ? Palette.ink : Palette.muted)
                            }
                        }
                        .buttonStyle(PressScale())
                        .accessibilityAddTraits(picked ? .isSelected : [])
                    }
                    if let next = d.evolution.nextStage {
                        albumStep(view.album.count, dashed: true, delay: Double(view.album.count) * 0.08) {
                            PetFigure(look: .pet(starter: d.starter.rawValue, stage: next.rawValue, variant: next == .adult ? "pure" : nil, shiny: false), size: 64, dim: true)
                        } mark: {
                            Text(verbatim: "?").font(.caption.weight(.heavy)).foregroundStyle(Palette.faint)
                        }
                        .accessibilityHidden(true)
                    }
                }
                .padding(.vertical, 4)
            }
            .defaultScrollAnchor(.trailing)
            .surface()
            .sensoryFeedback(.impact(weight: .light), trigger: albumHop)
        }
    }

    /// One stair of the album: the figure standing on a block that rises with `level`, its mark on the block's face.
    private func albumStep<Figure: View, Mark: View>(
        _ level: Int, dashed: Bool = false, delay: Double,
        @ViewBuilder figure: () -> Figure, @ViewBuilder mark: () -> Mark
    ) -> some View {
        VStack(spacing: 0) {
            figure()
                .frame(width: 84, height: 98, alignment: .bottom)
                .scaleEffect(statsShown ? 1 : 0.6, anchor: .bottom)
                .opacity(statsShown ? 1 : 0)
            mark()
                .padding(.top, 6)
                .frame(width: 84, height: CGFloat(26 + 14 * min(level, 4)), alignment: .top)
                .background {
                    if dashed {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                            .foregroundStyle(Palette.faint)
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Tone.chip)
                    }
                }
                .scaleEffect(y: statsShown ? 1 : 0.2, anchor: .bottom)
                .opacity(statsShown ? 1 : 0)
        }
        .animation(Motion.pop.delay(delay), value: statsShown)
    }

    /// Things it remembers, newest first: a quiet timeline.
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
                            Text(m.date.dropFirst(5).replacingOccurrences(of: "-", with: "/")).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Tone.muted)
                            Text(m.text).font(.subheadline)
                        }
                        .padding(.bottom, 14)
                    }
                }
            }
            .surface()
        }
    }

    /// A topper's name, for VoiceOver (on screen each is only its drawing).
    static func topperName(_ id: String) -> Text {
        switch id {
        case "leaf": Text("叶子")
        case "flower": Text("小花")
        case "bow": Text("蝴蝶结")
        case "star": Text("星星")
        case "party": Text("派对帽")
        case "crown": Text("王冠")
        case "halo": Text("光环")
        case "antenna": Text("天线")
        case "sun-visor": Text("遮阳帽")
        case "nightcap": Text("睡帽")
        case "flower-crown": Text("花环")
        case "detective": Text("侦探帽")
        default: Text("头饰")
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
        // The form being aimed at (juvenile only): its silhouette waits at the end of the bar.
        let goal = d.stage == .juvenile ? e.options.first(where: { $0.variant == e.target }) : nil
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "进化", trailing: e.nextStageName.map { "→ \($0.localizedCapitalized)" })
            if e.nextStage != nil {
                // Two things to fill, no words: the bar (growth) and one dot per day it has to spend in this stage.
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        ProgressBar(value: statsShown ? e.progress : 0, color: Palette.good, height: 10)
                            .conditionalEffect(.repeat(.glow(color: Palette.good, radius: 12), every: 1.8), condition: e.ready)
                        DayDots(days: e.daysInStage, needed: e.minDays, shown: statsShown)
                        HStack(spacing: 6) {
                            Text(verbatim: "\(e.points) / \(e.threshold)").contentTransition(.numericText())
                            Spacer(minLength: 0)
                            Image(systemName: "calendar")
                            Text(verbatim: "\(e.daysInStage) / \(e.minDays)")
                        }
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Palette.muted)
                    }
                    if let goal {
                        GoalMark(starter: d.starter.rawValue, variant: goal.variant, met: goal.met)
                            .id(goal.variant)
                            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? Motion.base : .spring(duration: 0.5, bounce: 0.3), value: goal?.variant)
                .surface()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(Int((e.progress * 100).rounded()))%，\(e.daysInStage)/\(e.minDays) 天"))
                .accessibilityValue(Text(verbatim: goal?.name ?? ""))
            } else {
                ProgressBar(value: statsShown ? 1 : 0, color: .yellow, height: 10)
                    .surface()
            }
            if d.stage == .juvenile {
                EvolutionPaths(
                    starter: d.starter.rawValue,
                    routes: e.options.map {
                        EvolutionPaths.Route(variant: $0.variant, name: $0.name, met: $0.met, raisesRarity: $0.raisesRarity, progress: $0.progress, feeds: $0.feeds.map { .init(key: $0.key.rawValue, progress: $0.progress) })
                    },
                    target: e.target,
                    ready: e.ready,
                    busy: model.busy != nil,
                    shown: statsShown
                ) { variant in
                    Task { await model.setTarget(variant) }
                } evolve: { variant in
                    Task { await model.evolve(variant) }
                }
                .padding(.horizontal, -16)
            }
        }
    }


    // MARK: Stats

    private var stats: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "属性")
            VStack(spacing: 14) {
                StatBars(
                    axes: d.stats.map { StatBars.Axis(id: $0.id, name: $0.name, value: $0.value) },
                    color: Palette.type(d.starter.rawValue),
                    shown: statsShown
                )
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

    private var rarity: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "稀有度", trailing: d.rarityName.localizedCapitalized)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        if i == d.rarityStars, let next = d.evolution.rarityProgress {
                            NextStar(progress: next, shown: statsShown)
                        } else {
                            Image(systemName: i < d.rarityStars ? "star.fill" : "star")
                                .font(.title3)
                                .foregroundStyle(i < d.rarityStars ? .yellow : Palette.faint)
                                .symbolEffect(.bounce, options: .nonRepeating, value: statsShown)
                        }
                    }
                    if let next = d.evolution.rarityProgress {
                        Text(verbatim: "\(Int((next * 100).rounded()))%")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Palette.muted)
                            .padding(.leading, 4)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("\(d.rarityStars) 星"))
            }
            .surface()
        }
    }
}

/// The star the next evolution could earn: grey, filled with yellow from the bottom as far as that evolution is from
/// earning it, and glowing once it would.
private struct NextStar: View {
    let progress: Double
    let shown: Bool

    var body: some View {
        Image(systemName: "star.fill")
            .font(.title3)
            .foregroundStyle(Palette.faint)
            .overlay(alignment: .bottom) {
                Image(systemName: "star.fill")
                    .font(.title3)
                    .foregroundStyle(.yellow)
                    .mask(alignment: .bottom) {
                        Rectangle().frame(height: shown ? 24 * progress : 0)
                    }
                    .animation(.smooth(duration: 0.7), value: shown)
            }
            .frame(width: 24, height: 24)
            .conditionalEffect(.repeat(.glow(color: .yellow, radius: 10), every: 1.8), condition: progress >= 1)
    }
}

/// The adult forms as a snapping carousel: one card centred at a time, the goal brought to the middle when it's set.
/// The goal's ribbon is one piece that flies from card to card.
private struct EvolutionPaths: View {
    struct Route: Identifiable {
        let variant: String
        let name: String
        let met: Bool
        let raisesRarity: Bool
        /// 0–1 toward this form's conditions, and toward each input that drives it.
        let progress: Double
        let feeds: [Feed]
        var id: String { variant }
    }

    struct Feed: Hashable {
        let key: String
        let progress: Double
    }

    let starter: String
    let routes: [Route]
    let target: String?
    let ready: Bool
    let busy: Bool
    let shown: Bool
    let setTarget: (String?) -> Void
    let evolve: (String) -> Void

    @State private var centered: String?
    @State private var width: CGFloat = 0
    @Namespace private var ribbon
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cardWidth: CGFloat { min(max(width * 0.6, 180), 260) }
    /// Equal margins either side, so a card snapped to the leading margin sits in the middle.
    private var margin: CGFloat { max(16, (width - cardWidth) / 2) }

    var body: some View {
        let tilt: Double = reduceMotion ? 0 : -12
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(routes) { route in
                    FormCard(
                        starter: starter, route: route, isTarget: target == route.variant,
                        canEvolve: ready && route.met, busy: busy, shown: shown, ribbon: reduceMotion ? nil : ribbon
                    ) { aim in
                        setTarget(aim ? route.variant : nil)
                    } evolve: {
                        evolve(route.variant)
                    }
                    .frame(width: cardWidth)
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content
                            .scaleEffect(phase.isIdentity ? 1 : 0.9)
                            .opacity(phase.isIdentity ? 1 : 0.55)
                            .rotation3DEffect(.degrees(phase.value * tilt), axis: (x: 0, y: 1, z: 0))
                    }
                }
            }
            // Room above for the lifted goal card and its ribbon, below for its glow.
            .padding(.top, 16)
            .padding(.bottom, 12)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centered, anchor: .center)
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollClipDisabled()
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { w in
            let first = width == 0
            width = w
            // Open on the goal (or the first form) without a visible scroll.
            if first { centered = target ?? routes.first?.variant }
        }
        .onChange(of: target) { _, new in
            guard let new else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) { centered = new }
        }
        .animation(reduceMotion ? Motion.base : .spring(duration: 0.55, bounce: 0.28), value: target)
        .sensoryFeedback(trigger: target) { _, new in
            new == nil ? .selection : .impact(weight: .medium)
        }
    }

    /// The picture for one health input the server names.
    static func feedSymbol(_ key: String) -> String {
        [
            "steps": "figure.walk", "stand": "figure.stand", "sleep": "moon.zzz.fill", "bedtime": "alarm.fill",
            "deepSleep": "moon.zzz.fill", "activeEnergy": "flame.fill", "vigorous": "figure.highintensity.intervaltraining",
            "strength": "dumbbell.fill", "cardio": "figure.run", "distance": "map.fill", "highHeartRate": "bolt.heart.fill",
            "activeDays": "calendar", "floors": "figure.stairs",
        ][key] ?? "sparkles"
    }

    /// What feeds each path, as the same pictures the dex uses (engine affinity inputs, strongest first).
    static func feeds(_ variant: String, starter: String) -> [String] {
        switch variant == "pure" ? starter : variant {
        case "grass": ["figure.walk", "figure.stand"]
        case "water": ["bed.double.fill", "alarm.fill"]
        case "shadow": ["moon.zzz.fill"]
        case "fire": ["flame.fill", "figure.highintensity.intervaltraining"]
        case "fighting": ["dumbbell.fill"]
        case "flying": ["figure.run", "map.fill"]
        case "electric": ["bolt.heart.fill"]
        case "ground": ["calendar", "figure.stairs"]
        case "dragon": ["flame.fill", "dumbbell.fill", "figure.run", "bolt.heart.fill"]
        default: ["sparkles"]
        }
    }

    static func tint(_ variant: String, starter: String) -> Color {
        Palette.type(variant == "pure" ? starter : variant)
    }
}

/// One adult form in the carousel: its real sprite (a silhouette until met), name, what feeds it, and aim / evolve.
/// The goal lifts, glows in its own colour and wears the ribbon.
private struct FormCard: View {
    let starter: String
    let route: EvolutionPaths.Route
    let isTarget: Bool
    let canEvolve: Bool
    let busy: Bool
    let shown: Bool
    let ribbon: Namespace.ID?
    let setTarget: (Bool) -> Void
    let evolve: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color { EvolutionPaths.tint(route.variant, starter: starter) }
    private var card: RoundedRectangle { RoundedRectangle(cornerRadius: 24, style: .continuous) }

    /// One ring per input: as full as that input is, all full once the form is met. Pure has none, so it keeps its picture.
    private var feedItems: [FeedRings.Item] {
        if route.feeds.isEmpty {
            return EvolutionPaths.feeds(route.variant, starter: starter).map { .init(symbol: $0, progress: route.met ? 1 : 0) }
        }
        return route.feeds.map { .init(symbol: EvolutionPaths.feedSymbol($0.key), progress: route.met ? 1 : $0.progress) }
    }

    var body: some View {
        VStack(spacing: 10) {
            PetFigure(look: .pet(starter: starter, stage: "adult", variant: route.variant, shiny: false), size: 104, dim: !route.met)
                .padding(.top, 8)
            Text(route.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
            FeedRings(items: feedItems, tint: tint, shown: shown)
                .accessibilityHidden(true)
            if !route.met && !route.feeds.isEmpty {
                HStack(spacing: 6) {
                    ProgressBar(value: shown ? route.progress : 0, color: tint, height: 6)
                    Text(verbatim: "\(Int((route.progress * 100).rounded()))%")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 6)
                .accessibilityHidden(true)
            }
            Image(systemName: route.met ? "checkmark.circle.fill" : "circle.dotted")
                .font(.body.weight(.semibold))
                .foregroundStyle(route.met ? Palette.good : Palette.muted)
                .symbolEffect(.bounce, value: route.met)
                .accessibilityLabel(route.met ? Text("已达标") : Text("还没达标"))
            if canEvolve {
                Button("现在进化", action: evolve).mainButtonSmall().disabled(busy)
                    .changeEffect(.shine(duration: 1.2).delay(0.4), value: canEvolve)
            } else {
                Button {
                    setTarget(!isTarget)
                } label: {
                    Label(isTarget ? LocalizedStringKey("目标") : LocalizedStringKey("设为目标"), systemImage: isTarget ? "scope" : "plus")
                        .contentTransition(.symbolEffect(.replace))
                }
                .otherButtonSmall()
                .tint(isTarget ? tint : nil)
                .disabled(busy)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background {
            card
                .fill(isTarget ? tint.opacity(0.14) : Palette.card)
                .overlay {
                    if isTarget { card.strokeBorder(tint, lineWidth: 2) }
                }
        }
        // A form that would raise rarity carries a star in its corner.
        .overlay(alignment: .topLeading) {
            if route.raisesRarity {
                Image(systemName: "star.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.yellow)
                    .padding(12)
                    .accessibilityLabel(Text("稀有度"))
            }
        }
        .overlay(alignment: .topTrailing) {
            if isTarget {
                GoalRibbon(tint: tint, space: ribbon)
                    .padding(.trailing, 18)
                    .offset(y: -6)
                    .transition(
                        reduceMotion
                            ? AnyTransition.opacity
                            : AnyTransition.asymmetric(insertion: .scale(scale: 0.3, anchor: .top).combined(with: .opacity), removal: .opacity)
                    )
            }
        }
        .shadow(color: tint.opacity(isTarget ? 0.35 : 0), radius: 16, y: 8)
        .offset(y: isTarget && !reduceMotion ? -8 : 0)
        .changeEffect(.spray(origin: .top) { Image(systemName: "sparkle").foregroundStyle(tint) }, value: isTarget, isEnabled: isTarget && !reduceMotion)
        .changeEffect(.ping(shape: card, count: 2), value: isTarget, isEnabled: isTarget && !reduceMotion)
    }
}

/// The goal's ribbon. With a shared namespace it's one ribbon that flies between cards.
private struct GoalRibbon: View {
    let tint: Color
    let space: Namespace.ID?

    var body: some View {
        if let space {
            mark.matchedGeometryEffect(id: "goal-ribbon", in: space)
        } else {
            mark
        }
    }

    private var mark: some View {
        Image(systemName: "bookmark.fill")
            .font(.title2)
            .foregroundStyle(tint)
            .shadow(color: tint.opacity(0.45), radius: 4, y: 2)
            .accessibilityHidden(true)
    }
}

/// What feeds a path: one small icon per input in a ring, drawn full in the path's colour once its conditions are met.
private struct FeedRings: View {
    struct Item {
        let symbol: String
        /// 0–1: how far that input is toward its bar.
        let progress: Double
    }

    let items: [Item]
    let tint: Color
    let shown: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                ZStack {
                    Circle().stroke(Palette.faint.opacity(0.5), lineWidth: 2.5)
                    Circle()
                        .trim(from: 0, to: shown ? item.progress : 0)
                        .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.smooth(duration: 0.6).delay(0.2 + Double(i) * 0.08), value: shown)
                    Image(systemName: item.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(item.progress >= 1 ? tint : Palette.muted)
                }
                .frame(width: 26, height: 26)
            }
        }
    }
}

/// The goal form's silhouette at the end of the progress bar (in colour once it's within reach).
private struct GoalMark: View {
    let starter: String
    let variant: String
    let met: Bool

    var body: some View {
        let tint = EvolutionPaths.tint(variant, starter: starter)
        PetFigure(look: .pet(starter: starter, stage: "adult", variant: variant, shiny: false), size: 40, dim: !met)
            .frame(width: 52, height: 52)
            .background(tint.opacity(0.14), in: .circle)
            .overlay { Circle().strokeBorder(tint.opacity(0.6), lineWidth: 1.5) }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "bookmark.fill")
                    .font(.caption2)
                    .foregroundStyle(tint)
                    .offset(x: 2, y: -4)
            }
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
            "keepsakes": "archivebox.fill", "early-bird": "bed.double.fill", "weekend-walker": "figure.walk",
            "shiny-hunter": "sparkle.magnifyingglass",
        ][id] ?? "star.fill"
    }
}

/// The three facets of "它" as paper chips under its picture.
private struct FacetTops: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

private struct FacetPicker: View {
    @Binding var facet: PetScreen.Facet
    /// A chip was tapped: go to that part.
    var onPick: (PetScreen.Facet) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            ForEach(PetScreen.Facet.allCases, id: \.self) { f in
                let on = facet == f
                Button {
                    if on { onPick(f); return }
                    JournalSound.paper()
                    withAnimation(reduceMotion ? nil : Motion.base) { facet = f }
                    onPick(f)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: f.symbol).font(.subheadline.weight(.bold))
                        Text(f.name).font(PixelFont.font(14))
                    }
                    .foregroundStyle(on ? Paper.ink : Paper.soft)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(on ? Paper.well.opacity(0.55) : .clear, in: .capsule)
                    .overlay { Capsule().strokeBorder(Paper.soft.opacity(on ? 0 : 0.35), lineWidth: 1.5) }
                    .contentShape(.capsule)
                }
                .buttonStyle(PressScale())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: facet)
    }
}
