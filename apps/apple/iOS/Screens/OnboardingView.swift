import PulselingKit
import SwiftUI

/// First launch (docs/design/03 §首次打开): pick an egg → why it needs Health data → reading the last month → it hatches.
/// The Health sheet is the system's own; this page is what makes "Allow" an informed tap.
struct OnboardingView: View {
    @Bindable var model: AppModel
    enum Step: String { case egg, health, reading, hatch, name }

    @State private var step: Step
    @State private var starter: Starter = .water
    @State private var lines = 0
    @State private var failed: String?
    @State private var name = ""
    /// Bumped for each knock the egg gives while it's being read (and while the server is still hatching it).
    @State private var knock = 0
    /// What the person chose on the Health page, so "try again" retries the same way.
    @State private var allowed = true
    @State private var finishing = false
    @FocusState private var naming: Bool
    @Namespace private var eggSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel) {
        _model = Bindable(model)
        _step = State(initialValue: Step(rawValue: UserDefaults.standard.string(forKey: "onboardingStep") ?? "") ?? .egg)
    }

    var body: some View {
        VStack(spacing: 0) {
            dots.padding(.top, 12)
            Group {
                switch step {
                case .egg: eggStep
                case .health: healthStep
                case .reading: readingStep
                case .hatch:
                    HatchCeremony(egg: starter.rawValue, pet: hatchedLook, stars: model.view?.display.rarityStars ?? 1, size: 250) {
                        withAnimation(Motion.slow) { step = .name }
                    }
                case .name: nameStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
        }
        .background {
            ZStack {
                Palette.bg
                SkyMesh(type: starter.rawValue, hour: 12).opacity(step == .egg ? 0.55 : 0.25)
            }
            .ignoresSafeArea()
            .animation(.smooth(duration: 0.8), value: starter)
        }
        .animation(Motion.base, value: step)
        .task { if model.tour { await playTour() } }
    }

    /// Demo tour: the same state changes a person's taps would make, on a timer.
    private func playTour() async {
        let pause = { (s: Double) in try? await Task.sleep(for: .seconds(s)) }
        await pause(1.4)
        for s in [Starter.fire, .grass, .water] {
            withAnimation(Motion.pop) { starter = s }
            await pause(0.9)
        }
        await pause(0.4)
        step = .health
        await pause(2.6)
        begin(allowed: false)
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach([Step.egg, .health, .reading, .hatch, .name], id: \.self) { s in
                Capsule().fill(s == step ? Palette.ink : Palette.faint)
                    .frame(width: s == step ? 18 : 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: 1. Pick an egg

    private var eggStep: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 8)
            Text("选一颗蛋").font(.largeTitle.weight(.bold))
            HStack(spacing: 12) {
                ForEach(Starter.allCases, id: \.self) { s in eggChoice(s) }
            }
            .padding(.horizontal, 16)
            Spacer()
            Button { step = .health } label: { Text("下一步").frame(maxWidth: .infinity) }
                .primaryButton()
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
        }
    }

    private func eggChoice(_ s: Starter) -> some View {
        let on = starter == s
        return Button {
            withAnimation(Motion.pop) { starter = s }
        } label: {
            VStack(spacing: 8) {
                PetFigure(look: .egg(s.rawValue), size: 100)
                    .scaleEffect(on ? 1.1 : 1)
                    .phaseAnimator([0.0, -5.0]) { [reduceMotion] content, y in
                        content.offset(y: on && !reduceMotion ? y : 0)
                    } animation: { _ in .easeInOut(duration: 0.9) }
                Text(Self.typeName(s)).font(.headline)
                Image(systemName: Self.typeIcon(s)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(on ? Palette.type(s.rawValue) : Palette.muted)
                    .accessibilityLabel(Text(Self.typeHint(s)))
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Palette.card.opacity(0.85))
                        .shadow(color: Palette.type(s.rawValue).opacity(0.35), radius: 16, y: 6)
                        .matchedGeometryEffect(id: "selected", in: eggSpace)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(on ? Palette.type(s.rawValue) : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(PressScale())
        .accessibilityAddTraits(on ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: starter)
    }

    static func typeName(_ s: Starter) -> String {
        switch s {
        case .grass: String(localized: "草系")
        case .water: String(localized: "水系")
        case .fire: String(localized: "火系")
        }
    }

    /// What makes this egg grow faster, as one symbol: walking, sleep, workouts.
    static func typeIcon(_ s: Starter) -> String {
        switch s {
        case .grass: "figure.walk"
        case .water: "moon.zzz.fill"
        case .fire: "flame.fill"
        }
    }

    static func typeHint(_ s: Starter) -> String {
        switch s {
        case .grass: String(localized: "爱走路的会更快长大")
        case .water: String(localized: "睡得好的会更快长大")
        case .fire: String(localized: "爱运动的会更快长大")
        }
    }

    // MARK: 2. Why Health data

    private var healthStep: some View {
        VStack(spacing: 18) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("它靠你的健康数据长大").font(.largeTitle.weight(.bold))
                    // The idea as a picture: each kind of data, what it feeds, streaming into its egg.
                    FeedingEgg(starter: starter.rawValue)
                        .frame(maxWidth: .infinity)
                        .frame(height: 250)
                    Label("只读不写，原始记录不离开手机", systemImage: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity)
                }
                .padding(24)
            }
            VStack(spacing: 10) {
                Button { begin(allowed: true) } label: { Text("好，去授权").frame(maxWidth: .infinity) }
                    .primaryButton()
                Button { begin(allowed: false) } label: { Text("先不授权，直接孵化").frame(maxWidth: .infinity) }
                    .secondaryButton()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
    }

    // MARK: 3. Reading, then hatching

    private var readingStep: some View {
        VStack(spacing: 18) {
            Spacer()
            PetFigure(look: .egg(starter.rawValue), size: 140)
                .phaseAnimator([0.0, -4, 4, 0], trigger: knock) { [reduceMotion] content, angle in
                    content.rotationEffect(.degrees(reduceMotion ? 0 : angle), anchor: .bottom)
                } animation: { _ in .easeInOut(duration: 0.12) }
            VStack(spacing: 10) {
                ForEach(Array(readingLines.prefix(lines).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.title3).transition(.opacity.combined(with: .offset(y: 8)))
                }
            }
            .frame(minHeight: 140, alignment: .top)
            if let failed {
                VStack(spacing: 12) {
                    Text(failed).font(.subheadline).foregroundStyle(Palette.bad).multilineTextAlignment(.center)
                    Button("再试一次") { begin(allowed: allowed) }.secondaryButton()
                }
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
            Spacer()
        }
        .padding(24)
        .contentShape(.rect)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: knock)
        .sensoryFeedback(trigger: failed) { _, new in new == nil ? nil : .error }
        .task {
            if model.fixedScreen != nil { lines = readingLines.count }
        }
    }

    // MARK: 4. Its name

    /// Out of the egg: the pet hops in a burst of confetti; a name to type or one of three to tap (or none: then it's
    /// called by its stage name). Friends see the name.
    private var nameStep: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                ConfettiBurst()
                LivePet(look: hatchedLook, size: 170, mood: .happy, greet: true)
            }
            .frame(height: 220)
            TextField(model.view?.display.stageName ?? "", text: $name)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
                .focused($naming)
                .submitLabel(.done)
                .onSubmit(finish)
                .onChange(of: name) { _, new in if new.count > 12 { name = String(new.prefix(12)) } }
                .padding(.vertical, 10)
                .background(alignment: .bottom) {
                    Capsule().fill(naming ? Palette.accent : Palette.line).frame(height: 3).padding(.horizontal, 60)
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
            Spacer()
            Button(action: finish) {
                ZStack {
                    // Saving the name waits on the server: the tick turns into a spinner instead of doing nothing.
                    Image(systemName: "checkmark").font(.title2.weight(.bold)).opacity(finishing ? 0 : 1)
                    if finishing { ProgressView().tint(.white).transition(.opacity) }
                }
                .frame(maxWidth: .infinity)
            }
            .primaryButton()
            .accessibilityLabel(Text("好"))
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .sensoryFeedback(.selection, trigger: name) { [suggestions] _, new in suggestions.contains(new) }
        .sensoryFeedback(.success, trigger: finishing) { _, new in new }
    }

    private var hatchedLook: PetFigure.Look {
        if let d = model.view?.display { return .init(d) }
        return .pet(starter: starter.rawValue, stage: "baby", variant: nil, shiny: false)
    }

    /// Three names that fit the egg it came from.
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

    private var readingLines: [String] {
        [String(localized: "正在读过去一个月的数据……"), String(localized: "蛋里开始有动静了"), String(localized: "它要出来了！")]
    }

    private func begin(allowed: Bool) {
        self.allowed = allowed
        step = .reading
        withAnimation(Motion.base) {
            failed = nil
            lines = 0
        }
        let chosen = starter
        Task {
            let hatching = Task { try await model.hatch(chosen, healthAllowed: allowed) }
            // The lines play out while the server hatches; whichever takes longer decides when the pet appears.
            for i in 1...readingLines.count {
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(Motion.slow) { lines = i }
                knock += 1
            }
            // Health and the server can take a while longer: the egg keeps knocking so the wait never looks stuck.
            let knocking = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1.2))
                    if !Task.isCancelled { knock += 1 }
                }
            }
            let result = await hatching.result
            knocking.cancel()
            do {
                try result.get()
                withAnimation(Motion.slow) { step = .hatch }
                if model.tour {
                    try? await Task.sleep(for: .seconds(8))
                    name = suggestions.first ?? ""
                    try? await Task.sleep(for: .seconds(0.8))
                    finish()
                }
            } catch {
                withAnimation(Motion.base) { failed = AppModel.describe(error) }
            }
        }
    }
}

