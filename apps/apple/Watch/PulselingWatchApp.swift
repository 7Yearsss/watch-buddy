import Observation
import PulselingKit
import SwiftUI
import WatchKit
import WidgetKit

@main
struct PulselingWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @State private var model = WatchModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if model.screen == "faces" {
                    FacesPreview(glance: model.glance)
                } else if model.screen == "boss-fight", let view = model.view {
                    WatchBossPage(view: view, ready: true, autoplay: true)
                } else if model.screen == "dimmed" {
                    // Screenshots of Always On: the simulator can't lower the wrist.
                    WatchHome(model: model).environment(\.isLuminanceReduced, true)
                } else {
                    WatchHome(model: model)
                }
            }
            .overlay {
                if let cheer = model.cheer {
                    WorkoutCheer(info: cheer, look: .pet(starter: model.glance.starter, stage: model.glance.stage, variant: model.glance.variant, shiny: false)) {
                        withAnimation(.smooth) { model.cheer = nil }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .task { await model.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refresh() } }
        }
    }
}

/// Workout observing has to be set up again at every launch, background launches included.
@MainActor
final class WatchDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        guard !UserDefaults.standard.bool(forKey: "demo") else { return }
        WorkoutWatcher.shared.startObserving()
    }
}

/// What the watch shows. Live: the watch's own copy of the game (GET /v1/game with the token the phone handed over),
/// and until it has one, the glance the phone sent. Demo (`-demo YES`): the same 24-day game as the phone's demo,
/// for CI screenshots.
@MainActor
@Observable
final class WatchModel {
    var view: PetView?
    var glance: Glance
    let screen: String?
    let demo: Bool
    var page: Int
    /// A workout just ended: the pet cheers once.
    var cheer: WorkoutCheer.Info?
    /// Friends to spar with (GET /v1/friends).
    var friends: FriendsView?
    /// The squad and this week's big boss (GET /v1/squad).
    var squad: SquadView?
    /// A call in flight (the fight button shows a spinner).
    var busy = false
    /// Sat all this hour so far (after :40, 9:00–21:00): the pet stretches and asks you up.
    var sitting = false
    /// Steps since midnight, read on the watch (the wish's progress; never uploaded).
    var stepsSoFar: Double?
    /// The server says there's no game on this account (the phone hasn't hatched one, or it was deleted).
    private(set) var noGame = false
    /// The last try to reach the server failed; it's tried again by itself, further apart each time.
    private(set) var offline = false
    /// The first look at the server is over (or there's no account to look with), so an old glance really is old.
    /// Until then nothing is marked stale: a fetch that lands a second later shouldn't flash the pet dim.
    private(set) var settled = false
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var retry: Task<Void, Never>?
    private let reader = HealthReader()
    private let service = PulselingService(tokens: KeychainTokenStore())
    private let store = GlanceStore(appGroup: AppInfo.appGroup)

