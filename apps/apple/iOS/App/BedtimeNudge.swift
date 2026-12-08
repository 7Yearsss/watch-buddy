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
