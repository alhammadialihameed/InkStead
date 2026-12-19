// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// MARK: - Highlight

/// The highlight editor (flow 4 `hlEditor`, DOC-03): a popover from the words on iPad, a sheet on iPhone. The style
/// first (Highlight, Underline, Strike), then the five colors as named rows (highlight-colors element), the note
/// (it shows as an icon in the margin), and Delete, Copy, Flashcard and Done pinned at the bottom.
struct HighlightEditorSheet: View {
    @Bindable var model: PDFReaderModel
    let highlight: DocHighlight

    @State private var note: String
    @State private var flashcard: FlashcardDraft?
    @FocusState private var noteFocused: Bool
    /// The note as the sheet loaded it: only a note typed here is saved.
    private let loadedNote: String
    /// Why the last Done could not save the note; the sheet stays open with the note in it.
    @State private var saveError: String?
    /// Done or Delete closed the sheet: nothing is left to save when it goes.
    @State private var closed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    init(model: PDFReaderModel, highlight: DocHighlight) {
        self.model = model
        self.highlight = highlight
        // Fresh from the document: another device may have changed the note
        // since the reader loaded its highlights.
        let fresh = model.backend.currentHighlight(id: highlight.id)?.note ?? highlight.note
        loadedNote = fresh
        // A note that couldn't be saved last time comes back, to be saved with Done (#1224).
        _note = State(initialValue: model.noteDrafts.note(for: highlight.id) ?? fresh)
    }

    private var current: DocHighlight {
        model.highlights.first { $0.id == highlight.id } ?? highlight
    }

    private var page: Int { current.page ?? model.currentPage }

    var body: some View {
        NavigationStack {
            Form {
                if !current.quote.isEmpty {
                    Section {
                        Text(verbatim: current.quote)
                            .font(.system(.body, design: .serif))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(4)
                    } footer: {
                        Text("Page \(page + 1)")
                    }
                }
                // Mark A2: the same words as a highlight, an underline or struck through.
                if current.kind != .note {
                    Section {
                        InkSegmentedControl(Text(verbatim: CG.tr("Mark as")), selection: Binding(get: { current.kind }, set: { model.setKind(current, $0) }), segments: [
                            InkSegment(DocMarkKind.highlight, Text(verbatim: CG.tr("Highlight"))),
                            InkSegment(DocMarkKind.underline, Text(verbatim: CG.tr("Underline"))),
                            InkSegment(DocMarkKind.strikethrough, Text(verbatim: CG.tr("Strike"))),
                        ])
                        .accessibilityIdentifier("pdf.highlight.kind")
                    }
                }
                Section("Color") {
                    let entries = HighlightPalette.all
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        InkHighlightColorRow(
                            InkHighlightColor(entry.title, color: entry.color),
                            style: HighlightEditorRules.swatchStyle(for: current.kind),
                            isSelected: HighlightPalette.matches(current.color, entry),
                            position: Text("\(index + 1) of \(entries.count)")
                        ) {
                            model.update(current, color: entry.hex)
                        }
                        .disabled(!HighlightEditorRules.takesColor(current.kind))
                        .accessibilityIdentifier("pdf.highlight.color.\(entry.name.lowercased())")
                    }
                }
                Section {
                    InkTextField(Text("Note"), text: $note, prompt: Text("Add a note"), kind: .multiline, focus: $noteFocused)
                        .accessibilityIdentifier("pdf.highlight.note")
                } header: {
                    Text("Note · shows as an icon in the margin")
                } footer: {
                    if let saveError {
                        Text(verbatim: saveError)
                            .foregroundStyle(colors.danger)
                            .accessibilityIdentifier("pdf.highlight.noteError")
                    }
                }
            }
            .navigationTitle("Edit highlight")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        }
        .highlightSheetPresentation(noteFocused: noteFocused)
        .onDisappear {
            // A swipe down or a tap outside closes the sheet too: keep what was typed (#1224).
            guard !closed, let error = model.saveNote(current, note: note, loaded: loadedNote) else { return }
            model.errorMessage = error
        }
        .sheet(item: $flashcard) { draft in
            FlashcardSheet(draft: draft, source: L10n.tr("\(model.title), p. \(draft.page + 1)")) { front, back in
                model.addFlashcard(front: front, back: back, page: draft.page)
            }
            .inkThemed()
        }
    }

    /// Delete (a trash icon in danger, named for VoiceOver), Copy, Flashcard, then Done.
    private var actions: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkButton(variant: .quietDanger, role: .destructive) {
                closed = true
                model.delete(current)
                dismiss()
            } label: {
                Image(systemName: "trash")
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text("Delete highlight"))
            .accessibilityIdentifier("pdf.highlight.delete")
            if model.allowsCopying, !current.quote.isEmpty {
                InkButton(variant: .secondary) { copy() } label: { Text("Copy") }
                    .accessibilityIdentifier("pdf.highlight.copy")
                InkButton(variant: .secondary) {
                    flashcard = FlashcardDraft(back: current.quote, page: page)
                } label: {
                    Text("Flashcard")
                }
                .accessibilityIdentifier("pdf.highlight.flashcard")
            }
            Spacer(minLength: 0)
            InkButton(variant: .primary) { save() } label: { Text("Done") }
                .accessibilityIdentifier("pdf.highlight.done")
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .background(colors.surface)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    /// The words with a link back to the page, as Copy in the selection bar does.
    private func copy() {
        let quote = current.quote.split(separator: "\n").map { "> " + $0 }.joined(separator: "\n")
        UIPasteboard.general.items = [[
            "public.utf8-plain-text": current.quote,
            "net.daringfireball.markdown": "\(quote)\n> \(model.sourceLink(page: page))",
        ]]
        model.showCopiedToast(page: page)
    }

    private func save() {
        if let error = model.saveNote(current, note: note, loaded: loadedNote) {
            saveError = error
            return
        }
        closed = true
        dismiss()
    }
}

