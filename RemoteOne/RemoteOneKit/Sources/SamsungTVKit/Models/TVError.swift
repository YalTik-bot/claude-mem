import Foundation

/// Everything that can go wrong between the iPhone and the television.
public enum TVError: Error, Equatable, Sendable {
    case invalidAddress
    case unreachable
    case notASamsungTV
    /// The TV only offers the unencrypted port and the user has not agreed to it yet.
    case insecureOnly
    case authorizationDenied
    case authorizationTimedOut
    /// The TV presented a different certificate than the one stored when pairing.
    case certificateChanged
    case notConnected
    case connectionLost
    /// Commands arrive faster than the TV can process them.
    case tooManyCommands
    case localNetworkDenied
    case noMACAddress
    case credentialStorage
    case tvReported(String)

    /// Transient errors are worth retrying. The others need the user, and
    /// retrying them would only make the TV show its popup again and again.
    public var isTransient: Bool {
        switch self {
        case .unreachable, .connectionLost: true
        default: false
        }
    }

    public var title: String {
        switch self {
        case .invalidAddress: "That address isn't valid"
        case .unreachable: "Can't reach your TV"
        case .notASamsungTV: "No compatible Samsung TV there"
        case .insecureOnly: "This TV uses an unencrypted connection"
        case .authorizationDenied: "Remote One wasn't allowed"
        case .authorizationTimedOut: "No answer on the TV"
        case .certificateChanged: "The TV's identity has changed"
        case .notConnected: "Not connected"
        case .connectionLost: "Connection lost"
        case .tooManyCommands: "One moment"
        case .localNetworkDenied: "Local network access is off"
        case .noMACAddress: "Can't wake this TV"
        case .credentialStorage: "Pairing couldn't be saved"
        case .tvReported: "The TV reported a problem"
        }
    }

    public var message: String {
        switch self {
        case .invalidAddress:
            "Enter the TV's local IP address, for example 192.168.1.20."
        case .unreachable:
            "Check that the TV is on and connected to the same network as this iPhone."
        case .notASamsungTV:
            "A device answered, but not as a Samsung Smart TV from 2016 or later."
        case .insecureOnly:
            "It doesn't offer Samsung's encrypted port. Commands, including text you type, would travel unencrypted over your own Wi-Fi."
        case .authorizationDenied:
            "Try again and choose Allow on the TV. If no question appears, open Settings on the TV and remove Remote One from the list of blocked devices."
        case .authorizationTimedOut:
            "The TV didn't confirm in time. Try again and choose Allow on the TV."
        case .certificateChanged:
            "This can happen after a TV update or reset. Pair again only if you trust the network you're on."
        case .notConnected:
            "Connect to your TV first."
        case .connectionLost:
            "The TV closed the connection."
        case .tooManyCommands:
            "Commands are arriving faster than the TV can handle."
        case .localNetworkDenied:
            "Turn on Local Network for Remote One in iPhone Settings, under Privacy & Security."
        case .noMACAddress:
            "The TV hasn't shared its network address yet. Connect once while it's on."
        case .credentialStorage:
            "The iPhone Keychain refused to store the pairing. You may have to allow Remote One again next time."
        case .tvReported(let detail):
            detail
        }
    }
}
