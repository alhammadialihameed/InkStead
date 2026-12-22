// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI

/// What is open full screen over the library.
enum PresentedItem: Identifiable, Hashable {
    /// A Markdown note, optionally scrolled to a line (from search or backlinks).
    case note(path: String, line: Int?)
    case notebook(NotebookItem)
    /// Any other file, shown with Quick Look.
    case file(URL)
    /// A PDF or ePub, in the document reader.
    case document(path: String)
    /// M6: a .base, todo.txt or calendar.txt file.
    case knowledge(path: String)

    var id: String {
        switch self {
        case .note(let path, let line): "note:\(path):\(line ?? -1)"
        case .notebook(let item): "notebook:\(item.id)"
        case .file(let url): "file:\(url.path(percentEncoded: false))"
        case .document(let path): "document:\(path)"
        case .knowledge(let path): "knowledge:\(path)"
        }
    }
}

/// A short message at the bottom of the screen, optionally with Undo.
struct LibraryToast: Identifiable, Equatable {
    let id = UUID()
    var message: String
    var actionTitle: String?
    var action: (() -> Void)?

    static func == (a: LibraryToast, b: LibraryToast) -> Bool { a.id == b.id }
}

/// An item that moved from one path to another.
struct PathChange: Equatable {
    let id = UUID()
    let from: String
    let to: String
}

/// The open library for the views: the backend, the search index, what is
/// presented, and the changes the screens reload on. One per app window.
///
/// Library calls that can take time (listing, search, reindex) run off the
/// main thread; the core allows that. Short changes (create, rename, move,
/// trash) run on the main thread and bump `revision` so every screen reloads.
@MainActor
@Observable
final class LibraryStore {
    private(set) var backend: LibraryBackend?
    /// Bumped after every change to the tree; screens reload on it. The
    /// other windows of the library reload too (M9).
    private(set) var revision = 0 {
        didSet { if !isFollowingWindow { WindowSync.post(WindowSync.libraryChanged, from: self) } }
    }
    @ObservationIgnored private var isFollowingWindow = false
    @ObservationIgnored private var windowObserver: NSObjectProtocol?
    private(set) var indexState = IndexState.empty
    private(set) var isIndexing = false
    @ObservationIgnored private var indexWatch: Task<Void, Never>?
    /// A reindex has run long enough to show its progress (no flicker for
    /// the usual quick one).
    private(set) var indexIsSlow = false
    private(set) var tags: [TagInfo] = []
    private(set) var savedSearches: [SavedSearchEntry] = []
    private(set) var isLoaded = false

    var lumenRecording: (access: LumenAccess, owner: String, id: String)?
    var presented: PresentedItem? {
        didSet {
            lumenRecording = nil
            if presented == nil { presentedAtLaunch = false }
        }
    }
    /// The name of the place `presented` was opened from ("Physics", "#lab",
    /// "Recent"); the editor's Back button shows it.
    private(set) var presentedOrigin: String?
    /// The last move or rename made from the library, so an open editor can follow its note.
    private(set) var lastMoves: [PathChange] = []
    var lastMove: PathChange? { lastMoves.last }
    var toast: LibraryToast?
    var errorMessage: String?
    /// The latest WebDAV sync setup was refused for a plain http:// address
    /// outside the person's own network (#877): the form offers "Edit address".
    var webDavSetupNeedsHttps = false
    /// What came of a Goodnotes or Notability import, shown once.
    var notebookImportSummary: String?
    var showsQuickSwitcher = false
    /// A screen with its own control in the bottom corner (the voice notes
    /// microphone) hides the tabs pill while it shows.
    var hidesTabsPill = false
    /// A folder to show, from the quick switcher; the shell navigates to it.
    var folderRequest: String?
    /// A place to show (flow 1: Record opens Voice notes); the shell
    /// navigates to it.
    var sectionRequest: LibrarySection?
    /// A saved search to open in Search (flow 5).
    var searchRequest: SavedSearchEntry?
    /// A command triggered from the Quick switcher for the active editor (flow 5).
    struct QuickCommandRequest: Equatable {
        let id = UUID()
        let command: QuickSwitcherCommand
    }
    var quickCommandRequest: QuickCommandRequest?
    /// A place asked for while the open items cover the library (A5-2: Free up space leaves a notebook for the
    /// Trash). It becomes `sectionRequest` once the cover has gone, so the shell navigates under nothing that's still
    /// closing.
    private(set) var sectionAfterClose: LibrarySection?
    /// Flow 13: "Free up space" storage sheet (Inkstead's cache, Largest items).
    var showsStorageSheet = false
    private(set) var storageSheetAfterClose = false
    var showsAIHome = false
    /// The import sheet of flow 1, while it shows.
    var importSheet: ImportSheetRequest?
    /// The import the sheet started; it keeps running when the sheet closes.
    var importRun: ImportRun?
    /// Flow 10: New › Scan, into this folder.
    var scanRequest: ScanRequest?
    /// Flow 4: Office document import choice (PDF to read and write on, or Markdown note).
    var officeImportPrompt: OfficeImportPrompt?
    /// Flow 4: Duplicate PDF detected during import (Open existing or Import a copy).
    var duplicatePDFPrompt: DuplicatePDFPrompt?
    @ObservationIgnored var duplicatePDFQueue: [DuplicatePDFPrompt] = []
    /// Flow 13: Shared item waiting for the user to pick a note to append to.
    var pendingShareToNote: SharedInboxItem?

    // Sync (M2b); the methods are in Sync/LibraryStore+Sync.swift.

    /// The devices of the library as last read, so Sync and devices opens with its list filled in (#1230).
    var knownDevices: [SyncDevice] = []
    /// The sync status of the library, refreshed on every status event.
    var syncInfo = SyncInfo.off {
        didSet {
            if syncInfo.health != oldValue.health { Announcer.sync(syncInfo.health) }
            if !syncInfo.isEnabled, !knownDevices.isEmpty { knownDevices = [] }
            // Flow 7: "Tell me when sync stops" follows the waiting changes.
            if syncInfo.pending != oldValue.pending || syncInfo.lastSyncedMs != oldValue.lastSyncedMs
                || syncInfo.isEnabled != oldValue.isEnabled {
                SyncStopAlert.update(syncInfo)
            }
        }
    }
    /// A new device that answered Add a device and waits to be added (SYN-06),
    /// or one that asks through the own cloud folder (SYN-29).
    var pairingRequest: PairingRequestInfo?
    /// Add a device is open and answers `pairingRequest` itself.
    var isAddDeviceOpen = false
    /// Screens over the shell (settings, an editor) that can ask about a
    /// waiting device instead of the shell; see PairingRequestPrompt.
    var coveringScreens = 0
    /// The position another device left off at, while the banner may show it.
    var handoff: HandoffInfo?
    /// The last document another device changed; open editors pull its edits.
    var remoteDocument: RemoteDocumentChange?
    /// Bumped when synced settings changed elsewhere (pen box, theme).
    var settingsRevision = 0

