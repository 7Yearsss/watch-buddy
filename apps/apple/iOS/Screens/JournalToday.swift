import Pow
import PulselingKit
import StoreKit
import SwiftUI

/// The journal's Today page (docs/design/16, "1 今天"; laid out by docs/design/42): at a glance the pet's line, the
/// morning's readiness and three rings (steps to the wish, training to enough, last night's sleep), each opening its
/// professional view; then what there's something to do about, the week, and the rest folded under "更多". The
/// morning's draw plays by itself the first time on a new morning, then folds into "last night". Drawn on the
/// journal's paper, so always in its light inks.
struct JournalToday: View {
    @Bindable var model: AppModel
    let view: PetView
    @AppStorage("storySeen") private var storySeen = ""
    /// The morning the tally has been printed for; a new morning prints it again, line by line.
    @AppStorage("tallySeen") private var tallySeen = ""
    @State private var printed = 0
    @State private var printing = false
    @AppStorage(FirstDay.key) private var firstDay = FirstDay.over
    /// The notice board, opened from the care card.
    @State private var boardShown = false
    @State private var showStory = false
    /// This morning's growth-step gifts (docs/design/33), opened once after the morning story; a two-option skill gift
    /// left unpicked comes back until it's picked or the next morning takes it.
    @State private var openingGifts: [GiftLook] = []
    @AppStorage("giftsOpenedFor") private var giftsOpenedFor = ""
    @State private var openLetter: String?
    /// The professional views (docs/design/42 §5) and the training ring's card.
    @State private var bodyShown = false
    @State private var stepsShown = false
    @AppStorage(StepGoal.key) private var stepGoal = 0
    @State private var trainShown = false
    /// Folded rows under "更多" that are open; last night starts open in the morning, while the tally prints.
    @State private var opened: Set<String> = Calendar.current.component(.hour, from: .now) < 12 ? ["night"] : []
    /// Your usual running step total at each hour's end, for the steps ring's word.
    @State private var usualByHour: [ClosedRange<Double>] = []
    /// Milestones whose balloon has played (ids, comma separated), and the one on screen.
    @AppStorage("milestonesSeen") private var milestonesSeen = ""
    @State private var moment: Moment?
    /// Last week's report (docs/design/52 §5.2): once per week, after the morning's draw and any milestone.
    @State private var weekReport: WeekReport?
    /// Talking with it (docs/design/24): fixed replies for everyone, the model's with Plus and AI allowed.
    @State private var chatShown = false
    struct Moment: Identifiable { let id: String; let n: Int }
    @State private var visitWords: String?
    /// The soft Plus invitation: the day it was last put away, and the store sheet it opens.
    @AppStorage(PlusInviteRest.key) private var inviteAway = ""
    @State private var plusShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.requestReview) private var requestReview
    /// The app version the system's rating prompt was last asked for (once per version, after the first evolution).
    @AppStorage("review.askedVersion") private var reviewAsked = ""

    private var morning: Bool { Calendar.current.component(.hour, from: .now) < 12 }
    /// An easy day (§5.4): the phone read a period day today; the stimulus lines ease off as on a low morning.
    private var easyDay: Bool { model.todayRow?.easyDay == true }

    /// Body weather (§5.2), only when it isn't clear.
    @ViewBuilder private var weather: some View {
        if let w = view.fitness?.weather, w.level > 0 {
            WeatherStrip(level: w.level, signals: w.signals.map { .init(id: $0.id.rawValue, delta: $0.delta) }, resting: view.rest != nil) {
                Task { await model.setRest("sick") }
            }
        }
    }

    var body: some View {
        ScrollView {
            // docs/design/42: at a glance first (the pet's line, readiness, three rings), what to do only when there is
            // something, the week, then the rest folded; a tap on readiness or a ring opens its professional view.
            VStack(alignment: .leading, spacing: 14) {
                header
                scene
                morningRecap
                if giftsReady {
                    Button(action: openGifts) { journalLink("步数礼物", icon: "Gift") }
                        .buttonStyle(PressScale())
                }
                if firstDay != FirstDay.over {
                    FirstDayStamps(done: FirstDay.done(firstDay))
                } else if UserDefaults.standard.bool(forKey: Unlocks.newbieKey), (1...7).contains(Int(view.dayNumber)) {
                    FirstWeekPath(day: Int(view.dayNumber))
                }
                rings
                if let r = view.fitness?.readiness {
                    ReadinessSummary(score: r.score, grade: r.grade.rawValue, parts: bodyParts, advice: advice) { bodyShown = true }
                }
                todo
                if let kind = invite {
                    PlusInvite(kind: kind) {
                        Analytics.event("plus_invite_opened", ["kind": kind])
                        plusShown = true
                    } putAway: {
                        Analytics.event("plus_invite_put_away", ["kind": kind])
                        inviteAway = DayKey.string(.now)
                    }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                    .onAppear { Analytics.event("plus_invite_shown", ["kind": kind]) }
                }
                if let rings = guideRings {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "本周")
                        GuideRings(rings: rings, beans: view.fitness?.targets.beans ?? 30, days: weekDots,
                                   streak: view.fitness?.streak.weeks ?? 0, keepDays: view.fitness?.streak.keepDays ?? 3,
                                   freezes: view.fitness?.streak.freezes ?? 0,
                                   freezePrice: view.fitness?.streak.freezePrice ?? 40, wallet: view.world?.beans ?? 0) {
                            Task { await model.lure(.buy(item: "freeze")); JournalSound.world("coin") }
                        }
                    }
                }
                if let report = WeekReport.last(view) {
                    Button { weekReport = report } label: {
                        journalLink("上周报告", icon: "Calendar")
                    }
                    .buttonStyle(PressScale())
                }
                more
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
            .animation(reduceMotion ? nil : Motion.base, value: view.rest?.days)
            .animation(reduceMotion ? nil : Motion.base, value: needy)
            .animation(reduceMotion ? Motion.fast : Motion.base, value: invite)
        }
        .scrollIndicators(.hidden)
        .task(id: view.world?.visits?.first?.date) {
            guard let day = view.world?.visits?.first?.date else { return }
            let text = await model.line("visit", key: day)
            withAnimation(Motion.base) { visitWords = text }
        }
        .sheet(isPresented: $bodyShown) {
            if let r = view.fitness?.readiness, let f = view.fitness {
                ReadinessSheet(score: r.score, grade: r.grade.rawValue, advice: advice, night: Self.nightLabel(r.date),
                               parts: bodyParts, deep: r.deep, rem: r.rem,
                               load: f.load.map { (ratio: $0.ratio, trend: $0.trend.rawValue, week: $0.week, usual: $0.usual, trimp: $0.unit.rawValue == "trimp") },
                               vo2: f.vo2.map(\.value), vo2Best: f.vo2Best)
                    .presentationDetents([.large])
                    .presentationBackground(Paper.sheet)
                    .environment(\.colorScheme, .light)
            }
        }
        .onAppear { takeStepsAsk() }
        .onChange(of: model.showSteps) { _, _ in takeStepsAsk() }
        .sheet(isPresented: $stepsShown) {
            StepsSheet(model: model, view: model.view ?? view, target: stepTarget, wishTarget: walkTarget != nil)
                .presentationDetents([.large])
                .presentationBackground(Paper.sheet)
                .environment(\.colorScheme, .light)
        }
        .sheet(isPresented: $trainShown) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "有效训练", trailing: easyDay ? String(localized: "🌙 轻松日") : nil)
                    if let f = view.fitness {
                        stimulus(effective: f.stimulus.effective, enough: f.stimulus.enough, over: f.stimulus.over, estimate: f.stimulus.estimate,
                                 trimp: f.stimulus.unit.rawValue == "trimp", perMinute: f.stimulus.perMinute,
                                 grewOn: f.grew?.date, grewLevel: f.grew?.level.rawValue)
                    }
                }
                .padding(16)
            }
            .foregroundStyle(Paper.ink)
            .environment(\.inJournal, true)
            .presentationDetents([.medium, .large])
            .presentationBackground(Paper.sheet)
            .environment(\.colorScheme, .light)
        }
        .sheet(isPresented: $plusShown) { PlusSheet(model: model) }
        .sheet(isPresented: $boardShown) {
            OutingSheet(model: model, view: model.view ?? view)
                .presentationDetents([.large])
                .presentationBackground(Paper.card)
        }
        .foregroundStyle(Paper.ink)
        .environment(\.colorScheme, .light)
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showStory) {
            if let card = view.card {
                MorningStory(card: card, display: view.display, startPage: model.storyPage, autoplay: model.fixedScreen == nil) { showStory = false }
                    .onAppear { Analytics.event("morning_story") }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { !openingGifts.isEmpty }, set: { if !$0 { openingGifts = [] } })) {
            GiftSheet(gifts: openingGifts, display: view.display, pick: { skill in Task { await model.pickGift(skill) } }) { openingGifts = [] }
                .onAppear { Analytics.event("step_gifts", ["n": openingGifts.count]) }
        }
        .sheet(item: $openLetter) { date in
            if let letter = view.letters.first(where: { $0.date == date }) {
                LetterSheet(date: letter.date, text: letter.text, look: .init(view.display), plus: model.account?.plus == true,
                            words: model.account?.plus == true ? { await model.line("weekly", key: letter.date) } : nil)
                    .task { await model.readLetter(date) }
            }
        }
        .onChange(of: model.pendingOpen, initial: true) { _, target in
            guard let target else { return }
            model.pendingOpen = nil
            if target == "morning", view.card != nil { showStory = true }
            if target.hasPrefix("letter:") { openLetter = String(target.dropFirst("letter:".count)) }
        }
        .task { await model.loadMorningLine() }
        .fullScreenCover(item: $weekReport) { r in
            WeekReportView(report: r, look: .init(view.display)) { weekReport = nil }
                .onAppear { Analytics.event("week_report") }
        }
        // After the draw (or at once if it's been seen), the tally prints.
        .task(id: showStory) { await printTally() }
        .task(id: view.card?.date) {
            // The draw plays by itself the first time the journal opens on a new morning.
            guard let card = view.card, model.fixedScreen == "story" || (model.fixedScreen == nil && storySeen != card.date) else { return }
            try? await Task.sleep(for: .milliseconds(model.tour ? 300 : 500))
            guard !Task.isCancelled else { return }
            storySeen = card.date
            showStory = true
        }
        // While the page is open, steps keep up (every half minute).
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await model.refreshToday()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("今天").font(PixelFont.font(24))
                .padding(.leading, JournalCloseButton.width)
            Spacer()
            Beans(n: view.world?.beans ?? 0, today: model.beansToday)
                .nameTag("心跳豆", id: "beans")
        }
        .padding(.top, 8)
        // A milestone that came this morning (or yesterday) gets its balloon once, after the morning's draw.
        .task(id: "\(showStory)|\(openingGifts.isEmpty)|\(weekReport == nil)|\(view.today)") {
            guard !showStory, moment == nil, openingGifts.isEmpty, weekReport == nil, model.fixedScreen == nil else { return }
            if let card = view.card, storySeen != card.date { return }
            guard let m = pendingMilestone else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, !showStory, openingGifts.isEmpty, weekReport == nil else { return }
            milestonesSeen = (milestonesSeen.split(separator: ",").map(String.init) + [m.id]).suffix(40).joined(separator: ",")
            moment = Moment(id: m.id, n: m.n)
        }
        .sheet(isPresented: $chatShown) {
            TalkSheet(model: model, view: view)
        }
        .fullScreenCover(item: $moment) { m in
            MilestoneMoment(id: m.id, n: m.n, look: .init(view.display)) {
                moment = nil
                // The first evolution is the happiest moment there is: the system's own rating prompt, once per version
                // (the system itself shows it at most three times a year).
                let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
                if m.id == "juvenile", !model.demo, reviewAsked != version {
                    reviewAsked = version
                    Task {
                        try? await Task.sleep(for: .seconds(1.2))
                        requestReview()
                    }
                }
            }
        }
    }

    private var pendingMilestone: Moment? {
        let seen = Set(milestonesSeen.split(separator: ",").map(String.init))
        guard let today = QualityCalendar.parse(view.today), let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today) else { return nil }
        let since = QualityCalendar.key(yesterday)
        return (view.milestones ?? []).last { $0.date >= since && !seen.contains($0.id) }.map { Moment(id: $0.id, n: $0.n) }
    }

    /// The tally (the morning's shipping slip): how it slept, how much it grew, what the visitors left, what it
    /// brought home and what it says, printed a line at a time the first time on a new morning. Tap to play the draw again.
    static func nightWord(_ icon: String) -> LocalizedStringKey {
        switch icon {
        case "good": "睡得好"
        case "ok": "还行"
        case "short": "偏少"
        default: "没戴表"
        }
    }

    private func lastNight(_ card: MorningCard, titled: Bool = true) -> some View {
        let home = tallyHome()
        var rows: [AnyView] = []
        // Last night against a good night (docs/design/39 §2.4): a ring round the night's icon, full and green at the line.
        let slept = view.calendar.last?.sleep.map(Double.init)
        let need = Double(view.beanRules?.goodNightAt ?? 420)
        rows.append(AnyView(HStack(spacing: 10) {
            ZStack {
                if let slept {
                    Circle().stroke(Paper.night.opacity(0.15), lineWidth: 4)
                    Circle().trim(from: 0, to: min(1, slept / need))
                        .stroke(slept >= need ? Paper.good : Paper.night, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                PixelIcon(name: Self.nightIcon(card.night.icon.rawValue), size: slept == nil ? 28 : 20)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                // A word for the night, not the pet's sentence (that stays for VoiceOver and the morning story).
                Text(Self.nightWord(card.night.icon.rawValue)).font(.headline).lineLimit(1)
                    .accessibilityLabel(Text(card.night.text))
                if let slept {
                    Text(verbatim: "\(Self.hours(slept)) / \(Self.hours(need))").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("+\(Int(card.gain.rounded()))")
                    .font(PixelFont.font(24).monospacedDigit())
                    .foregroundStyle(Paper.good)
                    .accessibilityLabel(Text("成长 +\(Int(card.gain.rounded()))"))
                // Yesterday's growth crossed a level (docs/design/49 §A): the new level, named.
                if let from = card.levelFrom, let to = card.levelTo, to > from {
                    Text("升级 Lv \(to)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(Paper.card)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Paper.good, in: Capsule())
                }
            }
        }))
        rows.append(AnyView(GrowthBar(from: card.from, to: card.to)))
        if card.surprise.kind != .small {
            rows.append(AnyView(HStack(spacing: 6) {
                PixelIcon(name: card.surprise.kind == .capture ? "OrbLight" : "Vision", size: 20)
                Text(card.surprise.label).font(.subheadline.weight(.semibold))
            }))
        }
        if let home {
            rows.append(AnyView(HStack(spacing: 8) {
                // What it brought home from its outing: the bag, then what's in it.
                if let bag = UIImage(named: "world-i-bag") {
                    Image(uiImage: bag).interpolation(.none).resizable().scaledToFit().frame(width: 22, height: 22)
                }
                if let item = home.found, let ui = UIImage(named: "world-i-\(item)") {
                    Image(uiImage: ui).interpolation(.none).resizable().scaledToFit().frame(width: 22, height: 22)
                }
                Spacer()
                if home.beans > 0 { BeanIcon(size: 14); Text(verbatim: "+\(home.beans)").font(.subheadline.weight(.bold).monospacedDigit()) }
            }))
        }
        if let line = model.morningLine {
            rows.append(AnyView(HStack(alignment: .top, spacing: 8) {
                PetFigure(look: PetFigure.Look(view.display), size: 30)
                Text(line).font(.subheadline).foregroundStyle(Paper.soft).fixedSize(horizontal: false, vertical: true)
            }))
        }
        return VStack(alignment: .leading, spacing: 10) {
            if titled { SectionHeader(title: "昨晚") }
            Button { showStory = true } label: {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(rows.indices, id: \.self) { n in
                        rows[n]
                            .opacity((tallySeen == card.date && !printing) || printed > n ? 1 : 0)
                            .offset(y: (tallySeen == card.date && !printing) || printed > n ? 0 : 6)
                    }
                }
                .paperCard()
            }
            .buttonStyle(PressScale())
            .accessibilityHint(Text("再看一遍早上开奖"))
        }
    }

    /// What it brought home from its last outing, if that was since yesterday.
    private func tallyHome() -> (found: String?, beans: Int)? {
        guard let b = view.world?.back, Date().timeIntervalSince1970 * 1000 - b.at < 40 * 3600 * 1000, b.beans > 0 || b.found != nil else { return nil }
        return (b.found ?? nil, b.beans)
    }

    /// Prints the tally's lines one after another, once per morning, after the draw has played.
    private func printTally() async {
        guard let card = view.card, !showStory, tallySeen != card.date, storySeen == card.date else { return }
        try? await Task.sleep(for: .milliseconds(700))
        guard !showStory, !Task.isCancelled else { return }
        tallySeen = card.date
        if reduceMotion { return }
        printing = true
        printed = 0
        defer { printing = false }
        for n in 1...8 {
            withAnimation(.spring(duration: 0.3, bounce: 0.1)) { printed = n }
            JournalSound.paper()
            try? await Task.sleep(for: .milliseconds(260))
            if Task.isCancelled { return }
        }
    }

    /// Who came yesterday to what was set out: each one, its hearts, and what it left.
    private var visitors: some View {
        let list = view.world?.visits ?? []
        let hearts = Dictionary((view.world?.hearts ?? []).map { ($0.species, $0.n) }, uniquingKeysWith: max)
        return ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(Array(list.enumerated()), id: \.offset) { _, v in
                    VStack(spacing: 4) {
                        PetFigure(look: .wild(id: v.species, caught: true), size: 56)
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { k in
                                PixelGlyph(kind: .heart, color: Color(red: 0.86, green: 0.3, blue: 0.35), filled: k < (hearts[v.species] ?? 0), size: 10)
                            }
                        }
                        HStack(spacing: 3) {
                            if v.beans > 0 { BeanIcon(size: 11); Text(verbatim: "+\(v.beans)").font(.caption2.weight(.bold)) }
                            if let item = v.item, let ui = UIImage(named: "world-i-\(item)") {
                                Image(uiImage: ui).interpolation(.none).resizable().scaledToFit().frame(width: 14, height: 14)
                            }
                        }
                        .frame(height: 14)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .scrollIndicators(.hidden)
        .paperCard(padding: 10)
    }

    /// Its word about the guest of the day (kept by the server; nothing shows until it has one).
    @ViewBuilder private var visitLine: some View {
        if let words = visitWords {
            Text(words)
                .font(.system(.footnote, design: .serif).italic())
                .foregroundStyle(Paper.ink.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .transition(.opacity.combined(with: .offset(y: 4)))
        }
    }

    // MARK: - At a glance (docs/design/42 §3)

    /// The pet on its page, its line for the day over it, and talking to it from its corner.
    private var scene: some View {
        JournalScene(page: .today, pet: .init(view.display))
            .overlay(alignment: .top) {
                if let line = headline {
                    line.font(.subheadline.weight(.heavy))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Paper.card))
                        .padding(.top, 10)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button { chatShown = true } label: {
                    PixelIcon(name: "Talk", size: 22)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Paper.card))
                }
                .buttonStyle(PressScale())
                .padding(8)
                .accessibilityLabel(Text("和它聊聊"))
            }
    }

    @ViewBuilder
    private var morningRecap: some View {
        if let card = view.card, let highlight = card.highlights.first, !highlight.isEmpty {
            Button { showStory = true } label: {
                HStack(spacing: 10) {
                    PixelIcon(name: "Scroll", size: 24)
                        .frame(width: 36, height: 36)
                        .background(Paper.good.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("今天早上").font(.caption.weight(.semibold)).foregroundStyle(Paper.soft)
                        Text(highlight).font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Paper.soft)
                        .accessibilityHidden(true)
                }
                .padding(10)
                .background(Paper.card, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(PressScale())
            .accessibilityElement(children: .combine)
        }
    }

    /// The day in a few words, from rules: resting, an easy day, the body's weather, then readiness.
    private var headline: Text? {
        if view.rest != nil { return Text("在休息") }
        if easyDay { return Text("轻松日 · 慢慢来") }
        if let w = view.fitness?.weather, w.level >= 2 { return Text("有点累 · 歇歇吧") }
        switch view.fitness?.readiness?.grade.rawValue {
        case "high": return Text("状态好 · 适合练")
        case "ok": return Text("一般 · 动一动")
        case "low": return Text("该歇歇 · 歇着也算")
        default: return nil
        }
    }

    private var bodyParts: [BodyPart] {
        (view.fitness?.readiness?.parts ?? []).map { p in
            BodyPart(key: p.key.rawValue, value: p.value, usual: p.usual, score: p.score,
                     band: p.band.flatMap { $0.count == 2 && $0[0] <= $0[1] ? $0[0]...$0[1] : nil }, week: p.week)
        }
    }

    /// What to do with the day: how many more minutes of training get it to "enough" (the stimulus lines, in guide
    /// minutes), done once it's there; resting counts on a low morning.
    private var advice: Text? {
        guard let f = view.fitness else { return nil }
        if view.rest != nil { return nil }
        if f.readiness?.rest == true { return Text("歇着也算 +\(view.beanRules?.workout ?? 5)") }
        let per = Double(max(1, f.stimulus.perMinute))
        let k = easyDay ? 0.6 : 1.0
        let done = StimulusCard.load(model.todayRow, trimp: f.stimulus.unit.rawValue == "trimp", perMinute: per)
        let enough = Double(f.stimulus.enough) * k
        if done >= enough { return Text("今天练够了") }
        let round5 = { (x: Double) in max(5, Int((x / 5).rounded()) * 5) }
        let lo = round5(max(0, Double(f.stimulus.effective) * k - done) / per)
        let hi = round5((enough - done) / per)
        if done >= Double(f.stimulus.effective) * k || lo >= hi { return Text("再练 \(hi) 分就够") }
        return Text("建议 · 练 \(lo)–\(hi) 分")
    }

    /// Talk asked for the steps (docs/design/45): open the sheet once.
    private func takeStepsAsk() {
        guard model.showSteps else { return }
        model.showSteps = false
        stepsShown = true
    }

    /// The walking wish, else your own goal, else the guideline's day.
    private var stepTarget: Double { walkTarget ?? Double(stepGoal > 0 ? stepGoal : view.fitness?.targets.stepsAt ?? 7000) }

    /// Steps, training and last night (§3.4), each as a ring towards its goal with a word against your usual.
    private var rings: some View {
        let steps = model.stepsSoFar ?? 0
        let hour = Calendar.current.component(.hour, from: .now)
        // Against your usual at this hour when the phone has it; else against your usual day once the day is past it.
        let stepWord: (LocalizedStringKey, Color)? = {
            if usualByHour.indices.contains(hour) {
                let r = usualByHour[hour]
                return steps > r.upperBound ? ("比平常多", Paper.good) : steps < r.lowerBound ? ("比平常少", Paper.fire) : ("平常", Paper.soft)
            }
            if let r = Self.band(view.fitness?.usualRange.steps), steps > r.upperBound { return ("比平常多", Paper.good) }
            return nil
        }()
        let f = view.fitness
        let per = Double(max(1, f?.stimulus.perMinute ?? 1))
        let k = easyDay ? 0.6 : 1.0
        let load = f.map { StimulusCard.load(model.todayRow, trimp: $0.stimulus.unit.rawValue == "trimp", perMinute: per) } ?? 0
        let enough = Double(f?.stimulus.enough ?? 0) * k
        let slept = view.calendar.last?.sleep.map(Double.init)
        let need = Double(view.beanRules?.goodNightAt ?? 420)
        let wishKept = view.wish.map { $0.kind == "walk" && ($0.kept == true || steps >= $0.target) } ?? false
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        return layout {
            TodayRing(icon: "Boot", tint: Paper.walk, progress: steps / max(1, stepTarget), value: Self.short(steps), name: "步数",
                      goal: walkTarget != nil ? String(localized: "心愿 \(Self.short(stepTarget))") : String(localized: "目标 \(Self.short(stepTarget))"),
                      word: stepWord?.0, wordColor: stepWord?.1 ?? Paper.soft, kept: wishKept) { stepsShown = true }
            TodayRing(icon: "Workout", tint: Paper.fire, progress: enough > 0 ? load / enough : 0,
                      value: String(localized: "\(Int((load / per).rounded())) 分"), name: "有效训练",
                      goal: enough > 0 ? String(localized: "够了 \(Int((enough / per).rounded()))") : nil,
                      word: enough > 0 && load >= enough ? "够了" : nil, wordColor: Paper.good) { trainShown = true }
            TodayRing(icon: "Moon", tint: Paper.night, progress: slept.map { $0 / need } ?? 0, value: slept.map { Self.hours($0) }, name: "昨晚睡眠",
                      goal: slept.map { _ in String(localized: "好觉 \(Self.hours(need))") },
                      word: slept.map { s -> LocalizedStringKey in s >= need ? "睡够了" : "偏少" }, wordColor: (slept ?? 0) >= need ? Paper.good : Paper.fire,
                      enabled: view.fitness?.readiness != nil) { bodyShown = true }
        }
        .padding(4)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: 8))
        .fixedSize(horizontal: false, vertical: true)
        .task { if usualByHour.isEmpty { usualByHour = await model.usualStepsByHour() } }
    }

    /// Something needs it: hungry, dirty or low (under 40 of 100).
    private var needy: Bool {
        guard view.world?.needs != nil else { return false }
        let n = Needs(view.world, demo: model.demo)
        return min(n.full, n.clean, n.mood) < 40
    }

    /// What there's something to do about (§3.5), and only then: resting, a heavy body, a wish that isn't steps, an
    /// unread letter, a need.
    @ViewBuilder private var todo: some View {
        let otherWish = view.wish.flatMap { $0.kind == "walk" ? nil : $0 }
        let bad = (view.fitness?.weather?.level ?? 0) > 0
        if view.rest != nil || bad || otherWish != nil || hasUnread || needy {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "要做的")
                if let r = view.rest {
                    RestBanner(why: r.why.rawValue, days: r.days, maxDays: r.maxDays) { Task { await model.setRest(nil) } }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                weather
                if let wish = otherWish { wishCard(kind: wish.kind, target: wish.target, text: wish.text, kept: wish.kept) }
                if hasUnread { letters }
                if needy { CareCard(model: model, view: view) { boardShown = true } }
            }
            .transition(.opacity)
        }
    }

    /// The rest, folded (§3.7): a row each with one number; open in place.
    private var more: some View {
        let echoesUp = model.echoesToday.values.filter { $0 > 0.05 }.count
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "更多")
            if let card = view.card {
                MoreRow(title: "昨晚", value: Text(verbatim: "+\(Int(card.gain.rounded()))").foregroundColor(Paper.good), open: binding("night")) {
                    lastNight(card, titled: false)
                }
            }
            if !needy, view.world?.needs != nil {
                MoreRow(title: "它现在", value: nil, open: binding("care")) {
                    CareCard(model: model, view: view) { boardShown = true }
                }
            }
            if let visits = view.world?.visits, !visits.isEmpty {
                MoreRow(title: "昨天来做客", value: Text(verbatim: "\(visits.count)"), open: binding("visits")) {
                    VStack(alignment: .leading, spacing: 8) {
                        visitors
                        visitLine
                    }
                }
            }
            if !model.echoesToday.isEmpty {
                MoreRow(title: "八项和平常比", value: echoesUp > 0 ? Text("\(echoesUp) 项偏多").foregroundColor(Paper.soft) : nil, open: binding("echo")) {
                    EchoCard(echoes: model.echoesToday, names: typeNames)
                }
            }
            if !view.letters.isEmpty, !hasUnread {
                MoreRow(title: "信", value: Text(verbatim: "\(view.letters.count)"), open: binding("letters")) { letters }
            }
            evolutionRow
        }
    }

    private func binding(_ key: String) -> Binding<Bool> {
        Binding { opened.contains(key) } set: { on in
            if on { opened.insert(key) } else { opened.remove(key) }
        }
    }

    /// "11/21 夜" for the night readiness reads.
    static func nightLabel(_ date: String) -> String {
        guard let d = QualityCalendar.parse(date) else { return date }
        return String(localized: "\(d.formatted(.dateTime.month(.defaultDigits).day())) 夜 · Apple Watch")
    }

    /// The next form and about when (§1.6). Baby: the juvenile's shadow. Juvenile: the form it's aiming at, else the
    /// path furthest along.
    @ViewBuilder private var evolutionRow: some View {
        let d = view.display
        let e = d.evolution
        if let eta = e.eta, e.nextStage != nil {
            EvolutionRow(look: nextLook, progress: e.progress, days: eta.days, byDays: eta.by.rawValue == "days",
                         gain: e.todayGain, points: (e.points, e.threshold), morning: view.today) { model.tab = .pet }
        }
    }

    private var nextLook: PetFigure.Look {
        let d = view.display
        let e = d.evolution
        let starter = d.starter.rawValue
        if e.nextStage?.rawValue == "juvenile" { return .pet(starter: starter, stage: "juvenile", variant: nil, shiny: false) }
        var best = e.options.first { $0.variant == e.target }
        if best == nil {
            let paths = e.options.filter { $0.variant != "pure" }
            best = paths.max { $0.progress < $1.progress } ?? e.options.first
        }
        return .pet(starter: starter, stage: "adult", variant: best?.forms.first?.id, shiny: false)
    }

    /// Today's stimulus: the server's lines for today, and today's load as the phone reads it (TRIMP, or guide minutes
    /// × perMinute when the lines are in minutes). The stamp only for the night just gone.
    private func stimulus(effective: Int, enough: Int, over: Int, estimate: Bool, trimp: Bool, perMinute: Int, grewOn: String?, grewLevel: String?) -> some View {
        let per = Double(perMinute)
        let row = model.todayRow
        // An easy day eases the lines like a low morning (×0.6); the server's lines don't know about today yet.
        let k = easyDay ? 0.6 : 1.0
        let load = StimulusCard.load(row, trimp: trimp, perMinute: per)
        let sessions: [StimulusCard.Session] = (row?.workouts ?? []).compactMap { w in
            guard let start = w.start else { return nil }
            return .init(start: start, load: trimp ? (w.trimp ?? 0) : w.minutes * per, activity: w.activity, kind: w.kind)
        }
        let fresh = grewOn.map { StimulusCard.isYesterday($0, today: view.today) } ?? false
        return StimulusCard(lines: .init(effective: Double(effective) * k, enough: Double(enough) * k, over: Double(over) * k, estimate: estimate, perMinute: per),
                            load: load, sessions: sessions, grew: fresh ? grewLevel : nil)
    }

    /// The week so far against the guidelines: the server's settled days plus today as the phone reads it.
    private var guideRings: [GuideRings.Ring]? {
        guard let f = view.fitness else { return nil }
        let t = f.targets
        let today = model.todayRow
        let minutes = (today?.highIntensityMinutes ?? 0) + (today?.highHrZoneMinutes ?? 0)
        let strength = (today?.strengthMinutes ?? 0) >= Double(t.strengthAt) ? 1 : 0
        let steps = (today?.steps ?? 0) >= Double(t.stepsAt) ? 1 : 0
        return [
            .init(key: "minutes", done: f.week.minutes + Int(minutes.rounded()), target: t.minutes),
            .init(key: "strength", done: f.week.strengthDays + strength, target: t.strengthDays),
            .init(key: "steps", done: f.week.stepDays + steps, target: t.stepDays),
            .init(key: "nights", done: f.week.nights, target: t.nights),
        ]
    }

    private var giftsReady: Bool {
        !view.steps.gifts.isEmpty
            && (giftsOpenedFor != view.today || view.steps.gifts.contains { ($0.options?.count ?? 0) > 1 })
    }

    private func journalLink(_ title: LocalizedStringKey, icon: String) -> some View {
        HStack(spacing: 10) {
            PixelIcon(name: icon, size: 22).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: 8))
    }

    /// Keep a pending choice available after the gift has been opened.
    private func openGifts() {
        guard openingGifts.isEmpty, giftsReady else { return }
        let again = giftsOpenedFor == view.today
        giftsOpenedFor = view.today
        openingGifts = view.steps.gifts.enumerated().compactMap { i, g in
            let options = (g.options ?? []).map {
                GiftOption(skill: $0.skill, name: $0.skillName, echo: $0.echo, learn: $0.learn, stars: Int($0.stars))
            }
            if again && options.count < 2 { return nil }
            return GiftLook(date: g.date, index: i, kind: g.kind.rawValue, echo: g.echo, skill: g.skill, skillName: g.skillName, stars: g.stars,
                            learned: g.learned, item: g.item, itemName: g.itemName, beans: g.beans, options: options)
        }
    }

    /// Monday to Sunday: the server's settled days, today as the phone reads it (it helped a ring), the rest not yet.
    private var weekDots: [Bool?] {
        guard let s = view.fitness?.streak, let today = QualityCalendar.parse(view.today) else { return [] }
        let cal = Calendar(identifier: .iso8601)
        guard let monday = cal.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        let lit = Dictionary(s.days.map { ($0.date, $0.lit) }, uniquingKeysWith: { a, _ in a })
        let todayLit = model.todayLit
        return (0..<7).map { i -> Bool? in
            guard let d = cal.date(byAdding: .day, value: i, to: monday) else { return nil }
            if cal.isDate(d, inSameDayAs: today) { return todayLit ? true : nil }
            if d > today { return nil }
            return lit[QualityCalendar.key(d)] ?? false
        }
    }

    /// Which soft Plus invitation to show today, if any: the server's pick, never to a Plus player, and not within three
    /// days of the last one put away.
    private var invite: String? {
        guard model.account?.plus != true, let kind = view.invite?.rawValue, PlusInviteRest.showing(putAway: inviteAway) else { return nil }
        return kind
    }
    private var hasUnread: Bool { view.letters.contains { !$0.read } }

    private var letters: some View {
        LettersSection(letters: view.letters.map { .init(date: $0.date, read: $0.read) }, plus: model.account?.plus == true) { openLetter = $0 }
    }

    /// Today's wish: what it hopes for, how far along, and a stamp once kept.
    private func wishCard(kind: String, target: Double, text: String, kept wasKept: Bool?) -> some View {
        let progress: Double? = kind == "walk" ? min(1, (model.stepsSoFar ?? 0) / max(1, target)) : nil
        let kept = wasKept == true || progress == 1
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(.headline).fixedSize(horizontal: false, vertical: true)
                if let progress {
                    let walked = model.stepsSoFar ?? 0
                    PixelBar(value: progress, color: Paper.walk, segments: 20, height: 10)
                        .overlay(alignment: .leading) {
                            // Your usual day's steps, as a tick on the bar.
                            if let usual = view.usual?.steps, usual > 0, usual < target {
                                GeometryReader { g in
                                    Rectangle().fill(Paper.ink).frame(width: 2, height: 16)
                                        .offset(x: g.size.width * usual / target - 1, y: -3)
                                }
                            }
                        }
                    HStack {
                        Text(verbatim: "0")
                        Spacer()
                        Text(verbatim: Self.short(target))
                    }
                    .overlay(alignment: .leading) {
                        if let usual = view.usual?.steps, usual / target > 0.15, usual / target < 0.85 {
                            GeometryReader { g in
                                Text("平常").fixedSize().position(x: g.size.width * usual / target, y: g.size.height / 2)
                            }
                        }
                    }
                    .font(.caption2.monospacedDigit()).foregroundStyle(Paper.soft)
                    Group {
                        if kept { Text("已走 \(Self.short(walked)) 步") }
                        else { Text("已走 \(Self.short(walked)) 步 · 还差 \(Self.short(max(0, target - walked)))") }
                    }
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .contentTransition(.numericText())
                }
            }
            Spacer(minLength: 0)
            if kept {
                WaxSeal(size: 40)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
                    .accessibilityLabel(Text("心愿达成"))
            }
        }
        .paperCard()
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.35), value: kept)
        .sensoryFeedback(.success, trigger: kept) { old, new in !old && new }
    }

    private var typeNames: [String: String] {
        Dictionary(view.roster.map { ($0.element, $0.typeName) }, uniquingKeysWith: { a, _ in a })
    }

    private var walkTarget: Double? {
        guard let w = view.wish, w.kind == "walk" else { return nil }
        return w.target
    }

    static func nightIcon(_ icon: String) -> String {
        switch icon {
        case "good": "OrbLight"
        case "ok": "Moon"
        case "short": "Mist"
        default: "Snow"
        }
    }

    static func short(_ n: Double) -> String {
        // 1.2万 in Chinese, 12K in English: the app's own language's way of saying it
        n >= 10000 ? Int(n).formatted(.number.notation(.compactName).precision(.fractionLength(0...1))) : "\(Int(n))"
    }

    static func hours(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    static func band(_ v: [Int]?) -> ClosedRange<Double>? {
        guard let v, v.count == 2, v[0] <= v[1] else { return nil }
        return Double(v[0])...Double(v[1])
    }
}

