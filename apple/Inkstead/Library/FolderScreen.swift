// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// How a folder is shown: grid or list, and its sort (ORG-04). Remembered
/// per folder in app-local settings.
struct FolderViewOptions: Codable, Equatable {
    enum Layout: String, Codable {
        case grid, list
    }

    var layout: Layout = .grid
    /// Flow 1: "Date edited", newest first, until a folder gets its own order.
    var sort = SortSpec(key: .modified, ascending: false, foldersFirst: true)

    private static func key(_ path: String) -> String { "library.view." + path }

    static func load(for path: String, defaults: UserDefaults = .standard) -> FolderViewOptions {
        guard let data = defaults.data(forKey: key(path)),
              let options = try? JSONDecoder().decode(FolderViewOptions.self, from: data) else {
            return FolderViewOptions()
        }
        return options
    }

    func save(for path: String, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.key(path))
        }
    }
}

extension SortKey {
    /// The order's name on the sort button over the items: the same word as in its menu ("Date edited", flow 1).
    var headingTitle: LocalizedStringKey { title }

    var title: LocalizedStringKey {
        switch self {
        case .name: "Name"
        case .modified: "Date edited"
        case .created: "Date created"
        case .size: "Size"
        case .kind: "Kind"
        }
    }

    /// The direction in the field's own words (flow 1 `sort-menu`): the first is the descending one for dates and
    /// sizes ("Newest first"), the ascending one for words ("A to Z").
    var directions: [SortDirection] {
        switch self {
        case .name, .kind: [SortDirection(ascending: true, title: "A to Z"), SortDirection(ascending: false, title: "Z to A")]
        case .modified, .created:
            [SortDirection(ascending: false, title: "Newest first"), SortDirection(ascending: true, title: "Oldest first")]
        case .size: [SortDirection(ascending: false, title: "Largest first"), SortDirection(ascending: true, title: "Smallest first")]
        }
    }
}

/// One direction of a sort, in the sort menu.
struct SortDirection: Identifiable {
    let ascending: Bool
    let title: LocalizedStringKey
    var id: Bool { ascending }
}

/// The file types Import accepts in M2: Markdown, plain text and images.
enum ImportTypes {
    static var all: [UTType] {
        var types: [UTType] = [.plainText, .text, .image, .zip]
        if let age = UTType(filenameExtension: "age") { types.append(age) }
        if let markdown = UTType("net.daringfireball.markdown") { types.insert(markdown, at: 0) }
        types.append(contentsOf: DocumentFileTypes.importable)
        types.append(contentsOf: NotebookFileTypes.pickerTypes)
        return types
    }
}

/// One folder of the library: breadcrumb, grid or list, sort, the New menu,
/// Import, and the item actions (UI-01, ORG-03, ORG-04).
struct FolderScreen: View {
    private var controlContrast = LumenControlContrast()
    let path: String

    @Environment(LibraryStore.self) private var store
    @Environment(LibraryNavigator.self) private var navigator
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Read here: inside the toolbar the text size is capped.
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var items: [LibraryEntry] = []
    @State private var lockedBooks: [LibraryEntry] = []
    @State private var folderCounts: [String: Int] = [:]
    @State private var rootFolders: [LibraryEntry] = []
    @State private var loadedAccess: LumenAccess?
    private var privacy: LumenLibraryPrivacy { LumenLibraryPrivacy(store.encryption) }
    private var protectedFolder: Bool { isLumen && privacy.hides(path) }
    @State private var recents: [LibraryEntry] = []
    /// All notes: whether the library has folders, so an All notes without notes says so instead of showing the
    /// empty library.
    @State private var hasFolders = false
    /// M8: shared items shown in this folder (mounts).
    @State private var mounts: [CollabMount] = []
    /// When each recent item was opened or edited here, read with the list
    /// so a tile is redrawn when its time changes.
    /// Bumped when this device opens or edits an item, to reload Recent.
    @State private var recentActivity = 0
    @State private var options = FolderViewOptions()
    @State private var isLoaded = false
    @State private var renaming: LibraryEntry?
    @State private var renameText = ""
    /// A rename to a name already used beside it (`name-clash`): the item, the typed name and "Name (2)".
    @State private var clash: NameClash?
    /// New folder's sheet (decision 19 B).
    @State private var creatingFolder = false
    /// The folder just made, opened once its sheet is gone: a push while the sheet is still closing can be dropped
    /// on an iPad (batch 3: "Create did not open Lab").
    @State private var createdFolder: LibraryEntry?
    @State private var moving: LibraryEntry?
    @State private var movingHere = false
    @State private var importing = false
    @State private var libraryQuery = ""
    @State private var savingWebPage = false
    @State private var savedWebPage: LibraryEntry?
    @State private var dropTarget: String?
    // M5: questions about the folder or the library (AUD-17).
    @State private var asking: AISheet?
    /// AUD-22: the library's AI switches, for the "Turn on AI features" card.
    @State private var aiState = AIState()
    @State private var showsAISettings = false
    // M8: export and import (SYN-21, SYN-22).
    @State private var exchange = ExchangeController()
    /// The open picker is for a vault or archive, not for files; kept until
    /// its result arrives, after the picker clears its flags.
    @State private var pickerIsExchange = false
    /// Lumen (LumenFlags.library, off by default): the same screen in the Lumen design.
    @State private var flags = LumenFlags.shared
    /// Lumen: the kind chips' choice.
    @State private var kind: LumenKind = .all

    init(path: String) {
        self.path = path
        _options = State(initialValue: FolderViewOptions.load(for: path))
    }

    private var title: String {
        protectedFolder ? EL.tr("Locked") : (path.isEmpty ? L10n.tr("All notes") : LibraryPath.lastComponent(path))
    }

    /// The Lumen shell (LumenFlags.shell) in a regular width: the place's large title and the round New button of
    /// the board (Library, iPad). Off, or on an iPhone, the library looks as before.
    private var lumenLargeTitle: Bool { LumenFlags.shared.shell && sizeClass == .regular }

    /// Grows with the text size, so at the largest sizes a tile is wide enough
    /// for the words of its title instead of breaking one in the middle.
    @ScaledMetric(relativeTo: .subheadline) private var tileScale: CGFloat = 1

