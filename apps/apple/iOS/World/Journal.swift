import PulselingKit
import SwiftUI
import UIKit

/// The app after hatching (docs/design/14, "手账"; 16, "外壳定稿"): the small world fills the screen; everything that
/// isn't the world lives in the journal. The little book in the corner rises, opens and becomes the page (JournalBook.swift);
/// its bookmarks and the page curl move between pages, and it closes back into the corner. Things in the world are
/// shortcuts: the pet's name opens its page, the step count opens the data.
/// `model.tab` still names where to go (notifications, links, the tour), so setting it opens that page.
struct WorldHome: View {
    @Bindable var model: AppModel
    let view: PetView
    let check: CheckModel

    /// The journal: which page it's on (kept while closed, so it opens where it was left) and how far open it is.
    @State private var bookPage: JournalPage = .today
    /// The morning whose "grew stronger" the island has already played.
    @AppStorage("grewSeen") private var grewSeen = ""
    @State private var stage: JournalStage.Stage = .shut
    /// The little book in the corner, where the book rises from and goes back to.
    @State private var corner: CGRect = .zero
    @State private var lift: CGFloat = 0
    @State private var strip: JournalArt.Strip?
    @State private var frame = 0
    @State private var slide: CGFloat = 0
    @State private var spread: CGFloat = 0
    /// The page's writing coming up while the page finishes growing (0…1), so the page is never seen blank.
    @State private var reveal: Double = 0
    @State private var dim: CGFloat = 0
    /// Bumped by each open or close, so a newer one stops an older one's steps.
    @State private var bookRun = 0
    @State private var engine: WorldEngine?
    /// A place to set things out, opened from the world.
    @State private var lureSpot: LureSpotID?
    /// The first evening with notifications never asked about: a bell rings by the pet's name.
    @State private var bell = false
    @State private var pocketShown = false
    /// Talking with it (docs/design/43): the half sheet from the button between the book and the pocket.
    @State private var talkShown = false
    /// What it would like to go and do, waiting for a yes (docs/design/45 §5), and the day it last offered its own idea.
    @State private var ask: AskCard.Ask?
    /// Today's choice of two (docs/design/56 §3), in place of the single ask when the server offers it.
    @State private var choices: [ChoiceCard.Look]?
    @State private var askBusy = false
    @AppStorage("ask.offered") private var askOffered = ""
    /// Asked once, a moment after the island is up: may a third-party AI write the pet's words.
    @State private var aiAsk = false
    /// Last night's catch, once reeled in.
    @State private var caught: FishCatch?
    /// The tent's inside (Room.swift).
    @State private var roomShown = false
    @State private var roomFed: RoomFeed?
    /// The notice board (docs/design/19), and what the last outing brought back, shown once when it's home.
    @State private var boardShown = false
    @State private var homeWith: OutingBack?
    /// A first time just happened: its stamp comes down.
    @State private var ceremony: Firsts.Kind?
    @AppStorage("outing.seen") private var backSeen = 0.0
    @AppStorage("firsts.seeded") private var firstsSeeded = false
    /// The first day's steps done so far (FirstDay); "done" once through, and for everyone from before it.
    @AppStorage(FirstDay.key) private var firstDay = FirstDay.over
    /// A friend's island being visited, the friend list the sign brings up, and the iris between islands (1: open).
    @State private var visit: Visit?
    @State private var picking = false
    @State private var iris: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What's in front for analytics: the topmost of the world, its sheets, a friend's island and the book's page.
    private var screenName: String {
        if visit != nil { return "visit" }
        if model.showBattle { return "battle" }
        if picking { return "friend-picker" }
        if lureSpot != nil { return "lure" }
        if boardShown { return "outings" }
        if pocketShown { return "pocket" }
        if stage == .open { return "journal/\(bookPage)" }
        return "world"
    }

