import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct TouchpadView: View {
    private enum Mode: Hashable { case swipe, pointer }

    @Environment(RemoteSession.self) private var session
    @State private var mode = Mode.swipe

    var body: some View {
        VStack(spacing: 18) {
            ConnectionIndicator()
            // The pointer only exists while the TV says so, which it does in the web browser.
            if session.isPointerAvailable {
                Picker("Touchpad mode", selection: $mode) {
                    Text("Swipe").tag(Mode.swipe)
                    Text("Pointer").tag(Mode.pointer)
                }
                .pickerStyle(.segmented)
            }
            if mode == .pointer, session.isPointerAvailable { PointerSurface() } else { SwipeSurface() }
            HStack(spacing: 14) {
                RemoteKeyButton(key: .back, shape: Capsule())
                RemoteKeyButton(key: .home, shape: Capsule())
                RemoteKeyButton(key: .play, shape: Capsule())
                RemoteKeyButton(key: .pause, shape: Capsule())
            }
            .frame(height: 56)
        }
        .padding(20)
        .screen("Touchpad")
    }
}

private struct SwipeSurface: View {
    @Environment(RemoteSession.self) private var session
    @State private var finger: CGPoint?
    /// Where the last step was sent; the next one counts from here.
    @State private var anchor: CGPoint?
    @State private var didAct = false
    @State private var backTimer: Task<Void, Never>?
    @State private var lastKey: RemoteKey?

    private static let firstStep: CGFloat = 32
    private static let nextStep: CGFloat = 62

    var body: some View {
        TouchSurface(finger: finger) {
            if finger == nil {
                VStack(spacing: 8) {
                    Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").font(.title2)
                    Text("Swipe to move, tap for OK, hold for Back").font(.footnote)
                }
                .foregroundStyle(Theme.secondary)
            } else if let lastKey {
                KeyIcon(key: lastKey)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(Theme.secondary)
                    .transition(.opacity)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged(moved)
                .onEnded { value in
                    backTimer?.cancel()
                    if !didAct, hypot(value.translation.width, value.translation.height) < 12 { send(.enter) }
                    reset()
                }
        )
        .onDisappear { backTimer?.cancel() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Touchpad")
        .accessibilityIdentifier("touchpad")
        .accessibilityHint("Use the actions to move around on the TV")
        .accessibilityAction { session.tap(.enter) }
        .accessibilityAction(named: "Up") { session.tap(.up) }
        .accessibilityAction(named: "Down") { session.tap(.down) }
        .accessibilityAction(named: "Left") { session.tap(.left) }
        .accessibilityAction(named: "Right") { session.tap(.right) }
        .accessibilityAction(named: "Back") { session.tap(.back) }
    }

    private func moved(_ value: DragGesture.Value) {
        finger = value.location
        guard let anchor else {
            anchor = value.location
            didAct = false
            backTimer?.cancel()
            backTimer = Task {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled, !didAct else { return }
                didAct = true
                send(.back)
            }
            return
        }
        let x = value.location.x - anchor.x, y = value.location.y - anchor.y
        if hypot(x, y) > 12 { backTimer?.cancel() }
        guard max(abs(x), abs(y)) >= (didAct ? Self.nextStep : Self.firstStep) else { return }
        send(abs(x) > abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .down : .up))
        didAct = true
        self.anchor = value.location
    }

    private func send(_ key: RemoteKey) {
        withAnimation(.easeOut(duration: 0.15)) { lastKey = key }
        session.tap(key)
    }

    private func reset() {
        withAnimation(.easeOut(duration: 0.25)) { finger = nil }
        anchor = nil
        lastKey = nil
    }
}

private struct PointerSurface: View {
    @Environment(RemoteSession.self) private var session
    @State private var finger: CGPoint?
    @State private var last: CGPoint?
    @State private var lastSent = Date.distantPast

    var body: some View {
        TouchSurface(finger: finger) {
            if finger == nil {
                Label("Drag to move the pointer, tap to click", systemImage: "cursorarrow")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    finger = value.location
                    guard let previous = last else { last = value.location; return }
                    // About 25 moves a second is what the connection comfortably carries.
                    guard value.time.timeIntervalSince(lastSent) > 0.04 else { return }
                    let x = Int((value.location.x - previous.x) * 2), y = Int((value.location.y - previous.y) * 2)
                    guard x != 0 || y != 0 else { return }
                    session.movePointer(x: x, y: y)
                    last = value.location
                    lastSent = value.time
                }
                .onEnded { value in
                    if hypot(value.translation.width, value.translation.height) < 8 { session.pointerClick() }
                    withAnimation(.easeOut(duration: 0.25)) { finger = nil }
                    last = nil
                }
        )
        .accessibilityLabel("Pointer pad")
    }
}

private struct TouchSurface<Content: View>: View {
    let finger: CGPoint?
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 40, style: .continuous)
        ZStack { content }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .surface(shape)
            .overlay {
                if let finger {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.primary.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: 80))
                        .frame(width: 160, height: 160)
                        .position(finger)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
    }
}
