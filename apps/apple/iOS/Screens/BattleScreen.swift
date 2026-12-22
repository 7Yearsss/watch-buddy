import Pow
import PulselingKit
import SwiftUI

/// The weekly boss (design board "对战"): get ready, then watch the fight the server already settled, turn by turn,
/// then the result. Effects come from Pow (shake, rising damage numbers, pop and poof transitions, shine) and Vortex
/// (sparks, confetti, fireworks); the screen only decides when each one fires.
struct BattleScreen: View {
    @Bindable var model: AppModel
    /// The game as it was when the screen opened; the live one once the fight comes back (it carries the replay).
    let opened: PetView
    private var view: PetView { model.view ?? opened }
    let close: () -> Void

    enum Stage: Equatable { case prep, fight, result }
    @State private var stage: Stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel, view: PetView, close: @escaping () -> Void) {
        self.model = model
        self.opened = view
        self.close = close
        let fixed = model.fixedScreen
        // A boss waiting: get ready. Otherwise the last fight's replay; with neither, the line-up to change skills.
        _stage = State(initialValue: fixed == "battle-result" ? .result : fixed == "battle" ? .fight : view.bossPending == nil && view.battle != nil ? .fight : .prep)
    }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            switch stage {
            case .prep:
                BattlePrep(model: model, view: view, boss: boss, close: close) {
                    move(to: .fight)
                }
                .transition(.opacity)
            case .fight:
                if let replay = view.battle {
                    BattleReplayView(replay: replay, display: view.display, foe: .wild(id: "boss-\(replay.opponentType)", caught: true),
                                     startAt: model.fixedScreen == "battle" ? 7 : nil, petName: view.petName, close: close) {
                        move(to: .result)
                    }
                    .transition(.opacity)
                }
            case .result:
                if let replay = view.battle {
                    BattleResult(replay: replay, display: view.display, foe: .wild(id: "boss-\(replay.opponentType)", caught: true),
                                 replayAgain: { move(to: .fight) }, close: close, share: view,
                                 line: model.account?.plus == true ? { await model.line("battle", key: replay.date) } : nil,
                                 prepare: { move(to: .prep) }, showsField: false)
                    .transition(.opacity)
                }
            }
            // Never a blank screen: no replay to show means back to the line-up, always with a way out.
            if stage != .prep && view.battle == nil {
                VStack {
                    HStack { Spacer(); CloseButton(action: close) }.padding(20)
                    Spacer()
                    ProgressView().tint(.white)
                    Spacer()
                }
                .task {
                    try? await Task.sleep(for: .seconds(1.5))
                    if !Task.isCancelled, view.battle == nil { move(to: .prep) }
                }
            }
        }
        .overlay(alignment: .top) {
            // The world's error banner sits under this cover; a failed fight says so here.
            if let error = model.error {
                ErrorBanner(text: error) { model.error = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(Motion.base, value: model.error)
        .statusBarHidden()
    }

    private func move(to next: Stage) {
        withAnimation(reduceMotion ? nil : Motion.base) { stage = next }
    }

    /// The boss is its type's own creature (board ㉞, scripts/sprites/adult_forms.py BOSSES).
    private var boss: (id: String, type: String) {
        let type = Self.pendingType(view) ?? view.battle?.opponentType ?? "ground"
        return ("boss-\(type)", type)
    }

    /// This week's boss type. Read through JSON: the generator renames a field called `type`.
    static func pendingType(_ view: PetView) -> String? {
        guard let p = view.bossPending, let data = try? JSONEncoder().encode(p),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["type"] as? String
    }

    @ViewBuilder
    private var background: some View {
        if stage == .prep {
            let tint = Palette.type(boss.type)
            RadialGradient(
                colors: [tint.mix(with: .black, by: 0.35), tint.mix(with: Color(red: 0.07, green: 0.03, blue: 0.08), by: 0.75), Color(red: 0.05, green: 0.02, blue: 0.05)],
                center: .init(x: 0.5, y: 0.3), startRadius: 20, endRadius: 640
            )
        } else {
            BattleField(dim: stage == .result, type: view.battle?.opponentType ?? boss.type)
        }
    }
}

/// Where the fight is played: the boss's own ground (board ㉞: a meadow, a beach or the snow, from the creature pack),
/// or without one a flat sky and a field with a dark edge where the grass starts. Dimmed under the result.
struct BattleField: View {
    var dim = false
    /// The boss's type: picks the ground.
    var type: String? = nil

    /// Meadow for the land's types, the beach for water, fire and storms, the snow for the sky and the dark.
    static func field(_ type: String?) -> String? {
        switch type {
        case "grass", "ground", "fighting": "battle-field-1"
        case "water", "fire", "electric": "battle-field-2"
        case "flying", "shadow": "battle-field-3"
        default: nil
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                if let name = Self.field(type), let ui = UIImage(named: name) {
                    Image(uiImage: ui).interpolation(.none).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                    // The bars over the top stay legible on the bright sky and the snow.
                    LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.22))
                } else {
                    Color(red: 0.61, green: 0.81, blue: 0.91)
                    VStack(spacing: 0) {
                        Spacer().frame(height: geo.size.height * 0.4)
                        Rectangle().fill(Color(red: 0.36, green: 0.56, blue: 0.27)).frame(height: 4)
                        Color(red: 0.56, green: 0.77, blue: 0.42)
                    }
                }
                Color(red: 0.19, green: 0.12, blue: 0.09).opacity(dim ? 0.55 : 0)
            }
            .animation(.smooth(duration: 0.4), value: dim)
        }
    }
}

// MARK: - Before the fight

/// The engine's type chart (packages/engine/src/typechart.ts `BEATS`, and `bossMatchup` in opponents.ts), so the
/// face-off can show who has the edge before this week's fight has a replay. Keep in step with the engine.
private enum TypeChart {
    static let beats: [String: [String]] = [
        "grass": ["water", "ground"],
        "water": ["fire", "ground"],
        "fire": ["grass", "shadow"],
        "electric": ["water", "flying"],
        "ground": ["electric", "fire"],
        "flying": ["grass", "fighting"],
        "fighting": ["shadow", "electric"],
        "shadow": ["dragon", "flying"],
        "dragon": ["dragon", "fighting"],
    ]

    /// ×1.6 / ×0.625 / ×1 in the engine; only the direction matters here.
    static func single(_ attack: String, _ defend: String) -> Double {
        if beats[attack]?.contains(defend) == true { return 1.6 }
        if beats[defend]?.contains(attack) == true { return 0.625 }
        return 1
    }

    /// +1 the pet has the edge, −1 the boss does, 0 neither. Same order as the server: the boss's edge wins a tie.
    static func matchup(pet: [String], boss: String) -> Int {
        guard !pet.isEmpty else { return 0 }
        let incoming = pet.map({ single(boss, $0) }).reduce(0, +) / Double(pet.count)
        if incoming > 1 { return -1 }
        if pet.contains(where: { single($0, boss) > 1 }) { return 1 }
        return 0
    }

