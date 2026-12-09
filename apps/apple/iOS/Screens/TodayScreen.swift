import Charts
import Pow
import PulselingKit
import SwiftUI

/// 今天: the pet is the page. A full-screen scene with the pet standing on its hill, showing how it feels (its mood
/// follows your day: rested, restless, proud, asleep), a thin line for today's steps, and one button that is always
/// the most useful thing to do right now. Everything else (morning, letters, chat, feed) sits in small buttons below.
struct TodayScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var openLetter: String?
    @State private var showStory = false
    /// The growth gifts being opened (docs/design/33), and the morning they were last opened on.
    @State private var openingGifts: [GiftLook] = []
    @AppStorage("giftsOpenedFor") private var giftsOpenedFor = ""
    @State private var showChat = false
    @State private var showMail = false
    @State private var welcomeBack = false
    @AppStorage("storySeen") private var storySeen = ""
    @AppStorage("lastOpened") private var lastOpened = 0.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.inJournal) private var inJournal
    @AppStorage(Decor.key) private var decor = ""
    @AppStorage("celebrated") private var celebrated = 0
    /// Where the pet is on screen (snacks are dropped on it), and a tick per snack eaten.
    @State private var petFrame: CGRect = .zero
    @State private var ate = 0
    @State private var munching = false
    /// Goodnight said: the lights are down and it sleeps (a tap brings them back up).
    @State private var lightsOff = false
    @State private var showChallenge = false
    @State private var showEvent = false
    @State private var showSteps = false
    @State private var showSky = false
    @State private var wishReached = false
    @State private var shakeNo = 0
    /// The phone shaken while Today is up: the pet gets dizzy.
    @State private var shakes = 0
    /// Snowing: a little pile builds on its head; a shake knocks it off (it builds again after a while).
    @State private var snowOff = false
    @State private var snowFell = 0
    /// Screenshots taken of Today: a camera flash, and it waves for the picture.
    @State private var snaps = 0
    @State private var flash = false
    /// Night sky tapped: a shooting star streaks from each touch.
    @State private var meteors: [Meteor] = []
    /// Hide and seek (now and then, once a day at most): it's behind the hill with just its head poking up; tap to find it.
    @AppStorage("hideDay") private var hideDay = ""
    @State private var hiding = false
    /// Tip the phone and it leans to stay upright, like a toy on a shelf.
    @State private var tilt = Tilt()
    /// The milestone cake's candle, blown out (by a tap) on this day number.
    @AppStorage("blownOut") private var blownOut = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Days together worth celebrating (packages/game MILESTONES).
    static let milestones = Glance.milestones

    var body: some View {
        GeometryReader { geo in
            let hill = geo.size.height * 0.42
            ZStack(alignment: .bottom) {
                SkyMesh(type: starter).ignoresSafeArea().accessibilityHidden(true)
                if isNight {
                    Stars().ignoresSafeArea().accessibilityHidden(true)
                    // Tap the night sky: a shooting star from there.
                    Color.clear.contentShape(.rect).ignoresSafeArea()
                        .onTapGesture(coordinateSpace: .named("today")) { p in
                            let m = Meteor(at: p)
                            meteors.append(m)
                            Task { try? await Task.sleep(for: .seconds(1.2)); meteors.removeAll { $0.id == m.id } }
                        }
                        .accessibilityHidden(true)
                    ForEach(meteors) { MeteorStreak(meteor: $0) }.accessibilityHidden(true)
                    // Fireflies in the sky only, fading out before they reach the pet.
                    Fireflies().opacity(0.6).ignoresSafeArea()
                        .mask(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.2), .init(color: .clear, location: 0.35)], startPoint: .top, endPoint: .bottom))
                }
                Particles(style: .ambient(Palette.type(starter).mix(with: .white, by: 0.5))).ignoresSafeArea()
                // The real sky, when the phone sent it: rain, snow, a storm's flashes.
                switch view.sky?.rawValue {
                case "rain", "storm":
                    Particles(style: .rain()).ignoresSafeArea().allowsHitTesting(false)
                    if view.sky?.rawValue == "storm", !reduceMotion { Lightning().ignoresSafeArea() }
                case "snow":
                    Particles(style: .snow()).ignoresSafeArea().allowsHitTesting(false)
                case "clear":
                    if !isNight { Particles(style: .sunlight()).ignoresSafeArea().allowsHitTesting(false) }
                case "cloudy":
                    DriftingClouds(dark: isNight || scheme == .dark).ignoresSafeArea().allowsHitTesting(false)
                default:
                    EmptyView()
                }
                // The hill sits inside the safe area (so the pet stands on its top); its colour carries on under the tab bar.
                VStack(spacing: 0) { Spacer(minLength: 0); ground.frame(height: hill * 0.5) }
                    .ignoresSafeArea(edges: .bottom)
                    .accessibilityHidden(true)
                // Hiding: only the top of its head shows over the hill, peeking and ducking.
                if hiding {
                    let size = min(240, geo.size.width * 0.6)
                    Button {
                        withAnimation(.spring(duration: 0.45, bounce: 0.45)) { hiding = false }
                        ate += 1
                    } label: {
                        PetFigure(look: .init(view.display), size: size, action: .happy)
                            .topper(view.topper ?? (milestone ? "party" : nil), size: size)
                            // Peeks up (eyes over the hill), looks one way, ducks, peeks again, looks the other.
                            .phaseAnimator([0.0, 1, 2, 3]) { content, p in
                                let duck = p == 2 ? size * 0.12 : 0
                                let look = p == 1 ? 6.0 : p == 3 ? -6 : 0
                                content
                                    .offset(y: duck)
                                    .rotationEffect(.degrees(look), anchor: .bottom)
                            } animation: { _ in reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.3).delay(0.6) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("找到它"))
                    .padding(.bottom, hill * 0.85 - size * 0.3)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                Hill()
                    .fill(LinearGradient(colors: [ground.mix(with: .white, by: scheme == .dark ? 0.08 : 0.25), ground], startPoint: .top, endPoint: .bottom))
                    .frame(height: hill)
                    .accessibilityHidden(true)

                // Fruit from the watch game: drag one onto the pet to feed it.
                if view.snacks > 0 {
                    SnackBasket(count: view.snacks, canEat: view.feedsLeft > 0, target: petFrame, full: { shakeNo += 1 }) {
                        ate += 1
                        munching = true
                        Task {
                            await model.feedSnack()
                            try? await Task.sleep(for: .seconds(1.6))
                            munching = false
                        }
                    }
                    // Part of the scene: its count badge stays small with big text too.
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 26)
                    .padding(.bottom, hill * 0.7)
                    .transition(.scale.combined(with: .opacity))
                }

                // Friends whose gifts wait unopened come to visit: their pets on the hill, a box bobbing over each.
                if !visitors.isEmpty {
                    Visitors(visitors: visitors) { v in
                        if v.gift { model.tab = .friends } else { Task { await model.wave(at: v.friend.id) } }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.large)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 22)
                        .padding(.bottom, hill * 0.62)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }

                // The keepsakes set out on the hill, around its feet.
                HillDecor(ids: Decor.ids(decor), kinds: Dictionary(view.itemBook.map { ($0.id, $0.kind) }, uniquingKeysWith: { a, _ in a }), width: geo.size.width)
                    .padding(.bottom, hill * 0.72)

                VStack(spacing: 14) {
                    if let line = bubble {
                        Button { showChat = true } label: {
                            Text(line).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                                .padding(.horizontal, 16).padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)
                        .glassCapsule(interactive: true)
                        .id(line)
                        .transition(AnyTransition(.blurReplace).combined(with: .scale(scale: 0.9, anchor: .bottom)))
                    }
                    LivePet(look: .init(view.display), size: min(240, geo.size.width * 0.6), mood: lightsOff ? .sleep : munching ? .happy : mood.action, greet: true, moves: view.moves,
                            // Beat the boss today: a victory dance as soon as it appears.
                            shaken: shakes,
                            posed: snaps,
                            heartRate: model.restingHr ?? 64,
                            showOff: view.battle.map { $0.won && $0.date >= AppModel.dayString(.now.addingTimeInterval(-86400)) } == true ? "dance" : nil)
                        // Lying down to sleep, its head is lower: the topper comes down with it.
                        .topper(view.topper ?? (milestone ? "party" : nil), size: min(240, geo.size.width * 0.6), drop: sleeping ? 0.36 : 0.12)
                        .rotationEffect(.degrees(lightsOff ? 0 : -tilt.lean * 14), anchor: .bottom)
                        .offset(x: lightsOff ? 0 : tilt.lean * 10)
                        // Full for today and offered more: a little head shake.
                        .keyframeAnimator(initialValue: 0.0, trigger: shakeNo) { content, x in content.offset(x: x) } keyframes: { _ in
                            SpringKeyframe(-10, duration: 0.08)
                            SpringKeyframe(10, duration: 0.1)
                            SpringKeyframe(-7, duration: 0.1)
                            SpringKeyframe(0, duration: 0.15)
                        }
                        // Snowing where you are: a pile of snow on its head, until the phone is shaken.
                        .overlay(alignment: .top) {
                            if view.sky?.rawValue == "snow", !snowOff, !hiding {
                                let size = min(240, geo.size.width * 0.6)
                                Topper(id: "snowcap", size: size)
                                    .offset(y: size * (!Topper.worn || (view.topper ?? (milestone ? "party" : nil)) == nil ? (sleeping ? 0.42 : 0.18) : (sleeping ? 0.3 : 0.06)))
                                    .transition(.asymmetric(insertion: .scale(scale: 0.2, anchor: .bottom).combined(with: .opacity), removal: .offset(y: 60).combined(with: .opacity)))
                            }
                        }
                        .overlay(alignment: .top) { Particles(style: .sparkles([.white, .white.opacity(0.7)]), trigger: snowFell).frame(height: 160).allowsHitTesting(false) }
                        // Raining where you are: a little umbrella over its head.
                        .overlay(alignment: .top) {
                            if ["rain", "storm"].contains(view.sky?.rawValue ?? "") {
                                Topper(id: "umbrella", size: min(240, geo.size.width * 0.6) * 0.8)
                                    .offset(x: min(240, geo.size.width * 0.6) * 0.2, y: min(240, geo.size.width * 0.6) * (sleeping ? 0.2 : -0.04))
                                    .rotationEffect(.degrees(8))
                                    .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                            }
                        }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("today")) } action: { petFrame = $0 }
                        .overlay { Particles(style: .hearts(), trigger: ate).allowsHitTesting(false) }
                        .keyframeAnimator(initialValue: 1.0, trigger: ate) { content, s in content.scaleEffect(x: 1 / s, y: s, anchor: .bottom) } keyframes: { _ in
                            SpringKeyframe(0.92, duration: 0.1)
                            SpringKeyframe(1.06, duration: 0.14)
                            SpringKeyframe(1.0, duration: 0.25)
                        }
                        // A milestone day: a cake at its feet; tap it and the candle goes out in a burst of confetti.
                        .overlay(alignment: .bottomTrailing) {
                            if milestone {
                                MilestoneCake(day: view.dayNumber, lit: blownOut != view.dayNumber, size: min(240, geo.size.width * 0.6) * 0.3) {
                                    blownOut = view.dayNumber
                                    wishReached = true
                                }
                                .offset(x: min(240, geo.size.width * 0.6) * 0.22, y: -20)
                                .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                            }
                        }
                        // The second companion, a step behind and smaller, to its side.
                        .overlay(alignment: .bottomLeading) {
                            if let p = view.partner {
                                LivePet(look: .pet(starter: p.starter, stage: p.stage, variant: p.form ?? p.variant, shiny: p.shiny), size: min(240, geo.size.width * 0.6) * 0.45, mood: lightsOff ? .sleep : .idle)
                                    .scaleEffect(x: -1)
                                    .offset(x: -min(240, geo.size.width * 0.6) * 0.32, y: -8)
                                    .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                            }
                        }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, hill * 0.8)
                .animation(Motion.base, value: bubble)
                .opacity(hiding ? 0 : 1)
                .scaleEffect(hiding ? 0.6 : 1, anchor: .bottom)
                .allowsHitTesting(!hiding)

                VStack(spacing: 14) {
                    if let steps = model.stepsSoFar {
                        Button { showSteps = true } label: { StepLine(steps: steps, target: walkTarget) }
                            .buttonStyle(.plain)
                            // Grows with big text, but not so tall it climbs over the visitors on the hill.
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                            .popover(isPresented: $showSteps) {
                                StepChart(target: walkTarget) { await model.stepsByHour() }
                                    .presentationCompactAdaptation(.popover)
                            }
                    }
                    if let p = primary {
                        Button { act(p) } label: {
                            Label(p.title, systemImage: p.icon)
                                .font(.headline)
                                .frame(maxWidth: 280)
                        }
                        .mainButton()
                        .id(p.title)
                        .transition(AnyTransition(.blurReplace))
                    }
                    shortcuts
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .animation(Motion.base, value: primary?.title)
            }
            .overlay(alignment: .top) { hud }
            // Lights down after goodnight: the room dims, only the stars and the sleeping pet; a tap lifts it.
            .overlay {
                if lightsOff {
                    Color.black.opacity(0.55).ignoresSafeArea()
                        .onTapGesture { withAnimation(.easeInOut(duration: 0.6)) { lightsOff = false } }
                        .accessibilityElement()
                        .accessibilityLabel(Text("开灯"))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { withAnimation(.easeInOut(duration: 0.6)) { lightsOff = false } }
                        .transition(.opacity)
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft), trigger: lightsOff)
            .coordinateSpace(.named("today"))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: ate)
        .sound(.soft, trigger: ate)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $openLetter) { date in
            if let letter = view.letters.first(where: { $0.date == date }) {
                LetterSheet(date: letter.date, text: letter.text, look: .init(view.display), plus: model.account?.plus == true,
                            words: model.account?.plus == true ? { await model.line("weekly", key: letter.date) } : nil)
                    .task { await model.readLetter(date) }
            }
        }
        .sheet(isPresented: $showChat) {
            TalkSheet(model: model, view: view)
        }
        .sheet(isPresented: $showMail) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        if !view.letters.isEmpty {
                            LettersSection(letters: view.letters.map { .init(date: $0.date, read: $0.read) }, plus: model.account?.plus == true) { date in
                                showMail = false
                                openLetter = date
                            }
                        }
                        FeedSection(feed: view.feed.map { .init(date: $0.date, text: $0.text) })
                    }
                    .padding(16)
                }
                .navigationTitle("信箱")
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $showStory) {
            if let card = view.card {
                MorningStory(card: card, display: view.display, startPage: model.storyPage, autoplay: model.fixedScreen == nil) { showStory = false }
            }
        }
        // A growth step's gift opens after the morning story, once for each morning.
        .fullScreenCover(isPresented: Binding(get: { !openingGifts.isEmpty }, set: { if !$0 { openingGifts = [] } })) {
            GiftSheet(gifts: openingGifts, display: view.display, pick: { skill in Task { await model.pickGift(skill) } }) { openingGifts = [] }
        }
        .task(id: "\(view.today)-\(view.steps.gifts.count)-\(showStory)") { openGifts() }
        // A milestone day: confetti, once.
        .overlay {
            if milestone && celebrated != view.dayNumber {
                ConfettiBurst().ignoresSafeArea()
                    .task {
                        try? await Task.sleep(for: .seconds(4))
                        celebrated = view.dayNumber
                    }
            }
        }
        // The walk wish reached while you're looking (or the cake's candle blown out): confetti and a hop, then it's gone.
        .overlay {
            if wishReached {
                ConfettiBurst().ignoresSafeArea()
                    .task {
                        try? await Task.sleep(for: .seconds(4))
                        wishReached = false
                    }
            }
        }
        .onChange(of: model.stepsSoFar) { old, new in
            guard let target = walkTarget, let old, let new, old < target else { return }
            // Each quarter of the way while you watch: a little hop and a puff of hearts.
            if new < target {
                if Int(new / target * 4) > Int(old / target * 4) { ate += 1 }
                return
            }
            wishReached = true
            munching = true
            Task { try? await Task.sleep(for: .seconds(2)); munching = false }
        }
        .sensoryFeedback(.success, trigger: wishReached)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: meteors.count) { old, new in new > old }
        .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
            shakes += 1
            guard view.sky?.rawValue == "snow", !snowOff else { return }
            snowFell += 1
            withAnimation(.easeIn(duration: 0.35)) { snowOff = true }
            Task {
                try? await Task.sleep(for: .seconds(90))
                withAnimation(.spring(duration: 1.2, bounce: 0.2)) { snowOff = false }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            snaps += 1
            guard !reduceMotion else { return }
            Task {
                withAnimation(.easeIn(duration: 0.05)) { flash = true }
                try? await Task.sleep(for: .milliseconds(70))
                withAnimation(.easeOut(duration: 0.45)) { flash = false }
            }
        }
        .overlay { Color.white.opacity(flash ? 0.85 : 0).ignoresSafeArea().allowsHitTesting(false) }
        .onAppear { if !reduceMotion, model.fixedScreen == nil { tilt.start() } }
        // A tapped notification: the morning story, or the letter it was about.
        .onChange(of: model.pendingOpen, initial: true) { _, target in
            guard let target else { return }
            model.pendingOpen = nil
            if target == "morning", view.card != nil { showStory = true }
            if target.hasPrefix("letter:") { openLetter = String(target.dropFirst("letter:".count)) }
        }
        .task {
            // Some days, a while after you arrive, it slips behind the hill to be found.
            let today = AppModel.dayString(.now)
            let forced = model.fixedScreen == "today-hide"
            guard forced || (model.fixedScreen == nil && hideDay != today && !isNight && Int.random(in: 0..<4) == 0) else { return }
            hideDay = today
            try? await Task.sleep(for: .seconds(forced ? 0.5 : 6))
            guard !lightsOff, !showStory else { return }
            withAnimation(.spring(duration: 0.6, bounce: 0.2)) { hiding = true }
        }
        .onDisappear { tilt.stop() }
        // At night the whole screen is the night: glass controls and the tab bar go dark with the sky.
        .environment(\.colorScheme, isNight ? .dark : scheme)
        .toolbarColorScheme(isNight ? .dark : nil, for: .tabBar)
        .task { if model.friends == nil { await model.loadFriends() } }
        // While Today is on screen, steps keep up (every half minute): the line moves as you walk.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await model.refreshToday()
            }
        }
        .task {
            // Away for more than a day and a half: it missed you, and says so.
            let now = Date.now.timeIntervalSince1970
            welcomeBack = lastOpened > 0 && now - lastOpened > 36 * 3600
            lastOpened = now
            if welcomeBack {
                try? await Task.sleep(for: .seconds(5))
                welcomeBack = false
            }
        }
        .task {
            // The story plays by itself the first time the app opens on a new morning.
            guard let card = view.card else { return }
            if model.fixedScreen == "story" || (model.fixedScreen == nil && storySeen != card.date) {
                storySeen = card.date
                try? await Task.sleep(for: .milliseconds(model.tour ? 300 : 600))
                showStory = true
            }
        }
    }

    private var starter: String { view.display.starter.rawValue }

    private var isNight: Bool {
        let h = Calendar.current.component(.hour, from: .now)
        return h < 6 || h >= 20
    }

    /// The ground under the pet: the page colour leaning toward its type; deep and tinted at night, never black.
    private var ground: Color {
        let tint = Palette.type(starter)
        return scheme == .dark || isNight
            ? tint.mix(with: Color(red: 0.07, green: 0.08, blue: 0.16), by: 0.72)
            : tint.mix(with: Palette.bg, by: 0.62)
    }

    private var walkTarget: Double? {
        view.wish.flatMap { $0.kind == "walk" ? $0.target : nil }
    }

    // MARK: Mood

    /// How it feels right now, from what the server already decided (condition, evolution) and today's steps.
    private var mood: (action: PetFigure.Action, line: String?) {
        let hour = Calendar.current.component(.hour, from: .now)
        if hour < 6 || hour >= 23 { return (.sleep, nil) }
        if view.display.evolution.ready { return (.happy, String(localized: "我感觉身体在发光！")) }
        if let target = walkTarget, let steps = model.stepsSoFar {
            if steps >= target { return (.happy, String(localized: "今天走够啦，好开心！")) }
            if hour >= 15 && steps < target * 0.3 { return (.bored, String(localized: "想出去走走……")) }
        }
        if view.condition < 0.95 { return (.sleepy, String(localized: "有点累，今晚早点睡吧")) }
        return (.idle, view.short ?? view.card?.surprise.short)
    }

    private var bubble: String? {
        welcomeBack ? String(localized: "你回来啦！好想你") : mood.line
    }

    // MARK: The one button

    private enum Primary: Equatable {
        case evolve, boss, morning(Int), egg, squad, letter(String), goodnight, chat

        var title: String {
            switch self {
            case .evolve: String(localized: "可以进化了")
            case .boss: String(localized: "去打 Boss")
            case .morning(let gain): gain > 0 ? String(localized: "看今天早上 +\(gain)") : String(localized: "看今天早上")
            case .egg: String(localized: "新的蛋")
            case .squad: String(localized: "小队宝箱")
            case .letter: String(localized: "读来信")
            case .goodnight: String(localized: "晚安")
            case .chat: String(localized: "跟它说句话")
            }
        }

        var icon: String {
            switch self {
            case .evolve: "sparkles"
            case .boss: "bolt.shield.fill"
            case .morning: "sun.horizon.fill"
            case .egg: "oval.portrait.fill"
            case .squad: "gift.fill"
            case .letter: "envelope.fill"
            case .goodnight: "moon.zzz.fill"
            case .chat: "bubble.left.fill"
            }
        }
    }

    /// The most useful thing to do now, in order: evolve, fight, this morning, an unread letter, a word with it.
    private var primary: Primary? {
        if view.display.evolution.ready { return .evolve }
        if view.bossPending != nil { return .boss }
        if let card = view.card, storySeen != card.date { return .morning(Int(card.gain)) }
        if !view.partnerChoices.isEmpty { return .egg }
        if let s = model.squad?.squad, s.cleared, !s.claimed { return .squad }
        if let letter = view.letters.first(where: { !$0.read }) { return .letter(letter.date) }
        if isNight, Calendar.current.component(.hour, from: .now) >= 20, !view.saidGoodnight { return .goodnight }
        if view.chatsLeft > 0 { return .chat }
        return nil
    }

    private func act(_ p: Primary) {
        switch p {
        case .evolve: model.tab = .pet
        case .boss: model.showBattle = true
        case .morning:
            if let card = view.card { storySeen = card.date }
            showStory = true
        case .egg: model.tab = .pet
        case .squad: model.tab = .friends
        case .letter(let date): openLetter = date
        case .goodnight:
            withAnimation(.easeInOut(duration: 1.6)) { lightsOff = true }
            Task { await model.goodnight() }
        case .chat: showChat = true
        }
    }

    /// The rest of today, one tap away.
    private var shortcuts: some View {
        GlassGroup {
            HStack(spacing: 14) {
                if view.card != nil {
                    shortcut("sun.horizon", Text("今天早上")) {
                        if let card = view.card { storySeen = card.date }
                        showStory = true
                    }
                }
                shortcut("envelope", Text("信箱"), dot: view.letters.contains { !$0.read }) { showMail = true }
                shortcut("bubble.left", Text("聊天"), dot: view.chatsLeft > 0) { showChat = true }
            }
        }
    }

    private func shortcut(_ icon: String, _ label: Text, dot: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.body.weight(.semibold)).frame(width: 48, height: 48)
                .overlay(alignment: .topTrailing) {
                    if dot { Circle().fill(Palette.bad).frame(width: 9, height: 9).offset(x: -9, y: 9) }
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(onSky)
        .glassCircle()
        .accessibilityLabel(label)
    }

    /// Up to three friends on the hill: those with a gift waiting (a box over them), then those who waved (waving).
    private var visitors: [Visitor] {
        guard let f = model.friends else { return [] }
        var seen = Set<String>()
        var out: [Visitor] = []
        for g in f.gifts where !seen.contains(g.fromId) {
            guard let friend = f.friends.first(where: { $0.id == g.fromId }) else { continue }
            seen.insert(g.fromId)
            out.append(Visitor(friend: friend, gift: true))
        }
        for id in view.waves where !seen.contains(id) {
            guard let friend = f.friends.first(where: { $0.id == id }) else { continue }
            seen.insert(id)
            out.append(Visitor(friend: friend, gift: false))
        }
        return Array(out.prefix(3))
    }

    private var onSky: Color { isNight || scheme == .dark ? .white : Palette.ink }

    /// The day count and settings. Evolution progress lives on the pet page, where you act on it.
    private var hud: some View {
        HStack {
            // Name and day; when it doesn't fit (big text, long names) the name goes first, then the words.
            ViewThatFits(in: .horizontal) {
                if let name = view.petName { Text("\(name) · ") + Text("第 \(view.dayNumber) 天") }
                Text("第 \(view.dayNumber) 天")
                Text(verbatim: "\(view.dayNumber)")
            }
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .padding(.horizontal, 12).frame(minHeight: 40)
                .glassCapsule()
                .layoutPriority(1)
                .shimmer(Self.milestones.contains(view.dayNumber))
                // Whichever variant fits, VoiceOver hears the name and the day.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(view.petName.map { Text("\($0) · ") + Text("第 \(view.dayNumber) 天") } ?? Text("第 \(view.dayNumber) 天"))
            if let c = view.challenge {
                Button { showChallenge = true } label: { ChallengeChip(name: c.name, week: c.week, goal: c.goal, done: c.done) }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showChallenge) {
                        ChallengeCard(challenge: .init(kind: c.kind, name: c.name, goal: c.goal, week: c.week, done: c.done, item: c.item, itemName: c.itemName, today: c.today)).presentationCompactAdaptation(.popover)
                    }
            }
            Spacer()
            // This morning's real sky, when the phone sent it: the weather that's bringing its monsters out.
            if let sky = view.sky?.rawValue {
                Button { showSky = true } label: {
                    Image(systemName: SkyLook.symbol(sky))
                        .symbolRenderingMode(.multicolor)
                        .font(.body.weight(.semibold))
                        .symbolEffect(.breathe, options: .repeating)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .glassCircle()
                .accessibilityLabel(Text("真实天气"))
                .accessibilityValue(SkyLook.name(sky))
                .transition(.scale.combined(with: .opacity))
                // The sky's effect as a picture: the sky, an arrow, the type it brings out.
                .popover(isPresented: $showSky) {
                    HStack(spacing: 14) {
                        Image(systemName: SkyLook.symbol(sky)).symbolRenderingMode(.multicolor).font(.largeTitle)
                        Image(systemName: "arrow.right").foregroundStyle(Palette.faint)
                        Circle().fill(Palette.type(SkyLook.type(sky)).gradient).frame(width: 44, height: 44)
                            .overlay(Image(systemName: "arrow.up").font(.headline.weight(.heavy)).foregroundStyle(.white))
                    }
                    .padding(20)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(SkyLook.name(sky))
                    .presentationCompactAdaptation(.popover)
                }
            }
            Button { model.showSettings = true } label: {
                Image(systemName: "gearshape.fill").font(.body.weight(.semibold)).frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .glassCircle()
            .accessibilityLabel(Text("设置"))
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .foregroundStyle(onSky)
        .overlay(alignment: .bottom) {
            // A limited-time event, while it runs: one line under the header.
            if let event = model.events.first(where: { $0.isOn(AppModel.dayString(.now)) }) {
                Button { showEvent = true } label: { Label(event.text, systemImage: "sparkles") }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showEvent) { EventCard(event: event).presentationCompactAdaptation(.popover) }
                    .font(.caption.weight(.bold))
                    .symbolEffect(.pulse, options: .repeating)
                    .padding(.horizontal, 12).frame(height: 30)
                    .glassCapsule()
                    .foregroundStyle(onSky)
                    .offset(y: 38)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}

/// Today's steps as one thin line under the pet, against the wish's target when there is one.
struct StepLine: View {
    let steps: Double
    let target: Double?
    @State private var shown = false

    var body: some View {
        let done = target.map { steps >= $0 } ?? false
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "figure.walk")
                .foregroundStyle(done ? Palette.good : Palette.accent)
                .contentTransition(.symbolEffect(.replace))
            if let target {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Palette.ink.opacity(0.1))
                        Capsule().fill(done ? Palette.good : Palette.accent)
                            .frame(width: max(6, g.size.width * min(1, shown ? steps / target : 0)))
                    }
                }
                .frame(height: 6)
            }
            ViewThatFits(in: .horizontal) {
                if let target {
                    Text("\(Int(steps).formatted()) / \(Int(target).formatted()) 步")
                    Text(verbatim: "\(Int(steps).formatted()) / \(Int(target).formatted())")
                } else {
                    Text("今天 \(Int(steps).formatted()) 步")
                }
                Text(verbatim: Int(steps).formatted())
            }
            .fixedSize(horizontal: false, vertical: true)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText(value: steps))
        }
        .padding(.horizontal, 16)
        .frame(height: 40)
        .frame(maxWidth: 320)
        .glassCapsule()
        .onAppear { withAnimation(.smooth(duration: 1.0).delay(0.3)) { shown = true } }
        // One element whatever variant fits: the steps, against the wish when there is one.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("步数"))
        .accessibilityValue(target.map { Text("\(Int(steps).formatted()) / \(Int($0).formatted()) 步") } ?? Text("今天 \(Int(steps).formatted()) 步"))
    }
}