    // Encryption (M8); the methods are in Encryption/LibraryStore+Encryption.swift.

    /// The library's encryption state, refreshed on every encryption event.
    private(set) var accessRevision = 0
    var encryption = EncryptionInfo.off {
        didSet { if encryption != oldValue { accessRevision += 1 } }
    }
    /// A password screen over the library: choose, unlock, recover, or the new recovery code.
    var encryptionPrompt: EncryptionPrompt?
    /// An encryption change waiting for the person to confirm it.
    var encryptionConfirm: EncryptionAction?

    /// Bumped when the review history, presets, quizzes or the study timer
    /// changed, here or on another device (M7).
    var studyRevision = 0
    /// The path of the item `presented` shows, for positions (SYN-11).
    var presentedPath: String?
    /// A page to open once the notebook editor is up (from "Continue").
    var requestedPageID: String?
    var requestedTextLine: Int?
    /// Words to box on that page, in page points (from search, AUD-14).
    var requestedSearchBoxes: [CGRect] = []
    /// True while the library is being replaced by a joined or recovered one.
    var isSwitchingLibrary = false
    /// For a library in a picked folder (M8): what the last scan found; nil
    /// for the library on this iPad.
    var cloudFolderInfo: CloudFolderInfo?
    /// The picked folder could not be reached; the library on this iPad is open.
    var folderUnreachable = false
    @ObservationIgnored var folderWatcher: CloudFolderWatcher?
    @ObservationIgnored var iCloudDownloader: ICloudDownloader?

    // Collaboration (M8); the methods are in Collaboration/LibraryStore+Collab.swift.

    /// The people in the open library.
    var members: [CollabMember] = []
    /// People who asked to join and wait for a yes (SYN-25).
    var joinRequests: [CollabJoinRequest] = []
    /// Other people here right now (SYN-26).
    var peers: [CollabPeer] = []
    var isShared = false
    /// Whom this device follows and what they show (Follow).
    var followTarget: CollabFollowTarget?
    /// The people following this person.
    var followers: [CollabPeer] = []
    /// "Show authors": text and strokes in each person's color.
    var showAuthors = false
    /// Goes up when who wrote what may have changed.
    var authorsRevision = 0
    /// The libraries shared with this device.
    var sharedLibraries: [SharedLibraryRef] = []
    /// A collaboration sheet over the library.
    var collabSheet: CollabSheet?
    /// M9: the folder look or cover sheet that is open.
    var looksSheet: LooksSheet?
    @ObservationIgnored var peersRefreshPending = false
    @ObservationIgnored var eventSubscription: LibraryEventSubscription?
    @ObservationIgnored var networkMonitor: NetworkMonitor?
    @ObservationIgnored var treeRefresh: Task<Void, Never>?
    @ObservationIgnored var indexRefresh: Task<Void, Never>?
    @ObservationIgnored var libraryObservers: [NSObjectProtocol] = []
    /// A status read is on its way; see `refreshSyncStatus()`.
    @ObservationIgnored var isReadingSyncStatus = false
    /// Another status event came in while a read was on its way.
    @ObservationIgnored var syncStatusIsStale = false
    @ObservationIgnored var syncStatusWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored var iCloudGeneration = 0
    @ObservationIgnored var iCloudRestart: Task<Void, Never>?
    /// Counts handoff reads, so an older answer never overwrites a newer one.
    @ObservationIgnored var handoffGeneration = 0
    /// Until then an "Offline" from the core shows as Connecting (item C4).
    @ObservationIgnored var firstConnectUntil: Date?
    @ObservationIgnored var firstConnectEnd: Task<Void, Never>?
    /// When sync started or came back, for the timing in the log.
    @ObservationIgnored var syncStartedAt: ContinuousClock.Instant?
    @ObservationIgnored var lastLoggedPhase: SyncPhase?
    @ObservationIgnored private var activityObserver: NSObjectProtocol?

    /// The library is a plain folder: the app's Documents folder, which
    /// Files shows as "On My iPad › Inkstead", or a folder the person picked
    /// in iCloud Drive or another provider (M8). A picked folder that can't
    /// be reached falls back to the library on this iPad.
    nonisolated static var libraryURL: URL {
        if let folder = LibraryPlace.folder, let url = LibraryPlace.resolve(folder) { return url }
        return LibraryPlace.deviceURL
    }

    /// True when the library open now is a picked folder.
    nonisolated static var isInFolder: Bool {
        guard let folder = LibraryPlace.folder else { return false }
        return LibraryPlace.resolve(folder) != nil
    }

    /// The search index lives in app-private caches, never in the library;
    /// one per library place.
    static var indexURL: URL {
        if let shared = openSharedFolder {
            return URL.cachesDirectory.appendingPathComponent("Index-shared-\(shared)", isDirectory: true)
        }
        let name = isInFolder ? "Index-\(LibraryPlace.folder?.id ?? "folder")" : "Index"
        return URL.cachesDirectory.appendingPathComponent(name, isDirectory: true)
    }