    private var columns: [GridItem] {
        if isLumen {
            // Lumen: 130 pt tiles on an iPad, 104 on an iPhone, growing with the text size as before.
            let minimum = LumenTileMetrics.width(isCompact: sizeClass == .compact) * min(max(tileScale, 1), 2.2)
            return [GridItem(.adaptive(minimum: minimum, maximum: minimum * 1.2), spacing: Tokens.Spacing.s5, alignment: .top)]
        }
        let minimum = PhoneLayout.tileMinimum(isCompact: sizeClass == .compact) * min(max(tileScale, 1), 2.2)
        return [GridItem(.adaptive(minimum: minimum, maximum: max(180, minimum)), spacing: Tokens.Spacing.s6, alignment: .top)]
    }

    private var floatingNew: Bool { isLumen && sizeClass == .compact && path.isEmpty }
    private var unlock: some View {
        InkButton(EL.tr("Unlock encrypted notes")) { store.encryptionPrompt = .unlock(then: nil) }
    }

    private var isLumen: Bool { flags.library }

    /// Lumen on an iPad: the place's own large heading, with the bar's title inline.
    /// Not under the Lumen shell, whose large title already names the place.
    private var showsPlaceHeading: Bool { isLumen && sizeClass != .compact && !lumenLargeTitle }

    /// The place's name as the bar's large title: under the Lumen shell on an iPad, and with the Lumen library on an
    /// iPhone's All notes (board iphone/Library), where an inline title next to the bar's buttons was cut off ("All
    /// notes" in Arabic).
    private var usesLargeTitle: Bool { lumenLargeTitle || (isLumen && sizeClass == .compact && path.isEmpty) }

    private var usesOverline: Bool {
        if #available(iOS 26, *) { return sizeClass == .compact && isLumen && path.isEmpty }
        return false
    }

    private var totalLine: String? {
        guard isLumen, path.isEmpty, isLoaded, loadedAccess == LumenAccess(store), loadedAccess?.locked == false else { return nil }
        return L10n.tr("\(items.count) items")
    }

    /// What the grid or list shows: everything, or with Lumen only the chosen kind (folders always).
    private func shown(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        isLumen ? entries.filter(kind.matches) : entries
    }

