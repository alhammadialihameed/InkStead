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
    /// Flow 9: the rows of a group by date (the default) or by priority first.
    var byPriority = false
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
        let byPriority = byPriority
        let sorted = visible.sorted { a, b in
            let da = Self.day(a) ?? "9999", db = Self.day(b) ?? "9999"
            let pa = a.priority == 0 ? 3 : a.priority, pb = b.priority == 0 ? 3 : b.priority
            if byPriority, pa != pb { return pa < pb }
            if da != db { return da < db }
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

    /// The notes and files the open tasks come from.
    var sourceCount: Int { Set(visible.filter { !$0.done }.map(\.path)).count }

    var isFiltered: Bool { !filter.isEmpty || !sources.isEmpty }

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
    /// Flow 9: Later and No date start folded.
    @State private var folded: Set<TasksModel.Group> = [.later, .noDate]
    @State private var searching = false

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
            FilterBar(model: model, showsDone: $showsDone, searching: searching)
            if model.groups.isEmpty, !model.isLoading {
                InkEmptyState(
                    systemImage: "checkmark.square",
                    title: Text(k: model.isFiltered ? "No open tasks match" : "Nothing left to do"),
                    message: Text(k: model.isFiltered ? "Try another filter, or clear them." : "New checkboxes in your notes show up here."),
                    primary: model.isFiltered
                        ? .init(title: "Clear filters", identifier: "tasks.clearFilters") {
                            model.filter = TaskQuery()
                            model.sources = []
                            Task { await model.load() }
                        }
                        : nil
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(model.groups) { entry in
                        Section {
                            ForEach(folded.contains(entry.group) ? [] : entry.tasks) { task in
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
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 3, leading: Tokens.Spacing.s6, bottom: 3, trailing: Tokens.Spacing.s6))
                            }
                        } header: {
                            GroupHeader(group: entry.group, count: entry.tasks.count, isFolded: folded.contains(entry.group)) {
                                withInkAnimation(Tokens.Motion.crossfade) {
                                    if folded.contains(entry.group) { folded.remove(entry.group) } else { folded.insert(entry.group) }
                                }
                            } onMoveToToday: {
                                entry.tasks.forEach(model.moveToToday)
                            }
                        }
                        .listSectionSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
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
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: savedView?.name ?? KL.tr("Tasks"))
                    .font(.title.bold())
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: subtitle(model))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer()
            // A saved view keeps the button, to rename or delete it.
            if model.isFiltered || savedView != nil {
                Button { saving = true } label: { KLabel("Save view", systemImage: "bookmark") }
                    .buttonStyle(.inkBar)
            }
            Button {
                withInkAnimation(Tokens.Motion.crossfade) { searching.toggle() }
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.inkBar)
            .accessibilityLabel(Text(k: "Search"))
            Button { adding = true } label: { KLabel("New task", systemImage: "plus") }
                .buttonStyle(.inkBarProminent)
                .accessibilityIdentifier("tasks.new")
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline.opacity(0.6)).frame(height: 1) }
    }

    /// "11 open, from 6 notes and files", "4 open, filtered" or "Saved view · 3 open".
    private func subtitle(_ model: TasksModel) -> String {
        if savedView != nil { return KL.tr("Saved view · \(model.openCount) open") }
        if model.isFiltered { return KL.tr("\(model.openCount) open, filtered") }
        return KL.tr("\(model.openCount) open, from \(model.sourceCount) notes and files")
    }
}

// MARK: - Filters

