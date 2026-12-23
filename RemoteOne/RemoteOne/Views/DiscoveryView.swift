import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct DiscoveryView: View {
    @Environment(AppModel.self) private var model
    @Environment(DiscoveryModel.self) private var discovery
    @Environment(TVStore.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header
                ForEach(discovery.found) { device in
                    Button { model.connect(to: device) } label: { TelevisionRow(device: device, status: "Ready to connect") }
                        .buttonStyle(.plain)
                }
                outcome
            }
            .padding(20)
            .animation(.smooth, value: discovery.found)
            .animation(.smooth, value: discovery.phase)
        }
        .safeAreaInset(edge: .bottom) {
            NavigationLink("Enter IP address", value: Route.manualConnection)
                .buttonStyle(.secondary)
                .padding(20)
        }
        .screen("Choose your TV")
        .onAppear { discovery.start() }
        .onDisappear { discovery.stop() }
    }

    private var header: some View {
        VStack(spacing: 18) {
            SearchPulse(isActive: discovery.isSearching)
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.primary)
            if discovery.phase == .scanning {
                Text("Asking nearby devices one by one. This takes a few seconds.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.top, 12)
    }

    private var title: LocalizedStringKey {
        if !discovery.found.isEmpty { return discovery.found.count == 1 ? "Found your TV" : "Found \(discovery.found.count) TVs" }
        return switch discovery.phase {
        case .idle, .searching, .scanning: "Searching for your Samsung TV…"
        case .finished: "No TV found"
        case .permissionDenied: "Local network access is off"
        }
    }

    @ViewBuilder private var outcome: some View {
        switch discovery.phase {
        case .permissionDenied:
            VStack(spacing: 16) {
                Text(TVError.localNetworkDenied.message)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.primary)
                searchAgain
            }
            .foregroundStyle(Theme.secondary)
            .multilineTextAlignment(.center)
        case .finished:
            VStack(spacing: 16) {
                if discovery.found.isEmpty {
                    Text("Turn the TV on and check that it's on the same Wi-Fi network as this iPhone. On the TV, look under Settings › General › Network.")
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                    ForEach(store.devices) { device in
                        Button { model.connect(to: device) } label: { TelevisionRow(device: device, status: "Not responding") }
                            .buttonStyle(.plain)
                    }
                }
                searchAgain
            }
        case .idle, .searching, .scanning:
            EmptyView()
        }
    }

    private var searchAgain: some View {
        Button("Search again") { discovery.start() }
            .buttonStyle(.secondary)
    }
}

struct TelevisionRow: View {
    let device: TVDevice
    let status: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "tv")
                .font(.title2)
                .foregroundStyle(Theme.primary)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(device.name).font(.headline).foregroundStyle(Theme.primary)
                Text(["Samsung", device.modelName, device.modelYear.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                Text([device.host, device.networkType == "wired" ? "Cable" : device.networkType == nil ? nil : "Wi-Fi", status]
                    .compactMap { $0 }.joined(separator: " · "))
            }
            .font(.footnote)
            .foregroundStyle(Theme.secondary)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(Theme.secondary)
        }
        .padding(18)
        .surface(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private struct SearchPulse: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !isActive || reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                if isActive {
                    ForEach(0..<3) { index in
                        let progress = (time / 2.4 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                        Circle()
                            .strokeBorder(Theme.primary.opacity(0.3 * (1 - progress)), lineWidth: 1.5)
                            .frame(width: 76 + 100 * progress)
                    }
                }
                Image(systemName: "tv")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Theme.primary)
                    .frame(width: 76, height: 76)
                    .surface(Circle())
            }
        }
        .frame(height: 176)
        .accessibilityHidden(true)
    }
}
