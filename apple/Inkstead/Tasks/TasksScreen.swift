// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The Tasks screen of flow 9 (LRN-02): every open task of the library in
// the groups Overdue, Today, Next 7 days, Later and No date, with filters on
// source, folder, tag and priority, saved views, a detail pane with the
// line as it stands in the file, and the date and reminder picker.

/// The tasks of one screen, loaded off the main thread.
@MainActor
@Observable
final class TasksModel {
    let library: LibraryBackend
    var filter = TaskQuery()
    var sources: Set<TaskSource> = []
    private(set) var tasks: [TaskEntry] = []
    private(set) var isLoading = false
    var errorMessage: String?

    init(library: LibraryBackend, filter: TaskQuery = TaskQuery()) {
        self.library = library
        self.filter = filter
    }

    func load() async {
        guard let knowledge = library.knowledge else { return }
        isLoading = true
        let query = filter
        let found = await Task.detached { try? knowledge.tasks(query) }.value
        tasks = found ?? []
        isLoading = false
    }

    var visible: [TaskEntry] {
        sources.isEmpty ? tasks : tasks.filter { sources.contains($0.source) }
    }

    enum Group: String, CaseIterable, Identifiable {
        case overdue, today, week, later, noDate, done
        var id: String { rawValue }

        var title: String {
            switch self {
            case .overdue: KL.tr("Overdue")
            case .today: KL.tr("Today")
            case .week: KL.tr("Next 7 days")
            case .later: KL.tr("Later")
            case .noDate: KL.tr("No date")
            case .done: KL.tr("Done")
            }
        }
    }

    /// The date a task is sorted by: due, then scheduled, then start.
    static func day(_ task: TaskEntry) -> String? {
        task.due ?? task.scheduled ?? task.start
    }

    static func group(_ task: TaskEntry, today: String) -> Group {
        if task.done { return .done }
        guard let day = day(task) else { return .noDate }
        if day < today { return .overdue }
        if day == today { return .today }
        if day <= DayString.adding(days: 7, to: today) { return .week }
        return .later
    }

    struct GroupSection: Identifiable {
        var group: Group
        var tasks: [TaskEntry]
        var id: Group { group }
    }

    var groups: [GroupSection] {
        let today = DayString.today
        let sorted = visible.sorted { a, b in
            let da = Self.day(a) ?? "9999", db = Self.day(b) ?? "9999"
            if da != db { return da < db }
            let pa = a.priority == 0 ? 3 : a.priority, pb = b.priority == 0 ? 3 : b.priority
            if pa != pb { return pa < pb }
            return a.text.localizedStandardCompare(b.text) == .orderedAscending
        }
        let byGroup = Dictionary(grouping: sorted) { Self.group($0, today: today) }
        return Group.allCases.compactMap { group in
            guard let list = byGroup[group], !list.isEmpty else { return nil }
            return GroupSection(group: group, tasks: list)
        }
    }

    var openCount: Int { visible.filter { !$0.done }.count }

    // MARK: Changes

    func setDone(_ task: TaskEntry, _ done: Bool) {
        do {
            if let updated = try NotebookTasks.setDone(task, done, library: library),
               let index = tasks.firstIndex(where: { $0.id == task.id }) {
                tasks[index] = updated
            }
            UISelectionFeedbackGenerator().selectionChanged()
            Task { await load(); await ReminderScheduler.shared.reschedule(library: library) }
        } catch {
            errorMessage = error.userMessage
        }
    }

