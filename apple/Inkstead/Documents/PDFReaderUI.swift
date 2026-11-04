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
    @State private var showsMargin = false
    @State private var showsHistory = false
    @State private var showsSearch = false
    /// The note beside the pages (Read A3), and whether it is on the leading side.
    @State private var splitNote: String?
    @State private var noteLeading = false
    @State private var pickingNote = false
    @State private var lookUp: LookUpTerm?
    @State private var flashcard: FlashcardDraft?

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

    var body: some View {
        VStack(spacing: 0) {
            topBar
            HStack(spacing: 0) {
                if !isCompact {
                    if sidebarVisible {
                        DocumentSidebar(model: model, tab: $sidebarTab, onOpenNotesFile: openNotesFile)
                            .frame(width: 340)
                            .transition(.inkSlide(.leading, Tokens.Motion.panel))
                        Rectangle().fill(colors.outline).frame(width: 1)
                    } else if showsStrip {
                        PDFPageStrip(model: model)
                            .frame(width: 96)
                        Rectangle().fill(colors.outline).frame(width: 1)
                    }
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
                            Button("Done") { showsSidebar = false }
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
        .sheet(item: $model.excerptArea, onDismiss: { model.tool = model.tool == .excerpt ? .select : model.tool }) { area in
            ExcerptSheet(model: model, area: area)
                .inkThemed()
        }
        .sheet(isPresented: $showsExport) {
            PDFExportSheet(model: model)
                .inkThemed()
        }
        .sheet(isPresented: $showsMargin) {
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
                        Button("Cancel") { pickingNote = false }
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
        .alert("Go to page", isPresented: $askingPage) {
            TextField("Page number or label", text: $pageEntry)
                .keyboardType(.numbersAndPunctuation)
            Button("Go") { goToEnteredPage() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Page \(model.currentPage + 1) of \(model.pageCount)")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: model.errorMessage ?? "")
        }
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
        .onAppear {
            if splitNote == nil, let saved = UserDefaults.standard.string(forKey: Self.splitKey(model.path)),
               (try? model.library.item(saved)) != nil {
                splitNote = saved
            }
        }
        .task(id: model.toast) {
            guard model.toast != nil else { return }
            await InkMotion.toastHold()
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
            VStack(spacing: Tokens.Spacing.s3) {
                if let back = model.backPage, model.textSelection == nil {
                    BackToPagePill(label: model.pageLabel(back), onBack: model.goBack, onDismiss: model.dismissBack)
                        .transition(.inkSlide(.bottom))
                }
                if let toast = model.toast {
                    ToastBar(toast: LibraryToast(message: toast)) { model.toast = nil }
                        .transition(.inkSlide(.bottom))
                }
                if model.textSelection == nil, model.tool != .select {
                    if model.tool == .excerpt {
                        HintBar(text: Text("Drag a rectangle around the part to clip"))
                    }
                    PDFPenTray(model: model)
                        .transition(.inkSlide(.bottom))
                }
            }
            .padding(.bottom, Tokens.Spacing.s4)
            .padding(.horizontal, Tokens.Spacing.s4)
            .inkAnimation(Tokens.Motion.bar, value: model.tool)
            .inkAnimation(Tokens.Motion.bar, value: model.backPage)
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
                .frame(width: 380)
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
        return CGPoint(x: x, y: y)
    }

    // MARK: Note beside the pages (Read A3)

    private func notePane(_ path: String) -> some View {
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
            MarkdownEditorScreen(path: path, line: nil, origin: model.title, onClose: closeSplit)
                .id(path)
        }
        .frame(maxWidth: .infinity)
        .background(colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdf.split.note")
    }

    private func openBeside(_ path: String) {
        UserDefaults.standard.set(path, forKey: Self.splitKey(model.path))
        withInkAnimation(Tokens.Motion.panel) {
            splitNote = path
            showsSidebar = false
        }
    }

    private func closeSplit() {
        UserDefaults.standard.removeObject(forKey: Self.splitKey(model.path))
        withInkAnimation(Tokens.Motion.panel) { splitNote = nil }
    }

    // MARK: Title bar

    private var topBar: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            DocBarButton(text: backTitle, id: "pdf.back", action: close) {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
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
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 60)
        .background(colors.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(colors.outline).frame(height: 1)
        }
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
        Button {
            pageEntry = ""
            askingPage = true
        } label: {
            (Text(verbatim: model.pageLabel(model.currentPage)).fontWeight(.semibold).foregroundStyle(colors.onSurface)
                + Text(verbatim: " / " + L10n.number(model.pageCount)).foregroundStyle(colors.onSurfaceMuted))
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(colors.surfaceSunken))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Page \(model.currentPage + 1) of \(model.pageCount)"))
        .accessibilityHint(Text("Go to page"))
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
        guard !isCompact, let chapter = model.chapter(forPage: model.currentPage) else { return page }
        return PDFReaderModel.chapterName(chapter.title) + " · " + page
    }

    private var moreMenu: some View {
        Menu {
            if isCompact {
                Button(action: model.redo) { Label("Redo", systemImage: "arrow.uturn.forward") }
                    .disabled(!model.canRedo)
                Button {
                    showsSearch = true
                } label: { Label("Search", systemImage: "magnifyingglass") }
                Button { showsExport = true } label: { Label("Share", systemImage: "square.and.arrow.up") }
                Button { model.toggleBookmark(page: model.currentPage) } label: {
                    Label(model.isBookmarked(model.currentPage) ? "Remove bookmark" : "Bookmark this page",
                          systemImage: model.isBookmarked(model.currentPage) ? "bookmark.fill" : "bookmark")
                }
            }
            Button { askingPage = true } label: { Label("Go to page", systemImage: "arrow.right.doc.on.clipboard") }
            if !isCompact {
                Button {
                    if splitNote != nil { closeSplit() } else { pickingNote = true }
                } label: {
                    Label(splitNote == nil ? "Note side by side" : "Close note", systemImage: "rectangle.split.2x1")
                }
                .accessibilityIdentifier("pdf.more.split")
            }
            Button { showsMargin = true } label: { Label("Extra margin", systemImage: "rectangle.righthalf.inset.filled") }
            Button { showsExport = true } label: { Label("Export as PDF", systemImage: "square.and.arrow.up") }
            if model.hasHistory {
                Button {
                    model.flushSaves()
                    showsHistory = true
                } label: {
                    Label { Text(history: "Version history") } icon: { Image(systemName: "clock.arrow.circlepath") }
                }
                .accessibilityIdentifier("reader.history")
            }
            if model.hasForm {
                Toggle(isOn: Binding(get: { model.showsFormFields }, set: {
                    model.showsFormFields = $0
                    model.display?.refreshOverlays(pages: nil)
                })) {
                    Label("Highlight fields", systemImage: "rectangle.and.pencil.and.ellipsis")
                }
            }
            Toggle(isOn: Binding(get: { model.fingerDraws }, set: {
                model.fingerDraws = $0
                model.display?.applyToolMode()
            })) {
                Label("Draw with finger", systemImage: "hand.draw")
            }
            if let store, let entry = try? store.backend?.item(model.path + ".md") {
                Divider()
                Button {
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
            Toggle(isOn: Binding(get: { model.showsFormFields }, set: {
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

    @Environment(\.inkColors) private var colors

    var body: some View {
        text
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
