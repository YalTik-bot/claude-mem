import Foundation

/// Every key Remote One can send. The raw value is what goes over the wire.
public enum RemoteKey: String, CaseIterable, Sendable {
    case up = "KEY_UP"
    case down = "KEY_DOWN"
    case left = "KEY_LEFT"
    case right = "KEY_RIGHT"
    case enter = "KEY_ENTER"
    case back = "KEY_RETURN"
    case home = "KEY_HOME"
    case menu = "KEY_MENU"
    case source = "KEY_SOURCE"
    case hdmi = "KEY_HDMI"
    case tv = "KEY_TV"
    case volumeUp = "KEY_VOLUP"
    case volumeDown = "KEY_VOLDOWN"
    case mute = "KEY_MUTE"
    case channelUp = "KEY_CHUP"
    case channelDown = "KEY_CHDOWN"
    case power = "KEY_POWER"
    case play = "KEY_PLAY"
    case pause = "KEY_PAUSE"
    case stop = "KEY_STOP"
    case rewind = "KEY_REWIND"
    case fastForward = "KEY_FF"
    case digit0 = "KEY_0"
    case digit1 = "KEY_1"
    case digit2 = "KEY_2"
    case digit3 = "KEY_3"
    case digit4 = "KEY_4"
    case digit5 = "KEY_5"
    case digit6 = "KEY_6"
    case digit7 = "KEY_7"
    case digit8 = "KEY_8"
    case digit9 = "KEY_9"

    public static func digit(_ value: Int) -> RemoteKey? {
        (0...9).contains(value) ? RemoteKey(rawValue: "KEY_\(value)") : nil
    }

    /// Keys for which holding makes sense. Power is excluded on purpose: a long
    /// press means something else on several models.
    public var supportsHold: Bool {
        switch self {
        case .up, .down, .left, .right, .volumeUp, .volumeDown, .channelUp, .channelDown, .rewind, .fastForward, .back:
            true
        default:
            false
        }
    }

    /// Spoken by VoiceOver.
    public var accessibilityName: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .enter: "OK"
        case .back: "Back"
        case .home: "Home"
        case .menu: "Menu"
        case .source: "Source"
        case .hdmi: "Next HDMI input"
        case .tv: "TV tuner"
        case .volumeUp: "Volume up"
        case .volumeDown: "Volume down"
        case .mute: "Mute"
        case .channelUp: "Channel up"
        case .channelDown: "Channel down"
        case .power: "Power"
        case .play: "Play"
        case .pause: "Pause"
        case .stop: "Stop"
        case .rewind: "Rewind"
        case .fastForward: "Fast forward"
        case .digit0, .digit1, .digit2, .digit3, .digit4, .digit5, .digit6, .digit7, .digit8, .digit9:
            String(rawValue.dropFirst(4))
        }
    }
}
