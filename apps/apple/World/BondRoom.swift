import SwiftUI
import PulselingKit

enum SharedHabit {
    static let keys = ["play", "nest", "sing"]
    static func count(_ b: PetBond, _ key: String) -> Int {
        switch key {
        case "play": return b.play
        case "nest": return b.nest
        default: return b.sing
        }
    }

    static func unlocked(_ b: PetBond) -> [String] {
        keys.filter { $0 == (b.form ?? b.favorite) || count(b, $0) >= 3 }
    }

    static func title(_ key: String) -> String {
        switch key {
        case "play": return String(localized: "追星星")
        case "nest": return String(localized: "搭小窝")
        default: return String(localized: "哼小调")
        }
    }

    static func icon(_ key: String) -> String {
        switch key {
        case "play": return "star.fill"
        case "nest": return "moon.stars.fill"
        default: return "music.note"
        }
    }

    static func call(_ key: String) -> String {
        switch key {
        case "play": return String(localized: "我来接，你来扔！")
        case "nest": return String(localized: "可以把窝挪近一点吗？")
        default: return String(localized: "哼两句？我接下一句。")
        }
    }

    static func memory(_ key: String) -> String {
        switch key {
        case "play": return String(localized: "又接住了！换我扔啦。")
        case "nest": return String(localized: "小窝分你一半。")
        default: return String(localized: "刚才那句，我会唱啦。")
        }
    }

    static func form(_ key: String) -> String {
        switch key {
        case "play": return String(localized: "追星形态")
        case "nest": return String(localized: "守巢形态")
        default: return String(localized: "和声形态")
        }
    }

    static func talent(_ key: String) -> String {
        switch key {
        case "play": return String(localized: "追星 · 第一次轻击打断蓄力时多打 2 点")
        case "nest": return String(localized: "护巢 · 第一次成功格挡时多反击 2 点")
        default: return String(localized: "合唱 · 第一次蓄力时免伤")
        }
    }
}

extension CompanionDay {
    var request: String {
        if resting || gentle { return "nest" }
        let offset = view.display.starter.rawValue == "water" ? 0 : view.display.starter.rawValue == "grass" ? 1 : 2
        return SharedHabit.keys[((Int(date.suffix(2)) ?? 0) + offset) % 3]
    }
    var shared: Bool { (pond?.bond?.last ?? "") >= date }
}

struct BondRoom: View {
    let day: CompanionDay
    let pond: PondState
    let send: (String, String?) -> Void
    var arenaOpen = false
    let touch: (String) -> Void
    private var atRing: Bool {
        #if os(watchOS)
        true
        #else
        arenaOpen
        #endif
    }
    @State private var memories = false
    @State private var selected: String?
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var partner: PetBond? { pond.bond }
    private var shared: Bool { day.shared }
    private var path: String { partner?.form ?? partner?.favorite ?? day.request }
    private var active: String { selected ?? path }
    private var choices: [String] {
        day.resting || day.gentle ? ["nest","sing"] : SharedHabit.keys
    }

    var body: some View {
        VStack(spacing: 9) {
            if !shared && (!arenaOpen || partner == nil) {
                actions
            } else if let b = partner, !arenaOpen {
                Button { touch(b.favorite) } label: {
                    HStack(spacing: 6) {
                        HabitItem(key: b.favorite)
                        Text(SharedHabit.memory(b.favorite)).font(FieldInk.type(15))
                    }
                        .frame(maxWidth: .infinity, minHeight: 32)
                }.buttonStyle(.plain).accessibilityIdentifier("partner.replay")
            }
            if let b = partner {
                if !arenaOpen {
                    Button { memories.toggle() } label: {
                        HStack(spacing: 6) {
                            HabitItem(key: path, size: 20)
                            if b.form == nil {
                                Text(String(localized: "初次蜕变") + "   \(min(3,b.days)) / 3")
                            } else {
                                Text(SharedHabit.form(path))
                            }
                            Spacer(minLength: 0)
                            Image(systemName: memories ? "chevron.up" : "chevron.down")
                        }
                        .font(.footnote.bold()).frame(minHeight: 32)
                    }
                    .accessibilityIdentifier("partner.memories")
                    if b.evolved == day.date { Text(String(localized: "今天长大了") + " · " + SharedHabit.form(path)).font(.headline) }
                    if memories {
                        Text(b.first + "  →  " + (b.evolved ?? "…")).monospacedDigit()
                        Text(String(localized: "一起玩过的日子") + "  ×\(b.days)")
                        Text(String(localized: "猜中心愿") + "  ×\(b.answers ?? 0)")
                        ForEach(SharedHabit.keys, id: \.self) { key in
                            Button { touch(key) } label: {
                                HStack {
                                    Label(SharedHabit.title(key), systemImage: SharedHabit.icon(key))
                                    Spacer(minLength: 4)
                                    if SharedHabit.unlocked(b).contains(key) {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    }
                                    Text("×\(SharedHabit.count(b, key))").monospacedDigit()
                                }.frame(minHeight: 34)
                            }.buttonStyle(.plain)
                        }
                        if b.form == nil { Text(String(localized: "陪伴三天，最常玩的动作会留下来。平手看最后一天。")) }
                        if b.form != nil {
                            Text(String(localized: "同一个动作陪它玩三天，学会另一种形态。"))
                        }
                        Text(SharedHabit.talent(path)).bold()
                        if let last = pond.records.first(where: { !$0.short && $0.source == "health" }) {
                            Text(last.date + " · " + PondProgress.activity(last.kind) + " · " + PondProgress.quantity(last.amount, last.kind))
                        }
                    }
                }
                if atRing && pond.duel?.done != false {
                    lineup(b)
                    RivalMatch(pond: pond, look: .init(day.view.display), send: send, selected: selected)
                }
            }
        }
        .font(.footnote)
        .animation(reduced ? nil : .snappy(duration: 0.25), value: selected)
        .animation(reduced ? nil : .snappy(duration: 0.25), value: shared)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: memories)
    }

    @ViewBuilder private func lineup(_ b: PetBond) -> some View {
        let available = SharedHabit.unlocked(b)
        if available.count > 1 {
            HStack(spacing: 4) {
                ForEach(available, id: \.self) { key in
                    Button {
                        selected = key
                        touch(key)
                    } label: {
                        VStack(spacing: 3) {
                            HabitItem(key: key)
                            Text(SharedHabit.form(key)).font(.caption.bold())
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }.buttonStyle(BookSlot(marked: key == active))
                    .accessibilityIdentifier("partner.form." + key)
                    .accessibilityAddTraits(key == active ? .isSelected : [])
                }
            }
        }
        if available.count > 1 {
            Text(SharedHabit.talent(active)).font(.caption).id(active).transition(.opacity)
        }
    }

    private var actions: some View {
        HStack(spacing: 5) {
            ForEach(choices, id: \.self) { key in
                Button {
                    touch(key)
                    send("care", key)
                } label: {
                    #if os(watchOS)
                    HStack(spacing: 3) {
                        HabitItem(key: key, size: 17)
                        Text(SharedHabit.title(key)).font(.caption2.bold())
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 40)
                    #else
                    VStack(spacing: 4) {
                        HabitItem(key: key, size: 32)
                            .offset(y: key == day.request && !reduced ? -3 : 0)
                        Text(SharedHabit.title(key)).font(FieldInk.type(15))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    #endif
                }.buttonStyle(BookSlot(marked: key == day.request))
                .accessibilityIdentifier("partner.care." + key)
            }
        }
    }
}
