// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum PhoneTab: String, Hashable {
    case today, notes, study, tasks, voice

    private static let lastKey = "phone.lastTab"

    /// The tab the app opens on (Ali, 2026-11-26, "Notities, dan laatste"): Notes the first time, then the tab used
    /// last. A new or empty library opens on Notes too (see PhoneRootView), where flow 1 starts.
    static var start: PhoneTab {
        UserDefaults.standard.string(forKey: lastKey).flatMap(PhoneTab.init(rawValue:)) ?? .notes
    }

    static func remember(_ tab: PhoneTab) {
        UserDefaults.standard.set(tab.rawValue, forKey: lastKey)
    }
}

/// Where the iPhone shows a place asked for by its section: the tab that is that place, or the Notes stack.
enum PhoneSectionRoute {
    static func destination(_ section: LibrarySection) -> (tab: PhoneTab, routes: [LibraryRoute]) {
        switch section {
        case .voiceNotes: (.voice, [])
        case .study: (.study, [])
        case .tasks: (.tasks, [])
        // All notes is the top folder on the iPhone's Notes stack, as its row pushes it.
        case .allNotes: (.notes, [.folder("")])
        default: (.notes, [.section(section)])
        }
    }
}

/// iPhone shell: a tab bar with Today, Notes, Study, Tasks and Voice. The
/// Notes tab starts with the sidebar's places as a list (design/app-frame.md);
/// folders, notes and editors push over it.
struct PhoneRootView: View {
    @State private var store = LibraryStore()
    @State private var tab: PhoneTab = .start
    @State private var showsSettings = false
    @State private var settingsPage: SettingsPage?
    @State private var notesNavigator = LibraryNavigator(rootFolder: nil)