private struct FilterBar: View {
    @Bindable var model: TasksModel
    @Binding var showsDone: Bool
    /// The search button in the title bar shows the filter field.
    var searching: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The order goes under the chips at the accessibility sizes, so the
        // chips keep their room.
        let large = typeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: Tokens.Spacing.s1))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        layout {
            chips
            if !large { Spacer(minLength: 0) }
            sortControls
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s2)
    }

    private var sortControls: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            // Flow 9: how the rows of a group are ordered.
            Text(k: model.byPriority ? "Sorted by priority" : "Sorted by date")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(1)
            Button {
                model.byPriority.toggle()
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(k: model.byPriority ? "Sort by date" : "Sort by priority"))
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) {
                if searching {
                    HStack(spacing: Tokens.Spacing.s2) {
                        Image(systemName: "magnifyingglass").foregroundStyle(colors.onSurfaceMuted)
                        TextField(text: $model.filter.query) { Text(k: "Filter") }
                            .frame(width: 140)
                            .onSubmit { reload() }
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
                    .transition(.inkFade)
                }
                chip(model.sources.isEmpty ? KL.tr("All sources") : model.sources.map(Self.sourceTitle).sorted().joined(separator: ", "),
                     icon: "square.stack.3d.up", active: !model.sources.isEmpty) {
                    ForEach(TaskSource.allCases, id: \.self) { source in
                        Toggle(isOn: Binding(get: { model.sources.contains(source) },
                                             set: { on in if on { model.sources.insert(source) } else { model.sources.remove(source) } })) {
                            Text(verbatim: Self.sourceTitle(source))
                        }
                    }
                }
                chip(KL.tr("Folder"), icon: "folder", active: !model.filter.folders.isEmpty) {
                    ForEach(model.folders, id: \.self) { folder in
                        toggle(folder, in: \.folders)
                    }
                }
                chip(KL.tr("Tag"), icon: "number", active: !model.filter.tags.isEmpty) {
                    ForEach(model.tags, id: \.self) { tag in
                        toggle(tag, in: \.tags)
                    }
                }
                chip(KL.tr("Priority"), icon: "flag", active: !model.filter.priorities.isEmpty) {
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
            .padding(.vertical, Tokens.Spacing.s1)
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

    /// A filter chip of flow 9: icon, name and a caret on the raised surface,
    /// on the accent container while it filters.
    private func chip<Content: View>(_ title: String, icon: String, active: Bool, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        return Menu {
            content()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.footnote)
                Text(verbatim: title).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2).foregroundStyle(active ? colors.onAccentContainer : colors.onSurfaceMuted)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(active ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 36)
            .background(shape.fill(active ? colors.accentContainer : colors.surfaceRaised))
            .overlay(shape.strokeBorder(colors.outline, lineWidth: active ? 0 : 1))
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

/// A group's heading: the fold chevron, the name (Overdue in the danger
/// color), the count, and "Move to today" on Overdue.
private struct GroupHeader: View {
    let group: TasksModel.Group
    let count: Int
    let isFolded: Bool
    let onToggle: () -> Void
    let onMoveToToday: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Button(action: onToggle) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .rotationEffect(.degrees(isFolded ? (direction == .rightToLeft ? 90 : -90) : 0))
                    Text(verbatim: group.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(group == .overdue ? colors.danger : colors.onSurface)
                    Text(count, format: .number)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(k: isFolded ? "Folded" : "Unfolded"))
            .accessibilityAddTraits(.isHeader)
            Spacer()
            if group == .overdue {
                Button(action: onMoveToToday) { Text(k: "Move to today") }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .buttonStyle(.plain)
                    .frame(minHeight: 36)
            }
        }
        .textCase(nil)
        .padding(.horizontal, Tokens.Spacing.s6)
        .listRowInsets(EdgeInsets())
        .background(colors.surface)
    }
}

/// One task as a card of flow 9: the checkbox, the line with where it comes
/// from under it, and at the end its repeat, reminder, date and priority.
struct TaskRow: View {
    let task: TaskEntry
    var isSelected = false
    let onToggle: () -> Void
    let onDate: () -> Void

    @Environment(\.inkColors) private var colors
    /// The box grows with the text, up to 36.
    @ScaledMetric(relativeTo: .body) private var box: CGFloat = 22

    private var overdue: Bool {
        guard !task.done, let day = TasksModel.day(task) else { return false }
        return day < DayString.today
    }

    private var dueColor: Color {
        guard !task.done, let day = TasksModel.day(task) else { return colors.onSurfaceMuted }
        if day < DayString.today { return colors.danger }
        if day == DayString.today { return colors.accent }
        return colors.onSurface
    }

    private var priorityColor: Color {
        switch task.priority {
        case 1, 2: colors.danger
        case 3: colors.warning
        default: Tokens.Ink.inkBlue
        }
    }

    /// "School · Physics lab, line 19": the folder, then the note or file.
    private var whereText: String {
        let folder = LibraryPath.lastComponent(LibraryPath.parent(task.path))
        // todo.txt keeps its extension, as in the sidebar.
        let stem = task.source == .todotxt ? LibraryPath.lastComponent(task.path) : LibraryPath.stem(task.path)
        let file = task.source == .notebook ? stem : KL.tr("\(stem), line \(task.line + 1)")
        return folder.isEmpty ? file : folder + " · " + file
    }

    private var kindIcon: String {
        switch task.source {
        case .notebook: "pencil.tip"
        case .markdown: "doc.text"
        case .todotxt: "doc.plaintext"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack(spacing: Tokens.Spacing.s2) {
            Button(action: onToggle) {
                Group {
                    if task.done {
                        RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                            .fill(colors.accent)
                            .overlay(Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(colors.onAccent))
                    } else {
                        RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                            .strokeBorder(colors.outlineStrong, lineWidth: 2)
                    }
                }
                .frame(width: min(box, 36), height: min(box, 36))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Notebook checkboxes tick on their page (NotebookTasks), so they
            // toggle here too (LRN-01).
            .accessibilityLabel(Text(k: task.done ? "Mark as not done" : "Mark as done"))
            VStack(alignment: .leading, spacing: 1) {
                // A checkbox whose label is only handwriting has no text yet.
                (Text(verbatim: task.text.isEmpty && task.source == .notebook ? CanvasL10n.tr("Checkbox") : task.text)
                    + Text(verbatim: task.tags.prefix(2).map { " #" + $0 }.joined()).foregroundColor(colors.accent))
                    .font(.body)
                    .foregroundStyle(task.done ? colors.onSurfaceMuted : colors.onSurface)
                    .strikethrough(task.done && KnowledgeSettings.shared.strikeChecked)
                Label { Text(verbatim: whereText).lineLimit(wrappingAtLargeSizes: 1) } icon: { Image(systemName: kindIcon) }
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .labelStyle(.titleAndIcon)
            }
            .padding(.vertical, 6)
            Spacer(minLength: Tokens.Spacing.s2)
            ViewThatFits(in: .horizontal) {
                trailing
                VStack(alignment: .trailing, spacing: 2) { trailing }
            }
            .font(.footnote.weight(.medium))
        }
        .padding(.leading, Tokens.Spacing.s1)
        .padding(.trailing, Tokens.Spacing.s3)
        .frame(minHeight: 60)
        .background(shape.fill(isSelected ? colors.accentContainer.opacity(0.45) : colors.surfaceRaised))
        .overlay { if isSelected { shape.strokeBorder(colors.accent, lineWidth: 1.5) } }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var trailing: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if let rule = task.recurrence {
                Label { Text(verbatim: Recurrence.display(rule)) } icon: { Image(systemName: "repeat") }
                    .foregroundStyle(colors.onSurfaceMuted)
                    .labelStyle(.titleAndIcon)
            }
            if let reminder = task.reminder {
                Label { Text(verbatim: TaskDates.time(reminder)).foregroundStyle(colors.onSurface) } icon: {
                    // Swings when the reminder was just set (design/motion.md, "Reminder").
                    Image(systemName: "bell")
                        .foregroundStyle(colors.accent)
                        .inkBellSwing(ReminderBell.shared.task == task.id ? ReminderBell.shared.count : 0)
                }
                .labelStyle(.titleAndIcon)
            }
            Button(action: onDate) {
                if let day = TasksModel.day(task) {
                    Label { Text(verbatim: TaskDates.display(day)) } icon: { Image(systemName: "calendar") }
                        .foregroundStyle(dueColor)
                        .fontWeight(overdue || day == DayString.today ? .semibold : .medium)
                } else {
                    Label { Text(k: "Add date") } icon: { Image(systemName: "calendar") }
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .labelStyle(.titleAndIcon)
            .buttonStyle(.plain)
            .disabled(task.source == .notebook)
            if task.priority > 0 {
                Image(systemName: "flag.fill")
                    .font(.caption)
                    .foregroundStyle(priorityColor)
                    .frame(width: 18)
                    .accessibilityLabel(Text(verbatim: FilterBar.priorityTitle(task.priority)))
            } else {
                Color.clear.frame(width: 18, height: 1)
            }
        }
        .lineLimit(1)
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
