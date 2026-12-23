import Foundation
import Observation
import SamsungTVKit

/// The televisions the user has connected to.
@MainActor @Observable
public final class TVStore {
    private static let devicesKey = "tvs.saved"
    private static let lastKey = "tvs.last"

    @ObservationIgnored private let defaults: UserDefaults
    public private(set) var devices: [TVDevice]
    public private(set) var lastDeviceID: String?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        devices = defaults.data(forKey: Self.devicesKey)
            .flatMap { try? JSONDecoder().decode([TVDevice].self, from: $0) } ?? []
        lastDeviceID = defaults.string(forKey: Self.lastKey)
    }

    public var lastDevice: TVDevice? { devices.first { $0.id == lastDeviceID } }

    public func device(id: String) -> TVDevice? { devices.first { $0.id == id } }

    /// The saved version of a TV that was just found, with its current address.
    /// Does not save TVs that are merely nearby.
    public func merging(_ found: TVDevice) -> TVDevice {
        guard let index = devices.firstIndex(where: { $0.id == found.id }) else { return found }
        devices[index].refresh(from: found)
        persist()
        return devices[index]
    }

    public func save(_ device: TVDevice) {
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
        persist()
    }

    public func markLast(_ id: String?) {
        lastDeviceID = id
        defaults.set(id, forKey: Self.lastKey)
    }

    public func remove(id: String) {
        devices.removeAll { $0.id == id }
        if lastDeviceID == id { markLast(nil) }
        persist()
    }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(devices), forKey: Self.devicesKey)
    }
}
