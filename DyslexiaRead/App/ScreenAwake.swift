import UIKit

/// Keeps the screen on while somebody reads slowly or a session runs. It is off again when the last reason ends, and
/// always when the app leaves the front.
@MainActor
final class ScreenAwake {
    enum Reason: Hashable { case reading, session }

    static let shared = ScreenAwake()

    private var reasons: Set<Reason> = []

    func keep(_ reason: Reason, _ on: Bool) {
        if on { reasons.insert(reason) } else { reasons.remove(reason) }
        let wanted = !reasons.isEmpty
        if UIApplication.shared.isIdleTimerDisabled != wanted { UIApplication.shared.isIdleTimerDisabled = wanted }
    }
}
