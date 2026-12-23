import Foundation

/// A television the app knows about. Contains nothing secret: tokens live in the Keychain.
public struct TVDevice: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var modelName: String?
    public var host: String
    public var macAddress: String?
    public var networkType: String?
    public var modelYear: Int?
    /// The user explicitly accepted the unencrypted port for this TV.
    public var allowsInsecureConnection: Bool
    public var lastConnected: Date?

    public init(
        id: String, name: String, modelName: String? = nil, host: String,
        macAddress: String? = nil, networkType: String? = nil, modelYear: Int? = nil,
        allowsInsecureConnection: Bool = false, lastConnected: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.modelName = modelName
        self.host = host
        self.macAddress = macAddress
        self.networkType = networkType
        self.modelYear = modelYear
        self.allowsInsecureConnection = allowsInsecureConnection
        self.lastConnected = lastConnected
    }

    public init(info: DeviceInfo, host: String) {
        self.init(
            id: info.id, name: Self.cleanName(info.name), modelName: info.modelName, host: host,
            macAddress: info.wifiMAC, networkType: info.networkType, modelYear: info.modelYear
        )
    }

    /// Takes over what the TV says about itself and keeps what the user decided.
    public mutating func refresh(from other: TVDevice) {
        name = other.name
        host = other.host
        modelName = other.modelName ?? modelName
        macAddress = other.macAddress ?? macAddress
        networkType = other.networkType ?? networkType
        modelYear = other.modelYear ?? modelYear
    }

    /// Samsung prefixes the name with `[TV] `.
    static func cleanName(_ name: String) -> String {
        name.hasPrefix("[TV] ") ? String(name.dropFirst(5)) : name
    }
}
