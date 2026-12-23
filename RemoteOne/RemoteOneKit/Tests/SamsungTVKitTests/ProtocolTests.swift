import Foundation
import Testing
@testable import SamsungTVKit
import TestSupport

@Suite struct DeviceInfoTests {
    @Test func parsesA2016Television() throws {
        let info = try DeviceInfo(data: Sample.info())
        #expect(info.id == Sample.id)
        #expect(info.modelName == "UE55KU6000")
        #expect(info.modelYear == 2016)
        #expect(info.wifiMAC == "f4:7b:5e:00:00:01")
        #expect(info.tokenAuthSupport == false)
        #expect(info.powerState == nil)
        #expect(info.firmware == nil, "Samsung's literal 'Unknown' is not a version")
        #expect(TVDevice(info: info, host: Sample.host).name == "Living room")
    }

    @Test func readsStringBooleansAndPowerState() throws {
        let info = try DeviceInfo(data: Sample.info(token: true, power: "standby"))
        #expect(info.tokenAuthSupport)
        #expect(PowerStatus(info: info) == .standby)
        #expect(PowerStatus(info: try DeviceInfo(data: Sample.info(power: "on"))) == .on)
        #expect(PowerStatus(info: try DeviceInfo(data: Sample.info())) == .responding)
        #expect(PowerStatus(info: nil) == .unreachable)
    }

    @Test(arguments: ["", "[]", "<html></html>", #"{"device":{}}"#, #"{"device":{"type":"Printer","id":"1"}}"#])
    func rejectsOtherDevices(_ body: String) {
        #expect(throws: TVError.notASamsungTV) { try DeviceInfo(data: Data(body.utf8)) }
    }
}

@Suite struct CommandTests {
    private func object(_ command: RemoteCommand) throws -> (method: String, params: [String: Any]) {
        let root = try #require(try JSONSerialization.jsonObject(with: Data(command.encoded().utf8)) as? [String: Any])
        let method = try #require(root["method"] as? String)
        let params = try #require(root["params"] as? [String: Any])
        return (method, params)
    }

    @Test func encodesAClickExactly() throws {
        #expect(try RemoteCommand.click(.volumeUp).encoded() ==
            #"{"method":"ms.remote.control","params":{"Cmd":"Click","DataOfCmd":"KEY_VOLUP","Option":"false","TypeOfRemote":"SendRemoteKey"}}"#)
    }

    @Test(arguments: RemoteKey.allCases) func everyKeyIsSentUnderItsOwnName(_ key: RemoteKey) throws {
        let (method, params) = try object(.click(key))
        #expect(method == "ms.remote.control")
        #expect(params["DataOfCmd"] as? String == key.rawValue)
        #expect(!key.accessibilityName.isEmpty)
    }

    @Test func pressAndRelease() throws {
        #expect(try object(.press(.up)).params["Cmd"] as? String == "Press")
        #expect(try object(.release(.up)).params["Cmd"] as? String == "Release")
        #expect(!RemoteKey.power.supportsHold)
    }

    @Test func digits() {
        #expect((0...9).compactMap(RemoteKey.digit).map(\.rawValue) == (0...9).map { "KEY_\($0)" })
        #expect(RemoteKey.digit(10) == nil)
        #expect(RemoteKey.digit(-1) == nil)
    }

    @Test func textSurvivesAccentsAndEmoji() throws {
        let params = try object(.text("Één café 🎬")).params
        #expect(params["TypeOfRemote"] as? String == "SendInputString")
        let encoded = try #require(params["Cmd"] as? String)
        let data = try #require(Data(base64Encoded: encoded))
        #expect(String(decoding: data, as: UTF8.self) == "Één café 🎬")
    }

    @Test func launchCarriesTheTVsOwnIdentifier() throws {
        let params = try object(.launch(TVApp(id: "111299001912", name: "YouTube", kind: .deepLink))).params
        let data = try #require(params["data"] as? [String: Any])
        #expect(params["event"] as? String == "ed.apps.launch")
        #expect(data["appId"] as? String == "111299001912")
        #expect(data["action_type"] as? String == "DEEP_LINK")
    }
}

@Suite struct EventTests {
    @Test func connectionEvents() {
        #expect(TVEvent(message: Sample.connect) == .channelConnected(token: nil))
        #expect(TVEvent(message: Sample.connectWithToken) == .channelConnected(token: "12345678"))
        #expect(TVEvent(message: #"{"event":"ms.channel.connect","data":{"token":42}}"#) == .channelConnected(token: "42"))
        #expect(TVEvent(message: #"{"event":"ms.channel.unauthorized"}"#) == .unauthorized)
        #expect(TVEvent(message: #"{"event":"ms.channel.timeOut"}"#) == .timedOut)
        #expect(TVEvent(message: "nonsense") == nil)
    }

    @Test func installedApps() {
        let message = #"{"event":"ed.installedApp.get","from":"host","data":{"data":[{"appId":"111299001912","app_type":2,"icon":"/opt/i.png","is_lock":0,"name":"YouTube"},{"appId":"org.tizen.browser","app_type":4,"name":"Internet"},{"name":"broken"}]}}"#
        #expect(TVEvent(message: message) == .installedApps([
            TVApp(id: "111299001912", name: "YouTube", kind: .deepLink, iconPath: "/opt/i.png"),
            TVApp(id: "org.tizen.browser", name: "Internet", kind: .native),
        ]))
    }

    @Test func textAndPointerEvents() {
        #expect(TVEvent(message: #"{"event":"ms.remote.imeStart","data":"input"}"#) == .textInputStarted)
        #expect(TVEvent(message: #"{"event":"ms.remote.imeUpdate","data":"aGFsbG8="}"#) == .textInputChanged("hallo"))
        #expect(TVEvent(message: #"{"event":"ms.remote.imeEnd"}"#) == .textInputEnded)
        #expect(TVEvent(message: #"{"event":"ms.remote.touchEnable"}"#) == .pointerEnabled)
    }
}

