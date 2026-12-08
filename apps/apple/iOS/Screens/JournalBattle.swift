import PulselingKit
import SwiftUI

/// Its fights, on its own page of the journal (docs/design/20: battles happen on the island, the book keeps the record
/// and the kit): this week's boss (or how the last one went), what it brings to the fight, the week's challenge, how it
/// holds the ring against friends, and recent spars. Everything that starts a fight opens the battle screen; this only
/// sets things up. On the journal's paper, in its light inks; it sits inside the page's own scroll.
struct JournalBattle: View {
    @Bindable var model: AppModel
    let view: PetView
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var statsShown = false

    var body: some View {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "对战")
                bossCard
                weaknessCard
                power
                if pendingType != nil, let prep = view.prep { PrepStrip(days: view.calendar.suffix(7).map { (date: $0.date, quality: $0.quality) }, bonus: prep.bonus, most: prep.max, counted: Set(prep.counted),
                                                                    charges: prep.charges.map { PrepStrip.Charges(rest: $0.rest, power: $0.power, walk: $0.walk, heal: prep.heal ?? 0, lead: prep.lead ?? 0) }) }
                loadout
                if let c = view.challenge { challenge(kind: c.kind, name: c.name, week: c.week, today: c.today, done: c.done, item: c.item, itemName: c.itemName) }
                if let f = model.friends {
                    defence(f)
                    if !f.recent.isEmpty { recent(f) }
                }
            }
        .foregroundStyle(Paper.ink)
        .environment(\.colorScheme, .light)
        .task { if model.friends == nil { await model.loadFriends() } }
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            statsShown = true
        }
    }

    // MARK: Boss

    private var pendingType: String? { BattleScreen.pendingType(view) }

    private var bossID: String {
        let type = pendingType ?? view.battle?.opponentType ?? "ground"
        return view.roster.first { $0.element == type }?.id ?? "pebble"
    }

    /// This week's boss, waiting (its type and how long until it comes), or the last fight with a replay.
    private var bossCard: some View {
        let type = pendingType ?? view.battle?.opponentType ?? "ground"
        let id = view.roster.first { $0.element == type }?.id ?? "pebble"
        let tint = Palette.type(type)
        let waiting = pendingType != nil
        return Button { model.showBattle = true } label: {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    PetFigure(look: .wild(id: id, caught: true), size: 72)
                        .scaleEffect(x: -1)
                        .frame(width: 92, height: 92)
                        .pixelBox(fill: tint.opacity(0.22), border: Paper.soft.opacity(0.6), notch: 4)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(bossTitle(type)).font(PixelFont.font(18)).lineLimit(1)
                        if waiting {
                            HStack(spacing: 8) {
                                PixelPill(text: typeName(type), color: tint)
                                if let d = daysLeft {
                                    Text(d == 0 ? "今天" : "\(d) 天后").font(PixelFont.font(14)).foregroundStyle(Paper.fire)
                                }
                            }
                            if let d = daysLeft {
                                PixelBar(value: Double(7 - min(7, d)) / 7, color: Paper.fire, segments: 7, height: 10)
                                    .animation(reduceMotion ? nil : Motion.slow, value: d)
                            }
                        } else if let b = view.battle {
                            HStack(spacing: 8) {
                                PixelGlyph(kind: b.won ? .star : .question, color: b.won ? ItemLook.gold : Paper.soft, size: 16)
                                (b.won ? Text("赢了 · \(b.turns) 回合") : Text("差一点 · \(b.turns) 回合"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(b.won ? Paper.good : Paper.soft)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                LeatherLabel(icon: waiting ? "Kunai" : "Scroll", text: waiting ? Text("迎战") : Text("回放"))
            }
            .pixelCard()
        }
        .buttonStyle(PressScale())
        .accessibilityHint(waiting ? Text("迎战") : Text("回放"))
    }

    /// This week's weakness (docs/design/31): the habit that makes this boss easier, the gauge it has filled over the last
    /// seven days and what that adds on boss day. Symbols and blocks only; the gauge animates when it changes.
    private var weaknessCard: some View {
        let w = view.weakness
        let tint = Palette.type(w.echo)
        return VStack(alignment: .leading, spacing: 10) {
            PixelHead(icon: EchoLook.pixel(w.echo), title: Text("弱点"), right: "+\(w.bonus)% / \(w.max)%")
            HStack(spacing: 12) {
                PixelIcon(name: EchoLook.pixel(w.echo), size: 28)
                    .frame(width: 48, height: 48)
                    .pixelBox(fill: tint.opacity(0.22), border: Paper.soft.opacity(0.6), notch: 4)
                VStack(alignment: .leading, spacing: 8) {
                    PixelPill(text: typeName(w.echo), color: tint)
                    PixelBar(value: Double(w.blocks) / 10, color: tint, segments: 10, height: 12)
                        .animation(reduceMotion ? nil : Motion.slow, value: w.blocks)
                }
            }
            HStack(spacing: 6) {
                ForEach(Array(w.days.enumerated()), id: \.offset) { _, v in
                    Rectangle()
                        .fill(v > 0 ? tint.opacity(0.3 + 0.7 * Double(v) / 100) : Paper.well.opacity(0.45))
                        .overlay(Rectangle().strokeBorder(Paper.ink.opacity(v > 0 ? 0.7 : 0.25), lineWidth: 2))
                        .frame(maxWidth: 30).frame(height: 18)
                        .frame(maxWidth: .infinity)
                }
            }
            .animation(reduceMotion ? nil : Motion.slow, value: w.days)
        }
        .pixelCard()
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: "+\(w.bonus)%"))
    }

    /// Its five stats (the same bars as on its own page); tap one for what grows it.
    private var power: some View {
        VStack(alignment: .leading, spacing: 10) {
            PixelHead(icon: "Power", title: Text("战力"))
            StatBars(
                axes: view.display.stats.map { StatBars.Axis(id: $0.id, name: $0.name, value: $0.value) },
                color: Palette.type(view.display.starter.rawValue),
                shown: statsShown
            )
        }
        .pixelCard()
    }

    private func bossTitle(_ type: String) -> String {
        if pendingType == nil, let b = view.battle { return b.opponentName }
        return view.lastBossName.flatMap { view.battle?.opponentType == type ? $0 : nil }
            ?? String(localized: "\(typeName(type))系 Boss")
    }

    private func typeName(_ type: String) -> String {
        view.roster.first { $0.element == type }?.typeName ?? type
    }

    /// Days until the boss's date (0: today); nil without one.
    private var daysLeft: Int? {
        guard let p = view.bossPending, let data = try? JSONEncoder().encode(p),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = json["date"] as? String, let date = Self.day.date(from: text) else { return nil }
        let cal = Calendar.current
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: date)).day ?? 0)
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    // MARK: Loadout

    /// The four skills it brings and its tactic. Skills change in the battle screen's picker; the tactic right here.
    private var loadout: some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelHead(icon: "Kunai", title: Text("带去的招式"))
            Button { model.showBattle = true } label: {
                HStack(spacing: 8) {
                    ForEach(view.loadout, id: \.self) { skill in
                        VStack(spacing: 5) {
                            PixelIcon(name: SkillLook.pixel(skill), size: 30)
                                .frame(width: 46, height: 46)
                                .pixelBox(fill: Paper.well.opacity(0.35), border: Paper.soft.opacity(0.6), notch: 4)
                            Text(view.skillNames.additionalProperties[skill] ?? skill)
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(Paper.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            SkillStars(n: view.skillStars?.additionalProperties[skill], size: 7)
                        }
                        .frame(maxWidth: .infinity)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? nil : Motion.pop, value: view.loadout)
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(Text("招式：\(view.loadout.map { view.skillNames.additionalProperties[$0] ?? $0 }.joined(separator: "、"))"))
            PaperTactics(selected: view.tactic, names: view.tacticNames.additionalProperties) { t in
                Task { await model.setTactic(t) }
            }
        }
        .pixelCard()
    }

    // MARK: Challenge

    private static let challengeIcon: [String: String] = [
        "steps": "Boot", "stairs": "Arrow", "early": "Sun", "stand": "Helmet", "move": "Workout", "sleep": "Moon",
    ]

    /// The week's challenge: seven boxes (checked as the days are met, today ringed) and what it pays.
    private func challenge(kind: String, name: String, week: [Bool], today: Int, done: Bool, item: String, itemName: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PixelHead(icon: Self.challengeIcon[kind] ?? "Amulet", title: Text("本周挑战"), right: "\(week.filter { $0 }.count) / 7")
            Text(name).font(.subheadline.weight(.bold)).padding(.horizontal, 4)
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    let on = week[safe: i] ?? false
                    ZStack {
                        if on { PixelGlyph(kind: .check, color: .white, size: 14) }
                    }
                    .frame(maxWidth: 34).frame(height: 30).frame(maxWidth: .infinity)
                    .pixelBox(fill: on ? Paper.good : Paper.well.opacity(0.2), border: i == today ? ItemLook.gold : Paper.soft.opacity(on ? 0.8 : 0.4), notch: 2)
                }
                PixelIcon(name: ItemLook.pixel(item, kind: "treasure"), size: 26)
                    .frame(width: 40, height: 40)
                    .saturation(done ? 1 : 0)
                    .opacity(done ? 1 : 0.55)
                    .pixelBox(fill: ItemLook.gold.opacity(done ? 0.3 : 0.12), border: Paper.soft.opacity(0.5), notch: 2)
                    .accessibilityLabel(Text(itemName))
            }
        }
        .pixelCard()
    }

    // MARK: Friends

    /// How it holds the ring when a friend challenges it.
    private func defence(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelHead(icon: "Defend", title: Text("守擂"))
            PaperTactics(selected: f.defence.rawValue, names: f.tacticNames.additionalProperties, ids: TacticLook.all) { t in
                Task { await model.setDefence(t) }
            }
        }
        .pixelCard()
    }

    private func recent(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PixelHead(icon: "Spar", title: Text("最近切磋"), right: "\(f.recent.count)")
            ForEach(f.recent, id: \.id) { spar in
                SparRow(spar: spar, look: f.friends.first { $0.id == spar.friendId }.map(\.look) ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false)) {
                    model.sparShown = spar
                } react: { emoji in
                    Task { await model.react(spar.id, emoji: emoji) }
                }
                if spar.id != f.recent.last?.id { DottedRule().padding(.leading, 60) }
            }
        }
        .pixelCard(padding: 10)
    }
}

