import Pow
import PulselingKit
import StoreKit
import SwiftUI

/// The journal's Today page (docs/design/16, "1 今天"): how yesterday and today went, and how much it grew for it.
/// The morning's draw plays by itself the first time on a new morning, then folds into the "last night" card. Below:
/// steps, sleep and workouts against your usual, today's wish, and letters. What happens *now* (the pet on its hill,
/// snacks, visitors) lives in the world, not here. Drawn on the journal's paper, so always in its light inks.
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
    @State private var openLetter: String?
    @State private var showSteps = false
    /// Milestones whose balloon has played (ids, comma separated), and the one on screen.
    @AppStorage("milestonesSeen") private var milestonesSeen = ""
    @State private var moment: Moment?
    /// Talking with it (docs/design/24): fixed replies for everyone, the model's with Plus and AI allowed.
    @State private var chatShown = false
    struct Moment: Identifiable { let id: String; let n: Int }
    @State private var visitWords: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            VStack(alignment: .leading, spacing: 14) {
                header
                JournalScene(page: .today, pet: .init(view.display))
                Button { chatShown = true } label: {
                    HStack(spacing: 8) {
                        PixelIcon(name: "Talk", size: 22)
                        Text("和它聊聊")
                    }
                    .frame(maxWidth: .infinity)
                }
                .otherButtonSmall()
                if firstDay != FirstDay.over { FirstDayStamps(done: FirstDay.done(firstDay)) }
                if let r = view.rest {
                    RestBanner(why: r.why.rawValue, days: r.days, maxDays: r.maxDays) { Task { await model.setRest(nil) } }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                if view.world?.needs != nil || view.display.evolution.eta != nil {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "它现在")
                        if view.world?.needs != nil { CareCard(model: model, view: view) { boardShown = true } }
                        evolutionRow
                    }
                }
                // This morning's readiness (whether today is for pushing or for resting), then today's training stimulus.
                if let f = view.fitness {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "今天的身体", trailing: easyDay ? String(localized: "🌙 轻松日") : nil)
                        weather
                        if let r = f.readiness {
                            ReadinessCard(score: r.score, grade: r.grade.rawValue, rest: r.rest,
                                          parts: r.parts.map { .init(key: $0.key.rawValue, value: $0.value, usual: $0.usual, score: $0.score) },
                                          restBeans: view.beanRules?.workout ?? 5)
                        }
                        stimulus(effective: f.stimulus.effective, enough: f.stimulus.enough, over: f.stimulus.over, estimate: f.stimulus.estimate,
                                 trimp: f.stimulus.unit.rawValue == "trimp", perMinute: f.stimulus.perMinute,
                                 grewOn: f.grew?.date, grewLevel: f.grew?.level.rawValue)
                    }
                }
                // What there's something to do about comes first: today's wish (its stamp lands in place, no jump), an unread letter.
                if let wish = view.wish { wishSection(wish.kind, wish.target, wish.text, wish.kept) }
                if hasUnread { letters }
                // Last night leads in the morning; by afternoon it has had its moment and goes below the week.
                if morning, let card = view.card { lastNight(card) }
                if view.world?.visits?.isEmpty == false {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "昨天来做客")
                        visitors
                        visitLine
                    }
                }
                // How today stands against your own usual: the three numbers, then each type's bar.
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "和你平时比")
                    tiles
                    if !model.echoesToday.isEmpty { EchoCard(echoes: model.echoesToday, names: typeNames) }
                }
                if let rings = guideRings {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "本周达标")
                        GuideRings(rings: rings, beans: view.fitness?.targets.beans ?? 30, days: weekDots,
                                   streak: view.fitness?.streak.weeks ?? 0, freezes: view.fitness?.streak.freezes ?? 0,
                                   freezePrice: view.fitness?.streak.freezePrice ?? 40, wallet: view.world?.beans ?? 0) {
                            Task { await model.lure(.buy(item: "freeze")); JournalSound.world("coin") }
                        }
                    }
                }
                if !morning, let card = view.card { lastNight(card) }
                if !view.letters.isEmpty, !hasUnread { letters }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
            .animation(Motion.base, value: view.rest?.days)
        }
        .scrollIndicators(.hidden)
        .task(id: view.world?.visits?.first?.date) {
            guard let day = view.world?.visits?.first?.date else { return }
            let text = await model.line("visit", key: day)
            withAnimation(Motion.base) { visitWords = text }
        }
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
        // After the draw (or at once if it's been seen), the tally prints.
        .task(id: showStory) { await printTally() }
        .task {
            // The draw plays by itself the first time the journal opens on a new morning.
            guard let card = view.card, model.fixedScreen == "story" || (model.fixedScreen == nil && storySeen != card.date) else { return }
            storySeen = card.date
            try? await Task.sleep(for: .milliseconds(model.tour ? 300 : 500))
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
        .task(id: "\(showStory)|\(view.today)") {
            guard !showStory, moment == nil, model.fixedScreen == nil else { return }
            if let card = view.card, storySeen != card.date { return }
            guard let m = pendingMilestone else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !showStory else { return }
            milestonesSeen = (milestonesSeen.split(separator: ",").map(String.init) + [m.id]).suffix(40).joined(separator: ",")
            moment = Moment(id: m.id, n: m.n)
        }
        .sheet(isPresented: $chatShown) {
            ScrollView { ChatSection(model: model, view: view).padding(16) }
                .presentationDetents([.medium, .large])
                .presentationBackground(.regularMaterial)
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

    private func lastNight(_ card: MorningCard) -> some View {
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
            Text("+\(Int(card.gain.rounded()))")
                .font(PixelFont.font(24).monospacedDigit())
                .foregroundStyle(Paper.good)
                .accessibilityLabel(Text("成长 +\(Int(card.gain.rounded()))"))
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
            SectionHeader(title: "昨晚")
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

    /// Steps, sleep and workouts, each one day (today, or last night) against your own usual day: one footing for all
    /// three. The weeks are the Data page's.
    private var tiles: some View {
        let steps = model.stepsSoFar
        let usualSteps = view.usual?.steps
        let sleep = view.calendar.last?.sleep.map(Double.init)
        let usualSleep = view.usual?.sleepMinutes
        let move = model.moveSoFar
        let usualMove = view.usual.map { $0.cardioMinutes + $0.strengthMinutes }
        let range = view.fitness?.usualRange
        let stepsRange = Self.band(range?.steps)
        let sleepRange = Self.band(range?.sleepMinutes)
        let moveRange = Self.band(range?.moveMinutes)
        // Your usual as a range once there are seven days of it, else the single usual figure.
        let stepsUsual: String? = stepsRange.map { "\(Self.short($0.lowerBound))–\(Self.short($0.upperBound))" } ?? usualSteps.map { Self.short($0) }
        let sleepUsual: String? = sleepRange.map { "\(Self.hours($0.lowerBound))–\(Self.hours($0.upperBound))" } ?? usualSleep.map { Self.hours($0) }
        let moveUsual: String? = moveRange.map { String(localized: "\(Int($0.lowerBound))–\(Int($0.upperBound)) 分") } ?? usualMove.map { String(localized: "\(Int($0.rounded())) 分") }
        let earn = view.beanRules.flatMap {
            BeanEarn(stepsPer: $0.stepsPer, stepsMax: $0.stepsMax, night: $0.night, workout: $0.workout, workoutAt: $0.workoutAt, goodNightAt: $0.goodNightAt,
                     tiers: $0.loadTiers.map { BeanEarn.Tier(at: Double($0.at), beans: $0.beans) })
        }
        return HStack(alignment: .top, spacing: 8) {
            Button { showSteps = true } label: {
                Tile(icon: "Boot", tint: Paper.walk, value: steps.map { Self.short($0) } ?? "—", caption: "步数", scope: "今天",
                     trend: Self.trend(steps, usualSteps), usual: stepsUsual,
                     earn: earn.flatMap { e in steps.map { e.steps($0) } }, status: Self.status(steps, stepsRange, settled: false))
            }
            .buttonStyle(PressScale())
            .popover(isPresented: $showSteps) {
                StepChart(target: walkTarget) { await model.stepsByHour() }
                    .presentationCompactAdaptation(.popover)
            }
            Tile(icon: "Moon", tint: Paper.night, value: sleep.map { Self.hours($0) } ?? "—", caption: "睡眠", scope: "昨晚",
                 trend: Self.trend(sleep, usualSleep), usual: sleepUsual,
                 earn: earn.flatMap { e in sleep.map { e.sleep($0) } }, status: Self.status(sleep, sleepRange, settled: true))
            Tile(icon: "Workout", tint: Paper.fire, value: move.map { String(localized: "\(Int($0.rounded())) 分") } ?? "—", caption: "运动", scope: "今天",
                 trend: Self.trend(move, usualMove), usual: moveUsual,
                 earn: earn.flatMap { e in move.map { e.workout($0, load: model.todayRow?.trimp) } }, status: Self.status(move, moveRange, settled: false))
        }
        // Three tiles, one height: the row is as tall as the tallest and each fills it.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The next form and about when (§1.6). Baby: the juvenile's shadow. Juvenile: the form it's aiming at, else the
    /// path furthest along.
    @ViewBuilder private var evolutionRow: some View {
        let d = view.display
        let e = d.evolution
        if let eta = e.eta, e.nextStage != nil {
            EvolutionRow(look: nextLook, progress: e.progress, days: eta.days, byDays: eta.by.rawValue == "days",
                         gain: e.todayGain, morning: view.today) { model.tab = .pet }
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

    /// Monday to Sunday: the server's settled days, today as the phone reads it (it helped a ring), the rest not yet.
    private var weekDots: [Bool?] {
        guard let s = view.fitness?.streak, let today = QualityCalendar.parse(view.today) else { return [] }
        let cal = Calendar(identifier: .iso8601)
        guard let monday = cal.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        let lit = Dictionary(s.days.map { ($0.date, $0.lit) }, uniquingKeysWith: { a, _ in a })
        let t = view.fitness?.targets
        let row = model.todayRow
        let todayLit = ((row?.highIntensityMinutes ?? 0) + (row?.highHrZoneMinutes ?? 0)) >= 10
            || (row?.strengthMinutes ?? 0) >= Double(t?.strengthAt ?? 10)
            || (row?.steps ?? model.stepsSoFar ?? 0) >= Double(t?.stepsAt ?? 7000)
        return (0..<7).map { i -> Bool? in
            guard let d = cal.date(byAdding: .day, value: i, to: monday) else { return nil }
            if cal.isDate(d, inSameDayAs: today) { return todayLit ? true : nil }
            if d > today { return nil }
            return lit[QualityCalendar.key(d)] ?? false
        }
    }

    private var hasUnread: Bool { view.letters.contains { !$0.read } }

    private var letters: some View {
        LettersSection(letters: view.letters.map { .init(date: $0.date, read: $0.read) }, plus: model.account?.plus == true) { openLetter = $0 }
    }

    private func wishSection(_ kind: String, _ target: Double, _ text: String, _ kept: Bool?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "今天的心愿")
            wishCard(kind: kind, target: target, text: text, kept: kept)
        }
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
        n >= 10000 ? String(format: "%.1f万", n / 10000) : "\(Int(n))"
    }

    static func hours(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    static func band(_ v: [Int]?) -> ClosedRange<Double>? {
        guard let v, v.count == 2, v[0] <= v[1] else { return nil }
        return Double(v[0])...Double(v[1])
    }

    /// Against your usual range. A day still under way isn't "less" yet: only a finished one (last night) can be.
    static func status(_ v: Double?, _ range: ClosedRange<Double>?, settled: Bool) -> Tile.Status? {
        guard let v, let range else { return nil }
        if v > range.upperBound { return .more }
        if v < range.lowerBound { return settled ? .less : nil }
        return .usual
    }

    /// Up, down or level against the usual (within 5% counts as level).
    static func trend(_ now: Double?, _ usual: Double?) -> Tile.Trend? {
        guard let now, let usual, usual > 0 else { return nil }
        let r = now / usual
        return r > 1.05 ? .up : r < 0.95 ? .down : .level
    }
}

/// One of Today's three: a big number, what it is, and an arrow against your usual.
struct Tile: View {
    enum Trend { case up, down, level }
    /// Against your usual range (docs/design/39 §1.4): a word in place of the arrow.
    enum Status { case usual, more, less }
    let icon: String
    let tint: Color
    let value: String
    let caption: LocalizedStringKey
    /// The span the number covers (today, the week), so three tiles with different spans still read the same way.
    let scope: LocalizedStringKey
    let trend: Trend?
    /// The usual it's measured against, and its name (平常, or 上周 when it's last week).
    var usual: String? = nil
    var usualName: LocalizedStringKey = "平常"
    /// The beans it has earned, and how far to the next ones (nil: none more to earn from it today).
    var earn: BeanEarn.Earned? = nil
    var status: Status? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                PixelIcon(name: icon, size: 20)
                Text(caption).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(scope).font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(PixelFont.font(22).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            HStack(spacing: 3) {
                if let status {
                    Text(status == .more ? "偏多" : status == .less ? "偏少" : "平常")
                        .font(.caption2.weight(.bold)).lineLimit(1)
                        .foregroundStyle(status == .more ? Paper.good : status == .less ? Paper.fire : Paper.soft)
                        .contentTransition(.opacity)
                } else if let trend {
                    PixelGlyph(kind: trend == .up ? .up : trend == .down ? .down : .level, color: trend == .up ? Paper.good : Paper.soft, size: 10)
                }
                if let usual {
                    if status == nil { Text(usualName).lineLimit(1) }
                    Text(verbatim: usual).monospacedDigit().lineLimit(1)
                }
            }
            .font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft).minimumScaleFactor(0.7)
            if let earn {
                HStack(spacing: 4) {
                    BeanIcon(size: 12)
                    Text(verbatim: "+\(earn.beans)").font(.caption2.weight(.bold)).monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(earn.beans > 0 ? Paper.ink : Paper.soft)
                    if let next = earn.toNext {
                        Capsule().fill(Paper.soft.opacity(0.25))
                            .overlay(alignment: .leading) {
                                Capsule().fill(tint).scaleEffect(x: max(0.04, next), anchor: .leading)
                            }
                            .frame(height: 4)
                            .animation(Motion.base, value: next)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("豆子"))
                .accessibilityValue(Text(verbatim: "+\(earn.beans)"))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .paperCard(padding: 10)
        .accessibilityElement(children: .combine)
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