    init(defaults: UserDefaults = .standard) {
        screen = defaults.string(forKey: "screen")
        demo = defaults.bool(forKey: "demo")
        page = ["morning": 1, "wish": 2, "boss": 3, "friends": 4, "squad": 5, "catch": 6, "catch-play": 6, "fish-play": 6][defaults.string(forKey: "screen") ?? ""] ?? 0
        let language = Locale.preferredLanguages.first?.hasPrefix("zh") == true ? "zh" : "en"
        if demo,
           let url = Bundle.main.url(forResource: "pet-\(language)", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode(PetView.self, from: data) {
            view = saved
            glance = Glance(saved)
            stepsSoFar = saved.wish.map { $0.target * 0.68 }
        } else {
            glance = GlanceStore(appGroup: AppInfo.appGroup).load() ?? .placeholder
        }
        if screen == "cheer" { cheer = .init(kind: .run, minutes: 32) }
        if screen == "stand" { sitting = true }
    }

    func start() async {
        guard !demo else { return }
        WatchLink.shared.onReceive = { [weak self] in
            guard let self else { return }
            Task { await self.refresh() }
        }
        WatchLink.shared.activate()
        WorkoutWatcher.shared.onFinished = { [weak self] info in
            // No pet yet: nobody to cheer.
            guard self?.unhatched == false else { return }
            withAnimation(.smooth) { self?.cheer = info }
        }
        await WorkoutWatcher.shared.requestAccess()
        await refresh()
    }

    /// The game from the server if the watch has the token, else whatever the phone last sent; and a cheer if a
    /// workout ended in the last little while.
    func refresh() async {
        guard !demo else { return }
        if let saved = store.load(), saved.updatedAt > glance.updatedAt { glance = saved }
        await refreshSteps()
        await refreshStand()
        await fetchGame()
        if cheer == nil, !unhatched, let info = await WorkoutWatcher.shared.recentlyFinished() {
            withAnimation(.smooth) { cheer = info }
        }
    }

    /// Nothing hatched yet: the phone was never opened, or hasn't hatched (or sent over) a pet.
    var unhatched: Bool { view == nil && (noGame || glance.updatedAt == .distantPast) }

    /// What's on the wrist is from an earlier day and nothing newer could be had.
    var stale: Bool { settled && !unhatched && !Calendar.current.isDateInToday(glance.updatedAt) }

    /// GET /v1/game. If it doesn't go through, the pages keep what they had (nothing is cleared) and it's tried
    /// again quietly: 15 s, 30 s, 1 min… up to every 5 min. Coming back to the app or a new token tries at once.
    private func fetchGame() async {
        retry?.cancel()
        retry = nil
        defer { if !settled { withAnimation(.smooth(duration: 0.4)) { settled = true } } }
        guard service.hasAccount else { return }
        do {
            if let fresh = try await service.pet() {
                apply(fresh)
                noGame = false
            } else {
                noGame = true
            }
            failures = 0
            if offline { withAnimation(.smooth(duration: 0.35)) { offline = false } }
        } catch {
            failures += 1
            if !offline { withAnimation(.smooth(duration: 0.35)) { offline = true } }
            let wait = min(300.0, 15.0 * Double(1 << min(failures - 1, 5)))
            retry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled, let self else { return }
                // Cleared first, so fetchGame's own cancel doesn't cancel the try it's making.
                self.retry = nil
                await self.fetchGame()
            }
        }
    }

    private func refreshStand() async {
        let now = Calendar.current.dateComponents([.hour, .minute], from: .now)
        guard let h = now.hour, let m = now.minute, (9..<21).contains(h), m >= 40 else { sitting = false; return }
        let stood = (try? await reader.stoodThisHour()) ?? true
        withAnimation(.smooth) { sitting = !stood }
    }