/// Today so far against your usual, for each of the eight types (the engine's echoes, worked out on the phone): a bar
/// up in the type's colour where today is above your usual, down and faded where it's below, level at the line.
struct EchoCard: View {
    let echoes: [String: Double]
    let names: [String: String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let order = ["grass", "water", "shadow", "fire", "fighting", "flying", "electric", "ground"]

    /// Each bar is named for the habit it measures (engine config echoWeights), not its type: the type is the colour.
    static func habit(_ type: String) -> (icon: String, name: LocalizedStringKey) {
        switch type {
        case "grass": ("shoeprints.fill", "步数")
        case "water": ("moon.fill", "睡眠")
        case "shadow": ("moon.zzz.fill", "深睡")
        case "fire": ("flame.fill", "消耗")
        case "fighting": ("dumbbell.fill", "力量")
        case "flying": ("figure.run", "有氧")
        case "electric": ("heart.fill", "心率")
        default: ("figure.stairs", "爬楼")
        }
    }

    /// One row a habit (eight squeezed into one line came out in 9-point type): its icon and name, then a bar out
    /// from the middle line, your usual: right and in its colour above it, left and lighter below.
    var body: some View {
        VStack(spacing: 7) {
            HStack {
                Spacer().frame(width: 74)
                Text("偏少").frame(maxWidth: .infinity, alignment: .leading)
                Text("平常")
                Text("偏多").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption2.weight(.bold)).foregroundStyle(Paper.soft)
            ForEach(Self.order, id: \.self) { type in
                let v = max(-1, min(1, echoes[type] ?? 0))
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: Self.habit(type).icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.type(type))
                            .frame(width: 18)
                        Text(Self.habit(type).name).font(.caption.weight(.semibold)).foregroundStyle(Paper.ink)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: 66, alignment: .leading)
                    GeometryReader { g in
                        let half = g.size.width / 2
                        ZStack {
                            Capsule().fill(Paper.well.opacity(0.35))
                            Rectangle().fill(Paper.soft.opacity(0.6)).frame(width: 2)
                            Capsule()
                                .fill(Palette.type(type).opacity(v >= 0 ? 1 : 0.55))
                                .frame(width: max(4, abs(v) * half))
                                .offset(x: v >= 0 ? abs(v) * half / 2 : -abs(v) * half / 2)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(height: 10)
                }
                .opacity(echoes[type] == nil ? 0.35 : 1)
                .accessibilityElement()
                .accessibilityLabel(Text(Self.habit(type).name))
                .accessibilityValue(v > 0.05 ? Text("比平时高") : v < -0.05 ? Text("比平时低") : Text("和平时一样"))
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.2), value: echoes)
        .paperCard(padding: 12)
    }
}

