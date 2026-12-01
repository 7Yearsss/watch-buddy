import Pow
import PulselingKit
import SwiftUI

/// The weekly boss (design board "对战"): get ready, then watch the fight the server already settled, turn by turn,
/// then the result. Effects come from Pow (shake, rising damage numbers, pop and poof transitions, shine) and Vortex
/// (sparks, confetti, fireworks); the screen only decides when each one fires.
struct BattleScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    let close: () -> Void

    enum Stage: Equatable { case prep, fight, result }
    @State private var stage: Stage

    init(model: AppModel, view: PetView, close: @escaping () -> Void) {
        self.model = model
        self.view = view
        self.close = close
        let fixed = model.fixedScreen
        _stage = State(initialValue: fixed == "battle-result" ? .result : fixed == "battle" || view.bossPending == nil ? .fight : .prep)
    }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            switch stage {
            case .prep:
                BattlePrep(model: model, view: view, boss: boss, close: close) {
                    withAnimation(Motion.base) { stage = .fight }
                }
                .transition(.opacity)
            case .fight:
                if let replay = view.battle {
                    BattleReplayView(replay: replay, display: view.display, foe: .wild(id: boss.id, caught: true), startAt: model.fixedScreen == "battle" ? 7 : nil, close: close) {
                        withAnimation(Motion.base) { stage = .result }
                    }
                    .transition(.opacity)
                }
            case .result:
                if let replay = view.battle {
                    BattleResult(replay: replay, display: view.display, foe: .wild(id: boss.id, caught: true), replayAgain: {
                        withAnimation(Motion.base) { stage = .fight }
                    }, close: close, share: view)
                    .transition(.opacity)
                }
            }
        }
        .statusBarHidden()
    }

    /// The boss is drawn as the wild species of its type, bigger and darker.
    private var boss: (id: String, type: String) {
        let type = Self.pendingType(view) ?? view.battle?.opponentType ?? "ground"
        let id = view.roster.first { $0.element == type }?.id ?? "pebble"
        return (id, type)
    }

    /// This week's boss type. Read through JSON: the generator renames a field called `type`.
    static func pendingType(_ view: PetView) -> String? {
        guard let p = view.bossPending, let data = try? JSONEncoder().encode(p),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["type"] as? String
    }

    private var background: some View {
        let tint = Palette.type(boss.type)
        return RadialGradient(
            colors: [tint.mix(with: .black, by: 0.35), tint.mix(with: Color(red: 0.07, green: 0.03, blue: 0.08), by: 0.75), Color(red: 0.05, green: 0.02, blue: 0.05)],
            center: .init(x: 0.5, y: 0.3), startRadius: 20, endRadius: 640
        )
    }
}

// MARK: - Before the fight