    var body: some View {
        // The toast sits inside each tab, so it stays above the tab bar.
        TabView(selection: $tab) {
            // The design's Today icon is the calendar (chrome.js TABS).
            Tab("Today", systemImage: "calendar", value: PhoneTab.today) {
                NavigationStack {
                    TodayView()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
            Tab("Notes", systemImage: LibrarySection.allNotes.systemImage, value: PhoneTab.notes) {
                NotesStack(navigator: notesNavigator) {
                    NotesHomeView()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
            Tab("Study", systemImage: LibrarySection.study.systemImage, value: PhoneTab.study) {
                NavigationStack {
                    // Settings in the same place on every tab (HIG: Tab bars).
                    StudyScreen()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
            Tab("Tasks", systemImage: LibrarySection.tasks.systemImage, value: PhoneTab.tasks) {
                NavigationStack {
                    KnowledgePlaceScreen(place: KnowledgePlace.tasks)
                        .toolbar {
                            // M6: todo.txt and calendar.txt from the Tasks tab.
                            ToolbarItem(placement: .topBarTrailing) {
                                InkMenuButton {
                                    NavigationLink { KnowledgePlaceScreen(place: KnowledgePlace.todo) } label: {
                                        KLabel("todo.txt", systemImage: "text.badge.checkmark")
                                    }
                                    NavigationLink { KnowledgePlaceScreen(place: KnowledgePlace.calendar) } label: {
                                        KLabel("calendar.txt", systemImage: "calendar")
                                    }
                                } label: {
                                    // iOS 26 draws the bar's own circle around it (HIG: Toolbars).
                                    if #available(iOS 26, *) {
                                        Image(systemName: "ellipsis")
                                    } else {
                                        Image(systemName: "ellipsis.circle")
                                    }
                                }
                                .accessibilityLabel(Text("More"))
                            }
                            settingsItem
                        }
                }
                .libraryToast(store)
            }
            Tab("Voice", systemImage: LibrarySection.voiceNotes.systemImage, value: PhoneTab.voice) {
                NavigationStack {
                    VoiceNotesScreen()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
        }
        // The system tab bar, as a tab bar (not a sidebar), on every iPhone. On the Duo's cover the system puts it
        // in a column down the trailing edge, as it does the Dock and Safari's toolbar there; that stays (Ali,
        // 2026-11-26, design/elements/tab-bar.json, iPhone Duo).
        .tabViewStyle(.tabBarOnly)
        .environment(\.horizontalSizeClass, .compact)
        // iOS 26: the glass tab bar shrinks to the chosen tab while a list scrolls down (tab-bar.json, iPhone tab bar).
        .modifier(TabBarMinimizes())
        .libraryChrome(store)
        .modifier(CollabSheetModifier(store: store))
        .onChange(of: tab) { _, new in PhoneTab.remember(new) }
        // A new or empty library opens on Notes, where flow 1 starts, whatever tab was used last.
        .task(id: store.backend == nil) {
            guard tab != .notes, let backend = store.backend else { return }
            let empty = await Task.detached(priority: .userInitiated) {
                ((try? backend.listFolder("", sort: SortSpec())) ?? []).isEmpty
            }.value
            if empty { tab = .notes }
        }
        // M6: `inkstead://tasks` shows the Tasks tab.
        .onChange(of: KnowledgeActions.shared.tasksRevision) { _, _ in tab = .tasks }
        .onChange(of: store.sectionRequest) { _, section in
            guard let section else { return }
            store.sectionRequest = nil
            // Its own tab where the iPhone has one; else on the Notes stack (A5-2: Free up space shows Trash there,
            // which this ignored before).
            let place = PhoneSectionRoute.destination(section)
            tab = place.tab
            if place.tab == .notes { notesNavigator.stack = place.routes }
        }
        .onChange(of: store.folderRequest) { _, folder in
            guard let folder else { return }
            store.folderRequest = nil
            tab = .notes
            notesNavigator.goToFolder(folder)
        }
        // UI-15: the page the first run ended with.
        .onChange(of: FirstRun.shared.requestedPage, initial: true) { _, page in
            guard let page else { return }
            FirstRun.shared.requestedPage = nil
            settingsPage = page
            showsSettings = true
        }
        .sheet(isPresented: $showsSettings, onDismiss: { settingsPage = nil }) {
            SettingsView(page: settingsPage)
                .environment(store)
                .inkThemed()
                // On a wide window (iPhone Duo open) a page sheet, as on iPad, not a
                // narrow form sheet; at compact width it is the usual sheet.
                .presentationSizing(.page)
                .pairingRequestPrompt(store, isCovering: true)
        }
    }

    private var settingsItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            InkBarButton {
                showsSettings = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .accessibilityIdentifier("settings.open")
        }
    }
}

/// The Notes tab's navigation stack, so a breadcrumb can jump back up.
private struct NotesStack<Root: View>: View {
    @Bindable var navigator: LibraryNavigator
    @ViewBuilder let root: () -> Root

    var body: some View {
        NavigationStack(path: $navigator.stack) {
            root()
                .libraryDestinations(navigator)
        }
        .environment(navigator)
    }
}

/// Today: the date and the notes, notebooks and files opened or edited
/// today (PLT-07: recent notes first; cards due and today's tasks join them
/// once Study and Tasks exist). "Nothing for today yet" only shows when
/// nothing was touched today.
struct TodayView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var items: [LibraryEntry] = []
    @State private var isLoaded = false
    @State private var activityRevision = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s8) {
                Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                // M6: today's note, quick capture, tasks and agenda.
                TodayKnowledgeView(embedded: true)
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text("Opened or edited today")
                            .font(.headline)
                            .foregroundStyle(colors.onSurface)
                            .accessibilityAddTraits(.isHeader)
                        LazyVStack(spacing: 0) {
                            ForEach(items) { entry in
                                InkTapArea { store.open(entry, from: L10n.tr("Today")) } label: { EntryRow(entry: entry) }
                                    .accessibilityIdentifier("today.item")
                                if entry.id != items.last?.id { Divider() }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Spacing.s4)
        }
        .background(colors.surface)
        .navigationTitle(Text("Today"))
        .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
            activityRevision += 1
        }
        .task(id: "\(store.revision)|\(activityRevision)") {
            guard let backend = store.backend else { return }
            let candidates = await Task.detached(priority: .userInitiated) {
                TodayItems.candidates(backend)
            }.value
            items = TodayItems.select(candidates)
            isLoaded = true
        }
    }
}

/// What Today lists: the items opened or edited today, on this device or
/// synced from another one, newest first.
enum TodayItems {
    /// How many folders and items the walk for edits looks at, so a huge
    /// library never makes Today slow.
    static let folderLimit = 200
    static let entryLimit = 5_000

    /// The core's recents plus the library's items, a bounded walk from the
    /// top. Runs off the main thread.
    static func candidates(_ backend: LibraryBackend) -> [LibraryEntry] {
        var result = (try? backend.recent(limit: 50)) ?? []
        var folders = [""]
        var visited = 0
        while !folders.isEmpty, visited < folderLimit, result.count < entryLimit {
            let folder = folders.removeFirst()
            visited += 1
            for entry in (try? backend.listFolder(folder, sort: SortSpec())) ?? [] {
                if entry.kind == .folder {
                    folders.append(entry.path)
                } else {
                    result.append(entry)
                }
            }
        }
        return result
    }

    /// The items whose last open or edit here, or whose file date (an edit
    /// synced from another device), falls on today in the device's time zone.
    static func select(_ entries: [LibraryEntry], now: Date = Date(), calendar: Calendar = .current,
                       defaults: UserDefaults = .standard) -> [LibraryEntry] {
        var seen = Set<String>()
        var timed: [(entry: LibraryEntry, time: Date)] = []
        for entry in entries where entry.kind != .folder && seen.insert(entry.path).inserted {
            let time = max(RecentActivity.date(for: entry, defaults: defaults), entry.modified)
            if calendar.isDate(time, inSameDayAs: now) {
                timed.append((entry, time))
            }
        }
        return timed.sorted { $0.time > $1.time }.map(\.entry)
    }
}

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
    /// Nothing in the library yet: the ways in show first (flow 1, empty library on iPhone).
    @State private var isEmptyLibrary = false

    var body: some View {
        List {
            if isEmptyLibrary {
                Section {
                    emptyLibrary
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
            let top = await Task.detached(priority: .utility) {
                (try? backend.listFolder("", sort: SortSpec())) ?? []
            }.value
            folders = top.filter { $0.kind == .folder }
            isEmptyLibrary = top.isEmpty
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

    /// Flow 1 `library-phone-empty`: the empty library's ways in (New notebook, Quick note, Record, Import) and Get
    /// started, as All notes shows them on iPad, above the places.
    private var emptyLibrary: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibraryStart(
                onNotebook: {
                    GetStarted.markWrote()
                    if let entry = store.createNotebook(in: "") { store.open(entry, from: L10n.tr("Notes")) }
                },
                onQuickNote: {
                    GetStarted.markWrote()
                    KnowledgeActions.shared.request = .capture(kind: KnowledgeSettings.shared.captureKind, via: "app")
                },
                onRecord: {
                    // A recording starts in a new voice note.
                    VoiceNotesRequest.recordOnOpen = true
                    store.sectionRequest = .voiceNotes
                },
                onImport: { store.openImport(into: "") },
                onSync: { FirstRun.shared.requestedPage = .sync }
            )
        }
        .padding(.vertical, Tokens.Spacing.s2)
        .listRowBackground(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notes.start")
    }

    private func row(_ section: LibrarySection) -> some View {
        NavigationLink(value: LibraryRoute.section(section)) {
            Label(section.title, systemImage: section.systemImage)
        }
        .accessibilityIdentifier("notes.\(section.rawValue)")
    }
}

#Preview {
    PhoneRootView()
        .inkThemed()
}

/// The system's minimize on scroll, where there is one (iOS 26). With Reduce Transparency on (Inkstead's own On,
/// or iOS's while the app's is System) the tab bar is the solid raised surface instead of glass.
private struct TabBarMinimizes: ViewModifier {
    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff

    private var solid: Bool {
        InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
    }

    func body(content: Content) -> some View {
        let minimizing: AnyView = {
            if #available(iOS 26, *) { return AnyView(content.tabBarMinimizeBehavior(.onScrollDown)) }
            return AnyView(content)
        }()
        if solid {
            minimizing
                .toolbarBackground(colors.surfaceRaised, for: .tabBar)
                .toolbarBackgroundVisibility(.visible, for: .tabBar)
        } else {
            minimizing
        }
    }
}
