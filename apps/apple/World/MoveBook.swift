import PulselingKit
import SwiftUI

enum MoveBook {
    static let pairs = [["dash", "brake"], ["break", "brace"], ["rush", "pace"]]
    static let styles = ["step", "force", "rhythm"]

    static func name(_ id: String) -> String {
        switch id {
        case "dash": return String(localized: "抢步")
        case "brake": return String(localized: "刹步")
        case "break": return String(localized: "破盾")
        case "brace": return String(localized: "稳住")
        case "rush": return String(localized: "连攻")
        case "pace": return String(localized: "蓄势")
        default: return String(localized: "基础招式")
        }
    }

    static func rule(_ id: String) -> String {
        switch id {
        case "dash": return String(localized: "首回合先动。适合抢在重击前出手。")
        case "brake": return String(localized: "首回合后动，受伤减 45%。中招后当回合伤害加 50%，遇到开盾会落空。")
        case "break": return String(localized: "行动时击碎敌盾。每击威力降低 6%。")
        case "brace": return String(localized: "前两回合少受 23% 伤害，出手也轻 12%。")
        case "rush": return String(localized: "前两回合伤害加 30%，第三回合降低 65%。")
        default: return String(localized: "前两回合伤害降低 15%，第三回合加 85%。")
        }
    }

    static func family(_ style: String) -> String {
        switch style {
        case "force": return String(localized: "力量 · 借力")
        case "rhythm": return String(localized: "训练 · 节奏")
        default: return String(localized: "步行 · 脚步")
        }
    }

    static func memory(_ style: String) -> String {
        switch style {
        case "force": return String(localized: "垫子推得动啦！")
        case "rhythm": return String(localized: "这次我跟上你了！")
        default: return String(localized: "看，我能停在你身边了！")
        }
    }

    static func school(_ id: String) -> String {
        styles[pairs.firstIndex(where: { $0.contains(id) }) ?? 0]
    }
}

