// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

#if canImport(InksteadCore)
import InksteadCore
#endif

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
    var initialLine: Int? = nil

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
        if let initialLine, let range = MarkdownText.rangeOfLine(initialLine, in: model.text as NSString) {
            view.selectedRange = range
            DispatchQueue.main.async { view.scrollRangeToVisible(range) }
        }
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
        while let first = words.first, first.count == 10, DayString.date(first) != nil { words.removeFirst() }
        var kept: [String] = []
        for word in words {
            if word.hasPrefix("due:") { due = String(word.dropFirst(4)); continue }
            if word.hasPrefix("t:") { threshold = String(word.dropFirst(2)); continue }
            if word.hasPrefix("pri:") { continue }
            kept.append(word)
        }
        text = kept.joined(separator: " ")
    }

    static func parse(_ text: String) -> [TodoLine] {
        text.components(separatedBy: "\n").enumerated().compactMap { TodoLine(line: $0.offset, raw: $0.element) }
    }
}

enum TodoFile {
    static func path(in folder: String) -> String {
        LibraryPath.join(folder, "todo.txt")
    }

    static func exists(_ path: String, in library: LibraryBackend) throws -> Bool {
        if library.isStub { return StubKnowledgeState.shared.text(path) != nil }
        do {
            _ = try library.item(path)
            return true
        } catch {
            #if canImport(InksteadCore)
            if let coreError = error as? InksteadError, case .NotFound = coreError { return false }
            #endif
            throw error
        }
    }

    static func create(_ path: String, in library: LibraryBackend) throws {
        guard try !exists(path, in: library) else { return }
        if library.isStub {
            _ = try KnowledgeText.open(library, path: path)
            return
        }
        guard let knowledge = library.knowledge else { throw CocoaError(.featureUnsupported) }
        // The core's add operation creates the text document. Remove only the
        // seed line, so tasks added by another client remain in the file.
        let seed = UUID().uuidString
        try knowledge.todoAdd(path, text: seed)
        let note = try KnowledgeText.open(library, path: path)
        _ = note.takeRemoteEdits()
        let text = note.text() as NSString
        let seedRange = text.range(of: seed)
        if seedRange.location != NSNotFound {
            let line = text.lineRange(for: seedRange)
            try note.replace(start: line.location, length: line.length, with: "")
            try note.save()
        }
    }
}

struct TodoTxtScreen: View {
    let library: LibraryBackend
    let path: String
    var initialLine: Int? = nil

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: TextFileModel?
    @State private var asText = KnowledgeSettings.shared.todoDefaultView == "text"
    @State private var newText = ""
    @State private var showsDone = false
    @State private var alternatePath: String?
    @State private var missingPath: String?
    @State private var choosingFolder = false
    @State private var fileError: String?

    private var activePath: String { alternatePath ?? path }

