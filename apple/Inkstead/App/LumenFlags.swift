// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// An area of the app that moves to the Lumen design on its own, behind its own flag.
enum LumenArea: String, CaseIterable, Identifiable, Sendable {
    case shell, firstRun, library, today, search, markdown, settings, notebook, pdf
    /// The places outside the first Lumen release. Off: they are hidden while the Lumen shell is on.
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
        case .extraPlaces: LumenStrings.tr("Places outside the first release")
        }
    }
}

/// The Lumen redesign's flags: one per area, all off, so nothing changes until an area's screens are ready and a
/// tester turns it on. Local to this device and never synced (`LumenFlagKey`).
///
/// A flag is read from what the app saved itself, never from a launch argument: UserDefaults answers from launch
/// arguments first, and a Release build must not let `-lumen.shell YES` change what the app shows around the app lock
/// and the library. Debug builds have one switch of their own, `-lumen.all`, through `TestSwitches`, which turns every
/// area on; Settings › Developer (Debug builds) turns single areas on and off.
@Observable
final class LumenFlags {
    static let shared = LumenFlags()

    /// The Debug launch argument that turns every area on.
    static let allArgument = "-lumen.all"

    private let defaults: UserDefaults
    /// The areas turned on and saved.
    private(set) var saved: Set<LumenArea>
    /// `-lumen.all` (Debug builds only).
    let allOn: Bool

    /// - Parameters:
    ///   - savedValues: what the app saved, by key; nil reads the app's own saved settings (not the arguments).
    init(defaults: UserDefaults = .standard, savedValues: [String: Any]? = nil,
         allOn: Bool = TestSwitches.has(LumenFlags.allArgument)) {
        self.defaults = defaults
        self.allOn = allOn
        let values = savedValues ?? Self.savedValues(of: defaults)
        saved = Set(LumenArea.allCases.filter { Self.isOn(values[$0.key]) })
    }

    /// Whether `area` shows its Lumen screens.
    func isOn(_ area: LumenArea) -> Bool {
        allOn || saved.contains(area)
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
    var settings: Bool { isOn(.settings) }
    var notebook: Bool { isOn(.notebook) }
    var pdf: Bool { isOn(.pdf) }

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
