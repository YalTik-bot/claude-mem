import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Security)
import CryptoKit
import Security
#endif

/// Decides about the TV's self-signed certificate.
///
/// Only the exact host we meant to call is considered. Before pairing the
/// certificate is recorded, afterwards it has to be the same one. Redirects are
/// refused, so a connection can't be moved to another host either.
class TrustingDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private struct Observation {
        var fingerprint: String?
        var mismatch = false
    }

    private let policy: TrustPolicy
    private let observation = Locked(Observation())

    init(policy: TrustPolicy) { self.policy = policy }

    var fingerprint: String? { observation.withLock { $0.fingerprint } }
    var sawMismatch: Bool { observation.withLock { $0.mismatch } }

    func translate(_ error: any Error) -> any Error {
        if sawMismatch { return TVError.certificateChanged }
        if error is CancellationError || error is TVError { return error }
        return TVError.unreachable
    }

    #if canImport(Security)
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard space.host == policy.host,
              LocalAddress.isAllowed(space.host),
              space.port == SamsungEndpoint.securePort || LocalAddress.octets(space.host)?.first == 127,
              let trust = space.serverTrust,
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first
        else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let digest = SHA256.hash(data: SecCertificateCopyData(leaf) as Data)
        let seen = digest.map { String(format: "%02x", $0) }.joined()
        let accepted = policy.pinnedFingerprint == nil || policy.pinnedFingerprint == seen
        observation.withLock {
            $0.fingerprint = seen
            $0.mismatch = !accepted
        }
        if accepted {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }
    #endif

    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private func localConfiguration(timeout: Duration) -> URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = timeout.seconds
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    #if canImport(Darwin)
    // The TV is on Wi-Fi; never try this over mobile data.
    configuration.allowsCellularAccess = false
    configuration.waitsForConnectivity = false
    #endif
    return configuration
}

extension Duration {
    var seconds: TimeInterval {
        TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }
}

public struct URLSessionHTTPTransport: HTTPTransport {
    public init() {}

    public func get(_ url: URL, trust: TrustPolicy, timeout: Duration) async throws -> HTTPResult {
        let delegate = TrustingDelegate(policy: trust)
        let session = URLSession(configuration: localConfiguration(timeout: timeout), delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (body, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { throw TVError.unreachable }
            return HTTPResult(status: http.statusCode, body: body, fingerprint: delegate.fingerprint)
        } catch {
            try Task.checkCancellation()
            throw delegate.translate(error)
        }
    }
}

public struct URLSessionWebSocketConnector: WebSocketConnector {
    public init() {}

    public func open(_ url: URL, trust: TrustPolicy, timeout: Duration) async throws -> any WebSocketConnection {
        let socket = URLSessionWebSocket(url: url, trust: trust)
        try await socket.open(timeout: timeout)
        return socket
    }
}

final class URLSessionWebSocket: TrustingDelegate, WebSocketConnection, URLSessionWebSocketDelegate, @unchecked Sendable {
    private enum Phase {
        case idle
        case opening(CheckedContinuation<Void, any Error>)
        case settled
    }

    private let phase = Locked(Phase.idle)
    private let url: URL
    private var session: URLSession!
    private var task: URLSessionWebSocketTask!

    init(url: URL, trust: TrustPolicy) {
        self.url = url
        super.init(policy: trust)
        // An idle remote is normal, so requests on this session never time out by themselves.
        session = URLSession(configuration: localConfiguration(timeout: .seconds(24 * 3600)), delegate: self, delegateQueue: nil)
        task = session.webSocketTask(with: url)
        // The list of installed apps and the icons can be large.
        task.maximumMessageSize = 8 * 1024 * 1024
    }

    func open(timeout: Duration) async throws {
        let timer = Task {
            try await Task.sleep(for: timeout)
            self.settle(.failure(TVError.unreachable))
            self.close()
        }
        defer { timer.cancel() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                phase.withLock { $0 = .opening(continuation) }
                task.resume()
                if Task.isCancelled {
                    settle(.failure(CancellationError()))
                    close()
                }
            }
        } onCancel: {
            settle(.failure(CancellationError()))
            close()
        }
    }

    func send(_ text: String) async throws {
        do { try await task.send(.string(text)) } catch { throw TVError.connectionLost }
    }

    func receive() async throws -> String {
        do {
            switch try await task.receive() {
            case .string(let text): return text
            case .data(let data): return String(decoding: data, as: UTF8.self)
            @unknown default: return ""
            }
        } catch {
            throw TVError.connectionLost
        }
    }

    func close() {
        task.cancel(with: .goingAway, reason: nil)
        session.invalidateAndCancel()
    }

    private func settle(_ result: Result<Void, any Error>) {
        let continuation: CheckedContinuation<Void, any Error>? = phase.withLock { phase in
            guard case .opening(let continuation) = phase else { return nil }
            phase = .settled
            return continuation
        }
        continuation?.resume(with: result)
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        settle(.success(()))
    }

    func urlSession(
        _ session: URLSession, webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?
    ) {
        settle(.failure(TVError.unreachable))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        settle(.failure(translate(error ?? TVError.unreachable)))
    }
}
