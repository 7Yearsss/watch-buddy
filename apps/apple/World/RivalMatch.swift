import PulselingKit
import SwiftUI

struct RivalMatch: View {
    let pond: PondState
    let look: PetFigure.Look
    let send: (String, String?) -> Void
    var selected: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var impact = false
    @State private var detail = false
    @State private var sequence = 0
    @State private var flash = false
    @State private var reviewing = false

    private var match: PartnerDuel? { pond.duel }
    private var badges: Int { pond.bond?.rivals ?? 0 }
    private var next: Int { badges == 0 ? 0 : badges == 1 ? 1 : 2 }
    private var moves: [String] { ["jab","guard","charge","burst"] }

    private func opponent(_ id: Int) -> PetFigure.Look {
        .wild(id: ["cinderfox","thornback","leafcat"][min(2, max(0, id))], caught: true)
    }

    static func name(_ id: Int) -> String {
        switch id {
        case 0: return String(localized: "尖爪")
        case 1: return String(localized: "苔盾")
        default: return String(localized: "镜尾")
        }
    }

    private func action(_ id: String) -> String {
        switch id {
        case "jab": return String(localized: "轻击")
        case "charge": return String(localized: "聚气")
        case "guard": return String(localized: "格挡")
        default: return String(localized: "重击")
        }
    }

    private func tell(_ id: String) -> String {
        switch id {
        case "jab": return String(localized: "压低前爪 · 轻击 3")
        case "charge": return String(localized: "尾巴发光 · 聚气 2")
        case "guard": return String(localized: "竖起尾巴 · 反弹轻击")
        default: return String(localized: "要扑过来了 · 重击 5")
        }
    }

    private func tip(_ id: String) -> String {
        switch id {
        case "jab": return String(localized: "轻击 2，撞盾会弹回 2 点")
        case "guard": return String(localized: "挡住攻击，反击 1 点，攒 1 格气")
        case "charge": return String(localized: "攒 2 格气，这回合会挨打")
        default: return String(localized: "消耗 3 格气，重击 5，穿盾打 3")
        }
    }

    private var gap: CGFloat {
        #if os(watchOS)
        3
        #else
        12
        #endif
    }

    var body: some View {
        VStack(spacing: gap) {
            if let d = match {
                if d.done {
                    Text(d.won ? String(localized: "拿下这一局！") : d.hp == 0 ? String(localized: "扑空了") : String(localized: "八回合到了"))
                        .font(.headline)
                } else {
                    #if os(iOS)
                    Text(Self.name(d.foe) + "   \(d.turn) / 8").monospacedDigit().bold()
                    #endif
                }
                arena(d)
                    .overlay {
                        if flash, let hit = d.log.last {
                            HStack {
                                hitValue(hit.taken, hit.order == "guard")
                                hitValue(hit.dealt, hit.rival == "guard")
                            }
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
                if d.done { results(d) }
                else { nextTurn(d) }
            } else {
                rivals
            }
        }
        .font(.footnote)
        .animation(reduced ? nil : .easeOut(duration: 0.19), value: match?.log.count)
        .animation(reduced ? nil : .easeOut(duration: 0.14), value: flash)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: detail)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: reviewing)
        .onChange(of: match?.log.count) { _, n in
            guard let n, n > 0 else { return }
            reviewing = false
            sequence += 1
        }
        .task(id: sequence) {
            guard sequence > 0 else { return }
            impact = true
            do {
                try await Task.sleep(for: .milliseconds(135))
                flash = true
                try await Task.sleep(for: .milliseconds(155))
                impact = false
                try await Task.sleep(for: .milliseconds(390))
                flash = false
            } catch { return }
        }
        .sensoryFeedback(.selection, trigger: match?.log.count)
    }

    private func hitValue(_ damage: Int, _ guarded: Bool) -> some View {
        Group {
            if damage > 0 {
                Text("−" + String(damage)).font(FieldInk.type(21))
                    .foregroundStyle(.white).shadow(color: .black, radius: 1, y: 2)
            } else if guarded {
                Image(systemName: "shield.fill").foregroundStyle(.yellow).font(.title3)
            }
        }
        .frame(maxWidth: .infinity)
        .offset(y: reduced ? 0 : -12)
        .transition(reduced ? .opacity : .offset(y: 12).combined(with: .opacity))
    }

