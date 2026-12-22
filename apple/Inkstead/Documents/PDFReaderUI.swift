// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// The PDF reader (flow 4, Read A1): the title bar, the page strip or the
/// sidebar, the pages, a note beside them (Read A3), and the pen tray, the
/// selection menu and the search panel over the pages.
///
/// The title bar is the system's toolbar (Liquid Glass on iOS 26). From 560 pt wide the reader has the iPad layout
/// (half Split View on an 11-inch iPad, the open iPhone Duo); below it the iPhone layout, with the reader tools in a
/// bottom bar and the page pill over the page.
struct PDFReaderView: View {
    @Bindable var model: PDFReaderModel
    let backTitle: Text
    let startPage: Int
    let onClose: () -> Void

    @State private var showsSidebar: Bool?
    @State private var sidebarTab: DocumentSidebarTab = .contents
    @State private var askingPage = false
    /// Why Close didn't close: answers not taken, or the form not saved.
    @State private var closeProblem: String?
    @State private var pageEntry = ""
    @State private var showsExport = false
    @State private var sharedPageExport: SharedFile?
    @State private var showsHistory = false
    @Environment(\.workspacePane) private var workspacePane
    @State private var showsSearch = false
    /// Lumen: the annotation tray's place, the notebook's own (one per device class, through the core).
    @State private var lumenTray: LumenTrayState?
    /// Lumen: Read or Write (board read/pdf.js `pdf-mode`), the inspector and where its panel is (for the tray), and
    /// the note that the file stays a PDF.
    @State private var lumenMode: LumenPDFMode = .read
    @State private var showsInspector = false
    @State private var paper = ReaderPages.paper
    @State private var inspectorFrame: CGRect?
    @State private var showsWriteNote = false
    /// Cards from this note (LRN-16) or Listen (AUD-26), beside the page.
    @State private var notePanel: NoteSidePanelItem?
    @State private var showsInfo = false
    /// More › Recognize text… asks before it starts.
    @State private var askingRecognize = false
    /// The note beside the pages (Read A3), and whether it is on the leading side.
    @State private var splitNote: String?
    /// The note beside the pages is an excerpt collection, shown as one (Margin A4).
    @State private var splitIsCollection = false
    @State private var noteLeading = false
    /// The excerpt waiting for a note to go to (Send to…, Drag to note).
    @State private var excerptPick: ExcerptPick?
    @State private var pickingNote = false
    /// Send to…'s "Open side by side" switch (iPad).
    @State private var sendBeside = false
    @State private var lookUp: LookUpTerm?
    @State private var flashcard: FlashcardDraft?
    /// Flow 10: recognizing the text of a scanned PDF.
    @State private var ocr = DocumentOCR()
    /// P1: a tap in the middle of the page hides the title bar, the strip and the scrubber.
    @State private var barsHidden = false
    /// The reader's own width: the layout follows the space it has, not the size class (A4-1).
    @State private var width: CGFloat = 0
    @State private var pagesSize: CGSize = .zero
    /// The hint that shows once, when a PDF first opens, and fades after 4 s.
    @AppStorage("pdf.readerHint.shown") private var readerHintShown = false
    @AppStorage(DocumentPreferences.pageTurnKey) private var pageTurn = DocumentPreferences.PageTurn.defaultValue
    @AppStorage(DocumentPreferences.pageStripKey) private var storedPageStrip: Bool?
    @AppStorage(DocumentPreferences.twoFingerTapKey) private var twoFingerTap = DocumentPreferences.TwoFingerTap.defaultValue
    @State private var pageStrip = PDFPageStripVisibility()
    @State private var showsReaderHint = false
    /// "2 of 6 filled" in the form bar (P8).
    @State private var formCount = FormCount()

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    /// On the open iPhone Duo: where the hinge is. Nothing of the reader's own sits on it.
    @Environment(\.foldOffset) private var foldOffset
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    /// A4-1: the iPhone layout below 560 pt (iPhone, Slide Over, a third of Split View, the folded Duo).
    private var isNarrow: Bool { width > 0 ? width < 560 : sizeClass == .compact }

    /// From 780 pt the bar has room for the page field and Share, and the title names the chapter; below it both
    /// are in More (design `x4fold`).
    private var hasRoomForAll: Bool { !isNarrow && (width == 0 || width >= 780) }

    private var annotating: Bool { model.tool != .select }
    @State private var readerFiles: LumenReaderFiles?

    private var fileRequest: LumenReaderFiles.Request? {
        guard lumen else { return nil }
        return LumenReaderFiles.Request(store: store, library: model.library, path: model.path,
                                        collection: model.collectionCandidate,
                                        annotations: model.highlights.count, bookmarks: model.bookmarks.count)
    }

    private var currentFiles: LumenReaderFiles? {
        readerFiles?.request == fileRequest ? readerFiles : nil
    }

    private var lumen: Bool { LumenFlags.shared.pdf }
    /// Lumen, Write: the pens stay out, like a notebook's. Only what the reader shows changes.
    private var writing: Bool { lumen && lumenMode == .write }
    /// The pen tray is up: Annotate is on, or the PDF is in Write.
    private var penOut: Bool { annotating || writing }

    /// The sidebar opens on request; the page strip stands in for it (Read A1).
    private var sidebarVisible: Bool { showsSidebar ?? false }

    private var pageStripDefault: Bool {
        // Make room for writing before the inspector opens. An explicit strip choice still wins.
        if lumen, (penOut || showsInspector), !isNarrow, storedPageStrip == nil { return false }
        return DocumentPreferences.pageStripDefault(stored: storedPageStrip, isNarrow: isNarrow)
    }

    private var showsStrip: Bool {
        pageStrip.isEnabled(default: pageStripDefault) && !sidebarVisible && splitNote == nil && !barsHidden
    }

    private func toggleStrip() {
        withInkAnimation(Tokens.Motion.panel) {
            pageStrip.setEnabled(!showsStrip)
            if pageStrip.isEnabled(default: pageStripDefault) {
                showsSidebar = false
                barsHidden = false
            }
        }
    }

    /// A left hand gets the sidebar and the page strip on the other side (flow 11).
    @State private var hand = WritingHandSetting.shared
    @Environment(\.layoutDirection) private var direction
    private var panelTrails: Bool { HandLayout.panelTrails(hand: hand.hand, rightToLeft: direction == .rightToLeft) }

    @ViewBuilder
    private var sidePanel: some View {
        if lumen {
            let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
            LumenPDFSidebar(model: model, tab: Binding(
                get: { sidebarVisible ? sidebarTab : .pages },
                set: { sidebarTab = $0; showsSidebar = true }
            ), paper: paper, expanded: sidebarVisible, onOpenNotesFile: openNotesFile) {
                showsSidebar = false
                pageStrip.setEnabled(false)
            }
            .frame(width: min(width * 0.43, typeSize.isAccessibilitySize ? 400 : 300))
            .background(colors.surfaceRaised)
            .clipShape(shape)
            .lumenCardShadow(in: shape)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .padding(.top, 4)
        } else if sidebarVisible {
            DocumentSidebar(model: model, tab: $sidebarTab, onOpenNotesFile: openNotesFile)
                .frame(width: typeSize.isAccessibilitySize ? 440 : 340)
                .transition(.inkSlide(HandLayout.panelEdge(hand: hand.hand, rightToLeft: direction == .rightToLeft), Tokens.Motion.panel))
        } else if showsStrip {
            PDFPageStrip(model: model, paper: paper)
                .frame(width: 96)
        }
    }

    // SwiftUI nests every modifier into the type of the view, and the Swift runtime reads that type
    // recursively, on the main thread's stack. As one chain this screen ran the stack out on an iPad when a
    // document opened. So it is built in stages, and `AnyView` ends the type between them.
    var body: some View {
        lifecycle(AnyView(dialogs(AnyView(sheets(AnyView(navigation))))))
    }

