// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// todo.txt (LRN-13) and calendar.txt (LRN-14): plain text files with their
// own screens. Both have a text view with highlighting from the core and a
// structured view; every change goes through the core so the file stays in
// the format other tools read.

// MARK: - Text editing

/// An open plain text file with a delayed save.
@MainActor
@Observable
final class TextFileModel {
    let library: LibraryBackend
    let path: String
    private(set) var text = ""
    var errorMessage: String?
    @ObservationIgnored private var note: NoteBackend?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(library: LibraryBackend, path: String) {
        self.library = library
        self.path = path
        reload()
    }

    func reload() {
        do {
            let opened = try KnowledgeText.open(library, path: path)
            note = opened
            // A change the core made on the file (add, complete, archive)
            // reaches the open copy as queued edits; apply them first.
            _ = opened.takeRemoteEdits()
            text = opened.text()
        } catch {
            errorMessage = error.userMessage
        }
    }

    func edited(range: NSRange, replacement: String, newText: String) {
        guard let note else { return }
        do {
            try note.replace(start: range.location, length: range.length, with: replacement)
            text = newText
            saveTask?.cancel()
            saveTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.save()
            }
        } catch {
            errorMessage = error.userMessage
        }
    }

    func save() {
        saveTask?.cancel()
        try? note?.save()
    }

    /// Runs a core change on the file, then shows its new text.
    func change(_ body: (KnowledgeBackend) throws -> Void) {
        save()
        guard let knowledge = library.knowledge else { return }
        do {
            try body(knowledge)
            reload()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

/// The text of a todo.txt or calendar.txt file, monospaced and highlighted.
struct HighlightedTextEditor: UIViewRepresentable {
    let model: TextFileModel
    let spans: (String) -> [TextLineSpan]
    let colors: Tokens.Color

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: true)
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 120, right: 16)
        view.text = model.text
        view.accessibilityIdentifier = "textfile.text"
        view.followAIWritingTools()
        // The file formats are left to right, whatever the app language (UI-08).
        view.semanticContentAttribute = .forceLeftToRight
        context.coordinator.style(view, spans: spans, colors: colors)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        if view.text != model.text, !context.coordinator.isEditing {
            view.text = model.text
        }
        context.coordinator.style(view, spans: spans, colors: colors)
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        let model: TextFileModel
        var isEditing = false
        private var pending: (NSRange, String)?
        private var styleFor: ((String) -> [TextLineSpan])?
        private var colors: Tokens.Color?

        init(model: TextFileModel) { self.model = model }

        func textViewDidBeginEditing(_ textView: UITextView) { isEditing = true }
        func textViewDidEndEditing(_ textView: UITextView) { isEditing = false; model.save() }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            pending = (range, text)
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            if let edit = pending {
                model.edited(range: edit.0, replacement: edit.1, newText: textView.text)
            }
            pending = nil
            if let styleFor, let colors { style(textView, spans: styleFor, colors: colors) }
        }

        func style(_ view: UITextView, spans: @escaping (String) -> [TextLineSpan], colors: Tokens.Color) {
            styleFor = spans
            self.colors = colors
            let storage = view.textStorage
            let whole = NSRange(location: 0, length: storage.length)
            let selection = view.selectedRange
            storage.beginEditing()
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = Tokens.LineHeight.code
            style.baseWritingDirection = .leftToRight
            storage.setAttributes([
                .font: UIFont.monospacedSystemFont(ofSize: Tokens.TypeSize.code, weight: .regular),
                .foregroundColor: UIColor(colors.onSurface),
                .paragraphStyle: style,
            ], range: whole)
            for span in spans(storage.string) {
                let range = NSIntersectionRange(span.range, whole)
                guard range.length > 0 else { continue }
                storage.addAttributes(TextSpanStyle.attributes(span, colors: colors), range: range)
            }
            storage.endEditing()
            view.selectedRange = selection
        }
    }
}

