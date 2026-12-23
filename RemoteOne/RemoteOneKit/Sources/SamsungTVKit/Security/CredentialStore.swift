import Foundation

/// What proves to the TV that it allowed us, and to us that it is the same TV.
public struct PairingCredential: Codable, Equatable, Sendable {
    public var token: String?
    /// Present when the pairing was made over the encrypted port.
    public var certificateFingerprint: String?

    public init(token: String? = nil, certificateFingerprint: String? = nil) {
        self.token = token
        self.certificateFingerprint = certificateFingerprint
    }
}

public protocol CredentialStore: Sendable {
    func credential(for deviceID: String) throws -> PairingCredential?
    func save(_ credential: PairingCredential, for deviceID: String) throws
    func remove(for deviceID: String) throws
    func removeAll() throws
}

/// For tests and previews only; forgets everything when the app closes.
public final class InMemoryCredentialStore: CredentialStore {
    private let storage = Locked<[String: PairingCredential]>([:])

    public init(_ initial: [String: PairingCredential] = [:]) {
        storage.withLock { $0 = initial }
    }

    public func credential(for deviceID: String) -> PairingCredential? { storage.withLock { $0[deviceID] } }
    public func save(_ credential: PairingCredential, for deviceID: String) { storage.withLock { $0[deviceID] = credential } }
    public func remove(for deviceID: String) { storage.withLock { $0[deviceID] = nil } }
    public func removeAll() { storage.withLock { $0 = [:] } }
}