    /// The document with its bars and the search panel.
    var navigation: some View {
        NavigationStack {
            AnyView(readerBody)
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarBackButtonHidden(true)
                .toolbar { if !lumen { titleBarItems } }
                .toolbar(lumen || barsHidden ? .hidden : .visible, for: .navigationBar)
                .toolbar(lumen || barsHidden || !isNarrow ? .hidden : .visible, for: .bottomBar)
                .modifier(ReaderBarFill(color: colors.surface))
                .statusBarHidden(barsHidden)
                .noteSidePanel($notePanel, isCompact: isNarrow)
                // The side-panel element: from the trailing edge on iPad, a sheet on iPhone by itself.
                .inspector(isPresented: $showsSearch) {
                    DocumentSearchPanel(model: model) {
                        withInkAnimation(Tokens.Motion.panel) { showsSearch = false }
                    }
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 440)
                    .presentationDetents([.medium, .large])
                    .inkThemed()
                }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// The sheets over the document.
    func sheets(_ content: AnyView) -> some View {
        content
            .sheet(isPresented: Binding(get: { sidebarVisible && isNarrow }, set: { showsSidebar = $0 })) {
                NavigationStack {
                    DocumentSidebar(model: model, tab: $sidebarTab, onOpenNotesFile: openNotesFile)
                        .navigationTitle(Text(verbatim: model.title))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                InkBarButton("Done") { showsSidebar = false }
                            }
                        }
                }
                .presentationDetents([.medium, .large])
                .inkThemed()
            }
            // An excerpt from a selection (Clip to note) asks in a sheet; one the
            // pen looped gets the menu by its loop.
            .sheet(item: Binding(get: { model.excerptArea?.fromPen == false ? model.excerptArea : nil },
                                 set: { if $0 == nil, model.excerptArea?.fromPen == false { model.excerptArea = nil } })) { area in
                ExcerptSheet(model: model, area: area)
                    .inkThemed()
            }
            .sheet(item: $excerptPick) { pick in
                NavigationStack {
                    NotePicker(library: model.library, title: pick.openBeside ? "Note side by side" : "Send to…",
                               newNoteFolder: LibraryPath.parent(model.path),
                               openBeside: pick.openBeside || isNarrow ? nil : $sendBeside) { path in
                        excerptPick = nil
                        sendExcerpt(pick.area, to: path, openBeside: pick.openBeside || sendBeside)
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            InkBarButton("Cancel") { excerptPick = nil }
                        }
                    }
                }
                .inkThemed()
            }
            .sheet(isPresented: $showsExport) {
                PDFExportSheet(model: model)
                    .inkThemed()
            }
            .modifier(PDFWorkspaceSyncModifier(
                model: model,
                workspacePane: workspacePane,
                sharedPageExport: $sharedPageExport
            ))
            .sheet(isPresented: $showsInfo) {
                PDFInfoSheet(model: model)
                    .inkThemed()
            }
            .sheet(isPresented: $pickingNote) {
                NavigationStack {
                    NotePicker(library: model.library, title: "Note side by side") { path in
                        pickingNote = false
                        openBeside(path)
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            InkBarButton("Cancel") { pickingNote = false }
                        }
                    }
                }
                .inkThemed()
            }
            .sheet(item: $flashcard) { draft in
                FlashcardSheet(draft: draft, source: L10n.tr("\(model.title), p. \(draft.page + 1)")) { front, back in
                    model.addFlashcard(front: front, back: back, page: draft.page)
                }
                .inkThemed()
            }
            .sheet(isPresented: $showsHistory) {
                if let source = DocumentVersionSource(document: model.backend) {
                    VersionHistorySheet(source: source) { _ in
                        model.pullRemoteChanges()
                    }
                    .inkThemed()
                }
            }
    }

    /// The questions and messages over the document.
    func dialogs(_ content: AnyView) -> some View {
        content
            // The Dialog element with its Text field.
            .inkAlert(
                Text("Go to page"),
                isPresented: $askingPage,
                message: Text("Page \(model.currentPage + 1) of \(model.pageCount)"),
                actions: [
                    InkAlertAction(Text("Cancel"), role: .cancel),
                    InkAlertAction(Text("Go")) { goToEnteredPage() },
                ],
                field: AnyView(InkTextField(Text("Page number or label"), text: $pageEntry).keyboardType(.numbersAndPunctuation))
            )
            .inkAlert(
                Text("Recognize text in \(max(ocr.total - ocr.done, 1)) pages?"),
                isPresented: $askingRecognize,
                message: Text("Inkstead can read the text on this device and add it under the pages. The pages look the same."),
                actions: [
                    InkAlertAction(Text("Not now"), role: .cancel),
                    InkAlertAction(Text("Recognize")) { withInkAnimation(Tokens.Motion.bar) { ocr.start() } },
                ]
            )
            .inkAlert(
                Text("Something went wrong"),
                isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
                message: Text(verbatim: model.errorMessage ?? ""),
                actions: [InkAlertAction(Text("OK"), role: .cancel)]
            )
            // Close found answers that aren't saved: stay, copy them, or close anyway (they come back when it opens again).
            .inkAlert(
                Text("Close this form?"),
                isPresented: Binding(get: { closeProblem != nil }, set: { if !$0 { closeProblem = nil } }),
                message: Text(verbatim: closeMessage),
                actions: closeActions
            )
    }

    /// What the screen does when it opens, changes and closes.
    func lifecycle(_ content: AnyView) -> some View {
        content
            .onChange(of: scenePhase) { _, phase in
                // An answer still being typed goes to the core first, so it isn't only on screen.
                if phase != .active {
                    model.commitFieldDrafts()
                    model.saveNow()
                }
            }
            .onDisappear {
                model.commitFieldDrafts()
                model.saveNow()
            }
            .onChange(of: model.currentPage, initial: true) { _, page in
                store?.notePosition(pageID: String(page))
            }
            .onChange(of: store?.remoteDocument) { _, change in
                guard let change else { return }
                let path = model.path
                if change.concerns(path) || change.concerns(path + ".md") || change.concerns(path + ".ink") {
                    model.pullRemoteChanges()
                }
            }
            // Annotating, or a selection, brings the bars back.
            .onChange(of: model.tool) { _, _ in
                if barsHidden { withInkAnimation(Tokens.Motion.bar) { barsHidden = false } }
            }
            .inkAnimation(Tokens.Motion.bar, value: ocr.phase)
            .onAppear {
                ocr.attach(model)
                if !readerHintShown {
                    readerHintShown = true
                    showsReaderHint = true
                }
            }
            .task(id: model.path) {
                let key = Self.splitKey(model.path)
                guard splitNote == nil, let saved = UserDefaults.standard.string(forKey: key) else { return }
                let library = UncheckedSendable(model.library)
                let exists = await Task.detached(priority: .userInitiated) {
                    (try? library.value.item(saved)) != nil
                }.value
                guard exists, !Task.isCancelled, splitNote == nil, UserDefaults.standard.string(forKey: key) == saved else { return }
                splitNote = saved
                splitIsCollection = UserDefaults.standard.bool(forKey: key + ".collection")
            }
            .task(id: fileRequest) {
                guard let request = fileRequest else { readerFiles = nil; return }
                let result = await LumenReaderFiles.read(request, in: model.library)
                guard !Task.isCancelled, request == fileRequest else { return }
                readerFiles = result
            }
            .task(id: showsReaderHint) {
                guard showsReaderHint else { return }
                try? await Task.sleep(for: .seconds(4))
                withInkExit(Tokens.Motion.toast) { showsReaderHint = false }
            }
            .task(id: model.hasForm) {
                // The count follows the fields as they are filled in, with the keyboard or a tap on a box.
                while model.hasForm, !Task.isCancelled {
                    countFormFields()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            .task(id: model.toast) {
                guard model.toast != nil else { model.toastShowsCollection = false; return }
                if let seconds = model.toastSeconds { try? await Task.sleep(for: .seconds(seconds)) } else { await InkMotion.toastHold() }
                // A newer toast cancels this wait; it must not clear that one (as the scan review, r12).
                guard !Task.isCancelled else { return }
                withInkExit(Tokens.Motion.toast) { model.toast = nil }
            }
            // Search the book (Look up, the selection's More) opens the search panel with the words.
            .onChange(of: model.searchRequest) { withInkAnimation(Tokens.Motion.panel) { showsSearch = true } }
    }

    var readerBody: some View {
        VStack(spacing: 0) {
            if lumen, !barsHidden { lumenHeader }
            DocumentOCRBar(ocr: ocr)
            if isNarrow, showsStrip {
                PDFPageStrip(model: model, horizontal: true, lumen: lumen, paper: paper)
            }
            HStack(spacing: 0) {
                if !isNarrow, !panelTrails, !lumen || !barsHidden, sidebarVisible || showsStrip {
                    sidePanel
                    if !lumen { Rectangle().fill(colors.outline).frame(width: 1) }
                }
                if let splitNote, noteLeading, !isNarrow {
                    notePane(splitNote)
                    Rectangle().fill(colors.outline).frame(width: 1)
                }
                AnyView(pages)
                    .padding(.horizontal, lumen && !barsHidden ? (isNarrow ? 10 : 16) : 0)
                    .padding(.top, lumen && !barsHidden ? 4 : 0)
                if let splitNote, !noteLeading, !isNarrow {
                    Rectangle().fill(colors.outline).frame(width: 1)
                    notePane(splitNote)
                }
                if !isNarrow, panelTrails, !lumen || !barsHidden, sidebarVisible || showsStrip {
                    if !lumen { Rectangle().fill(colors.outline).frame(width: 1) }
                    sidePanel
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if lumen, isNarrow, !barsHidden { lumenPhoneTools }
        }
        .background {
            if lumen {
                LumenPDFWell.color(colors).ignoresSafeArea()
            } else {
                colors.surfaceSunken
            }
        }
    }

    static func splitKey(_ path: String) -> String { "pdf.splitNote.\(path)" }

    /// Opens `File.pdf.md` in place of the reader, when it exists. It opens to read, with "Open the PDF" (P7).
    private var openNotesFile: (() -> Void)? {
        guard let store else { return nil }
        let notes = lumen ? currentFiles?.notes : try? store.backend?.item(model.path + ".md")
        guard let entry = notes else { return nil }
        return {
            close()
            store.open(entry, from: model.title)
        }
    }

    // MARK: Pages

    /// Where a popover from the words points: the selection, else the middle of the page.
    private var selectionAnchor: CGRect {
        if let frame = model.selectionFrame, frame.width > 0 { return frame }
        return CGRect(x: pagesSize.width / 2 - 1, y: pagesSize.height / 3, width: 2, height: 2)
    }

    /// Lumen: the room a docked tray keeps at its edge while the pens are out (as in the notebook).
    private var lumenPageInsets: EdgeInsets {
        guard lumen, penOut, model.textSelection == nil, let lumenTray else { return EdgeInsets() }
        return LumenTrayLayout.pageInsets(lumenTray.dock, tray: lumenTray.traySize,
                                          margin: LumenTrayLayout.margin(compact: isNarrow), folded: lumenTray.folded,
                                          direction: direction)
    }

    private var inspectorRoom: CGFloat {
        guard lumen, showsInspector, !isNarrow else { return 0 }
        return LumenTrayLayout.inspectorRoom(width: pagesSize.width, pageInsets: lumenPageInsets)
    }

    private var floatingInspector: Bool {
        lumen && showsInspector && !isNarrow && inspectorRoom == 0
    }

    var pages: some View {
        ZStack(alignment: .bottom) {
            PDFReaderRepresentable(model: model, startPage: startPage, pageTurn: pageTurn, twoFingerTap: twoFingerTap,
                                   inspectorInset: LumenTrayLayout.inspectorScrollRoom(
                                    floating: floatingInspector,
                                    direction: direction)) {
                twoFingerTap.perform(undo: model.undo, toggleStrip: toggleStrip)
            }
                // A PDF looks the same in every language: its pages never mirror or align right in Arabic; only the
                // chrome around them does (review 2, PDF must-fix 6).
                .environment(\.layoutDirection, .leftToRight)
                // Lumen: a docked tray keeps its edge, so it never lies on the page's text; the pages fit the width
                // that is left (review 2, notebook must-fix 2, PDF must-fixes 2 and 4).
                .padding(LumenTrayLayout.visibleInsets(lumenPageInsets, floatingInspector: floatingInspector))
                .padding(.trailing, inspectorRoom)
                .ignoresSafeArea(edges: .bottom)
                .accessibilityIdentifier("pdf.pages")
                // P1: a tap in the middle of the page, while reading, hides the bars (or brings them back).
                // A tap outside the excerpt pen's menu closes it.
                .simultaneousGesture(
                    SpatialTapGesture().onEnded {
                        if model.excerptArea?.fromPen == true { closeExcerpt() } else { middleTap(at: $0.location) }
                    },
                    including: annotating && model.excerptArea?.fromPen != true ? .subviews : .all
                )
                .accessibilityAction(named: barsHidden ? Text("Show controls") : Text("Hide controls")) { toggleBars() }
            // Main: a page inserted after a PDF page, over the PDF.
            if let id = model.insertedPageShown {
                InsertedPageView(model: model, id: id)
                    .transition(.inkFade)
            }
            if model.textSelection != nil {
                GeometryReader { proxy in
                    SelectionMenu(
                        model: model,
                        lumen: lumen,
                        onLookUp: { text in lookUp = LookUpTerm(text: text) },
                        onFlashcard: { text, page in flashcard = FlashcardDraft(back: text, page: page) }
                    )
                    .frame(width: min(720, proxy.size.width - 2 * Tokens.Spacing.s4))
                    .fixedSize(horizontal: false, vertical: true)
                    .position(menuCenter(in: proxy.size))
                }
                .transition(.inkFade)
            }
            if let area = model.excerptArea, area.fromPen {
                GeometryReader { proxy in
                    ExcerptMenu(
                        model: model, area: area,
                        onToNote: { toNote(area) },
                        onSend: { excerptPick = ExcerptPick(area: area, openBeside: false) },
                        onCollection: { addToCollection(area) },
                        onCancel: closeExcerpt
                    )
                    .frame(width: min(440, proxy.size.width - 2 * Tokens.Spacing.s4))
                    .fixedSize(horizontal: false, vertical: true)
                    .position(excerptMenuCenter(in: proxy.size))
                }
                .transition(.inkFade)
            }
            AnyView(bottomBars)
            // Lumen: the annotation tray over the pages, docked or floating; only its grip moves it.
            if lumen, penOut, model.textSelection == nil, let lumenTray {
                LumenPDFTrayLayer(model: model, tray: lumenTray, isCompact: isNarrow,
                                  inspector: showsInspector && !isNarrow ? inspectorFrame : nil, floatingInspector: floatingInspector)
                    .transition(.inkFade)
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { pagesSize = $0 }
        .overlay(alignment: .trailing) {
            if lumen, showsInspector, !isNarrow {
                // Lumen: the inspector as a panel at the page's trailing side (iPad), the left in Arabic (HIG).
                LumenInspectorPanel(onFrame: { inspectorFrame = $0 }) { inspector(isSheet: false) }
                    .transition(.inkSlide(.trailing, Tokens.Motion.panel))
            } else if !lumen, !isNarrow, !barsHidden, model.pageCount > 1 {
                PageScrubber(model: model)
            }
        }
        .overlay(alignment: .top) {
            if lumen, writing, showsWriteNote, !barsHidden {
                writeNote
            }
        }
        .task(id: lumen) {
            if lumen, lumenTray == nil { lumenTray = LumenTrayState(store: LumenTrayStores.store(for: model.library)) }
        }
        // Lumen: the inspector as a large sheet (iPhone).
        .sheet(isPresented: Binding(get: { lumen && isNarrow && showsInspector }, set: { showsInspector = $0 })) {
            inspector(isSheet: true)
                .presentationBackground(colors.surfaceGrouped)
                .inkThemed()
                .presentationDetents([.large])
        }
        // The highlight editor and Look up pop from the words on iPad; on iPhone (and on the open Duo, which
        // takes the compact width) they are sheets (popover and look-up-card elements).
        .popover(item: $model.activeHighlight, attachmentAnchor: .rect(.rect(selectionAnchor))) { highlight in
            HighlightEditorSheet(model: model, highlight: highlight)
                .frame(idealWidth: 380, idealHeight: 560)
                .presentationCompactAdaptation(.sheet)
                .inkThemed()
        }
        .popover(item: $lookUp, attachmentAnchor: .rect(.rect(selectionAnchor))) { term in
            LookUpView(term: term.text)
                .frame(idealWidth: 400, idealHeight: 520)
                .presentationCompactAdaptation(.sheet)
        }
        // The margin card beside the page (extra-margin element).
        .popover(isPresented: $model.showsMarginSheet, attachmentAnchor: .point(.trailing)) {
            MarginSheet(model: model)
                .frame(idealWidth: 380, idealHeight: 460)
                .presentationCompactAdaptation(.sheet)
                .inkThemed()
        }
    }

    /// The bars over the bottom of the pages: Back to page, the toast, the hints, the form bar, the pen tray and,
    /// on iPhone, the page pill. On the open Duo they keep to the half after the hinge.
    var bottomBars: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            if let prompt = model.externalAnnotationPrompt, model.textSelection == nil {
                PDFExternalTakeoverBanner(
                    prompt: prompt,
                    askAgain: $model.askAgainForExternalAnnotations,
                    onTakeOver: { _ = model.takeOverExternalAnnotations(onPage: prompt.page) },
                    onKeep: { model.dismissExternalAnnotationPrompt() }
                )
                .transition(.inkSlide(.bottom))
            }
            if let back = model.backPage, model.textSelection == nil {
                BackToPagePill(label: model.pageLabel(back), onBack: model.goBack, onDismiss: model.dismissBack)
                    .transition(.inkSlide(.bottom))
            }
            if let toast = model.toast {
                ToastBar(toast: LibraryToast(
                    message: toast,
                    actionTitle: model.toastShowsCollection ? L10n.tr("Show") : nil,
                    action: model.toastShowsCollection ? { showCollection() } : nil
                )) { model.toast = nil }
                    .transition(.inkSlide(.bottom))
            }
            if model.marginPull != nil {
                // Margin A2: what pulling the edge does.
                HintBar(text: Text("Pull any page edge to make room for notes. Pull it back to remove the margin."), symbol: "hand.raised")
                    .transition(.inkFade)
            } else if model.textSelection == nil, annotating {
                if model.tool == .excerpt, model.excerptArea == nil {
                    HintBar(text: Text("Draw a loop around a formula, figure or sentence"))
                } else if model.tool == .lasso, model.lassoSelection == nil {
                    HintBar(text: Text("Circle your ink to select it"))
                }
                if !lumen {
                    PDFPenTray(model: model)
                        .transition(.inkSlide(.bottom))
                }
            } else if model.textSelection == nil, !barsHidden {
                if showsReaderHint {
                    HintBar(text: Text("Tap the middle of the page to hide the controls"), symbol: "hand.tap")
                        .transition(.inkFade)
                        .accessibilityIdentifier("pdf.readerHint")
                }
                if model.hasForm {
                    FormBar(model: model, count: formCount) { endFormEditing() }
                        .transition(.inkSlide(.bottom))
                }
                if lumen, !isNarrow, !penOut, model.pageCount > 0 {
                    LumenPDFPager(model: model, goToPage: {
                        pageEntry = ""
                        askingPage = true
                    }) {
                        previousPageButton
                    } next: {
                        nextPageButton
                    }
                } else if !lumen, isNarrow, model.pageCount > 0 {
                    InkPagePill(
                        page: model.currentPage + 1, of: model.pageCount,
                        label: Text("Page \(model.currentPage + 1) of \(model.pageCount)")
                    ) {
                        sidebarTab = .contents
                        showsSidebar = true
                    }
                    .accessibilityIdentifier("pdf.pagePill")
                }
            }
        }
        .padding(.bottom, Tokens.Spacing.s4)
        .modifier(LumenPDFTrayRoom(tray: lumen && penOut && model.textSelection == nil ? lumenTray : nil, isCompact: isNarrow))
        .padding(.horizontal, Tokens.Spacing.s4)
        .inFoldHalf()
        .inkAnimation(Tokens.Motion.bar, value: model.tool)
        .inkAnimation(Tokens.Motion.bar, value: model.backPage)
        .inkAnimation(Tokens.Motion.bar, value: barsHidden)
        .inkAnimation(Tokens.Motion.select, value: model.marginPull == nil)
    }

    // MARK: Bars hidden (P1)

    /// A tap in the middle third of the page, while reading and with nothing selected. It waits a moment: a tap on
    /// a highlight, a link or a field does that instead.
    private func middleTap(at point: CGPoint) {
        guard !annotating, model.textSelection == nil, pagesSize.width > 0, pagesSize.height > 0 else { return }
        let x = point.x / pagesSize.width
        let y = point.y / pagesSize.height
        guard (0.25...0.75).contains(x), (0.2...0.8).contains(y) else { return }
        let page = model.currentPage
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard model.textSelection == nil, model.activeHighlight == nil, model.excerptArea == nil,
                  !annotating, model.currentPage == page else { return }
            toggleBars()
        }
    }

    private func toggleBars() {
        withInkAnimation(Tokens.Motion.bar) { barsHidden.toggle() }
    }

    // MARK: Form (P8)

    private func countFormFields() {
        var byName: [String: Bool] = [:]
        for page in 0..<min(model.pageCount, 20) {
            for field in model.formFields(onPage: page) where !field.readOnly {
                let value = field.value.trimmingCharacters(in: .whitespacesAndNewlines)
                let filled = !value.isEmpty && value != "false" && value != "Off"
                byName[field.name] = (byName[field.name] ?? false) || filled
            }
        }
        let count = FormCount(filled: byName.values.filter { $0 }.count, total: byName.count)
        if count != formCount { formCount = count }
    }

    /// Done: typed answers go to the core; one that isn't taken stays in its field, and the reader says why.
    private func endFormEditing() {
        model.commitFieldDrafts()
        countFormFields()
    }

    /// Above the selection when there is room, else below it, kept on screen.
    private func menuCenter(in size: CGSize) -> CGPoint {
        let height: CGFloat = typeSize.isAccessibilitySize ? 200 : 128
        let width = min(720, size.width - 2 * Tokens.Spacing.s4)
        guard let frame = model.selectionFrame else {
            return CGPoint(x: size.width / 2, y: size.height - height / 2 - Tokens.Spacing.s6)
        }
        let x = min(max(frame.midX, width / 2 + Tokens.Spacing.s4), size.width - width / 2 - Tokens.Spacing.s4)
        var y = frame.minY - Tokens.Spacing.s3 - height / 2
        if y - height / 2 < Tokens.Spacing.s2 { y = frame.maxY + Tokens.Spacing.s6 + height / 2 }
        y = min(max(y, height / 2 + Tokens.Spacing.s2), size.height - height / 2 - Tokens.Spacing.s2)
        return CGPoint(x: screenX(x, width: size.width), y: y)
    }

    /// The selection's and the loop's frames are the page's, left to right; `position` mirrors in Arabic, so the
    /// point is mirrored back and the menu opens at the text (as the editor's tool fan does).
    private func screenX(_ x: CGFloat, width: CGFloat) -> CGFloat {
        direction == .rightToLeft ? width - x : x
    }

    /// Under the loop when there is room, else over it, kept on screen.
    private func excerptMenuCenter(in size: CGSize) -> CGPoint {
        let height: CGFloat = typeSize.isAccessibilitySize ? 220 : 120
        let width = min(440, size.width - 2 * Tokens.Spacing.s4)
        guard let frame = model.excerptFrame else {
            return CGPoint(x: size.width / 2, y: size.height - height / 2 - Tokens.Spacing.s6)
        }
        let x = min(max(frame.minX + width / 2, width / 2 + Tokens.Spacing.s4), size.width - width / 2 - Tokens.Spacing.s4)
        var y = frame.maxY + Tokens.Spacing.s3 + height / 2
        if y + height / 2 > size.height - Tokens.Spacing.s2 { y = frame.minY - Tokens.Spacing.s3 - height / 2 }
        y = min(max(y, height / 2 + Tokens.Spacing.s2), size.height - height / 2 - Tokens.Spacing.s2)
        return CGPoint(x: screenX(x, width: size.width), y: y)
    }

    // MARK: Excerpts (Margin A3, A4)

    private func closeExcerpt() {
        model.excerptArea = nil
        model.excerptFrame = nil
        model.display?.refreshOverlays(pages: nil)
    }

    /// Into the note beside the pages; with none there, a note picked now
    /// opens beside them with the excerpt in it.
    private func toNote(_ area: ExcerptArea) {
        if let splitNote, !splitIsCollection {
            sendExcerpt(area, to: splitNote, openBeside: false)
        } else {
            excerptPick = ExcerptPick(area: area, openBeside: true)
        }
    }

    private func sendExcerpt(_ area: ExcerptArea, to path: String, openBeside: Bool) {
        if model.sendExcerpt(area, toNote: path) != nil {
            model.toast = L10n.tr("Added to \(LibraryPath.stem(path))")
            store?.changed()
            if openBeside { self.openBeside(path) }
        }
        closeExcerpt()
    }

    private func addToCollection(_ area: ExcerptArea) {
        guard let path = model.collectionNotePath() else { return closeExcerpt() }
        if model.sendExcerpt(area, toNote: path) != nil {
            store?.changed()
            model.toast = L10n.tr("Added to the collection \(LibraryPath.stem(path))")
            model.toastShowsCollection = !(splitIsCollection && splitNote == path)
        }
        closeExcerpt()
    }

    private func showCollection() {
        model.toast = nil
        guard let path = lumen ? currentFiles?.collection : model.existingCollectionPath() else { return }
        openBeside(path, collection: true)
    }

    // MARK: Note beside the pages (Read A3)

    @ViewBuilder
    private func notePane(_ path: String) -> some View {
        if splitIsCollection {
            ExcerptCollectionPane(
                model: model, path: path,
                onSwap: { withInkAnimation(Tokens.Motion.panel) { noteLeading.toggle() } },
                onOpenNote: { openBeside(path, collection: false) },
                onClose: closeSplit
            )
        } else {
            markdownPane(path)
        }
    }

    private func markdownPane(_ path: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "doc.text")
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                Text(verbatim: LibraryPath.stem(path))
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Spacer(minLength: Tokens.Spacing.s2)
                DocBarButton(label: "Swap sides", id: "pdf.split.swap") {
                    withInkAnimation(Tokens.Motion.panel) { noteLeading.toggle() }
                } content: {
                    Image(systemName: "rectangle.split.2x1")
                }
                DocBarButton(label: "Close note", id: "pdf.split.close") {
                    closeSplit()
                } content: {
                    Image(systemName: "xmark")
                }
            }
            .padding(.leading, Tokens.Spacing.s4)
            .padding(.trailing, Tokens.Spacing.s2)
            .frame(minHeight: 52)
            .background(colors.surface)
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
            // Opened again when an excerpt lands, so the new lines show.
            MarkdownEditorScreen(path: path, line: nil, origin: model.title, onClose: closeSplit)
                .id("\(path)#\(model.excerptRevision)")
        }
        .frame(maxWidth: .infinity)
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.split.note")
    }

    private func openBeside(_ path: String, collection: Bool = false) {
        UserDefaults.standard.set(path, forKey: Self.splitKey(model.path))
        UserDefaults.standard.set(collection, forKey: Self.splitKey(model.path) + ".collection")
        withInkAnimation(Tokens.Motion.panel) {
            splitNote = path
            splitIsCollection = collection
            showsSidebar = false
        }
    }

    private func closeSplit() {
        UserDefaults.standard.removeObject(forKey: Self.splitKey(model.path))
        UserDefaults.standard.removeObject(forKey: Self.splitKey(model.path) + ".collection")
        withInkAnimation(Tokens.Motion.panel) { splitNote = nil }
    }


    // MARK: Title bar (the toolbar element: native, Liquid Glass on iOS 26)

    @ToolbarContentBuilder
    private var titleBarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            backButton
            if !isNarrow { sidebarButton }
            // The open Duo: the title ends before the hinge instead of sitting on it in the middle.
            if foldOffset != nil {
                titleView.beforeFold()
            }
        }
        if foldOffset == nil {
            ToolbarItem(placement: .principal) {
                titleView
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if isNarrow {
                searchButton
                moreMenu
            } else {
                if hasRoomForAll { pageField }
                // P2: Undo and Redo only while Annotate is on; they join its group.
                if annotating {
                    undoButton
                    redoButton
                }
                annotateButton
                searchButton
                bookmarkButton
                if splitNote != nil { splitButton }
                if hasRoomForAll { shareButton }
                moreMenu
            }
        }
        if isNarrow {
            // The iPhone's "Reader tools" bar.
            ToolbarItemGroup(placement: .bottomBar) {
                sidebarButton
                Spacer()
                annotateButton
                Spacer()
                bookmarkButton
                Spacer()
                shareButton
            }
        }
    }

    private var lumenHeader: some View {
        LumenReaderHeader {
            backButton
        } title: {
            if !isNarrow { sidebarButton }
            if isNarrow || penOut || model.textSelection != nil || model.marginPull != nil {
                VStack(spacing: 0) {
                    InkTapArea {
                        pageEntry = ""
                        askingPage = true
                    } label: {
                        VStack(spacing: 1) {
                            lumenFileName
                            Text(verbatim: "\u{2066}" + model.pageLabel(model.currentPage) + " / " + L10n.number(model.pageCount) + "\u{2069}")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityValue(Text("Page \(model.currentPage + 1) of \(model.pageCount)"))
                    .accessibilityHint(Text("Go to page"))
                    .accessibilityIdentifier("pdf.pagePill")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("pdf.title")
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    lumenFileName
                    if let chapter = model.chapter(forPage: model.currentPage) {
                        Text(verbatim: PDFReaderModel.chapterName(chapter.title))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("pdf.title")
                .beforeFold()
            }
        } actions: {
            if !isNarrow {
                modeSwitch.padding(.trailing, 6)
                if writing {
                    addPageButton
                } else if width >= 980 {
                    InkTapArea { model.tool = annotating ? .select : .pen(model.lastPen) } label: {
                        Label("Annotate", systemImage: "pencil")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .inkSelected(annotating, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("pdf.annotate")
                    .accessibilityAddTraits(annotating ? .isSelected : [])
                } else {
                    annotateButton
                }
                if hasRoomForAll { inspectorButton }
                if hasRoomForAll, penOut || width >= 980 {
                    undoButton
                    redoButton
                }
                Divider().frame(height: 24).padding(.horizontal, 4)
            }
            searchButton
            if hasRoomForAll {
                shareButton
                bookmarkButton
                if splitNote != nil { splitButton }
            }
            moreMenu
        }
    }

    private var lumenFileName: some View {
        Text(verbatim: LibraryPath.lastComponent(model.path))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.onSurface)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    private var lumenPhoneTools: some View {
        HStack(spacing: 0) {
            sidebarButton
            Spacer(minLength: 0)
            annotateButton
            Spacer(minLength: 0)
            previousPageButton
            Spacer(minLength: 0)
            nextPageButton
            Spacer(minLength: 0)
            bookmarkButton
            Spacer(minLength: 0)
            shareButton
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 60)
        .lumenGlass(in: Capsule())
        .padding(.horizontal, 16)
    }

    /// Back names where it goes: the folder, or Library from the root (A4-4).
    private var backButton: some View {
        let library = lumen && LumenFlags.shared.shell ? workspacePane?.onLibrary : nil
        return DocBarButton(text: library == nil ? backTitle : Text(verbatim: WSL.tr("Library")), id: "pdf.back",
                            action: library ?? close) {
            Image(systemName: "chevron.backward").font(.body.weight(.semibold))
        }
    }

    private var sidebarButton: some View {
        let visible = sidebarVisible || (lumen && !isNarrow && showsStrip)
        return DocBarButton(label: "Contents and pages", id: "pdf.sidebar", isOn: visible) {
            withInkAnimation(Tokens.Motion.panel) {
                if lumen, !isNarrow {
                    if visible {
                        showsSidebar = false
                        pageStrip.setEnabled(false)
                    } else {
                        sidebarTab = .pages
                        showsSidebar = true
                    }
                } else {
                    showsSidebar = !sidebarVisible
                }
            }
        } content: {
            InkIconView(icon: .sidebar, size: 20)
        }
    }

    private var splitButton: some View {
        DocBarButton(label: "Note side by side", id: "pdf.split", isOn: true) {
            closeSplit()
        } content: {
            Image(systemName: "rectangle.split.2x1")
        }
    }

    private var annotateButton: some View {
        DocBarButton(label: "Annotate", id: "pdf.annotate", isOn: penOut) {
            if writing {
                // Lumen, Write: the pens stay out until Read (board read/pdf.js `annotFlip`).
                model.toast = LumenPDFStrings.tr("Pens stay out while you write. Switch to Read to put them away")
                return
            }
            model.tool = model.tool == .select ? .pen(model.lastPen) : .select
        } content: {
            InkIconView(icon: .pen, size: 20)
        }
    }

    private var previousPageButton: some View {
        DocBarButton(label: "Previous page", id: "pdf.previousPage") {
            model.go(toPage: max(0, model.currentPage - 1))
        } content: {
            Image(systemName: "chevron.backward")
        }
        .disabled(model.currentPage <= 0)
    }

    private var nextPageButton: some View {
        DocBarButton(label: "Next page", id: "pdf.nextPage") {
            model.go(toPage: min(model.pageCount - 1, model.currentPage + 1))
        } content: {
            Image(systemName: "chevron.forward")
        }
        .disabled(model.currentPage >= model.pageCount - 1)
    }

    private var undoButton: some View {
        DocBarButton(label: "Undo", id: "pdf.undo", action: model.undo) {
            InkIconView(icon: .undo, size: 20)
        }
        .disabled(!model.canUndo)
        .keyboardShortcut("z", modifiers: .command)
    }

    private var redoButton: some View {
        DocBarButton(label: "Redo", id: "pdf.redo", action: model.redo) {
            InkIconView(icon: .redo, size: 20)
        }
        .disabled(!model.canRedo)
        .keyboardShortcut("z", modifiers: [.command, .shift])
    }

    private var searchButton: some View {
        DocBarButton(label: "Search", id: "pdf.search", isOn: showsSearch) {
            withInkAnimation(Tokens.Motion.panel) { showsSearch.toggle() }
        } content: {
            Image(systemName: "magnifyingglass")
        }
        .keyboardShortcut("f", modifiers: .command)
    }

    /// P3 / Flow 13: Share menu with flattened copy, Copy link to this item, and Export this page….
    private var shareButton: some View {
        InkMenuButton {
            ShareLink(item: flattenedCopy, preview: SharePreview(flattenedCopy.fileName)) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            InkMenuItemButton {
                if ItemLink.copy(path: model.path, page: String(model.currentPage)) != nil {
                    ToastCenter.post(L10n.tr("Link copied"))
                }
            } label: {
                Label("Copy link to this item", systemImage: "link")
            }
            .accessibilityIdentifier("pdf.share.copyLink")
            InkMenuItemButton {
                if let url = model.exportPage(model.currentPage) {
                    sharedPageExport = SharedFile(url: url)
                }
            } label: {
                Label("Export this page…", systemImage: "doc.badge.arrow.up")
            }
            .accessibilityIdentifier("pdf.share.exportPage")
        } label: {
            Image(systemName: "square.and.arrow.up")
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Share"))
        .accessibilityIdentifier("pdf.share")
    }

    private var flattenedCopy: FlattenedPDF {
        FlattenedPDF(backend: model.backend, fileName: L10n.tr("\(LibraryPath.stem(model.path)) (annotated)") + ".pdf",
                     prepare: { [model] in model.commitFieldDrafts() })
    }

    /// The context line (the document) over the title (where you are), as the toolbar element has them. The title
    /// wraps at large text sizes; it never shrinks.
    private var titleView: some View {
        VStack(alignment: foldOffset == nil ? .center : .leading, spacing: 0) {
            Text(verbatim: model.title)
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
            Text(verbatim: writing ? LumenPDFStrings.tr("Writing · \(placeLine)") : placeLine)
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(colors.onSurface)
                .lineLimit(2)
                .multilineTextAlignment(foldOffset == nil ? .center : .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("pdf.title")
    }

    /// Filled while the page is bookmarked (Read A1).
    private var bookmarkButton: some View {
        let on = model.isBookmarked(model.currentPage)
        return DocBarButton(text: on ? Text("Remove bookmark") : Text("Bookmark this page"), id: "pdf.bookmark", isOn: lumen && on) {
            model.toggleBookmark(page: model.currentPage)
        } content: {
            Image(systemName: on ? "bookmark.fill" : "bookmark")
                .foregroundStyle(on ? colors.accent : colors.onSurface)
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .keyboardShortcut("d", modifiers: .command)
    }

    /// "112 / 486": opens Go to page.
    private var pageField: some View {
        InkTapArea {
            pageEntry = ""
            askingPage = true
        } label: {
            // "112 / 486" keeps its order in Arabic: only the value is isolated left to right (UI-08).
            (Text(verbatim: "\u{2066}" + model.pageLabel(model.currentPage)).fontWeight(.semibold).foregroundStyle(colors.onSurface)
                + Text(verbatim: " / " + L10n.number(model.pageCount) + "\u{2069}").foregroundStyle(colors.onSurfaceMuted))
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Page \(model.currentPage + 1) of \(model.pageCount)"))
        .accessibilityHint(Text("Go to page"))
        .largeToolbarLabel(Text("Page \(model.currentPage + 1) of \(model.pageCount)"))
        .accessibilityIdentifier("pdf.pageNumber")
    }

    /// "Chapter 4 · Page 112 of 486" (Read A1); below 780 pt and on iPhone without the chapter.
    private var placeLine: String {
        guard model.pageCount > 0 else { return "" }
        let page: String
        let label = model.pdf.page(at: model.currentPage)?.label
        let inserted = model.pageEntries.count - model.pageCount
        if let label, label != String(model.currentPage + 1) {
            page = L10n.tr("Page \(label) · \(model.currentPage + 1) of \(model.pageCount)")
        } else if inserted > 0 {
            page = L10n.tr("Page \(model.currentPage + 1) of \(model.pageCount) · \(inserted) inserted page")
        } else {
            page = L10n.tr("Page \(model.currentPage + 1) of \(model.pageCount)")
        }
        // Flow 10, Result A2: "Page 1 of 4 · Recognizing".
        let recognizing = ocr.phase == .running ? " · " + ScanL10n.tr("Recognizing") : ""
        guard hasRoomForAll, let chapter = model.chapter(forPage: model.currentPage) else { return page + recognizing }
        return PDFReaderModel.chapterName(chapter.title) + " · " + page + recognizing
    }

    /// More, in the design's words and order (HIG: an item that asks for more ends in "…"). On iPhone the same
    /// system menu (A4-2) without the iPad-only rows, and while annotating Undo and Redo come first (P2).
    private var moreMenu: some View {
        InkMenuButton {
            if lumen {
                LumenReaderTabActions(close: close)
                InkMenuItemButton("Bookmarks", systemImage: "bookmark") {
                    sidebarTab = .bookmarks
                    showsSidebar = true
                }
            }
            if (isNarrow || (lumen && !hasRoomForAll)), penOut {
                Section {
                    InkMenuItemButton(action: model.undo) { Label("Undo", systemImage: "arrow.uturn.backward") }
                        .disabled(!model.canUndo)
                    InkMenuItemButton(action: model.redo) { Label("Redo", systemImage: "arrow.uturn.forward") }
                        .disabled(!model.canRedo)
                }
            }
            if lumen {
                // Lumen (board read/pdf.js `moreItems`): Write like a notebook or Back to reading, and the inspector.
                Section {
                    InkMenuItemButton { setMode(writing ? .read : .write) } label: {
                        Label(writing ? LumenPDFStrings.tr("Back to reading") : LumenPDFStrings.tr("Write like a notebook"),
                              systemImage: "book.closed")
                    }
                    .accessibilityIdentifier("pdf.more.mode")
                    InkMenuItemButton(action: toggleInspector) {
                        Label(LumenPDFStrings.tr("Pen, page and info"), systemImage: "sidebar.right")
                    }
                    .accessibilityIdentifier("pdf.more.inspector")
                }
            }
            InkMenuItemButton { pageEntry = ""; askingPage = true } label: {
                Label("Go to page…", systemImage: ReaderIcons.goToPage)
            }
            .accessibilityIdentifier("pdf.more.goToPage")
            if splitNote == nil {
                InkMenuItemButton(action: toggleStrip) {
                    if showsStrip {
                        Label("Hide the page strip", systemImage: "rectangle.stack")
                    } else {
                        Label("Show the page strip", systemImage: "rectangle.stack")
                    }
                }
                .accessibilityIdentifier("pdf.more.pageStrip")
            }
            if !isNarrow {
                InkMenuItemButton {
                    if splitNote != nil { closeSplit() } else { pickingNote = true }
                } label: {
                    Label(splitNote == nil ? "Note side by side" : "Close note", systemImage: "rectangle.split.2x1")
                }
                .accessibilityIdentifier("pdf.more.split")
                InkMenuItemButton { model.showsMarginSheet = true } label: {
                    Label("Extra margin…", systemImage: "rectangle.righthalf.inset.filled")
                }
                .accessibilityIdentifier("pdf.more.margin")
                if (lumen ? currentFiles?.collection : model.existingCollectionPath()) != nil {
                    InkMenuItemButton { showCollection() } label: { Label("Excerpt collection", systemImage: "square.grid.2x2") }
                        .accessibilityIdentifier("pdf.more.collection")
                }
            }
            if let openNotesFile {
                InkMenuItemButton(action: openNotesFile) {
                    Label("Open annotations", systemImage: "doc.text")
                }
                .accessibilityIdentifier("pdf.more.annotations")
            }
            if ocr.canRecognize {
                InkMenuItemButton { askingRecognize = true } label: {
                    Label("Recognize text…", systemImage: "text.viewfinder")
                }
                .accessibilityIdentifier("pdf.more.recognize")
            }
            // Below 780 pt Share folds into More (the page field is Go to page… above).
            if lumen, !isNarrow, !hasRoomForAll {
                InkMenuItemButton(action: { model.toggleBookmark(page: model.currentPage) }) {
                    Label(model.isBookmarked(model.currentPage) ? "Remove bookmark" : "Bookmark this page", systemImage: "bookmark")
                }
            }
            if !isNarrow, !hasRoomForAll {
                ShareLink(item: flattenedCopy, preview: SharePreview(flattenedCopy.fileName)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("pdf.more.share")
            }
            InkMenuItemButton {
                if ItemLink.copy(path: model.path, page: String(model.currentPage)) != nil {
                    ToastCenter.post(L10n.tr("Link copied"))
                }
            } label: {
                Label("Copy link to this item", systemImage: "link")
            }
            .accessibilityIdentifier("pdf.more.copyLink")
            InkMenuItemButton {
                if let url = model.exportPage(model.currentPage) {
                    sharedPageExport = SharedFile(url: url)
                }
            } label: {
                Label("Export this page…", systemImage: "doc.badge.arrow.up")
            }
            .accessibilityIdentifier("pdf.more.exportPage")
            InkMenuItemButton { showsExport = true } label: {
                Label("Export as PDF…", systemImage: "arrow.up.doc")
            }
            .accessibilityIdentifier("pdf.more.export")
            if model.hasHistory {
                InkMenuItemButton {
                    model.flushSaves()
                    showsHistory = true
                } label: {
                    Label { Text(history: "Version history") } icon: { Image(systemName: "clock.arrow.circlepath") }
                }
                .accessibilityIdentifier("reader.history")
            }
            // AUD-26: the PDF read aloud; LRN-16: cards from it while AI's card switch is on.
            if let service = libraryAI(model.library) {
                InkMenuItemButton {
                    model.flushSaves()
                    showsSearch = false
                    let title = ((model.path as NSString).lastPathComponent as NSString).deletingPathExtension
                    notePanel = .listen(ListenModel(service: service, library: model.library, path: model.path, title: title, notebookID: nil))
                } label: {
                    Label { Text(audio: "Listen") } icon: { Image(systemName: "speaker.wave.2") }
                }
                .accessibilityIdentifier("pdf.more.listen")
                if service.aiState.enabled, service.aiState.features[.generateCards] ?? true {
                    InkMenuItemButton {
                        model.flushSaves()
                        showsSearch = false
                        guard let entry = try? model.library.item(model.path) else { return }
                        Task { @MainActor in
                            notePanel = .cards(await CardsFromNoteModel.forNote(entry, service: service, library: model.library))
                        }
                    } label: {
                        Label { Text(s: "Make cards from this note") } icon: { Image(systemName: "rectangle.on.rectangle.angled") }
                    }
                    .accessibilityIdentifier("pdf.more.cardsFromNote")
                }
            }
            InkMenuItemButton { showsInfo = true } label: {
                Label("Document info", systemImage: "info.circle")
            }
            .accessibilityIdentifier("pdf.more.info")
            Divider()
            // A button with a check, not a toggle: SwiftUI keeps a menu open after a toggle, and on the iPad the open
            // menu took the next tap (Annotate), so the finger then wrote nothing. A button closes it like any item.
            InkMenuItemButton {
                model.fingerDraws.toggle()
                model.display?.applyToolMode()
            } label: {
                Label("Draw with finger", systemImage: model.fingerDraws ? "checkmark" : "hand.draw")
            }
            .accessibilityAddTraits(model.fingerDraws ? .isSelected : [])
            if isNarrow {
                Section {
                    Text("Side by side, extra margins and the excerpt collection are on iPad.")
                }
            }
        } label: {
            InkIconView(icon: .more, size: 20)
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("More"))
        .accessibilityIdentifier("pdf.more")
    }

    // MARK: Lumen: Read or Write, and the inspector

    /// Read or Write in the title bar (iPad).
    private var modeSwitch: some View {
        InkSegmentedControl(Text(verbatim: LumenPDFStrings.tr("Read or write")),
                            selection: Binding(get: { lumenMode }, set: { setMode($0) }),
                            segments: LumenPDFMode.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
            .frame(width: 150)
            .accessibilityIdentifier("pdf.mode")
    }

    /// While writing: a page of your own after this one (Insert page after).
    private var addPageButton: some View {
        DocBarButton(text: Text(verbatim: LumenPDFStrings.tr("Add a page after this one")), id: "pdf.addPage") {
            model.insertPage(after: model.insertedPageShown.flatMap(model.insertedAfterPage) ?? model.currentPage, paper: paper)
        } content: {
            Image(systemName: "plus.rectangle.portrait")
        }
    }

    private var inspectorButton: some View {
        DocBarButton(text: Text(verbatim: LumenPDFStrings.tr("Pen, page and info")), id: "pdf.inspector", isOn: showsInspector,
                     action: toggleInspector) {
            Image(systemName: "sidebar.right")
        }
    }

    private func toggleInspector() {
        withInkAnimation(Tokens.Motion.panel) {
            showsInspector.toggle()
            // One side panel at a time on iPad: the inspector closes the page sidebar (board).
            if showsInspector, !isNarrow { showsSidebar = false }
        }
    }

    /// Read puts the pens away and closes the inspector; Write takes them out and says the file stays a PDF. Only
    /// what the reader shows changes: the tool in hand, as Annotate sets it.
    private func setMode(_ mode: LumenPDFMode) {
        guard mode != lumenMode else { return }
        withInkAnimation(Tokens.Motion.panel) {
            lumenMode = mode
            switch mode {
            case .write:
                model.display?.clearTextSelection()
                if model.tool == .select { model.tool = .pen(model.lastPen) }
                showsWriteNote = true
            case .read:
                model.tool = .select
                showsInspector = false
                showsWriteNote = false
            }
        }
        if mode == .read { model.toast = LumenPDFStrings.tr("Reading. Your writing stays on the pages") }
    }

    private func inspector(isSheet: Bool) -> some View {
        LumenPDFInspector(model: model, paper: $paper, isSheet: isSheet, isWriting: writing,
                          onClose: { withInkAnimation(Tokens.Motion.panel) { showsInspector = false } },
                          onWrite: { setMode(.write) })
    }

    /// What Write mode adds, when it starts, under the title bar until OK (the agreed text, review 2, PDF must-fix 1;
    /// that the file stays a PDF is said in the inspector's Info).
    private var writeNote: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "info.circle")
                .accessibilityHidden(true)
            Text(verbatim: LumenPDFStrings.tr("Write mode on. You can add pages between the PDF pages."))
                .fixedSize(horizontal: false, vertical: true)
            InkButton(LumenPDFStrings.tr("OK"), variant: .quiet) {
                withInkAnimation(Tokens.Motion.bar) { showsWriteNote = false }
            }
            .accessibilityIdentifier("pdf.writeNote.ok")
        }
        .font(.subheadline)
        .foregroundStyle(colors.onSurface)
        .padding(.leading, Tokens.Spacing.s4)
        .padding(.trailing, Tokens.Spacing.s1)
        .padding(.vertical, Tokens.Spacing.s1)
        // A note, not a control: a solid raised surface, readable over any page in both themes (glass over a white
        // page took the light text's contrast in dark mode). No shadow in e-ink.
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(colors.surfaceRaised)
                .shadow(color: .black.opacity(DisplaySettings.shared.eink ? 0 : 0.12), radius: 12, y: 4)
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.writeNote")
        .padding(.top, Tokens.Spacing.s3)
        .padding(.horizontal, Tokens.Spacing.s4)
        // Clear of the inspector panel on an iPad.
        .padding(.trailing, showsInspector && !isNarrow ? LumenNotebookInspector.width + Tokens.Spacing.s4 : 0)
        .transition(.inkSlide(.top))
    }

    /// A number, or the PDF's own page label such as "xii" (DOC-04).
    private func goToEnteredPage() {
        let entry = pageEntry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entry.isEmpty else { return }
        if let index = model.pageIndex(for: entry) {
            model.jump(toPage: index)
            return
        }
        model.toast = L10n.tr("There is no page \(entry)")
    }

    /// Why Close stopped; with answers waiting, also that they come back. A save that failed has none to offer.
    private var closeMessage: String {
        let problem = closeProblem ?? ""
        guard !model.untakenAnswers.isEmpty else { return problem }
        return problem + " " + L10n.tr("Answers that weren't taken come back when you open it again, until Inkstead quits.")
    }

    /// Keep editing, Copy answers only when answers wait, and Close anyway, which doesn't send them again.
    private var closeActions: [InkAlertAction] {
        var actions = [InkAlertAction(Text("Keep editing"), role: .cancel)]
        if !model.untakenAnswers.isEmpty {
            actions.append(InkAlertAction(Text("Copy answers")) {
                UIPasteboard.general.setItems([["public.utf8-plain-text": model.untakenAnswers]], options: [.localOnly: true])
            })
        }
        actions.append(InkAlertAction(Text("Close anyway"), role: .destructive) {
            model.closeNow(sendingAnswers: false)
            onClose()
        })
        return actions
    }

    /// Close: only once the typed answers are taken and the form is saved. Otherwise the reader stays, and says why.
    private func close() {
        if let problem = model.prepareClose() {
            closeProblem = problem
            return
        }
        model.closeNow()
        onClose()
    }
}

/// An excerpt on its way to a note picked from the list.
struct ExcerptPick: Identifiable {
    let id = UUID()
    let area: ExcerptArea
    /// Drag to note: the note opens beside the pages afterwards.
    let openBeside: Bool
}

extension ReaderTool {
    var penTool: InkTool? {
        if case .pen(let tool) = self { return tool }
        return nil
    }
}

/// The PDF with its marks drawn into the pages, made when the share sheet asks for it (P3).
struct FlattenedPDF: Transferable, @unchecked Sendable {
    let backend: DocumentBackend
    let fileName: String
    /// Sends the answers still being typed; false when one isn't taken, and then nothing is shared (#1225).
    let prepare: @MainActor () -> Bool

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { item in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            guard await item.prepare() else { throw FormAnswerError.notTaken }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(item.fileName)
            try item.backend.exportPDF(to: url.path(percentEncoded: false), flatten: true)
            return SentTransferredFile(url)
        }
    }
}

// MARK: - Bars

/// The system's bar fill before iOS 26; from iOS 26 the title bar has none (Liquid Glass, PLATFORM-G).
private struct ReaderBarFill: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            content
                .toolbarBackground(color, for: .navigationBar, .bottomBar)
                .toolbarBackground(.visible, for: .navigationBar, .bottomBar)
        }
    }
}

/// A bar with words over the page: glass on iOS 26; the solid fill with its edge under Reduce Transparency,
/// Increase Contrast, e-ink and before iOS 26 (PLATFORM-G).
private struct ReaderGlass<S: Shape>: ViewModifier {
    let shape: S

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if !reduceTransparency, !eink, contrast != .increased {
                // Dark: tinted with the solid fill, so the light glyphs keep their contrast over a white page.
                content.glassEffect(LumenGlass.glass(dark: scheme == .dark, fill: colors.surfaceRaised), in: shape)
            } else {
                solid(content)
            }
        } else {
            solid(content)
        }
    }

    private func solid(_ content: Content) -> some View {
        content
            .background(shape.fill(colors.surfaceRaised).shadow(color: .black.opacity(0.08), radius: 8, y: 2))
            .overlay(shape.stroke(colors.outlineStrong, lineWidth: contrast == .increased ? 2 : 1))
    }
}

extension View {
    fileprivate func readerGlass<S: Shape>(in shape: S) -> some View {
        modifier(ReaderGlass(shape: shape))
    }
}

/// How many of a form's fields have a value.
struct FormCount: Equatable {
    var filled = 0
    var total = 0
}

/// "This PDF has a form · 2 of 6 filled", Highlight fields and Done, from below (DOC-15, P8). The keyboard's
/// Next and Previous move between the fields; Done ends the typing.
private struct FormBar: View {
    @Bindable var model: PDFReaderModel
    let count: FormCount
    let onDone: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s3) {
                summary
                toggle
                done
            }
            .padding(.leading, Tokens.Spacing.s4)
            .padding(.trailing, Tokens.Spacing.s2)
            .padding(.vertical, Tokens.Spacing.s1)
            .readerGlass(in: Capsule())
            // iPhone: two rows above the home bar.
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                summary
                HStack(spacing: Tokens.Spacing.s3) {
                    toggle
                    Spacer(minLength: Tokens.Spacing.s2)
                    done
                }
            }
            .padding(Tokens.Spacing.s3)
            .readerGlass(in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.formBar")
    }

    private var summary: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "rectangle.and.pencil.and.ellipsis")
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            Text("This PDF has a form · \(count.filled) of \(count.total) filled")
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var toggle: some View {
        InkToggle(isOn: Binding(get: { model.showsFormFields }, set: {
            model.showsFormFields = $0
            model.display?.refreshOverlays(pages: nil)
        })) {
            Text("Highlight fields")
                .font(.subheadline)
        }
        .fixedSize()
        .accessibilityIdentifier("pdf.form.highlight")
    }

    private var done: some View {
        InkButton("Done", action: onDone)
            .fixedSize()
            .accessibilityIdentifier("pdf.form.done")
    }
}

