import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

@main
struct RemoteOneApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.session)
                .environment(model.settings)
                .environment(model.store)
                .environment(model.discovery)
                .environment(model.diagnostics)
                .task {
                    for await isLocal in NetworkMonitor().updates() {
                        model.session.networkChanged(isLocal: isLocal)
                    }
                }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: model.session.enterForeground()
            case .background: model.session.enterBackground()
            default: break
            }
        }
    }
}

/// Builds the object graph once and holds the navigation path.
@MainActor @Observable
final class AppModel {
    let settings: AppSettings
    let store: TVStore
    let session: RemoteSession
    let discovery: DiscoveryModel
    let diagnostics: DiagnosticsModel
    var path: [Route] = []

    init() {
        let services = Services.live()
        #if DEBUG
        // The UI tests start from a clean slate.
        if ProcessInfo.processInfo.arguments.contains("--reset") {
            if let domain = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: domain) }
            try? services.credentials.removeAll()
        }
        #endif
        let settings = AppSettings()
        let store = TVStore()
        self.settings = settings
        self.store = store
        session = RemoteSession(services: services, store: store, settings: settings)
        discovery = DiscoveryModel(services: services, store: store)
        diagnostics = DiagnosticsModel(services: services)
    }

    func connect(to device: TVDevice) {
        discovery.stop()
        session.connect(to: device)
        path = []
    }
}
