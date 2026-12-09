// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// For UI tests (`-demo.joinRequest`): a device that asks to join, so the waiting row under Devices and the question
/// sheet can be reached without a second device. Answering it ends it; nothing goes to the core. Debug builds only.
@MainActor
enum DemoJoinRequest {
    private static var answered = false

    static var request: PairingRequestInfo? {
        #if DEBUG
        guard !answered, ProcessInfo.processInfo.arguments.contains("-demo.joinRequest") else { return nil }
        return PairingRequestInfo(id: "demo-join-request", deviceName: "Lab iPhone", platform: "ios", confirmCode: "482915")
        #else
        return nil
        #endif
    }

    /// True when the request was the demo's: it is answered here, not by the core.
    static func answer() -> Bool {
        guard request != nil else { return false }
        answered = true
        return true
    }
}
