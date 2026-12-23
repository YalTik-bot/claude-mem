import Foundation
import Observation
import SamsungTVKit

/// Measures what this particular TV supports, instead of assuming it.
@MainActor @Observable
public final class DiagnosticsModel {
    public struct Check: Identifiable, Equatable, Sendable {
        public enum Outcome: Sendable { case good, note, bad }
        public var id: String { title }
        public var title: String
        public var detail: String
        public var outcome: Outcome
    }

    public private(set) var checks: [Check] = []
    public private(set) var isRunning = false

    @ObservationIgnored private let services: Services

    public init(services: Services) { self.services = services }

    public func run(device: TVDevice?, state: ConnectionState, isOnLocalNetwork: Bool) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        checks = [Check(
            title: "Wi-Fi",
            detail: isOnLocalNetwork ? "This iPhone is on a local network" : "This iPhone isn't on Wi-Fi",
            outcome: isOnLocalNetwork ? .good : .bad
        )]
        guard let device else {
            checks.append(Check(title: "Television", detail: "No TV selected", outcome: .bad))
            return
        }

        let info = try? await services.api.info(host: device.host)
        guard !Task.isCancelled else { return }
        guard let info else {
            checks.append(Check(title: "Television", detail: "No answer from \(device.host) on port 8001", outcome: .bad))
            return
        }
        checks.append(Check(title: "Television", detail: "\(info.modelName ?? info.name) answers at \(device.host)", outcome: .good))
        checks.append(Check(
            title: "Generation",
            detail: [info.modelYear.map(String.init), info.operatingSystem, info.platformCode, info.firmware]
                .compactMap { $0 }.joined(separator: " · "),
            outcome: .note
        ))

        let credential = try? services.credentials.credential(for: device.id)
        do {
            _ = try await services.api.secureInfo(host: device.host, pin: credential?.certificateFingerprint)
            checks.append(Check(title: "Encrypted port 8002", detail: "Available", outcome: .good))
        } catch TVError.certificateChanged {
            checks.append(Check(title: "Encrypted port 8002", detail: "Certificate differs from the paired one", outcome: .bad))
        } catch {
            checks.append(Check(title: "Encrypted port 8002", detail: "Not offered by this TV", outcome: .note))
        }
        guard !Task.isCancelled else { return }
        checks.append(Check(title: "Token pairing", detail: info.tokenAuthSupport ? "Supported" : "Not reported", outcome: .note))
        checks.append(Check(
            title: "Pairing",
            detail: credential == nil ? "Not paired" : credential?.token == nil ? "Paired without token" : "Paired with token",
            outcome: credential == nil ? .note : .good
        ))
        checks.append(Check(title: "Power reporting", detail: info.powerState ?? "Not reported by this TV", outcome: .note))
        checks.append(Check(title: "Wake address", detail: info.wifiMAC ?? "Not shared", outcome: info.wifiMAC == nil ? .note : .good))
        checks.append(Check(title: "Remote channel", detail: state.label, outcome: state.isConnected ? .good : .bad))
    }
}