/// Growth last night: the bar before, and the part it gained in the pet's colour.
struct GrowthBar: View {
    let from: Double
    let to: Double

    var body: some View {
        PixelBar(value: to, from: from, color: Paper.good, segments: 20, height: 10)
            .accessibilityElement()
            .accessibilityLabel(Text("进化进度 \(Int(to * 100))%"))
    }
}

/// Inks for the journal's paper (it's paper in dark mode too).
enum Paper {
    static let ink = Color(red: 0.19, green: 0.13, blue: 0.09)
    /// The kit's lighter paper (its panel's fill).
    static let card = Color(red: 0.98, green: 0.94, blue: 0.84)
    static let soft = Color(red: 0.42, green: 0.33, blue: 0.24)
    static let well = Color(red: 0.82, green: 0.70, blue: 0.50)
    /// The page itself (its art's flat colour): behind headers that stay put while the page scrolls under them.
    static let sheet = Color(red: 229 / 255, green: 204 / 255, blue: 153 / 255)
    static let good = Color(red: 0.20, green: 0.50, blue: 0.22)
    static let walk = Color(red: 0.31, green: 0.56, blue: 0.23)
    static let night = Color(red: 0.25, green: 0.37, blue: 0.70)
    static let fire = Color(red: 0.82, green: 0.34, blue: 0.17)
}