    var body: some View {
        ZStack {
            WorldView(
                look: PetFigure.Look(view.display), bloom: bloom, goalMet: bloom >= 1,
                giftsWaiting: model.friends?.gifts.count ?? 0, snacks: view.snacks, feedsLeft: view.feedsLeft,
                onMailbox: openGifts, onSnack: { Task { await model.feedSnack() } },
                things: things, todaySteps: model.stepsSoFar ?? 0,
                onDeed: { deed in
                    if deed == .stroke { firstDay = FirstDay.mark(firstDay, .pet) }
                    if deed == .bathe { firstDay = FirstDay.mark(firstDay, .bathe) }
                    Task { await model.world(deed) }
                },
                onEngine: { engine = $0 },
                onSign: {
                    if !Unlocks.open(.friends, view: view, model: model) { engine?.murmur(String(localized: "那边是朋友的岛，过几天再去")); return }
                    if model.friends?.friends.isEmpty == false { picking = true } else { show(.friends) }
                },
                onSpot: { lureSpot = LureSpotID(id: $0) },
                active: visit == nil && stage != .open && !roomShown,
                onBoard: { boardShown = true },
                onTent: { roomShown = true },
                health: health,
                landmarks: Dictionary((view.world?.landmarks ?? []).filter(\.built).map { ($0.id.rawValue, model.landmarkLit($0.id.rawValue) || $0.litYesterday) }, uniquingKeysWith: { a, _ in a })
            )
            .accessibilityHidden(roomShown)
            if let visit {
                WorldView(
                    look: PetFigure.Look(view.display), goalMet: bloom >= 1,
                    giftsWaiting: model.friends?.friends.first { $0.id == visit.id }?.giftedToday == false ? 1 : 0,
                    onMailbox: { Task { await model.sendGift(visit.id) } },
                    things: visit.things,
                    island: visit.things == nil ? visit.island : .home, host: visit.sheet, guest: visit.things != nil,
                    onSign: { go(to: nil) }
                )
                .id(visit.id)
                .overlay(alignment: .top) { visitBar(visit) }
                .transition(.opacity)
            }
        }
        .overlay { IrisShape(open: iris).fill(Color.black, style: FillStyle(eoFill: true)).ignoresSafeArea().opacity(iris < 1 ? 1 : 0).allowsHitTesting(iris < 1) }
        // Once the island has played last night's growth, it's seen for this morning.
        .task(id: health.grew) {
            guard health.grew, let date = view.fitness?.grew?.date else { return }
            try? await Task.sleep(for: .seconds(3))
            grewSeen = date
        }
        // A line written ahead for what just happened (a harvest, a class back with an A…), over its head.
        .onChange(of: model.said) { _, s in if let s { engine?.murmur(s.text) } }
        .onChange(of: model.pendingVisit) { _, id in
            guard let id, let f = model.friends?.friends.first(where: { $0.id == id }) else { return }
            model.pendingVisit = nil
            let shutting = stage == .open
            closeBook()
            Task {
                if shutting && !reduceMotion { try? await Task.sleep(for: .milliseconds(700)) }
                go(to: Visit(f), loading: f.id)
            }
        }
        .sheet(isPresented: $picking) {
            FriendPicker(friends: model.friends?.friends ?? []) { f in
                picking = false
                go(to: Visit(f), loading: f.id)
            }
        }
        .overlay(alignment: .bottomTrailing) { if visit == nil { pocketButton.animation(Motion.pop, value: view.world?.pocket.isEmpty ?? true) } }
        .overlay(alignment: .bottomTrailing) { if visit == nil { waterButton } }
        .overlay(alignment: .bottom) { if visit == nil { talkButton } }
        .overlay(alignment: .bottom) { if visit == nil { askCard } }
        .task(id: view.world?.board?.pick?.id) { await offerPick() }
        .task(id: "\(view.today)|\(stage == .shut)") { await announceUnlock() }
        // What today's walk picked up (every 1,000 steps): it goes and gets it while you look, and says how much.
        .task(id: "\(model.dropsReady)|\(stage == .shut)") { await gatherWalk() }
        .sheet(isPresented: $talkShown) {
            TalkSheet(model: model, view: model.view ?? view)
        }
        // What it was told to do (docs/design/45), from the sheet or a hold on the island alike.
        .onChange(of: model.talk.actionsRun) { _, _ in act(model.talk.actions) }
        // Its answer, over its head on the island as well (the sheet's bubble already says it aloud).
        .onChange(of: model.talk.lines.count) { old, new in
            guard talkShown, new > old, let last = model.talk.lines.last, !last.mine else { return }
            engine?.answer(last.text)
        }
        .sheet(item: $lureSpot) { s in
            LureSheet(model: model, view: view, spot: s.id)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $boardShown) {
            OutingSheet(model: model, view: view, care: { need in
                // after the board has slid away
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    if need == "full" { pocketShown = true } else { engine?.care(need) }
                }
            })
            .presentationDetents([.medium, .large])
        }
        .overlay(alignment: .top) {
            if let back = homeWith {
                HomeWith(back: back)
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task {
                        try? await Task.sleep(for: .seconds(3.5))
                        withAnimation(Motion.base) { homeWith = nil }
                    }
            }
        }
        .overlay {
            if let kind = ceremony {
                FirstCeremony(kind: kind) { withAnimation(Motion.base) { ceremony = nil } }
                    .transition(.opacity)
            }
        }
        .onChange(of: Firsts.reached(view), initial: true) { _, now in
            // What was already true before this feature is stamped quietly; after that, each new first gets its ceremony.
            if !firstsSeeded {
                firstsSeeded = true
                for kind in now { Firsts.claim(kind) }
                return
            }
            let fresh = now.compactMap { Firsts.claim($0) }
            guard ceremony == nil, let first = fresh.first else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(900))
                withAnimation(Motion.base) { ceremony = first }
            }
        }
        .modifier(TripMail(model: model, view: view))
        .modifier(RoomOverlay(
            shown: $roomShown, look: PetFigure.Look(view.display), away: view.world?.outing != nil || view.world?.trip != nil,
            mail: model.friends?.gifts.count ?? 0, slept: view.card?.night.text,
            keepsakes: (view.world?.pocket ?? []).map(\.item).filter { ["acorn", "clover", "shell", "star"].contains($0) }, fed: roomFed,
            world: view.world, act: { await model.room($0) },
            board: { boardShown = true }, shelf: { show(.keepsakes) }, kitchen: { pocketShown = true }, post: openGifts,
            chrome: EdgeInsets(top: Chrome.top, leading: 0, bottom: Chrome.bottom, trailing: 0)))
        .onChange(of: view.world?.back?.at) { _, at in
            // Home from an outing: once it has walked back up the path, what it brought.
            guard let at, at > backSeen, let back = OutingBack(view.world), view.world?.outing == nil else { return }
            backSeen = at
            // The postcard: kept now, its line asked for (the server writes it once, from what really happened).
            Postcards.add(back)
            Task { await model.writePostcard(back.at) }
            Task {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.3 : 4))
                withAnimation(Motion.pop) { homeWith = back }
                if let first = Firsts.claim(for: back) {
                    try? await Task.sleep(for: .milliseconds(700))
                    withAnimation(Motion.base) { ceremony = first }
                }
            }
        }
        .sheet(item: $caught) { FishCatchSheet(catch_: $0) }
        .sheet(isPresented: $aiAsk) {
            AiAsk(look: .init(view.display)) { on in
                aiAsk = false
                Task { await model.setAi(on) }
            }
        }
        .task(id: "\(view.aiOk == nil)|\(Unlocks.open(.talk, view: view, model: model))") {
            // Asked when talking opens (day 3 for a new player), not in the middle of the first day's steps.
            guard view.aiOk == nil, !model.demo, !model.tour, Unlocks.open(.talk, view: view, model: model) else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, view.aiOk == nil, !pocketShown { aiAsk = true }
        }
        .sheet(isPresented: $pocketShown) {
            PocketSheet(items: pocketItems, canEat: (view.world?.bitesLeft ?? 0) > 0,
                        spots: Unlocks.open(.lure, view: view, model: model) ? (view.world?.spots ?? []).filter(\.open).map { .init(id: $0.spot, room: $0.items.count < 2) } : [],
                        locked: PocketSheet.locked(view.world)) { action in
                pocketShown = false
                switch action {
                case .eat(let item) where roomShown:
                    // fed at the stove, in the room
                    roomFed = RoomFeed(item: item)
                    Task { await model.world(.eat(item: item)) }
                case .eat(let item):
                    engine?.feed(item)
                case .plant:
                    roomShown = false
                    engine?.plantFromPocket()
                case .setOut(let spot, let item):
                    Task { await model.lure(.setOut(place: spot, item: item)); JournalSound.world("drop", volume: 0.35) }
                case .keep:
                    show(.keepsakes)
                }
            }
        }
            .overlay(alignment: .top) { if visit == nil { topBar.transition(.opacity) } }
            .overlay(alignment: .bottomLeading) { if visit == nil { bookButton.transition(.opacity) } }
            .chromeOverlapCheck()
            .overlay {
                ZStack {
                    JournalStage(stage: stage, corner: corner, lift: lift, strip: strip, frame: frame, slide: slide, spread: spread, dim: dim)
                    // Built while the book opens (hidden, from the first frame of the opening), so that when the page has
                    // grown its writing is already there and the swap is invisible, not a blank page that then fills in.
                    if stage == .turning || stage == .spreading || stage == .open {
                        JournalBook(model: model, view: view, check: check, page: $bookPage, pages: Unlocks.pages(view: view, model: model)) { closeBook() }
                            .opacity(stage == .open ? 1 : stage == .spreading ? reveal : 0)
                            .allowsHitTesting(stage == .open)
                            .accessibilityHidden(stage != .open)
                    }
                }
            }
            .modifier(Moments(model: model, view: view, active: true))
            .onAppear {
                follow(model.tab)
                if model.showSettings { show(.settings) }
                if model.demo && model.fixedScreen == "room" { roomShown = true }
            }
            .onChange(of: model.tab) { _, t in follow(t) }
            .onChange(of: firstDay, initial: true) { _, d in engine?.guide = FirstDay.guide(d) }
            .onChange(of: engine == nil) { _, _ in engine?.guide = FirstDay.guide(firstDay) }
            .onChange(of: view.world?.outing != nil) { _, out in if out { firstDay = FirstDay.mark(firstDay, .board) } }
            .onChange(of: stage) { _, s in
                // Shut again with every stamp on the page: the first day is over.
                if s == .shut, FirstDay.next(firstDay) == nil { firstDay = FirstDay.over }
                // The world rests under the open book; the journal plays its own tune (until it shuts).
                engine?.journalOpen = s == .open
                guard s == .open else { return }
                if FirstDay.next(firstDay) == .book { firstDay = FirstDay.mark(firstDay, .book) }
                Task { await Task.yield(); engine?.resumeSound() }
            }
            .onChange(of: model.showSettings) { _, on in if on { show(.settings) } }
            .onChange(of: screenName, initial: true) { _, name in Analytics.screen(name) }
            .onChange(of: firstDay) { old, new in
                if new == FirstDay.over { if old != FirstDay.over { Analytics.event("first_day_done") }; return }
                for step in FirstDay.Step.allCases where FirstDay.done(new).contains(step) && !FirstDay.done(old).contains(step) {
                    Analytics.event("first_day_step", ["step": step.rawValue])
                }
            }
            .task { if model.tour { await playTour() } }
            .task { if model.beacon == nil { await model.loadBeacon() } }
            .task { if model.friends == nil { await model.loadFriends() } }
            .task {
                // Visitors turn up at their hour: look again every minute while the world is on screen.
                while !Task.isCancelled {
                    model.refreshVisitors()
                    await model.homeIfDue()
                    await model.collectMail()
                    try? await Task.sleep(for: .seconds(60))
                }
            }
            .task {
                // Evening (or night): the morning's reveal is next, so now the ask makes sense.
                let hour = Calendar.current.component(.hour, from: .now)
                guard !model.tour, model.fixedScreen == nil, hour >= 18 || hour < 5, await DaySync.shared.notificationsUndecided() else { return }
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation(Motion.pop) { bell = true }
            }
    }

    /// Into a friend's island (nil: home): the iris closes on this one and opens on the other.
    /// Their own island is asked for while the iris closes, so the other side opens on it (or on a stock island if
    /// it can't be had).
    private func go(to next: Visit?, loading id: String? = nil) {
        let fetch = id.map { id in Task { await model.visitIsland(id) } }
        // Never left in the dark: past 3 seconds the visit goes ahead on a stock island.
        if let fetch { Task { try? await Task.sleep(for: .seconds(3)); fetch.cancel() } }
        if reduceMotion {
            Task {
                var v = next
                v?.things = await fetch?.value
                withAnimation(Motion.base) { visit = v }
            }
            return
        }
        withAnimation(.easeIn(duration: 0.4)) { iris = 0 } completion: {
            Task {
                var v = next
                v?.things = await fetch?.value
                visit = v
                withAnimation(.easeOut(duration: 0.5).delay(0.08)) { iris = 1 }
            }
        }
    }

    /// On a visit: whose island it is, and the way home.
    private func visitBar(_ v: Visit) -> some View {
        HStack {
            Button { go(to: nil) } label: {
                Image(systemName: "house.fill").font(.headline).frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .glassCircle()
            .accessibilityLabel(Text("回家"))
            Spacer()
            Text(v.name).font(.headline).padding(.horizontal, 14).frame(height: 40).glassCapsule()
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var things: WorldThings? {
        guard let w = view.world else { return nil }
        return WorldThings(
            digs: w.digs.map { .init(spot: $0.spot, u: $0.u, side: $0.side, item: $0.item) },
            placed: w.placed.map { .init(id: $0.id, item: $0.item, x: $0.x, y: $0.y) },
            beds: w.plots.map { .init(crop: $0.crop, at: $0.at, seed: $0.seed ?? false) },
            pocket: Dictionary(w.pocket.map { ($0.item, $0.count) }, uniquingKeysWith: +),
            walked: w.walked,
            growSteps: Double(w.growSteps),
            grown: w.grown,
            stageSteps: w.stageSteps,
            lure: Dictionary((w.spots ?? []).map { ($0.spot, $0.items) }, uniquingKeysWith: { a, _ in a }),
            lureOpen: Unlocks.open(.lure, view: view, model: model) ? Set((w.spots ?? []).filter(\.open).map(\.spot)) : [],
            visitors: Dictionary(grouping: model.visitorsToday, by: \.spot).flatMap { spot, list in
                list.enumerated().map { i, v in WorldEngine.Visitor(species: v.species, spot: spot, shiny: v.shiny, index: i) }
            },
            out: w.outing != nil || w.trip != nil,
            full: needs.full, clean: needs.clean, mood: needs.mood
        )
    }

    /// How full, clean and happy it is now (they drift from the server's reading), whole numbers so the world isn't
    /// told every moment.
    private var needs: (full: Double, clean: Double, mood: Double) {
        Needs(view.world, demo: model.demo).now
    }

    private var pocketItems: [PocketSheet.Entry] {
        (view.world?.pocket ?? []).map { .init(item: $0.item, count: $0.count) }.sorted { PocketSheet.order($0.item) < PocketSheet.order($1.item) }
    }

    /// It would like a drink with you (docs/design/48, H): a cup over the pocket now and then in the day; a tap drinks
    /// one together. Never a count of what's not been drunk.
    private var waterButton: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let show = model.thirsty(at: ctx.date) && !roomShown
            ZStack {
                if show {
                    Button { Task { await model.drink() } } label: {
                        VStack(spacing: 2) {
                            PixelIcon(name: "Water", size: 24)
                                .phaseAnimator([0.0, -4, 0], trigger: ctx.date) { c, y in c.offset(y: reduceMotion ? 0 : y) } animation: { _ in .spring(duration: 0.4, bounce: 0.4) }
                            Text("一起喝").font(.caption2.weight(.semibold)).foregroundStyle(Paper.ink)
                        }
                        .frame(width: 56, height: 56)
                    }
                    .buttonStyle(PressScale())
                    .glassCircle()
                    .sensoryFeedback(.success, trigger: view.world?.cups?.n ?? 0)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityLabel(Text("一起喝"))
                }
            }
            .animation(reduceMotion ? Motion.base : Motion.pop, value: show)
            .padding(.trailing, 18)
            .padding(.bottom, 76)
        }
    }

    /// What's in the pocket, by the book in the other corner; it bounces when something goes in.
    @ViewBuilder
    private var pocketButton: some View {
        let n = (view.world?.pocket ?? []).reduce(0) { $0 + $1.count }
        if view.world != nil {
            Button { pocketShown = true } label: {
                ZStack(alignment: .topTrailing) {
                    // The pixel bag, like the book across the way (the system's glyph vanished on the paper chip).
                    PixelIcon(name: "Bag", size: 30).frame(width: 52, height: 52)
                        .phaseAnimator([1.0, 1.18, 1.0], trigger: n) { c, k in c.scaleEffect(reduceMotion ? 1 : k) } animation: { _ in .spring(duration: 0.25, bounce: 0.5) }
                    if n > 0 {
                    Text(n, format: .number)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .contentTransition(.numericText(value: Double(n)))
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                        .background(Palette.accent, in: .capsule)
                        .foregroundStyle(.white)
                        .offset(x: 2, y: -2)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .opacity(n > 0 ? 1 : 0.55)
            }
            .buttonStyle(PressScale())
            .glassCircle()
            .chrome("pocket", shown: !roomShown)
            .padding(.trailing, 20)
            .padding(.bottom, 12)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .accessibilityLabel(Text("口袋"))
            .accessibilityValue(Text("\(n)"))
        }
    }

    /// Between the book and the pocket: talk with it.
    @ViewBuilder
    private var talkButton: some View {
        if view.world != nil, Unlocks.open(.talk, view: view, model: model) {
            HoldToTalk(
                canHold: VoiceInput.available && model.talk.available && model.talk.left > 0 && !model.talk.thinking,
                onTap: { talkShown = true },
                onSend: sayOnIsland
            )
            .chrome("talk", shown: !roomShown && stage == .shut)
            .opacity(roomShown || stage != .shut ? 0 : 1)
            .allowsHitTesting(!roomShown && stage == .shut)
            .animation(Motion.base, value: stage == .shut)
            .padding(.bottom, 12)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            // whether the server's model may answer, and today's turns left, known before the sheet is ever opened
            .task(id: view.aiOk) {
                model.talk.remote = view.aiOk == true
                await model.loadTalkNotes()
            }
        }
    }

    /// Said straight to it on the island: three dots over its head while it thinks, then the whole answer in its
    /// bubble, in its voice (the line is in the talk sheet too, with the rest).
    private func sayOnIsland(_ words: String) {
        let v = model.view ?? view
        engine?.ponder()
        Task {
            let before = model.talk.lines.count
            await model.talk.say(words, view: v, remote: v.aiOk == true ? { await model.talkRemote($0) } : nil)
            if model.talk.lines.count > before, let last = model.talk.lines.last, !last.mine {
                engine?.answer(last.text, aloud: !talkShown)
            } else {
                engine?.hush()
            }
        }
    }

    /// Does what talk was told to (docs/design/45): moves at once, with its answer; a page a moment later, once the
    /// answer has been read, the talk sheet out of the way first.
    private func act(_ actions: [TalkAction]) {
        for a in actions {
            switch a.tool {
            case "go", "do", "garden":
                engine?.perform(a.tool, a.arg)
            case "work", "study", "trip":
                // asked, not done: a card once its answer has been read, the talk sheet out of the way first
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    if talkShown {
                        talkShown = false
                        try? await Task.sleep(for: .milliseconds(450))
                    }
                    withAnimation(reduceMotion ? Motion.base : Motion.pop) { ask = .init(tool: a.tool, arg: a.arg) }
                }
            case "open":
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    if talkShown {
                        talkShown = false
                        try? await Task.sleep(for: .milliseconds(450))
                    }
                    openPage(a.arg)
                }
            default: break
            }
        }
    }

    // MARK: Asked to go (docs/design/45 §5)

    /// Over the talk button, out of the way of the pet; it goes on its own after a while, as if forgotten.
    @ViewBuilder private var askCard: some View {
        ZStack {
            if let ask, !roomShown, stage == .shut {
                AskCard(ask: ask, busy: askBusy, yes: { Task { await doAsk(ask) } }, no: { dropAsk() })
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: .bottom)))
            }
            if let choices, ask == nil, !roomShown, stage == .shut {
                ChoiceCard(options: choices, busy: askBusy, go: { o in Task { await doAsk(.init(tool: o.kind, arg: o.id)) } }, no: { dropAsk() })
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: .bottom)))
            }
        }
        .padding(.bottom, 76)
        .animation(reduceMotion ? Motion.base : Motion.pop, value: ask)
        .animation(reduceMotion ? Motion.base : Motion.pop, value: choices)
        .task(id: "\(ask.hashValue)|\(choices?.hashValue ?? 0)") {
            guard ask != nil || choices != nil else { return }
            // two to read takes longer than one
            try? await Task.sleep(for: .seconds(choices != nil ? 40 : 25))
            if !Task.isCancelled, !askBusy { dropAsk() }
        }
        .sensoryFeedback(.selection, trigger: ask) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: choices) { _, new in new != nil }
    }

    private func dropAsk() {
        withAnimation(reduceMotion ? Motion.base : Motion.pop) { ask = nil; choices = nil }
    }

    /// Yes: it sets off, the same way the board or the trip sheet sends it.
    private func doAsk(_ a: AskCard.Ask) async {
        askBusy = true
        defer { askBusy = false }
        let steps = model.stepsSoFar ?? 0
        let done: Bool
        switch a.tool {
        case "work":
            let pick = view.world?.board?.pick
            let hours = pick?.kind.rawValue == "work" && pick?.id == a.arg ? pick?.hours ?? 4 : 4
            done = await model.outing(.goOut(kind: "work", job: a.arg, hours: hours, todaySteps: steps, lunch: nil))
        case "study":
            done = await model.outing(.goOut(kind: "study", job: a.arg, hours: view.world?.board?.course.hours ?? 4, todaySteps: steps, lunch: nil))
        default:
            done = await model.travel(.travel(dest: a.arg, todaySteps: steps))
        }
        // refused (it went already, the place is shut…): the card goes all the same; the reason shows as usual
        _ = done
        dropAsk()
    }

    /// Its own idea for the day (board.pick), once a day: it says it over its head and the card asks. Only when the
    /// island is just being looked at: not over the open book, a sheet or a talk.
    private func offerPick() async {
        try? await Task.sleep(for: .seconds(4))
        guard !Task.isCancelled else { return }
        let today = AppModel.dayString(.now)
        guard askOffered != today, ask == nil, choices == nil, stage == .shut, !talkShown, !roomShown, visit == nil,
              view.world?.outing == nil, view.world?.trip == nil,
              let p = view.world?.board?.pick, let id = p.id, ["work", "study"].contains(p.kind.rawValue) else { return }
        askOffered = today
        let stock = OutingSheet.stockLine(kind: p.kind.rawValue, why: p.why.rawValue)
        let line = view.aiOk == true ? await model.line("pick", key: "\(today):\(p.kind.rawValue):\(id)") : nil
        engine?.murmur(line ?? stock)
        // Newer servers lay the class and the shift side by side, each with what it gets; older ones, the one ask.
        let two = (view.world?.board?.choices ?? []).map {
            ChoiceCard.Look(kind: $0.kind.rawValue, id: $0.id, gain: $0.gain, grade: $0.grade?.rawValue,
                            beansMin: $0.beans?.min, beansMax: $0.beans?.max, opensJob: $0.opens?.job, opensLeft: $0.opens?.left,
                            full: $0.cost.full, suggested: $0.suggested)
        }
        withAnimation(reduceMotion ? Motion.base : Motion.pop) {
            if two.count == 2 { choices = two } else { ask = .init(tool: p.kind.rawValue, arg: id) }
        }
        Analytics.event("pick_offered", ["two": two.count == 2, "kind": p.kind.rawValue])
    }

    /// Walking drops on the phone (docs/design/53, 56): once the island is just being looked at, what today's steps
    /// earned goes into the pocket (it bounces) and the pet says how much, so a walk shows the same day.
    private func gatherWalk() async {
        guard model.dropsReady > 0 else { return }
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled, stage == .shut, !talkShown, !roomShown, visit == nil, model.dropsReady > 0 else { return }
        let n = await model.forageWalk()
        if n > 0 { engine?.murmur(String(localized: "路上捡到 \(n) 样东西，放口袋里了")) }
    }

    /// The first week (docs/design/54): the newest thing that opened, said over its head once, when the island is just
    /// being looked at (after the morning's own moments and the day's idea).
    private func announceUnlock() async {
        try? await Task.sleep(for: .seconds(7))
        guard !Task.isCancelled, stage == .shut, !talkShown, !roomShown, visit == nil, ask == nil, choices == nil,
              FirstDay.next(firstDay) == nil || firstDay == FirstDay.over,
              let u = Unlocks.announce(view: view, model: model) else { return }
        Analytics.event("unlock_shown", ["feature": u.rawValue, "day": Int(view.dayNumber)])
        if let line = u.line { engine?.murmur(String(localized: line)) }
    }

    private func openPage(_ page: String) {
        switch page {
        case "today": show(.today)
        case "steps":
            model.showSteps = true
            show(.today)
        case "pet": show(.pet)
        case "dex": show(.dex)
        case "friends": show(.friends)
        case "keepsakes": show(.keepsakes)
        case "data": show(.data)
        case "board": boardShown = true
        case "room": roomShown = true
        default: break
        }
    }

    /// The little book in the corner. It leaves the corner while the journal is open (the open one is the same book).
    private var bookButton: some View {
        Button { show(nil) } label: {
            if let closed = JournalArt.closed {
                Image(uiImage: closed).interpolation(.none).resizable()
                    .frame(width: 44, height: 55)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { corner = $0 }
                    .shadow(color: .black.opacity(0.3), radius: 0, y: 3)
                    .frame(width: 52, height: 60)
            } else {
                Image(systemName: "book.closed.fill").font(.title3.weight(.semibold)).frame(width: 52, height: 52)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { corner = $0 }
                    .glassCircle()
            }
        }
        .buttonStyle(PressScale())
        .foregroundStyle(Palette.ink)
        // Last on the first day: the book hops now and then, wanting opening.
        .phaseAnimator([0.0, -10, 0, 0]) { c, y in
            c.offset(y: FirstDay.next(firstDay) == .book && !reduceMotion ? y : 0)
        } animation: { y in y == 0 ? .linear(duration: 1.6) : .spring(duration: 0.3, bounce: 0.4) }
        .opacity(stage == .shut ? 1 : 0)
        .chrome("book", shown: stage == .shut)
        .padding(.leading, 20)
        .padding(.bottom, 12)
        .accessibilityLabel(Text("手账"))
    }

    private var topBar: some View {
        HStack {
            // Just its name: the book in the corner is the way into the journal.
            Text(view.petName ?? view.display.stageName).font(.headline).padding(.horizontal, 14).frame(height: 40)
                .glassCapsule()
                .chrome("top.name")
                .accessibilityAddTraits(.isHeader)
            if bell {
                Button {
                    Task {
                        await DaySync.shared.requestNotifications()
                        withAnimation(Motion.pop) { bell = false }
                    }
                } label: {
                    Image(systemName: "bell.fill").font(.headline).frame(width: 40, height: 40)
                        .symbolEffect(.wiggle, options: reduceMotion ? .nonRepeating : .repeat(.periodic(delay: 2.5)), value: bell)
                }
                .buttonStyle(.plain)
                .glassCircle()
                .transition(.scale(scale: 0.5).combined(with: .opacity))
                .accessibilityLabel(Text("早上开奖时叫我"))
            }
            Spacer()
            if let rod = view.world?.rod, !rod.reeled, view.world?.outing == nil, view.world?.trip == nil {
                RodButton(tier: rod.tier) {
                    JournalSound.world("swoosh", volume: 0.4)
                    Task {
                        guard await model.land(.reel), let r = model.view?.world?.rod, let fish = r.fish else { return }
                        caught = FishCatch(fish: fish, first: r.first)
                    }
                }
            }
            if let steps = model.stepsSoFar {
                Button { show(.data) } label: {
                    Label { Text(Int(steps), format: .number).contentTransition(.numericText(value: steps)) } icon: { Image(systemName: "shoeprints.fill") }
                        .font(.headline.monospacedDigit()).padding(.horizontal, 14).frame(height: 40)
                }
                .buttonStyle(.plain)
                .glassCapsule(interactive: true)
                .animation(Motion.slow, value: steps)
                .accessibilityLabel(Text("今天 \(Int(steps)) 步"))
                .nameTag("今天步数", id: "steps")
                .chrome("top.steps")
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    /// Opens the journal at a page (nil: where it was left); already open, turns to it.
    private func show(_ p: JournalPage?) {
        model.showSettings = false
        // A page asked for (a notification, the pet, a link) opens for good, even before its day.
        if let p, let u = Unlock.allCases.first(where: { $0.page == p }), !Unlocks.open(u, view: view, model: model) { Unlocks.force(u) }
        if let p { bookPage = p }
        if stage == .shut { openBook() }
    }

    /// Rises from the corner, opens, and the right-hand page grows into the page (JournalStage). Without the art, or
    /// with reduce motion, the book just fades in.
    private func openBook() {
        bookRun += 1
        JournalSound.open()
        let run = bookRun
        guard JournalArt.ready, !reduceMotion, let opening = JournalArt.opening else {
            dim = 1
            withAnimation(Motion.base) { stage = .open }
            return
        }
        Task {
            lift = 0
            dim = 0
            stage = .lifting
            await Task.yield()
            await animate(.spring(duration: 0.35, bounce: 0.18)) { lift = 1; dim = 1 }
            guard run == bookRun else { return }
            strip = opening
            frame = 0
            slide = 0
            stage = .turning
            withAnimation(.easeInOut(duration: opening.duration)) { slide = 1 }
            for (i, seconds) in opening.seconds.enumerated() {
                frame = i
                try? await Task.sleep(for: .seconds(seconds))
                guard run == bookRun else { return }
            }
            spread = 0
            reveal = 0
            stage = .spreading
            await Task.yield()
            // The writing fades in over the last part of the grow, not after it.
            withAnimation(.easeIn(duration: 0.18).delay(0.17)) { reveal = 1 }
            await animate(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.35)) { spread = 1 }
            guard run == bookRun else { return }
            // The book beneath is the page's twin: it takes over in the same frame (no fade, nothing to blink).
            await Task.yield()
            stage = .open
        }
    }

    /// The opening backwards: the page shrinks back into the spread, the kit's closing frames, and down into the corner.
    private func closeBook() {
        guard stage == .open else { return }
        bookRun += 1
        JournalSound.close()
        let run = bookRun
        guard JournalArt.ready, !reduceMotion, let closing = JournalArt.closing else {
            withAnimation(Motion.base) { stage = .shut }
            dim = 0
            return
        }
        Task {
            spread = 1
            await animate(Motion.fast) { stage = .spreading }
            guard run == bookRun else { return }
            await animate(.timingCurve(0.4, 0, 0.2, 1, duration: 0.3)) { spread = 0 }
            guard run == bookRun else { return }
            strip = closing
            frame = 0
            slide = 1
            stage = .turning
            withAnimation(.easeInOut(duration: closing.duration)) { slide = 0 }
            for (i, seconds) in closing.seconds.enumerated() {
                frame = i
                try? await Task.sleep(for: .seconds(seconds))
                guard run == bookRun else { return }
            }
            lift = 1
            stage = .lifting
            await animate(.spring(duration: 0.35, bounce: 0)) { lift = 0; dim = 0 }
            guard run == bookRun else { return }
            stage = .shut
        }
    }

    private func animate(_ animation: Animation, _ change: () -> Void) async {
        await withCheckedContinuation { done in
            withAnimation(animation, completionCriteria: .logicallyComplete, change) { done.resume() }
        }
    }

    /// The mailbox was opened in the world: unwrap what's in it (the gifts land in the collection book).
    private func openGifts() {
        guard let gifts = model.friends?.gifts else { return }
        Task { for g in gifts { _ = await model.openGift(g) } }
    }

    private func follow(_ tab: AppModel.Tab) {
        guard tab != .world, let p = JournalPage(tab) else { return }
        show(p)
        model.tab = .world  // so asking for the same page again still opens it
    }

    /// What the island pet reacts to (docs/design/39): today's stimulus zone, last night's growth (once a morning),
    /// and the days until it can evolve.
    private var health: WorldEngine.Body {
        var b = WorldEngine.Body()
        if let s = view.fitness?.stimulus {
            let lines = StimulusCard.Lines(effective: Double(s.effective), enough: Double(s.enough), over: Double(s.over), estimate: s.estimate, perMinute: Double(s.perMinute))
            let load = StimulusCard.load(model.todayRow, trimp: s.unit.rawValue == "trimp", perMinute: Double(s.perMinute))
            b.zone = StimulusCard.zone(load, lines).rawValue
        }
        if let g = view.fitness?.grew, g.level.rawValue == "full", grewSeen != g.date, StimulusCard.isYesterday(g.date, today: view.today) {
            b.grew = true
        }
        b.evolveIn = view.display.evolution.eta?.days
        b.weather = view.fitness?.weather?.level ?? 0
        let hour = Calendar.current.component(.hour, from: .now)
        b.plaster = (view.fitness?.after.plaster ?? false) && hour < 20
        b.spring = view.fitness?.after.spring ?? false
        b.aura = view.aura ?? nil
        b.resting = view.rest != nil
        b.snow = view.snow?.stage ?? 0
        if let bc = model.beacon {
            b.beacon = Double(bc.lights) / Double(max(1, bc.target))
            b.beaconLit = bc.lit
        }
        return b
    }

    /// How far up the path today's flowers have opened: today's steps against the walking wish (or your goal).
    private var bloom: Double {
        guard let steps = model.stepsSoFar else { return 0 }
        // the same target as Today's steps ring: the walking wish, else your own goal, else the guideline
        let target = view.wish.flatMap { $0.kind == "walk" ? $0.target : nil } ?? Double(StepGoal.goal(guideline: view.fitness?.targets.stepsAt))
        return min(1, steps / max(1, target))
    }

    /// Demo tour, after hatching: let the morning card play, then open each page and settings.
    private func playTour() async {
        let pause = { (s: Double) in try? await Task.sleep(for: .seconds(s)) }
        await pause(16)
        for p in JournalPage.allCases {
            show(p)
            await pause(p == .today ? 4 : 2.8)
        }
        closeBook()
    }
}

enum JournalPage: Hashable, CaseIterable, Identifiable {
    var id: Self { self }

    /// In the order the pages turn: the five with a bookmark, then the back of the book (what leaves the phone, and
    /// settings), reached by turning past the last bookmark.
    case today, pet, dex, friends, keepsakes, data, settings

    /// The pages with a bookmark: all of them, so the data and the settings can be found without knowing the page turns.
    static let marked: [JournalPage] = [.today, .pet, .dex, .friends, .keepsakes, .data, .settings]

    init?(_ tab: AppModel.Tab) {
        switch tab {
        case .world: return nil
        case .today: self = .today
        case .pet: self = .pet
        case .dex: self = .dex
        case .friends: self = .friends
        case .data: self = .data
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .today: "今天"
        case .pet: "它"
        case .keepsakes: "收藏"
        case .dex: "图鉴"
        case .friends: "好友"
        case .data: "数据"
        case .settings: "设置"
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max.fill"
        case .pet: "pawprint.fill"
        case .keepsakes: "archivebox.fill"
        case .dex: "square.grid.3x3.fill"
        case .friends: "person.2.fill"
        case .data: "heart.text.square.fill"
        case .settings: "gearshape.fill"
        }
    }

    var tint: Color {
        switch self {
        case .today: .orange
        case .pet: .pink
        case .keepsakes: .brown
        case .dex: .teal
        case .friends: .green
        case .data: .red
        case .settings: .gray
        }
    }
}

/// A page of the journal, on its paper (JournalBook). The way out is the strap the book hangs on every page
/// (JournalCloseButton); pages leave its corner free.
struct JournalPageView: View {
    @Bindable var model: AppModel
    let view: PetView
    let check: CheckModel
    let page: JournalPage
    let close: () -> Void

    var body: some View {
        if page == .settings {
            SettingsScreen(model: model, check: check)
        } else {
            NavigationStack {
                content
                    // The scene is the first thing in the page's own scroll, so it goes up with the page.
                    .environment(\.pageScene, scene)
                    .scrollContentBackground(.hidden)
                    .containerBackground(.clear, for: .navigation)
                    .foregroundStyle(Paper.ink)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if page != .today && page != .pet {
                            // The page's name lettered in the journal's pixel font, in ink.
                            ToolbarItem(placement: .principal) {
                                Text(page.title).font(PixelFont.font(24)).foregroundStyle(Paper.ink)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }
            }
        }
    }

    /// The strip of world at the top of the page (not on Today and the pet's page, which have their own).
    private var scene: PageScene? {
        guard page != .today && page != .pet else { return nil }
        return PageScene(view: AnyView(
            JournalScene(page: page, pet: .init(view.display), guest: guest).padding(.horizontal, 14)
                .overlay(alignment: .topTrailing) { cornerAction.padding(.trailing, 22).padding(.top, 8) }
        ))
    }

    /// The page's one action, on paper in the scene's corner (the system's toolbar would make it glass).
    @ViewBuilder
    private var cornerAction: some View {
        switch page {
        case .dex:
            ShareCardButton(view: view, kind: .dex(caught: view.roster.filter(\.captured).count, of: view.roster.count))
                .glassCircle()
        case .friends:
            Button { model.addingFriend = true } label: { Image(systemName: "person.badge.plus").font(.body.weight(.bold)).frame(width: 40, height: 40) }
                .buttonStyle(PressScale())
                .glassCircle()
                .accessibilityLabel(Text("加好友"))
        default:
            EmptyView()
        }
    }

    /// Who shares the page's scene: a friend's pet by the signpost, a wild one it has met in the bushes (its shadow until caught).
    private var guest: PetFigure.Look? {
        switch page {
        case .friends: model.friends?.friends.first.map(\.look)
        case .dex: view.roster.last { $0.seen }.map { PetFigure.Look.wild(id: $0.id, caught: $0.captured) }
        default: nil
        }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .today: JournalToday(model: model, view: view)
        case .pet: PetScreen(model: model, view: view, part: .me)
        case .keepsakes: PetScreen(model: model, view: view, part: .keepsakes)
        case .dex: DexScreen(view: view)
        case .friends: FriendsScreen(model: model, view: view)
        case .data: DataScreen(model: model, view: view)
        case .settings: EmptyView()
        }
    }
}

extension EnvironmentValues {
    /// Shown as a page of the journal: draw a close button where the page's own top controls are.
    @Entry var inJournal = false
}

/// Closes the journal: a leather strap hanging from the page's top edge, fastened with the wax seal (the kit's
/// leather and seal). Tap it and it gives a little tug, then the book shuts; or pull it down: it follows the finger,
/// and past a short way the book shuts (short of that it springs back).
struct JournalCloseButton: View {
    @Environment(\.closeJournal) private var closer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How far the strap is pulled down (points).
    @State private var pull: CGFloat = 0
    @State private var closing = false

    /// How far a pull has to go to shut the book.
    static let reach: CGFloat = 28
    /// The corner it takes on the page, for headers to leave free.
    static let width: CGFloat = 40

    var body: some View {
        VStack(spacing: -7) {
            strap.frame(width: 12, height: 26 + pull)
            seal.frame(width: 26, height: 26)
                .scaleEffect(closing ? 0.9 : 1)
        }
        .frame(width: Self.width, alignment: .top)
        .contentShape(Rectangle().inset(by: -6))
        .onTapGesture { shut() }
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { v in pull = max(0, min(Self.reach * 1.6, v.translation.height * 0.7)) }
                .onEnded { v in
                    if v.translation.height * 0.7 >= Self.reach { shut() }
                    else { withAnimation(Motion.pop) { pull = 0 } }
                }
        )
        .sensoryFeedback(.impact(weight: .light), trigger: closing) { _, now in now }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text("合上手账"))
        .accessibilityAction { shut() }
    }

    @ViewBuilder private var strap: some View {
        if let leather = JournalArt.leather {
            Image(uiImage: leather).interpolation(.none).resizable(resizingMode: .tile)
                .overlay { Rectangle().strokeBorder(Color(red: 0.27, green: 0.14, blue: 0.09), lineWidth: 2) }
        } else {
            Rectangle().fill(Color(red: 0.45, green: 0.24, blue: 0.16))
        }
    }

    @ViewBuilder private var seal: some View {
        if let wax = JournalArt.seal {
            Image(uiImage: wax).interpolation(.none).resizable()
        } else {
            Circle().fill(Color(red: 0.6, green: 0.13, blue: 0.16))
        }
    }

    /// A tug, then the book shuts (straight away with reduce motion).
    private func shut() {
        guard !closing else { return }
        closing = true
        JournalSound.strap()
        let done = { if let closer { closer.close() } else { dismiss() } }
        if reduceMotion { done(); return }
        withAnimation(.spring(duration: 0.18, bounce: 0)) { pull = max(pull, 10) }
        Task {
            try? await Task.sleep(for: .milliseconds(140))
            done()
            pull = 0
            closing = false
        }
    }
}