extension String: @retroactive Identifiable {
    public var id: String { self }
}

/// The mailbox: each letter an envelope. Unread ones are still closed under a wax seal; read ones lie open with the
/// paper peeking out.
struct LettersSection: View {
    struct Row: Hashable {
        let date: String
        let read: Bool
    }

    let letters: [Row]
    /// Plus letters are sealed in wax; the plain ones are just folded.
    var plus = false
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "来信", trailing: letters.contains { !$0.read } ? String(localized: "未读") : nil)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(letters.prefix(6), id: \.date) { letter in
                        Button { open(letter.date) } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                EnvelopeArt(width: 100, flap: letter.read ? 1 : 0, flapBehind: letter.read, sealed: plus && !letter.read, rise: letter.read ? 0.3 : 0)
                                    .animation(Motion.slow, value: letter.read)
                                Text("\(Self.monthDay(letter.date)) 的周信").font(.subheadline.weight(.semibold))
                            }
                            .frame(width: 128, alignment: .leading)
                            .surface(padding: 14)
                        }
                        .buttonStyle(PressScale())
                        .accessibilityValue(letter.read ? Text(verbatim: "") : Text("未读"))
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
    }

    static func monthDay(_ date: String) -> String {
        String(date.dropFirst(5)).replacingOccurrences(of: "-", with: "/")
    }
}