private struct BattlePrep: View {
    @Bindable var model: AppModel
    let view: PetView
    let boss: (id: String, type: String)
    let close: () -> Void
    let start: () -> Void
    @State private var picking = UserDefaults.standard.string(forKey: "screen") == "battle-skills"

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CloseButton(action: close)
                Spacer()
            }
            .padding(.horizontal, 16)

            VStack(spacing: 8) {
                Text(bossName).font(.system(size: 30, weight: .black, design: .rounded))
                if let matchup {
                    Text(matchup.text)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(matchup.good ? Color(red: 0.62, green: 0.94, blue: 0.77) : Color(red: 1, green: 0.7, blue: 0.62))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .glassCapsule()
                }
            }
            .padding(.top, 12)

            PetFigure(look: .wild(id: boss.id, caught: true), size: 200)
                .scaleEffect(x: -1)
                .conditionalEffect(.repeat(.glow(color: Palette.type(boss.type), radius: 40), every: 2.2), condition: true)
                .padding(.vertical, 18)

            HStack(alignment: .bottom, spacing: 12) {
                PetFigure(look: .init(view.display), size: 120)
                VStack(alignment: .leading, spacing: 4) {
                    Text(view.display.stageName).font(.headline.weight(.heavy))
                    Text(statsLine).font(.footnote.weight(.semibold)).opacity(0.75)
                }
                .padding(.bottom, 14)
                Spacer()
            }
            .padding(.horizontal, 24)

            Spacer(minLength: 12)

            VStack(spacing: 10) {
                // The four skills it brings; tap to change them (only worth it once it knows more than four).
                Button { picking = true } label: {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(view.loadout, id: \.self) { skill in
                            Text(view.skillNames.additionalProperties[skill] ?? skill)
                                .font(.subheadline.weight(.heavy))
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .glassCapsule()
                                .overlay(alignment: .topTrailing) {
                                    if view.ownTypeSkills.contains(skill) {
                                        Circle().fill(Palette.type(view.display.starter.rawValue)).frame(width: 7, height: 7).offset(x: -6, y: 6)
                                    }
                                }
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.pop, value: view.loadout)
                }
                .buttonStyle(.plain)
                .disabled(view.knownSkills.count <= 4)
                .accessibilityLabel(Text("招式：\(view.loadout.map { view.skillNames.additionalProperties[$0] ?? $0 }.joined(separator: "、"))"))
                .accessibilityHint(Text("换招式"))
                TacticPicker(model: model, view: view)
            }
            .padding(.horizontal, 16)

            Button(action: fight) {
                Label("开打", systemImage: "bolt.fill")
                    .font(.title3.weight(.black))
                    .frame(maxWidth: .infinity)
            }
            .primaryButton()
            .tint(Color(red: 0.96, green: 0.72, blue: 0.25))
            .disabled(model.busy == "boss")
            .changeEffect(.shine(duration: 1.2), value: model.busy == nil, isEnabled: model.busy == nil)
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .sheet(isPresented: $picking) {
            SkillPicker(view: view) { skills in
                Task { await model.setLoadout(skills) }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var bossName: String {
        view.lastBossName.flatMap { view.battle?.opponentType == boss.type ? $0 : nil }
            ?? String(localized: "\(view.roster.first { $0.element == boss.type }?.typeName ?? "")系 Boss")
    }

    private var statsLine: String {
        view.display.stats.prefix(3).map { "\($0.name) \($0.value)" }.joined(separator: " · ")
    }

    private var matchup: (text: String, good: Bool)? {
        guard let m = view.battle?.matchup.rawValue, view.battle?.opponentType == boss.type else { return nil }
        switch m {
        case "petAdvantage": return (String(localized: "属性占优"), true)
        case "bossAdvantage": return (String(localized: "属性被克制"), false)
        default: return nil
        }
    }

    private func fight() {
        Task {
            await model.fightBoss()
            if model.error == nil { start() }
        }
    }
}

/// Pick the four skills to bring. Tap to add or take one out; a full hand swaps out the oldest pick. The server's rule
/// (four different skills, at least two of the pet's own type) is shown by the UI, no words: four slots fill up, and
/// while fewer than two own-type skills are in, those chips glow in the pet's colour and 好 stays off.
private struct SkillPicker: View {
    let view: PetView
    let save: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: [String]

    init(view: PetView, save: @escaping ([String]) -> Void) {
        self.view = view
        self.save = save
        _chosen = State(initialValue: view.loadout)
    }

    private var own: Int { chosen.filter { view.ownTypeSkills.contains($0) }.count }
    private var valid: Bool { chosen.count == 4 && own >= 2 }
    private var tint: Color { Palette.type(view.display.starter.rawValue) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    slots
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(view.knownSkills, id: \.self) { skill in
                            chip(skill)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("换招式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("好") {
                        if chosen != view.loadout { save(chosen) }
                        dismiss()
                    }
                    .disabled(!valid)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }

    /// The hand: four slots, filled in the order picked; an empty one is a dashed outline.
    private var slots: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                ZStack {
                    if let skill = chosen[safe: i] {
                        HStack(spacing: 5) {
                            if view.ownTypeSkills.contains(skill) { Circle().fill(.white).frame(width: 6, height: 6) }
                            Text(view.skillNames.additionalProperties[skill] ?? skill)
                                .font(.subheadline.weight(.heavy))
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(tint.gradient, in: .rect(cornerRadius: 14))
                        .id(skill)
                        .transition(.movingParts.pop(tint))
                    } else {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                }
            }
        }
        .animation(Motion.pop, value: chosen)
    }

    private func chip(_ skill: String) -> some View {
        let on = chosen.contains(skill)
        let mine = view.ownTypeSkills.contains(skill)
        // Still short of two own-type skills: the ones that would help glow.
        let wanted = mine && !on && own < 2
        return Button {
            withAnimation(Motion.pop) {
                if let i = chosen.firstIndex(of: skill) {
                    chosen.remove(at: i)
                } else {
                    if chosen.count == 4 { chosen.removeFirst() }
                    chosen.append(skill)
                }
            }
        } label: {
            HStack(spacing: 6) {
                if mine { Circle().fill(tint).frame(width: 8, height: 8) }
                Text(view.skillNames.additionalProperties[skill] ?? skill)
                    .font(.subheadline.weight(.heavy))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(on ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.quaternary), in: .capsule)
            .scaleEffect(on ? 1 : 0.97)
            .conditionalEffect(.repeat(.glow(color: tint, radius: 14), every: 1.6), condition: wanted)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(mine ? Text("本属性") : Text(""))
    }
}

/// Aggressive / balanced / cautious as one glass segmented control.
private struct TacticPicker: View {
    @Bindable var model: AppModel
    let view: PetView
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            ForEach(["aggressive", "balanced", "cautious"], id: \.self) { tactic in
                let on = view.tactic == tactic
                Button {
                    Task { await model.setTactic(tactic) }
                } label: {
                    Text(view.tacticNames.additionalProperties[tactic] ?? tactic)
                        .font(.subheadline.weight(.heavy))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(on ? Color.black.opacity(0.85) : .white.opacity(0.75))
                        .background {
                            if on { Capsule().fill(.white.opacity(0.92)).matchedGeometryEffect(id: "on", in: space) }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .glassCapsule()
        .animation(Motion.pop, value: view.tactic)
        .sensoryFeedback(.selection, trigger: view.tactic)
    }
}

// MARK: - The fight

struct Beat: Equatable {
    let pet: Bool
    let skillName: String
    let kind: String
    let damage: Int
    let heal: Int
    let dodged: Bool
    let crit: Bool
    let effectiveness: Double
    let hp: [Double]
}

struct BattleReplayView: View {
    let replay: BattleReplay
    let display: PetDisplay
    /// Who it fights: a wild species (the boss) or a friend's pet.
    let foe: PetFigure.Look
    /// Screenshots: stop on this beat instead of playing.
    let startAt: Int?
    let close: () -> Void
    let finished: () -> Void

    @State private var index = -1
    @State private var fast = false
    @State private var lunge: Bool? = nil
    @State private var petHit = 0
    @State private var bossHit = 0
    @State private var petFloat = 0
    @State private var bossFloat = 0
    @State private var petHP: Double = 1
    @State private var bossHP: Double = 1
    @State private var petLag: Double = 1
    @State private var bossLag: Double = 1
    @State private var bossDown = false
    @State private var player: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var beats: [Beat] {
        replay.log.map {
            Beat(pet: $0.side.rawValue == "pet", skillName: $0.skillName, kind: $0.kind, damage: Int($0.damage.rounded()),
                 heal: Int($0.heal.rounded()), dodged: $0.dodged, crit: $0.crit, effectiveness: $0.effectiveness, hp: $0.hp)
        }
    }

    private var current: Beat? { index >= 0 && index < beats.count ? beats[index] : nil }

    /// The pet flinches while the boss's hit lands.
    private var petWasHit: Bool {
        guard let b = current else { return false }
        return !b.pet && b.damage > 0 && lunge == nil
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // The boss, top right, facing the pet.
                fighter(boss: true)
                    .position(x: geo.size.width * 0.68, y: geo.size.height * 0.3)
                hpCard(name: replay.opponentName, value: bossHP, lag: bossLag, max: replay.maxHp.last ?? 1, color: Color(red: 1, green: 0.48, blue: 0.42))
                    .position(x: geo.size.width * 0.3, y: geo.size.height * 0.15)

                banner
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.5)

                // The pet, bottom left.
                fighter(boss: false)
                    .position(x: geo.size.width * 0.3, y: geo.size.height * 0.66)
                hpCard(name: display.stageName, value: petHP, lag: petLag, max: replay.maxHp.first ?? 1, color: Color(red: 0.24, green: 0.84, blue: 0.6))
                    .position(x: geo.size.width * 0.7, y: geo.size.height * 0.77)
            }
        }
        .overlay(alignment: .top) { topBar }
        .overlay(alignment: .bottom) { logLine }
        .foregroundStyle(.white)
        .onAppear(perform: play)
        .onDisappear { player?.cancel() }
        .sensoryFeedback(.impact(weight: .heavy), trigger: bossHit)
        .sensoryFeedback(.impact(weight: .medium), trigger: petHit)
    }

    // MARK: Pieces

    @ViewBuilder
    private func fighter(boss: Bool) -> some View {
        let attacking = lunge == !boss
        let hitCount = boss ? bossHit : petHit
        let floatCount = boss ? bossFloat : petFloat
        let figure = boss
            ? AnyView(PetFigure(look: foe, size: 170).scaleEffect(x: -1))
            : AnyView(PetFigure(look: .init(display), size: 160, action: attacking ? .attack : petWasHit ? .hit : .idle))
        ZStack {
            Ellipse().fill(.black.opacity(0.28)).frame(width: 150, height: 22).offset(y: 80).blur(radius: 2)
            if !(boss && bossDown) {
                figure
                    .offset(x: attacking ? (boss ? -70 : 70) : 0, y: attacking ? (boss ? 50 : -50) : 0)
                    .scaleEffect(attacking ? 1.06 : 1)
                    .animation(.spring(duration: fast ? 0.18 : 0.3, bounce: 0.25), value: lunge)
                    .changeEffect(.shake(rate: .fast), value: hitCount, isEnabled: !reduceMotion)
                    .changeEffect(.rise(origin: .top) { floatText(boss: boss) }, value: floatCount)
                    .transition(.movingParts.poof)
            }
            HitSparks(trigger: hitCount, cool: !boss)
                .frame(width: 220, height: 220)
        }
        .frame(width: 200, height: 200)
    }

    /// The number that rises from whoever was hit (or healed): -38, MISS, +12.
    @ViewBuilder
    private func floatText(boss: Bool) -> some View {
        if let b = current {
            if b.dodged {
                Text("闪开了").font(.headline.weight(.black)).foregroundStyle(.white)
            } else if b.heal > 0, b.pet != boss {
                Text("+\(b.heal)").font(.system(size: 30, weight: .black, design: .rounded)).foregroundStyle(Color(red: 0.55, green: 1, blue: 0.7))
            } else {
                Text("-\(b.damage)")
                    .font(.system(size: b.crit ? 44 : 34, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(b.crit ? Color(red: 1, green: 0.85, blue: 0.35) : .white)
                    .shadow(color: .black.opacity(0.35), radius: 0, y: 3)
            }
        }
    }

    private func hpCard(name: String, value: Double, lag: Double, max: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.footnote.weight(.heavy)).lineLimit(1)
                Spacer()
                Text("\(Int((value * max).rounded()))/\(Int(max))").font(.caption.weight(.bold).monospacedDigit()).opacity(0.75)
                    .contentTransition(.numericText(value: value))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(.white.opacity(0.55)).frame(width: g.size.width * lag)
                    Capsule().fill(color).frame(width: g.size.width * value)
                }
            }
            .frame(height: 8)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(width: 180)
        .background(.ultraThinMaterial.opacity(0.6), in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.22)))
    }

    @ViewBuilder
    private var banner: some View {
        if let b = current {
            VStack(spacing: 6) {
                Text(b.skillName + "！").font(.system(size: b.kind == "ultimate" ? 34 : 26, weight: .black, design: .rounded))
                if b.effectiveness > 1.2, b.damage > 0 {
                    Tag(text: String(localized: "效果拔群"), color: Color(red: 0.62, green: 0.94, blue: 0.77))
                } else if b.effectiveness < 0.8, b.damage > 0 {
                    Tag(text: String(localized: "效果一般"), color: .white.opacity(0.7))
                }
                if b.crit { Tag(text: String(localized: "暴击"), color: Color(red: 1, green: 0.85, blue: 0.35)) }
            }
            .id(index)
            // A quick scale-in, not Pow's pop: its burst is sized to the banner and filled the stage with a disc.
            .transition(.asymmetric(insertion: .scale(scale: 0.7).combined(with: .opacity), removal: .opacity))
            .changeEffect(.shine(duration: 0.9), value: index, isEnabled: b.kind == "ultimate")
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            CloseButton(action: close)
            Spacer()
            if let b = current {
                Text("第 \(turn(of: b)) 回合").font(.subheadline.weight(.heavy).monospacedDigit())
                    .padding(.horizontal, 14).frame(height: 36).glassCapsule()
                    .contentTransition(.numericText())
            }
            Button { fast.toggle() } label: {
                Text(fast ? "2×" : "1×").font(.subheadline.weight(.black)).frame(width: 44, height: 36)
            }
            .buttonStyle(.plain).glassCapsule()
            Button(action: skip) {
                Text("跳到结果").font(.subheadline.weight(.heavy)).padding(.horizontal, 14).frame(height: 36)
            }
            .buttonStyle(.plain).glassCapsule()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .sensoryFeedback(.selection, trigger: fast)
    }

    private var logLine: some View {
        VStack(alignment: .leading, spacing: 4) {
            if index > 0 { Text(describe(beats[index - 1])).opacity(0.5) }
            if let b = current { Text(describe(b)).fontWeight(.heavy) }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.ultraThinMaterial.opacity(0.6), in: .rect(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.2)))
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .animation(.smooth(duration: 0.25), value: index)
    }

    private func describe(_ b: Beat) -> String {
        let who = b.pet ? display.stageName : replay.opponentName
        if b.dodged { return String(localized: "\(who)用了\(b.skillName)，被闪开了") }
        if b.heal > 0 { return String(localized: "\(who)用了\(b.skillName)，回了 \(b.heal)") }
        if b.damage > 0 { return String(localized: "\(who)用了\(b.skillName) → −\(b.damage)") }
        return String(localized: "\(who)用了\(b.skillName)")
    }

    private func turn(of b: Beat) -> Int {
        replay.log.indices.contains(index) ? Int(replay.log[index].turn) : 1
    }

    // MARK: Playback

    private func play() {
        if let startAt {
            // A frozen beat for screenshots.
            let i = min(startAt, beats.count - 1)
            apply(upTo: i)
            index = i
            lunge = beats[i].pet
            return
        }
        player = Task {
            try? await Task.sleep(for: .milliseconds(500))
            for i in beats.indices {
                if Task.isCancelled { return }
                await step(i)
            }
            try? await Task.sleep(for: .milliseconds(fast ? 400 : 800))
            if !Task.isCancelled { finished() }
        }
    }

    /// One action: the attacker lunges, the hit lands (shake, sparks, number), the bar drops and its lag follows.
    private func step(_ i: Int) async {
        let b = beats[i]
        let pace = fast ? 0.5 : 1.0
        withAnimation(.snappy(duration: 0.25)) { index = i }
        if b.damage > 0 || b.dodged || b.kind == "attack" || b.kind == "ultimate" { lunge = b.pet }
        try? await Task.sleep(for: .seconds(0.22 * pace))
        if b.damage > 0 {
            if b.pet { bossHit += 1; bossFloat += 1 } else { petHit += 1; petFloat += 1 }
            (b.crit || b.kind == "ultimate" ? Sound.crit : Sound.hit).play(volume: b.pet ? 0.6 : 0.45)
        } else if b.dodged {
            if b.pet { bossFloat += 1 } else { petFloat += 1 }
            Sound.dodge.play(volume: 0.4)
        } else if b.heal > 0 {
            if b.pet { petFloat += 1 } else { bossFloat += 1 }
        }
        withAnimation(.snappy(duration: 0.3)) { setBars(b) }
        lunge = nil
        withAnimation(.easeOut(duration: 0.6).delay(0.35 * pace)) { petLag = petHP; bossLag = bossHP }
        if (b.hp.last ?? 1) <= 0 {
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(.smooth(duration: 0.6)) { bossDown = true }
        }
        try? await Task.sleep(for: .seconds((b.kind == "ultimate" ? 1.3 : 0.95) * pace))
    }

    private func setBars(_ b: Beat) {
        petHP = max(0, (b.hp.first ?? 0) / max(1, replay.maxHp.first ?? 1))
        bossHP = max(0, (b.hp.last ?? 0) / max(1, replay.maxHp.last ?? 1))
    }

    private func apply(upTo i: Int) {
        setBars(beats[i])
        petLag = petHP
        bossLag = bossHP
    }

    private func skip() {
        player?.cancel()
        finished()
    }
}

