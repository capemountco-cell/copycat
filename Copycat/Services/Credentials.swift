import Foundation
import Security

struct DeviceCredentials: Equatable {
    var deviceId: String
    var secret: String

    static func generate() -> DeviceCredentials {
        DeviceCredentials(deviceId: UUID().uuidString.lowercased(), secret: randomSecret())
    }

    static func randomSecret() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max) }
        }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// A recovery code carries both halves so a new install can reattach to its backup.
enum RecoveryCode {
    static let prefix = "CC1-"

    static func make(_ c: DeviceCredentials) -> String {
        let raw = Data("\(c.deviceId):\(c.secret)".utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return prefix + raw
    }

    static func parse(_ code: String) -> DeviceCredentials? {
        var value = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.hasPrefix(prefix) else { return nil }
        value.removeFirst(prefix.count)
        var b64 = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64), let text = String(data: data, encoding: .utf8) else { return nil }
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0].count >= 16, parts[1].count >= 24 else { return nil }
        return DeviceCredentials(deviceId: parts[0], secret: parts[1])
    }
}

/// Keeps the install's sync credentials in the Keychain.
enum CredentialStore {
    private static let service = "com.capemountco.copycat.sync"
    private static let account = "device"

    static func load() -> DeviceCredentials {
        if let existing = read() { return existing }
        let fresh = DeviceCredentials.generate()
        save(fresh)
        return fresh
    }

    static func read() -> DeviceCredentials? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let code = String(data: data, encoding: .utf8)
        else { return fallbackRead() }
        return RecoveryCode.parse(code)
    }

    static func save(_ credentials: DeviceCredentials) {
        let code = RecoveryCode.make(credentials)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(code.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        if SecItemAdd(add as CFDictionary, nil) != errSecSuccess {
            // Some sideload signing setups have no keychain access group; keep it in defaults instead.
            UserDefaults.standard.set(code, forKey: "sync.fallbackCode")
        }
    }

    private static func fallbackRead() -> DeviceCredentials? {
        UserDefaults.standard.string(forKey: "sync.fallbackCode").flatMap(RecoveryCode.parse)
    }
}
