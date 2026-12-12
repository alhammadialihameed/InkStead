// SPDX-License-Identifier: GPL-3.0-or-later

import PhotosUI
import SwiftUI

/// A note to show, with where to scroll.
struct NoteRef: Identifiable, Hashable {
    let id = UUID()
    var path: String
    var line: Int?
    var heading: String?
}

/// The Markdown editor full screen (flow 3). Following a link pushes the
/// next note; Back returns to the previous one, then to the library.
struct MarkdownEditorScreen: View {
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store
    @State private var stack: [NoteRef]
    /// The place the note was opened from, named on the first Back.
    @State private var origin: String?

    init(path: String, line: Int?, origin: String? = nil, onClose: @escaping () -> Void) {
        self.onClose = onClose
        _stack = State(initialValue: [NoteRef(path: path, line: line)])
        _origin = State(initialValue: origin)
    }

    private var backTitle: Text {
        guard stack.count == 1, let origin else { return Text("Back") }
        return Text(verbatim: origin)
    }

    var body: some View {
        if let current = stack.last, let backend = store.backend {
            NoteLoader(
                ref: current, library: backend,
                backTitle: backTitle,
                onBack: back,
                onOpenNote: { path, line, heading in
                    try? backend.markOpened(path)
                    stack.append(NoteRef(path: path, line: line, heading: heading))
                },
                onRenamed: { path in
                    // Back must reopen the note under its new name.
                    if !stack.isEmpty { stack[stack.count - 1].path = path }
                }
            )
            .id(current.id)
        }
    }

    private func back() {
        if stack.count > 1 {
            stack.removeLast()
        } else {
            onClose()
        }
    }
}

/// Opens the note and shows the editor, or an error if it can't be opened.
private struct NoteLoader: View {
    let ref: NoteRef
    let library: LibraryBackend
    let backTitle: Text
    let onBack: () -> Void
    let onOpenNote: (String, Int?, String?) -> Void
    let onRenamed: (String) -> Void

    @State private var model: MarkdownEditorModel?
    @State private var failure: String?
    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            if let model {
                MarkdownEditorView(model: model, backTitle: backTitle, onBack: onBack, onOpenNote: onOpenNote)
            } else if let failure {
                ContentUnavailableView {
                    Label("This note can't be opened", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(verbatim: failure)
                } actions: {
                    InkButton(action: onBack) { backTitle }
                }
                .background(colors.surface)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(colors.surface)
            }
        }
        .onChange(of: model?.path) { _, path in
            if let path, path != ref.path { onRenamed(path) }
        }
        .task {
            guard model == nil, failure == nil else { return }
            do {
                model = try MarkdownEditorModel(library: library, path: ref.path, line: ref.line, heading: ref.heading)
            } catch {
                failure = error.userMessage
            }
        }
    }
}