/// The full-screen moments (ceremonies, the boss fight, spar replays) and the error banner. A presentation can only
/// come from the top-most view, so they hang off the world while the journal is closed and off the journal while it's
/// open: `active` says which one is in charge.
private struct Moments: ViewModifier {
    @Bindable var model: AppModel
    let view: PetView
    let active: Bool

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: Binding(get: { active && model.ceremony != nil }, set: { if !$0 { model.ceremony = nil } })) {
                CeremonyView(ceremony: model.ceremony) { model.ceremony = nil }
            }
            .background {
                // A second full-screen cover can't share the view with the ceremony's, so it hangs off the background.
                Color.clear.fullScreenCover(isPresented: Binding(get: { active && model.showBattle }, set: { model.showBattle = $0 })) {
                    BattleScreen(model: model, view: model.view ?? view) { model.showBattle = false }
                }
                .background {
                    Color.clear.fullScreenCover(item: Binding(get: { active ? model.sparShown : nil }, set: { model.sparShown = $0 })) { spar in
                        SparPlayback(model: model, spar: spar, display: (model.view ?? view).display, foe: model.friends?.friends.first { $0.id == spar.friendId }?.look ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false)) {
                            model.sparShown = nil
                        }
                    }
                    .background {
                        Color.clear.fullScreenCover(item: Binding(get: { active ? model.landShown : nil }, set: { model.landShown = $0 })) { visit in
                            PlaceScene(model: model, land: visit.id) { model.landShown = nil }
                        }
                    }
                }
            }
            .overlay(alignment: .top) {
                if active, let error = model.error {
                    ErrorBanner(text: error) { model.error = nil }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(Motion.base, value: model.error)
    }
}

