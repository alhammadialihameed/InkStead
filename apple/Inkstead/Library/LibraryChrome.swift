// SPDX-License-Identifier: GPL-3.0-or-later

import QuickLook
import SwiftUI

/// What every shell (iPad and iPhone) puts around the library: the open
/// items full screen over it as tabs (M9), Quick Look for other files, the quick switcher,
/// errors, a device asking to be added, and a reindex when the app comes back. The toast is placed by each
/// shell and editor, above their bottom bars.
private struct LibraryChrome: ViewModifier {
    @Bindable var store: LibraryStore
    let importInDetail: Bool
    let playerInDetail: Bool

    @Environment(\.scenePhase) private var scenePhase
    /// M9: the window this is; each window keeps its own tabs.
    @Environment(\.inksteadWindow) private var window
    /// On the open iPhone Duo: where the hinge is (FoldLayout).
    @Environment(\.foldOffset) private var foldOffset
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// What the quick switcher chose; opened once its sheet is gone, since
    /// a full screen editor can't be presented while the sheet dismisses.
    @State private var switcherChoice: LibraryEntry?
    /// DOC-16 / Flow 13: links shared to Inkstead from other apps, waiting for "Save this web page".
    @State private var sharedPages: [SharedPage] = []
    @State private var sharedPage: SharedPage?
    @State private var savedShared: LibraryEntry?
    @State private var pendingShareQueue: [SharedInboxItem] = []

    /// The tabs of this device (M9).
    @State private var workspace = WorkspaceModel()
    @State private var restoredWorkspace = false
    /// Open notebook (design/motion.md): the tiles the open items grow out of.
    @Namespace private var openNamespace
    /// The open items cover the library: VoiceOver and Full Keyboard Access must not reach it (#261).
    @State private var cover = LibraryCover()

    private var showsWorkspace: Binding<Bool> {
        Binding(
            get: {
                if case .file = store.presented { return false }
                return store.presented != nil
            },
            set: { if !$0 { store.closePresented() } }
        )
    }

    /// The notebooks open in this window's tabs, the front one first.
    private var openNotebookPaths: [String] {
        let notebooks = workspace.tabs.filter { if case .notebook = $0.item { return true } else { return false } }
        let front = notebooks.filter { $0.id == workspace.active?.id }
        return (front + notebooks.filter { $0.id != workspace.active?.id }).map(\.path)
    }

    /// The startup choice is applied once per launch.
    @MainActor private static var startupApplied = false

    /// Brings back the tabs saved when the app last ran, on their front tab.
    private func restoreWorkspace(loaded: Bool) {
        guard loaded else {
            restoredWorkspace = false
            workspace = WorkspaceModel()
            return
        }
        guard !restoredWorkspace, let backend = store.backend else { return }
        restoredWorkspace = true
        InksteadWindows.prune(backend)
        workspace.window = window.id
        // M9: safe mode (PLT-14) starts without the tabs of the last run.
        if !SafeMode.active {
            workspace.restore(from: backend) { path in
                (try? backend.item(path)).flatMap(PresentedItem.init(entry:))
            }
        }
        let action = StartupRules.action(
            AppSettings.shared.startup, hasFrontTab: workspace.active != nil,
            isMainWindow: window.id == WorkspaceState.mainWindow, firstLoad: !Self.startupApplied,
            launchSheetPending: StartupRules.launchSheetPending
        )
        Self.startupApplied = true
        if let request = window.request {
            // A window opened for an item (M9) starts on it.
            store.presentedAtLaunch = true
            store.open(path: request.path, pageID: request.page)
        } else if action == .newNote {
            // Settings › General › Open at startup (flow 8).
            KnowledgeActions.shared.request = .capture(kind: KnowledgeSettings.shared.captureKind, via: "app")
        } else if action == .openFrontTab, let tab = workspace.active {
            store.presentedAtLaunch = true
            // Without Resume where you left off the notebook opens on its first page.
            store.open(path: tab.path, pageID: AppSettings.shared.resume ? tab.page : nil)
        } else if window.id != WorkspaceState.mainWindow {
            // Saved now, so the window is known to the core before its first tab.
            backend.setWorkspace(workspace.state, window: window.id)
        }
    }

