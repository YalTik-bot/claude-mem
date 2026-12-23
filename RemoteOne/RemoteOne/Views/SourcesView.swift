import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

/// The 2016 local API has no list of inputs, so this screen doesn't pretend to
/// know them. It opens the TV's own list and puts the arrows next to it.
struct SourcesView: View {
    @Environment(RemoteSession.self) private var session

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 18) {
                Text("Your TV doesn't tell apps which inputs it has. Open its source list, then pick one with the arrows and OK.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button { session.tap(.source) } label: { Label("Open source list on the TV", systemImage: "rectangle.on.rectangle") }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("KEY_SOURCE")
                Spacer(minLength: 0)
                DirectionPad(diameter: min(geometry.size.width * 0.66, geometry.size.height * 0.42))
                Spacer(minLength: 0)
                HStack(spacing: 14) {
                    labelled(.back, "Back")
                    labelled(.hdmi, "Next HDMI")
                    labelled(.tv, "TV tuner")
                }
                Text("Next HDMI and TV tuner are shortcuts that some models ignore.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            .padding(20)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .screen("Source")
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func labelled(_ key: RemoteKey, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: 6) {
            RemoteKeyButton(key: key, shape: Capsule()).frame(height: 52)
            Text(title).font(.caption2).foregroundStyle(Theme.secondary).accessibilityHidden(true)
        }
    }
}
