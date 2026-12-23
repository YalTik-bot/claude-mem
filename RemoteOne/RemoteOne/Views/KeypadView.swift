import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

struct KeypadView: View {
    private let rows: [[RemoteKey]] = [
        [.digit1, .digit2, .digit3],
        [.digit4, .digit5, .digit6],
        [.digit7, .digit8, .digit9],
        [.back, .digit0, .enter],
    ]

    var body: some View {
        VStack(spacing: 22) {
            ConnectionIndicator()
            Spacer(minLength: 0)
            Grid(horizontalSpacing: 22, verticalSpacing: 18) {
                ForEach(rows, id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { key in
                            RemoteKeyButton(key: key, shape: Circle(), font: font(key))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .frame(maxWidth: 330)
            Spacer(minLength: 0)
            Text("Digits go to the TV right away. Back cancels an unfinished channel number, OK confirms it.")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screen("Keypad")
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func font(_ key: RemoteKey) -> Font {
        key == .back || key == .enter ? .title3.weight(.semibold) : .system(size: 32, weight: .regular, design: .rounded)
    }
}
