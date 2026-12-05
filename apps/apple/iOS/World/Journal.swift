import PulselingKit
import SwiftUI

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

    var body: some View {
        WorldView(
            look: PetFigure.Look(view.display), bloom: bloom, goalMet: bloom >= 1,
            giftsWaiting: model.friends?.gifts.count ?? 0, snacks: view.snacks, feedsLeft: view.feedsLeft,
            onMailbox: openGifts, onSnack: { Task { await model.feedSnack() } }
        )
            .overlay(alignment: .top) { topBar }
            .overlay(alignment: .bottomLeading) {
                Button { show(nil) } label: {
                    Image(systemName: "book.closed.fill").font(.title3.weight(.semibold)).frame(width: 52, height: 52)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.ink)
                .glassCircle()
                .padding(.leading, 20)
                .padding(.bottom, 12)
                .accessibilityLabel(Text("手账"))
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
