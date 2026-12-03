import Foundation
import PulselingKit
#if canImport(WatchConnectivity)
import WatchConnectivity
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

/// The phone and the watch keep each other up to date (docs/design/11, 数据流). The Keychain doesn't sync between
/// them, so the phone hands over the anonymous account's token, and with it the latest glance so the watch face is
/// right even before the watch has reached the server itself. Application context only keeps the newest copy, which
/// is all either side needs, and it's delivered whenever the other side next wakes.
@MainActor
final class WatchLink: NSObject {
    static let shared = WatchLink()

    /// The watch: called after the phone's latest copy has been saved (token in the Keychain, glance in the App Group).
    var onReceive: (() -> Void)?
    private var pending: [String: Any]?

    func activate() {
        #if canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        #endif
    }

    /// The phone: hand the token and the latest glance to the watch. Sent again only when something changed.
    func share(token: String?, glance: Glance) {
        #if os(iOS)
        var context: [String: Any] = [:]
        if let token { context["token"] = token }
        if let data = try? JSONEncoder().encode(glance) { context["glance"] = data }
        pending = context
        flush()
        #endif
    }

    #if os(iOS)
    private func flush() {
        let session = WCSession.default
        guard let context = pending, WCSession.isSupported(), session.activationState == .activated,
              session.isPaired, session.isWatchAppInstalled else { return }
        try? session.updateApplicationContext(context)
        pending = nil
    }
    #endif

    #if os(watchOS)
    /// Saves what the phone sent. Plain values only, so it can cross from the session's queue.
    fileprivate func store(token: String?, glance: Data?) {
        if let token, !token.isEmpty, KeychainTokenStore().load() != token { KeychainTokenStore().save(token) }
        if let glance, let g = try? JSONDecoder().decode(Glance.self, from: glance) {
            let store = GlanceStore(appGroup: AppInfo.appGroup)
            // Never step back to an older copy than what the watch fetched itself.
            if (store.load()?.updatedAt ?? .distantPast) <= g.updatedAt {
                try? store.save(g)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        onReceive?()
    }
    #endif
}

#if canImport(WatchConnectivity)
extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        #if os(iOS)
        Task { @MainActor in self.flush() }
        #else
        let context = session.receivedApplicationContext
        let token = context["token"] as? String
        let glance = context["glance"] as? Data
        Task { @MainActor in self.store(token: token, glance: glance) }
        #endif
    }

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.flush() }
    }
    #else
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let token = context["token"] as? String
        let glance = context["glance"] as? Data
        Task { @MainActor in self.store(token: token, glance: glance) }
    }
    #endif
}
#endif
