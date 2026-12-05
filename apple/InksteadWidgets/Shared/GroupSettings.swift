// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Compiled into the app, the widgets and the share extension, which share an app group.

enum SettingsArguments {
    static func keys(
        parsed: [String: Any], raw: [String], matching: (String) -> Bool
    ) -> Set<String> {
        var keys = Set(parsed.keys)
        // Foundation can drop a value it can't parse as a property list. The explicit key still counts.
        for argument in raw.dropFirst() where argument.first == "-" {
            let key = String(argument.dropFirst())
            if matching(key) { keys.insert(key) }
        }
        return keys
    }
}

/// Reads what the app and its extensions leave for each other in the app group. UserDefaults answers from launch
/// arguments before saved values, for the group too. Without an argument for the key it reads as before. With one, a
/// release build ignores it and reads only what was really saved. It never writes.
enum GroupSettings {
    /// Where the answer comes from; the tests pass their own.
    struct Source {
        var takesArguments: Bool
        /// Every launch argument that UserDefaults reads as a setting.
        var arguments: () -> [String: Any]
        /// Everything saved in the group; nil when it can't be read.
        var saved: () -> [String: Any]?
        var processArguments: [String] = []

        static func group(_ name: String) -> Source {
            Source(takesArguments: takesArgumentsInThisBuild, arguments: {
                UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            }, saved: {
                UserDefaults(suiteName: name)?.persistentDomain(forName: name)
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

    enum Value {
        case value(Any)
        case nothing
        /// An argument, and nothing saved could be read. Something may wait there, so leave it alone.
        case cantTell
    }

    static func read(_ key: String, from defaults: UserDefaults, source: Source) -> Value {
        guard !source.takesArguments,
              SettingsArguments.keys(parsed: source.arguments(), raw: source.processArguments, matching: { $0 == key })
                  .contains(key) else {
            return defaults.object(forKey: key).map(Value.value) ?? .nothing
        }
        guard let saved = source.saved(), !saved.isEmpty else { return .cantTell }
        return saved[key].map(Value.value) ?? .nothing
    }
}
