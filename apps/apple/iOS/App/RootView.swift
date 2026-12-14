import Combine
import PulselingKit
import SwiftUI

/// First launch → onboarding; afterwards the small world, with everything else in its journal (iOS/World/Journal.swift).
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
                // The demo tour and the screenshot runs still step through the classic pages.
                if model.tour || UserDefaults.standard.string(forKey: "onboardingStep") != nil {
                    OnboardingView(model: model)
                        .transition(.opacity)
                } else {
                    WorldOnboarding(model: model)
                        .transition(.opacity)
                }
            case .ready:
                if let view = model.view {
                    WorldHome(model: model, view: view, check: check)
                        .environment(\.festiveTopper, view.festiveTopper ?? model.events.first { $0.isOn(AppModel.dayString(.now)) && $0.topper != nil }?.topper)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            case .failed(let message):
                ContentUnavailableView {
                    Label("暂时打不开", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("再试一次") { retry() }.primaryButton()
                }
                .background(Palette.bg)
            }
        }
        .fontDesign(.rounded)
        .animation(Motion.base, value: model.phase)
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            // Back from turning the network on: a launch that failed tries again by itself. (Today's numbers are
            // refreshed by the app's becameActive, once.)
            if phase == .active, case .failed = model.phase { retry() }
        }
        // Midnight with the app open: yesterday goes up and today starts, as if it had just been opened.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            Task { await model.becameActive() }
        }
    }

    /// The tap answers at once: the spinner comes back while it tries, and the message returns if it fails again.
    private func retry() {
        model.phase = .loading
        Task { await model.start() }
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
