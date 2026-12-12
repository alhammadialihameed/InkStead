// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// An area of the app that moves to the Lumen design on its own, behind its own flag.
enum LumenArea: String, CaseIterable, Identifiable, Sendable {
    case shell, firstRun, library, today, search, markdown, settings, notebook, pdf, sync, share, tasks, study, scan, knowledge, math, ai, whiteboard, importer, slides, epub, voice, extras
    /// The places outside the first Lumen release. Off: they are hidden while the Lumen shell is on.
    case extraPlaces

    var id: String { rawValue }

    /// An area of the new design. `extraPlaces` is not one: it shows places outside the first release, so
    /// `-lumen.all` leaves it off and shows what testers will see.
    var isDesignArea: Bool { self != .extraPlaces }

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

/// The Lumen redesign's flags: one per area, all off, so nothing changes until an area's screens are ready and a
/// tester turns it on. Local to this device and never synced (`LumenFlagKey`).
///
/// A flag is read from what the app saved itself, never from a launch argument: UserDefaults answers from launch
/// arguments first, and a Release build must not let `-lumen.shell YES` change what the app shows around the app lock
/// and the library. Debug builds have switches of their own through `TestSwitches`: `-lumen.all` turns every design area on (not extraPlaces),
/// and `-lumen.<area>` one area (`-lumen.shell -lumen.extraPlaces`), for one start; Settings › Developer (Debug
/// builds) turns single areas on and off and saves them.
@Observable
final class LumenFlags {
    #if DEBUG
    // A fresh test library does not clear local Developer settings. Let layout comparisons
    // start from the factory defaults without changing switches saved on the device.
    static let shared = LumenFlags(savedValues: TestSwitches.has("-lumen.fresh") ? [:] : nil)
    #else
    static let shared = LumenFlags()
    #endif

    /// The Debug launch argument that turns every area on.
    static let allArgument = "-lumen.all"

    private let defaults: UserDefaults
    /// The areas turned on and saved.
    private(set) var saved: Set<LumenArea>
    /// `-lumen.all` (Debug builds only): every design area on, `extraPlaces` as saved.
    let allOn: Bool
    /// The areas a `-lumen.<area>` argument turned on for this start (Debug builds only).
    let launched: Set<LumenArea>

    /// - Parameters:
    ///   - savedValues: what the app saved, by key; nil reads the app's own saved settings (not the arguments).
    init(defaults: UserDefaults = .standard, savedValues: [String: Any]? = nil,
         allOn: Bool = TestSwitches.has(LumenFlags.allArgument),
         launched: Set<LumenArea> = LumenFlags.launchedAreas()) {
        self.defaults = defaults
        self.allOn = allOn
        self.launched = launched
        let values = savedValues ?? Self.savedValues(of: defaults)
        saved = Set(LumenArea.allCases.filter { Self.isOn(values[$0.key]) })
    }

    /// Whether `area` shows its Lumen screens.
    func isOn(_ area: LumenArea) -> Bool {
        (allOn && area.isDesignArea) || launched.contains(area) || saved.contains(area)
    }

    /// Whether a launch argument holds `area` on for this start (`-lumen.all` for a design area, or `-lumen.<area>`),
    /// so its saved switch can't turn it off until the next start.
    func isForced(_ area: LumenArea) -> Bool {
        (allOn && area.isDesignArea) || launched.contains(area)
    }

    /// The Debug launch argument that turns `area` on for one start: `-lumen.shell`, `-lumen.extraPlaces`.
    static func argument(for area: LumenArea) -> String { "-lumen.\(area.rawValue)" }

    /// The areas turned on by their launch argument; none in Release, where `TestSwitches` reads no argument.
    static func launchedAreas(has: (String) -> Bool = TestSwitches.has) -> Set<LumenArea> {
        Set(LumenArea.allCases.filter { has(argument(for: $0)) })
    }

    /// Turns `area` on or off on this device.
    func set(_ area: LumenArea, _ on: Bool) {
        if on { saved.insert(area) } else { saved.remove(area) }
        defaults.set(on, forKey: area.key)
    }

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

    /// Whether the places outside the first Lumen release show: always without the Lumen shell, and with it only when
    /// `extraPlaces` is on.
    var showsExtraPlaces: Bool { Self.showsExtraPlaces(shell: shell, extraPlaces: isOn(.extraPlaces)) }

    static func showsExtraPlaces(shell: Bool, extraPlaces: Bool) -> Bool {
        !shell || extraPlaces
    }

    /// What the app saved in its standard defaults (under the bundle id), without the launch arguments. Other defaults
    /// (a test's suite) answer as they are.
    private static func savedValues(of defaults: UserDefaults) -> [String: Any] {
        guard defaults === UserDefaults.standard else { return defaults.dictionaryRepresentation() }
        // A shipped app always has a bundle id; without one nothing was saved.
        return Bundle.main.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
    }

    /// As `bool(forKey:)`: a number or a text such as "YES" counts, anything else is off.
    private static func isOn(_ value: Any?) -> Bool {
        (value as? NSNumber)?.boolValue ?? (value as? NSString)?.boolValue ?? false
    }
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
