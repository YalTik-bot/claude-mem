#if canImport(Network)
import Foundation
import Network

/// Looks for `_samsungmsf._tcp`, the service of Samsung's own Smart View SDK.
/// Also what triggers, and tells us about, the Local Network permission.
public struct BonjourSource: DiscoverySource {
    public static let serviceType = "_samsungmsf._tcp"
    private static let policyDenied: DNSServiceErrorType = -65570

    public init() {}

    public func search() -> AsyncStream<DiscoveryFinding> {
        AsyncStream { continuation in
            let queue = DispatchQueue(label: "app.remoteone.bonjour")
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: .tcp)
            let resolving = Locked<[NWEndpoint: NWConnection]>([:])

            browser.stateUpdateHandler = { state in
                switch state {
                case .waiting(.dns(Self.policyDenied)), .failed(.dns(Self.policyDenied)):
                    continuation.yield(.permissionDenied)
                case .failed:
                    continuation.yield(.unavailable)
                    continuation.finish()
                default:
                    break
                }
            }
            browser.browseResultsChangedHandler = { results, _ in
                for result in results {
                    // The TV usually publishes its own address in the `se` field.
                    if case .bonjour(let record) = result.metadata,
                       let address = record["se"], let host = URL(string: address)?.host, LocalAddress.isAllowed(host) {
                        continuation.yield(.candidate(host: host))
                        continue
                    }
                    Self.resolve(result.endpoint, tracking: resolving, on: queue) {
                        continuation.yield(.candidate(host: $0))
                    }
                }
            }
            continuation.onTermination = { _ in
                browser.cancel()
                resolving.withLock { connections in
                    connections.values.forEach { $0.cancel() }
                    connections = [:]
                }
            }
            browser.start(queue: queue)
        }
    }

    /// Connecting is the supported way to turn a Bonjour name into an address.
    private static func resolve(
        _ endpoint: NWEndpoint,
        tracking resolving: Locked<[NWEndpoint: NWConnection]>,
        on queue: DispatchQueue,
        found: @escaping @Sendable (String) -> Void
    ) {
        let parameters = NWParameters.tcp
        if let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options { ip.version = .v4 }
        let connection = NWConnection(to: endpoint, using: parameters)
        let isNew = resolving.withLock { connections in
            guard connections[endpoint] == nil else { return false }
            connections[endpoint] = connection
            return true
        }
        guard isNew else { return }
        connection.stateUpdateHandler = { [weak connection] state in
            switch state {
            case .ready:
                if case .hostPort(.ipv4(let address), _)? = connection?.currentPath?.remoteEndpoint {
                    // Printed with the interface, as in `192.168.1.20%en0`.
                    let host = String("\(address)".prefix { $0 != "%" })
                    if LocalAddress.isAllowed(host) { found(host) }
                }
                connection?.cancel()
            case .failed:
                connection?.cancel()
            default:
                break
            }
        }
        connection.start(queue: queue)
    }
}
#endif