    static func symbol(_ type: String) -> String {
        switch type {
        case "grass": "leaf.fill"
        case "water": "drop.fill"
        case "fire": "flame.fill"
        case "electric": "bolt.fill"
        case "ground": "mountain.2.fill"
        case "flying": "wind"
        case "fighting": "figure.boxing"
        case "shadow": "moon.fill"
        case "dragon": "lizard.fill"
        default: "circle.fill"
        }
    }
}

/// One skill as a card: its name, a dot when it's of the pet's own type, and a small up / down badge when that type
/// hits this boss hard or weakly.
private struct SkillCard: View {
    enum Style { case solid, glass, plain }
    let name: String
    let own: Bool
    let edge: Int
    let tint: Color
    let style: Style

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                if own { Circle().fill(style == .solid ? Color.white : tint).frame(width: 7, height: 7) }
                if edge != 0 {
                    Image(systemName: edge > 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .font(.caption2.weight(.black))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, edge > 0 ? Palette.good : Palette.bad)
                }
            }
            .frame(height: 11)
            Text(name)
                .font(.subheadline.weight(.heavy))
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 52)
        .foregroundStyle(style == .plain ? Color.primary : Color.white)
        .background {
            switch style {
            case .solid: shape.fill(tint.gradient)
            case .glass: shape.fill(.ultraThinMaterial.opacity(0.6))
            case .plain: shape.fill(.quaternary)
            }
        }
        .overlay { shape.strokeBorder(.white.opacity(style == .plain ? 0 : 0.22)) }
        .contentShape(shape)
    }
}

private struct BattlePrep: View {
    @Bindable var model: AppModel
    let view: PetView
    let boss: (id: String, type: String)
    let close: () -> Void
    let start: () -> Void
    @State private var picking = UserDefaults.standard.string(forKey: "screen") == "battle-skills"
    /// The face-off: pet and boss slide in from either side and the VS lands. Screenshots open on the settled frame.
    @State private var squaredUp = UserDefaults.standard.string(forKey: "screen") != nil
    /// The instant the VS lands: the flash and the thud.
    @State private var clash = 0
    /// The fight button winding up (0…1), and the steps of it, for the rising haptics.
    @State private var charge: CGFloat = 0
    @State private var charging = false
    @State private var ticks = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let up = Color(red: 0.62, green: 0.94, blue: 0.77)
    private static let down = Color(red: 1, green: 0.7, blue: 0.62)
    private static let gold = Color(red: 0.96, green: 0.72, blue: 0.25)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CloseButton(action: close)
                Spacer()
            }
            .padding(.horizontal, 16)

            VStack(spacing: 10) {
                Text(bossName)
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.6)
                if let lv = view.prep?.level {
                    Text(verbatim: "Lv \(lv)").font(.headline.monospacedDigit()).opacity(0.8)
                }
                if matchup != 0 {
                    matchupBadge
                        .scaleEffect(squaredUp ? 1 : 0.8)
                        .opacity(squaredUp ? 1 : 0)
                }
            }
            .padding(.top, 12)
            .padding(.horizontal, 24)

            PetFigure(look: .wild(id: boss.id, caught: true), size: 200)
                .scaleEffect(x: -1)
                .conditionalEffect(.repeat(.glow(color: Palette.type(boss.type), radius: 40), every: 2.2), condition: true)
                .offset(x: squaredUp || reduceMotion ? 0 : 160)
                .opacity(squaredUp ? 1 : 0)
                .padding(.vertical, 18)
                // Between the two of them, where they meet.
                .overlay(alignment: .bottomLeading) { versus.offset(x: 18, y: -4) }

            HStack(alignment: .bottom, spacing: 12) {
                PetFigure(look: .init(view.display), size: 120, action: charging ? .attack : .idle)
                    .offset(x: squaredUp || reduceMotion ? 0 : -160)
                    .opacity(squaredUp ? 1 : 0)
                VStack(alignment: .leading, spacing: 4) {
                    Text(view.petName ?? view.display.stageName).font(.headline.weight(.heavy))
                    Text(statsLine).font(.footnote.weight(.semibold)).opacity(0.75)
                }
                .padding(.bottom, 14)
                .opacity(squaredUp ? 1 : 0)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)

            Spacer(minLength: 12)

            VStack(spacing: 10) {
                // The four skills it brings; tap to change them (only worth it once it knows more than four).
                Button { picking = true } label: {
                    HStack(spacing: 8) {
                        ForEach(view.loadout, id: \.self) { skill in
                            card(skill, style: .glass)
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.pop, value: view.loadout)
                }
                .buttonStyle(PressScale())
                .disabled(view.knownSkills.count <= 4)
                .accessibilityLabel(Text("招式：\(view.loadout.map { view.skillNames.additionalProperties[$0] ?? $0 }.joined(separator: "、"))"))
                .accessibilityHint(Text("换招式"))
                TacticPicker(model: model, view: view)
            }
            .padding(.horizontal, 16)

            // Only when a boss is waiting; opened to change skills, there's nothing to fight.
            if view.bossPending != nil || charging {
                fightButton
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 12)
            }
        }
        .foregroundStyle(.white)
        // The VS landing lights the screen for an instant.
        .overlay {
            Rectangle().fill(Palette.type(boss.type).mix(with: .white, by: 0.6))
                .blendMode(.plusLighter)
                .keyframeAnimator(initialValue: 0.0, trigger: clash) { [reduceMotion] content, a in
                    content.opacity(reduceMotion ? a * 0.4 : a)
                } keyframes: { _ in
                    KeyframeTrack {
                        LinearKeyframe(0.38, duration: 0.03)
                        CubicKeyframe(0, duration: 0.42)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: clash)
        .sensoryFeedback(trigger: ticks) { _, n in
            // Each step of the wind-up a little harder; the release is the heaviest.
            if n == 0 { return nil }
            return n > 3 ? SensoryFeedback.impact(weight: .heavy, intensity: 1) : SensoryFeedback.impact(weight: .medium, intensity: 0.35 + Double(n) * 0.2)
        }
        .task { await faceOff() }
        .sheet(isPresented: $picking) {
            SkillPicker(view: view, edges: edges) { skills in
                Task { await model.setLoadout(skills) }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: Pieces

    /// The pet's type(s), an arrow showing which way the advantage runs, the boss's type.
    private var matchupBadge: some View {
        let good = matchup > 0
        return HStack(spacing: 8) {
            ForEach(petTypes, id: \.self) { typeDot($0) }
            Image(systemName: good ? "chevron.right.2" : "chevron.left.2")
                .font(.subheadline.weight(.black))
                .foregroundStyle(good ? Self.up : Self.down)
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            typeDot(boss.type)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .glassCapsule()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(good ? Text("属性占优") : Text("属性被克制"))
    }

    private func typeDot(_ type: String) -> some View {
        Image(systemName: TypeChart.symbol(type))
            .font(.caption.weight(.heavy))
            .foregroundStyle(.white)
            .frame(width: 26, height: 26)
            .background(Palette.type(type).gradient, in: .circle)
    }

    private var versus: some View {
        Text(verbatim: "VS")
            .font(.system(size: 22, weight: .black, design: .rounded).italic())
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Self.gold.gradient, in: .capsule)
            .overlay { Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1.5) }
            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            .rotationEffect(.degrees(-8))
            .scaleEffect(squaredUp || reduceMotion ? 1 : 2.6)
            .opacity(squaredUp ? 1 : 0)
            .accessibilityHidden(true)
    }

    private var fightButton: some View {
        Button(action: fight) {
            Label("开打", systemImage: "bolt.fill")
                .font(.title3.weight(.black))
                .frame(maxWidth: .infinity)
                .symbolEffect(.bounce, value: ticks)
        }
        .primaryButton()
        .buttonBorderShape(.capsule)
        .tint(Self.gold)
        .disabled(model.busy == "boss" && !charging)
        // The wind-up: light fills the button from the leading edge while the fight is fetched.
        .overlay {
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.42))
                    .frame(width: g.size.width * charge)
            }
            .clipShape(.capsule)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .scaleEffect(charging && !reduceMotion ? 1.03 : 1)
        .animation(Motion.pop, value: charging)
        .changeEffect(.shine(duration: 1.2), value: model.busy == nil, isEnabled: model.busy == nil && !charging)
    }

    private func card(_ skill: String, style: SkillCard.Style) -> some View {
        SkillCard(
            name: view.skillNames.additionalProperties[skill] ?? skill,
            own: view.ownTypeSkills.contains(skill),
            edge: edges[skill] ?? 0,
            tint: Palette.type(view.display.starter.rawValue),
            style: style
        )
    }

    // MARK: Data

    private var bossName: String {
        view.lastBossName.flatMap { view.battle?.opponentType == boss.type ? $0 : nil }
            ?? view.bossNames?.additionalProperties[boss.type]
            ?? String(localized: "\(view.roster.first { $0.element == boss.type }?.typeName ?? "")系 Boss")
    }

    private var statsLine: String {
        view.display.stats.prefix(3).map { "\($0.name) \($0.value)" }.joined(separator: " · ")
    }

    private var petTypes: [String] {
        view.display.types.isEmpty ? [view.display.starter.rawValue] : view.display.types
    }

    /// The server's verdict once this boss has a replay; before that, the same rule from the type chart.
    private var matchup: Int {
        if let m = view.battle?.matchup.rawValue, view.battle?.opponentType == boss.type {
            return m == "petAdvantage" ? 1 : m == "bossAdvantage" ? -1 : 0
        }
        return TypeChart.matchup(pet: petTypes, boss: boss.type)
    }

    /// Up / down per skill. Only the pet's own-type skills have a known type; they get an arrow when every one of the
    /// pet's types agrees on it against this boss.
    private var edges: [String: Int] {
        let hits = petTypes.map { TypeChart.single($0, boss.type) }
        let edge = hits.allSatisfy({ $0 > 1 }) ? 1 : hits.allSatisfy({ $0 < 1 }) ? -1 : 0
        guard edge != 0 else { return [:] }
        return Dictionary(view.ownTypeSkills.map { ($0, edge) }, uniquingKeysWith: { a, _ in a })
    }

    // MARK: Motion

    private func faceOff() async {
        guard !squaredUp else { return }
        try? await Task.sleep(for: .milliseconds(120))
        withAnimation(reduceMotion ? Motion.base : .spring(duration: 0.42, bounce: 0.22)) { squaredUp = true }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 120 : 260))
        clash += 1
    }

    /// Press: the button winds up (three rising taps) while the fight is fetched, then lets go. If the fetch fails, the
    /// charge drains back out.
    private func fight() {
        guard !charging else { return }
        charging = true
        withAnimation(reduceMotion ? Motion.fast : .easeIn(duration: 0.5)) { charge = 1 }
        Task {
            let windUp = Task { @MainActor in
                for _ in 0..<3 {
                    try? await Task.sleep(for: .milliseconds(150))
                    ticks += 1
                }
            }
            await model.fightBoss()
            await windUp.value
            if model.error == nil {
                ticks += 1
                try? await Task.sleep(for: .milliseconds(70))
                start()
            } else {
                withAnimation(Motion.base) { charge = 0 }
                charging = false
            }
        }
    }
}

