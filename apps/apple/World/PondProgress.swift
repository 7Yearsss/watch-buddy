import Foundation
import PulselingKit

enum PondProgress {
    static func weekday(_ date: Date) -> Int {
        (Calendar(identifier: .gregorian).component(.weekday, from: date) + 5) % 7 + 1
    }

    static func amount(_ day: DailyHealth?, kind: String) -> Int? {
        guard let day, day.date == PondMove.localDay else { return nil }
        if kind == "steps" { return day.steps.map { Int($0) } }
        return day.workouts?.filter { $0.kind == kind }.map { Int($0.minutes) }.max()
    }

    static func match(_ view: PetView, _ day: DailyHealth) -> PondMove? {
        guard let pond = view.world?.pond, let plan = pond.plan, view.rest == nil,
              plan.weekdays.contains(weekday(.now)), pond.skip != day.date,
              let amount = amount(day, kind: plan.kind), amount >= plan.minimum else { return nil }
        if let previous = pond.records.first(where: { $0.date == day.date }),
           previous.source == "closed" || previous.kind != plan.kind ||
           (previous.amount >= amount && !(previous.source == "manual" && amount >= previous.target)) { return nil }
        return PondMove(view, "health", choice: plan.kind, amount: amount)
    }

    static func activity(_ kind: String) -> String {
        switch kind {
        case "steps": String(localized: "步数")
        case "strength": String(localized: "力量训练")
        case "cardio": String(localized: "有氧训练")
        case "interval": String(localized: "间歇训练")
        case "other": String(localized: "其他训练")
        default: String(localized: "步行")
        }
    }

    static func quantity(_ amount: Int, _ kind: String) -> String {
        kind == "steps" ? String(localized: "\(amount) 步") : String(localized: "\(amount) 分钟")
    }

    static func title(_ pond: PondState?) -> String {
        guard let pond else { return String(localized: "一起造船") }
        if pond.dock != nil { return pond.boat ?? String(localized: "池塘码头") }
        if pond.outings >= 1 && pond.leaf == nil { return String(localized: "挑一片船叶") }
        if pond.outings >= 2 && pond.rope == nil { return String(localized: "给小船绑绳") }
        if pond.outings >= 3 { return String(localized: "送它回家") }
        guard let plan = pond.plan else { return String(localized: "一起造船") }
        if pond.skip == PondMove.localDay || !plan.weekdays.contains(weekday(.now)) ||
            pond.records.contains(where: { $0.date == PondMove.localDay }) { return String(localized: "去池塘看看") }
        return activity(plan.kind) + " · " + quantity(plan.target, plan.kind)
    }
}

#if os(iOS)
import UserNotifications

@MainActor
enum PondReminder {
    static let key = "pond.reminder"
    private static var generation = 0
    private static let ids = (0..<7).map { "pond.\($0)" }

    static func clear() {
        generation += 1
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    static func update(_ view: PetView) async {
        clear()
        let token = generation
        let center = UNUserNotificationCenter.current()
        guard UserDefaults.standard.bool(forKey: key), view.rest == nil,
              let pond = view.world?.pond, let plan = pond.plan else { return }
        let calendar = Calendar.current
        for offset in ids.indices {
            guard token == generation else { return }
            guard let day = calendar.date(byAdding: .day, value: offset, to: Date()),
                  plan.weekdays.contains(PondProgress.weekday(day)),
                  let time = calendar.date(bySettingHour: plan.hour, minute: 0, second: 0, of: day), time > Date() else { continue }
            if offset == 0 && (view.fitness?.readiness?.rest == true || (view.fitness?.weather?.level ?? 0) >= 2 || pond.skip == PondMove.localDay || pond.records.contains(where: { $0.date == PondMove.localDay })) { continue }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "今天的约定")
            content.body = PondProgress.activity(plan.kind) + " · " + PondProgress.quantity(plan.target, plan.kind)
            let trigger = UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents([.year,.month,.day,.hour,.minute], from: time), repeats: false)
            try? await center.add(.init(identifier: ids[offset], content: content, trigger: trigger))
        }
    }
}
#endif
