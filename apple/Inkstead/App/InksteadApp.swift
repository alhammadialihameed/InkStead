// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@main
struct InksteadApp: App {
    init() {
        Perf.startHangWatch()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