    var petLook: PetFigure.Look {
        if let d = view?.display { return .init(d) }
        return .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false)
    }

    func loadFriends() async {
        if demo {
            if friends == nil, let url = Bundle.main.url(forResource: "friends-\(language)", withExtension: "json"),
               let data = try? Data(contentsOf: url) {
                friends = try? JSONDecoder().decode(FriendsView.self, from: data)
            }
            return
        }
        guard service.hasAccount, let next = try? await service.friends() else { return }
        friends = next
    }

    /// Spars on the server; nil if it didn't go through. Demo: the latest spar from the file.
    func spar(_ friendID: String, attack: String, charge: Double) async -> SparSummary? {
        if demo { return friends?.recent.first { $0.friendId == friendID } ?? friends?.recent.first }
        busy = true
        defer { busy = false }
        guard let out = try? await service.spar(friend: friendID, attack: attack, charge: charge) else { return nil }
        friends = out.friends
        return out.spar
    }

    /// Feed one snack from the wrist; the count drops at once.
    func feedSnack() async {
        guard let v = view, v.feedsLeft > 0 else { return }
        view?.snacks -= 1
        view?.feedsLeft -= 1
        if demo { return }
        if let next = try? await service.feedSnack() { apply(next) }
    }

    /// Score today's fruit round. Demo: a made-up find so the result screen can be seen.
    func playCatch(_ caught: Int) async -> WatchCatch.Outcome? {
        if demo {
            view?.playedToday = true
            let best = caught > (view?.bestCatch ?? 0)
            if best { view?.bestCatch = caught }
            return .init(itemName: caught >= 8 ? "🐚" : nil, growth: caught / 2, best: best)
        }
        guard let out = try? await service.playCatch(caught: caught) else { return nil }
        apply(out.pet)
        return .init(itemName: out.itemName, growth: out.growth, best: out.best)
    }

    /// Cheer a friend's news; the heart fills at once.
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

    /// Today's gift to a friend; flips at once, back again if it didn't go through.
    func sendGift(_ friendID: String) async {
        guard let i = friends?.friends.firstIndex(where: { $0.id == friendID }), friends?.friends[i].giftedToday == false else { return }
        friends?.friends[i].giftedToday = true
        if demo { return }
        if let next = try? await service.sendGift(to: friendID) {
            friends = next
        } else if let j = friends?.friends.firstIndex(where: { $0.id == friendID }) {
            friends?.friends[j].giftedToday = false
        }
    }

    /// Wave at a friend: their hill gets a visit. Flips at once, back again if it didn't go through.
    func wave(_ friendID: String) async {
        guard let i = friends?.friends.firstIndex(where: { $0.id == friendID }), friends?.friends[i].wavedToday == false else { return }
        friends?.friends[i].wavedToday = true
        view?.waves.removeAll { $0 == friendID }
        if demo { return }
        if let next = try? await service.wave(at: friendID) {
            friends = next
        } else if let j = friends?.friends.firstIndex(where: { $0.id == friendID }) {
            friends?.friends[j].wavedToday = false
        }
    }

    /// Take this week's walk-together reward with a friend; the ring settles at once, back if it didn't go through.
    func claimTogether(_ friendID: String) async {
        guard let i = friends?.friends.firstIndex(where: { $0.id == friendID }), friends?.friends[i].togetherClaimed == false else { return }
        friends?.friends[i].togetherClaimed = true
        if demo { return }
        if let next = try? await service.claimTogether(with: friendID) {
            friends = next
            if let fresh = try? await service.pet() { apply(fresh) }
        } else if let j = friends?.friends.firstIndex(where: { $0.id == friendID }) {
            friends?.friends[j].togetherClaimed = false
        }
    }

    /// Unwrap a friend's gift; what was inside, or nil.
    func openGift(_ gift: Gift) async -> GiftOpened? {
        if demo, var f = friends {
            f.gifts.removeAll { $0.id == gift.id }
            friends = f
            return GiftOpened(item: "clover", itemName: "🍀", rare: gift.rare, fromName: gift.fromName, friends: f)
        }
        guard let out = try? await service.openGift(gift.id) else { return nil }
        friends = out.friends
        return out
    }

    func loadSquad() async {
        if demo {
            if squad == nil, let url = Bundle.main.url(forResource: "squad-\(language)", withExtension: "json"),
               let data = try? Data(contentsOf: url) {
                squad = try? JSONDecoder().decode(SquadView.self, from: data)
            }
            return
        }
        guard service.hasAccount, let next = try? await service.squad() else { return }
        squad = next
    }

    private var language: String { Locale.preferredLanguages.first?.hasPrefix("zh") == true ? "zh" : "en" }

    func refreshSteps() async {
        guard !demo, HealthReader.isAvailable, let steps = try? await reader.stepsToday() else { return }
        stepsSoFar = steps
    }

    /// Fights today's boss on the server with the crown's charge; nil if it didn't go through (the page says so).
    func fightBoss(charge: Double) async -> PetView? {
        if demo { return view }
        guard let next = try? await service.fightBoss(charge: charge) else { return nil }
        apply(next)
        return next
    }

    private func apply(_ next: PetView) {
        view = next
        glance = Glance(next)
        try? store.save(glance)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Pages turned with the crown (docs/design/11, 手表 App): the pet, this morning, today's wish; and the boss when
/// there's one to fight (or a fight to look back on).
struct WatchHome: View {
    @Bindable var model: WatchModel

    var body: some View {
        NavigationStack {
            pages
        }
    }

    private var pages: some View {
        TabView(selection: $model.page) {
            // No pet yet: an egg waiting on the phone instead of a made-up "day 1" pet. It hatches in place when the
            // phone's copy (or the server's) arrives.
            ZStack {
                if model.unhatched {
                    EggWait(starter: model.glance.starter, offline: model.offline)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                } else {
                    PetPage(
                        glance: model.glance, ready: model.view?.display.evolution.ready == true, forceDimmed: model.screen == "dimmed",
                        moves: model.view?.moves ?? [], sitting: model.sitting,
                        snacks: model.view?.feedsLeft ?? 0, feed: { Task { await model.feedSnack() } },
                        waved: model.view?.waves.isEmpty == false && model.friends?.friends.isEmpty == false,
                        openFriends: { withAnimation { model.page = 4 } },
                        stale: model.stale, offline: model.offline
                    )
                    .transition(.opacity.combined(with: .scale(scale: 1.1)))
                }
            }
            .animation(.smooth(duration: 0.5), value: model.unhatched)
            .tag(0)
            if let card = model.view?.card {
                MorningPage(card: card).tag(1)
            }
            if let wish = model.view?.wish {
                WishPage(label: wish.label, short: wish.short, target: wish.target, soFar: model.stepsSoFar ?? 0, week: model.view?.challenge?.week ?? [], look: model.petLook)
                    .task { await model.refreshSteps() }
                    .tag(2)
            }
            if let view = model.view, view.bossPending != nil || view.battle != nil {
                WatchBossPage(
                    view: view,
                    ready: view.bossPending != nil || model.screen == "boss",
                    startCharge: model.screen == "boss" ? 0.8 : 0,
                    fight: { await model.fightBoss(charge: $0) }
                )
                .tag(3)
            }
            if model.friends?.friends.isEmpty == false {
                WatchFriendsPage(model: model).tag(4)
            }
            if let squad = model.squad, squad.squad != nil {
                WatchSquadPage(squad: squad).tag(5)
            }
            if model.view != nil {
                CatchPage(model: model).tag(6)
            }
        }
        .tabViewStyle(.verticalPage)
        // Again once the game arrives (the token can come from the phone after launch) and on a new day; until then
        // the friends and squad pages simply aren't there.
        .task(id: model.view?.today) {
            await model.loadFriends()
            await model.loadSquad()
        }
    }
}

/// The pet, its line for right now, and how close the next evolution is. Tap it and it's happy for a moment.
struct PetPage: View {
    let glance: Glance
    /// Ready to evolve: it's excited.
    var ready = false
    /// Screenshots of Always On (the simulator can't lower the wrist).
    var forceDimmed = false
    /// Moves it has learned; it does one now and then.
    var moves: [String] = []
    /// Sat all hour: it stretches and a little standing figure bobs over it.
    var sitting = false
    /// Snacks it can still eat today, and feeding one.
    var snacks = 0
    var feed: () -> Void = {}
    /// A friend waved: a little hand by the ring; tap it to go and wave back.
    var waved = false
    var openFriends: () -> Void = {}
    /// The glance is from an earlier day: its words dim and a little clock sits by the ring.
    var stale = false
    /// The server can't be reached right now (it's retried by itself): a little glyph by the ring.
    var offline = false
    @State private var ate = 0
    @State private var restingHr: Double?
    /// A quick flick of the wrist while it's up: the pet spins itself dizzy.
    @State private var wrist = WristShake()
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Always On, wrist down: the screen dims and the pet dozes, the ring goes quiet, no words.
    @Environment(\.isLuminanceReduced) private var luminanceReduced
    private var dimmed: Bool { luminanceReduced || forceDimmed }
    private var feelsShakes: Bool { shown && !dimmed && !reduceMotion && scenePhase == .active }

    /// Asleep late at night, happy when it's ready to evolve, otherwise awake.
    private var mood: PetFigure.Action {
        let h = Calendar.current.component(.hour, from: .now)
        if h < 6 || h >= 23 { return .sleep }
        return ready ? .happy : .idle
    }

    private var look: PetFigure.Look { .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false) }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(Palette.faint.opacity(dimmed ? 0.2 : 0.35), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: glance.progress)
                    .stroke(dimmed ? Palette.good.opacity(0.45) : Palette.good, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if dimmed {
                    // The sleep sprite draws its own z's.
                    PetFigure(look: look, size: 92, action: .sleep)
                        .opacity(0.55)
                } else {
                    LivePet(look: look, size: 92, mood: mood, greet: true, moves: moves, shaken: wrist.shakes, heartRate: restingHr ?? 64, showOff: sitting ? "stretch" : nil)
                        .topper(glance.topper, size: 92, drop: 0.3)
                        .keyframeAnimator(initialValue: 0.0, trigger: ate) { content, y in content.offset(y: y) } keyframes: { _ in
                            SpringKeyframe(-12, duration: 0.15)
                            SpringKeyframe(0, duration: 0.3)
                        }
                        .id(sitting)
                        .overlay(alignment: .bottomTrailing) {
                            if sitting {
                                Image(systemName: "figure.stand")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.green)
                                    .symbolEffect(.bounce, options: .repeating)
                                    .offset(x: 2, y: -4)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                }
            }
            .frame(width: 116, height: 116)
            .task { restingHr = await WorkoutWatcher.shared.restingHeartRate() }
            .overlay(alignment: .topLeading) {
                if waved, !dimmed {
                    Button(action: openFriends) {
                        Image(systemName: "hand.wave.fill")
                            .font(.body.weight(.bold))
                            .foregroundStyle(.orange)
                            .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 1.5)))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .offset(x: -6, y: -2)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .topTrailing) {
                StatusGlyph(offline: offline, stale: stale, since: glance.updatedAt)
                    .offset(x: 4, y: -2)
            }
            // The real sky over it: rain or snow inside the ring.
            .background {
                if !dimmed, let sky = glance.sky, ["rain", "storm", "snow"].contains(sky) {
                    Particles(style: sky == "snow" ? .snow() : .rain())
                        .clipShape(.circle)
                        .opacity(0.8)
                }
            }
            // A snack in the corner while it can still eat: tap and it's gone into the pet.
            .overlay(alignment: .bottomLeading) {
                if snacks > 0, !dimmed {
                    Button {
                        ate += 1
                        feed()
                    } label: {
                        Text(verbatim: "🍎").font(.title3)
                    }
                    .buttonStyle(.plain)
                    .offset(x: -10, y: 4)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityLabel(Text(verbatim: "🍎 \(snacks)"))
                }
            }
            .sensoryFeedback(.success, trigger: ate)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: snacks)
            // Named: the name is the title, the day count sits under the ring.
            if glance.petName != nil, !dimmed {
                Text("第 \(glance.dayNumber) 天").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    .opacity(stale ? 0.5 : 1)
            }
            if let short = glance.short, !dimmed {
                Text(short).font(.footnote.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .glassCapsule()
                    // An earlier day's line: still there, but quiet.
                    .opacity(stale ? 0.45 : 1)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.4), value: dimmed)
        .animation(.smooth(duration: 0.4), value: stale)
        .onAppear { shown = true }
        .onDisappear { shown = false }
        .onChange(of: feelsShakes, initial: true) { _, on in
            if on { wrist.start() } else { wrist.stop() }
        }
        .navigationTitle(glance.petName.map { Text(verbatim: $0) } ?? Text("第 \(glance.dayNumber) 天"))
        .containerBackground(Palette.type(glance.starter).opacity(dimmed ? 0.12 : 0.35).gradient, for: .tabView)
    }
}