/// Colors for the core's todo.txt and calendar.txt span kinds.
enum TextSpanStyle {
    static func attributes(_ span: TextLineSpan, colors: Tokens.Color) -> [NSAttributedString.Key: Any] {
        let accent = UIColor(colors.accent), muted = UIColor(colors.onSurfaceMuted), danger = UIColor(colors.danger)
        switch span.kind {
        case "priority":
            let palette = [danger, UIColor(colors.warning), accent]
            return [.foregroundColor: span.level < palette.count ? palette[span.level] : muted,
                    .font: UIFont.monospacedSystemFont(ofSize: Tokens.TypeSize.code, weight: .bold)]
        case "project", "tag", "time", "due": return [.foregroundColor: accent]
        case "context": return [.foregroundColor: UIColor(Tokens.Ink.inkPurple)]
        case "overdue": return [.foregroundColor: danger]
        case "done": return [.foregroundColor: muted, .strikethroughStyle: NSUnderlineStyle.single.rawValue]
        case "today": return [.backgroundColor: UIColor(colors.accentContainer)]
        case "keyvalue", "date", "place", "weekend", "past", "week": return [.foregroundColor: muted]
        default: return [:]
        }
    }
}

// MARK: - todo.txt

/// One line of todo.txt, read for the list view. The core keeps the file;
/// this only reads what a row shows.
struct TodoLine: Identifiable, Hashable {
    var line: Int
    var raw: String
    var done: Bool
    var priority: Character?
    var text: String
    var due: String?
    var threshold: String?
    /// A date in the line isn't a day (month 13, "due:soon"): the list shows the line as it is, with a warning
    /// (flow 9 `todotxt-error`). Nothing in the file is changed.
    var unreadable = false
    /// The line's +projects, in order.
    var projects: [String] = []

    var id: Int { line }

    init?(line: Int, raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        self.line = line
        self.raw = raw
        var words = trimmed.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        done = words.first == "x"
        if done { words.removeFirst() }
        if let first = words.first, first.count == 3, first.hasPrefix("("), first.hasSuffix(")") {
            priority = first.dropFirst().first
            words.removeFirst()
        }
        // Completion and creation dates.
        while let first = words.first, first.count == 10, DayString.date(first) != nil {
            if !Self.isDay(first) { unreadable = true }
            words.removeFirst()
        }
        var kept: [String] = []
        for word in words {
            if word.hasPrefix("due:") {
                due = String(word.dropFirst(4))
                if !Self.isDay(due ?? "") { unreadable = true }
                continue
            }
            if word.hasPrefix("t:") {
                threshold = String(word.dropFirst(2))
                if !Self.isDay(threshold ?? "") { unreadable = true }
                continue
            }
            if word.hasPrefix("pri:") { continue }
            if word.count > 1, word.hasPrefix("+") { projects.append(word) }
            kept.append(word)
        }
        text = kept.joined(separator: " ")
    }

    /// `YYYY-MM-DD` of a day that exists: the calendar would turn month 13 into January of the next year.
    static func isDay(_ text: String) -> Bool {
        guard text.count == 10, let date = DayString.date(text) else { return false }
        return DayString.make(date) == text
    }

    static func parse(_ text: String) -> [TodoLine] {
        text.components(separatedBy: "\n").enumerated().compactMap { TodoLine(line: $0.offset, raw: $0.element) }
    }

