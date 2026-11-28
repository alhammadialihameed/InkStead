// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI

/// The PDF reader (flow 4, Read A1): the title bar, the page strip or the
/// sidebar, the pages, a note beside them (Read A3), and the pen tray, the
/// selection menu and the search panel over the pages.
struct PDFReaderView: View {
    @Bindable var model: PDFReaderModel
    let backTitle: Text
    let startPage: Int
    let onClose: () -> Void

    @State private var showsSidebar: Bool?
    @State private var sidebarTab: DocumentSidebarTab = .contents
    @State private var askingPage = false
    @State private var pageEntry = ""
    @State private var showsExport = false
    @State private var showsHistory = false
    @State private var showsSearch = false
    /// The note beside the pages (Read A3), and whether it is on the leading side.
    @State private var splitNote: String?
    /// The note beside the pages is an excerpt collection, shown as one (Margin A4).
    @State private var splitIsCollection = false
    @State private var noteLeading = false
    /// The excerpt waiting for a note to go to (Send to…, Drag to note).
    @State private var excerptPick: ExcerptPick?
    @State private var pickingNote = false
    @State private var lookUp: LookUpTerm?
    @State private var flashcard: FlashcardDraft?
    /// Flow 10: recognizing the text of a scanned PDF.
    @State private var ocr = DocumentOCR()

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    private var isCompact: Bool { sizeClass == .compact }

    /// The sidebar opens on request; the page strip stands in for it (Read A1).
    private var sidebarVisible: Bool { showsSidebar ?? false }

    private var showsStrip: Bool { !isCompact && !sidebarVisible && splitNote == nil }

    /// A left hand gets the sidebar and the page strip on the other side (flow 11).
    @State private var hand = WritingHandSetting.shared
    @Environment(\.layoutDirection) private var direction
    private var panelTrails: Bool { HandLayout.panelTrails(hand: hand.hand, rightToLeft: direction == .rightToLeft) }

