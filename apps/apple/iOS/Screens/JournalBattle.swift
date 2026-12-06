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

    var body: some View {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "对战")
                bossCard
                if pendingType != nil, let prep = view.prep { PrepStrip(days: view.calendar.suffix(7).map { (date: $0.date, quality: $0.quality) }, bonus: prep.bonus, most: prep.max, counted: Set(prep.counted)) }
                loadout
                if let c = view.challenge {
                    ChallengeCard(challenge: .init(kind: c.kind, name: c.name, goal: c.goal, week: c.week, done: c.done, item: c.item, itemName: c.itemName, today: c.today))
                        .environment(\.colorScheme, .light)
                }
                if let f = model.friends {
                    defence(f)
                    if !f.recent.isEmpty { recent(f) }
                }
            }
        .foregroundStyle(Paper.ink)
        .environment(\.colorScheme, .light)
        .task { if model.friends == nil { await model.loadFriends() } }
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
        return Button { model.showBattle = true } label: {
            HStack(spacing: 14) {
                PetFigure(look: .wild(id: id, caught: true), size: 84)
                    .scaleEffect(x: -1)
                    .background(Circle().fill(tint.opacity(0.18)).frame(width: 92, height: 92))
                VStack(alignment: .leading, spacing: 6) {
                    Text(bossTitle(type)).font(.headline).lineLimit(1)
                    if pendingType != nil {
                        HStack(spacing: 6) {
                            Circle().fill(tint).frame(width: 8, height: 8)
                            Text(typeName(type)).font(.subheadline.weight(.semibold)).foregroundStyle(Paper.soft)
                            if let d = daysLeft {
                                Text(d == 0 ? "今天" : "\(d) 天后").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Paper.fire)
                            }
                        }
                    } else if let b = view.battle {
                        (b.won ? Text("赢了 · \(b.turns) 回合") : Text("差一点 · \(b.turns) 回合"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(b.won ? Paper.good : Paper.soft)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: pendingType != nil ? "bolt.shield.fill" : "play.fill")
                    .font(.title2)
                    .foregroundStyle(pendingType != nil ? Paper.fire : Paper.soft)
            }
            .paperCard()
        }
        .buttonStyle(PressScale())
        .accessibilityHint(pendingType != nil ? Text("迎战") : Text("回放"))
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
        VStack(alignment: .leading, spacing: 10) {
            Button { model.showBattle = true } label: {
                HStack(spacing: 6) {
                    ForEach(view.loadout, id: \.self) { skill in
                        Text(view.skillNames.additionalProperties[skill] ?? skill)
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 8).padding(.vertical, 7)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(Paper.well.opacity(0.55)))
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
        .paperCard(padding: 10)
    }

    // MARK: Friends

    /// How it holds the ring when a friend challenges it.
    private func defence(_ f: FriendsView) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "shield.lefthalf.filled").font(.title3).foregroundStyle(Paper.soft)
                .accessibilityLabel(Text("守擂"))
            PaperTactics(selected: f.defence.rawValue, names: f.tacticNames.additionalProperties) { t in
                Task { await model.setDefence(t) }
            }
        }
        .paperCard(padding: 10)
    }

    private func recent(_ f: FriendsView) -> some View {
        VStack(spacing: 0) {
            ForEach(f.recent, id: \.id) { spar in
                SparRow(spar: spar, look: f.friends.first { $0.id == spar.friendId }.map(\.look) ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false)) {
                    model.sparShown = spar
                } react: { emoji in
                    Task { await model.react(spar.id, emoji: emoji) }
                }
                if spar.id != f.recent.last?.id { Divider().overlay(Paper.well).padding(.leading, 60) }
            }
        }
        .paperCard(padding: 6)
    }
}

/// The three tactics as a segmented row on paper; the chosen one carries a filled pill that slides between them.
struct PaperTactics: View {
    let selected: String
    let names: [String: String]
    let pick: (String) -> Void
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(["aggressive", "balanced", "cautious"], id: \.self) { tactic in
                let on = selected == tactic
                Button { pick(tactic) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: TacticLook.symbol(tactic)).font(.caption.weight(.bold))
                        Text(names[tactic] ?? tactic).font(.subheadline.weight(.heavy)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .foregroundStyle(on ? Color.white : Paper.soft)
                    .background {
                        if on { Capsule().fill(TacticLook.color(tactic)).matchedGeometryEffect(id: "on", in: space) }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Paper.well.opacity(0.45)))
        .animation(reduceMotion ? nil : Motion.pop, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Getting ready (docs/design/26): the last seven days as seven dots, filled by how that day went against its own usual,
/// the days that count in the fight ringed; and what they add to the fight, rising as the ringed dots fill.
struct PrepStrip: View {
    let days: [(date: String, quality: Int)]
    let bonus: Int
    let most: Int
    let counted: Set<String>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.element.date) { i, day in
                VStack(spacing: 5) {
                    ZStack {
                        Circle().strokeBorder(Paper.soft.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: day.quality < 0 ? [2, 3] : []))
                        if day.quality >= 0 {
                            Circle().fill(Paper.good.opacity(0.25 + 0.75 * Double(day.quality) / 100)).padding(3)
                                .scaleEffect(shown || reduceMotion ? 1 : 0.2)
                                .animation(reduceMotion ? nil : Motion.pop.delay(Double(i) * 0.04), value: shown)
                        }
                        if counted.contains(day.date) {
                            Circle().strokeBorder(Paper.fire, lineWidth: 2)
                        }
                    }
                    .frame(width: 26, height: 26)
                    Text(Self.weekday(day.date)).font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
                }
                .frame(maxWidth: .infinity)
            }
            HStack(spacing: 3) {
                Image(systemName: "bolt.fill").font(.caption.weight(.bold))
                Text(verbatim: "+\(bonus)%").font(.subheadline.weight(.heavy).monospacedDigit()).contentTransition(.numericText())
            }
            .foregroundStyle(bonus > 0 ? Paper.fire : Paper.soft)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Capsule().fill(Paper.well.opacity(0.45)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("战前状态 +\(bonus)%，最多 \(most)%"))
        }
        .paperCard(padding: 12)
        .onAppear { shown = true }
        .animation(reduceMotion ? nil : Motion.slow, value: bonus)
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