    init(backend: LibraryBackend? = nil) {
        self.backend = backend
        // M9: another window of the same library changed something.
        windowObserver = NotificationCenter.default.addObserver(
            forName: WindowSync.libraryChanged, object: nil, queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, let other = note.object as? LibraryStore, other !== self,
                      let backend = self.backend, other.backend === backend, self.isLoaded else { return }
                self.isFollowingWindow = true
                self.tags = other.tags
                self.savedSearches = other.savedSearches
                self.indexState = other.indexState
                self.revision += 1
                self.isFollowingWindow = false
            }
        }
        // The notebook editor says it was edited; the item it shows is ours.
        activityObserver = NotificationCenter.default.addObserver(
            forName: RecentActivity.editedNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                if let path = self?.presentedPath { RecentActivity.edited(path) }
            }
        }
    }

    func load() {
        guard !isLoaded, !isSwitchingLibrary else { return }
        let loading = Perf.signposter.beginInterval("launch: load library")
        defer { Perf.signposter.endInterval("launch: load library", loading) }
        do {
            var sample: String?
            if backend == nil {
                // A shared library (M8) never opens in cloud folder mode; the
                // picked folder is this person's own library.
                let sharedOpen = Self.openSharedFolder != nil && Self.openLibraryURL != Self.libraryURL
                #if DEBUG
                // UI tests (AccessibilityUITests): start from an empty library on this iPad.
                if ProcessInfo.processInfo.arguments.contains("-library.reset"), !sharedOpen, LibraryPlace.folder == nil {
                    let items = (try? FileManager.default.contentsOfDirectory(at: LibraryPlace.deviceURL, includingPropertiesForKeys: nil)) ?? []
                    items.forEach { try? FileManager.default.removeItem(at: $0) }
                    // The notes' own editor choices go with them (batch 11: MarkdownModes red, a new
                    // "Untitled.md" opened in Advanced).
                    MarkdownEditorModel.forgetAllStoredModes()
                    // A fresh test library starts on Notes even after its launch arguments are removed.
                    UserDefaults.standard.removeObject(forKey: LumenPhoneTab.lastKey)
                }
                #endif
                folderUnreachable = !sharedOpen && LibraryPlace.folder != nil && !Self.isInFolder
                // A new library on this iPad starts with the sample notebook;
                // a picked folder or a shared library never gets it (UI-15).
                if !sharedOpen, LibraryPlace.folder == nil, CoreBridge.isLinked,
                   !TestSwitches.has("-demo.seed"), !TestSwitches.has("-demo.lecture") {
                    sample = SampleNotebook.install(in: LibraryPlace.deviceURL, language: AppSettings.shared.languageCode)
                }
                backend = try Perf.measure("launch: open library") {
                    try CoreBridge.openLibrary(
                        path: Self.openLibraryURL.path(percentEncoded: false), cloudFolder: !sharedOpen && Self.isInFolder
                    )
                }
                #if DEBUG
                if TestSwitches.has("-demo.lecture"), TestSwitches.has("-library.reset"),
                   !sharedOpen, LibraryPlace.folder == nil, let backend {
                    try DemoContent.seedLecture(backend, arabic: AppSettings.shared.languageCode == "ar")
                }
                if TestSwitches.has("-demo.perfLibrary"), TestSwitches.has("-library.reset"),
                   !sharedOpen, LibraryPlace.folder == nil, let backend {
                    try DemoContent.seedPerfLibrary(backend)
                }
                #endif
            }
            guard let backend else { return }
            // ORG-20: the actions for Siri and Shortcuts use this library.
            AssistantLibrary.current = backend as? AssistantBackend
            // AUD-23: "Keep views up to date" follows this library.
            ViewsKeeper.shared.attach(backend)
            // ORG-08: note titles in Spotlight follow this library.
            SpotlightKeeper.shared.attach(backend)
            // #258: emptying old trash can wait until the library is on screen.
            let trash = UncheckedSendable(backend)
            StartupGate.shared.later("launch: purge trash") {
                Task.detached(priority: .utility) { try? trash.value.purgeTrash(retentionDays: 30) }
            }
            #if DEBUG
            // The UI test of the background handwriting queue (flow 5).
            if ProcessInfo.processInfo.arguments.contains("-demo.handwriting") {
                DemoContent.seedHandwriting(backend)
            }
            // The UI tests of the core gap round (CoreGapsUITests).
            if ProcessInfo.processInfo.arguments.contains("-demo.coreGaps") {
                DemoContent.seedCoreGaps(backend)
            }
            // The UI tests of live math on the page (LiveMathUITests).
            if ProcessInfo.processInfo.arguments.contains("-demo.liveMath") {
                DemoContent.seedLiveMath(backend)
            }
            // The UI tests of the ePub reader (EpubReaderUITests).
            if ProcessInfo.processInfo.arguments.contains("-demo.epubReader") {
                DemoContent.seedEpubReader(backend)
            }
            // The ePub reader's right-to-left book (LumenEpubUITests).
            if ProcessInfo.processInfo.arguments.contains("-demo.epubArabic") {
                DemoContent.seedEpubArabic(backend)
            }
            #endif
            // Performance runs: the same 50 pages of handwriting on every
            // device (docs/perf/measuring.md). Debug builds only: it writes a
            // notebook into the library, so Release ignores it.
            if TestSwitches.has("-demo.perf") {
                DemoContent.seedPerfNotebook(backend)
            }
            // Performance runs: the performance notebook opened and closed three times once the
            // launch's deferred work is done, with no test tool reading the screen (#183). Debug
            // builds only: it opens a notebook of the library.
            if TestSwitches.has("-perf.openCycle") {
                StartupGate.shared.later("perf: open cycle") { [weak self] in self?.runOpenCycle() }
            }
            if TestSwitches.has("-demo.seed") {
                DemoContent.seed(backend)
                #if DEBUG
                // Tasks dated today for the Lumen Today's screenshots, only with `-demo.today` as well.
                LumenTodayDemo.seed(backend)
                LumenDay.seedPreview(backend)
                #endif
            } else if let sample,
                      let entry = (try? backend.listFolder("", sort: SortSpec()))?.first(where: { $0.fileName == sample }) {
                // Left behind when this iPad joins another library, unless it was written in.
                StarterContent.remember(entry)
            }
            // #183: the editor built once out of sight, so the first notebook opened opens as fast as
            // the next ones; not when the launch already brought a notebook back.
            StartupGate.shared.later("launch: warm editor") { [weak self] in
                // Not in UI tests (-perf.noWarmEditor, UITestLaunch) or unit tests, whose timing it would move.
                guard !ProcessInfo.processInfo.arguments.contains("-perf.noWarmEditor"),
                      !TestSwitches.hostsUnitTests else { return }
                EditorWarmUp.runWhenIdle { [weak self] in self?.presented != nil }
            }
            isLoaded = true
            refreshEncryption()
            attachIndex()
            startSync()
            startCloudFolder()
            repairRecordings()
            repairVoiceNotes()
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// Closes the library before its folder is replaced (joining another
    /// device's library). Screens show nothing until `adopt(_:)`.
    func closeLibrary() {
        HandwritingQueue.shared.stop()
        stopCloudFolder()
        stopSync()
        presented = nil
        presentedPath = nil
        backend = nil
        isLoaded = false
        indexState = .empty
        tags = []
        savedSearches = []
        revision += 1
    }

    /// TestFlight and debug builds: adds the performance notebook, 50 pages of
    /// handwriting, for the check on a real iPad (docs/perf/ipad-check.md).
    func addPerfNotebook() {
        guard let backend else { return }
        DemoContent.seedPerfNotebook(backend)
        revision += 1
    }

    /// Takes over a library opened elsewhere (joined or recovered), or
    /// reopens the folder when `backend` is nil.
    func adopt(_ backend: LibraryBackend?) {
        self.backend = backend
        isLoaded = false
        load()
        revision += 1
    }

    // MARK: Index

    private func attachIndex() {
        guard let backend else { return }
        let dir = Self.indexURL
        isIndexing = true
        // Attaching a new index already reads every file; its progress shows too.
        watchIndexProgress()
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let first = (try? backend.attachIndex(cacheDir: dir.path(percentEncoded: false))) ?? .empty
            await MainActor.run { self.indexState = first }
            let status = (try? backend.reindex()) ?? first
            let tags = (try? backend.tags()) ?? []
            let savedSearches = (try? backend.listSavedSearches()) ?? []
            await MainActor.run {
                self.indexState = status
                self.tags = tags
                self.savedSearches = savedSearches
                self.isIndexing = false
                self.revision += 1
            }
        }
    }

    /// Reads the progress of the running reindex twice a second, for the
    /// sidebar card (flow 11, Library A3). A reindex that is still running
    /// after a moment is a big folder: the first one says once that the
    /// library can be used meanwhile.
    private func watchIndexProgress() {
        indexWatch?.cancel()
        indexIsSlow = false
        let started = ContinuousClock.now
        indexWatch = Task { [weak self] in
            var hinted = false
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, self.isIndexing, let backend = self.backend else {
                    self?.indexIsSlow = false
                    return
                }
                if !self.indexIsSlow { self.indexIsSlow = true }
                let box = UncheckedSendable(backend)
                if let status = await Task.detached(priority: .utility, operation: { box.value.indexStatus() }).value,
                   self.isIndexing, !status.ready {
                    self.indexState = status
                }
                if !hinted, ContinuousClock.now - started >= IndexingHint.delay, self.isIndexing {
                    hinted = true
                    if IndexingHint.claim() {
                        self.toast = LibraryToast(message: L10n.tr("Indexing. You can use the library now; search fills in as it goes."))
                    }
                }
            }
        }
    }

    /// Reads changes made outside the app; called when the app comes back.
    func reindex() {
        guard let backend, isLoaded, !isIndexing else { return }
        isIndexing = true
        watchIndexProgress()
        Task.detached(priority: .utility) {
            let status = (try? backend.reindex()) ?? .empty
            let tags = (try? backend.tags()) ?? []
            let savedSearches = (try? backend.listSavedSearches()) ?? []
            await MainActor.run {
                self.indexState = status
                self.tags = tags
                self.savedSearches = savedSearches
                self.isIndexing = false
                self.revision += 1
            }
        }
    }

    /// Call after any change: screens reload and the tag list updates.
    func changed() {
        revision += 1
        SpotlightKeeper.shared.changed()
        guard let backend else { return }
        Task.detached(priority: .utility) {
            let tags = (try? backend.tags()) ?? []
            let savedSearches = (try? backend.listSavedSearches()) ?? []
            await MainActor.run {
                self.tags = tags
                self.savedSearches = savedSearches
            }
        }
    }

    // MARK: Tags and saved searches

    @discardableResult
    func renameTag(_ oldTag: String, to newTag: String) -> TagOperationResult? {
        let cleaned = Self.cleanTagInput(newTag)
        guard !cleaned.isEmpty else {
            errorMessage = L10n.tr("Enter a tag name.")
            return nil
        }
        guard let result = perform({ try $0.renameTag(oldTag, to: cleaned) }) else { return nil }
        tags = (try? backend?.tags()) ?? tags
        show(Self.tagOperationMessage(renamed: true, result: result))
        return result
    }

    @discardableResult
    func mergeTags(from sourceTag: String, into targetTag: String) -> TagOperationResult? {
        let cleaned = Self.cleanTagInput(targetTag)
        guard !cleaned.isEmpty else {
            errorMessage = L10n.tr("Choose a tag to merge into.")
            return nil
        }
        guard let result = perform({ try $0.mergeTags(from: sourceTag, into: cleaned) }) else { return nil }
        tags = (try? backend?.tags()) ?? tags
        show(Self.tagOperationMessage(renamed: false, result: result))
        return result
    }

    @discardableResult
    func removeTag(_ tag: String, fromNote path: String) -> Bool {
        guard let removed = perform({ try $0.removeTag(tag, fromNote: path) }) else { return false }
        if removed {
            tags = (try? backend?.tags()) ?? tags
            show(L10n.tr("Tag removed from note"))
        }
        return removed
    }

    @discardableResult
    func saveSearch(_ search: SavedSearchEntry) -> SavedSearchEntry? {
        let trimmedName = search.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = L10n.tr("Enter a name for this saved search.")
            return nil
        }
        var request = search
        request.name = trimmedName
        let isUpdate = !request.id.isEmpty
        guard let saved = perform({ try $0.saveSearch(request) }) else { return nil }
        savedSearches = (try? backend?.listSavedSearches()) ?? savedSearches
        show(isUpdate ? L10n.tr("Saved search updated") : L10n.tr("Search saved"))
        return saved
    }

    @discardableResult
    func deleteSavedSearch(id: String) -> Bool {
        guard perform({ try $0.deleteSavedSearch(id: id) }) != nil else { return false }
        savedSearches = (try? backend?.listSavedSearches()) ?? savedSearches
        show(L10n.tr("Saved search deleted"))
        return true
    }

    func openSavedSearch(_ search: SavedSearchEntry) {
        searchRequest = search
        sectionRequest = .search
    }

    /// Opens the full Search view pre-filled with `query` (from Quick switcher, flow 5).
    func openSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchRequest = SavedSearchEntry(id: "", name: "", query: trimmed, folder: nil, tag: nil, kind: nil)
        showAfterClosing(.search) {}
    }

    /// Executes a Quick switcher command (flow 5).
    func runQuickCommand(_ command: QuickSwitcherCommand) {
        switch command {
        case .darkTheme:
            let next: AppTheme = AppSettings.shared.theme == .dark ? .light : .dark
            AppSettings.shared.setTheme(next)
            show(next == .dark ? L10n.tr("Dark theme on.") : L10n.tr("Light theme on."))
        case .startRecording:
            if presented != nil {
                quickCommandRequest = QuickCommandRequest(command: .startRecording)
            } else {
                sectionRequest = .voiceNotes
            }
        case .exportPDF:
            if presented != nil {
                quickCommandRequest = QuickCommandRequest(command: .exportPDF)
            } else {
                show(L10n.tr("Open a notebook or note first to export as PDF."))
            }
        case .summarizeNotebook:
            if presented != nil {
                quickCommandRequest = QuickCommandRequest(command: .summarizeNotebook)
            } else {
                show(L10n.tr("Open a notebook or note first to summarize it."))
            }
        }
    }

    nonisolated static func cleanTagInput(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("#") ? String(trimmed.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines) : trimmed
    }

    private static func tagOperationMessage(renamed: Bool, result: TagOperationResult) -> String {
        if result.skippedLockedNotes > 0 {
            return renamed
                ? L10n.tr("Tag renamed; locked notes were skipped.")
                : L10n.tr("Tags merged; locked notes were skipped.")
        }
        return renamed ? L10n.tr("Tag renamed") : L10n.tr("Tags merged")
    }

    // MARK: Opening

    /// Opens an item; `origin` names the screen it was opened from, for Back.
    /// `pageID` is a page to start at (a page index for PDFs).
    func open(
        _ entry: LibraryEntry, line: Int? = nil, from origin: String? = nil, pageID: String? = nil,
        searchBoxes: [CGRect] = []
    ) {
        guard let backend else { return }
        // An encrypted note opens only after unlocking (SYN-23), a locked
        // notebook only after Face ID or the passcode (M9, PAG-25).
        if entry.encrypted || entry.locked, entry.kind == .note || entry.kind == .notebook {
            switch backend.notebookAccess(entry.path) {
            case .open:
                break
            case .unlock:
                encryptionPrompt = .unlock(then: .open(entry))
                return
            case .authenticate:
                authenticateThenOpen(entry, line: line, from: origin, pageID: pageID, searchBoxes: searchBoxes)
                return
            }
        }
        if entry.kind != .folder {
            presentedOrigin = origin
            presentedPath = entry.path
            requestedPageID = pageID
            requestedTextLine = nil
            requestedSearchBoxes = searchBoxes
            notePosition(path: entry.path)
            dismissHandoff()
        }
        switch entry.kind {
        case .folder:
            folderRequest = entry.path
        case .note:
            presented = .note(path: entry.path, line: line)
        case .notebook:
            guard let item = entry.notebookItem else { return }
            presented = .notebook(item)
        case .file:
            // M6: database views, todo.txt and calendar.txt open in their own screens.
            if KnowledgeFile.handles(entry.path) {
                presented = .knowledge(path: entry.path)
                break
            }
            if DocumentKind(fileName: entry.path) != nil {
                presented = .document(path: entry.path)
                break
            }
            guard let url = backend.fileURL(for: entry.path) else { return }
            presented = .file(url)
        }
        try? backend.markOpened(entry.path)
        if entry.kind != .folder { RecentActivity.touch(entry.path) }
    }

    /// `-perf.openCycle` (docs/perf/measuring.md): opens the performance notebook three times, 3 s apart,
    /// and logs the time from the open to the first frame after it, which the frame counter's late
    /// frames then break down.
    private func runOpenCycle() {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard let entry = (try? backend?.listFolder("", sort: SortSpec()))?
                .first(where: { $0.kind == .notebook && $0.name == "Performance notebook" }) else { return }
            for round in 1...3 {
                let start = ContinuousClock.now
                open(entry)
                FrameClock.shared.afterNextFrame {
                    Perf.log.notice(
                        "open cycle \(round, privacy: .public): first frame after \(Perf.milliseconds(ContinuousClock.now - start), privacy: .public) ms")
                }
                try? await Task.sleep(for: .seconds(3))
                closePresented()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// The open items were brought back at launch, over a library that was never
    /// on screen: they show and close without the zoom, which would leave the
    /// library laid out under the status bar.
    var presentedAtLaunch = false

    /// Closes the editor or reader over the library: the page shrinks back into
    /// its tile (design/motion.md, "Open notebook"), which takes no touches for
    /// its 400 ms. In e-ink mode, and after a launch on the open items, at once
    /// without the system's slide down, which took no touches for about half a
    /// second (item C5).
    /// Shows `section` after `close` and the open items are gone (A5-2). With nothing covering the library the
    /// request goes out at once; otherwise it waits for `openItemsClosed`, the cover's dismissal.
    func showAfterClosing(_ section: LibrarySection, close: () -> Void) {
        let covered = presented != nil
        if covered { sectionAfterClose = section }
        close()
        if covered {
            closePresented()
        } else {
            sectionRequest = section
        }
    }

    /// Flow 13: opens the "Free up space" sheet once the open items cover has dismissed.
    func openStorageSheetAfterClosing(close: () -> Void) {
        let covered = presented != nil
        if covered { storageSheetAfterClose = true }
        close()
        if covered {
            closePresented()
        } else {
            showsStorageSheet = true
        }
    }

    /// The open items' cover has gone: a place asked for while it closed is shown now.
    func openItemsClosed() {
        if storageSheetAfterClose {
            storageSheetAfterClose = false
            showsStorageSheet = true
        }
        guard let section = sectionAfterClose else { return }
        sectionAfterClose = nil
        sectionRequest = section
    }

    func closePresented() {
        guard InkMotion.isOff || presentedAtLaunch else {
            presented = nil
            return
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { presented = nil }
    }

    func open(
        path: String, line: Int? = nil, from origin: String? = nil, pageID: String? = nil,
        searchBoxes: [CGRect] = []
    ) {
        guard let backend, let entry = try? backend.item(path) else {
            show(L10n.tr("This item is no longer in the library"))
            return
        }
        open(entry, line: line, from: origin, pageID: pageID, searchBoxes: searchBoxes)
    }

    // MARK: Changes

    @discardableResult
    func perform<T>(_ body: (LibraryBackend) throws -> T) -> T? {
        guard let backend else { return nil }
        do {
            let result = try body(backend)
            changed()
            return result
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }

    @discardableResult
    func createFolder(in parent: String, name: String? = nil) -> LibraryEntry? {
        perform { try $0.createFolder(in: parent, name: name ?? L10n.tr("New folder")) }
    }

    @discardableResult
    func createNote(in parent: String, title: String? = nil) -> LibraryEntry? {
        perform { try $0.createNote(in: parent, title: title ?? L10n.tr("Untitled")) }
    }

    @discardableResult
    func createNotebook(in parent: String) -> LibraryEntry? {
        let entry = perform { try $0.createNotebook(in: parent, title: L10n.tr("Untitled notebook")) }
        // Flow 11: the first notebook made on this device gets a hint.
        if let entry, FirstNotebook.claim() { firstNotebookPath = entry.path }
        return entry
    }

    /// The first notebook made on this device, until its editor closes.
    var firstNotebookPath: String?

    @discardableResult
    func rename(_ entry: LibraryEntry, to newName: String) -> LibraryEntry? {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != entry.name else { return entry }
        guard let renamed = perform({ try $0.rename(entry.path, to: name) }) else { return nil }
        MarkdownEditorModel.moveStoredModes(from: entry.path, to: renamed.path)
        RecentActivity.move(from: entry.path, to: renamed.path)
        let oldName = entry.name
        show(L10n.tr("Renamed")) { [weak self] in
            guard let restored = self?.perform({ try $0.rename(renamed.path, to: oldName) }) else { return }
            MarkdownEditorModel.moveStoredModes(from: renamed.path, to: restored.path)
            RecentActivity.move(from: renamed.path, to: restored.path)
        }
        return renamed
    }

    /// A new note that kept its "Untitled" name takes its first heading as
    /// its name when its editor closes.
    func nameFromHeading(_ path: String) {
        guard let backend, let renamed = try? backend.titleFromHeading(path, untitled: L10n.tr("Untitled")) else { return }
        MarkdownEditorModel.moveStoredModes(from: path, to: renamed.path)
        RecentActivity.move(from: path, to: renamed.path)
        if presentedPath == path { presentedPath = renamed.path }
        lastMoves = [PathChange(from: path, to: renamed.path)]
        changed()
    }

    @discardableResult
    func move(_ entry: LibraryEntry, to folder: String) -> LibraryEntry? {
        guard entry.parent != folder else { return entry }
        guard let moved = relocate(entry, to: folder) else { return nil }
        lastMoves = [PathChange(from: entry.path, to: moved.path)]
        showMove(to: folder, undoing: [(moved, entry.parent)])
        return moved
    }

    func move(_ entries: [LibraryEntry], to folder: String) {
        var changes: [PathChange] = []
        let moved = entries.compactMap { entry -> (LibraryEntry, String)? in
            guard entry.parent != folder, let moved = relocate(entry, to: folder) else { return nil }
            changes.append(PathChange(from: entry.path, to: moved.path))
            return (moved, entry.parent)
        }
        guard !moved.isEmpty else { return }
        lastMoves = changes
        showMove(to: folder, undoing: moved)
    }

    private func relocate(_ entry: LibraryEntry, to folder: String) -> LibraryEntry? {
        guard let moved = perform({ try $0.move(entry.path, to: folder) }) else { return nil }
        MarkdownEditorModel.moveStoredModes(from: entry.path, to: moved.path)
        RecentActivity.move(from: entry.path, to: moved.path)
        return moved
    }

    private func showMove(to folder: String, undoing moves: [(entry: LibraryEntry, origin: String)]) {
        let folderName = folder.isEmpty ? L10n.tr("All notes") : LibraryPath.lastComponent(folder)
        show(L10n.tr("Moved to \(folderName)")) { [weak self] in
            guard let self else { return }
            lastMoves = moves.reversed().compactMap { entry, origin in
                guard let restored = self.relocate(entry, to: origin) else { return nil }
                return PathChange(from: entry.path, to: restored.path)
            }
        }
    }

    func trash(_ entry: LibraryEntry) {
        guard let item = perform({ try $0.trash(entry.path) }) else { return }
        // A new note with the same name later is a new note: it doesn't keep this one's editor.
        let modes = MarkdownEditorModel.takeStoredModes(under: entry.path)
        show(L10n.tr("Moved to trash")) { [weak self] in
            guard let restored = self?.perform({ try $0.restoreTrash(id: item.id) }) else { return }
            MarkdownEditorModel.putStoredModes(modes, at: restored.path)
        }
    }

    /// Copies files picked in Files into `folder` (ORG-15, single files).
    func importFiles(_ urls: [URL], into folder: String) {
        guard let backend else { return }
        var imported = 0
        var failed: [String] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                _ = try backend.importFile(at: url.path(percentEncoded: false), into: folder)
                imported += 1
            } catch {
                failed.append(url.lastPathComponent)
            }
        }
        changed()
        if !failed.isEmpty {
            errorMessage = L10n.tr("These files could not be imported: \(failed.joined(separator: ", "))")
        } else if imported > 0 {
            show(L10n.tr("Imported \(imported) files"))
        }
    }

    func show(_ message: String, undo: (() -> Void)? = nil) {
        withInkAnimation(Tokens.Motion.toast) {
            toast = LibraryToast(message: message, actionTitle: undo == nil ? nil : L10n.tr("Undo"), action: undo)
        }
    }
}

/// Sample content for screenshots and UI tests (`-demo.seed`). Only fills an
/// empty library.
enum DemoContent {
    #if DEBUG
    /// Seed once, then relaunch without the reset and seed arguments to measure the populated library.
    static func seedPerfLibrary(_ backend: LibraryBackend) throws {
        for number in 1...120 {
            let title = "Field notes \(number)"
            let task = number == 120 ? "- [ ] Compare measurements" : ""
            try write(backend, in: "", title: title, text: "# \(title)\n\nObservations from the lake.\n\n\(task)\n")
        }
    }
    #endif

    /// The performance notebook: 50 pages of handwriting, made by the core.
    static func seedPerfNotebook(_ backend: LibraryBackend) {
        #if canImport(InksteadCore)
        guard let core = backend as? CoreLibraryBackend else { return }
        Perf.measure("seed performance notebook") { _ = try? core.library.seedPerfNotebook(pages: 50) }
        #endif
    }

    /// Flashcard decks (M7), once per library.
    static func seedStudy(_ backend: LibraryBackend) {
        guard (try? backend.item("Flashcards")) == nil else { return }
        do {
            let folder = try backend.createFolder(in: "", name: "Flashcards")
            try write(backend, in: folder.path, title: "Oscillations", text: """
                ---
                tags: [flashcards/physics/oscillations]
                ---
                # Oscillations

                What is the period of a simple pendulum for a small swing?
                ?
                T = 2π √(L / g)
                Only length and gravity. Mass does not matter.

                For small angles, sin θ ≈ ==θ== (with θ in radians).

                Frequency:::The number of oscillations per second

                Unit of frequency::Hertz (Hz)

                Damping::The loss of energy that makes the swing die out
                """)
            try write(backend, in: folder.path, title: "Cell", text: """
                #flashcards/biology/cell

                Which organelle makes most of the cell's ATP?::The mitochondrion, through cellular respiration

                Nucleus:::Holds the DNA

                The ==ribosome== makes proteins.

                Name the three parts of a nucleotide.
                ?
                - Phosphate group
                - Sugar (deoxyribose)
                - Nitrogenous base
                """)
            try write(backend, in: folder.path, title: "Arabic vocabulary", text: """
                #flashcards/arabic

                مَكْتَبَة::library, bookshop

                كِتَاب::book

                قَلَم::pen

                دَفْتَر::notebook
                """)
            let quizzes = try backend.createFolder(in: "", name: "Quizzes")
            try write(backend, in: quizzes.path, title: "Biology Ch3", text: """
                ---
                tags: [quiz]
                quiz: { shuffle: true, timeLimit: 600 }
                ---
                ## Which organelle makes ATP?
                - [ ] Ribosome
                - [x] Mitochondrion
                - [ ] Golgi apparatus

                ## The nucleus contains DNA.
                - [x] True
                - [ ] False

                ## What is the capital of Iraq?
                > Answer: Baghdad | بغداد
                """)
        } catch {
            // Sample decks are a convenience for screenshots only.
        }
    }

    static func seed(_ backend: LibraryBackend) {
        seedStudy(backend)
        defer { seedKnowledge(backend) }
        // Once per library: the School folder marks that it was seeded.
        guard (try? backend.item("School")) == nil else { return }
        do {
            let school = try backend.createFolder(in: "", name: "School")
            _ = try backend.createFolder(in: "", name: "Work")
            _ = try backend.createFolder(in: "", name: "Home")
            let labs = try backend.createFolder(in: school.path, name: "Lab notes")
            _ = try backend.createNotebook(in: school.path, title: "Physics: lectures")
            _ = try backend.createNotebook(in: "", title: "Sketchbook")

            let reader = TestSwitches.has("-demo.readerParity")
            let results = reader ? """


                > [!NOTE]
                > Measure from the pivot to the centre of the bob.

                ## Measurements

                | Length | Ten swings | Period |
                | --- | --- | --- |
                | 0.25 m | 10.1 s | 1.01 s |
                | 0.50 m | 14.2 s | 1.42 s |
                | 1.00 m | 20.0 s | 2.00 s |

                The longest string took almost twice as long as the shortest. Measure the distance to the centre of the bob before the next trial.
                """ : ""
            let arabic = reader ? """


                > [!NOTE]
                > نقيس طول الخيط من نقطة التعليق إلى مركز الكرة.

                ## تجربة البندول

                نعلّق كرة صغيرة بخيط خفيف، ثم نزيحها قليلاً عن موضع التوازن ونتركها تتحرك من دون دفع. نبدأ القياس عند عبورها المنتصف.

                - [x] تثبيت الخيط وقياس طوله
                - [ ] تسجيل زمن عشر ذبذبات
                - [ ] تكرار القياس ثلاث مرات

                ## النتائج

                | طول الخيط | زمن عشر ذبذبات |
                | --- | --- |
                | ربع متر | ١٠ ثوانٍ |
                | نصف متر | ١٤ ثانية |
                | متر واحد | ٢٠ ثانية |

                عندما زاد طول الخيط إلى أربعة أضعاف تضاعف الزمن الدوري تقريباً. سنقارن النتائج في المحاضرة المقبلة.
                """ : ""
            try write(backend, in: labs.path, title: "The pendulum", text: """
                ---
                course: Physics 2
                date: 2026-10-25
                status: Draft
                partner: Sara
                tags: [lab]
                ---
                # The pendulum

                Second lab of the mechanics unit. The setup follows [[Simple harmonic motion]] and reuses the stand from [[Lab 3 springs]]. Goal: find g from the period.

                ## Method

                - [x] Set up the stand
                - [ ] Measure each length three times
                - [ ] Keep the swing small, under 15°

                ## Result

                The period of a small swing depends only on the length: **T = 2π√(L/g)**. Damping is covered in [[Damping]].

                #lab #physics/mechanics
                """ + results)
            try write(backend, in: school.path, title: "Simple harmonic motion", text: """
                # Simple harmonic motion

                Motion where the restoring force is *proportional* to the displacement and points back to the rest position. Springs and small pendulum swings both follow it.

                > For a pendulum, ω² = g/L, which gives the period formula used in the labs.

                #lecture #physics/mechanics
                """)
            try write(backend, in: labs.path, title: "Lab 3 springs", text: """
                # Lab 3: springs

                A spring with a mass is the cleanest case of simple harmonic motion. See [[The pendulum]] for the next lab.

                #lab
                """)
            try write(backend, in: "", title: "ملاحظات المحاضرة", text: """
                # ملاحظات المحاضرة

                الحركة التوافقية البسيطة هي حركة تتناسب فيها القوة المعيدة مع الإزاحة. راجع [[Simple harmonic motion]].

                #فيزياء
                """ + arabic)
        } catch {
            // Sample content is best effort.
        }
    }

    /// Note templates and a database of the lab notes (flow 3), once per
    /// library: the templates folder marks that it was seeded. It sits in
    /// School, so the library's first screen keeps the tiles the UI tests
    /// know (a Templates tile at the top pushed Sketchbook off a portrait
    /// screen once something was pinned).
    static func seedKnowledge(_ backend: LibraryBackend) {
        guard (try? backend.item("School/Templates")) == nil, (try? backend.item("School/Lab notes")) != nil else { return }
        do {
            let templates = try backend.createFolder(in: "School", name: "Templates")
            try backend.setSetting("templates.folder", value: SyncedSetting.encode(templates.path))
            let study = try backend.createFolder(in: templates.path, name: "Study")
            let work = try backend.createFolder(in: templates.path, name: "Work")
            try write(backend, in: study.path, title: "Lab report", text: """
                ---
                course: {{prompt:Course}}
                date: {{date}}
                status: Draft
                tags: [lab]
                ---
                # {{title}}

                > [!note] Goal
                > {{cursor}}

                ## Method
                - [ ] Set up
                - [ ] Measure three times

                ## Data
                | Value | Run 1 | Run 2 | Run 3 |
                | --- | --- | --- | --- |
                |  |  |  |  |

                ## Result
                """)
            try write(backend, in: study.path, title: "Lecture notes", text: """
                ---
                course: {{prompt:Course}}
                date: {{date}}
                ---
                # {{title}}

                ## Notes
                {{cursor}}

                ## Questions

                > [!summary] Summary
                >
                """)
            try write(backend, in: work.path, title: "Meeting", text: """
                ---
                date: {{date}}
                ---
                # {{title}}

                ## Agenda
                - [ ] {{cursor}}

                ## Notes

                ## Decisions
                """)
            try write(backend, in: templates.path, title: "Weekly review", text: """
                # Week of {{date:MMM D}}

                ## Wins
                - {{cursor}}

                ## Open loops
                - [ ]

                ## Next week
                """)

            let labs = "School/Lab notes"
            try? backend.knowledge?.setNoteProperty(LibraryPath.join(labs, "Lab 3 springs.md"), key: "course", value: "Physics 2")
            for (key, value) in [("date", "2026-10-18"), ("status", "Done"), ("partner", "Sara"), ("tags", "[\"lab\"]")] {
                try? backend.knowledge?.setNoteProperty(LibraryPath.join(labs, "Lab 3 springs.md"), key: key, value: value)
            }
            let notes: [(String, String, String, String, String, Int, Int)] = [
                ("Flame tests", "Chemistry", "2026-10-23", "Draft", "Tom", 1, 5),
                ("Titration", "Chemistry", "2026-10-21", "In review", "Tom", 5, 5),
                ("Enzyme speed", "Biology", "2026-10-20", "In review", "Lina", 4, 4),
                ("Error analysis", "Physics 2", "2026-10-12", "Done", "", 3, 3),
                ("Friction on a slope", "Physics 2", "2026-10-04", "Done", "Sara", 4, 4),
                ("Lab 5 optics", "Physics 2", "2026-11-01", "Planned", "Sara", 0, 4),
                ("Osmosis in potato", "Biology", "2026-10-30", "Planned", "Lina", 0, 3),
            ]
            for (title, course, date, status, partner, done, total) in notes {
                var lines = ["---", "course: \(course)", "date: \(date)", "status: \(status)"]
                if !partner.isEmpty { lines.append("partner: \(partner)") }
                lines += ["tags: [\(course == "Physics 2" ? "lab" : course.lowercased())]", "---", "# \(title)", "", "## Method"]
                lines += (0..<total).map { "- [\($0 < done ? "x" : " ")] Step \($0 + 1)" }
                try write(backend, in: labs, title: title, text: lines.joined(separator: "\n") + "\n")
            }
            let base = try backend.knowledge?.newBase(in: labs, name: "Lab notes", scope: labs)
            if let base {
                let note = try backend.openNote(base.path)
                try note.setText("""
                    filters:
                      and:
                        - file.inFolder("School/Lab notes")
                    views:
                      - type: table
                        name: Table
                        order:
                          - file.name
                          - course
                          - status
                          - date
                          - partner
                          - tags
                      - type: kanban
                        name: Kanban
                        groupBy: status
                        order:
                          - file.name
                          - course
                          - date
                          - partner

                    """)
                try note.save()
            }
        } catch {
            // Sample content is best effort.
        }
    }

    private static func write(_ backend: LibraryBackend, in folder: String, title: String, text: String) throws {
        let entry = try backend.createNote(in: folder, title: title)
        let note = try backend.openNote(entry.path)
        try note.setText(text)
        try note.save()
    }
}

// MARK: - Recordings (M5)

extension LibraryStore {
    /// Finishes recordings a crash or a killed app left behind and says so
    /// (AUD-01, AUD-04). Runs once per library open, off the main thread.
    func repairRecordings() {
        guard let library = backend as? AudioLibraryBackend, !RecordingController.shared.isRecording else { return }
        Task.detached(priority: .utility) {
            let repaired = (try? library.repairRecordings()) ?? []
            guard !repaired.isEmpty else { return }
            await MainActor.run {
                if repaired.count == 1, let first = repaired.first {
                    self.show(AudioL10n.format(
                        "“%@” in %@ was cut off and has been repaired.", first.recording.title, LibraryPath.stem(first.notebookPath)
                    ))
                } else {
                    self.show(AudioL10n.format("%lld recordings were cut off and have been repaired.", repaired.count))
                }
            }
        }
    }

    /// Finishes voice notes a crash left behind, then starts the
    /// transcription queue (AUD-07, AUD-08).
    func repairVoiceNotes() {
        guard let library = backend as? SpeechLibraryBackend, !VoiceNoteRecorder.shared.isRecording else { return }
        Task.detached(priority: .utility) {
            let repaired = (try? library.repairVoiceNotes()) ?? []
            await MainActor.run {
                SpeechQueue.shared.attach(library)
                if repaired.count == 1 {
                    self.show(SpeechL10n.tr("A voice note was cut off and has been repaired."))
                } else if repaired.count > 1 {
                    self.show(SpeechL10n.format("%lld voice notes were cut off and have been repaired.", repaired.count))
                }
            }
        }
    }

    /// Opens the notebook of a time link and plays from its moment (AUD-02 point 8).
    func open(timeLink link: InkTimeLink, from origin: String? = nil) {
        AudioPlayer.shared.pendingLink = link
        open(path: link.notebook, from: origin)
    }
}

/// Flow 10: a scan started from the library, into `folder`.
struct ScanRequest: Identifiable, Equatable {
    let id = UUID()
    var folder: String
}

extension LibraryStore {
    /// New › Scan.
    func startScan(in folder: String) {
        guard backend != nil else { return }
        scanRequest = ScanRequest(folder: folder)
    }

    /// The scan was saved: the PDF or notebook opens (Result A1).
    func finishScan(_ saved: ScanSaved?, pages: Int) {
        scanRequest = nil
        guard let saved else { return }
        changed()
        switch saved {
        case .pdf(let entry):
            open(entry)
        case .attachment(let pdf, _):
            open(pdf)
        case .notebook(let entry, _):
            if let toast = ScanResult.notebookToast(saved, pages: pages, title: nil) {
                show(ScanResult.withReading(toast, job: ScanPictureOCR.shared.job(for: entry.path)))
                // The library's toast shows over the notebook: it says the end too.
                ScanPictureOCR.shared.announce(entry.path) { [weak self] pages in self?.show(ScanResult.readToast(pages: pages)) }
            }
            open(entry)
        case .pages:
            break
        }
    }
}