/// Activity, sleep and heart above the egg, each with what it feeds; little lights in the egg's colour stream from
/// each into it and the egg wobbles as they land. With Reduce Motion the lights and wobble stop; the picture stays.
private struct FeedingEgg: View {
    let starter: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let sources: [(icon: String, title: LocalizedStringKey, feeds: LocalizedStringKey)] = [
        ("figure.walk", "活动", "体力 · 攻击 · 速度"),
        ("moon.stars", "睡眠", "恢复 · 心情"),
        ("heart", "心脏", "状态"),
    ]
    /// Caption block above each icon, then the icon itself.
    private let captionHeight: CGFloat = 36
    private let icon: CGFloat = 40

    var body: some View {
        let tint = Palette.type(starter)
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let column = g.size.width / CGFloat(sources.count)
                let egg = CGPoint(x: g.size.width * 0.5, y: g.size.height - 62)
                let from = sources.indices.map { CGPoint(x: column * (CGFloat($0) + 0.5), y: captionHeight + 6 + icon / 2) }
                ZStack {
                    // Three lights per stream, each sliding along a gentle curve down into the egg (drawn under it).
                    ForEach(sources.indices, id: \.self) { i in
                        ForEach(0..<3, id: \.self) { k in
                            let p = (t * 0.5 + Double(k) / 3 + Double(i) * 0.17).truncatingRemainder(dividingBy: 1)
                            let start = CGPoint(x: from[i].x, y: from[i].y + icon / 2)
                            let mid = CGPoint(x: start.x * 0.75 + egg.x * 0.25, y: (start.y + egg.y) / 2)
                            let x = (1 - p) * (1 - p) * start.x + 2 * (1 - p) * p * mid.x + p * p * egg.x
                            let y = (1 - p) * (1 - p) * start.y + 2 * (1 - p) * p * mid.y + p * p * egg.y
                            Circle()
                                .fill(tint.opacity(1 - p * 0.6))
                                .frame(width: 7, height: 7)
                                .position(x: x, y: y)
                                .opacity(reduceMotion ? 0 : 1)
                        }
                    }
                    .accessibilityHidden(true)
                    ForEach(sources.indices, id: \.self) { i in
                        VStack(spacing: 6) {
                            Text(sources[i].feeds)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Palette.muted)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                                .frame(width: column - 6, height: captionHeight, alignment: .bottom)
                            Image(systemName: sources[i].icon)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(tint)
                                .frame(width: icon, height: icon)
                                .background(tint.opacity(0.14), in: .circle)
                        }
                        .position(x: from[i].x, y: (captionHeight + 6 + icon) / 2)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(sources[i].title))
                        .accessibilityValue(Text(sources[i].feeds))
                    }
                    PetFigure(look: .egg(starter), size: 110)
                        .rotationEffect(.degrees(reduceMotion ? 0 : sin(t * 6) * 3), anchor: .bottom)
                        .position(egg)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}
