import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct ManualConnectionView: View {
    @Environment(AppModel.self) private var model
    @Environment(DiscoveryModel.self) private var discovery
    @State private var address = ""
    @State private var problem: TVError?
    @State private var isChecking = false
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("On the TV, open Settings › General › Network › Network Status › IP Settings to find its address.")
                    .foregroundStyle(Theme.secondary)
                TextField("192.168.1.20", text: $address)
                    .font(.title2.monospacedDigit())
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($isFocused)
                    .onSubmit(connect)
                    .padding(18)
                    .surface(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityLabel("IP address of the TV")
                    .accessibilityIdentifier("ip-address")
                if let problem {
                    Label("\(problem.title). \(problem.message)", systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("address-problem")
                }
                Button(action: connect) {
                    if isChecking { ProgressView() } else { Text("Connect") }
                }
                .buttonStyle(.primary)
                .disabled(address.isEmpty || isChecking)
            }
            .foregroundStyle(Theme.primary)
            .padding(20)
        }
        .screen("IP address")
        .onAppear { isFocused = true }
    }

    private func connect() {
        guard !isChecking, !address.isEmpty else { return }
        isChecking = true
        problem = nil
        Task {
            defer { isChecking = false }
            do {
                model.connect(to: try await discovery.lookUp(address))
            } catch {
                problem = error as? TVError ?? .unreachable
            }
        }
    }
}
