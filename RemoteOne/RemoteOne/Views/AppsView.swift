import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct AppsView: View {
    @Environment(RemoteSession.self) private var session

    private let columns = [GridItem(.adaptive(minimum: 98), spacing: 16)]

    var body: some View {
        Group {
            switch session.apps {
            case .loaded(let apps):
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 22) {
                        ForEach(apps) { app in
                            AppTile(app: app, icon: app.iconPath.flatMap { session.icons[$0] }, status: session.launches[app.id]) {
                                session.launch(app)
                            }
                        }
                    }
                    .padding(20)
                }
                .refreshable { session.loadApps(force: true) }
            case .loading:
                ProgressView("Asking the TV for its apps…")
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .notLoaded:
                EmptyMessage(symbol: "square.grid.2x2", title: "No TV connected", message: "Connect to your TV to see its apps.") {}
            case .unavailable:
                EmptyMessage(symbol: "square.grid.2x2", title: "The TV doesn't share its apps",
                             message: "Its software doesn't tell Remote One which apps are installed. You can still open them from the TV's Home menu.") {
                    Button("Open Home on the TV") { session.tap(.home) }.buttonStyle(.primary)
                    Button("Ask again") { session.loadApps(force: true) }.buttonStyle(.secondary)
                }
            }
        }
        .screen("Apps")
        .onAppear { session.loadApps() }
        .onChange(of: session.state.isConnected) { _, connected in
            if connected { session.loadApps() }
        }
    }
}

private struct AppTile: View {
    let app: TVApp
    let icon: Data?
    let status: LaunchStatus?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                ZStack {
                    if let icon, let image = UIImage(data: icon) {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        Text(app.name.prefix(1)).font(.largeTitle.weight(.medium)).foregroundStyle(Theme.primary)
                    }
                    if status == .launching {
                        Theme.background.opacity(0.6)
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(1.35, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .surface(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if status == .confirmed {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good).padding(7)
                    }
                }
                Text(app.name)
                    .font(.caption)
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.name)
        .accessibilityValue(status == .confirmed ? "Open" : "")
        .accessibilityHint("Opens this app on the TV")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}