/// What the editor offers for each kind of mark.
enum HighlightEditorRules {
    /// A highlight's colors are fills; an underline's and a strikethrough's are lines.
    static func swatchStyle(for kind: DocMarkKind) -> InkHighlightStyle {
        kind == .underline || kind == .strikethrough ? .line : .fill
    }

    /// A strikethrough is always red (Mark A1); every other mark takes one of the five colors.
    static func takesColor(_ kind: DocMarkKind) -> Bool {
        kind != .strikethrough
    }
}

// MARK: - Highlight sheet height

/// Detents of the highlight sheets (PDF and ePub): medium and large, and
/// large as soon as the note gets focus, so the field and the keyboard both
/// fit and the field is never below the fold.
struct HighlightSheetPresentation: ViewModifier {
    let noteFocused: Bool
    @State private var detent: PresentationDetent = .medium

    func body(content: Content) -> some View {
        content
            .presentationDetents([.medium, .large], selection: $detent)
            .presentationContentInteraction(.scrolls)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: noteFocused) { _, focused in
                if focused { detent = .large }
            }
    }
}

extension View {
    func highlightSheetPresentation(noteFocused: Bool) -> some View {
        modifier(HighlightSheetPresentation(noteFocused: noteFocused))
    }
}

// MARK: - Excerpt

/// What to do with an area picked by the Excerpt Pen (DOC-10).
struct ExcerptSheet: View {
    @Bindable var model: PDFReaderModel
    let area: ExcerptArea