    /// Every +project in the file, sorted, once each.
    static func projects(in text: String) -> [String] {
        Array(Set(parse(text).flatMap(\.projects))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

struct TodoTxtScreen: View {
    let library: LibraryBackend
    let path: String

    /// How the list groups its tasks (flow 9, todo.txt More: Group by).
    enum Grouping: String, CaseIterable, Identifiable {
        case none, project, due
        var id: String { rawValue }
    }

    /// How each group is ordered (Sort by): priority first, or as the lines are in the file.
    enum Order: String, CaseIterable, Identifiable {
        case priority, file
        var id: String { rawValue }
    }

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: TextFileModel?
    @State private var asText = KnowledgeSettings.shared.todoDefaultView == "text"
    @State private var newText = ""
    @State private var showsDone = false
    /// Kept on this device, like the view choice of a Finder window.
    @AppStorage("knowledge.todo.groupBy") private var grouping: Grouping = .none
    @AppStorage("knowledge.todo.sortBy") private var order: Order = .priority
    /// A project shown alone ("+chem only"); empty for every task.
    @AppStorage("knowledge.todo.project") private var onlyProject = ""
    /// Nil until the file has been looked for; false shows "No todo.txt … yet".
    @State private var exists: Bool?
    @State private var picking: TextFilePicker.Mode?
    /// Show in todo.txt: the line the list opened at, marked for a moment.
    @State private var focused: Int?

    var body: some View {
        VStack(spacing: 0) {
            if exists == false {
                TodoTxtCreateView(path: path, onCreate: create, onOtherFolder: { picking = .folder })
            } else {
                header
                Divider()
                if let model {
                    if asText {
                        HighlightedTextEditor(model: model, spans: { KnowledgeCore.todoSpans($0, today: DayString.today) }, colors: colors)
                    } else {
                        list(model)
                    }
                }
            }
        }
        .background(colors.surface)
        .task(id: path) {
            exists = library.isStub || (try? library.item(path)) != nil
            guard exists == true else { return }
            if model == nil || model?.path != path { model = TextFileModel(library: library, path: path) }
            if let line = TodoTxtFocus.take() {
                asText = false
                if TodoLine.parse(model?.text ?? "").first(where: { $0.line == line })?.done == true { showsDone = true }
                focused = line
            }
        }
        .onDisappear { model?.save() }
        .sheet(item: $picking) { mode in
            TextFilePicker(library: library, mode: mode, current: path) { chosen in
                picking = nil
                switch mode {
                case .folder: createIn(folder: chosen)
                case .todoFile: KnowledgeSettings.shared.set("todo.path", chosen)
                }
            }
            .inkThemed()
        }
    }

    private var header: some View {
        // At the accessibility sizes the file name gets the row; the view choice and More go under it (UI-21 item 2).
        textFileHeaderLayout(typeSize).callAsFunction {
            Text(verbatim: LibraryPath.lastComponent(path))
                .font(.reading(.title, weight: .semibold))
                .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
            if !typeSize.isAccessibilitySize { Spacer() }
            InkSegmentedControl(Text(k: "View"), selection: $asText, segments: [
                InkSegment(false, Text(k: "List")), InkSegment(true, Text(k: "Text")),
            ])
            .fixedSize()
            InkMenuButton {
                // Flow 9, todo.txt More (9:todotxt-list, 9:todotxt-filter): Group by, Sort by, a project only, Show
                // done, Move done tasks, Change file….
                InkPicker(selection: $grouping, kind: .inline) {
                    Text(k: "None").tag(Grouping.none)
                    Text(tasks: "Project").tag(Grouping.project)
                    Text(tasks: "Due date").tag(Grouping.due)
                } label: { Text(tasks: "Group by") }
                InkPicker(selection: $order, kind: .inline) {
                    Text(k: "Priority").tag(Order.priority)
                    Text(tasks: "File order").tag(Order.file)
                } label: { Text(tasks: "Sort by") }
                let projects = TodoLine.projects(in: model?.text ?? "")
                if !projects.isEmpty || !onlyProject.isEmpty {
                    InkPicker(selection: $onlyProject, kind: .inline) {
                        Text(tasks: "All tasks").tag("")
                        ForEach(projects, id: \.self) { project in
                            Text(tasks: "\(project) only").tag(project)
                        }
                    } label: { Text(tasks: "Saved filters") }
                }
                Divider()
                InkToggle(isOn: $showsDone, kind: .menuItem) { Text(k: "Show done") }
                InkMenuItemButton {
                    model?.change { _ = try $0.todoArchive(path, donePath: KnowledgeSettings.shared.donePath) }
                } label: { KLabel("Move done tasks to done.txt", systemImage: "archivebox") }
                InkMenuItemButton { picking = .todoFile } label: { TLabel("Change file…", systemImage: "doc.badge.gearshape") }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
            .accessibilityLabel(Text(k: "More"))
            .accessibilityIdentifier("todo.more")
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
    }

    @ViewBuilder
    private func list(_ model: TextFileModel) -> some View {
        let today = DayString.today
        let lines = TodoLine.parse(model.text).filter { line in
            (showsDone || !line.done)
                && !(KnowledgeSettings.shared.todoHideFuture && (line.threshold.map { $0 > today } ?? false))
                && (onlyProject.isEmpty || line.projects.contains(onlyProject))
        }
        let open = sorted(lines.filter { !$0.done })
        let done = sorted(lines.filter(\.done))
        // Flow 9 `todotxt-error`: a line whose date isn't a day is said once, above the list, and shown as it is.
        let unreadable = TodoLine.parse(model.text).filter(\.unreadable)
        ScrollViewReader { proxy in
            List {
                Section {
                    HStack {
                        InkTextField(Text(k: "Add task"), text: $newText,
                                     prompt: Text(k: "Add a task, like “(A) Call Sam +work due:2026-11-02”"), leftToRight: true)
                            .onSubmit(add)
                        InkIconButton(Text(k: "Add task"), systemImage: "plus.circle.fill", action: add)
                            .disabled(newText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if let first = unreadable.first {
                    Section {
                        InkBanner(
                            .danger,
                            title: STL.resource(unreadable.count == 1
                                ? STL.tr("Line \(first.line + 1) can't be read as a task.")
                                : STL.tr("\(unreadable.count) lines can't be read as tasks.")),
                            message: STL.resource(STL.tr("They are kept as they are; nothing in the file was changed. Fix the date, or leave it: the line stays plain text and doesn't show in Tasks.")),
                            kindWord: STL.resource(STL.tr("Error"))
                        )
                        .listRowInsets(EdgeInsets())
                        .accessibilityIdentifier("todo.unreadable")
                    }
                }
                ForEach(groups(open, today: today), id: \.title) { group in
                    Section {
                        ForEach(group.lines) { line in
                            if line.unreadable { unreadableRow(line) } else { row(line, model: model, today: today) }
                        }
                    } header: {
                        if grouping != .none { Text(verbatim: group.title) }
                    }
                }
                if !done.isEmpty {
                    Section {
                        ForEach(done) { row($0, model: model, today: today) }
                    } header: {
                        Text(tasks: "Done \(done.count)")
                    }
                }
            }
            .listStyle(.plain)
            .onAppear {
                guard let line = focused else { return }
                proxy.scrollTo(line, anchor: .center)
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    withInkAnimation(Tokens.Motion.crossfade) { focused = nil }
                }
            }
        }
        .inkAlert(
            Text(k: "Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(verbatim: model.errorMessage ?? ""),
            actions: [InkAlertAction(Text(k: "OK"), role: .cancel)]
        )
    }

    /// One task line: its box, priority, words and due date.
    private func row(_ line: TodoLine, model: TextFileModel, today: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            // The design system's Checkbox (InkDesign); a done line stays done here, so its box is dimmed.
            InkCheckbox(
                isOn: Binding(get: { line.done }, set: { _ in model.change { try $0.todoComplete(path, line: line.line) } }),
                label: Text(k: "Mark as done")
            )
            .disabled(line.done)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            if let priority = line.priority {
                Text(verbatim: "(\(priority))").font(.system(.body, design: .monospaced).weight(.bold))
                    .foregroundStyle(priority == "A" ? colors.danger : colors.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: line.text)
                    .strikethrough(line.done)
                    .foregroundStyle(line.done ? colors.onSurfaceMuted : colors.onSurface)
                // Where it is in the file (9:todotxt-list): the line a text editor shows.
                Text(tasks: "line \(line.line + 1)")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer(minLength: 0)
            if let due = line.due {
                Text(verbatim: TaskDates.display(due))
                    .font(.footnote)
                    .foregroundStyle(!line.done && due < today ? colors.danger : colors.onSurfaceMuted)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .listRowBackground(focused == line.line ? colors.accentContainer : nil)
        .id(line.line)
    }

    private func sorted(_ lines: [TodoLine]) -> [TodoLine] {
        switch order {
        case .file: lines.sorted { $0.line < $1.line }
        case .priority: lines.sorted { ($0.priority ?? "~", $0.line) < ($1.priority ?? "~", $1.line) }
        }
    }

    private struct TodoGroup { let title: String; let lines: [TodoLine] }

    /// The open tasks in groups: one untitled group, a group per project (tasks without one last), or by due date.
    private func groups(_ lines: [TodoLine], today: String) -> [TodoGroup] {
        switch grouping {
        case .none:
            return [TodoGroup(title: "", lines: lines)]
        case .project:
            let projects = TodoLine.projects(in: lines.map(\.raw).joined(separator: "\n"))
            var result = projects.map { project in TodoGroup(title: project, lines: lines.filter { $0.projects.first == project }) }
            let none = lines.filter { $0.projects.isEmpty }
            if !none.isEmpty { result.append(TodoGroup(title: TL.tr("No project"), lines: none)) }
            return result.filter { !$0.lines.isEmpty }
        case .due:
            let dated = Dictionary(grouping: lines.filter { $0.due != nil }) { $0.due ?? "" }
            var result = dated.keys.sorted().map { day in
                TodoGroup(title: day < today ? KL.tr("Overdue") : TaskDates.display(day), lines: dated[day] ?? [])
            }
            // Overdue days share one group.
            let overdue = result.filter { $0.title == KL.tr("Overdue") }.flatMap(\.lines)
            result.removeAll { $0.title == KL.tr("Overdue") }
            if !overdue.isEmpty { result.insert(TodoGroup(title: KL.tr("Overdue"), lines: overdue), at: 0) }
            let none = lines.filter { $0.due == nil }
            if !none.isEmpty { result.append(TodoGroup(title: KL.tr("No date"), lines: none)) }
            return result
        }
    }

    private func add() {
        let text = newText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, let model else { return }
        let line = KnowledgeSettings.shared.todoCreationDate && !text.hasPrefix("(") ? DayString.today + " " + text : text
        model.change { try $0.todoAdd(path, text: line) }
        newText = ""
    }

    /// Create todo.txt (9:todotxt-create): an empty file where the setting points.
    private func create() {
        do {
            try TodoTxtFile.create(path, in: library)
            exists = true
            model = TextFileModel(library: library, path: path)
        } catch {
            model?.errorMessage = error.userMessage
        }
    }

    /// Use another folder: todo.txt there, made if it isn't, and the setting follows it.
    private func createIn(folder: String) {
        let target = folder.isEmpty ? "todo.txt" : folder + "/todo.txt"
        if (try? library.item(target)) == nil { try? TodoTxtFile.create(target, in: library) }
        KnowledgeSettings.shared.set("todo.path", target)
    }
}

/// "No todo.txt in Semester 2 yet" (flow 9, 9:todotxt-create): what the file is, and two ways on.
struct TodoTxtCreateView: View {
    let path: String
    let onCreate: () -> Void
    let onOtherFolder: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s4) {
                Image(systemName: "doc.plaintext")
                    .font(.largeTitle)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                let folder = LibraryPath.parent(path)
                Group {
                    if folder.isEmpty {
                        Text(tasks: "No todo.txt in your library yet")
                    } else {
                        Text(tasks: "No todo.txt in \(LibraryPath.lastComponent(folder)) yet")
                    }
                }
                .font(.title3.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                Text(tasks: "todo.txt is a plain text file with one task per line. It works with every other todo.txt app. Tasks in your notes still show in Tasks.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Spacing.s3) { buttons }
                    VStack(spacing: Tokens.Spacing.s3) { buttons }
                }
            }
            .frame(maxWidth: 440)
            .padding(Tokens.Spacing.s8)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        InkButton(variant: .secondary, action: onOtherFolder) { Text(tasks: "Use another folder") }
            .accessibilityIdentifier("todo.otherFolder")
        InkButton(variant: .primary, action: onCreate) { Text(tasks: "Create todo.txt") }
            .accessibilityIdentifier("todo.create")
    }
}

enum TodoTxtFile {
    /// An empty text file at `path`, through the library's own import so the index and sync see it.
    static func create(_ path: String, in library: LibraryBackend) throws {
        let name = LibraryPath.lastComponent(path)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(name)
        try Data().write(to: file)
        _ = try library.importFile(at: file.path(percentEncoded: false), into: LibraryPath.parent(path))
    }
}

/// A folder for todo.txt (Use another folder) or another todo.txt file (Change file…), from the whole library.
struct TextFilePicker: View {
    enum Mode: String, Identifiable {
        case folder, todoFile
        var id: String { rawValue }
    }

    let library: LibraryBackend
    let mode: Mode
    let current: String
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var choices: [Choice] = []

    private struct Choice: Identifiable {
        let path: String
        let depth: Int
        var id: String { path }
    }

    var body: some View {
        NavigationStack {
            List {
                if mode == .todoFile, choices.isEmpty {
                    Text(tasks: "No other .txt files in this library.").foregroundStyle(colors.onSurfaceMuted)
                }
                ForEach(choices) { choice in
                    InkTapArea(inList: true) { onPick(choice.path) } label: {
                        HStack(spacing: Tokens.Spacing.s3) {
                            Image(systemName: mode == .folder ? (choice.path.isEmpty ? "book.closed" : "folder") : "doc.plaintext")
                                .foregroundStyle(colors.accent)
                            if mode == .folder {
                                if choice.path.isEmpty {
                                    Text("All notes")
                                } else {
                                    Text(verbatim: LibraryPath.lastComponent(choice.path))
                                }
                            } else {
                                Text(verbatim: choice.path).environment(\.layoutDirection, .leftToRight)
                            }
                            Spacer(minLength: 0)
                            if choice.path == current || (mode == .folder && choice.path == LibraryPath.parent(current)) {
                                Image(systemName: "checkmark").foregroundStyle(colors.accent)
                                    .accessibilityLabel(Text(tasks: "Current"))
                            }
                        }
                        .foregroundStyle(colors.onSurface)
                        .padding(.leading, mode == .folder ? CGFloat(choice.depth) * Tokens.Spacing.s4 : 0)
                    }
                    .accessibilityIdentifier(mode == .folder ? "todo.pickFolder" : "todo.pickFile")
                }
            }
            .navigationTitle(mode == .folder ? Text(tasks: "Use another folder") : Text(tasks: "Change file"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        let library = UncheckedSendable(library)
        let mode = mode
        choices = await Task.detached(priority: .userInitiated) { () -> [Choice] in
            var result = mode == .folder ? [Choice(path: "", depth: 0)] : []
            func walk(_ path: String, depth: Int) {
                let children = (try? library.value.listFolder(path, sort: SortSpec())) ?? []
                for child in children {
                    if child.kind == .folder {
                        if mode == .folder { result.append(Choice(path: child.path, depth: depth)) }
                        if depth < 30 { walk(child.path, depth: depth + 1) }
                    } else if mode == .todoFile, child.path.lowercased().hasSuffix(".txt"),
                              !["done.txt", "calendar.txt"].contains(LibraryPath.lastComponent(child.path).lowercased()) {
                        result.append(Choice(path: child.path, depth: depth))
                    }
                }
            }
            walk("", depth: 1)
            return result
        }.value
    }
}

// MARK: - calendar.txt

struct CalendarTxtScreen: View {
    let library: LibraryBackend
    let path: String

    enum Mode: String, CaseIterable, Identifiable {
        case list, week, month, text
        var id: String { rawValue }
    }

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: TextFileModel?
    @State private var mode = Mode(rawValue: KnowledgeSettings.shared.calendarDefaultView) ?? .list
    @State private var anchor = Date()
    @State private var days: [CalendarDayEntry] = []
    @State private var adding: String?
    @State private var newText = ""
    /// Go to a date… (flow 9, calendar.txt More): the day picked in the sheet.
    @State private var pickingDate = false

    var body: some View {
        VStack(spacing: 0) {
            // At the accessibility sizes the file name gets the row; the view choice and More go under it (UI-21 item 2).
            textFileHeaderLayout(typeSize).callAsFunction {
                Text(verbatim: LibraryPath.lastComponent(path))
                    .font(.reading(.title, weight: .semibold))
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                if !typeSize.isAccessibilitySize { Spacer() }
                InkSegmentedControl(Text(k: "View"), selection: $mode, segments: [
                    InkSegment(Mode.list, Text(k: "List")), InkSegment(Mode.week, Text(k: "Week")),
                    InkSegment(Mode.month, Text(k: "Month")), InkSegment(Mode.text, Text(k: "Text")),
                ])
                .fixedSize()
                InkMenuButton {
                    // Flow 9, calendar.txt More (9:caltxt-more, 9:caltxt-month): move around the file.
                    InkMenuItemButton { goTo(Date()) } label: { TLabel("Go to today", systemImage: "calendar.circle") }
                    InkMenuItemButton { pickingDate = true } label: { TLabel("Go to a date…", systemImage: "calendar") }
                    Divider()
                    InkMenuItemButton { adding = DayString.today } label: { KLabel("Add an entry", systemImage: "plus") }
                    InkMenuItemButton {
                        model?.change { try $0.calendarGenerateYear(path, year: Calendar.current.component(.year, from: anchor)) }
                        load()
                    } label: { KLabel("Add every day of this year", systemImage: "calendar.badge.plus") }
                    InkMenuItemButton {
                        model?.change { try $0.calendarSortMerge(path) }
                        load()
                    } label: { KLabel("Sort and merge days", systemImage: "arrow.up.arrow.down") }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .accessibilityLabel(Text(k: "More"))
                .accessibilityIdentifier("calendar.more")
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.vertical, Tokens.Spacing.s3)
            if mode == .week || mode == .month {
                HStack {
                    InkIconButton(Text(k: "Previous"), systemImage: "chevron.backward") { move(-1) }
                    Spacer()
                    Text(verbatim: periodTitle).font(.headline)
                    Spacer()
                    InkIconButton(Text(k: "Next"), systemImage: "chevron.forward") { move(1) }
                }
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.bottom, Tokens.Spacing.s2)
            }
            Divider()
            if let model {
                switch mode {
                case .text:
                    HighlightedTextEditor(model: model, spans: { KnowledgeCore.calendarSpans($0, today: DayString.today) }, colors: colors)
                case .list:
                    dayList(days.filter { $0.date >= DayString.today && !$0.items.isEmpty })
                case .week:
                    dayList(days)
                case .month:
                    monthGrid
                }
            }
        }
        .background(colors.surface)
        .task {
            if model == nil { model = TextFileModel(library: library, path: path) }
            // Today › Go to a date…: this file at that day's week.
            if let date = CalendarTxtFocus.take() { goTo(date) }
            load()
        }
        .onChange(of: mode) { _, _ in load() }
        .onChange(of: anchor) { _, _ in load() }
        .sheet(isPresented: $pickingDate) {
            GoToDateSheet(initial: anchor) { date in
                pickingDate = false
                if let date { goTo(date) }
            }
            .inkThemed()
        }
        .onDisappear { model?.save() }
        .inkAlert(
            Text(k: "New entry"),
            isPresented: Binding(get: { adding != nil }, set: { if !$0 { adding = nil } }),
            message: Text(verbatim: adding.map(TaskDates.display) ?? ""),
            actions: [
                InkAlertAction(Text(k: "Cancel"), role: .cancel) { newText = "" },
                // The alert clears `adding` as it closes, before the action runs: the day is taken here.
                InkAlertAction(Text(k: "Add")) { [date = adding] in
                    if let date {
                        let text = newText
                        model?.change { try $0.calendarAdd(path, date: date, text: text) }
                        load()
                    }
                    newText = ""
                },
            ],
            field: AnyView(InkTextField(Text(k: "New entry"), text: $newText, prompt: Text(k: "10:00-11:00 Dentist @clinic"), leftToRight: true))
        )
    }

    private var range: (from: String, to: String) {
        let calendar = Calendar.current
        switch mode {
        case .week:
            let start = calendar.dateInterval(of: .weekOfYear, for: anchor)?.start ?? anchor
            return (DayString.make(start), DayString.adding(days: 6, to: DayString.make(start)))
        case .month:
            let interval = calendar.dateInterval(of: .month, for: anchor)
            let start = interval?.start ?? anchor
            let end = interval.map { $0.end.addingTimeInterval(-3600) } ?? anchor
            return (DayString.make(start), DayString.make(end))
        default:
            return (DayString.today, DayString.adding(days: 60, to: DayString.today))
        }
    }

    private var periodTitle: String {
        let style: Date.FormatStyle = mode == .month
            ? .dateTime.month(.wide).year()
            : .dateTime.day().month(.abbreviated)
        return anchor.formatted(style.locale(AppSettings.shared.locale))
    }

    /// Go to today / Go to a date…: the week or month with that day; the list (from today on) turns to its week.
    private func goTo(_ date: Date) {
        if mode == .list || mode == .text { mode = .week }
        anchor = date
    }

    private func move(_ step: Int) {
        anchor = Calendar.current.date(byAdding: mode == .month ? .month : .weekOfYear, value: step, to: anchor) ?? anchor
    }

    private func load() {
        guard let knowledge = library.knowledge else { return }
        let range = range
        days = (try? knowledge.calendarDays(path, from: range.from, to: range.to)) ?? []
    }

    private func dayList(_ list: [CalendarDayEntry]) -> some View {
        List {
            if list.isEmpty {
                Text(k: "Nothing planned.").foregroundStyle(colors.onSurfaceMuted)
            }
            ForEach(list) { day in
                Section {
                    ForEach(Array(day.items.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                            Text(verbatim: [item.start, item.end].compactMap { $0 }.joined(separator: "–"))
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(colors.accent)
                                .frame(minWidth: 84, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: item.text)
                                if let place = item.place {
                                    Label { Text(verbatim: place) } icon: { Image(systemName: "mappin") }
                                        .font(.caption).foregroundStyle(colors.onSurfaceMuted)
                                }
                            }
                        }
                    }
                    InkTapArea(inList: true) { adding = day.date } label: {
                        KLabel("Add an entry", systemImage: "plus").foregroundStyle(colors.accent)
                    }
                    .font(.footnote)
                } header: {
                    HStack {
                        let hijri = KnowledgeSettings.shared.calendarHijri ? day.hijri : nil
                        Text(verbatim: TaskDates.heading(day.date, withDate: hijri != nil))
                            .foregroundStyle(day.date == DayString.today ? colors.accent : colors.onSurfaceMuted)
                        if let hijri {
                            Text(verbatim: hijri).foregroundStyle(colors.onSurfaceMuted)
                        }
                        Spacer()
                        Text(verbatim: day.week).foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    private var monthGrid: some View {
        let byDate = Dictionary(days.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .month, for: anchor)?.start ?? anchor
        let firstWeekday = calendar.component(.weekday, from: start)
        let lead = (firstWeekday - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: anchor)?.count ?? 30
        let cells: [String?] = Array(repeating: nil, count: lead) + (0..<count).map { DayString.adding(days: $0, to: DayString.make(start)) }
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let ordered = Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(ordered.enumerated()), id: \.offset) { _, symbol in
                    Text(verbatim: symbol).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    if let cell {
                        let entry = byDate[cell]
                        InkTapArea { adding = cell } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: String(cell.suffix(2)).replacingOccurrences(of: "^0", with: "", options: .regularExpression))
                                    .font(.footnote.weight(cell == DayString.today ? .bold : .regular))
                                    .foregroundStyle(cell == DayString.today ? colors.accent : colors.onSurface)
                                ForEach(Array((entry?.items ?? []).prefix(3).enumerated()), id: \.offset) { _, item in
                                    Text(verbatim: item.text).font(.caption2).lineLimit(1).foregroundStyle(colors.onSurfaceMuted)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.s).fill(colors.surfaceRaised))
                        }
                    } else {
                        Color.clear.frame(minHeight: 72)
                    }
                }
            }
            .padding(Tokens.Spacing.s4)
        }
    }
}

/// "Go to a date…" (flow 9: calendar.txt and Today More): a day from the system's calendar picker (HIG: Date pickers).
struct GoToDateSheet: View {
    let initial: Date
    /// Nil when cancelled.
    let onDone: (Date?) -> Void

    @State private var date: Date
    @Environment(\.inkColors) private var colors

    init(initial: Date, onDone: @escaping (Date?) -> Void) {
        self.initial = initial
        self.onDone = onDone
        _date = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                InkDatePicker(selection: $date, kind: .graphical) { Text(tasks: "Date") }
                    .environment(\.locale, AppSettings.shared.locale)
                    .tint(colors.accent)
                    .padding(Tokens.Spacing.s4)
                    .accessibilityIdentifier("calendar.goToDate.picker")
            }
            .navigationTitle(Text(tasks: "Go to a date"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { onDone(nil) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(Text(tasks: "Go")) { onDone(date) }
                        .accessibilityIdentifier("calendar.goToDate.go")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The header of the todo.txt and calendar.txt screens: one row, or a column
/// at the accessibility sizes.
private func textFileHeaderLayout(_ typeSize: DynamicTypeSize) -> AnyLayout {
    typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
        : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
}
