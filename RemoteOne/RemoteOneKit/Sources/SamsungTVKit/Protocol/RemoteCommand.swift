import Foundation

/// A message from the phone to the TV over the `samsung.remote.control` channel.
public enum RemoteCommand: Equatable, Sendable {
    case click(RemoteKey)
    case press(RemoteKey)
    case release(RemoteKey)
    /// Replaces the content of the focused text field.
    case text(String)
    /// Announces text input; some firmware ignores text without it.
    case textAnnouncement
    case endText
    case moveCursor(x: Int, y: Int)
    case leftClick
    case requestInstalledApps
    case requestIcon(path: String)
    case launch(TVApp)

    public func encoded() throws -> String {
        let object: [String: Any]
        switch self {
        case .click(let key): object = Self.key("Click", key)
        case .press(let key): object = Self.key("Press", key)
        case .release(let key): object = Self.key("Release", key)
        case .text(let text):
            object = Self.control([
                "Cmd": Data(text.utf8).base64EncodedString(),
                "DataOfCmd": "base64",
                "TypeOfRemote": "SendInputString",
            ])
        case .textAnnouncement:
            object = Self.emit("custom.remote.textReceived", to: "broadcast")
        case .endText:
            object = Self.control(["TypeOfRemote": "SendInputEnd"])
        case .moveCursor(let x, let y):
            object = Self.control([
                "Cmd": "Move",
                "Position": ["x": x, "y": y, "Time": "0"] as [String: Any],
                "TypeOfRemote": "ProcessMouseDevice",
            ])
        case .leftClick:
            object = Self.control(["Cmd": "LeftClick", "TypeOfRemote": "ProcessMouseDevice"])
        case .requestInstalledApps:
            object = Self.emit("ed.installedApp.get", to: "host")
        case .requestIcon(let path):
            object = Self.emit("ed.apps.icon", to: "host", data: ["iconPath": path])
        case .launch(let app):
            object = Self.emit("ed.apps.launch", to: "host", data: [
                "action_type": app.kind.rawValue,
                "appId": app.id,
                "metaTag": "",
            ])
        }
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    private static func key(_ command: String, _ key: RemoteKey) -> [String: Any] {
        control([
            "Cmd": command,
            "DataOfCmd": key.rawValue,
            "Option": "false",
            "TypeOfRemote": "SendRemoteKey",
        ])
    }

    private static func control(_ params: [String: Any]) -> [String: Any] {
        ["method": "ms.remote.control", "params": params]
    }

    private static func emit(_ event: String, to: String, data: [String: Any]? = nil) -> [String: Any] {
        var params: [String: Any] = ["event": event, "to": to]
        params["data"] = data
        return ["method": "ms.channel.emit", "params": params]
    }
}
