// SPDX-License-Identifier: GPL-3.0-or-later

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
                    Button(action: onBack) { backTitle }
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
    // M8: version history (ORG-12).
    @State private var showsHistory = false
    // M8: Export (SYN-21).
    @State private var exchange = ExchangeController()
    // M9: the local graph (MD-22).
    @State private var infoTab: NoteInfoPanel.Tab = .info
    @State private var showsGraphSheet = false
    /// Set when a note is opened from the graph, so the next note shows its
    /// graph too.
    @SceneStorage("markdown.graphFollows") private var graphFollows = false

    private var isCompact: Bool { sizeClass == .compact }

    var body: some View {
        VStack(spacing: 0) {
            MarkdownTitleBar(
                model: model, isCompact: isCompact, backTitle: backTitle, showsOutline: showsOutline, showsInfo: showsInfo,
                onBack: close,
                onOutline: { withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.long)) { showsOutline.toggle() } },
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
                exchange: exchange
            )
            HStack(spacing: 0) {
                if showsOutline && !isCompact {
                    OutlinePanel(model: model) { range in reveal(range) }
                        .frame(width: Tokens.Size.sidebarWidth)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    Divider()
                }
                editorArea
            }
        }
        .background(colors.surface)
        .background { ExchangeHost(controller: exchange) }
        .inspector(isPresented: $showsInfo) {
            NoteInfoPanel(
                model: model, tab: $infoTab, onOpenNote: onOpenNote, onOpenGraphNode: openGraphNode,
                onExpandGraph: { showsGraphSheet = true }, onClose: { showsInfo = false }
            )
                .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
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
                TagItemsScreen(tag: item.tag)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { tagSheet = nil }
                        }
                    }
            }
            .environment(store)
            .inkThemed()
        }
        .alert(Text("Rename note"), isPresented: $renaming) {
            TextField(text: $renameText) { Text("Name") }
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if model.rename(to: renameText) { store.changed() }
            }
        }
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: model.errorMessage ?? "")
        }
        .sheet(isPresented: $showsTemplates) {
            NoteTemplatePickerSheet(library: model.library, title: model.title, folder: LibraryPath.parent(model.path)) { choice in
                if model.mode == .reading { model.setMode(.live) }
                model.insertTemplateText(choice.result)
            }
            .environment(store)
            .inkThemed()
        }
        .sheet(isPresented: $showsTaskDate) {
            TaskDateSheet(fields: model.currentTaskLine?.task.fields ?? TaskFieldValues()) { fields in
                model.setFieldsOnCurrentTask(fields)
            }
            .inkThemed()
        }
        .fullScreenCover(isPresented: $presenting) {
            SlideShowView(library: model.library, notePath: model.path, text: model.text) { presenting = false }
                .inkThemed()
        }
        .sheet(item: Binding(get: { baseSource.map(BaseSheetItem.init) }, set: { baseSource = $0?.source })) { item in
            NavigationStack {
                BaseScreen(library: model.library, source: item.source) { path in
                    baseSource = nil
                    openPath(path, heading: nil)
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { baseSource = nil } label: { Text(k: "Done") }
                    }
                }
            }
            .environment(store)
            .inkThemed()
        }
        // Cmd-T inserts a template (MD-11 step 2).
        .background {
            Button { showsTemplates = true } label: { EmptyView() }
                .keyboardShortcut("t", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.saveNow() }
        }
        .sheet(isPresented: $showsHistory) {
            VersionHistorySheet(library: model.library, path: model.path) { version in
                model.takeRestoredText()
                store.show(HL.tr("Restored the version from \(version.time.formatted(.dateTime.day().month(.abbreviated).hour().minute()))"), undo: { model.undo() })
            }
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
                        Button("Done") { showsGraphSheet = false }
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
                    if model.mode == .live, !model.properties.isEmpty {
                        PropertiesStrip(properties: model.properties) { showsInfo = true }
                            .padding(.horizontal, Tokens.Spacing.s6)
                            .padding(.top, Tokens.Spacing.s3)
                    }
                    MarkdownTextView(
                        model: model,
                        revision: model.externalRevision,
                        revealRevision: model.revealRevision,
                        mode: model.mode == .reading ? lastEditMode : model.mode,
                        colors: colors,
                        onOpenLink: open,
                        onOpenBase: { baseSource = $0 },
                        onOpenPath: { openPath($0, heading: nil) },
                        remoteCursors: store.peers(on: model.path).compactMap { peer in
                            peer.cursor.map { RemoteCursor(name: peer.name, color: peer.color, anchor: $0.anchor, head: $0.head) }
                        },
                        authorSpans: store.showAuthors ? authorSpans : [],
                        followTop: store.followTarget?.item == model.path ? store.followTarget?.top : nil,
                        onUserScroll: { if store.followTarget != nil { store.unfollow() } }
                    )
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
                .frame(maxWidth: 768)
                .frame(maxWidth: .infinity)
                // Inside the inset, so the toast sits above the formatting bar.
                .libraryToast(store)
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: Tokens.Spacing.s2) {
                        if model.linkQuery != nil {
                            LinkPicker(model: model)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else if let suggestion = model.dateSuggestion {
                            DateSuggestionChip(match: suggestion.match, onAccept: model.acceptDateSuggestion,
                                               onDismiss: model.dismissDateSuggestion)
                        }
                        FormattingBar(model: model, onTemplate: { showsTemplates = true },
                                      onTaskDate: { showsTaskDate = true })
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.bottom, Tokens.Spacing.s2)
                    .animation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium), value: model.linkQuery == nil)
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

    private var aiService: AIService? { (model.library as? AILibraryBackend)?.ai }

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

    @Environment(\.inkColors) private var colors

    private var context: String {
        let folder = LibraryPath.parent(model.path)
        guard !folder.isEmpty else { return L10n.tr("All notes") }
        return folder.split(separator: "/").joined(separator: " › ")
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            TitleBarButton(label: backTitle, id: "markdown.back", action: onBack) {
                Image(systemName: "chevron.backward")
            }
            if !isCompact {
                TitleBarButton(label: Text("Outline"), id: "markdown.outline", isOn: showsOutline, action: onOutline) {
                    Image(systemName: "sidebar.leading")
                }
            }
            Button(action: onRename) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: context)
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 1)
                    Text(verbatim: model.title)
                        .font(.reading(.headline))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .padding(.leading, Tokens.Spacing.s1)
            .layoutPriority(1)
            .accessibilityHint(Text("Rename note"))
            .accessibilityIdentifier("markdown.title")

            Spacer(minLength: Tokens.Spacing.s2)

            PresenceBar(path: model.path)
                .padding(.trailing, Tokens.Spacing.s2)

            TitleBarButton(label: Text("Undo"), id: "markdown.undo", action: model.undo) {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo)
            if !isCompact {
                TitleBarButton(label: Text("Redo"), id: "markdown.redo", action: model.redo) {
                    Image(systemName: "arrow.uturn.forward")
                }
                .disabled(!model.canRedo)
                Divider().frame(height: 24).padding(.horizontal, Tokens.Spacing.s1)
            }

            modePicker

            TitleBarButton(label: Text("Note info"), id: "markdown.info", isOn: showsInfo, action: onInfo) {
                Image(systemName: "info.circle")
            }
            if !isCompact, let url = model.library.fileURL(for: model.path) {
                ShareLink(item: url) {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(colors.onSurface)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .accessibilityLabel(Text("Share"))
            }
            Menu {
                if isCompact {
                    Button { onOutline() } label: { Label("Outline", systemImage: "list.bullet.indent") }
                    Button { model.redo() } label: { Label("Redo", systemImage: "arrow.uturn.forward") }
                        .disabled(!model.canRedo)
                }
                Button { onRename() } label: { Label("Rename", systemImage: "pencil") }
                Button { onMove() } label: { Label("Move to…", systemImage: "folder") }
                ExportMenu(path: model.path, kind: .note, controller: exchange) { model.saveNow() }
                Divider()
                Button { onTemplate() } label: { KLabel("Insert template", systemImage: "doc.on.doc") }
                Button { onPresent() } label: { KLabel("Present", systemImage: "play.rectangle") }
                Button { onHistory() } label: {
                    Label { Text(history: "Version history") } icon: { Image(systemName: "clock.arrow.circlepath") }
                }
                .accessibilityIdentifier("markdown.history")
                Button { onGraph() } label: { Label("Graph", systemImage: "point.3.connected.trianglepath.dotted") }
                    .accessibilityIdentifier("markdown.graph")
                if aiService?.isOn == true {
                    Divider()
                    Button { onSummarize() } label: { Label { Text(ai: "Summarize") } icon: { Image(systemName: "sparkles") } }
                        .accessibilityIdentifier("markdown.summarize")
                    Button { onAsk() } label: { Label { Text(ai: "Ask about this note") } icon: { Image(systemName: "questionmark.bubble") } }
                        .accessibilityIdentifier("markdown.ask")
                }
                Divider()
                Button(role: .destructive) { onDelete() } label: { Label("Delete", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text("More"))
            .accessibilityIdentifier("markdown.more")
        }
        .font(.body)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(height: 60)
        .background(colors.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.outline).frame(height: 1)
        }
    }

    @ViewBuilder
    private var modePicker: some View {
        let selection = Binding(get: { model.mode }, set: { model.setMode($0) })
        if isCompact {
            Menu {
                Picker(selection: selection) {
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
            Picker(selection: selection) {
                ForEach(MarkdownMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            } label: {
                Text("View")
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityIdentifier("markdown.mode")
        }
        // Cmd-E switches views (MD-01 step 2).
        Button { model.setMode(model.mode.next) } label: { EmptyView() }
            .keyboardShortcut("e", modifiers: .command)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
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
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Formatting bar

/// The formatting bar (MD-01 step 3): heading, bold, italic, strikethrough,
/// highlight, code, link, wikilink, task, lists and quote.
private struct FormattingBar: View {
    let model: MarkdownEditorModel
    var onTemplate: () -> Void = {}
    var onTaskDate: () -> Void = {}

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                button(.heading, Text("Heading")) { Text(verbatim: "H").font(.reading(.body, weight: .semibold)) }
                button(.bold, Text("Bold")) { Image(systemName: "bold") }
                button(.italic, Text("Italic")) { Image(systemName: "italic") }
                button(.strike, Text("Strikethrough")) { Image(systemName: "strikethrough") }
                button(.highlight, Text("Highlight")) { Image(systemName: "highlighter") }
                button(.code, Text("Code")) { Image(systemName: "chevron.left.forwardslash.chevron.right") }
                divider
                button(.link, Text("Link")) { Image(systemName: "link") }
                button(.wikilink, Text("Link to a note")) { Text(verbatim: "[[ ]]").font(.system(.footnote, design: .monospaced).weight(.semibold)) }
                divider
                button(.task, Text("Task")) { Image(systemName: "checkmark.square") }
                button(.bullet, Text("Bulleted list")) { Image(systemName: "list.bullet") }
                button(.numbered, Text("Numbered list")) { Image(systemName: "list.number") }
                button(.quote, Text("Quote")) { Image(systemName: "text.quote") }
                divider
                // Date and reminder for the task on the cursor's line (LRN-01 step 3).
                if model.currentTaskLine != nil {
                    Button(action: onTaskDate) {
                        Image(systemName: "calendar.badge.clock")
                            .foregroundStyle(colors.onSurface)
                            .frame(minWidth: 40, minHeight: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(k: "Date and reminder"))
                    .accessibilityIdentifier("format.taskDate")
                }
                InsertBlockMenu(model: model, onTemplate: onTemplate)
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, 6)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 620)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Formatting"))
        .accessibilityIdentifier("markdown.formatting")
    }

    private var divider: some View {
        Rectangle().fill(colors.outline).frame(width: 1, height: 24).padding(.horizontal, 4)
    }

    private func button<Icon: View>(_ action: MarkdownFormatting.Action, _ label: Text, @ViewBuilder icon: () -> Icon) -> some View {
        Button {
            model.format(action)
        } label: {
            icon()
                .foregroundStyle(colors.onSurface)
                .frame(minWidth: 40, minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("format.\(action.rawValue)")
    }
}

// MARK: - Wikilink picker

/// The note picker that opens after `[[` (MD-01 step 4, MD-05 step 7).
private struct LinkPicker: View {
    let model: MarkdownEditorModel

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    private var query: String { model.linkQuery?.query ?? "" }

    private var canCreate: Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return !q.isEmpty && !model.linkSuggestions.contains { $0.name.caseInsensitiveCompare(q) == .orderedSame }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Link to a note")
                Spacer()
                Text(model.linkSuggestions.count, format: .number)
            }
            .font(.caption)
            .foregroundStyle(colors.onSurfaceMuted)
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s2)

            ForEach(model.linkSuggestions) { entry in
                Button {
                    model.completeLink(with: MarkdownEditorModel.linkName(for: entry))
                } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: entry.kind.systemImage)
                            .foregroundStyle(colors.accent)
                        Text(verbatim: entry.shownName)
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(wrappingAtLargeSizes: 1)
                        Spacer(minLength: 0)
                        Text(verbatim: entry.parent.isEmpty ? "" : LibraryPath.lastComponent(entry.parent))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("linkPicker.note")
            }

            if canCreate {
                Divider().padding(.horizontal, Tokens.Spacing.s1)
                Button(action: create) {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: "plus")
                        Text("Create note “\(query)”")
                            .lineLimit(wrappingAtLargeSizes: 1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(colors.accent)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("linkPicker.create")
            }
        }
        .padding(Tokens.Spacing.s1)
        .frame(maxWidth: 440)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(0.12), radius: 22, y: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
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

// MARK: - Properties strip

/// The note's properties as chips above the text in live view (MD-10).
private struct PropertiesStrip: View {
    let properties: [PropertyEntry]
    let onOpen: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) {
                ForEach(properties) { property in
                    if property.key == "tags" || property.key == "tag" {
                        ForEach(property.listValues, id: \.self) { tag in
                            Text(verbatim: tag.hasPrefix("#") ? tag : "#" + tag)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(colors.onAccentContainer)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: Tokens.Radius.s).fill(colors.accentContainer))
                        }
                    } else {
                        Text(verbatim: property.displayValue)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 7).fill(colors.surfaceRaised))
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(colors.outline, lineWidth: 1))
                            .accessibilityLabel(Text(verbatim: "\(property.key): \(property.displayValue)"))
                    }
                }
            }
        }
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Properties"))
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
