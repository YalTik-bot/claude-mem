import Foundation
import SamsungTVKit

/// What the view models need from the outside world. Tests swap these out.
public struct Services: Sendable {
    public var client: SamsungTVClient
    public var api: SamsungDeviceAPI
    public var credentials: any CredentialStore
    public var discovery: TVDiscovery
    public var wake: @Sendable (MACAddress, String) -> WakeOnLAN.Report
    public var timing: Timing

    /// Waits that are long for people and short for tests.
    public struct Timing: Sendable {
        public var powerPoll: Duration = .seconds(2)
        public var powerOffPolls = 25
        public var powerOnPolls = 20
        public var appListTimeout: Duration = .seconds(6)
        public var appLaunchPoll: Duration = .seconds(1)
        public var appLaunchPolls = 8
        public var textDebounce: Duration = .milliseconds(120)
        public var maximumHold: Duration = .seconds(10)

        public init() {}
    }

    public init(
        client: SamsungTVClient, api: SamsungDeviceAPI, credentials: any CredentialStore, discovery: TVDiscovery,
        wake: @escaping @Sendable (MACAddress, String) -> WakeOnLAN.Report = { WakeOnLAN.send(to: $0, host: $1) },
        timing: Timing = Timing()
    ) {
        self.client = client
        self.api = api
        self.credentials = credentials
        self.discovery = discovery
        self.wake = wake
        self.timing = timing
    }

    #if canImport(Security) && canImport(Network)
    public static func live() -> Services {
        let api = SamsungDeviceAPI(http: URLSessionHTTPTransport())
        let credentials = KeychainManager()
        return Services(
            client: SamsungTVClient(connector: URLSessionWebSocketConnector(), api: api, credentials: credentials),
            api: api,
            credentials: credentials,
            discovery: TVDiscovery(sources: [BonjourSource(), SSDPSource()], api: api)
        )
    }
    #endif
}
