import Foundation
import Observation
import SamsungTVKit

public enum PowerOperation: Equatable, Sendable {
    case idle
    case turningOff
    case turningOn
}

public enum AppList: Equatable, Sendable {
    case notLoaded
    case loading
    case loaded([TVApp])
    /// The TV neither shares its list nor confirms any known app.
    case unavailable
}

public enum LaunchStatus: Equatable, Sendable {
    case launching
    /// The TV reports the app on screen.
    case confirmed
    /// The request went out, but the TV doesn't tell whether it worked.
    case unverified
}

/// A short message for the user, shown over the remote.
public struct Notice: Equatable, Identifiable, Sendable {
    public enum Tone: Sendable { case info, success, problem }
    public let id = UUID()
    public var tone: Tone
    public var text: String
}

/// Changes whenever the phone should vibrate.
public struct HapticSignal: Equatable, Sendable {
    public enum Kind: Sendable { case tap, success, failure }
    public var kind: Kind = .tap
    public var count = 0
}

/// The one place where the user's intentions become commands, and the TV's
/// answers become something to look at.
@MainActor @Observable
public final class RemoteSession {
    public private(set) var device: TVDevice?
    public private(set) var state: ConnectionState = .disconnected
    public private(set) var power: PowerStatus = .unknown
    public private(set) var powerOperation: PowerOperation = .idle
    public private(set) var apps: AppList = .notLoaded
    public private(set) var icons: [String: Data] = [:]
    public private(set) var launches: [String: LaunchStatus] = [:]
    /// The TV said that a text field has focus.
    public private(set) var isTextFieldActive = false
    /// What the TV says is in that field, if it says so.
    public private(set) var textOnTV: String?
    /// The TV said that it accepts a pointer, which it does in the web browser.
    public private(set) var isPointerAvailable = false
    public private(set) var isOnLocalNetwork = true
    public private(set) var haptic = HapticSignal()
    public var notice: Notice?

