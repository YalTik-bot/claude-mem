import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(RemoteSession.self) private var session
    @State private var isConfirmingClear = false

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section("Television") {
                LabeledContent("Connection", value: session.state.label)
                LabeledContent("Power", value: session.power.label)
                NavigationLink("Saved televisions", value: Route.televisions)
                Toggle("Reconnect automatically", isOn: $settings.autoReconnect)
            }
            Section("Remote") {
                Toggle("Haptic feedback", isOn: $settings.haptics)
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                }
            }
            Section("Help") {
                NavigationLink("Connection diagnostics", value: Route.diagnostics)
                NavigationLink("Troubleshooting", value: Route.troubleshooting)
            }
            Section {
                Button("Clear pairing data", role: .destructive) { isConfirmingClear = true }
            } footer: {
                Text("Removes the keys your TVs gave to Remote One. Each TV asks for permission again.")
            }
            Section {
                NavigationLink("Privacy", value: Route.privacy)
                NavigationLink("About Remote One", value: Route.about)
            }
        }
        .scrollContentBackground(.hidden)
        .screen("Settings")
        .confirmationDialog("Clear pairing data for all TVs?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
            Button("Clear pairing data", role: .destructive) { session.clearPairingData() }
        }
    }
}

struct SavedTelevisionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(TVStore.self) private var store
    @Environment(RemoteSession.self) private var session
    @State private var editing: TVDevice?
    @State private var forgetting: TVDevice?

    var body: some View {
        List {
            Section {
                ForEach(store.devices) { device in
                    row(device)
                }
                if store.devices.isEmpty {
                    Text("A TV appears here after its first successful connection.").foregroundStyle(Theme.secondary)
                }
            } footer: {
                if !store.devices.isEmpty { Text("Swipe left on a TV to change its address or forget it.") }
            }
            Section {
                NavigationLink("Find another TV", value: Route.discovery)
                if session.state.isConnected || session.state.isBusy {
                    Button("Disconnect") { session.disconnect() }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screen("Televisions")
        .sheet(item: $editing) { AddressEditor(device: $0) }
        .confirmationDialog(
            "Forget \(forgetting?.name ?? "this TV")?",
            isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }),
            titleVisibility: .visible, presenting: forgetting
        ) { device in
            Button("Forget", role: .destructive) { session.forget(device) }
        } message: { _ in
            Text("Its pairing is removed from this iPhone too.")
        }
    }

    private func row(_ device: TVDevice) -> some View {
        Button { model.connect(to: device) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(device.name).foregroundStyle(Theme.primary)
                    Text([device.modelName, device.host].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                if device.id == session.device?.id, session.state.isConnected {
                    Image(systemName: "checkmark").foregroundStyle(Theme.good).accessibilityLabel("Connected")
                }
            }
        }
        .swipeActions {
            Button("Forget", role: .destructive) { forgetting = device }
            Button("Address") { editing = device }
        }
        .contextMenu {
            Button("Change address", systemImage: "network") { editing = device }
            Button("Forget", systemImage: "trash", role: .destructive) { forgetting = device }
        }
    }
}

private struct AddressEditor: View {
    let device: TVDevice
    @Environment(RemoteSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var problem: TVError?
    @State private var isChecking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("IP address", text: $address)
                        .keyboardType(.numbersAndPunctuation)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } footer: {
                    if let problem {
                        Text(problem == .notASamsungTV ? "That address doesn't belong to \(device.name)." : problem.message)
                            .foregroundStyle(Theme.accent)
                    } else {
                        Text("Remote One checks that this TV answers before saving.")
                    }
                }
            }
            .navigationTitle(device.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(isChecking || address.isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear { address = device.host }
    }

    private func save() {
        isChecking = true
        Task {
            defer { isChecking = false }
            do {
                try await session.changeAddress(of: device, to: address)
                dismiss()
            } catch {
                problem = error as? TVError ?? .unreachable
            }
        }
    }
}
