import PulselingKit
import SwiftUI
import UIKit

/// The app after hatching (docs/design/14, "手账"): the small world fills the screen; everything that isn't the world
/// lives in the journal. The book in the corner opens a small drawer of pages; a page opens full screen, with one way
/// back. Things in the world are shortcuts: the pet's name opens its page, the step count opens the data.
/// `model.tab` still names where to go (notifications, links, the tour), so setting it opens that page.
struct WorldHome: View {
    @Bindable var model: AppModel
    let view: PetView
    let check: CheckModel

    @State private var drawer = false
    @State private var page: JournalPage?
    @State private var settings = false
    /// Picked in the drawer: opens once the drawer has gone.
    @State private var pending: JournalPage?
    @State private var engine: WorldEngine?
    @State private var pocketShown = false
    /// A friend's island being visited, the friend list the sign brings up, and the iris between islands (1: open).
    @State private var visit: Visit?
    @State private var picking = false
    @State private var iris: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            WorldView(
                look: PetFigure.Look(view.display), bloom: bloom, goalMet: bloom >= 1,
                giftsWaiting: model.friends?.gifts.count ?? 0, snacks: view.snacks, feedsLeft: view.feedsLeft,
                onMailbox: openGifts, onSnack: { Task { await model.feedSnack() } },
                things: things, todaySteps: model.stepsSoFar ?? 0,
                onDeed: { deed in Task { await model.world(deed) } },
                onEngine: { engine = $0 },
                onSign: { if model.friends?.friends.isEmpty == false { picking = true } else { show(.friends) } },
                active: visit == nil
            )
            if let visit {
                WorldView(
                    look: PetFigure.Look(view.display), goalMet: bloom >= 1,
                    giftsWaiting: model.friends?.friends.first { $0.id == visit.id }?.giftedToday == false ? 1 : 0,
                    onMailbox: { Task { await model.sendGift(visit.id) } },
                    island: visit.island, host: visit.sheet,
                    onSign: { go(to: nil) }
                )
                .id(visit.id)
                .overlay(alignment: .top) { visitBar(visit) }
                .transition(.opacity)
            }
        }
        .overlay { IrisShape(open: iris).fill(Color.black, style: FillStyle(eoFill: true)).ignoresSafeArea().opacity(iris < 1 ? 1 : 0).allowsHitTesting(iris < 1) }
        .sheet(isPresented: $picking) {
            FriendPicker(friends: model.friends?.friends ?? []) { f in
                picking = false
                go(to: Visit(f))
            }
        }
        .overlay(alignment: .bottomTrailing) { if visit == nil { pocketButton.animation(Motion.pop, value: view.world?.pocket.isEmpty ?? true) } }
        .sheet(isPresented: $pocketShown) {
            PocketSheet(items: pocketItems) { item in
                pocketShown = false
                use(item)
            }
        }
            .overlay(alignment: .top) { if visit == nil { topBar.transition(.opacity) } }
            .overlay(alignment: .bottomLeading) {
                if visit == nil {
                Button { show(nil) } label: {
                    Image(systemName: "book.closed.fill").font(.title3.weight(.semibold)).frame(width: 52, height: 52)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.ink)
                .glassCircle()
                .padding(.leading, 20)
                .padding(.bottom, 12)
                .accessibilityLabel(Text("手账"))
                .transition(.opacity)
                }
            }
            .sheet(isPresented: $drawer, onDismiss: openPending) {
                JournalDrawer { p in pending = p; drawer = false }
                    .modifier(Moments(model: model, view: view, active: true))
            }
            .background {
                Color.clear.fullScreenCover(item: $page) { p in
                    JournalPageView(model: model, view: view, page: p) { page = nil }
                        .sheet(isPresented: Binding(get: { settings && page != nil }, set: { settings = $0 })) { settingsSheet }
                        .modifier(Moments(model: model, view: view, active: !settings))
                }
                .background {
                    Color.clear.sheet(isPresented: Binding(get: { settings && page == nil && !drawer }, set: { settings = $0 })) { settingsSheet }
                }
            }
            .modifier(Moments(model: model, view: view, active: page == nil && !drawer && !settings))
            .onAppear { follow(model.tab); if model.showSettings { show(.settings) } }
            .onChange(of: model.tab) { _, t in follow(t) }
            .onChange(of: model.showSettings) { _, on in if on { show(.settings) } }
            .task { if model.tour { await playTour() } }
            .task { if model.friends == nil { await model.loadFriends() } }
    }

    /// Into a friend's island (nil: home): the iris closes on this one and opens on the other.
    private func go(to next: Visit?) {
        if reduceMotion {
            withAnimation(Motion.base) { visit = next }
            return
        }
        withAnimation(.easeIn(duration: 0.4)) { iris = 0 } completion: {
            visit = next
            withAnimation(.easeOut(duration: 0.5).delay(0.08)) { iris = 1 }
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
            beds: w.plots.map { .init(crop: $0.crop, at: $0.at) },
            pocket: Dictionary(w.pocket.map { ($0.item, $0.count) }, uniquingKeysWith: +),
            walked: w.walked,
            growSteps: Double(w.growSteps),
            grown: w.grown,
            stageSteps: w.stageSteps
        )
    }

    private var pocketItems: [PocketSheet.Entry] {
        (view.world?.pocket ?? []).map { .init(item: $0.item, count: $0.count) }.sorted { PocketSheet.order($0.item) < PocketSheet.order($1.item) }
    }

    /// What's in the pocket, by the book in the other corner; it bounces when something goes in.
    @ViewBuilder
    private var pocketButton: some View {
        let n = (view.world?.pocket ?? []).reduce(0) { $0 + $1.count }
        if n > 0 {
            Button { pocketShown = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bag.fill").font(.title3.weight(.semibold)).frame(width: 52, height: 52)
                        .symbolEffect(.bounce, value: n)
                    Text(n, format: .number)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .contentTransition(.numericText(value: Double(n)))
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                        .background(Palette.accent, in: .capsule)
                        .foregroundStyle(.white)
                        .offset(x: 2, y: -2)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.ink)
            .glassCircle()
            .padding(.trailing, 20)
            .padding(.bottom, 12)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .accessibilityLabel(Text("口袋"))
            .accessibilityValue(Text("\(n)"))
        }
    }

    /// An item from the pocket: food is eaten, a seed goes into an empty bed, anything else is put down.
    private func use(_ item: String) {
        guard let engine else { return }
        if PocketSheet.foods.contains(item) && (view.world?.bitesLeft ?? 0) > 0 { engine.feed(item); return }
        if item == "seed" && engine.plantFromPocket() { return }
        engine.putDown(item)
    }

    private var settingsSheet: some View {
        SettingsScreen(model: model, check: check)
            .modifier(Moments(model: model, view: view, active: true))
    }

    private var topBar: some View {
        HStack {
            Button { show(.pet) } label: {
                Text(view.petName ?? view.display.stageName).font(.headline).padding(.horizontal, 14).frame(height: 40)
            }
            .buttonStyle(.plain)
            .glassCapsule(interactive: true)
            Spacer()
            if let steps = model.stepsSoFar {
                Button { show(.data) } label: {
                    Label { Text(Int(steps), format: .number).contentTransition(.numericText(value: steps)) } icon: { Image(systemName: "shoeprints.fill") }
                        .font(.headline.monospacedDigit()).padding(.horizontal, 14).frame(height: 40)
                }
                .buttonStyle(.plain)
                .glassCapsule(interactive: true)
                .animation(Motion.slow, value: steps)
                .accessibilityLabel(Text("今天 \(Int(steps)) 步"))
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    /// Opens a page (nil: the drawer of pages). Settings comes up as a sheet over whatever is showing.
    private func show(_ p: JournalPage?) {
        model.showSettings = false
        if drawer {
            pending = p
            drawer = false
            return
        }
        switch p {
        case nil: if page == nil && !settings { drawer = true }
        case .settings?: settings = true
        case let p?: settings = false; page = p
        }
    }

    /// The mailbox was opened in the world: unwrap what's in it (the gifts land in the collection book).
    private func openGifts() {
        guard let gifts = model.friends?.gifts else { return }
        Task { for g in gifts { _ = await model.openGift(g) } }
    }

    private func openPending() {
        guard let p = pending else { return }
        pending = nil
        show(p)
    }

    private func follow(_ tab: AppModel.Tab) {
        guard tab != .world, let p = JournalPage(tab) else { return }
        show(p)
        model.tab = .world  // so asking for the same page again still opens it
    }

    /// How far up the path today's flowers have opened: today's steps against the walking wish (or 8,000).
    private var bloom: Double {
        guard let steps = model.stepsSoFar else { return 0 }
        let target = view.wish.flatMap { $0.kind == "walk" ? $0.target : nil } ?? 8000
        return min(1, steps / max(1, target))
    }

    /// Demo tour, after hatching: let the morning card play, then open each page and settings.
    private func playTour() async {
        let pause = { (s: Double) in try? await Task.sleep(for: .seconds(s)) }
        await pause(16)
        for p in [JournalPage.today, .pet, .dex, .friends, .data] {
            show(p)
            await pause(2.8)
        }
        page = nil
        await pause(0.8)
        show(.settings)
        await pause(2.6)
        settings = false
    }
}

enum JournalPage: Hashable, CaseIterable, Identifiable {
    var id: Self { self }

    case today, pet, dex, friends, data, settings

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
        case .pet: "宠物"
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
        case .dex: .teal
        case .friends: .green
        case .data: .red
        case .settings: .gray
        }
    }
}

