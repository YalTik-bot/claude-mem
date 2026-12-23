import Foundation

/// Builds the only URLs this app ever talks to.
public enum SamsungEndpoint {
    public static let clientName = "Remote One"
    public static let securePort = 8002
    public static let insecurePort = 8001

    public static func info(host: String, security: ConnectionSecurity) throws -> URL {
        try rest(host: host, security: security, path: "/api/v2/")
    }

    public static func application(host: String, security: ConnectionSecurity, id: String) throws -> URL {
        try rest(host: host, security: security, path: "/api/v2/applications/\(id)")
    }

    public static func remoteControl(host: String, security: ConnectionSecurity, token: String?) throws -> URL {
        var components = try base(host: host, security: security)
        components.scheme = security == .encrypted ? "wss" : "ws"
        components.path = "/api/v2/channels/samsung.remote.control"
        var query = "name=" + escape(Data(clientName.utf8).base64EncodedString())
        // A token over the plain port would leak it, and the TV ignores it there.
        if security == .encrypted, let token { query += "&token=" + escape(token) }
        components.percentEncodedQuery = query
        guard let url = components.url else { throw TVError.invalidAddress }
        return url
    }

    private static func rest(host: String, security: ConnectionSecurity, path: String) throws -> URL {
        var components = try base(host: host, security: security)
        components.scheme = security == .encrypted ? "https" : "http"
        components.path = path
        guard let url = components.url else { throw TVError.invalidAddress }
        return url
    }

    private static func base(host: String, security: ConnectionSecurity) throws -> URLComponents {
        guard LocalAddress.isAllowed(host) else { throw TVError.invalidAddress }
        var components = URLComponents()
        components.host = host
        components.port = security == .encrypted ? securePort : insecurePort
        return components
    }

    private static func escape(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value
    }
}
