// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Flow 14 (`f14-views`, `f14-ask` "Note views: sources"): what a note's views are made from, the numbers a view cites,
// which page changed since a view was made, and "Add a web page". The core gathers the sources, keeps the numbers and
// fetches a web page; the app shows them.
//
// Consent for "Add a web page": the core fetches only on the person's own Add, after they typed or pasted the address
// here (DOC-16 step 1). The page is kept as text only (no Save as PDF here: a PDF source isn't read). Never on the app's
// own initiative: no prefetching, no refreshing.

/// The words of the sources and the numbers. Pure, for the tests.
enum NoteViewSourceText {
    /// One row of the Sources list.
    struct Row: Identifiable, Equatable {
        var id: String
        var title: String
        var detail: String?
        var icon: String
        var path: String
        var pageId: String?
        /// The `web:` id a row can be removed by; nil for the note's own sources.
        var removableId: String?
    }

    /// The rows of Sources, as the design groups them: the pages as one range ("Pages 1–3", "Handwriting,
    /// recognized"), each recording, the pictures as one row ("2 pictures", "Text read from them"), then each web
    /// page ("Pendulum · Wikipedia", "Saved web page").
    static func rows(_ sources: [AINoteSource]) -> [Row] {
        var rows: [Row] = []
        let pages = sources.filter { $0.kind == .page }
        if let first = pages.first {
            let title = pages.count == 1
                ? AIL10n.format("Page %lld", 1)
                : AIL10n.format("Pages %1$lld–%2$lld", 1, pages.count)
            rows.append(Row(id: "pages", title: title, detail: AIL10n.tr("Handwriting, recognized"), icon: "pencil.and.scribble",
                            path: first.path, pageId: first.pageId))
        }
        for source in sources {
            switch source.kind {
            case .note:
                rows.append(Row(id: source.id, title: source.title, detail: nil, icon: "doc.text", path: source.path))
            case .pdf:
                rows.append(Row(id: source.id, title: source.title, detail: nil, icon: "doc.richtext", path: source.path))
            case .recording:
                rows.append(Row(id: source.id, title: source.title, detail: AIL10n.tr("Transcript on this device"),
                                icon: "waveform", path: source.path, pageId: source.pageId))
            case .page, .picture, .web, nil:
                break
            }
        }
        let pictures = sources.filter { $0.kind == .picture }
        if let first = pictures.first {
            rows.append(Row(id: "pictures", title: AIL10n.format("%lld pictures", pictures.count),
                            detail: AIL10n.tr("Text read from them"), icon: "photo", path: first.path, pageId: first.pageId))
        }
        for web in sources where web.kind == .web {
            rows.append(Row(id: web.id, title: webTitle(web), detail: AIL10n.tr("Saved web page"), icon: "globe",
                            path: web.path, removableId: web.id))
        }
        return rows
    }

    /// "Pendulum · Wikipedia": the page's title, then the host of its address without `www.`.
    static func webTitle(_ source: AINoteSource) -> String {
        guard let url = source.url, let host = URL(string: url)?.host(), !host.isEmpty else { return source.title }
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return source.title.isEmpty ? site : "\(source.title) · \(site)"
    }