/// A letter, opened in front of you: the seal pops, the flap lifts, the paper slides out and unfolds, and the words
/// come onto it line by line, signed at the bottom by the pet itself. A tap anywhere skips to the whole letter.
struct LetterSheet: View {
    let date: String
    let text: String
    /// Who signs it (its sprite at the bottom).
    var look: PetFigure.Look?
    /// Plus: sealed in wax, and written fresh by the pet (`words` is asked for as it opens; the template `text` stands in).
    var plus = false
    var words: (() async -> String?)?
    @State private var aiText: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var paperSpace
    @State private var sealBroken = false
    @State private var flapOpen = false
    @State private var flapBehind = false
    @State private var paperOut = false
    @State private var unfolded = false
    @State private var written = 0.0
    @State private var signed = false
    @State private var skipped = false

    var body: some View {
        NavigationStack {
            ScrollView {
                ZStack(alignment: .top) {
                    if unfolded {
                        letter
                            .matchedGeometryEffect(id: "paper", in: paperSpace)
                            .transition(.opacity)
                    } else {
                        EnvelopeArt(width: 240, flap: flapOpen ? 1 : 0, flapBehind: flapBehind, sealed: plus && !sealBroken,
                                    rise: paperOut ? 1 : 0, space: paperSpace)
                            .padding(.top, 24)
                            .frame(maxWidth: .infinity)
                            .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .bottom).combined(with: .opacity)))
                    }
                }
                .padding(16)
                .contentShape(.rect)
                .onTapGesture(perform: skip)
            }
            .navigationTitle(Text("\(LettersSection.monthDay(date)) 的周信"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("好") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.regularMaterial)
        .sensoryFeedback(.impact(weight: .light), trigger: sealBroken)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: unfolded)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.6), trigger: signed)
        // The seal stamped open (a plain letter just gives), then the paper unfolding. Reduce Motion: it's simply there.
        .onChange(of: sealBroken) { _, on in
            guard on, !reduceMotion else { return }
            plus ? JournalSound.stamp() : JournalSound.page()
        }
        .onChange(of: unfolded) { _, on in
            guard on, !reduceMotion else { return }
            JournalSound.page()
        }
        .task { await play() }
    }

    private var bodyText: String { aiText ?? text }

    private var letter: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(bodyText)
                .font(.system(.body, design: .serif))
                .lineSpacing(8)
                .foregroundStyle(Tone.ink)
                .textRenderer(WriteOut(progress: written, byLine: true))
                .frame(maxWidth: .infinity, alignment: .leading)
            // The signature: a pen stroke, and the pet on it.
            ZStack(alignment: .bottom) {
                Swash()
                    .trim(from: 0, to: signed ? 1 : 0)
                    .stroke(Palette.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 96, height: 16)
                if signed, let look {
                    PetFigure(look: look, size: 56, action: .happy)
                        .padding(.bottom, 6)
                        .transition(.scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
                }
            }
            .frame(height: 72, alignment: .bottom)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityHidden(true)
        }
        .padding(24)
        .background {
            ZStack {
                PaperLook.paper
                PaperGrain()
            }
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
        }
    }

    /// The opening, beat by beat. Reduce Motion: the letter is just there.
    private func play() async {
        // Its own words are already on the way while the envelope opens (kept on the phone after the first time).
        let fresh = Task { await words?() }
        guard !reduceMotion else {
            if let t = await fresh.value { aiText = t }
            // Set as the sheet comes up, without the morph: the letter is simply there.
            written = 1
            sealBroken = true
            unfolded = true
            signed = true
            return
        }
        guard await beat(0.35) else { return }
        withAnimation(Motion.pop) { sealBroken = true }
        guard await beat(0.12) else { return }
        withAnimation(.spring(duration: 0.5, bounce: 0.15)) { flapOpen = true }
        guard await beat(0.45) else { return }
        flapBehind = true
        withAnimation(.spring(duration: 0.55, bounce: 0.2)) { paperOut = true }
        guard await beat(0.55) else { return }
        withAnimation(.spring(duration: 0.6, bounce: 0.12)) { unfolded = true }
        guard await beat(0.45) else { return }
        if let t = await fresh.value, !skipped { aiText = t }
        let time = min(5, max(1.2, Double(bodyText.count) * 0.03))
        withAnimation(.linear(duration: time)) { written = 1 }
        guard await beat(time) else { return }
        withAnimation(Motion.pop) { signed = true }
    }

    private func beat(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled && !skipped
    }

    private func skip() {
        guard !signed else { return }
        skipped = true
        flapBehind = true
        withAnimation(Motion.base) {
            sealBroken = true
            flapOpen = true
            paperOut = true
            unfolded = true
            // Past 1 (drawn the same as 1), so a write-out already heading for 1 is overtaken rather than left to run.
            written = 1.001
            signed = true
        }
    }
}

