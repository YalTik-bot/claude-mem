import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

/// Covers the remote only when the user has something to do or decide.
struct ConnectionPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(RemoteSession.self) private var session
    @Environment(TVStore.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            switch session.state {
            case .awaitingAuthorization:
                AuthorizationView()
            case .connecting where !isKnown && session.powerOperation == .idle:
                panel(symbol: "wifi", title: "Connecting…", message: "Looking for the best connection to \(session.device?.name ?? "your TV").") {
                    ProgressView().padding(.bottom, 6)
                    cancelButton
                }
            case .failed(let error) where session.powerOperation == .idle:
                failure(error)
            default:
                EmptyView()
            }
        }
        .animation(.smooth, value: session.state)
    }

    private var isKnown: Bool { session.device.map { store.device(id: $0.id) != nil } ?? false }

    @ViewBuilder private func failure(_ error: TVError) -> some View {
        switch error {
        case .insecureOnly:
            panel(symbol: "lock.open", title: LocalizedStringKey(error.title), message: error.message) {
                Button("Connect anyway") { session.acceptUnencryptedConnection() }.buttonStyle(.primary)
                cancelButton
            }
        case .certificateChanged:
            panel(symbol: "exclamationmark.shield", title: LocalizedStringKey(error.title), message: error.message) {
                Button("Pair again") { session.pairAgain() }.buttonStyle(.primary)
                cancelButton
            }
        default:
            panel(symbol: "tv.slash", title: LocalizedStringKey(error.title), message: error.message) {
                Button("Try again") { session.reconnect() }.buttonStyle(.primary)
                if error == .unreachable, isKnown {
                    Button("Turn on the TV") { session.togglePower() }.buttonStyle(.secondary)
                }
                HStack(spacing: 28) {
                    Button("Other TV") { session.chooseAnother() }
                    NavigationLink("Get help", value: Route.troubleshooting)
                }
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 44)
            }
        }
    }

    private var cancelButton: some View {
        Button("Choose another TV") { session.chooseAnother() }.buttonStyle(.secondary)
    }

    private func panel(
        symbol: String, title: LocalizedStringKey, message: String, @ViewBuilder actions: () -> some View
    ) -> some View {
        VStack {
            Spacer()
            VStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .light))
                    .accessibilityHidden(true)
                Text(title).font(.title3.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .padding(.bottom, 6)
                actions()
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.primary)
            .padding(24)
            .frame(maxWidth: .infinity)
            .surface(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .padding(12)
        }
        .frame(maxWidth: .infinity)
        .background(Theme.background.opacity(0.7).ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }
}

struct AuthorizationView: View {
    @Environment(RemoteSession.self) private var session

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            televisionPicture
            Text("Please allow Remote One on your Samsung television.")
                .font(.title2.weight(.semibold))
            Text("Use the TV's own remote to choose Allow. The question stays on screen for about 30 seconds.")
                .foregroundStyle(Theme.secondary)
            ProgressView().padding(.top, 6)
            Spacer()
            Button("Cancel") { session.disconnect() }
                .buttonStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Theme.primary)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop())
        .accessibilityAddTraits(.isModal)
        .transition(.opacity)
    }

    private var televisionPicture: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Text("Remote One").font(.caption.weight(.medium)).foregroundStyle(Theme.secondary)
                HStack(spacing: 10) {
                    Text("Allow")
                        .foregroundStyle(Theme.background)
                        .padding(.horizontal, 18).padding(.vertical, 7)
                        .background(Theme.primary, in: Capsule())
                    Text("Deny")
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 18).padding(.vertical, 7)
                        .overlay(Capsule().strokeBorder(Theme.secondary.opacity(0.4)))
                }
                .font(.footnote.weight(.semibold))
            }
            .frame(width: 250, height: 140)
            .surface(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Capsule().fill(Theme.surfaceTop).frame(width: 90, height: 5).padding(.top, 14)
        }
        .padding(.bottom, 16)
        .accessibilityHidden(true)
    }
}