    /// The address to fetch from what the person typed or pasted: `https://` is added when there is no scheme. Nil
    /// for anything but a web address with a host.
    static func address(_ typed: String) -> String? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        let full = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host(), host.contains(".") else { return nil }
        return full
    }

    /// What to say when a page couldn't be added: the core's errors start with `no-readable-part` or `network:`.
    static func addFailure(_ message: String) -> String {
        if message.contains("no-readable-part") { return AIL10n.tr("This page has no readable text to add.") }
        if message.contains("network") { return AIL10n.tr("The page could not be loaded. Check the address and your connection.") }
        return message
    }

    /// "1 · Pendulum lab, p. 2".
    static func legendLine(_ entry: AIViewLegendEntry) -> String {
        AIL10n.format("%lld · %@", Int(entry.n), entry.title)
    }

    /// Which page changed since the view was made, for the out-of-date notice; nil without page changes (older views,
    /// Markdown notes), where the general line stays. The phone has the short form ("Page 2 changed.").
    static func staleLine(_ changes: [AIViewChange], short: Bool) -> String? {
        guard let change = changes.first else { return nil }
        if changes.count > 1 {
            return AIL10n.format(short ? "%lld pages changed." : "%lld pages changed since this view was made.", changes.count)
        }
        let n = Int(change.pageNumber)
        switch change.kind {
        case .changed: return AIL10n.format(short ? "Page %lld changed." : "Page %lld changed since this view was made.", n)
        case .added: return AIL10n.format(short ? "Page %lld added." : "Page %lld added since this view was made.", n)
        case .removed: return AIL10n.format(short ? "Page %lld removed." : "Page %lld removed since this view was made.", n)
        }
    }

    /// The view's text as the core counts its lines: after the properties, not trimmed, so line `i` is the core's `i`.
    static func lines(_ markdown: String) -> [String] {
        let text = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        guard text.hasPrefix("---\n") else { return text.components(separatedBy: "\n") }
        let all = text.components(separatedBy: "\n")
        guard let end = all.dropFirst().firstIndex(where: { ["---", "..."].contains($0.trimmingCharacters(in: .whitespaces)) }) else {
            return all
        }
        return Array(all[(end + 1)...])
    }

    /// One shown line of a view: its text without the source links, and the numbers it cites.
    struct Line: Equatable {
        var text: String
        var refs: [UInt32]
    }

    /// The view's lines without the `[[target|n]]` links, each with its numbers at its end: the core's `lines` where it
    /// gives them, else the numbers in the line itself. Blank lines at the start and the end are left out.
    static func shown(_ markdown: String, refs: [AIViewLineRefs]) -> [Line] {
        let byLine = Dictionary(refs.map { (Int($0.line), $0.refs) }, uniquingKeysWith: { a, _ in a })
        var out: [Line] = []
        for (index, raw) in lines(markdown).enumerated() {
            let (text, own) = strippingLinks(raw)
            out.append(Line(text: text, refs: byLine[index] ?? own))
        }
        while out.first?.text.trimmingCharacters(in: .whitespaces).isEmpty == true, out.first?.refs.isEmpty == true { out.removeFirst() }
        while out.last?.text.trimmingCharacters(in: .whitespaces).isEmpty == true, out.last?.refs.isEmpty == true { out.removeLast() }
        return out
    }

    /// A line without its links: `[[target|3]]` goes (its number is kept), `[[target|alias]]` becomes the alias and
    /// `[[target]]` the target's name.
    static func strippingLinks(_ line: String) -> (String, [UInt32]) {
        var text = ""
        var refs: [UInt32] = []
        var rest = Substring(line)
        while let open = rest.range(of: "[["), let close = rest[open.upperBound...].range(of: "]]") {
            text += rest[..<open.lowerBound]
            let inner = rest[open.upperBound..<close.lowerBound]
            if let bar = inner.lastIndex(of: "|") {
                let alias = inner[inner.index(after: bar)...].trimmingCharacters(in: .whitespaces)
                if let n = UInt32(alias) {
                    if !refs.contains(n) { refs.append(n) }
                } else {
                    text += alias
                }
            } else {
                let target = inner.split(separator: "#").first.map(String.init) ?? String(inner)
                text += target.split(separator: "/").last.map(String.init) ?? target
            }
            rest = rest[close.upperBound...]
        }
        text += rest
        // A space left before a removed number, at the end or before punctuation.
        while text.hasSuffix(" ") { text.removeLast() }
        return (text.replacingOccurrences(of: " .", with: ".").replacingOccurrences(of: " ,", with: ","), refs)
    }

    /// The trash item a removed web source went to, for Undo: the newest one with its name, from its folder.
    static func trashed(_ path: String, in items: [TrashItem]) -> TrashItem? {
        let name = (path as NSString).lastPathComponent
        let parent = (path as NSString).deletingLastPathComponent
        return items.filter { $0.name == name && $0.originalParent == parent }.max { $0.trashedMs < $1.trashedMs }
    }
}

/// The Sources of a note's views, and adding a web page.
@Observable
final class NoteSourcesModel: Identifiable {
    let service: AIService
    let library: LibraryBackend
    let path: String
    var sources: [AINoteSource] = []
    var address = ""
    var adding = false
    var errorMessage: String?
    var toast: EditorToast?

    init(service: AIService, library: LibraryBackend, path: String) {
        self.service = service
        self.library = library
        self.path = path
    }

    var rows: [NoteViewSourceText.Row] { NoteViewSourceText.rows(sources) }
    var canAdd: Bool { !adding && NoteViewSourceText.address(address) != nil }

    @MainActor
    func reload() {
        sources = (try? service.noteSources(path)) ?? []
    }

