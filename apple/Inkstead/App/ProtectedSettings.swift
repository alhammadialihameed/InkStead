// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Reads the settings a launch argument must never change: the app lock, crash reports, where notes and backups go,
/// and the others listed in `tools/design/check_release_hooks.py`.
///
/// UserDefaults answers from launch arguments before saved values. Without an argument for the key, a setting is read
/// exactly as before. With one, a release build ignores it and reads what the app saved itself. Debug builds take the
/// argument (the UI tests turn the app lock on with one). Only the standard defaults are protected; the unit tests
/// pass their own. Nothing is written here.
enum ProtectedSettings {
    /// Where the answer comes from; the tests pass their own.
    struct Source {
        var takesArguments: Bool
        var argument: (String) -> Any?
        var saved: (String) -> Any?

        static var app: Source {
            Source(takesArguments: takesArgumentsInThisBuild, argument: { key in
                UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)[key]
            }, saved: { key in
                // Only reached with an argument for `key`. A shipped app always has a bundle id; without one the
                // saved value can't be found, and neither the argument nor "off" may stand in for it.
                guard let domain = Bundle.main.bundleIdentifier else {
                    fatalError("No bundle id, so the saved value of \(key) can't be read")
                }
                return UserDefaults.standard.persistentDomain(forName: domain)?[key]
            })
        }

        private static var takesArgumentsInThisBuild: Bool {
            #if DEBUG
            true
            #else
            false
            #endif
        }
    }

    #if DEBUG
    /// The unit tests' source, for every read; they set it back to nil.
    nonisolated(unsafe) static var testSource: Source?
    #endif

    static func string(_ key: String, in defaults: UserDefaults = .standard) -> String? {
        read(key, defaults, asBefore: { defaults.string(forKey: key) }, saved: { $0 as? String })
    }

    static func data(_ key: String, in defaults: UserDefaults = .standard) -> Data? {
        read(key, defaults, asBefore: { defaults.data(forKey: key) }, saved: { $0 as? Data })
    }

    static func flag(_ key: String, default fallback: Bool, in defaults: UserDefaults = .standard) -> Bool {
        read(key, defaults, asBefore: { defaults.flag(key, default: fallback) }, saved: { $0 as? Bool ?? fallback })
    }

    private static func read<T>(
        _ key: String, _ defaults: UserDefaults, asBefore: () -> T, saved: (Any?) -> T
    ) -> T {
        guard let source = activeSource(for: defaults), !source.takesArguments, source.argument(key) != nil else {
            return asBefore()
        }
        return saved(source.saved(key))
    }

    private static func activeSource(for defaults: UserDefaults) -> Source? {
        #if DEBUG
        if let testSource { return testSource }
        #endif
        return defaults === UserDefaults.standard ? Source.app : nil
    }
}
