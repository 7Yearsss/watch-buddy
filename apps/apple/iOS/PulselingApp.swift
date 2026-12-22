import PulselingKit
import SwiftUI
import UIKit
import UserNotifications

@main
struct PulselingApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()
    @State private var check = CheckModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(model: model, check: check)
                .environment(\.locale, AppLanguage.locale)
                .onAppear {
                    delegate.onToken = { check.pushToken = $0 }
                    delegate.onOpen = { model.openNotification($0) }
                }
                .onOpenURL { model.open($0) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.becameActive() } }
            if phase == .background { DaySync.shared.scheduleRefresh() }
        }
        // The morning refresh: send yesterday if HealthKit hasn't woken us for it already.
        .backgroundTask(.appRefresh(DaySync.taskID)) {
            await DaySync.shared.run()
            await DaySync.shared.checkFriends()
        }
    }
}

/// APNs only reports the device token through the app delegate. It also answers the bedtime notification's
/// "晚安" button (said right from the notification, the app stays closed).
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var onToken: ((String) -> Void)?
    /// A notification tapped: where it leads (kept until the app's UI is up to take it).
    var onOpen: ((String) -> Void)? { didSet { if let p = pendingOpen, let onOpen { pendingOpen = nil; onOpen(p) } } }
    private var pendingOpen: String?
    nonisolated static let goodnightAction = "goodnight"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Analytics.start()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(identifier: BedtimeNudge.category, actions: [
                UNNotificationAction(identifier: Self.goodnightAction, title: String(localized: "晚安"), icon: UNNotificationActionIcon(systemImageName: "moon.zzz.fill")),
            ], intentIdentifiers: []),
        ])
        // HealthKit observer queries must be set up again at every launch, including background launches.
        CheckModel.resumeObservingIfEnabled()
        if !UserDefaults.standard.bool(forKey: "demo") { DaySync.startObserving() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        onToken?(deviceToken.map { String(format: "%02x", $0) }.joined())
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        onToken?("失败：\(error.localizedDescription)")
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.actionIdentifier == AppDelegate.goodnightAction {
            _ = try? await PulselingService(tokens: KeychainTokenStore()).goodnight()
            return
        }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let request = response.notification.request
        let target = (request.content.userInfo["open"] as? String) ?? request.identifier
        await MainActor.run {
            if let onOpen { onOpen(target) } else { pendingOpen = target }
        }
    }
}
