import PulselingKit
import SwiftUI

/// 切磋 on the wrist (docs/design/04: "手表上的操作：选战术 + 蓄力"): a friend from the list, one of three tactics
/// (their last defences shown above, the read), wind up with the crown, then the three moments of the fight and the
/// result. The full replay is on the phone.
struct WatchFriendsPage: View {
    @Bindable var model: WatchModel
    @State private var opened: GiftOpened?
    @State private var opening: String?

    var body: some View {
        List {
            if let f = model.friends {
                // Friends' gifts, wrapped: tap to open.
                ForEach(f.gifts, id: \.id) { gift in
                    Button {
                        guard opening == nil else { return }
                        opening = gift.id
                        Task {
                            opened = await model.openGift(gift)
                            opening = nil
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "gift.fill")
                                .font(.title3)
                                .foregroundStyle(gift.rare ? Color.yellow : Color.pink)
                                .symbolEffect(.wiggle, options: .repeating, isActive: opening == gift.id)
                                .frame(width: 38, height: 38)
                            Text(gift.fromName).font(.headline).lineLimit(1)
                        }
                    }
                    .listRowBackground(RoundedRectangle(cornerRadius: 14).fill((gift.rare ? Color.yellow : Color.pink).opacity(0.18)))
                }
                // Friends' big moments: tap to cheer.
                ForEach(f.news.prefix(3), id: \.key) { n in
                    Button { Task { await model.cheer(n.key) } } label: {
                        HStack(spacing: 8) {
                            // Whose news: their pet, with the heart on its shoulder.
                            let who = f.friends.first { $0.id == n.friendId }
                            PetFigure(look: .pet(starter: who?.starter ?? "grass", stage: who?.stage ?? "baby", variant: who?.form ?? who?.variant, shiny: false), size: 34)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: n.cheered ? "heart.fill" : "heart")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.pink)
                                        .contentTransition(.symbolEffect(.replace))
                                        .symbolEffect(.bounce, value: n.cheered)
                                        .offset(x: 4, y: 2)
                                }
                                .frame(width: 38)
                            Text(n.text).font(.footnote).lineLimit(2)
                        }
                    }
                    .disabled(n.cheered)
                    .sensoryFeedback(.success, trigger: n.cheered)
                }
                ForEach(f.friends, id: \.id) { friend in
                    NavigationLink {
                        WatchSpar(model: model, friend: friend, names: f.tacticNames.additionalProperties)
                    } label: {
                        HStack(spacing: 8) {
                            TogetherRing(friend: friend)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(friend.name).font(.headline).lineLimit(1)
                                Text("\(friend.wins)–\(friend.losses)").font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if friend.giftedToday { Image(systemName: "gift.fill").font(.caption).foregroundStyle(.pink) }
                            if friend.wavedToday { Image(systemName: "hand.wave.fill").font(.caption).foregroundStyle(.orange) }
                            if friend.sparredToday { Image(systemName: "checkmark").foregroundStyle(.secondary) }
                        }
                    }
                    .disabled(friend.sparredToday || f.sparsLeft == 0)
                    .sensoryFeedback(.success, trigger: friend.togetherClaimed) { _, claimed in claimed }
                    .swipeActions(edge: .trailing) {
                        // This week's walk together closed: take it (the ring turns to a check).
                        if friend.previousReward == true || (friend.togetherSteps >= friend.togetherGoal && !friend.togetherClaimed) {
                            Button { Task { await model.claimTogether(friend.id) } } label: { Image(systemName: "figure.walk") }
                                .tint(.yellow)
                        }
                        if !friend.giftedToday {
                            Button { Task { await model.sendGift(friend.id) } } label: { Image(systemName: "gift.fill") }
                                .tint(.pink)
                        }
                        if !friend.wavedToday {
                            Button { Task { await model.wave(friend.id) } } label: { Image(systemName: "hand.wave.fill") }
                                .tint(.orange)
                        }
                    }
                }
            }
        }
        .navigationTitle("切磋")
        .task { await model.loadFriends() }
        .animation(.spring(duration: 0.4, bounce: 0.3), value: model.friends?.gifts.map(\.id))
        .sheet(item: $opened) { o in WatchGiftReveal(opened: o) }
    }
}

/// This week's walk together with a friend around their pet: your steps and theirs filling one ring as the row
/// appears; gold once it closes, a check once it's taken.
private struct TogetherRing: View {
    let friend: Friend
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var progress: Double { min(1, Double(friend.togetherSteps) / Double(max(1, friend.togetherGoal))) }
    private var closed: Bool { friend.togetherSteps >= friend.togetherGoal }

