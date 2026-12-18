import Foundation
import PulselingKit
import UserNotifications

/// Half an hour before the usual bedtime (from the last two weeks of sleep), the pet says it's getting sleepy: one
/// repeating notification, moved whenever the usual time moves, gone when it's switched off or there's no usual time.
@MainActor
enum BedtimeNudge {
    static let enabledKey = "notify.bedtime"
    private static let id = "bedtime"
    /// Its notification has a "晚安" button (AppDelegate).
    static let category = "bedtime"

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    static func update(_ view: PetView) async {
        let center = UNUserNotificationCenter.current()
        guard enabled, let usual = view.usualBedtime else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        let at = ((usual - 30) % 1440 + 1440) % 1440
        let key = "\(at)|\(view.petName ?? "")"
        // Only re-schedule when the time (or the name) changed.
        let pending = await center.pendingNotificationRequests().contains { $0.identifier == id }
        guard UserDefaults.standard.string(forKey: "bedtime.scheduled") != key || !pending else { return }
        let content = UNMutableNotificationContent()
        content.title = view.petName ?? view.display.stageName
        content.body = String(localized: "困了……一起睡吧 🌙")
        content.sound = .default
        content.categoryIdentifier = category
        NotificationPicture.attach(to: content, look: .init(view.display), starter: view.display.starter.rawValue, action: .sleep)
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: at / 60, minute: at % 60), repeats: true)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        UserDefaults.standard.set(key, forKey: "bedtime.scheduled")
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UserDefaults.standard.removeObject(forKey: "bedtime.scheduled")
    }
}

/// The evening before it can evolve (docs/design/39 §1.6): one notification at eight, under the morning switch.
@MainActor
enum EvolutionNudge {
    private static let id = "evolve-eve"

    static func update(_ view: PetView) async {
        let center = UNUserNotificationCenter.current()
        let on = UserDefaults.standard.object(forKey: "notify.morning") as? Bool ?? true
        let e = view.display.evolution
        guard on, e.nextStage != nil, e.eta?.days == 1 else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        var at = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        at.hour = 20
        guard let when = Calendar.current.date(from: at), when > .now else { return }
        let key = view.today
        let pending = await center.pendingNotificationRequests().contains { $0.identifier == id }
        guard UserDefaults.standard.string(forKey: "evolve.scheduled") != key || !pending else { return }
        let content = UNMutableNotificationContent()
        content.title = view.petName ?? view.display.stageName
        content.body = String(localized: "明天它要变了 ✨")
        content.sound = .default
        NotificationPicture.attach(to: content, look: .init(view.display), starter: view.display.starter.rawValue)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: false)))
        UserDefaults.standard.set(key, forKey: "evolve.scheduled")
    }
}

/// Whether today helped a ring yet, as far as the phone can read it (the server settles it, with the night, after
/// midnight; docs/design/39 §2.1). The week's dots and the Sunday nudge both ask this, so they always agree.
enum TodayDot {
    static func lit(_ row: DailyHealth?, steps: Double?, strengthAt: Int?, stepsAt: Int?) -> Bool {
        ((row?.highIntensityMinutes ?? 0) + (row?.highHrZoneMinutes ?? 0)) >= 10
            || (row?.strengthMinutes ?? 0) >= Double(strengthAt ?? 10)
            || (row?.steps ?? steps ?? 0) >= Double(stepsAt ?? 7000)
    }
}

/// Sunday at five, when the run of weeks is one lit day short of keeping this week (docs/design/39 §2.1): one
/// notification, and none when a freeze would keep it anyway, when today has already lit, or when the week is out of
/// reach or already kept. Duolingo's evening reminder, once a week and only when it matters.
@MainActor
enum RunNudge {
    static let enabledKey = "notify.run"
    private static let id = "run-sunday"

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    static func update(_ view: PetView, todayLit: Bool) async {
        let center = UNUserNotificationCenter.current()
        guard let when = due(view, todayLit: todayLit) else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            UserDefaults.standard.removeObject(forKey: "run.scheduled")
            return
        }
        let run = view.fitness?.streak.weeks ?? 0
        let key = "\(view.today)|\(run)"
        let pending = await center.pendingNotificationRequests().contains { $0.identifier == id }
        guard UserDefaults.standard.string(forKey: "run.scheduled") != key || !pending else { return }
        let content = UNMutableNotificationContent()
        content.title = view.petName ?? view.display.stageName
        content.body = String(localized: "今天走一走，就能保住 🔥\(run) 周")
        content.sound = .default
        NotificationPicture.attach(to: content, look: .init(view.display), starter: view.display.starter.rawValue)
        let at = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: false)))
        UserDefaults.standard.set(key, forKey: "run.scheduled")
    }

    /// Five today, when it's worth saying.
    static func due(_ view: PetView, todayLit: Bool, now: Date = .now) -> Date? {
        guard enabled, !todayLit, let s = view.fitness?.streak, s.weeks > 0, s.freezes == 0,
              let today = QualityCalendar.parse(view.today), Calendar.current.component(.weekday, from: today) == 1
        else { return nil }
        // Monday to Saturday are settled by now; one short means today alone decides the week.
        guard s.days.filter(\.lit).count == (s.keepDays ?? 3) - 1 else { return nil }
        var at = Calendar.current.dateComponents([.year, .month, .day], from: now)
        at.hour = 17
        guard let when = Calendar.current.date(from: at), when > now else { return nil }
        return when
    }
}