/// Pick the four skills to bring (journal style, docs/design/33 board ㉓). Tap a tile to equip it: it flies up into
/// the next slot and snaps in; tap a slot to send it back. A full hand swaps out the oldest pick. The server's rule
/// (four different skills, at least two of the pet's own type) is shown by the UI, no words: four slots fill up, and
/// while fewer than two own-type skills are in, those tiles glow in the pet's colour and 好 stays off. The type
/// skills carry their stars; one at five is edged in gold.
private struct SkillPicker: View {
    let view: PetView
    let edges: [String: Int]
    let save: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var hand
    @State private var chosen: [String]

    init(view: PetView, edges: [String: Int], save: @escaping ([String]) -> Void) {
        self.view = view
        self.edges = edges
        self.save = save
        _chosen = State(initialValue: view.loadout)
    }

    private var own: Int { chosen.filter { view.ownTypeSkills.contains($0) }.count }
    private var valid: Bool { chosen.count == 4 && own >= 2 }
    private var tint: Color { Palette.type(view.display.starter.rawValue) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 14) {
                    slots
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 16) {
                        ForEach(view.knownSkills, id: \.self) { skill in
                            chip(skill)
                        }
                    }
                    .padding(.vertical, 14)
                    .padding(.horizontal, 8)
                    .pixelBox(fill: Paper.card, border: Paper.ink, notch: 6)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 20)
            }
        }
        .background(Paper.well.opacity(0.45).ignoresSafeArea())
        .presentationBackground(Paper.card)
        // Equipping clicks in firmer than taking one out; a hand that's ready to go lands with a success tap.
        .sensoryFeedback(trigger: chosen) { old, new in
            new.count < old.count ? SensoryFeedback.impact(weight: .light, intensity: 0.6) : SensoryFeedback.impact(weight: .medium, intensity: 0.9)
        }
        .sensoryFeedback(trigger: valid) { _, now in now ? SensoryFeedback.success : nil }
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                PixelGlyph(kind: .cross, color: Paper.ink, size: 14)
                    .frame(width: 36, height: 36)
                    .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(Text("取消"))
            Spacer()
            Text("换招式").font(.title3.weight(.heavy)).foregroundStyle(Paper.ink)
            Spacer()
            Button("好") {
                if chosen != view.loadout { save(chosen) }
                dismiss()
            }
            .buttonStyle(PaperButtonStyle())
            .disabled(!valid)
            .opacity(valid ? 1 : 0.45)
            .animation(Motion.fast, value: valid)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    /// The same tile flies between its place in the list and its slot. With Reduce Motion the ids differ, so it fades.
    private func flight(_ skill: String, inSlot: Bool) -> String {
        reduceMotion ? (inSlot ? "slot:" : "list:") + skill : skill
    }

    private func tile(_ skill: String, size: CGFloat) -> SkillTile {
        SkillTile(
            skill: skill,
            name: view.skillNames.additionalProperties[skill] ?? skill,
            stars: view.skillStars?.additionalProperties[skill],
            own: view.ownTypeSkills.contains(skill) ? tint : nil,
            edge: edges[skill] ?? 0,
            size: size
        )
    }

    /// The hand: four slots, filled in the order picked; an empty one is a dashed outline.
    private var slots: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Paper.soft.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .padding(10)
                    if let skill = chosen[safe: i] {
                        Button { toggle(skill) } label: { tile(skill, size: 46) }
                            .buttonStyle(PressScale())
                            .matchedGeometryEffect(id: flight(skill, inSlot: true), in: hand)
                            .accessibilityAddTraits(.isSelected)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 104)
            }
        }
        .padding(8)
        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 6)
    }

    private func chip(_ skill: String) -> some View {
        let on = chosen.contains(skill)
        // Still short of two own-type skills: the ones that would help glow.
        let wanted = view.ownTypeSkills.contains(skill) && !on && own < 2
        return ZStack {
            // While it's in the hand its place in the list stays, faded, so nothing reflows.
            if on {
                Button { toggle(skill) } label: { tile(skill, size: 54).opacity(0.35) }
                    .buttonStyle(PressScale())
                    .accessibilityAddTraits(.isSelected)
            } else {
                Button { toggle(skill) } label: {
                    tile(skill, size: 54)
                        .conditionalEffect(.repeat(.glow(color: tint, radius: 12), every: 1.6), condition: wanted && !reduceMotion)
                }
                .buttonStyle(PressScale())
                .matchedGeometryEffect(id: flight(skill, inSlot: false), in: hand)
            }
        }
    }

    private func toggle(_ skill: String) {
        withAnimation(reduceMotion ? Motion.fast : Motion.pop) {
            if let i = chosen.firstIndex(of: skill) {
                chosen.remove(at: i)
            } else {
                if chosen.count == 4 { chosen.removeFirst() }
                chosen.append(skill)
            }
        }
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
    let skill: String
}