struct HintBar: View {
    let text: Text
    var symbol: String?

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if let symbol {
                Image(systemName: symbol)
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
            }
            text
        }
            .font(.subheadline)
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s3)
            .readerGlass(in: Capsule())
    }
}

/// A 44 pt title bar button, a circle with the accent fill when on.
struct DocBarButton<Label: View>: View {
    private var controlContrast = LumenControlContrast()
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
        InkTapArea(action: action) {
            content()
                .foregroundStyle(isOn ? colors.onAccentContainer : (isEnabled ? colors.onSurface : colors.onSurfaceDisabled))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .inkSelected(isOn, in: Circle(), selectedFill: colors.accentContainer,
                             edgeWidth: LumenFlags.shared.pdf && id == "pdf.annotate" ? controlContrast.edgeWidth : 1.5)
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
        .largeToolbarLabel(label)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Symbols the readers share where Arabic needs a choice (Ali, A7, 27 Nov).
enum ReaderIcons {
    /// Go to page, Send to and Move to: no left or right arrow, so the same symbol reads in both directions.
    static let goToPage = "doc.text.magnifyingglass"
    static let moveTo = "square.and.arrow.down.on.square"
}

/// Keeps single-page export sharing and side-by-side "Scroll together" out of `PDFReaderView.body`.
private struct PDFWorkspaceSyncModifier: ViewModifier {
    let model: PDFReaderModel
    let workspacePane: WorkspacePaneContext?
    @Binding var sharedPageExport: SharedFile?

    func body(content: Content) -> some View {
        let synced: WorkspaceScrollSync? = workspacePane?.syncedScroll
        content
            .sheet(item: $sharedPageExport) { item in
                ShareSheet(items: [item.url])
            }
            .onChange(of: model.currentPage) { _, page in
                if let workspacePane, model.pageCount > 1 {
                    workspacePane.onScrollFraction?(Double(page) / Double(model.pageCount - 1))
                }
            }
            .onChange(of: synced) { _, sync in
                guard let sync, let tabID = workspacePane?.tabID, sync.sourceTabID != tabID, model.pageCount > 1 else { return }
                let maxIndex = model.pageCount - 1
                let scaled = (sync.fraction * Double(maxIndex)).rounded()
                let target = min(max(Int(scaled), 0), maxIndex)
                if model.currentPage != target {
                    model.jump(toPage: target)
                }
            }
    }
}
