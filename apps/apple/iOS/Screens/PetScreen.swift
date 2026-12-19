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
        var pixel: String {
            switch self {
            case .look: "OrbLight"
            case .power: "Power"
            case .record: "Trophy"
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
    @State private var plusShown = false
    private var plus: Bool { model.account?.plus == true }
    @State private var facet = Facet.look
    /// The album page tapped (nil: the newest), and a bump each tap so it hops.
    @State private var albumPick: Int?
    @State private var albumHop = 0
    /// A locked topper the pet is trying on for a moment, and a bump each try.
    @State private var tryOn: String?
    @State private var tryCount = 0
    /// The path picked to grow up along: who it becomes on it is picked next (board ㊼).
    @State private var pickingForm: EvolutionPaths.Route?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var duo
    @Environment(\.inJournal) private var inJournal

    private var d: PetDisplay { view.display }

    var body: some View {
        Group {
            if part == .me { meBody } else { page }
        }
        .sheet(isPresented: $plusShown) { PlusSheet(model: model) }
        .sheet(item: $pickingForm) { route in
            FormPicker(model: model, starter: d.starter.rawValue, now: .init(d), route: route)
        }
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
                        // in the journal, clear of the strap that closes it (it hangs over the page's top corner)
                        .padding(.leading, inJournal ? JournalCloseButton.width + 6 : 16).padding(.trailing, 16).padding(.vertical, 8)
                        .background {
                            // The page scrolls under the chips: covered solid (up to the page's top) all the way down
                            // past the chips, then a short fade, so nothing shows between or under them.
                            if inJournal {
                                VStack(spacing: 0) {
                                    Paper.sheet
                                    LinearGradient(colors: [Paper.sheet, Paper.sheet.opacity(0)], startPoint: .top, endPoint: .bottom)
                                        .frame(height: 14)
                                }
                                .padding(.top, -80).padding(.bottom, -14)
                            } else {
                                Rectangle().fill(Tone.bg)
                            }
                        }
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

    /// Resting (docs/design/39 §5.1): ill or away, the run and the boss wait. One tap each way.
    private var restRow: some View {
        VStack(alignment: .leading, spacing: 14) {
            PixelHead(icon: "Bedtime", title: Text("休息"), right: view.rest.map { String(localized: "第 \($0.days) 天 / \($0.maxDays)") })
            HStack(spacing: 10) {
                if view.rest != nil {
                    Button { Task { await model.setRest(nil) } } label: { Text("回来").frame(maxWidth: .infinity) }
                        .buttonStyle(LeatherButtonStyle())
                } else {
                    ForEach([("sick", "🤒", "生病"), ("away", "🧳", "出门")], id: \.0) { item in
                        Button { Task { await model.setRest(item.0) } } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: item.1)
                                Text(LocalizedStringKey(item.2))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LeatherButtonStyle())
                    }
                }
            }
            .animation(Motion.base, value: view.rest == nil)
        }
        .surface()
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
                if let y = view.year {
                    YearCard(year: y.year, activeDays: y.activeDays, steps: y.steps, goalWeeks: y.goalWeeks, caught: y.caught, litDays: y.litDays, bestMonth: y.bestMonth, look: .init(view.display),
                             words: plus ? { await model.line("year", key: y.year) } : nil, onPlus: { plusShown = true })
                        .padding(.horizontal, 16)
                }
                if let m = view.lastMonth {
                    MonthCard(month: m.month, steps: m.steps, sleep: m.sleep, workoutDays: m.workoutDays, activeDays: m.activeDays, goalWeeks: m.goalWeeks,
                              words: plus ? { await model.line("month", key: m.month) } : nil, onPlus: { plusShown = true })
                        .padding(.horizontal, 16)
                }
                JournalBattle(model: model, view: view).padding(.horizontal, 16)
                if let b = model.beacon {
                    BeaconRow(lights: b.lights, target: b.target, lit: b.lit, mine: b.mine).padding(.horizontal, 16)
                }
                if let w = view.snow {
                    SnowRow(balls: w.balls, stage: w.stage, next: w.next).padding(.horizontal, 16)
                }
                restRow.padding(.horizontal, 16)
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
                    if Topper.worn { toppers.padding(.horizontal, 16) }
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
                            PetFigure(look: .pet(starter: p.starter, stage: p.stage, variant: p.form ?? p.variant, shiny: p.shiny), size: 96)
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
                        PixelPill(text: name, color: Palette.type(d.types[i]))
                    }
                    if view.petName != nil { PixelPill(text: title) }
                    PixelPill(text: d.personalityName.localizedCapitalized)
                    PixelPill(text: String(localized: "第 \(d.activeDays) 天"))
                    if d.shiny { PixelPill(text: String(localized: "闪光"), color: ItemLook.gold) }
                }
            }
            .padding(.bottom, 4)
        }
        // On the page there's no sky to fill: just the pet, so the growth road comes up on the first screen.
        .frame(height: inJournal ? 290 : 420)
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
                            if secret {
                                PixelGlyph(kind: .question, color: Paper.soft.opacity(0.5), size: 18)
                            } else {
                                PixelIcon(name: BadgeLook.pixel(b.id), size: 34).opacity(earned ? 1 : 0.35)
                            }
                        }
                        .frame(width: 58, height: 58)
                        .pixelBox(fill: earned ? ItemLook.gold.opacity(0.28) : Paper.well.opacity(0.25), border: earned ? Paper.ink : Paper.soft.opacity(0.35), notch: 6)
                        .shimmer(b.hidden == true && earned)
                        // Worn as a title: a little star on top.
                        .overlay(alignment: .top) {
                            if worn {
                                PixelGlyph(kind: .star, color: ItemLook.gold, size: 14)
                                    .offset(y: -9)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        Text(secret ? "？？？" : b.name).font(.caption2.weight(.semibold)).foregroundStyle(earned ? Paper.ink : Paper.soft).lineLimit(1).minimumScaleFactor(0.8)
                        if !earned && !secret {
                            PixelBar(value: statsShown ? b.progress : 0, segments: 6, height: 5).frame(width: 52)
                        }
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
                                    .background(worn ? AnyShapeStyle(Palette.accent.opacity(0.18)) : AnyShapeStyle(Tone.chip), in: .circle)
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
                    .padding(.horizontal, 4)
                }
                // More to the right: the row fades out at the edge instead of cutting a chip in half.
                .mask {
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 28)
                    }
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
            VStack(spacing: 2) {
                PixelIcon(name: BadgeLook.pixel(b.id), size: 16)
                    .frame(width: 24, height: 24)
                    .pixelBox(fill: Paper.card, border: Paper.soft.opacity(0.5), notch: 2)
                PixelBar(value: statsShown ? b.progress : 0, segments: 4, height: 3).frame(width: 24)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(b.name))
        } else {
            HStack(spacing: 2) {
                PixelGlyph(kind: .lock, color: Paper.soft, size: 10)
                Text(max(1, away), format: .number).font(PixelFont.font(12)).monospacedDigit()
            }
            .foregroundStyle(Paper.soft)
            .padding(.horizontal, 5)
            .frame(height: 20)
            .pixelBox(fill: Paper.card, border: Paper.soft.opacity(0.4), notch: 2)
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
                                PetFigure(look: .pet(starter: d.starter.rawValue, stage: page.stage, variant: page.form ?? page.variant, shiny: false), size: 64)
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
            PixelHead(icon: "Upgrade", title: Text("进化"), right: e.nextStageName.map { "→ \($0.localizedCapitalized)" })
            // The level (docs/design/49 §A): it keeps climbing after the last evolution, so there's always a next step.
            if let lv = d.level {
                HStack(spacing: 10) {
                    Text(verbatim: "Lv \(lv.value)")
                        .font(PixelFont.font(20)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(lv.value)))
                    PixelBar(value: statsShown ? (lv.need > 0 ? Double(lv.into) / Double(lv.need) : 1) : 0,
                             color: lv.need > 0 ? Paper.good : ItemLook.gold, segments: 10, height: 10)
                    if lv.need > 0 {
                        Text(verbatim: "\(lv.into) / \(lv.need)")
                            .font(PixelFont.font(12)).monospacedDigit()
                            .foregroundStyle(Paper.soft)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "Lv \(lv.value)"))
                .accessibilityValue(Text(verbatim: "\(lv.into) / \(lv.need)"))
            }
            if let eta = e.eta, e.nextStage != nil {
                GrowthRoad(starter: d.starter.rawValue, stage: d.stage.rawValue, look: .init(d), adultForm: e.paths.first?.forms.first?.id, next: eta.days, adult: e.adultEta, shown: statsShown)
            }
            if e.nextStage != nil {
                // Two things to fill, each named: the bar (growth) and one dot per day it has to spend in this stage.
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        PixelBar(value: statsShown ? e.progress : 0, color: Paper.good, segments: 20, height: 14)
                            .conditionalEffect(.repeat(.glow(color: Palette.good, radius: 12), every: 1.8), condition: e.ready)
                        DayDots(days: e.daysInStage, needed: e.minDays, shown: statsShown)
                        HStack(spacing: 6) {
                            Text("成长")
                            Text(verbatim: "\(e.points) / \(e.threshold)").contentTransition(.numericText())
                            Spacer(minLength: 0)
                            PixelIcon(name: "Sun", size: 16)
                            Text("天")
                            Text(verbatim: "\(e.daysInStage) / \(e.minDays)")
                        }
                        .font(PixelFont.font(12)).monospacedDigit()
                        .foregroundStyle(Paper.soft)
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
            } else if let b = d.bond {
                bondCard(BondLook(level: b.level, into: b.into, need: b.need, next: b.next?.name, etaDays: b.etaDays,
                                  forms: b.forms.map { .init(id: $0.id, name: $0.name, open: $0.open, at: $0.at, worn: $0.worn) }))
            } else {
                PixelBar(value: statsShown ? 1 : 0, color: ItemLook.gold, segments: 20, height: 14)
                    .surface()
            }
            StepRow(blocks: Int(view.steps.blocks), pity: view.steps.pity, shown: statsShown)
            if d.stage == .juvenile {
                EvolutionPaths(
                    starter: d.starter.rawValue,
                    routes: e.options.map {
                        EvolutionPaths.Route(variant: $0.variant, name: $0.name, met: $0.met, raisesRarity: $0.raisesRarity, progress: $0.progress, feeds: $0.feeds.map { .init(key: $0.key.rawValue, progress: $0.progress) },
                                             forms: $0.forms.map { .init(id: $0.id, name: $0.name) })
                    },
                    target: e.target,
                    ready: e.ready,
                    busy: model.busy != nil,
                    shown: statsShown
                ) { variant in
                    Task { await model.setTarget(variant) }
                } evolve: { variant in
                    pickingForm = e.options.first { $0.variant == variant }.map { o in
                        EvolutionPaths.Route(variant: o.variant, name: o.name, met: o.met, raisesRarity: o.raisesRarity, progress: o.progress, feeds: [],
                                             forms: o.forms.map { .init(id: $0.id, name: $0.name) })
                    }
                }
                .padding(.horizontal, -16)
            } else if d.stage != .adult, !e.paths.isEmpty {
                futures(e.paths.map { p in (name: p.name, forms: p.forms.map(\.id)) })
            }
        }
    }

    /// After it grows up (docs/design/55): Bond, its bar, what the next level gives and about when, and its looks (the
    /// open ones tap to wear; the rest wait as shadows with the level that opens them).
    /// What the Bond card shows, in plain values (the generated type's name isn't one to lean on).
    struct BondLook {
        struct Form { let id: String; let name: String; let open: Bool; let at: Int; let worn: Bool }
        let level: Int
        let into: Int
        let need: Int
        let next: String?
        let etaDays: Int?
        let forms: [Form]
    }

    private func bondCard(_ b: BondLook) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("默契 \(b.level)")
                    .font(PixelFont.font(18)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(b.level)))
                PixelBar(value: statsShown ? (b.need > 0 ? min(1, Double(b.into) / Double(b.need)) : 1) : 0, color: Paper.good, segments: 10, height: 10)
                Text(verbatim: "\(b.into) / \(b.need)")
                    .font(PixelFont.font(12)).monospacedDigit()
                    .foregroundStyle(Paper.soft)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("默契 \(b.level)"))
            .accessibilityValue(Text(verbatim: "\(b.into) / \(b.need)"))
            if let next = b.next {
                HStack(spacing: 6) {
                    PixelGlyph(kind: .arrow, color: Paper.soft, size: 10)
                    if let days = b.etaDays {
                        Text("下一级 · \(next) · 约 \(days) 天")
                    } else {
                        Text("下一级 · \(next)")
                    }
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Paper.soft)
            }
            if b.forms.count > 1 {
                HStack(spacing: 10) {
                    ForEach(b.forms, id: \.id) { f in
                        Button {
                            guard f.open, !f.worn else { return }
                            Task { await model.setForm(f.id) }
                        } label: {
                            VStack(spacing: 4) {
                                PetFigure(look: .pet(starter: d.starter.rawValue, stage: "adult", variant: f.id, shiny: d.shiny), size: 44, dim: !f.open)
                                    .frame(width: 56, height: 56)
                                    .pixelBox(fill: f.worn ? Paper.good.opacity(0.22) : Paper.well.opacity(0.4), border: f.worn ? Paper.ink : Paper.soft.opacity(0.5), notch: 6)
                                Group { if f.open { Text(verbatim: f.name) } else { Text("默契 \(f.at)") } }
                                    .font(.caption2.weight(.bold)).foregroundStyle(f.worn ? Paper.ink : Paper.soft)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                        }
                        .buttonStyle(PressScale())
                        .disabled(!f.open || model.busy != nil)
                        .accessibilityLabel(f.open ? Text(verbatim: f.name) : Text("默契 \(f.at)"))
                        .accessibilityAddTraits(f.worn ? .isSelected : [])
                    }
                    Spacer(minLength: 0)
                }
                .sensoryFeedback(.selection, trigger: d.adultForm)
                .animation(reduceMotion ? Motion.fast : Motion.base, value: d.adultForm)
            }
        }
        .surface()
    }

    /// Before it can choose: every path it may take, and the three it could become on each, as shadows.
    private func futures(_ paths: [(name: String, forms: [String])]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("长大以后").font(PixelFont.font(14)).foregroundStyle(Paper.soft)
            ForEach(paths, id: \.name) { p in
                HStack(spacing: 10) {
                    Text(verbatim: p.name).font(PixelFont.font(14)).foregroundStyle(Paper.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 72, alignment: .leading)
                    ForEach(p.forms, id: \.self) { f in
                        PetFigure(look: .pet(starter: d.starter.rawValue, stage: "adult", variant: f, shiny: false), size: 48, dim: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: p.name))
            }
        }
        .surface()
    }


    // MARK: Stats

    private var stats: some View {
        VStack(alignment: .leading, spacing: 14) {
            PixelHead(icon: "Stats", title: Text("属性"))
            VStack(spacing: 14) {
                StatBars(
                    axes: d.stats.map { StatBars.Axis(id: $0.id, name: $0.name, value: $0.value) },
                    color: Palette.type(d.starter.rawValue),
                    shown: statsShown,
                    radar: true
                )
                if view.condition > 1.001 {
                    HStack(spacing: 4) {
                        PixelIcon(name: "Upgrade", size: 16)
                        Text(verbatim: "×\(view.condition.formatted(.number.precision(.fractionLength(2))))")
                    }
                        .font(PixelFont.font(12)).monospacedDigit()
                        .foregroundStyle(Paper.good)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .surface()
        }
    }

    private var rarity: some View {
        VStack(alignment: .leading, spacing: 14) {
            PixelHead(icon: "Rarity", title: Text("稀有度"), right: d.rarityName.localizedCapitalized)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        if i == d.rarityStars, let next = d.evolution.rarityProgress {
                            NextStar(progress: next, shown: statsShown)
                        } else {
                            PixelGlyph(kind: .star, color: i < d.rarityStars ? ItemLook.gold : Paper.soft.opacity(0.45), filled: i < d.rarityStars, size: 24)
                        }
                    }
                    if let next = d.evolution.rarityProgress {
                        // The half-filled star is the one the next evolution could add; say so, not a bare percent.
                        Group { if next >= 1 { Text("进化时 +1") } else { Text("下一颗 \(Int((next * 100).rounded()))%") } }
                            .font(PixelFont.font(12)).monospacedDigit()
                            .foregroundStyle(Paper.soft)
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
        PixelGlyph(kind: .star, color: Paper.soft.opacity(0.3), size: 24)
            .overlay(alignment: .bottom) {
                PixelGlyph(kind: .star, color: ItemLook.gold, size: 24)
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
        /// Who it can grow into on this path, the default first.
        let forms: [Form]
        var id: String { variant }
    }

    struct Form: Hashable, Identifiable {
        let id: String
        let name: String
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

    /// The pixel icon for one health input the server names.
    static func feedSymbol(_ key: String) -> String {
        let table: [String: String] = [
            "steps": "Boot", "stand": "Helmet", "sleep": "Moon", "bedtime": "BookDarkness",
            "deepSleep": "OrbDarkness", "activeEnergy": "Fireball", "vigorous": "Explosion",
            "strength": "AttackUpgrade", "cardio": "BookWind", "distance": "Scroll", "highHeartRate": "Heal",
            "activeDays": "Sun", "floors": "DefenseUpgrade",
        ]
        return table[key] ?? "OrbLight"
    }

    /// What feeds each path, as the same pictures the dex uses (engine affinity inputs, strongest first).
    static func feeds(_ variant: String, starter: String) -> [String] {
        switch variant == "pure" ? starter : variant {
        case "grass": ["Boot", "Helmet"]
        case "water": ["Potion", "BookDarkness"]
        case "shadow": ["Moon"]
        case "fire": ["Fireball", "Explosion"]
        case "fighting": ["AttackUpgrade"]
        case "flying": ["BookWind", "Scroll"]
        case "electric": ["Heal"]
        case "ground": ["Sun", "DefenseUpgrade"]
        case "dragon": ["Fireball", "AttackUpgrade", "BookWind", "Heal"]
        default: ["OrbLight"]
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
            return EvolutionPaths.feeds(route.variant, starter: starter).map { .init(icon: $0, progress: route.met ? 1 : 0) }
        }
        return route.feeds.map { .init(icon: EvolutionPaths.feedSymbol($0.key), progress: route.met ? 1 : $0.progress) }
    }

    var body: some View {
        VStack(spacing: 10) {
            PetFigure(look: .pet(starter: starter, stage: "adult", variant: route.forms.first?.id ?? route.variant, shiny: false), size: 104, dim: !route.met)
                .padding(.top, 8)
            Text(route.name).font(PixelFont.font(16)).foregroundStyle(Paper.ink).lineLimit(1).minimumScaleFactor(0.8)
            // Who it can become on this path, in its own colour.
            HStack(spacing: 4) {
                ForEach(route.forms) { f in
                    PetFigure(look: .pet(starter: starter, stage: "adult", variant: f.id, shiny: false), size: 34, dim: !route.met)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(route.forms.map(\.name).joined(separator: "、")))
            FeedRings(items: feedItems, tint: tint, shown: shown)
                .accessibilityHidden(true)
            if !route.met && !route.feeds.isEmpty {
                HStack(spacing: 6) {
                    PixelBar(value: shown ? route.progress : 0, color: tint, segments: 10, height: 6)
                    Text(verbatim: "\(Int((route.progress * 100).rounded()))%")
                        .font(PixelFont.font(12)).monospacedDigit()
                        .foregroundStyle(Paper.soft)
                }
                .padding(.horizontal, 6)
                .accessibilityHidden(true)
            }
            PixelGlyph(kind: route.met ? .check : .lock, color: route.met ? Paper.good : Paper.soft.opacity(0.6), size: 16)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(route.met ? Text("已达标") : Text("还没达标"))
            if canEvolve {
                Button("现在进化", action: evolve).mainButtonSmall().disabled(busy)
                    .changeEffect(.shine(duration: 1.2).delay(0.4), value: canEvolve)
            } else {
                Button {
                    setTarget(!isTarget)
                } label: {
                    HStack(spacing: 6) {
                        PixelGlyph(kind: isTarget ? .flag : .plus, color: isTarget ? tint : Paper.ink, size: 12)
                        Text(isTarget ? LocalizedStringKey("目标") : LocalizedStringKey("设为目标"))
                    }
                }
                .otherButtonSmall()
                .tint(isTarget ? tint : nil)
                .disabled(busy)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .pixelBox(fill: isTarget ? tint.opacity(0.2) : Paper.card, border: isTarget ? tint : Paper.soft.opacity(0.45), notch: 8)
        // A form that would raise rarity carries a star in its corner.
        .overlay(alignment: .topLeading) {
            if route.raisesRarity {
                PixelGlyph(kind: .star, color: ItemLook.gold, size: 14)
                    .padding(12)
                    .accessibilityElement(children: .ignore)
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
        .changeEffect(.spray(origin: .top) { PixelGlyph(kind: .star, color: tint, size: 12) }, value: isTarget, isEnabled: isTarget && !reduceMotion)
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
        PixelGlyph(kind: .flag, color: tint, size: 24)
            .shadow(color: tint.opacity(0.45), radius: 4, y: 2)
            .accessibilityHidden(true)
    }
}

/// What feeds a path: one small icon per input in a ring, drawn full in the path's colour once its conditions are met.
private struct FeedRings: View {
    struct Item {
        let icon: String
        /// 0–1: how far that input is toward its bar.
        let progress: Double
    }

    let items: [Item]
    let tint: Color
    let shown: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                VStack(spacing: 3) {
                    PixelIcon(name: item.icon, size: 18)
                        .opacity(item.progress >= 1 ? 1 : 0.55)
                        .frame(width: 28, height: 28)
                        .pixelBox(fill: item.progress >= 1 ? tint.opacity(0.3) : Paper.well.opacity(0.25), border: item.progress >= 1 ? Paper.ink : Paper.soft.opacity(0.4), notch: 2)
                    PixelBar(value: shown ? item.progress : 0, color: tint, segments: 4, height: 3).frame(width: 28)
                        .animation(.smooth(duration: 0.6).delay(0.2 + Double(i) * 0.08), value: shown)
                }
            }
        }
    }
}

/// Step two of growing up (board ㊼): who it becomes on the path picked. One of the path's creatures, already in its
/// colour; the big picture shows the one picked next to how it looks now. 「换条路」 goes back with nothing changed;
/// only 「进化」 counts, and plays the evolution.
private struct FormPicker: View {
    @Bindable var model: AppModel
    let starter: String
    let now: PetFigure.Look
    let route: EvolutionPaths.Route
    @State private var picked: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color { EvolutionPaths.tint(route.variant, starter: starter) }
    private var choice: EvolutionPaths.Form? { route.forms.first { $0.id == picked } ?? route.forms.first }

    var body: some View {
        VStack(spacing: 18) {
            Text("\(route.name)：长成哪一只？")
                .font(PixelFont.font(20)).foregroundStyle(Paper.ink)
                .padding(.top, 24)
            HStack(spacing: 10) {
                ForEach(route.forms) { f in
                    let on = f.id == choice?.id
                    Button {
                        withAnimation(reduceMotion ? Motion.base : .spring(duration: 0.4, bounce: 0.25)) { picked = f.id }
                    } label: {
                        VStack(spacing: 6) {
                            PetFigure(look: .pet(starter: starter, stage: "adult", variant: f.id, shiny: false), size: 84, action: on ? .happy : .idle)
                            Text(f.name).font(PixelFont.font(14)).foregroundStyle(Paper.ink).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .pixelBox(fill: on ? tint.opacity(0.2) : Paper.card, border: on ? Paper.ink : Paper.soft.opacity(0.45), notch: 6)
                        .scaleEffect(on && !reduceMotion ? 1.04 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: picked)
            // Now → then.
            HStack(alignment: .bottom, spacing: 14) {
                PetFigure(look: now, size: 96)
                PixelGlyph(kind: .arrow, color: Paper.soft, size: 18).padding(.bottom, 40)
                PetFigure(look: .pet(starter: starter, stage: "adult", variant: choice?.id ?? route.variant, shiny: false), size: 150)
                    .id(choice?.id)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .pixelBox(fill: Paper.well.opacity(0.25), border: Paper.soft.opacity(0.45), notch: 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(choice?.name ?? ""))
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                Button("换条路") { dismiss() }.otherButtonSmall()
                Spacer(minLength: 0)
                Button("进化") {
                    let form = choice?.id
                    dismiss()
                    Task { await model.evolve(route.variant, form: form) }
                }
                .mainButtonSmall()
                .disabled(model.busy != nil)
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.large])
        .islandPanel()
    }
}

/// The goal form's silhouette at the end of the progress bar (in colour once it's within reach).
private struct GoalMark: View {
    let starter: String
    let variant: String
    let met: Bool

    var body: some View {
        let tint = EvolutionPaths.tint(variant, starter: starter)
        PetFigure(look: .pet(starter: starter, stage: "adult", variant: PetFigure.adultKey(variant), shiny: false), size: 40, dim: !met)
            .frame(width: 52, height: 52)
            .pixelBox(fill: tint.opacity(0.22), border: Paper.ink, notch: 6)
            .overlay(alignment: .topTrailing) {
                PixelGlyph(kind: .flag, color: tint, size: 12)
                    .offset(x: 3, y: -5)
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
                Rectangle()
                    .fill(shown && i < days ? Paper.good : Paper.well.opacity(0.55))
                    .frame(maxWidth: 14, minHeight: 6, maxHeight: 6)
                    .animation(.smooth(duration: 0.3).delay(Double(i) * 0.02), value: shown)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum BadgeLook {
    /// The pixel icon of a badge (see PixelIcon).
    static func pixel(_ id: String) -> String {
        let table: [String: String] = [
            "place.wind-hill": "Mist", "place.rock-camp": "Mine", "place.thunder-peak": "Explosion",
            "treasure": "Money", "challenges": "Ring", "dex": "Scroll", "boss": "Armor",
            "spar": "Punch", "squad": "Talk", "active": "Sun", "adult": "Upgrade",
            "climber": "DefenseUpgrade", "half-marathon": "Boot", "twenty-k": "Boot",
            "good-sleep-week": "Moon", "stand-tall": "Helmet", "fruit": "Harvest",
            "keepsakes": "Bag", "early-bird": "Potion", "weekend-walker": "Plant",
            "shiny-hunter": "Vision",
        ]
        return table[id] ?? "Amulet"
    }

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
                        PixelIcon(name: f.pixel, size: 20).opacity(on ? 1 : 0.55)
                        Text(f.name).font(PixelFont.font(14))
                    }
                    .foregroundStyle(on ? Paper.ink : Paper.soft)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .pixelBox(fill: on ? Paper.well.opacity(0.55) : Paper.card.opacity(0.5), border: on ? Paper.ink : Paper.soft.opacity(0.35), notch: 4)
                    .contentShape(.rect)
                }
                .buttonStyle(PressScale())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: facet)
    }
}

/// The way ahead (docs/design/39 §1.6): where it is now, lit, then the shadows of what's next, each with about how
/// many days from today. A baby sees both steps; the adult's shadow keeps a "?" until a path is chosen.
private struct GrowthRoad: View {
    let starter: String
    let stage: String
    let look: PetFigure.Look
    /// A grown form to draw as the adult's shadow (the plain path's first).
    let adultForm: String?
    let next: Int
    let adult: Int?
    let shown: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            step(PetFigure(look: look, size: 52), days: nil)
            arrow
            if stage == "baby" {
                step(PetFigure(look: .pet(starter: starter, stage: "juvenile", variant: nil, shiny: false), size: 52, dim: true), days: next)
                arrow
                step(adultShadow, days: adult)
            } else {
                step(adultShadow, days: next)
            }
        }
        .frame(maxWidth: .infinity)
        .surface()
        .opacity(shown ? 1 : 0)
        .animation(Motion.slow, value: shown)
    }

    private var adultShadow: some View {
        PetFigure(look: .pet(starter: starter, stage: "adult", variant: adultForm, shiny: false), size: 60, dim: true)
            .overlay { PixelGlyph(kind: .question, color: Paper.card, size: 16) }
    }

    private var arrow: some View {
        PixelGlyph(kind: .arrow, color: Paper.soft, size: 12).padding(.bottom, 30)
    }

    private func step<V: View>(_ figure: V, days: Int?) -> some View {
        VStack(spacing: 6) {
            figure.frame(height: 60)
            Group {
                if let days { days == 0 ? Text("可以进化") : days == 1 ? Text("明天") : Text("≈ \(days) 天") }
                else { Text("现在") }
            }
            .font(PixelFont.font(12)).monospacedDigit()
            .foregroundStyle(days == nil ? Paper.ink : Paper.soft)
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}
