#if canImport(Network)
import Foundation
import Network

/// Reports whether the iPhone is on a network that can have a TV on it.
public struct NetworkMonitor: Sendable {
    public init() {}

    public func updates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                let local = path.availableInterfaces.contains { $0.type == .wifi || $0.type == .wiredEthernet }
                continuation.yield(path.status == .satisfied && local)
            }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "app.remoteone.network"))
        }
    }
}
#endif