    var body: some View {
        // Keep the loading task mounted while the previous library's results are hidden.
        ZStack {
            if protectedFolder {
                unlock
            } else if !isLumen || (loadedAccess == LumenAccess(store) && loadedAccess?.locked == false) {
                content
            } else {
                Color.clear.accessibilityHidden(true)
            }
        }
            .background(colors.surface)
            .overlay(alignment: .bottomTrailing) {
                if floatingNew && !protectedFolder {
                    lumenNewButton.padding(Tokens.Spacing.s4)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isLumen, path.isEmpty, sizeClass == .regular {
                    InkSearchField(Text("Search notes, notebooks and files"), text: $libraryQuery,
                                   cancelLabel: Text("Cancel"), fieldIdentifier: "library.search", softFill: !controlContrast.needsEdge) {
                        store.openSearch(query: libraryQuery)
                        libraryQuery = ""
                    }
                    .padding(.horizontal, Tokens.Spacing.s2)
                    .frame(maxWidth: 480, minHeight: 52)
                    .lumenGlass(in: Capsule())
                    .padding(Tokens.Spacing.s3)
                }
            }
            .background { ExchangeHost(controller: exchange) }
            // An empty over-line until the total is known: the bar keeps one layout, so it does not open collapsed
            // when the total arrives (r2: All notes opened scrolled under its inline title).
            .modifier(FolderNavigationTitle(title: title, overline: usesOverline ? (totalLine ?? "") : nil,
                                            large: usesLargeTitle, inline: path.isEmpty || showsPlaceHeading))
            .toolbar { toolbar }
            // DOC-16: links kept while offline are saved as notes once the library shows again (each was the
            // person's own Save).
            .task(id: store.backend == nil) {
                guard path.isEmpty, let backend = store.backend else { return }
                let saved = await WebNoteSaver.savePending(backend: backend)
                if saved > 0 {
                    store.changed()
                    store.show(L10n.tr("\(saved) web pages saved as notes."))
                }
            }
            .task(id: "\(store.backend == nil)|\(store.accessRevision)|\(LumenAccess(store).locked)|\(store.revision)|\(recentActivity)|\(path)|\(options.sort.key.rawValue)|\(options.sort.ascending)|\(options.sort.foldersFirst)|\(isCovered)") {
                // Not while the open items cover the library: an edit there asks for a reload (Recent, the index), and
                // All notes walks every folder, which then landed under the editor while it brought up a sheet
                // (batch 3, iPhone: lasso, More, Math). Closing the cover reloads (its id changes, and the cover's
                // onDismiss calls `changed()`).
                guard !isCovered || !isLoaded else { return }
                await load()
            }
            .onChange(of: options) { _, new in new.save(for: path) }
            .onChange(of: importing) { _, on in
                if on { pickerIsExchange = false }
            }
            .onChange(of: exchange.picking) { _, kind in if kind != nil { pickerIsExchange = true } }
            .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
                if path.isEmpty { recentActivity += 1 }
            }
            // One picker for files, vaults and archives: SwiftUI shows only one
            // fileImporter per screen.
            .fileImporter(
                isPresented: Binding(
                    get: { importing || exchange.picking != nil },
                    set: { if !$0 { importing = false; exchange.picking = nil } }
                ),
                allowedContentTypes: exchange.picking.map(ExchangeController.contentTypes) ?? ImportTypes.all,
                allowsMultipleSelection: exchange.picking == nil
            ) { result in
                guard case .success(let urls) = result else { return }
                if pickerIsExchange, let url = urls.first {
                    exchange.picked(url, store: store)
                } else {
                    store.importDocuments(urls, into: path)
                }
            }
            .sheet(isPresented: $savingWebPage, onDismiss: {
                // Opened once the sheet is gone, like the quick switcher's choice.
                if let entry = savedWebPage {
                    savedWebPage = nil
                    store.open(entry, from: title)
                }
            }) {
                WebPageImportSheet(folder: path.isEmpty ? nil : path) { savedWebPage = $0 }
                    .environment(store)
                    .inkThemed()
            }
            .inkAlert(
                // "Rename notebook", "Rename folder"…, with the kind's example name (flow 1 `rename`).
                Text(verbatim: LibraryNaming.renameTitle(renaming?.kind ?? .notebook)),
                isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
                actions: [
                    InkAlertAction(Text("Cancel"), role: .cancel) { renaming = nil },
                    // The alert closes (and clears `renaming`) before it runs the action: take the entry now.
                    InkAlertAction(Text("Rename"), isEnabled: !renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                        [entry = renaming, typed = renameText] in
                        if let entry { rename(entry, to: typed) }
                        renaming = nil
                    },
                ],
                field: AnyView(
                    InkTextField(Text("Name"), text: $renameText, prompt: Text(verbatim: LibraryNaming.prompt(renaming?.kind ?? .notebook)))
                        .accessibilityIdentifier("rename.field")
                )
            )
            .inkAlert(
                Text(verbatim: LibraryNaming.clashTitle(clash?.typed ?? "")),
                isPresented: Binding(get: { clash != nil }, set: { if !$0 { clash = nil } }),
                message: Text(verbatim: clash.map {
                    LibraryNaming.clashMessage(kind: $0.entry.kind, place: Self.place($0.entry.parent), suggestion: $0.suggestion)
                } ?? ""),
                actions: [
                    InkAlertAction(Text(verbatim: LibraryNaming.useLabel(clash?.suggestion ?? ""))) { [clash] in
                        if let clash { store.rename(clash.entry, to: clash.suggestion) }
                    },
                    // Back to the name field with what was typed.
                    InkAlertAction(Text("Choose another name"), role: .cancel) { [clash] in
                        guard let clash else { return }
                        renameText = clash.typed
                        renaming = clash.entry
                    },
                ]
            )
            .sheet(isPresented: $creatingFolder, onDismiss: {
                if let folder = createdFolder {
                    createdFolder = nil
                    navigator.push(.folder(folder.path))
                }
            }) {
                NewFolderSheet(parent: path) { createdFolder = $0 }
                    .environment(store)
                    .inkThemed()
            }
            .sheet(isPresented: $movingHere) {
                MoveHereSheet(destination: path)
                    .environment(store)
                    .inkThemed()
            }
            .sheet(item: $moving) { entry in
                MoveSheet(entry: entry)
                    .environment(store)
                    .inkThemed()
            }
            .modifier(CanvasLibrarySheets(path: path))
            .readsAIState(libraryAI(store.backend), into: $aiState)
            .onChange(of: store.backend.map(ObjectIdentifier.init)) {
                if LumenFlags.shared.ai { aiState = libraryAI(store.backend)?.aiState ?? AIState() }
            }
            .sheet(isPresented: $showsAISettings) {
                NavigationStack {
                    AISettingsView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                InkBarButton("Done") { showsAISettings = false }
                            }
                        }
                }
                .environment(store)
                .inkThemed()
            }
            .sheet(item: $asking) { sheet in
                AISheetHost(sheet: sheet, onOpen: { passage in
                    asking = nil
                    AISourceOpener.open(passage, store: store)
                })
                .environment(store)
                .inkThemed()
            }
    }

    @ViewBuilder
    private var content: some View {
        if options.layout == .list {
            List {
                header
                    .listRowBackground(colors.surface)
                    .listRowSeparator(.hidden)
                if !items.isEmpty {
                    sectionHeading
                        .listRowBackground(colors.surface)
                        .listRowSeparator(.hidden)
                }
                if isLumen, isLoaded, !items.isEmpty, shown(items).isEmpty {
                    LumenNothingOfKind { kind = .all }
                        .listRowBackground(colors.surface)
                        .listRowSeparator(.hidden)
                }
                ForEach(shown(items)) { entry in
                    InkTapArea(inList: true) { activate(entry) } label: {
                        if isLumen {
                            LumenEntryRow(entry: entry, isDropTarget: dropTarget == entry.path)
                        } else {
                            EntryRow(entry: entry, isDropTarget: dropTarget == entry.path)
                        }
                    }
                    .listRowBackground(colors.surface)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        InkMenuItemButton(role: .destructive) { store.trash(entry) } label: {
                            Label("Move to trash", systemImage: "trash")
                        }
                    }
                    .contextMenu { menu(for: entry) }
                    .modifier(ItemActions(entry: entry, open: activate, rename: startRename, move: { moving = $0 }))
                    .onDrag { InksteadWindows.itemProvider(path: entry.path, text: true) }
                    .modifier(FolderDrop(entry: entry, dropTarget: $dropTarget, onDrop: move))
                    .accessibilityIdentifier("library.\(entry.kind.rawValue)")
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    header
                    // Flow 1 `folder`: a folder's own folders first, with the New folder tile, then its items.
                    if !isLumen, !path.isEmpty, !subfolders.isEmpty {
                        folderSection
                    }
                    if !notes.isEmpty || (path.isEmpty && !items.isEmpty) { sectionHeading }
                    if isLumen, !notes.isEmpty, shown(notes).isEmpty {
                        LumenNothingOfKind { kind = .all }
                    }
                    grid(shown(path.isEmpty ? items : notes))
                }
                .padding(.horizontal, isLumen && sizeClass == .compact ? 16 : Tokens.Spacing.s6)
                .padding(.vertical, isLumen ? 12 : Tokens.Spacing.s6)
                .padding(.bottom, floatingNew ? 60 : 0)
            }
        }
    }

    private var subfolders: [LibraryEntry] { items.filter { $0.kind == .folder } }
    private var notes: [LibraryEntry] { items.filter { $0.kind != .folder } }

    private func grid(_ entries: [LibraryEntry]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s6) {
            ForEach(entries) { entry in
                InkTapArea { activate(entry) } label: {
                    tile(entry)
                }
                .contextMenu { menu(for: entry) }
                .modifier(ItemActions(entry: entry, open: activate, rename: startRename, move: { moving = $0 }))
                .onDrag { InksteadWindows.itemProvider(path: entry.path, text: true) }
                .modifier(FolderDrop(entry: entry, dropTarget: $dropTarget, onDrop: move))
                .accessibilityIdentifier("library.\(entry.kind.rawValue)")
            }
        }
    }

    /// A grid tile: the Lumen one with the flag, the classic one otherwise.
    @ViewBuilder
    private func tile(_ entry: LibraryEntry) -> some View {
        if isLumen {
            LumenEntryTile(entry: entry, isDropTarget: dropTarget == entry.path)
        } else {
            EntryTile(entry: entry, isDropTarget: dropTarget == entry.path)
        }
    }

    private func folderShelf(_ folders: [LibraryEntry]) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            LumenSectionHeading(title: Text("Folders")) {
                InkButton("New folder", variant: .quiet) { newFolder() }
                    .accessibilityIdentifier("library.newFolderTile")
            }
            let width = LumenTileMetrics.width(isCompact: sizeClass == .compact) * (typeSize.isAccessibilitySize ? 1.6 : 1)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 12, alignment: .top)],
                      alignment: .leading, spacing: 20) {
                ForEach(folders) { entry in
                    InkTapArea { activate(entry) } label: {
                        LumenFolderTile(entry: entry, showsCount: privacy.showsCount(in: entry.path),
                                        target: dropTarget == entry.path, folderCount: folderCounts[entry.path])
                    }
                    .contextMenu { menu(for: entry) }
                    .modifier(ItemActions(entry: entry, open: activate, rename: startRename, move: { moving = $0 }))
                    .onDrag { InksteadWindows.itemProvider(path: entry.path, text: true) }
                    .modifier(FolderDrop(entry: entry, dropTarget: $dropTarget, onDrop: move))
                    .accessibilityIdentifier("library.folder")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("library.folderShelf")
        }
    }

    /// "Folders": the subfolders and a dashed New folder tile.
    private var folderSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            if isLumen {
                LumenSectionHeading(title: Text("Folders"), count: subfolders.count)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                    Text("Folders").font(.headline).foregroundStyle(colors.onSurface)
                    Text(subfolders.count, format: .number).font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s6) {
                ForEach(subfolders) { entry in
                    InkTapArea { activate(entry) } label: {
                        tile(entry)
                    }
                    .contextMenu { menu(for: entry) }
                    .modifier(ItemActions(entry: entry, open: activate, rename: startRename, move: { moving = $0 }))
                    .onDrag { InksteadWindows.itemProvider(path: entry.path, text: true) }
                    .modifier(FolderDrop(entry: entry, dropTarget: $dropTarget, onDrop: move))
                    .accessibilityIdentifier("library.\(entry.kind.rawValue)")
                }
                InkTapArea { newFolder() } label: {
                    VStack(spacing: Tokens.Spacing.s2) {
                        Image(systemName: "folder.badge.plus").font(.title2)
                        Text("New folder").font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                        .strokeBorder(colors.outlineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
                    .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
                }
                .accessibilityIdentifier("library.newFolderTile")
            }
        }
    }

    /// The ready banner, breadcrumb, index progress, the Recent strip on the library home,
    /// and the empty state.
    @ViewBuilder
    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            if showsPlaceHeading {
                LumenPlaceHeading(title: Text(verbatim: title), line: placeLine)
            } else if !usesOverline, let totalLine {
                Text(verbatim: totalLine)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("library.count")
            } else if usesOverline, let totalLine {
                // The bar draws the total over the large title but hands only the title to VoiceOver (as on Today):
                // the total is read here, first on the page, as a heading. Nothing is drawn.
                Color.clear
                    .frame(width: 1, height: 1)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(totalLine), \(title)"))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("lumen.overline")
                    .accessibilitySortPriority(1)
            }
            readyBanner
            aiCard
            // On an iPhone the back button and the title carry the path (flow 1 `folder-phone`).
            if !path.isEmpty, sizeClass != .compact {
                Breadcrumb(path: path) { navigator.goToFolder($0) }
            }
            IndexBanner()
            if path.isEmpty, !recents.isEmpty, isLumen {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    LumenSectionHeading(title: Text("Recent")) {
                        InkButton(LumenLibraryStrings.tr("Show all"), variant: .quiet) { navigator.push(.section(.recent)) }
                            .accessibilityIdentifier("library.showRecent")
                    }
                    RecentShelf(entries: recents, lumen: true) { entry in
                        InkTapArea { activate(entry) } label: { LumenRecentTile(entry: entry) }
                            .accessibilityIdentifier("library.recentItem")
                            .contextMenu { menu(for: entry) }
                    }
                }
            } else if path.isEmpty, !recents.isEmpty {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    HStack {
                        Text("Recent")
                            .font(.headline)
                            .foregroundStyle(colors.onSurface)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        InkButton("Clear Recent", variant: .quiet) {
                            RecentActivity.clear()
                            recents = []
                        }
                        .accessibilityIdentifier("library.clearRecent")
                    }
                    RecentShelf(entries: recents) { entry in
                        InkTapArea { store.open(entry, from: title) } label: { RecentTile(entry: entry) }
                    }
                }
            }
            if isLumen {
                let folders = path.isEmpty ? rootFolders : subfolders
                if !folders.isEmpty && (path.isEmpty || options.layout == .grid) { folderShelf(folders) }
                if path.isEmpty && store.encryption.isSetUp && !store.encryption.isUnlocked { unlock }
                ForEach(lockedBooks) { book in
                    InkTapArea { store.open(book, from: title) } label: {
                        Label(EL.tr("Locked notebook"), systemImage: "lock.shield.fill")
                            .frame(minHeight: Tokens.Size.hitTarget)
                    }
                }
            }
            if !mounts.isEmpty {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    ForEach(mounts) { mount in
                        MountRow(mount: mount, isHere: store.library(of: mount) != nil) { store.openMount(mount) }
                            .contextMenu {
                                InkMenuItemButton(CLB.tr("Remove from this folder"), systemImage: "minus.circle") {
                                    store.removeMount(mount)
                                    mounts.removeAll { $0.id == mount.id }
                                }
                            }
                    }
                }
            }
            if isLoaded, items.isEmpty, mounts.isEmpty, rootFolders.isEmpty, lockedBooks.isEmpty, !isLumen || !store.encryption.isSetUp || store.encryption.isUnlocked {
                if path.isEmpty, hasFolders {
                    // Decision 4: All notes lists notes only; the folders are in the sidebar / on the Notes home.
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text("No notes yet")
                            .font(.headline)
                            .foregroundStyle(colors.onSurface)
                        Text("The notes in your folders show up here, newest first.")
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("library.noNotes")
                } else if path.isEmpty {
                    // Flow 1, Empty library A1.
                    LibraryStart(
                        onNotebook: { newNotebook() },
                        onQuickNote: {
                            GetStarted.markWrote()
                            KnowledgeActions.shared.request = .capture(kind: KnowledgeSettings.shared.captureKind, via: "app")
                        },
                        onRecord: {
                            // Flow 1: a recording starts in a new voice note.
                            VoiceNotesRequest.recordOnOpen = true
                            store.sectionRequest = .voiceNotes
                        },
                        onImport: { store.openImport(into: path) },
                        onSync: { FirstRun.shared.requestedPage = .sync }
                    )
                } else {
                    VStack(spacing: Tokens.Spacing.s4) {
                        if isLumen {
                            LumenEmptyPage()
                            Text("This folder is empty.").font(.title2.bold())
                            Text("Add a notebook, bring files in, or move things here from your library.")
                                .font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                                .multilineTextAlignment(.center).frame(maxWidth: 340)
                        } else {
                            InkEmptyState(
                                systemImage: "folder",
                                title: Text("This folder is empty."),
                                message: Text("Add a notebook, bring files in, or move things here from your library.")
                            )
                        }
                        let layout = sizeClass == .compact || typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s3))
                            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
                        layout {
                            InkMenuButton {
                                newMenuItems
                            } label: {
                                Label("New in this folder", systemImage: "plus")
                            }
                            .menuStyle(.button)
                            .buttonStyle(InkButtonStyle(.primary))
                            .accessibilityIdentifier("empty.new")
                            InkButton("Import", variant: .secondary) { store.openImport(into: path) }
                                .accessibilityIdentifier("empty.import")
                            InkButton("Move here", variant: .secondary) { movingHere = true }
                                .accessibilityIdentifier("empty.moveHere")
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 360)
                }
            }
        }
    }

    /// Flow 1: "All notes  128" over the items, with the order beside it.
    /// At the accessibility text sizes the order goes under the heading (HIG: Typography, larger
    /// text sizes); beside it the heading was squeezed into a narrow column on an iPhone.
    @ViewBuilder
    private var sectionHeading: some View {
        if isLumen, path.isEmpty, recents.isEmpty, rootFolders.isEmpty {
            // The total belongs with the title, even when the kind filter narrows the grid.
            HStack(alignment: .center, spacing: Tokens.Spacing.s3) {
                LumenKindChips(entries: items, kind: $kind)
                Spacer(minLength: 0)
                sortMenu(lumen: true)
            }
        } else if isLumen {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                // Under the place's own heading the section says what it holds: "Everything else" after Recent.
                LumenSectionHeading(title: path.isEmpty && (!recents.isEmpty || !rootFolders.isEmpty)
                                        ? Text(verbatim: LumenLibraryStrings.tr("Everything else"))
                                        : (path.isEmpty && !showsPlaceHeading ? Text(verbatim: title) : Text("Items")),
                                    count: path.isEmpty ? nil : notes.count, identifier: "library.heading") {
                    sortMenu(lumen: true)
                }
                LumenKindChips(entries: path.isEmpty ? items : notes, kind: $kind)
            }
        } else {
            classicSectionHeading
        }
    }

    /// The line under the large heading: the library's kinds in All notes, or item and folder counts in a folder.
    private var placeLine: Text {
        if path.isEmpty {
            return Text(verbatim: LumenLibraryStrings.tr("\(items.count) notebooks, notes, PDFs and books"))
        }
        if subfolders.isEmpty {
            return Text("\(notes.count) items")
        }
        return Text("\(notes.count) items") + Text(verbatim: " · ") + Text(verbatim: LumenLibraryStrings.tr("\(subfolders.count) folders"))
    }

    private var classicSectionHeading: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                // "All notes 128" on the home, "Items 24" in a folder; under the Lumen large title "128 notes".
                if path.isEmpty, lumenLargeTitle {
                    Text(verbatim: LumenShellStrings.tr("\(items.count) notes"))
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                } else if path.isEmpty {
                    Text(verbatim: title)
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                } else {
                    Text("Items")
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                }
                if !(path.isEmpty && lumenLargeTitle) {
                    Text(path.isEmpty ? items.count : notes.count, format: .number)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("library.heading")
            if !stacked { Spacer() }
            sortMenu(lumen: false)
        }
    }

    /// The order of the items: the field, its direction and Folders first. Lumen labels it in the muted colour with a
    /// chevron ("Date edited ⌄", board places/library).
    private func sortMenu(lumen: Bool) -> some View {
        InkMenuButton {
            InkPicker(selection: $options.sort.key, kind: .inline) {
                ForEach(SortKey.allCases) { key in
                    Text(key.title).tag(key)
                }
            } label: {
                Text("Sort by")
            }
            InkPicker(selection: $options.sort.ascending, kind: .inline) {
                ForEach(options.sort.key.directions) { direction in
                    Text(direction.title).tag(direction.ascending)
                }
            } label: {
                Text("Order")
            }
            InkToggle(isOn: $options.sort.foldersFirst, kind: .menuItem) {
                Text("Folders first")
            }
        } label: {
            HStack(spacing: Tokens.Spacing.s1) {
                if !lumen { Image(systemName: "arrow.up.arrow.down").font(.caption.weight(.semibold)) }
                Text(options.sort.key.headingTitle)
                if lumen { Image(systemName: "chevron.down").font(.caption.weight(.semibold)) }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(lumen ? colors.onSurfaceMuted : colors.accent)
            .fixedSize()
            .frame(minHeight: Tokens.Size.hitTarget)
        }
        .accessibilityLabel(Text("Sort"))
        .accessibilityValue(Text(options.sort.key.headingTitle))
        .accessibilityIdentifier("library.sort")
    }

    /// Flow 1 `ready` (flow 11): after the first run, on top of the library home.
    @ViewBuilder
    private var readyBanner: some View {
        if path.isEmpty, isLoaded, !items.isEmpty, FirstRun.shared.showsReadyCard {
            LibraryReadyBanner(onHide: { withInkAnimation(Tokens.Motion.crossfade) { FirstRun.shared.hideReadyCard() } })
                .transition(.inkFade)
        }
    }

    /// Flow 14 (S1): one quiet card on the library home while AI is off, after the ready card, until the
    /// person turns AI on or taps Not now. Turn on opens Settings › AI, where the switch is first.
    @ViewBuilder
    private var aiCard: some View {
        if isLoaded, let service = libraryAI(store.backend),
           AIEntryRules.showsLibraryCard(aiState, atHome: path.isEmpty, readyCardShown: FirstRun.shared.showsReadyCard && !items.isEmpty) {
            LibraryAICard(
                onTurnOn: { showsAISettings = true },
                onNotNow: { withInkAnimation(Tokens.Motion.crossfade) { AISwitchActions.closeCard(service) } }
            )
            .transition(.inkFade)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            InkMenuItemButton {
                store.showsQuickSwitcher = true
            } label: {
                Label("Quick switcher", systemImage: "rectangle.stack")
            }
            .keyboardShortcut("o", modifiers: .command)
            .accessibilityIdentifier("library.quickSwitcher")

            if sizeClass != .compact {
                askButton
                layoutControl
                importMenu
            }

            // Decision 3 (2026-11-26): Notebook, Note, Whiteboard, Recording, Folder, then More with Scan document
            // and Import… first and the other kinds after them (owner list 7).
            if !lumenLargeTitle && !floatingNew {
                InkMenuButton {
                    newMenuItems
                } label: {
                    ToolbarWordButton(title: "New", systemImage: "plus", iconOnly: typeSize.isAccessibilitySize)
                }
                .modifier(ProminentToolbarButton())
                .disabled(store.backend == nil)
                .accessibilityIdentifier("library.new")
            }
        }
        // The Lumen shell: New as the board's round tint button with a plus (52), on its own beside the bar's group.
        // On iOS 26 the bar draws no shared glass behind it, so the round button keeps its own fill.
        if lumenLargeTitle {
            if #available(iOS 26, *) {
                ToolbarItem(placement: .primaryAction) { lumenNewButton }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .primaryAction) { lumenNewButton }
            }
        }
        // On an iPhone the bar has no room for all of them: New (and the quick switcher) stay in
        // sight, and Ask, Grid or list and Import go in the bar's More menu (HIG: Toolbars, the
        // most important action stays visible). New's menu has Import too.
        if sizeClass == .compact {
            ToolbarItemGroup(placement: .secondaryAction) {
                askButton
                layoutControl
                importMenu
            }
        }
    }

    private var lumenNewButton: some View {
        InkMenuButton {
            newMenuItems
        } label: {
            LumenNewButtonLabel()
        }
        .disabled(store.backend == nil)
        .accessibilityLabel(Text("New"))
        .accessibilityIdentifier("library.new")
    }

    /// Ask about the notes here (AUD-17), when AI is on.
    @ViewBuilder
    private var askButton: some View {
        if LumenFlags.shared.ai, path.isEmpty {
            if LumenShellPlaces.showsAIHome(lumen: true, state: aiState) {
                InkMenuItemButton { store.showsAIHome = true } label: {
                    Label(LumenAIStrings.tr("AI"), systemImage: "sparkles")
                }
                .accessibilityIdentifier("library.aiHome")
            }
        } else if let service = libraryAI(store.backend), service.isOn,
                  !LumenFlags.shared.ai || (aiState.shows(.ask) && service.engineConfig(.ask).engine != .off) {
            InkMenuItemButton {
                asking = .ask(AIAskModel(service: service, notePath: nil, folderPath: path, scope: path.isEmpty ? .library : .folder))
            } label: {
                Label { Text(ai: "Ask about your notes") } icon: { Image(systemName: "questionmark.bubble") }
            }
            .accessibilityIdentifier("library.ask")
        }
    }

    /// New's items (decision 3), in the toolbar's New and in an empty folder's "New in this folder".
    @ViewBuilder
    private var newMenuItems: some View {
        InkMenuItemButton { newNotebook() } label: { Label("Notebook", systemImage: "book.closed") }
            .accessibilityIdentifier("new.notebook")
        InkMenuItemButton { newNote() } label: { Label("Note", systemImage: "doc.text") }
            .accessibilityIdentifier("new.note")
        NewCanvasItems(parent: path, origin: title, show: .whiteboard)
        InkMenuItemButton { newRecording() } label: { Label("Recording", systemImage: "mic") }
            .accessibilityIdentifier("new.recording")
        InkMenuItemButton { newFolder() } label: { Label("Folder", systemImage: "folder.badge.plus") }
            .accessibilityIdentifier("new.folder")
        if isLumen {
            // Lumen (board places/library): the other kinds in one list after a separator, not behind More.
            Divider()
            moreNewItems
        } else {
            InkMenuButton {
                moreNewItems
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("new.more")
        }
    }

    /// New's other kinds: Scan document and Import… first, then the rest (owner list 7).
    @ViewBuilder
    private var moreNewItems: some View {
        // Flow 10: scan paper into this folder.
        InkMenuItemButton { store.startScan(in: path) } label: {
            Label("Scan document", systemImage: "doc.viewfinder")
        }
        .accessibilityIdentifier("new.scan")
        InkMenuItemButton { store.openImport(into: path) } label: { Label("Import…", systemImage: "square.and.arrow.down") }
            .accessibilityIdentifier("new.import")
        Divider()
        NewCanvasItems(parent: path, origin: title, show: .planner)
        KnowledgeNewMenuItems(parent: path)
        InkMenuItemButton { savingWebPage = true } label: { Label("Web page", systemImage: "globe") }
            .accessibilityIdentifier("new.webPage")
    }

    /// Import, with the .zip archive and the export on a long press.
    private var importMenu: some View {
        // Flow 1: Import opens the import sheet; a long press has the
        // .zip archive and the export.
        InkMenuButton(primaryAction: { store.openImport(into: path) }) {
            InkMenuItemButton { importing = true } label: { Label("Files…", systemImage: "doc.on.doc") }
                .accessibilityIdentifier("import.files")
            if store.backend is ExchangeBackend {
                InkMenuItemButton { exchange.pick(.archive, into: path) } label: { Label(".zip archive…", systemImage: "doc.zipper") }
                    .accessibilityIdentifier("import.zip")
                Divider()
                InkMenuItemButton { exchange.export(path, as: .zip, store: store) } label: {
                    if path.isEmpty {
                        Label("Export library as .zip", systemImage: "square.and.arrow.up")
                    } else {
                        Label("Export folder as .zip", systemImage: "square.and.arrow.up")
                    }
                }
                .accessibilityIdentifier("export.folder")
            }
        } label: {
            ToolbarWordButton(title: "Import", systemImage: "square.and.arrow.down", iconOnly: typeSize.isAccessibilitySize)
        }
        .disabled(store.backend == nil)
        .accessibilityIdentifier("library.import")
    }

    /// Grid or list: a two-part control where there is room (flow 1,
    /// Library A1), one button on a narrow screen. In the iOS 26 glass bar it is one button everywhere: the bar draws
    /// its items vibrant, so the control's track and thumb came out white in dark mode (run 2, the open Duo), and the
    /// system's apps put the view choice behind one bar button there too (HIG: Toolbars).
    @ViewBuilder
    private var layoutControl: some View {
        if #available(iOS 26, *) {
            layoutButton
        } else if sizeClass == .compact {
            layoutButton
        } else {
            InkSegmentedControl(Text("Layout"), selection: $options.layout, segments: [
                InkSegment(FolderViewOptions.Layout.grid, Text("Grid"), systemImage: "square.grid.2x2"),
                InkSegment(FolderViewOptions.Layout.list, Text("List"), systemImage: "list.bullet"),
            ])
            .fixedSize()
            .accessibilityIdentifier("library.layout")
        }
    }

    /// The one button: it shows the other layout.
    private var layoutButton: some View {
        InkMenuItemButton {
            options.layout = options.layout == .grid ? .list : .grid
        } label: {
            if options.layout == .grid {
                Label("Show as list", systemImage: "list.bullet")
            } else {
                Label("Show as grid", systemImage: "square.grid.2x2")
            }
        }
        .accessibilityIdentifier("library.layout")
    }

    /// The item menu (flow 1 `item-menu`): the item's name on top, then the groups Open | Pin, look, Rename, Move |
    /// Share, Export, Encrypt | Move to trash, last. Apple's own extras stay in their group (owner list 8, 2026-11-26):
    /// Open in New Window, Lock notebook, Share with people….
    @ViewBuilder
    private func menu(for entry: LibraryEntry) -> some View {
        Section(isLumen ? "\(entry.shownName) · \(entry.kind.word)" : entry.shownName) {
            InkMenuItemButton { activate(entry) } label: { Label("Open", systemImage: "arrow.up.right.square") }
            if InksteadWindows.canOpen, PresentedItem(entry: entry) != nil {
                InkMenuItemButton { InksteadWindows.open(path: entry.path) } label: {
                    Label(WSL.tr("Open in New Window"), systemImage: "macwindow.badge.plus")
                }
                .accessibilityIdentifier("item.newWindow")
            }
        }
        Section {
            LooksMenuItems(entry: entry)
            // A hidden title isn't shown in the rename field either (PAG-25).
            if !entry.titleHidden {
                InkMenuItemButton { startRename(entry) } label: { Label("Rename", systemImage: "pencil") }
                    .accessibilityIdentifier("item.rename")
            }
            InkMenuItemButton { moving = entry } label: { Label("Move to…", systemImage: "folder") }
                .accessibilityIdentifier("item.move")
        }
        Section {
            if entry.kind != .folder, let url = store.backend?.fileURL(for: entry.path) {
                ShareLink(item: url) { Label("Share…", systemImage: "square.and.arrow.up") }
                    .accessibilityIdentifier("item.share")
            }
            ExportMenu(path: entry.path, kind: entry.kind, controller: exchange)
            switch EncryptionMenu.entry(for: entry) {
            case .encrypt:
                InkMenuItemButton { store.requestEncrypt(entry) } label: { Label(EL.tr("Encrypt…"), systemImage: "lock") }
            case .decrypt:
                InkMenuItemButton { store.requestDecrypt(entry) } label: { Label(EL.tr("Remove encryption"), systemImage: "lock.open") }
            case .none:
                EmptyView()
            }
            switch NotebookLockMenu.entry(for: entry) {
            case .lock:
                InkMenuItemButton { store.requestLock(entry) } label: { Label(EL.tr("Lock notebook"), systemImage: "lock.shield") }
                    .accessibilityIdentifier("item.lockNotebook")
            case .removeLock:
                InkMenuItemButton { store.requestRemoveLock(entry) } label: { Label(EL.tr("Remove lock"), systemImage: "lock.open") }
                    .accessibilityIdentifier("item.removeLock")
            case .none:
                EmptyView()
            }
            if store.syncInfo.isEnabled && (store.syncInfo.server != nil || LanPreference.isEnabled) {
                InkMenuItemButton { store.collabSheet = .shareItem(entry) } label: {
                    Label(CLB.tr("Share with people…"), systemImage: "person.crop.circle.badge.plus")
                }
                .accessibilityIdentifier("item.shareWithPeople")
            }
        }
        Section {
            InkMenuItemButton(role: .destructive) { store.trash(entry) } label: { Label("Move to trash", systemImage: "trash") }
                .accessibilityIdentifier("item.trash")
        }
    }

    private func startRename(_ entry: LibraryEntry) {
        renameText = entry.name
        renaming = entry
    }

    private func activate(_ entry: LibraryEntry) {
        if entry.kind == .folder {
            navigator.push(.folder(entry.path))
        } else {
            store.open(entry, from: title)
        }
    }

    private func move(_ paths: [String], into folder: LibraryEntry) -> Bool {
        var moved = false
        for movedPath in paths where movedPath != folder.path {
            if let entry = items.first(where: { $0.path == movedPath }) ?? (try? store.backend?.item(movedPath)) {
                if store.move(entry, to: folder.path) != nil { moved = true }
            }
        }
        return moved
    }

    private func newNotebook() {
        GetStarted.markWrote()
        if let entry = store.createNotebook(in: path) { store.open(entry, from: title) }
    }

    /// Flow 1: a recording starts in a new voice note.
    private func newRecording() {
        VoiceNotesRequest.recordOnOpen = true
        store.sectionRequest = .voiceNotes
    }

    private func newNote() {
        // A folder with a default template starts its notes from it (MD-11 step 7).
        if let template = KnowledgeSettings.shared.folderTemplate(path) {
            KnowledgeActions.shared.request = .newFromDefaultTemplate(parent: path, template: template)
            return
        }
        if let entry = store.createNote(in: path) { store.open(entry, from: title) }
    }

    /// Decision 19 B: New folder is one sheet (name, place, Create), and Create opens the new folder.
    private func newFolder() {
        creatingFolder = true
    }

    /// Renames `entry`, or asks first when the name is already used beside it (`name-clash`).
    private func rename(_ entry: LibraryEntry, to typed: String) {
        let siblings = (try? store.backend?.listFolder(entry.parent, sort: SortSpec())) ?? []
        if let suggestion = LibraryNaming.clash(typed, kind: entry.kind, renaming: entry.path, siblings: siblings) {
            clash = NameClash(entry: entry, typed: typed.trimmingCharacters(in: .whitespacesAndNewlines), suggestion: suggestion)
        } else {
            store.rename(entry, to: typed)
        }
    }

    /// "Library" for the top, else the folder's name, as the clash message says it.
    static func place(_ folder: String) -> String {
        folder.isEmpty ? L10n.tr("Library") : LibraryPath.lastComponent(folder)
    }

    /// The open items (the editors' full-screen cover) are over the library. A file opens in its own viewer instead.
    private var isCovered: Bool {
        guard let presented = store.presented else { return false }
        if case .file = presented { return false }
        return true
    }

    private struct Listing {
        var items: [LibraryEntry]
        var recents: [LibraryEntry]
        var hasFolders: Bool
        var rootFolders: [LibraryEntry] = []
        var lockedBooks: [LibraryEntry] = []
        var folderCounts: [String: Int] = [:]
    }

    private func load() async {
        guard let backend = store.backend else { return }
        let path = path
        let sort = options.sort
        let isRoot = path.isEmpty
        let access = LumenAccess(store)
        let lumen = isLumen
        guard !lumen || (!access.locked && !protectedFolder) else { return }
        let result = await Task.detached(priority: .userInitiated) { () -> Listing in
            // Decision 4: All notes is every note across the folders; a folder is its own items. Pinned first in
            // both (decision 5: no separate Pinned section, the badge says it).
            var counts: [String: Int] = [:]
            let all = isRoot ? AllNotes.list(backend, sort: sort) { folder, count in
                if lumen, count > 0 { counts[folder] = count }
            } : nil
            let items = all?.notes ?? AllNotes.pinnedFirst(AllNotes.markPinned((try? backend.listFolder(path, sort: sort)) ?? [], backend), foldersFirst: sort.foldersFirst)
            // Ordered by when they were opened or edited here (item C2),
            // so ask for all and keep the first few.
            let recents = isRoot ? (try? backend.recent(limit: 50)) ?? [] : []
            guard lumen else { return Listing(items: items, recents: recents, hasFolders: all?.hasFolders ?? false) }
            let privacy = LumenLibraryPrivacy(backend.encryptionInfo())
            let folders = isRoot ? ((try? backend.listFolder("", sort: sort)) ?? []).filter {
                $0.kind == .folder && privacy.allows($0)
            } : []
            let lockedBooks = items.filter { $0.kind == .notebook && $0.locked && !privacy.hides($0.parent) }
            return Listing(items: items.filter(privacy.allows), recents: recents.filter(privacy.allows),
                           hasFolders: !folders.isEmpty, rootFolders: folders, lockedBooks: lockedBooks, folderCounts: counts)
        }.value
        guard !Task.isCancelled, access == LumenAccess(store) else { return }
        loadedAccess = access
        rootFolders = result.rootFolders
        lockedBooks = result.lockedBooks
        folderCounts = result.folderCounts
        items = result.items
        recents = Array(RecentActivity.visible(result.recents).prefix(8))
        hasFolders = result.hasFolders
        mounts = store.mounts(in: path)
        isLoaded = true
    }
}