/// This morning, one thing: how much it grew. The ring fills toward the next evolution while the number counts up
/// with it; it lands with a pop, a tap on the wrist and a few sparkles; then the surprise pops in as an icon (the
/// monster itself when there is one) beside its line. Everything keeps its place from the start, so nothing shoves
/// anything and the crown pages cleanly. Plays once per morning; Reduce Motion gets it landed at once (the tap still
/// comes), Always On shows it landed, dimmed and wordless.
struct MorningPage: View {
    let card: MorningCard
    @State private var filled = false
    @State private var shownGain = 0
    @State private var landed = 0
    @State private var surpriseIn = false
    @State private var sparkling = false
    /// The morning already played (so paging back doesn't replay it; a new card does).
    @State private var playedFor: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    private var gain: Int { max(0, Int(card.gain.rounded())) }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Palette.good.opacity(dimmed ? 0.12 : 0.25), lineWidth: 7)
                Circle().trim(from: 0, to: filled ? card.to : card.from)
                    .stroke(dimmed ? Palette.good.opacity(0.45) : Palette.good, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: "+\(shownGain)")
                    .font(.system(size: 32, weight: .heavy, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 12)
                    .contentTransition(.numericText(value: Double(shownGain)))
                    // Lands with a pop: a quick swell and a springy settle.
                    .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : landed) { content, s in
                        content.scaleEffect(s)
                    } keyframes: { _ in
                        KeyframeTrack {
                            CubicKeyframe(1.18, duration: 0.12)
                            SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                        }
                    }
                    .opacity(dimmed ? 0.6 : 1)
            }
            .frame(width: 96, height: 96)
            .background {
                if sparkling, !dimmed {
                    Particles(style: .sparkles([Palette.good, .white]), trigger: landed)
                        .frame(width: 170, height: 150)
                }
            }
            HStack(spacing: 6) {
                ZStack {
                    if surpriseIn {
                        surpriseIcon
                            .opacity(dimmed ? 0.55 : 1)
                            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .frame(width: 28, height: 28)
                Text(card.surprise.short)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    // Laid out from the start (only faded), so the ring never moves when it arrives.
                    .opacity(surpriseIn && !dimmed ? 1 : 0)
                    .offset(x: surpriseIn || reduceMotion ? 0 : -6)
            }
            .padding(.horizontal, 6)
            .accessibilityElement(children: .combine)
        }
        .navigationTitle("今天早上")
        .animation(.smooth(duration: 0.4), value: dimmed)
        .sensoryFeedback(.success, trigger: landed)
        .task(id: card.date) { await play() }
    }

    /// The surprise as one glyph: the monster caught (or its shadow, seen), else what kind of surprise it was.
    @ViewBuilder
    private var surpriseIcon: some View {
        let s = card.surprise
        if let species = s.species, s.kind == .capture || s.kind == .seen {
            PetFigure(look: .wild(id: species, caught: s.kind == .capture), size: 28)
        } else {
            Image(systemName: surpriseSymbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(surpriseTint)
                .symbolEffect(.bounce, options: .nonRepeating, value: surpriseIn)
                .accessibilityHidden(true)
        }
    }

    private var surpriseSymbol: String {
        switch card.surprise.kind {
        case .capture: "pawprint.fill"
        case .seen: "eye.fill"
        case .escaped: "wind"
        case .small: "gift.fill"
        }
    }

    private var surpriseTint: Color {
        switch card.surprise.kind {
        case .capture: .yellow
        case .seen: .cyan
        case .escaped: .mint
        case .small: .pink
        }
    }

    /// Fill and count together (about a second), land, then the surprise. Leaving the page mid-way finishes it
    /// silently, so coming back shows it landed.
    private func play() async {
        guard playedFor != card.date else { return }
        playedFor = card.date
        let total = gain
        if reduceMotion || dimmed {
            filled = true
            shownGain = total
            surpriseIn = true
            if !dimmed { landed += 1 }
            return
        }
        filled = false
        shownGain = 0
        surpriseIn = false
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(.smooth(duration: 0.9)) { filled = true }
        let ticks = min(total, 12)
        if ticks > 0 {
            for i in 1...ticks {
                try? await Task.sleep(for: .milliseconds(900 / ticks))
                if Task.isCancelled { break }
                withAnimation(.snappy(duration: 0.18)) { shownGain = total * i / ticks }
            }
        }
        guard !Task.isCancelled else {
            filled = true
            shownGain = total
            surpriseIn = true
            return
        }
        shownGain = total
        landed += 1
        sparkling = true
        try? await Task.sleep(for: .milliseconds(350))
        withAnimation(.spring(duration: 0.45, bounce: 0.45)) { surpriseIn = true }
        // The sparkles are done by now; take their timeline off the screen.
        try? await Task.sleep(for: .seconds(1.2))
        sparkling = false
    }
}