    public let store: TVStore
    public let settings: AppSettings
    @ObservationIgnored private let services: Services

    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var powerTask: Task<Void, Never>?
    @ObservationIgnored private var appsTask: Task<Void, Never>?
    @ObservationIgnored private var launchTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var textTask: Task<Void, Never>?
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var queued = 0
    @ObservationIgnored private var lifecycle: Task<Void, Never>?
    @ObservationIgnored private var heldKeys: [RemoteKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var resumeOnForeground = false
    @ObservationIgnored private var stayDisconnected = false

    private static let maximumQueued = 6

    public init(services: Services, store: TVStore, settings: AppSettings) {
        self.services = services
        self.store = store
        self.settings = settings
        device = store.lastDevice
        listener = Task { [weak self, updates = services.client.updates] in
            for await update in updates {
                guard let self else { return }
                self.apply(update)
            }
        }
    }

    deinit { listener?.cancel() }

    // MARK: Connection

    public func connect(to device: TVDevice) {
        powerTask?.cancel()
        powerOperation = .idle
        openConnection(to: device)
    }

    private func openConnection(to device: TVDevice) {
        stayDisconnected = false
        if self.device?.id != device.id { forgetTVDetails() }
        self.device = device
        let reconnect = settings.autoReconnect
        control { await $0.connect(to: device, autoReconnect: reconnect) }
    }

    public func reconnect() {
        guard let device else { return }
        connect(to: device)
    }

    /// Stays disconnected until the user connects again.
    public func disconnect() {
        stayDisconnected = true
        powerTask?.cancel()
        powerOperation = .idle
        control { await $0.disconnect() }
    }

    /// Connects and disconnects one after the other, in the order they were asked for.
    private func control(_ change: @escaping @Sendable (SamsungTVClient) async -> Void) {
        lifecycle = Task { [previous = lifecycle, client = services.client] in
            await previous?.value
            await change(client)
        }
    }

    /// Stops trying this TV and goes back to choosing one.
    public func chooseAnother() {
        disconnect()
        device = nil
        forgetTVDetails()
    }

    /// Connects to the last TV, unless something is already going on.
    public func resume() {
        guard !stayDisconnected, !state.isConnected, !state.isBusy, powerOperation == .idle,
              let device = device ?? store.lastDevice else { return }
        openConnection(to: device)
    }

    /// The user accepts the plain port for this TV.
    public func acceptUnencryptedConnection() {
        guard var device else { return }
        device.allowsInsecureConnection = true
        connect(to: device)
    }

    /// Forgets the pairing, so the TV asks for permission again.
    public func pairAgain() {
        guard let device else { return }
        do {
            try services.credentials.remove(for: device.id)
            connect(to: device)
        } catch { show(error) }
    }

    /// iOS cuts connections of apps in the background, so we end it ourselves.
    public func enterBackground() {
        // Pairing usually means looking at the TV, not at the phone.
        guard state != .awaitingAuthorization else { return }
        resumeOnForeground = state.isConnected || state.isBusy
        releaseHeldKeys()
        control { [queue] client in
            await queue?.value
            await client.disconnect()
        }
        // Known already; waiting for the client to say so would block a quick return.
        state = .disconnected
    }

    public func enterForeground() {
        guard resumeOnForeground || settings.autoReconnect else { return }
        resumeOnForeground = false
        resume()
    }

    public func networkChanged(isLocal: Bool) {
        let returned = isLocal && !isOnLocalNetwork
        isOnLocalNetwork = isLocal
        if returned, settings.autoReconnect { resume() }
    }

    public func forget(_ device: TVDevice) {
        do {
            try services.credentials.remove(for: device.id)
            store.remove(id: device.id)
            if self.device?.id == device.id {
                disconnect()
                self.device = nil
                forgetTVDetails()
            }
        } catch { show(error) }
    }

    public func clearPairingData() {
        do {
            try services.credentials.removeAll()
            disconnect()
            for var device in store.devices where device.allowsInsecureConnection {
                device.allowsInsecureConnection = false
                store.save(device)
            }
            if let id = device?.id { device = store.device(id: id) }
            notice = Notice(tone: .success, text: "Pairing data cleared. Your TV will ask for permission again.")
        } catch { show(error) }
    }

    /// Checks a new address before saving it: it has to be the same TV.
    public func changeAddress(of device: TVDevice, to input: String) async throws {
        guard let host = LocalAddress.normalize(input) else { throw TVError.invalidAddress }
        let info = try await services.api.info(host: host)
        guard info.id == device.id else { throw TVError.notASamsungTV }
        let updated = store.merging(TVDevice(info: info, host: host))
        if self.device?.id == updated.id { connect(to: updated) }
    }

    private func forgetTVDetails() {
        appsTask?.cancel()
        launchTasks.values.forEach { $0.cancel() }
        launchTasks = [:]
        power = .unknown
        apps = .notLoaded
        icons = [:]
        launches = [:]
        isTextFieldActive = false
        textOnTV = nil
        isPointerAvailable = false
    }

    // MARK: What the TV tells us

    private func apply(_ update: ClientUpdate) {
        switch update {
        case .state(let new):
            state = new
            if new.isConnected, var device {
                device.lastConnected = Date()
                self.device = device
                store.save(device)
                store.markLast(device.id)
                signal(.success)
            } else {
                isTextFieldActive = false
                textOnTV = nil
                isPointerAvailable = false
            }
            if case .failed = new { signal(.failure) }
        case .info(let info):
            // While switching, the power task has the better view.
            if powerOperation == .idle { power = PowerStatus(info: info) }
            if let info, var device, info.id == device.id {
                device.refresh(from: TVDevice(info: info, host: device.host))
                guard device != self.device else { break }
                self.device = device
                if store.device(id: device.id) != nil { store.save(device) }
            }
        case .event(let event):
            apply(event)
        }
    }

    private func apply(_ event: TVEvent) {
        switch event {
        case .textInputStarted:
            isTextFieldActive = true
            textOnTV = nil
        case .textInputChanged(let text):
            isTextFieldActive = true
            textOnTV = text
        case .textInputEnded:
            isTextFieldActive = false
            textOnTV = nil
        case .pointerEnabled: isPointerAvailable = true
        case .pointerDisabled: isPointerAvailable = false
        case .installedApps(let list):
            guard !list.isEmpty else { break }
            appsTask?.cancel()
            showApps(list)
        case .icon(let path, let data): icons[path] = data
        case .error(let detail): notice = Notice(tone: .problem, text: detail)
        case .channelConnected, .unauthorized, .timedOut, .other: break
        }
    }

    // MARK: Keys

    public func tap(_ key: RemoteKey) {
        enqueue { try await $0.click(key) }
    }

    /// The finger stays down: the TV gets a key-down and repeats by itself.
    public func beginHold(_ key: RemoteKey) {
        guard key.supportsHold, heldKeys[key] == nil else { return }
        guard enqueue({ try await $0.press(key) }) else { return }
        heldKeys[key] = Task { [weak self, limit = services.timing.maximumHold] in
            try? await Task.sleep(for: limit)
            guard !Task.isCancelled else { return }
            self?.endHold(key)
        }
    }

    public func endHold(_ key: RemoteKey) {
        guard let guardTask = heldKeys.removeValue(forKey: key) else { return }
        guardTask.cancel()
        enqueue(mandatory: true) { try await $0.release(key) }
    }

    private func releaseHeldKeys() { heldKeys.keys.forEach(endHold) }

    public func movePointer(x: Int, y: Int) {
        guard isPointerAvailable else { return }
        enqueue(silent: true) { try await $0.moveCursor(x: x, y: y) }
    }

    public func pointerClick() {
        guard isPointerAvailable else { return }
        enqueue { try await $0.leftClick() }
    }

    /// Sends in the order of the user's actions. Refuses rather than lags.
    @discardableResult
    private func enqueue(
        mandatory: Bool = false, silent: Bool = false,
        _ command: @escaping @Sendable (SamsungTVClient) async throws -> Void
    ) -> Bool {
        guard state.isConnected else {
            if !mandatory, !silent { show(TVError.notConnected) }
            return false
        }
        guard mandatory || queued < Self.maximumQueued else { return false }
        queued += 1
        if !silent, !mandatory { signal(.tap) }
        queue = Task { [previous = queue, client = services.client] in
            await previous?.value
            do { try await command(client) } catch {
                if !silent, !mandatory { self.show(error) }
            }
            self.queued -= 1
        }
        return true
    }

    // MARK: Power

    public func togglePower() {
        guard powerOperation == .idle else { return }
        if state.isConnected { powerOff() } else { powerOn() }
    }

    private func powerOff() {
        guard let device else { return }
        powerOperation = .turningOff
        signal(.tap)
        powerTask = Task { [services] in
            do { try await services.client.click(.power) } catch {
                guard !Task.isCancelled else { return }
                powerOperation = .idle
                show(error)
                return
            }
            // Give the TV a moment to read the command, then stop reconnecting to a TV that is leaving.
            try? await Task.sleep(for: services.timing.powerPoll)
            guard !Task.isCancelled else { return }
            await services.client.disconnect()

            var misses = 0
            for _ in 0..<services.timing.powerOffPolls {
                let info = try? await services.api.info(host: device.host, timeout: .seconds(2))
                guard !Task.isCancelled else { return }
                let status = PowerStatus(info: info)
                misses = status == .unreachable && isOnLocalNetwork ? misses + 1 : 0
                if status == .standby || misses >= 2 {
                    power = status
                    powerOperation = .idle
                    notice = Notice(tone: .success, text: status == .standby ? "Your TV is in standby." : "Your TV no longer responds, so it's off.")
                    signal(.success)
                    return
                }
                try? await Task.sleep(for: services.timing.powerPoll)
                guard !Task.isCancelled else { return }
            }
            powerOperation = .idle
            power = isOnLocalNetwork ? .responding : .unknown
            notice = Notice(tone: .problem, text: "The power command was sent, but the TV still responds. It may be in standby with its network on.")
            signal(.failure)
        }
    }

    private func powerOn() {
        guard let device = device ?? store.lastDevice else { return }
        powerOperation = .turningOn
        signal(.tap)
        powerTask = Task { [services] in
            if let info = try? await services.api.info(host: device.host) {
                guard !Task.isCancelled else { return }
                await wakeFromStandby(device, info: info)
                return
            }
            guard !Task.isCancelled else { return }
            guard let mac = device.macAddress.flatMap(MACAddress.init) else {
                powerOperation = .idle
                show(TVError.noMACAddress)
                return
            }
            for attempt in 0..<services.timing.powerOnPolls {
                // Repeated now and then: a sleeping network chip easily misses one.
                if attempt % 3 == 0 {
                    _ = await Task.detached { services.wake(mac, device.host) }.value
                }
                try? await Task.sleep(for: services.timing.powerPoll)
                let info = try? await services.api.info(host: device.host, timeout: .seconds(2))
                guard !Task.isCancelled else { return }
                if let info {
                    await wakeFromStandby(device, info: info)
                    return
                }
            }
            powerOperation = .idle
            power = .unreachable
            let hint = device.networkType == "wired"
                ? " It was last connected by cable, and the TV only shares its Wi-Fi address."
                : ""
            notice = Notice(tone: .problem, text: "The TV didn't wake up. Its network standby may be off, or your network blocks the wake signal." + hint)
            signal(.failure)
        }
    }

    /// The network answers, but the screen may still be off.
    private func wakeFromStandby(_ device: TVDevice, info: DeviceInfo) async {
        openConnection(to: device)
        power = PowerStatus(info: info)
        guard power == .standby else {
            powerOperation = .idle
            return
        }
        for _ in 0..<services.timing.powerOnPolls {
            try? await Task.sleep(for: services.timing.powerPoll)
            guard !Task.isCancelled else { return }
            if state.isConnected {
                // KEY_POWER toggles, so look once more before pressing it.
                let latest = PowerStatus(info: try? await services.api.info(host: device.host))
                guard !Task.isCancelled else { return }
                if latest == .standby { try? await services.client.click(.power) }
                power = latest
                break
            }
            if case .failed = state { break }
        }
        powerOperation = .idle
    }

    // MARK: Apps

    public func loadApps(force: Bool = false) {
        guard state.isConnected, let device else { return }
        if !force, apps != .notLoaded, apps != .unavailable { return }
        appsTask?.cancel()
        apps = .loading
        appsTask = Task { [services] in
            try? await services.client.requestInstalledApps()
            try? await Task.sleep(for: services.timing.appListTimeout)
            guard !Task.isCancelled else { return }
            // No list. Ask about well-known apps instead, and only show what the TV confirms.
            let confirmed = await services.api.confirmedApps(host: device.host)
            guard !Task.isCancelled else { return }
            if confirmed.isEmpty { apps = .unavailable } else { showApps(confirmed) }
        }
    }

    private func showApps(_ list: [TVApp]) {
        var seen: Set<String> = []
        let unique = list.filter { seen.insert($0.id).inserted }
        let favourites = ["netflix", "youtube", "prime video", "disney+", "spotify"]
        func rank(_ app: TVApp) -> Int { favourites.firstIndex(of: app.name.lowercased()) ?? favourites.count }
        let sorted = unique.sorted {
            (rank($0), $0.name.lowercased()) < (rank($1), $1.name.lowercased())
        }
        apps = .loaded(sorted)
        appsTask = Task { [services] in
            for path in sorted.compactMap(\.iconPath) where icons[path] == nil {
                guard !Task.isCancelled else { return }
                try? await services.client.requestIcon(path: path)
                try? await Task.sleep(for: .milliseconds(120))
            }
        }
    }

    public func launch(_ app: TVApp) {
        guard let device, enqueue({ try await $0.launch(app) }) else { return }
        launches[app.id] = .launching
        launchTasks[app.id]?.cancel()
        launchTasks[app.id] = Task { [services] in
            var result = LaunchStatus.unverified
            for _ in 0..<services.timing.appLaunchPolls {
                try? await Task.sleep(for: services.timing.appLaunchPoll)
                guard !Task.isCancelled else { return }
                let status = try? await services.api.appStatus(host: device.host, id: app.id)
                guard !Task.isCancelled else { return }
                if status?.isVisible == true { result = .confirmed; break }
            }
            launches[app.id] = result
            if result == .unverified {
                notice = Notice(tone: .info, text: "\(app.name) was requested, but the TV doesn't confirm that it opened. Some apps can only be opened from the TV's own menu.")
            }
        }
    }

    // MARK: Text

    /// Sends the whole text, because the TV replaces the field's content each time.
    public func updateText(_ text: String) {
        textTask?.cancel()
        textTask = Task { [services] in
            try? await Task.sleep(for: services.timing.textDebounce)
            guard !Task.isCancelled else { return }
            enqueue(mandatory: true) { try await $0.setText(text) }
        }
    }

    public func submitText(_ text: String) {
        textTask?.cancel()
        enqueue {
            try await $0.setText(text)
            try await $0.endText()
        }
    }

    // MARK: Feedback

    private func signal(_ kind: HapticSignal.Kind) {
        haptic = HapticSignal(kind: kind, count: haptic.count + 1)
    }

    private func show(_ error: any Error) {
        guard !(error is CancellationError) else { return }
        let failure = error as? TVError ?? .connectionLost
        notice = Notice(tone: .problem, text: "\(failure.title). \(failure.message)")
        signal(.failure)
    }
}
