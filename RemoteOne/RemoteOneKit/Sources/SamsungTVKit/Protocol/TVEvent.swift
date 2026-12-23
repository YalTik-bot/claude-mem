import Foundation

/// A message from the TV to the phone.
public enum TVEvent: Equatable, Sendable {
    /// The channel is open and this client is allowed. Contains a token when the TV uses them.
    case channelConnected(token: String?)
    case unauthorized
    case timedOut
    case installedApps([TVApp])
    case icon(path: String, data: Data)
    case textInputStarted
    case textInputChanged(String)
    case textInputEnded
    case pointerEnabled
    case pointerDisabled
    case error(String)
    case other(String)

    public init?(message: String) {
        guard
            let root = try? JSONSerialization.jsonObject(with: Data(message.utf8)) as? [String: Any],
            let event = root["event"] as? String
        else { return nil }
        let data = root["data"] as? [String: Any]

        switch event {
        case "ms.channel.connect":
            self = .channelConnected(token: Self.token(in: data))
        case "ms.channel.unauthorized":
            self = .unauthorized
        case "ms.channel.timeOut":
            self = .timedOut
        case "ed.installedApp.get":
            self = .installedApps(Self.apps(in: data))
        case "ed.apps.icon":
            guard let path = data?["iconPath"] as? String,
                  let base64 = data?["imageBase64"] as? String,
                  let image = Data(base64Encoded: base64, options: .ignoreUnknownCharacters)
            else { self = .other(event); return }
            self = .icon(path: path, data: image)
        case "ms.remote.imeStart":
            self = .textInputStarted
        case "ms.remote.imeUpdate":
            guard let base64 = root["data"] as? String, let text = Data(base64Encoded: base64) else {
                self = .other(event)
                return
            }
            self = .textInputChanged(String(decoding: text, as: UTF8.self))
        case "ms.remote.imeEnd", "ms.remote.imeDone":
            self = .textInputEnded
        case "ms.remote.touchEnable":
            self = .pointerEnabled
        case "ms.remote.touchDisable":
            self = .pointerDisabled
        case "ms.error":
            self = .error(data?["message"] as? String ?? "Unknown error")
        default:
            self = .other(event)
        }
    }

    private static func token(in data: [String: Any]?) -> String? {
        func read(_ value: Any?) -> String? {
            if let string = value as? String { return string.isEmpty ? nil : string }
            if let number = value as? Int { return String(number) }
            return nil
        }
        return read(data?["token"])
    }

    private static func apps(in data: [String: Any]?) -> [TVApp] {
        let entries = data?["data"] as? [[String: Any]] ?? []
        return entries.compactMap { entry in
            guard let id = entry["appId"] as? String, let name = entry["name"] as? String, !id.isEmpty else { return nil }
            let type = entry["app_type"] as? Int ?? Int(entry["app_type"] as? String ?? "")
            return TVApp(id: id, name: name, kind: type == 2 ? .deepLink : .native, iconPath: entry["icon"] as? String)
        }
    }
}
