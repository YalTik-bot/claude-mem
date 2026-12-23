import Foundation
import Testing
@testable import SamsungTVKit
import TestSupport

@Suite struct ClientTests {
    private static func configuration() -> SamsungTVClient.Configuration {
        var configuration = SamsungTVClient.Configuration()
        configuration.authorizationTimeout = .milliseconds(300)
        configuration.authorizationHint = .milliseconds(20)
        configuration.pairedAuthorizationHint = .milliseconds(20)
        configuration.healthInterval = .milliseconds(30)
        configuration.commandInterval = .milliseconds(1)
        configuration.backoff = [.milliseconds(5), .milliseconds(5), .milliseconds(5)]
        return configuration
    }

    private struct Rig {
        let client: SamsungTVClient
        let connector: FakeConnector
        let http: FakeHTTP
        let credentials: InMemoryCredentialStore

        init(_ script: [Result<FakeSocket, TVError>], http: FakeHTTP, saved: PairingCredential? = nil) {
            connector = FakeConnector(script)
            self.http = http
            credentials = InMemoryCredentialStore(saved.map { [Sample.id: $0] } ?? [:])
            client = SamsungTVClient(connector: connector, api: SamsungDeviceAPI(http: http), credentials: credentials, configuration: ClientTests.configuration())
        }

        func reaches(_ state: ConnectionState) async -> Bool { await eventually { await client.state == state } }
    }

    private var plainTV: FakeHTTP { FakeHTTP([Sample.infoURL: Sample.ok(Sample.info())]) }
    private var secureTV: FakeHTTP {
        FakeHTTP([
            Sample.infoURL: Sample.ok(Sample.info(token: true)),
            Sample.secureInfoURL: Sample.ok(Sample.info(token: true), fingerprint: "aa"),
        ])
    }

    @Test func pairsOverTheEncryptedPortAndKeepsTheToken() async {
        let rig = Rig([.success(FakeSocket(fingerprint: "aa", greeting: [Sample.connectWithToken]))], http: secureTV)
        await rig.client.connect(to: Sample.device(insecure: false), autoReconnect: false)
        #expect(await rig.reaches(.connected(.encrypted)))
        #expect(rig.connector.requests.first?.url.scheme == "wss")
        #expect(rig.connector.requests.first?.trust.pinnedFingerprint == "aa", "the socket must meet the certificate seen by the probe")
        #expect(rig.credentials.credential(for: Sample.id) == PairingCredential(token: "12345678", certificateFingerprint: "aa"))
    }

    @Test func reusesTheTokenAndNeverFallsBackOnceEncrypted() async {
        let saved = PairingCredential(token: "777", certificateFingerprint: "aa")
        let rig = Rig([.success(FakeSocket(fingerprint: "aa", greeting: [Sample.connect]))], http: plainTV, saved: saved)
        await rig.client.connect(to: Sample.device(insecure: true), autoReconnect: false)
        #expect(await rig.reaches(.connected(.encrypted)))
        #expect(rig.connector.requests.first?.url.query?.contains("token=777") == true)
        #expect(rig.credentials.credential(for: Sample.id) == saved)

        let refused = Rig([.failure(.unreachable)], http: plainTV, saved: saved)
        await refused.client.connect(to: Sample.device(insecure: true), autoReconnect: false)
        #expect(await refused.reaches(.failed(.unreachable)))
        #expect(refused.connector.requests.allSatisfy { $0.url.scheme == "wss" })
    }

    @Test func asksBeforeUsingTheUnencryptedPort() async {
        let rig = Rig([], http: plainTV)
        await rig.client.connect(to: Sample.device(insecure: false), autoReconnect: true)
        #expect(await rig.reaches(.failed(.insecureOnly)))
        #expect(rig.connector.requests.isEmpty)
    }

    @Test func usesTheUnencryptedPortAfterConsent() async {
        let rig = Rig([.success(FakeSocket(greeting: [Sample.connect]))], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: false)
        #expect(await rig.reaches(.connected(.unencrypted)))
        #expect(rig.connector.requests.first?.url.scheme == "ws")
    }

