// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Strings of the Lumen shell, in Resources/LumenShell.xcstrings (en, nl, ar), apart from the main table, and in the
/// in-app language like `L10n`.
enum LumenShellStrings {
    static let table = "LumenShell"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// The full Lumen launch includes every place. The shell can also be tested in isolation.
enum LumenShellPlaces {
    static func showsAIHome(lumen: Bool, state: AIState) -> Bool {
        lumen && state.enabled && !state.managedOff
    }

    /// The sidebar's first group: Search, Today, then the library's own places.
    static let topGroup: [LibrarySection] = [.search, .today, .recent, .pinned, .allNotes]

    /// Trash always stays reachable. Tags have their own tree outside this group.
    static func moreGroup(showsExtraPlaces: Bool) -> [LibrarySection] {
        showsExtraPlaces ? LibrarySection.toolGroup + [.trash] : [.trash]
    }

    /// Whether the sidebar shows Tags with its tag tree: only with the extra places on.
    static func showsTags(showsExtraPlaces: Bool) -> Bool { showsExtraPlaces }

    /// Saved task views join the extra places. Task files are already available from the Lumen task lists.
    static func showsSavedViews(showsExtraPlaces: Bool) -> Bool { showsExtraPlaces }

    /// With the extra places on, Search opens from Notes so Tasks and Voice stay out of More.
    /// Settings is the gear in each place's navigation bar, not a tab (board iphone/Overview).
    static func phoneTabs(showsExtraPlaces: Bool) -> [LumenPhoneTab] {
        showsExtraPlaces ? [.today, .notes, .study, .tasks, .voice] : [.today, .notes, .search]
    }

    /// The tab a place asked for by its section opens on the iPhone, and the routes pushed on the Library stack.
    /// A hidden place still opens when something asks for it (a link, Record on the empty library), on the Notes
    /// stack, so no request goes nowhere.
    static func phoneDestination(_ section: LibrarySection, showsExtraPlaces: Bool) -> (tab: LumenPhoneTab, routes: [LibraryRoute]) {
        switch section {
        case .today: return (.today, [])
        case .search where !showsExtraPlaces: return (.search, [])
        case .allNotes: return (.notes, [.folder("")])
        case .voiceNotes where showsExtraPlaces: return (.voice, [])
        case .study where showsExtraPlaces: return (.study, [])
        case .tasks where showsExtraPlaces: return (.tasks, [])
        default: return (.notes, [.section(section)])
        }
    }
}

/// The tabs of the Lumen iPhone shell.
enum LumenPhoneTab: String, Hashable, CaseIterable {
    case today, notes, search, study, tasks, voice

    /// Saved apart from the old shell's `phone.lastTab`, whose tabs differ.
    static let lastKey = "lumen.phone.lastTab"

    /// The tab the shell opens on: the one used last when it still shows, else Notes, where flow 1 starts.
    static func start(saved: String?, tabs: [LumenPhoneTab]) -> LumenPhoneTab {
        saved.flatMap(LumenPhoneTab.init(rawValue:)).flatMap { tabs.contains($0) ? $0 : nil } ?? .notes
    }

    var title: String {
        switch self {
        case .today: LumenShellStrings.tr("Today")
        case .notes: LumenShellStrings.tr("Notes")
        case .search: LumenShellStrings.tr("Search")
        case .study: LumenShellStrings.tr("Study")
        case .tasks: LumenShellStrings.tr("Tasks")
        case .voice: LumenShellStrings.tr("Voice")
        }
    }

    /// Search uses the system search role. Other places fall back to their section symbol.
    var systemImage: String {
        switch self {
        case .today: LibrarySection.today.systemImage
        case .notes: LibrarySection.allNotes.systemImage
        case .search: LibrarySection.search.systemImage
        case .study: LibrarySection.study.systemImage
        case .tasks: LibrarySection.tasks.systemImage
        case .voice: LibrarySection.voiceNotes.systemImage
        }
    }
}