extension View {
    /// A card on the journal's paper: the kit's paper panel (nine-slice), or a plain light card without the art.
    func paperCard(padding: CGFloat = 14) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if let panel = JournalArt.panel {
                    Image(uiImage: panel).interpolation(.none).resizable(capInsets: EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6), resizingMode: .tile)
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.98, green: 0.94, blue: 0.84))
                }
            }
    }
}

/// The server's bean rules (engine BEAN_RULES), read for one tile at a time: what that number has earned, and how
/// far to the next beans from it.
struct BeanEarn {
    struct Earned: Equatable { let beans: Int; let toNext: Double? }
    /// Training load (TRIMP) that earns more workout beans than the flat rule.
    struct Tier { let at: Double; let beans: Int }
    let stepsPer: Int, stepsMax: Int, night: Int, workout: Int, workoutAt: Int, goodNightAt: Int
    let tiers: [Tier]

    init?(stepsPer: Int, stepsMax: Int, night: Int, workout: Int, workoutAt: Int, goodNightAt: Int, tiers: [Tier] = []) {
        guard stepsPer > 0, workoutAt > 0, goodNightAt > 0 else { return nil }
        self.stepsPer = stepsPer; self.stepsMax = stepsMax; self.night = night; self.workout = workout
        self.workoutAt = workoutAt; self.goodNightAt = goodNightAt
        self.tiers = tiers.filter { $0.at > 0 }.sorted { $0.at < $1.at }
    }

