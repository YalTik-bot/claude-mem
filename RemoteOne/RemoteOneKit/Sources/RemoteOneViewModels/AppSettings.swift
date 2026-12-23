import Foundation
import Observation

public enum Appearance: String, CaseIterable, Identifiable, Sendable {
    case dark, light, system
    public var id: Self { self }

    public var label: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .system: "Automatic"
        }
    }
}

/// Preferences only. Nothing in here is secret.
@MainActor @Observable
public final class AppSettings {
    private enum Key {
        static let haptics = "settings.haptics"
        static let autoReconnect = "settings.autoReconnect"
        static let appearance = "settings.appearance"
        static let welcomed = "settings.welcomed"
    }

    @ObservationIgnored private let defaults: UserDefaults

    public var haptics: Bool { didSet { defaults.set(haptics, forKey: Key.haptics) } }
    public var autoReconnect: Bool { didSet { defaults.set(autoReconnect, forKey: Key.autoReconnect) } }
    public var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
    public var hasSeenWelcome: Bool { didSet { defaults.set(hasSeenWelcome, forKey: Key.welcomed) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        haptics = defaults.object(forKey: Key.haptics) as? Bool ?? true
        autoReconnect = defaults.object(forKey: Key.autoReconnect) as? Bool ?? true
        appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init) ?? .dark
        hasSeenWelcome = defaults.bool(forKey: Key.welcomed)
    }
}
