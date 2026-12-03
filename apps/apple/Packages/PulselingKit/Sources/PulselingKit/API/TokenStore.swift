import Foundation

/// Where the anonymous account's bearer token lives. The Keychain doesn't sync between iPhone and Watch, so the phone
/// hands the token to the watch over WatchConnectivity at first pairing (docs/design/11, 数据流).
public protocol TokenStore: Sendable {
    func load() -> String?
    func save(_ token: String)
    func clear()
}

/// For tests and previews.
public final class MemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    public init(_ token: String? = nil) {
        self.token = token
    }

    public func load() -> String? { lock.withLock { token } }
    public func save(_ token: String) { lock.withLock { self.token = token } }
    public func clear() { lock.withLock { token = nil } }
}

#if canImport(Security)
import Security

/// The token in the Keychain, synced through iCloud Keychain (end-to-end encrypted) so a new phone on the same Apple ID
/// finds the same pet; readable after first unlock so background wake-ups can upload. Tokens saved before syncing was
/// switched on (this device only) are found too and moved over the first time they're read.
public struct KeychainTokenStore: TokenStore {
    let service: String
    let account = "token"

    public init(service: String = "pulseling.api") {
        self.service = service
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    public func load() -> String? {
        var q = query
        q[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        q[kSecReturnData as String] = true
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let item = out as? [String: Any],
              let data = item[kSecValueData as String] as? Data,
              let token = String(data: data, encoding: .utf8)
        else { return nil }
        // Saved before syncing: save it again, synced (tried once per launch; every request reads the token).
        if (item[kSecAttrSynchronizable as String] as? Bool) != true, SyncOnce.shared.first() { save(token) }
        return token
    }

    public func save(_ token: String) {
        clear()
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrSynchronizable as String] = true
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        if SecItemAdd(q as CFDictionary, nil) != errSecSuccess {
            // No iCloud Keychain (signed out, or a simulator without it): keep it on this device rather than lose it.
            q[kSecAttrSynchronizable as String] = false
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }

    public func clear() {
        var q = query
        q[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        SecItemDelete(q as CFDictionary)
    }
}
/// One try per launch at moving a device-only token into iCloud Keychain.
private final class SyncOnce: @unchecked Sendable {
    static let shared = SyncOnce()
    private let lock = NSLock()
    private var done = false
    func first() -> Bool {
        lock.withLock {
            defer { done = true }
            return !done
        }
    }
}
#endif