@Suite struct AddressTests {
    @Test(arguments: ["192.168.1.20", "10.0.0.5", "172.16.0.1", "172.31.255.1", "169.254.3.4", "samsung.local"])
    func allowsLocalAddresses(_ host: String) { #expect(LocalAddress.isAllowed(host)) }

    @Test(arguments: ["8.8.8.8", "172.32.0.1", "example.com", "192.168.1", "192.168.1.256", ".local", "", "evil.com/.local"])
    func refusesEverythingElse(_ host: String) {
        #expect(!LocalAddress.isAllowed(host))
        #expect(throws: TVError.invalidAddress) { try SamsungEndpoint.info(host: host, security: .unencrypted) }
    }

    @Test func cleansUpInput() {
        #expect(LocalAddress.normalize(" http://192.168.1.20:8001/api/v2/ ") == "192.168.1.20")
        #expect(LocalAddress.normalize("192,168,1,20") == "192.168.1.20")
        #expect(LocalAddress.normalize("192.168.001.020") == "192.168.1.20")
        #expect(LocalAddress.normalize("1.1.1.1") == nil)
    }

    @Test func remoteControlURL() throws {
        #expect(try SamsungEndpoint.remoteControl(host: Sample.host, security: .encrypted, token: "123").absoluteString ==
            "wss://192.168.1.20:8002/api/v2/channels/samsung.remote.control?name=UmVtb3RlIE9uZQ%3D%3D&token=123")
        #expect(try SamsungEndpoint.remoteControl(host: Sample.host, security: .unencrypted, token: "123").absoluteString ==
            "ws://192.168.1.20:8001/api/v2/channels/samsung.remote.control?name=UmVtb3RlIE9uZQ%3D%3D", "a token never travels unencrypted")
    }

    @Test func neighboursStayWithinOneSmallNetwork() {
        let home = LocalInterface(address: 0xC0A8_0105, netmask: 0xFFFF_FF00)
        #expect(home.neighbours.count == 253)
        #expect(!home.neighbours.contains("192.168.1.5"))
        #expect(home.broadcastAddress == "192.168.1.255")
        #expect(LocalInterface(address: 0x0A00_0105, netmask: 0xFF00_0000).neighbours.count == 253)
        #expect(LocalInterface(address: 0xC0A8_0105, netmask: 0xFFFF_FFFF).neighbours.isEmpty)
    }
}

@Suite struct WakeOnLANTests {
    @Test func magicPacket() throws {
        let mac = try #require(MACAddress("F4-7B-5E-00-00-01"))
        let packet = WakeOnLAN.packet(for: mac)
        #expect(packet.count == 102)
        #expect(packet.prefix(6) == Data(repeating: 0xFF, count: 6))
        #expect(packet.suffix(6) == Data(mac.bytes))
    }

    @Test(arguments: ["", "00:00:00:00:00:00", "zz:zz:zz:zz:zz:zz", "f4:7b:5e"])
    func refusesUnusableAddresses(_ text: String) { #expect(MACAddress(text) == nil) }

    /// Real UDP over loopback, not a mock.
    @Test func datagramsArrive() throws {
        let receiver = try #require(UDPSocket(receiveTimeout: .seconds(2)))
        let port = try #require(receiver.bindToLoopback())
        let sender = try #require(UDPSocket())
        #expect(sender.send(Data("hi".utf8), to: "127.0.0.1", port: port))
        #expect(receiver.receive() == Data("hi".utf8))
    }
}

@Suite struct PacerTests {
    @Test func spacesAndThenRefuses() {
        var pacer = CommandPacer(interval: .milliseconds(100), maximumBacklog: 2)
        let now = ContinuousClock.now
        #expect(pacer.reserve(now: now) == now)
        #expect(pacer.reserve(now: now) == now + .milliseconds(100))
        #expect(pacer.reserve(now: now) == now + .milliseconds(200))
        #expect(pacer.reserve(now: now) == nil)
        #expect(pacer.reserve(now: now + .seconds(1)) == now + .seconds(1))
    }
}
