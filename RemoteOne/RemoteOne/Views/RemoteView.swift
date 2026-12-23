import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct RemoteView: View {
    @Environment(RemoteSession.self) private var session

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            VStack(spacing: 0) {
                header
                    .frame(height: 52)
                Spacer(minLength: 4)
                VStack(spacing: 0) {
                    DirectionPad(diameter: min(geometry.size.width * 0.76, height * 0.37))
                    Spacer(minLength: 6)
                    navigationRow.frame(height: max(48, height * 0.075))
                    Spacer(minLength: 6)
                    middle.frame(height: height * 0.225)
                    Spacer(minLength: 6)
                    MediaControls().frame(height: max(44, height * 0.062))
                }
                .opacity(session.state.isConnected ? 1 : 0.55)
                Spacer(minLength: 6)
                dock.frame(height: max(50, height * 0.075))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            .frame(width: geometry.size.width, height: height)
        }
        .background(Backdrop())
        .overlay { ConnectionPanel() }
        .toolbar(.hidden, for: .navigationBar)
        // The keys are laid out like a real remote; very large text would push them off screen.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var header: some View {
        HStack(spacing: 12) {
            NavigationLink(value: Route.televisions) {
                HStack(spacing: 12) {
                    LogoMark(size: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(session.device?.name ?? "Remote One")
                            .font(.headline)
                            .foregroundStyle(Theme.primary)
                            .lineLimit(1)
                        ConnectionIndicator()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows your televisions")
            Spacer(minLength: 8)
            NavigationLink(value: Route.settings) {
                Image(systemName: "gearshape.fill")
                    .font(.body)
                    .foregroundStyle(Theme.primary)
                    .frame(width: 44, height: 44)
                    .surface(Circle())
            }
            .accessibilityLabel("Settings")
        }
    }

    private var navigationRow: some View {
        HStack(spacing: 14) {
            RemoteKeyButton(key: .back, shape: Capsule())
            RemoteKeyButton(key: .home, shape: Capsule())
            RemoteKeyButton(key: .menu, shape: Capsule())
        }
    }

    private var middle: some View {
        HStack(spacing: 22) {
            RockerControl(title: "VOL", up: .volumeUp, down: .volumeDown)
                .frame(maxWidth: 82)
            VStack(spacing: 12) {
                PowerButton()
                HStack(spacing: 12) {
                    RemoteKeyButton(key: .mute, shape: Circle(), font: .body.weight(.medium))
                    NavigationLink(value: Route.sources) {
                        KeyIcon(key: .source)
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.primary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .surface(Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Source")
                }
                .frame(maxHeight: 56)
            }
            .frame(maxWidth: .infinity)
            RockerControl(title: "CH", up: .channelUp, down: .channelDown)
                .frame(maxWidth: 82)
        }
    }

    private var dock: some View {
        HStack(spacing: 0) {
            dockItem("Keypad", "circle.grid.3x3.fill", .keypad)
            dockItem("Touchpad", "hand.draw.fill", .touchpad)
            dockItem("Keyboard", "keyboard.fill", .keyboard)
            dockItem("Apps", "square.grid.2x2.fill", .apps)
        }
    }

    private func dockItem(_ title: LocalizedStringKey, _ symbol: String, _ route: Route) -> some View {
        NavigationLink(value: route) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption2.weight(.medium))
            }
            .foregroundStyle(Theme.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Works without a connection too: then it tries to wake the TV.
struct PowerButton: View {
    @Environment(RemoteSession.self) private var session

    var body: some View {
        Button { session.togglePower() } label: {
            ZStack {
                if session.powerOperation == .idle {
                    Image(systemName: "power")
                        .font(.system(size: 30, weight: .semibold))
                } else {
                    ProgressView().tint(Theme.accent)
                }
            }
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .surface(Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(session.powerOperation != .idle)
        .accessibilityLabel(session.state.isConnected ? "Turn off the TV" : "Turn on the TV")
        .accessibilityIdentifier("power")
    }
}

struct MediaControls: View {
    var body: some View {
        HStack(spacing: 10) {
            ForEach([RemoteKey.rewind, .play, .pause, .stop, .fastForward], id: \.self) { key in
                RemoteKeyButton(key: key, shape: Capsule(), font: .footnote)
            }
        }
    }
}
