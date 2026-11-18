// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// MARK: - Highlight

/// Tapping a highlight: color, note, copy, delete (DOC-03).
struct HighlightEditorSheet: View {
    @Bindable var model: PDFReaderModel
    let highlight: DocHighlight

    @State private var note: String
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
                        Text("Page \((current.page ?? 0) + 1)")
                    }
                }
                // The note comes right after the quote, so it is on screen at
                // the sheet's first (medium) height on iPhone and iPad.
                Section("Note") {
                    TextField("Add a note", text: $note, axis: .vertical)
                        .lineLimit(3...10)
                        .focused($noteFocused)
                        .accessibilityIdentifier("pdf.highlight.note")
                }
                Section("Color") {
                    HStack(spacing: Tokens.Spacing.s3) {
                        ForEach(HighlightPalette.all) { entry in
                            let selected = InkColor.normalized(current.color) == entry.hex
                            Button { model.update(current, color: entry.hex) } label: {
                                Circle()
                                    .fill(entry.color)
                                    .frame(width: Tokens.Size.swatch, height: Tokens.Size.swatch)
                                    .padding(3)
                                    .overlay(Circle().strokeBorder(selected ? colors.accent : colors.outline, lineWidth: selected ? 2 : 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: entry.title))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                // Mark A2: the same words as a highlight, an underline or struck through.
                if current.kind != .note {
                    Section {
                        Picker(selection: Binding(get: { current.kind }, set: { model.setKind(current, $0) })) {
                            Text(verbatim: CG.tr("Highlight")).tag(DocMarkKind.highlight)
                            Text(verbatim: CG.tr("Underline")).tag(DocMarkKind.underline)
                            Text(verbatim: CG.tr("Strike")).tag(DocMarkKind.strikethrough)
                        } label: {
                            Text(verbatim: CG.tr("Mark as"))
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("pdf.highlight.kind")
                    }
                }
                Section {
                    if model.allowsCopying, !current.quote.isEmpty {
                        Button {
                            UIPasteboard.general.string = current.quote
                            model.toast = L10n.tr("Copied with a link to p. \((current.page ?? 0) + 1)")
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                        }
                    }
                    Button(role: .destructive) {
                        model.delete(current)
                        dismiss()
                    } label: {
                        Label("Delete highlight", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Highlight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save() }
                }
            }
        }
        .highlightSheetPresentation(noteFocused: noteFocused)
    }

    private func save() {
        if note != loadedNote {
            model.update(current, note: note)
            model.toast = note.isEmpty ? nil : L10n.tr("Note saved")
        }
        dismiss()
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
                    Button {
                        model.copyExcerpt(area)
                        dismiss()
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    Button { picking = true } label: { Label("Send to…", systemImage: "arrowshape.turn.up.right") }
                        .accessibilityIdentifier("excerpt.send")
                    Button { sendToCollection() } label: { Label("Add to collection", systemImage: "tray.and.arrow.down") }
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
                    Button("Cancel") { dismiss() }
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

/// Picks a Markdown note from the library, with search.
struct NotePicker: View {
    let library: LibraryBackend
    var title: LocalizedStringKey = "Send to…"
    let onPick: (String) -> Void

    @State private var query = ""
    @State private var notes: [LibraryEntry] = []
    @Environment(\.inkColors) private var colors

    var body: some View {
        List(notes) { entry in
            Button { onPick(entry.path) } label: {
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
    @State private var working = false
    @State private var shareURL: URL?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    /// Absent in previews.
    @Environment(LibraryStore.self) private var store: LibraryStore?

    private var refused: Bool { kind != .original && !model.allowsAnnotatedExport }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $kind) {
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
                    .pickerStyle(.inline)
                }
                Section {
                    Toggle("Save next to the original", isOn: $saveNext)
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
                    Button {
                        run(share: true)
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.inkSecondary)
                    .disabled(working || refused)
                    .accessibilityIdentifier("export.share")
                    Button {
                        run(share: false)
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.inkProminent)
                    .disabled(working || refused || !saveNext)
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
                    Button("Cancel") { dismiss() }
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
        let annotatedName = L10n.tr("\(LibraryPath.stem(path)) (annotated)") + ".pdf"
        model.saveNow()
        Task {
            let result: Result<URL, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let name = kind == .original ? LibraryPath.lastComponent(path) : annotatedName
                    let url = dir.appendingPathComponent(name)
                    if kind == .original {
                        guard let source = library.fileURL(for: path) else { throw StubError.notFound(path) }
                        try FileManager.default.copyItem(at: source, to: url)
                    } else {
                        try backend.exportPDF(to: url.path(percentEncoded: false), flatten: kind == .flattened)
                    }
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
                    Picker(selection: Binding(get: { width }, set: { share = $0 })) {
                        ForEach(Self.widths, id: \.self) { value in
                            Text(verbatim: value.formatted(.percent.precision(.fractionLength(0)))).tag(value)
                        }
                    } label: {
                        Text("Width")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("margin.width")
                }
                Section {
                    Picker(selection: $scope) {
                        Text("This page").tag(Scope.page)
                        Text("All pages").tag(Scope.all)
                    } label: {
                        Text("Apply to")
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Apply to")
                } footer: {
                    Text("The PDF file is not changed. You can also pull the handle on the page edge.")
                }
                Section {
                    Button("Add margin") {
                        model.setMargin(share: width, pages: pages)
                        dismiss()
                    }
                    .accessibilityIdentifier("margin.apply")
                    if pages.contains(where: { model.margin($0) > 0 }) {
                        Button("Remove margin", role: .destructive) {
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
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