/// Today's wish: a ring filling toward the target with the pet walking along it, today's steps counting up inside,
/// and the week's dots under the line (today ringed). Reach the target while looking and the ring turns gold, the pet
/// hops, the wrist taps and confetti falls. Always On: the ring and number stay, dimmed and still, no words.
struct WishPage: View {
    let label: String
    let short: String
    let target: Double
    let soFar: Double
    /// This week's challenge, Monday to Sunday (seven dots at the bottom).
    var week: [Bool] = []
    /// Who walks the ring; when nil, the pet last saved for the widgets (a little walker if there's none).
    var look: PetFigure.Look? = nil

    @State private var stored: PetFigure.Look?
    /// The drawn share of the target, 0–1 (animated toward the real one).
    @State private var progress = 0.0
    /// The number shown inside the ring.
    @State private var steps = 0
    @State private var counting = false
    @State private var played = false
    @State private var dotsIn = false
    @State private var looking = false
    @State private var cheer = 0
    @State private var confetti = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    private static let ring: CGFloat = 88
    private static let walkerSize: CGFloat = 24

    private var fraction: Double { share(of: soFar) }
    private var reached: Bool { target > 0 && soFar >= target }
    private var stepCount: Int { count(soFar) }
    private var targetCount: Int { count(target) }

