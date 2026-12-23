import SwiftUI

/// Colours and surfaces. Everything visual refers to these names.
enum Theme {
    static let background = dynamic(dark: 0x060607, light: 0xECECEF)
    static let glow = dynamic(dark: 0x1D1E22, light: 0xFFFFFF)
    static let surfaceTop = dynamic(dark: 0x2A2B30, light: 0xFFFFFF)
    static let surfaceBottom = dynamic(dark: 0x17181B, light: 0xE9E9EC)
    static let pressedTop = dynamic(dark: 0x3C3D44, light: 0xDCDCE1)
    static let edge = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.10) : UIColor(white: 1, alpha: 0.9)
    })
    static let shadow = Color(uiColor: UIColor { traits in
        UIColor(white: 0, alpha: traits.userInterfaceStyle == .dark ? 0.55 : 0.14)
    })
    static let primary = dynamic(dark: 0xF5F5F7, light: 0x1B1B1E)
    static let secondary = dynamic(dark: 0x9C9CA5, light: 0x5E5E67)
    static let accent = dynamic(dark: 0xFF7A4D, light: 0xC9441A)
    static let good = dynamic(dark: 0x4FD18B, light: 0x14804A)
    static let warning = dynamic(dark: 0xFFC15E, light: 0x8F5A00)

    static func surface(pressed: Bool = false) -> LinearGradient {
        LinearGradient(colors: [pressed ? pressedTop : surfaceTop, surfaceBottom], startPoint: .top, endPoint: .bottom)
    }

    private static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        })
    }
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.glow, Theme.background.opacity(0)], center: .init(x: 0.5, y: 0.3), startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func surface(_ shape: some InsettableShape, pressed: Bool = false) -> some View {
        background {
            shape.fill(Theme.surface(pressed: pressed))
                .shadow(color: Theme.shadow, radius: pressed ? 4 : 12, y: pressed ? 2 : 7)
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(colors: [Theme.edge, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1
                    )
                }
        }
    }

    /// The shared look of every screen behind the remote.
    func screen(_ title: LocalizedStringKey) -> some View {
        background(Backdrop())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

/// The ring and dot: a directional pad reduced to its essence.
struct LogoMark: View {
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            Circle().strokeBorder(Theme.primary, lineWidth: size * 0.11)
            Circle().fill(Theme.accent).frame(width: size * 0.3, height: size * 0.3)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(prominent ? Theme.background : Theme.primary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 16)
            .background {
                if prominent {
                    Capsule().fill(Theme.primary)
                } else {
                    Capsule().fill(Theme.surface(pressed: configuration.isPressed))
                        .overlay(Capsule().strokeBorder(Theme.edge))
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { .init() }
    static var secondary: PrimaryButtonStyle { .init(prominent: false) }
}
