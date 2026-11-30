// SPDX-License-Identifier: GPL-3.0-or-later

// The app lock (UI-26) and locked notebooks (PAG-25) of M9. With the core
// linked the rules are its `applock` module, so the three apps store the
// same JSON and lock at the same moments; without it a small stand-in keeps
// the app usable.

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The app lock setting of this iPad. Never synced: locking one device
/// shouldn't lock another.
struct AppLockValue: Equatable {
    var on = false
    /// 0, 1, 5 or 15; 0 locks as soon as Inkstead leaves the screen.
    var afterMinutes = 0
    /// A widget or shortcut opens a blank note without unlocking.
    var quickCapture = true
}

/// "Lock after" choices.
enum AppLockAfter: Int, CaseIterable, Identifiable {
    case immediately = 0
    case oneMinute = 1
    case fiveMinutes = 5
    case fifteenMinutes = 15

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .immediately: EL.tr("Immediately")
        case .oneMinute: EL.tr("1 minute")
        case .fiveMinutes: EL.tr("5 minutes")
        case .fifteenMinutes: EL.tr("15 minutes")
        }
    }
}

/// What has to happen before a notebook or an encrypted note opens.
enum NotebookAccessKind: Equatable {
    case open
    /// A locked notebook: ask for Face ID or the passcode, then grant it.
    case authenticate
    /// The library is locked: the password screen first.
    case unlock
}

/// Locked notebooks of the open library. Locking and removing a lock
/// encrypt or decrypt, so they are slow: call them off the main thread.
protocol LockedNotebookBackend: AnyObject {
    func notebookAccess(_ path: String) -> NotebookAccessKind
    /// Lets a locked notebook open until it locks again.
    func grantNotebook(_ path: String) throws
    /// Slow.
    func lockNotebook(_ path: String) throws -> LibraryEntry
    /// Slow.
    func removeNotebookLock(_ path: String) throws -> LibraryEntry
    /// "Lock now": closes every open locked notebook.
    func lockNotebooks() throws
    /// Whether titles of locked notebooks show while they may not open (synced).
    func setShowLockedTitles(_ show: Bool) throws
}

enum AppLockRules {
    static let key = "privacy.appLock"

    /// Whether a launch argument (`-privacy.appLock <json>`) may stand in for the saved setting: only in debug
    /// builds, for UI tests. UserDefaults puts arguments before saved values, so in a release build one could turn
    /// the lock off for that launch.
    static var takesArgument: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// The stored setting: without `takesArgument`, only what the app saved itself. `domain` is where `defaults`
    /// saves: the app's bundle id for the standard defaults, the suite's name for a suite.
    static func stored(in defaults: UserDefaults, domain: String, takesArgument: Bool) -> String? {
        if takesArgument { return defaults.string(forKey: key) }
        return defaults.persistentDomain(forName: domain)?[key] as? String
    }

    /// Whether going from `old` to `new` makes the lock weaker: off, a longer Lock after, or quick capture allowed
    /// while locked. These ask for Face ID, Touch ID or the passcode first, so someone holding an unlocked device
    /// can't quietly open the app up (flow 8, SYN-08's rule for the lock).
    static func weakens(from old: AppLockValue, to new: AppLockValue) -> Bool {
        guard old.on else { return false }
        return !new.on || new.afterMinutes > old.afterMinutes || (new.quickCapture && !old.quickCapture)
    }
    private static let choices = AppLockAfter.allCases.map(\.rawValue)

    static func parse(_ json: String?) -> AppLockValue {
        #if canImport(InksteadCore)
        let lock = appLockParse(json: json)
        return AppLockValue(on: lock.on, afterMinutes: Int(lock.afterMinutes), quickCapture: lock.quickCapture)
        #else
        guard let data = json?.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return AppLockValue() }
        let after = (object["after"] as? Int).map { m in choices.last { $0 <= m } ?? 0 } ?? 0
        return AppLockValue(
            on: object["on"] as? Bool ?? false, afterMinutes: after,
            quickCapture: object["quickCapture"] as? Bool ?? true
        )
        #endif
    }

    static func json(_ value: AppLockValue) -> String {
        #if canImport(InksteadCore)
        return appLockJson(lock: value.core)
        #else
        let after = choices.contains(value.afterMinutes) ? value.afterMinutes : 0
        let object: [String: Any] = ["on": value.on, "after": after, "quickCapture": value.quickCapture]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
        #endif
    }

    /// Whether the lock screen shows when Inkstead comes back; `leftAt` is
    /// nil when it is starting.
    static func locksOnReturn(_ value: AppLockValue, leftAt: Date?, now: Date = Date()) -> Bool {
        #if canImport(InksteadCore)
        return appLockLocksOnReturn(lock: value.core, leftAtMs: leftAt?.epochMs, nowMs: now.epochMs)
        #else
        guard value.on else { return false }
        guard let leftAt else { return true }
        if value.afterMinutes == 0 || now < leftAt { return true }
        return now.timeIntervalSince(leftAt) >= Double(value.afterMinutes * 60)
        #endif
    }

    /// Whether Inkstead counts as locked now, for actions from outside the app such as Siri's
    /// "Add to a note" (ORG-20). In the background the lock screen only comes up on return, so
    /// the lock that will show then counts already: away longer than "Lock after" is locked.
    static func lockedNow(_ value: AppLockValue, isLocked: Bool, leftAt: Date?, now: Date = Date()) -> Bool {
        if isLocked { return true }
        guard let leftAt else { return false }
        return locksOnReturn(value, leftAt: leftAt, now: now)
    }

    static func capturesWhileLocked(_ value: AppLockValue) -> Bool {
        #if canImport(InksteadCore)
        return appLockCapturesWhileLocked(lock: value.core)
        #else
        return !value.on || value.quickCapture
        #endif
    }

    static func hidesInAppSwitcher(_ value: AppLockValue, lockedNotebookOpen: Bool) -> Bool {
        #if canImport(InksteadCore)
        return appLockHidesInAppSwitcher(lock: value.core, lockedNotebookOpen: lockedNotebookOpen)
        #else
        return value.on || lockedNotebookOpen
        #endif
    }
}

#if canImport(InksteadCore)
extension AppLockValue {
    var core: AppLock {
        AppLock(on: on, afterMinutes: UInt32(max(afterMinutes, 0)), quickCapture: quickCapture)
    }
}
#endif