/// The pocket: what's been dug up and harvested. Tap one to use it (see WorldHome.use).
struct PocketSheet: View {
    struct Entry: Hashable { let item: String; let count: Int }
    struct Spot: Hashable { let id: String; let room: Bool }
    enum Action { case eat(String), plant, setOut(spot: String, item: String), keep }
    let items: [Entry]
    /// It still has room for a bite today.
    let canEat: Bool
    /// The open places, and whether each has room for one more.
    let spots: [Spot]
    /// Keepsakes whose place isn't open yet → that place: no one there to come for it, so it can't be set out.
    var locked: [String: String] = [:]
    let act: (Action) -> Void

    static func locked(_ w: WorldState?) -> [String: String] {
        Dictionary((w?.lands ?? []).filter { !$0.open }.map { ($0.item, $0.id) }, uniquingKeysWith: { a, _ in a })
    }

    static let foods: Set<String> = ["carrot", "radish", "beet", "berry", "onigiri", "fish", "honey"]
    /// What can also be set out for visitors (the engine's LURE_ITEMS that aren't keepsakes).
    static let lures: Set<String> = ["onigiri", "berry", "carrot", "radish", "beet", "fish", "honey", "blanket", "stool", "pot", "flute", "mirror", "cup"]
    /// Keepsakes go on the shelf (they count from the pocket), or out for someone from their place to come for.
    static let keepsakes: Set<String> = ["acorn", "clover", "shell", "star"]
    private static let all = ["seed", "carrot", "radish", "beet", "berry", "onigiri", "fish", "honey", "acorn", "blanket", "stool", "pot", "flute", "mirror", "cup", "star", "clover", "shell"]
    static func order(_ item: String) -> Int { all.firstIndex(of: item) ?? all.count }

