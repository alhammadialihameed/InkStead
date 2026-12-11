// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The phone's first Notes screen: the sidebar places that are not tabs (Recent, Pinned, All notes, Tags), the
/// top-level folders, and Trash with the library switcher at the end.
struct NotesHomeView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(LibraryNavigator.self) private var navigator
    @Environment(\.inkColors) private var colors
    @State private var folders: [LibraryEntry] = []
    /// The Synced row's details as a sheet (flow 7, status-phone).
    @State private var showsSyncDetails = false
    /// What the details asked for, done once their sheet is gone.
    @State private var afterSyncDetails: (() -> Void)?
    @State private var showsAddDevice = false

    var body: some View {
        List {
            if let run = store.importRun, !run.isFinished {
                Section {
                    ImportProgressBanner(run: run, identifierPrefix: "notes.importing") {
                        store.reopenImportProgress()
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            Section {
                if store.syncInfo.isEnabled {
                    // With sync on, the row opens the details as a sheet (state, ways, devices,
                    // Add device and Sync settings), as the sidebar card does on iPad.
                    InkTapArea(inList: true, action: { showsSyncDetails = true }) {
                        SyncStatusRow()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityHint(Text("Shows sync details and your devices"))
                } else {
                    NavigationLink(value: LibraryRoute.syncSettings) {
                        SyncStatusRow()
                    }
                }
            }
            Section {
                row(.recent)
                // M9: pinned notes, notebooks, files and folders.
                row(.pinned)
                NavigationLink(value: LibraryRoute.folder("")) {
                    Label(LibrarySection.allNotes.title, systemImage: LibrarySection.allNotes.systemImage)
                }
                .accessibilityIdentifier("notes.allNotes")
                row(.tags)
            }
            Section {
                if folders.isEmpty {
                    Text("No folders yet")
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                ForEach(folders) { folder in
                    NavigationLink(value: LibraryRoute.folder(folder.path)) {
                        Label {
                            HStack(spacing: Tokens.Spacing.s1) {
                                Text(verbatim: folder.name)
                                if folder.pinned {
                                    Image(systemName: "pin.fill")
                                        .font(.caption)
                                        .foregroundStyle(colors.accent)
                                        .accessibilityLabel(Text(verbatim: LK.tr("Pinned")))
                                }
                            }
                        } icon: {
                            // M9: the folder's color and symbol.
                            FolderGlyph(entry: folder, fallback: .accentColor)
                        }
                    }
                    .contextMenu { LooksMenuItems(entry: folder) }
                    .accessibilityIdentifier("notes.folder")
                }
            } header: {
                Text("Folders")
            }
            // Decision 2 (2026-11-26): Trash and My library as one small group at the end; My library is the
            // library switcher's menu (decision 10), as the iPad sidebar's top row.
            Section {
                row(.trash)
                SidebarCollabBlock()
            }
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle(Text("Notes"))
        .toolbar {
            // Search in the bar, not a row two levels down (HIG: Search fields; flow 1 `library-phone`).
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: LibraryRoute.section(.search)) {
                    Label(LibrarySection.search.title, systemImage: LibrarySection.search.systemImage)
                }
                .accessibilityIdentifier("notes.search")
            }
            ToolbarItem(placement: .topBarLeading) {
                InkBarButton {
                    store.showsQuickSwitcher = true
                } label: {
                    Label("Quick switcher", systemImage: "rectangle.stack")
                }
                .accessibilityIdentifier("library.quickSwitcher")
            }
        }
        .task(id: store.revision) {
            guard let backend = store.backend else { return }
            folders = await Task.detached(priority: .utility) {
                ((try? backend.listFolder("", sort: SortSpec())) ?? []).filter { $0.kind == .folder }
            }.value
        }
        .sheet(isPresented: $showsSyncDetails, onDismiss: {
            afterSyncDetails?()
            afterSyncDetails = nil
        }) {
            SyncDetailsView(
                onAddDevice: {
                    afterSyncDetails = { showsAddDevice = true }
                    showsSyncDetails = false
                },
                onSettings: {
                    afterSyncDetails = { navigator.push(.syncSettings) }
                    showsSyncDetails = false
                },
                isSheet: true
            )
            .environment(store)
            .inkThemed()
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showsAddDevice) {
            AddDeviceView()
                .environment(store)
                .inkThemed()
        }
    }

    private func row(_ section: LibrarySection) -> some View {
        NavigationLink(value: LibraryRoute.section(section)) {
            Label(section.title, systemImage: section.systemImage)
        }
        .accessibilityIdentifier("notes.\(section.rawValue)")
    }
}
