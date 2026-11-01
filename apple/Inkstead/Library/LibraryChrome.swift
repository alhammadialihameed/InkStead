// SPDX-License-Identifier: GPL-3.0-or-later

import QuickLook
import SwiftUI

/// What every shell (iPad and iPhone) puts around the library: the editors
/// full screen over it, Quick Look for other files, the quick switcher,
/// errors, a device asking to be added, and a reindex when the app comes back. The toast is placed by each
/// shell and editor, above their bottom bars.
private struct LibraryChrome: ViewModifier {
    @Bindable var store: LibraryStore

    @Environment(\.scenePhase) private var scenePhase
    /// What the quick switcher chose; opened once its sheet is gone, since
    /// a full screen editor can't be presented while the sheet dismisses.
    @State private var switcherChoice: LibraryEntry?

    private var editorItem: Binding<PresentedItem?> {
        Binding(
            get: {
                if case .file = store.presented { return nil }
                return store.presented
            },
            set: { store.presented = $0 }
        )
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
            .handoffBanner(store)
            .environment(store)
            .task {
                store.load()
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
            .fullScreenCover(item: editorItem, onDismiss: { store.changed() }) { item in
                Group {
                    switch item {
                    case .note(let path, let line):
                        MarkdownEditorScreen(path: path, line: line, origin: store.presentedOrigin) { store.closePresented() }
                    case .notebook(let notebook):
                        if let backend = store.backend {
                            NotebookEditorScreen(
                                notebook: notebook, library: backend, origin: store.presentedOrigin,
                                startPageID: store.requestedPageID, searchBoxes: store.requestedSearchBoxes
                            ) {
                                store.closePresented()
                            }
                            .libraryToast(store)
                        }
                    case .document(let path):
                        if let backend = store.backend {
                            DocumentReaderScreen(
                                path: path, library: backend, origin: store.presentedOrigin,
                                startPosition: store.requestedPageID
                            ) {
                                store.closePresented()
                            }
                            .libraryToast(store)
                        }
                    case .knowledge(let path):
                        KnowledgeFileScreen(path: path) { store.closePresented() }
                            .libraryToast(store)
                    case .file:
                        EmptyView()
                    }
                }
                .environment(store)
                .inkThemed()
                .pairingRequestPrompt(store, isCovering: true)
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
