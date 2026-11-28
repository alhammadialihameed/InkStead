// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// AUD-23 on iPad and iPhone (flow 14, `f14_note_views_*`): the Views panel of a notebook. On iPad it
// sits beside the page as an inspector, so the handwriting stays in sight; on iPhone it is a sheet. Tabs
// are the note's saved views (`viewsOf`); Add view lists the built-in views and the person's own
// (`viewSpecs`); a view is made on this device only (`prepareView`, run, `saveView`). A view whose notes
// changed shows the stale notice with Update. Copy to notes, the Sources list and which page changed
// wait for core calls.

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

    /// "Made on this device · Local model · 2026-11-27".
    static func meta(_ view: AISavedView) -> String {
        AIL10n.format("Made on this device · %@ · %@", engineName(view.engine), view.made)
    }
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
    @ObservationIgnored private var cancel: AICancelToken?
    /// For Listen: the note's title and notebook (set by the editor; the file's name otherwise).
    @ObservationIgnored var noteTitle: String
    @ObservationIgnored var notebookID: String?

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
            return
        }
        let text = library.fileURL(for: view.path).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            ?? (try? library.openNote(view.path).text()) ?? ""
        body = NoteViewText.body(text)
    }

    /// Makes (or updates) a view on this device; the core refuses an external engine for views.
    @MainActor
    func make(_ spec: AIViewSpec) async {
        guard making == nil else { return }
        making = spec.name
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
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var showsNewView = false
    @State private var listen: ListenModel?
    @State private var newName = ""
    @State private var newInstruction = ""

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
                if let view = model.current, model.making == nil {
                    Divider().overlay(colors.outline)
                    Text(verbatim: NoteViewText.meta(view))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .padding(.vertical, Tokens.Spacing.s3)
                        .accessibilityIdentifier("views.meta")
                }
            }
            .background(colors.surface)
            .navigationTitle(Text(ai: "Views"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton { model.stop(); onClose() } label: { Text(ai: "Close") }
                        .accessibilityIdentifier("views.close")
                }
                ToolbarItem(placement: .primaryAction) { addMenu }
                // AUD-26: the view shown, read aloud (f5-m12 "Listen to a note": "Key points · Pendulum lab").
                ToolbarItem(placement: .primaryAction) {
                    InkBarButton {
                        guard let view = model.current, model.making == nil else { return }
                        listen = ListenModel(service: model.service, library: model.library, path: model.path,
                                             title: model.noteTitle, notebookID: model.notebookID,
                                             markdown: model.body, viewName: view.name)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    .disabled(model.current == nil || model.making != nil)
                    .accessibilityLabel(Text(audio: "Listen"))
                    .accessibilityIdentifier("views.listen")
                }
            }
        }
        .accessibilityIdentifier("views.panel")
        .task { model.reload() }
        .sheet(isPresented: $showsNewView) { newViewSheet }
        .sheet(item: $listen) { listen in
            ListenPanel(model: listen) { self.listen = nil }
        }
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(Array(model.views.enumerated()), id: \.element.id) { index, view in
                    InkViewTab(Text(verbatim: view.name), isSelected: view.path == model.current?.path,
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
                // Which page changed needs the core; until then the notes as a whole.
                InkViewStaleNotice(Text(ai: "The notes changed since this view was made."), actionLabel: Text(ai: "Update")) {
                    Task { await model.update(view) }
                }
                .accessibilityIdentifier("views.stale")
            }
            if view.view == "action-items" {
                actionItems
            } else {
                Text(markdown(model.body))
                    .font(.body)
                    .foregroundStyle(colors.onSurface)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("views.body")
            }
        } else {
            Text(ai: "No views yet. Add one to see this note as key points, action items, a Cornell sheet and more. Views are made on this device.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityIdentifier("views.empty")
        }
        if let error = model.errorMessage {
            AIBanner(tone: .danger, text: error)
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

    private var addMenu: some View {
        InkMenuButton {
            ForEach(model.specs) { spec in
                InkMenuItemButton {
                    Task { await model.make(spec) }
                } label: {
                    if model.has(spec) {
                        Label { Text(verbatim: spec.name) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: spec.name)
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
        .presentationDetents([.medium, .large])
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
