import PulselingKit
import SwiftUI

/// First launch in the small world (docs/design/14, "第一次打开"): three eggs wait at the camp and knock now and
/// then. Tap one and the other two puff away; a card says what Health data is for (the system's own sheet follows);
/// while the last month is read and the server hatches it, the egg knocks. Then three knocks of your own crack it
/// open, the pet jumps out, and it gets a name.
struct WorldOnboarding: View {
    @Bindable var model: AppModel

    private enum Stage { case pick, health, hatching, name }
    @State private var stage = Stage.pick
    @State private var engine: WorldEngine?
    @State private var starter: Starter = .water
    @State private var allowed = true
    @State private var failed: String?
    @State private var name = ""
    @State private var finishing = false
    @FocusState private var naming: Bool

    var body: some View {
        WorldView(look: .egg("water"), eggs: Starter.allCases.map(\.rawValue)) { e in
            engine = e
            e.onEggPicked = { type in
                starter = Starter(rawValue: type) ?? .water
                withAnimation(Motion.slow) { stage = .health }
            }
            e.onHatched = { withAnimation(Motion.slow) { stage = .name } }
        }
        .overlay(alignment: .bottom) {
            Group {
                switch stage {
                case .health: card { healthCard }
                case .hatching: if failed != nil { card { failedCard } }
                case .name: card { nameCard }
                case .pick: EmptyView()
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .animation(Motion.base, value: failed)
        .sensoryFeedback(trigger: failed) { _, new in new == nil ? nil : .error }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(Palette.card, in: .rect(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 20, y: 8)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
    }

    // MARK: Health

    private var healthCard: some View {
        VStack(spacing: 14) {
            Text("它靠你的健康数据长大").font(.title2.weight(.bold))
            FeedingEgg(starter: starter.rawValue).frame(height: 220)
            Label("只读不写，原始记录不离开手机", systemImage: "lock.fill")
                .font(.subheadline)
                .foregroundStyle(Palette.muted)
            Button { begin(allowed: true) } label: { Text("好，去授权").frame(maxWidth: .infinity) }
                .primaryButton()
            Button { begin(allowed: false) } label: { Text("先不授权，直接孵化").frame(maxWidth: .infinity) }
                .secondaryButton()
        }
    }

    private var failedCard: some View {
        VStack(spacing: 12) {
            Text(failed ?? "").font(.subheadline).foregroundStyle(Palette.bad).multilineTextAlignment(.center)
            Button("再试一次") { begin(allowed: allowed) }.secondaryButton()
        }
    }

    private func begin(allowed: Bool) {
        self.allowed = allowed
        withAnimation(Motion.base) { stage = .hatching; failed = nil }
        let chosen = starter
        Task {
            do {
                try await model.hatch(chosen, healthAllowed: allowed)
                let look: PetFigure.Look = model.view.map { .init($0.display) } ?? .pet(starter: chosen.rawValue, stage: "baby", variant: nil, shiny: false)
                engine?.eggReady(sheet: WorldView.sheetBase(look))
            } catch {
                engine?.eggWaiting()
                failed = AppModel.describe(error)
            }
        }
    }

    // MARK: Name

    /// A name to type or one of three to tap (or none: then it's called by its stage name). Friends see the name.
    private var nameCard: some View {
        VStack(spacing: 16) {
            TextField(model.view?.display.stageName ?? "", text: $name)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
                .focused($naming)
                .submitLabel(.done)
                .onSubmit(finish)
                .onChange(of: name) { _, new in if new.count > 12 { name = String(new.prefix(12)) } }
                .padding(.vertical, 6)
                .background(alignment: .bottom) {
                    Capsule().fill(naming ? Palette.accent : Palette.line).frame(height: 3).padding(.horizontal, 50)
                }
            HStack(spacing: 10) {
                ForEach(suggestions, id: \.self) { s in
                    Button { withAnimation(Motion.pop) { name = s } } label: {
                        Text(s).font(.headline).padding(.horizontal, 16).padding(.vertical, 10)
                            .background(name == s ? AnyShapeStyle(Palette.accent.gradient) : AnyShapeStyle(Palette.chip), in: .capsule)
                            .foregroundStyle(name == s ? .white : Palette.ink)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityAddTraits(name == s ? .isSelected : [])
                }
            }
            Button(action: finish) {
                ZStack {
                    Image(systemName: "checkmark").font(.title2.weight(.bold)).opacity(finishing ? 0 : 1)
                    if finishing { ProgressView().tint(.white).transition(.opacity) }
                }
                .frame(maxWidth: .infinity)
            }
            .primaryButton()
            .accessibilityLabel(Text("好"))
        }
        .sensoryFeedback(.selection, trigger: name) { [suggestions] _, new in suggestions.contains(new) }
        .sensoryFeedback(.success, trigger: finishing) { _, new in new }
    }

    private var suggestions: [String] {
        switch starter {
        case .grass: [String(localized: "豆豆"), String(localized: "小芽"), String(localized: "团团")]
        case .water: [String(localized: "泡泡"), String(localized: "小波"), String(localized: "蓝蓝")]
        case .fire: [String(localized: "炭炭"), String(localized: "小焰"), String(localized: "火球")]
        }
    }

    private func finish() {
        guard !finishing else { return }
        let chosen = name.trimmingCharacters(in: .whitespaces)
        naming = false
        withAnimation(Motion.fast) { finishing = true }
        Task {
            if !chosen.isEmpty { await model.setPetName(chosen) }
            model.phase = .ready
        }
    }
}
