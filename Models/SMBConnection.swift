import Foundation
import Security

/// 一台电脑的共享连接配置。密码单独放 Keychain，不落 UserDefaults。
struct SMBConnection: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String = ""
    var host: String = ""
    var port: Int = 445
    var share: String = ""
    var username: String = ""
    var domain: String = "WORKGROUP"

    var displayName: String {
        if !name.isEmpty { return name }
        if !share.isEmpty { return share }
        return host
    }

    var subtitle: String {
        var parts: [String] = []
        if !host.isEmpty { parts.append(host) }
        if !share.isEmpty { parts.append(share) }
        if !username.isEmpty { parts.append(username) }
        return parts.joined(separator: " · ")
    }
}

enum Keychain {
    private static let service = "com.lanfile.app.smb"

    static func set(_ value: String, for account: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let text = String(data: data, encoding: .utf8)
        else { return nil }
        return text
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// 一次已建立（或即将建立）的共享会话。
struct ActiveSession: Identifiable {
    let connection: SMBConnection
    let password: String
    let share: String

    var id: String { connection.id.uuidString + "#" + share }
    var title: String { share.isEmpty ? connection.displayName : share }
}
