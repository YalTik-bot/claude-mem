import Foundation

/// The answer to `GET /api/v2/`.
///
/// Samsung sends booleans as strings and leaves out fields per model year, so
/// everything except the identity is optional.
public struct DeviceInfo: Equatable, Sendable {
    public var id: String
    public var name: String
    public var modelName: String?
    /// Platform code such as `16_JAZZM_UHD`; the first two digits are the model year.
    public var platformCode: String?
    public var operatingSystem: String?
    public var firmware: String?
    public var resolution: String?
    public var networkType: String?
    public var wifiMAC: String?
    public var tokenAuthSupport: Bool
    /// Only newer firmware reports this. `nil` means "the TV doesn't say".
    public var powerState: String?

    public var modelYear: Int? {
        guard let prefix = platformCode?.prefix(2), prefix.count == 2, let year = Int(prefix) else { return nil }
        return 2000 + year
    }

    public init(data: Data) throws {
        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let device = root["device"] as? [String: Any]
        else { throw TVError.notASamsungTV }

        func string(_ key: String) -> String? {
            let value = (device[key] as? String) ?? (root[key] as? String)
            return value?.isEmpty == false ? value : nil
        }
        func bool(_ key: String) -> Bool {
            if let flag = device[key] as? Bool { return flag }
            return (device[key] as? String)?.lowercased() == "true"
        }

        let type = string("type") ?? ""
        guard type.localizedCaseInsensitiveContains("samsung"),
              let identifier = string("duid") ?? string("udn") ?? string("id")
        else { throw TVError.notASamsungTV }

        id = identifier
        name = string("name") ?? "Samsung TV"
        modelName = string("modelName")
        platformCode = string("model")
        operatingSystem = string("OS")
        firmware = string("firmwareVersion").flatMap { $0 == "Unknown" ? nil : $0 }
        resolution = string("resolution")
        networkType = string("networkType")
        wifiMAC = string("wifiMac").flatMap { MACAddress($0)?.description }
        tokenAuthSupport = bool("TokenAuthSupport")
        powerState = string("PowerState")?.lowercased()
    }
}