/// The three tactics as three pixel boxes; the chosen one is gold and sits a step higher.
struct PaperTactics: View {
    let selected: String
    let names: [String: String]
    /// The ids to choose between: the fight's tactics by default, or the spar tactics (assault, ambush, guard).
    var ids = ["aggressive", "balanced", "cautious"]
    let pick: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ids, id: \.self) { tactic in
                let on = selected == tactic
                Button { pick(tactic) } label: {
                    VStack(spacing: 4) {
                        PixelIcon(name: TacticLook.pixel(Self.look(tactic)), size: 28)
                        Text(names[tactic] ?? tactic).font(.footnote.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(Paper.ink)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .pixelBox(fill: on ? ItemLook.gold : Paper.well.opacity(0.3), border: on ? Paper.ink : Paper.soft.opacity(0.55), notch: 4)
                    .offset(y: on ? -2 : 0)
                    .shadow(color: on ? Paper.ink.opacity(0.35) : .clear, radius: 0, y: 3)
                }
                .buttonStyle(PressScale())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : Motion.pop, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
    }

    /// The engine's names (aggressive / balanced / cautious) as the looks' (assault / ambush / guard).
    private static func look(_ tactic: String) -> String {
        switch tactic {
        case "aggressive", "assault": "assault"
        case "balanced", "ambush": "ambush"
        default: "guard"
        }
    }
}

/// Getting ready (docs/design/26): the last seven days as seven boxes, filled by how that day went against its own usual,
/// the days that count in the fight ringed in gold; and what they add to the fight, rising as the ringed boxes fill.
struct PrepStrip: View {
    /// The three charges (board ㊿), 0–100, and what they give on the day.
    struct Charges: Equatable { let rest: Int, power: Int, walk: Int, heal: Int, lead: Int }

    let days: [(date: String, quality: Int)]
    let bonus: Int
    let most: Int
    let counted: Set<String>
    var charges: Charges? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PixelHead(icon: "Ready", title: Text("战前状态"), right: "+\(bonus)% / \(most)%")
            HStack(spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.element.date) { i, day in
                    VStack(spacing: 5) {
                        ZStack {
                            if day.quality < 0 {
                                Rectangle().strokeBorder(Paper.soft.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                            } else {
                                Rectangle().fill(Paper.good.opacity(0.25 + 0.75 * Double(day.quality) / 100))
                                    .overlay(Rectangle().strokeBorder(Paper.ink.opacity(0.7), lineWidth: 2))
                                    .scaleEffect(shown || reduceMotion ? 1 : 0.2)
                                    .animation(reduceMotion ? nil : Motion.pop.delay(Double(i) * 0.04), value: shown)
                            }
                            if counted.contains(day.date) {
                                Rectangle().strokeBorder(ItemLook.gold, lineWidth: 3).padding(-3)
                            }
                        }
                        .frame(maxWidth: 30).frame(height: 28)
                        Text(Self.weekday(day.date)).font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
                    }
                    .frame(maxWidth: .infinity)
                }
                HStack(spacing: 4) {
                    PixelIcon(name: "Power", size: 20)
                    Text(verbatim: "+\(bonus)%").font(PixelFont.font(15)).monospacedDigit().contentTransition(.numericText())
                }
                .foregroundStyle(bonus > 0 ? Paper.fire : Paper.soft)
                .padding(.horizontal, 8).frame(height: 36)
                .pixelBox(fill: Paper.well.opacity(0.3), border: Paper.soft.opacity(0.55), notch: 4)
                .padding(.bottom, 16)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("战前状态 +\(bonus)%，最多 \(most)%"))
            }
            if let charges {
                HStack(spacing: 10) {
                    meter("bed.double.fill", "回血", charges.rest, value: "+\(charges.heal)%", tint: Palette.type("water"))
                    meter("figure.run", "攻击", charges.power, value: "+\(bonus)%", tint: Paper.fire)
                    meter("shoeprints.fill", "先手", charges.walk, value: "×\(charges.lead)", tint: Palette.type("grass"))
                }
                .animation(reduceMotion ? nil : Motion.slow, value: charges)
            }
        }
        .pixelCard()
        .onAppear { shown = true }
        .animation(reduceMotion ? nil : Motion.slow, value: bonus)
    }

    /// One charge: its habit, its name, how full, what it gives.
    private func meter(_ icon: String, _ name: LocalizedStringKey, _ fill: Int, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.caption.weight(.semibold))
                Text(name).font(.caption.weight(.semibold))
                Spacer(minLength: 0)
                Text(verbatim: value).font(.caption.monospacedDigit().weight(.bold)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
            }
            .foregroundStyle(fill > 0 ? Paper.ink : Paper.soft)
            PixelBar(value: Double(fill) / 100, color: tint, segments: 5, height: 10)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func weekday(_ date: String) -> String {
        guard let d = parser.date(from: date) else { return "" }
        let symbols = Calendar.current.veryShortWeekdaySymbols
        return symbols[Calendar.current.component(.weekday, from: d) - 1]
    }
}
