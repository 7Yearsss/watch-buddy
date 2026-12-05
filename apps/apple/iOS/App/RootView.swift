import PulselingKit
import SwiftUI

/// First launch → onboarding; afterwards the four tabs. Settings is a sheet from every tab's toolbar.
struct RootView: View {
    @Bindable var model: AppModel
    let check: CheckModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch model.phase {
            case .loading:
                ProgressView().controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.bg)
            case .onboarding:
                OnboardingView(model: model)
                    .transition(.opacity)
            case .ready:
                if let view = model.view {
                    MainTabs(model: model, view: view, check: check)
                        .environment(\.festiveTopper, view.festiveTopper ?? model.events.first { $0.isOn(AppModel.dayString(.now)) && $0.topper != nil }?.topper)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            case .failed(let message):
                ContentUnavailableView {
                    Label("暂时打不开", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("再试一次") { Task { await model.start() } }.primaryButton()
                }
                .background(Palette.bg)
            }
        }
        .fontDesign(.rounded)
        .animation(Motion.base, value: model.phase)
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refreshToday() } }
        }
    }
}

struct MainTabs: View {
    @Bindable var model: AppModel
    let view: PetView
    let check: CheckModel

    var body: some View {
        TabView(selection: $model.tab) {
            WorldView(look: PetFigure.Look(view.display), bloom: bloom)
                .tabItem { Label("小岛", systemImage: "leaf") }
                .tag(AppModel.Tab.world)
            screen { TodayScreen(model: model, view: view) }
                .tabItem { Label("今天", systemImage: "sun.max") }
                .tag(AppModel.Tab.today)
            screen { PetScreen(model: model, view: view) }
                .tabItem { Label("宠物", systemImage: "pawprint") }
                .tag(AppModel.Tab.pet)
            screen { DexScreen(view: view) }
                .tabItem { Label("图鉴", systemImage: "square.grid.3x3") }
                .tag(AppModel.Tab.dex)
            screen { FriendsScreen(model: model, view: view) }
                .tabItem { Label("好友", systemImage: "person.2") }
                .tag(AppModel.Tab.friends)
            screen { DataScreen(model: model, view: view) }
                .tabItem { Label("数据", systemImage: "heart.text.square") }
                .tag(AppModel.Tab.data)
        }
        .tint(Palette.accent)
        .modifier(MinimizeTabBarOnScroll())
        .fullScreenCover(isPresented: Binding(get: { model.ceremony != nil }, set: { if !$0 { model.ceremony = nil } })) {
            CeremonyView(ceremony: model.ceremony) { model.ceremony = nil }
        }
        .background {
            // A second full-screen cover can't share the view with the ceremony's, so it hangs off the background.
            Color.clear.fullScreenCover(isPresented: $model.showBattle) {
                BattleScreen(model: model, view: model.view ?? view) { model.showBattle = false }
            }
            .background {
                Color.clear.fullScreenCover(item: $model.sparShown) { spar in
                    SparPlayback(model: model, spar: spar, display: (model.view ?? view).display, foe: model.friends?.friends.first { $0.id == spar.friendId }?.look ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false)) {
                        model.sparShown = nil
                    }
                }
            }
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsScreen(model: model, check: check)
        }
        .overlay(alignment: .top) {
            if let error = model.error {
                ErrorBanner(text: error) { model.error = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(Motion.base, value: model.error)
        .task { if model.tour { await playTour() } }
    }

    /// Demo tour, after hatching: let the morning card play, then visit each tab and settings.
    private func playTour() async {
        let pause = { (s: Double) in try? await Task.sleep(for: .seconds(s)) }
        await pause(16)  // the morning story plays first (4 beats × 3.4 s)
        for tab in [AppModel.Tab.pet, .dex, .friends, .data, .today] {
            model.tab = tab
            await pause(2.8)
        }
        model.showSettings = true
        await pause(2.6)
        model.showSettings = false
    }

    /// How far up the path today's flowers have opened: today's steps against the walking wish (or 8,000).
    private var bloom: Double {
        guard let steps = model.stepsSoFar else { return 0 }
        let target = view.wish.flatMap { $0.kind == "walk" ? $0.target : nil } ?? 8000
        return min(1, steps / max(1, target))
    }

    private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
                .background(Palette.bg)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { model.showSettings = true } label: { Label("设置", systemImage: "gearshape") }
                    }
                }
        }
    }
}

/// iOS 26: the glass tab bar tucks away while reading down a long page.
private struct MinimizeTabBarOnScroll: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}

/// A non-blocking notice under the top edge; goes away by itself or with a tap.
struct ErrorBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        Button(action: dismiss) {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.ink)
        .glassCapsule()
        .padding(.top, 8)
        .task {
            try? await Task.sleep(for: .seconds(5))
            dismiss()
        }
    }
}

/// Full-screen big moments, shared by real events and the demo screens.
struct CeremonyView: View {
    let ceremony: AppModel.Ceremony?
    let done: () -> Void

    var body: some View {
        switch ceremony {
        case .evolution(let from, let to, let tint, let title):
            EvolutionCeremony(
                from: from, to: to, tint: Palette.type(tint),
                headline: String(localized: "进化了！"), title: title,
                reason: String(localized: "这几周的你，让它长成了这样。"), done: done
            )
        case .capture(let id, let name, let tint):
            CaptureCeremony(wildID: id, name: name, badge: String(localized: "新！收进图鉴"), tint: Palette.type(tint), done: done)
        case .rarity(let look, let from, let to):
            RarityCeremony(pet: look, from: from, to: to, size: 230, done: done)
        case nil:
            Color.clear
        }
    }
}