struct BattleReplayView: View {
    let replay: BattleReplay
    let display: PetDisplay
    /// Who it fights: a wild species (the boss) or a friend's pet.
    let foe: PetFigure.Look
    /// Screenshots: stop on this beat instead of playing.
    let startAt: Int?
    var petName: String? = nil
    let close: () -> Void
    let finished: () -> Void

    @State private var index = -1
    @State private var fast = false
    @State private var lunge: Bool? = nil
    @State private var petHit = 0
    @State private var bossHit = 0
    @State private var petDodge = 0
    @State private var bossDodge = 0
    /// The numbers in flight. Each one keeps the beat it was born on, so a quick next turn can't rewrite it mid-air.
    @State private var pops: [DamagePop.Item] = []
    @State private var popSerial = 0
    @State private var petHP: Double = 1
    @State private var bossHP: Double = 1
    @State private var petLag: Double = 1
    @State private var bossLag: Double = 1
    /// A heavy blow (crit, super effective, ultimate, the finishing hit): the stage jolts and lights up.
    @State private var quake = 0
    @State private var flashTint = Color.white
    /// The KO: who is going down (true = the foe), the flicker before they fall, and the fall itself.
    @State private var falling: Bool? = nil
    @State private var blink = false
    @State private var bossDown = false
    @State private var petDown = false
    /// The winner's little victory hops.
    @State private var cheer = 0
    /// The move's effects on the stage (BattleFx.swift), and whether the attacker shoots (leans back) instead of dashing.
    @State private var fx: [FxItem] = []
    @State private var fxSerial = 0
    @State private var shooting = false
    /// The one just hit flashes white for a frame or two (true = the foe).
    @State private var struck: Bool? = nil
    /// How hard the last hit knocked each side back (a heavy one further).
    @State private var knock: CGFloat = 1
    /// The entrance: the two slide in from either side onto their platforms, then the HP cards drop in.
    @State private var entered = false
    @State private var cardsIn = false
    /// An ultimate: the stage dims and leans in on whoever uses it (true = the pet), and its name sweeps across.
    @State private var ultimateBy: Bool? = nil
    @State private var sweep: String? = nil
    @State private var player: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var beats: [Beat] {
        replay.log.map {
            Beat(pet: $0.side.rawValue == "pet", skillName: $0.skillName, kind: $0.kind, damage: Int($0.damage.rounded()),
                 heal: Int($0.heal.rounded()), dodged: $0.dodged, crit: $0.crit, effectiveness: $0.effectiveness, hp: $0.hp, skill: $0.skill)
        }
    }

    private var current: Beat? { index >= 0 && index < beats.count ? beats[index] : nil }
    private var fighterName: String { petName ?? display.stageName }

    /// What the week's weakness adds to this fight, in percent (0: none).
    private var weakBonus: Int { replay.weakness?.bonus ?? 0 }

    /// The weakness tag under the pet's HP: the habit's icon and what it adds. Nothing when the gauge was empty.
    @ViewBuilder
    private var weakTag: some View {
        if let w = replay.weakness, w.bonus > 0 {
            HStack(spacing: 6) {
                PixelIcon(name: EchoLook.pixel(w.echo), size: 18)
                Text(verbatim: "+\(w.bonus)%").font(PixelFont.font(15)).monospacedDigit()
            }
            .foregroundStyle(ItemLook.gold)
            .padding(.horizontal, 10).frame(height: 28)
            .pixelBox(fill: Paper.ink.opacity(0.85), border: ItemLook.gold, notch: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("弱点"))
            .accessibilityValue(Text(verbatim: "+\(w.bonus)%"))
        }
    }