    var body: some View {
        PetFigure(look: .pet(starter: friend.starter, stage: friend.stage, variant: friend.form ?? friend.variant, shiny: false), size: 34)
            .frame(width: 44, height: 44)
            .background {
                ZStack {
                    Circle().stroke(.white.opacity(0.15), lineWidth: 3)
                    Circle().trim(from: 0, to: shown ? progress : 0)
                        .stroke(closed ? Color.yellow : Color.green, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .padding(1.5)
                // Closed and not yet taken: a soft gold glow (swipe the row to take it).
                .shadow(color: .yellow.opacity(closed && !friend.togetherClaimed && shown ? 0.7 : 0), radius: 4)
            }
            .overlay(alignment: .bottomTrailing) {
                if friend.togetherClaimed {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.black, .yellow)
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.35), value: friend.togetherClaimed)
            .onAppear {
                if reduceMotion { shown = true } else { withAnimation(.smooth(duration: 0.9).delay(0.15)) { shown = true } }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(friend.togetherSteps.formatted()) / \(friend.togetherGoal.formatted())"))
            .accessibilityAddTraits(friend.togetherClaimed ? .isSelected : [])
    }
}

private struct WatchSpar: View {
    @Bindable var model: WatchModel
    let friend: Friend
    let names: [String: String]

    enum Stage { case pick, charge, fight, result }
    @State private var stage = Stage.pick
    @State private var attack = "assault"
    @State private var charge = 0.0
    @State private var spar: SparSummary?
    @State private var failures = 0

    var body: some View {
        ZStack {
            switch stage {
            case .pick: pick
            case .charge: wind
            case .fight, .result:
                if let spar, let replay = spar.replay {
                    WatchFight(replay: replay, pet: model.petLook, foe: .pet(starter: friend.starter, stage: friend.stage, variant: friend.form ?? friend.variant, shiny: false)) {
                        withAnimation(.spring(duration: 0.5, bounce: 0.3)) { stage = .result }
                    }
                    .opacity(stage == .fight ? 1 : 0)
                    if stage == .result { result(spar).transition(.opacity.combined(with: .scale(scale: 0.9))) }
                }
            }
        }
        .navigationBarBackButtonHidden(stage == .fight)
    }

    /// Three tactics, top to bottom; their last defences above.
    private var pick: some View {
        VStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(Array(friend.defenceHistory.prefix(5).enumerated()), id: \.offset) { i, t in
                    Image(systemName: TacticLook.symbol(t.rawValue)).foregroundStyle(TacticLook.color(t.rawValue)).opacity(1 - Double(i) * 0.16)
                }
            }
            .font(.system(size: 11, weight: .bold))
            ForEach(TacticLook.all, id: \.self) { t in
                Button {
                    attack = t
                    withAnimation(.smooth) { stage = .charge }
                } label: {
                    Label(names[t] ?? t, systemImage: TacticLook.symbol(t)).frame(maxWidth: .infinity, alignment: .leading)
                }
                .tint(TacticLook.color(t))
            }
        }
    }

    /// The crown winds up the arc like the boss; tap to fight.
    private var wind: some View {
        ZStack {
            ChargeArc().stroke(.white.opacity(0.15), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            ChargeArc().trim(from: 0, to: charge)
                .stroke(TacticLook.color(attack), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .animation(.snappy, value: charge)
            VStack(spacing: 6) {
                Image(systemName: TacticLook.symbol(attack)).font(.title2.weight(.bold)).foregroundStyle(TacticLook.color(attack))
                Text("+\(Int((charge * 6).rounded()))%")
                    .font(.title3.weight(.black).monospacedDigit())
                    .contentTransition(.numericText(value: charge))
                Button { Task { await go() } } label: {
                    if model.busy { ProgressView() } else { Text("开打") }
                }
                .font(.headline.weight(.black))
                .tint(TacticLook.color(attack))
                .disabled(model.busy)
                .modifier(Recoil(trigger: failures))
            }
            .padding(.horizontal, 18)
        }
        .focusable()
        .digitalCrownRotation($charge, from: 0, through: 1, by: 0.05, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .sensoryFeedback(.success, trigger: charge >= 1) { _, full in full }
        .sensoryFeedback(.error, trigger: failures)
    }

    private func result(_ spar: SparSummary) -> some View {
        let won = spar.won == true
        return ZStack {
            if won { ConfettiBurst() }
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: TacticLook.symbol(spar.attack.rawValue)).foregroundStyle(TacticLook.color(spar.attack.rawValue))
                        .scaleEffect(spar.guess == .me ? 1.25 : 0.85)
                    Image(systemName: TacticLook.symbol(spar.defence.rawValue)).foregroundStyle(TacticLook.color(spar.defence.rawValue))
                        .scaleEffect(spar.guess == .them ? 1.25 : 0.85)
                }
                .font(.title3.weight(.bold))
                PetFigure(look: model.petLook, size: 76, action: won ? .happy : .sleepy)
                Text(won ? "赢了！" : "差一点！").font(.title3.weight(.black))
            }
        }
        .sensoryFeedback(won ? .success : .warning, trigger: stage)
    }

