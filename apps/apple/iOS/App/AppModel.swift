import ActivityKit
import Foundation
import Observation
import PulselingKit
import UserNotifications
import WidgetKit

/// What the phone shows and where it comes from. Live: the server (rules only run there, decision 67). Demo: a real
/// 24-day game exported by apps/server/test/contract.test.ts, for screenshots and trying the app without an account.
///
/// Launch arguments (also used by CI screenshots): `-demo YES`, `-screen today|pet|dex|data|settings|onboarding`,
/// `-onboardingStep egg|health|reading`, `-tour YES`.
@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable { case loading, onboarding, ready, failed(String) }
    enum Tab: String, CaseIterable { case world, today, pet, dex, friends, data }

    var phase: Phase = .loading
    var view: PetView? {
        didSet {
            // Every answer from the server goes on to the watch too (its face, and the token so it can fight).
            guard !demo, let view, view != oldValue else { return }
            Self.cache(view)
            if view.usualBedtime != oldValue?.usualBedtime || view.petName != oldValue?.petName {
                Task { await BedtimeNudge.update(view) }
            }
            if view.display.evolution.eta?.days != oldValue?.display.evolution.eta?.days {
                Task { await EvolutionNudge.update(view) }
            }
            if view.fitness?.streak != oldValue?.fitness?.streak || view.today != oldValue?.today {
                let lit = todayLit
                Task { await RunNudge.update(view, todayLit: lit) }
            }
            // Its rarity went up with this answer: play it (unless a bigger moment is already on screen).
            if let before = oldValue?.display.rarityStars, view.display.rarityStars > before, ceremony == nil {
                ceremony = .rarity(look: .init(view.display), from: before, to: view.display.rarityStars)
            }
            DaySync.note(view)
            BossLive.update(view)
            shareGlance(view)
        }
    }
    /// The glance for the widgets and the watch: the pet, plus today's stimulus as the phone reads it.
    private func shareGlance(_ view: PetView) {
        var glance = Glance(view)
        // An event's festive topper reaches the watch and the widgets too, unless one is picked.
        if glance.topper == nil { glance.topper = events.first { $0.isOn(Self.dayString(.now)) && $0.topper != nil }?.topper }
        if todayRow != nil { glance.setStimulus(todayRow, date: Self.dayString(.now)) }
        // The phone's own widgets read the same glance from the App Group.
        try? GlanceStore(appGroup: AppInfo.appGroup).save(glance)
        WidgetCenter.shared.reloadAllTimelines()
        WatchLink.shared.share(token: service.token, glance: glance)
    }
    /// Where to go: the world, or a page of its journal (set it to open that page; it goes back to `.world`).
    var tab: Tab = .world
    var showSettings = false
    /// Today's steps sheet, asked for in talk (docs/design/45): Today opens it when it shows.
    var showSteps = false
    /// The boss fight, full screen (before, replay, result).
    var showBattle = false
    /// Friends, codes and spars (GET /v1/friends); loaded when the tab first shows.
    var friends: FriendsView?
    /// A spar playing full screen (just fought, or one picked from the list).
    var sparShown: SparSummary?
    /// The place it's walking around in (docs/design/35), over everything else.
    var landShown: LandVisit?
    /// The squad and this week's big boss (GET /v1/squad).
    var squad: SquadView?
    /// This week's lighthouse (GET /v1/beacon), everyone's lights together.
    var beacon: Beacon?
    /// Limited-time events from the remote config; the Today header shows the one running today.
    var events: [GameEvent] = []
    /// A friend code from an invite link (pulseling://f/CODE), waiting for the friends page to add it.
    var invite: String?
    /// The add-a-friend sheet, opened from the friends page's corner or its empty state.
    var addingFriend = UserDefaults.standard.string(forKey: "screen") == "friends-add"
    /// Free talk with the pet, answered on the device (docs/design/05).
    let talk = PetTalk()

    /// Invite links: pulseling://f/CODE or https://…/f/CODE; the boss Live Activity: pulseling://boss.
    /// Where a tapped notification leads; Today picks up the morning story and letters.
    var pendingOpen: String?
    /// A friend whose island to go to (from their card on the Friends page): the book shuts, the iris takes you there.
    var pendingVisit: String?

    func openNotification(_ target: String) {
        switch target {
        case "boss": open(URL(string: "pulseling://boss")!)
        case let t where t.hasPrefix("spar") || t.hasPrefix("squad") || t.hasPrefix("friend"): tab = .friends
        case "bedtime": tab = .today
        default:
            tab = .today
            pendingOpen = target
        }
    }

    func open(_ url: URL) {
        if url.host == "boss" {
            tab = .today
            if view?.bossPending != nil || view?.battle != nil { showBattle = true }
            return
        }
        let parts = (url.host.map { [$0] } ?? []) + url.pathComponents.filter { $0 != "/" }
        guard let i = parts.firstIndex(of: "f"), parts.indices.contains(i + 1) else { return }
        invite = parts[i + 1].uppercased()
        tab = .friends
    }
    /// Work in progress for one control at a time, so the right button shows a spinner.
    var busy: String?
    /// Linked to Apple, and Plus (GET /v1/account); nil until asked.
    var account: AccountStatus?
    var error: String?
    /// A big moment playing full screen (evolution, capture).
    var ceremony: Ceremony?

    enum Ceremony: Equatable {
        case evolution(from: PetFigure.Look, to: PetFigure.Look, tint: String, title: String)
        case capture(id: String, name: String, tint: String)
        case rarity(look: PetFigure.Look, from: Int, to: Int)
    }
    /// Today so far, read on the phone (docs/design/11, "白天这层"); never uploaded.
    var stepsSoFar: Double?
    /// Today so far as a row (the rules' own reading), for the week's guideline rings. Local only.
    var todayRow: DailyHealth?
    /// Today helped a ring, as the phone reads it now (the week's dots, the Sunday nudge).
    var todayLit: Bool {
        let t = view?.fitness?.targets
        return TodayDot.lit(todayRow, steps: stepsSoFar, strengthAt: t?.strengthAt, stepsAt: t?.stepsAt)
    }
    /// Workout minutes so far today (cardio, strength, high intensity), for the today page's tile.
    var moveSoFar: Double?
    /// Today so far against your usual, one echo per type (-1…1), worked out on the phone by the engine itself
    /// (RulesEngine). Never uploaded.
    var echoesToday: [String: Double] = [:]
    /// Today's visitors so far to what's set out, and the beans today has earned so far (both worked out on the
    /// phone; the server settles the same tomorrow morning).
    var visitorsToday: [RulesEngine.Visit] = []
    var beansToday = 0
    /// The pet's own words for this morning (written once a day on the server, kept on the phone); nil when there are none.
    var morningLine: String?
    /// Plus: what the pet remembers being told (docs/design/24), and the turns left today, as last heard from the server.
    var talkNotes: [TalkNote] = []
    /// Its profile of the owner (docs/design/43 §4), if it has one.
    var talkProfile: TalkProfile?
    var talkLeft: Int?
    /// Finished days read from Health, kept: the days before today don't change.
    private var pastDays: [String: DailyHealth] = [:]
    /// Today's resting heart rate (Health), for the heartbeat you feel holding the pet.
    var restingHr: Double?

    let demo: Bool
    let fixedScreen: String?
    /// Demo only: the app plays itself (pick an egg, hatch, the morning card, every tab) for CI's screen recording.
    let tour: Bool
    /// Screenshots: which page of the morning story to open on (`-storyPage 0…3`).
    let storyPage: Int
    private let service: PulselingService
    private let reader = HealthReader()

    init(arguments: UserDefaults = .standard) {
        demo = arguments.bool(forKey: "demo")
        fixedScreen = arguments.string(forKey: "screen")
        tour = demo && arguments.bool(forKey: "tour")
        storyPage = arguments.integer(forKey: "storyPage")
        service = PulselingService(tokens: demo ? MemoryTokenStore() : KeychainTokenStore())
        if let screen = fixedScreen, let tab = Tab(rawValue: screen) { self.tab = tab }
        if fixedScreen?.hasPrefix("friends") == true { tab = .friends }
        if fixedScreen == "dex-items" { tab = .dex }
        showSettings = fixedScreen == "settings"
        showBattle = fixedScreen?.hasPrefix("battle") == true
        if !demo { WatchLink.shared.activate() }
    }

    /// The demo files' language (Shared/Demo/<kind>-<language>.json): the one the app is showing.
    var language: String { AppLanguage.demoFileSuffix }

    func start() async {
        if demo {
            if fixedScreen == "onboarding" || tour { phase = .onboarding; return }
            view = Self.demoView(language)
            if fixedScreen == "evolve", let d = view?.display {
                ceremony = .evolution(from: .init(d), to: .pet(starter: d.starter.rawValue, stage: "adult", variant: "flying", shiny: false), tint: "flying", title: String(localized: "成熟体 · 飞行"))
            }
            if fixedScreen == "battle-prep" || fixedScreen == "battle-skills", let v = view, v.bossPending == nil, let bossType = v.battle?.opponentType {
                // Demo: put this week's boss back so the screen before the fight can be shown.
                view = Self.withBossPending(v, type: bossType)
            }
            // Demo: the milestone screen also shows a snowy day (the pile of snow over the party hat).
            if fixedScreen == "today-cake", let v = view { view = Self.patched(v) { $0["sky"] = "snow" } }
            if fixedScreen == "capture" { ceremony = .capture(id: "knuckle", name: String(localized: "拳拳"), tint: "fighting") }
            if fixedScreen == "rarity", let d = view?.display { ceremony = .rarity(look: .init(d), from: max(1, d.rarityStars), to: max(1, d.rarityStars) + 1) }
            stepsSoFar = view?.wish.map { $0.target * 0.68 }
            let today = Self.dayString(.now)
            events = [GameEvent(id: "demo", text: String(localized: "流星雨周末"), start: today, end: today, weather: "shadow", encounterChance: 1.5, shinyBoost: 2, topper: "santa")]
            phase = .ready
            return
        }
        // The last game this phone saw, on screen at once (and all there is offline); the server's copy replaces it.
        if view == nil, service.hasAccount, let cached = Self.cached() {
            view = cached
            phase = .ready
        }
        do {
            try await service.signUpIfNeeded()
            if let v = try await service.pet() {
                view = v
                phase = .ready
                startedOffline = false
                DaySync.shared.onUpdate = { [weak self] in self?.view = $0 }
                // Yesterday's data goes up now if it hasn't yet; the morning card comes back with it.
                if let synced = await DaySync.shared.run() { view = synced }
                await refreshToday()
                await loadSquad()
                await loadBeacon()
                await loadAccount()
                watchPlus()
                if let e = try? await service.events() { events = e }
                await DaySync.shared.requestNotifications()
            } else {
                phase = .onboarding
            }
        } catch {
            // Offline with a saved game: keep showing it, say so quietly. Only a first launch has nothing to show.
            if phase == .ready { self.error = Self.describe(error); startedOffline = true } else { phase = .failed(Self.describe(error)) }
            Analytics.event("open_failed", ["offline_copy": phase == .ready])
        }
    }

    // MARK: The saved copy

    private static var cacheURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("pet.json")
    }

    static func cache(_ view: PetView) {
        guard let url = cacheURL, let data = try? JSONEncoder().encode(view) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    static func cached() -> PetView? {
        guard let url = cacheURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(PetView.self, from: data)
    }

    // MARK: Onboarding

    /// Reads up to 28 days (empty if Health access was denied) and hatches. The caller switches to the tabs.
    func hatch(_ starter: Starter, healthAllowed: Bool) async throws {
        if demo {
            try? await Task.sleep(for: .seconds(1))
            view = Self.demoView(language)
            return
        }
        var history: [DailyHealth] = []
        if healthAllowed, HealthReader.isAvailable {
            try? await reader.requestAccess()
            let cal = Calendar.current
            for back in (1...28).reversed() {
                guard let date = cal.date(byAdding: .day, value: -back, to: .now) else { continue }
                if let day = try? await reader.day(Self.dayString(date)) { history.append(day) }
            }
        }
        // After "delete everything" the token is gone: a new egg needs a new account first.
        try await service.signUpIfNeeded()
        view = try await service.hatch(starter: starter, installDate: Self.dayString(.now), history: history)
        // How many of the last 28 days Health gave (0: not allowed or no data), never what was in them.
        Analytics.event("hatched", ["starter": starter.rawValue, "health_days": history.count])
        // What a launch with a pet loads, without holding up the hatch: the account's id, friends, events, and the
        // App Store's updates (a restore or an approved purchase in this first session has to land too).
        Task {
            await loadAccount()
            watchPlus()
            await loadSquad()
            await loadBeacon()
            if let e = try? await service.events() { events = e }
        }
        DaySync.shared.onUpdate = { [weak self] in self?.view = $0 }
        // Notifications are asked for later, the first evening (the bell in the world's top bar), when tomorrow
        // morning's reveal is close enough to make sense of.
    }

    /// Back to the app: send any finished day, and today's steps so far.
    func becameActive() async {
        guard !demo, phase == .ready else { return }
        // Opened offline on the saved copy: the network may be back, so load the game the way a launch does.
        if startedOffline { await start(); return }
        if let synced = await DaySync.shared.run() { view = synced }
        await refreshToday()
        await loadBeacon()
    }

    // MARK: Actions (each replaces the whole view with the server's answer)

    func chat(_ reply: String) async {
        await act("chat") {
            if self.demo { return self.view! }
            return try await self.service.chat(reply)
        }
    }

    /// This morning's line from the pet: kept on the phone per date, so the server is asked once a morning.
    func loadMorningLine() async {
        guard !demo, let date = view?.card?.date else { return }
        let d = UserDefaults.standard
        if d.string(forKey: "line.morning.date") == date {
            morningLine = d.string(forKey: "line.morning").flatMap { $0.isEmpty ? nil : $0 }
            return
        }
        guard let text = try? await service.petLine("morning") else { return }  // offline: ask again next time
        morningLine = text
        d.set(date, forKey: "line.morning.date")
        d.set(text ?? "", forKey: "line.morning")
        let words: String? = text
        if let words, !words.isEmpty { Diary.add(date: date, text: words) }
    }

    // MARK: Lines written ahead (docs/design/48 §6.2)

    /// Today's lines for what may happen, by moment; each said once a day, when it happens.
    private var momentLines: [String: String] = [:]
    private var momentsDay = ""
    private var visitorsPrimed = false
    private var momentsSaid: Set<String> = []
    /// What it says right now about what just happened; the island shows it over its head (`n` tells repeats apart).
    struct Said: Equatable { let n: Int; let text: String }
    var said: Said?

    /// Fetches today's lines once a day (nothing without AI writing).
    func loadMoments() async {
        let day = Self.dayString(.now)
        guard !demo, view?.aiOk == true, momentsDay != day else { return }
        guard let lines = try? await service.moments() else { return }
        momentLines = lines
        momentsDay = day
        momentsSaid = []
    }

    /// `moment` just happened: its line, if there's one today and it hasn't been said yet.
    func moment(_ moment: String) {
        guard momentsDay == Self.dayString(.now), !momentsSaid.contains(moment), let text = momentLines[moment] else { return }
        momentsSaid.insert(moment)
        said = Said(n: (said?.n ?? 0) + 1, text: text)
    }

    /// The pet's own words for a letter (`weekly`, by its date) or a postcard (by when it came home): kept on the phone
    /// once the server has written them. Nil when there's none (no gateway, not Plus, offline).
    func line(_ scene: String, key: String) async -> String? {
        guard !demo else { return nil }
        let d = UserDefaults.standard, stored = "line.\(scene).\(key)"
        if let text = d.string(forKey: stored) { return text }
        guard let text = try? await service.petLine(scene, key: key), !text.isEmpty else { return nil }
        d.set(text, forKey: stored)
        return text
    }

    /// Say something to the pet and hear the server's answer (free and Plus, docs/design/43); nil when AI writing is
    /// off, offline, or it didn't catch that.
    func talkRemote(_ text: String) async -> Talk? {
        guard !demo, view?.aiOk == true, let r = try? await service.talk(text) else { return nil }
        roomForTalk(left: r.left, limit: r.limit, max: r.max)
        if let note = r.note { talkNotes.append(note) }
        return r.reply == nil ? nil : r
    }

    /// Earlier days' talk, before `before` (YYYY-MM-DD); nil offline or in the demo.
    func talkHistory(before: String) async -> TalkHistory? {
        guard !demo, view?.aiOk == true else { return nil }
        return try? await service.talkHistory(before: before)
    }

    func loadTalkNotes() async {
        guard !demo, let r = try? await service.talkNotes() else { return }
        took(r)
    }

    /// What it remembers, as the server has it now.
    private func took(_ r: TalkNotes) {
        talkNotes = r.notes
        talkProfile = r.profile
        roomForTalk(left: r.left, limit: r.limit, max: r.max)
    }

    /// "这句不对": marks its answer at once, then sends only that turn for review.
    func flagTalk(_ id: UUID) {
        guard let turn = talk.flag(id), !demo else { return }
        Task { _ = try? await service.reportTalk(you: String(turn.you.prefix(500)), it: String(turn.it.prefix(600))) }
    }

    /// Tell it something to remember yourself.
    func remember(_ text: String) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !demo, !words.isEmpty, let r = try? await service.addTalkNote(String(words.prefix(30))) else { return }
        took(r)
    }

    /// Correct one thing it remembers.
    func correct(_ note: TalkNote, to text: String) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !demo, !words.isEmpty, words != note.text, let r = try? await service.editTalkNote(note.id, text: String(words.prefix(30))) else { return }
        took(r)
    }

    /// Write its profile of you yourself; empty clears it.
    func writeProfile(_ text: String) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !demo, let r = try? await service.setTalkProfile(words.isEmpty ? nil : String(words.prefix(300))) else { return }
        took(r)
    }

    /// Make it forget everything it remembers, and the conversation.
    func forgetEverything() async {
        talkNotes = []
        talkProfile = nil
        talk.clear()
        guard !demo, let r = try? await service.forgetEverything() else { return }
        took(r)
    }

    /// The day's turns and a turn's length, as the server counts them, for the talk box.
    private func roomForTalk(left: Int, limit: Int, max: Int) {
        talkLeft = left
        talk.serverLeft = left
        talk.limit = limit
        talk.maxChars = max
    }

    /// Make it forget one thing (gone from the server too).
    func forget(_ note: TalkNote) async {
        talkNotes.removeAll { $0 == note }
        guard !demo, let r = try? await service.forgetTalkNote(note.id) else { return }
        took(r)
    }

    /// The pet's one look at this week against last (kept per Monday): nil until there are two weeks to set side by side.
    func insight() async -> String? {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        guard let monday = cal.dateInterval(of: .weekOfYear, for: .now)?.start else { return nil }
        return await line("insight", key: Self.dayString(monday))
    }

    func readLetter(_ date: String) async {
        guard let v = view, v.letters.contains(where: { $0.date == date && !$0.read }) else { return }
        if demo { return }
        await act("letter") { try await self.service.readLetter(date) }
    }

    func setTarget(_ variant: String?) async {
        await act("target-\(variant ?? "none")") {
            if self.demo { return self.view! }
            return try await self.service.setTarget(variant)
        }
    }

    func evolve(_ variant: String, form: String? = nil) async {
        let before = view?.display
        await act("evolve-\(variant)") { try await self.service.evolve(variant, form: form) }
        if error == nil, let before, let after = view?.display, after.stage != before.stage || after.adultVariant != before.adultVariant {
            let title = [after.formName ?? after.stageName, after.variantName].compactMap { $0?.localizedCapitalized }.joined(separator: " · ")
            ceremony = .evolution(from: .init(before), to: .init(after), tint: after.types.last ?? after.starter.rawValue, title: title)
        }
    }

    func fightBoss() async {
        await act("boss") {
            if self.demo { return self.view! }
            return try await self.service.fightBoss(charge: 0)
        }
    }

    func setLoadout(_ skills: [String]) async {
        guard let v = view, v.loadout != skills else { return }
        if demo { view?.loadout = skills; return }
        await act("loadout") { try await self.service.setLoadout(skills: skills, tactic: v.tactic) }
    }

    func setTactic(_ tactic: String) async {
        guard let v = view, v.tactic != tactic else { return }
        if demo { view?.tactic = tactic; return }
        await act("tactic") { try await self.service.setLoadout(skills: v.loadout, tactic: tactic) }
    }

    // MARK: Friends

    func loadFriends() async {
        if demo {
            friends = friends ?? Self.demoFriends(language)
            // The friend with no gift waiting has waved instead: they visit the hill too.
            if let f = friends, view?.waves.isEmpty == true, let waver = f.friends.first(where: { fr in !f.gifts.contains { $0.fromId == fr.id } }) {
                view?.waves = [waver.id]
            }
            return
        }
        if let next = try? await service.friends() { friends = next }
    }

    /// False if no one has that code; the add sheet shakes.
    func addFriend(_ code: String) async -> Bool {
        if demo { return code.count == 6 }
        busy = "add-friend"
        defer { busy = nil }
        guard let next = try? await service.addFriend(code: code) else { return false }
        friends = next
        return true
    }

    func removeFriend(_ id: String) async {
        if demo { return }
        if let next = try? await service.removeFriend(id) { friends = next }
    }

    func setDefence(_ tactic: String) async {
        guard friends?.defence.rawValue != tactic else { return }
        if demo, let t = SparTactic(rawValue: tactic) { friends?.defence = t; return }
        if let next = try? await service.setDefence(tactic) { friends = next }
    }

    /// Fights and returns the spar to play; nil if it didn't go through.
    func spar(_ friendID: String, attack: String, charge: Double) async -> SparSummary? {
        if demo { return friends?.recent.first { $0.friendId == friendID && $0.challenged } ?? friends?.recent.first }
        busy = "spar"
        defer { busy = nil }
        do {
            let out = try await service.spar(friend: friendID, attack: attack, charge: charge)
            friends = out.friends
            if let v = try? await service.pet() { view = v }
            return out.spar
        } catch {
            self.error = Self.describe(error)
            return nil
        }
    }

    /// Cheer a friend's news; the heart fills at once, empties again if it didn't go through.
    /// Wave at a friend (or back at one on the hill): theirs leaves the hill at once, and the button shows it's sent.
    func wave(at id: String) async {
        guard let i = friends?.friends.firstIndex(where: { $0.id == id }), friends?.friends[i].wavedToday == false else {
            view?.waves.removeAll { $0 == id }
            return
        }
        friends?.friends[i].wavedToday = true
        view?.waves.removeAll { $0 == id }
        if demo { return }
        if let next = try? await service.wave(at: id) {
            friends = next
        } else if let j = friends?.friends.firstIndex(where: { $0.id == id }) {
            friends?.friends[j].wavedToday = false
        }
    }

    func cheer(_ key: String) async {
        guard let i = friends?.news.firstIndex(where: { $0.key == key }), friends?.news[i].cheered == false else { return }
        friends?.news[i].cheered = true
        if demo { return }
        if let next = try? await service.cheer(key) {
            friends = next
        } else if let j = friends?.news.firstIndex(where: { $0.key == key }) {
            friends?.news[j].cheered = false
        }
    }

    /// Take the walk-together reward with a friend; the ring settles at once, back if it didn't go through.
    func claimTogether(_ friendID: String) async {
        guard let i = friends?.friends.firstIndex(where: { $0.id == friendID }), friends?.friends[i].togetherClaimed == false else { return }
        friends?.friends[i].togetherClaimed = true
        if demo { return }
        if let next = try? await service.claimTogether(with: friendID) {
            friends = next
            if let v = try? await service.pet() { view = v }
        } else if let j = friends?.friends.firstIndex(where: { $0.id == friendID }) {
            friends?.friends[j].togetherClaimed = false
        }
    }

    /// Today's gift to a friend (or `item` from the pocket); the button flips to a check at once and flips back if it
    /// didn't go through.
    func sendGift(_ friendID: String, item: String? = nil) async {
        guard let i = friends?.friends.firstIndex(where: { $0.id == friendID }), friends?.friends[i].giftedToday == false else { return }
        friends?.friends[i].giftedToday = true
        if demo { return }
        if let next = try? await service.sendGift(to: friendID, item: item) {
            friends = next
            if item != nil, let v = try? await service.pet() { view = v }
        } else if let j = friends?.friends.firstIndex(where: { $0.id == friendID }) {
            friends?.friends[j].giftedToday = false
        }
    }

    /// A friend's own island as their world's things (nil in the demo or offline: the visit falls back to a stock island).
    func visitIsland(_ friendID: String) async -> WorldThings? {
        guard !demo, let i = try? await service.visitFriend(friendID) else { return nil }
        return WorldThings(
            digs: [],
            placed: i.placed.map { .init(id: $0.id, item: $0.item, x: $0.x, y: $0.y) },
            beds: i.plots.map { .init(crop: $0.crop, at: $0.at, seed: $0.seed ?? false) },
            pocket: [:],
            walked: i.walked,
            growSteps: Double(i.growSteps),
            grown: i.grown,
            stageSteps: i.stageSteps,
            lure: Dictionary((i.spots ?? []).map { ($0.spot, $0.items) }, uniquingKeysWith: { a, _ in a }),
            lureOpen: Set((i.spots ?? []).filter(\.open).map(\.spot))
        )
    }

    /// Unwrap a friend's gift; returns what was inside (nil if it didn't go through).
    func openGift(_ gift: Gift) async -> GiftOpened? {
        if demo, let f = friends {
            let type = f.friends.first { $0.id == gift.fromId }?.types.first
            let found = view?.itemBook.first { $0.kind == type } ?? view?.itemBook.first
            var after = f
            after.gifts.removeAll { $0.id == gift.id }
            friends = after
            return GiftOpened(item: found?.id ?? "clover", itemName: found?.name ?? "", rare: gift.rare, fromName: gift.fromName, friends: after)
        }
        guard let out = try? await service.openGift(gift.id) else { return nil }
        friends = out.friends
        if let v = try? await service.pet() { view = v }
        return out
    }

    func react(_ sparID: String, emoji: String) async {
        if demo { return }
        if let next = try? await service.react(spar: sparID, emoji: emoji) { friends = next }
    }

    func setPetName(_ name: String) async {
        if demo { return }
        await act("name") { try await self.service.setPetName(name) }
    }

    /// Take one of a skill gift's two options.
    func pickGift(_ skill: String) async {
        if demo { return }
        await act("gift-pick") { try await self.service.pickGift(skill) }
    }

    /// Wear a badge as a title, or take it off (tap the worn one again).
    /// Put a topper on (or take it off: the worn one again).
    /// Resting (ill / away) or back: the run and the boss wait while it lasts.
    /// Whether a third-party AI may write the pet's words (asked once; a switch in Settings).
    func setAi(_ on: Bool) async {
        view?.aiOk = on
        if demo { return }
        await act("ai") { try await self.service.setAi(on) }
    }

    func setRest(_ why: String?) async {
        if demo { return }
        await act("rest") { try await self.service.setRest(why) }
    }

    func setTopper(_ id: String?) async {
        view?.topper = id
        if demo { return }
        await act("topper") { try await self.service.setTopper(id) }
    }

    /// Wear another adult look Bond has opened (docs/design/55): it changes at once, the server follows.
    func setForm(_ form: String) async {
        view?.display.adultForm = form
        if demo { return }
        await act("form") { try await self.service.setForm(form) }
    }

    func setTitle(_ id: String?) async {
        if demo { view?.title = id; return }
        await act("title") { try await self.service.setTitle(id) }
    }

    // MARK: Second companion

    /// Hatches the second companion, with the hatching played full screen.
    func adoptPartner(_ starter: String) async {
        if demo { return }
        await act("partner") { try await self.service.adoptPartner(starter) }
        if error == nil, let p = view?.partner {
            ceremony = .evolution(from: .egg(starter), to: .pet(starter: p.starter, stage: p.stage, variant: p.variant, shiny: p.shiny), tint: starter, title: p.stageName.localizedCapitalized)
        }
    }

    func swapPartner() async {
        if demo { return }
        await act("swap") { try await self.service.swapPartner() }
    }

    // MARK: Squad

    func loadBeacon() async {
        if demo { beacon = beacon ?? (try? Self.decodeBeacon(#"{"week":"2026-12-07","lights":214,"target":260,"lit":false,"mine":3}"#)); return }
        if let b = try? await service.beacon() { beacon = b }
    }

    private static func decodeBeacon(_ json: String) throws -> Beacon { try JSONDecoder().decode(Beacon.self, from: Data(json.utf8)) }

    func loadSquad() async {
        if demo {
            if squad == nil, let url = Bundle.main.url(forResource: "squad-\(language)", withExtension: "json"), let data = try? Data(contentsOf: url) {
                squad = try? JSONDecoder().decode(SquadView.self, from: data)
            }
            return
        }
        if let next = try? await service.squad() { squad = next }
    }

    func squadAction(_ id: String, _ work: @escaping () async throws -> SquadView) async {
        if demo { return }
        busy = id
        defer { busy = nil }
        do { squad = try await work() } catch { self.error = Self.describe(error) }
    }

    func inviteToSquad(_ friendID: String) async { await squadAction("squad-invite") { try await self.service.inviteToSquad(friendID) } }
    func joinSquad(_ squadID: String) async { await squadAction("squad-join") { try await self.service.joinSquad(squadID) } }
    func declineSquad(_ squadID: String) async { await squadAction("squad-decline") { try await self.service.declineSquad(squadID) } }
    func leaveSquad() async { await squadAction("squad-leave") { try await self.service.leaveSquad() } }
    func claimSquad() async {
        await squadAction("squad-claim") { try await self.service.claimSquadReward() }
        if !demo, let v = try? await service.pet() { view = v }
    }

    static func demoFriends(_ language: String) -> FriendsView? {
        guard let url = Bundle.main.url(forResource: "friends-\(language)", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FriendsView.self, from: data)
    }

    // MARK: The small world's things (docs/design/14)

    /// Set something out for visitors, take it back, or buy in the shop. Today's visitors are drawn again.
    /// Whether today (as the phone reads it) lights a landmark: the same lines as the server's (game landmarks.ts).
    func landmarkLit(_ id: String) -> Bool {
        guard let d = todayRow else { return false }
        switch id {
        case "sunflower": return (d.daylightMinutes ?? 0) >= 30
        case "lantern": return (d.mindfulMinutes ?? 0) >= 3 || d.moodLogged == true
        case "vane": return (d.hrRecovery ?? 0) > 0
        default: return false
        }
    }

    /// Build a landmark (docs/design/39 §3), then ask for the one kind of health data that lights it, and read today again.
    /// Easy days: ask for period data once, then read today again.
    func enableCycle() async {
        if !demo, HealthReader.isAvailable { try? await reader.requestAccess(.cycle) }
        await refreshToday()
    }

    func build(_ landmark: String) async {
        await lure(.buy(item: "landmark-\(landmark)"))
        let extra: HealthReader.Extra? = switch landmark {
        case "sunflower": .daylight
        case "lantern": .mindful
        case "vane": .recovery
        default: nil
        }
        if let extra, !demo, HealthReader.isAvailable { try? await reader.requestAccess(extra) }
        await refreshToday()
    }

    func lure(_ action: WorldAction) async {
        if demo { return }
        do {
            view = try await service.world(action)
            refreshVisitors()
            Analytics.event("lure", ["action": Analytics.kind(action)])
        } catch {
            self.error = Self.describe(error)
            Analytics.event("lure_failed", ["action": Analytics.kind(action)])
            if let v = try? await service.pet() { view = v }
        }
    }

    /// Something done in the room inside the tent: buy furniture, put it down, move it, put it away (docs/design/28).
    /// True if it was done; if not, the room goes back to what the server has.
    func room(_ action: WorldAction) async -> Bool {
        if demo { return false }
        do {
            view = try await service.world(action)
            Analytics.event("room", ["action": Analytics.kind(action)])
            return true
        } catch {
            Analytics.event("room_failed", ["action": Analytics.kind(action)])
            if let v = try? await service.pet() { view = v }
            return false
        }
    }

    /// Something done in the world (the engine has played it); the server's answer is the new state of things.
    /// Refused (nothing there any more, full…): the world goes back to what the server has.
    func world(_ deed: WorldEngine.Deed) async {
        if demo { return }
        let steps = stepsSoFar ?? 0
        let action: WorldAction = switch deed {
        case .dig(let spot): .dig(spot: spot)
        case .pickup(let id): .pickup(id: id)
        case .plant(let bed): .plant(plot: bed, todaySteps: steps)
        case .harvest(let bed): .harvest(plot: bed, todaySteps: steps)
        case .place(let item, let x, let y): .place(item: item, x: x, y: y)
        case .eat(let item): .eat(item: item)
        case .stroke: .stroke
        case .bathe: .bathe
        }
        do {
            view = try await service.world(action)
            if case .harvest = deed { moment("harvest") }
            Analytics.event("world", ["deed": Analytics.kind(action)])
        } catch {
            Analytics.event("world_failed", ["deed": Analytics.kind(action)])
            if let v = try? await service.pet() { view = v }
        }
    }

    // MARK: A cup of water with it (docs/design/48, H)

    /// It would like a drink with you: in the day, under the day's cups, an hour and a half since the last one.
    func thirsty(at date: Date = .now) -> Bool {
        guard !demo, let c = view?.world?.cups, c.n < c.max else { return false }
        let hour = Calendar.current.component(.hour, from: date)
        guard (9..<21).contains(hour) else { return false }
        guard let at = c.at else { return true }
        return date.timeIntervalSince1970 * 1000 - at > 90 * 60_000
    }

    /// Drinks with you: its line for it (written ahead, else a stock one) and the server's new state.
    func drink() async {
        let before = said?.n
        moment("water")
        if said?.n == before { said = Said(n: (said?.n ?? 0) + 1, text: Murmurs.drink()) }
        JournalSound.world("boop", volume: 0.35)
        if let v = try? await service.world(.drink) { view = v }
        Analytics.event("drink")
    }

    // MARK: Out from the notice board (docs/design/19)

    /// Out to work or to class, called back, or home at its time. Going out tells the phone when to say it's back.
    @discardableResult
    func outing(_ action: WorldAction) async -> Bool {
        if demo { return false }
        busy = "outing"
        defer { busy = nil }
        do {
            view = try await service.world(action)
            // off it goes, or back it comes (a touch higher)
            if case .recall = action { JournalSound.world("swoosh", volume: 0.35, rate: 1.15) } else { JournalSound.world("swoosh") }
            await noticeReturn()
            if case .claim = action, let b = view?.world?.back {
                moment(b.kind.rawValue == "work" ? "work" : b.grade?.rawValue == "A" ? "classA" : "")
            }
            Analytics.event("outing", ["action": Analytics.kind(action)])
            return true
        } catch {
            self.error = Self.describe(error)
            Analytics.event("outing_failed", ["action": Analytics.kind(action)])
            if let v = try? await service.pet() { view = v }
            return false
        }
    }

    // MARK: Places (docs/design/35)

    /// Said hello to a resident or picked up the keepsake. Refused (already today…): back to what the server has.
    @discardableResult
    func land(_ action: WorldAction) async -> Bool {
        if demo { return false }
        do {
            view = try await service.world(action)
            Analytics.event("land", ["action": Analytics.kind(action)])
            return true
        } catch {
            Analytics.event("land_failed", ["action": Analytics.kind(action)])
            if let v = try? await service.pet() { view = v }
            return false
        }
    }

    // MARK: The stall (docs/design/46)

    /// Today's crop order handed over at the board's stall, for beans. Refused (not enough crops, already today):
    /// back to what the server has.
    @discardableResult
    func sell() async -> Bool {
        if demo { return false }
        busy = "sell"
        defer { busy = nil }
        do {
            view = try await service.world(.sell)
            JournalSound.world("coin", volume: 0.4)
            Analytics.event("stall")
            return true
        } catch {
            self.error = Self.describe(error)
            Analytics.event("stall_failed")
            if let v = try? await service.pet() { view = v }
            return false
        }
    }

    // MARK: Trips (docs/design/25)

    /// Sets out, or is called home. The server's answer is the new state of things.
    @discardableResult
    func travel(_ action: WorldAction) async -> Bool {
        if demo { return false }
        busy = "trip"
        defer { busy = nil }
        do {
            view = try await service.world(action)
            var rate: Float = 1
            if case .home = action { rate = 1.15 }
            JournalSound.world("swoosh", volume: 0.35, rate: rate)
            Analytics.event("trip", ["action": Analytics.kind(action)])
            return true
        } catch {
            self.error = Self.describe(error)
            if let v = try? await service.pet() { view = v }
            return false
        }
    }

    /// The road has reached a stop it hasn't written home from yet: the next card (one at a time, quietly).
    func collectMail() async {
        guard !demo, busy == nil else { return }
        while let t = trip, tripStopsReached > t.got {
            busy = "trip"
            defer { busy = nil }
            guard let v = try? await service.world(.mail(todaySteps: stepsSoFar ?? 0)) else { return }
            view = v
            moment("trip")
            Analytics.event("trip", ["action": "mail"])
        }
    }

    /// Its time is up: bring it home (the world plays it walking back).
    func homeIfDue() async {
        guard !demo, busy == nil, let o = view?.world?.outing, Date(timeIntervalSince1970: o.end / 1000) <= .now else { return }
        await outing(.claim(todaySteps: stepsSoFar ?? 0))
    }

    /// A notification for when it's due back (none while it's home).
    private func noticeReturn() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["outing"])
        guard let o = view?.world?.outing else { return }
        let at = Date(timeIntervalSince1970: o.end / 1000)
        guard at > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = view?.petName ?? view?.display.stageName ?? ""
        content.body = o.kind.rawValue == "work" ? String(localized: "下班回来了") : String(localized: "下课回来了")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, at.timeIntervalSinceNow), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "outing", content: content, trigger: trigger))
    }

    // MARK: Account and Plus (docs/design/15)

    func loadAccount() async {
        guard !demo else { return }
        if let a = try? await service.account() {
            account = a
            Analytics.identify(a.userId, plus: a.plus)
        }
    }

    /// Sign in with Apple: links this save, or (on a new phone) brings back the one the Apple account already has.
    func signInWithApple(identityToken: String) async {
        if demo { account = AccountStatus(apple: true, plus: account?.plus ?? false); return }
        busy = "apple"
        error = nil
        defer { busy = nil }
        do {
            _ = try await service.signInWithApple(identityToken: identityToken)
            if let v = try await service.pet() {
                view = v
                phase = .ready
            } else {
                phase = .onboarding
            }
            // the watch needs the token too (the same view would not resend it)
            if let view { WatchLink.shared.share(token: service.token, glance: Glance(view)) }
            account = try? await service.account()
            friends = nil
            await loadSquad()
        } catch {
            self.error = Self.describe(error)
        }
    }

    /// Plus.watch listens for the life of the app: started once, whichever comes first (a launch with a pet, a hatch).
    @ObservationIgnored private var watchingPlus = false
    /// The launch showed the saved copy and couldn't reach the server: the next return to the app loads it properly.
    @ObservationIgnored private var startedOffline = false
    func watchPlus() {
        guard !watchingPlus else { return }
        watchingPlus = true
        Task { await Plus.watch(self) }
    }

    /// The App Store's current subscriptions, for the server to check; Plus on the pet follows what it finds.
    func syncPlus(_ transactions: [String]) async {
        guard !demo, service.hasAccount, !transactions.isEmpty || account?.plus == true else { return }
        if let v = try? await service.syncPlus(transactions) { view = v }
        await loadAccount()
    }

    func deleteEverything() async {
        await act("delete") {
            if !self.demo { try await self.service.deleteAccount() }
            return nil
        }
        if error == nil {
            if let url = Self.cacheURL { try? FileManager.default.removeItem(at: url) }
            view = nil
            account = nil  // the next egg's purchases carry the new account's id, not this one's
            phase = .onboarding
            showSettings = false
        }
    }

    /// Goodnight: the promise is kept on the server; the lights go down on Today right away.
    func goodnight() async {
        guard view?.saidGoodnight == false else { return }
        view?.saidGoodnight = true
        if demo { return }
        await act("goodnight") { try await self.service.goodnight() }
    }

    /// Walking drops (docs/design/53) on the phone too: what today's steps have earned past what's been picked up.
    var dropsReady: Int {
        guard let f = view?.world?.forage, let steps = stepsSoFar, f.every > 0 else { return 0 }
        return max(0, min(f.max, Int(steps) / f.every) - f.finds.count)
    }
    private var foraging = false

    /// Pick up what today's walk has earned, into the pocket; how many things came (0: nothing, or it failed).
    func forageWalk() async -> Int {
        guard !demo, dropsReady > 0, !foraging, let steps = stepsSoFar else { return 0 }
        foraging = true
        defer { foraging = false }
        let before = view?.world?.forage?.finds.count ?? 0
        guard let next = try? await service.world(.forage(todaySteps: steps)) else { return 0 }
        view = next
        Analytics.event("world", ["deed": "forage", "where": "phone"])
        return (next.world?.forage?.finds ?? []).dropFirst(before).reduce(0) { $0 + Int($1.n) }
    }

    /// Feed one snack; the count drops at once.
    func feedSnack() async {
        guard let v = view, v.feedsLeft > 0 else { return }
        view?.snacks -= 1
        view?.feedsLeft -= 1
        if demo { return }
        await act("snack") { try await self.service.feedSnack() }
    }

    /// Steps per hour today, for the chart behind the step line. Demo: a made-up day.
    func stepsByHour() async -> [Double] {
        if demo { return [0, 0, 0, 0, 0, 0, 0, 180, 620, 340, 220, 150, 480, 260, 90, 448] }
        return (try? await reader.stepsByHourToday()) ?? []
    }

    /// Your usual running step total at each hour's end (25th–75th percentile of the four weeks before); empty early on.
    func usualStepsByHour() async -> [ClosedRange<Double>] {
        if demo {
            let lo: [Double] = [0, 0, 0, 0, 0, 0, 0, 150, 600, 1100, 1500, 1900, 2600, 3300, 3800, 4800, 5600, 6300, 6800, 7200, 7400, 7500, 7600, 7600]
            return lo.map { $0...($0 * 1.25) }
        }
        return (try? await reader.usualStepsByHour()) ?? []
    }

    /// Steps so far today, for the wish's progress. Local only.
    func refreshToday() async {
        await loadMoments()
        guard !demo, HealthReader.isAvailable else { return }
        // New kinds of Health data (breathing, VO2max) need their own yes: asked once, only of players who share Health.
        if view?.calendar.contains(where: { $0.steps != nil }) == true, await reader.needsAsking() {
            try? await reader.requestAccess()
        }
        guard let input = try? await reader.dayInput(for: Self.dayString(.now)) else { return }
        stepsSoFar = input.steps
        if let view { CompanionLive.sync(view, steps: input.steps, today: Self.dayString(.now)) }
        if let hr = input.restingHr { restingHr = hr }
        let day = DayRules.day(input)
        let before = todayRow
        todayRow = day
        // Today lit since the last look: the Sunday nudge has nothing left to say.
        if let view, !demo { let lit = todayLit; Task { await RunNudge.update(view, todayLit: lit) } }
        // The stimulus widget follows today's training without waiting for the server.
        if let view, before?.trimp != day.trimp || before?.highIntensityMinutes != day.highIntensityMinutes || before?.highHrZoneMinutes != day.highHrZoneMinutes {
            shareGlance(view)
        }
        moveSoFar = (day.cardioMinutes ?? 0) + (day.strengthMinutes ?? 0)
        await refreshEchoes(today: day)
    }

    /// The four weeks before today (the engine's baseline window), then today's echoes from them.
    private func refreshEchoes(today: DailyHealth) async {
        var history: [DailyHealth] = []
        let cal = Calendar.current
        for back in (1...28).reversed() {
            guard let date = cal.date(byAdding: .day, value: -back, to: .now) else { continue }
            let key = Self.dayString(date)
            if let day = pastDays[key] {
                history.append(day)
            } else if let day = try? await reader.day(key) {
                pastDays[key] = day
                history.append(day)
            }
        }
        echoesToday = RulesEngine.shared.todayEchoes(today, history: history)
        beansToday = RulesEngine.shared.beans(today, usualSleep: view?.usual?.sleepMinutes, rest: view?.fitness?.readiness?.rest == true)
        refreshVisitors()
    }

    /// Each open place's keepsake → its residents not yet befriended, or all once they are (the server's keepsakeGuests).
    static func keepsakeGuests(_ w: WorldState) -> [String: [String]] {
        var out: [String: [String]] = [:]
        for l in w.lands ?? [] where l.open {
            let left = l.residents.filter { !$0.captured }.map(\.species)
            out[l.item] = left.isEmpty ? l.residents.map(\.species) : left
        }
        return out
    }

    /// Who has turned up by now (the draw is for the whole day; each comes at its hour).
    func refreshVisitors() {
        // An older server sends none of this: no visitors then.
        guard let w = view?.world, let places = w.spots, let seed = w.seed else { visitorsToday = []; return }
        let spots = Dictionary(places.filter(\.open).map { ($0.spot, $0.items) }, uniquingKeysWith: { a, _ in a })
        let input = RulesEngine.LureInput(userId: seed, date: Self.dayString(.now), spots: spots, echoes: echoesToday, weekly: w.weekly ?? 0, shinyOdds: w.shinyOdds ?? 64,
                                             friends: (w.lands ?? []).flatMap { $0.residents.filter { $0.hearts >= 3 && $0.captured }.map(\.species) },
                                             keepsakes: Self.keepsakeGuests(w))
        let now = Calendar.current.dateComponents([.hour, .minute], from: .now)
        let hour = Double(now.hour ?? 0) + Double(now.minute ?? 0) / 60
        let came = RulesEngine.shared.visits(input).filter { $0.hour <= hour }
        // someone new turned up while the app was open (not the ones already here when it opened)
        if visitorsPrimed, came.count > visitorsToday.count { moment("visitor") }
        visitorsPrimed = true
        visitorsToday = came
    }

    private func act(_ id: String, _ work: @escaping () async throws -> PetView?) async {
        busy = id
        error = nil
        defer { busy = nil }
        // `evolve-flying` → action "evolve", what "flying".
        let parts = id.split(separator: "-", maxSplits: 1).map(String.init)
        var props: [String: Any] = ["action": parts[0]]
        if parts.count > 1 { props["what"] = parts[1] }
        do {
            if let next = try await work() { view = next }
            Analytics.event("action", props)
        } catch {
            self.error = Self.describe(error)
            Analytics.event("action_failed", props)
        }
    }

    // MARK: Helpers

    static func dayString(_ date: Date) -> String { DayKey.string(date) }

    static func demoView(_ language: String) -> PetView? {
        guard let url = Bundle.main.url(forResource: "pet-\(language)", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(PetView.self, from: data)
        } catch {
            assertionFailure("Demo view doesn't decode: \(error)")
            return nil
        }
    }

    /// Demo only: the same view with a boss waiting today (round-trips through JSON, so it doesn't depend on the
    /// generator's name for the nested type).
    static func withBossPending(_ view: PetView, type: String) -> PetView {
        patched(view) { $0["bossPending"] = ["date": view.today, "type": type] }
    }

    /// Demo only: the view with some fields changed, through JSON.
    static func patched(_ view: PetView, _ change: (inout [String: Any]) -> Void) -> PetView {
        guard let data = try? JSONEncoder().encode(view),
              var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return view }
        change(&json)
        guard let patched = try? JSONSerialization.data(withJSONObject: json),
              let next = try? JSONDecoder().decode(PetView.self, from: patched) else { return view }
        return next
    }

    static func describe(_ error: Error) -> String {
        if let e = error as? PulselingError {
            switch e {
            case .server(let status): return String(localized: "服务器暂时出了点问题（\(status)），稍后再试")
            case .rejected: return String(localized: "这一步没成功，稍后再试")
            }
        }
        if (error as? URLError) != nil { return String(localized: "连不上网络，检查一下网络再试") }
        return error.localizedDescription
    }
}

