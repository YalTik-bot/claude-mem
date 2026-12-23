import Foundation

/// UPnP discovery. On an iPhone this needs Apple's multicast entitlement;
/// without it, sending fails and the source reports itself unavailable.
public struct SSDPSource: DiscoverySource {
    static let targets = [
        "urn:samsung.com:device:RemoteControlReceiver:1",
        "urn:schemas-upnp-org:device:MediaRenderer:1",
    ]

    private let duration: Duration

    public init(duration: Duration = .seconds(4)) { self.duration = duration }

    static func request(target: String) -> Data {
        Data("""
        M-SEARCH * HTTP/1.1\r
        HOST: 239.255.255.250:1900\r
        MAN: "ssdp:discover"\r
        MX: 2\r
        ST: \(target)\r
        \r

        """.utf8)
    }

    static func host(inResponse data: Data) -> String? {
        for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":"), line[..<colon].lowercased() == "location" else { continue }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard let host = URL(string: value)?.host, LocalAddress.isAllowed(host) else { return nil }
            return host
        }
        return nil
    }

    public func search() -> AsyncStream<DiscoveryFinding> {
        AsyncStream { continuation in
            let stopped = Locked(false)
            continuation.onTermination = { _ in stopped.withLock { $0 = true } }
            DispatchQueue.global(qos: .userInitiated).async { [duration] in
                defer { continuation.finish() }
                guard let socket = UDPSocket() else { continuation.yield(.unavailable); return }
                var sent = false
                for _ in 0..<2 {
                    for target in Self.targets {
                        sent = socket.send(Self.request(target: target), to: "239.255.255.250", port: 1900) || sent
                    }
                }
                guard sent else { continuation.yield(.unavailable); return }
                let deadline = Date().addingTimeInterval(duration.seconds)
                while Date() < deadline, !stopped.withLock({ $0 }) {
                    if let data = socket.receive(), let host = Self.host(inResponse: data) {
                        continuation.yield(.candidate(host: host))
                    }
                }
            }
        }
    }
}
