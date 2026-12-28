import Foundation
import Security

/// Keeps the key to the node's stored secrets in the Keychain, on this phone
/// only: it is never synced, and a backup restored on another phone does not
/// have it.
final class KeychainKeyStore: SecretKeyStore {
    private func query(_ name: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "org.freenet.river.node-key",
            kSecAttrAccount: name,
            kSecAttrSynchronizable: false,
        ]
    }

    func load(name: String) throws -> Data? {
        var query = query(name)
        query[kSecReturnData] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        // Only a missing item means "no key yet". After any other error the
        // node must not make a new key over existing secrets.
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let key = item as? Data else {
            throw Self.failure("read", status)
        }
        return key
    }

    func save(name: String, key: Data) throws {
        var item = query(name)
        item[kSecValueData] = key
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        // Fails when there is already a key, which must never be replaced.
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw Self.failure("write", status) }
    }

    private static func failure(_ action: String, _ status: OSStatus) -> SecretKeyStoreError {
        let text = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
        return .Failed(reason: "Keychain \(action) failed: \(text) (\(status))")
    }
}