    private func challenge(_ id: Int) {
        let choice = String(id) + (selected.map { "/" + $0 } ?? "")
        send("duel", choice)
    }

    private var rivals: some View {
        VStack(spacing: 6) {
            HStack {
                Text(String(localized: "林间擂台")).font(.subheadline.bold())
                Spacer(minLength: 3)
                Text("\(badges.nonzeroBitCount)/3").monospacedDigit()
            }
            ForEach(0...next, id: \.self) { id in
                Button { challenge(id) } label: {
                    HStack(spacing: 6) {
                        PetFigure(look: opponent(id), size: 44, action: .idle)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Self.name(id)).font(.subheadline.bold())
                            Text(id == 0 ? String(localized: "喜欢先扑") : id == 1 ? String(localized: "躲在盾后蓄力") : String(localized: "记得你上一招"))
                                .font(.caption)
                        }
                        Spacer(minLength: 1)
                        if badges & (1 << id) != 0 {
                            PondArt(name: "world-i-star").frame(width: 26, height: 26)
                        } else { Text("→").font(FieldInk.type(18)) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 42)
                }.buttonStyle(BookSlot(marked: id == next))
                .accessibilityIdentifier("rival.\(id)")
            }
        }
    }

    private func arena(_ d: PartnerDuel) -> some View {
        HStack(spacing: 5) {
            fighter(d.hp, 9, d.energy, false, d)
            Image(systemName: "bolt.fill").font(.caption).foregroundStyle(.yellow)
            fighter(d.enemy, 8 + d.foe * 2, d.rage, true, d)
        }
        .padding(.vertical, gap).padding(.horizontal, 7)
        .background { ForestPlace(place: d.foe) }
        .clipShape(FieldCut())
        .foregroundStyle(.white)
    }

    private func fighter(_ hp: Int, _ total: Int, _ power: Int, _ rival: Bool, _ d: PartnerDuel) -> some View {
        let action: PetFigure.Action = hp == 0 ? .hit : d.done ? .happy : impact && !reduced ? .attack : .idle
        return VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.pink)
                Text("\(hp)").font(.subheadline.bold()).monospacedDigit().contentTransition(.numericText())
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.black.opacity(0.52))
                    Rectangle().fill(rival ? Color.orange : Color.mint)
                        .frame(width: max(0, g.size.width * CGFloat(hp) / CGFloat(total)))
                }
            }.frame(height: 5).clipped().accessibilityHidden(true)
            PetFigure(look: rival ? opponent(d.foe) : look, size: petSize, action: action)
                .hueRotation(.degrees(rival && d.foe == 2 ? 94 : 0))
                .scaleEffect(x: rival ? -1 : 1, y: 1)
                .offset(x: impact && !reduced ? (rival ? -6 : 6) : 0)
                .animation(reduced ? nil : .easeOut(duration: 0.14), value: impact)
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Rectangle().fill(i < power ? Color.yellow : Color.black.opacity(0.40)).frame(width: 11, height: 5)
                }
            }.accessibilityElement().accessibilityLabel(String(localized: "气") + " \(power)/3")
        }.frame(maxWidth: .infinity)
    }

    private var petSize: CGFloat {
        #if os(watchOS)
        38
        #else
        150
        #endif
    }

    private func nextTurn(_ d: PartnerDuel) -> some View {
        VStack(spacing: 5) {
            #if os(watchOS)
            Text(tell(d.intent)).font(.caption.bold()).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            #else
            Text(tell(d.intent)).font(FieldInk.type(19)).foregroundStyle(FieldInk.red)
                .id(d.turn).transition(.opacity)
                .fixedSize(horizontal: false, vertical: true)
            #endif
            HStack(spacing: 4) {
                command("jab")
                command("guard")
                command(d.energy >= 3 ? "burst" : "charge")
            }
            #if os(watchOS)
            Text(Self.name(d.foe) + "   \(d.turn) / 8").monospacedDigit().bold()
            #endif
            if let last = d.log.last {
                #if os(iOS)
                FieldRule().padding(.top, 7)
                Button { reviewing.toggle() } label: {
                    HStack {
                        Text(String(localized: "上回合")).font(FieldInk.type(16))
                        Spacer(minLength: 6)
                        Text(String(localized: "我方") + " −\(last.taken)").font(FieldInk.type(17))
                        Text(Self.name(d.foe) + " −\(last.dealt)").font(FieldInk.type(17))
                        Text(reviewing ? "−" : "+").font(FieldInk.type(19))
                    }.monospacedDigit().frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                .accessibilityIdentifier("duel.history")
                if reviewing {
                    ForEach(d.log.indices, id: \.self) { i in
                        let hit = d.log[i]
                        HStack {
                            Text(String(i + 1)).foregroundStyle(FieldInk.quiet)
                            Text(action(hit.order))
                            Spacer()
                            Text(String(hit.dealt))
                            Text(" / ").foregroundStyle(FieldInk.quiet)
                            Text(String(hit.taken))
                            Spacer()
                            Text(action(hit.rival))
                        }
                        .font(FieldInk.type(15)).monospacedDigit()
                    }
                    FieldRule()
                }
                #else
                Text(action(last.order) + "  −\(last.dealt)  ·  " + action(last.rival) + "  −\(last.taken)")
                    .monospacedDigit()
                #endif
                if last.gift { Text(SharedHabit.memory(d.form)).fontWeight(.bold) }
                if last.skill, let move = d.move { Text(MoveBook.name(move)).bold() }
            }
            Button { detail.toggle() } label: {
                HStack(spacing: 6) {
                    HabitItem(key: d.form, size: 21)
                    Text(SharedHabit.form(d.form))
                    if let move = d.move {
                        Text("·").foregroundStyle(FieldInk.quiet)
                        Text(MoveBook.name(move))
                    }
                    Spacer(minLength: 1)
                    Text(detail ? "−" : "+")
                }.frame(maxWidth: .infinity, minHeight: 38)
            }
            .accessibilityIdentifier("duel.detail")
            if detail {
                Text(SharedHabit.talent(d.form))
                if let move = d.move { Text(MoveBook.name(move) + " · " + effect(move)) }
                ForEach(moves, id: \.self) { id in Text(tip(id)) }
                Text(String(localized: "八回合内击倒对手，平局由擂主守住。"))
            }
        }
    }

    private func command(_ id: String) -> some View {
        Button { send("duel", id) } label: {
            VStack(spacing: 3) {
                #if os(watchOS)
                Image(systemName: id == "guard" ? "shield.fill" : id == "charge" ? "sparkles" : id == "burst" ? "bolt.fill" : "hare.fill")
                #else
                Text(id == "guard" ? "◆ +1" : id == "charge" ? "◆ +2" : id == "burst" ? "◆ −3" : "−2")
                    .font(FieldInk.type(16)).accessibilityHidden(true)
                #endif
                Text(action(id)).font(FieldInk.type(16)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.vertical, gap).contentShape(Rectangle())
        }
        .buttonStyle(BookSlot(marked: id == "burst", leather: id == "burst"))
        .accessibilityIdentifier("duel." + id)
        .accessibilityHint(tip(id))
    }

    private func effect(_ move: String) -> String {
        switch move {
        case "dash": return String(localized: "第一回合轻击 +1")
        case "brake": return String(localized: "第一回合格挡反击 +1")
        case "break": return String(localized: "重击穿盾再加 2")
        case "brace": return String(localized: "前两回合受伤各减 1")
        case "rush": return String(localized: "前两回合有效轻击各加 1")
        default: return String(localized: "第三回合重击 +2")
        }
    }

    private func results(_ d: PartnerDuel) -> some View {
        VStack(spacing: 7) {
            if let b = pond.bond {
                Text(String(localized: "胜场") + "  \(b.wins)/\(b.bouts)   " + String(localized: "连胜") + "  \(b.streak)").monospacedDigit()
            }
            rivals
            ForEach(d.log.indices, id: \.self) { i in
                let hit = d.log[i]
                VStack(spacing: 2) {
                    Text("\(i + 1)   " + action(hit.order) + "  \(hit.dealt)  /  " + action(hit.rival) + "  \(hit.taken)")
                    if hit.gift { Text(SharedHabit.form(d.form)).bold().foregroundStyle(.orange) }
                    if hit.skill, let move = d.move { Text(MoveBook.name(move)).bold() }
                }.font(.caption.monospacedDigit())
            }
        }
    }
}