    @Test func isNotConnectedUntilTheTVSaysSo() async {
        let socket = FakeSocket()
        let rig = Rig([.success(socket)], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: false)
        #expect(await rig.reaches(.awaitingAuthorization))
        await #expect(throws: TVError.notConnected) { try await rig.client.click(.up) }
        #expect(socket.sent.isEmpty)
        socket.deliver(Sample.connect)
        #expect(await rig.reaches(.connected(.unencrypted)))
    }

    @Test func denialIsFinalAndForgetsAnOldToken() async {
        let denied = #"{"event":"ms.channel.unauthorized"}"#
        let rig = Rig([.success(FakeSocket(fingerprint: "aa", greeting: [denied]))], http: secureTV,
                      saved: PairingCredential(token: "old", certificateFingerprint: "aa"))
        await rig.client.connect(to: Sample.device(), autoReconnect: true)
        #expect(await rig.reaches(.failed(.authorizationDenied)))
        #expect(rig.credentials.credential(for: Sample.id) == nil)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(rig.connector.requests.count == 1, "retrying would make the popup come back")
    }

    @Test func silenceOnTheTVTimesOut() async {
        let rig = Rig([.success(FakeSocket())], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: true)
        #expect(await rig.reaches(.failed(.authorizationTimedOut)))
    }

    @Test func aDifferentCertificateStopsEverything() async {
        let rig = Rig([.failure(.certificateChanged)], http: secureTV, saved: PairingCredential(token: "1", certificateFingerprint: "bb"))
        await rig.client.connect(to: Sample.device(), autoReconnect: true)
        #expect(await rig.reaches(.failed(.certificateChanged)))
        #expect(rig.credentials.credential(for: Sample.id) != nil, "only the user decides to pair again")
    }

    @Test func anotherTVOnTheSameAddressIsNotOurs() async {
        let http = FakeHTTP([Sample.infoURL: Sample.ok(Sample.info(id: "uuid:other"))])
        let rig = Rig([], http: http)
        await rig.client.connect(to: Sample.device(), autoReconnect: false)
        #expect(await rig.reaches(.failed(.unreachable)))
    }

    @Test func reconnectsAfterALostConnection() async throws {
        let first = FakeSocket(greeting: [Sample.connect]), second = FakeSocket(greeting: [Sample.connect])
        let rig = Rig([.success(first), .failure(.unreachable), .success(second)], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: true)
        #expect(await rig.reaches(.connected(.unencrypted)))
        first.close()
        #expect(await eventually { rig.connector.requests.count == 3 })
        #expect(await rig.reaches(.connected(.unencrypted)))
        try await rig.client.click(.home)
        #expect(second.sent.count == 1)
    }

    @Test func givesUpAfterTheLastAttempt() async {
        let rig = Rig([.failure(.unreachable)], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: true)
        #expect(await rig.reaches(.failed(.unreachable)))
        #expect(rig.connector.requests.count == 4)
    }

    @Test func staysDownWhenReconnectingIsOff() async {
        let socket = FakeSocket(greeting: [Sample.connect])
        let rig = Rig([.success(socket)], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: false)
        #expect(await rig.reaches(.connected(.unencrypted)))
        socket.close()
        #expect(await rig.reaches(.failed(.connectionLost)))
    }

    @Test func noticesATVThatDisappearsSilently() async {
        let http = plainTV
        let socket = FakeSocket(greeting: [Sample.connect])
        let rig = Rig([.success(socket)], http: http)
        await rig.client.connect(to: Sample.device(), autoReconnect: false)
        #expect(await rig.reaches(.connected(.unencrypted)))
        http.set(Sample.infoURL, nil)
        #expect(await rig.reaches(.failed(.connectionLost)))
        #expect(socket.isClosed)
    }

    @Test func disconnectClosesTheSocketAndStaysDisconnected() async {
        let socket = FakeSocket(greeting: [Sample.connect])
        let rig = Rig([.success(socket)], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: true)
        #expect(await rig.reaches(.connected(.unencrypted)))
        await rig.client.disconnect()
        #expect(socket.isClosed)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await rig.client.state == .disconnected)
        #expect(rig.connector.requests.count == 1)
    }

