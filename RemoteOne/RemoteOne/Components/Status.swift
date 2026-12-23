import RemoteOneViewModels
import SamsungTVKit
import SwiftUI

/// Where the connection stands. Power is a separate fact, shown separately.
struct ConnectionIndicator: View {
    @Environment(RemoteSession.self) private var session

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .shadow(color: color.opacity(0.8), radius: 4)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .contentTransition(.opacity)
            if session.state == .connected(.unencrypted) {
                Image(systemName: "lock.open.fill")
                    .font(.caption2)
                    .foregroundStyle(Theme.warning)
                    .accessibilityLabel("Unencrypted connection")
            }
        }
        .animation(.smooth, value: session.state)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("connection-status")
    }

    private var text: String {
        switch session.powerOperation {
        case .turningOff: "Turning off…"
        case .turningOn: "Waking your TV…"
        case .idle: session.state.label
        }
    }

    private var color: Color {
        guard session.powerOperation == .idle else { return Theme.warning }
        return switch session.state {
        case .connected: Theme.good
        case .connecting, .awaitingAuthorization, .reconnecting: Theme.warning
        case .disconnected: Theme.secondary
        case .failed: Theme.accent
        }
    }
}

struct NoticeBanner: View {
    @Environment(RemoteSession.self) private var session

    var body: some View {
        ZStack {
            if let notice = session.notice {
                Button { session.notice = nil } label: {
                    Label {
                        Text(notice.text)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(Theme.primary)
                    } icon: {
                        Image(systemName: symbol(notice.tone)).foregroundStyle(color(notice.tone))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: Theme.shadow, radius: 16, y: 8)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Dismisses this message")
                .accessibilityIdentifier("notice")
                .padding(.horizontal, 16)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: notice.id) {
                    AccessibilityNotification.Announcement(notice.text).post()
                    try? await Task.sleep(for: .seconds(notice.text.count > 80 ? 7 : 4))
                    if !Task.isCancelled, session.notice?.id == notice.id { session.notice = nil }
                }
            }
        }
        .animation(.spring(duration: 0.35), value: session.notice)
    }

    private func symbol(_ tone: Notice.Tone) -> String {
        switch tone {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .problem: "exclamationmark.circle.fill"
        }
    }

    private func color(_ tone: Notice.Tone) -> Color {
        switch tone {
        case .info: Theme.secondary
        case .success: Theme.good
        case .problem: Theme.accent
        }
    }
}

/// Explains a screen that can't show anything useful right now.
struct EmptyMessage<Actions: View>: View {
    let symbol: String
    let title: LocalizedStringKey
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Theme.secondary)
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
            actions.padding(.top, 8)
        }
        .foregroundStyle(Theme.primary)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
