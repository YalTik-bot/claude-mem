import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct TroubleshootingView: View {
    private struct Topic: Identifiable {
        var id: String { title }
        let title: String
        let steps: [String]
    }

    private let topics = [
        Topic(title: "My TV isn't found", steps: [
            "Turn the TV on and wait until the picture appears.",
            "Check that the TV and this iPhone use the same network. Guest networks often keep devices apart.",
            "In iPhone Settings, under Privacy & Security › Local Network, turn on Remote One.",
            "If it still isn't found, enter the TV's IP address yourself.",
        ]),
        Topic(title: "The TV never asks for permission", steps: [
            "On the TV, open the list of connected devices, usually under Settings › General › External Device Manager › Device Connection Manager.",
            "Turn access notifications on, and remove or allow Remote One if it is listed as blocked.",
            "In Remote One, choose Settings › Clear pairing data and connect again.",
        ]),
        Topic(title: "The TV doesn't turn on", steps: [
            "Connect once while the TV is on, so Remote One learns its network address.",
            "On the TV, look for a network standby option, often called Power On with Mobile, under Settings › General › Network › Expert Settings.",
            "Waking works best over Wi-Fi. By cable, the TV may listen on a different address than the one it shares.",
            "iPhone apps can only send the wake signal straight to the TV's last address. Some routers forget that address after a while, and then waking fails.",
        ]),
        Topic(title: "Typing doesn't work", steps: [
            "Select the search field on the TV, so that its on-screen keyboard appears.",
            "Some apps draw their own keyboard and ignore text from a phone. Use the arrows or the touchpad there.",
        ]),
        Topic(title: "An app doesn't open", steps: [
            "Open the app once with the TV's own remote and accept any questions it asks.",
            "The TV decides which apps may be opened from a phone. If one never opens, start it from the TV's Home menu.",
        ]),
        Topic(title: "The connection keeps dropping", steps: [
            "Give the TV a fixed address in your router, so it doesn't change.",
            "Hold the power button of the TV's own remote until the TV restarts.",
        ]),
    ]

    var body: some View {
        List {
            Section { NavigationLink("Run connection diagnostics", value: Route.diagnostics) }
            Section {
                ForEach(topics) { topic in
                    DisclosureGroup(topic.title) {
                        ForEach(Array(topic.steps.enumerated()), id: \.offset) { index, step in
                            Label { Text(step) } icon: { Text("\(index + 1)").monospacedDigit() }
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                }
            } footer: {
                Text("Menu names differ slightly between TV software versions.")
            }
        }
        .scrollContentBackground(.hidden)
        .screen("Troubleshooting")
    }
}

struct DiagnosticsView: View {
    @Environment(DiagnosticsModel.self) private var diagnostics
    @Environment(RemoteSession.self) private var session

    var body: some View {
        List {
            Section {
                ForEach(diagnostics.checks) { check in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: symbol(check.outcome)).foregroundStyle(color(check.outcome))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(check.title)
                            Text(check.detail).font(.footnote).foregroundStyle(Theme.secondary).textSelection(.enabled)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                if diagnostics.isRunning { ProgressView().frame(maxWidth: .infinity) }
            } footer: {
                Text("Measured just now on your own network. Nothing is sent anywhere.")
            }
            Section { Button("Run again", action: run).disabled(diagnostics.isRunning) }
        }
        .scrollContentBackground(.hidden)
        .screen("Diagnostics")
        .onAppear(perform: run)
    }

    private func run() {
        Task { await diagnostics.run(device: session.device, state: session.state, isOnLocalNetwork: session.isOnLocalNetwork) }
    }

    private func symbol(_ outcome: DiagnosticsModel.Check.Outcome) -> String {
        switch outcome {
        case .good: "checkmark.circle.fill"
        case .note: "info.circle"
        case .bad: "xmark.circle.fill"
        }
    }

    private func color(_ outcome: DiagnosticsModel.Check.Outcome) -> Color {
        switch outcome {
        case .good: Theme.good
        case .note: Theme.secondary
        case .bad: Theme.accent
        }
    }
}

struct PrivacyView: View {
    var body: some View {
        List {
            Section {
                fact("house", "Stays at home", "Remote One talks only to your TV, over your own network. It refuses addresses outside it.")
                fact("person.slash", "No account", "There is nothing to sign up for, and no server that belongs to Remote One.")
                fact("chart.bar.xaxis", "No tracking", "No advertising, analytics or crash reports.")
                fact("key", "Kept in the Keychain", "The key your TV gives to Remote One stays in the Keychain of this iPhone. It isn't synced or restored to other devices.")
                fact("lock.open", "When the TV can't encrypt", "Some 2016 TVs only offer an unencrypted connection. Remote One asks before using it, and shows an open lock while it does.")
            }
        }
        .scrollContentBackground(.hidden)
        .screen("Privacy")
    }

    private func fact(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Theme.secondary)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.accent)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "–") (\(info?["CFBundleVersion"] as? String ?? "–"))"
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            LogoMark(size: 72).padding(24).surface(Circle())
            Text("Remote One").font(.title.weight(.semibold)).padding(.top, 8)
            Text("Version \(version)").foregroundStyle(Theme.secondary)
            Text("Designed for the Samsung UE55KU6000 and other Samsung Smart TVs from 2016.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondary)
            Spacer()
            Text("Remote One is an independent app. It isn't made or endorsed by Samsung. Samsung is a trademark of Samsung Electronics Co., Ltd.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondary)
        }
        .foregroundStyle(Theme.primary)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screen("About")
    }
}
