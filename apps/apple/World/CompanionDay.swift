import SwiftUI
import PulselingKit

/// One reading for the island, journal and wrist. Never carry a sample across midnight.
struct CompanionDay {
    let view: PetView
    let row: DailyHealth?
    var sample: PondState? = nil
    var readAt: Date? = nil
    var pond: PondState? { sample ?? view.world?.pond }
    var date: String { PondMove.localDay }
    var latest: DailyHealth? { row?.date == date ? row : nil }
    var steps: Int? { latest?.steps.map { Int($0) } }
    var resting: Bool { view.rest != nil || pond?.skip == date }
    var finished: Bool { pond?.records.contains { $0.date == date } == true }
    var gentle: Bool { view.fitness?.readiness?.rest == true || (view.fitness?.weather?.level ?? 0) >= 2 }
    var scheduled: Bool {
        date >= (pond?.since ?? "") && pond?.plan?.weekdays.contains(PondProgress.weekday(.now)) == true
    }
    var style: String {
        switch pond?.plan?.kind {
        case "strength": return "force"
        case "walk", "steps", nil: return "step"
        default: return "rhythm"
        }
    }
    var goal: Int? {
        if !resting, scheduled, let p = pond?.plan, p.kind == "steps" { return p.target }
        if !resting, pond?.plan == nil, let w = view.wish, w.kind == "walk" { return Int(w.target) }
        return view.fitness?.targets.stepsAt
    }
    var title: String {
        if resting { return String(localized: "今天一起歇歇") }
        if !shared { return SharedHabit.call(request) }
        if let r = pond?.records.first(where: { $0.date == date }) {
            if r.source == "closed" { return String(localized: "今天到这 · 击掌") }
            if r.source == "manual" { return String(localized: "已记下今天的出门") }
            if r.short { return String(localized: "短版完成") + " · " + PondProgress.quantity(r.amount, r.kind) }
            if pond?.lessons?.contains(where: { $0.learned == date }) == true { return String(localized: "新招练成了！") }
            return String(localized: "约定完成 · 击掌") }
        if gentle { return String(localized: "今天慢一点") }
        guard let plan = pond?.plan else { return String(localized: "约它一起出门") }
        if !scheduled { return String(localized: "今天自由活动") }
        let unit = PondProgress.quantity(plan.target, plan.kind)
        if let n = PondProgress.amount(latest, kind: plan.kind) {
            if n >= plan.target { return String(localized: "等同步") + " · " + unit }
            return String(localized: "还差") + " " + PondProgress.quantity(plan.target - n, plan.kind)
        }
        if latest == nil { return String(localized: "今天暂无同步") }
        return PondProgress.activity(plan.kind) + " · " + unit
    }

    var voice: String {
        if resting { return String(localized: "挨着我坐一会儿吧。") }
        if let r = pond?.records.first(where: { $0.date == date }) {
            if r.short { return String(localized: "我也在这儿停下来啦。") }
            if let l = pond?.lessons?.first(where: { $0.learned == date }) { return MoveBook.memory(l.style) }
            return String(localized: "刚才那段，再击个掌！") }
        if gentle { return String(localized: "给你留了个位置。") }
        if let b = pond?.bond {
                return SharedHabit.memory(b.form ?? b.favorite)
        }
        if let l = pond?.lessons?.first(where: { $0.learned != nil }) { return MoveBook.memory(l.style) }
        return String(localized: "摸到啦！")
    }

    static func yesterday() -> String {
        PondMove.dateKey(Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now)
    }
}

/// Full-width entry with live goal, status and direction into the shared journal.
struct CompanionRibbon: View {
    let state: CompanionDay
    var body: some View {
        HStack(spacing: 10) {
            PondArt(name: state.resting ? "world-i-blanket" : "world-i-scroll")
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(state.title).font(FieldInk.type(17)).monospacedDigit()
                if let plan = state.pond?.plan, state.scheduled, !state.resting, !state.gentle {
                    let value = state.pond?.records.first(where: { $0.date == state.date })?.amount ?? PondProgress.amount(state.latest, kind: plan.kind)
                    Text(PondProgress.activity(plan.kind) + "   " + (value.map { String($0) } ?? "—") + " / " + PondProgress.quantity(plan.target, plan.kind))
                        .font(.caption.weight(.medium)).monospacedDigit()
                    if let value {
                        #if os(iOS)
                        PixelBar(value: min(1, Double(value) / Double(max(1, plan.target))), color: Paper.good, segments: 20, height: 8)
                        #else
                        ProgressView(value: min(1, Double(value) / Double(max(1, plan.target)))).tint(FieldInk.leaf)
                        #endif
                    }
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 2)
            Text("›").font(FieldInk.type(21))
        }
        .foregroundStyle(FieldInk.text)
        .padding(.horizontal, 12).padding(.vertical, 9)
        #if os(iOS)
        .background { FieldCut().fill(Paper.card) }
        .overlay { FieldCut().stroke(Paper.well, lineWidth: 2) }
        #else
        .background(FieldCut().fill(Color(white: 0.13)))
        #endif
    }
}

extension CompanionDay {
    var symbol: String {
        if pond?.records.contains(where: { $0.date == date }) == true { return "checkmark.seal.fill" }
        if resting || gentle { return "moon.stars.fill" }
        return style == "step" ? "shoeprints.fill" : style == "force" ? "dumbbell.fill" : "waveform.path.ecg"
    }
}
