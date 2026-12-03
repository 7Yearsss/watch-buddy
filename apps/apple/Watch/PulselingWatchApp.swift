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
        if service.hasAccount, let fresh = try? await service.pet() {
            apply(fresh)
        }
        if cheer == nil, let info = await WorkoutWatcher.shared.recentlyFinished() {
            withAnimation(.smooth) { cheer = info }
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
            PetPage(
                glance: model.glance, ready: model.view?.display.evolution.ready == true, forceDimmed: model.screen == "dimmed",
                moves: model.view?.moves ?? [], sitting: model.sitting,
                snacks: model.view?.feedsLeft ?? 0, feed: { Task { await model.feedSnack() } },
                waved: model.view?.waves.isEmpty == false && model.friends?.friends.isEmpty == false,
                openFriends: { withAnimation { model.page = 4 } }
            ).tag(0)
            if let card = model.view?.card {
                MorningPage(card: card).tag(1)
            }
            if let wish = model.view?.wish {
                WishPage(label: wish.label, short: wish.short, target: wish.target, soFar: model.stepsSoFar ?? 0, week: model.view?.challenge?.week ?? [])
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
        .task {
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
    @State private var ate = 0
    @State private var restingHr: Double?
    /// Always On, wrist down: the screen dims and the pet dozes, the ring goes quiet, no words.
    @Environment(\.isLuminanceReduced) private var luminanceReduced
    private var dimmed: Bool { luminanceReduced || forceDimmed }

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
                    LivePet(look: look, size: 92, mood: mood, greet: true, moves: moves, heartRate: restingHr ?? 64, showOff: sitting ? "stretch" : nil)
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
            }
            if let short = glance.short, !dimmed {
                Text(short).font(.footnote.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .glassCapsule()
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.4), value: dimmed)
        .navigationTitle(glance.petName.map { Text(verbatim: $0) } ?? Text("第 \(glance.dayNumber) 天"))
        .containerBackground(Palette.type(glance.starter).opacity(dimmed ? 0.12 : 0.35).gradient, for: .tabView)
    }
}

/// This morning, one thing: how much it grew, as a ring filling toward the next evolution, and the surprise in a
/// line. The phone has the whole story.
struct MorningPage: View {
    let card: MorningCard
    @State private var shown = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Palette.good.opacity(0.25), lineWidth: 7)
                Circle().trim(from: 0, to: shown ? card.to : card.from)
                    .stroke(Palette.good, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("+\(shown ? Int(card.gain) : 0)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: shown ? card.gain : 0))
            }
            .frame(width: 104, height: 104)
            Text(card.surprise.short).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
        }
        .navigationTitle("今天早上")
        .onAppear { withAnimation(.smooth(duration: 1.0).delay(0.2)) { shown = true } }
        .sensoryFeedback(.success, trigger: shown)
    }
}

/// Today's wish and the day so far.
struct WishPage: View {
    let label: String
    let short: String
    let target: Double
    let soFar: Double
    /// This week's challenge, Monday to Sunday (seven dots at the bottom).
    var week: [Bool] = []

    var body: some View {
        VStack(spacing: 8) {
            Gauge(value: min(1, soFar / target)) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text(soFar.formatted(.number.notation(.compactName))).font(.caption2)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(Palette.accent)
            .scaleEffect(1.4)
            .padding(.vertical, 14)
            Text(short).font(.headline).multilineTextAlignment(.center)
            Text("还差 \(Int(max(0, target - soFar))) 步").font(.footnote).foregroundStyle(.secondary)
            if week.count == 7 {
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { i in
                        Circle().fill(week[i] ? Color.yellow : Color.white.opacity(0.2)).frame(width: 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .navigationTitle(Text(label))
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
