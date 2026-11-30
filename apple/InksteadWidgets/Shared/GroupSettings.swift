// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Compiled into the app, the widgets and the share extension, which share an app group.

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

        static func group(_ name: String) -> Source {
            Source(takesArguments: takesArgumentsInThisBuild, arguments: {
                UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            }, saved: {
                UserDefaults(suiteName: name)?.persistentDomain(forName: name)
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

    enum Value {
        case value(Any)
        case nothing
        /// An argument, and nothing saved could be read. Something may wait there, so leave it alone.
        case cantTell
    }

    static func read(_ key: String, from defaults: UserDefaults, source: Source) -> Value {
        guard !source.takesArguments, source.arguments()[key] != nil else {
            return defaults.object(forKey: key).map(Value.value) ?? .nothing
        }
        guard let saved = source.saved(), !saved.isEmpty else { return .cantTell }
        return saved[key].map(Value.value) ?? .nothing
    }
}
