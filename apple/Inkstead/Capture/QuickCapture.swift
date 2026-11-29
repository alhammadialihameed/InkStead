// SPDX-License-Identifier: GPL-3.0-or-later

import AppIntents
import UIKit

// Quick capture in the app (ORG-14): the Shortcuts and Siri phrases for the
// "Quick note" intent (shared with the widget extension, see
// InksteadWidgets/Shared/CaptureShared.swift), and the scene setup that
// gives an external display its own window for presentations (LRN-12).

struct InksteadShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: QuickNoteIntent(),
            phrases: [
                "Quick note in \(.applicationName)",
                "New \(.applicationName) note",
            ],
            shortTitle: LocalizedStringResource("Quick note", table: "Knowledge"),
            systemImageName: "square.and.pencil"
        )
        // ORG-20: the actions for Siri and Shortcuts.
        AppShortcut(
            intent: FindNotesIntent(),
            phrases: ["Find notes in \(.applicationName)", "Search \(.applicationName)"],
            shortTitle: LocalizedStringResource("Find notes", table: "Knowledge"),
            systemImageName: "magnifyingglass"
        )
        // Siri asks which note, and finds it with the note query (titles only, never a locked or
        // encrypted one).
        AppShortcut(
            intent: OpenNoteIntent(),
            phrases: ["Open a note in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Open a note", table: "Knowledge"),
            systemImageName: "doc.text"
        )
        AppShortcut(
            intent: NewNotebookIntent(),
            phrases: ["New notebook in \(.applicationName)", "Make a notebook in \(.applicationName)"],
            shortTitle: LocalizedStringResource("New notebook", table: "Knowledge"),
            systemImageName: "book.closed"
        )
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: ["Add a task in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Add a task", table: "Knowledge"),
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: StartRecordingIntent(),
            phrases: ["Start a recording in \(.applicationName)", "Record in \(.applicationName)"],
            shortTitle: LocalizedStringResource("Start a recording", table: "Knowledge"),
            systemImageName: "mic"
        )
    }
}

/// The app delegate: an external display gets the presentation scene; every
/// other scene is SwiftUI's own.
final class InksteadAppDelegate: NSObject, UIApplicationDelegate {
    /// Flow 13: the icon's quick actions, New handwritten note and New voice note.
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        MainActor.assumeIsolated { HomeScreenActions.install() }
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if session.role == .windowExternalDisplayNonInteractive {
            let configuration = UISceneConfiguration(name: "External display", sessionRole: session.role)
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
            return configuration
        }
        // M9: a window opened from "Open in New Window" or by dragging a tab out.
        InksteadWindows.connecting(session, options: options)
        // Flow 13: launched from an icon quick action; while running, the scene delegate takes them.
        if let item = options.shortcutItem {
            MainActor.assumeIsolated { _ = HomeScreenActions.perform(item) }
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }

    /// M9: the person closed windows; their tabs are forgotten.
    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        InksteadWindows.discarded(sceneSessions)
    }
}
