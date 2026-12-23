import Foundation
import SamsungTVKit

final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func with<R>(_ body: (inout Value) throws -> R) rethrows -> R {
        lock.lock(); defer { lock.unlock() }
        return try body(&value)
    }
}

/// Plays the TV's side of a WebSocket.
public final class FakeSocket: WebSocketConnection {
    public let fingerprint: String?
    private let sentMessages = Box<[String]>([])
    private let closed = Box(false)
    private let stream: AsyncStream<String>
    private let continuation: AsyncStream<String>.Continuation

    public init(fingerprint: String? = nil, greeting: [String] = []) {
        self.fingerprint = fingerprint
        (stream, continuation) = AsyncStream.makeStream(of: String.self)
        greeting.forEach { continuation.yield($0) }
    }

    public var sent: [String] { sentMessages.with { $0 } }
    public var isClosed: Bool { closed.with { $0 } }

    public func deliver(_ message: String) { continuation.yield(message) }

    public func send(_ text: String) async throws {
        if isClosed { throw TVError.connectionLost }
        sentMessages.with { $0.append(text) }
    }

    public func receive() async throws -> String {
        for await message in stream { return message }
        throw TVError.connectionLost
    }

    public func close() {
        closed.with { $0 = true }
        continuation.finish()
    }
}

public final class FakeConnector: WebSocketConnector {
    public struct Request: Sendable { public var url: URL; public var trust: TrustPolicy }
    private let requestLog = Box<[Request]>([])
    private let script: Box<[Result<FakeSocket, TVError>]>

    /// Results are handed out in order; the last one repeats if it is a failure.
    public init(_ script: [Result<FakeSocket, TVError>]) { self.script = Box(script) }

    public var requests: [Request] { requestLog.with { $0 } }

    public func open(_ url: URL, trust: TrustPolicy, timeout: Duration) async throws -> any WebSocketConnection {
        requestLog.with { $0.append(Request(url: url, trust: trust)) }
        let next: Result<FakeSocket, TVError> = script.with { script in
            guard let first = script.first else { return .failure(.unreachable) }
            if case .failure = first, script.count == 1 { return first }
            script.removeFirst()
            return first
        }
        return try next.get()
    }
}

/// Answers HTTP requests from a table of URL and response.
public final class FakeHTTP: HTTPTransport {
    private let responses: Box<[String: HTTPResult]>
    private let requestLog = Box<[String]>([])

    public init(_ responses: [String: HTTPResult] = [:]) { self.responses = Box(responses) }

    public var requests: [String] { requestLog.with { $0 } }

    public func set(_ url: String, _ result: HTTPResult?) { responses.with { $0[url] = result } }

    public func get(_ url: URL, trust: TrustPolicy, timeout: Duration) async throws -> HTTPResult {
        requestLog.with { $0.append(url.absoluteString) }
        guard let result = responses.with({ $0[url.absoluteString] }) else { throw TVError.unreachable }
        if let pin = trust.pinnedFingerprint, let seen = result.fingerprint, pin != seen { throw TVError.certificateChanged }
        return result
    }
}

public struct FakeSource: DiscoverySource {
    private let findings: [DiscoveryFinding]
    public init(_ findings: [DiscoveryFinding]) { self.findings = findings }
    public func search() -> AsyncStream<DiscoveryFinding> {
        AsyncStream { continuation in
            findings.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}

public enum Sample {
    public static let host = "192.168.1.20"
    public static let id = "uuid:0d1cef00-00c8-1000-9e3d-f47b5e000000"
    public static let connect = #"{"data":{"clients":[],"id":"abc"},"event":"ms.channel.connect"}"#
    public static let connectWithToken = #"{"data":{"clients":[],"id":"abc","token":"12345678"},"event":"ms.channel.connect"}"#
    public static let infoURL = "http://192.168.1.20:8001/api/v2/"
    public static let secureInfoURL = "https://192.168.1.20:8002/api/v2/"

    /// Shaped like the answer of a 2016 model. Assembled from public documentation,
    /// not recorded from a UE55KU6000.
    public static func info(token: Bool = false, power: String? = nil, id: String = Sample.id, type: String = "Samsung SmartTV") -> Data {
        let powerField = power.map { #""PowerState":"\#($0)","# } ?? ""
        let tokenField = token ? #""TokenAuthSupport":"true","# : ""
        return Data("""
        {"device":{"FrameTVSupport":"false","OS":"Tizen",\(powerField)\(tokenField)"countryCode":"BE","description":"Samsung DTV RCR",
        "developerMode":"0","duid":"\(id)","firmwareVersion":"Unknown","id":"\(id)","ip":"192.168.1.20","model":"16_JAZZM_UHD",
        "modelName":"UE55KU6000","name":"[TV] Living room","networkType":"wireless","resolution":"3840x2160",
        "smartHubAgreement":"true","type":"\(type)","udn":"\(id)","wifiMac":"F4:7B:5E:00:00:01"},
        "id":"\(id)","name":"[TV] Living room","remote":"1.0","type":"\(type)","uri":"http://192.168.1.20:8001/api/v2/","version":"2.0.25"}
        """.utf8)
    }

    public static func device(insecure: Bool = true) -> TVDevice {
        TVDevice(id: id, name: "Living room", modelName: "UE55KU6000", host: host,
                 macAddress: "f4:7b:5e:00:00:01", networkType: "wireless", modelYear: 2016, allowsInsecureConnection: insecure)
    }

    public static func ok(_ data: Data, fingerprint: String? = nil) -> HTTPResult {
        HTTPResult(status: 200, body: data, fingerprint: fingerprint)
    }
}

/// Polls until something becomes true. Returns `false` after the limit.
public func eventually(
    within limit: Duration = .seconds(5), isolation: isolated (any Actor)? = #isolation, _ condition: () async -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now + limit
    while ContinuousClock.now < deadline {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return await condition()
}
