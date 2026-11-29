// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the empty, error and offline states of flows 6 to 8 (docs/release/states.md): study, sync and
/// settings. They live in Resources/StatesStudySync.xcstrings (en, nl, ar), apart from the shared tables, and follow
/// the in-app language.
enum SSS {
    static let table = "StatesStudySync"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the StatesStudySync table.
    init(statesSS key: LocalizedStringKey) {
        self.init(key, tableName: SSS.table)
    }
}

/// A state of flows 6 to 8 that a UI test can't reach on a simulator, forced with `-test.state <name>`
/// (StatesStudySyncUITests). Only the cause is made up; the app then takes its own path for that state.
/// Debug builds only: in a release build `current` is always nil.
enum SSSTestState: String {
    /// Every card of the sample decks reviewed for today (flow 6, All done for today).
    case studyAllDone
    /// The provider's sign-in came back without access (flow 7 `own-cloud-error`).
    case cloudSignInCancelled
    /// The pairing code ran out before a device scanned it (flow 7 `add-device-expired`).
    case pairingExpired
    /// A backup folder whose last backup failed (flow 8 `set-backup-error`).
    case backupFailed
    /// A library folder Inkstead may not open (flow 8 `library-location`).
    case folderDenied
    /// Face ID or the passcode did not unlock the app (flow 8 `app-locked-failed`).
    case appLockFails
    /// Notifications are off for Inkstead (flow 8, the study reminder).
    case notificationsOff

    static let current: SSSTestState? = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-test.state"), index + 1 < arguments.count else { return nil }
        return SSSTestState(rawValue: arguments[index + 1])
        #else
        return nil
        #endif
    }()

    static func isOn(_ state: SSSTestState) -> Bool { current == state }
}
