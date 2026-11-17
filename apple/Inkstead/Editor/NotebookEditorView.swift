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
        Group {
            if let model {
                NotebookEditorView(model: model, backTitle: origin.map { Text(verbatim: $0) } ?? Text("Back"), onClose: close)
            } else if let failure {
                ContentUnavailableView {
                    Label("This notebook can't be opened", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: {
                    Button(action: onClose) { origin.map { Text(verbatim: $0) } ?? Text("Back") }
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
            } catch {
                failure = error.userMessage
            }
        }
    }

    private func close() {
        Perf.begin(Perf.Mark.back)
        model?.flushSaves()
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
    @State private var showsNotebookSettings = false
    /// Flow 10, Capture A3: scanning pages into this notebook.
    @State private var scanning = false
    // M5: summaries and questions (AUD-16, AUD-17).
    @State private var aiSheet: AISheet?
    @State private var showsHistory = false
    /// The toast on screen; one waits while the pen is down.
    @State private var shownToast: UUID?
    /// Flow 2: the notebook's PDF on its way to the share sheet.
    @State private var sharedFile: EditorShareItem?

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var direction
    @State private var tips = Tips.shared
    @State private var hand = WritingHandSetting.shared
    /// Flow 11: this is the first notebook made on this device.
    @State private var isFirstNotebook = false
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?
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

    var body: some View {
        VStack(spacing: 0) {
            if !focused {
            EditorTitleBar(
                model: model, isCompact: isCompact, backTitle: backTitle, showsPanel: showsPanel,
                onBack: onClose,
                onPanel: { withInkAnimation(Tokens.Motion.panel) { showsPanel.toggle() } },
                onAddPage: { paperSheet = .add },
                onChangePaper: { if let id = model.currentPage?.id { paperSheet = .change(id) } },
                aiService: aiService,
                onSummarize: { openAI(ask: false) },
                onAsk: { openAI(ask: true) },
                onHistory: {
                    model.flushSaves()
                    showsHistory = true
                },
                onLockNow: lockNow,
                onShare: shareNotebook,
                onFind: { withInkAnimation(Tokens.Motion.bar) { model.toggleFind() } },
                onNotebookSettings: { showsNotebookSettings = true }
            )
            }
            // Flow 5: search inside this notebook, under the title bar (Search A3).
            if model.find.isOpen, !focused {
                NotebookFindBar(model: model, isCompact: isCompact)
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
                .transition(.inkSlide(.top))
            }
            HStack(spacing: 0) {
                // UI-06: the panel goes to the side away from the writing hand.
                if !panelTrails { sidePanel }
                pageArea
                if panelTrails { sidePanel }
            }
        }
        .background(colors.surfaceSunken)
        .sheet(isPresented: Binding(get: { showsPanel && isCompact }, set: { showsPanel = $0 })) {
            NavigationStack {
                PagePanel(model: model, onAddPage: { paperSheet = .add }, onChangePaper: { paperSheet = .change($0) })
                    .navigationTitle("Pages")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsPanel = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .inkThemed()
        }
        .sheet(item: $sharedFile) { file in
            ShareSheet(items: file.items)
        }
        .sheet(isPresented: $showsNotebookSettings) {
            NotebookSettingsSheet(model: model)
                .inkThemed()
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
        .sheet(item: $aiSheet) { sheet in
            AISheetHost(sheet: sheet, onOpen: openSource)
                .environment(store)
                .inkThemed()
        }
        .sheet(isPresented: $showsHistory) {
            if let source = NotebookVersionSource(notebook: model.notebook) {
                VersionHistorySheet(source: source) { version in
                    model.pageRestored(version.part.pageID)
                }
                .inkThemed()
            }
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.saveNow() }
        }
        .onDisappear {
            Tips.shared.dismiss()
            leaveFirstNotebook()
            model.library.presenceView(item: nil, page: nil)
            model.saveNow()
            model.checkpointVersions()
            model.audioEditorClosed()
        }
        .modifier(EditorAudioModifiers(model: model))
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
            Button("") { FocusMode.shared.isActive.toggle() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .opacity(0)
                .accessibilityHidden(true)
        }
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
        .task(id: model.toast?.id) {
            guard let id = model.toast?.id else { return }
            await InkMotion.penLifted()
            withInkAnimation(Tokens.Motion.toast) { shownToast = id }
            await InkMotion.toastHold()
            if model.toast?.id == id {
                withInkExit(Tokens.Motion.toast) { model.toast = nil }
            }
        }
    }

    /// Share in the title bar: the whole notebook as a PDF.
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
        if showsPanel && !isCompact && !focused {
            if panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
            PagePanel(model: model, onAddPage: { paperSheet = .add }, onChangePaper: { paperSheet = .change($0) })
                .frame(width: 300)
                .transition(.inkSlide(edge, Tokens.Motion.panel))
            if !panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
        } else if !isCompact && !focused {
            // The page strip stands in for the closed panel (flow 2, Writing A3).
            if panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
            PageStrip(model: model, onAddPage: { paperSheet = .add })
                .transition(.inkFade)
            if !panelTrails { Rectangle().fill(colors.outline).frame(width: 1) }
        }
    }

    /// Where this device keeps the toolbar (M9); it floats on a phone.
    private var placement: ToolbarPlacement {
        PhoneLayout.placement(DisplaySettings.shared.toolbar.placement, isCompact: isCompact)
    }

    private var pageArea: some View {
        ZStack(alignment: .bottom) {
            InkCanvas(model: model)
                .ignoresSafeArea(edges: .bottom)

            if isFirstNotebook, !model.hasEdits, !model.isReadOnly {
                FirstOpenHint()
                    .padding(.top, Tokens.Spacing.s8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(.inkFade)
            }

            if model.currentPageIsWhiteboard, CanvasSettings.shared.showMinimap, model.hasCanvas {
                MinimapView(model: model)
                    .padding(Tokens.Spacing.s4)
                    .padding(.bottom, model.isReadOnly ? 0 : 104)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            if model.showsTapeCard, !focused {
                TapeCard(model: model)
                    .frame(maxWidth: isCompact ? .infinity : 340)
                    .padding(Tokens.Spacing.s4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(.inkFade)
            }
            EditorAudioOverlay(model: model, isCompact: isCompact)
            // M9: the toolbar docked at the top or on a side.
            if !model.isReadOnly, placement != .floating {
                ToolTray(model: model, placement: placement)
                    .padding(placement == .top ? .top : placement == .left ? .leading : .trailing, Tokens.Spacing.s3)
                    .padding(.vertical, placement.isVertical ? Tokens.Spacing.s3 : 0)
                    .frame(
                        maxWidth: .infinity, maxHeight: .infinity,
                        alignment: placement == .top ? .top : placement == .left ? .leading : .trailing
                    )
            }
            if model.isPlanner {
                PlannerTodayButton(model: model)
                    .padding(Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if model.showsSqueezePalette {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { model.showsSqueezePalette = false }
                SqueezePalette(model: model)
                    .position(model.squeezePoint ?? CGPoint(x: 200, y: 200))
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
                    LassoBar(model: model)
                        .transition(.inkPop(anchor: .bottom))
                }
                // The pen box as a panel above the floating tray (flow 2, Pen settings A2).
                if model.showsPenBox, !isCompact, placement == .floating, !model.isReadOnly {
                    PenBoxView(model: model, asPanel: true)
                        .transition(.inkPop(anchor: .bottom))
                        // UI-06: away from a left hand.
                        .frame(maxWidth: .infinity, alignment: Alignment(
                            horizontal: HandLayout.penBoxAlignment(hand: hand.hand, rightToLeft: direction == .rightToLeft),
                            vertical: .center
                        ))
                        .padding(.horizontal, Tokens.Spacing.s4)
                }
                if model.isReadOnly {
                    ReadModeBar(model: model)
                } else if isCompact {
                    PhoneToolBar(model: model)
                } else if placement == .floating {
                    ToolTray(model: model)
                        .tipAnchor(InkTip.penSettings.anchorID)
                } else if placement.isVertical, model.hasRailOptions {
                    ToolOptionsBar(model: model)
                }
            }
            .padding(.bottom, Tokens.Spacing.s4)
            .inkAnimation(Tokens.Motion.popover, value: model.selection.isEmpty)
            .inkAnimation(Tokens.Motion.popover, value: model.showsPenBox)
            // The pen box panel is for pens: another tool or a selection closes it.
            .onChange(of: model.tool) { _, tool in
                if tool.pen == nil, placement == .floating { model.showsPenBox = false }
            }
            .onChange(of: model.selection.isEmpty) { _, empty in
                if !empty, placement == .floating { model.showsPenBox = false }
            }
            .inkAnimation(Tokens.Motion.bar, value: model.isReadOnly)
            .inkAnimation(Tokens.Motion.toast, value: model.toast)
        }
        .editorTips()
        .inkAnimation(Tokens.Motion.crossfade, value: model.hasEdits)
        // Flow 2: the first-use line over the tray, once (Tips, flow 11).
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            if !model.isReadOnly, !isCompact, placement == .floating, !isFirstNotebook, !model.hasEdits {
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
    private func openAI(ask: Bool) {
        guard let service = aiService, !model.notebookPath.isEmpty else { return }
        model.flushSaves()
        let path = model.notebookPath
        aiSheet = ask
            ? .ask(AIAskModel(service: service, notePath: path, folderPath: LibraryPath.parent(path)))
            : .summary(AISummaryModel(service: service, path: path))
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
    case change(String)
    /// The notebook's paper for new pages (Notebook settings).
    case defaults

    var id: String {
        switch self {
        case .add: "add"
        case .change(let page): "change-\(page)"
        case .defaults: "defaults"
        }
    }
}

// MARK: - Canvas

struct InkCanvas: UIViewRepresentable {
    let model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    private var appearance: CanvasAppearance {
        // Dark pages: the tinted page of the dark theme; the same white page in light.
        let dark = AppSettings.shared.darkPages
        return CanvasAppearance(
            page: UIColor(dark ? colors.pageTinted : colors.page),
            templateLine: UIColor(dark ? colors.templateLineTinted : colors.templateLine),
            lasso: UIColor(colors.lasso),
            surface: UIColor(colors.surfaceSunken)
        )
    }

    func makeUIView(context: Context) -> InkCanvasView {
        let view = InkCanvasView(frame: .zero)
        model.attach(view, appearance: appearance)
        return view
    }

    func updateUIView(_ view: InkCanvasView, context: Context) {
        view.pageView.audioAccent = UIColor(colors.accent)
        model.updateAppearance(appearance)
        view.updateFingerMode()
    }
}

// MARK: - Title bar

private struct EditorTitleBar: View {
    @Bindable var model: NotebookEditorModel
    let isCompact: Bool
    let backTitle: Text
    let showsPanel: Bool
    let onBack: () -> Void
    let onPanel: () -> Void
    let onAddPage: () -> Void
    let onChangePaper: () -> Void
    // M5
    let aiService: AIService?
    let onSummarize: () -> Void
    let onAsk: () -> Void
    // M8
    let onHistory: () -> Void
    // M9
    let onLockNow: (() -> Void)?
    // Flow 2: Share and Find in notebook.
    let onShare: () -> Void
    let onFind: () -> Void
    let onNotebookSettings: () -> Void

    @State private var showsInfo = false
    /// The bar's width. Narrow (beside the transcript, in portrait, side by
    /// side) the study pills show their symbol only, the text box, shapes and
    /// image stay in the tray's More tools, and Notebook info and Share move
    /// into More, so Back, the title and More stay on screen.
    @State private var width: CGFloat = 1200

    @Environment(\.inkColors) private var colors

    private var narrow: Bool { width < 1060 }

    var body: some View {
        // The width the bar is offered, not the width its buttons would like.
        GeometryReader { geo in
            content
                .frame(width: geo.size.width)
                .onAppear { width = geo.size.width }
                .onChange(of: geo.size.width) { _, next in width = next }
        }
        .frame(height: 60)
    }

    private var content: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            BarButton(text: backTitle, id: "editor.back", action: onBack) {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
            }
            BarButton(label: "Pages", id: "editor.pages", isOn: showsPanel, action: onPanel) {
                InkIconView(icon: .sidebar, size: 20)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: model.contextLine)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("editor.pageNumber")
                // The bar doesn't grow: a long title ends in "…", and
                // VoiceOver reads it whole.
                Text(model.title)
                    .font(.reading(.headline))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                    .accessibilityIdentifier("editor.title")
            }
            .padding(.leading, Tokens.Spacing.s1)
            .layoutPriority(1)

            Spacer(minLength: Tokens.Spacing.s2)

            PresenceBar(path: model.notebookPath)
                .padding(.trailing, Tokens.Spacing.s2)

            if model.hasAudio, recorder.isRecording(in: model.notebookID) {
                RecordingCapsule(recorder: recorder, compact: isCompact) { model.audio.showsRecordingCard.toggle() }
                    .transition(.inkSlide(.top))
                    .popover(isPresented: $model.audio.showsRecordingCard) {
                        RecordingCard(
                            recorder: recorder,
                            onStop: { Task { await model.stopRecording() } },
                            onClose: { model.audio.showsRecordingCard = false }
                        )
                        .presentationCompactAdaptation(.popover)
                        .inkThemed()
                    }
                    .padding(.trailing, Tokens.Spacing.s1)
            }

            BarButton(label: "Undo", id: "editor.undo", action: model.undo) {
                InkIconView(icon: .undo, size: 20)
            }
            .disabled(!model.canUndo)
            .keyboardShortcut("z", modifiers: .command)
            BarButton(label: "Redo", id: "editor.redo", action: model.redo) {
                InkIconView(icon: .redo, size: 20)
            }
            .disabled(!model.canRedo)
            .keyboardShortcut("z", modifiers: [.command, .shift])
            // Draw with finger, on this device, at once (#195). A phone's
            // bar has no room; its switch is in Settings.
            if model.hasCanvas, !isCompact {
                BarButton(text: Text(canvas: "Draw with finger"), id: "editor.fingerDrawing", isOn: model.fingerDraws,
                          action: model.toggleFingerDrawing) {
                    Image(systemName: "hand.draw").font(.body.weight(.medium))
                }
            }
            // What goes onto the page, grouped on a sunken track (flow 2, Writing):
            // text box, shapes and image in notebooks with the canvas, and the
            // microphone. On a phone they live in the tray and More (M9).
            if !isCompact, model.hasCanvas || model.hasAudio {
                divider
                insertGroup
                if model.hasAudio {
                    BarButton(text: Text(audio: "Audio"), id: "editor.audio", isOn: model.audio.panelOpen, action: model.toggleAudioPanel) {
                        Image(systemName: "waveform")
                    }
                    // The transcript beside the page (flow 5, Transcript).
                    if model.speechLibrary != nil {
                        BarButton(text: Text(speech: "Transcript"), id: "editor.transcript", isOn: model.audio.showsTranscript, action: model.toggleTranscript) {
                            Image(systemName: "text.quote")
                        }
                    }
                }
                // Flow 5: search inside this notebook, beside the transcript as in the prototype.
                if model.canFindInNotebook {
                    BarButton(text: Text(search: "Find in this notebook"), id: "editor.findBar", isOn: model.find.isOpen, action: onFind) {
                        Image(systemName: "magnifyingglass").font(.body.weight(.medium))
                    }
                }
                divider
            }
            // Flow 6: cards from this page (Make A1, Tape A2).
            if !isCompact, model.hasCanvas, model.library.study != nil, !model.isReadOnly {
                StudyBarPill(key: "Lasso picks cards", systemImage: "lasso", id: "editor.lassoCards", isOn: model.lassoPicksCards, tint: .accent, iconOnly: narrow) {
                    model.toggleLassoCards()
                }
            }
            if model.tapeStrips > 0, model.library.study != nil {
                StudyBarPill(key: "Tape", systemImage: "bandage", id: "editor.tape", isOn: model.showsTapeCard, tint: .tape, iconOnly: narrow) {
                    model.toggleTapeCard()
                }
            }
            if !narrow { infoButton }
            if model.hasCanvas, !isCompact, !narrow {
                BarButton(label: "Share", id: "editor.share", action: onShare) {
                    Image(systemName: "square.and.arrow.up").font(.body.weight(.medium))
                }
            }
            moreMenu
                // Beside the transcript Notebook info opens from More.
                .popover(isPresented: Binding(get: { narrow && showsInfo }, set: { if !$0 { showsInfo = false } }), arrowEdge: .top) {
                    NotebookInfoPanel(model: model)
                        .presentationCompactAdaptation(.popover)
                        .inkThemed()
                }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: 60)
        .background(colors.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.outline).frame(height: 1)
        }
    }

    private var recorder: RecordingController { .shared }

    /// The microphone (AUD-01): starts a recording, or opens its card.
    private var recordButton: some View {
        let here = recorder.isRecording(in: model.notebookID)
        return Button {
            if here {
                model.audio.showsRecordingCard.toggle()
            } else {
                Task { await model.startRecording() }
            }
        } label: {
            Image(systemName: here ? "mic.fill" : "mic")
                .foregroundStyle(here ? colors.danger : colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(here ? colors.dangerContainer : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(audio: here ? "Recording controls" : "Record"))
        .accessibilityAddTraits(here ? .isSelected : [])
        .accessibilityIdentifier("editor.record")
    }

    private var insertGroup: some View {
        HStack(spacing: 2) {
            // Beside the transcript the text box, shapes and image stay in
            // the tool tray's More tools; the microphone stays.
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
            if model.hasAudio {
                recordButton
            }
        }
        .padding(3)
        .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func insertButton(_ key: String, text: Text, id: String, icon: InkIcon, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            InkIconView(icon: icon, size: 21)
                .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isOn ? colors.accentContainer : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .largeToolbarLabel(text)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    /// Notebook info (flow 2): what the app knows about the notebook.
    private var infoButton: some View {
        BarButton(label: "Notebook info", id: "editor.info", isOn: showsInfo, action: { showsInfo.toggle() }) {
            Image(systemName: "info.circle").font(.body.weight(.medium))
        }
        .popover(isPresented: $showsInfo, arrowEdge: .top) {
            NotebookInfoPanel(model: model)
                .presentationCompactAdaptation(.popover)
                .inkThemed()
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

    /// The ⋯ menu (#174, concept A): the five everyday actions on top, then
    /// one submenu each for the page, the notebook, study, and audio and AI,
    /// and Delete page last, so it fits without scrolling on an 11" iPad.
    private var moreMenu: some View {
        Menu {
            Section {
                if model.canFindInNotebook {
                    Button("Find in notebook", systemImage: "magnifyingglass") {
                        withInkAnimation(Tokens.Motion.bar) { model.openFind() }
                    }
                    .accessibilityIdentifier("editor.find")
                }
                Button("Add page", systemImage: "plus", action: onAddPage)
                    .accessibilityIdentifier("editor.addPage")
                if let page = model.currentPage {
                    Button(page.bookmarked ? LocalizedStringKey("Remove bookmark") : LocalizedStringKey("Bookmark page"),
                           systemImage: page.bookmarked ? "bookmark.slash" : "bookmark") { model.toggleBookmark(page.id) }
                        .accessibilityIdentifier("editor.bookmark")
                }
                if model.hasCanvas {
                    Button(CanvasL10n.tr("Export as PDF"), systemImage: "square.and.arrow.up") {
                        model.canvasSheet = .export
                    }
                    .accessibilityIdentifier("editor.exportPDF")
                    if isCompact || narrow {
                        Button("Share", systemImage: "square.and.arrow.up.on.square", action: onShare)
                            .accessibilityIdentifier("editor.share")
                    }
                }
            }
            if model.hasCanvas {
                CanvasPlannerItems(model: model)
            }
            Section {
                if let page = model.currentPage {
                    Menu {
                        Button("Duplicate page", systemImage: "plus.square.on.square") { model.duplicatePage(page.id) }
                        Button("Change paper", systemImage: "doc.richtext", action: onChangePaper)
                        if model.hasCanvas {
                            Button(CanvasL10n.tr("Add whiteboard page"), systemImage: "square.dashed") { model.addWhiteboardPage() }
                            CanvasPageMenu(model: model, page: page)
                            CanvasLinkedFromItem(model: model)
                        }
                    } label: {
                        Label("Page", systemImage: "doc")
                    }
                    .accessibilityIdentifier("editor.more.page")
                }
                Menu {
                    Button("Notebook info", systemImage: "info.circle") { showsInfo = true }
                        .accessibilityIdentifier("editor.more.info")
                    if model.hasCanvas, model.hasPaperOptions {
                        Button("Notebook settings", systemImage: "gearshape", action: onNotebookSettings)
                            .accessibilityIdentifier("editor.more.settings")
                    }
                    if model.hasHistory {
                        Button(action: onHistory) {
                            Label { Text(history: "Version history") } icon: { Image(systemName: "clock.arrow.circlepath") }
                        }
                        .accessibilityIdentifier("editor.history")
                    }
                    if let onLockNow {
                        Button(EL.tr("Lock now"), systemImage: "lock.shield", action: onLockNow)
                            .accessibilityIdentifier("editor.lockNow")
                    }
                } label: {
                    Label("Notebook", systemImage: "book.closed")
                }
                .accessibilityIdentifier("editor.more.notebook")
                if model.hasCanvas {
                    Menu {
                        CanvasStudyMenu(model: model)
                    } label: {
                        Label("Study", systemImage: "rectangle.on.rectangle")
                    }
                    .accessibilityIdentifier("editor.more.study")
                }
                if (isCompact && model.hasAudio) || aiService?.isOn == true {
                    Menu {
                        if isCompact, model.hasAudio {
                            if !recorder.isRecording(in: model.notebookID) {
                                Button(AudioL10n.tr("Record"), systemImage: "mic") { Task { await model.startRecording() } }
                                    .accessibilityIdentifier("editor.record")
                            }
                            Button(AudioL10n.tr(model.audio.panelOpen ? "Hide player" : "Recordings"), systemImage: "waveform", action: model.toggleAudioPanel)
                                .accessibilityIdentifier("editor.audio")
                            if model.speechLibrary != nil {
                                Button(SpeechL10n.tr("Transcript"), systemImage: "text.quote", action: model.toggleTranscript)
                                    .accessibilityIdentifier("editor.transcript")
                            }
                        }
                        if aiService?.isOn == true {
                            Button(AIL10n.tr("Summarize"), systemImage: "sparkles", action: onSummarize)
                                .accessibilityIdentifier("editor.summarize")
                            Button(AIL10n.tr("Ask about this notebook"), systemImage: "questionmark.bubble", action: onAsk)
                                .accessibilityIdentifier("editor.ask")
                        }
                    } label: {
                        Label("Audio and AI", systemImage: "waveform")
                    }
                    .accessibilityIdentifier("editor.more.audio")
                }
            }
            if let page = model.currentPage {
                Section {
                    Button("Delete page", systemImage: "trash", role: .destructive) { model.deletePage(page.id) }
                        .accessibilityIdentifier("editor.deletePage")
                }
            }
        } label: {
            InkIconView(icon: .more, size: 20)
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More")
        .largeToolbarLabel(Text("More"))
        .accessibilityIdentifier("editor.more")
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
        Button(action: action) {
            content()
                .foregroundStyle(isOn ? colors.onAccentContainer : (isEnabled ? colors.onSurface : colors.onSurfaceMuted.opacity(0.5)))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                        .fill(isOn ? colors.accentContainer : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        Button(action: action) {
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
            .foregroundStyle(isOn ? (tint == .tape ? Color(hex: 0x3D2F00) : colors.onAccentContainer) : colors.onSurface)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isOn ? (tint == .tape ? Color(hex: 0xFFE9A8) : colors.accentContainer) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(Text(s: key))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

// MARK: - Toast and selection bar

private struct ToastView: View {
    let toast: EditorToast
    let onAction: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(toast.message)
                .font(.subheadline)
            if let action = toast.actionTitle {
                Button(action, action: onAction)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accentContainer)
            }
        }
        .foregroundStyle(colors.surface)
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(Capsule().fill(colors.onSurface))
        .accessibilityElement(children: .combine)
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
            Button(role: .destructive, action: model.deleteSelection) {
                Label("Delete", systemImage: "trash")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.danger)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("selection.delete")
            Button(action: model.clearSelection) {
                Text("Done")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("selection.done")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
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
        content
            .onChange(of: model.currentPage?.id, initial: true) { _, id in
                if let pane {
                    pane.onPage(id)
                } else {
                    store?.notePosition(pageID: id)
                }
                model.reportPresence()
            }
            .onChange(of: "\(store?.showAuthors ?? false)|\(store?.authorsRevision ?? 0)|\(model.currentPage?.id ?? "")", initial: true) { _, _ in
                model.showAuthors(store?.showAuthors ?? false)
            }
    }
}