    var body: some View {
        VStack(spacing: 0) {
            // At the accessibility sizes the file name gets the row; the view choice and More go under it (UI-21 item 2).
            textFileHeaderLayout(typeSize).callAsFunction {
                Text(verbatim: LibraryPath.lastComponent(activePath))
                    .font(.reading(.title, weight: .semibold))
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                if !typeSize.isAccessibilitySize { Spacer() }
                if model?.path == activePath {
                    fileControls
                }
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.vertical, Tokens.Spacing.s3)
            Divider()
            if let model, model.path == activePath {
                if asText {
                    HighlightedTextEditor(model: model, spans: { KnowledgeCore.todoSpans($0, today: DayString.today) }, colors: colors, initialLine: activePath == path ? initialLine : nil)
                        .id(activePath)
                } else {
                    list(model)
                }
            } else if missingPath == activePath {
                InkEmptyState(
                    systemImage: "text.badge.checkmark",
                    title: Text(k: "No todo.txt in this folder"),
                    primary: .init(label: Text(k: "Create todo.txt"), identifier: "todo.create") { createFile() },
                    secondary: .init(label: Text(k: "Use another folder"), identifier: "todo.chooseFolder") {
                        choosingFolder = true
                    }
                )
            } else if fileError == nil {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(colors.surface)
        .task(id: activePath) {
            if initialLine != nil && activePath == path { asText = true }
            loadFile()
        }
        .onDisappear { model?.save() }
        .sheet(isPresented: $choosingFolder) {
            TodoFolderPicker(library: library) { folder in
                let newPath = TodoFile.path(in: folder)
                if alternatePath == nil, path == KnowledgeSettings.shared.todoPath {
                    KnowledgeSettings.shared.set("todo.path", newPath)
                } else {
                    alternatePath = newPath
                }
                choosingFolder = false
            }
            .inkThemed()
        }
        .inkAlert(
            Text(k: "Something went wrong"),
            isPresented: Binding(
                get: { fileError != nil || model?.errorMessage != nil },
                set: { if !$0 { fileError = nil; model?.errorMessage = nil } }
            ),
            message: Text(verbatim: fileError ?? model?.errorMessage ?? ""),
            actions: [InkAlertAction(Text(k: "OK"), role: .cancel)]
        )
    }

    @ViewBuilder
    private var fileControls: some View {
        InkSegmentedControl(Text(k: "View"), selection: $asText, segments: [
            InkSegment(false, Text(k: "List")), InkSegment(true, Text(k: "Text")),
        ])
        .fixedSize()
        InkMenuButton {
            InkToggle(isOn: $showsDone, kind: .menuItem) { Text(k: "Show done") }
            InkMenuItemButton {
                model?.change { _ = try $0.todoArchive(activePath, donePath: KnowledgeSettings.shared.donePath) }
            } label: { KLabel("Move done tasks to done.txt", systemImage: "archivebox") }
        } label: {
            Image(systemName: "ellipsis.circle").frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
        }
        .accessibilityLabel(Text(k: "More"))
    }

    private func loadFile() {
        model?.save()
        model = nil
        missingPath = nil
        fileError = nil
        do {
            if try TodoFile.exists(activePath, in: library) {
                model = TextFileModel(library: library, path: activePath)
            } else {
                missingPath = activePath
            }
        } catch {
            fileError = error.userMessage
        }
    }

    private func createFile() {
        do {
            try TodoFile.create(activePath, in: library)
            loadFile()
        } catch {
            fileError = error.userMessage
        }
    }

    @ViewBuilder
    private func list(_ model: TextFileModel) -> some View {
        let today = DayString.today
        let lines = TodoLine.parse(model.text).filter { line in
            (showsDone || !line.done)
                && !(KnowledgeSettings.shared.todoHideFuture && (line.threshold.map { $0 > today } ?? false))
        }
        .sorted { a, b in
            if a.done != b.done { return !a.done }
            return (a.priority ?? "~") < (b.priority ?? "~")
        }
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
            ForEach(lines) { line in
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                    // The design system's Checkbox (InkDesign); a done line stays done here, so its box is dimmed.
                    InkCheckbox(
                        isOn: Binding(get: { line.done }, set: { _ in model.change { try $0.todoComplete(model.path, line: line.line) } }),
                        label: Text(k: "Mark as done")
                    )
                    .disabled(line.done)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                    if let priority = line.priority {
                        Text(verbatim: "(\(priority))").font(.system(.body, design: .monospaced).weight(.bold))
                            .foregroundStyle(priority == "A" ? colors.danger : colors.accent)
                    }
                    Text(verbatim: line.text)
                        .strikethrough(line.done)
                        .foregroundStyle(line.done ? colors.onSurfaceMuted : colors.onSurface)
                    Spacer(minLength: 0)
                    if let due = line.due {
                        Text(verbatim: TaskDates.display(due))
                            .font(.footnote)
                            .foregroundStyle(!line.done && due < today ? colors.danger : colors.onSurfaceMuted)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .listStyle(.plain)
    }

    private func add() {
        let text = newText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, let model else { return }
        let line = KnowledgeSettings.shared.todoCreationDate && !text.hasPrefix("(") ? DayString.today + " " + text : text
        model.change { try $0.todoAdd(model.path, text: line) }
        newText = ""
    }
}

/// Chooses a folder inside the library, where the core can manage the file.
private struct TodoFolderPicker: View {
    let library: LibraryBackend
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var folder = ""
    @State private var children: [LibraryEntry] = []
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if !folder.isEmpty {
                    InkTapArea(inList: true) { navigate(to: LibraryPath.parent(folder)) } label: {
                        KLabel("Parent folder", systemImage: "arrow.up")
                    }
                }
                ForEach(children) { child in
                    InkTapArea(inList: true) { navigate(to: child.path) } label: {
                        Label(child.shownName, systemImage: "folder")
                    }
                }
            }
            .navigationTitle(folder.isEmpty ? KL.tr("All notes") : LibraryPath.lastComponent(folder))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(Text(k: "Cancel")) { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                InkButton(Text(k: "Use this folder")) { onSelect(folder) }
                    .padding(Tokens.Spacing.s3)
                    .accessibilityIdentifier("todo.useFolder")
            }
            .task { navigate(to: folder) }
            .inkAlert(Text(k: "Something went wrong"),
                      isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
                      message: Text(verbatim: errorMessage ?? ""),
                      actions: [InkAlertAction(Text(k: "OK"), role: .cancel)])
        }
    }

    private func navigate(to path: String) {
        do {
            children = try library.listFolder(path, sort: SortSpec()).filter { $0.kind == .folder }
            folder = path
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - calendar.txt

struct CalendarTxtScreen: View {
    let library: LibraryBackend
    let path: String
    var initialLine: Int? = nil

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
                    HighlightedTextEditor(model: model, spans: { KnowledgeCore.calendarSpans($0, today: DayString.today) }, colors: colors, initialLine: initialLine)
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
            if model == nil {
                if initialLine != nil { mode = .text }
                model = TextFileModel(library: library, path: path)
            }
            load()
        }
        .onChange(of: mode) { _, _ in load() }
        .onChange(of: anchor) { _, _ in load() }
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

/// The header of the todo.txt and calendar.txt screens: one row, or a column
/// at the accessibility sizes.
private func textFileHeaderLayout(_ typeSize: DynamicTypeSize) -> AnyLayout {
    typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
        : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
}
