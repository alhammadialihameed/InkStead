// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the empty, error and offline states of flows 1 and 2 (docs/release/states.md): the library, import
/// and the editor. They live in Resources/StatesLibrary.xcstrings (en, nl, ar), apart from the shared tables, and
/// follow the in-app language like `KL`.
enum SLB {
    static let table = "StatesLibrary"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the StatesLibrary table.
    init(statesLib key: LocalizedStringKey) {
        self.init(key, tableName: SLB.table)
    }
}

/// A state a UI test can't reach on a simulator, forced with `-test.state <name>` (StatesLibraryEditorUITests).
/// Debug builds only: in a release build `current` is always nil.
enum SLBTestState: String {
    /// A new library without the sample notebook (flow 1, empty library).
    case emptyLibrary
    /// The import sheet's report after an import where nothing could be read (flow 1 `import-error`).
    case importFailed
    /// The report after an import where one file could not be read (flow 1 `import-report`).
    case importPartly
    /// A notebook that stays loading (flow 2 `e2-loading`).
    case editorLoading
    /// The presence bar of a shared notebook without a connection (flow 2 `e2-presence-offline`).
    case sharedOffline
    /// Calendar access is off (flow 2 `e2-planner-nocal`).
    case calendarOff

    static let current: SLBTestState? = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-test.state"), index + 1 < arguments.count else { return nil }
        return SLBTestState(rawValue: arguments[index + 1])
        #else
        return nil
        #endif
    }()

    static func isOn(_ state: SLBTestState) -> Bool { current == state }
}