/// An envelope, seen from the back: the inside, the paper, the pocket in front of it, the flap on top (it lifts on
/// its top edge and, once open, drops behind the paper) and the wax seal on the flap's tip.
struct EnvelopeArt: View {
    let width: CGFloat
    /// 0 closed, 1 open.
    var flap: Double = 0
    var flapBehind = false
    var sealed = true
    /// 0 tucked in, 1 slid out.
    var rise: Double = 0
    /// Ties the paper to the full letter it unfolds into.
    var space: Namespace.ID?

    var body: some View {
        let h = width * 0.6
        let room = h * 0.72
        let flapH = h * 0.66
        let corner = RoundedRectangle(cornerRadius: width * 0.05, style: .continuous)
        ZStack {
            corner.fill(PaperLook.inside)
                .frame(width: width, height: h)
                .position(x: width / 2, y: room + h / 2)
            paper
                .frame(width: width * 0.86, height: h * 0.84)
                .position(x: width / 2, y: room + h * 0.5 - rise * h * 0.62)
                .zIndex(1)
            EnvelopePocket()
                .fill(PaperLook.envelope)
                .overlay { EnvelopePocket().stroke(PaperLook.edge, style: StrokeStyle(lineWidth: 1, lineJoin: .round)) }
                .clipShape(corner)
                .frame(width: width, height: h)
                .position(x: width / 2, y: room + h / 2)
                .zIndex(2)
            EnvelopeFlap()
                .fill(PaperLook.flap)
                .overlay { EnvelopeFlap().stroke(PaperLook.edge, style: StrokeStyle(lineWidth: 1, lineJoin: .round)) }
                .brightness(flap > 0.5 ? -0.04 : 0)
                .frame(width: width, height: flapH)
                .rotation3DEffect(.degrees(flap * 180), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.35)
                .position(x: width / 2, y: room + flapH / 2)
                .zIndex(flapBehind ? 0.5 : 3)
            if sealed {
                WaxSeal(size: width * 0.17)
                    .position(x: width / 2, y: room + flapH * 0.92)
                    .zIndex(4)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
            }
        }
        .frame(width: width, height: room + h)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var paper: some View {
        let sheet = RoundedRectangle(cornerRadius: 4, style: .continuous).fill(PaperLook.paper)
        if let space {
            sheet.matchedGeometryEffect(id: "paper", in: space)
        } else {
            sheet
        }
    }
}

/// The flap: a triangle hanging from the top edge.
struct EnvelopeFlap: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// The front pocket: everything below a V from the top corners, open above it.
struct EnvelopePocket: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.62))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A red wax seal with a heart pressed into it.
struct WaxSeal: View {
    var size: CGFloat = 24
    static let wax = Color(light: 0xC2413A, dark: 0xD9574E)

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Self.wax.mix(with: .white, by: 0.3), Self.wax, Self.wax.mix(with: .black, by: 0.25)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7))
            Circle().strokeBorder(.black.opacity(0.18), lineWidth: max(1, size * 0.06)).padding(size * 0.14)
            Image(systemName: "heart.fill").font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(.black.opacity(0.22))
        }
        .frame(width: size, height: size)
        .shadow(color: Self.wax.opacity(0.35), radius: 3, y: 1.5)
    }
}

/// Letter paper: warm, a little darker at night.
enum PaperLook {
    static let paper = Color(light: 0xFBF7EE, dark: 0x2A2621)
    static let envelope = Color(light: 0xF1E6D0, dark: 0x3B342A)
    static let flap = Color(light: 0xE8DABD, dark: 0x463E32)
    static let inside = Color(light: 0xD6C3A0, dark: 0x27221C)
    static let edge = Color(light: 0xD5C5A6, dark: 0x564C3D)
}

/// The paper's grain: fine specks and a few fibres, the same every time (a fixed seed).
struct PaperGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
            func next() -> Double {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 11) * 0x1p-53
            }
            let area = size.width * size.height
            let specks = min(2400, Int(area / 140))
            for _ in 0..<specks {
                let d = 0.4 + next() * 0.9
                let dot = CGRect(x: next() * size.width, y: next() * size.height, width: d, height: d)
                ctx.fill(Path(ellipseIn: dot), with: .color(Palette.ink.opacity(0.02 + next() * 0.04)))
            }
            for _ in 0..<min(160, specks / 12) {
                let x = next() * size.width, y = next() * size.height
                let angle = next() * .pi * 2, length = 3 + next() * 7
                var fibre = Path()
                fibre.move(to: CGPoint(x: x, y: y))
                fibre.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
                ctx.stroke(fibre, with: .color(Palette.ink.opacity(0.035)), lineWidth: 0.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A pen flourish under the signature.
struct Swash: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.2))
        p.addCurve(to: CGPoint(x: r.midX, y: r.midY),
                   control1: CGPoint(x: r.minX + r.width * 0.2, y: r.maxY),
                   control2: CGPoint(x: r.minX + r.width * 0.35, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.midY - r.height * 0.2),
                   control1: CGPoint(x: r.minX + r.width * 0.65, y: r.maxY),
                   control2: CGPoint(x: r.minX + r.width * 0.85, y: r.minY))
        return p
    }
}

/// Writes text out as `progress` goes 0 → 1, without moving the layout: glyph by glyph (each one fading and settling
/// into place), or line by line for a letter.
struct WriteOut: TextRenderer {
    var progress: Double
    var byLine = false

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        guard progress < 1 else {
            for line in layout { ctx.draw(line) }
            return
        }
        if byLine {
            let count = Double(layout.count)
            for (i, line) in layout.enumerated() {
                let t = min(1, max(0, progress * (count + 1) - Double(i)))
                guard t > 0 else { continue }
                var c = ctx
                c.opacity = t
                c.translateBy(x: 0, y: (1 - t) * 6)
                c.draw(line)
            }
        } else {
            let slices = layout.flatMap { line in line }.flatMap { run in run }
            let spread = 4.0
            let count = Double(slices.count)
            for (i, slice) in slices.enumerated() {
                let t = min(1, max(0, (progress * (count + spread) - Double(i)) / spread))
                guard t > 0 else { continue }
                var c = ctx
                c.opacity = t
                c.translateBy(x: 0, y: (1 - t) * 3)
                c.draw(slice)
            }
        }
    }
}

