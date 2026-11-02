// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@main
struct InksteadApp: App {
    // M6: the external display scene for presentations (LRN-12).
    @UIApplicationDelegateAdaptor(InksteadAppDelegate.self) private var appDelegate

    init() {
        Perf.startHangWatch()
        // M6: notification actions and the background refresh for reminders (LRN-02).
        ReminderScheduler.shared.install()
        // M4: handwriting blocks in Markdown notes (MD-18).
        InkBlockSetup.register()
        // M8: scheduled backups to WebDAV (SYN-19).
        BackupScheduler.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
