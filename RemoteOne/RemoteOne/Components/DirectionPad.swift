import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

/// A quarter of the ring. Angles run clockwise from the right, as in UIKit.
private struct Quarter: Shape {
    let middle: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: min(rect.width, rect.height) / 2,
                    startAngle: middle - .degrees(45), endAngle: middle + .degrees(45), clockwise: false)
        path.closeSubpath()
        return path
    }
}

struct DirectionPad: View {
    let diameter: CGFloat

    @Environment(RemoteSession.self) private var session
    @State private var okPressed = false

    var body: some View {
        ZStack {
            Color.clear.surface(Circle())
            direction(.up, at: .degrees(-90))
            direction(.right, at: .zero)
            direction(.down, at: .degrees(90))
            direction(.left, at: .degrees(180))
            ok
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Directional pad")
    }

    private func direction(_ key: RemoteKey, at angle: Angle) -> some View {
        DirectionKey(key: key, angle: angle, diameter: diameter)
    }

    private var ok: some View {
        Text("OK")
            .font(.title3.weight(.semibold))
            .kerning(1)
            .foregroundStyle(Theme.primary)
            .frame(width: diameter * 0.4, height: diameter * 0.4)
            .background {
                Circle()
                    .fill(LinearGradient(colors: [okPressed ? Theme.pressedTop : Theme.surfaceBottom, Theme.surfaceTop],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Theme.edge))
                    .shadow(color: Theme.shadow, radius: 8, y: 3)
            }
            .contentShape(Circle())
            .scaleEffect(okPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.12), value: okPressed)
            .remoteKey(.enter, isPressed: $okPressed)
            .remoteKeyAccessibility(.enter, session: session)
    }
}

private struct DirectionKey: View {
    let key: RemoteKey
    let angle: Angle
    let diameter: CGFloat

    @Environment(RemoteSession.self) private var session
    @State private var isPressed = false

    var body: some View {
        ZStack {
            Quarter(middle: angle)
                .fill(RadialGradient(colors: [.clear, Theme.primary.opacity(isPressed ? 0.2 : 0)],
                                     center: .center, startRadius: diameter * 0.18, endRadius: diameter * 0.5))
                .contentShape(Quarter(middle: angle))
                .remoteKey(key, isPressed: $isPressed)
                .accessibilityHidden(true)
            KeyIcon(key: key)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.primary)
                .frame(width: 44, height: 44)
                .remoteKeyAccessibility(key, session: session)
                .offset(x: cos(angle.radians) * diameter * 0.355, y: sin(angle.radians) * diameter * 0.355)
                .allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.15), value: isPressed)
    }
}
