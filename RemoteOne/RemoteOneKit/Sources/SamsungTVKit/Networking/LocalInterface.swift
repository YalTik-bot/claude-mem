import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// The iPhone's own address on the Wi-Fi network.
public struct LocalInterface: Equatable, Sendable {
    public var address: UInt32
    public var netmask: UInt32

    public init(address: UInt32, netmask: UInt32) {
        self.address = address
        self.netmask = netmask
    }

    /// The hosts around us. Large networks are limited to our own /24, so a
    /// search never touches more than 253 addresses.
    public var neighbours: [String] {
        let mask = max(netmask, 0xFFFF_FF00)
        let network = address & mask
        let broadcast = network | ~mask
        guard broadcast > network + 1 else { return [] }
        return ((network + 1)..<broadcast).filter { $0 != address }.map(Self.text)
    }

    public var broadcastAddress: String { Self.text(address | ~netmask) }

    static func text(_ value: UInt32) -> String {
        "\(value >> 24).\((value >> 16) & 255).\((value >> 8) & 255).\(value & 255)"
    }

    /// `en0` is Wi-Fi on every iPhone. Mobile data interfaces are never considered.
    public static func current() -> LocalInterface? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var cursor = list
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard String(cString: entry.pointee.ifa_name).hasPrefix("en"),
                  let address = ipv4(entry.pointee.ifa_addr),
                  let netmask = ipv4(entry.pointee.ifa_netmask),
                  LocalAddress.isAllowed(text(address)), address >> 16 != 0xA9FE
            else { continue }
            return LocalInterface(address: address, netmask: netmask)
        }
        return nil
    }

    private static func ipv4(_ pointer: UnsafeMutablePointer<sockaddr>?) -> UInt32? {
        guard let pointer, pointer.pointee.sa_family == sa_family_t(AF_INET) else { return nil }
        return pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
            UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
        }
    }
}