/// Three lines a day. Tap a reply and the chip flies up into your bubble; the pet, a little sprite beside its own
/// bubbles, types (its face and three dots), then its line writes itself out and it reacts to what you said.
/// The talk as a sheet: open all the way, the box right there to type in; down to half to watch the island.
struct TalkSheet: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var detent: PresentationDetent = .large

    var body: some View {
        ChatSection(model: model, view: view)
            .presentationDetents([.medium, .large], selection: $detent)
            // The island stays up there and alive: its answer floats over its head too.
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            // the journal's paper, light whatever the phone's setting, like every other sheet of the island
            .environment(\.colorScheme, .light)
            .environment(\.inJournal, true)
            .presentationBackground(Paper.card)
            .presentationCornerRadius(28)
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.light)
    }
}

struct ChatSection: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var typed = ""
    @FocusState private var typing: Bool
    /// The quick reply on its way: it left the chips and sits as your bubble until the server's line takes its place.
    @State private var pending: Pending?
    /// The reply last tapped, for how the pet takes it.
    @State private var asked: String?
    /// Today's lines already on screen; newer ones are played in one at a time.
    @State private var shown: Int?
    /// It's typing its answer (its face and three dots).
    @State private var petTyping = false
    /// The line being written out now.
    @State private var writing: String?
    /// How it feels about what you said, for a moment after its answer lands.
    @State private var mood: PetFigure.Action = .idle
    @State private var sent = 0
    @State private var landed = 0
    @State private var hearts = 0
    @State private var yawns = 0
    @State private var plusShown = false
    /// The talking days before today, oldest first, and whether there are earlier ones still (docs/design/43 §4).
    @State private var earlier: [TalkHistory.Day] = []
    @State private var earlierMore = false
    @State private var loadingEarlier = false
    /// Saying it instead of typing (on the phone's own recogniser).
    @State private var voice = VoiceInput()
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Pending: Equatable {
        let id: String
        let label: String
    }

    private struct Said: Identifiable {
        let id: String
        let mine: Bool
        let text: String
        var promise: String? = nil
        var basis: [TalkBasis]? = nil
        /// One of its free-talk answers (it can be flagged), and whether it was.
        var talk: UUID? = nil
        var flagged = false
    }
    /// The answer the one-time "not a doctor" slip sits under: the first with numbers (docs/design/44 §4).
    @AppStorage("talk.notDoctor") private var notDoctor = ""

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SectionHeader(title: "跟它说句话")
                        // What's left today, as dots.
                        HStack(spacing: 4) {
                            ForEach(0..<3, id: \.self) { i in
                                Circle().fill(i < view.chatsLeft ? Palette.accent : Paper.soft.opacity(0.4)).frame(width: 7, height: 7)
                                    .scaleEffect(i < view.chatsLeft ? 1 : 0.8)
                            }
                        }
                        .animation(Motion.pop, value: view.chatsLeft)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("今天还能说 \(view.chatsLeft) 句"))
                    }
                    if !earlier.isEmpty { earlierDays(proxy) }
                    VStack(alignment: .leading, spacing: 8) {
                        let lines = said
                        let typingNow = petTyping || model.talk.thinking
                        let face: String? = typingNow ? nil : lines.last(where: { !$0.mine })?.id
                        // Nothing from it yet: it waits for you, a little bored.
                        if !typingNow && !lines.contains(where: { !$0.mine }) {
                            petRow(face: true) { EmptyView() }
                                .transition(.opacity)
                        }
                        ForEach(lines) { line in
                            if line.mine {
                                mineRow(bubble(line.text, mine: true))
                                    .transition(arrives(.bottomTrailing))
                            } else {
                                petRow(face: face == line.id) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        PetBubble(text: line.text, write: writing == line.id, voice: WorldEngine.sheetBase(PetFigure.Look(view.display)))
                                            .contextMenu {
                                                if let id = line.talk, !line.flagged {
                                                    Button("这句不对", systemImage: "flag") {
                                                        withAnimation(reduceMotion ? nil : Motion.base) { model.flagTalk(id) }
                                                    }
                                                }
                                            }
                                        if line.flagged {
                                            Label("已标记", systemImage: "flag.fill")
                                                .font(.caption2)
                                                .foregroundStyle(Paper.soft)
                                                .transition(.opacity)
                                        }
                                        if let promise = line.promise { PromiseSlip(text: promise) }
                                        if let basis = line.basis {
                                            BasisChips(basis: basis)
                                                .onAppear { if notDoctor.isEmpty { notDoctor = line.id } }
                                            if notDoctor == line.id {
                                                Text("我会看你的手表数据说说话，但我不是医生。")
                                                    .font(.caption2).foregroundStyle(Paper.soft)
                                            }
                                        }
                                    }
                                }
                                .transition(arrives(.bottomLeading))
                            }
                        }
                        if let pending {
                            mineRow(bubble(pending.label, mine: true).matchedGeometryEffect(id: pending.id, in: space))
                                .transition(.asymmetric(insertion: .identity, removal: .opacity))
                        }
                        if typingNow {
                            petRow(face: true) { TypingDots() }
                                .transition(arrives(.bottomLeading))
                        }
                    }
                    .animation(Motion.pop, value: model.talk.lines.count)
                    .animation(Motion.base, value: model.talk.thinking)
                    .surface()
                }
                .padding(16)
                Color.clear.frame(height: 1).id(Self.end)
            }
            // the last week of talk comes in above today's, the view staying where it is (at the latest line)
            .task { await loadEarlier(nil) }
            // It opens at the latest line, and stays there as lines come and the keyboard rises.
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            // The box and the quick replies sit on the sheet's bottom edge, so the keyboard lifts them with it.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    // Free talk on the device's own model, when this phone has it.
                    if model.talk.available && model.talk.left > 0 {
                        HStack(spacing: 8) {
                            TextField("", text: $typed, prompt: Text(Image(systemName: "bubble.left")))
                                .focused($typing)
                                .submitLabel(.send)
                                .onSubmit(send)
                                // A turn is at most so many characters (free 60, Plus 500): the count shows near the end.
                                .onChange(of: typed) { _, t in if t.count > model.talk.maxChars { typed = String(t.prefix(model.talk.maxChars)) } }
                                .padding(.leading, 14)
                                .padding(.trailing, typed.count >= model.talk.maxChars - 10 ? 52 : 14)
                                .frame(height: 40)
                                .background(Tone.chip, in: .capsule)
                                .overlay(alignment: .trailing) {
                                    if typed.count >= model.talk.maxChars - 10 {
                                        Text(verbatim: "\(typed.count)/\(model.talk.maxChars)")
                                            .font(.caption2.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(typed.count >= model.talk.maxChars ? AnyShapeStyle(Palette.bad) : AnyShapeStyle(Tone.muted))
                                            .contentTransition(.numericText())
                                            .padding(.trailing, 12)
                                            .transition(.opacity)
                                    }
                                }
                                .animation(Motion.fast, value: typed.count >= model.talk.maxChars - 10)
                                // what it hears goes into the box as it comes, to be fixed before sending
                                .onChange(of: voice.heard) { _, t in if voice.listening { typed = String(t.prefix(model.talk.maxChars)) } }
                            if VoiceInput.available {
                                Button {
                                    if voice.listening {
                                        voice.stop()
                                    } else {
                                        typing = false
                                        Task { _ = await voice.start() }
                                    }
                                } label: {
                                    Image(systemName: voice.listening ? "waveform" : "mic.fill")
                                        .font(.headline)
                                        .symbolEffect(.variableColor.iterative, isActive: voice.listening && !reduceMotion)
                                        .contentTransition(.symbolEffect(.replace))
                                        .frame(width: 40, height: 40)
                                }
                                .buttonStyle(PressScale())
                                .foregroundStyle(voice.listening ? .white : Palette.accent)
                                .background(voice.listening ? AnyShapeStyle(Palette.bad) : AnyShapeStyle(Tone.chip), in: .circle)
                                .animation(Motion.fast, value: voice.listening)
                                .sensoryFeedback(.impact(weight: .light), trigger: voice.listening)
                                .accessibilityLabel(Text(voice.listening ? "停" : "说"))
                            }
                            Button(action: send) {
                                Image(systemName: "arrow.up").font(.headline.weight(.bold)).frame(width: 40, height: 40)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.white)
                            .background(typed.isEmpty ? Paper.soft : Palette.accent, in: .circle)
                            .disabled(typed.isEmpty || model.talk.thinking)
                            .accessibilityLabel(Text("发送"))
                        }
                    } else if model.talk.available, model.account?.plus != true {
                        // Today's turns are used: tomorrow brings more, Plus talks on.
                        Button { plusShown = true } label: {
                            HStack(spacing: 6) {
                                Text("明天还能说 \(model.talk.limit) 句")
                                Text(verbatim: "·").foregroundStyle(Tone.muted)
                                Text("Plus 不限").foregroundStyle(Palette.accent)
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity).frame(height: 40)
                            .background(Tone.chip, in: .capsule)
                        }
                        .buttonStyle(PressScale())
                        .transition(.opacity)
                    }
                    if view.chatsLeft > 0 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(view.replies, id: \.id) { reply in
                                    let away = pending?.id == reply.id
                                    Button { say(reply.id, reply.label) } label: {
                                        Text(reply.label).font(.subheadline.weight(.medium))
                                    }
                                    .otherButtonSmall()
                                    // Where the chip takes off from (and lands back on, if it couldn't be sent).
                                    .background {
                                        if !away { Capsule().fill(.clear).matchedGeometryEffect(id: reply.id, in: space) }
                                    }
                                    .opacity(away ? 0 : 1)
                                    .scaleEffect(away ? 0.9 : 1)
                                    .disabled(model.busy != nil || pending != nil || petTyping)
                                }
                            }
                        }
                        .scrollClipDisabled()
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                // the same paper as the page, a thin rule above: the box sits on it, not on a grey slab
                .background(Paper.card)
                .overlay(alignment: .top) { Rectangle().fill(ChipPaper.rim.opacity(0.5)).frame(height: 1) }
            }
            // Whatever arrives (your line, its dots, its answer), the end stays in sight.
            .onChange(of: endKey) {
                withAnimation(reduceMotion ? nil : Motion.base) { proxy.scrollTo(Self.end, anchor: .bottom) }
            }
            .onChange(of: typing) { _, on in
                guard on else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation(reduceMotion ? nil : Motion.base) { proxy.scrollTo(Self.end, anchor: .bottom) }
                }
            }
        }
        .animation(Motion.base, value: view.chatsLeft)
        .sensoryFeedback(.impact(weight: .light), trigger: sent)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: landed)
        .task(id: view.aiOk) {
            model.talk.remote = view.aiOk == true
            await model.loadTalkNotes()
        }
        .onDisappear { voice.stop() }
        .sheet(isPresented: $plusShown) { PlusSheet(model: model) }
        .task(id: view.chat.count) { await catchUp() }
        .task(id: landed) {
            // The reaction lasts a moment, then it settles.
            guard landed > 0 else { return }
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            mood = .idle
        }
        .onChange(of: model.talk.lines.count) { old, new in
            guard new > old, let last = model.talk.lines.last, !last.mine else { return }
            let id = last.id.uuidString
            writing = id
            Task {
                try? await Task.sleep(for: .seconds(Self.writeTime(last.text, reduceMotion: reduceMotion)))
                if writing == id { land(.happy) }
            }
        }
    }
}

