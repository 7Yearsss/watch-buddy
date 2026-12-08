import BackgroundTasks
import Foundation
import HealthKit
import PulselingKit
import UIKit
import UserNotifications

/// The daily loop (docs/design/11, 数据流): every finished day goes up to the server once, the server settles it, and
/// the morning card is waiting when you wake. Nobody has to press anything — it runs when the app opens, when
/// HealthKit wakes us with new sleep or workouts, and from a background refresh in the morning. Yesterday counts as
/// finished once last night's sleep has ended (or by 10:00 at the latest), because a day's row carries that night's
/// sleep too.
@MainActor
final class DaySync {
    static let shared = DaySync()

    /// Background refresh id: `<bundle id>.sync`, also listed in Info.plist (BGTaskSchedulerPermittedIdentifiers).
    static var taskID: String { (Bundle.main.bundleIdentifier ?? "app.pulseling") + ".sync" }

    /// The app is open: hand it the newest game.
    var onUpdate: ((PetView) -> Void)?

    private let service = PulselingService(tokens: KeychainTokenStore())
    private let reader = HealthReader()
    private var running = false
    /// The next day the server expects (PetView.today), remembered so most wake-ups know there's nothing to do
    /// without asking the network.
    private static let nextKey = "sync.next"

    /// Remember the server's next expected day from any view.
    static func note(_ view: PetView) {
        UserDefaults.standard.set(view.today, forKey: nextKey)
    }

    /// Uploads every finished day the server hasn't had. Returns the game after the last upload, or nil if nothing
    /// was due (or it didn't go through; it simply tries again at the next wake-up).
    @discardableResult
    func run() async -> PetView? {
        guard !running, HealthReader.isAvailable, service.hasAccount else { return nil }
        let today = AppModel.dayString(.now)
        if let next = UserDefaults.standard.string(forKey: Self.nextKey), next >= today { return nil }
        running = true
        defer {
            running = false
            scheduleRefresh()
        }

        // The sky right now leans the morning about to open (off unless switched on in Settings).
        if let sky = await SkyReader.shared.kind() { try? await service.setSky(sky) }
        guard let before = try? await service.pet() else { return nil }
        Self.note(before)
        var next = before.today
        var last: DayResponse?
        while next < today, await isFinished(next, today: today) {
            guard let day = try? await reader.day(next), let response = try? await service.upload(day) else { break }
            last = response
            Self.note(response.view)
            guard response.view.today > next else { break }
            next = response.view.today
        }
        guard let last else { return nil }

        let after = last.view
        WatchLink.shared.activate()
        WatchLink.shared.share(token: service.token, glance: Glance(after))
        if UIApplication.shared.applicationState == .active, let onUpdate {
            onUpdate(after)
        } else {
            await announce(card: last.card, before: before, after: after)
        }
        return after
    }

