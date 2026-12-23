import Foundation
import Observation
import SamsungTVKit

@MainActor @Observable
public final class DiscoveryModel {
    public enum Phase: Equatable, Sendable {
        case idle, searching, scanning, finished, permissionDenied
    }

    public private(set) var phase: Phase = .idle
    public private(set) var found: [TVDevice] = []

    @ObservationIgnored private let services: Services
    @ObservationIgnored private let store: TVStore
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(services: Services, store: TVStore) {
        self.services = services
        self.store = store
    }

    public var isSearching: Bool { phase == .searching || phase == .scanning }

    public func start() {
        guard !isSearching else { return }
        found = []
        phase = .searching
        let known = store.devices.map(\.host)
        task = Task { [weak self, discovery = services.discovery] in
            for await update in discovery.search(knownHosts: known) {
                guard let self, !Task.isCancelled else { return }
                self.apply(update)
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        if isSearching { phase = found.isEmpty ? .idle : .finished }
    }

    private func apply(_ update: DiscoveryUpdate) {
        switch update {
        case .found(let device): found.append(store.merging(device))
        case .scanning: phase = .scanning
        case .permissionDenied: phase = .permissionDenied
        case .finished: if phase != .permissionDenied { phase = .finished }
        }
    }

    /// For people who type the address themselves.
    public func lookUp(_ input: String) async throws -> TVDevice {
        guard let host = LocalAddress.normalize(input) else { throw TVError.invalidAddress }
        let info = try await services.api.info(host: host)
        return store.merging(TVDevice(info: info, host: host))
    }
}
