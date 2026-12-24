import PulselingKit
import SwiftUI
import WatchKit

/// 打 Boss on the wrist (design board 手表 · "Boss 蓄力"): turn the crown to wind up (a click per notch, a thump when
/// full), tap to fight. The server settles the fight (POST /v1/boss/fight) and the charge adds up to 6% damage; the
/// watch plays its three biggest moments, then the result. Sparks and confetti are Vortex.
/// The wind-up builds: a glow swells behind the pet, the pet crouches, the arc burns brighter and every quarter taps
/// harder, a pulse when it's full. Tapping lets it go (a lunge and a ring of light); each hit lands with a flash and a
/// tap on the wrist (a gold one for a crit); the end has the boss toppled grey and the pet hopping, or the boss looming
/// and the pet slumped. Reduce Motion keeps the haptics and colours, drops the movement; Always On drops the light.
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
    /// Bumps when the wind-up is let go: the pet lunges, a ring of light flies off it.
    @State private var releases = 0
    /// Bumps on every landed hit: the screen flashes `flashTint`.
    @State private var flashes = 0
    @State private var flashTint = Color.white
    /// Bumps a beat after the result lands: the winner's hop.
    @State private var cheer = 0
    /// The result has settled: the boss has toppled (a win) or loomed (a loss), the pet slumped.
    @State private var settled = false
    /// The moves' effects in flight or blooming (the phone's strips, docs/design/51 W4), and who was just struck (true = the boss).
    @State private var effects: [WatchFx] = []
    @State private var fxSerial = 0
    @State private var struck: Bool? = nil

    struct WatchFx: Identifiable {
        let id: Int
        let sheet: FxSheet
        let from: CGPoint
        /// Where it flies to; nil: it blooms where it is.
        var to: CGPoint? = nil
        let height: CGFloat
        var duration = 0.25
    }

    private static let petSpot = CGPoint(x: 54, y: 118)
    private static let bossSpot = CGPoint(x: 128, y: 70)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    private static let gold = Color(red: 1, green: 0.84, blue: 0.42)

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
            if !ready && !autoplay && after == nil { stage = .result; settled = true }
            if autoplay { Task { await windUpAndFight() } }
        }
    }

    // MARK: Arena

    private var arena: some View {
        ZStack {
            if stage == .charge {
                ChargeArc().stroke(.white.opacity(0.15), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                ChargeArc().trim(from: 0, to: charge)
                    .stroke(Self.gold, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    // The arc burns hotter the further it's wound.
                    .shadow(color: Self.gold.opacity(dimmed ? 0 : 0.9), radius: 1 + charge * 6)
                    .animation(.snappy, value: charge)
                if !dimmed {
                    // The glow builds behind the pet with the charge; let go, it's drawn into the pet.
                    Circle()
                        .fill(RadialGradient(colors: [Self.gold.opacity(0.75), Self.gold.opacity(0)], center: .center, startRadius: 0, endRadius: 55))
                        .frame(width: 110, height: 110)
                        .scaleEffect(0.35 + charge * 0.75)
                        .opacity(charge)
                        .blendMode(.plusLighter)
                        .animation(.smooth(duration: 0.25), value: charge)
                        .allowsHitTesting(false)
                        .position(x: 54, y: 82)
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                }
                if charge >= 1, !reduceMotion, !dimmed {
                    // Full: rings keep pulsing off the pet until it's let go.
                    Circle().stroke(Self.gold.opacity(0.8), lineWidth: 2)
                        .frame(width: 80, height: 80)
                        .phaseAnimator([0.0, 1.0]) { view, p in
                            view.scaleEffect(0.85 + p * 0.45).opacity((1 - p) * 0.9)
                        } animation: { p in p == 1 ? Animation.easeOut(duration: 0.9) : Animation.linear(duration: 0.05) }
                        .allowsHitTesting(false)
                        .position(x: 54, y: 82)
                        .transition(.opacity)
                }
            }
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Text((after == nil ? view.bossNames?.additionalProperties[bossType] : nil) ?? shown.lastBossName ?? String(localized: "Boss")).font(.footnote.weight(.heavy))
                        .lineLimit(1)
                    // its level against yours: green when you're level with it or past it, red below (docs/design/51 W3)
                    if stage == .charge, let lv = view.prep?.level {
                        Text(verbatim: "Lv \(lv)")
                            .font(.caption2.weight(.heavy).monospacedDigit())
                            .foregroundStyle((view.display.level?.value ?? 0) >= lv ? Color(red: 0.4, green: 0.9, blue: 0.6) : Color(red: 1, green: 0.48, blue: 0.42))
                            .transition(.opacity)
                    }
                    Spacer()
                }
                if stage == .charge, shown.weakness.blocks > 0 {
                    // The week's weakness: the habit, its gauge, what it adds (docs/design/32).
                    WeaknessStrip(echo: shown.weakness.echo, blocks: shown.weakness.blocks, bonus: shown.weakness.bonus)
                        .frame(maxWidth: 118, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                        .transition(.opacity)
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
                                        .foregroundStyle(Self.gold)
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
                .modifier(Recoil(trigger: reduceMotion ? 0 : bossHit))
                .brightness(struck == true ? 0.85 : 0)
                .overlay { HitSparks(trigger: bossHit).frame(width: 110, height: 110) }
                .position(x: 128, y: 70)
            // The release: a ring of light flies off the pet, bigger than the pet.
            Circle().stroke(Self.gold, lineWidth: 3)
                .frame(width: 60, height: 60)
                .keyframeAnimator(initialValue: Wave(), trigger: reduceMotion || dimmed ? 0 : releases) { view, w in
                    view.scaleEffect(w.scale).opacity(w.opacity)
                } keyframes: { _ in
                    KeyframeTrack(\.scale) {
                        LinearKeyframe(0.5, duration: 0.01)
                        CubicKeyframe(2.6, duration: 0.5)
                    }
                    KeyframeTrack(\.opacity) {
                        LinearKeyframe(1, duration: 0.01)
                        CubicKeyframe(0, duration: 0.5)
                    }
                }
                .allowsHitTesting(false)
                .position(x: 54, y: stage == .charge ? 82 : 118)
            PetFigure(look: pet, size: 68, action: petAction)
                .modifier(Recoil(trigger: reduceMotion ? 0 : petHit))
                .brightness(struck == false ? 0.85 : 0)
                // Let go: a step back, then a lunge at the boss.
                .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : releases) { view, x in
                    view.offset(x: x)
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(-6, duration: 0.1)
                        CubicKeyframe(26, duration: 0.1)
                        SpringKeyframe(0, duration: 0.45, spring: .bouncy)
                    }
                }
                // Winding up: the pet crouches into it, a little bigger the more it's charged.
                .scaleEffect(stage == .charge && !reduceMotion ? 1 + charge * 0.12 : 1, anchor: .bottom)
                .animation(.snappy, value: charge)
                .overlay { HitSparks(trigger: petHit, cool: true).frame(width: 100, height: 100) }
                .position(x: 54, y: stage == .charge ? 82 : 118)
            if !dimmed {
                ForEach(effects) { f in
                    if let to = f.to {
                        FxFlight(sheet: f.sheet, height: f.height, from: f.from, to: to, arc: 18, duration: f.duration)
                    } else {
                        FxStrip(sheet: f.sheet, height: f.height).position(f.from)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            if let b = beats[safe: beat] {
                Text(b.label)
                    .font(.system(size: b.crit ? 26 : 20, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(b.crit ? Color(red: 1, green: 0.85, blue: 0.35) : .white)
                    .id(beat)
                    .transition(.asymmetric(insertion: .scale(scale: 0.5).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                    .position(x: b.targetPet ? 54 : 128, y: b.targetPet ? 82 : 34)
            }
            // A hit lands: the whole screen flashes for an instant (gold on a crit, cold when the pet is hit).
            flashTint
                .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion || dimmed ? 0 : flashes) { view, o in
                    view.opacity(o)
                } keyframes: { _ in
                    KeyframeTrack {
                        LinearKeyframe(0.4, duration: 0.04)
                        CubicKeyframe(0, duration: 0.3)
                    }
                }
                .blendMode(.plusLighter)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .focusable(stage == .charge)
        .digitalCrownRotation($charge, from: 0, through: 1, by: 0.05, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        // Every quarter of the wind-up taps harder than the last, the full charge hardest.
        .onChange(of: charge) { old, new in
            // (Not the jump to a screenshot's starting charge.)
            guard stage == .charge, new > old, !(old == 0 && new == startCharge) else { return }
            let was = Int(old * 4 + 0.001), now = Int(new * 4 + 0.001)
            guard now > was else { return }
            WKInterfaceDevice.current().play(now >= 4 ? .success : now >= 2 ? .directionUp : .click)
        }
        .sound(.hit, trigger: bossHit)
        .sensoryFeedback(.error, trigger: failures)
    }

    /// Winding up the pet stands ready; in the fight it attacks on its own beats and flinches on the boss's.
    private var petAction: PetFigure.Action {
        guard stage == .fight, let b = beats[safe: beat] else { return .idle }
        if b.support { return b.pet ? .happy : .idle }
        if b.pet { return .attack }
        return b.dodged ? .idle : .hit
    }

    /// The release ring: how big and how visible.
    private struct Wave {
        var scale = 0.5
        var opacity = 0.0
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
        let fallen = won && settled
        let loomed = !won && settled
        ZStack {
            if won && !dimmed { ConfettiBurst() }
            VStack(spacing: 4) {
                ZStack(alignment: .bottom) {
                    // The boss: toppled over and grey when beaten, looming a little larger when it won.
                    PetFigure(look: .wild(id: bossID, caught: true), size: 46)
                        .scaleEffect(x: -1)
                        .saturation(fallen ? 0 : 1)
                        .opacity(fallen ? 0.4 : 0.85)
                        .rotationEffect(.degrees(fallen && !reduceMotion ? 70 : 0), anchor: .bottom)
                        .scaleEffect(loomed && !reduceMotion ? 1.15 : 1, anchor: .bottom)
                        .offset(x: 40)
                    // The pet: two hops on a win; slumped on a loss.
                    PetFigure(look: pet, size: 84, action: won ? .happy : .sleepy)
                        .keyframeAnimator(initialValue: 0.0, trigger: won && !reduceMotion ? cheer : 0) { view, y in
                            view.offset(y: y)
                        } keyframes: { _ in
                            KeyframeTrack {
                                CubicKeyframe(-20, duration: 0.18)
                                SpringKeyframe(0, duration: 0.26)
                                CubicKeyframe(-10, duration: 0.14)
                                SpringKeyframe(0, duration: 0.3, spring: .bouncy)
                            }
                        }
                        .scaleEffect(x: 1, y: loomed && !reduceMotion ? 0.9 : 1, anchor: .bottom)
                        .rotationEffect(.degrees(loomed && !reduceMotion ? -6 : 0), anchor: .bottom)
                        .offset(x: -14)
                }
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
    }

    // MARK: Playback

    private struct Moment {
        let pet: Bool
        let damage: Int
        let crit: Bool
        let dodged: Bool
        let hp: [Double]
        let skill: String
        let heal: Int
        var support: Bool { !dodged && damage == 0 }
        var targetPet: Bool { support ? pet : !pet }
        var label: String {
            if dodged { return String(localized: "闪开了") }
            if heal > 0 && support { return "+\(heal)" }
            return support ? String(localized: "防守") : "-\(damage)"
        }
    }

    /// The pet's best hit, the boss's best hit and the last blow, in fight order.
    private var beats: [Moment] {
        guard let b = shown.battle else { return [] }
        let all = b.log.enumerated().map { i, e in
            (i, Moment(pet: e.side.rawValue == "pet", damage: Int(e.damage.rounded()), crit: e.crit, dodged: e.dodged, hp: e.hp, skill: e.skill, heal: Int(e.heal.rounded())))
        }
        let best = all.filter { $0.1.pet }.max { $0.1.damage < $1.1.damage }?.0
        let worst = all.filter { !$0.1.pet }.max { $0.1.damage < $1.1.damage }?.0
        let picks = Set([best, worst, all.last?.0].compactMap { $0 })
        return all.filter { picks.contains($0.0) }.map(\.1)
    }

    /// Fights on the server (live) and plays it; if the call fails, stays wound up and says so.
    private func start() async {
        // Let go: the lunge and the ring play at once, a harder tap when it was fully wound.
        releases += 1
        WKInterfaceDevice.current().play(charge >= 1 ? .notification : .start)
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
        settled = false
        withAnimation(.smooth) { stage = .fight }
        try? await Task.sleep(for: .milliseconds(500))
        let maxHp = shown.battle?.maxHp ?? [1, 1]
        for (i, m) in beats.enumerated() {
            guard !Task.isCancelled else { return }
            effects.removeAll()
            // the move's own effect: a shot flies first (or drops), and the hit waits for it
            let move = MoveFx.of(m.skill)
            let from = m.pet ? Self.petSpot : Self.bossSpot, at = m.targetPet ? Self.petSpot : Self.bossSpot
            if let shot = move.shot, move.way == .shoot || move.way == .drop, !reduceMotion {
                addEffect(.init(id: 0, sheet: shot, from: move.way == .drop ? CGPoint(x: at.x, y: -20) : from, to: at, height: 26))
                try? await Task.sleep(for: .milliseconds(250))
            }
            guard !Task.isCancelled else { return }
            if let bloom = move.hit, !m.dodged {
                addEffect(.init(id: 0, sheet: bloom, from: at, height: move.big ? 72 : 58))
            }
            struck = m.dodged || m.support ? nil : m.pet
            withAnimation(.spring(duration: 0.35, bounce: 0.3)) { beat = i }
            if m.dodged || m.support {
                WKInterfaceDevice.current().play(.click)
            } else if m.pet {
                bossHit += 1
                flashTint = m.crit ? Self.gold : .white
                flashes += 1
                WKInterfaceDevice.current().play(m.crit ? .notification : .directionUp)
            } else {
                petHit += 1
                flashTint = Color(red: 0.55, green: 0.8, blue: 1)
                flashes += 1
                WKInterfaceDevice.current().play(.directionDown)
            }
            petHP = max(0, (m.hp.first ?? 0) / max(1, maxHp.first ?? 1))
            bossHP = max(0, (m.hp.last ?? 0) / max(1, maxHp.last ?? 1))
            try? await Task.sleep(for: .milliseconds(70))
            struck = nil
            try? await Task.sleep(for: .seconds(1.1))
        }
        guard !Task.isCancelled else { return }
        effects.removeAll()
        let won = shown.battle?.won ?? false
        withAnimation(.spring(duration: 0.5, bounce: 0.3)) { stage = .result }
        WKInterfaceDevice.current().play(won ? .success : .directionDown)
        if won { Sound.win.play() }
        // A beat later the ending settles: the boss topples (or looms), the pet hops (or slumps).
        try? await Task.sleep(for: .milliseconds(280))
        cheer += 1
        withAnimation(.spring(duration: 0.6, bounce: won ? 0.3 : 0.05)) { settled = true }
    }

    private func addEffect(_ f: WatchFx) {
        fxSerial += 1
        effects.append(WatchFx(id: fxSerial, sheet: f.sheet, from: f.from, to: f.to, height: f.height, duration: f.duration))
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
    private var bossID: String { "boss-\(bossType)" }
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
