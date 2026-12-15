// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The areas included in the standard interface.
enum LumenArea: String, CaseIterable, Identifiable, Sendable {
    case shell, firstRun, library, today, search, markdown, settings, notebook, pdf, sync, share, tasks, study, scan, knowledge, math, ai, whiteboard, importer, slides, epub, voice, extras
    /// Study, Tasks, Voice, Graph and Tags in the Lumen shell.
    case extraPlaces

    var id: String { rawValue }

    /// The saved setting (AppSettings.swift, `LumenFlagKey`).
    var key: String {
        switch self {
        case .shell: LumenFlagKey.shell
        case .firstRun: LumenFlagKey.firstRun
        case .library: LumenFlagKey.library
        case .today: LumenFlagKey.today
        case .search: LumenFlagKey.search
        case .markdown: LumenFlagKey.markdown
        case .settings: LumenFlagKey.settings
        case .notebook: LumenFlagKey.notebook
        case .pdf: LumenFlagKey.pdf
        case .sync: LumenFlagKey.sync
        case .share: LumenFlagKey.share
        case .tasks: LumenFlagKey.tasks
        case .study: LumenFlagKey.study
        case .scan: LumenFlagKey.scan
        case .knowledge: LumenFlagKey.knowledge
        case .math: LumenFlagKey.math
        case .ai: LumenFlagKey.ai
        case .whiteboard: LumenFlagKey.whiteboard
        case .importer: LumenFlagKey.importer
        case .slides: LumenFlagKey.slides
        case .epub: LumenFlagKey.epub
        case .voice: LumenFlagKey.voice
        case .extras: LumenFlagKey.extras
        case .extraPlaces: LumenFlagKey.extraPlaces
        }
    }

    /// The flag's name in Settings › Developer.
    var title: String {
        switch self {
        case .shell: LumenStrings.tr("Lumen shell")
        case .firstRun: LumenStrings.tr("First run")
        case .library: LumenStrings.tr("Library")
        case .today: LumenStrings.tr("Today")
        case .search: LumenStrings.tr("Search")
        case .markdown: LumenStrings.tr("Markdown notes")
        case .settings: LumenStrings.tr("Settings")
        case .notebook: LumenStrings.tr("Notebook")
        case .pdf: LumenStrings.tr("PDF")
        case .sync: LumenSyncStrings.tr("Sync and devices")
        case .share: LumenShareStrings.tr("Share and export")
        case .tasks: LumenTasksStrings.tr("Tasks")
        case .study: LumenStudyStrings.tr("Study")
        case .scan: LumenScanStrings.tr("Scan")
        case .knowledge: LumenKnowledgeStrings.tr("Knowledge")
        case .math: LumenMathStrings.tr("Math")
        case .ai: LumenAIStrings.tr("AI")
        case .whiteboard: LumenNotebookStrings.tr("Whiteboard")
        case .importer: LumenImportStrings.tr("Import")
        case .slides: LumenSlidesStrings.tr("Slides")
        case .epub: LumenEpubStrings.tr("Books")
        case .voice: LumenVoiceStrings.tr("Voice and recordings")
        case .extras: LumenExtrasStrings.tr("Extras")
        case .extraPlaces: LumenStrings.tr("Extra places")
        }
    }
}

/// All installations use the same interface. The old per-area defaults are retired:
/// an upgrade never reads those switches or rewrites the library or editor preferences.
struct LumenFlags: Sendable {
    static let shared = LumenFlags()
    private let enabled = Set(LumenArea.allCases)

    func isOn(_ area: LumenArea) -> Bool { enabled.contains(area) }

    var shell: Bool { isOn(.shell) }
    var firstRun: Bool { isOn(.firstRun) }
    var library: Bool { isOn(.library) }
    var today: Bool { isOn(.today) }
    var search: Bool { isOn(.search) }
    var markdown: Bool { isOn(.markdown) }
    var sync: Bool { isOn(.sync) }
    var share: Bool { isOn(.share) }
    var tasks: Bool { isOn(.tasks) }
    var study: Bool { isOn(.study) }
    var scan: Bool { isOn(.scan) }
    var knowledge: Bool { isOn(.knowledge) }
    var math: Bool { isOn(.math) }
    var ai: Bool { isOn(.ai) }
    var importer: Bool { isOn(.importer) }
    var slides: Bool { isOn(.slides) }
    var epub: Bool { isOn(.epub) }
    var voice: Bool { isOn(.voice) }
    /// The remaining screens in Lumen (board places/extras.js): Trash, the template gallery, Backups, the crash
    /// prompt, unlocking an encrypted note or a locked notebook, and the toasts.
    var extras: Bool { isOn(.extras) }
    var settings: Bool { isOn(.settings) }
    var notebook: Bool { isOn(.notebook) }
    var pdf: Bool { isOn(.pdf) }
    /// The whiteboard page's Lumen chrome (A16): the notebook's tray, title pill and glass groups on a whiteboard page,
    /// the glass minimap, the zoom pill and the empty board.
    var whiteboard: Bool { isOn(.whiteboard) }

    var showsExtraPlaces: Bool { isOn(.extraPlaces) }
}

/// Strings of the Lumen flags and the Developer section, in Resources/Lumen.xcstrings (en, nl, ar), apart from the
/// main table, and in the in-app language like `L10n`.
enum LumenStrings {
    static let table = "Lumen"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}
