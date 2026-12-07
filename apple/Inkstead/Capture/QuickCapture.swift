// SPDX-License-Identifier: GPL-3.0-or-later

import AppIntents
import Observation
import SwiftUI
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
/// other scene is SwiftUI's own, with home-screen quick actions wired in (Flow 13).
final class InksteadAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        HomeQuickActions.install(on: application)
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if session.role == .windowExternalDisplayNonInteractive {
            let configuration = UISceneConfiguration(name: "External display", sessionRole: session.role)
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
            return configuration
        }
        // Flow 13: cold-launch home-screen quick action ("New handwritten note", "New voice note").
        if let shortcutItem = options.shortcutItem {
            _ = HomeQuickActions.handle(shortcutItem)
        }
        // M9: a window opened from "Open in New Window" or by dragging a tab out.
        InksteadWindows.connecting(session, options: options)
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = HomeQuickActionSceneDelegate.self
        return configuration
    }

    func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(HomeQuickActions.handle(shortcutItem))
    }

    /// M9: the person closed windows; their tabs are forgotten.
    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        InksteadWindows.discarded(sceneSessions)
    }
}

// MARK: - Quick capture: Move to a folder (Flow 13)

/// Tracks a freshly quick-captured note or photo so the user can file it into any folder right away.
@MainActor
@Observable
final class QuickCaptureFiling {
    static let shared = QuickCaptureFiling()

    var pendingEntry: LibraryEntry?
    var showsFolderPicker = false

    func offerMove(for entry: LibraryEntry, in store: LibraryStore) {
        pendingEntry = entry
        let folderName = entry.parent.isEmpty ? L10n.tr("All notes") : LibraryPath.lastComponent(entry.parent)
        store.toast = LibraryToast(
            message: KL.tr("Saved in \(folderName)"),
            actionTitle: KL.tr("Move to a folder")
        ) { [weak self] in
            self?.showsFolderPicker = true
        }
    }

    /// Recursively collects all folders in the library for the "Move to a folder" sheet.
    nonisolated static func folders(in backend: LibraryBackend, parent: String = "") -> [LibraryEntry] {
        guard let entries = try? backend.listFolder(parent, sort: SortSpec()) else { return [] }
        var result: [LibraryEntry] = []
        for entry in entries where entry.kind == .folder {
            result.append(entry)
            result.append(contentsOf: folders(in: backend, parent: entry.path))
        }
        return result
    }

    /// Moves `entry` into `folderPath` (empty string for library root) using `backend`.
    nonisolated static func move(_ entry: LibraryEntry, toFolder folderPath: String, using backend: LibraryBackend) throws -> LibraryEntry {
        guard entry.parent != folderPath else { return entry }
        return try backend.move(entry.path, to: folderPath)
    }

    @discardableResult
    func movePending(toFolder folderPath: String, in store: LibraryStore) -> LibraryEntry? {
        guard let entry = pendingEntry else { return nil }
        let moved = store.move(entry, to: folderPath)
        pendingEntry = nil
        showsFolderPicker = false
        return moved
    }
}

/// Sheet letting the user file a quick-captured note or photo into a folder right away (Flow 13).
struct QuickCaptureFolderSheet: View {
    @Bindable var filing: QuickCaptureFiling
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State private var folders: [LibraryEntry] = []

    var body: some View {
        NavigationStack {
            List {
                if let entry = filing.pendingEntry {
                    Section {
                        HStack(spacing: Tokens.Spacing.s2) {
                            Image(systemName: entry.kind == .notebook ? "book.closed" : "doc.text")
                                .foregroundStyle(colors.accent)
                            Text(verbatim: entry.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                        }
                    }

                    Section {
                        folderRow(title: L10n.tr("All notes"), path: "", current: entry.parent == "")
                        ForEach(folders, id: \.path) { folder in
                            folderRow(title: folder.path, path: folder.path, current: entry.parent == folder.path)
                        }
                    } header: {
                        Text(k: "Move to a folder")
                    }
                }
            }
            .navigationTitle(KL.tr("Move to a folder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton { dismiss() }
                }
            }
            .onAppear(perform: loadFolders)
        }
    }

    private func folderRow(title: String, path: String, current: Bool) -> some View {
        InkTapArea(inList: true) {
            _ = filing.movePending(toFolder: path, in: store)
            dismiss()
        } label: {
            HStack {
                Label(title, systemImage: "folder")
                    .foregroundStyle(colors.onSurface)
                Spacer()
                if current {
                    Image(systemName: "checkmark")
                        .foregroundStyle(colors.accent)
                }
            }
        }
        .accessibilityIdentifier("quickCapture.folder.\(path.isEmpty ? "root" : path)")
    }

    private func loadFolders() {
        guard let backend = store.backend else {
            folders = []
            return
        }
        folders = QuickCaptureFiling.folders(in: backend)
    }
}