    private func share(of value: Double) -> Double { target > 0 && value.isFinite ? min(1, max(0, value / target)) : 0 }
    private func count(_ value: Double) -> Int { value.isFinite ? max(0, Int(value)) : 0 }
    private var tint: Color { reached ? .yellow : Palette.accent }

    var body: some View {
        VStack(spacing: 6) {
            dial
                .padding(.vertical, Self.walkerSize / 2)
            Text(short)
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .opacity(dimmed ? 0 : 1)
            if week.count == 7 { dots }
        }
        .overlay {
            if confetti, !dimmed {
                Particles(style: .confetti(), trigger: cheer)
            }
        }
        .navigationTitle(Text(label))
        .animation(.smooth(duration: 0.4), value: dimmed)
        .animation(.smooth(duration: 0.5), value: reached)
        .sensoryFeedback(.success, trigger: cheer)
        .onAppear { looking = true }
        .onDisappear { looking = false }
        .onChange(of: soFar) { old, new in follow(from: old, to: new) }
        .task { await play() }
    }

    private var dial: some View {
        ZStack {
            Circle().stroke(tint.opacity(dimmed ? 0.12 : 0.22), lineWidth: 6)
            Circle().trim(from: 0, to: progress)
                .stroke(dimmed ? tint.opacity(0.45) : tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(verbatim: steps.formatted())
                    .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(steps)))
                ZStack {
                    if reached {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.yellow)
                            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.3).combined(with: .opacity))
                    } else {
                        Text(verbatim: "/ \(targetCount.formatted())")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .transition(.opacity)
                    }
                }
                .frame(height: 14)
            }
            .padding(.horizontal, 14)
            .opacity(dimmed ? 0.6 : 1)
            walker
        }
        .frame(width: Self.ring, height: Self.ring)
        // Reaching it: the ring swells once and settles.
        .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : cheer) { content, s in
            content.scaleEffect(s)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(1.08, duration: 0.14)
                SpringKeyframe(1, duration: 0.5, spring: .bouncy)
            }
        }
    }

    /// The pet at the head of the ring, upright all the way round: it sits on the top of the ring and the ring's
    /// angle turns it into place, while it turns back the same amount itself. Both angles animate with the fill, so it
    /// walks along the arc rather than cutting across.
    private var walker: some View {
        let angle = Angle.degrees(progress * 360)
        return walkerFigure
            .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : cheer) { content, dy in
                content.offset(y: dy)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(-10, duration: 0.18)
                    SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                }
            }
            .rotationEffect(-angle)
            .offset(y: -Self.ring / 2)
            .rotationEffect(angle)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var walkerFigure: some View {
        let figure = Group {
            if let who = look ?? stored {
                PetFigure(look: who, size: Self.walkerSize, action: reached ? .happy : .idle)
            } else {
                Image(systemName: "figure.walk")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(tint, in: .circle)
            }
        }
        .opacity(dimmed ? 0.55 : 1)
        if dimmed || reduceMotion || reached {
            figure
        } else {
            // A step bob while it's still on its way.
            figure.phaseAnimator([0.0, -2.5]) { content, dy in content.offset(y: dy) } animation: { _ in
                .easeInOut(duration: 0.3)
            }
        }
    }

    /// Seven dots, Monday first; done days gold, today ringed. They pop in left to right.
    private var dots: some View {
        let today = (Calendar.current.component(.weekday, from: .now) + 5) % 7
        return HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                Circle()
                    .fill(week[i] ? Color.yellow.opacity(dimmed ? 0.5 : 1) : Color.white.opacity(dimmed ? 0.12 : 0.2))
                    .overlay {
                        if i == today, !week[i] {
                            Circle().stroke(tint.opacity(dimmed ? 0.5 : 1), lineWidth: 1.2)
                        }
                    }
                    .frame(width: 6, height: 6)
                    .scaleEffect(dotsIn || reduceMotion ? 1 : 0.2)
                    .opacity(dotsIn ? 1 : 0)
                    .animation(reduceMotion ? Animation.easeOut(duration: 0.2) : Animation.spring(duration: 0.4, bounce: 0.45).delay(Double(i) * 0.04), value: dotsIn)
            }
        }
        .accessibilityHidden(true)
    }

    /// On first sight the ring fills and the number counts up with it (about a second); after that it just follows.
    private func play() async {
        if look == nil, stored == nil, let g = GlanceStore(appGroup: AppInfo.appGroup).load() {
            stored = .pet(starter: g.starter, stage: g.stage, variant: g.variant, shiny: false)
        }
        guard !played else { return }
        played = true
        let goal = fraction
        let end = stepCount
        if reduceMotion || dimmed {
            progress = goal
            steps = end
            dotsIn = true
            return
        }
        withAnimation(.smooth(duration: 0.9)) { progress = goal }
        dotsIn = true
        counting = true
        let ticks = 12
        for i in 1...ticks {
            try? await Task.sleep(for: .milliseconds(75))
            // New steps arrived (or the page went away): stop counting, `follow` has the real number.
            guard counting, !Task.isCancelled else { break }
            withAnimation(.snappy(duration: 0.18)) { steps = end * i / ticks }
        }
        if counting {
            counting = false
            steps = end
        }
    }

    /// Fresh steps: the ring and number glide to them; crossing the target while the page is up is celebrated.
    private func follow(from old: Double, to new: Double) {
        counting = false
        let glide: Animation? = reduceMotion || dimmed ? nil : Animation.smooth(duration: 0.8)
        withAnimation(glide) {
            progress = share(of: new)
            steps = count(new)
        }
        // From a real number (not the first read of the day) across the line, with the page up.
        guard looking, !dimmed, target > 0, old > 0, old < target, new >= target else { return }
        cheer += 1
        guard !reduceMotion else { return }
        confetti = true
        Task {
            try? await Task.sleep(for: .seconds(2.6))
            confetti = false
        }
    }
}

