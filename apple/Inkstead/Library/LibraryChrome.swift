// SPDX-License-Identifier: GPL-3.0-or-later

import QuickLook
import SwiftUI

/// What every shell (iPad and iPhone) puts around the library: the open
/// items full screen over it as tabs (M9), Quick Look for other files, the quick switcher,
/// errors, a device asking to be added, and a reindex when the app comes back. The toast is placed by each
/// shell and editor, above their bottom bars.
private struct LibraryChrome: ViewModifier {
    @Bindable var store: LibraryStore

    @Environment(\.scenePhase) private var scenePhase
    /// What the quick switcher chose; opened once its sheet is gone, since
    /// a full screen editor can't be presented while the sheet dismisses.
    @State private var switcherChoice: LibraryEntry?

    /// The tabs of this device (M9).
    @State private var workspace = WorkspaceModel()
    @State private var restoredWorkspace = false

    private var showsWorkspace: Binding<Bool> {
        Binding(
            get: {
                if case .file = store.presented { return false }
                return store.presented != nil
            },
            set: { if !$0 { store.closePresented() } }
        )
    }

    /// Brings back the tabs saved when the app last ran, on their front tab.
    private func restoreWorkspace(loaded: Bool) {
        guard loaded else {
            restoredWorkspace = false
            workspace = WorkspaceModel()
            return
        }
        guard !restoredWorkspace, let backend = store.backend else { return }
        restoredWorkspace = true
        workspace.restore(from: backend) { path in
            (try? backend.item(path)).flatMap(PresentedItem.init(entry:))
        }
        if let tab = workspace.active {
            store.open(path: tab.path, pageID: tab.page)
        }
    }

    /// A tab shows a locked notebook (PAG-25).
    private var lockedTabOpen: Bool {
        let locked = store.encryption.lockedNotebooks
        return store.presented != nil && workspace.tabs.contains { locked.contains($0.path) }
    }

    private var fileURL: Binding<URL?> {
        Binding(
            get: {
                if case .file(let url) = store.presented { return url }
                return nil
            },
            set: { if $0 == nil { store.presented = nil } }
        )
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { LibraryMiniPlayer(store: store) }
            .studyTimerOverlay()
            .task(id: store.backend == nil) { StudyTimer.shared.attach(store.backend) }
            .onChange(of: store.studyRevision) { _, _ in StudyTimer.shared.refresh() }
            .handoffBanner(store)
            .environment(store)
            .task {
                store.load()
                AppLockController.shared.store = store
                BackupScheduler.shared.store = store
                BackupScheduler.shared.runIfDue()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.reindex()
                    BackupScheduler.shared.runIfDue()
                }
                // Auto-lock for encrypted notes (SYN-23).
                store.lockEncryptionIfIdle(inBackground: phase == .background)
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    store.lockEncryptionIfIdle(inBackground: false)
                }
            }
            .encryptionPrompts(store)
            .looksSheets(store)
            // M9: the open items as tabs, side by side and floating.
            .fullScreenCover(isPresented: showsWorkspace, onDismiss: { store.changed(); FocusMode.shared.isActive = false }) {
                WorkspaceScreen(workspace: workspace, onLibrary: store.closePresented, onEmpty: store.closePresented)
                    .environment(store)
                    .studyTimerOverlay()
                    .inkThemed()
                    .pairingRequestPrompt(store, isCovering: true)
            }
            .onChange(of: store.presented) { _, item in
                guard let item, item.id != workspace.active?.item.id else { return }
                if case .file = item { return }
                workspace.backend = store.backend
                var line: Int?
                if case .note(_, let at) = item { line = at }
                workspace.open(
                    item, path: store.presentedPath ?? "", page: store.requestedPageID, line: line,
                    origin: store.presentedOrigin, searchBoxes: store.requestedSearchBoxes
                )
            }
            .onChange(of: store.isLoaded, initial: true) { _, loaded in
                restoreWorkspace(loaded: loaded)
            }
            // M9: the app switcher shows a blank screen while a locked notebook is open.
            .onChange(of: lockedTabOpen, initial: true) { _, open in
                AppLockController.shared.lockedNotebookOpen = open
            }
            .onChange(of: store.lastMove) { _, move in
                if let move { workspace.moved(from: move.from, to: move.to) }
            }
            .overlay(alignment: .bottomTrailing) {
                if store.presented == nil, let tab = workspace.active {
                    WorkspaceTabsPill(count: workspace.tabs.count) {
                        store.open(path: tab.path, pageID: tab.page)
                    }
                    .padding(Tokens.Spacing.s4)
                    .padding(.bottom, UIDevice.current.userInterfaceIdiom == .phone ? Tokens.Spacing.s12 : 0)
                }
            }
            .quickLookPreview(fileURL)
            .sheet(isPresented: $store.showsQuickSwitcher, onDismiss: {
                if let entry = switcherChoice {
                    switcherChoice = nil
                    store.open(entry)
                }
            }) {
                QuickSwitcher { switcherChoice = $0 }
                    .environment(store)
                    .inkThemed()
            }
            .pairingRequestPrompt(store)
            .knowledgeChrome(store)
            .alert(
                Text("Something went wrong"),
                isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(verbatim: store.errorMessage ?? "")
            }
            .alert(
                Text(verbatim: NotebookImportL10n.tr("Notebook imported")),
                isPresented: Binding(
                    get: { store.notebookImportSummary != nil && store.errorMessage == nil },
                    set: { if !$0 { store.notebookImportSummary = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(verbatim: store.notebookImportSummary ?? "")
            }
    }
}

extension View {
    func libraryChrome(_ store: LibraryStore) -> some View {
        modifier(LibraryChrome(store: store))
    }
}