struct PracticeRoom: View {
    let pond: PondState
    let look: PetFigure.Look
    let submit: (String, String?) -> Void
    @State private var selected = ""
    @State private var opponent = "strike"
    @State private var previous: PracticeReport?
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var move: String { selected.isEmpty ? (pond.equipped ?? "brake") : selected }
    private var family: String { MoveBook.school(move) }
    private var ready: Bool { pond.lessons?.contains(where: { $0.style == family && $0.learned != nil }) == true }
    private var lessonSize: CGFloat {
        #if os(iOS)
        98
        #else
        42
        #endif
    }
    private var moves: [String] { MoveBook.pairs[MoveBook.styles.firstIndex(of: family) ?? 0] }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 5) {
                ForEach(MoveBook.styles, id: \.self) { style in
                    Button {
                        selected = MoveBook.pairs[MoveBook.styles.firstIndex(of: style) ?? 0][0]
                    } label: {
                        Text(MoveBook.family(style)).font(FieldInk.type(14))
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
                    }.buttonStyle(BookSlot(marked: family == style))
                    .accessibilityAddTraits(family == style ? .isSelected : [])
                }
            }
            lesson
            HStack(spacing: 6) {
                ForEach(moves, id: \.self) { id in
                    Button { selected = id } label: {
                        Text(MoveBook.name(id)).font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }.buttonStyle(BookSlot(marked: move == id)).accessibilityAddTraits(move == id ? .isSelected : [])
                }
            }
            Text(MoveBook.rule(move)).font(FieldInk.type(15)).fixedSize(horizontal: false, vertical: true)
                .id(move).transition(.opacity)
            HStack(spacing: 4) {
                PetFigure(look: look, size: lessonSize, action: ["brace", "brake", "pace"].contains(move) ? .talk : .attack)
                PondArt(name: "world-i-star").frame(width: 22, height: 22)
                PetFigure(look: .wild(id: "leafcat", caught: true), size: lessonSize, action: opponent == "shell" ? .idle : .attack)
                    .scaleEffect(x: -1, y: 1)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background { ForestPlace(place: MoveBook.styles.firstIndex(of: family) ?? 0) }
            .clipShape(FieldCut()).accessibilityHidden(true)
            .id(move + "/" + opponent).transition(.opacity)
            HStack(spacing: 6) {
                ForEach(["strike", "shell"], id: \.self) { choice in
                    Button { opponent = choice } label: {
                        Text(choice == "strike" ? String(localized: "先攻") : String(localized: "先盾"))
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(BookSlot(marked: opponent == choice))
                    .accessibilityAddTraits(opponent == choice ? .isSelected : [])
                }
            }
            Button {
                previous = pond.report
                submit("spar", opponent + "/" + move)
            } label: {
                Label(ready ? String(localized: "试一局") : String(localized: "借招试练"), systemImage: "play.fill")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }.buttonStyle(BookSlot(leather: true))
            if let report = pond.report { recap(report) }
            if ready {
                if pond.equipped == move {
                    Button(String(localized: "收起招式")) { submit("unequip", nil) }
                } else {
                    Button(String(localized: "带进试炼和首领战")) { submit("equip", move) }
                }
            }

        }
        .animation(reduced ? nil : .smooth(duration: 0.22), value: move)
        .animation(reduced ? nil : .easeOut(duration: 0.20), value: opponent)
        .onAppear {
            if selected.isEmpty { selected = pond.equipped ?? pond.report?.move ?? pond.lessons?.first.map { MoveBook.pairs[MoveBook.styles.firstIndex(of: $0.style) ?? 0][0] } ?? "brake" }
            if pond.report?.foe == "shell" { opponent = "shell" }
        }
    }

    private var lesson: some View {
        VStack(spacing: 5) {
            let l = pond.lessons?.first { $0.style == family }
            if let l {
                Text(l.first + "  →  " + (l.learned ?? "…")).font(.caption.monospacedDigit())
                if l.learned != nil {
                    Text(MoveBook.memory(family)).font(.subheadline.bold())
                    Text(String(localized: "一起练过") + "  ×\(l.days)").font(.caption)
                }
            }
            if !ready {
                Text(String(localized: "不同日完成两次完整约定 · 健康记录")).font(.footnote)
                ProgressView(value: l == nil ? 0.0 : 0.5)
            }
        }
    }

    private func recap(_ r: PracticeReport) -> some View {
        VStack(spacing: 8) {
            Text(r.date + " · " + MoveBook.name(r.move)).font(.caption.bold())
            Text(r.foe == "boss" ? String(localized: "首领战") : r.foe == "trial" ? String(localized: "每日试炼") : String(localized: "陪练"))
            Text(r.won ? String(localized: "赢了！") : String(localized: "再试一次")).font(.title3.bold())
            Text(String(localized: "剩余体力") + "   \(r.hp)%  /  \(r.enemy)%").monospacedDigit()
            if r.opening == "shield" { Text(String(localized: "对手起手开盾")) }
            if r.opening == "attack" { Text(String(localized: "对手起手攻击")) }
            if r.move == "brake" && r.opening == "shield" { Text(String(localized: "没等到攻击，反击落空")) }
            if r.move == "break" { Text(String(localized: "对方开盾次数") + "  \(r.shields)") }
            if r.blocked > 0 { Text(String(localized: "挡下伤害") + "  \(r.blocked)") }
            if r.bonus != 0 { Text(String(localized: "伤害变化") + "  " + String(format: "%+d", r.bonus)) }
            if let learned = r.learned { Text(learned + " · " + MoveBook.family(MoveBook.school(r.move))) }
            if r.borrowed { Text(String(localized: "借招 · 仅本局")) }
            if let p = previous, p.foe == r.foe, p.date == r.date, p.move != r.move {
                Text(String(localized: "上一局") + " · " + MoveBook.name(p.move) + "  \(p.hp)% / \(p.enemy)%")
            }
        }
        .font(.footnote)
        .monospacedDigit()
        .padding(10).frame(maxWidth: .infinity)
        .background { FieldCut().fill(FieldInk.quiet.opacity(0.11)) }
    }
}
