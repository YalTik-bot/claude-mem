import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct KeyboardView: View {
    @Environment(RemoteSession.self) private var session
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label(statusText, systemImage: session.isTextFieldActive ? "checkmark.circle.fill" : "text.cursor")
                    .font(.subheadline)
                    .foregroundStyle(session.isTextFieldActive ? Theme.good : Theme.secondary)
                    .accessibilityIdentifier("text-status")
                HStack {
                    TextField("Type here", text: $text)
                        .font(.title3)
                        .submitLabel(.send)
                        .focused($isFocused)
                        .onSubmit {
                            session.submitText(text)
                            text = ""
                        }
                        .accessibilityIdentifier("tv-text")
                    if !text.isEmpty {
                        Button { text = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.secondary).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Clear text")
                    }
                }
                .padding(.leading, 18)
                .padding(.trailing, 6)
                .frame(minHeight: 60)
                .surface(RoundedRectangle(cornerRadius: 20, style: .continuous))
                if session.state == .connected(.unencrypted) {
                    Label("This connection isn't encrypted. Enter passwords with the TV's own remote.", systemImage: "lock.open.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.warning)
                }
                Text("What you type replaces the text in the selected field. Some apps, such as Netflix and YouTube, may use their own on-screen keyboard that ignores text from a phone. Use the arrows or touchpad there.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
            .foregroundStyle(Theme.primary)
            .padding(20)
        }
        .screen("Keyboard")
        .onAppear {
            text = session.textOnTV ?? ""
            isFocused = true
        }
        .onChange(of: text) { old, new in
            guard new != session.textOnTV, session.state.isConnected else { return }
            // Submitting clears our field, not the one on the TV.
            guard session.isTextFieldActive || !new.isEmpty else { return }
            session.updateText(new)
        }
        .onChange(of: session.textOnTV) { _, new in
            if text.isEmpty, let new { text = new }
        }
    }

    private var statusText: LocalizedStringKey {
        guard session.state.isConnected else { return "Connect to your TV to type." }
        return session.isTextFieldActive
            ? "The TV is ready for text."
            : "The TV hasn't reported a text field. Select a search field on the TV first."
    }
}