/// One small glyph by the ring when what's shown may be behind: no way through to the server right now (it's retried
/// by itself), else a glance from an earlier day. Nothing at all in the normal case. Swaps with a fade and a little
/// scale; dimmer in Always On.
private struct StatusGlyph: View {
    var offline: Bool
    var stale: Bool
    var since: Date
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        ZStack {
            if offline {
                Image(systemName: "wifi.slash")
                    .accessibilityLabel(Text("连不上网络，检查一下网络再试"))
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            } else if stale {
                Image(systemName: "clock")
                    .accessibilityLabel(Text(since, format: .relative(presentation: .named)))
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary)
        .opacity(dimmed ? 0.5 : 1)
        .frame(width: 18, height: 18)
        .animation(.smooth(duration: 0.35), value: offline)
        .animation(.smooth(duration: 0.35), value: stale)
    }
}

/// Nothing hatched yet: the egg sits in the ring's place and knocks now and then, the phone above it pulsing with a
/// chevron nudging down toward it (that's where it gets picked and hatched). Tap it and it knocks at once. Reduce
/// Motion: still, it only knocks when tapped (with no wobble, the tap is felt). Always On: dimmed and still.
private struct EggWait: View {
    let starter: String
    var offline = false
    @State private var knocks = 0
    @State private var taps = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed
    @Environment(\.scenePhase) private var scenePhase
    private var moving: Bool { !dimmed && !reduceMotion && scenePhase == .active }

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "iphone")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.secondary)
                .symbolEffect(.pulse, options: .repeating, isActive: moving)
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(.tertiary)
                .symbolEffect(.bounce.down, options: .repeat(.periodic(delay: 1.2)), isActive: moving)
            PetFigure(look: .egg(starter), size: 84)
                .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : knocks) { content, angle in
                    content.rotationEffect(.degrees(angle), anchor: .bottom)
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(-9, duration: 0.1)
                        CubicKeyframe(8, duration: 0.14)
                        CubicKeyframe(-4, duration: 0.12)
                        SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                    }
                }
                .padding(.top, 4)
        }
        .opacity(dimmed ? 0.55 : 1)
        .contentShape(.rect)
        .onTapGesture {
            knocks += 1
            taps += 1
        }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("在 iPhone 上打开 Pulseling"))
        .overlay(alignment: .topTrailing) {
            StatusGlyph(offline: offline, stale: false, since: .now)
        }
        .animation(.smooth(duration: 0.4), value: dimmed)
        // Knocks every few seconds while it's on screen and awake.
        .task(id: moving) {
            guard moving else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.6))
                guard !Task.isCancelled else { return }
                knocks += 1
            }
        }
        .containerBackground(Palette.type(starter).opacity(dimmed ? 0.12 : 0.25).gradient, for: .tabView)
    }
}

/// The four watch-face complications side by side, as the widget extension draws them (for screenshots).
struct FacesPreview: View {
    let glance: Glance

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(.white.opacity(0.12))
                        Circle().trim(from: 0, to: glance.progress)
                            .stroke(Palette.good, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                        PetFigure(look: .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false), size: 40)
                    }
                    .frame(width: 56, height: 56)
                    Text("\(glance.dayNumber)").font(.title2.monospacedDigit())
                }
                HStack(spacing: 8) {
                    PetFigure(look: .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false), size: 44)
                    VStack(alignment: .leading) {
                        Text("第 \(glance.dayNumber) 天").font(.headline)
                        Text(glance.short ?? "Pulseling").font(.caption).lineLimit(2)
                    }
                }
                .padding(8)
                .background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
                Text(glance.short ?? "Pulseling").font(.caption).lineLimit(1)
            }
            .padding(.horizontal, 6)
        }
    }
}
