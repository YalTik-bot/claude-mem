import Foundation
import Testing
@testable import RemoteOneViewModels
import SamsungTVKit
import TestSupport

@MainActor @Suite struct SessionTests {
    @MainActor private final class Rig {
        let http: FakeHTTP
        let socket: FakeSocket
        let credentials = InMemoryCredentialStore()
        let session: RemoteSession
        let connector: FakeConnector
        let defaults: UserDefaults
        let services: Services

        init(http: FakeHTTP = FakeHTTP([Sample.infoURL: Sample.ok(Sample.info())]), more: [FakeSocket] = [], wake: @escaping @Sendable () -> Void = {}) {
            self.http = http
            socket = FakeSocket(greeting: [Sample.connect])
            connector = FakeConnector(([socket] + more).map { .success($0) })
            defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
            var timing = Services.Timing()
            timing.powerPoll = .milliseconds(5)
            timing.powerOffPolls = 10
            timing.powerOnPolls = 60
            timing.appListTimeout = .milliseconds(40)
            timing.appLaunchPoll = .milliseconds(5)
            timing.appLaunchPolls = 4
            timing.textDebounce = .milliseconds(10)
            timing.maximumHold = .milliseconds(150)
            var configuration = SamsungTVClient.Configuration()
            configuration.commandInterval = .milliseconds(1)
            configuration.backoff = [.milliseconds(5)]
            let api = SamsungDeviceAPI(http: http)
            services = Services(
                client: SamsungTVClient(connector: connector, api: api, credentials: credentials, configuration: configuration),
                api: api, credentials: credentials, discovery: TVDiscovery(sources: [], api: api, neighbours: { [] }),
                wake: { _, _ in wake(); return .init(sentDirectly: true, sentAsBroadcast: false) },
                timing: timing
            )
            session = RemoteSession(services: services, store: TVStore(defaults: defaults), settings: AppSettings(defaults: defaults))
        }

        func connect() async -> Bool {
            session.connect(to: Sample.device())
            return await eventually { self.session.state.isConnected }
        }

        func sends(_ commands: [RemoteCommand]) async -> Bool {
            let expected = commands.map { try! $0.encoded() }
            return await eventually { self.socket.sent == expected }
        }
    }

    @Test func remembersATVOnlyAfterItConnected() async {
        let rig = Rig()
        rig.session.connect(to: Sample.device())
        #expect(rig.session.store.devices.isEmpty)
        #expect(await eventually { rig.session.state.isConnected })
        #expect(TVStore(defaults: rig.defaults).lastDevice?.id == Sample.id)
    }

    @Test func tapsArriveInOrder() async {
        let rig = Rig()
        #expect(await rig.connect())
        for key in [RemoteKey.up, .down, .left, .right, .enter] { rig.session.tap(key) }
        #expect(await rig.sends([.click(.up), .click(.down), .click(.left), .click(.right), .click(.enter)]))
    }

    @Test func aTapWithoutConnectionTellsTheUser() {
        let rig = Rig()
        rig.session.tap(.up)
        #expect(rig.session.notice?.tone == .problem)
        #expect(rig.session.haptic.kind == .failure)
    }