/// Title bar, text (live or source) or reading view, the formatting bar,
/// the wikilink picker, and the outline and info panels.
struct MarkdownEditorView: View {
    @Bindable var model: MarkdownEditorModel
    let backTitle: Text
    let onBack: () -> Void
    let onOpenNote: (String, Int?, String?) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// On the open iPhone Duo: where the hinge is.
    @Environment(\.foldOffset) private var foldOffset
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.colorScheme) private var colorScheme

    @State private var showsOutline = false
    /// The reading view has drawn its first page.
    @State private var readingReady = false
    /// The text editor was on screen in this session, so it can stay
    /// under the reading view while that loads.
    @State private var editorWasShown = false
    @State private var lastEditMode: MarkdownMode = .live
    @State private var showsInfo = false
    @State private var renaming = false
    @State private var renameText = ""
    @State private var pendingRename: MarkdownEditorModel.PendingRename?
    @State private var moving: LibraryEntry?
    @State private var tagSheet: String?
    // M6
    @State private var showsTemplates = false
    @State private var showsTaskDate = false
    @State private var presenting = false
    @State private var baseSource: String?
    /// "Show authors" (SYN-26): who wrote which part.
    @State private var authorSpans: [CollabAuthorSpan] = []
    /// Bumped when the render service filled the cache, so the reading view is built again.
    @State private var renderRevision = 0
    // M5: summaries and questions (AUD-16, AUD-17).
    @State private var aiSheet: AISheet?
    /// Cards from this note (LRN-16) or Listen (AUD-26), beside the text on iPad.
    @State private var sidePanel: NoteSidePanelItem?
    /// AUD-23: the note's views.
    @State private var showsViews = false
    @State private var viewsModel: NoteViewsModel?
    // M8: version history (ORG-12).
    @State private var showsHistory = false
    /// UI-27: the note's font menu.
    @State private var showsFont = false
    /// DOC-16: "Refresh from the web" on a note saved from a web page, and what changed there.
    @State private var refreshingWeb = false
    @State private var webRefresh: WebRefresh?
    // M8: Export (SYN-21).
    @State private var exchange = ExchangeController()
    // M9: the local graph (MD-22).
    @State private var infoTab: NoteInfoPanel.Tab = .info
    @State private var showsGraphSheet = false
    /// More › Editor: the Simple / Advanced sheet (#184).
    @State private var showsEditorMode = false
    /// Set when a note is opened from the graph, so the next note shows its
    /// graph too.
    @SceneStorage("markdown.graphFollows") private var graphFollows = false

    private var isCompact: Bool { sizeClass == .compact }

    /// The title bar's width. Beside a side panel or in a narrow Split View window the regular bar's buttons left the
    /// title no room (iPad portrait with Views open, largest text: the title 14 pt wide); below 600 pt the bar takes the
    /// phone's layout, with Outline and Redo in More.
    @State private var titleBarWidth: CGFloat = 0
    private var titleBarIsCompact: Bool { isCompact || (titleBarWidth > 0 && titleBarWidth < 600) }

    /// P7: `Mechanics.pdf.md`, the notes kept next to a PDF, opens to read, with a way back to the PDF.
    @State private var annotatedPDF: String?

    var body: some View {
        VStack(spacing: 0) {
            MarkdownTitleBar(
                model: model, isCompact: titleBarIsCompact, backTitle: backTitle, showsOutline: showsOutline, showsInfo: showsInfo,
                onBack: close,
                onOutline: { withInkAnimation(Tokens.Motion.panel) { showsOutline.toggle() } },
                onInfo: { showsInfo.toggle() },
                onRename: { renameText = model.title; renaming = true },
                onMove: { model.saveNow(); moving = try? model.library.item(model.path) },
                onDelete: deleteNote,
                onPresent: { model.saveNow(); presenting = true },
                onTemplate: { showsTemplates = true },
                onHistory: { model.saveNow(); showsHistory = true },
                onGraph: { infoTab = .graph; showsInfo = true },
                aiService: aiService,
                onSummarize: { openAI(ask: false) },
                onAsk: { openAI(ask: true) },
                exchange: exchange,
                onEditorMode: { showsEditorMode = true },
                onFont: { showsFont = true },
                onListen: openListen,
                onCardsFromNote: openCardsFromNote,
                viewsOpen: showsViews,
                onViews: toggleViews
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { titleBarWidth = $0 }
            if let annotatedPDF {
                InkBanner(
                    .quiet,
                    title: "Notes on \(LibraryPath.lastComponent(annotatedPDF))",
                    message: "Kept next to the PDF. They change with your highlights and ink there.",
                    actionLabel: Text("Open the PDF"),
                    action: { openAnnotatedPDF(annotatedPDF) }
                )
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.vertical, Tokens.Spacing.s2)
                .accessibilityIdentifier("markdown.annotations")
            }
            HStack(spacing: 0) {
                if showsOutline && !isCompact {
                    OutlinePanel(model: model) { range in reveal(range) }
                        .frame(width: Tokens.Size.sidebarWidth)
                        .transition(.inkSlide(.leading, Tokens.Motion.panel))
                    Divider()
                }
                editorArea
            }
        }
        .background(colors.surface)
        .background { ExchangeHost(controller: exchange) }
        .noteSidePanel($sidePanel, isCompact: isCompact)
        // Note info, or the note's views (AUD-23): one inspector beside the text, as the notebook has the views. (A
        // second inspector for Note info alone opened the panel twice side by side on an iPad.)
        .inspector(isPresented: Binding(get: { showsInfo || (showsViews && !isCompact && viewsModel != nil) },
                                        set: { if !$0 { showsInfo = false; showsViews = false } })) {
            if showsViews, !isCompact, let viewsModel {
                NoteViewsPanel(model: viewsModel, onClose: { showsViews = false })
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 460)
            } else {
                NoteInfoPanel(
                    model: model, tab: $infoTab, onOpenNote: onOpenNote, onOpenGraphNode: openGraphNode,
                    onExpandGraph: { showsGraphSheet = true }, onClose: { showsInfo = false }
                )
                    .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
            }
        }
        // On iPhone the views are a sheet, as for a notebook.
        .sheet(isPresented: Binding(get: { showsViews && isCompact && viewsModel != nil }, set: { if !$0 { showsViews = false } })) {
            if let viewsModel {
                NoteViewsPanel(model: viewsModel, onClose: { showsViews = false })
                    .inkSheetDetents()
                    .inkThemed()
            }
        }
        .sheet(isPresented: Binding(get: { showsOutline && isCompact }, set: { if !$0 { showsOutline = false } })) {
            NavigationStack {
                OutlinePanel(model: model) { range in
                    showsOutline = false
                    reveal(range)
                }
                .navigationTitle(Text("Outline"))
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
            .inkThemed()
        }
        .sheet(item: $moving) { entry in
            MoveSheet(entry: entry)
                .environment(store)
                .inkThemed()
        }
        .onChange(of: store.lastMove) { _, change in
            if let change, change.from == model.path { model.followMove(to: change.to) }
        }
        .sheet(item: Binding(get: { tagSheet.map(TagSheetItem.init) }, set: { tagSheet = $0?.tag })) { item in
            NavigationStack {
                TagItemsScreen(
                    tag: item.tag,
                    notePath: model.path,
                    onTagChanged: { updated in tagSheet = updated },
                    onNoteChanged: { model.reloadFromNote() }
                )
                    .onAppear { model.saveNow() }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            InkBarButton("Done") { tagSheet = nil }
                        }
                    }
            }
            .environment(store)
            .inkThemed()
        }
        .inkAlert(
            Text("Rename note"),
            isPresented: $renaming,
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text("Rename")) { rename() },
            ],
            field: AnyView(InkTextField(Text("Name"), text: $renameText).accessibilityIdentifier("markdown.renameField"))
        )
        .inkAlert(
            Text(k: "Update links?"),
            isPresented: Binding(get: { pendingRename != nil }, set: { if !$0 { pendingRename = nil } }),
            message: Text(verbatim: pendingRename.map(MarkdownEditorModel.renameLinksPrompt) ?? ""),
            actions: [
                InkAlertAction(Text(k: "Cancel"), role: .cancel) { pendingRename = nil },
                InkAlertAction(Text(k: "Don't update")) { [pendingRename] in
                    self.pendingRename = nil
                    if let pendingRename { performRename(pendingRename.newName, updateLinks: false) }
                },
                InkAlertAction(Text(k: "Update links")) { [pendingRename] in
                    self.pendingRename = nil
                    if let pendingRename { performRename(pendingRename.newName, updateLinks: true) }
                },
            ]
        )
        .inkAlert(
            Text("Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(verbatim: model.errorMessage ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .onChange(of: store.quickCommandRequest) { _, request in
            guard let request else { return }
            store.quickCommandRequest = nil
            switch request.command {
            case .exportPDF:
                model.saveNow()
                exchange.export(model.path, as: .pdf, store: store)
            case .startRecording:
                store.showAfterClosing(.voiceNotes) {}
            case .summarizeNotebook:
                openAI(ask: false)
            case .darkTheme:
                break
            }
        }
        .sheet(isPresented: $showsTemplates) {
            NoteTemplatePickerSheet(library: model.library, title: model.title, folder: LibraryPath.parent(model.path)) { choice in
                if model.mode == .reading { model.setMode(.live) }
                model.insertTemplateText(choice.result)
            }
            .environment(store)
            .inkThemed()
        }
        .sheet(isPresented: $showsEditorMode) {
            EditorModeSheet(current: model.editorMode) { mode, forEveryNote in
                model.setEditorMode(mode, forEveryNote: forEveryNote)
            }
        }
        .fullScreenCover(isPresented: $presenting) {
            SlideShowView(library: model.library, notePath: model.path, text: model.text) { presenting = false }
                .inkThemed()
        }
        .sheet(item: Binding(get: { baseSource.map(BaseSheetItem.init) }, set: { baseSource = $0?.source })) { item in
            NavigationStack {
                BaseScreen(library: model.library, source: item.source, onClose: { baseSource = nil }) { path in
                    baseSource = nil
                    openPath(path, heading: nil)
                }
            }
            .environment(store)
            .inkThemed()
        }
        // Cmd-T inserts a template (MD-11 step 2).
        .background {
            InkBarButton { showsTemplates = true } label: { EmptyView() }
                .keyboardShortcut("t", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.saveNow() }
        }
        // UI-28: Search the web from the text's menu asks first; Look Up and Translate are the system's own.
        .selectionTools($model.selectionToolCall)
        .sheet(isPresented: $showsFont) {
            FontMenuSheet(library: model.library, current: model.noteFont ?? "system", preview: model.title) { font in
                model.setProperty("font", yamlValue: NoteProperties.yaml(font))
            }
        }
        .sheet(isPresented: $showsHistory) {
            VersionHistorySheet(library: model.library, path: model.path, onRestored: { version in
                model.takeRestoredText()
                store.show(HL.tr("Restored the version from \(version.time.formatted(.dateTime.day().month(.abbreviated).hour().minute()))"), undo: { model.undo() })
            }, onCopied: { entry in
                store.changed()
                store.open(entry)
                store.show(HL.tr("Saved a copy as \(entry.name)"))
            })
            .presentationSizing(.page)
            .inkThemed()
        }
        .sheet(item: $aiSheet) { sheet in
            AISheetHost(sheet: sheet, insertInEditor: insertSummary, onOpen: openSource)
                .environment(store)
                .inkThemed()
        }
        .onDisappear {
            model.stopPresence()
            model.saveNow()
            model.checkpoint()
            store.nameFromHeading(model.path)
        }
        .onChange(of: store.remoteDocument) { _, change in
            guard let change, change.concerns(model.path) else { return }
            model.applyRemoteEdits()
        }
        .task(id: model.path) {
            store.notePosition(path: model.path)
            model.startPresence()
        }
        .task(id: model.path) {
            // A PDF's annotations open for reading if the original still exists.
            let path = model.path
            annotatedPDF = nil
            guard path.lowercased().hasSuffix(".pdf.md") else { return }
            let pdf = String(path.dropLast(3))
            let library = UncheckedSendable(model.library)
            let exists = await Task.detached(priority: .userInitiated) {
                (try? library.value.item(pdf)) != nil
            }.value
            guard exists, !Task.isCancelled, model.path == path else { return }
            annotatedPDF = pdf
            if model.mode != .reading { model.setMode(.reading) }
        }
        .onAppear {
            if graphFollows {
                graphFollows = false
                infoTab = .graph
                showsInfo = true
            }
        }
        .fullScreenCover(isPresented: $showsGraphSheet) {
            NavigationStack {
                NoteGraphPanel(path: model.path, expanded: true) { node in
                    showsGraphSheet = false
                    openGraphNode(node)
                }
                .background(colors.surface)
                .navigationTitle(Text(verbatim: model.title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        InkBarButton("Done") { showsGraphSheet = false }
                            .accessibilityIdentifier("graph.done")
                    }
                }
            }
            .environment(store)
            .inkThemed()
        }
    }

    @ViewBuilder
    private var editorArea: some View {
        ZStack {
            // Switching to Read keeps the text on screen until the reading
            // view has drawn its first page, instead of one empty frame.
            if model.mode != .reading || !readingReady && editorWasShown {
                textEditor
                    .allowsHitTesting(model.mode != .reading)
            }
            if model.mode == .reading {
                let html = readingHTML
                ReadingView(
                    html: html,
                    colors: colors,
                    isRightToLeft: layoutDirection == .rightToLeft,
                    onOpenLink: open,
                    onOpenPath: { openPath($0, heading: nil) },
                    onReady: { readingReady = true }
                )
                .libraryToast(store)
                .task(id: html.hashValue) {
                    // Formulas and diagrams the cache doesn't have yet (MD-13, MD-14).
                    let pending = ReadingRender.pending(in: html)
                    if await ReadingRender.fill(pending, library: model.library), !Task.isCancelled {
                        renderRevision += 1
                    }
                }
            }
        }
        .onChange(of: model.mode, initial: true) { _, mode in
            if mode != .reading {
                readingReady = false
                editorWasShown = true
                lastEditMode = mode
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var textEditor: some View {
                VStack(spacing: 0) {
                    if DailyNoteBar.applies(to: model.path) {
                        DailyNoteBar(model: model, onOpenNote: onOpenNote)
                            .padding(.top, Tokens.Spacing.s2)
                    }
                    MarkdownTextView(
                        model: model,
                        revision: model.externalRevision,
                        revealRevision: model.revealRevision,
                        mode: model.mode == .reading ? lastEditMode : model.mode,
                        hidesMarks: model.editorMode == .simple,
                        colors: colors,
                        onOpenLink: open,
                        onOpenBase: { baseSource = $0 },
                        onOpenPath: { openPath($0, heading: nil) },
                        remoteCursors: store.peers(on: model.path).compactMap { peer in
                            peer.cursor.map { RemoteCursor(name: peer.name, color: peer.color, anchor: $0.anchor, head: $0.head) }
                        },
                        authorSpans: store.showAuthors ? authorSpans : [],
                        followTop: store.followTarget?.item == model.path ? store.followTarget?.top : nil,
                        onUserScroll: { if store.followTarget != nil { store.unfollow() } },
                        onOpenInfo: { showsInfo = true },
                        onOpenTag: { tagSheet = $0 },
                        // Lumen: "Task done" with Undo, which takes the check back (board read/markdown).
                        onTaskChecked: LumenMarkdown.isOn ? {
                            store.show(LumenMarkdownStrings.tr("Task done"), undo: { model.undo() })
                        } : nil
                    )
                    .overlay(alignment: .topLeading) { emptyNotePlaceholder }
                    .overlay { slashPopoverAnchor }
                    .task(id: "\(store.showAuthors)|\(store.authorsRevision)|\(model.text.utf16.count)") {
                        guard store.showAuthors else { return }
                        // Typing changes the text often; who wrote it is read
                        // once it rests.
                        try? await Task.sleep(for: .milliseconds(800))
                        guard !Task.isCancelled else { return }
                        let library = UncheckedSendable(model.library), path = model.path
                        authorSpans = await Task.detached(priority: .utility) {
                            library.value.textAuthors(path: path)
                        }.value
                    }
                    .padding(.horizontal, isCompact ? Tokens.Spacing.s4 : Tokens.Spacing.s6)
                }
                // The open Duo: the text in the trailing half, never across the hinge (docs/design-system/folds.md).
                .frame(maxWidth: FoldLayout.halfWidth(fold: foldOffset, margin: Tokens.Spacing.s3).map { min($0, 768) } ?? 768)
                .frame(maxWidth: .infinity, alignment: foldOffset == nil ? .center : .trailing)
                // Flow 9, Notify A4: opened from a reminder, at the task; the
                // note moves down under the bar.
                .safeAreaInset(edge: .top, spacing: 0) {
                    if let arrival = ReminderArrival.shared.current, arrival.path == model.path {
                        ReminderArrivalBar(model: model, arrival: arrival) {
                            ReminderArrival.shared.current = nil
                            close()
                            KnowledgeActions.shared.tasksRevision += 1
                        }
                        .padding(.top, Tokens.Spacing.s2)
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .inFoldHalf()
                        .transition(.inkSlide(.top))
                    }
                }
                // Inside the inset, so the toast sits above the formatting bar.
                .libraryToast(store)
                .sheet(item: $webRefresh) { refresh in
                    WebNoteChangesSheet(savedOn: WebNoteText.saved(model.text), count: refresh.count,
                                        changes: refresh.changes, onKeep: { webRefresh = nil }) {
                        // Merged by the core; the old text stays in version history.
                        model.applyWebUpdate(refresh.text)
                        webRefresh = nil
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: Tokens.Spacing.s2) {
                        // DOC-16 (f4-m12 "Web page as a note"): a note saved from the web can be refreshed.
                        if model.linkQuery == nil, WebNoteText.isWebNote(model.text) {
                            WebNoteRefreshBar(refreshing: refreshingWeb, onRefresh: refreshFromWeb)
                        }
                        if model.linkQuery != nil {
                            LinkPicker(model: model)
                                .transition(.inkSlide(.bottom))
                        } else if let suggestion = model.dateSuggestion {
                            DateSuggestionChip(match: suggestion.match, onAccept: model.acceptDateSuggestion,
                                               onDismiss: model.dismissDateSuggestion)
                        }
                        if model.editorMode == .simple {
                            SimpleFormattingBar(model: model)
                        } else {
                            FormattingBar(model: model, onTaskDate: { showsTaskDate = true })
                                // Flow 9, Reminder A1: the picker over the bar, beside the line.
                                .popover(isPresented: $showsTaskDate, arrowEdge: .bottom) { taskDatePicker }
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.bottom, Tokens.Spacing.s2)
                    // The open Duo: the formatting bar in the trailing half, off the hinge (folds.md, step 3).
                    .inFoldHalf()
                    .inkAnimation(Tokens.Motion.bar, value: model.linkQuery == nil)
                }
    }

    /// DOC-16 "Refresh from the web": the page fetched again (the person's own tap), compared before replacing.
    private func refreshFromWeb() {
        guard !refreshingWeb else { return }
        refreshingWeb = true
        let library = model.library, path = model.path, saved = model.text
        Task { @MainActor in
            defer { refreshingWeb = false }
            do {
                let merged = try await WebNoteSaver.merged(path, backend: library)
                if merged.paragraphsDiffer == 0 || merged.text == saved {
                    store.show(L10n.tr("The page has not changed since you saved it."))
                } else {
                    webRefresh = WebRefresh(text: merged.text, count: merged.paragraphsDiffer,
                                            changes: merged.changes)
                }
            } catch {
                store.show(WebNoteText.failure("\(error) \(error.userMessage)") == .offline
                           ? L10n.tr("No connection. Try again when you're online.")
                           : error.userMessage)
            }
        }
    }

    /// An empty note says how to start, and that "/" opens the blocks (flow 3, M9).
    @ViewBuilder
    private var emptyNotePlaceholder: some View {
        if model.text.isEmpty && model.mode != .reading {
            Text(k: "Start writing, or type / for blocks.")
                .font(.reading(.body))
                .foregroundStyle(colors.onSurfaceMuted)
                // The text view's top inset and line padding.
                .padding(.top, 16)
                .padding(.horizontal, 5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The Insert popover of "/" (flow 3, M9), its arrow at the caret. The anchor is the caret
    /// rect the text view reports in its visible frame, which is this overlay's frame.
    private var slashPopoverAnchor: some View {
        let shows = Binding(
            get: { model.slashQuery != nil },
            set: { if !$0 { model.dismissSlash() } }
        )
        return Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .environment(\.layoutDirection, .leftToRight)
            .popover(isPresented: shows, attachmentAnchor: .rect(.rect(model.slashAnchor)), arrowEdge: .top) {
                SlashInsertPopover(model: model)
                    .environment(\.layoutDirection, layoutDirection)
                    .presentationCompactAdaptation(horizontal: .popover, vertical: .sheet)
                    .presentationDetents([.medium])
                    .inkThemed()
            }
            .onAppear { model.onSlashTemplate = { showsTemplates = true } }
    }

    /// The date and reminder picker for the task on the cursor's line.
    @ViewBuilder
    private var taskDatePicker: some View {
        if let current = model.currentTaskLine {
            let line = (model.text as NSString).substring(with: current.range)
            let dataview = KnowledgeSettings.shared.taskSyntax == "dataview"
            TaskDatePicker(
                title: TaskText.display(current.task.text), fields: current.task.fields, source: .markdown,
                fileLabel: KL.tr("Written to the file as"),
                preview: { TaskLineWriter.markdown(line, fields: $0, dataview: dataview) },
                onDone: { fields in
                    showsTaskDate = false
                    model.setFieldsOnCurrentTask(fields)
                },
                onCancel: { showsTaskDate = false }
            )
            .presentationCompactAdaptation(.sheet)
            .inkThemed()
        }
    }

    private var readingHTML: String {
        _ = renderRevision
        // Diagrams are cached per theme, so the dark reading view gets dark ones.
        if let themed = model.library.knowledge?.markdownHTML(model.text, notePath: model.path,
                                                              theme: colorScheme == .dark ? "dark" : "light") {
            return themed
        }
        return model.library.markdownHTML(model.text, notePath: model.path)
    }

    private func reveal(_ range: NSRange) {
        if model.mode == .reading { model.setMode(.live) }
        model.reveal(range)
    }

    // MARK: Summaries and questions (M5)

    private var aiService: AIService? { libraryAI(model.library) }

    private func openListen() {
        guard let service = aiService else { return }
        model.saveNow()
        showsInfo = false
        sidePanel = .listen(ListenModel(service: service, library: model.library, path: model.path, title: model.title, notebookID: nil))
    }

    private func openCardsFromNote() {
        guard let service = aiService, let entry = try? model.library.item(model.path) else { return }
        model.saveNow()
        showsInfo = false
        Task { @MainActor in
            sidePanel = .cards(await CardsFromNoteModel.forNote(entry, service: service, library: model.library))
        }
    }

    /// LRN-16: More › Make cards from this view in the views: the editor's own Make cards on the view's file, the deck
    /// from the note's folder. One panel at a time: the views close.
    private func openCardsFromView(_ view: AISavedView) {
        guard let service = aiService, let entry = try? model.library.item(model.path) else { return }
        model.saveNow()
        showsInfo = false
        showsViews = false
        Task { @MainActor in
            sidePanel = .cards(await CardsFromNoteModel.forView(view, of: entry, service: service, library: model.library))
        }
    }

    /// AUD-23: the note's views beside the text (iPad) or as a sheet (iPhone). Copy to notes appends the view as a
    /// callout, one undo step in the note; the toast's Undo is the note's own and goes at the next edit.
    private func toggleViews() {
        if showsViews {
            showsViews = false
            return
        }
        guard let service = aiService else { return }
        model.saveNow()
        if viewsModel == nil || viewsModel?.path != model.path {
            let views = NoteViewsModel(service: service, library: model.library, path: model.path)
            views.onNoteCopied = { [weak model, weak views] in
                model?.followOtherWindow()
                model?.onNextEdit = { views?.copyEdited() }
            }
            views.onUndoNoteCopy = { [weak model] in
                model?.onNextEdit = nil
                model?.undo()
            }
            views.onOpenSource = { path, _ in
                guard path != model.path else { return }
                model.saveNow()
                onOpenNote(path, nil, nil)
            }
            views.onMakeCards = { view in openCardsFromView(view) }
            viewsModel = views
        }
        showsInfo = false
        withInkAnimation(Tokens.Motion.panel) { showsViews = true }
    }

    private func openAI(ask: Bool) {
        guard let service = aiService else { return }
        model.saveNow()
        aiSheet = ask
            ? .ask(AIAskModel(service: service, notePath: model.path, folderPath: LibraryPath.parent(model.path)))
            : .summary(AISummaryModel(service: service, path: model.path))
    }

    /// "Insert": the summary goes in through the editor, so the text view
    /// and the core stay in step.
    private func insertSummary(_ markdown: String) {
        if model.mode == .reading { model.setMode(.live) }
        let text = model.text
        let at = AIInsert.offset(in: text)
        model.replaceQuietly(range: NSRange(location: at, length: 0), with: AIInsert.block(markdown, in: text, at: at))
        model.saveNow()
    }

    private func openSource(_ passage: AIPassage) {
        aiSheet = nil
        if passage.path == model.path, passage.anchor.kind == .line,
           let range = MarkdownText.rangeOfLine(Int(passage.anchor.line), in: model.text as NSString) {
            reveal(range)
        } else if passage.path.lowercased().hasSuffix(".md") {
            model.saveNow()
            onOpenNote(passage.path, Int(passage.anchor.line), passage.anchor.heading)
        } else {
            model.saveNow()
            AISourceOpener.open(passage, store: store)
        }
    }

    private func close() {
        model.saveNow()
        onBack()
    }

    /// "Open the PDF": the reader in place of the notes, on the page it was last on.
    private func openAnnotatedPDF(_ pdf: String) {
        let folder = LibraryPath.parent(pdf)
        close()
        store.open(path: pdf, from: folder.isEmpty ? nil : LibraryPath.lastComponent(folder))
    }

    /// Renames the note; when other notes link to it, asks whether to update those links (`3:md-rename-links`).
    private func rename() {
        guard let pending = model.pendingRename(to: renameText) else { return }
        if pending.links > 0 {
            pendingRename = pending
        } else {
            performRename(pending.newName, updateLinks: true)
        }
    }

    private func performRename(_ newName: String, updateLinks: Bool) {
        guard let outcome = model.rename(to: newName, updateLinks: updateLinks) else { return }
        store.changed()
        store.show(MarkdownEditorModel.renameMessage(outcome)) { [model, store] in
            if model.rename(to: outcome.oldName, updateLinks: outcome.updatedLinks) != nil { store.changed() }
        }
    }

    private func deleteNote() {
        model.saveNow()
        if let entry = try? model.library.item(model.path) {
            store.trash(entry)
        }
        onBack()
    }

    /// Opens a node of the local graph (MD-22): a note in the editor with
    /// its graph shown, other items in their viewers, and a link to a note
    /// that doesn't exist yet makes that note first, like tapping the link.
    private func openGraphNode(_ node: NoteGraphNode) {
        guard node.depth > 0 else { return }
        model.saveNow()
        switch node.kind {
        case .note:
            graphFollows = true
            onOpenNote(node.path, nil, nil)
        case .missing:
            guard let link = WikiLink(source: node.path), let path = model.targetPath(for: link) else { return }
            store.changed()
            graphFollows = true
            onOpenNote(path, nil, nil)
        case .notebook, .file:
            store.open(path: node.path, pageID: nil)
        }
    }

    /// Follows a tapped link (MD-05 step 4 and 5).
    private func open(_ target: MarkdownLinkTarget) {
        switch target {
        case .wiki(let link):
            if link.target.isEmpty {
                if let heading = link.heading, let line = model.line(ofHeading: heading),
                   let range = MarkdownText.rangeOfLine(line, in: model.text as NSString) {
                    reveal(range)
                }
                return
            }
            model.saveNow()
            if openTimeLink(link) { return }
            guard let path = model.targetPath(for: link) else { return }
            store.changed()
            openPath(path, heading: link.heading)
        case .url(let url):
            openURL(url)
        case .relative(let target):
            let clean = target.components(separatedBy: "#").first ?? target
            let path = Self.normalize(LibraryPath.join(LibraryPath.parent(model.path), clean))
            openPath(path, heading: nil)
        case .tag(let tag):
            tagSheet = tag
        }
    }

    private func openPath(_ path: String, heading: String?) {
        model.saveNow()
        if path.lowercased().hasSuffix(".md") {
            onOpenNote(path, nil, heading)
        } else {
            // `[[File.pdf#page=N]]` (DOC-10 source links): the reader starts at page N.
            var pageID: String?
            if let heading, heading.lowercased().hasPrefix("page="), let page = Int(heading.dropFirst(5)), page > 0 {
                pageID = String(page - 1)
            }
            store.open(path: path, pageID: pageID)
        }
    }

    /// Resolves `.` and `..` in a library path.
    static func normalize(_ path: String) -> String {
        var parts: [String] = []
        for part in path.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": if !parts.isEmpty { parts.removeLast() }
            default: parts.append(String(part))
            }
        }
        return parts.joined(separator: "/")
    }
}

private struct BaseSheetItem: Identifiable {
    let source: String
    var id: String { source }
}

private struct TagSheetItem: Identifiable {
    let tag: String
    var id: String { tag }
}

// MARK: - Title bar

/// The 60 pt editor title bar (design/app-frame.md): Back and the outline
/// button, the folder above the title, then undo, redo, the view switch,
/// info, share and more.
private struct MarkdownTitleBar: View {
    let model: MarkdownEditorModel
    let isCompact: Bool
    let backTitle: Text
    let showsOutline: Bool
    let showsInfo: Bool
    let onBack: () -> Void
    let onOutline: () -> Void
    let onInfo: () -> Void
    let onRename: () -> Void
    let onMove: () -> Void
    let onDelete: () -> Void
    let onPresent: () -> Void
    let onTemplate: () -> Void
    // M8
    let onHistory: () -> Void
    // M9
    let onGraph: () -> Void
    // M5
    let aiService: AIService?
    let onSummarize: () -> Void
    let onAsk: () -> Void
    // M8
    let exchange: ExchangeController
    /// More › Editor: Simple or Advanced (#184).
    let onEditorMode: () -> Void
    /// More › Font (UI-27; provisional: the design has it in "Text and display").
    var onFont: () -> Void = {}
    /// AUD-26 and LRN-16: the side panel.
    let onListen: () -> Void
    let onCardsFromNote: () -> Void
    /// AUD-23: the note's views (provisional, not on a board: as the notebook has them).
    let viewsOpen: Bool
    let onViews: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @State private var aiState = AIState()

    /// The views as a menu on a phone and at the accessibility text sizes,
    /// where the track would push the title out of the bar.
    /// Lumen keeps them a menu too: one glass button in the bar's group (board: View).
    private var viewsAsMenu: Bool { isCompact || typeSize.isAccessibilitySize || LumenMarkdown.isOn }

    private var context: String {
        let folder = LibraryPath.parent(model.path)
        guard !folder.isEmpty else { return L10n.tr("All notes") }
        return folder.split(separator: "/").joined(separator: " › ")
    }

    var body: some View {
        if LumenMarkdown.isOn {
            lumenBar
        } else {
            classicBar
        }
    }

    private var classicBar: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            // Back, Outline and the title; on the open Duo they end before the hinge.
            HStack(spacing: Tokens.Spacing.s1) {
                backButton
                if !isCompact {
                    outlineButton
                }
                titleBlock
                    .padding(.leading, Tokens.Spacing.s1)
                    .layoutPriority(1)
            }
            .beforeFold()
            .layoutPriority(1)

            Spacer(minLength: Tokens.Spacing.s2)

            PresenceBar(path: model.path)
                .padding(.trailing, Tokens.Spacing.s2)

            undoButton
            if !isCompact {
                redoButton
                barDivider
            }

            // Simple (#184) has no views and inserts from its own bar. On a phone the views are
            // in More (flow 3, M2).
            if model.editorMode == .advanced {
                if !isCompact {
                    modePicker
                }
                viewShortcut

                // Flow 3: the blocks to insert sit beside the view switch.
                if model.mode != .reading {
                    InsertBlockMenu(model: model, onTemplate: onTemplate)
                }
            }
            viewsButton
            infoButton
            if !isCompact {
                barDivider
            }
            if !isCompact {
                shareMenu
            }
            moreMenu
        }
        .font(.body)
        // A bar: its glyphs and title stop growing at the largest standard size, and the Large Content Viewer names
        // them (UI-21 item 3; HIG: Toolbars). At AX5 the icons grew past their 44 pt and squeezed the title out.
        // The views stay a menu: `viewsAsMenu` reads the size outside this cap.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, Tokens.Spacing.s3)
        // 60 high, taller when the text sizes need it.
        .frame(minHeight: 60)
        .background(colors.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.outline).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("markdown.titleBar")
        .readsAIState(aiService, into: $aiState)
    }

    @Environment(\.workspacePane) private var pane

    @State private var readerFiles: LumenReaderFiles?

    private var fileRequest: LumenReaderFiles.Request? {
        guard LumenMarkdown.isOn, !isCompact else { return nil }
        return LumenReaderFiles.Request(store: store, library: model.library, path: model.path)
    }

    private var currentFiles: LumenReaderFiles? {
        readerFiles?.request == fileRequest ? readerFiles : nil
    }

    private var lumenBar: some View {
        LumenReaderHeader {
            backButton
            if !isCompact { outlineButton }
            if isCompact {
                lumenPhoneTitle
            } else {
                lumenTitleBlock.beforeFold()
            }
        } actions: {
            if !isCompact { PresenceBar(path: model.path) }
            undoButton
            if !isCompact {
                redoButton
                barDivider
            }
            if model.editorMode == .advanced {
                viewShortcut
                if !isCompact {
                    modePicker
                    if model.mode != .reading { InsertBlockMenu(model: model, onTemplate: onTemplate) }
                }
            }
            viewsButton
            infoButton
            if !isCompact { shareMenu }
            moreMenu
        }
        .font(.body)
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .task(id: fileRequest) {
            guard let request = fileRequest else { readerFiles = nil; return }
            let result = await LumenReaderFiles.read(request, in: model.library, markdown: true)
            guard !Task.isCancelled, request == fileRequest else { return }
            readerFiles = result
        }
        .accessibilityIdentifier("markdown.titleBar")
        .readsAIState(aiService, into: $aiState)
    }

    /// The pill's words: the title (semibold 15) over the folder and the open view (medium 12, muted).
    private var lumenTitleBlock: some View {
        InkTapArea(action: onRename) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: model.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Text(verbatim: lumenSubtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
        }
        .accessibilityHint(Text("Rename note"))
        .accessibilityShowsLargeContentViewer { Text(verbatim: model.title) }
        .accessibilityIdentifier("markdown.title")
    }

    /// On a phone the title opens the view menu. Rename remains in More.
    @ViewBuilder private var lumenPhoneTitle: some View {
        if model.editorMode == .advanced {
            VStack(spacing: 0) {
                InkMenuButton {
                    viewsPicker
                } label: {
                    VStack(spacing: 1) {
                        Text(verbatim: model.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text(model.mode.title)
                            Image(systemName: "chevron.down").imageScale(.small)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("markdown.mode")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("markdown.title")
        } else {
            lumenTitleBlock
        }
    }

    /// "Thesis · Live": the folder, then the open view in the Advanced editor.
    private var lumenSubtitle: String {
        guard model.editorMode == .advanced else { return context }
        let view = switch model.mode {
        case .live: L10n.tr("Live")
        case .source: L10n.tr("Source")
        case .reading: L10n.tr("Reading")
        }
        return context + " · " + view
    }

    private var backButton: some View {
        // Back still pops a linked note before leaving the root document.
        let library = LumenMarkdown.isOn && LumenFlags.shared.shell && pane?.path == model.path ? pane?.onLibrary : nil
        return TitleBarButton(label: library == nil ? backTitle : Text(verbatim: WSL.tr("Library")), id: "markdown.back", action: {
            if let library {
                model.saveNow()
                library()
            } else {
                onBack()
            }
        }) {
            Image(systemName: "chevron.backward")
        }
    }

    private var outlineButton: some View {
        TitleBarButton(label: Text("Outline"), id: "markdown.outline", isOn: showsOutline, action: onOutline) {
            Image(systemName: "sidebar.leading")
        }
    }

    private var titleBlock: some View {
        InkTapArea(action: onRename) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: context)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
                    .accessibilityIdentifier("markdown.context")
                Text(verbatim: model.title)
                    .font(.reading(.headline))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                    .accessibilityIdentifier("markdown.titleText")
            }
        }
        .accessibilityHint(Text("Rename note"))
        .accessibilityShowsLargeContentViewer { Text(verbatim: "\(context)\n\(model.title)") }
        .accessibilityIdentifier("markdown.title")
    }

    private var undoButton: some View {
        TitleBarButton(label: Text("Undo"), id: "markdown.undo", action: model.undo) {
            Image(systemName: "arrow.uturn.backward")
        }
        .disabled(!model.canUndo)
    }

    private var redoButton: some View {
        TitleBarButton(label: Text("Redo"), id: "markdown.redo", action: model.redo) {
            Image(systemName: "arrow.uturn.forward")
        }
        .disabled(!model.canRedo)
    }

    /// AUD-23: Views, as in the notebook's title bar, while AI and its Note views switch are on.
    @ViewBuilder
    private var viewsButton: some View {
        if aiService != nil, AIEntryRules.showsViews(aiState) {
            TitleBarButton(label: Text(verbatim: AIL10n.tr("Views")), id: "markdown.views", isOn: viewsOpen, action: onViews) {
                Image(systemName: "rectangle.stack")
            }
        }
    }

    private var infoButton: some View {
        TitleBarButton(label: Text("Note info"), id: "markdown.info", isOn: showsInfo, action: onInfo) {
            Image(systemName: "info.circle")
        }
    }

    @ViewBuilder
    private var shareMenu: some View {
        if let url = LumenMarkdown.isOn ? currentFiles?.shareURL : model.library.fileURL(for: model.path) {
            InkMenuButton {
                ShareLink(item: url) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                InkMenuItemButton {
                    if ItemLink.copy(path: model.path) != nil {
                        ToastCenter.post(L10n.tr("Link copied"))
                    }
                } label: {
                    Label("Copy link to this item", systemImage: "link")
                }
                .accessibilityIdentifier("markdown.share.copyLink")
                InkMenuItemButton {
                    model.saveNow()
                    if let store {
                        exchange.export(model.path, as: .pdf, withHistory: false, store: store)
                    }
                } label: {
                    Label("Export this page…", systemImage: "doc.badge.arrow.up")
                }
                .accessibilityIdentifier("markdown.share.exportPage")
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text("Share"))
            .accessibilityIdentifier("markdown.share")
        }
    }

    private var moreMenu: some View {
        InkMenuButton {
            if LumenMarkdown.isOn { LumenReaderTabActions(close: onBack) }
            if !LumenMarkdown.isOn && isCompact && model.editorMode == .advanced {
                viewsPicker
            }
            // #184: the editor in use; opens the Simple / Advanced sheet.
            InkMenuItemButton(model.editorMode == .simple ? Text(k: "Editor: Simple") : Text(k: "Editor: Advanced"),
                              systemImage: "textformat") { onEditorMode() }
                .accessibilityIdentifier("markdown.editorMode")
            Divider()
            if isCompact {
                InkMenuItemButton("Outline", systemImage: "list.bullet.indent") { onOutline() }
                InkMenuItemButton("Redo", systemImage: "arrow.uturn.forward") { model.redo() }
                    .disabled(!model.canRedo)
            }
            InkMenuItemButton("Rename", systemImage: "pencil") { onRename() }
            InkMenuItemButton("Move to…", systemImage: "folder") { onMove() }
            InkMenuItemButton {
                if ItemLink.copy(path: model.path) != nil {
                    ToastCenter.post(L10n.tr("Link copied"))
                }
            } label: {
                Label("Copy link to this item", systemImage: "link")
            }
            .accessibilityIdentifier("markdown.more.copyLink")
            InkMenuItemButton {
                model.saveNow()
                if let store {
                    exchange.export(model.path, as: .pdf, withHistory: false, store: store)
                }
            } label: {
                Label("Export this page…", systemImage: "doc.badge.arrow.up")
            }
            .accessibilityIdentifier("markdown.more.exportPage")
            ExportMenu(path: model.path, kind: .note, controller: exchange) { model.saveNow() }
            Divider()
            InkMenuItemButton { onTemplate() } label: { KLabel("Insert template", systemImage: "doc.on.doc") }
            InkMenuItemButton { onPresent() } label: { KLabel("Present", systemImage: "play.rectangle") }
                .accessibilityIdentifier("markdown.more.present")
            InkMenuItemButton(Text(history: "Version history"), systemImage: "clock.arrow.circlepath") { onHistory() }
                .accessibilityIdentifier("markdown.history")
            InkMenuItemButton("Graph", systemImage: "point.3.connected.trianglepath.dotted") { onGraph() }
                .accessibilityIdentifier("markdown.graph")
            InkMenuItemButton("Font", systemImage: "textformat") { onFont() }
                .accessibilityIdentifier("markdown.font")
            // AUD-26: the note read aloud (not an AI feature); LRN-16: cards from it, while AI's card switch is on.
            if aiService != nil {
                InkMenuItemButton(Text(audio: "Listen"), systemImage: "speaker.wave.2") { onListen() }
                    .accessibilityIdentifier("markdown.listen")
            }
            if let state = aiService?.aiState, state.enabled, state.features[.generateCards] ?? true {
                InkMenuItemButton(Text(s: "Make cards from this note"), systemImage: "rectangle.on.rectangle.angled") { onCardsFromNote() }
                    .accessibilityIdentifier("markdown.cardsFromNote")
            }
            if aiService?.isOn == true {
                Divider()
                // One AI item for both editors (flow 3, M12); the two sheets of flow 5 inside.
                InkMenuButton {
                    InkMenuItemButton(Text(ai: "Summarize"), systemImage: "sparkles") { onSummarize() }
                        .accessibilityIdentifier("markdown.summarize")
                    InkMenuItemButton(Text(ai: "Ask about this note"), systemImage: "questionmark.bubble") { onAsk() }
                        .accessibilityIdentifier("markdown.ask")
                } label: {
                    Label { Text(ai: "Summarize and ask") } icon: { Image(systemName: "sparkles") }
                }
                .accessibilityIdentifier("markdown.ai")
            }
            Divider()
            InkMenuItemButton("Delete", systemImage: "trash", role: .destructive) { onDelete() }
                .accessibilityIdentifier("markdown.delete")
        } label: {
            Image(systemName: LumenMarkdown.isOn ? "ellipsis" : "ellipsis.circle")
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
        }
        .accessibilityLabel(Text("More"))
        .accessibilityIdentifier("markdown.more")
    }

    private var barDivider: some View {
        Rectangle().fill(colors.outline).frame(width: 1, height: 24).padding(.horizontal, Tokens.Spacing.s1)
    }

    @ViewBuilder
    private var modePicker: some View {
        let selection = Binding(get: { model.mode }, set: { model.setMode($0) })
        if viewsAsMenu {
            InkMenuButton {
                InkPicker(selection: selection, kind: .inline) {
                    ForEach(MarkdownMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                } label: {
                    Text("View")
                }
            } label: {
                Image(systemName: model.mode == .reading ? "book" : (model.mode == .source ? "chevron.left.forwardslash.chevron.right" : "text.cursor"))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text("View"))
            .accessibilityIdentifier("markdown.mode")
        } else {
            // The views on a sunken track, the open one raised (flow 3).
            HStack(spacing: 2) {
                ForEach(MarkdownMode.allCases) { mode in
                    let selected = model.mode == mode
                    InkTapArea {
                        withInkAnimation(Tokens.Motion.select) { selection.wrappedValue = mode }
                    } label: {
                        Text(mode.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(selected ? colors.accent : colors.onSurface)
                            .lineLimit(1)
                            .padding(.horizontal, Tokens.Spacing.s3)
                            .frame(minHeight: 30)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(colors.surfaceRaised)
                                        .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            .padding(3)
            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .fixedSize()
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("View"))
            .accessibilityIdentifier("markdown.mode")
        }
    }

    /// Cmd-E switches views (MD-01 step 2), with the views shown or in More.
    private var viewShortcut: some View {
        InkBarButton { model.setMode(model.mode.next) } label: { EmptyView() }
            .keyboardShortcut("e", modifiers: .command)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    /// The views as checked rows at the top of More, on a phone (flow 3, M2).
    private var viewsPicker: some View {
        InkPicker(selection: Binding(get: { model.mode }, set: { model.setMode($0) }), kind: .inline) {
            ForEach(MarkdownMode.allCases) { mode in
                Text(mode.title).tag(mode)
            }
        } label: {
            Text("View")
        }
        .accessibilityIdentifier("markdown.mode")
    }
}

private struct TitleBarButton<Content: View>: View {
    let label: Text
    let id: String
    var isOn = false
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        InkTapArea(action: action) {
            content()
                .foregroundStyle(isOn ? colors.onAccentContainer : (isEnabled ? colors.onSurface : colors.onSurfaceDisabled))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                // Lumen: round, as the glass groups' buttons are.
                .inkSelected(isOn, in: RoundedRectangle(cornerRadius: LumenMarkdown.isOn ? Tokens.Size.hitTarget / 2 : Tokens.Radius.m,
                                                        style: .continuous))
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Formatting bar

/// The floating formatting bar (MD-01 step 3, flow 3): heading, bold,
/// italic and link to a note; list, task and quote; callout, code block,
/// math and table; the handwriting block. Strikethrough, highlight, code,
/// web link and numbered list are under "More formatting" at the end.
private struct FormattingBar: View {
    let model: MarkdownEditorModel
    var onTaskDate: () -> Void = {}

    @Environment(\.inkColors) private var colors
    @State private var pickedImage: PhotosPickerItem?

    /// The level of the heading on the cursor's line, 0 when it is no heading.
    private var headingLevel: Int {
        let ns = model.text as NSString
        guard ns.length > 0 else { return 0 }
        let line = ns.substring(with: MarkdownText.lineRange(in: ns, at: min(model.selection.location, ns.length)))
        let marks = line.prefix { $0 == "#" }.count
        return (1...6).contains(marks) && line.dropFirst(marks).first == " " ? marks : 0
    }

    var body: some View {
        // The whole bar when it fits, otherwise it scrolls.
        ViewThatFits(in: .horizontal) {
            buttons
            ScrollView(.horizontal, showsIndicators: false) { buttons }
        }
        // Lumen: a thick glass capsule (board `fbar`); otherwise the raised card.
        .markdownBarSurface()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Formatting"))
        .accessibilityIdentifier("markdown.formatting")
    }

    private var buttons: some View {
        HStack(spacing: 2) {
            button(.heading, Text("Heading"), isOn: headingLevel > 0) {
                HStack(alignment: .lastTextBaseline, spacing: 1) {
                    Text(verbatim: "H").font(LumenMarkdown.isOn ? .body.weight(.medium) : .reading(.body, weight: .semibold))
                    if headingLevel > 0 {
                        Text(verbatim: "\(headingLevel)").font(.caption2.weight(.semibold))
                    }
                }
            }
            button(.bold, Text("Bold")) { Text(verbatim: "B").font(.body.weight(LumenMarkdown.isOn ? .semibold : .heavy)) }
            button(.italic, Text("Italic")) { Text(verbatim: "I").font(LumenMarkdown.isOn ? .body.italic() : .reading(.title3).italic()) }
            if LumenMarkdown.isOn {
                button(.strike, Text("Strikethrough")) { Image(systemName: "strikethrough") }
                button(.highlight, Text("Highlight")) { Image(systemName: "highlighter") }
                button(.code, Text("Code")) { Image(systemName: "chevron.left.forwardslash.chevron.right") }
                divider
                button(.link, Text("Link")) { Image(systemName: "link") }
            }
            button(.wikilink, Text("Link to a note"), isOn: model.linkQuery != nil, minWidth: 46) {
                Text(verbatim: "[[ ]]").font(.system(.footnote, design: .monospaced).weight(.semibold)).kerning(-1)
            }
            if !LumenMarkdown.isOn { divider }
            button(.bullet, Text("Bulleted list")) { Image(systemName: "list.bullet") }
            if LumenMarkdown.isOn {
                button(.numbered, Text("Numbered list")) { Image(systemName: "list.number") }
            }
            button(.task, Text("Task"), isOn: model.currentTaskLine != nil) { Image(systemName: "checkmark.square") }
            button(.quote, Text("Quote")) { Image(systemName: "text.quote") }
            divider
            InkMenuButton {
                InsertBlockMenu.calloutButtons(model)
            } label: {
                barLabel { Image(systemName: "text.bubble") }
            }
            .accessibilityLabel(Text(k: "Callout"))
            .accessibilityIdentifier("format.callout")
            blockButton(Text(k: "Code block"), id: "format.codeBlock", action: { InsertBlockMenu.insertCode(model) }) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
            }
            blockButton(Text(k: "Math"), id: "format.math", action: { InsertBlockMenu.insertMath(model) }) {
                // The sigma reads the same way in both directions.
                Image(systemName: "sum").environment(\.layoutDirection, .leftToRight)
            }
            blockButton(Text(k: "Table"), id: "format.table", action: { InsertBlockMenu.insertTable(model) }) {
                Image(systemName: "tablecells")
            }
            divider
            if InkBlockHost.canCreate {
                blockButton(Text(k: "Handwriting block"), id: "format.ink", action: model.insertInkBlock) {
                    Image(systemName: "pencil")
                }
            }
            // An image from Photos, saved next to the note and embedded (flow 3, Write A1).
            PhotosPicker(selection: $pickedImage, matching: .images) {
                barLabel { Image(systemName: "photo") }
            }
            .accessibilityLabel(Text("Image"))
            .accessibilityIdentifier("format.image")
            .onChange(of: pickedImage) { _, item in
                guard let item else { return }
                pickedImage = nil
                Task { @MainActor in
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let png = UIImage(data: data)?.pngData(), let embed = model.embedImage(png) else { return }
                    model.insertBlock(embed + "\n", caret: (embed as NSString).length + 1)
                }
            }
            // Date and reminder for the task on the cursor's line (LRN-01 step 3).
            if model.currentTaskLine != nil {
                divider
                blockButton(Text(k: "Date and reminder"), id: "format.taskDate", action: onTaskDate) {
                    Image(systemName: "calendar.badge.clock")
                }
            }
            if !LumenMarkdown.isOn {
                InkMenuButton {
                    menuButton(.strike, "Strikethrough", "strikethrough")
                    menuButton(.highlight, "Highlight", "highlighter")
                    menuButton(.code, "Code", "chevron.left.forwardslash.chevron.right")
                    menuButton(.link, "Link", "link")
                    menuButton(.numbered, "Numbered list", "list.number")
                } label: {
                    barLabel { Image(systemName: "ellipsis") }
                }
                .accessibilityLabel(Text("More formatting"))
                .accessibilityIdentifier("format.more")
            }
        }
        .padding(.horizontal, LumenMarkdown.isOn ? 0 : Tokens.Spacing.s2)
        .padding(.vertical, 6)
        .fixedSize()
    }

    private var divider: some View {
        Rectangle().fill(colors.outline).frame(width: 1, height: 24).padding(.horizontal, 4)
    }

    /// 40 by 40 with 11 corners, on the accent container while it applies.
    private func barLabel<Icon: View>(isOn: Bool = false, minWidth: CGFloat = 40, @ViewBuilder icon: () -> Icon) -> some View {
        icon()
            .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, 6)
            .frame(minWidth: LumenMarkdown.isOn ? max(44, minWidth) : minWidth, minHeight: LumenMarkdown.isOn ? 44 : 40)
            .inkSelected(isOn, in: RoundedRectangle(cornerRadius: LumenMarkdown.isOn ? 22 : 11, style: .continuous))
            .contentShape(Rectangle())
    }

    private func button<Icon: View>(_ action: MarkdownFormatting.Action, _ label: Text, isOn: Bool = false, minWidth: CGFloat = 40,
                                    @ViewBuilder icon: () -> Icon) -> some View {
        InkTapArea {
            model.format(action)
        } label: {
            barLabel(isOn: isOn, minWidth: minWidth, icon: icon)
        }
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier("format.\(action.rawValue)")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    private func blockButton<Icon: View>(_ label: Text, id: String, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        InkTapArea(action: action) {
            barLabel(icon: icon)
        }
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
    }

    private func menuButton(_ action: MarkdownFormatting.Action, _ title: LocalizedStringKey, _ systemImage: String) -> some View {
        InkMenuItemButton(title, systemImage: systemImage) { model.format(action) }
            .accessibilityIdentifier("format.\(action.rawValue)")
    }
}

// MARK: - Wikilink picker

/// The note picker that opens after `[[` (MD-01 step 4, MD-05 step 7), as
/// flow 3 draws it: the typed part of each name in the accent,
/// the first match marked, "Create note" with its folder, and Cancel.
private struct LinkPicker: View {
    let model: MarkdownEditorModel

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    private var query: String { model.linkQuery?.query ?? "" }

    private var canCreate: Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return !q.isEmpty && !model.linkSuggestions.contains { $0.name.caseInsensitiveCompare(q) == .orderedSame }
    }

    private var folderName: String {
        let folder = LibraryPath.parent(model.path)
        return folder.isEmpty ? L10n.tr("All notes") : LibraryPath.lastComponent(folder)
    }

    var body: some View {
        // No "Link to a note · N matches" header (flow 3, M4): the list says it.
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(model.linkSuggestions.enumerated()), id: \.element.id) { index, entry in
                InkTapArea {
                    model.completeLink(with: MarkdownEditorModel.linkName(for: entry))
                } label: {
                    row(icon: entry.kind.systemImage, iconColor: index == 0 ? colors.accent : colors.onSurfaceMuted,
                        title: Text(highlighted(entry.shownName)),
                        detail: entry.parent.isEmpty ? "" : LibraryPath.lastComponent(entry.parent),
                        marked: index == 0)
                }
                .accessibilityIdentifier("linkPicker.note")
            }

            if canCreate {
                Rectangle().fill(LinkSuggestionsTokens.edge(colors)).frame(height: 1)
                    .padding(.horizontal, Tokens.Spacing.s1)
                    .padding(.vertical, 6)
                InkTapArea(action: create) {
                    row(icon: "plus", iconColor: colors.onSurfaceMuted,
                        title: Text("Create note “\(query)”"), detail: L10n.tr("in \(folderName)"), marked: false)
                }
                .accessibilityIdentifier("linkPicker.create")
            }

            HStack(spacing: Tokens.Spacing.s3) {
                Group {
                    if model.isEmbedLinkQuery {
                        Text(k: "Tap a note or file to embed it")
                    } else {
                        Text("Tap a note to link it")
                    }
                }
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                Spacer(minLength: 0)
                InkTapArea {
                    withInkAnimation(Tokens.Motion.bar) { model.dismissLinkPicker() }
                } label: {
                    Text("Cancel")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .padding(.vertical, 4)
                        .background(LinkSuggestionsTokens.hover(colors), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("linkPicker.cancel")
            }
            .padding(.leading, 10)
            .padding(.trailing, 4)
        }
        .padding(6)
        .frame(maxWidth: typeSize.isAccessibilitySize ? 680 : 420)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.16), radius: 22, y: 18)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
    }

    /// The folder sits at the end, or under the name at the accessibility sizes.
    private func row(icon: String, iconColor: Color, title: Text, detail: String, marked: Bool) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: icon)
                .foregroundStyle(iconColor)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    title.foregroundStyle(colors.onSurface)
                    if !detail.isEmpty {
                        Text(verbatim: detail).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                Spacer(minLength: 0)
            } else {
                title
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: detail)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .frame(minHeight: Tokens.Size.hitTarget)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(marked ? LinkSuggestionsTokens.readyFill(colors) : Color.clear)
        )
        .contentShape(Rectangle())
    }

    /// The name with the typed part in bold accent.
    private func highlighted(_ name: String) -> AttributedString {
        var text = AttributedString(name)
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty, let range = text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) {
            text[range].foregroundColor = colors.accent
            text[range].inlinePresentationIntent = .stronglyEmphasized
        }
        return text
    }

    private func create() {
        let name = query.trimmingCharacters(in: .whitespaces)
        do {
            let entry = try model.library.createNote(in: LibraryPath.parent(model.path), title: name)
            model.completeLink(with: LibraryPath.stem(entry.path))
            store.changed()
        } catch {
            model.errorMessage = error.userMessage
        }
    }
}

/// A property value as flow 3 draws it: 24 high with 7 corners, on the
/// raised surface with an outline, or in a status's tone (draft and the
/// like on the warning container, done on the success container).
struct PropertyChip: View {
    let property: PropertyEntry

    @Environment(\.inkColors) private var colors

    static func isTags(_ property: PropertyEntry) -> Bool {
        property.key == "tags" || property.key == "tag"
    }

    /// The tone of a `status` value, nil for any other property.
    private var tone: (fill: Color, text: Color)? {
        guard property.key.lowercased() == "status" else { return nil }
        switch StatusTone.of(property.displayValue) {
        case .done: return (colors.successContainer, colors.onSurface)
        case .open: return (colors.warningContainer, colors.warning)
        case .other: return nil
        }
    }

    var body: some View {
        let tone = tone
        Text(verbatim: property.displayValue)
            .font(.footnote.weight(.medium))
            .foregroundStyle(tone?.text ?? colors.onSurface)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(minHeight: 24)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tone?.fill ?? colors.surfaceRaised))
            .overlay {
                if tone == nil {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(colors.outline, lineWidth: 1)
                }
            }
            .accessibilityLabel(Text(verbatim: "\(property.key): \(property.displayValue)"))
    }
}

