import Foundation

public enum DiscoveryUpdate: Equatable, Sendable {
    case found(TVDevice)
    /// The quick methods found nothing, so the addresses nearby are asked once.
    case scanning
    case permissionDenied
    case finished
}

/// Combines every way to find a TV and only reports devices that identify
/// themselves as a Samsung Smart TV.
public struct TVDiscovery: Sendable {
    public struct Configuration: Sendable {
        /// How long Bonjour and SSDP get before we ask the network directly.
        public var quickPhase: Duration = .seconds(4)
        public var probeTimeout: Duration = .milliseconds(1500)
        public var concurrentProbes = 24

        public init() {}
    }

    private let sources: [any DiscoverySource]
    private let api: SamsungDeviceAPI
    private let neighbours: @Sendable () -> [String]
    private let configuration: Configuration

    public init(
        sources: [any DiscoverySource],
        api: SamsungDeviceAPI,
        neighbours: @escaping @Sendable () -> [String] = { LocalInterface.current()?.neighbours ?? [] },
        configuration: Configuration = Configuration()
    ) {
        self.sources = sources
        self.api = api
        self.neighbours = neighbours
        self.configuration = configuration
    }

    /// One search, started by the user. It never repeats by itself.
    /// - Parameter knownHosts: addresses of saved TVs, asked first.
    public func search(knownHosts: [String] = []) -> AsyncStream<DiscoveryUpdate> {
        AsyncStream { continuation in
            let task = Task {
                await run(knownHosts: knownHosts) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private struct Progress {
        var askedHosts: Set<String> = []
        var foundIDs: Set<String> = []
        var denied = false
    }

    private func run(knownHosts: [String], report: @escaping @Sendable (DiscoveryUpdate) -> Void) async {
        let progress = Locked(Progress())

        @Sendable func ask(_ host: String, timeout: Duration) async {
            let isNew = progress.withLock { $0.askedHosts.insert(host).inserted }
            guard isNew, let info = try? await api.info(host: host, timeout: timeout) else { return }
            if progress.withLock({ $0.foundIDs.insert(info.id).inserted }) {
                report(.found(TVDevice(info: info, host: host)))
            }
        }

        await withTaskGroup(of: Void.self) { group in
            for host in knownHosts { group.addTask { await ask(host, timeout: .seconds(4)) } }
            for source in sources {
                group.addTask {
                    await withTaskGroup(of: Void.self) { questions in
                        for await finding in source.search() {
                            switch finding {
                            case .candidate(let host):
                                questions.addTask { await ask(host, timeout: .seconds(4)) }
                            case .permissionDenied:
                                let first = progress.withLock { state in
                                    defer { state.denied = true }
                                    return !state.denied
                                }
                                if first { report(.permissionDenied) }
                            case .unavailable:
                                break
                            }
                        }
                    }
                }
            }
            group.addTask { [configuration] in try? await Task.sleep(for: configuration.quickPhase) }
            // Bonjour listens forever, so the phase ends on time, not on completion.
            let deadline = ContinuousClock.now + configuration.quickPhase
            while ContinuousClock.now < deadline, await group.next() != nil {}
            group.cancelAll()
        }

        let (found, denied) = progress.withLock { (!$0.foundIDs.isEmpty, $0.denied) }
        if !found, !denied, !Task.isCancelled {
            let hosts = neighbours()
            if !hosts.isEmpty {
                // A host that was too slow in the first phase deserves this second chance.
                progress.withLock { $0.askedHosts = [] }
                report(.scanning)
                await withTaskGroup(of: Void.self) { group in
                    var remaining = hosts.makeIterator()
                    for _ in 0..<configuration.concurrentProbes {
                        guard let host = remaining.next() else { break }
                        group.addTask { [configuration] in await ask(host, timeout: configuration.probeTimeout) }
                    }
                    while await group.next() != nil, !Task.isCancelled {
                        guard let host = remaining.next() else { continue }
                        group.addTask { [configuration] in await ask(host, timeout: configuration.probeTimeout) }
                    }
                }
            }
        }
        if !Task.isCancelled { report(.finished) }
    }
}
