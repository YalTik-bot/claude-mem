import Foundation

/// Which certificate we accept, and from whom.
public struct TrustPolicy: Equatable, Sendable {
    public var host: String
    /// SHA-256 of the certificate stored when pairing. `nil` only before the first pairing.
    public var pinnedFingerprint: String?

    public init(host: String, pinnedFingerprint: String? = nil) {
        self.host = host
        self.pinnedFingerprint = pinnedFingerprint
    }
}

public struct HTTPResult: Sendable {
    public var status: Int
    public var body: Data
    public var fingerprint: String?

    public init(status: Int, body: Data, fingerprint: String? = nil) {
        self.status = status
        self.body = body
        self.fingerprint = fingerprint
    }
}

public protocol HTTPTransport: Sendable {
    func get(_ url: URL, trust: TrustPolicy, timeout: Duration) async throws -> HTTPResult
}

public protocol WebSocketConnection: AnyObject, Sendable {
    var fingerprint: String? { get }
    func send(_ text: String) async throws
    func receive() async throws -> String
    /// Ends the connection and makes a pending `receive` throw.
    func close()
}

public protocol WebSocketConnector: Sendable {
    func open(_ url: URL, trust: TrustPolicy, timeout: Duration) async throws -> any WebSocketConnection
}
