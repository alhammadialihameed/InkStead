// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// What a request from outside the app (a link, a widget, Shortcuts) does while the app lock is
/// on (M9, UI-26): it runs, it waits for the unlock, or it is a quick capture by the locked
/// rules (a plain note shown alone over the lock screen). The same rules as Android's
/// LinkSafety and HarmonyOS's `lockedIntent`.
enum KnowledgeLockGate {
    enum Step: Equatable {
        case run
        case waitForUnlock
        case captureLocked
    }

    /// `lockedNow`: the app lock counts, also while the app is still in the background.
    static func step(for request: KnowledgeActions.Request, lockedNow: Bool, capturesWhileLocked: Bool) -> Step {
        guard lockedNow else { return .run }
        switch request {
        case .daily, .openItem:
            return .waitForUnlock
        case .capture:
            return capturesWhileLocked ? .captureLocked : .waitForUnlock
        default:
            return .run
        }
    }
}