    /// M9: a tab of this window was dragged into a new window.
    private func tabMovedOut(_ request: InksteadWindows.Request) {
        guard request.from == window.id, let tab = workspace.tabs.first(where: { $0.path == request.path }) else { return }
        if !workspace.close(tab.id) { store.closePresented() }
    }

    /// The tile the open items grow out of and shrink back into: the item just
    /// opened (the tabs follow it a moment later), else the front tab.
    private var openTilePath: String {
        if let presented = store.presented, presented.id != workspace.active?.item.id, let path = store.presentedPath {
            return path
        }
        return workspace.active?.path ?? store.presentedPath ?? ""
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

    /// DOC-16 & Flow 13: takes items the share extension left, only once App Lock is unlocked.
    private func takeSharedPages() {
        // The first window takes them, once; the environment's default window is that one.
        guard window.id == WorkspaceState.mainWindow else { return }
        guard AppLockController.shared.allowsSensitiveUI else { return }
        guard let backend = store.backend else { return }

        // Legacy URL-only handoff (DOC-16).
        let taken = SharedWebPages.take()
        if !taken.isEmpty {
            sharedPages += taken.map { SharedPage(address: $0, folder: nil) }
        }

        // Flow 13 Share Extension handoff (Save to folder / Add to a note…).
        let inboxItems = SharedInbox.takeAll()
        for item in inboxItems {
            switch ShareInboxHandler.process(item, backend: backend) {
            case .openWebPage(let address, let folder):
                sharedPages.append(SharedPage(address: address, folder: folder.isEmpty ? nil : folder))
            case .savedNote(let entry):
                store.changed()
                store.show(L10n.tr("Saved “\(entry.name)”"))
            case .appendedToNote(let entry):
                store.changed()
                store.show(L10n.tr("Added to “\(entry.name)”"))
            case .importFile(let url, let folder, let relativePath):
                store.importDocuments([url], into: folder)
                SharedInbox.removeStagedFile(relativePath: relativePath)
            case .needsNotePicker(let pending):
                pendingShareQueue.append(pending)
            case .skipped:
                break
            }
        }

        if store.pendingShareToNote == nil, !pendingShareQueue.isEmpty {
            store.pendingShareToNote = pendingShareQueue.removeFirst()
        }
        if sharedPage == nil { showNextSharedPage() }
    }

    private func publishShareCatalog() {
        guard window.id == WorkspaceState.mainWindow, let backend = store.backend else { return }
        let locked = !AppLockController.shared.allowsSensitiveUI
        ShareInboxHandler.publishCatalog(from: backend, locked: locked)
    }

    private func showNextSharedPage() {
        guard !sharedPages.isEmpty, let backend = store.backend else { return }
        let next = sharedPages.removeFirst()
        guard let choice = WebSaveChoice.remembered() else {
            sharedPage = next
            return
        }
        let alsoMarkdown = WebSaveChoice.rememberedAlsoMarkdown()
        Task { @MainActor in
            do {
                if choice == .note {
                    _ = try await WebNoteSaver.save(next.address, into: next.folder, backend: backend)
                    store.show(L10n.tr("Web page saved as a note."))
                } else {
                    let saved = try await DocumentImporter.saveWebPageWithOptions(
                        next.address, paper: PaperSize.forLocale, alsoSaveMarkdown: alsoMarkdown, into: next.folder, backend: backend
                    )
                    store.show(saved.note != nil ? L10n.tr("Saved as PDF and Markdown note.") : L10n.tr("Web page saved as a PDF."))
                }
                store.changed()
            } catch {
                if choice == .note, WebNoteText.failure("\(error) \(error.userMessage)") == .offline {
                    try? await WebNoteSaver.keepForLater(next.address, into: next.folder, backend: backend)
                    store.show(L10n.tr("No connection. The page is saved as a note once you're online."))
                } else {
                    // Asked instead: the sheet says what went wrong and offers the other way.
                    sharedPage = next
                    return
                }
            }
            showNextSharedPage()
        }
    }

    func body(content: Content) -> some View {
        content
            // Hidden in UIKit, not taken out of the tree: Back and the zoom back to the tile need the
            // library's views, and SwiftUI's accessibilityHidden leaves the UIKit elements under it.
            .background(HidesWindowFromAccessibility(hidden: cover.isCovered))
            .onChange(of: showsWorkspace.wrappedValue) { _, shown in
                cover.shownChanged(shown)
            }
            .environment(\.inkOpenNamespace, openNamespace)
            .overlay(alignment: .bottom) {
                if !playerInDetail { LibraryMiniPlayer(store: store).clearOfFold() }
            }
            .studyTimerOverlay(yieldsToBar: true)
            .task(id: store.backend == nil) { StudyTimer.shared.attach(store.backend) }
            .onChange(of: store.studyRevision) { _, _ in StudyTimer.shared.refresh() }
            .handoffBanner(store)
            .environment(store)
            .task {
                store.load()
                publishShareCatalog()
                takeSharedPages()
                AppLockController.shared.store = store
                BackupScheduler.shared.store = store
                BackupScheduler.shared.runIfDue()
            }
            .onChange(of: AppLockController.shared.isLocked) { _, isLocked in
                publishShareCatalog()
                if !isLocked { takeSharedPages() }
            }
            .onChange(of: store.revision) { _, _ in
                publishShareCatalog()
            }
            // Flow 11: what the first run left to say, once the library is there.
            .onChange(of: FirstRun.shared.pendingToast, initial: true) { _, message in
                guard let message else { return }
                FirstRun.shared.pendingToast = nil
                store.toast = LibraryToast(message: message)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    publishShareCatalog()
                    takeSharedPages()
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
            .fullScreenCover(isPresented: showsWorkspace, onDismiss: { store.changed(); store.openItemsClosed(); FocusMode.shared.isActive = false }) {
                WorkspaceScreen(workspace: workspace, onLibrary: store.closePresented, onEmpty: store.closePresented)
                    // The zoom from the tile would also close on a swipe down,
                    // and a finger stroke down the page is one: the open items
                    // close with Back or Library only.
                    .interactiveDismissDisabled()
                    // The open Duo: the editors take their compact form while the hinge splits the window, each
                    // bar kept to one half (docs/design-system/folds.md, step 2).
                    .environment(\.foldOffset, foldOffset)
                    .environment(\.horizontalSizeClass, foldOffset == nil ? horizontalSizeClass : .compact)
                    .environment(store)
                    .studyTimerOverlay()
                    .inkThemed()
                    .pairingRequestPrompt(store, isCovering: true)
                    // The password screens over the open items: the shell's own can't show under this cover.
                    .encryptionPrompts(store, isCovering: true)
                    .inkOpenDestination(openTilePath, in: openNamespace, fromTile: !store.presentedAtLaunch)
                    .onAppear { cover.coverAppeared(stillShown: showsWorkspace.wrappedValue) }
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
            // Flow 5: handwriting is read for search in the background once
            // the library is shown and indexed, open notebooks first.
            .onChange(of: store.isLoaded && store.indexState.ready, initial: true) { _, ready in
                if ready, let backend = store.backend { HandwritingQueue.shared.start(backend) }
            }
            .onChange(of: store.revision) { _, _ in HandwritingQueue.shared.libraryChanged() }
            .onChange(of: openNotebookPaths, initial: true) { _, paths in
                HandwritingQueue.shared.setOpen(paths, window: window.id)
            }
            // M9: the app switcher shows a blank screen while a locked notebook is open.
            .onChange(of: lockedTabOpen, initial: true) { _, open in
                AppLockController.shared.lockedNotebookOpen = open
            }
            .onReceive(NotificationCenter.default.publisher(for: InksteadWindows.tabMovedOut)) { note in
                if let request = note.object as? InksteadWindows.Request { tabMovedOut(request) }
            }
            .onReceive(NotificationCenter.default.publisher(for: InksteadWindows.windowsClosed)) { note in
                guard let closed = note.object as? [String], let backend = store.backend else { return }
                for id in closed where id != window.id { backend.closeWorkspaceWindow(id) }
            }
            .onChange(of: store.lastMoves) { _, moves in
                for move in moves { workspace.moved(from: move.from, to: move.to) }
            }
            // All notes puts New at the trailing edge in compact windows.
            .overlay(alignment: horizontalSizeClass == .compact ? .bottomLeading : .bottomTrailing) {
                if store.presented == nil, !store.hidesTabsPill, let tab = workspace.active {
                    WorkspaceTabsPill(count: workspace.tabs.count) {
                        store.open(path: tab.path, pageID: tab.page)
                    }
                    .padding(Tokens.Spacing.s4)
                    .padding(.bottom, UIDevice.current.userInterfaceIdiom == .phone ? Tokens.Spacing.s12 : 0)
                }
            }
            // Flow 10: New › Scan.
            .background {
                Color.clear.fullScreenCover(item: $store.scanRequest) { request in
                    if let backend = store.backend {
                        let session = ScanSession(origin: .library(folder: request.folder), library: backend)
                        ScanFlowView(session: session, onFinish: { saved in
                            store.finishScan(saved, pages: session.pages.count)
                        }, onImport: { store.openImport(into: request.folder) })
                        .inkThemed()
                        // Camera access off (Result A4) sits over the library.
                        .presentationBackground(.clear)
                    }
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
            .importSheet(store, inDetail: importInDetail)
            .sheet(isPresented: $store.showsAIHome) {
                if let library = store.backend, let service = libraryAI(library),
                   LumenShellPlaces.showsAIHome(lumen: LumenFlags.shared.ai, state: service.aiState) {
                    AIHome(service: service, library: library)
                        .environment(store)
                        .inkThemed()
                }
            }
            // DOC-16 / Flow 13 from Share: the link opens "Save this web page" (or is saved at once with a remembered choice).
            .sheet(item: $sharedPage, onDismiss: {
                if let entry = savedShared {
                    savedShared = nil
                    store.open(entry)
                }
                showNextSharedPage()
            }) { page in
                WebPageImportSheet(address: page.address, folder: page.folder) { savedShared = $0 }
                    .environment(store)
                    .inkThemed()
            }
            // Flow 4: Office documents choice ("A PDF to read and write on" or "A Markdown note").
            .sheet(item: $store.officeImportPrompt) { prompt in
                OfficeImportChoiceSheet(
                    prompt: prompt,
                    onImport: { choice in store.completeOfficeImport(prompt, choice: choice) },
                    onCancel: { store.cancelOfficeImport() }
                )
                .inkThemed()
            }
            // Flow 13: Share Extension "Add to a note…" picker when no note was preselected.
            .sheet(item: $store.pendingShareToNote, onDismiss: {
                if store.pendingShareToNote == nil, !pendingShareQueue.isEmpty {
                    store.pendingShareToNote = pendingShareQueue.removeFirst()
                }
            }) { item in
                ShareAddToNoteSheet(
                    item: item,
                    onPicked: { note in
                        store.pendingShareToNote = nil
                        if let backend = store.backend, ShareInboxHandler.append(item.content, to: note, backend: backend) {
                            store.changed()
                            store.show(L10n.tr("Added to “\(note.name)”"))
                        }
                    },
                    onCancel: {
                        if case .file(let relativePath, _) = item.content {
                            SharedInbox.removeStagedFile(relativePath: relativePath)
                        }
                        store.pendingShareToNote = nil
                    }
                )
                .environment(store)
                .inkThemed()
            }
            // Flow 4: Duplicate PDF detected on import ("Open existing" or "Import a copy").
            .inkAlert(
                Text("This PDF is already in your library"),
                isPresented: Binding(
                    get: { store.duplicatePDFPrompt != nil },
                    set: { if !$0 { store.cancelDuplicatePDFImport() } }
                ),
                message: Text(verbatim: store.duplicatePDFPrompt.map {
                    L10n.tr("“\($0.existing.name)” is already here. Open the existing PDF or import a copy.")
                } ?? ""),
                actions: [
                    InkAlertAction(Text("Open existing")) { store.openExistingDuplicatePDF() },
                    InkAlertAction(Text("Import a copy")) { _ = store.importDuplicatePDFCopy() },
                    InkAlertAction(Text("Cancel"), role: .cancel) { store.cancelDuplicatePDFImport() },
                ]
            )
            .pairingRequestPrompt(store)
            .knowledgeChrome(store)
            .safeAreaInset(edge: .top, spacing: 0) {
                ManyErrorsBanner(queue: AppErrorQueue.shared)
            }
            .sheet(isPresented: Binding(
                get: { AppErrorQueue.shared.showsList },
                set: { AppErrorQueue.shared.showsList = $0 }
            )) {
                ErrorListSheet(queue: AppErrorQueue.shared) {
                    store.show(L10n.tr("Details copied"))
                }
                .inkThemed()
            }
            .sheet(isPresented: $store.showsStorageSheet) {
                StorageSheet()
                    .environment(store)
                    .inkThemed()
            }
            // A sheet that can fail shows the error itself, on top (StoreErrorHosts).
            .inkAlert(
                Text("Something went wrong"),
                isPresented: Binding(
                    get: { store.errorMessage != nil && StoreErrorHosts.shared.isEmpty(for: store) },
                    set: { if !$0 { store.errorMessage = nil } }
                ),
                message: Text(verbatim: store.errorMessage ?? ""),
                actions: [
                    InkAlertAction(Text("Copy details")) {
                        let details = ErrorDetails.format(message: store.errorMessage ?? "")
                        ErrorDetails.copy(details)
                        store.show(L10n.tr("Details copied"))
                    },
                    InkAlertAction(Text("OK"), role: .cancel),
                ]
            )
            .inkAlert(
                Text(verbatim: NotebookImportL10n.tr("Notebook imported")),
                isPresented: Binding(
                    get: { store.notebookImportSummary != nil && store.errorMessage == nil },
                    set: { if !$0 { store.notebookImportSummary = nil } }
                ),
                message: Text(verbatim: store.notebookImportSummary ?? ""),
                actions: [InkAlertAction(Text("OK"), role: .cancel)]
            )
    }
}

extension View {
    func libraryChrome(_ store: LibraryStore, importInDetail: Bool = false, playerInDetail: Bool = false) -> some View {
        modifier(LibraryChrome(store: store, importInDetail: importInDetail, playerInDetail: playerInDetail))
    }
}

/// While `hidden`, the window's own content (here the library) is left out of the accessibility tree, and the
/// full-screen cover presented over it is modal for VoiceOver. Only this window: each M9 window has its own
/// library and tabs.
private struct HidesWindowFromAccessibility: UIViewRepresentable {
    let hidden: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let hidden = hidden
        // The view joins its window after the first update; the cover's controller exists once presented.
        DispatchQueue.main.async {
            guard let root = view.window?.rootViewController else { return }
            root.view.accessibilityElementsHidden = hidden
            root.presentedViewController?.view.accessibilityViewIsModal = hidden
        }
    }
}

/// Whether the library is out of VoiceOver's reach under the open items (#554): from when their cover
/// appears until they close.
struct LibraryCover: Equatable {
    private(set) var isCovered = false

    /// The cover's content appeared; `stillShown` is whether the open items are still meant to show.
    mutating func coverAppeared(stillShown: Bool) {
        // Opened and closed quickly, the cover's content can appear after the items closed.
        isCovered = stillShown
    }

    mutating func shownChanged(_ shown: Bool) {
        if !shown { isCovered = false }
    }
}

/// A link shared to Inkstead, for "Save this web page".
struct SharedPage: Identifiable {
    let id = UUID()
    var address: String
    var folder: String? = nil
}
