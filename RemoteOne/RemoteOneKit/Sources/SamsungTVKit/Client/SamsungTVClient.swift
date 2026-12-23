import Foundation

public enum ClientUpdate: Equatable, Sendable {
    case state(ConnectionState)
    case event(TVEvent)
    /// Periodic look at the TV. `nil` when it didn't answer.
    case info(DeviceInfo?)
}

/// Owns the connection to one television. Everything the app sends goes through here.
public actor SamsungTVClient {
    public struct Configuration: Sendable {
        public var openTimeout: Duration = .seconds(8)
        /// Samsung shows its popup for about 30 seconds.
        public var authorizationTimeout: Duration = .seconds(40)
        /// After this much silence we assume that the TV is asking the user.
        public var authorizationHint: Duration = .milliseconds(700)
        public var pairedAuthorizationHint: Duration = .seconds(2)
        public var healthInterval: Duration = .seconds(15)
        public var commandInterval: Duration = .milliseconds(80)
        public var maximumBacklog = 5
        /// A connection has to last this long before failures are counted from zero again.
        public var stableAfter: Duration = .seconds(10)
        public var backoff: [Duration] = [.seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(15), .seconds(30)]

        public init() {}
    }

    public nonisolated let updates: AsyncStream<ClientUpdate>
    public private(set) var state: ConnectionState = .disconnected

    private let continuation: AsyncStream<ClientUpdate>.Continuation
    private let connector: any WebSocketConnector
    private let api: SamsungDeviceAPI
    private let credentials: any CredentialStore
    private let configuration: Configuration

    private var socket: (any WebSocketConnection)?
    private var session: Task<Void, Never>?
    private var pacer: CommandPacer
    private var announcedText = false

    public init(
        connector: any WebSocketConnector,
        api: SamsungDeviceAPI,
        credentials: any CredentialStore,
        configuration: Configuration = Configuration()
    ) {
        self.connector = connector
        self.api = api
        self.credentials = credentials
        self.configuration = configuration
        pacer = CommandPacer(interval: configuration.commandInterval, maximumBacklog: configuration.maximumBacklog)
        (updates, continuation) = AsyncStream.makeStream(of: ClientUpdate.self)
    }

    deinit {
        session?.cancel()
        socket?.close()
        continuation.finish()
    }

    // MARK: Connecting

    public func connect(to device: TVDevice, autoReconnect: Bool) {
        tearDown()
        setState(.connecting)
        session = Task { [weak self] in await self?.run(device, autoReconnect: autoReconnect) }
    }

    public func disconnect() {
        tearDown()
        setState(.disconnected)
    }

    private func tearDown() {
        session?.cancel()
        session = nil
        socket?.close()
        socket = nil
        announcedText = false
        pacer.reset()
    }

    private func run(_ device: TVDevice, autoReconnect: Bool) async {
        var attempt = 0
        while !Task.isCancelled {
            var connectedAt: ContinuousClock.Instant?
            do {
                let (socket, security) = try await establish(device)
                guard !Task.isCancelled else { socket.close(); return }
                self.socket = socket
                connectedAt = .now
                setState(.connected(security))
                try await serve(socket, host: device.host)
            } catch {
                guard !Task.isCancelled else { return }
                socket = nil
                announcedText = false
                pacer.reset()
                if let connectedAt, .now - connectedAt >= configuration.stableAfter { attempt = 0 }
                let failure = error as? TVError ?? .connectionLost
                guard failure.isTransient, autoReconnect, attempt < configuration.backoff.count else {
                    setState(.failed(failure))
                    return
                }
                let delay = configuration.backoff[attempt]
                attempt += 1
                setState(.reconnecting(attempt: attempt))
                do { try await Task.sleep(for: delay) } catch { return }
            }
        }
    }

    /// Finds the right port, opens the channel and waits for the TV's permission.
    private func establish(_ device: TVDevice) async throws -> (any WebSocketConnection, ConnectionSecurity) {
        let saved = try? credentials.credential(for: device.id)
        let (security, pin) = try await chooseSecurity(device, saved: saved)
        let url = try SamsungEndpoint.remoteControl(host: device.host, security: security, token: saved?.token)
        let trust = TrustPolicy(host: device.host, pinnedFingerprint: pin)

        let hint = Task { [weak self, configuration] in
            try await Task.sleep(for: saved == nil ? configuration.authorizationHint : configuration.pairedAuthorizationHint)
            await self?.showAuthorizationHint()
        }
        defer { hint.cancel() }

        // Some firmware holds back the upgrade itself until the user chose Allow.
        let timeout = saved == nil ? configuration.authorizationTimeout : configuration.openTimeout
        let socket = try await connector.open(url, trust: trust, timeout: timeout)
        do {
            let token = try await awaitPermission(socket, paired: saved != nil)
            let credential = PairingCredential(
                token: token ?? saved?.token,
                certificateFingerprint: security == .encrypted ? (socket.fingerprint ?? pin) : nil
            )
            if credential != saved {
                do { try credentials.save(credential, for: device.id) } catch {
                    // The connection works; only the next start needs the popup again.
                    continuation.yield(.event(.error(TVError.credentialStorage.message)))
                }
            }
            return (socket, security)
        } catch {
            socket.close()
            // The TV no longer accepts this token, so keeping it would only fail again.
            if error as? TVError == .authorizationDenied, saved != nil { try? credentials.remove(for: device.id) }
            throw error
        }
    }

    private func chooseSecurity(_ device: TVDevice, saved: PairingCredential?) async throws -> (ConnectionSecurity, String?) {
        if let pin = saved?.certificateFingerprint {
            // Paired over the encrypted port: never fall back to the plain one.
            return (.encrypted, pin)
        }
        let info = try await api.info(host: device.host)
        guard info.id == device.id else { throw TVError.unreachable }
        if saved != nil, device.allowsInsecureConnection, !info.tokenAuthSupport { return (.unencrypted, nil) }

        do {
            let (_, fingerprint) = try await api.secureInfo(host: device.host, pin: nil)
            return (.encrypted, fingerprint)
        } catch {
            try Task.checkCancellation()
            // A TV that works with tokens refuses the plain port anyway.
            if info.tokenAuthSupport { throw TVError.unreachable }
            guard device.allowsInsecureConnection else { throw TVError.insecureOnly }
            return (.unencrypted, nil)
        }
    }

    private func awaitPermission(_ socket: any WebSocketConnection, paired: Bool) async throws -> String? {
        let expired = Locked(false)
        let timer = Task { [configuration] in
            try await Task.sleep(for: configuration.authorizationTimeout)
            expired.withLock { $0 = true }
            socket.close()
        }
        defer { timer.cancel() }
        return try await withTaskCancellationHandler {
            while true {
                let message: String
                do { message = try await socket.receive() } catch {
                    try Task.checkCancellation()
                    if expired.withLock({ $0 }) { throw TVError.authorizationTimedOut }
                    // 2016 firmware may just hang up when the user chooses Deny.
                    throw paired ? TVError.connectionLost : TVError.authorizationDenied
                }
                switch TVEvent(message: message) {
                case .channelConnected(let token): return token
                case .unauthorized: throw TVError.authorizationDenied
                case .timedOut: throw TVError.authorizationTimedOut
                case .error(let detail): throw TVError.tvReported(detail)
                case .some(let event): continuation.yield(.event(event))
                case nil: break
                }
            }
        } onCancel: {
            socket.close()
        }
    }

    private func showAuthorizationHint() {
        guard !Task.isCancelled else { return }
        switch state {
        case .connecting, .reconnecting: setState(.awaitingAuthorization)
        default: break
        }
    }

    /// Runs until the connection ends, which it reports by throwing.
    private func serve(_ socket: any WebSocketConnection, host: String) async throws {
        try await withTaskCancellationHandler {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { [weak self] in
                    while true {
                        let message = try await socket.receive()
                        guard let self else { return }
                        await self.handle(message)
                    }
                }
                group.addTask { [api, configuration, continuation] in
                    var misses = 0
                    while true {
                        let info = try? await api.info(host: host)
                        try Task.checkCancellation()
                        continuation.yield(.info(info))
                        misses = info == nil ? misses + 1 : 0
                        if misses >= 2 { throw TVError.connectionLost }
                        try await Task.sleep(for: configuration.healthInterval)
                    }
                }
                do { try await group.next() } catch {
                    socket.close()
                    group.cancelAll()
                    throw error
                }
            }
        } onCancel: {
            socket.close()
        }
        throw TVError.connectionLost
    }

    private func handle(_ message: String) {
        guard let event = TVEvent(message: message) else { return }
        switch event {
        case .textInputStarted, .textInputEnded: announcedText = false
        default: break
        }
        continuation.yield(.event(event))
    }

    private func setState(_ new: ConnectionState) {
        guard state != new else { return }
        state = new
        continuation.yield(.state(new))
    }

    // MARK: Commands

    public func click(_ key: RemoteKey) async throws { try await sendPaced(.click(key)) }

    public func press(_ key: RemoteKey) async throws { try await sendPaced(.press(key)) }

    /// Never refused for being too fast: a lost release would leave the key held down.
    public func release(_ key: RemoteKey) async throws { try await transmit(.release(key)) }

    /// Replaces what is in the focused field on the TV.
    public func setText(_ text: String) async throws {
        if !announcedText {
            try await transmit(.textAnnouncement)
            announcedText = true
        }
        try await transmit(.text(text))
    }

    public func endText() async throws {
        try await transmit(.endText)
        announcedText = false
    }

    /// Movement is lossy by nature, so moves that come too fast are dropped.
    public func moveCursor(x: Int, y: Int) async throws { try await transmit(.moveCursor(x: x, y: y)) }

    public func leftClick() async throws { try await sendPaced(.leftClick) }

    public func requestInstalledApps() async throws { try await transmit(.requestInstalledApps) }

    public func requestIcon(path: String) async throws { try await transmit(.requestIcon(path: path)) }

    public func launch(_ app: TVApp) async throws { try await sendPaced(.launch(app)) }

    private func sendPaced(_ command: RemoteCommand) async throws {
        guard state.isConnected, let target = socket else { throw TVError.notConnected }
        let clock = ContinuousClock()
        let now = clock.now
        guard let slot = pacer.reserve(now: now) else { throw TVError.tooManyCommands }
        if slot > now { try await clock.sleep(until: slot) }
        // Don't deliver a press to a connection that replaced the one it was meant for.
        guard socket === target else { throw TVError.notConnected }
        try await target.send(command.encoded())
    }

    private func transmit(_ command: RemoteCommand) async throws {
        guard state.isConnected, let socket else { throw TVError.notConnected }
        try await socket.send(command.encoded())
    }
}
