import Foundation
import Security
import OpenDirectory

enum Keychain {
    private static let service = "app.fluidunlock.FluidUnlock"

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecAttrLabel as String] = "FluidUnlock – \(account)"
        let status = SecItemAdd(add as CFDictionary, nil)
        if status != errSecSuccess { Log.info("Keychain add failed: \(status)") }
    }

    static func get(_ account: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete(_ account: String) { set("", for: account) }

    // Well-known accounts
    static var systemPassword: String? {
        get { get("systemPassword") }
        set { set(newValue ?? "", for: "systemPassword") }
    }

    static var telegramToken: String? {
        get { get("telegramToken") }
        set { set(newValue ?? "", for: "telegramToken") }
    }

    static var companionToken: String {
        if let t = get("companionToken"), !t.isEmpty { return t }
        let t = randomToken()
        set(t, for: "companionToken")
        return t
    }

    static func regenerateCompanionToken() { set(randomToken(), for: "companionToken") }

    static func randomToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 18)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "x").replacingOccurrences(of: "/", with: "y").replacingOccurrences(of: "=", with: "")
    }

    /// Verifies the macOS login password for the current user via OpenDirectory.
    static func verifyMacPassword(_ password: String) -> Bool {
        do {
            let session = ODSession.default()
            let node = try ODNode(session: session, type: ODNodeType(kODNodeTypeLocalNodes))
            let record = try node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil)
            try record.verifyPassword(password)
            return true
        } catch {
            return false
        }
    }
}
