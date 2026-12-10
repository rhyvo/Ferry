import Foundation
import Security

enum KeyRead: Equatable {
    case found(String), missing, unreadable

    static let unreadableNote = String(localized: "Ferry couldn't read the API key from your Keychain. Allow Ferry when the Mac asks, or save the key again in Settings ▸ AI.")
}

enum Keychain {
    struct Failure: Error { let status: OSStatus }

    private static let lock = NSLock()
    private static var cache: [String: String] = [:]

    private static func cached(_ account: String, _ service: String) -> String? { lock.withLock { cache[service + "\u{0}" + account] } }
    private static func remember(_ value: String?, _ account: String, _ service: String) { lock.withLock { cache[service + "\u{0}" + account] = value } }

    private static func query(_ account: String, _ service: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func hasKey(_ account: String, service: String = "Ferry AI") -> Bool {
        if cached(account, service) != nil { return true }
        var q = query(account, service)
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess
    }

    static func read(_ account: String, service: String = "Ferry AI") -> KeyRead {
        if let v = cached(account, service) { return .found(v) }
        var q = query(account, service)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        let r = classify(status, out as? Data)
        if case .found(let v) = r { remember(v, account, service) }
        return r
    }

    static func classify(_ status: OSStatus, _ data: Data?) -> KeyRead {
        switch status {
        case errSecSuccess:
            guard let data, let s = String(data: data, encoding: .utf8),
                  !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .missing }
            return .found(s)
        case errSecItemNotFound:
            return .missing
        default:
            return .unreadable
        }
    }

    static func write(_ value: String, account: String, service: String = "Ferry AI") throws {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { delete(account, service: service); return }
        let data = Data(v.utf8)
        let status = SecItemUpdate(query(account, service) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { remember(v, account, service); return }
        if status != errSecItemNotFound { SecItemDelete(query(account, service) as CFDictionary) }
        var add = query(account, service)
        add[kSecValueData as String] = data
        let added = SecItemAdd(add as CFDictionary, nil)
        if added != errSecSuccess { throw Failure(status: added) }
        remember(v, account, service)
    }

    static func delete(_ account: String, service: String = "Ferry AI") {
        remember(nil, account, service)
        SecItemDelete(query(account, service) as CFDictionary)
    }
}
