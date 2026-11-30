import PulselingKit
import SwiftUI

/// First launch (docs/design/03 §首次打开): pick an egg → why it needs Health data → reading the last month → it hatches.
/// The Health sheet is the system's own; this page is what makes "Allow" an informed tap.
struct OnboardingView: View {
    @Bindable var model: AppModel
    enum Step: String { case egg, health, reading }

    @State private var step: Step
    @State private var starter: Starter = .water
    @State private var lines = 0
    @State private var failed: String?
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
            ForEach([Step.egg, .health, .reading], id: \.self) { s in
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
            VStack(spacing: 8) {
                Text("选一颗蛋").font(.largeTitle.weight(.bold))
                Text("它会读你过去一个月的健康数据，当场孵化。以后你怎么生活，它就怎么长大。")
                    .multilineTextAlignment(.center).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 24)
            HStack(spacing: 12) {
                ForEach(Starter.allCases, id: \.self) { s in eggChoice(s) }
            }
            .padding(.horizontal, 16)
            Text("三种蛋最终都能进化成任何形态，只是起点不同。").font(.footnote).foregroundStyle(Palette.muted)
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
                PetFigure(look: .egg(s.rawValue), size: 84)
                    .scaleEffect(on ? 1.1 : 1)
                    .phaseAnimator([0.0, -5.0]) { [reduceMotion] content, y in
                        content.offset(y: on && !reduceMotion ? y : 0)
                    } animation: { _ in .easeInOut(duration: 0.9) }
                Text(Self.typeName(s)).font(.headline)
                Text(Self.typeHint(s)).font(.caption).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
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
                    VStack(alignment: .leading, spacing: 14) {
                        why("figure.walk", "活动", "步数、站立、运动时长 → 决定它的体力、攻击、速度")
                        why("moon.stars", "睡眠", "睡多久、几点睡、深睡 → 决定它的恢复力和心情")
                        why("heart", "心脏", "静息心率、心率变异性 → 只用来判断你的状态")
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 8) {
                        Label("只读取，不写入你的健康数据", systemImage: "checkmark")
                        Label("每天只上传一行算好的汇总，原始记录留在手机上，不上传位置", systemImage: "checkmark")
                        Label("永远跟你自己比，不跟别人比", systemImage: "checkmark")
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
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

    private func why(_ icon: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(Palette.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Palette.muted)
            }
        }
    }

    // MARK: 3. Reading, then hatching

    private var readingStep: some View {
        VStack(spacing: 18) {
            Spacer()
            PetFigure(look: .egg(starter.rawValue), size: 140)
                .phaseAnimator([0.0, -4, 4, 0], trigger: lines) { [reduceMotion] content, angle in
                    content.rotationEffect(.degrees(reduceMotion ? 0 : angle), anchor: .bottom)
                } animation: { _ in .easeInOut(duration: 0.12) }
            VStack(spacing: 10) {
                ForEach(Array(readingLines.prefix(lines).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.title3).transition(.opacity.combined(with: .offset(y: 8)))
                }
            }
            .frame(minHeight: 140, alignment: .top)
            if let failed {
                Text(failed).font(.subheadline).foregroundStyle(Palette.bad)
                Button("再试一次") { begin(allowed: true) }.secondaryButton()
            }
            Spacer()
        }
        .padding(24)
        .contentShape(.rect)
        .task {
            if model.fixedScreen != nil { lines = readingLines.count }
        }
    }

    private var readingLines: [String] {
        [String(localized: "正在读过去一个月的数据……"), String(localized: "蛋里开始有动静了"), String(localized: "它要出来了！")]
    }

    private func begin(allowed: Bool) {
        step = .reading
        failed = nil
        lines = 0
        let chosen = starter
        Task {
            let hatching = Task { try await model.hatch(chosen, healthAllowed: allowed) }
            // The lines play out while the server hatches; whichever takes longer decides when the pet appears.
            for i in 1...readingLines.count {
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(Motion.slow) { lines = i }
            }
            do {
                try await hatching.value
                model.phase = .ready
            } catch {
                failed = AppModel.describe(error)
            }
        }
    }
}
