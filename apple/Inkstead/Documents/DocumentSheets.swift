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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    init(model: PDFReaderModel, highlight: DocHighlight) {
        self.model = model
        self.highlight = highlight
        // Fresh from the document: another device may have changed the note
        // since the reader loaded its highlights.
        let fresh = model.backend.currentHighlight(id: highlight.id)?.note ?? highlight.note
        loadedNote = fresh
        _note = State(initialValue: fresh)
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
                }
            }
            .navigationTitle("Edit highlight")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        }
        .highlightSheetPresentation(noteFocused: noteFocused)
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
        if note != loadedNote {
            model.update(current, note: note)
            model.toast = note.isEmpty ? nil : L10n.tr("Note saved")
        }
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

/// "Export as PDF" (DOC-06): flattened, with annotation layers, or the original.
struct PDFExportSheet: View {
    @Bindable var model: PDFReaderModel

    enum Kind: String, CaseIterable, Identifiable {
        case flattened, layers, original
        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .flattened: "Flattened"
            case .layers: "With annotation layers"
            case .original: "Original only"
            }
        }

        var detail: LocalizedStringKey {
            switch self {
            case .flattened: "Ink, highlights and form values become part of the page. They look the same everywhere."
            case .layers: "Ink and highlights stay editable in other PDF apps, and form fields stay fillable."
            case .original: "The PDF as it came in, without your notes."
            }
        }
    }

    @AppStorage("export.kind") private var kind: Kind = .flattened
    @AppStorage("export.saveNext") private var saveNext = true
    // Flow 4 `pdf-export`, the owner's kept rows: which pages, a password, the file's name.
    @State private var pages: PDFExportOptions.Pages = .all
    @State private var range = ""
    @State private var protect = false
    @State private var password = ""
    @State private var fileName = ""
    @State private var working = false
    @State private var shareURL: URL?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    private var refused: Bool { kind != .original && !model.allowsAnnotatedExport }

    /// The chapter the open page is in, from the PDF's contents; nil without contents.
    private var chapter: (title: String, range: Range<Int>)? {
        let list = PDFExportOptions.chapters(of: model.pdf).sorted { $0.start < $1.start }
        guard let found = PDFExportOptions.chapter(containing: model.currentPage, starts: list.map(\.start),
                                                   count: model.pdf.pageCount) else { return nil }
        let title = list.first { $0.start == found.range.lowerBound }?.title ?? ""
        return (title.isEmpty ? KeptDocsL10n.tr("This chapter") : title, found.range)
    }

    private var rangePages: [Int]? { PDFExportOptions.pages(fromRange: range, count: model.pdf.pageCount) }

    /// The name the file gets when none is typed.
    private var defaultStem: String {
        kind == .original ? LibraryPath.stem(model.path) : L10n.tr("\(LibraryPath.stem(model.path)) (annotated)")
    }

    /// Something keeps Export from making a file: a range that can't be read, or a password not typed yet.
    private var incomplete: Bool {
        (pages == .range && rangePages == nil) || (protect && password.isEmpty)
    }

    /// The pages with highlights or ink, 0-based.
    private func notedPages() -> [Int] {
        (0..<model.pdf.pageCount).filter { model.highlightsByPage[$0] != nil || !model.strokes(onPage: $0).isEmpty }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkPicker(selection: $kind, kind: .inline) {
                        ForEach(Kind.allCases) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                Text(item.detail).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                            }
                            .tag(item)
                        }
                    } label: {
                        Text("Type")
                    }
                }
                Section {
                    InkPicker(selection: $pages, kind: .inline) {
                        Text(verbatim: KeptDocsL10n.format("All %@", L10n.number(model.pdf.pageCount)))
                            .tag(PDFExportOptions.Pages.all)
                        if let chapter {
                            Text(verbatim: chapter.title).tag(PDFExportOptions.Pages.chapter)
                        }
                        Text(keptDoc: "With notes").tag(PDFExportOptions.Pages.withNotes)
                        Text(keptDoc: "Range…").tag(PDFExportOptions.Pages.range)
                    } label: {
                        Text(keptDoc: "Pages")
                    }
                    .accessibilityIdentifier("export.pages")
                    if pages == .range {
                        InkTextField(Text(keptDoc: "Pages to export"), text: $range, prompt: Text(verbatim: "1–5, 8"),
                                     error: !range.isEmpty && rangePages == nil
                                        ? Text(verbatim: KeptDocsL10n.format("Pages from 1 to %@, like 1–5, 8", L10n.number(model.pdf.pageCount)))
                                        : nil,
                                     leftToRight: true)
                            .keyboardType(.numbersAndPunctuation)
                            .accessibilityIdentifier("export.range")
                    }
                }
                Section {
                    InkToggle(isOn: $protect) { Text(keptDoc: "Protect with a password") }
                        .accessibilityIdentifier("export.protect")
                    if protect {
                        InkTextField(Text(keptDoc: "Password"), text: $password, kind: .password)
                            .accessibilityIdentifier("export.password")
                    }
                    InkTextField(Text(keptDoc: "File name"), text: $fileName, prompt: Text(verbatim: defaultStem + ".pdf"))
                        .accessibilityIdentifier("export.fileName")
                }
                Section {
                    InkToggle("Save next to the original", isOn: $saveNext)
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
                    .disabled(working || refused || incomplete)
                    .accessibilityIdentifier("export.share")
                    InkButton(variant: .primary) {
                        run(share: false)
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(working || refused || incomplete || !saveNext)
                    .accessibilityIdentifier("export.save")
                }
                .controlSize(.large)
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.vertical, Tokens.Spacing.s3)
                .background(.bar)
            }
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
            .sheet(item: Binding(get: { shareURL.map(ShareItem.init) }, set: { shareURL = $0?.url })) { item in
                ShareSheet(items: [item.url])
                    .ignoresSafeArea()
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func run(share: Bool) {
        working = true
        let backend = model.backend
        let library = model.library
        let path = model.path
        let kind = kind
        let saveNext = saveNext
        let name = PDFExportOptions.fileName(fileName, fallback: defaultStem)
        let pageCount = model.pdf.pageCount
        let keep: [Int]? = switch pages {
        case .all: nil
        case .chapter: chapter.map { Array($0.range) }
        case .withNotes: notedPages()
        case .range: rangePages
        }
        let password = protect ? password : nil
        model.saveNow()
        Task {
            let result: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let url = dir.appendingPathComponent(name)
                    if kind == .original {
                        guard let source = library.fileURL(for: path) else { throw StubError.notFound(path) }
                        try FileManager.default.copyItem(at: source, to: url)
                    } else {
                        try backend.exportPDF(to: url.path(percentEncoded: false), flatten: kind == .flattened)
                    }
                    // Pages and the password, on the new file. Pages count the PDF's own pages: a file with pages
                    // added in Inkstead keeps them all.
                    try PDFExportOptions.apply(to: url, keep: keep, password: password, expectedCount: pageCount)
                    if saveNext && kind != .original {
                        _ = try library.importFile(at: url.path(percentEncoded: false), into: LibraryPath.parent(path))
                    }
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
