// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The switches only tests, demos and debugging use: launch arguments such as `-demo.seed`, and whether the app hosts
/// the unit tests. A Release build never reads them, so nothing that starts the app can turn one on there.
/// `tools/design/check_release_hooks.py` keeps other code from reading arguments or the environment in Release.
enum TestSwitches {
    /// Whether the app was started with `argument`. Always false in Release.
    static func has(_ argument: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(argument)
        #else
        false
        #endif
    }

    /// The app only hosts the unit tests. Always false in Release.
    static var hostsUnitTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }
}