    @State private var preview: UIImage?
    @State private var picking = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 220)
                            .frame(maxWidth: .infinity)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                    }
                }
                Section {
                    InkButton(variant: .quiet) {
                        model.copyExcerpt(area)
                        dismiss()
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    InkButton(variant: .quiet) { picking = true } label: { Label("Send to…", systemImage: ReaderIcons.moveTo) }
                        .accessibilityIdentifier("excerpt.send")
                    InkButton(variant: .quiet) { sendToCollection() } label: { Label("Add to collection", systemImage: "tray.and.arrow.down") }
                        .accessibilityIdentifier("excerpt.collection")
                } footer: {
                    Text("Keeps a link back to \(model.title), p. \(area.page + 1)")
                }
                if !model.allowsCopying {
                    Section {
                        Text("This PDF doesn't allow copying text, so the excerpt is an image only.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            }
            .navigationTitle("Excerpt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $picking) {
                NotePicker(library: model.library) { path in send(to: path) }
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            let data = model.excerptImage(area)
            preview = data.flatMap { UIImage(data: $0) }
        }
    }

    private func send(to notePath: String) {
        if model.sendExcerpt(area, toNote: notePath) != nil {
            model.toast = L10n.tr("Clipped to \(LibraryPath.stem(notePath))")
            store?.changed()
        }
        dismiss()
    }

    private func sendToCollection() {
        guard let path = model.collectionNotePath() else { return }
        send(to: path)
    }
}

/// Picks a Markdown note from the library, with search (flow 4 pdf-send): the notes opened lately first, New note…
/// (made in `newNoteFolder`) and, where the reader can show a note beside the pages, "Open side by side".
struct NotePicker: View {
    let library: LibraryBackend
    var title: LocalizedStringKey = "Send to…"
    /// Where New note… makes the note; nil leaves New note… out.
    var newNoteFolder: String?
    /// The "Open side by side" switch; nil where there is no side by side (iPhone).
    var openBeside: Binding<Bool>?
    let onPick: (String) -> Void

    @State private var query = ""
    @State private var notes: [LibraryEntry] = []
    @Environment(\.inkColors) private var colors
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    var body: some View {
        List {
            if query.isEmpty, newNoteFolder != nil || openBeside != nil {
                Section {
                    if let newNoteFolder {
                        InkTapArea(inList: true) { newNote(in: newNoteFolder) } label: {
                            Label("New note…", systemImage: "square.and.pencil")
                                .foregroundStyle(colors.accent)
                        }
                        .accessibilityIdentifier("notePicker.newNote")
                    }
                    if let openBeside {
                        InkToggle(isOn: openBeside) { Text("Open side by side") }
                            .accessibilityIdentifier("notePicker.openBeside")
                    }
                }
            }
            Section {
                ForEach(notes) { entry in
                    InkTapArea(inList: true) { onPick(entry.path) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: entry.name)
                                .foregroundStyle(colors.onSurface)
                            if !entry.parent.isEmpty {
                                Text(verbatim: entry.parent)
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                    }
                }
            } header: {
                if query.isEmpty, !notes.isEmpty { Text("Recent") }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Find a note"))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: query) {
            let library = library
            let query = query
            notes = await Task.detached(priority: .userInitiated) {
                let found = query.isEmpty ? ((try? library.recent(limit: 50)) ?? []) : ((try? library.quickSwitch(query, limit: 50)) ?? [])
                let notes = found.filter { $0.kind == .note }
                guard query.isEmpty, notes.isEmpty else { return notes }
                // Nothing opened lately: the notes in the library's top two levels.
                var all: [LibraryEntry] = []
                for entry in (try? library.listFolder("", sort: SortSpec())) ?? [] {
                    if entry.kind == .note { all.append(entry) }
                    if entry.kind == .folder {
                        all += ((try? library.listFolder(entry.path, sort: SortSpec())) ?? []).filter { $0.kind == .note }
                    }
                }
                return Array(all.prefix(50))
            }.value
        }
    }

    /// New note…: an untitled note in the folder, picked at once.
    private func newNote(in folder: String) {
        let entry = store?.createNote(in: folder) ?? (try? library.createNote(in: folder, title: L10n.tr("Untitled")))
        if let entry { onPick(entry.path) }
    }
}

// MARK: - Export

/// "Export as PDF" (DOC-06, Flow 4 `4:pdf-export`): complete PDF export with page scope,
/// include toggles, searchable OCR text, extra margins, password protection, file name,
/// and dynamic size estimation.
struct PDFExportSheet: View {
    @Bindable var model: PDFReaderModel

    typealias Kind = PDFExportKind

    @AppStorage("export.kind") private var storedKind: PDFExportKind = .flattened
    @AppStorage("export.saveNext") private var storedSaveNext = true
    @AppStorage("export.extraMargins") private var storedExtraMargins: PDFExportMarginMode = .keep
    @State private var options = PDFExportOptions()
    @State private var didCustomizeFileName = false
    @State private var sourceFileBytes: Int64 = 0
    @State private var pagesWithInk: Set<Int> = []
    @State private var totalStrokeCount = 0
    @State private var ocrWordCount = 0
    @State private var working = false
    @State private var shareURL: URL?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    private var currentChapter: DocOutlineItem? {
        model.chapter(forPage: model.currentPage)
    }

    private var currentChapterRange: Range<Int>? {
        currentChapter.map { model.pages(of: $0) }
    }

    private var insertedPagesCount: Int {
        model.readingOrder.filter(\.isInserted).count
    }

    private var pagesWithNotes: Set<Int> {
        var pages = Set(model.highlightsByPage.compactMap { $0.value.isEmpty ? nil : $0.key })
        pages.formUnion(model.inkedPages)
        pages.formUnion(pagesWithInk)
        var lastPDFPage: Int?
        for item in model.readingOrder {
            if let pdfPage = item.pdfPage {
                lastPDFPage = pdfPage
            } else if let anchor = lastPDFPage {
                pages.insert(anchor)
            }
        }
        return pages
    }

    private var marginPageCount: Int {
        (0..<model.pageCount).filter { model.margin($0) > 0 }.count
    }

    private var selectedPagesResult: Result<[Int], NotebookPageRangeParser.RangeError> {
        PDFExportPageSelector.resolve(
            scope: options.pageScope,
            rangeText: options.pageRangeText,
            pageCount: model.pageCount,
            currentChapterRange: currentChapterRange,
            pagesWithNotes: pagesWithNotes
        )
    }

    private var selectedPages: [Int] {
        (try? selectedPagesResult.get()) ?? []
    }

    private var refused: Bool {
        options.kind != .original && !model.allowsAnnotatedExport
    }

    private var isLockedOut: Bool {
        !AppLockController.shared.allowsSensitiveUI
    }

    private var canExport: Bool {
        !working
            && !refused
            && !isLockedOut
            && !selectedPages.isEmpty
            && options.passwordValidationError == nil
    }

    private var estimatedBytes: Int64 {
        let selectedSet = Set(selectedPages)
        let highlightCount = selectedPages.reduce(0) { $0 + (model.highlightsByPage[$1]?.count ?? 0) }
        var selectedInsertedCount = 0
        var lastPDFPage: Int?
        for item in model.readingOrder {
            if let pdfPage = item.pdfPage {
                lastPDFPage = pdfPage
            } else if let anchor = lastPDFPage, selectedSet.contains(anchor) {
                selectedInsertedCount += 1
            }
        }
        return PDFExportSizeEstimator.estimateBytes(
            sourceFileBytes: sourceFileBytes,
            totalPageCount: model.pageCount,
            selectedPageCount: max(1, selectedPages.count),
            insertedPageCount: selectedInsertedCount,
            highlightCount: highlightCount,
            strokeCount: totalStrokeCount,
            ocrWordCount: ocrWordCount,
            marginPageCount: marginPageCount,
            options: options
        )
    }

    private var formattedEstimatedSize: String {
        PDFExportSizeEstimator.formattedSize(bytes: estimatedBytes)
    }

    private var availablePageScopes: [PDFExportPageScope] {
        PDFExportPageScope.allCases.filter { scope in
            if scope == .chapter { return currentChapter != nil }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if LumenFlags.shared.share {
                        // Lumen (board share.js `exportSheet`): the three kinds as tiles, what the chosen one does
                        // under them. The same choice.
                        LumenExportFormatPicker(label: Text("Type"), selection: $options.kind, formats: Self.lumenKinds)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    } else {
                        InkPicker(selection: $options.kind, kind: .inline) {
                            ForEach(PDFExportKind.allCases) { item in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                    Text(item.detail).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                                }
                                .tag(item)
                            }
                        } label: {
                            Text("Type")
                        }
                        .accessibilityIdentifier("export.kind")
                    }
                }

                Section {
                    InkPicker(selection: $options.pageScope) {
                        ForEach(availablePageScopes) { scope in
                            Text(verbatim: pageScopeLabel(scope)).tag(scope)
                        }
                    } label: {
                        Text("Pages")
                    }
                    .accessibilityIdentifier("export.pages")

                    if options.pageScope == .range {
                        InkTextField(
                            Text("Page range"),
                            text: $options.pageRangeText,
                            prompt: Text("e.g. 1-3, 5"),
                            leftToRight: true
                        )
                        .accessibilityIdentifier("export.pageRange")
                        if case let .failure(error) = selectedPagesResult {
                            Text(verbatim: error.message)
                                .font(.footnote)
                                .foregroundStyle(colors.danger)
                                .accessibilityIdentifier("export.pageRange.error")
                        }
                    } else if options.pageScope == .withNotes && pagesWithNotes.isEmpty {
                        Text("No pages have notes or ink yet.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityIdentifier("export.withNotes.empty")
                    }
                } header: {
                    Text("Pages")
                }

                if options.kind != .original {
                    Section {
                        InkToggle("Highlights and notes", isOn: $options.includeHighlightsAndNotes)
                            .accessibilityIdentifier("export.include.highlights")
                        InkToggle("Ink", isOn: $options.includeInk)
                            .accessibilityIdentifier("export.include.ink")
                        InkToggle("Inserted pages", isOn: $options.includeInsertedPages)
                            .accessibilityIdentifier("export.include.insertedPages")
                        InkToggle("Notes as an appendix", isOn: $options.includeNotesAppendix)
                            .accessibilityIdentifier("export.include.appendix")
                    } header: {
                        Text("Include")
                    } footer: {
                        if options.includeNotesAppendix {
                            Text("Adds summary pages at the end with your highlights and notes by page.")
                        }
                    }
                }

                Section {
                    InkToggle("Add searchable text", isOn: $options.addSearchableText)
                        .accessibilityIdentifier("export.searchableText")
                } footer: {
                    Text("Includes recognized text invisibly so exported pages can be searched.")
                }

                if options.kind != .original {
                    Section {
                        InkSegmentedControl(
                            Text("Extra margins"),
                            selection: $options.extraMargins,
                            segments: PDFExportMarginMode.allCases.map {
                                InkSegment($0, Text(verbatim: $0.title))
                            }
                        )
                        .accessibilityIdentifier("export.extraMargins")
                    } header: {
                        Text("Extra margins")
                    } footer: {
                        Text(verbatim: options.extraMargins.detail)
                    }
                }

                Section {
                    InkToggle("Protect with a password", isOn: $options.protectWithPassword)
                        .disabled(isLockedOut)
                        .accessibilityIdentifier("export.password.toggle")
                    if options.protectWithPassword && !isLockedOut {
                        InkTextField(
                            Text("Password"),
                            text: $options.password,
                            kind: .password,
                            leftToRight: true
                        )
                        .accessibilityIdentifier("export.password.field")
                        InkTextField(
                            Text("Confirm password"),
                            text: $options.confirmPassword,
                            kind: .password,
                            leftToRight: true
                        )
                        .accessibilityIdentifier("export.password.confirm")
                        if let error = options.passwordValidationError {
                            Text(verbatim: error.message)
                                .font(.footnote)
                                .foregroundStyle(colors.danger)
                                .accessibilityIdentifier("export.password.error")
                        }
                    }
                } footer: {
                    if options.protectWithPassword {
                        Text("Encrypts the exported PDF so opening it requires this password.")
                    }
                }

                Section {
                    InkTextField(
                        Text("File name"),
                        text: Binding(
                            get: { options.fileName },
                            set: { newValue in
                                options.fileName = newValue
                                didCustomizeFileName = true
                            }
                        ),
                        prompt: Text(verbatim: PDFExportFileName.defaultFileName(for: model.path, kind: options.kind))
                    )
                    .accessibilityIdentifier("export.fileName")
                    InkToggle("Save next to the original", isOn: $options.saveNextToOriginal)
                        .accessibilityIdentifier("export.saveNext")
                } header: {
                    Text("File name")
                } footer: {
                    if refused {
                        Text("This PDF doesn't allow changes, so it can't be exported with your notes. Your notes stay in the Markdown file next to it.")
                            .foregroundStyle(colors.danger)
                    } else {
                        Text("The original PDF is never changed.")
                    }
                }
            }
            // Pinned below the options, so Export and Share are in reach at
            // the medium detent too instead of below the fold.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: Tokens.Spacing.s3) {
                    InkButton(variant: .secondary) {
                        run(share: true)
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!canExport)
                    .accessibilityIdentifier("export.share")
                    InkButton(variant: .primary) {
                        run(share: false)
                    } label: {
                        Label {
                            Text(verbatim: L10n.tr("Export (\(formattedEstimatedSize))"))
                        } icon: {
                            Image(systemName: "square.and.arrow.down")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(!canExport || !options.saveNextToOriginal)
                    .accessibilityIdentifier("export.save")
                }
                .controlSize(.large)
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.vertical, Tokens.Spacing.s3)
                .background(.bar)
            }
            .lumenSolidHeader(LumenFlags.shared.share)
            .navigationTitle("Export as PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
                if working {
                    ToolbarItem(placement: .confirmationAction) { ProgressView() }
                }
            }
            .sheet(item: AppLockController.shared.protectedPresentation(
                Binding(get: { shareURL.map(ShareItem.init) }, set: { shareURL = $0?.url }), blocked: nil
            )) { item in
                ShareSheet(items: [item.url])
                    .ignoresSafeArea()
            }
        }
        .presentationDetents([.medium, .large])
        // Lumen (design review 2, share must-fix 2): a page sheet on iPad, so Pages and its picker show over the
        // pinned buttons; iPhone keeps its two detents.
        .lumenExportPresentation(LumenFlags.shared.share, phone: [.medium, .large])
        .onAppear {
            options.kind = storedKind
            options.saveNextToOriginal = storedSaveNext
            options.extraMargins = storedExtraMargins
            if options.fileName.isEmpty {
                options.fileName = PDFExportFileName.defaultFileName(for: model.path, kind: options.kind)
            }
        }
        .onChange(of: options.kind) { _, newKind in
            storedKind = newKind
            if !didCustomizeFileName {
                options.fileName = PDFExportFileName.defaultFileName(for: model.path, kind: newKind)
            }
        }
        .onChange(of: options.saveNextToOriginal) { _, newValue in
            storedSaveNext = newValue
        }
        .onChange(of: options.extraMargins) { _, newValue in
            storedExtraMargins = newValue
        }
        .task {
            await loadExportMetadata()
        }
    }

    /// The kinds of PDF as Lumen tiles (`LumenFlags.share`).
    static var lumenKinds: [LumenExportFormat<PDFExportKind>] {
        PDFExportKind.allCases.map { kind in
            let look: (String, LumenTileHue) = switch kind {
            case .flattened: ("doc.richtext", .red)
            case .layers: ("square.3.layers.3d", .purple)
            case .original: ("doc", .gray)
            }
            return LumenExportFormat(value: kind, name: Text(kind.title), systemImage: look.0, hue: look.1,
                                     line: Text(kind.detail), id: kind.rawValue)
        }
    }

    private func pageScopeLabel(_ scope: PDFExportPageScope) -> String {
        switch scope {
        case .all:
            return L10n.tr("All (\(model.pageCount))")
        case .chapter:
            if let chapter = currentChapter {
                return "\(scope.title) · \(PDFReaderModel.chapterName(chapter.title))"
            }
            return scope.title
        case .withNotes:
            return L10n.tr("With notes (\(pagesWithNotes.count))")
        case .range:
            return scope.title
        }
    }

    private func loadExportMetadata() async {
        let library = model.library
        let backend = model.backend
        let path = model.path
        let pageCount = model.pageCount
        let scanBackend = library as? ScanTextBackend

        let metadata = await Task.detached(priority: .utility) { () -> (Int64, Set<Int>, Int, Int) in
            let fileBytes: Int64
            if let sourceURL = library.fileURL(for: path),
               let attrs = try? FileManager.default.attributesOfItem(atPath: sourceURL.path(percentEncoded: false)),
               let size = attrs[.size] as? NSNumber {
                fileBytes = size.int64Value
            } else {
                fileBytes = 0
            }

            var inked: Set<Int> = []
            var strokesCount = 0
            var wordsCount = 0
            for page in 0..<pageCount {
                if let inkPage = try? backend.openInkPage(page),
                   let strokes = try? inkPage.strokes(), !strokes.isEmpty {
                    inked.insert(page)
                    strokesCount += strokes.count
                }
                if let scanBackend {
                    wordsCount += scanBackend.ocrWords(path: path, page: page).count
                }
            }
            return (fileBytes, inked, strokesCount, wordsCount)
        }.value

        sourceFileBytes = metadata.0
        pagesWithInk = metadata.1
        totalStrokeCount = metadata.2
        ocrWordCount = metadata.3
    }

    private func run(share: Bool) {
        guard canExport else { return }
        working = true
        let backend = model.backend
        let library = model.library
        let pdf = model.pdf
        let path = model.path
        let title = model.title
        let pageCount = model.pageCount
        let highlightsByPage = model.highlightsByPage
        let readingOrder = model.readingOrder
        let currentOptions = options
        let chosenPages = selectedPages
        let exportFileName = PDFExportFileName.sanitized(
            currentOptions.fileName,
            fallbackPath: path,
            kind: currentOptions.kind
        )
        var marginsByPage: [Int: CGFloat] = [:]
        var pageLabels: [Int: String] = [:]
        for page in chosenPages {
            let margin = model.margin(page)
            if margin > 0 { marginsByPage[page] = margin }
            pageLabels[page] = model.pageLabel(page)
        }
        let scanBackend = library as? ScanTextBackend
        // Typed answers go to the core first; if one isn't taken, nothing is exported, and the reader says which.
        guard model.prepareExport() else {
            working = false
            return
        }

        Task {
            let result: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let dir = FileManager.default.temporaryDirectory
                        .appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let url = dir.appendingPathComponent(exportFileName)

                    var strokesByPage: [Int: [InkStroke]] = [:]
                    var ocrWordsByPage: [Int: [ScanWord]] = [:]
                    if currentOptions.kind != .original && currentOptions.includeInk {
                        for page in chosenPages {
                            if let inkPage = try? backend.openInkPage(page),
                               let strokes = try? inkPage.strokes(), !strokes.isEmpty {
                                strokesByPage[page] = strokes
                            }
                        }
                    }
                    if currentOptions.addSearchableText, let scanBackend {
                        for page in chosenPages {
                            let words = scanBackend.ocrWords(path: path, page: page)
                            if !words.isEmpty { ocrWordsByPage[page] = words }
                        }
                    }

                    var insertedPagesAfter: [Int: [PDFExportInsertedPage]] = [:]
                    if currentOptions.kind != .original && currentOptions.includeInsertedPages {
                        var lastPDFPage: Int?
                        for entry in readingOrder {
                            if let pdfPage = entry.pdfPage {
                                lastPDFPage = pdfPage
                            } else if let inkID = entry.inkPage, let anchor = lastPDFPage {
                                if let pageBackend = try? backend.openInsertedPage(inkID) {
                                    let info = try? pageBackend.summary()
                                    let strokes = (try? pageBackend.strokes()) ?? []
                                    let size = CGSize(
                                        width: info?.width ?? 612,
                                        height: info?.height ?? 792
                                    )
                                    let inserted = PDFExportInsertedPage(
                                        id: inkID,
                                        paper: info?.template ?? "blank",
                                        size: size,
                                        strokes: strokes
                                    )
                                    insertedPagesAfter[anchor, default: []].append(inserted)
                                }
                            }
                        }
                    }

                    let input = PDFExportInput(
                        sourcePDF: pdf,
                        sourceFileURL: library.fileURL(for: path),
                        documentTitle: title,
                        highlightsByPage: highlightsByPage,
                        strokesByPage: strokesByPage,
                        marginsByPage: marginsByPage,
                        insertedPagesAfter: insertedPagesAfter,
                        ocrWordsByPage: ocrWordsByPage,
                        pageLabels: pageLabels
                    )
                    try PDFExporter.export(
                        input: input,
                        options: currentOptions,
                        selectedPages: chosenPages,
                        to: url
                    )

                    if currentOptions.saveNextToOriginal {
                        _ = try library.importFile(
                            at: url.path(percentEncoded: false),
                            into: LibraryPath.parent(path)
                        )
                    }
                    _ = pageCount
                    return .success(url)
                } catch {
                    return .failure(error)
                }
            }.value
            working = false
            switch result {
            case .success(let url):
                store?.changed()
                if share {
                    shareURL = url
                } else {
                    model.toast = L10n.tr("Saved next to the original")
                    dismiss()
                }
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
    }
}

private struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.path(percentEncoded: false) }
}

/// The system share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    /// Called when the sheet closes: true when something was shared.
    var onDone: ((Bool) -> Void)?

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let onDone {
            controller.completionWithItemsHandler = { _, completed, _, _ in onDone(completed) }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - Margin

/// "Extra margin" (DOC-05, flow 4 Margin A1): lined paper beside the page,
/// as wide as a share of it; the PDF stays as it is.
struct MarginSheet: View {
    @Bindable var model: PDFReaderModel

    enum Scope: String, CaseIterable, Identifiable {
        case page, all
        var id: String { rawValue }
    }

    /// The widths offered, as shares of the page.
    static let widths: [Double] = [0.2, 0.35, 0.5]

    @AppStorage("margin.share") private var share = DocumentUnits.defaultMarginShare
    @State private var scope: Scope = .page
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private var pages: [Int] {
        scope == .page ? [model.currentPage] : Array(0..<model.pageCount)
    }

    /// The offered width nearest to the stored one.
    private var width: Double {
        Self.widths.min { abs($0 - share) < abs($1 - share) } ?? 0.35
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Width") {
                    InkSegmentedControl(Text("Width"), selection: Binding(get: { width }, set: { share = $0 }), segments: Self.widths.map {
                        InkSegment($0, Text(verbatim: $0.formatted(.percent.precision(.fractionLength(0)))))
                    })
                    .accessibilityIdentifier("margin.width")
                }
                Section {
                    InkSegmentedControl(Text("Apply to"), selection: $scope, segments: [
                        InkSegment(Scope.page, Text("This page")), InkSegment(Scope.all, Text("All pages")),
                    ])
                } header: {
                    Text("Apply to")
                } footer: {
                    Text("The PDF file is not changed. You can also pull the handle on the page edge.")
                }
                Section {
                    InkButton("Add margin", variant: .quiet) {
                        model.setMargin(share: width, pages: pages)
                        dismiss()
                    }
                    .accessibilityIdentifier("margin.apply")
                    if pages.contains(where: { model.margin($0) > 0 }) {
                        InkButton("Remove margin", variant: .quietDanger, role: .destructive) {
                            model.setMargin(share: nil, pages: pages)
                            dismiss()
                        }
                    }
                } footer: {
                    if pages.contains(where: { model.margin($0) > 0 }) {
                        Text("Ink in the margin is hidden, not deleted. It comes back with the margin.")
                    }
                }
            }
            .navigationTitle("Extra margin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
