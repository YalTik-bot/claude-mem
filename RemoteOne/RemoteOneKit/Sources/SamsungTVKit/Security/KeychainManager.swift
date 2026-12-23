#if canImport(Security)
import Foundation
import Security

/// Stores pairings in the iOS Keychain: only on this device, never in a backup
/// that is restored elsewhere, and never in iCloud.
public struct KeychainManager: CredentialStore {
    private let service: String

    public init(service: String = "app.remoteone.pairing") { self.service = service }

    public func credential(for deviceID: String) throws -> PairingCredential? {
        var query = item(deviceID)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw TVError.credentialStorage }
        return try? JSONDecoder().decode(PairingCredential.self, from: data)
    }

    public func save(_ credential: PairingCredential, for deviceID: String) throws {
        let data = try JSONEncoder().encode(credential)
        let update = SecItemUpdate(item(deviceID) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw TVError.credentialStorage }
        var attributes = item(deviceID)
        attributes[kSecValueData] = data
        attributes[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw TVError.credentialStorage }
    }

    public func remove(for deviceID: String) throws {
        try delete(item(deviceID))
    }

    public func removeAll() throws {
        try delete([kSecClass: kSecClassGenericPassword, kSecAttrService: service])
    }

    private func delete(_ query: [CFString: Any]) throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw TVError.credentialStorage }
    }

    private func item(_ deviceID: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: deviceID]
    }
}
#endif