extension ChatSection {
    private static let end = "end"

    /// Changes whenever something new shows at the bottom.
    private var endKey: String {
        "\(said.count)|\(petTyping || model.talk.thinking)|\(pending?.id ?? "")|\(writing ?? "")"
    }

    /// Today's lines (as far as they've been played in), then the free talk.
    private var said: [Said] {
        let chat = view.chat.prefix(shown ?? view.chat.count).enumerated().map { i, line in
            Said(id: "c\(i)", mine: line.from == .me, text: line.text)
        }
        return chat + model.talk.lines.map { Said(id: $0.id.uuidString, mine: $0.mine, text: $0.text, promise: $0.promise, basis: $0.basis, talk: $0.id, flagged: $0.flagged == true) }
    }

    // MARK: Earlier days

    /// Earlier days, each under its date, quieter than today's; "更早" at the top brings the week before.
    private func earlierDays(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if earlierMore {
                Button {
                    let first = earlier.first?.day
                    Task {
                        await loadEarlier(first)
                        // stay at the day you were reading, the older ones now above it
                        if let first { proxy.scrollTo("day-\(first)", anchor: .top) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if loadingEarlier { ProgressView().controlSize(.mini) } else { Image(systemName: "chevron.up") }
                        Text("更早")
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Paper.soft)
                .disabled(loadingEarlier)
            }
            ForEach(earlier, id: \.day) { d in
                DayMark(text: Self.dayName(d.day)).id("day-\(d.day)")
                ForEach(Array(d.turns.enumerated()), id: \.offset) { _, t in
                    mineRow(bubble(t.you, mine: true))
                    petRow(face: false) { bubble(t.it, mine: false) }
                }
            }
            DayMark(text: String(localized: "今天"))
        }
        .padding(.horizontal, 4)
        .transition(.opacity)
    }

    private func loadEarlier(_ before: String?) async {
        guard !loadingEarlier else { return }
        loadingEarlier = true
        defer { loadingEarlier = false }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        guard let r = await model.talkHistory(before: before ?? f.string(from: .now)) else { return }
        withAnimation(reduceMotion ? nil : Motion.base) {
            earlier = r.days + earlier
            earlierMore = r.more
        }
    }

    /// "昨天", "12月7日 周一": the day in the app's language.
    private static func dayName(_ day: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: day) else { return day }
        if Calendar.current.isDateInYesterday(d) { return String(localized: "昨天") }
        let sameYear = Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
        return d.formatted(sameYear ? .dateTime.month().day().weekday(.abbreviated) : .dateTime.year().month().day())
    }

    private func bubble(_ text: String, mine: Bool) -> some View {
        Text(text)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(mine ? Palette.accent : Paper.well.opacity(0.35), in: .rect(cornerRadius: 18, style: .continuous))
            .foregroundStyle(mine ? .white : Paper.ink)
    }

    private func mineRow(_ bubble: some View) -> some View {
        bubble
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 40)
    }

    /// One of its rows: its face (on the latest one only; it moves down as it says more), then what it says.
    private func petRow<Content: View>(face: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            ZStack {
                if face { avatar.matchedGeometryEffect(id: "face", in: space) }
            }
            .frame(width: 34, height: 34)
            content()
            Spacer(minLength: 36)
        }
    }

    private var avatar: some View {
        PetFigure(look: .init(view.display), size: 34, action: faceAction)
            .keyframeAnimator(initialValue: CGFloat(0), trigger: landed) { [reduceMotion] content, y in
                content.offset(y: reduceMotion ? 0 : y)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(-7, duration: 0.16)
                    SpringKeyframe(0, duration: 0.32)
                }
            }
            .changeEffect(.rise(origin: .top) { Image(systemName: "heart.fill").font(.caption2).foregroundStyle(Palette.bad) }, value: hearts, isEnabled: !reduceMotion)
            .changeEffect(.rise(origin: .top) { Image(systemName: "zzz").font(.caption2.weight(.bold)).foregroundStyle(Tone.muted) }, value: yawns, isEnabled: !reduceMotion)
    }

    private var faceAction: PetFigure.Action {
        if petTyping || model.talk.thinking || writing != nil { return .talk }
        if !said.contains(where: { !$0.mine }) { return .bored }
        return mood
    }

    private func arrives(_ corner: UnitPoint) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.6, anchor: corner).combined(with: .opacity)
    }

    /// How long a line takes to write itself out.
    static func writeTime(_ text: String, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : min(2.2, max(0.5, Double(text.count) * 0.055))
    }

    /// A quick reply: the chip flies up into your bubble right away, the server is asked, and if it couldn't take it
    /// the bubble flies back into its chip.
    private func say(_ id: String, _ label: String) {
        guard pending == nil else { return }
        asked = id
        sent += 1
        withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.2)) { pending = Pending(id: id, label: label) }
        Task {
            let before = model.view?.chat.count ?? 0
            await model.chat(id)
            if (model.view?.chat.count ?? 0) <= before, pending?.id == id {
                withAnimation(reduceMotion ? Motion.base : Motion.pop) { pending = nil }
            }
        }
    }

    /// Plays in the lines that came since last time: yours takes the flown chip's place, then it types, writes its
    /// line out and reacts. Lines already there when the chat opens just show.
    private func catchUp() async {
        let all = view.chat
        petTyping = false
        writing = nil
        guard let from = shown, from < all.count else {
            shown = all.count
            return
        }
        for i in from..<all.count {
            let line = all[i]
            if line.from == .me {
                if pending != nil {
                    // The same bubble, now the real one: swapped without a flicker.
                    var still = Transaction()
                    still.disablesAnimations = true
                    withTransaction(still) {
                        pending = nil
                        shown = i + 1
                    }
                } else {
                    withAnimation(Motion.pop) { shown = i + 1 }
                }
                continue
            }
            withAnimation(Motion.base) { petTyping = true }
            guard await pause(reduceMotion ? 0.3 : 0.6 + min(0.8, Double(line.text.count) * 0.02)) else { return }
            withAnimation(reduceMotion ? Motion.base : .spring(duration: 0.4, bounce: 0.2)) {
                petTyping = false
                shown = i + 1
                writing = "c\(i)"
            }
            guard await pause(Self.writeTime(line.text, reduceMotion: reduceMotion)) else { return }
            land(["tired", "sleep-early"].contains(asked ?? "") ? .sleepy : .happy)
        }
    }

    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    /// Its line is out: a little hop, and a heart (or a yawn, if you said you're tired or off to bed).
    private func land(_ reaction: PetFigure.Action) {
        writing = nil
        mood = reaction
        landed += 1
        if reaction == .happy { hearts += 1 } else { yawns += 1 }
    }

    private func send() {
        voice.stop()
        let words = typed
        typed = ""
        Task {
            await model.talk.say(words, view: view, remote: view.aiOk == true ? { await model.talkRemote($0) } : nil)
        }
    }
}

/// Where the numbers in its answer came from (docs/design/43 §5): one chip per number, with its time; tap one for your
/// usual range, tap again to fold it.
private struct BasisChips: View {
    let basis: [TalkBasis]
    @State private var unfolded: TalkBasis?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(basis, id: \.self) { b in
                        Button {
                            withAnimation(reduceMotion ? nil : Motion.base) { unfolded = unfolded == b ? nil : b }
                        } label: {
                            Text(verbatim: b.label)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Palette.accent.opacity(unfolded == b ? 0.22 : 0.1), in: .capsule)
                                .foregroundStyle(Palette.accent)
                        }
                        .buttonStyle(PressScale())
                        .disabled(b.detail == nil)
                        .accessibilityValue(Text(verbatim: b.detail ?? ""))
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            if let detail = unfolded?.detail {
                Text(verbatim: detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Paper.soft)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .id(detail)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("依据"))
    }
}

/// Its line, written out the moment it arrives (already-said lines just show).
/// What it promised for tomorrow, as a small slip under its words: a tick and the promise.
private struct PromiseSlip: View {
    let text: String
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.seal.fill").font(.caption)
            Text(text).font(.caption.weight(.semibold))
        }
        .foregroundStyle(Palette.accent)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Palette.accent.opacity(0.12), in: .capsule)
        .scaleEffect(on || reduceMotion ? 1 : 0.85, anchor: .leading)
        .opacity(on || reduceMotion ? 1 : 0)
        .onAppear { withAnimation(Motion.pop.delay(0.5)) { on = true } }
        .sensoryFeedback(.success, trigger: on) { _, now in now }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("约定：明天 \(text)"))
    }
}

private struct PetBubble: View {
    let text: String
    let voice: String
    @State private var progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(text: String, write: Bool, voice: String) {
        self.text = text
        self.voice = voice
        _progress = State(initialValue: write ? 0 : 1)
    }

    var body: some View {
        Text(text)
            .textRenderer(WriteOut(progress: progress))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Tone.chip, in: .rect(cornerRadius: 18, style: .continuous))
            .foregroundStyle(Tone.ink)
            .onAppear {
                guard progress < 1 else { return }
                // Written out as it arrives, it is also said, in its own voice.
                Babble.speak(text, seed: voice, volume: 0.4)
                if reduceMotion {
                    progress = 1
                } else {
                    withAnimation(.linear(duration: ChatSection.writeTime(text, reduceMotion: false))) { progress = 1 }
                }
            }
    }
}

/// Three dots bouncing in turn: it is thinking of what to say. (Reduce Motion: they glow in turn instead.)
struct TypingDots: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(Tone.muted).frame(width: 7, height: 7)
                    .offset(y: on && !reduceMotion ? -4 : 0)
                    .opacity(on && reduceMotion ? 0.35 : 1)
                    .animation(.easeInOut(duration: 0.4).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Tone.chip, in: .rect(cornerRadius: 18, style: .continuous))
        .onAppear { on = true }
        .accessibilityHidden(true)
    }
}

