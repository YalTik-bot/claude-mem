import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

enum Route: Hashable {
    case manualConnection, discovery
    case keypad, touchpad, keyboard, apps, sources
    case settings, televisions, troubleshooting, diagnostics, privacy, about
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(RemoteSession.self) private var session
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var model = model
        Group {
            if settings.hasSeenWelcome {
                NavigationStack(path: $model.path) {
                    Group {
                        if session.device == nil { DiscoveryView() } else { RemoteView() }
                    }
                    .navigationDestination(for: Route.self, destination: destination)
                }
                .transition(.opacity)
            } else {
                WelcomeView()
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: settings.hasSeenWelcome)
        .overlay(alignment: .top) { NoticeBanner() }
        .tint(Theme.accent)
        .preferredColorScheme(colorScheme)
        .sensoryFeedback(trigger: session.haptic) { _, new in
            guard settings.haptics else { return nil }
            switch new.kind {
            case .tap: return .impact(weight: .light, intensity: 0.8)
            case .success: return .success
            case .failure: return .error
            }
        }
    }

    private var colorScheme: ColorScheme? {
        switch settings.appearance {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .manualConnection: ManualConnectionView()
        case .discovery: DiscoveryView()
        case .keypad: KeypadView()
        case .touchpad: TouchpadView()
        case .keyboard: KeyboardView()
        case .apps: AppsView()
        case .sources: SourcesView()
        case .settings: SettingsView()
        case .televisions: SavedTelevisionsView()
        case .troubleshooting: TroubleshootingView()
        case .diagnostics: DiagnosticsView()
        case .privacy: PrivacyView()
        case .about: AboutView()
        }
    }
}
