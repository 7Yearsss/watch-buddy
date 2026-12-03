import PulselingKit
import SwiftUI

/// 打 Boss on the wrist (design board 手表 · "Boss 蓄力"): turn the crown to wind up (a click per notch, a thump when
/// full), tap to fight. The server settles the fight (POST /v1/boss/fight) and the charge adds up to 6% damage; the
/// watch plays its three biggest moments, then the result. Sparks and confetti are Vortex.
struct WatchBossPage: View {
    let view: PetView
    /// A boss is waiting today. Otherwise the page opens on the last fight's result.
    var ready = true
    /// Demo recordings: wind up and fight by itself.
    var autoplay = false
    /// Screenshots: start wound up this far.
    var startCharge = 0.0
    /// Fights on the server with the charge and returns the game after it; nil if it didn't go through. Without it
    /// (demo) the fight already in `view` plays.
    var fight: ((Double) async -> PetView?)?

    enum Stage: Equatable { case charge, fight, result }
    @State private var stage = Stage.charge
    @State private var charge = 0.0
    @State private var beat = -1
    @State private var bossHit = 0
    @State private var petHit = 0
    @State private var petHP = 1.0
    @State private var bossHP = 1.0
    /// The game after the fight this page started (its replay is what plays).
    @State private var after: PetView?
    @State private var waiting = false
    @State private var failed = false
    @State private var failures = 0

    private var shown: PetView { after ?? view }