    static func name(_ item: String) -> LocalizedStringKey {
        switch item {
        case "seed": "种子"
        case "carrot": "胡萝卜"
        case "radish": "白萝卜"
        case "beet": "甜菜"
        case "berry": "红莓"
        case "star": "星星石"
        case "clover": "四叶草"
        case "shell": "贝壳"
        case "acorn": "橡果"
        case "onigiri": "饭团"
        case "fish": "烤鱼"
        case "honey": "蜂蜜"
        case "blanket": "野餐布"
        case "stool": "树桩凳"
        case "pot": "小锅"
        case "flute": "排箫"
        case "mirror": "镜子"
        case "cup": "金杯"
        default: LocalizedStringKey(item)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PanelTitle("口袋")
            if items.isEmpty {
                Text("空的").font(.subheadline.weight(.semibold)).foregroundStyle(Paper.soft)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(items, id: \.item) { entry in
                        HStack(spacing: 12) {
                            PocketTile(item: entry.item, size: 40, count: entry.count)
                            Text(Self.name(entry.item)).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Spacer(minLength: 4)
                            verb(entry.item)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Paper.well.opacity(0.3), in: .rect(cornerRadius: 10))
                        // the whole row does what its main button says
                        .contentShape(.rect(cornerRadius: 10))
                        .onTapGesture { primary(entry.item)?() }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(min(520, 110 + CGFloat(max(1, items.count)) * 60))])
        .islandPanel()
        .sensoryFeedback(.selection, trigger: items.map(\.count))
    }

    /// The one thing to do with it, named on its button.
    @ViewBuilder private func verb(_ item: String) -> some View {
        if Self.foods.contains(item) {
            HStack(spacing: 6) {
                if Self.lures.contains(item) { putMenu(item, compact: true) }
                if canEat {
                    button("Eat", Text("吃"), enabled: true) { act(.eat(item)) }
                } else {
                    // three today already: says so instead of a grey button
                    label("Eat", Text("饱了"), enabled: false).accessibilityElement(children: .combine)
                }
            }
        } else if item == "seed" {
            button("Sow", Text("种"), enabled: true) { act(.plant) }
        } else if Self.keepsakes.contains(item) {
            HStack(spacing: 6) {
                if let land = locked[item] { LockedLand(land: land) } else { putMenu(item, compact: true) }
                button("Keep", Text("收藏"), enabled: true) { act(.keep) }
            }
        } else {
            putMenu(item, compact: false)
        }
    }

    /// The row's main thing to do when the row itself is tapped (nil: a menu, opened from its button).
    private func primary(_ item: String) -> (() -> Void)? {
        if Self.foods.contains(item) { return canEat ? { act(.eat(item)) } : nil }
        if item == "seed" { return { act(.plant) } }
        if Self.keepsakes.contains(item) { return { act(.keep) } }
        return nil
    }

    /// Set it out at one of the places for visitors; beside 吃 it's just the icon.
    private func putMenu(_ item: String, compact: Bool) -> some View {
        let open = spots.contains(where: \.room)
        return Menu {
            ForEach(spots, id: \.self) { spot in
                Button { act(.setOut(spot: spot.id, item: item)) } label: { Text(LureSheet.title(spot.id)) }
                    .disabled(!spot.room)
            }
        } label: {
            if compact {
                PixelIcon(name: "Put", size: 18)
                    .frame(width: 34, height: 34)
                    .pixelBox(fill: open ? Paper.card : Paper.well.opacity(0.3), border: open ? Paper.ink : Paper.soft.opacity(0.4), notch: 4)
                    .opacity(open ? 1 : 0.5)
            } else {
                label("Put", Text("摆到…"), enabled: open)
            }
        }
        .disabled(!open)
        .accessibilityLabel(Text("摆到…"))
    }

    private func button(_ icon: String, _ title: Text, enabled: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) { label(icon, title, enabled: enabled) }
            .buttonStyle(PressScale())
            .disabled(!enabled)
    }