extension View {
    @ViewBuilder
    func secondaryButtonSmall() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass).controlSize(.regular)
        } else {
            buttonStyle(.bordered).controlSize(.regular)
        }
    }
}

/// The feed as a quiet timeline.
struct FeedSection: View {
    struct Row: Hashable {
        let date: String
        let text: String
    }

    let feed: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "动态")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(feed.prefix(10).enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 0) {
                            Circle().fill(i == 0 ? Palette.accent : Palette.faint).frame(width: 8, height: 8).padding(.top, 6)
                            if i < min(feed.count, 10) - 1 { Rectangle().fill(Palette.line).frame(width: 1.5) }
                        }
                        .frame(width: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LettersSection.monthDay(item.date)).font(.caption.monospacedDigit()).foregroundStyle(Tone.muted)
                            Text(item.text).font(.subheadline)
                        }
                        .padding(.bottom, 14)
                    }
                }
            }
            .surface()
        }
    }
}

/// This week's challenge in the HUD: its name, seven dots (Monday to Sunday) that fill as days count and the count
/// toward the goal; done, a gift box pops in.
struct ChallengeChip: View {
    let name: String
    let week: [Bool]
    let goal: Int
    let done: Bool

    var body: some View {
        // Just the week's dots (the name and count are in the card a tap away), at their own width, so the pet's name
        // beside it keeps the room it needs.
        content(name: false, count: false)
        .fixedSize()
        .padding(.horizontal, 10).frame(minHeight: 40)
        .glassCapsule()
        .animation(Motion.pop, value: week)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name) \(week.filter { $0 }.count)/\(goal)"))
    }

    private func content(name showName: Bool, count: Bool) -> some View {
        HStack(spacing: 8) {
            if showName || done { Text(name).font(.caption.weight(.heavy)).lineLimit(1) }
            if done {
                Image(systemName: "gift.fill").foregroundStyle(.yellow)
                    .symbolEffect(.bounce, options: .nonRepeating, value: done)
                    .transition(.movingParts.pop(.yellow))
            } else {
                HStack(spacing: 2.5) {
                    ForEach(0..<7, id: \.self) { i in
                        let on = week[safe: i] ?? false
                        Circle()
                            .fill(on ? Color.yellow : Color.primary.opacity(0.22))
                            .frame(width: 6, height: 6)
                    }
                }
                if count {
                    Text(verbatim: "\(week.filter { $0 }.count)/\(goal)").font(.caption2.weight(.bold).monospacedDigit()).opacity(0.75)
                }
            }
        }
    }
}

/// The keepsakes on the hill: left, right and back, each bobbing gently on its own beat.
struct HillDecor: View {
    let ids: [String]
    let kinds: [String: String]
    let width: CGFloat
    @State private var bob = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let spots: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [(-0.33, 0, 46), (0.33, 0, 46), (-0.2, -40, 36)]

    var body: some View {
        ZStack {
            ForEach(Array(ids.prefix(3).enumerated()), id: \.element) { i, id in
                let spot = spots[i]
                Image(systemName: ItemLook.symbol(id))
                    .font(.system(size: spot.size * 0.45, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: spot.size, height: spot.size)
                    .background(ItemLook.tint(kinds[id] ?? "grass").gradient, in: .circle)
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 3)
                    .offset(x: spot.x * width, y: spot.y + (bob && !reduceMotion ? -3 : 0))
                    .animation(.easeInOut(duration: 1.6 + Double(i) * 0.3).repeatForever(autoreverses: true), value: bob)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    .accessibilityHidden(true)
            }
        }
        .animation(Motion.pop, value: ids)
        .onAppear { bob = true }
        .allowsHitTesting(false)
    }
}

enum SkyLook {
    /// The wild type each sky brings out (packages/game SKY_TYPE).
    static func type(_ kind: String) -> String {
        ["clear": "fire", "cloudy": "flying", "rain": "water", "snow": "shadow", "storm": "electric"][kind] ?? "grass"
    }

    /// The sky in words, for VoiceOver (on screen it's only the symbol).
    static func name(_ kind: String) -> Text {
        switch kind {
        case "clear": Text("晴天")
        case "cloudy": Text("多云")
        case "rain": Text("下雨")
        case "snow": Text("下雪")
        case "storm": Text("雷雨")
        default: Text("真实天气")
        }
    }

    static func symbol(_ kind: String) -> String {
        ["clear": "sun.max.fill", "cloudy": "cloud.fill", "rain": "cloud.rain.fill", "snow": "cloud.snow.fill", "storm": "cloud.bolt.rain.fill"][kind] ?? "cloud.sun.fill"
    }
}

/// The fruit saved from the watch game, in a little pile with its count. Pick one up and drop it on the pet: it shrinks
/// into its mouth. Too full for today, the pile is dimmed and won't come off.
struct SnackBasket: View {
    let count: Int
    let canEat: Bool
    /// The pet's frame in the "today" coordinate space.
    let target: CGRect
    /// Tapped while it's full for today: the pet shakes its head.
    var full: () -> Void = {}
    let eat: () -> Void

    @State private var drag: CGSize = .zero
    @State private var start: CGPoint?
    @State private var eaten = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                Text("🍎").font(.system(size: 30)).offset(x: -9, y: 4).opacity(count > 1 ? 1 : 0)
                Text("🍊").font(.system(size: 30)).offset(x: 9, y: 4).opacity(count > 2 ? 1 : 0)
            }
            .opacity(canEat ? 1 : 0.4)
            Text(verbatim: "\(count)")
                .font(.caption2.weight(.heavy).monospacedDigit())
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Tone.ink, in: .capsule)
                .foregroundStyle(Tone.bg)
                .contentTransition(.numericText(value: Double(count)))
                .offset(x: 10, y: -8)
        }
        .frame(width: 64, height: 52)
        .contentShape(.rect)
        .onTapGesture { if !canEat { full() } }
        // The one you pick up.
        .overlay {
            Text("🍎").font(.system(size: 34))
                .scaleEffect(eaten ? 0.1 : drag == .zero ? 1 : 1.25)
                .opacity(eaten ? 0 : 1)
                .offset(drag)
                .gesture(
                    DragGesture(coordinateSpace: .named("today"))
                        .onChanged { v in
                            guard canEat else { return }
                            drag = v.translation
                        }
                        .onEnded { v in
                            guard canEat else { return }
                            if target.insetBy(dx: -24, dy: -24).contains(v.location) {
                                withAnimation(.easeIn(duration: 0.18)) { eaten = true }
                                eat()
                                Task {
                                    try? await Task.sleep(for: .milliseconds(250))
                                    drag = .zero
                                    withAnimation(Motion.pop) { eaten = false }
                                }
                            } else {
                                withAnimation(.spring(duration: 0.35, bounce: 0.35)) { drag = .zero }
                            }
                        }
                )
                .animation(reduceMotion ? nil : .interactiveSpring, value: drag)
        }
        .animation(Motion.pop, value: count)
        // Feeding is a drag on screen; VoiceOver gets it as the default action (full for today: the head shake).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("零食 \(count)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if canEat { eat() } else { full() } }
        .accessibilityAction(named: Text("喂它")) { if canEat { eat() } else { full() } }
    }
}

/// This week's challenge, opened from its chip: the theme's icon, the week as seven tiles (filled where a day counted,
/// today outlined), a ring for the goal, and the chest with what's inside.
struct ChallengeCard: View {
    struct Info {
        let kind: String
        let name: String
        let goal: Int
        let week: [Bool]
        let done: Bool
        let item: String
        let itemName: String
        let today: Int
    }

    let challenge: Info
    @State private var shown = false

    /// Monday first, in the phone's language.
    private static let days: [String] = {
        let d = Calendar.current.veryShortStandaloneWeekdaySymbols
        return Array(d[1...]) + [d[0]]
    }()
    private var count: Int { challenge.week.filter { $0 }.count }

    private var icon: String {
        ["steps": "figure.walk", "stairs": "figure.stairs", "early": "moon.stars.fill", "stand": "figure.stand", "move": "flame.fill", "sleep": "bed.double.fill"][challenge.kind] ?? "star.fill"
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.title2.weight(.semibold)).foregroundStyle(.yellow)
                Text(challenge.name).font(.headline)
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let on = challenge.week[safe: i] ?? false
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(on ? Color.yellow : Palette.chip)
                            .overlay {
                                if on { Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(.white) }
                            }
                            .overlay {
                                if i == challenge.today { RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.accent, lineWidth: 2) }
                            }
                            .frame(width: 30, height: 30)
                            .scaleEffect(shown ? 1 : 0.4)
                            .animation(Motion.pop.delay(Double(i) * 0.04), value: shown)
                        Text(Self.days[i]).font(.caption2.weight(.semibold)).foregroundStyle(i == challenge.today ? Palette.accent : Palette.muted)
                    }
                }
            }
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(Tone.chip, lineWidth: 6)
                    Circle().trim(from: 0, to: shown ? min(1, Double(count) / Double(max(1, challenge.goal))) : 0)
                        .stroke(Color.yellow, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(verbatim: "\(count)/\(challenge.goal)").font(.subheadline.weight(.heavy).monospacedDigit())
                }
                .frame(width: 58, height: 58)
                .animation(.smooth(duration: 0.8), value: shown)
                Image(systemName: "arrow.right").foregroundStyle(Palette.faint)
                VStack(spacing: 4) {
                    Image(systemName: challenge.done ? "gift.fill" : "shippingbox.fill")
                        .font(.title)
                        .foregroundStyle(challenge.done ? Color.pink : Color.orange)
                        .symbolEffect(.bounce, value: shown)
                    HStack(spacing: 4) {
                        Image(systemName: ItemLook.symbol(challenge.item)).font(.caption)
                        Text(challenge.itemName).font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Tone.muted)
                }
            }
        }
        .padding(20)
        .onAppear { shown = true }
    }
}

/// A running event, opened from its chip: a bar from its first day to its last with today marked, and what it does as
/// icons (the type that shows up more, more monsters, more shinies).
struct EventCard: View {
    let event: GameEvent
    @State private var shown = false

    private var progress: Double {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        guard let a = f.date(from: event.start), let b = f.date(from: event.end) else { return 0 }
        let total = b.timeIntervalSince(a) + 86400
        return min(1, max(0, (Date.now.timeIntervalSince(a)) / total))
    }