    private func go() async {
        guard let s = await model.spar(friend.id, attack: attack, charge: charge) else {
            failures += 1
            return
        }
        spar = s
        withAnimation(.smooth) { stage = .fight }
    }
}

/// The three biggest moments of a fight (the pet's best hit, the other side's best hit, the last blow) with sparks,
/// knock-back and the numbers; then `done`. Shared by spars (and the same look as the boss page).
struct WatchFight: View {
    let replay: BattleReplay
    let pet: PetFigure.Look
    let foe: PetFigure.Look
    let done: () -> Void

    @State private var beat = -1
    @State private var foeHit = 0
    @State private var petHit = 0
    @State private var petHP = 1.0
    @State private var foeHP = 1.0

    private struct Moment {
        let pet: Bool
        let damage: Int
        let crit: Bool
        let dodged: Bool
        let hp: [Double]
        let heal: Int
        var support: Bool { !dodged && damage == 0 }
        var targetPet: Bool { support ? pet : !pet }
        var label: String {
            if dodged { return String(localized: "闪开了") }
            if heal > 0 && support { return "+\(heal)" }
            return support ? String(localized: "防守") : "-\(damage)"
        }
    }

    private var beats: [Moment] {
        let all = replay.log.enumerated().map { i, e in
            (i, Moment(pet: e.side.rawValue == "pet", damage: Int(e.damage.rounded()), crit: e.crit, dodged: e.dodged, hp: e.hp, heal: Int(e.heal.rounded())))
        }
        let best = all.filter { $0.1.pet }.max { $0.1.damage < $1.1.damage }?.0
        let worst = all.filter { !$0.1.pet }.max { $0.1.damage < $1.1.damage }?.0
        let picks = Set([best, worst, all.last?.0].compactMap { $0 })
        return all.filter { picks.contains($0.0) }.map(\.1)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                bar(foeHP, Color(red: 1, green: 0.48, blue: 0.42))
                Spacer(minLength: 0)
                bar(petHP, Color(red: 0.24, green: 0.84, blue: 0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            PetFigure(look: foe, size: 70)
                .scaleEffect(x: -1)
                .modifier(Recoil(trigger: foeHit))
                .overlay { HitSparks(trigger: foeHit).frame(width: 110, height: 110) }
                .position(x: 128, y: 62)
            PetFigure(look: pet, size: 68)
                .modifier(Recoil(trigger: petHit))
                .overlay { HitSparks(trigger: petHit, cool: true).frame(width: 100, height: 100) }
                .position(x: 54, y: 118)
            if let b = beats[safe: beat] {
                Text(b.label)
                    .font(.system(size: b.crit ? 26 : 20, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(b.crit ? Color(red: 1, green: 0.85, blue: 0.35) : .white)
                    .id(beat)
                    .transition(.asymmetric(insertion: .scale(scale: 0.5).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                    .position(x: b.targetPet ? 54 : 128, y: b.targetPet ? 82 : 28)
            }
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: foeHit)
        .sound(.hit, trigger: foeHit)
        .sensoryFeedback(.impact(weight: .light), trigger: petHit)
        .task { await play() }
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

    private func play() async {
        try? await Task.sleep(for: .milliseconds(400))
        let maxHp = replay.maxHp
        for (i, m) in beats.enumerated() {
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.35, bounce: 0.3)) { beat = i }
            if !m.dodged && !m.support { if m.pet { foeHit += 1 } else { petHit += 1 } }
            petHP = max(0, (m.hp.first ?? 0) / max(1, maxHp.first ?? 1))
            foeHP = max(0, (m.hp.last ?? 0) / max(1, maxHp.last ?? 1))
            try? await Task.sleep(for: .seconds(1.2))
        }
        if !Task.isCancelled { done() }
    }
}

extension GiftOpened: @retroactive Identifiable {
    public var id: String { "\(item)-\(fromName)" }
}

/// What came out of the box: it pops in with a tap on the wrist.
private struct WatchGiftReveal: View {
    let opened: GiftOpened
    @State private var shown = false

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: opened.rare ? "sparkles" : "gift.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(opened.rare ? Color.yellow : Color.pink)
                .symbolEffect(.bounce, value: shown)
                .scaleEffect(shown ? 1 : 0.3)
            Text(opened.itemName).font(.title3.weight(.heavy)).multilineTextAlignment(.center)
                .opacity(shown ? 1 : 0)
            Text(opened.fromName).font(.footnote).foregroundStyle(.secondary)
        }
        .onAppear { withAnimation(.spring(duration: 0.45, bounce: 0.4)) { shown = true } }
        .sensoryFeedback(.success, trigger: shown)
    }
}
