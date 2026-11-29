// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the empty, error and offline states of flows 9 to 13 (tasks, scanning, onboarding, ink tools and live
/// math, and the other screens; docs/release/states.md). They live in Resources/StatesTools.xcstrings (en, nl, ar),
/// apart from the other tables, and follow the in-app language like `L10n`.
enum STL {
    static let table = "StatesTools"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }

    /// A text already in the in-app language, for an element that takes a `LocalizedStringResource` (InkBanner).
    static func resource(_ text: String) -> LocalizedStringResource {
        LocalizedStringResource(String.LocalizationValue(text))
    }
}

extension Text {
    /// A text from the StatesTools table.
    init(statesTools key: LocalizedStringKey) {
        self.init(key, tableName: STL.table)
    }
}

/// A state a UI test can't reach on a simulator, forced with `-test.state <name>` (StatesTasksToolsUITests).
/// Debug builds only: in a release build `current` is always nil.
enum STLTestState: String {
    /// Notifications are off for Inkstead (flow 9, Tasks).
    case notificationsOff
    /// Correct finds no words for a handwritten task (flow 9).
    case correctNone
    /// Every page of a scan fails text recognition (flow 10 `scan-ocr-error`).
    case scanOCRFails
    /// The library folder can't be opened (flow 11, Settings › Library location).
    case folderDenied
    /// iCloud Drive is off on this device (flow 11 `where-icloud-off`).
    case icloudOff
    /// Live math finds a sum it can't read (flow 12).
    case liveMathUnread
    /// Live math takes a few seconds to read the page (flow 12 `f12-math-reading`).
    case liveMathSlow
    /// The handwriting under the lasso can't be read as a formula (flow 12).
    case formulaUnread
    /// The versions take a few seconds to load (flow 13 `version-history-loading`).
    case historySlow
    /// An export runs for a few seconds and then fails (flow 13 `export-progress`).
    case exportFails
    /// This device is offline while the library is shared (flow 13 `share-menu-offline`).
    case shareOffline

    static let current: STLTestState? = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-test.state"), index + 1 < arguments.count else { return nil }
        return STLTestState(rawValue: arguments[index + 1])
        #else
        return nil
        #endif
    }()

    static func isOn(_ state: STLTestState) -> Bool { current == state }
}