    private func label(_ icon: String, _ title: Text, enabled: Bool) -> some View {
        HStack(spacing: 5) {
            PixelIcon(name: icon, size: 18)
            title.font(.caption.weight(.bold))
        }
        .foregroundStyle(Paper.ink)
        .padding(.horizontal, 10).frame(minHeight: 34)
        .pixelBox(fill: enabled ? Paper.card : Paper.well.opacity(0.3), border: enabled ? Paper.ink : Paper.soft.opacity(0.4), notch: 4)
        .opacity(enabled ? 1 : 0.5)
    }
}


/// A friend's island: whose, their pet's sheets, and which island it is (fixed per friend).
struct Visit: Equatable {
    let id: String
    let name: String
    let sheet: String
    let island: WorldMap.Island
    /// Their own island, once it has come in.
    var things: WorldThings?

    init(_ f: Friend) {
        id = f.id
        name = f.name
        sheet = WorldView.sheetBase(f.look)
        island = f.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % 2 == 0 ? .autumn : .beach
    }
}

/// The ring that closes on one island and opens on the next.
struct IrisShape: Shape {
    var open: CGFloat
    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        let r = hypot(rect.width, rect.height) / 2 * max(0, open)
        p.addEllipse(in: CGRect(x: rect.midX - r, y: rect.midY - r, width: r * 2, height: r * 2))
        return p
    }
}

/// The sign's list: a friend's pet and name; their island opens on a tap. A check marks today's letter sent.
struct FriendPicker: View {
    let friends: [Friend]
    let pick: (Friend) -> Void

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                ForEach(friends, id: \.id) { f in
                    Button { pick(f) } label: {
                        VStack(spacing: 6) {
                            PetFigure(look: f.look, size: 64)
                            Text(f.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Paper.well.opacity(0.45), in: .rect(cornerRadius: 14))
                        .overlay(alignment: .topTrailing) {
                            if f.giftedToday {
                                Image(systemName: "envelope.badge.fill").font(.caption).foregroundStyle(Palette.accent).padding(8)
                            }
                        }
                    }
                    .buttonStyle(PressScale())
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .safeAreaInset(edge: .top, spacing: 14) { PanelTitle("好友").padding(.horizontal, 20).padding(.top, 26) }
        .presentationDetents([.height(friends.count > 3 ? 410 : 270), .large])
        .islandPanel()
    }
}
