import Foundation
import PostHog

/// Where people get stuck and where they leave (docs/design/22): a handful of named moments and which screen is up,
/// sent to PostHog (US) in batches, all of it off the main thread. Tied to the anonymous account id, never to a name, the pet's
/// name or any health number. No key (forks, local builds without one), the demo and the screenshot runs: nothing
/// is sent.
///
/// Every later event carries the last screen (`$screen_name`), so `Application Backgrounded` says where the app was left.
@MainActor
enum Analytics {
    /// The project token is public by design (it can only send events in); set in Config/Base.xcconfig.
    private static let key = (Bundle.main.object(forInfoDictionaryKey: "PostHogKey") as? String ?? "")
        .trimmingCharacters(in: .whitespaces)
    private static var on = false
    private static var lastScreen: String?

    static func start() {
        // `-demo YES` and `-screen …` (CI's tour and screenshots) arrive as launch arguments in UserDefaults.
        guard !key.isEmpty, !UserDefaults.standard.bool(forKey: "demo"),
              UserDefaults.standard.string(forKey: "screen") == nil else { return }
        let config = PostHogConfig(projectToken: key, host: "https://us.i.posthog.com")
        // Opened, backgrounded, installed, updated: the spine of every funnel.
        config.captureApplicationLifecycleEvents = true
        // SwiftUI screens all look like one hosting controller to swizzling; screens are named by hand (screen(_:)).
        config.captureScreenViews = false
        config.enableSwizzling = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        // Experiments come from our own /v1/config; no flag requests, no surveys, no replay.
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.surveys = false
        // Country from the IP is all the geography wanted; the project discards the IP itself (its settings, docs/design/22).
        PostHogSDK.shared.setup(config)
        on = true
    }

    /// The SDK writes each event to its queue file on the calling thread; that happens here instead, in order,
    /// so a tap never waits on the disk. Sending is the SDK's own background work.
    private static let queue = DispatchQueue(label: "pulseling.analytics", qos: .utility)

    /// The anonymous account, so a phone's events and a later Apple sign-in on another phone stay one person.
    static func identify(_ userId: String?, plus: Bool) {
        guard on, let userId else { return }
        queue.async { PostHogSDK.shared.identify(userId, userProperties: ["plus": plus]) }
    }

    /// The screen now up; repeated names are dropped.
    static func screen(_ name: String) {
        guard on, name != lastScreen else { return }
        lastScreen = name
        queue.async { PostHogSDK.shared.screen(name) }
    }

    static func event(_ name: String, _ properties: [String: Any] = [:]) {
        guard on else { return }
        // Plain strings, numbers and bools only, so handing them to the queue is safe.
        nonisolated(unsafe) let properties = properties.isEmpty ? nil : properties
        queue.async { PostHogSDK.shared.capture(name, properties: properties) }
    }

    /// The case name of an action, without what it carries (`claim(todaySteps: 812.0)` → `claim`).
    static func kind(_ value: Any) -> String {
        String(String(describing: value).prefix { $0 != "(" })
    }
}