    /// A day is finished once it's over; yesterday only once last night's sleep has ended (20 minutes ago, so a
    /// half-synced night isn't cut short), or from 10:00 whatever the watch says.
    private func isFinished(_ date: String, today: String) async -> Bool {
        let cal = Calendar.current
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: .now).map(AppModel.dayString), date == yesterday else {
            return date < today
        }
        let hour = cal.component(.hour, from: .now)
        if hour >= 10 { return true }
        if hour < 4 { return false }
        let start = cal.startOfDay(for: .now)
        guard let eveningBefore = cal.date(byAdding: .hour, value: -6, to: start),
              let threeAM = cal.date(byAdding: .hour, value: 3, to: start),
              let end = try? await reader.lastSleepEnd(since: eveningBefore) else { return false }
        return end >= threeAM && end <= .now.addingTimeInterval(-20 * 60)
    }

    // MARK: Notifications (the switches in 设置)

    /// Not asked yet (and so worth asking).
    func notificationsUndecided() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    func requestNotifications() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        Analytics.event("notifications_answered", ["granted": granted])
    }

    private func announce(card: MorningCard?, before: PetView, after: PetView) async {
        if let card, Self.on("notify.morning") {
            await post("morning", title: String(localized: "今天早上 +\(Int(card.gain.rounded()))"), body: "\(card.headline) · \(card.surprise.short)", pet: after)
        }
        if after.bossPending != nil, before.bossPending == nil, Self.on("notify.boss") {
            await post("boss", title: String(localized: "周 Boss 来了"), body: after.lastBossName ?? "", pet: after)
        }
        // A new letter: its first line is the notification (the pet's own words).
        let old = Set(before.letters.map(\.date))
        if let letter = after.letters.first(where: { !$0.read && !old.contains($0.date) }), Self.on("notify.letter") {
            await post("letter", title: String(localized: "来信"), body: String(letter.text.prefix(80)), pet: after, open: "letter:\(letter.date)")
        }
    }

    private static func on(_ key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }

    private func post(_ id: String, title: String, body: String, pet: PetView? = nil, open: String? = nil) async {
        let content = UNMutableNotificationContent()
        if let open { content.userInfo = ["open": open] }
        content.title = title
        content.body = body
        content.sound = .default
        if let pet { NotificationPicture.attach(to: content, look: .init(pet.display), starter: pet.display.starter.rawValue) }
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    // MARK: Friends

    /// While the app is away: a friend sparred with you, or asked you into their squad. Checked at most every half
    /// hour, on the same wake-ups as the daily upload. The first check only remembers what's there (no burst).
    func checkFriends() async {
        guard service.hasAccount, UIApplication.shared.applicationState != .active, Self.on("notify.friends") else { return }
        let defaults = UserDefaults.standard
        let now = Date.now.timeIntervalSince1970
        guard now - defaults.double(forKey: "social.checked") > 1800 else { return }
        defaults.set(now, forKey: "social.checked")
        let first = defaults.object(forKey: "social.seen") == nil
        var seen = Set(defaults.stringArray(forKey: "social.seen") ?? [])
        if let f = try? await service.friends() {
            for spar in f.recent where !spar.challenged && !seen.contains(spar.id) {
                seen.insert(spar.id)
                if !first {
                    await post("spar-\(spar.id)", title: spar.friendName, body: spar.won == true ? String(localized: "来切磋，被你打赢了") : String(localized: "来切磋，赢了你一局"))
                }
            }
            for gift in f.gifts where !seen.contains("gift-\(gift.id)") {
                seen.insert("gift-\(gift.id)")
                if !first { await post("gift-\(gift.id)", title: gift.fromName, body: gift.rare ? String(localized: "🎁 金色的礼物") : String(localized: "🎁 送来一份礼物")) }
            }
        }
        // Cheers since last time: one quiet line with the count.
        if let pet = try? await service.pet() {
            let had = defaults.object(forKey: "social.cheers") as? Int
            if let had, pet.cheers > had {
                await post("cheers-\(pet.cheers)", title: pet.petName ?? pet.display.stageName, body: "❤️ +\(pet.cheers - had)")
            }
            defaults.set(pet.cheers, forKey: "social.cheers")
        }
        if let s = try? await service.squad() {
            for inv in s.invites where !seen.contains("squad-\(inv.squadId)") {
                seen.insert("squad-\(inv.squadId)")
                if !first { await post("squad-\(inv.squadId)", title: inv.fromName, body: String(localized: "邀请你组队打 Boss")) }
            }
        }
        defaults.set(Array(seen.suffix(200)), forKey: "social.seen")
    }

    // MARK: Trips

    /// While the app is away: the road has reached a stop. The steps come from HealthKit (which wakes us every hour or
    /// so), the card is fetched and kept here, and a notification says where it got to. Checked at most every ten minutes.
    func checkTrip() async {
        guard service.hasAccount, HealthReader.isAvailable, UIApplication.shared.applicationState != .active, Self.on("notify.trip") else { return }
        let defaults = UserDefaults.standard
        let now = Date.now.timeIntervalSince1970
        guard now - defaults.double(forKey: "trip.checked") > 600 else { return }
        defaults.set(now, forKey: "trip.checked")
        guard var pet = try? await service.pet(), let steps = try? await reader.stepsToday() else { return }
        var collected = false
        while let t = pet.world?.trip {
            let road = max(0, Double(t.walked) + steps - Double(t.stepsAt))
            guard min(Trips.stops, Int(road / max(1, Double(t.goal)) * Double(Trips.stops))) > t.got,
                  let next = try? await service.world(.mail(todaySteps: steps)), let m = next.world?.mail else { break }
            pet = next
            Postcards.add(trip: m.dest, stop: m.stop, at: m.at, beans: m.beans, souvenir: m.souvenir)
            defaults.set(m.at, forKey: "trip.mailSeen")
            if let words = try? await service.petLine("postcard", key: Postcards.lineKey(m.at)), !words.isEmpty { Postcards.setLine(words, at: m.at) }
            let place = Trips.title(m.dest)
            let body = m.stop >= Trips.stops
                ? String(localized: "到\(place)了，带回了纪念品")
                : String(localized: "\(place)的路走了 \(m.stop)/\(Trips.stops)，寄来一张明信片")
            await post("trip-\(Int(m.at))", title: next.petName ?? next.display.stageName, body: body, pet: next)
            collected = true
        }
        if collected { Self.note(pet); onUpdate?(pet) }
    }

    // MARK: Waking up

    /// Mornings: try again every ~45 minutes until yesterday is in; otherwise next at 7:00. iOS decides the exact time.
    func scheduleRefresh() {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: .now)
        let pending = (UserDefaults.standard.string(forKey: Self.nextKey) ?? "") < AppModel.dayString(.now)
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = pending && (4..<14).contains(hour)
            ? .now.addingTimeInterval(45 * 60)
            : cal.nextDate(after: .now, matching: DateComponents(hour: 7), matchingPolicy: .nextTime)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// HealthKit wakes the app (in the background too) when new sleep, workouts or steps arrive. Set up at every launch.
    nonisolated static func startObserving() {
        guard HealthReader.isAvailable else { return }
        Task {
            try? await HealthReader().observe { type in
                // New steps move the pet in the Dynamic Island along, even with the app closed.
                if type == HKQuantityType(.stepCount) {
                    Task {
                        guard let steps = try? await HealthReader().stepsToday() else { return }
                        let today = await AppModel.dayString(.now)
                        await CompanionLive.move(steps: Int(steps), today: today)
                    }
                }
                Task { @MainActor in
                    await DaySync.shared.run()
                    await DaySync.shared.checkFriends()
                    await DaySync.shared.checkTrip()
                }
            }
        }
    }
}
