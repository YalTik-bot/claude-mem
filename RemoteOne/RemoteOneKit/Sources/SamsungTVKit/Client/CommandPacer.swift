import Foundation

/// Spaces commands so that the TV can keep up, and refuses a pile-up instead of
/// letting old presses trickle in after the user has let go.
struct CommandPacer {
    let interval: Duration
    let maximumBacklog: Int
    private var nextSlot: ContinuousClock.Instant?

    init(interval: Duration, maximumBacklog: Int) {
        self.interval = interval
        self.maximumBacklog = maximumBacklog
    }

    /// Returns when the next command may go out, or `nil` if too many are waiting.
    mutating func reserve(now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        let slot = max(nextSlot ?? now, now)
        guard slot - now <= interval * maximumBacklog else { return nil }
        nextSlot = slot + interval
        return slot
    }

    mutating func reset() { nextSlot = nil }
}
