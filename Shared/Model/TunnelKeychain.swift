// SPDX-License-Identifier: MIT

import Foundation
import Security

/// Stores each tunnel's wg-quick config, which holds its private key, in the keychain.
///
/// The App Group is also a keychain access group, so the app writes the config and
/// the tunnel extension reads it. On the Mac, App Groups don't share keychain items, so
/// the app and extension have a keychain group of their own. Items are readable after the first unlock, so a
/// tunnel can start while the device is locked.
enum TunnelKeychain {
    struct KeychainError: LocalizedError {
        let status: OSStatus

        var errorDescription: String? {
            let reason = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
            return "The keychain said: \(reason) (\(status))"
        }
    }

    private static let service = "dev.joaodforce.warren.tunnel-config"

    private static var baseQuery: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccessGroup: Bundle.main.warrenKeychainGroup,
            kSecUseDataProtectionKeychain: true,
        ]
    }

    private static func query(for id: UUID) -> [CFString: Any] {
        baseQuery.merging([kSecAttrAccount: id.uuidString]) { $1 }
    }

    static func save(_ config: String, for id: UUID) throws {
        let values: [CFString: Any] = [
            kSecValueData: Data(config.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock,
        ]
        var status = SecItemUpdate(query(for: id) as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query(for: id).merging(values) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    static func config(for id: UUID) -> String? {
        var result: CFTypeRef?
        let query = query(for: id).merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ id: UUID) {
        SecItemDelete(query(for: id) as CFDictionary)
    }

    /// Deletes configs whose VPN profile is gone, for example after the user
    /// removed the profile in Settings.
    static func deleteAll(except ids: Set<UUID>) {
        var result: CFTypeRef?
        let query = baseQuery.merging([kSecReturnAttributes: true, kSecMatchLimit: kSecMatchLimitAll]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let items = result as? [[CFString: Any]] else { return }
        for item in items {
            guard let id = (item[kSecAttrAccount] as? String).flatMap(UUID.init(uuidString:)), !ids.contains(id) else { continue }
            delete(id)
        }
    }
}