/// The journal's drawer: just its pages, as a grid, at the height it needs.
struct JournalDrawer: View {
    let pick: (JournalPage) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(JournalPage.allCases) { p in
                Button { pick(p) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: p.symbol).font(.title2).foregroundStyle(p.tint)
                        Text(p.title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                    }
                    .frame(maxWidth: .infinity, minHeight: 84)
                    .background(Palette.card, in: .rect(cornerRadius: 20))
                }
                .buttonStyle(PressScale())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 26)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(244)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.bg)
        .presentationCornerRadius(28)
    }
}

/// A page of the journal, full screen. Pages with a navigation bar get a close button at its leading edge; the
/// today and pet pages draw their own (they read `inJournal`), so there is never a second one.
struct JournalPageView: View {
    @Bindable var model: AppModel
    let view: PetView
    let page: JournalPage
    let close: () -> Void

    var body: some View {
        NavigationStack {
            content
                .background(Palette.bg)
                .toolbar {
                    if page != .today && page != .pet {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(action: close) { Image(systemName: "chevron.down") }
                                .accessibilityLabel(Text("关闭"))
                        }
                    }
                }
        }
        .environment(\.inJournal, true)
        .sensoryFeedback(.selection, trigger: page)
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .today: TodayScreen(model: model, view: view)
        case .pet: PetScreen(model: model, view: view)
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

/// Closes the journal page it's on: a round glass button, for pages that draw their own top bar.
struct JournalCloseButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.down").font(.body.weight(.semibold)).frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .glassCircle()
        .accessibilityLabel(Text("关闭"))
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
    let items: [Entry]
    let pick: (String) -> Void

