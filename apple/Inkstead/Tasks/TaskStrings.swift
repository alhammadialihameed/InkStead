// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Strings of the Tasks screens added with the owner's kept rows (flow 9: todo.txt, calendar.txt, Today, checklists).
/// They live in Resources/Tasks.xcstrings (en, nl, ar), apart from the Knowledge table, and follow the in-app language
/// like `KL`.
enum TL {
    static let table = "Tasks"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the Tasks table.
    init(tasks key: LocalizedStringKey) {
        self.init(key, tableName: TL.table)
    }
}

/// A label whose title comes from the Tasks table.
struct TLabel: View {
    let key: LocalizedStringKey
    let systemImage: String

    init(_ key: LocalizedStringKey, systemImage: String) {
        self.key = key
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            Text(tasks: key)
        } icon: {
            Image(systemName: systemImage)
        }
    }
}

/// "Show in todo.txt" (flow 9, the task panel and sheet): the line the todo.txt screen opens at. Set just before the
/// screen opens, taken once by it.
@MainActor
enum TodoTxtFocus {
    static var line: Int?

    static func take() -> Int? {
        defer { line = nil }
        return line
    }
}

/// Go to a date… from Today (flow 9): the day calendar.txt opens at, taken once by its screen.
@MainActor
enum CalendarTxtFocus {
    static var date: Date?

    static func take() -> Date? {
        defer { date = nil }
        return date
    }
}

/// Today › Show events from Calendar (flow 9): on this device only, as the calendar access is.
enum TodayCalendarSetting {
    private static let key = "knowledge.today.systemCalendar"

    static var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: key) && PlannerCalendar.shared.isAuthorized }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