/// A tag, `#name` on the accent container with 6 corners.
struct TagChip: View {
    let tag: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        Text(verbatim: tag.hasPrefix("#") ? tag : "#" + tag)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(colors.onAccentContainer)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(colors.accentContainer))
    }
}

extension MarkdownEditorView {
    /// `[[Book.ink/audio/r_….m4a#t=754|12:34]]` opens the notebook and plays
    /// from that moment (AUD-02 point 8).
    func openTimeLink(_ link: WikiLink) -> Bool {
        guard let library = model.library as? AudioLibraryBackend, link.target.contains("/audio/r_") else { return false }
        var source = link.target + "#" + (link.heading ?? "t=0")
        if link.heading == nil, let written = Self.timeLink(to: link.target, in: model.text) {
            // The reading view gets links it can't resolve without their
            // fragment; the note's text still has it.
            source = written
        }
        guard let target = library.parseAudioTimeLink(source) else { return false }
        store.open(timeLink: target, from: model.title)
        return true
    }

    /// The first `[[target#t=…]]` in `text`.
    static func timeLink(to target: String, in text: String) -> String? {
        guard let start = text.range(of: "[[" + target + "#t="),
              let end = text.range(of: "]]", range: start.upperBound..<text.endIndex) else { return nil }
        return String(text[start.lowerBound..<end.upperBound])
    }
}

/// The page's text now and what differs from the saved note (DOC-16 "Refresh from the web").
struct WebRefresh: Identifiable {
    let id = UUID()
    /// The note's text with the page's changes merged in.
    var text: String
    /// "N paragraphs differ", as the core counted them.
    var count: Int
    var changes: [WebNoteText.Change]
}