    /// The pet flinches while the boss's hit lands.
    private var petWasHit: Bool {
        guard let b = current else { return false }
        return !b.pet && b.damage > 0 && lunge == nil
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // the field dims behind the fighters while an ultimate plays
                Rectangle().fill(.black.opacity(ultimateBy == nil ? 0 : 0.38))
                    .frame(width: geo.size.width * 1.4, height: geo.size.height * 1.4)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    .allowsHitTesting(false)
                // The boss, top right, facing the pet.
                fighter(boss: true)
                    .offset(x: entered || reduceMotion ? 0 : geo.size.width * 0.6)
                    .opacity(entered ? 1 : 0)
                    .position(x: geo.size.width * 0.68, y: geo.size.height * 0.3)
                hpCard(name: replay.opponentName, value: bossHP, lag: bossLag, max: replay.maxHp.last ?? 1, color: Paper.fire, hits: bossHit)
                    .offset(y: cardsIn || reduceMotion ? 0 : -16)
                    .opacity(cardsIn ? 1 : 0)
                    .position(x: geo.size.width * 0.3, y: geo.size.height * 0.15)

                // the move's name by whoever uses it: the pet's below-left of centre, the foe's above-right
                banner
                    .frame(maxWidth: geo.size.width * 0.64)
                    .position(x: geo.size.width * (current?.pet == false ? 0.64 : 0.36),
                              y: geo.size.height * (current?.pet == false ? 0.46 : 0.5))

                // The pet, bottom left.
                fighter(boss: false)
                    .offset(x: entered || reduceMotion ? 0 : -geo.size.width * 0.6)
                    .opacity(entered ? 1 : 0)
                    .position(x: geo.size.width * 0.3, y: geo.size.height * 0.66)
                hpCard(name: fighterName, value: petHP, lag: petLag, max: replay.maxHp.first ?? 1, color: Paper.good, hits: petHit)
                    .offset(y: cardsIn || reduceMotion ? 0 : 16)
                    .opacity(cardsIn ? 1 : 0)
                    .position(x: geo.size.width * 0.7, y: geo.size.height * 0.77)
                weakTag
                    .position(x: geo.size.width * 0.7 + 66, y: geo.size.height * 0.77 + 48)

                FxLayer(items: fx, size: geo.size)

                if let sweep {
                    Text(sweep)
                        .font(PixelFont.font(40)).lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(ItemLook.gold)
                        .shadow(color: Paper.ink, radius: 0, x: 3, y: 3)
                        .padding(.horizontal, 24)
                        .frame(width: geo.size.width * 1.2, height: 68)
                        .background(Paper.ink.opacity(0.82))
                        .rotationEffect(.degrees(-6))
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.48)
                        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .trailing)))
                        .accessibilityHidden(true)
                }
            }
            // an ultimate leans the stage in on whoever uses it
            .scaleEffect(ultimateBy != nil && !reduceMotion ? 1.08 : 1,
                         anchor: ultimateBy == true ? UnitPoint(x: 0.3, y: 0.66) : UnitPoint(x: 0.68, y: 0.3))
            // The whole stage jolts on a heavy blow: a short, decaying sideways knock.
            .keyframeAnimator(initialValue: CGFloat(0), trigger: quake) { [reduceMotion] content, x in
                content.offset(x: reduceMotion ? 0 : x)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-9, duration: 0.04)
                    CubicKeyframe(7, duration: 0.06)
                    CubicKeyframe(-4, duration: 0.07)
                    SpringKeyframe(0, duration: 0.2, spring: .snappy)
                }
            }
        }
        // ...and lights up for an instant, in the colour of what made it heavy.
        .overlay {
            Rectangle().fill(flashTint)
                .blendMode(.plusLighter)
                .keyframeAnimator(initialValue: 0.0, trigger: quake) { [reduceMotion] content, a in
                    content.opacity(reduceMotion ? a * 0.4 : a)
                } keyframes: { _ in
                    KeyframeTrack {
                        LinearKeyframe(0.42, duration: 0.03)
                        CubicKeyframe(0, duration: 0.38)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .top) { topBar }
        .overlay(alignment: .bottom) { logLine }
        .foregroundStyle(.white)
        .onAppear(perform: play)
        .onDisappear { player?.cancel() }
        .sensoryFeedback(.impact(weight: .heavy), trigger: bossHit)
        .sensoryFeedback(.impact(weight: .medium), trigger: petHit)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 1), trigger: quake)
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: bossDown || petDown)
        .sensoryFeedback(.impact(weight: .light), trigger: cheer)
    }

    // MARK: Pieces

    @ViewBuilder
    private func fighter(boss: Bool) -> some View {
        let attacking = lunge == !boss
        let movingAttack = attacking && !reduceMotion
        let hitCount = boss ? bossHit : petHit
        let won = bossDown && !boss
        let action: PetFigure.Action = attacking ? .attack : petDown ? .sleepy : won ? .happy : petWasHit ? .hit : .idle
        let figure = boss
            ? AnyView(PetFigure(look: foe, size: 170, action: attacking ? .attack : .idle).scaleEffect(x: -1))
            : AnyView(PetFigure(look: .init(display), size: 160, action: action))
        // The pet that lost slumps: greys out, sinks and leans, but stays (it's resting, not gone).
        let slump = !boss && petDown
        ZStack {
            PixelPlatform(width: boss ? 176 : 166)
                .offset(y: 82)
            if !(boss && bossDown) {
                figure
                    // a dash closes in on the other; a shot leans back as it lets go
                    .offset(x: movingAttack ? (boss ? -1 : 1) * (shooting ? -14 : 70) : 0,
                            y: movingAttack ? (boss ? 1 : -1) * (shooting ? -8 : 50) : 0)
                    .scaleEffect(movingAttack ? (shooting ? 1.1 : 1.06) : 1)
                    .animation(.spring(duration: fast ? 0.18 : 0.3, bounce: 0.25), value: lunge)
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: boss ? bossDodge : petDodge) { [reduceMotion] content, offset in
                        content.offset(x: reduceMotion ? 0 : offset * (boss ? 1 : -1), y: reduceMotion ? 0 : offset * 0.22)
                    } keyframes: { _ in
                        KeyframeTrack {
                            CubicKeyframe(22, duration: 0.1)
                            CubicKeyframe(0, duration: 0.22)
                        }
                    }
                    // Knocked back, away from the one who hit it, then it springs back to its spot.
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: hitCount) { [reduceMotion, knock] content, k in
                        content.offset(x: reduceMotion ? 0 : (boss ? 1 : -1) * k * 22 * knock,
                                       y: reduceMotion ? 0 : (boss ? -1 : 1) * k * 12 * knock)
                    } keyframes: { _ in
                        KeyframeTrack {
                            CubicKeyframe(1, duration: 0.05)
                            LinearKeyframe(1, duration: 0.08)
                            SpringKeyframe(0, duration: 0.32, spring: .bouncy(duration: 0.32, extraBounce: 0.1))
                        }
                    }
                    // The hit flash, and the KO flicker: white for a moment.
                    .brightness((blink && falling == boss) || struck == boss ? 0.85 : 0)
                    .saturation(slump ? 0.1 : 1)
                    .opacity(slump ? 0.6 : 1)
                    .rotationEffect(.degrees(slump && !reduceMotion ? -7 : 0), anchor: .bottom)
                    .offset(y: slump && !reduceMotion ? 14 : 0)
                    .changeEffect(.jump(height: 36), value: cheer, isEnabled: !boss && !reduceMotion)
                    .transition(reduceMotion ? AnyTransition.opacity : .movingParts.poof)
            }
            PixelBurst(trigger: hitCount, cool: !boss, size: 200)
        }
        .frame(width: 200, height: 200)
        .overlay(alignment: .top) {
            ZStack {
                ForEach(pops.filter { $0.onBoss == boss }) { DamagePop(item: $0) }
            }
            .offset(y: 10)
            .allowsHitTesting(false)
        }
    }

    private func hpCard(name: String, value: Double, lag: Double, max: Double, color: Color, hits: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.footnote.weight(.heavy)).lineLimit(1)
                Spacer()
                Text("\(Int((value * max).rounded()))/\(Int(max))").font(PixelFont.font(14)).monospacedDigit()
                    .contentTransition(.numericText(value: value))
            }
            // The ghost (what was just lost) is the paler stretch past the real bar, draining after it. Near the end it runs hot.
            PixelBar(value: lag, from: value, color: value < 0.3 ? color.mix(with: Paper.fire, by: 0.75) : color, segments: 20, height: 10)
        }
        .foregroundStyle(Paper.ink)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(width: 190)
        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
        // low on HP: a red glow breathes round the card until it's over
        .overlay {
            if value > 0, value < 0.3, !reduceMotion {
                RoundedRectangle(cornerRadius: 2).stroke(Paper.fire, lineWidth: 3)
                    .phaseAnimator([0.15, 0.85]) { v, a in v.opacity(a) } animation: { _ in .easeInOut(duration: 0.55) }
                    .padding(-3)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.3), value: value < 0.3)
        // a hit knocks the card down a few points and it settles
        .keyframeAnimator(initialValue: CGFloat(0), trigger: hits) { [reduceMotion] content, y in
            content.offset(y: reduceMotion ? 0 : y)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(5, duration: 0.05)
                SpringKeyframe(0, duration: 0.3, spring: .snappy)
            }
        }
    }

    @ViewBuilder
    private var banner: some View {
        if let b = current {
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    PixelIcon(name: SkillLook.pixel(b.skill), size: b.kind == "ultimate" ? 34 : 26)
                    Text(b.skillName + "！").font(PixelFont.font(b.kind == "ultimate" ? 26 : 20))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Paper.ink)
                .padding(.horizontal, 12).padding(.vertical, 6)
                // the pet's moves in gold, the foe's in its warning red
                .pixelBox(fill: b.pet ? ItemLook.gold : Paper.fire.mix(with: Paper.card, by: 0.35), border: Paper.ink, notch: 4)
                HStack(spacing: 6) {
                    if b.effectiveness > 1.2, b.damage > 0 { PixelPill(text: String(localized: "效果拔群"), color: Paper.good) }
                    else if b.effectiveness < 0.8, b.damage > 0 { PixelPill(text: String(localized: "效果一般"), color: Paper.well) }
                    if b.crit { PixelPill(text: String(localized: "暴击"), color: ItemLook.gold) }
                }
            }
            .id(index)
            // A quick scale-in, not Pow's pop: its burst is sized to the banner and filled the stage with a disc.
            // it grows out of the side it belongs to
            .transition(.asymmetric(insertion: .scale(scale: 0.7, anchor: b.pet ? .bottomLeading : .topTrailing).combined(with: .opacity), removal: .opacity))
            .changeEffect(.shine(duration: 0.9), value: index, isEnabled: b.kind == "ultimate")
        }
    }

    private func pixelTop<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().foregroundStyle(Paper.ink).pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button(action: close) {
                PixelGlyph(kind: .cross, color: Paper.ink, size: 16).frame(width: 40, height: 36)
            }
            .buttonStyle(PressScale())
            .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
            .accessibilityLabel(Text("关闭"))
            Spacer()
            if let b = current {
                pixelTop {
                    Text("第 \(turn(of: b)) 回合").font(PixelFont.font(14)).monospacedDigit()
                        .padding(.horizontal, 12).frame(height: 36)
                        .contentTransition(.numericText())
                }
            }
            Button { withAnimation(Motion.fast) { fast.toggle() } } label: {
                Text(fast ? "2×" : "1×").font(PixelFont.font(16)).monospacedDigit().frame(width: 44, height: 36)
                    .contentTransition(.numericText(value: fast ? 2 : 1))
            }
            .buttonStyle(PressScale())
            .pixelBox(fill: fast ? ItemLook.gold : Paper.card, border: Paper.ink, notch: 4)
            // An icon, not a sentence: the bar stays one line on the narrowest phones.
            Button(action: skip) {
                PixelGlyph(kind: .skip, color: Paper.ink, size: 16).frame(width: 44, height: 36)
            }
            .buttonStyle(PressScale())
            .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
            .accessibilityLabel(Text("跳到结果"))
        }
        .foregroundStyle(Paper.ink)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .sensoryFeedback(.selection, trigger: fast)
    }

    private var logLine: some View {
        VStack(alignment: .leading, spacing: 8) {
            if index > 0 { logRow(beats[index - 1]).opacity(0.5) }
            if let b = current { logRow(b).fontWeight(.heavy) }
        }
        .font(.subheadline)
        .foregroundStyle(Paper.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 6)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .animation(.smooth(duration: 0.25), value: index)
    }

    private func logRow(_ b: Beat) -> some View {
        HStack(spacing: 8) {
            PixelIcon(name: SkillLook.pixel(b.skill), size: 22)
            Text(describe(b)).lineLimit(2)
        }
    }

    private func describe(_ b: Beat) -> String {
        let who = b.pet ? fighterName : replay.opponentName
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
        player?.cancel()
        let frames = beats
        if let startAt, !frames.isEmpty {
            entered = true
            cardsIn = true
            // A frozen beat for screenshots.
            let i = min(max(0, startAt), frames.count - 1)
            apply(upTo: i)
            index = i
            lunge = frames[i].pet
            return
        }
        player = Task {
            do {
                try Task.checkCancellation()
                guard !frames.isEmpty else {
                    finished()
                    return
                }
                if reduceMotion {
                    entered = true
                    cardsIn = true
                } else {
                    try await Task.sleep(for: .milliseconds(120))
                    withAnimation(.spring(duration: 0.6, bounce: 0.18)) { entered = true }
                    Sound.reveal.play(volume: 0.35)
                    try await Task.sleep(for: .milliseconds(450))
                    withAnimation(.smooth(duration: 0.3)) { cardsIn = true }
                    try await Task.sleep(for: .milliseconds(550))
                }
                for i in frames.indices {
                    try Task.checkCancellation()
                    try await step(i)
                }
                try await Task.sleep(for: .milliseconds(fast || reduceMotion ? 200 : 430))
                finished()
            } catch {
                // Skipping or closing cancels the current turn, including its queued sounds and effects.
            }
        }
    }

    /// One action (docs/design/50): an ultimate is staged first; the attacker dashes in or leans back and shoots, the
    /// shot flies and the hit lands (its effect and sound, a white flash and knock-back, sparks, the number), the bar drops
    /// and its lag follows.
    /// A heavy blow also jolts and lights the stage and holds the lunge a beat (hit-stop); the finishing blow plays the KO.
    private func step(_ i: Int) async throws {
        let b = beats[i]
        let pace = fast ? 0.5 : 1.0
        let bossKO = (b.hp.last ?? 1) <= 0
        let petKO = (b.hp.first ?? 1) <= 0
        let heavy = heavyHit(b)
        withAnimation(.snappy(duration: 0.25)) { index = i }
        // the last move's effects have finished: drop them, so nothing keeps ticking
        fx.removeAll()
        let move = MoveFx.of(b.skill)
        let strikes = b.damage > 0 || b.dodged || b.kind == "attack" || b.kind == "ultimate"
        // an ultimate first: the stage dims and leans in, its name sweeps across and out
        if b.kind == "ultimate" {
            withAnimation(.smooth(duration: 0.3 * pace)) { ultimateBy = b.pet }
            withAnimation(.snappy(duration: 0.28 * pace)) { sweep = b.skillName }
            Sound.reveal.play(volume: 0.5)
            try await Task.sleep(for: .seconds(0.55 * pace))
            withAnimation(.snappy(duration: 0.24 * pace)) { sweep = nil }
            try await Task.sleep(for: .seconds(0.12 * pace))
        }
        shooting = move.way != .dash
        if strikes, move.way != .onSelf { lunge = b.pet }
        try await Task.sleep(for: .seconds((shooting ? 0.12 : 0.22) * pace))
        // the shot flies (or drops) and the hit waits for it to land
        if strikes, let shot = move.shot, move.way == .shoot || move.way == .drop {
            let flight = (move.way == .drop ? 0.34 : 0.3) * pace
            move.launchSound?.play(volume: 0.4)
            for lane in 0..<move.count {
                addFx(.flight(fromPet: b.pet, drop: move.way == .drop, lane: lane - move.count / 2, duration: flight),
                      shot, height: shot.frames == 9 || shot.name == "icespear" ? 64 : 56)
                if move.count > 1 { try await Task.sleep(for: .seconds(0.07 * pace)) }
            }
            try await Task.sleep(for: .seconds(flight))
        }
        // what blooms: on the target when it lands, on itself for a guard or a rest
        if move.way == .onSelf || b.damage > 0 { move.hitSound?.play(volume: 0.42) }
        if let bloom = move.hit, move.way == .onSelf || b.damage > 0 {
            addFx(.bloom(onPet: move.way == .onSelf ? b.pet : !b.pet), bloom, height: bloomHeight(bloom, big: move.big))
        }
        if b.damage > 0 {
            knock = heavyHit(b) ? 1.6 : 1
            struck = b.pet
            if b.pet { bossHit += 1 } else { petHit += 1 }
            popNumber(onBoss: b.pet, b)
            (b.crit || b.kind == "ultimate" || bossKO || petKO ? Sound.crit : Sound.hit).play(volume: b.pet ? 0.6 : 0.45)
        } else if b.dodged {
            if b.pet { bossDodge += 1 } else { petDodge += 1 }
            popNumber(onBoss: b.pet, b)
            Sound.dodge.play(volume: 0.4)
        } else if b.heal > 0 {
            popNumber(onBoss: !b.pet, b)
        }
        if heavy {
            flashTint = b.crit ? Color(red: 1, green: 0.86, blue: 0.45)
                : b.effectiveness > 1.2 ? Color(red: 0.62, green: 0.94, blue: 0.77) : .white
            quake += 1
        }
        withAnimation(.snappy(duration: 0.3)) { setBars(b) }
        // Hit-stop: the attacker stays in the lunge for a breath (the heavy ones longer), and the flash ends.
        try await Task.sleep(for: .seconds(heavy ? 0.12 : 0.06))
        struck = nil
        lunge = nil
        if ultimateBy != nil { withAnimation(.smooth(duration: 0.4)) { ultimateBy = nil } }
        withAnimation(.easeOut(duration: 0.6).delay(0.35 * pace)) { petLag = petHP; bossLag = bossHP }
        if bossKO || petKO {
            // The finish keeps full speed even at 2×: it's the one beat worth watching.
            try await knockOut(boss: bossKO)
        } else {
            try await Task.sleep(for: .seconds((b.kind == "ultimate" ? 1.3 : 0.95) * pace))
        }
    }

    /// The KO, in slow motion: a held breath, the fallen one flickers white three times, then goes (the foe bursts
    /// into smoke; the pet slumps grey). If the pet won, it hops twice.
    private func knockOut(boss: Bool) async throws {
        falling = boss
        if reduceMotion {
            if boss { bossDown = true } else { petDown = true }
            return
        }
        try await Task.sleep(for: .seconds(0.35))
        for _ in 0..<3 {
            blink = true
            try await Task.sleep(for: .seconds(0.06))
            blink = false
            try await Task.sleep(for: .seconds(0.11))
        }
        withAnimation(.smooth(duration: 0.5)) {
            if boss { bossDown = true } else { petDown = true }
        }
        try await Task.sleep(for: .seconds(0.55))
        if boss {
            addFx(.bloom(onPet: true), .sparks, height: 170)
            Sound.star.play(volume: 0.45)
            for _ in 0..<2 {
                cheer += 1
                try await Task.sleep(for: .seconds(0.35))
            }
        }
    }

    /// A blow worth a jolt: a crit, an ultimate, a super-effective hit or the one that ends it.
    private func heavyHit(_ b: Beat) -> Bool {
        b.damage > 0 && (b.crit || b.kind == "ultimate" || b.effectiveness > 1.2 || (b.hp.last ?? 1) <= 0 || (b.hp.first ?? 1) <= 0)
    }

    private func addFx(_ kind: FxItem.Kind, _ sheet: FxSheet, height: CGFloat) {
        fxSerial += 1
        fx.append(.init(id: fxSerial, kind: kind, sheet: sheet, height: height))
        // the old ones have long finished playing
        if fx.count > 8 { fx.removeFirst(fx.count - 8) }
    }

    private func bloomHeight(_ s: FxSheet, big: Bool) -> CGFloat {
        let base: CGFloat = switch s.name {
        case "slash": 120
        case "thunder": 110
        case "shield": 170
        case "splash": 128
        default: 112
        }
        return big ? base * 1.35 : base
    }

    /// A number (or 闪开了 / +heal) pops over one side. Only the last few are kept; older ones have long faded.
    private func popNumber(onBoss: Bool, _ b: Beat) {
        popSerial += 1
        pops.append(.init(id: popSerial, onBoss: onBoss, beat: b, weak: onBoss && b.pet && b.damage > 0 && weakBonus > 0))
        if pops.count > 6 { pops.removeFirst(pops.count - 6) }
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
        ultimateBy = nil
        sweep = nil
        cardsIn = true
        entered = true
        player?.cancel()
        fx = []
        finished()
    }
}

