// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Opens a notebook and shows the editor, or an error if it can't be opened.
struct NotebookEditorScreen: View {
    let notebook: NotebookItem
    let library: LibraryBackend
    /// The place the notebook was opened from, named on Back.
    var origin: String?
    /// A page to open instead of the one last used here ("Continue", SYN-11).
    var startPageID: String?
    /// Words to box on that page, from a search hit (AUD-14).
    var searchBoxes: [CGRect] = []
    let onClose: () -> Void

    @State private var model: NotebookEditorModel?
    @State private var failure: String?

    @Environment(\.inkColors) private var colors

    var body: some View {
        let _ = EditorBodies.ran(.screen)
        Group {
            if let model {
                NotebookEditorView(model: model, backTitle: origin.map { Text(verbatim: $0) } ?? Text("Back"), onClose: close)
            } else if let failure {
                ContentUnavailableView {
                    Label("This notebook can't be opened", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: {
                    InkButton(variant: .quiet, action: onClose) { origin.map { Text(verbatim: $0) } ?? Text("Back") }
                }
                .background(colors.surface)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(colors.surface)
            }
        }
        .task {
            guard model == nil, failure == nil else { return }
            Perf.begin(Perf.Mark.openNotebook)
            defer { Perf.endAtNextFrame(Perf.Mark.openNotebook) }
            do {
                let opened = try NotebookEditorModel(library: library, notebookID: notebook.id)
                if let startPageID {
                    opened.go(toPage: startPageID)
                    if !searchBoxes.isEmpty { opened.showSearchBoxes(pageID: startPageID, boxes: searchBoxes) }
                }
                model = opened
                #if DEBUG
                EditorBodies.lastModel = opened
                #endif
            } catch {
                failure = error.userMessage
            }
        }
    }

    private func close() {
        Perf.begin(Perf.Mark.back)
        model?.flushSavesForClosing()
        onClose()
        Perf.endAtNextFrame(Perf.Mark.back)
    }
}

/// The notebook editor: title bar, the page, the tool tray and the page panel
/// (flow 2 of the prototypes).
struct NotebookEditorView: View {
    @Bindable var model: NotebookEditorModel
    let backTitle: Text
    let onClose: () -> Void

    @State private var showsPanel = false
    @State private var paperSheet: PaperSheet?
    /// The page overview (PAG-08, `e2-overview`), full screen.
    @State private var showsOverview = false
    @State private var showsNotebookSettings = false
    /// Flow 10, Capture A3: scanning pages into this notebook.
    @State private var scanning = false
    // M5: summaries and questions (AUD-16, AUD-17).
    @State private var aiSheet: AISheet?
    /// Flow 14: Settings › AI from "Turn on AI features", and the note's Views panel.
    @State private var showsAISettings = false
    @State private var showsViews = false
    @State private var viewsModel: NoteViewsModel?
    @State private var showsHistory = false
    /// The side panel: Cards from this note (LRN-16) or Listen (AUD-26).
    @State private var notePanel: NoteSidePanelItem?
    /// AUD-25: Ask during the recording.
    @State private var askRecording: AskRecordingModel?
    /// The toast on screen; one waits while the pen is down.
    @State private var shownToast: UUID?
    /// Flow 2: the notebook's PDF on its way to the share sheet.
    @State private var sharedFile: EditorShareItem?

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// On the open iPhone Duo: where the hinge is.
    @Environment(\.foldOffset) private var foldOffset
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var direction
    @State private var tips = Tips.shared
    @State private var hand = WritingHandSetting.shared
    /// Flow 11: this is the first notebook made on this device.
    @State private var isFirstNotebook = false
    /// Lumen (LumenFlags.notebook): the draggable pen tray's place, synced per device class through the core.
    @State private var lumenTray: LumenTrayState?
    /// Lumen: the inspector (Pen, Page, Info), and where its panel is on the screen (iPad).
    @State private var showsInspector = false
    @State private var inspectorFrame: CGRect?
    /// Lumen whiteboard: reserve the tool options as well as the selection bar above the tray.
    @State private var bottomBarHeight: CGFloat = 0
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @Environment(\.isEditorWarmUp) private var isWarmUp
    /// The tab this editor shows, in the workspace (M9).
    @Environment(\.workspacePane) private var pane

    private var isCompact: Bool { sizeClass == .compact }

    /// "Lock now" for a locked notebook (M9, PAG-25); nil for the others.
    private var lockNow: (() -> Void)? {
        guard let store, let path = pane?.path ?? store.presentedPath,
              store.encryption.lockedNotebooks.contains(path) else { return nil }
        return {
            model.flushSaves()
            store.lockNotebooksNow()
        }
    }

    /// Focus mode (LRN-10): the title bar and the page panel go.
    private var focused: Bool { FocusMode.shared.isActive }

    /// The notebook's Lumen chrome (LumenFlags.notebook, off by default): the draggable pen tray, the pen card, the
    /// page pill, the inspector and the title pill. Off, the editor is as it was. A whiteboard page has it with its
    /// own flag too (LumenFlags.whiteboard, A16), so the board's tray is the notebook's, at the same place.
    private var lumen: Bool { LumenFlags.shared.notebook || lumenWhiteboard }

    /// The whiteboard page's Lumen chrome (LumenFlags.whiteboard): the minimap, the zoom pill, the empty board.
    private var lumenWhiteboard: Bool { LumenFlags.shared.whiteboard && model.currentPageIsWhiteboard }

    /// The page area's width, for the whiteboard's zoom.
    @State private var deskWidth: CGFloat = 0
    @State private var boardWidth: CGFloat = 0

    var body: some View {
        let _ = EditorBodies.ran(.editor)
        // Built in stages, with `AnyView` between them: as one type the screen nests so deep that reading the type
        // can run the main thread's stack out on a device (`ViewTypeDepthTests`).
        AnyView(liveEditor)
        .modifier(CanvasEditorSheets(model: model))
        .modifier(LassoCardsHook(model: model, path: pane?.path ?? store?.presentedPath))
        // M7: the card panel beside the page and the occlusion editor.
        // Quick mode runs over the page (flow 6, Make A2), not in the panel.
        .inspector(isPresented: Binding(get: { model.cardDraft != nil && model.cardDraft?.quick != true }, set: { if !$0, model.cardDraft?.quick != true { model.endCards() } })) {
            FlashcardPanel(model: model)
                .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
        }
        // Tape A3: "Study them now" runs a session of just the tape's cards.
        .fullScreenCover(item: $model.tapeSession) { request in
            ReviewSessionView(library: model.library, request: request, onOpen: { _, _ in
                model.tapeSession = nil
            }, onOpenPage: { _, _ in
                model.tapeSession = nil
            })
            .inkThemed()
        }
        .sheet(isPresented: Binding(get: { model.occlusionDraft != nil }, set: { if !$0 { model.occlusionDraft = nil } })) {
            OcclusionEditor(model: model)
                .presentationSizing(.page)
                .inkThemed()
        }
        .onAppear {
            model.notebookPath = pane?.path ?? store?.presentedPath ?? ""
            isFirstNotebook = store?.firstNotebookPath != nil && store?.firstNotebookPath == model.notebookPath
            model.reportPresence()
            model.refreshBacklinks()
            model.reloadRecordings()
            model.refreshAudioMarks()
            model.playPendingLink()
            if !isWarmUp { model.addWaitingPhotos() }
            if LumenVoice.isOn, let store, let target = store.lumenRecording,
               target.owner == model.notebookPath, target.access == LumenAccess(store) {
                store.lumenRecording = nil
                if let recording = model.audio.recordings.first(where: { $0.id == target.id }) {
                    model.select(recording)
                    model.openAudioPanel()
                } else {
                    store.errorMessage = AudioL10n.tr("This recording is no longer in the notebook.")
                }
            }
            model.sayScanReading()
        }
        // A scan saved into this notebook was read for search (flow 10).
        .onReceive(NotificationCenter.default.publisher(for: ScanPictureOCR.finished)) { model.scanRead($0) }
        .onChange(of: model.openRequest) { _, request in
            guard let request else { return }
            model.openRequest = nil
            model.flushSaves()
            store?.open(path: request.path, from: model.title, pageID: request.pageID)
        }
        // The recording popover covers the editor and its accessibility
        // tree. Start the hold interval when the confirmation is readable.
        // Observe page-specific audio state only while a toast is pending.
        .task(id: model.toast.flatMap { model.audio.showsRecordingCard ? nil : $0.id }) {
            guard !model.audio.showsRecordingCard, let id = model.toast?.id else { return }
            await InkMotion.penLifted()
            guard !Task.isCancelled, model.toast?.id == id else { return }
            withInkAnimation(Tokens.Motion.toast) { shownToast = id }
            await InkMotion.toastHold()
            if !Task.isCancelled, model.toast?.id == id {
                withInkExit(Tokens.Motion.toast) { model.toast = nil }
            }
        }
    }

    var documentSheets: some View {
        AnyView(editorLayout)
        // Lumen: the inspector as a large sheet (iPhone).
        .sheet(isPresented: Binding(get: { lumen && isCompact && showsInspector }, set: { showsInspector = $0 })) {
            inspector(isSheet: true)
                .inkThemed()
                .presentationDetents([.large])
        }
        .onChange(of: lumenWhiteboard) { _, board in
            if board { showsPanel = false; showsInspector = false }
        }
        .task(id: lumen) {
            if lumen, lumenTray == nil { lumenTray = LumenTrayState(store: LumenTrayStores.store(for: model.library)) }
        }
        // Keep the system status bar on the themed surface above the light paper.
        .background(lumen ? NotebookPageLook.page(colors, darkPages: AppSettings.shared.darkPages) : colors.surfaceSunken,
                    ignoresSafeAreaEdges: lumen ? [.horizontal, .bottom] : .all)
        .background(lumen ? colors.surface : Color.clear)
        .sheet(isPresented: Binding(get: { showsPanel && isCompact }, set: { showsPanel = $0 })) {
            NavigationStack {
                PagePanel(model: model, onAddPage: { paperSheet = .add }, onChangePaper: { paperSheet = .change([$0]) },
                      onOverview: openOverview)
                    .navigationTitle("Pages")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            InkBarButton("Done") { showsPanel = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .inkThemed()
        }
        .sheet(item: AppLockController.shared.protectedPresentation($sharedFile, blocked: nil)) { file in
            ShareSheet(items: file.items)
        }
        // UI-28: Look up, Translate and Search the web from the lasso or a text box.
        .selectionTools($model.selectionToolCall)
        // UI-27: the font menu of the text box being typed.
        .sheet(item: $model.fontPicking) { picking in
            FontMenuSheet(library: model.library, current: picking.current, preview: model.fontPreview(picking)) { font in
                model.setTextFont(font, picking: picking)
            }
        }
        .sheet(isPresented: $showsNotebookSettings) {
            NotebookSettingsSheet(model: model)
                .inkThemed()
        }
        .fullScreenCover(isPresented: $showsOverview) {
            PageOverviewView(model: model).inkThemed()
        }
        .sheet(item: $paperSheet) { sheet in
            TemplatePickerSheet(model: model, sheet: sheet, onScan: {
                paperSheet = nil
                model.flushSaves()
                scanning = true
            })
                .inkThemed()
        }
        .fullScreenCover(isPresented: $scanning) {
            let session = ScanSession(
                origin: .notebook(id: model.notebookID, title: model.title, path: model.notebookPath, afterIndex: model.currentIndex),
                library: model.library
            )
            ScanFlowView(session: session) { saved in
                scanning = false
                guard let saved else { return }
                model.scanAdded(saved, pages: session.pages.count)
            }
            .inkThemed()
        }
    }

    var notebookPanels: some View {
        AnyView(documentSheets)
        .sheet(item: $aiSheet) { sheet in
            AISheetHost(sheet: sheet, onOpen: openSource)
                // The open Duo: Ask and the other AI sheets in one half, as Settings › AI (M12h).
                .inFoldHalf()
                .environment(\.foldOffset, foldOffset)
                .environment(store)
                .inkThemed()
        }
        // Flow 14: "Turn on AI features" opens Settings › AI, where the switch is first.
        .sheet(isPresented: $showsAISettings) {
            NavigationStack {
                AISettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            InkBarButton("Done") { showsAISettings = false }
                        }
                    }
            }
            // The open Duo: the switch's row in one half, not across the hinge (M12h).
            .inFoldHalf()
            .environment(\.foldOffset, foldOffset)
            .environment(store)
            .inkThemed()
        }
        // On iPhone the views are a sheet (f14_note_views_*_phone).
        .sheet(isPresented: Binding(get: { showsViews && isCompact && foldOffset == nil && viewsModel != nil }, set: { if !$0 { showsViews = false } })) {
            if let viewsModel {
                NoteViewsPanel(model: viewsModel, onClose: { showsViews = false })
                    .inkSheetDetents()
                    .inkThemed()
            }
        }
        .onChange(of: store?.quickCommandRequest, handleQuickCommand)
        .onChange(of: showsViews) { _, open in
            guard open else { return }
            if !isCompact { notePanel = nil }
            model.flushSaves()
            if viewsModel == nil || viewsModel?.path != model.notebookPath, let service = aiService {
                let views = NoteViewsModel(service: service, library: model.library, path: model.notebookPath)
                views.noteTitle = model.title
                views.notebookID = model.notebookID
                // Flow 14: the page in view for Copy to notes, its number, its undo, and opening a source.
                let editor = model
                views.currentPageID = { [weak editor] in editor?.currentPage?.id }
                views.pageNumber = { [weak editor] id in editor?.pages.firstIndex(where: { $0.id == id }).map { $0 + 1 } }
                views.onCopied = { [weak editor, weak views] copy in
                    editor?.viewCopied(copy) { views?.copyEdited() }
                }
                views.onUndoCopy = { [weak editor] copy in editor?.undoViewCopy(copy) }
                views.onOpenSource = { path, pageID in openViewSource(path: path, pageID: pageID) }
                // LRN-16: the editor's own Make cards on the view's file, beside the page or as a sheet; the views
                // close (one panel at a time), and a cards panel already open gives way to this one.
                views.onMakeCards = { view in
                    guard let entry = try? model.library.item(model.notebookPath) else { return }
                    model.flushSaves()
                    showsViews = false
                    Task { @MainActor in
                        notePanel = .cards(await CardsFromNoteModel.forView(view, of: entry, service: service, library: model.library))
                    }
                }
                viewsModel = views
            }
        }
        // Beside the page on iPad, a sheet on iPhone (f6-m12 "Cards from this note", f5-m12 "Listen to a note"). The
        // note's views (AUD-23) share that inspector: one column beside the page, the handwriting still in sight.
        .noteSidePanel($notePanel, isCompact: isCompact, other: showsViews && foldOffset == nil && viewsModel != nil,
                       onCloseOther: { showsViews = false }) {
            if let viewsModel {
                NoteViewsPanel(model: viewsModel, onClose: { showsViews = false })
            }
        }
        // One of the two at a time in that column.
        .onChange(of: notePanel == nil) { _, closed in if !closed, !isCompact { showsViews = false } }
        // Opened once the recording card's popover has gone.
        .sheet(item: $askRecording) { ask in
            AskRecordingPanel(model: ask, onClose: { askRecording = nil }, onPlay: { ms in
                guard let recording = model.audio.recordings.first(where: { $0.id == ask.recordingID }) else { return }
                askRecording = nil
                model.play(recording, from: ms)
            })
        }
        .sheet(isPresented: $showsHistory) {
            if let source = NotebookVersionSource(notebook: model.notebook, library: model.library, path: model.notebookPath) {
                VersionHistorySheet(source: source, onRestored: { version in
                    model.pageRestored(version.part.pageID)
                }, onCopied: { entry in
                    store?.changed()
                    store?.open(entry)
                    store?.show(HL.tr("Saved a copy as \(entry.name)"))
                })
                .inkThemed()
            }
        }
        .inkAlert(
            Text("Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(model.errorMessage ?? ""),
            actions: [
                InkAlertAction(Text("Copy details")) {
                    let details = ErrorDetails.format(message: model.errorMessage ?? "")
                    ErrorDetails.copy(details)
                    store?.show(L10n.tr("Details copied"))
                },
                InkAlertAction(Text("OK"), role: .cancel),
            ]
        )
    }

    var liveEditor: some View {
        AnyView(notebookPanels)
        .sheet(item: $model.reviewedMathLine) { line in
            LiveMathReviewSheet(line: line)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model.reviewedMathLine = nil
                model.saveNow()
            }
        }
        .onDisappear {
            guard !isWarmUp else { return }
            Tips.shared.dismiss()
            leaveFirstNotebook()
            model.library.presenceView(item: nil, page: nil)
            model.saveNow()
            model.checkpointVersions()
            model.audioEditorClosed()
        }
        // Free up space (A5-2 / Flow 13): opens the Free up space storage sheet once the cover closes.
        .modifier(EditorAudioModifiers(model: model, onFreeUpSpace: {
            if let store {
                store.openStorageSheetAfterClosing(close: onClose)
            } else {
                onClose()
            }
        }))
        // In a modifier of its own: reading the page here would rebuild the
        // whole editor on every page change.
        .modifier(EditorPageHooks(model: model, store: store, pane: pane))
        .onChange(of: store?.peers ?? [], initial: true) { _, peers in
            model.showPeers(peers)
        }
        // Follow (SYN-26): the page and the part of it the other person sees.
        .onChange(of: store?.followTarget, initial: true) { _, target in
            if let target { model.follow(target) }
        }
        .onAppear {
            model.canvas?.onViewportChanged = { [weak model] rect in model?.reportViewport(rect) }
            model.canvas?.onUserMove = { [weak store] in
                if store?.followTarget != nil { store?.unfollow() }
            }
        }
        .onChange(of: store?.remoteDocument) { _, change in
            guard let change, change.concerns(pane?.path ?? store?.presentedPath) else { return }
            if model.pullRemoteChanges() > 0 { store?.announceNewContent() }
        }
        // While sync is on, strokes from other devices also show without a
        // document event (a missed event left the page stale until reopened).
        .task(id: (store?.syncInfo.phase ?? .off) != .off) {
            guard let phase = store?.syncInfo.phase, phase != .off else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if model.pullRemoteStrokes() > 0 { store?.announceNewContent() }
            }
        }
        .onChange(of: store?.settingsRevision) { _, _ in
            model.reloadPresets()
        }
        // Read mode hides the status bar too (PAG-20).
        .statusBarHidden(model.readMode || focused)
        .persistentSystemOverlays(focused ? .hidden : .automatic)
        .overlay(alignment: .topLeading) {
            if focused {
                LeaveFocusButton().padding(Tokens.Spacing.s4)
            }
        }
        .inkAnimation(Tokens.Motion.bar, value: focused)
        .inkAnimation(Tokens.Motion.bar, value: model.find.isOpen)
        // ⌘⇧F turns focus mode on and off.
        .background {
            InkMenuItemButton("") { FocusMode.shared.isActive.toggle() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private var editorHeader: some View {
        EditorTitleBar(
            model: model, isCompact: isCompact, backTitle: backTitle, showsPanel: showsPanel,
            onBack: onClose,
            onPanel: { withInkAnimation(Tokens.Motion.panel) { showsPanel.toggle() } },
            onAddPage: { paperSheet = .add },
            onChangePaper: { if let id = model.currentPage?.id { paperSheet = .change([id]) } },
            onOverview: openOverview,
            aiService: aiService,
            onSummarize: { openAI(ask: false) },
            onAsk: { openAI(ask: true) },
            onTurnOnAI: { showsAISettings = true },
            viewsOpen: showsViews,
            onViews: { withInkAnimation(Tokens.Motion.panel) { showsViews.toggle() } },
            onHistory: {
                model.flushSaves()
                showsHistory = true
            },
            onListen: { service in
                model.flushSaves()
                notePanel = .listen(ListenModel(service: service, library: model.library, path: model.notebookPath,
                                                title: model.title, notebookID: model.notebookID))
            },
            onCardsFromNote: { service in
                model.flushSaves()
                guard let entry = try? model.library.item(model.notebookPath) else { return }
                Task { @MainActor in
                    notePanel = .cards(await CardsFromNoteModel.forNote(entry, service: service, library: model.library))
                }
            },
            onAskRecording: { service in
                guard let status = RecordingController.shared.status else { return }
                askRecording = AskRecordingModel(service: service, notePath: model.notebookPath,
                                                 recording: status.chunkPath.isEmpty ? status.id : status.chunkPath,
                                                 recordingID: status.id,
                                                 isPrivate: (try? model.library.item(model.notebookPath)).map { $0.encrypted || $0.locked } ?? true)
            },
            onLockNow: lockNow,
            onShare: shareNotebook,
            onFind: { withInkAnimation(Tokens.Motion.bar) { model.toggleFind() } },
            onNotebookSettings: { showsNotebookSettings = true },
            lumen: lumen,
            pagePillVisible: showsPageNavigation,
            inspectorOpen: showsInspector,
            onInspector: { withInkAnimation(Tokens.Motion.panel) { showsInspector.toggle() } }
        )
    }

    var editorLayout: some View {
        VStack(spacing: 0) {
            if !focused {
                editorHeader
                .zIndex(lumen ? 1 : 0)
            }
            // Flow 5: search inside this notebook, under the title bar (Search A3).
            if model.find.isOpen, !focused {
                NotebookFindBar(model: model, isCompact: isCompact)
                    .inFoldHalf()
                    .transition(.inkSlide(.top))
            }
            // Flow 9, Notify A4: opened from the reminder of a handwritten task.
            if !focused, let arrival = ReminderArrival.shared.current, arrival.pageID != nil,
               arrival.path == model.notebookPath {
                NotebookReminderBar(model: model, arrival: arrival) {
                    ReminderArrival.shared.current = nil
                    onClose()
                    KnowledgeActions.shared.tasksRevision += 1
                }
                .padding(.top, Tokens.Spacing.s2)
                .padding(.horizontal, Tokens.Spacing.s4)
                .inFoldHalf()
                .transition(.inkSlide(.top))
            }
            HStack(spacing: 0) {
                // UI-06: the panel goes to the side away from the writing hand.
                if !panelTrails { sidePanel }
                AnyView(pageArea)
                    .environment(showsLumenTray ? lumenTray : nil)
                    .padding(.trailing, lumenInspectorRoom)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { deskWidth = $0 }
                if panelTrails { sidePanel }
            }
            // Flow 14 (A14-2): on the open Duo the views fill one half, the page stays whole on the other.
            .overlay(alignment: Alignment(horizontal: FoldLayout.viewsPanelHalf(hand: hand.hand), vertical: .center)) {
                if showsViews, let width = FoldLayout.viewsPanelWidth(fold: foldOffset), let viewsModel {
                    NoteViewsPanel(model: viewsModel, onClose: { showsViews = false })
                        .frame(width: width)
                        .frame(maxHeight: .infinity)
                        .background(colors.surface)
                        .accessibilityIdentifier("views.foldHalf")
                        .transition(.inkSlide(FoldLayout.viewsPanelHalf(hand: hand.hand) == .leading ? .leading : .trailing))
                }
            }
            // Lumen: the inspector as a panel at the right of the page (iPad).
            .overlay(alignment: .trailing) {
                if lumen, showsInspector, !isCompact, !focused {
                    LumenInspectorPanel(onFrame: { inspectorFrame = $0 }) { inspector(isSheet: false) }
                        .transition(.inkSlide(.trailing, Tokens.Motion.panel))
                }
            }
        }
    }

    /// Share in the title bar: the whole notebook as a PDF.
    /// The overview covers the screen; on iPhone the Pages sheet goes first.
    private func openOverview() {
        guard isCompact, showsPanel else {
            showsOverview = true
            return
        }
        showsPanel = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showsOverview = true }
    }

    private func shareNotebook() {
        guard let url = model.notebookPDF() else { return }
        sharedFile = EditorShareItem(items: [url])
    }

    /// Flow 11: leaving the first notebook unnamed tells where it went.
    private func leaveFirstNotebook() {
        guard isFirstNotebook, let store else { return }
        store.firstNotebookPath = nil
        isFirstNotebook = false
        guard model.hasEdits, model.title == L10n.tr("Untitled notebook") else { return }
        store.toast = LibraryToast(message: L10n.tr("Saved as \(model.title). Rename it any time."))
    }

    private var panelTrails: Bool {
        HandLayout.panelTrails(hand: hand.hand, rightToLeft: direction == .rightToLeft)
    }

    /// The page panel, or the page strip that stands in for it when closed.
    @ViewBuilder private var sidePanel: some View {
        let edge = HandLayout.panelEdge(hand: hand.hand, rightToLeft: direction == .rightToLeft)
        if showsPanel && !isCompact && !focused && !lumenWhiteboard {
            if panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
            PagePanel(model: model, onAddPage: { paperSheet = .add }, onChangePaper: { paperSheet = .change([$0]) },
                      onOverview: openOverview)
                .frame(width: 300)
                .transition(.inkSlide(edge, Tokens.Motion.panel))
            if !panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
        } else if !lumen && !isCompact && !focused {
            // The page strip stands in for the closed panel (flow 2, Writing A3).
            if panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
            PageStrip(model: model, onAddPage: { paperSheet = .add }, onChangePaper: { paperSheet = .change([$0]) })
                .transition(.inkFade)
            if !panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
        }
    }

    /// On the open Duo, the half the floating tray sits in: the left one for a right hand, the right one for a
    /// left hand, whatever the language's direction.
    private var trayHalf: HorizontalAlignment {
        let physicalLeft = hand.hand != .left
        return physicalLeft == (direction == .leftToRight) ? .leading : .trailing
    }

    /// Where this device keeps the toolbar (M9); it floats on a phone.
    private var placement: ToolbarPlacement {
        PhoneLayout.placement(DisplaySettings.shared.toolbar.placement, isCompact: isCompact)
    }

    private func inspector(isSheet: Bool) -> some View {
        LumenNotebookInspector(
            model: model, isSheet: isSheet,
            onClose: { withInkAnimation(Tokens.Motion.panel) { showsInspector = false } },
            onChangePaper: { if let id = model.currentPage?.id { paperSheet = .change([id]) } },
            onAddPage: { paperSheet = .add },
            onOverview: {
                showsInspector = false
                openOverview()
            }
        )
    }

    /// Lumen: the tray is up (not while reading, replaying strokes, or, on a phone, while the selection bar takes
    /// its place).
    private var showsLumenTray: Bool {
        lumen && !model.isReadOnly && model.strokeReplay == nil && !(isCompact && !model.selection.isEmpty)
    }

    /// Lumen: the room a docked tray keeps at its edge, so the page beside it is never under the tray (review 2,
    /// notebook must-fix 2). Only a floating tray lies over the page.
    private var lumenPageInsets: EdgeInsets {
        guard showsLumenTray, let tray = lumenTray else { return EdgeInsets() }
        if lumenWhiteboard || (!model.currentPageIsWhiteboard && tray.dock == .bottom) { return EdgeInsets() }
        return LumenTrayLayout.pageInsets(tray.dock, tray: tray.traySize, margin: LumenTrayLayout.margin(compact: isCompact),
                                          folded: tray.folded, direction: direction)
    }

    private var lumenInspectorRoom: CGFloat {
        guard lumen, showsInspector, !isCompact, !focused else { return 0 }
        return LumenTrayLayout.inspectorRoom(width: deskWidth, pageInsets: lumenPageInsets)
    }

    private var floatingInspector: Bool {
        lumen && showsInspector && !isCompact && !focused && lumenInspectorRoom == 0
    }

    // Only the canvas extends under the controls. The tray and inspector keep
    // their own coordinate space, including when a search bar is open.
    private var underlap: CGFloat {
        guard lumen, !focused, lumenWhiteboard || !model.currentPageIsWhiteboard, !model.find.isOpen,
              lumenWhiteboard || lumenTray?.dock != .top, ReminderArrival.shared.current == nil else { return 0 }
        return isCompact ? 48 : 52
    }

    private var showsPageNavigation: Bool {
        guard showsLumenTray, !isCompact, !model.currentPageIsWhiteboard, model.hasCanvas, !focused,
              !floatingInspector, let tray = lumenTray, tray.dock == .bottom else { return false }
        return LumenTrayLayout.counterFits(width: deskWidth - lumenInspectorRoom - 48, tray: tray.traySize.width, counter: 156)
    }

    private var canvasInsets: UIEdgeInsets {
        var insets = LumenTrayLayout.inspectorScrollRoom(floating: floatingInspector, direction: direction)
        insets.top = underlap
        return insets
    }

    var pageArea: some View {
        ZStack(alignment: .bottom) {
            InkCanvas(model: model, inspectorInset: canvasInsets, fillsPaperWidth: lumen && !model.currentPageIsWhiteboard)
                .padding(.top, -underlap)
                .padding(LumenTrayLayout.visibleInsets(lumenPageInsets, floatingInspector: floatingInspector))
                .ignoresSafeArea(edges: .bottom)

            if !lumen, isFirstNotebook, !model.hasEdits, !model.isReadOnly {
                FirstOpenHint()
                    .inFoldHalf()
                    .padding(.top, Tokens.Spacing.s8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(.inkFade)
            }

            if lumenWhiteboard, model.hasCanvas {
                LumenWhiteboardOverlay(
                    model: model,
                    areaWidth: boardWidth,
                    showsMinimap: CanvasSettings.shared.showMinimap,
                    bottomBarHeight: bottomBarHeight
                )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.currentPageIsWhiteboard, CanvasSettings.shared.showMinimap, model.hasCanvas {
                MinimapView(model: model)
                    .padding(Tokens.Spacing.s4)
                    .padding(.bottom, model.isReadOnly ? 0 : 104)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            if lumen, !lumenWhiteboard, !model.currentPageIsWhiteboard, !focused, LumenFlags.shared.math, !model.isReadOnly {
                LumenMathHint(model: model)
            }
            if model.showsTapeCard, !focused {
                TapeCard(model: model)
                    // Full width on a phone; on the open Duo the card stays in the trailing half.
                    .frame(maxWidth: isCompact && foldOffset == nil ? .infinity : 340)
                    .padding(Tokens.Spacing.s4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(.inkFade)
            }
            EditorAudioOverlay(model: model, isCompact: isCompact)
            // M9: the toolbar docked at the top or on a side.
            if !lumen, !model.isReadOnly, model.strokeReplay == nil, placement != .floating {
                ToolTray(model: model, placement: placement)
                    // Left and right are the screen's, in Arabic too (UI-06).
                    .padding(placement == .top ? .top : placement.edge(in: direction) == .leading ? .leading : .trailing, Tokens.Spacing.s3)
                    .padding(.vertical, placement.isVertical ? Tokens.Spacing.s3 : 0)
                    .frame(
                        maxWidth: .infinity, maxHeight: .infinity,
                        alignment: placement == .top ? .top : placement.edge(in: direction) == .leading ? .leading : .trailing
                    )
            }
            if model.isPlanner {
                PlannerTodayButton(model: model)
                    .padding(Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if model.showsSqueezePalette {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { model.showsSqueezePalette = false }
                // The squeeze point is the screen's; `position` mirrors in Arabic, so the point is mirrored back
                // and the palette opens at the pen (as the tool fan does).
                GeometryReader { geo in
                    let point = model.squeezePoint ?? CGPoint(x: 200, y: 200)
                    SqueezePalette(model: model)
                        .position(direction == .rightToLeft ? CGPoint(x: geo.size.width - point.x, y: point.y) : point)
                }
                .transition(.inkPop())
            }

            VStack(spacing: Tokens.Spacing.s3) {
                // A toast waits while the pen writes, and stays until it lifts (design/motion.md, rule 4).
                if let toast = model.toast, shownToast == toast.id {
                    ToastView(toast: toast) {
                        if let perform = toast.perform { perform() } else { model.redo() }
                        model.toast = nil
                    }
                    .transition(.inkSlide(.bottom, Tokens.Motion.toast))
                }
                if model.cardDraft?.quick == true, !model.isReadOnly, !focused {
                    QuickModeBar(model: model)
                        .transition(.inkPop(anchor: .bottom))
                }
                if !model.selection.isEmpty, !model.isReadOnly {
                    LassoBar(model: model, onContinueInAsk: { aiSheet = .ask($0) })
                        .transition(.inkPop(anchor: .bottom))
                }
                // The pen box as a panel above the floating tray (flow 2, Pen settings A2). Lumen: the pen card at
                // the tray, in the tray's layer.
                if !lumen, model.showsPenBox, !isCompact, placement == .floating, !model.isReadOnly {
                    PenBoxView(model: model, asPanel: true)
                        .transition(.inkPop(anchor: .bottom))
                        // UI-06: away from a left hand.
                        .frame(maxWidth: .infinity, alignment: Alignment(
                            horizontal: HandLayout.penBoxAlignment(hand: hand.hand, rightToLeft: direction == .rightToLeft),
                            vertical: .center
                        ))
                        .padding(.horizontal, Tokens.Spacing.s4)
                }
                // The phone's recording bar and the player, above the tray (flow 5 R1, R3).
                if model.hasAudio, model.strokeReplay == nil {
                    EditorAudioBottom(model: model, isCompact: isCompact)
                }
                if let playback = model.videoPlayback {
                    VideoPiPBar(
                        playback: playback,
                        onTogglePlay: {
                            if playback.isPlaying { playback.pause() } else { playback.play() }
                        },
                        onTogglePiP: { model.toggleVideoPictureInPicture() },
                        onStop: { model.stopVideo(force: true) }
                    )
                    .transition(.inkSlide(.bottom, Tokens.Motion.bar))
                }
                if model.strokeReplay != nil {
                    // The replay bar takes the tray's place (`e2-replay`, `e2-phone-replay`).
                    StrokeReplayBar(model: model, compact: isCompact)
                        .padding(.horizontal, isCompact ? Tokens.Spacing.s3 : 0)
                        .transition(.inkSlide(.bottom, Tokens.Motion.bar))
                } else if model.isReadOnly {
                    ReadModeBar(model: model)
                } else if lumen {
                    if model.hasRailOptions, model.selection.isEmpty, !model.showsPenBox {
                        ToolOptionsBar(model: model)
                    }
                } else if isCompact {
                    // The selection bar takes the tray's place while something is selected (e2-phone-lasso).
                    if model.selection.isEmpty { PhoneToolBar(model: model) }
                } else if placement == .floating {
                    ToolTray(model: model)
                        .tipAnchor(InkTip.penSettings.anchorID)
                } else if placement.isVertical, model.hasRailOptions {
                    ToolOptionsBar(model: model)
                }
            }
            .onGeometryChange(for: CGFloat.self) { [lumenWhiteboard] geometry in
                lumenWhiteboard ? geometry.size.height : 0
            } action: { height in
                bottomBarHeight = height
            }
            .padding(.bottom, Tokens.Spacing.s4)
            .modifier(LumenTrayRoom(tray: showsLumenTray ? lumenTray : nil, isCompact: isCompact))
            // The open Duo: the tray and its bars in the half away from the writing hand, so the hand doesn't
            // cover them and they are off the hinge (docs/design-system/folds.md, step 3).
            .inFoldHalf(trayHalf)
            .inkAnimation(Tokens.Motion.popover, value: model.selection.isEmpty)
            .inkAnimation(Tokens.Motion.popover, value: model.showsPenBox)
            // The pen box panel is for pens: another tool or a selection closes it.
            .onChange(of: model.tool) { _, tool in
                if tool.pen == nil, placement == .floating || lumen { model.showsPenBox = false }
            }
            .onChange(of: model.selection.isEmpty) { _, empty in
                if !empty, placement == .floating || lumen { model.showsPenBox = false }
            }
            .inkAnimation(Tokens.Motion.bar, value: model.isReadOnly)
            .inkAnimation(Tokens.Motion.toast, value: model.toast)
            // On narrow pages the title already gives the page number.
            if showsPageNavigation {
                LumenPageNavigation(model: model, onTap: openOverview)
                    .padding(.trailing, 24)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if showsLumenTray, let tray = lumenTray {
                LumenTrayLayer(model: model, tray: tray, isCompact: isCompact,
                               inspector: showsInspector && !isCompact ? inspectorFrame : nil, floatingInspector: floatingInspector)
                    .transition(.inkFade)
            }
        }
        .editorTips(lumen: lumen ? model : nil)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { boardWidth = $0 }
        .inkAnimation(Tokens.Motion.crossfade, value: model.hasEdits)
        // Flow 2: the first-use line over the tray, once (Tips, flow 11).
        .task {
            guard !isWarmUp else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !lumenWhiteboard, !(lumen && LumenFlags.shared.math && model.liveMathMode != .off) else { return }
            if !model.isReadOnly, !model.hasEdits, lumen || (!isCompact && placement == .floating && !isFirstNotebook) {
                Tips.shared.show(.penSettings)
            }
        }
        .onChange(of: model.hasEdits) { _, edited in
            if edited { Tips.shared.dismiss(.penSettings) }
        }
        .onChange(of: model.showsPenBox) { _, open in
            if open { Tips.shared.dismiss(.penSettings) }
        }
    }

    // MARK: Summaries and questions (M5)

    private var aiService: AIService? { libraryAI(model.library) }

    /// The notebook's recognized handwriting (AUD-12) is what the core
    /// summarizes and asks about.
    private func handleQuickCommand(_ old: LibraryStore.QuickCommandRequest?, _ request: LibraryStore.QuickCommandRequest?) {
        guard let request else { return }
        store?.quickCommandRequest = nil
        switch request.command {
        case .exportPDF:
            if model.hasCanvas { model.canvasSheet = .export }
        case .startRecording:
            Task { await model.startRecording() }
        case .summarizeNotebook:
            openAI(ask: false)
        case .darkTheme:
            break
        }
    }

    private func openAI(ask: Bool) {
        guard let service = aiService, !model.notebookPath.isEmpty else { return }
        model.flushSaves()
        let path = model.notebookPath
        aiSheet = ask
            ? .ask(AIAskModel(service: service, notePath: path, folderPath: LibraryPath.parent(path)))
            : .summary(AISummaryModel(service: service, path: path))
    }

    /// A view's source: a page of this notebook beside the views, anything else opened as usual.
    private func openViewSource(path: String, pageID: String?) {
        // A recording or picture inside a notebook: the notebook, at its page.
        let file = path.range(of: ".ink/").map { String(path[..<$0.lowerBound]) + ".ink" } ?? path
        if file == model.notebookPath {
            if let pageID { model.go(toPage: pageID) }
        } else if let store {
            model.flushSaves()
            store.open(path: file, pageID: pageID)
        }
    }

    private func openSource(_ passage: AIPassage) {
        aiSheet = nil
        if passage.path == model.notebookPath, let pageID = passage.anchor.pageID {
            model.go(toPage: pageID)
        } else if let store {
            model.flushSaves()
            AISourceOpener.open(passage, store: store)
        }
    }
}

/// Which paper sheet is open: adding a page, or changing a page's paper.
enum PaperSheet: Identifiable, Hashable {
    case add
    /// The paper of one page, or of the pages chosen in the overview.
    case change([String])
    /// The notebook's paper for new pages (Notebook settings).
    case defaults

    var id: String {
        switch self {
        case .add: "add"
        case .change(let pages): "change-\(pages.joined(separator: ","))"
        case .defaults: "defaults"
        }
    }
}

// MARK: - Canvas

struct InkCanvas: UIViewRepresentable {
    let model: NotebookEditorModel
    let inspectorInset: UIEdgeInsets
    var fillsPaperWidth = false

    @Environment(\.inkColors) private var colors

    private var appearance: CanvasAppearance {
        // Every page the same light paper, in either theme (NotebookPageLook).
        let dark = AppSettings.shared.darkPages
        let page = UIColor(NotebookPageLook.page(colors, darkPages: dark))
        return CanvasAppearance(
            page: page,
            templateLine: UIColor(NotebookPageLook.templateLine(colors, darkPages: dark)),
            lasso: UIColor(colors.lasso),
            surface: fillsPaperWidth ? page : UIColor(colors.surfaceSunken)
        )
    }

    func makeUIView(context: Context) -> InkCanvasView {
        let view = InkCanvasView(frame: .zero)
        // The editor built out of sight after launch tells VoiceOver nothing.
        if context.environment.isEditorWarmUp { view.pageView.postLayoutChanged = {} }
        view.fillsPaperWidth = fillsPaperWidth
        view.inspectorInset = inspectorInset
        model.attach(view, appearance: appearance)
        return view
    }

    func updateUIView(_ view: InkCanvasView, context: Context) {
        view.fillsPaperWidth = fillsPaperWidth
        view.inspectorInset = inspectorInset
        view.pageView.audioAccent = UIColor(colors.accent)
        model.updateAppearance(appearance)
        view.updateFingerMode()
    }
}

// MARK: - Title bar

/// The title bar's two lines: "School · Page 2 of 5" and the notebook's title.
private struct EditorTitleLines: View {
    let model: NotebookEditorModel
    var compact = false

    private var context: String {
        guard compact, model.strokeReplay == nil, !model.pages.isEmpty else { return model.contextLine }
        let page = (model.visiblePageIndex ?? model.currentIndex) + 1
        return LumenNotebookStrings.tr("Page \(page) of \(model.pages.count)")
    }

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: context)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
                .accessibilityIdentifier("editor.pageNumber")
            // The bar doesn't grow: a long title ends in "…", and
            // VoiceOver reads it whole.
            Text(model.title)
                .font(.reading(compact ? .subheadline : .headline))
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
                .accessibilityIdentifier("editor.title")
        }
        // The bar is 60 pt: its two lines stop growing at the largest standard size, as the bar's buttons do (HIG:
        // Toolbars), and the Large Content Viewer shows them whole (the iPhone's largest-text audit: "Page 1 of
        // 4" clipped).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer { Text(verbatim: "\(model.contextLine)\n") + Text(model.title) }
    }
}

private struct EditorTitleBar: View {
    @Bindable var model: NotebookEditorModel
    let isCompact: Bool
    let backTitle: Text
    let showsPanel: Bool
    let onBack: () -> Void
    let onPanel: () -> Void
    let onAddPage: () -> Void
    let onChangePaper: () -> Void
    let onOverview: () -> Void
    // M5
    let aiService: AIService?
    let onSummarize: () -> Void
    let onAsk: () -> Void
    // Flow 14: "Turn on AI features" in More, and the Views button.
    let onTurnOnAI: () -> Void
    let viewsOpen: Bool
    let onViews: () -> Void
    // M8
    let onHistory: () -> Void
    /// AUD-26: Listen to the notebook.
    let onListen: (AIService) -> Void
    /// LRN-16: Make cards from this note, in the side panel.
    let onCardsFromNote: (AIService) -> Void
    /// AUD-25: Ask during the recording.
    let onAskRecording: (AIService) -> Void
    // M9
    let onLockNow: (() -> Void)?
    @Environment(\.layoutDirection) private var titleDirection
    // Flow 2: Share and Find in notebook.
    let onShare: () -> Void
    let onFind: () -> Void
    let onNotebookSettings: () -> Void
    /// Lumen (LumenFlags.notebook): the bar 52 pt on an iPad and 48 on an iPhone, the title in its pill and the
    /// buttons in an action group, and the Inspector button. Off, the bar is as it was.
    var lumen = false
    var pagePillVisible = false
    var inspectorOpen = false
    var onInspector: (() -> Void)?

    /// The workspace tab this bar belongs to: More › Open side by side (`e2-narrow`).
    @Environment(\.workspacePane) private var pane
    @Environment(\.foldOffset) private var foldOffset
    @State private var showsInfo = false
    @State private var showsMore = false
    /// AUD-22: what the AI switches show.
    @State private var aiState = AIState()
    /// What a More row runs once the menu has gone (a sheet can't open over it).
    @State private var pendingMore: (() -> Void)?
    /// The bar's width. Narrow (beside the transcript, in portrait, side by
    /// side) the study pills show their symbol only, the text box, shapes and
    /// image stay in the tray's More tools, and Notebook info and Share move
    /// into More, so Back, the title and More stay on screen.
    @State private var width: CGFloat = 1200

    @Environment(\.inkColors) private var colors
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.inkEInk) private var eink

    @Environment(\.dynamicTypeSize) private var headerTypeSize
    private var board: Bool { LumenFlags.shared.whiteboard && model.currentPageIsWhiteboard }
    private var narrow: Bool { width < 1060 }
    private var roomy: Bool { lumen && headerTypeSize.isAccessibilitySize }
    private var actionSpacing: CGFloat { roomy ? 12 : (lumen ? 0 : Tokens.Spacing.s1) }
    private var showsMath: Bool { lumen && !board && LumenFlags.shared.math && model.hasInkTools && !model.isReadOnly }
    private var wideMath: Bool { showsMath && !roomy && !isCompact && width >= 1140 }
    private var showsHistoryButtons: Bool {
        guard lumen else { return true }
        if isCompact {
            return !roomy && !recordingOnPhone && width >= 320
        }
        return width >= (roomy ? 800 : 700)
    }
    private var showsMicrophone: Bool {
        !isCompact && (!roomy || width >= 800)
    }

    /// Lumen on an iPad: the title's least width in the bar.
    static let lumenTitleWidth: CGFloat = 240

    private var recordingOnPhone: Bool {
        isCompact && LumenVoice.isOn && model.hasAudio && recorder.isRecording(in: model.notebookID)
    }

    /// The controls keep their height. While recording the title gets its own line below them.
    private var barHeight: CGFloat { lumen ? (isCompact ? 48 : 52) : 60 }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                content
                    .frame(width: geo.size.width)
                    .onAppear { width = geo.size.width }
                    .onChange(of: geo.size.width) { _, next in width = next }
            }
            .frame(height: barHeight)
            if recordingOnPhone && !board {
                Group {
                    if lumen { LumenNotebookTitle(model: model, compact: true) }
                    else { EditorTitleLines(model: model, compact: true) }
                }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .padding(.bottom, Tokens.Spacing.s2)
                    .background(lumen ? Color.clear : colors.surface)
            }
        }
    }

    private var content: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            titleGroup
                .modifier(LumenBarGroup(isOn: lumen && !isCompact))
                .beforeFold()
                .layoutPriority(1)

            Spacer(minLength: Tokens.Spacing.s2)

            if wideMath {
                LumenMathModeControl(model: model, segmented: true)
                    .modifier(LumenBarGroup(isOn: true))
                Spacer(minLength: Tokens.Spacing.s2)
            }
            if lumen, !isCompact, !model.isReadOnly, showsHistoryButtons {
                HStack(spacing: actionSpacing) { writingButtons }
                    .modifier(LumenBarGroup(isOn: true))
            }

            PresenceBar(path: model.notebookPath)
                .padding(.trailing, Tokens.Spacing.s2)

            actionGroup
                .modifier(LumenBarGroup(isOn: lumen, compact: isCompact))
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: barHeight)
        // Lumen: the pills stand on the page's own backdrop, without a line under the bar.
        .background(lumen ? Color.clear : colors.surface)
        .overlay(alignment: .bottom) {
            if !lumen { Rectangle().fill(colors.outline).frame(height: 1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor.titleBar")
        .readsAIState(aiService, into: $aiState)
        // AUD-25: a recording here feeds the live transcript while Ask can be shown and the setting is on.
        .onChange(of: wantsLiveTranscript, initial: true) { _, wanted in
            recorder.updateLiveTranscript(wanted, speech: model.speechLibrary)
        }
    }

    private var titleGroup: some View {
        // Back, Pages and the title; on the open Duo they end before the hinge.
        HStack(spacing: roomy ? 12 : Tokens.Spacing.s1) {
            BarButton(text: backTitle, id: "editor.back", action: onBack) {
                // Points the way back, so to the right in Arabic (UI-08).
                Image(systemName: "chevron.backward").font(.body.weight(.semibold))
            }
            .modifier(LumenBarGroup(isOn: lumen && isCompact, compact: true))
            if board {
                LumenBoardTitle(model: model, compact: isCompact)
                    .frame(maxWidth: isCompact ? .infinity : nil)
                    .padding(.trailing, isCompact ? 0 : Tokens.Spacing.s3)
                    .layoutPriority(1)
            } else if recordingOnPhone {
                BarButton(label: "Pages", id: "editor.pages", isOn: showsPanel, action: onPanel) {
                    InkIconView(icon: .sidebar, size: 20)
                }
            } else if lumen && isCompact {
                // The title opens Pages so the sidebar icon does not take another tap target.
                InkTapArea(action: onPanel) {
                    HStack(spacing: Tokens.Spacing.s1) {
                        if showsMath && model.liveMathMode != .off {
                            VStack(spacing: 1) {
                                // On the light page in either theme, as LumenNotebookTitle.
                                Text(verbatim: model.title).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(NotebookPageLook.text(contrast: contrast, eink: eink).onSurface)
                                    .accessibilityIdentifier("editor.title")
                                Text(verbatim: MathL10n.tr("Live math") + " · " + model.liveMathMode.title)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(NotebookPageLook.text(contrast: contrast, eink: eink).onSurfaceMuted)
                            }
                            .lineLimit(1)
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        } else {
                            LumenNotebookTitle(model: model, compact: true)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityHint(Text("Pages"))
                .accessibilityIdentifier("editor.pages")
                .layoutPriority(1)
            } else {
                BarButton(label: "Pages", id: "editor.pages", isOn: showsPanel, action: onPanel) {
                    // The bar in the icon on the side the panel opens: that comes from the writing hand, not the
                    // language (HandLayout); the drawn icon has its bar on the left.
                    InkIconView(icon: .sidebar, size: 20)
                        .scaleEffect(x: HandLayout.panelOnRight(hand: WritingHandSetting.shared.hand,
                                                                rightToLeft: titleDirection == .rightToLeft) ? -1 : 1, y: 1)
                }
                Group {
                    if lumen { LumenNotebookTitle(model: model, compact: false, pagePillVisible: pagePillVisible) }
                    else { EditorTitleLines(model: model) }
                }
                    .padding(.leading, Tokens.Spacing.s1)
                    .padding(.trailing, lumen && !narrow ? Tokens.Spacing.s3 : 0)
                    // Lumen on a wide iPad bar: room for the title before the buttons take it (about 240 pt). Not on
                    // a narrow bar (portrait, Split View), where a fixed width pushed the bar off the screen.
                    .frame(minWidth: lumen && !isCompact && !narrow ? Self.lumenTitleWidth : nil, alignment: .leading)
                    .layoutPriority(1)
            }
        }
    }

    private var actionGroup: some View {
        HStack(spacing: actionSpacing) {
            if model.hasAudio, recorder.isRecording(in: model.notebookID) {
                RecordingCapsule(recorder: recorder, isOpen: model.audio.showsRecordingCard) { model.audio.showsRecordingCard.toggle() }
                    .transition(.inkSlide(.top))
                    .popover(isPresented: $model.audio.showsRecordingCard) {
                        RecordingCard(
                            recorder: recorder,
                            onMark: model.recordingMarked,
                            onRename: { model.nameMark($0, number: $1) },
                            onStop: { Task { await model.stopRecording() } },
                            onClose: { model.audio.showsRecordingCard = false },
                            onAsk: askRecordingAllowed.map { service -> () -> Void in {
                                model.audio.showsRecordingCard = false
                                onAskRecording(service)
                            } }
                        )
                        .presentationCompactAdaptation(.popover)
                        .inkThemed()
                    }
                    .padding(.trailing, Tokens.Spacing.s1)
            } else if model.hasAudio, model.playerRecording != nil, !model.audio.panelOpen {
                // The hidden player comes back from the same place in the title bar (flow 5 R3).
                ShowPlayerCapsule(player: .shared) { model.openAudioPanel() }
                    .transition(.inkSlide(.top))
                    .padding(.trailing, Tokens.Spacing.s1)
            }

            if model.readMode {
                // Read mode: the pens are off, so the writing buttons go (e2-read).
                Text("Read only")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s2)
                    .padding(.vertical, Tokens.Spacing.s1)
                    .background(Capsule().fill(colors.surfaceSunken))
                    .accessibilityIdentifier("editor.readOnly")
            } else if !lumen {
                writingButtons
            } else if board {
                if isCompact && showsHistoryButtons { writingButtons }
                if !isCompact {
                    BarButton(text: Text(canvas: "Sticky note"), id: "board.addSticky",
                              action: { model.insertStickyNote() }) { Image(systemName: "note.text") }
                }
            } else if isCompact {
                if showsHistoryButtons { writingButtons }
                if model.hasAudio && !model.isRecordingHere && showsMicrophone { recordButton }
            } else {
                if !wideMath, let page = model.currentPage, width >= (roomy ? 1000 : 850) {
                    BarButton(label: "Bookmark this page", id: "editor.bookmark", isOn: page.bookmarked,
                              action: { model.toggleBookmark(page.id) }) {
                        Image(systemName: page.bookmarked ? "bookmark.fill" : "bookmark")
                    }
                }
                if model.hasCanvas && !wideMath { insertMenu }
                if model.hasAudio && !model.isRecordingHere && showsMicrophone { recordButton }
            }
            // What goes onto the page, grouped on a sunken track (flow 2, Writing):
            // text box, shapes and image in notebooks with the canvas, and the
            // microphone. On a phone they live in the tray and More (M9).
            // Find and Info are in More (Ali, 2026-11-26).
            if !lumen, !isCompact, !model.readMode, model.hasCanvas || model.hasAudio {
                divider
                if model.hasCanvas || !model.isRecordingHere { insertGroup }
                if model.hasAudio {
                    // Audio opens the notebook's recordings (flow 5 `recordings`); a row plays in the player.
                    BarButton(text: Text(audio: "Audio"), id: "editor.audio", isOn: model.audio.showsRecordings, action: model.showRecordings) {
                        Image(systemName: "waveform")
                    }
                    .popover(isPresented: Binding(get: { model.audio.showsRecordings && !isCompact },
                                                  set: { if !$0 { model.audio.showsRecordings = false } })) {
                        RecordingsList(model: model, player: .shared) { model.audio.showsRecordings = false }
                            .presentationCompactAdaptation(.popover)
                            .inkThemed()
                    }
                    // The transcript beside the page (flow 5, Transcript).
                    if model.speechLibrary != nil {
                        BarButton(text: Text(speech: "Transcript"), id: "editor.transcript", isOn: model.audio.showsTranscript, action: model.toggleTranscript) {
                            Image(systemName: "text.quote")
                        }
                    }
                }
                divider
            }
            // Flow 6: cards from this page (Make A1, Tape A2).
            if !lumen, !isCompact, model.hasCanvas, model.library.study != nil, !model.isReadOnly {
                StudyBarPill(key: "Lasso picks cards", systemImage: "lasso", id: "editor.lassoCards", isOn: model.lassoPicksCards, tint: .accent, iconOnly: narrow) {
                    model.toggleLassoCards()
                }
            }
            if model.tapeStrips > 0, model.library.study != nil, !lumen {
                StudyBarPill(key: "Tape", systemImage: "bandage", id: "editor.tape", isOn: model.showsTapeCard, tint: .tape, iconOnly: narrow) {
                    model.toggleTapeCard()
                }
            }
            if model.hasCanvas, !isCompact, !narrow {
                InkMenuButton {
                    InkMenuItemButton(action: onShare) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("editor.share.file")
                    InkMenuItemButton {
                        if ItemLink.copy(path: model.notebookPath, page: model.currentPage?.id) != nil {
                            model.toast = EditorToast(message: L10n.tr("Link copied"))
                        }
                    } label: {
                        Label("Copy link to this item", systemImage: "link")
                    }
                    .accessibilityIdentifier("editor.share.copyLink")
                    InkMenuItemButton {
                        model.canvasSheet = .exportPage
                    } label: {
                        Label { pageExportTitle } icon: { Image(systemName: "doc.badge.arrow.up") }
                    }
                    .accessibilityIdentifier("editor.share.exportPage")
                    InkMenuItemButton {
                        model.canvasSheet = .export
                    } label: {
                        Label("Export…", systemImage: "arrow.up.doc")
                    }
                    .accessibilityIdentifier("editor.share.export")
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.body.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("Share"))
                .accessibilityIdentifier("editor.share")
            }
            if aiService != nil, AIEntryRules.showsViews(aiState), !model.notebookPath.isEmpty, !lumen {
                // Flow 14 (AUD-23): the note's views beside the page; on a phone between Undo and More.
                BarButton(text: Text(verbatim: AIL10n.tr("Views")), id: "editor.views", isOn: viewsOpen, action: onViews) {
                    Image(systemName: "rectangle.stack").font(.body.weight(.medium))
                }
            }
            if showsMath && !wideMath {
                LumenMathModeControl(model: model, segmented: false)
            }
            if lumen, !board, let onInspector {
                // Lumen: Pen, Page and Info in one inspector.
                BarButton(text: Text(verbatim: LumenNotebookStrings.tr("Inspector")), id: "editor.inspector", isOn: inspectorOpen,
                          action: onInspector) {
                    Image(systemName: "sidebar.right").font(.body.weight(.medium))
                }
            }
            if lumen && isCompact && !model.readMode {
                InkBarButton(action: model.redo) { EmptyView() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!model.canRedo)
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
            moreMenu
                // Notebook info opens from More (e2-more; Ali 2026-11-26: Find and Info in More only).
                .popover(isPresented: $showsInfo, arrowEdge: .top) {
                    NotebookInfoPanel(model: model)
                        .presentationCompactAdaptation(.popover)
                        .inkThemed()
                }
        }
    }

    private var wantsLiveTranscript: Bool {
        RecordingController.wantsLiveTranscript(
            recording: recorder.isRecording(in: model.notebookID),
            askShown: askRecordingAllowed != nil,
            liveSetting: SpeechSettings.shared.liveTranscript,
            voiceNoteRecording: VoiceNoteRecorder.shared.isRecording
        )
    }

    private var recorder: RecordingController { .shared }

    /// The microphone (AUD-01): starts a recording, or opens its card.
    private var recordButton: some View {
        let here = recorder.isRecording(in: model.notebookID)
        return InkTapArea(pressedFill: true) {
            if here {
                model.audio.showsRecordingCard.toggle()
            } else {
                Task { await model.startRecording() }
            }
        } label: {
            Image(systemName: here ? "mic.fill" : "mic")
                .foregroundStyle(here ? colors.danger : colors.onSurface)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(here ? colors.dangerContainer : .clear))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(audio: here ? "Recording controls" : "Record"))
        .accessibilityAddTraits(here ? .isSelected : [])
        .accessibilityIdentifier("editor.record")
    }

    /// Each button is tapped in 44 pt (HIG Accessibility, Buttons); the highlight stays 38 pt,
    /// 3 pt inside the track.
    private var insertGroup: some View {
        HStack(spacing: 0) {
            // Beside the transcript the text box, shapes and image stay in
            // the tool tray's More tools; the microphone stays.
            if model.hasCanvas, narrow {
                // A narrow window (Split View, the open Duo): one Insert menu (e2-narrow).
                insertMenu
            }
            if model.hasCanvas, !narrow {
                insertButton("Text box", text: Text(canvas: "Text"), id: "editor.insert.text", icon: .text, isOn: model.tool == .text) {
                    model.selectTool(.text)
                }
                insertButton("Shapes", text: Text(canvas: "Shapes"), id: "editor.insert.shapes", icon: .shapes, isOn: model.tool == .shape) {
                    model.selectTool(.shape)
                }
                insertButton("Image", text: Text(canvas: "Image"), id: "editor.insert.image", icon: .image, isOn: false) {
                    model.canvasSheet = .photos
                }
            }
            // While this notebook records, the capsule does the microphone's job (flow 5 R5).
            if model.hasAudio, !model.isRecordingHere {
                recordButton
            }
        }
        .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var insertMenu: some View {
        InkMenuButton {
            InkMenuItemButton { model.selectTool(.text) } label: { Label { Text(canvas: "Text box") } icon: { Image(systemName: "textformat") } }
            InkMenuItemButton { model.selectTool(.shape) } label: { Label { Text(canvas: "Shapes") } icon: { Image(systemName: "square.on.circle") } }
            InkMenuItemButton { model.canvasSheet = .photos } label: { Label { Text(canvas: "Image") } icon: { Image(systemName: "photo") } }
        } label: {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(canvas: "Insert"))
        .accessibilityIdentifier("editor.insert")
    }

    private func insertButton(_ key: String, text: Text, id: String, icon: InkIcon, isOn: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(pressedFill: true, action: action) {
            InkIconView(icon: icon, size: 21)
                .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 38, height: 38)
                .inkSelected(isOn, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(text)
        .largeToolbarLabel(text)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    /// Draw with finger first (e2-write: before Undo, flow2.md "Touch input"), then Undo and Redo.
    @ViewBuilder
    private var writingButtons: some View {
        // Draw with finger, on this device, at once (#195). A phone's
        // bar has no room; its switch is in the tray.
        if !lumen, model.hasCanvas, !isCompact {
            BarButton(text: Text(canvas: "Draw with finger"), id: "editor.fingerDrawing", isOn: model.fingerDraws,
                      action: model.toggleFingerDrawing) {
                Image(systemName: "hand.draw").font(.body.weight(.medium))
            }
        }
        BarButton(label: "Undo", id: "editor.undo", action: model.undo) {
            InkIconView(icon: .undo, size: 20)
        }
        .disabled(!model.canUndo)
        .keyboardShortcut("z", modifiers: .command)
        if !lumen || !isCompact {
            BarButton(label: "Redo", id: "editor.redo", action: model.redo) {
                InkIconView(icon: .redo, size: 20)
            }
            .disabled(!model.canRedo)
            .keyboardShortcut("z", modifiers: [.command, .shift])
        }
    }

    private func nextPage() {
        if model.currentIndex + 1 < model.pages.count {
            model.go(to: model.currentIndex + 1)
        } else {
            onAddPage()
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(colors.outline)
            .frame(width: 1, height: 24)
            .padding(.horizontal, Tokens.Spacing.s1)
    }

    /// The ⋯ menu (#174, flow 2 `e2-more`): the page, how you work, the
    /// notebook, and Delete page last. A menu of 44 pt rows on an iPad, in
    /// two columns when the bar is wide; a sheet of cards on an iPhone.
    private var moreMenu: some View {
        BarButton(label: "More", id: "editor.more", isOn: showsMore, action: { showsMore.toggle() }) {
            InkIconView(icon: .more, size: 20)
        }
        .popover(isPresented: Binding(get: { showsMore && !isCompact }, set: { showsMore = $0 }), arrowEdge: .top) {
            moreContent(asSheet: false)
                .presentationCompactAdaptation(.popover)
                .inkThemed()
        }
        .sheet(isPresented: Binding(get: { showsMore && isCompact }, set: { showsMore = $0 })) {
            // Full height only (e2-phone-more): iOS 26 draws a sheet at the medium detent at about 96 %,
            // which takes the 44 pt rows under the HIG's 44 pt hit target (#284).
            // On the open Duo the sheet spans the window: its rows in the half after the fold, not across the hinge
            // (M12h Duo: every row centred on the hinge, a tap there did nothing).
            moreContent(asSheet: true)
                .inFoldHalf()
                .environment(\.foldOffset, foldOffset)
                .presentationDetents([.large])
                .inkThemed()
        }
    }

    private func moreContent(asSheet: Bool) -> some View {
        VStack(spacing: 0) {
            // A planner's dates stay on top (flow 9).
            if model.hasCanvas, model.isPlanner, !asSheet {
                HStack {
                    InkButton(CanvasL10n.tr("Today"), systemImage: "calendar", variant: .quiet) { pick { model.goToToday() } }
                    Spacer()
                    PlannerCalendarMenu(model: model)
                }
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.top, Tokens.Spacing.s3)
            }
            EditorMoreMenu(
                groups: moreGroups,
                columns: width >= 700 ? 2 : 1,
                asSheet: asSheet,
                note: aiService != nil && AIEntryRules.showsMoreNote(aiState, compact: asSheet)
                    ? Text(verbatim: AIL10n.tr(AIEntryRules.cardSentenceKey(pad: false))) : nil,
                onPick: { row in
                    switch row.kind {
                    case let .action(run): pick(run)
                    case let .toggle(_, run): run()
                    }
                },
                onDone: { showsMore = false }
            )
        }
        // An action that opens a sheet waits until the menu has gone.
        .onDisappear {
            let run = pendingMore
            pendingMore = nil
            run?()
        }
    }

    private func pick(_ run: @escaping () -> Void) {
        pendingMore = run
        showsMore = false
    }

    /// AUD-25: the service while AI and its "Ask during a recording" switch are on.
    private var askRecordingAllowed: AIService? {
        guard let aiService, aiState.enabled, aiState.features[.askRecording] ?? true else { return nil }
        return aiService
    }

    private var pageExportTitle: Text {
        if LumenFlags.shared.whiteboard, model.currentPageIsWhiteboard {
            return Text(verbatim: LumenNotebookStrings.tr("Export board"))
        }
        return Text("Export this page…")
    }

    private var moreGroups: [[MoreRow]] {
        var page: [MoreRow] = []
        // A single Lumen document has no tab strip. Library keeps this tab open.
        if lumen || LumenFlags.shared.shell {
            if let library = pane?.onLibrary {
                page.append(MoreRow(id: "editor.library", title: Text(verbatim: WSL.tr("Library")),
                                    symbol: "square.grid.2x2", kind: .action {
                    model.flushSaves()
                    library()
                }))
            }
            if let newTab = pane?.onNewTab {
                page.append(MoreRow(id: "editor.newTab", title: Text(verbatim: WSL.tr("New tab")),
                                    symbol: "plus", kind: .action(newTab)))
            }
        }
        if lumen, !showsHistoryButtons, !model.readMode {
            page.append(MoreRow(id: "editor.undo", title: Text("Undo"), symbol: "arrow.uturn.backward",
                                enabled: model.canUndo, kind: .action(model.undo)))
        }
        if lumen, isCompact || !showsHistoryButtons, !model.readMode {
            page.append(MoreRow(id: "editor.redo", title: Text("Redo"), symbol: "arrow.uturn.forward", shortcut: "⇧⌘Z",
                                enabled: model.canRedo, kind: .action(model.redo)))
        }
        if isCompact, model.hasCanvas, model.isPlanner {
            page.append(MoreRow(id: "editor.today", title: Text(verbatim: CanvasL10n.tr("Today")), symbol: "calendar",
                                kind: .action { model.goToToday() }))
        }
        if model.canFindInNotebook {
            page.append(MoreRow(id: "editor.find", title: Text("Find in notebook"), symbol: "magnifyingglass", shortcut: "⌘F",
                                kind: .action { withInkAnimation(Tokens.Motion.bar) { model.openFind() } }))
        }
        if !board, let current = model.currentPage {
            page.append(MoreRow(id: "editor.bookmark",
                                title: current.bookmarked ? Text("Remove bookmark") : Text("Bookmark this page"),
                                symbol: current.bookmarked ? "bookmark.slash" : "bookmark",
                                kind: .action { model.toggleBookmark(current.id) }))
        }
        if !board {
            page.append(MoreRow(id: "editor.addPage", title: Text("Add page"), symbol: "plus",
                                enabled: PageMenuRules.canAddPage(readMode: model.readMode), kind: .action(onAddPage)))
        }
        // Keep a route back to the other sheets in a mixed notebook.
        if !board || model.pages.count > 1 {
            page.append(MoreRow(id: "editor.overview", title: Text("Page overview"), symbol: "square.grid.2x2", kind: .action(onOverview)))
        }
        page.append(MoreRow(id: "editor.changePaper", title: Text("Change paper…"), symbol: "doc.richtext",
                            enabled: PageMenuRules.canChangePage(readOnly: model.isReadOnly), kind: .action(onChangePaper)))

        var work: [MoreRow] = []
        if lumen {
            if aiService != nil, AIEntryRules.showsViews(aiState), !model.notebookPath.isEmpty {
                work.append(MoreRow(id: "editor.views", title: Text(verbatim: AIL10n.tr("Views")),
                                    symbol: "rectangle.stack", kind: .action(onViews)))
            }
            if model.tapeStrips > 0, model.library.study != nil {
                work.append(MoreRow(id: "editor.tape", title: Text(verbatim: SL.tr("Tape")),
                                    symbol: "bandage", kind: .action(model.toggleTapeCard)))
            }
        }
        if model.hasAudio {
            if lumen ? !showsMicrophone : isCompact, !recorder.isRecording(in: model.notebookID) {
                work.append(MoreRow(id: "editor.record", title: Text(verbatim: AudioL10n.tr("Record")), symbol: "mic",
                                    kind: .action { Task { await model.startRecording() } }))
            }
            work.append(MoreRow(id: "editor.more.audio", title: Text("Recordings and transcript"), symbol: "waveform",
                                kind: .action(model.showRecordings)))
            if lumen || isCompact, model.speechLibrary != nil {
                work.append(MoreRow(id: "editor.more.transcript", title: Text(verbatim: SpeechL10n.tr("Transcript")), symbol: "text.quote",
                                    kind: .action(model.toggleTranscript)))
            }
        }
        // AUD-26: the note read aloud with the device's voices (not an AI feature; "As a conversation" is).
        if let service = aiService {
            work.append(MoreRow(id: "editor.listen", title: Text(audio: "Listen"), symbol: "speaker.wave.2",
                                kind: .action { onListen(service) }))
            // LRN-16: "Make cards from this note" (spec step 1), while AI and its card switch are on.
            if aiState.enabled, aiState.features[.generateCards] ?? true {
                work.append(MoreRow(id: "editor.cardsFromNote", title: Text(s: "Make cards from this note"),
                                    symbol: "rectangle.on.rectangle.angled", kind: .action { onCardsFromNote(service) }))
            }
        }
        // Between Recordings and Read mode, as `e2-more` has it.
        work.append(MoreRow(id: "editor.replay", title: Text("Replay strokes"), symbol: "play.circle",
                            kind: .action(model.startStrokeReplay)))
        if model.hasCanvas {
            work.append(MoreRow(id: "editor.readMode", title: model.readMode ? Text("Leave read mode") : Text("Read mode"), symbol: "book",
                                kind: .action { model.setReadMode(!model.readMode) }))
        }
        if aiService?.isOn == true {
            // Flow 5: Summarize and Ask, between Read mode and Focus mode; each behind its switch (AUD-22).
            if aiState.shows(.summaries) {
                work.append(MoreRow(id: "editor.summarize", title: Text(verbatim: AIL10n.tr("Summarize")), symbol: "sparkles", kind: .action(onSummarize)))
            }
            if aiState.shows(.ask) {
                work.append(MoreRow(id: "editor.ask", title: Text(verbatim: AIL10n.tr("Ask about this notebook")), symbol: "questionmark.bubble", kind: .action(onAsk)))
            }
        }
        if !isCompact {
            // Focus mode and Draw with finger need the iPad (e2-phone-more).
            work.append(MoreRow(id: "editor.focus", title: Text("Focus mode"), symbol: "scope",
                                kind: .action { FocusMode.shared.isActive = true }))
            // After Focus mode, as `e2-more` has it: choose what opens beside this notebook.
            if let openBeside = pane?.onOpenBeside {
                work.append(MoreRow(id: "editor.sideBySide", title: Text("Open side by side"), symbol: "rectangle.split.2x1",
                                    kind: .action(openBeside)))
            }
            if model.hasCanvas {
                work.append(MoreRow(id: "editor.more.finger", title: Text(canvas: "Draw with finger"), symbol: "hand.draw",
                                    kind: .toggle(isOn: model.fingerDraws, model.toggleFingerDrawing)))
            }
        }
        if lumen && isCompact && model.hasCanvas {
            work.append(MoreRow(id: "editor.more.finger", title: Text(canvas: "Draw with finger"), symbol: "hand.draw",
                                kind: .toggle(isOn: model.fingerDraws, model.toggleFingerDrawing)))
        }
        if lumen || isCompact, model.hasCanvas, model.library.study != nil, !model.isReadOnly {
            // On a phone the study pills of the bar live here (flow 6).
            work.append(MoreRow(id: "editor.lassoCards", title: Text(verbatim: SL.tr("Lasso picks cards")), symbol: "lasso",
                                kind: .toggle(isOn: model.lassoPicksCards, model.toggleLassoCards)))
            if model.tapeStrips > 0 {
                work.append(MoreRow(id: "editor.tapeCards", title: Text(verbatim: SL.tr("Make \(model.tapeStrips) occlusion cards from tape")),
                                    symbol: "rectangle.dashed", kind: .action(model.occlusionFromTape)))
            }
        }

        var notebook: [MoreRow] = []
        if model.hasCanvas, model.hasPaperOptions {
            notebook.append(MoreRow(id: "editor.more.settings", title: Text("Notebook settings"), symbol: "gearshape", kind: .action(onNotebookSettings)))
        }
        notebook.append(MoreRow(id: "editor.more.info", title: Text("Info"), symbol: "info.circle", kind: .action { showsInfo = true }))
        if model.hasHistory {
            notebook.append(MoreRow(id: "editor.history", title: Text(history: "Version history"), symbol: "clock.arrow.circlepath", kind: .action(onHistory)))
        }
        if model.hasCanvas, isCompact || narrow {
            notebook.append(MoreRow(id: "editor.share", title: Text("Share"), symbol: "square.and.arrow.up.on.square", kind: .action(onShare)))
        }
        if !model.notebookPath.isEmpty {
            notebook.append(MoreRow(id: "editor.copyLink", title: Text("Copy link to this item"), symbol: "link", kind: .action {
                if ItemLink.copy(path: model.notebookPath, page: model.currentPage?.id) != nil {
                    model.toast = EditorToast(message: L10n.tr("Link copied"))
                }
            }))
        }
        if model.hasCanvas {
            notebook.append(MoreRow(id: "editor.exportThisPage", title: pageExportTitle, symbol: "doc.badge.arrow.up",
                                    kind: .action { model.canvasSheet = .exportPage }))
            notebook.append(MoreRow(id: "editor.exportPDF", title: Text("Export…"), symbol: "square.and.arrow.up",
                                    kind: .action { model.canvasSheet = .export }))
        }
        if let onLockNow {
            notebook.append(MoreRow(id: "editor.lockNow", title: Text("Lock now"), symbol: "lock.shield", kind: .action(onLockNow)))
        }

        var groups = [page, work, notebook].filter { !$0.isEmpty }
        if aiService != nil, AIEntryRules.showsTurnOnRow(aiState) {
            // Flow 14 (`f14_notebook_menu_turn_on_ai_features_phone`): the first row while AI is off.
            groups.insert([MoreRow(id: "editor.turnOnAI", title: Text(verbatim: AIL10n.tr("Turn on AI features")), symbol: "sparkles",
                                   kind: .action(onTurnOnAI))], at: 0)
        }
        if !board, let current = model.currentPage {
            // Dimmed on the only page (note menu T5).
            groups.append([MoreRow(id: "editor.deletePage", title: Text("Delete page"), symbol: "trash", destructive: true,
                                   enabled: PageMenuRules.canDelete(pages: model.pages.count)
                                       && PageMenuRules.canChangePage(readOnly: model.isReadOnly),
                                   kind: .action { model.deletePage(current.id) })])
        }
        return groups
    }
}

/// Keep the floating groups above the canvas without sampling the page behind them.
private struct LumenBarGroup: ViewModifier {
    let isOn: Bool
    var compact = false

    func body(content: Content) -> some View {
        if isOn {
            content
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(.horizontal, compact ? 2 : 4)
                .frame(minHeight: compact ? 48 : 52)
                .modifier(LumenWritingSurface(shape: Capsule()))
        } else {
            content
        }
    }
}

/// A 44 pt title bar button with an optional pressed state.
private struct BarButton<Label: View>: View {
    let label: Text
    let id: String
    var isOn = false
    let action: () -> Void
    @ViewBuilder let content: () -> Label

    init(label: LocalizedStringKey, id: String, isOn: Bool = false, action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Label) {
        self.init(text: Text(label), id: id, isOn: isOn, action: action, content: content)
    }

    init(text: Text, id: String, isOn: Bool = false, action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Label) {
        self.label = text
        self.id = id
        self.isOn = isOn
        self.action = action
        self.content = content
    }

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        InkTapArea(pressedFill: true, action: action) {
            content()
                .foregroundStyle(isOn ? colors.onAccentContainer : (isEnabled ? colors.onSurface : colors.onSurfaceDisabled))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .inkSelected(isOn, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Flow 6: with "Lasso picks cards" on, a lasso opens the card panel; Study's
/// "Make cards" opens a notebook with it on.
private struct LassoCardsHook: ViewModifier {
    let model: NotebookEditorModel
    let path: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: model.canvasSelection) { _, _ in model.lassoPickedCard() }
            .onAppear {
                if let pending = CardLasso.pending, pending == path {
                    CardLasso.pending = nil
                    model.toggleLassoCards()
                }
            }
    }
}

/// A named button of the title bar for the study tools (flow 6): "Lasso
/// picks cards" on the accent's container, "Tape" on the tape's yellow.
private struct StudyBarPill: View {
    enum Tint { case accent, tape }
    let key: LocalizedStringKey
    let systemImage: String
    let id: String
    let isOn: Bool
    let tint: Tint
    /// Beside the transcript the bar has no room for the name.
    var iconOnly = false
    let action: () -> Void
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        InkTapArea(pressedFill: true, action: action) {
            // At the accessibility sizes the bar has no room for the name:
            // the symbol alone, read by its name.
            Group {
                if typeSize.isAccessibilitySize || iconOnly {
                    Image(systemName: systemImage)
                } else {
                    Label { Text(s: key).lineLimit(1) } icon: { Image(systemName: systemImage) }
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isOn ? (tint == .tape ? Tokens.Ink.inkBlack : colors.onAccentContainer) : colors.onSurface)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .inkSelected(isOn, in: RoundedRectangle(cornerRadius: 10, style: .continuous),
                         selectedFill: tint == .tape ? TapeStripTokens.fill(colors) : nil)
            // Tapped in 44 pt; the pill stays 36 pt.
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .fixedSize()
        .accessibilityLabel(Text(s: key))
        .largeToolbarLabel(Text(s: key))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

// MARK: - Toast and selection bar

struct ToastView: View {
    let toast: EditorToast
    /// The action's id: the editor's, or the overview's over it.
    var actionID = "editor.toast.action"
    let onAction: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(toast.message)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: LumenExtras.isOn)
            if let action = toast.actionTitle {
                InkTapArea(action: onAction) { Text(action) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LumenToastLook.action(colors, classic: colors.accentContainer))
                    .accessibilityIdentifier(actionID)
            }
        }
        .foregroundStyle(colors.surface)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .lumenToastFrame()
        .background(Capsule().fill(colors.onSurface))
        // The message and its action (Undo) stay apart, so the action is a button of its own.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor.toast")
    }
}

private struct SelectionBar: View {
    let model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            Text(CanvasL10n.format("%lld strokes", model.selection.count))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.horizontal, Tokens.Spacing.s3)
            Rectangle().fill(colors.outline).frame(width: 1, height: 28)
            InkTapArea(role: .destructive, action: model.deleteSelection) {
                Label("Delete", systemImage: "trash")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.danger)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("selection.delete")
            InkTapArea(action: model.clearSelection) {
                Text("Done")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("selection.done")
        }
        .padding(.horizontal, Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1) // outline-ok: the edge of a floating card; its controls have their own
        )
    }
}

/// What follows the open page: the workspace pane or the library remembers
/// it, others see it (presence), and authors' colors follow it. A view
/// modifier of its own, so a page change updates this and not the whole
/// editor (#180).
private struct EditorPageHooks: ViewModifier {
    let model: NotebookEditorModel
    let store: LibraryStore?
    let pane: WorkspacePaneContext?

    func body(content: Content) -> some View {
        let _ = EditorBodies.ran(.pageHooks)
        let synced: WorkspaceScrollSync? = pane?.syncedScroll
        content
            .onChange(of: model.isReadOnly) { if model.isReadOnly { model.reviewedMathLine = nil } }
            .onChange(of: model.currentPage?.id, initial: true) { _, id in
                if let pane {
                    pane.onPage(id)
                    if let id, let idx = model.pages.firstIndex(where: { $0.id == id }), model.pages.count > 1 {
                        pane.onScrollFraction?(Double(idx) / Double(model.pages.count - 1))
                    }
                } else {
                    store?.notePosition(pageID: id)
                }
                model.reportPresence()
            }
            .onChange(of: synced) { _, sync in
                guard let sync, let tabID = pane?.tabID, sync.sourceTabID != tabID, model.pages.count > 1 else { return }
                let maxIndex = model.pages.count - 1
                let scaled = (sync.fraction * Double(maxIndex)).rounded()
                let targetIndex = min(max(Int(scaled), 0), maxIndex)
                let targetID = model.pages[targetIndex].id
                if model.currentPage?.id != targetID {
                    model.canvasOpenPage(targetID)
                }
            }
            .onChange(of: "\(store?.showAuthors ?? false)|\(store?.authorsRevision ?? 0)|\(model.currentPage?.id ?? "")", initial: true) { _, _ in
                model.showAuthors(store?.showAuthors ?? false)
            }
    }
}

/// Lumen: room under the bars at the bottom of the page (toasts, the selection bar) for a tray docked there. Its own
/// modifier, so a change of the tray's size draws only this again.
private struct LumenTrayRoom: ViewModifier {
    let tray: LumenTrayState?
    let isCompact: Bool

    func body(content: Content) -> some View {
        let room: CGFloat = if let tray, tray.dock == .bottom, !tray.folded {
            tray.traySize.height + LumenTrayLayout.margin(compact: isCompact)
        } else {
            0
        }
        content.padding(.bottom, room)
    }
}

/// Keep the counter beside a bottom tray, or just above it in a narrow pane.
extension LumenTrayLayout {
    static func counterFits(width: CGFloat, tray: CGFloat, counter: CGFloat) -> Bool {
        tray > 0 && counter > 0 && width >= tray + 2 * (counter + Tokens.Spacing.s2)
    }
}

private struct LumenMathModeControl: View {
    let model: NotebookEditorModel
    let segmented: Bool
    @Environment(\.inkColors) private var colors

    var body: some View {
        let selection = Binding(get: { model.liveMathMode }, set: model.setLiveMathMode)
        Group {
            ViewThatFits(in: .horizontal) {
                if segmented {
                    // Measure translated titles before choosing the full toolbar.
                    HStack(spacing: Tokens.Spacing.s2) {
                        Label { Text(math: "Live math") } icon: { Image(systemName: "function") }
                            .font(.subheadline.weight(.semibold))
                        InkSegmentedControl(Text(math: "Live math"), selection: selection,
                                            segments: LiveMathMode.allCases.map { mode in
                            InkSegment(mode, Text(verbatim: mode.title))
                        })
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, Tokens.Spacing.s2)
                }
                InkMenuButton {
                    InkPicker(selection: selection, kind: .inline) {
                        ForEach(LiveMathMode.allCases, id: \.self) { mode in
                            Text(verbatim: mode.title).tag(mode)
                        }
                    } label: { Text(math: "Live math") }
                } label: {
                    Image(systemName: "function")
                        .foregroundStyle(model.liveMathMode == .off ? colors.onSurface : colors.accent)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(math: "Live math"))
                .accessibilityValue(Text(verbatim: model.liveMathMode.title))
            }
        }
        .accessibilityIdentifier("editor.mathMode")
    }
}
