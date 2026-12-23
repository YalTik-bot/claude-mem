import Foundation

/// Keeps every connection on the local network.
public enum LocalAddress {
    /// Private and link-local IPv4 addresses, loopback, and `.local` names.
    public static func isAllowed(_ host: String) -> Bool {
        if let octets = octets(host) {
            switch (octets[0], octets[1]) {
            case (10, _), (127, _), (192, 168), (169, 254): return true
            case (172, 16...31): return true
            default: return false
            }
        }
        let name = host.lowercased()
        guard name.hasSuffix(".local"), name.count > 6 else { return false }
        return name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == ".") }
    }

    /// Cleans up what somebody types or pastes, such as `http://192.168.1.20:8001/`.
    public static func normalize(_ input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let scheme = text.range(of: "://") { text = String(text[scheme.upperBound...]) }
        text = String(text.prefix { $0 != "/" && $0 != ":" })
        // The number pad offers a comma as decimal separator in many regions.
        text = text.replacingOccurrences(of: ",", with: ".")
        if let octets = octets(text) { text = octets.map(String.init).joined(separator: ".") }
        return isAllowed(text) ? text : nil
    }

    static func octets(_ host: String) -> [UInt8]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let octets = parts.compactMap { part in part.allSatisfy(\.isNumber) ? UInt8(part) : nil }
        return octets.count == 4 ? octets : nil
    }
}

public struct MACAddress: Equatable, Sendable, CustomStringConvertible {
    public let bytes: [UInt8]

    public init?(_ text: String) {
        let hex = text.filter { $0 != ":" && $0 != "-" }
        guard hex.count == 12 else { return nil }
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        // Some firmware reports an all-zero address when the interface is unused.
        guard bytes.contains(where: { $0 != 0 }) else { return nil }
        self.bytes = bytes
    }

    public var description: String {
        bytes.map { String(format: "%02x", $0) }.joined(separator: ":")
    }
}
