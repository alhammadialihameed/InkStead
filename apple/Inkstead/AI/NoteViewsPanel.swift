// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// AUD-23 on iPad and iPhone (flow 14, `f14_note_views_*`): the Views panel of a notebook. On iPad it
// sits beside the page as an inspector, so the handwriting stays in sight; on iPhone it is a sheet. Tabs
// are the note's saved views (`viewsOf`); Add view lists the built-in views and the person's own
// (`viewSpecs`); a view is made on this device only (`prepareView`, run, `saveView`). A view's lines end in
// their source numbers, with the legend under it (`viewSources`); a view whose notes changed says which page
// (`viewChanges`) with Update. Copy to notes puts the view on the page in view as one undo step
// (`copyViewToNote`); Sources lists what the views read and adds a web page (NoteViewSources.swift).

/// What a view file shows. Pure, for the tests.
enum NoteViewText {
    /// The view's Markdown without its front matter (`view`, `made`, `from`, `engine`).
    static func body(_ markdown: String) -> String {
        guard markdown.hasPrefix("---") else { return markdown }
        let lines = markdown.components(separatedBy: "\n")
        guard let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) else { return markdown }
        return lines[(end + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The action items of a view: "- [ ] Bring the stopwatch" and "- [x] …".
    static func actionItems(_ body: String) -> [(text: String, done: Bool)] {
        body.components(separatedBy: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            for (marker, done) in [("- [ ] ", false), ("- [x] ", true), ("- [X] ", true), ("* [ ] ", false), ("* [x] ", true)]
                where line.hasPrefix(marker) {
                return (String(line.dropFirst(marker.count)), done)
            }
            return nil
        }
    }

    /// "Local model" or "System model" for the engine a view names; anything else as it is.
    static func engineName(_ engine: String) -> String {
        let e = engine.lowercased()
        if e.contains("system") || e.contains("foundation") { return AIL10n.tr("System model") }
        if e.isEmpty || e.contains("local") || e.contains("llama") { return AIL10n.tr("Local model") }
        return engine
    }

    /// A view's name as the tab, the menu and the messages show it: a built-in view in the app's language (the core
    /// names its files in English and leaves the tab names to the apps), a person's own view as they named it.
    static func title(view: String, name: String) -> String {
        switch view {
        case "overview": AIL10n.tr("Overview")
        case "key-points": AIL10n.tr("Key points")
        case "action-items": AIL10n.tr("Action items")
        case "cornell": AIL10n.tr("Cornell sheet")
        case "outline": AIL10n.tr("Outline")
        case "timeline": AIL10n.tr("Timeline")
        case "glossary": AIL10n.tr("Glossary")
        case "questions": AIL10n.tr("Questions to review")
        case "mind-map": AIL10n.tr("Mind map")
        case "compare": AIL10n.tr("Compare")
        case "pros-cons": AIL10n.tr("Pros and cons")
        case "study-guide": AIL10n.tr("Study guide")
        default: name
        }
    }

    /// "Made on this device · Local model · 2026-11-27".
    static func meta(_ view: AISavedView) -> String {
        AIL10n.format("Made on this device · %@ · %@", engineName(view.engine), view.made)
    }
}

extension AISavedView {
    /// The name the tab shows (`NoteViewText.title`).
    var shownName: String { NoteViewText.title(view: view, name: name) }
}

extension AIViewSpec {
    /// The name the Add view menu and "Making … on this device" show (`NoteViewText.title`).
    var shownName: String { NoteViewText.title(view: view, name: name) }
}

/// The views of one note, and making them.
@Observable
final class NoteViewsModel {
    let service: AIService
    let library: LibraryBackend
    let path: String
    var views: [AISavedView] = []
    var selected: String?
    var body = ""
    /// The view being made, by its name.
    var making: String?
    var errorMessage: String?
    /// Items checked in this panel; the check lives in the view only, never in the note.
    var checked: Set<String> = []
    /// The open view's file as it is, for its lines as the core counts them.
    var text = ""
    /// The open view's source numbers and legend.
    var sources = AIViewSourcesInfo()
    /// The pages added, changed or removed since the open view was made.
    var changes: [AIViewChange] = []
    var copying = false
    var toast: EditorToast?
    /// The Copy to notes toast, which goes at the next edit.
    @ObservationIgnored private var copyToastID: UUID?
    @ObservationIgnored private var cancel: AICancelToken?
    /// For Listen: the note's title and notebook (set by the editor; the file's name otherwise).
    @ObservationIgnored var noteTitle: String
    @ObservationIgnored var notebookID: String?

    // What the editor around the panel does (NotebookEditorView); without an editor, nothing.
    /// The page in view, for Copy to notes.
    @ObservationIgnored var currentPageID: () -> String? = { nil }
    /// "page 2" in the toast: a page's number from its id.
    @ObservationIgnored var pageNumber: (String) -> Int? = { _ in nil }
    /// A source number, a legend row or a Sources row was tapped: the file, and the page in it.
    @ObservationIgnored var onOpenSource: (String, String?) -> Void = { _, _ in }
    /// The view went on a page: redraw it, or go to the new page.
    @ObservationIgnored var onCopied: (AIViewCopy) -> Void = { _ in }
    /// Undo in the toast: the page's own undo, the one step the core added.
    @ObservationIgnored var onUndoCopy: (AIViewCopy) -> Void = { _ in }
    /// A Markdown note: the core appended the view as a callout (one undo step in the note); the editor takes the text.
    @ObservationIgnored var onNoteCopied: () -> Void = {}
    /// Undo in the toast on a Markdown note: the note's own undo.
    @ObservationIgnored var onUndoNoteCopy: () -> Void = {}
    /// LRN-16: opens the editor's own Make cards on the view shown; nil where the editor has no Study to go to.
    @ObservationIgnored var onMakeCards: ((AISavedView) -> Void)?
    /// "Make cards from this view" in More: with somewhere to open it, AI and its card switch on, a view shown and not
    /// being made.
    var canMakeCards: Bool {
        guard onMakeCards != nil, current != nil, making == nil else { return false }
        let state = service.aiState
        return state.enabled && (state.features[.generateCards] ?? true)
    }

    init(service: AIService, library: LibraryBackend, path: String) {
        self.service = service
        self.library = library
        self.path = path
        noteTitle = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    var specs: [AIViewSpec] { service.viewSpecs() }
    var current: AISavedView? { views.first { $0.path == selected } ?? views.first }

    func has(_ spec: AIViewSpec) -> Bool { views.contains { $0.name == spec.name } }

    @MainActor
    func reload() {
        views = (try? service.viewsOf(path)) ?? []
        if selected == nil || !views.contains(where: { $0.path == selected }) { selected = views.first?.path }
        loadBody()
    }

    @MainActor
    func select(_ view: AISavedView) {
        selected = view.path
        loadBody()
    }

    @MainActor
    private func loadBody() {
        guard let view = current else {
            body = ""
            text = ""
            sources = AIViewSourcesInfo()
            changes = []
            return
        }
        let text = library.fileURL(for: view.path).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            ?? (try? library.openNote(view.path).text()) ?? ""
        self.text = text
        body = NoteViewText.body(text)
        sources = (try? service.viewSources(view.path)) ?? AIViewSourcesInfo()
        changes = view.outOfDate ? ((try? service.viewChanges(view.path)) ?? []) : []
    }

    /// The open view's lines without their links, each with its numbers.
    var lines: [NoteViewSourceText.Line] { NoteViewSourceText.shown(text, refs: sources.lines) }

    /// A number the open view cites: its legend entry.
    func legend(_ n: UInt32) -> AIViewLegendEntry? { sources.legend.first { $0.n == n } }

    /// The person edited after Copy to notes: Undo would no longer take back exactly the copy, so its toast goes.
    func copyEdited() {
        if let id = copyToastID, toast?.id == id { toast = nil }
        copyToastID = nil
    }

    /// Copy to notes: the view on the page in view, below what is there (on a new page after it when there is no
    /// room), as one undo step; then "Key points copied to page 2." with Undo.
    @MainActor
    func copyToNotes() async {
        guard let view = current, !copying, making == nil else { return }
        copying = true
        errorMessage = nil
        let service = service, path = path, page = currentPageID()
        do {
            let copy = try await AIWork.run {
                try service.copyViewToNote(viewPath: view.path, targetPath: path, pageId: page, part: nil)
            }
            copying = false
            guard let copy else {
                // A Markdown note: appended at its end.
                onNoteCopied()
                let undo = onUndoNoteCopy
                let shown = EditorToast(message: AIL10n.format("%@ copied to the note.", view.shownName),
                                        actionTitle: AIL10n.tr("Undo")) { undo() }
                copyToastID = shown.id
                toast = shown
                return
            }
            onCopied(copy)
            let number = pageNumber(copy.pageId) ?? 1
            let undo = onUndoCopy
            let shown = EditorToast(message: AIL10n.format("%@ copied to page %lld.", view.shownName, number),
                                    actionTitle: AIL10n.tr("Undo")) { undo(copy) }
            copyToastID = shown.id
            toast = shown
        } catch {
            copying = false
            errorMessage = AIWork.message(error)
        }
    }

    /// Makes (or updates) a view on this device; the core refuses an external engine for views.
    @MainActor
    func make(_ spec: AIViewSpec) async {
        guard making == nil else { return }
        making = spec.shownName
        errorMessage = nil
        let service = service, path = path
        let token = service.newCancel()
        cancel = token
        do {
            let saved = try await AIWork.run { () -> String in
                let plan = try service.prepareView(path: path, spec: spec)
                _ = try service.run(plan, decision: .send, cancel: token, onText: { _ in }, onPhase: { _, _ in })
                return try service.saveView(plan)
            }
            making = nil
            reload()
            selected = saved
            loadBody()
        } catch {
            making = nil
            errorMessage = AIWork.message(error)
        }
    }

    /// Update on a stale view: the same view made again from the note as it is now.
    @MainActor
    func update(_ view: AISavedView) async {
        let spec = specs.first { $0.view == view.view && ($0.isCustom ? $0.name == view.name : true) }
            ?? AIViewSpec(view: view.view, name: view.name)
        await make(spec)
    }

    @MainActor
    func saveCustom(name: String, instruction: String) async {
        do {
            let spec = try service.saveCustomView(name: name, instruction: instruction)
            await make(spec)
        } catch {
            errorMessage = AIWork.message(error)
        }
    }

    func stop() {
        cancel?.cancel()
    }
}

/// The panel: tabs, the view, the stale notice, the footer, and Add view.
struct NoteViewsPanel: View {
    @Bindable var model: NoteViewsModel
    var hasEditor = true
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var showsNewView = false
    @State private var listen: ListenModel?
    @State private var sourcesModel: NoteSourcesModel?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var newName = ""
    @State private var newInstruction = ""

    /// The Lumen look (`LumenFlags.ai`): the grouped background and the view on its card with the AI mark and where
    /// it was made. What a view is made from and where stays as it is.
    private var lumen: Bool { LumenFlags.shared.ai }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                tabs
                Divider().overlay(colors.outline)
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        content
                    }
                    .padding(Tokens.Spacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let view = model.current, model.making == nil, !lumen || !model.sources.legend.isEmpty {
                    Divider().overlay(colors.outline)
                    if !model.sources.legend.isEmpty { legend }
                    // Lumen: where it was made is on the view's card, beside the AI mark.
                    if !lumen { meta(view) }
                }
            }
            .background(lumen ? colors.surfaceGrouped : colors.surface)
            .overlay(alignment: .bottom) { toastHost }
            .navigationTitle(Text(ai: "Views"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { model.stop(); onClose() } label: { Text(ai: "Close") }
                        .accessibilityIdentifier("views.close")
                        .largeToolbarLabel(Text(ai: "Close"))
                }
                ToolbarItem(placement: .primaryAction) { addMenu }
                // AUD-26: the view shown, read aloud (f5-m12 "Listen to a note": "Key points · Pendulum lab").
                ToolbarItem(placement: .primaryAction) {
                    InkBarButton {
                        guard let view = model.current, model.making == nil else { return }
                        listen = ListenModel(service: model.service, library: model.library, path: model.path,
                                             title: model.noteTitle, notebookID: model.notebookID,
                                             markdown: model.body, viewName: view.shownName)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    .disabled(model.current == nil || model.making != nil)
                    .accessibilityLabel(Text(audio: "Listen"))
                    .accessibilityIdentifier("views.listen")
                }
                // LRN-16: More › Make cards from this view (as HarmonyOS and Android have it).
                if model.canMakeCards {
                    ToolbarItem(placement: .primaryAction) { moreMenu }
                }
                ToolbarItem(placement: .primaryAction) {
                    InkBarButton {
                        sourcesModel = NoteSourcesModel(service: model.service, library: model.library, path: model.path)
                    } label: {
                        Image(systemName: "books.vertical")
                    }
                    .accessibilityLabel(Text(ai: "Sources"))
                    .accessibilityIdentifier("views.sourcesButton")
                }
            }
        }
        .accessibilityIdentifier("views.panel")
        .task { model.reload() }
        .sheet(isPresented: $showsNewView) { newViewSheet }
        .sheet(item: $listen) { listen in
            ListenPanel(model: listen) { self.listen = nil }
        }
        .sheet(item: $sourcesModel, onDismiss: { model.reload() }) { sources in
            NoteSourcesSheet(model: sources, onOpen: { path, page in
                sourcesModel = nil
                model.onOpenSource(path, page)
            }, onClose: { sourcesModel = nil })
        }
    }

    private func meta(_ view: AISavedView) -> some View {
        Text(verbatim: NoteViewText.meta(view))
            .font(.footnote)
            .foregroundStyle(colors.onSurfaceMuted)
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s3)
            .accessibilityIdentifier("views.meta")
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(Array(model.views.enumerated()), id: \.element.id) { index, view in
                    InkViewTab(Text(verbatim: view.shownName), isSelected: view.path == model.current?.path,
                               position: Text(verbatim: AIL10n.format("%lld of %lld", index + 1, model.views.count))) {
                        model.select(view)
                    }
                    .accessibilityIdentifier("views.tab.\(view.view)")
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s1)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var content: some View {
        if let making = model.making {
            HStack(spacing: Tokens.Spacing.s3) {
                ProgressView()
                Text(verbatim: AIL10n.format("Making %@ on this device…", making))
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)
                InkButton(Text(ai: "Stop"), variant: .secondary, action: model.stop)
                    .accessibilityIdentifier("views.stop")
            }
        } else if let view = model.current {
            if view.outOfDate {
                // Which page changed; the notes as a whole for older views and Markdown notes.
                let line = NoteViewSourceText.staleLine(model.changes, short: sizeClass == .compact)
                    ?? AIL10n.tr("The notes changed since this view was made.")
                InkViewStaleNotice(Text(verbatim: line), actionLabel: Text(ai: "Update")) {
                    Task { await model.update(view) }
                }
                .accessibilityIdentifier("views.stale")
            }
            if lumen {
                LumenAIMadeCard(caption: NoteViewText.meta(view)) {
                    if view.view == "action-items" { actionItems } else { viewLines }
                }
            } else if view.view == "action-items" {
                actionItems
            } else {
                viewLines
            }
            if hasEditor {
                InkButton(Text(ai: "Copy to notes"), variant: .secondary) { Task { await model.copyToNotes() } }
                    .disabled(model.copying)
                    .accessibilityHint(Text(ai: "Puts this view on the page as a callout. Undo takes it off."))
                    .accessibilityIdentifier("views.copy")
            }
        } else {
            Text(ai: "No views yet. Add one to see this note as key points, action items, a Cornell sheet and more. Views are made on this device.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                // Whole at the largest text: it wraps, and the scroll view gives it the height (M12h).
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("views.empty")
        }
        if let error = model.errorMessage {
            AIBanner(tone: .danger, text: error)
        }
    }

    /// The view's lines, each ending in its source numbers ("Source" on its tint); a number opens the spot.
    private var viewLines: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            ForEach(Array(model.lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(markdown(line.text))
                        .font(.body)
                        .foregroundStyle(colors.onSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(line.refs, id: \.self) { n in sourceNumber(n) }
                }
            }
        }
        .textSelection(.enabled)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("views.body")
    }

