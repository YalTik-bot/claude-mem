import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

/// Turns touches into key presses: a tap is a click; holding sends key-down
/// and, whatever ends the touch, key-up.
struct RemoteKeyTouch: ViewModifier {
    let key: RemoteKey
    @Binding var isPressed: Bool

    @Environment(RemoteSession.self) private var session
    @GestureState private var isDown = false
    @State private var didHold = false
    @State private var holdTimer: Task<Void, Never>?

    private static let holdDelay: Duration = .milliseconds(380)
    /// How far a finger may wander before a tap no longer counts.
    private static let tolerance: CGFloat = 44

    func body(content: Content) -> some View {
        content
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isDown) { _, down, _ in down = true }
                    .onEnded { value in
                        guard !didHold,
                              hypot(value.translation.width, value.translation.height) < Self.tolerance else { return }
                        session.tap(key)
                    }
            )
            // Also resets when iOS cancels the touch, in which case `onEnded` stays silent.
            .onChange(of: isDown) { _, down in
                isPressed = down
                holdTimer?.cancel()
                if down {
                    didHold = false
                    guard key.supportsHold else { return }
                    holdTimer = Task {
                        try? await Task.sleep(for: Self.holdDelay)
                        guard !Task.isCancelled else { return }
                        didHold = true
                        session.beginHold(key)
                    }
                } else {
                    session.endHold(key)
                }
            }
            .onDisappear {
                holdTimer?.cancel()
                session.endHold(key)
            }
    }
}

extension View {
    func remoteKey(_ key: RemoteKey, isPressed: Binding<Bool>) -> some View {
        modifier(RemoteKeyTouch(key: key, isPressed: isPressed))
    }

    /// Custom touch handling needs its own description for VoiceOver.
    func remoteKeyAccessibility(_ key: RemoteKey, session: RemoteSession) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(key.accessibilityName)
            .accessibilityIdentifier(key.rawValue)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { session.tap(key) }
    }
}

struct KeyIcon: View {
    let key: RemoteKey

    var body: some View {
        if let symbol { Image(systemName: symbol) } else { Text(key.accessibilityName) }
    }

    private var symbol: String? {
        switch key {
        case .up: "chevron.up"
        case .down: "chevron.down"
        case .left: "chevron.left"
        case .right: "chevron.right"
        case .back: "arrow.uturn.backward"
        case .home: "house.fill"
        case .menu: "line.3.horizontal"
        case .source: "rectangle.on.rectangle"
        case .hdmi: "cable.connector"
        case .tv: "tv"
        case .volumeUp: "plus"
        case .volumeDown: "minus"
        case .mute: "speaker.slash.fill"
        case .channelUp: "chevron.up"
        case .channelDown: "chevron.down"
        case .power: "power"
        case .play: "play.fill"
        case .pause: "pause.fill"
        case .stop: "stop.fill"
        case .rewind: "backward.fill"
        case .fastForward: "forward.fill"
        default: nil
        }
    }
}

/// A single key on its own surface.
struct RemoteKeyButton<S: InsettableShape>: View {
    let key: RemoteKey
    let shape: S
    var font: Font = .title3.weight(.medium)
    var tint: Color = Theme.primary

    @Environment(RemoteSession.self) private var session
    @State private var isPressed = false

    var body: some View {
        KeyIcon(key: key)
            .font(font)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .surface(shape, pressed: isPressed)
            .contentShape(shape)
            .scaleEffect(isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.12), value: isPressed)
            .remoteKey(key, isPressed: $isPressed)
            .remoteKeyAccessibility(key, session: session)
    }
}

/// Two keys on one tall capsule, like the volume button of a real remote.
struct RockerControl: View {
    let title: LocalizedStringKey
    let up: RemoteKey
    let down: RemoteKey

    @State private var upPressed = false
    @State private var downPressed = false
    @Environment(RemoteSession.self) private var session

    var body: some View {
        VStack(spacing: 0) {
            half(up, $upPressed)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.secondary)
                .accessibilityHidden(true)
            half(down, $downPressed)
        }
        .surface(Capsule(), pressed: upPressed || downPressed)
        .clipShape(Capsule().inset(by: -24))
        .rotation3DEffect(.degrees(upPressed ? 5 : downPressed ? -5 : 0), axis: (x: 1, y: 0, z: 0))
        .animation(.snappy(duration: 0.15), value: upPressed)
        .animation(.snappy(duration: 0.15), value: downPressed)
    }

    private func half(_ key: RemoteKey, _ pressed: Binding<Bool>) -> some View {
        KeyIcon(key: key)
            .font(.title2.weight(.medium))
            .foregroundStyle(Theme.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .remoteKey(key, isPressed: pressed)
            .remoteKeyAccessibility(key, session: session)
    }
}
