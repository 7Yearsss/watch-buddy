import PulselingKit
import SwiftUI

/// First launch in the small world (docs/design/14, "第一次打开"; 16, "新手引导"): night at the camp, three eggs
/// knocking by the fire. Tap one and the other two puff away; an empty heart floats over it (it's hungry), and tapping
/// the heart brings the system's Health sheet. The heart fills while the last month is read and the server hatches
/// it. Then three knocks of your own crack it open, the pet jumps out, the sun comes up, and it gets a name.
struct WorldOnboarding: View {
    @Bindable var model: AppModel

    private enum Stage { case pick, health, hatching, knock, name }
    @State private var stage = Stage.pick
    @State private var engine: WorldEngine?
    @State private var starter: Starter = .water
    @State private var allowed = true
    @State private var failed: String?
    /// Hatched on the server: the heart is full, and goes, leaving the egg to be knocked open.
    @State private var fed = false
    @State private var name = ""
    @State private var finishing = false
    @FocusState private var naming: Bool

    var body: some View {
        WorldView(look: .egg("water"), eggs: Starter.allCases.map(\.rawValue)) { e in
            engine = e
            e.onEggPicked = { type in
                starter = Starter(rawValue: type) ?? .water
                Analytics.event("egg_picked", ["starter": type])
                withAnimation(Motion.slow) { stage = .health }
            }
            e.onHatched = { withAnimation(Motion.slow) { stage = .name } }
        }
        .overlay(alignment: .bottom) {
            Group {
                switch stage {
                case .health, .knock: EmptyView()
                case .hatching: if failed != nil { card { failedCard } }
                case .name: card { nameCard }
                case .pick: EmptyView()
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .overlay {
            if stage == .health || (stage == .hatching && failed == nil) {
                HungryHeart(filling: stage == .hatching, fed: fed) { begin(allowed: true) }
                    .offset(y: -96)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .animation(Motion.pop, value: stage)
        .animation(Motion.base, value: failed)
        .onChange(of: stage, initial: true) { _, s in Analytics.screen("onboarding/\(s)") }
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
                fed = true
                try? await Task.sleep(for: .milliseconds(500))
                withAnimation(Motion.base) { stage = .knock }
                engine?.eggReady(sheet: WorldView.sheetBase(look))
            } catch {
                engine?.eggWaiting()
                failed = AppModel.describe(error)
                Analytics.event("hatch_failed")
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
        Analytics.event("named", ["how": chosen.isEmpty ? "skipped" : suggestions.contains(chosen) ? "suggested" : "typed"])
        Task {
            if !chosen.isEmpty { await model.setPetName(chosen) }
            UserDefaults.standard.set("", forKey: FirstDay.key)  // the first day starts
            UserDefaults.standard.set(true, forKey: Unlocks.newbieKey)  // the first week opens a thing a day (docs/design/54)
            model.phase = .ready
        }
    }
}

/// Over the picked egg: an empty pixel heart (Ninja Adventure, CC0) that breathes until it's tapped, then fills a
/// quarter at a time while its first meal (the last month of Health data) is read. Tapping is the only way on: the
/// system's sheet that follows is where Health can be allowed or not.
private struct HungryHeart: View {
    let filling: Bool
    let fed: Bool
    let tap: () -> Void
    @State private var fill = 0
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let strip = UIImage(named: "onboard-heart")?.cgImage

    var body: some View {
        Button(action: tap) {
            Group {
                if let strip = Self.strip, let frame = strip.cropping(to: CGRect(x: fill * 16, y: 0, width: 16, height: 16)) {
                    Image(decorative: frame, scale: 0.25).interpolation(.none)
                } else {
                    Image(systemName: fill == 0 ? "heart" : "heart.fill").font(.system(size: 44, weight: .bold)).foregroundStyle(.pink)
                }
            }
            .scaleEffect(breathe && !filling ? 1.12 : 1)
            .shadow(color: .black.opacity(0.35), radius: 0, y: 3)
            .frame(width: 88, height: 88)
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .disabled(filling)
        .accessibilityLabel(Text("喂它"))
        .sensoryFeedback(.impact(weight: .light), trigger: fill)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { breathe = true }
        }
        .onChange(of: fed) { _, fed in if fed { withAnimation(Motion.pop) { fill = 4 } } }
        .task(id: filling) {
            guard filling else { fill = 0; return }
            // A quarter at a time, the last quarter waits for the hatch.
            for step in 1...3 {
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
                withAnimation(Motion.pop) { fill = step }
            }
        }
    }
}