    var body: some View {
        ZStack {
            RadialGradient(colors: [tint.mix(with: .black, by: 0.3), Color(red: 0.1, green: 0.02, blue: 0.03)], center: .init(x: 0.5, y: 0.4), startRadius: 10, endRadius: 220)
                .ignoresSafeArea()
            switch stage {
            case .charge, .fight: arena
            case .result: result.transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .onAppear {
            charge = startCharge
            if !ready && !autoplay && after == nil { stage = .result }
            if autoplay { Task { await windUpAndFight() } }
        }
    }

    // MARK: Arena

    private var arena: some View {
        ZStack {
            if stage == .charge {
                ChargeArc().stroke(.white.opacity(0.15), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                ChargeArc().trim(from: 0, to: charge)
                    .stroke(Color(red: 1, green: 0.84, blue: 0.42), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .animation(.snappy, value: charge)
            }
            VStack(spacing: 0) {
                HStack {
                    Text(shown.lastBossName ?? String(localized: "Boss")).font(.footnote.weight(.heavy))
                    Spacer()
                }
                if stage == .fight { bar(bossHP, Color(red: 1, green: 0.48, blue: 0.42)).padding(.top, 3) }
                Spacer(minLength: 0)
                if stage == .charge {
                    // Didn't go through: the button shakes and shows no-signal for a moment, then it's 开打 again.
                    Button { Task { await start() } } label: {
                        if waiting {
                            ProgressView()
                        } else if failed {
                            Image(systemName: "wifi.exclamationmark").transition(.scale.combined(with: .opacity))
                        } else {
                            // The wind-up rides on the button: what you tap is what you've charged.
                            HStack(spacing: 6) {
                                Text("开打")
                                if charge > 0 {
                                    Text("+\(Int((charge * 6).rounded()))%")
                                        .monospacedDigit()
                                        .foregroundStyle(Color(red: 1, green: 0.84, blue: 0.42))
                                        .contentTransition(.numericText(value: charge))
                                }
                            }
                        }
                    }
                    .modifier(Recoil(trigger: failures))
                    .font(.headline.weight(.black))
                    .tint(Color(red: 0.96, green: 0.72, blue: 0.25))
                    .disabled(waiting)
                    .padding(.horizontal, 20)
                } else {
                    bar(petHP, Color(red: 0.24, green: 0.84, blue: 0.6))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)

            PetFigure(look: .wild(id: bossID, caught: true), size: 72)
                .scaleEffect(x: -1)
                .modifier(Recoil(trigger: bossHit))
                .overlay { HitSparks(trigger: bossHit).frame(width: 110, height: 110) }
                .position(x: 128, y: 70)
            PetFigure(look: pet, size: 68, action: petHit > 0 && beat >= 0 && !(beats[safe: beat]?.pet ?? true) ? .hit : .idle)
                .modifier(Recoil(trigger: petHit))
                .overlay { HitSparks(trigger: petHit, cool: true).frame(width: 100, height: 100) }
                .position(x: 54, y: stage == .charge ? 82 : 118)
            if let b = beats[safe: beat] {
                Text(b.label)
                    .font(.system(size: b.crit ? 26 : 20, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(b.crit ? Color(red: 1, green: 0.85, blue: 0.35) : .white)
                    .id(beat)
                    .transition(.asymmetric(insertion: .scale(scale: 0.5).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                    .position(x: b.pet ? 128 : 54, y: b.pet ? 34 : 82)
            }
        }
        .focusable(stage == .charge)
        .digitalCrownRotation($charge, from: 0, through: 1, by: 0.05, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .sensoryFeedback(.success, trigger: charge >= 1) { _, full in full }
        .sensoryFeedback(.impact(weight: .heavy), trigger: bossHit)
        .sound(.hit, trigger: bossHit)
        .sensoryFeedback(.impact(weight: .light), trigger: petHit)
        .sensoryFeedback(.error, trigger: failures)
    }

    private func bar(_ value: Double, _ color: Color) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(color).frame(width: g.size.width * value)
            }
        }
        .frame(height: 5)
        .animation(.snappy, value: value)
    }

    // MARK: Result

    @ViewBuilder
    private var result: some View {
        let won = shown.battle?.won ?? false
        ZStack {
            if won { ConfettiBurst() }
            VStack(spacing: 4) {
                PetFigure(look: pet, size: 84, action: won ? .happy : .sleepy)
                Text(won ? "赢了！" : "差一点！").font(.title3.weight(.black))
                if !won, let b = shown.battle {
                    let dealt = 1 - (b.log.last?.hp.last ?? 0) / max(1, b.maxHp.last ?? 1)
                    Text("打掉了 \(Int((dealt * 100).rounded()))%").font(.footnote.weight(.semibold)).opacity(0.75)
                }
                if shown.battle != nil {
                    Button("再看一遍") { Task { await play() } }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .padding(.top, 2)
                }
            }
        }
        .sensoryFeedback(won ? .success : .warning, trigger: stage)
    }

    // MARK: Playback

    private struct Moment {
        let pet: Bool
        let damage: Int
        let crit: Bool
        let dodged: Bool
        let hp: [Double]
        var label: String { dodged ? String(localized: "闪开了") : "-\(damage)" }
    }

    /// The pet's best hit, the boss's best hit and the last blow, in fight order.
    private var beats: [Moment] {
        guard let b = shown.battle else { return [] }
        let all = b.log.enumerated().map { i, e in
            (i, Moment(pet: e.side.rawValue == "pet", damage: Int(e.damage.rounded()), crit: e.crit, dodged: e.dodged, hp: e.hp))
        }
        let best = all.filter { $0.1.pet }.max { $0.1.damage < $1.1.damage }?.0
        let worst = all.filter { !$0.1.pet }.max { $0.1.damage < $1.1.damage }?.0
        let picks = Set([best, worst, all.last?.0].compactMap { $0 })
        return all.filter { picks.contains($0.0) }.map(\.1)
    }

    /// Fights on the server (live) and plays it; if the call fails, stays wound up and says so.
    private func start() async {
        if let fight {
            waiting = true
            let next = await fight(charge)
            waiting = false
            guard let next, next.battle != nil else {
                failures += 1
                withAnimation(.smooth) { failed = true }
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.smooth) { failed = false }
                return
            }
            failed = false
            after = next
        }
        await play()
    }

    /// The three moments, then the result.
    private func play() async {
        beat = -1
        petHP = 1
        bossHP = 1
        withAnimation(.smooth) { stage = .fight }
        try? await Task.sleep(for: .milliseconds(500))
        let maxHp = shown.battle?.maxHp ?? [1, 1]
        for (i, m) in beats.enumerated() {
            withAnimation(.spring(duration: 0.35, bounce: 0.3)) { beat = i }
            if !m.dodged { if m.pet { bossHit += 1 } else { petHit += 1 } }
            petHP = max(0, (m.hp.first ?? 0) / max(1, maxHp.first ?? 1))
            bossHP = max(0, (m.hp.last ?? 0) / max(1, maxHp.last ?? 1))
            try? await Task.sleep(for: .seconds(1.2))
        }
        withAnimation(.spring(duration: 0.5, bounce: 0.3)) { stage = .result }
    }

    private func windUpAndFight() async {
        try? await Task.sleep(for: .seconds(0.6))
        for _ in 0..<16 {
            charge = min(1, charge + 0.0625)
            try? await Task.sleep(for: .milliseconds(90))
        }
        try? await Task.sleep(for: .seconds(0.5))
        await start()
    }

    // MARK: Looks

    /// Today's boss before the fight (read through JSON: the generator renames its `type` field), the last one after.
    private var bossType: String {
        if after == nil, let p = view.bossPending, let data = try? JSONEncoder().encode(p),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let type = json["type"] as? String {
            return type
        }
        return shown.battle?.opponentType ?? "ground"
    }
    private var bossID: String { shown.roster.first { $0.element == bossType }?.id ?? "pebble" }
    private var tint: Color { Palette.type(bossType) }
    private var pet: PetFigure.Look { .init(shown.display) }
}

/// The charge meter: an arc hugging the right edge of the screen, filling from the bottom.
struct ChargeArc: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.maxX - 6, y: rect.maxY - 18))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - 6, y: rect.minY + 18), control: CGPoint(x: rect.maxX + 10, y: rect.midY))
        return p
    }
}

/// A short knock-back when hit.
struct Recoil: ViewModifier {
    let trigger: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, x in
            view.offset(x: x)
        } keyframes: { _ in
            KeyframeTrack {
                SpringKeyframe(7, duration: 0.06)
                SpringKeyframe(-5, duration: 0.08)
                SpringKeyframe(0, duration: 0.2, spring: .bouncy)
            }
        }
    }
}
