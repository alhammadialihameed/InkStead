// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The phone's first Notes screen: the sidebar places that are not tabs (Recent, Pinned, All notes, Tags), the
/// top-level folders, and Trash with the library switcher at the end.
struct NotesHomeView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(LibraryNavigator.self) private var navigator
    @Environment(\.inkColors) private var colors
    @State private var folders: [LibraryEntry] = []
    @State private var loadedKey: LumenReadKey?
    /// Lumen: how many notes All notes lists, for the count beside its row.
    @State private var allNotesCount: Int?
    @State private var pinnedCount: Int?
    /// The Synced row's details as a sheet (flow 7, status-phone).
    @State private var showsSyncDetails = false
    /// What the details asked for, done once their sheet is gone.
    @State private var afterSyncDetails: (() -> Void)?
    @State private var showsAddDevice = false
    /// Lumen (LumenFlags.library, off by default): the places on coloured tiles on the grouped canvas.
    @State private var flags = LumenFlags.shared

    private var lumen: Bool { flags.shell || flags.library }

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
                if flags.shell {
                    LumenHomeStatus {
                        if store.syncInfo.isEnabled { showsSyncDetails = true }
                        else { navigator.push(.syncSettings) }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } else if store.syncInfo.isEnabled {
                    InkTapArea(inList: true, action: { showsSyncDetails = true }) {
                        SyncStatusRow()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityHint(Text("Shows sync details and your devices"))
                } else {
                    NavigationLink(value: LibraryRoute.syncSettings) { SyncStatusRow() }
                }
            }
            Section {
                if flags.shell {
                    InkTapArea(inList: true, action: { store.sectionRequest = .search }) {
                        HStack {
                            label(.search)
                            Spacer()
                            // The list draws its own chevrons in tertiary label; a button label's .tertiary resolves
                            // against the tint and came out dark beside them.
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color(uiColor: .tertiaryLabel))
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("notes.search")
                }
                row(.recent)
                // M9: pinned notes, notebooks, files and folders.
                row(.pinned, count: pinnedCount)
                NavigationLink(value: LibraryRoute.folder("")) {
                    label(.allNotes, count: allNotesCount)
                }
                .accessibilityIdentifier("notes.allNotes")
                if !flags.shell { additionalPlaces }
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
                                if lumen {
                                    Spacer(minLength: Tokens.Spacing.s2)
                                    count(folder.childCount)
                                }
                            }
                        } icon: {
                            if flags.shell {
                                LumenFolderGlyph(entry: folder)
                            } else {
                                FolderGlyph(entry: folder, fallback: .accentColor)
                            }
                        }
                    }
                    .contextMenu { LooksMenuItems(entry: folder) }
                    .accessibilityIdentifier("notes.folder")
                }
            } header: {
                if flags.shell {
                    Text("Folders").font(.footnote.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
                } else {
                    Text("Folders")
                }
            }
            // Decision 2 (2026-11-26): Trash and My library as one small group at the end; My library is the
            // library switcher's menu (decision 10), as the iPad sidebar's top row.
            Section {
                if flags.shell {
                    InkTapArea(inList: true, action: { store.showsQuickSwitcher = true }) {
                        Label {
                            Text("Quick switcher")
                        } icon: {
                            LumenSettingsTile("rectangle.stack", hue: .slate)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("library.quickSwitcher")
                    additionalPlaces
                }
                row(.trash)
                SidebarCollabBlock()
            } header: {
                if flags.shell {
                    Text("More").font(.footnote.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
                }
            }
        }
        .modifier(NotesHomeRows(lumen: flags.shell))
        .scrollContentBackground(.hidden)
        .background(lumen ? colors.surfaceGrouped : colors.surface)
        .navigationTitle(Text("Notes"))
        .toolbar {
            // Search in the bar, not a row two levels down (HIG: Search fields; flow 1 `library-phone`). Under the
            // Lumen shell Search is a tab of its own, so the bar doesn't repeat it.
            if !flags.shell {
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
        }
        .task(id: LumenReadKey(store)) {
            let key = LumenReadKey(store)
            // TabView restarts this task on every return to Notes. Reuse
            // completed reads only for the same unlocked library revision.
            if lumen, key == loadedKey { return }
            if loadedKey?.access != key.access {
                folders = []
                pinnedCount = nil
                allNotesCount = nil
            }
            // A cancelled refresh may already have published new folders.
            loadedKey = nil
            guard !key.access.locked, let backend = store.backend else { return }
            let entries = await Task.detached(priority: .utility) {
                try? backend.listFolder("", sort: SortSpec()).filter { $0.kind == .folder }
            }.value
            guard !Task.isCancelled, key == LumenReadKey(store) else { return }
            folders = entries ?? []
            // Lumen: All notes' count, as the sidebar counts it (bounded, off the main thread).
            if lumen {
                let counts = await Task.detached(priority: .utility) {
                    (AllNotes.count(backend), try? backend.pinnedItems().count)
                }.value
                guard !Task.isCancelled, key == LumenReadKey(store) else { return }
                allNotesCount = counts.0
                pinnedCount = flags.shell ? counts.1.flatMap { $0 > 0 ? $0 : nil } : nil
                if entries != nil, counts.1 != nil { loadedKey = key }
            }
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

    @ViewBuilder
    private var additionalPlaces: some View {
        if flags.showsExtraPlaces { row(.tags) }
        if LumenKnowledge.isOn {
            NavigationLink {
                LumenKnowledgePlaceView()
            } label: {
                if flags.shell {
                    Label {
                        Text(verbatim: LumenKnowledgeStrings.tr("Knowledge"))
                    } icon: {
                        LumenSettingsTile("point.3.connected.trianglepath.dotted", hue: .purple)
                    }
                } else {
                    Label(LumenKnowledgeStrings.tr("Knowledge"), systemImage: "point.3.connected.trianglepath.dotted")
                }
            }
            .accessibilityIdentifier("notes.knowledge")
        }
    }

    private func hue(_ section: LibrarySection) -> LumenTileHue {
        switch section {
        case .recent: .slate
        case .pinned: .orange
        case .allNotes: .blue
        case .tags: .teal
        default: .gray
        }
    }

    private func row(_ section: LibrarySection, count: Int? = nil) -> some View {
        NavigationLink(value: LibraryRoute.section(section)) {
            label(section, count: count)
        }
        .accessibilityIdentifier("notes.\(section.rawValue)")
    }

    /// A row's count at its trailing end, muted (Lumen).
    private func count(_ value: Int) -> some View {
        // In the app's own digits ("٢٣" in Arabic), as the other counts.
        Text(verbatim: L10n.number(value))
            .font(flags.shell ? .subheadline.weight(.medium).monospacedDigit() : .body.monospacedDigit())
            .foregroundStyle(colors.onSurfaceMuted)
    }

    /// A place's name and symbol: on its coloured tile with Lumen, the plain symbol otherwise; with its count where
    /// one is known.
    @ViewBuilder
    private func label(_ section: LibrarySection, count value: Int? = nil) -> some View {
        if lumen {
            Label {
                HStack {
                    Text(section.title)
                    if let value {
                        Spacer(minLength: Tokens.Spacing.s2)
                        count(value)
                    }
                }
            } icon: {
                if flags.shell {
                    LumenSettingsTile(section == .allNotes ? "doc.text" : section.systemImage, hue: hue(section))
                } else {
                    LumenPlaceIcon(systemImage: section.systemImage, fill: LumenPlaceIcon.fill(for: section))
                }
            }
        } else {
            Label(section.title, systemImage: section.systemImage)
        }
    }
}

private struct NotesHomeRows: ViewModifier {
    let lumen: Bool
    @ScaledMetric(relativeTo: .body) private var labelSize: CGFloat = 15.5

    func body(content: Content) -> some View {
        if lumen {
            content
                .font(.system(size: labelSize, weight: .medium))
                .environment(\.defaultMinListRowHeight, 52)
                .listSectionSpacing(14)
        } else {
            content
        }
    }
}
