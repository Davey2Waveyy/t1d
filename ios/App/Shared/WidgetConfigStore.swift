import Foundation
import Security
import CryptoKit

// Shared by the App (writes, via BetaTraceNativePlugin) and the widget extension (reads).
// Keychain item in the shared access group "<TeamPrefix>com.davidcilliers.betatrace.shared",
// AfterFirstUnlockThisDeviceOnly so the widget can read it while the phone is locked.

struct DexcomLogin: Codable, Equatable {
    var accountName: String
    var password: String
    var region: String // "ous" | "us" | "jp"
}

struct WidgetConfig: Codable, Equatable {
    var dexcom: DexcomLogin?
    var unit: String = "mmol" // "mmol" | "mgdl"
    var low: Double = 70      // mg/dL
    var high: Double = 180    // mg/dL
    /// Stamped by the app on every explicit Dexcom sign-in, so a re-login with the same password clears the widget's lockout guard.
    var dexcomSavedAt: Double?

    /// Changes whenever the Dexcom login changes; the widget's lockout guard keys off it.
    var dexcomHash: String {
        guard let d = dexcom else { return "" }
        let digest = SHA256.hash(data: Data("\(d.region)\n\(d.accountName)\n\(d.password)\n\(dexcomSavedAt ?? 0)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

enum WidgetConfigStore {
    static let service = "com.davidcilliers.betatrace.widget"
    static let account = "config"

    /// "$(AppIdentifierPrefix)" is substituted into Info.plist key AppIdentifierPrefix at build time.
    static var accessGroup: String? {
        guard let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String,
              !prefix.isEmpty, !prefix.hasPrefix("$(") else { return nil }
        return prefix + "com.davidcilliers.betatrace.shared"
    }

    private static func query(group: String?) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let group { q[kSecAttrAccessGroup as String] = group }
        return q
    }

    static func load() -> WidgetConfig? {
        var q = query(group: accessGroup)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(WidgetConfig.self, from: data)
    }

    @discardableResult
    static func save(_ config: WidgetConfig) -> OSStatus {
        guard let data = try? JSONEncoder().encode(config) else { return errSecParam }
        var status = write(data, group: accessGroup)
        // ponytail: unsigned simulator builds lack the keychain-access-groups entitlement; fall back to the
        // app's default group there (the widget then can't read it, which only matters on signed builds).
        if status == errSecMissingEntitlement, accessGroup != nil { status = write(data, group: nil) }
        return status
    }

    private static func write(_ data: Data, group: String?) -> OSStatus {
        let q = query(group: group)
        let attrs: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, // not restored from backups onto other devices
        ]
        let status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        return SecItemAdd(q.merging(attrs) { $1 } as CFDictionary, nil)
    }
}