/// Starts the boss Live Activity when a boss arrives and puts the result on it after the fight (then it leaves by itself).
@MainActor
enum BossLive {
    static func update(_ view: PetView) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let running = Activity<BossActivityAttributes>.activities
        if view.bossPending != nil {
            guard running.isEmpty, let type = BattleScreen.pendingType(view) else { return }
            let species = "boss-\(type)"
            let d = view.display
            let attributes = BossActivityAttributes(
                bossSpecies: species, bossType: type,
                bossName: view.bossNames?.additionalProperties[type] ?? String(localized: "\(view.roster.first { $0.element == type }?.typeName ?? "")系 Boss"),
                petStarter: d.starter.rawValue, petStage: d.stage.rawValue, petVariant: d.adultForm ?? d.adultVariant
            )
            _ = try? Activity.request(attributes: attributes, content: .init(state: .init(won: nil), staleDate: nil))
        } else if let battle = view.battle, running.contains(where: { $0.content.state.won == nil }) {
            let won = battle.won
            Task { await end(won: won) }
        }
    }

    /// Puts the result on any boss activity still waiting; it stays an hour, then goes. Looks the activities up
    /// itself, so nothing non-Sendable crosses into the task.
    nonisolated static func end(won: Bool) async {
        for activity in Activity<BossActivityAttributes>.activities where activity.content.state.won == nil {
            await activity.end(.init(state: .init(won: won), staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(3600)))
        }
    }
}
