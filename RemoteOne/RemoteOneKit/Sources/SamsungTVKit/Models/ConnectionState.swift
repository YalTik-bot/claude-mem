import Foundation

public enum ConnectionSecurity: Equatable, Sendable {
    case encrypted
    case unencrypted
}

/// The one definition of where the connection stands.
/// `connected` is only ever reached after the TV itself confirmed the channel.
public enum ConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case awaitingAuthorization
    case connected(ConnectionSecurity)
    case reconnecting(attempt: Int)
    case failed(TVError)

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    public var isBusy: Bool {
        switch self {
        case .connecting, .awaitingAuthorization, .reconnecting: true
        case .disconnected, .connected, .failed: false
        }
    }

    public var label: String {
        switch self {
        case .disconnected: "Not connected"
        case .connecting: "Connecting…"
        case .awaitingAuthorization: "Waiting for the TV…"
        case .connected: "Connected"
        case .reconnecting: "Reconnecting…"
        case .failed(let error): error.title
        }
    }
}

/// What we can observe about the TV's power, separate from the connection.
public enum PowerStatus: Equatable, Sendable {
    /// Nothing checked yet.
    case unknown
    /// The TV reports that it is on.
    case on
    /// The TV reports that it is in standby.
    case standby
    /// The TV answers on the network, but this model doesn't report its power state.
    case responding
    /// Nothing answers: off, asleep, or on another network.
    case unreachable

    public init(info: DeviceInfo?) {
        guard let info else { self = .unreachable; return }
        switch info.powerState {
        case "on": self = .on
        case .some: self = .standby
        case nil: self = .responding
        }
    }

    public var label: String {
        switch self {
        case .unknown: "Not checked"
        case .on: "On"
        case .standby: "Standby"
        case .responding: "Responding"
        case .unreachable: "Off or unreachable"
        }
    }
}