    @Test func aHeldKeyIsAlwaysReleased() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.session.beginHold(.volumeUp)
        rig.session.endHold(.volumeUp)
        rig.session.endHold(.volumeUp)
        #expect(await rig.sends([.press(.volumeUp), .release(.volumeUp)]))
        rig.session.beginHold(.up)
        #expect(await rig.sends([.press(.volumeUp), .release(.volumeUp), .press(.up), .release(.up)]), "even if the finger never lifts")
        rig.session.beginHold(.power)
        #expect(rig.socket.sent.count == 4)
    }

    @Test func aFloodOfTapsIsCapped() async {
        let rig = Rig()
        #expect(await rig.connect())
        for _ in 0..<100 { rig.session.tap(.volumeUp) }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(rig.socket.sent.count <= 6)
    }

    @Test func powerOffIsOnlyReportedOnceTheTVIsGone() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.session.togglePower()
        #expect(rig.session.powerOperation == .turningOff)
        #expect(await rig.sends([.click(.power)]))
        #expect(rig.session.notice == nil)
        rig.http.set(Sample.infoURL, nil)
        #expect(await eventually { rig.session.powerOperation == .idle })
        #expect(rig.session.notice?.tone == .success)
        #expect(rig.session.power == .unreachable)
    }

    @Test func aTVThatKeepsRespondingIsNotCalledOff() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.session.togglePower()
        #expect(await eventually { rig.session.powerOperation == .idle })
        #expect(rig.session.notice?.tone == .problem)
        #expect(rig.session.power == .responding)
    }

    @Test func powerOnWakesAndConnects() async {
        let http = FakeHTTP()
        let rig = Rig(http: http, wake: { http.set(Sample.infoURL, Sample.ok(Sample.info())) })
        rig.session.store.save(Sample.device())
        rig.session.store.markLast(Sample.id)
        rig.session.togglePower()
        #expect(rig.session.powerOperation == .turningOn)
        #expect(await eventually { rig.session.state.isConnected })
        #expect(rig.socket.sent.isEmpty, "KEY_POWER would switch it off again")
    }

    @Test func powerOnFromReportedStandbyPressesPower() async {
        let rig = Rig(http: FakeHTTP([Sample.infoURL: Sample.ok(Sample.info(power: "standby"))]))
        rig.session.store.save(Sample.device())
        rig.session.store.markLast(Sample.id)
        rig.session.togglePower()
        #expect(await rig.sends([.click(.power)]))
    }

    @Test func aTVThatStaysAsleepIsReportedHonestly() async {
        let rig = Rig(http: FakeHTTP())
        rig.session.store.save(Sample.device())
        rig.session.store.markLast(Sample.id)
        rig.session.togglePower()
        #expect(await eventually { rig.session.powerOperation == .idle })
        #expect(rig.session.notice?.tone == .problem)
        #expect(!rig.session.state.isConnected)
    }

    @Test func showsTheTVsOwnAppList() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.session.loadApps()
        #expect(rig.session.apps == .loading)
        rig.socket.deliver(#"{"event":"ed.installedApp.get","data":{"data":[{"appId":"1","app_type":4,"name":"Aaa"},{"appId":"2","app_type":2,"name":"YouTube"},{"appId":"2","app_type":2,"name":"YouTube"}]}}"#)
        #expect(await eventually {
            rig.session.apps == .loaded([TVApp(id: "2", name: "YouTube", kind: .deepLink), TVApp(id: "1", name: "Aaa", kind: .native)])
        })
    }

    @Test func fallsBackToAppsTheTVConfirms() async {
        let rig = Rig()
        rig.http.set("http://192.168.1.20:8001/api/v2/applications/111299001912",
                     Sample.ok(Data(#"{"id":"111299001912","name":"YouTube","running":false,"visible":false}"#.utf8)))
        #expect(await rig.connect())
        rig.session.loadApps()
        #expect(await eventually { rig.session.apps == .loaded([TVApp(id: "111299001912", name: "YouTube", kind: .deepLink)]) })
    }

    @Test func showsNoAppsRatherThanInventedOnes() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.session.loadApps()
        #expect(await eventually { rig.session.apps == .unavailable })
    }

    @Test func launchIsConfirmedByTheTVOrNotAtAll() async {
        let rig = Rig()
        #expect(await rig.connect())
        let app = TVApp(id: "9", name: "Test", kind: .deepLink)
        rig.session.launch(app)
        #expect(rig.session.launches["9"] == .launching)
        #expect(await eventually { rig.session.launches["9"] == .unverified })
        rig.http.set("http://192.168.1.20:8001/api/v2/applications/9", Sample.ok(Data(#"{"id":"9","running":true,"visible":true}"#.utf8)))
        rig.session.launch(app)
        #expect(await eventually { rig.session.launches["9"] == .confirmed })
    }

    @Test func typingSendsOnlyTheLatestText() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.socket.deliver(#"{"event":"ms.remote.imeStart"}"#)
        #expect(await eventually { rig.session.isTextFieldActive })
        for text in ["s", "st", "str"] { rig.session.updateText(text) }
        #expect(await rig.sends([.textAnnouncement, .text("str")]))
        rig.session.submitText("strand")
        #expect(await rig.sends([.textAnnouncement, .text("str"), .text("strand"), .endText]))
    }

    @Test func thePointerWaitsForTheTV() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.session.movePointer(x: 5, y: 5)
        #expect(rig.socket.sent.isEmpty)
        rig.socket.deliver(#"{"event":"ms.remote.touchEnable"}"#)
        #expect(await eventually { rig.session.isPointerAvailable })
        rig.session.movePointer(x: 5, y: 6)
        #expect(await rig.sends([.moveCursor(x: 5, y: 6)]))
    }

    @Test func aQuickVisitToAnotherAppReconnects() async {
        let second = FakeSocket(greeting: [Sample.connect])
        let rig = Rig(more: [second])
        #expect(await rig.connect())
        rig.session.enterBackground()
        rig.session.enterForeground()
        #expect(await eventually { rig.connector.requests.count == 2 && rig.session.state.isConnected })
        #expect(rig.socket.isClosed)
        #expect(!second.isClosed)
    }

    @Test func anExplicitDisconnectIsRespected() async {
        let rig = Rig()
        #expect(await rig.connect())
        rig.session.disconnect()
        #expect(await eventually { rig.session.state == .disconnected })
        rig.session.enterBackground()
        rig.session.enterForeground()
        try? await Task.sleep(for: .milliseconds(40))
        #expect(rig.connector.requests.count == 1)
    }

    @Test func consentIsStoredPerTV() async {
        let rig = Rig()
        rig.session.connect(to: Sample.device(insecure: false))
        #expect(await eventually { rig.session.state == .failed(.insecureOnly) })
        rig.session.acceptUnencryptedConnection()
        #expect(await eventually { rig.session.state == .connected(.unencrypted) })
        #expect(rig.session.store.device(id: Sample.id)?.allowsInsecureConnection == true)
        rig.session.clearPairingData()
        #expect(rig.session.store.device(id: Sample.id)?.allowsInsecureConnection == false)
        #expect(rig.credentials.credential(for: Sample.id) == nil)
    }

    @Test func savedDevicesContainNoSecrets() async throws {
        let rig = Rig(http: FakeHTTP([
            Sample.infoURL: Sample.ok(Sample.info(token: true)),
            Sample.secureInfoURL: Sample.ok(Sample.info(token: true), fingerprint: "aa"),
        ]))
        rig.credentials.save(PairingCredential(token: "SECRET-TOKEN", certificateFingerprint: "aa"), for: Sample.id)
        #expect(await rig.connect())
        let stored = try #require(rig.defaults.data(forKey: "tvs.saved"))
        #expect(!String(decoding: stored, as: UTF8.self).contains("SECRET-TOKEN"))
    }

    @Test func manualLookupAndMovedTV() async throws {
        let rig = Rig()
        let model = DiscoveryModel(services: rig.services, store: rig.session.store)
        await #expect(throws: TVError.invalidAddress) { try await model.lookUp("8.8.8.8") }
        await #expect(throws: TVError.unreachable) { try await model.lookUp("192.168.1.77") }
        var old = Sample.device()
        old.host = "192.168.1.9"
        rig.session.store.save(old)
        #expect(try await model.lookUp("192.168.1.20").allowsInsecureConnection, "the user's choice survives a new address")
        #expect(rig.session.store.devices.map(\.host) == ["192.168.1.20"])
    }

    @Test func settingsPersist() {
        let rig = Rig()
        #expect(rig.session.settings.appearance == .dark)
        rig.session.settings.appearance = .light
        rig.session.settings.haptics = false
        let reloaded = AppSettings(defaults: rig.defaults)
        #expect(reloaded.appearance == .light)
        #expect(!reloaded.haptics)
        #expect(reloaded.autoReconnect)
    }

    @Test func diagnosticsReportWhatWasMeasured() async {
        let rig = Rig()
        let model = DiagnosticsModel(services: rig.services)
        await model.run(device: Sample.device(), state: .disconnected, isOnLocalNetwork: true)
        #expect(model.checks.first { $0.title == "Encrypted port 8002" }?.outcome == .note)
        #expect(model.checks.first { $0.title == "Television" }?.detail.contains("UE55KU6000") == true)
        #expect(!model.isRunning)
    }
}
