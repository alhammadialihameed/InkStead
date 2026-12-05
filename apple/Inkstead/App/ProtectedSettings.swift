// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import os

/// Reads the settings a launch argument must never change: the app lock, crash reports, where notes and backups go,
/// and the others in `keys`, which `tools/design/check_release_hooks.py` lists too.
///
/// UserDefaults answers from launch arguments before saved values. Without an argument for the key, a setting is read
/// exactly as before. With one, a release build ignores it and reads what the app saved itself (`lookup`). Debug builds
/// take the argument (the UI tests turn the app lock on with one). Only the standard defaults are protected; the unit
/// tests pass their own. Nothing is written here.
enum ProtectedSettings {
    /// The protected settings, by name. One for each library has the library's id after `biometricPrefix`.
    static let keys: Set<String> = [
        "privacy.appLock", "privacy.crashReports", "privacy.crashReports.endpoint", "sync.lanEnabled",
        "library.folder", "backup.folderBookmark", "collab.openSharedLibrary", "applock.waiting", "sync.deviceId",
        "systemSearch.library", "web.saveAs",
    ]
    static let biometricPrefix = "encryption.biometric."

    static func isProtected(_ key: String) -> Bool { keys.contains(key) || key.hasPrefix(biometricPrefix) }

    /// Where the answer comes from; the tests pass their own.
    struct Source {
        var takesArguments: Bool
        /// Every launch argument that UserDefaults reads as a setting.
        var arguments: () -> [String: Any]
        /// Everything the app has saved; nil when it can't be read.
        var saved: () -> [String: Any]?
        var processArguments: [String] = []

        var argumentKeys: Set<String> {
            SettingsArguments.keys(parsed: arguments(), raw: processArguments) { key in
                ProtectedSettings.isProtected(key) || key == AIManaged.key
            }
        }

        static var app: Source {
            Source(takesArguments: takesArgumentsInThisBuild, arguments: {
                UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            }, saved: {
                // A shipped app always has a bundle id; without one there is nowhere to read from.
                Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
            }, processArguments: CommandLine.arguments)
        }

        private static var takesArgumentsInThisBuild: Bool {
            #if DEBUG
            true
            #else
            false
            #endif
        }
    }

    /// What to use for one setting.
    enum Lookup {
        /// No argument for it (every normal start), or a debug build: the same read as before.
        case asBefore
        /// An argument, which is ignored: what the app saved, damaged or not.
        case value(Any)
        /// An argument, which is ignored, and the app saved other settings but not this one.
        case neverSet
        /// An argument, and nothing at all was read: the setting may be saved, so neither the argument nor the
        /// default may be used. A first start with such an argument looks the same.
        case cantTell
    }

    /// The one decision behind every protected read. It assumes that a read that fails gives nothing, never only
    /// some of the settings.
    static func lookup(_ key: String, in source: Source) -> Lookup {
        guard !source.takesArguments, source.argumentKeys.contains(key) else { return .asBefore }
        guard let saved = source.saved(), !saved.isEmpty else { return .cantTell }
        return saved[key].map(Lookup.value) ?? .neverSet
    }

    /// A protected setting that has an argument and can't be read; nil on every normal start.
    static func unreadableKey(in source: Source) -> String? {
        guard !source.takesArguments else { return nil }
        return source.argumentKeys.filter(isProtected).sorted().first { key in
            if case .cantTell = lookup(key, in: source) { true } else { false }
        }
    }

    /// The first thing the app does, before anything is saved (crash handling counts each launch): stops when a
    /// protected setting has an argument and can't be read.
    static func stopIfUnreadable() {
        if let key = unreadableKey(in: .app) { stop(key) }
    }

    /// Whether this start has an argument for `key` that a release build ignores; always false in a debug build.
    static func ignoresArgument(for key: String) -> Bool {
        guard let source = activeSource(for: .standard) else { return false }
        return !source.takesArguments && source.argumentKeys.contains(key)
    }

    static func string(_ key: String, in defaults: UserDefaults = .standard) -> String? {
        read(key, defaults, asBefore: { defaults.string(forKey: key) }, saved: text)
    }

    static func data(_ key: String, in defaults: UserDefaults = .standard) -> Data? {
        read(key, defaults, asBefore: { defaults.data(forKey: key) }, saved: { $0 as? Data })
    }

    static func contains(_ key: String, in defaults: UserDefaults = .standard) -> Bool {
        read(key, defaults, asBefore: { defaults.object(forKey: key) != nil }, saved: { $0 != nil })
    }

    static func flag(_ key: String, default fallback: Bool, in defaults: UserDefaults = .standard) -> Bool {
        read(key, defaults, asBefore: { defaults.flag(key, default: fallback) },
             saved: { $0 == nil ? fallback : isOn($0) })
    }

    // A saved value of another kind (damaged, or from another version) reads as UserDefaults reads it.

    /// As `string(forKey:)`: a number counts as text.
    private static func text(_ value: Any?) -> String? {
        value as? String ?? (value as? NSNumber)?.stringValue
    }

    /// As `bool(forKey:)`: a number or a text such as "YES" counts, anything else is off.
    private static func isOn(_ value: Any?) -> Bool {
        (value as? NSNumber)?.boolValue ?? (value as? NSString)?.boolValue ?? false
    }

    private static func read<T>(
        _ key: String, _ defaults: UserDefaults, asBefore: () -> T, saved: (Any?) -> T
    ) -> T {
        guard let source = activeSource(for: defaults) else { return asBefore() }
        switch lookup(key, in: source) {
        case .asBefore: return asBefore()
        case .value(let value): return saved(value)
        case .neverSet: return saved(nil)
        case .cantTell: stop(key)
        }
    }

    /// Ends the app at once. Not `fatalError`: the crash handler would save a report. `_exit` runs no exit handlers,
    /// so the app saves nothing on its way out.
    private static func stop(_ key: String) -> Never {
        let message = "Inkstead was started with -\(key), and its saved settings could not be read. "
            + "Nothing was changed. Start Inkstead normally, without that argument."
        Logger(subsystem: "org.inkstead.app", category: "settings").fault("\(message, privacy: .public)")
        FileHandle.standardError.write(Data((message + "\n").utf8))
        _exit(EXIT_FAILURE)
    }

    #if DEBUG
    /// The unit tests' source, for every read; they set it back to nil.
    nonisolated(unsafe) static var testSource: Source?
    #endif

    private static func activeSource(for defaults: UserDefaults) -> Source? {
        #if DEBUG
        if let testSource { return testSource }
        #endif
        return defaults === UserDefaults.standard ? Source.app : nil
    }
}