// MARK: - Result

struct BattleResult: View {
    let replay: BattleReplay
    let display: PetDisplay
    /// Who it fights: a wild species (the boss) or a friend's pet.
    let foe: PetFigure.Look
    let replayAgain: () -> Void
    let close: () -> Void
    /// With the game: a share button (the 9:16 card of this fight).
    var share: PetView?
    @State private var shown = 0

    var body: some View {
        ZStack {
            if replay.won {
                LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.54), Color(red: 0.95, green: 0.64, blue: 0.24), Color(red: 0.7, green: 0.33, blue: 0.12)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                Fireworks().ignoresSafeArea()
                ConfettiBurst().ignoresSafeArea()
            } else {
                LinearGradient(colors: [Color(red: 0.11, green: 0.14, blue: 0.25), Color(red: 0.17, green: 0.18, blue: 0.37), Color(red: 0.24, green: 0.21, blue: 0.38)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            }

            VStack(spacing: 18) {
                Spacer(minLength: 20)
                Text(replay.won ? "赢了！" : "差一点！").font(.system(size: 40, weight: .black, design: .rounded))
                if shown > 0 {
                    LivePet(look: .init(display), size: 190, mood: replay.won ? .happy : .sleepy)
                        .transition(.movingParts.boing)
                }
                Spacer(minLength: 8)
                VStack(spacing: 10) {
                    if replay.won {
                        if shown > 1 { row(Label("\(Int(replay.turns)) 回合", systemImage: "timer")) }
                        if shown > 2, let best = bestHit { row(Label("\(best.name) −\(best.damage)", systemImage: "burst.fill")) }
                    } else {
                        if shown > 1 { damageRow }
                    }
                }
                .padding(.horizontal, 20)
                HStack(spacing: 10) {
                    if let share, replay.won {
                        ShareCardButton(view: share, kind: .boss(replay))
                            .frame(width: 52, height: 52)
                            .glassCircle()
                    }
                    Button(action: replayAgain) { Text("再看一遍").frame(maxWidth: .infinity) }
                        .secondaryButton()
                    Button(action: close) { Text("好").frame(maxWidth: .infinity) }
                        .primaryButton()
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
            .foregroundStyle(replay.won ? Color(red: 0.23, green: 0.1, blue: 0.02) : .white)
        }
        .sensoryFeedback(replay.won ? .success : .warning, trigger: shown == 1)
        .sound(replay.won ? .win : .soft, trigger: shown == 1)
        .task {
            for k in 1...3 {
                try? await Task.sleep(for: .milliseconds(k == 1 ? 200 : 260))
                withAnimation(.spring(duration: 0.5, bounce: 0.35)) { shown = k }
            }
        }
    }

    private func row(_ text: some View) -> some View {
        text.font(.body.weight(.heavy).monospacedDigit())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.white.opacity(replay.won ? 0.5 : 0.1), in: .rect(cornerRadius: 20, style: .continuous))
            .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    private var damageRow: some View {
        let dealt = 1 - (replay.log.last?.hp.last ?? 0) / max(1, replay.maxHp.last ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                PetFigure(look: foe, size: 34).scaleEffect(x: -1)
                Spacer()
                Text(dealt, format: .percent.precision(.fractionLength(0))).font(.body.weight(.black).monospacedDigit())
            }
            ProgressBar(value: dealt, color: Color(red: 0.55, green: 0.71, blue: 1), height: 10)
        }
        .padding(16)
        .background(.white.opacity(0.1), in: .rect(cornerRadius: 20, style: .continuous))
        .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    private var bestHit: (name: String, damage: Int)? {
        replay.log.filter { $0.side.rawValue == "pet" }.max { $0.damage < $1.damage }.map { ($0.skillName, Int($0.damage.rounded())) }
    }

}

// MARK: - Small parts

struct Tag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text).font(.footnote.weight(.heavy)).foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(color.opacity(0.18), in: .capsule)
    }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.body.weight(.bold)).frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .glassCircle()
        .accessibilityLabel(Text("关闭"))
    }
}