    func steps(_ n: Double) -> Earned {
        let got = min(stepsMax, Int(n) / stepsPer)
        return Earned(beans: got, toNext: got >= stepsMax ? nil : Double(Int(n) % stepsPer) / Double(stepsPer))
    }

    func sleep(_ minutes: Double) -> Earned {
        minutes >= Double(goodNightAt) ? Earned(beans: night, toNext: nil) : Earned(beans: 0, toNext: minutes / Double(goodNightAt))
    }

    /// The best of the flat rule (workoutAt minutes) and the load tiers; the bar runs to the next tier that pays more.
    func workout(_ minutes: Double, load: Double? = nil) -> Earned {
        let flat = minutes >= Double(workoutAt) ? workout : 0
        let tier = tiers.last { (load ?? 0) >= $0.at }?.beans ?? 0
        let got = max(flat, tier)
        let toFlat = got == 0 ? minutes / Double(workoutAt) : 0
        guard let next = tiers.first(where: { $0.beans > got }), let load else {
            return Earned(beans: got, toNext: got == 0 ? toFlat : nil)
        }
        return Earned(beans: got, toNext: max(toFlat, min(1, load / next.at)))
    }
}

/// Where it's growing to (docs/design/39 §1.6), on Today from the first day: the next form's shadow, the bar, and about
/// how many days. Ready, the shadow lights up. Tap for the pet's page. A new morning's growth floats up once as "+N".
struct EvolutionRow: View {
    let look: PetFigure.Look
    let progress: Double
    /// About how many days; 0 when ready. `byDays`: the stage's minimum days hold it, not the points.
    let days: Int
    let byDays: Bool
    var gain: Int? = nil
    /// Growth points so far and needed: they move every morning even while the day count holds.
    var points: (Int, Int)? = nil
    /// The morning `gain` belongs to: it floats up once per morning.
    var morning: String = ""
    let open: () -> Void