    /// The person's own Add: the only place the page is fetched, once, off the main thread.
    @MainActor
    func add() async {
        guard !adding else { return }
        // Add stays enabled, so its label keeps full contrast (M12d, WCAG 1.4.3): without an address it says why.
        guard let url = NoteViewSourceText.address(address) else {
            errorMessage = AIL10n.tr("Type the page's address, such as example.org/article.")
            return
        }
        adding = true
        errorMessage = nil
        let service = service, path = path
        do {
            _ = try await AIWork.run { try service.addWebSource(path: path, url: url) }
            address = ""
            reload()
        } catch {
            errorMessage = NoteViewSourceText.addFailure(AIWork.message(error))
        }
        adding = false
    }

    /// Takes a web page off the views (to the trash), with Undo.
    @MainActor
    func remove(_ row: NoteViewSourceText.Row) {
        guard let id = row.removableId else { return }
        do {
            try service.removeSource(path: path, id: id)
            reload()
            let file = row.path
            toast = EditorToast(message: AIL10n.tr("Removed."), actionTitle: AIL10n.tr("Undo")) { [weak self] in
                Task { @MainActor in self?.restore(file) }
            }
        } catch {
            errorMessage = AIWork.message(error)
        }
    }

    /// Undo of Remove: the web page's file back from the trash.
    @MainActor
    private func restore(_ file: String) {
        if let item = NoteViewSourceText.trashed(file, in: (try? library.listTrash()) ?? []) {
            _ = try? library.restoreTrash(id: item.id)
        }
        reload()
    }
}

/// Sources (board f14-ask, "Note views: sources"): the pages, recordings, pictures and saved web pages the views read,
/// then "Add a web page".
struct NoteSourcesSheet: View {
    @Bindable var model: NoteSourcesModel
    let onOpen: (String, String?) -> Void
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var addressFocused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.rows) { row in
                        InkTapArea(inList: true) { onOpen(row.path, row.pageId) } label: {
                            InkListRow(Text(verbatim: row.title), meta: row.detail.map { Text(verbatim: $0) }) {
                                InkListIcon(row.icon).foregroundStyle(colors.onSurfaceMuted)
                            } trailing: {
                                EmptyView()
                            }
                        }
                        .listRowBackground(colors.surface)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if row.removableId != nil {
                                InkMenuItemButton(role: .destructive) { model.remove(row) } label: {
                                    Label { Text(ai: "Remove source") } icon: { Image(systemName: "trash") }
                                }
                            }
                        }
                        .contextMenu {
                            if row.removableId != nil {
                                InkMenuItemButton(role: .destructive) { model.remove(row) } label: {
                                    Label { Text(ai: "Remove source") } icon: { Image(systemName: "trash") }
                                }
                            }
                        }
                        .accessibilityIdentifier("views.sources.\(row.removableId == nil ? row.id : "web")")
                    }
                }
                Section {
                    InkTextField(Text(ai: "Add a web page"), text: $model.address, prompt: Text(verbatim: "https://"),
                                 error: model.errorMessage.map { Text(verbatim: $0) }, leftToRight: true, focus: $addressFocused)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { Task { await model.add() } }
                        .accessibilityIdentifier("views.sources.address")
                        .listRowBackground(colors.surface)
                    // Stacked at the accessibility sizes, so Add keeps its whole label.
                    (typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
                        : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))) {
                        if model.adding {
                            ProgressView()
                            Text(ai: "Adding the page…")
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        // The accent label straight on the row's surface, a token pair the contrast check covers: the
                        // raised fill read as low contrast on the list row (M12f iPhone, Arabic, full height).
                        InkButton(Text(ai: "Add"), variant: .quiet) { Task { await model.add() } }
                            .disabled(model.adding)
                            .accessibilityIdentifier("views.sources.add")
                    }
                    .listRowBackground(colors.surface)
                } footer: {
                    Text(ai: "Views read every source: handwriting, recordings, pictures, PDFs and saved web pages.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .overlay(alignment: .bottom) {
                if let toast = model.toast {
                    ToastView(toast: toast, actionID: "views.sources.toast.action") {
                        toast.perform?()
                        model.toast = nil
                    }
                    .padding(.bottom, Tokens.Spacing.s4)
                    .transition(.inkSlide(.bottom, Tokens.Motion.toast))
                    .task(id: toast.id) {
                        await InkMotion.toastHold()
                        if model.toast?.id == toast.id { withInkExit(Tokens.Motion.toast) { model.toast = nil } }
                    }
                }
            }
            .navigationTitle(Text(ai: "Sources"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: onClose) { Text(ai: "Done") }
                        .accessibilityIdentifier("views.sources.done")
                        .largeToolbarLabel(Text(ai: "Done"))
                }
            }
        }
        .accessibilityIdentifier("views.sources")
        .task { model.reload() }
        .presentationDetents([.medium, .large])
        .inkThemed()
    }
}
