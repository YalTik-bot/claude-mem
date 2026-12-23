import Foundation

/// An application the television itself reported as installed.
public struct TVApp: Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var kind: Kind
    public var iconPath: String?

    public enum Kind: String, Sendable {
        case deepLink = "DEEP_LINK"
        case native = "NATIVE_LAUNCH"
    }

    public init(id: String, name: String, kind: Kind, iconPath: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.iconPath = iconPath
    }

    /// Publicly documented identifiers. Never shown on their own: they are only
    /// used to *ask* the TV, and appear when the TV confirms the app is installed.
    public static let documentedCandidates: [TVApp] = [
        TVApp(id: "11101200001", name: "Netflix", kind: .deepLink),
        TVApp(id: "3201907018807", name: "Netflix", kind: .deepLink),
        TVApp(id: "111299001912", name: "YouTube", kind: .deepLink),
        TVApp(id: "3201512006785", name: "Prime Video", kind: .deepLink),
        TVApp(id: "3201910019365", name: "Prime Video", kind: .deepLink),
        TVApp(id: "3201901017640", name: "Disney+", kind: .deepLink),
        TVApp(id: "3201606009684", name: "Spotify", kind: .deepLink),
        TVApp(id: "3201512006963", name: "Plex", kind: .deepLink),
        TVApp(id: "3201807016597", name: "Apple TV", kind: .deepLink),
        TVApp(id: "org.tizen.browser", name: "Internet", kind: .native),
    ]
}

/// The answer to `GET /api/v2/applications/{id}`.
public struct AppStatus: Equatable, Sendable {
    public var name: String?
    public var isRunning: Bool
    public var isVisible: Bool

    public init(name: String? = nil, isRunning: Bool, isVisible: Bool) {
        self.name = name
        self.isRunning = isRunning
        self.isVisible = isVisible
    }

    init?(data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], root["id"] != nil else {
            return nil
        }
        name = root["name"] as? String
        isRunning = root["running"] as? Bool ?? false
        isVisible = root["visible"] as? Bool ?? false
    }
}