    @AppStorage("evoGainSeen") private var gainSeen = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var floating = false

    private var ready: Bool { days == 0 }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                PetFigure(look: look, size: 48, dim: !ready)
                    .opacity(ready ? 1 : 0.85)
                    .conditionalEffect(.repeat(.glow(color: Palette.good, radius: 10), every: 1.8), condition: ready && !reduceMotion)
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("进化").font(.subheadline.weight(.bold))
                        Spacer(minLength: 4)
                        if !ready { PixelIcon(name: byDays ? "Sun" : "Upgrade", size: 14) }
                        label.font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(ready ? Paper.good : Paper.ink)
                            .contentTransition(.numericText(value: Double(days)))
                    }
                    PixelBar(value: shown ? progress : 0, color: Paper.good, segments: 20, height: 10)
                        .overlay(alignment: .trailing) {
                            if floating, let gain {
                                Text(verbatim: "+\(gain)").font(.caption.weight(.heavy).monospacedDigit()).foregroundStyle(Paper.good)
                                    .offset(y: -16)
                                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)), removal: .opacity.combined(with: .offset(y: -8))))
                            }
                        }
                    if let points, !ready {
                        HStack(spacing: 4) {
                            Text("成长")
                            Text(verbatim: "\(points.0) / \(points.1)").contentTransition(.numericText(value: Double(points.0)))
                        }
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Paper.soft)
                    }
                }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
            }
            .paperCard(padding: 10)
        }
        .buttonStyle(PressScale())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("进化"))
        .accessibilityValue(label)
        .task {
            if reduceMotion { shown = true } else { withAnimation(Motion.slow) { shown = true } }
            guard let gain, gain > 0, !morning.isEmpty, gainSeen != morning else { return }
            gainSeen = morning
            guard !reduceMotion else { return }
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(Motion.base) { floating = true }
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(Motion.base) { floating = false }
        }
    }

    private var label: Text {
        ready ? Text("可以进化") : days == 1 ? Text("明天") : Text("≈ \(days) 天")
    }
}