    private func sourceNumber(_ n: UInt32) -> some View {
        let entry = model.legend(n)
        let label = entry.map { AIL10n.format("Source %lld, %@", Int(n), $0.title) } ?? AIL10n.format("Source %lld", Int(n))
        return InkSourceNumber(Int(n), label: Text(verbatim: label), place: .view) {
            if let entry { model.onOpenSource(entry.path, entry.pageId) }
        }
        .accessibilityIdentifier("views.ref.\(n)")
    }

    /// The legend under the view: "1 · Pendulum lab, p. 2"; a row opens the spot.
    private var legend: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(model.sources.legend) { entry in
                InkTapArea { model.onOpenSource(entry.path, entry.pageId) } label: {
                    Text(verbatim: NoteViewSourceText.legendLine(entry))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(.isLink)
                .accessibilityIdentifier("views.legend.\(entry.n)")
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("views.legend")
    }

    @ViewBuilder
    private var toastHost: some View {
        if let toast = model.toast {
            ToastView(toast: toast, actionID: "views.toast.action") {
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

    private var actionItems: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(NoteViewText.actionItems(model.body).enumerated()), id: \.offset) { _, item in
                let done = item.done || model.checked.contains(item.text)
                InkViewActionItem(Text(verbatim: item.text), isDone: done,
                                  state: Text(ai: done ? "Done" : "Not done")) {
                    if model.checked.contains(item.text) { model.checked.remove(item.text) } else { model.checked.insert(item.text) }
                }
            }
        }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }

    private var moreMenu: some View {
        InkMenuButton {
            InkMenuItemButton(Text(s: "Make cards from this view"), systemImage: "rectangle.on.rectangle.angled") {
                guard let view = model.current, model.making == nil else { return }
                model.onMakeCards?(view)
            }
            .accessibilityIdentifier("views.cardsFromView")
        } label: {
            InkIconView(icon: .more, size: 20)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(ai: "More"))
        .accessibilityIdentifier("views.more")
    }

    private var addMenu: some View {
        InkMenuButton {
            ForEach(model.specs) { spec in
                InkMenuItemButton {
                    Task { await model.make(spec) }
                } label: {
                    if model.has(spec) {
                        Label { Text(verbatim: spec.shownName) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: spec.shownName)
                    }
                }
                .disabled(model.making != nil)
            }
            Divider()
            InkMenuItemButton {
                showsNewView = true
            } label: {
                Label { Text(ai: "New view…") } icon: { Image(systemName: "plus") }
            }
        } label: {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(ai: "Add view"))
        .accessibilityIdentifier("views.add")
    }

    private var newViewSheet: some View {
        NavigationStack {
            Form {
                InkTextField(Text(ai: "Name"), text: $newName)
                    .accessibilityIdentifier("views.new.name")
                InkTextField(Text(ai: "What should this view show?"), text: $newInstruction, kind: .multiline)
                    .accessibilityIdentifier("views.new.instruction")
                Text(ai: "Saved in your library as a small template, so it works on every device and in every note.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .navigationTitle(Text(ai: "New view"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { showsNewView = false } label: { Text(ai: "Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton {
                        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let instruction = newInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
                        showsNewView = false
                        newName = ""
                        newInstruction = ""
                        Task { await model.saveCustom(name: name, instruction: instruction) }
                    } label: {
                        Text(ai: "Save view")
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || newInstruction.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("views.new.save")
                }
            }
        }
        .inkSheetDetents()
        .inkThemed()
    }
}

extension FoldLayout {
    /// A14-2: on the open Duo the Views panel fills one half and the page the other, so it never crosses the
    /// hinge, on the half away from the writing hand, as the tool tray: leading for a right-handed writer (the
    /// default), trailing for a left-handed one (Settings › Pen and handwriting › Writing hand).
    static func viewsPanelHalf(hand: WritingHand?) -> HorizontalAlignment {
        hand == .left ? .trailing : .leading
    }

    /// The panel's width on the open Duo: the half up to the hinge; nil without a fold.
    static func viewsPanelWidth(fold: CGFloat?) -> CGFloat? {
        halfWidth(fold: fold, margin: 0)
    }
}
