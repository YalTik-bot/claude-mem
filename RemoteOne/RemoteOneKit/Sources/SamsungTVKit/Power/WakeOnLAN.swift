import Foundation

public enum WakeOnLAN {
    public struct Report: Equatable, Sendable {
        public var sentDirectly: Bool
        /// iOS only allows broadcasts for apps with Apple's multicast entitlement.
        public var sentAsBroadcast: Bool

        public init(sentDirectly: Bool, sentAsBroadcast: Bool) {
            self.sentDirectly = sentDirectly
            self.sentAsBroadcast = sentAsBroadcast
        }
    }

    /// Six times `FF`, then the MAC address sixteen times.
    public static func packet(for mac: MACAddress) -> Data {
        var data = Data(repeating: 0xFF, count: 6)
        for _ in 0..<16 { data.append(contentsOf: mac.bytes) }
        return data
    }

    /// Sending is all we can know here. Whether the TV woke up has to be checked separately.
    public static func send(to mac: MACAddress, host: String, interface: LocalInterface? = .current()) -> Report {
        let packet = packet(for: mac)
        var report = Report(sentDirectly: false, sentAsBroadcast: false)
        guard let socket = UDPSocket(broadcast: true) else { return report }
        let broadcasts = ["255.255.255.255", interface?.broadcastAddress].compactMap { $0 }
        for _ in 0..<3 {
            for port: UInt16 in [9, 7] {
                if socket.send(packet, to: host, port: port) { report.sentDirectly = true }
                for address in broadcasts where socket.send(packet, to: address, port: port) {
                    report.sentAsBroadcast = true
                }
            }
        }
        return report
    }
}