/// Makes folders accept dragged items (ORG-03); other items ignore drops.
private struct FolderDrop: ViewModifier {
    let entry: LibraryEntry
    @Binding var dropTarget: String?
    let onDrop: ([String], LibraryEntry) -> Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if entry.kind == .folder {
            content.dropDestination(for: String.self) { paths, _ in
                onDrop(paths, entry)
            } isTargeted: { targeted in
                dropTarget = targeted ? entry.path : (dropTarget == entry.path ? nil : dropTarget)
            }
        } else {
            content
        }
    }
}

/// The path above the list; each segment jumps to that folder (ORG-03).
/// Mirrors in right-to-left layouts.
struct Breadcrumb: View {
    let path: String
    let onSelect: (String) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(LibraryPath.ancestors(path), id: \.self) { folder in
                    if !folder.isEmpty {
                        Image(systemName: "chevron.forward")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    InkMenuItemButton {
                        onSelect(folder)
                    } label: {
                        Group {
                            if folder.isEmpty {
                                Text("All notes")
                            } else {
                                Text(verbatim: LibraryPath.lastComponent(folder))
                            }
                        }
                        // HIG: 44 pt targets; the segment was the height of its text.
                        .padding(.horizontal, Tokens.Spacing.s1)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                    }
                    .font(.subheadline.weight(folder == path ? .semibold : .regular))
                    .foregroundStyle(folder == path ? colors.onSurface : colors.accent)
                    .disabled(folder == path)
                    .accessibilityIdentifier("breadcrumb.segment")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Path"))
    }
}

/// "Updating index: 12,400 of 80,000" while the index builds (ORG-01).
struct IndexBanner: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        let state = store.indexState
        if store.isIndexing, !state.ready, state.total > 0 {
            HStack(spacing: Tokens.Spacing.s3) {
                ProgressView(value: state.fraction)
                    .frame(width: 80)
                Text("Updating index: \(state.indexed) of \(state.total)")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s2)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
        }
    }
}