/// One number over a fighter: it pops in with a springy overshoot (a crit slams in bigger and tilted), hangs a moment,
/// then floats up and fades. With Reduce Motion it only fades in and out where it is.
private struct DamagePop: View {
    struct Item: Identifiable, Equatable {
        let id: Int
        /// Drawn over the foe (else over the pet).
        let onBoss: Bool
        let beat: Beat
        /// The pet's hit while the week's weakness is on: drawn gold.
        var weak = false
    }

    struct Frame {
        var scale: CGFloat = 0.3
        var y: CGFloat = 0
        var opacity: Double = 0
    }

    let item: Item
    @State private var go = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var big: Bool { item.beat.crit && !item.beat.dodged && item.beat.damage > 0 }

    var body: some View {
        label
            .fixedSize()
            .rotationEffect(.degrees(big && !reduceMotion ? -8 : 0))
            .keyframeAnimator(initialValue: Frame(), trigger: go) { [reduceMotion, big] content, f in
                content
                    .scaleEffect(reduceMotion ? 1 : (big ? f.scale * 1.15 : f.scale))
                    .offset(y: reduceMotion ? 0 : f.y)
                    .opacity(f.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    CubicKeyframe(1.35, duration: 0.1)
                    SpringKeyframe(1, duration: 0.35, spring: .bouncy)
                    LinearKeyframe(1, duration: 0.3)
                    CubicKeyframe(0.85, duration: 0.4)
                }
                KeyframeTrack(\.y) {
                    SpringKeyframe(-26, duration: 0.3, spring: .snappy)
                    LinearKeyframe(-34, duration: 0.45)
                    CubicKeyframe(-78, duration: 0.4)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: 0.05)
                    LinearKeyframe(1, duration: 0.75)
                    CubicKeyframe(0, duration: 0.35)
                }
            }
            .onAppear { go = true }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var label: some View {
        let b = item.beat
        if b.dodged {
            Text("闪开了").font(PixelFont.font(20)).foregroundStyle(.white)
                .shadow(color: Paper.ink, radius: 0, y: 2)
        } else if b.heal > 0, b.pet != item.onBoss {
            Text("+\(b.heal)").font(PixelFont.font(30).monospacedDigit())
                .foregroundStyle(Color(red: 0.55, green: 1, blue: 0.7))
                .shadow(color: Paper.ink, radius: 0, y: 3)
        } else {
            Text("-\(b.damage)")
                .font(PixelFont.font(b.crit ? 44 : 34).monospacedDigit())
                .foregroundStyle(b.crit || item.weak ? ItemLook.gold : .white)
                .shadow(color: Paper.ink, radius: 0, y: 3)
        }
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
    /// Plus: the pet's one line about this fight (written by the server once, kept); nothing shows until it arrives.
    var line: (() async -> String?)?
    var prepare: (() -> Void)?
    var showsField = true
    @State private var words: String?
    @State private var arrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if showsField { BattleField(dim: true, type: foe.bossType).ignoresSafeArea() }
            if replay.won && !reduceMotion {
                Fireworks().ignoresSafeArea()
                ConfettiBurst().ignoresSafeArea()
            }

            GeometryReader { geo in
                ScrollView {
                    result
                        .frame(minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .sensoryFeedback(replay.won ? .success : .warning, trigger: arrived)
        .sound(replay.won ? .win : .soft, trigger: arrived)
        .task {
            arrived = true
            if let text = await line?(), !Task.isCancelled {
                withAnimation(reduceMotion ? nil : Motion.base) { words = text }
            }
        }
    }

    private var result: some View {
        VStack(spacing: 18) {
            HStack {
                Spacer()
                CloseButton(action: close)
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 0)
            LivePet(look: .init(display), size: 128, mood: replay.won ? .happy : .sleepy)
            Spacer(minLength: 0)
            Text(replay.won ? "赢了！" : "差一点！")
                .font(PixelFont.font(40))
                .foregroundStyle(replay.won ? ItemLook.gold : .white)
                .shadow(color: Paper.ink, radius: 0, x: 3, y: 3)
            VStack(spacing: 10) {
                if replay.won {
                    row(icon: "Turns", Text("\(Int(replay.turns)) 回合"))
                    if let best = bestHit { row(icon: "Explosion", Text("\(best.name) −\(best.damage)")) }
                } else if let hp = replay.log.last?.hp.last, let maxHp = replay.maxHp.last, maxHp > 0 {
                    damageRow(hp: hp, maxHP: maxHp)
                }
                if let w = replay.weakness, w.bonus > 0 { row(icon: EchoLook.pixel(w.echo), Text("弱点 +\(w.bonus)%")) }
            }
            .padding(.horizontal, 20)
            if let words {
                Text("“\(words)”")
                    .font(.system(.body, design: .serif).italic())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 32)
                    .transition(.opacity.combined(with: .offset(y: 6)))
            }
            HStack(spacing: 10) {
                if let share, replay.won {
                    ShareCardButton(view: share, kind: .boss(replay))
                        .frame(width: 52, height: 52)
                        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
                }
                Button(action: replayAgain) {
                    HStack(spacing: 8) {
                        PixelIcon(name: "Turns", size: 22)
                        Text("再看一遍").font(.subheadline.weight(.heavy))
                    }
                    .foregroundStyle(Paper.ink)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
                }
                .buttonStyle(PressScale())
                Button(action: prepare ?? close) {
                    LeatherLabel(text: prepare == nil ? Text("好") : Text("调整战术"))
                }
                    .buttonStyle(PressScale())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
    }

    private func row(icon: String, _ text: Text) -> some View {
        HStack(spacing: 10) {
            PixelIcon(name: icon, size: 26)
            text.font(.body.weight(.heavy).monospacedDigit())
        }
        .foregroundStyle(Paper.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 6)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    private func damageRow(hp: Double, maxHP: Double) -> some View {
        let remaining = min(maxHP, max(0, hp))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                PetFigure(look: foe, size: 34).scaleEffect(x: -1)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(replay.opponentName).font(.subheadline.weight(.heavy))
                    Text("剩余体力").font(.caption).foregroundStyle(Paper.soft)
                }
                Spacer(minLength: 0)
                Text("\(Int(remaining.rounded()))/\(Int(maxHP.rounded()))")
                    .font(.headline.monospacedDigit())
            }
            PixelBar(value: remaining / maxHP, color: Paper.fire, segments: 20, height: 10)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .foregroundStyle(Paper.ink)
        .padding(14)
        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 6)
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
        .glassCircle()
        .accessibilityLabel(Text("关闭"))
    }
}
