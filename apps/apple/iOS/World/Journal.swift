import PulselingKit
import SwiftUI

/// The app after hatching (docs/design/14, "手账"): the small world fills the screen; everything that isn't the world
/// lives in the journal, a sheet that opens on a grid of its pages. Things in the world are shortcuts into it: the
/// pet's name opens its page, the step count opens the data. `model.tab` still names where to go (notifications,
/// links, the tour), so setting it opens the journal on that page.
struct WorldHome: View {
    @Bindable var model: AppModel
    let view: PetView
    let check: CheckModel

    @State private var open = false
    @State private var page: JournalPage?
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        WorldView(look: PetFigure.Look(view.display), bloom: bloom)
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
            .sheet(isPresented: $open, onDismiss: { page = nil; model.tab = .world }) {
                JournalSheet(model: model, view: view, check: check, page: $page, detent: $detent)
                    .modifier(Moments(model: model, view: view, active: true))
            }
            .modifier(Moments(model: model, view: view, active: !open))
            .onAppear { follow(model.tab); if model.showSettings { show(.settings) } }
            .onChange(of: model.tab) { _, t in follow(t) }
            .onChange(of: model.showSettings) { _, on in if on { show(.settings) } }
            .task { if model.tour { await playTour() } }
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

    /// Opens the journal on a page (nil: its grid).
    private func show(_ p: JournalPage?) {
        model.showSettings = false
        if open {
            withAnimation(Motion.base) { page = p }
        } else {
            page = p
            open = true
        }
        detent = p == nil ? .medium : .large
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

    /// Demo tour, after hatching: let the morning card play, then open each page of the journal and settings.
    private func playTour() async {
        let pause = { (s: Double) in try? await Task.sleep(for: .seconds(s)) }
        await pause(16)
        for p in [JournalPage.today, .pet, .dex, .friends, .data, .settings] {
            show(p)
            await pause(2.8)
        }
        open = false
    }
}

enum JournalPage: Hashable, CaseIterable {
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

/// The journal: a grid of pages; a page slides in over it and the back button (or a swipe from the left edge)
/// slides it away again. Opening a page grows the sheet to full height.
struct JournalSheet: View {
    @Bindable var model: AppModel
    let view: PetView
    let check: CheckModel
    @Binding var page: JournalPage?
    @Binding var detent: PresentationDetent

    var body: some View {
        ZStack {
            if let page {
                pageView(page)
                    .safeAreaInset(edge: .top, spacing: 0) { header }
                    .transition(.push(from: .trailing))
                    .simultaneousGesture(backSwipe)
            } else {
                grid.transition(.push(from: .leading))
            }
        }
        .animation(Motion.base, value: page)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.bg)
        .presentationCornerRadius(28)
        .sensoryFeedback(.selection, trigger: page)
    }

    private var header: some View {
        HStack {
            Button { back() } label: {
                Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .glassCircle()
            .accessibilityLabel(Text("返回"))
            Spacer()
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(JournalPage.allCases, id: \.self) { p in
                    Button { page = p; detent = .large } label: {
                        VStack(spacing: 8) {
                            Image(systemName: p.symbol).font(.title2).foregroundStyle(p.tint)
                            Text(p.title).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                        }
                        .frame(maxWidth: .infinity, minHeight: 92)
                        .background(Palette.card, in: .rect(cornerRadius: 20))
                    }
                    .buttonStyle(PressScale())
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 28)
        }
    }

    @ViewBuilder
    private func pageView(_ p: JournalPage) -> some View {
        switch p {
        case .settings:
            SettingsScreen(model: model, check: check)
        case .today: stack { TodayScreen(model: model, view: view) }
        case .pet: stack { PetScreen(model: model, view: view) }
        case .dex: stack { DexScreen(view: view) }
        case .friends: stack { FriendsScreen(model: model, view: view) }
        case .data: stack { DataScreen(model: model, view: view) }
        }
    }

    private func stack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack { content().background(Palette.bg) }
    }

    /// A drag that starts at the left edge and goes right takes the page back, like a navigation stack.
    private var backSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { v in
                if v.startLocation.x < 28 && v.translation.width > 80 && abs(v.translation.height) < v.translation.width { back() }
            }
    }

    private func back() {
        page = nil
        detent = .medium
    }
}

/// Pressed: shrinks a little, springs back on release.
private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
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
