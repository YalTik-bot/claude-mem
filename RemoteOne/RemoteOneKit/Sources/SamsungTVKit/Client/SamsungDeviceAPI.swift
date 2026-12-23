import Foundation

/// The HTTP side of the TV: who it is, what it can do, and whether an app runs.
public struct SamsungDeviceAPI: Sendable {
    private let http: any HTTPTransport

    public init(http: any HTTPTransport) { self.http = http }

    /// Asks the plain port, which every 2016 TV has. It only returns public facts.
    public func info(host: String, timeout: Duration = .seconds(4)) async throws -> DeviceInfo {
        let url = try SamsungEndpoint.info(host: host, security: .unencrypted)
        let result = try await http.get(url, trust: TrustPolicy(host: host), timeout: timeout)
        guard result.status == 200 else { throw TVError.notASamsungTV }
        return try DeviceInfo(data: result.body)
    }

    /// Asks the encrypted port. Success proves that the TV supports it.
    public func secureInfo(host: String, pin: String?, timeout: Duration = .seconds(4)) async throws -> (DeviceInfo, String?) {
        let url = try SamsungEndpoint.info(host: host, security: .encrypted)
        let result = try await http.get(url, trust: TrustPolicy(host: host, pinnedFingerprint: pin), timeout: timeout)
        guard result.status == 200 else { throw TVError.notASamsungTV }
        return (try DeviceInfo(data: result.body), result.fingerprint)
    }

    /// `nil` when the TV doesn't know the app or doesn't offer this information.
    public func appStatus(host: String, id: String, timeout: Duration = .seconds(3)) async throws -> AppStatus? {
        let url = try SamsungEndpoint.application(host: host, security: .unencrypted, id: id)
        let result = try await http.get(url, trust: TrustPolicy(host: host), timeout: timeout)
        return result.status == 200 ? AppStatus(data: result.body) : nil
    }

    /// Which of the publicly documented apps this TV confirms having.
    public func confirmedApps(host: String, candidates: [TVApp] = TVApp.documentedCandidates) async -> [TVApp] {
        var found: [TVApp] = []
        // One at a time: the TV's small web server doesn't like bursts.
        for app in candidates {
            if Task.isCancelled { break }
            guard let status = try? await appStatus(host: host, id: app.id) else { continue }
            var confirmed = app
            confirmed.name = status.name ?? app.name
            found.append(confirmed)
        }
        return found
    }
}
