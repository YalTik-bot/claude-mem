import Foundation

public enum DiscoveryFinding: Equatable, Sendable {
    /// An address worth asking whether it is a Samsung TV.
    case candidate(host: String)
    /// This source can't be used here, for example SSDP without entitlement.
    case unavailable
    case permissionDenied
}

public protocol DiscoverySource: Sendable {
    /// Ends by itself or when the consumer stops listening.
    func search() -> AsyncStream<DiscoveryFinding>
}