    static let foods: Set<String> = ["carrot", "radish", "beet", "berry"]
    private static let all = ["seed", "carrot", "radish", "beet", "berry", "star", "clover", "shell", "acorn"]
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
        default: LocalizedStringKey(item)
        }
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
            ForEach(items, id: \.item) { entry in
                Button { pick(entry.item) } label: {
                    VStack(spacing: 6) {
                        if let ui = UIImage(named: "world-i-\(entry.item)") {
                            Image(uiImage: ui).interpolation(.none).resizable().scaledToFit().frame(width: 36, height: 36)
                        }
                        Text(entry.count, format: .number).font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 76)
                    .background(Palette.card, in: .rect(cornerRadius: 18))
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(Text(Self.name(entry.item)))
                .accessibilityValue(Text("\(entry.count)"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 26)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(items.count > 4 ? 236 : 148)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.bg)
        .presentationCornerRadius(28)
        .sensoryFeedback(.selection, trigger: items.map(\.count))
    }
}


/// A friend's island: whose, their pet's sheets, and which island it is (fixed per friend).
struct Visit: Equatable {
    let id: String
    let name: String
    let sheet: String
    let island: WorldMap.Island

    init(_ f: Friend) {
        id = f.id
        name = f.name
        sheet = WorldView.sheetBase(.pet(starter: f.starter, stage: f.stage, variant: f.variant, shiny: false))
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
                            PetFigure(look: .pet(starter: f.starter, stage: f.stage, variant: f.variant, shiny: false), size: 64)
                            Text(f.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Palette.card, in: .rect(cornerRadius: 20))
                        .overlay(alignment: .topTrailing) {
                            if f.giftedToday {
                                Image(systemName: "envelope.badge.fill").font(.caption).foregroundStyle(Palette.accent).padding(8)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.ink)
                }
            }
            .padding(20)
        }
        .presentationDetents([.height(friends.count > 3 ? 360 : 220), .large])
        .presentationDragIndicator(.visible)
    }
}