    @ViewBuilder
    private var sidePanel: some View {
        if sidebarVisible {
            DocumentSidebar(model: model, tab: $sidebarTab, onOpenNotesFile: openNotesFile)
                // Wider at the accessibility sizes, so its rows wrap less (UI-21: the sidebar widens).
                .frame(width: typeSize.isAccessibilitySize ? 440 : 340)
                .transition(.inkSlide(HandLayout.panelEdge(hand: hand.hand, rightToLeft: direction == .rightToLeft), Tokens.Motion.panel))
        } else if showsStrip {
            PDFPageStrip(model: model)
                .frame(width: 96)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            DocumentOCRBar(ocr: ocr)
            HStack(spacing: 0) {
                if !isCompact, !panelTrails, sidebarVisible || showsStrip {
                    sidePanel
                    Rectangle().fill(colors.outline).frame(width: 1)
                }
                if let splitNote, noteLeading, !isCompact {
                    notePane(splitNote)
                    Rectangle().fill(colors.outline).frame(width: 1)
                }
                pages
                if let splitNote, !noteLeading, !isCompact {
                    Rectangle().fill(colors.outline).frame(width: 1)
                    notePane(splitNote)
                }
                if !isCompact, panelTrails, sidebarVisible || showsStrip {
                    Rectangle().fill(colors.outline).frame(width: 1)
                    sidePanel
                }
            }
        }
        .background(colors.surfaceSunken)
        .sheet(isPresented: Binding(get: { sidebarVisible && isCompact }, set: { showsSidebar = $0 })) {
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
        .sheet(isPresented: Binding(get: { showsSearch && isCompact }, set: { showsSearch = $0 })) {
            DocumentSearchPanel(model: model) { showsSearch = false }
                .presentationDetents([.medium, .large])
                .inkThemed()
        }
        .sheet(item: $model.activeHighlight) { highlight in
            HighlightEditorSheet(model: model, highlight: highlight)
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
                NotePicker(library: model.library, title: pick.openBeside ? "Note side by side" : "Send to…") { path in
                    excerptPick = nil
                    sendExcerpt(pick.area, to: path, openBeside: pick.openBeside)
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
        .sheet(isPresented: $model.showsMarginSheet) {
            MarginSheet(model: model)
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
        .sheet(item: $lookUp) { term in
            LookUpView(term: term.text)
                .ignoresSafeArea()
        }
        .sheet(item: $flashcard) { draft in
            FlashcardSheet(draft: draft, source: L10n.tr("\(model.title), p. \(draft.page + 1)")) { front, back in
                model.addFlashcard(front: front, back: back, page: draft.page)
            }
            .inkThemed()
        }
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
            Text("Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(verbatim: model.errorMessage ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.saveNow() }
        }
        .onDisappear { model.saveNow() }
        .sheet(isPresented: $showsHistory) {
            if let source = DocumentVersionSource(document: model.backend) {
                VersionHistorySheet(source: source) { _ in
                    model.pullRemoteChanges()
                }
                .inkThemed()
            }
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
        .inkAnimation(Tokens.Motion.bar, value: ocr.phase)
        .onAppear {
            ocr.attach(model)
            if splitNote == nil, let saved = UserDefaults.standard.string(forKey: Self.splitKey(model.path)),
               (try? model.library.item(saved)) != nil {
                splitNote = saved
                splitIsCollection = UserDefaults.standard.bool(forKey: Self.splitKey(model.path) + ".collection")
            }
        }
        .task(id: model.toast) {
            guard model.toast != nil else { model.toastShowsCollection = false; return }
            await InkMotion.toastHold()
            // A newer toast cancels this wait; it must not clear that one (as the scan review, r12).
            guard !Task.isCancelled else { return }
            withInkExit(Tokens.Motion.toast) { model.toast = nil }
        }
    }

    static func splitKey(_ path: String) -> String { "pdf.splitNote.\(path)" }

    /// Opens `File.pdf.md` in place of the reader, when it exists.
    private var openNotesFile: (() -> Void)? {
        guard let store, let entry = try? store.backend?.item(model.path + ".md") else { return nil }
        return {
            close()
            store.open(entry, from: model.title)
        }
    }

    // MARK: Pages

    private var pages: some View {
        ZStack(alignment: .bottom) {
            PDFReaderRepresentable(model: model, startPage: startPage)
                .ignoresSafeArea(edges: .bottom)
                .accessibilityIdentifier("pdf.pages")
            // Main: a page inserted after a PDF page, over the PDF.
            if let id = model.insertedPageShown {
                InsertedPageView(model: model, id: id)
                    .transition(.inkFade)
            }
            if model.textSelection != nil {
                GeometryReader { proxy in
                    SelectionMenu(
                        model: model,
                        onLookUp: { text in lookUp = LookUpTerm(text: text) },
                        onFlashcard: { text, page in flashcard = FlashcardDraft(back: text, page: page) }
                    )
                    .frame(width: min(484, proxy.size.width - 2 * Tokens.Spacing.s4))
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
            VStack(spacing: Tokens.Spacing.s3) {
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
                } else if model.textSelection == nil, model.tool != .select {
                    if model.tool == .excerpt, model.excerptArea == nil {
                        HintBar(text: Text("Draw a loop around a formula, figure or sentence"))
                    } else if model.tool == .lasso, model.lassoSelection == nil {
                        HintBar(text: Text("Circle your ink to select it"))
                    }
                    PDFPenTray(model: model)
                        .transition(.inkSlide(.bottom))
                }
            }
            .padding(.bottom, Tokens.Spacing.s4)
            .padding(.horizontal, Tokens.Spacing.s4)
            .inkAnimation(Tokens.Motion.bar, value: model.tool)
            .inkAnimation(Tokens.Motion.bar, value: model.backPage)
            .inkAnimation(Tokens.Motion.select, value: model.marginPull == nil)
        }
        .overlay(alignment: .trailing) {
            if !isCompact, model.pageCount > 1 {
                PageScrubber(model: model)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showsSearch, !isCompact {
                DocumentSearchPanel(model: model) {
                    withInkAnimation(Tokens.Motion.panel) { showsSearch = false }
                }
                .frame(width: typeSize.isAccessibilitySize ? 480 : 380)
                .frame(maxHeight: 560)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                        .fill(colors.surfaceRaised)
                        .shadow(color: .black.opacity(0.16), radius: 22, y: 12)
                )
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
                .padding(Tokens.Spacing.s3)
                .transition(.inkSlide(.top, Tokens.Motion.panel))
            }
        }
        .overlay(alignment: .top) {
            if model.hasForm, !showsSearch {
                FormBar(model: model)
                    .padding(.top, Tokens.Spacing.s2)
            }
        }
    }

    /// Above the selection when there is room, else below it, kept on screen.
    private func menuCenter(in size: CGSize) -> CGPoint {
        let height: CGFloat = typeSize.isAccessibilitySize ? 200 : 128
        let width = min(484, size.width - 2 * Tokens.Spacing.s4)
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
        guard let path = model.existingCollectionPath() else { return }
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

    // MARK: Title bar

    private var topBar: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            DocBarButton(text: backTitle, id: "pdf.back", action: close) {
                // Points the way back, so to the right in Arabic (UI-08).
                Image(systemName: "chevron.backward").font(.body.weight(.semibold))
            }
            DocBarButton(label: "Contents and pages", id: "pdf.sidebar", isOn: sidebarVisible) {
                withInkAnimation(Tokens.Motion.panel) {
                    showsSidebar = !sidebarVisible
                }
            } content: {
                InkIconView(icon: .sidebar, size: 20)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: subtitle)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
                Text(verbatim: model.title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.leading, Tokens.Spacing.s1)
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityShowsLargeContentViewer { Text(verbatim: model.title) }
            .accessibilityIdentifier("pdf.title")

            Spacer(minLength: Tokens.Spacing.s2)

            pageField
            divider
            DocBarButton(label: "Undo", id: "pdf.undo", action: model.undo) {
                InkIconView(icon: .undo, size: 20)
            }
            .disabled(!model.canUndo)
            .keyboardShortcut("z", modifiers: .command)
            // On a phone the bar has no room for Redo and the title; Redo moves to More.
            if !isCompact {
                DocBarButton(label: "Redo", id: "pdf.redo", action: model.redo) {
                    InkIconView(icon: .redo, size: 20)
                }
                .disabled(!model.canRedo)
                .keyboardShortcut("z", modifiers: [.command, .shift])
                divider
            }
            DocBarButton(label: "Annotate", id: "pdf.annotate", isOn: model.tool != .select) {
                model.tool = model.tool == .select ? .pen(model.lastPen) : .select
            } content: {
                InkIconView(icon: .pen, size: 20)
            }
            if !isCompact {
                DocBarButton(label: "Search", id: "pdf.search", isOn: showsSearch) {
                    withInkAnimation(Tokens.Motion.panel) { showsSearch.toggle() }
                } content: {
                    Image(systemName: "magnifyingglass")
                }
                .keyboardShortcut("f", modifiers: .command)
                bookmarkButton
                if splitNote != nil {
                    DocBarButton(label: "Note side by side", id: "pdf.split", isOn: true) {
                        closeSplit()
                    } content: {
                        Image(systemName: "rectangle.split.2x1")
                    }
                }
                DocBarButton(label: "Share", id: "pdf.share") {
                    showsExport = true
                } content: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
            moreMenu
        }
        // A bar: its glyphs, title and page field stop growing at the largest standard size, one line each, and the
        // Large Content Viewer names them (UI-21 item 3; HIG: Toolbars). At AX5 the title was squeezed to nothing.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 60)
        .background(colors.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.outline).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.titleBar")
    }

    /// Filled while the page is bookmarked (Read A1).
    private var bookmarkButton: some View {
        let on = model.isBookmarked(model.currentPage)
        return DocBarButton(text: on ? Text("Remove bookmark") : Text("Bookmark this page"), id: "pdf.bookmark") {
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
                .frame(minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(colors.surfaceSunken))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Page \(model.currentPage + 1) of \(model.pageCount)"))
        .accessibilityHint(Text("Go to page"))
        .largeToolbarLabel(Text("Page \(model.currentPage + 1) of \(model.pageCount)"))
        .accessibilityIdentifier("pdf.pageNumber")
    }

    /// "Chapter 4 · Page 112 of 486" (Read A1).
    private var subtitle: String {
        guard model.pageCount > 0 else { return "" }
        let page: String
        let label = model.pdf.page(at: model.currentPage)?.label
        if let label, label != String(model.currentPage + 1) {
            page = L10n.tr("Page \(label) · \(model.currentPage + 1) of \(model.pageCount)")
        } else {
            page = L10n.tr("Page \(model.currentPage + 1) of \(model.pageCount)")
        }
        // Flow 10, Result A2: "Page 1 of 4 · Recognizing".
        let recognizing = ocr.phase == .running ? " · " + ScanL10n.tr("Recognizing") : ""
        guard !isCompact, let chapter = model.chapter(forPage: model.currentPage) else { return page + recognizing }
        return PDFReaderModel.chapterName(chapter.title) + " · " + page + recognizing
    }

    private var moreMenu: some View {
        InkMenuButton {
            if isCompact {
                InkMenuItemButton(action: model.redo) { Label("Redo", systemImage: "arrow.uturn.forward") }
                    .disabled(!model.canRedo)
                InkMenuItemButton {
                    showsSearch = true
                } label: { Label("Search", systemImage: "magnifyingglass") }
                InkMenuItemButton { showsExport = true } label: { Label("Share", systemImage: "square.and.arrow.up") }
                InkMenuItemButton { model.toggleBookmark(page: model.currentPage) } label: {
                    Label(model.isBookmarked(model.currentPage) ? "Remove bookmark" : "Bookmark this page",
                          systemImage: model.isBookmarked(model.currentPage) ? "bookmark.fill" : "bookmark")
                }
            }
            InkMenuItemButton { askingPage = true } label: { Label("Go to page", systemImage: ReaderIcons.goToPage) }
            if !isCompact {
                InkMenuItemButton {
                    if splitNote != nil { closeSplit() } else { pickingNote = true }
                } label: {
                    Label(splitNote == nil ? "Note side by side" : "Close note", systemImage: "rectangle.split.2x1")
                }
                .accessibilityIdentifier("pdf.more.split")
            }
            if ocr.canRecognize {
                InkMenuItemButton { withInkAnimation(Tokens.Motion.bar) { ocr.start() } } label: {
                    Label { Text(scan: "Recognize text") } icon: { Image(systemName: "text.viewfinder") }
                }
                .accessibilityIdentifier("pdf.more.recognize")
            }
            InkMenuItemButton { model.showsMarginSheet = true } label: { Label("Extra margin", systemImage: "rectangle.righthalf.inset.filled") }
            if !isCompact, model.existingCollectionPath() != nil {
                InkMenuItemButton { showCollection() } label: { Label("Excerpt collection", systemImage: "square.grid.2x2") }
                    .accessibilityIdentifier("pdf.more.collection")
            }
            InkMenuItemButton { showsExport = true } label: { Label("Export as PDF", systemImage: "square.and.arrow.up") }
            if model.hasHistory {
                InkMenuItemButton {
                    model.flushSaves()
                    showsHistory = true
                } label: {
                    Label { Text(history: "Version history") } icon: { Image(systemName: "clock.arrow.circlepath") }
                }
                .accessibilityIdentifier("reader.history")
            }
            if model.hasForm {
                InkToggle(isOn: Binding(get: { model.showsFormFields }, set: {
                    model.showsFormFields = $0
                    model.display?.refreshOverlays(pages: nil)
                }), kind: .menuItem) {
                    Label("Highlight fields", systemImage: "rectangle.and.pencil.and.ellipsis")
                }
            }
            // A button with a check, not a toggle: SwiftUI keeps a menu open after a toggle, and on the iPad the open
            // menu took the next tap (Annotate), so the finger then wrote nothing. A button closes it like any item.
            InkMenuItemButton {
                model.fingerDraws.toggle()
                model.display?.applyToolMode()
            } label: {
                Label("Draw with finger", systemImage: model.fingerDraws ? "checkmark" : "hand.draw")
            }
            .accessibilityAddTraits(model.fingerDraws ? .isSelected : [])
            if let store, let entry = try? store.backend?.item(model.path + ".md") {
                Divider()
                InkMenuItemButton {
                    close()
                    store.open(entry, from: model.title)
                } label: {
                    Label("Open annotations", systemImage: "doc.text")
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

    private var divider: some View {
        Rectangle()
            .fill(colors.outline)
            .frame(width: 1, height: 24)
            .padding(.horizontal, Tokens.Spacing.s1)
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

    private func close() {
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

// MARK: - Bars

/// "This PDF has a form" with the Highlight fields switch (DOC-15).
private struct FormBar: View {
    @Bindable var model: PDFReaderModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "rectangle.and.pencil.and.ellipsis")
                .foregroundStyle(colors.accent)
            Text("This PDF has a form")
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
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
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.08), radius: 8, y: 2))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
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
            .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.08), radius: 8, y: 2))
            .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
    }
}

/// A 44 pt title bar button, highlighted when on (as in the notebook editor).
struct DocBarButton<Label: View>: View {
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
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                        .fill(isOn ? colors.accentContainer : Color.clear)
                )
                .contentShape(Rectangle())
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