    @Test func announcesTextOncePerField() async throws {
        let socket = FakeSocket(greeting: [Sample.connect])
        let rig = Rig([.success(socket)], http: plainTV)
        await rig.client.connect(to: Sample.device(), autoReconnect: false)
        #expect(await rig.reaches(.connected(.unencrypted)))
        try await rig.client.setText("a")
        try await rig.client.setText("ab")
        try await rig.client.endText()
        let expected = try [RemoteCommand.textAnnouncement, .text("a"), .text("ab"), .endText].map { try $0.encoded() }
        #expect(socket.sent == expected)
    }
}

@Suite struct DiscoveryTests {
    private func search(_ sources: [any DiscoverySource], http: FakeHTTP, neighbours: [String] = [], known: [String] = []) async -> [DiscoveryUpdate] {
        var configuration = TVDiscovery.Configuration()
        configuration.quickPhase = .milliseconds(80)
        let discovery = TVDiscovery(sources: sources, api: SamsungDeviceAPI(http: http), neighbours: { neighbours }, configuration: configuration)
        var updates: [DiscoveryUpdate] = []
        for await update in discovery.search(knownHosts: known) { updates.append(update) }
        return updates
    }

    private var tv: FakeHTTP { FakeHTTP([Sample.infoURL: Sample.ok(Sample.info())]) }
    private var expected: TVDevice { get throws { TVDevice(info: try DeviceInfo(data: Sample.info()), host: Sample.host) } }

    @Test func reportsATVOnceEvenIfTwoSourcesFindIt() async throws {
        let source = FakeSource([.candidate(host: Sample.host)])
        let updates = await search([source, source], http: tv, neighbours: ["192.168.1.99"])
        #expect(updates == [.found(try expected), .finished], "no scan is needed once something was found")
    }

    @Test func asksTheNetworkOnlyWhenNothingElseWorks() async throws {
        let http = tv
        let updates = await search([FakeSource([.unavailable])], http: http, neighbours: (1...60).map { "192.168.1.\($0)" })
        #expect(updates == [.scanning, .found(try expected), .finished])
        #expect(http.requests.count == 60, "every address is asked exactly once")
    }

    @Test func aRefusedPermissionIsReportedAndNothingIsScanned() async {
        let http = tv
        let updates = await search([FakeSource([.permissionDenied, .permissionDenied])], http: http, neighbours: [Sample.host])
        #expect(updates == [.permissionDenied, .finished])
        #expect(http.requests.isEmpty)
    }

    @Test func otherDevicesAreIgnored() async {
        let http = FakeHTTP([Sample.infoURL: Sample.ok(Sample.info(type: "Speaker"))])
        #expect(await search([FakeSource([.candidate(host: Sample.host)])], http: http) == [.finished])
    }

    @Test func ssdpAnswers() {
        let answer = "HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=1800\r\nLOCATION: http://192.168.1.20:9197/dmr\r\nST: urn:x\r\n\r\n"
        #expect(SSDPSource.host(inResponse: Data(answer.utf8)) == "192.168.1.20")
        #expect(SSDPSource.host(inResponse: Data("LOCATION: http://93.184.216.34/x\r\n".utf8)) == nil, "never leaves the local network")
        let request = String(decoding: SSDPSource.request(target: "t"), as: UTF8.self)
        #expect(request == "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 2\r\nST: t\r\n\r\n")
    }
}

@Suite struct ErrorTests {
    @Test func onlyNetworkTroubleIsRetried() {
        #expect(TVError.unreachable.isTransient)
        #expect(TVError.connectionLost.isTransient)
        for error in [TVError.authorizationDenied, .authorizationTimedOut, .certificateChanged, .insecureOnly, .notASamsungTV] {
            #expect(!error.isTransient)
            #expect(!error.title.isEmpty && !error.message.isEmpty)
        }
    }
}
