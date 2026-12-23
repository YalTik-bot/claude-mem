import RemoteOneViewModels
import SwiftUI

struct WelcomeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                ForEach(0..<3) { ring in
                    Circle()
                        .strokeBorder(Theme.primary.opacity(0.12 - Double(ring) * 0.035), lineWidth: 1)
                        .frame(width: 170 + CGFloat(ring) * 80)
                        .scaleEffect(isPulsing ? 1.05 : 0.97)
                        .animation(.easeInOut(duration: 2.6).repeatForever().delay(Double(ring) * 0.25), value: isPulsing)
                }
                LogoMark(size: 96)
                    .padding(28)
                    .surface(Circle())
            }
            .frame(height: 320)
            Text("Remote One")
                .font(.largeTitle.weight(.semibold))
            Text("Your Samsung TV, in one hand.")
                .font(.title3)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 6)
            Spacer()
            Label {
                Text("Next, iPhone asks for access to your local network. Remote One uses it only to find your TV and send it commands.")
            } icon: {
                Image(systemName: "wifi")
            }
            .font(.footnote)
            .foregroundStyle(Theme.secondary)
            .padding(.bottom, 20)
            Button("Find my TV") { settings.hasSeenWelcome = true }
                .buttonStyle(.primary)
        }
        .foregroundStyle(Theme.primary)
        .multilineTextAlignment(.leading)
        .padding(24)
        .background(Backdrop())
        .onAppear { isPulsing = !reduceMotion }
    }
}