/// UI-16: an empty library or folder, with New notebook and Import. A
/// Markdown note and the other kinds are in the New menu above.
/// The item menu's main actions as screen reader actions (UI-20 item 4), so
/// they are not only behind a long press: open, pin, rename, move, delete.
struct ItemActions: ViewModifier {
    let entry: LibraryEntry
    let open: (LibraryEntry) -> Void
    let rename: (LibraryEntry) -> Void
    let move: (LibraryEntry) -> Void

    @Environment(LibraryStore.self) private var store

    func body(content: Content) -> some View {
        content
            .accessibilityAction(named: Text("Open")) { open(entry) }
            .accessibilityAction(named: Text(verbatim: LK.tr(entry.pinned ? "Unpin" : "Pin"))) { store.togglePin(entry) }
            .accessibilityAction(named: Text("Rename")) { rename(entry) }
            .accessibilityAction(named: Text("Move to…")) { move(entry) }
            .accessibilityAction(named: Text("Move to trash")) { store.trash(entry) }
    }
}

/// The filled accent button of the toolbar (New), with the `on-accent` label:
/// the system's white label is about 2:1 on the dark theme's light accent.
private struct ProminentToolbarButton: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.menuStyle(.button).buttonStyle(.glassProminent)
                .tint(colors.accent).foregroundStyle(colors.onAccent)
        } else {
            // iOS 18 draws a toolbar menu without the prominent fill, so the label stays in the
            // accent on the bar (an on-accent label there would be dark on dark).
            content.buttonStyle(.borderedProminent) // ink-native: iOS 18 draws a toolbar Menu without the prominent fill; this is the system's own
                .tint(colors.accent)
        }
    }
}