    var body: some View {
        VStack(spacing: 16) {
            Label(event.text, systemImage: "sparkles").font(.headline)
            VStack(spacing: 4) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Tone.chip)
                        Capsule().fill(Color.yellow.gradient).frame(width: max(8, g.size.width * (shown ? progress : 0)))
                    }
                }
                .frame(height: 8)
                HStack {
                    Text(event.start.dropFirst(5).replacingOccurrences(of: "-", with: "/"))
                    Spacer()
                    Text(event.end.dropFirst(5).replacingOccurrences(of: "-", with: "/"))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Tone.muted)
            }
            .frame(width: 220)
            .animation(.smooth(duration: 0.8), value: shown)
            HStack(spacing: 18) {
                if let type = event.weather {
                    VStack(spacing: 4) {
                        Circle().fill(Palette.type(type).gradient).frame(width: 34, height: 34)
                            .overlay(Image(systemName: "arrow.up").font(.caption.weight(.heavy)).foregroundStyle(.white))
                    }
                }
                if let n = event.encounterChance, n > 1 {
                    Label(String(format: "×%.1f", n), systemImage: "pawprint.fill").font(.subheadline.weight(.bold).monospacedDigit())
                }
                if let n = event.shinyBoost, n > 1 {
                    Label(String(format: "×%.0f", n), systemImage: "sparkle").font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.yellow)
                        .symbolEffect(.pulse, options: .repeating)
                }
            }
        }
        .padding(20)
        .onAppear { shown = true }
    }
}

/// Today hour by hour, opened from the step line: a bar per hour, the walk wish's target as the running total's goal
/// (the line climbs as the hours add up).
struct StepChart: View {
    let target: Double?
    let load: () async -> [Double]
    @State private var hours: [Double] = []
    @State private var shown = false

    private var running: [Double] {
        var total = 0.0
        return hours.map { total += $0; return total }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Chart {
                ForEach(Array(hours.enumerated()), id: \.offset) { h, steps in
                    BarMark(xStart: .value("from", Double(h) - 0.36), xEnd: .value("to", Double(h) + 0.36), y: .value("steps", shown ? steps : 0))
                        .foregroundStyle(Palette.accent.gradient)
                        .cornerRadius(3)
                }
            }
            .chartXScale(domain: -0.5...23.5)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18]) { v in
                    AxisValueLabel { Text(verbatim: "\(v.as(Int.self) ?? 0)") }
                }
            }
            .chartYAxis(.hidden)
            .frame(width: 260, height: 120)
            if let target {
                // Running total against the wish: a thin bar filling toward a flag.
                HStack(spacing: 8) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Tone.chip)
                            Capsule().fill(Palette.good.gradient)
                                .frame(width: g.size.width * min(1, (shown ? running.last ?? 0 : 0) / max(1, target)))
                        }
                    }
                    .frame(height: 6)
                    Image(systemName: (running.last ?? 0) >= target ? "flag.checkered" : "flag.fill")
                        .font(.caption)
                        .foregroundStyle(Palette.good)
                }
            }
        }
        .padding(18)
        .animation(.smooth(duration: 0.7), value: shown)
        .task {
            hours = await load()
            shown = true
        }
    }
}

/// Friends' pets come over with their gift: small, standing on the hill, a box bobbing over each. A tap goes to the
/// friends page to open it.
struct Visitor: Identifiable {
    let friend: Friend
    /// A gift waiting (tap: off to open it); otherwise they waved (tap: wave back, and they head home).
    let gift: Bool
    var id: String { friend.id }
}

struct Visitors: View {
    let visitors: [Visitor]
    let tap: (Visitor) -> Void
    @State private var wavedBack = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: -6) {
            ForEach(Array(visitors.enumerated()), id: \.element.id) { i, v in
                Button {
                    if !v.gift { wavedBack += 1 }
                    tap(v)
                } label: {
                    VStack(spacing: 0) {
                        Image(systemName: v.gift ? "gift.fill" : "hand.wave.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(v.gift ? .pink : .orange)
                            .phaseAnimator(v.gift ? [0.0, -5.0] : [-18.0, 18.0]) { content, x in
                                content
                                    .offset(y: v.gift && !reduceMotion ? x : 0)
                                    .rotationEffect(.degrees(!v.gift && !reduceMotion ? x : 0), anchor: .bottomTrailing)
                            } animation: { _ in
                                v.gift ? .easeInOut(duration: 0.8).delay(Double(i) * 0.3) : .easeInOut(duration: 0.3)
                            }
                        PetFigure(look: v.friend.look, size: 54)
                            .topper(v.friend.topper, size: 54)
                            .scaleEffect(x: -1)
                    }
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(Text(v.friend.name))
                .accessibilityValue(v.gift ? Text("带着礼物") : Text("打招呼"))
                // Waved back: it hops off home to the right.
                .transition(.asymmetric(insertion: .scale(scale: 0.5).combined(with: .opacity), removal: .move(edge: .trailing).combined(with: .opacity)))
            }
        }
        .animation(Motion.pop, value: visitors.map(\.id))
        .sensoryFeedback(.impact(weight: .light), trigger: wavedBack)
    }
}

/// A storm's flashes: the sky goes white for an instant, twice, every so often.
struct Lightning: View {
    var body: some View {
        Color.white
            .phaseAnimator([0.0, 0.0, 0.35, 0.0, 0.18, 0.0]) { content, a in content.opacity(a) } animation: { a in
                a == 0 ? .easeOut(duration: a == 0 ? 2.2 : 0.05) : .linear(duration: 0.06)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A cloudy day: a few soft clouds sliding slowly across the top of the sky, looping.
struct DriftingClouds: View {
    let dark: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                ForEach(0..<4, id: \.self) { i in
                    let speed = 6.0 + Double(i) * 3
                    let span = g.size.width + 240
                    let x = (t * speed + Double(i) * span / 4).truncatingRemainder(dividingBy: span) - 120
                    Image(systemName: "cloud.fill")
                        .font(.system(size: 70 + CGFloat(i % 2) * 40))
                        .foregroundStyle(.white.opacity(dark ? 0.12 : 0.55))
                        .position(x: x, y: g.size.height * (0.1 + 0.07 * Double(i)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("deviceDidShake")
}

/// UIKit only reports a shake to the responder chain; the window passes it on as a notification.
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { NotificationCenter.default.post(name: .deviceDidShake, object: nil) }
        super.motionEnded(motion, with: event)
    }
}

private extension TodayScreen {
    var sleeping: Bool { lightsOff || (!munching && mood.action == .sleep) }
    var milestone: Bool { Self.milestones.contains(view.dayNumber) || UserDefaults.standard.string(forKey: "screen") == "today-cake" }
}

/// The cake for a day worth celebrating: the day's number on a little flag, a candle that flickers until it's tapped,
/// then a puff of smoke and confetti.
private struct MilestoneCake: View {
    let day: Int
    let lit: Bool
    let size: CGFloat
    let blow: () -> Void
    @State private var puff = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let px = size / 9
        Button {
            guard lit else { return }
            puff += 1
            withAnimation(.easeOut(duration: 0.25)) { blow() }
        } label: {
            VStack(spacing: px * 2.2) {
                Text("\(day)")
                    .font(.system(size: max(11, px * 2), weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(Color(red: 0.92, green: 0.3, blue: 0.35)))
                Topper(id: "cake", size: size * 24 / 9)
                    .overlay(alignment: .top) {
                        if lit {
                            Flame(still: reduceMotion)
                                .frame(width: px * 1.1, height: px * 1.8)
                                .offset(y: -px * 1.6)
                                .transition(.scale(scale: 0.1, anchor: .bottom).combined(with: .opacity))
                        }
                    }
                    .overlay(alignment: .top) {
                        Particles(style: .sparkles([.gray.opacity(0.6), .white]), trigger: puff)
                            .frame(width: size, height: size).offset(y: -size * 0.6)
                            .allowsHitTesting(false)
                    }
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: puff)
        .accessibilityLabel(Text("第 \(day) 天"))
        .accessibilityHint(lit ? Text("吹蜡烛") : Text(verbatim: ""))
    }
}

private struct Flame: View {
    let still: Bool
    var body: some View {
        let shape = Ellipse().fill(LinearGradient(colors: [Color(red: 1, green: 0.9, blue: 0.4), Color(red: 1, green: 0.55, blue: 0.15)], startPoint: .top, endPoint: .bottom))
        if still {
            shape
        } else {
            shape.phaseAnimator([0.0, 1, 2]) { v, p in
                v.scaleEffect(x: p == 1 ? 0.85 : 1, y: p == 2 ? 1.12 : 1, anchor: .bottom).rotationEffect(.degrees(p == 1 ? -6 : p == 2 ? 5 : 0), anchor: .bottom)
            } animation: { _ in .easeInOut(duration: 0.18) }
            .shadow(color: .orange.opacity(0.7), radius: 4)
        }
    }
}

struct Meteor: Identifiable {
    let id = UUID()
    let at: CGPoint
}

/// A shooting star: a bright head with a fading tail, streaking down-left from where the sky was tapped.
private struct MeteorStreak: View {
    let meteor: Meteor
    @State private var gone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [.white, .white.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing))
            .frame(width: gone ? 70 : 110, height: 3)
            .shadow(color: .white, radius: 4)
            .rotationEffect(.degrees(-32))
            .position(meteor.at)
            .offset(x: gone ? -170 : 0, y: gone ? 106 : 0)
            .opacity(gone ? 0 : 1)
            .allowsHitTesting(false)
            .onAppear { withAnimation(reduceMotion ? .easeOut(duration: 0.4) : .easeIn(duration: 0.9)) { gone = true } }
    }
}

extension TodayScreen {
    /// This morning's gifts, once, and not on top of the morning story.
    fileprivate func openGifts() {
        // A choice left open (the app closed on it) comes back on its own until it's made or the next morning takes it.
        let waiting = view.steps.gifts.contains { ($0.options?.count ?? 0) > 1 }
        guard !showStory, openingGifts.isEmpty, !view.steps.gifts.isEmpty, giftsOpenedFor != view.today || waiting, model.fixedScreen == nil else { return }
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
}

/// A day's mark in the talk: its date between two hairlines.
private struct DayMark: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(Palette.line).frame(height: 1)
            Text(verbatim: text).font(.caption2.weight(.semibold)).foregroundStyle(Palette.faint).fixedSize()
            Rectangle().fill(Palette.line).frame(height: 1)
        }
        .padding(.vertical, 6)
        .accessibilityAddTraits(.isHeader)
    }
}
