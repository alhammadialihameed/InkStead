// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@main
struct InksteadApp: App {
    // M6: the external display scene for presentations (LRN-12).
    @UIApplicationDelegateAdaptor(InksteadAppDelegate.self) private var appDelegate

    init() {
        // Before anything is saved: the crash handling below counts each launch.
        ProtectedSettings.stopIfUnreadable()
        let launch = Perf.signposter.beginInterval("launch: app init")
        defer { Perf.signposter.endInterval("launch: app init", launch) }
        // #258: what can wait starts a few seconds after the first frame.
        MainActor.assumeIsolated { StartupGate.shared.openAfterFirstFrame() }
        // M9: crash reports and safe mode first, before the library opens (PLT-14).
        CrashCenter.shared.start()
        // ADR 0002: the device's sync keys in the Keychain, registered before any library opens.
        DeviceKeychain.register()
        Perf.startHangWatch()
        // `-perf.frames`: count hitches and the ink latency (docs/perf/measuring.md).
        MainActor.assumeIsolated { FrameClock.shared.startIfMeasuring() }
        // M6: notification actions and the background refresh for reminders (LRN-02).
        ReminderScheduler.shared.install()
        // M4: handwriting blocks in Markdown notes (MD-18).
        InkBlockSetup.register()
        // M8: scheduled backups to WebDAV (SYN-19).
        BackupScheduler.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            // `-design.gallery`: every element of InkDesign in every state, for the snapshot and UI
            // tests per device class (Phase 3).
            if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-design.gallery") {
                // `-design.gallery panels`: the Side panel and the Sidebar on a page of their own.
                let page = ProcessInfo.processInfo.arguments.dropFirst(index + 1).first
                if page == "panels" {
                    InkPanelsGallery()
                } else if let page, !page.hasPrefix("-") {
                    // `-design.gallery "Slider|Stepper"`: only those sections, for one UI test.
                    InkGallery(only: Set(page.split(separator: "|").map(String.init)))
                } else {
                    InkGallery()
                }
            } else {
                root
            }
            #else
            root
            #endif
        }
    }

    private var root: some View {
        RootView()
            // AUD-22: Writing Tools in every SwiftUI text field follow the AI switch (voice
            // notes, transcripts, cards...); UIKit text views follow it themselves.
            .aiWritingTools()
    }
}