/// The Lumen New button's face: a 52 round fill in the accent fill with a white-on-fill plus (board glassBtn tint,
/// size 52). The plus says New to VoiceOver through the menu's label.
private struct LumenNewButtonLabel: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(isEnabled ? colors.onAccentFill : colors.onSurfaceDisabled)
            .frame(width: 52, height: 52)
            .background(Circle().fill(isEnabled ? colors.accentFill : colors.surfaceSunken))
            .contentShape(Circle())
            .accessibilityHidden(true)
    }
}

/// A toolbar button with its word beside the icon (flow 1: Import, New).
private struct ToolbarWordButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    /// At the accessibility text sizes: the toolbar does not grow its
    /// text, so it shows the icon alone, as before, with the word as label.
    let iconOnly: Bool

    var body: some View {
        if iconOnly {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
        } else {
            words
        }
    }

    private var words: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
            Text(title)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 4)
        .fixedSize()
    }
}

private struct FolderNavigationTitle: ViewModifier {
    let title: String
    let overline: String?
    let large: Bool
    let inline: Bool

    func body(content: Content) -> some View {
        if let overline {
            content.lumenLargeTitle(title, overline: overline)
        } else {
            content.navigationTitle(title)
                .navigationBarTitleDisplayMode(large ? .large : (inline ? .inline : .automatic))
        }
    }
}