    func setFields(_ task: TaskEntry, _ fields: TaskFieldValues) {
        guard let knowledge = library.knowledge else { return }
        do {
            try knowledge.setTaskFields(task.id, fields: fields)
            if let reminder = fields.reminder, reminder != task.reminder { ReminderBell.shared.ring(task.id) }
            Task { await load(); await ReminderScheduler.shared.reschedule(library: library) }
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// "Move to today" on an overdue task.
    func moveToToday(_ task: TaskEntry) {
        var fields = TaskFieldValues(task)
        let today = DayString.today
        if let reminder = fields.reminder {
            let time = reminder.split(separator: " ").dropFirst().joined(separator: " ")
            fields.reminder = today + (time.isEmpty ? "" : " " + time)
        }
        if fields.due != nil || (fields.scheduled == nil && fields.start == nil) { fields.due = today }
        if fields.scheduled != nil { fields.scheduled = today }
        setFields(task, fields)
    }

    /// A new task goes into todo.txt, with its due date (LRN-13).
    func addTask(_ text: String, due: String?) {
        guard let knowledge = library.knowledge else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var line = trimmed
        if KnowledgeSettings.shared.todoCreationDate { line = DayString.today + " " + line }
        if let due { line += " due:" + due }
        do {
            try knowledge.todoAdd(KnowledgeSettings.shared.todoPath, text: line)
            Task { await load() }
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// Every folder and tag the loaded tasks come from, for the filter menus.
    var folders: [String] {
        Array(Set(tasks.map { LibraryPath.parent($0.path) }.filter { !$0.isEmpty })).sorted()
    }

    var tags: [String] {
        Array(Set(tasks.flatMap(\.tags) + tasks.flatMap(\.projects))).sorted()
    }
}

/// The Tasks screen. `savedView` opens one of the saved filters.
struct TasksScreen: View {
    let library: LibraryBackend
    var savedView: SavedTaskView?
    let onOpen: (String, Int) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(LibraryStore.self) private var store
    @State private var model: TasksModel?
    @State private var selected: TaskEntry?
    @State private var dating: TaskEntry?
    @State private var adding = false
    @State private var newText = ""
    @State private var newDue: Date?
    @State private var saving = false
    @State private var showsDone = false

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(colors.surface)
        .task {
            if model == nil {
                let created = TasksModel(library: library, filter: savedView?.filter ?? TaskQuery())
                model = created
            }
            await model?.load()
        }
        .onChange(of: store.revision) { _, _ in Task { await model?.load() } }
    }

    @ViewBuilder
    private func content(_ model: TasksModel) -> some View {
        VStack(spacing: 0) {
            header(model)
            FilterBar(model: model, showsDone: $showsDone)
            Divider()
            if model.groups.isEmpty, !model.isLoading {
                ContentUnavailableView {
                    Label { Text(k: model.filter.isEmpty && model.sources.isEmpty ? "No open tasks" : "No tasks match") } icon: {
                        Image(systemName: "checkmark.circle")
                    }
                } description: {
                    Text(k: model.filter.isEmpty ? "Write “- [ ] something” in any note, or add a task here." : "Try fewer filters.")
                } actions: {
                    if !model.filter.isEmpty || !model.sources.isEmpty {
                        Button { model.filter = TaskQuery(); model.sources = []; Task { await model.load() } } label: {
                            Text(k: "Clear filters")
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(model.groups) { entry in
                        Section {
                            ForEach(entry.tasks) { task in
                                TaskRow(task: task, isSelected: selected?.id == task.id,
                                        onToggle: { model.setDone(task, !task.done) },
                                        onDate: { dating = task })
                                    .contentShape(Rectangle())
                                    .onTapGesture { selected = task }
                                    .swipeActions(edge: .trailing) {
                                        if entry.group == .overdue {
                                            Button { model.moveToToday(task) } label: { KLabel("Move to today", systemImage: "sun.max") }
                                                .tint(colors.accent)
                                        }
                                    }
                                    .swipeActions(edge: .leading) {
                                        Button { model.setDone(task, !task.done) } label: {
                                            KLabel(task.done ? "Not done" : "Done", systemImage: "checkmark")
                                        }
                                        .tint(.green)
                                    }
                            }
                        } header: {
                            HStack {
                                Text(verbatim: entry.group.title)
                                    .foregroundStyle(entry.group == .overdue ? colors.danger : colors.onSurfaceMuted)
                                Text(entry.tasks.count, format: .number).foregroundStyle(colors.onSurfaceMuted)
                                Spacer()
                                if entry.group == .overdue, entry.tasks.count > 1 {
                                    Button { entry.tasks.forEach(model.moveToToday) } label: { Text(k: "Move to today") }
                                        .font(.caption)
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .refreshable { await model.load() }
            }
        }
        .inspector(isPresented: Binding(get: { selected != nil && sizeClass != .compact }, set: { if !$0 { selected = nil } })) {
            if let task = selected {
                TaskDetail(task: task, model: model, onOpen: onOpen, onDate: { dating = task }, onClose: { selected = nil })
                    .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
            }
        }
        .sheet(item: Binding(get: { sizeClass == .compact ? selected : nil }, set: { selected = $0 })) { task in
            NavigationStack {
                TaskDetail(task: task, model: model, onOpen: { path, line in selected = nil; onOpen(path, line) },
                           onDate: { dating = task }, onClose: { selected = nil })
            }
            .presentationDetents([.medium, .large])
            .inkThemed()
        }
        .sheet(item: $dating) { task in
            TaskDateSheet(fields: TaskFieldValues(task)) { fields in model.setFields(task, fields) }
                .inkThemed()
        }
        .sheet(isPresented: $saving) {
            SaveTaskViewSheet(filter: model.filter, existing: savedView)
                .inkThemed()
        }
        .alert(Text(k: "New task"), isPresented: $adding) {
            TextField(text: $newText) { Text(k: "Name") }
            Button(role: .cancel) { newText = "" } label: { Text(k: "Cancel") }
            Button { model.addTask(newText, due: DayString.today); newText = "" } label: { Text(k: "Add for today") }
            Button { model.addTask(newText, due: nil); newText = "" } label: { Text(k: "Add task") }
        } message: {
            Text(k: "New tasks go into \(KnowledgeSettings.shared.todoPath).")
        }
        .alert(Text(k: "Something went wrong"),
               isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button(role: .cancel) {} label: { Text(k: "OK") }
        } message: {
            Text(verbatim: model.errorMessage ?? "")
        }
    }

    private func header(_ model: TasksModel) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: savedView?.name ?? KL.tr("Tasks"))
                    .font(.reading(.title, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                Text(k: "\(model.openCount) open")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer()
            Button { saving = true } label: { KLabel("Save view", systemImage: "bookmark") }
                .buttonStyle(.bordered)
                .disabled(model.filter.isEmpty && savedView == nil)
            Button { adding = true } label: { KLabel("New task", systemImage: "plus") }
                .buttonStyle(.inkProminent)
                .accessibilityIdentifier("tasks.new")
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
    }
}

// MARK: - Filters

private struct FilterBar: View {
    @Bindable var model: TasksModel
    @Binding var showsDone: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass").foregroundStyle(colors.onSurfaceMuted)
                TextField(text: $model.filter.query) { Text(k: "Filter") }
                    .frame(width: 140)
                    .onSubmit { reload() }
                chip(KL.tr("Source"), active: !model.sources.isEmpty) {
                    ForEach(TaskSource.allCases, id: \.self) { source in
                        Toggle(isOn: Binding(get: { model.sources.contains(source) },
                                             set: { on in if on { model.sources.insert(source) } else { model.sources.remove(source) } })) {
                            Text(verbatim: Self.sourceTitle(source))
                        }
                    }
                }
                chip(KL.tr("Folder"), active: !model.filter.folders.isEmpty) {
                    ForEach(model.folders, id: \.self) { folder in
                        toggle(folder, in: \.folders)
                    }
                }
                chip(KL.tr("Tag"), active: !model.filter.tags.isEmpty) {
                    ForEach(model.tags, id: \.self) { tag in
                        toggle(tag, in: \.tags)
                    }
                }
                chip(KL.tr("Priority"), active: !model.filter.priorities.isEmpty) {
                    ForEach(1...5, id: \.self) { level in
                        Toggle(isOn: Binding(get: { model.filter.priorities.contains(level) }, set: { on in
                            if on { model.filter.priorities.append(level) } else { model.filter.priorities.removeAll { $0 == level } }
                            reload()
                        })) {
                            Text(verbatim: TaskLine.priorityMarks[level] + " " + Self.priorityTitle(level))
                        }
                    }
                }
                Toggle(isOn: Binding(get: { model.filter.includeDone }, set: { model.filter.includeDone = $0; reload() })) {
                    Text(k: "Show done")
                }
                .toggleStyle(.button)
                .font(.subheadline)
                if !model.filter.isEmpty || !model.sources.isEmpty {
                    Button { model.filter = TaskQuery(); model.sources = []; reload() } label: { Text(k: "Clear") }
                        .font(.subheadline)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.vertical, Tokens.Spacing.s2)
        }
    }

    private func reload() {
        Task { await model.load() }
    }

    private func toggle(_ value: String, in path: WritableKeyPath<TaskQuery, [String]>) -> some View {
        Toggle(isOn: Binding(get: { model.filter[keyPath: path].contains(value) }, set: { on in
            if on { model.filter[keyPath: path].append(value) } else { model.filter[keyPath: path].removeAll { $0 == value } }
            reload()
        })) {
            Text(verbatim: value)
        }
    }

    private func chip<Content: View>(_ title: String, active: Bool, @ViewBuilder content: () -> Content) -> some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: title)
                Image(systemName: "chevron.down").font(.caption2)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(active ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Capsule().fill(active ? colors.accentContainer : colors.surfaceRaised))
            .overlay(Capsule().strokeBorder(colors.outline, lineWidth: active ? 0 : 1))
        }
    }

    static func sourceTitle(_ source: TaskSource) -> String {
        switch source {
        case .markdown: KL.tr("Notes")
        case .todotxt: KL.tr("todo.txt")
        case .notebook: KL.tr("Notebooks")
        }
    }

    static func priorityTitle(_ level: Int) -> String {
        switch level {
        case 1: KL.tr("Highest")
        case 2: KL.tr("High")
        case 3: KL.tr("Medium")
        case 4: KL.tr("Low")
        case 5: KL.tr("Lowest")
        default: KL.tr("None")
        }
    }
}

// MARK: - Rows and detail

/// The task whose reminder was just set; its bell swings.
@MainActor
@Observable
final class ReminderBell {
    static let shared = ReminderBell()
    private(set) var task: String?
    private(set) var count = 0

    func ring(_ task: String) {
        self.task = task
        count += 1
    }
}

struct TaskRow: View {
    let task: TaskEntry
    var isSelected = false
    let onToggle: () -> Void
    let onDate: () -> Void

    @Environment(\.inkColors) private var colors

    private var overdue: Bool {
        guard !task.done, let day = TasksModel.day(task) else { return false }
        return day < DayString.today
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            Button(action: onToggle) {
                Image(systemName: task.done ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(task.done ? colors.onSurfaceMuted : colors.accent)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            // Notebook checkboxes tick on their page (NotebookTasks), so they
            // toggle here too (LRN-01).
            .accessibilityLabel(Text(k: task.done ? "Mark as not done" : "Mark as done"))
            VStack(alignment: .leading, spacing: 4) {
                // A checkbox whose label is only handwriting has no text yet.
                Text(verbatim: task.text.isEmpty && task.source == .notebook ? CanvasL10n.tr("Checkbox") : task.text)
                    .font(.reading(.body))
                    .foregroundStyle(task.done ? colors.onSurfaceMuted : colors.onSurface)
                    .strikethrough(task.done && KnowledgeSettings.shared.strikeChecked)
                HStack(spacing: Tokens.Spacing.s2) {
                    if task.priority > 0, task.priority < TaskLine.priorityMarks.count {
                        Text(verbatim: TaskLine.priorityMarks[task.priority])
                    }
                    Text(verbatim: LibraryPath.stem(task.path))
                        .lineLimit(1)
                    if let rule = task.recurrence {
                        Label { Text(verbatim: Recurrence.display(rule)) } icon: { Image(systemName: "repeat") }
                    }
                    if let reminder = task.reminder {
                        Label { Text(verbatim: TaskDates.time(reminder)) } icon: {
                            // Swings when the reminder was just set (design/motion.md, "Reminder").
                            Image(systemName: "bell").inkBellSwing(ReminderBell.shared.task == task.id ? ReminderBell.shared.count : 0)
                        }
                    }
                    ForEach(task.tags.prefix(2), id: \.self) { Text(verbatim: "#" + $0) }
                }
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .labelStyle(.titleAndIcon)
            }
            Spacer(minLength: 0)
            Button(action: onDate) {
                if let day = TasksModel.day(task) {
                    Text(verbatim: TaskDates.display(day))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(overdue ? colors.danger : colors.onSurfaceMuted)
                } else {
                    Text(k: "Add date").font(.footnote).foregroundStyle(colors.accent)
                }
            }
            .buttonStyle(.plain)
            .disabled(task.source == .notebook)
        }
        .padding(.vertical, 4)
        .listRowBackground(isSelected ? colors.accentContainer.opacity(0.5) : Color.clear)
        .accessibilityElement(children: .combine)
    }
}

private struct TaskDetail: View {
    let task: TaskEntry
    let model: TasksModel
    let onOpen: (String, Int) -> Void
    let onDate: () -> Void
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var rawLine: String?

    var body: some View {
        Form {
            Section {
                Text(verbatim: task.text).font(.reading(.headline))
                LabeledContent { Text(verbatim: task.due.map(TaskDates.display) ?? "—") } label: { Text(k: "Due") }
                LabeledContent { Text(verbatim: task.reminder.map { TaskDates.display(String($0.prefix(10))) + " " + TaskDates.time($0) } ?? "—") } label: {
                    Text(k: "Reminder")
                }
                LabeledContent { Text(verbatim: task.recurrence.map(Recurrence.display) ?? "—") } label: { Text(k: "Repeat") }
                LabeledContent { Text(verbatim: FilterBar.priorityTitle(task.priority)) } label: { Text(k: "Priority") }
                if task.source != .notebook {
                    Button(action: onDate) { KLabel("Change date and reminder", systemImage: "calendar.badge.clock") }
                }
            }
            Section {
                if let rawLine {
                    Text(verbatim: rawLine)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .environment(\.layoutDirection, .leftToRight)
                }
                Button { onOpen(task.path, task.line) } label: {
                    KLabel(task.source == .notebook ? "Open the page" : "Open in the note", systemImage: "arrow.up.forward.square")
                }
            } header: {
                Text(k: "In the file, line \(task.line + 1)")
            } footer: {
                Text(verbatim: task.path)
            }
        }
        .navigationTitle(Text(k: "Task"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: onClose) { Image(systemName: "xmark") }.accessibilityLabel(Text(k: "Close"))
            }
        }
        .task(id: task.id) {
            guard task.source != .notebook, let note = try? KnowledgeText.open(model.library, path: task.path) else { return }
            rawLine = MarkdownText.rangeOfLine(task.line, in: note.text() as NSString).map { (note.text() as NSString).substring(with: $0) }
        }
    }
}

// MARK: - Saved views

struct SaveTaskViewSheet: View {
    let filter: TaskQuery
    let existing: SavedTaskView?

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var icon = "checklist"
    @State private var showInSidebar = true
    @State private var morningSummary = false

    private static let icons = ["checklist", "star", "flag", "book", "briefcase", "house", "graduationcap", "cart"]

    var body: some View {
        NavigationStack {
            Form {
                TextField(text: $name) { Text(k: "Name") }
                Picker(selection: $icon) {
                    ForEach(Self.icons, id: \.self) { Image(systemName: $0).tag($0) }
                } label: {
                    Text(k: "Icon")
                }
                Section {
                    Toggle(isOn: $showInSidebar) { Text(k: "Show under Tasks in the sidebar") }
                    Toggle(isOn: $morningSummary) {
                        VStack(alignment: .leading) {
                            Text(k: "Remind me each morning")
                            Text(k: "A summary of this view at 9:00").font(.caption).foregroundStyle(.inkMuted)
                        }
                    }
                } footer: {
                    Text(k: "Syncs to your other devices.")
                }
                if existing != nil {
                    Button(role: .destructive) {
                        var views = KnowledgeSettings.shared.savedTaskViews
                        views.removeAll { $0.id == existing?.id }
                        KnowledgeSettings.shared.setSavedTaskViews(views)
                        dismiss()
                    } label: { Text(k: "Delete view") }
                }
            }
            .navigationTitle(Text(k: "Save view"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text(k: "Cancel") } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) { Text(k: "Save") }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            if let existing {
                name = existing.name
                icon = existing.icon
                showInSidebar = existing.showInSidebar
                morningSummary = existing.morningSummary
            }
        }
    }

    private func save() {
        var views = KnowledgeSettings.shared.savedTaskViews
        let view = SavedTaskView(id: existing?.id ?? UUID().uuidString, name: name.trimmingCharacters(in: .whitespaces),
                                 icon: icon, filter: existing?.filter ?? filter, showInSidebar: showInSidebar,
                                 morningSummary: morningSummary)
        if let index = views.firstIndex(where: { $0.id == view.id }) {
            views[index] = view
        } else {
            views.append(view)
        }
        KnowledgeSettings.shared.setSavedTaskViews(views)
        dismiss()
    }
}

/// Opens a plain text file (todo.txt, calendar.txt, a .base) as an editable note.
enum KnowledgeText {
    static func open(_ library: LibraryBackend, path: String) throws -> NoteBackend {
        if library.isStub { return StubKnowledge.textNote(path) }
        return try library.openNote(path)
    }
}
