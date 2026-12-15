// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The Tasks screen of flow 9 (LRN-02): every open task of the library in
// the groups Overdue, Today, Tomorrow, This week, Later and No date, with filters on
// source, folder, tag and priority (each with its counts), saved views, a
// panel with the task as it stands in its file or on its page, and the date
// and reminder picker at the task.

/// The tasks of one screen, loaded off the main thread.
@MainActor
@Observable
final class TasksModel {
    let library: LibraryBackend
    var filters = TaskFilters()
    var includeDone = false
    var list: LumenTaskList?
    var chosenView: SavedTaskView?
    /// Flow 9: the rows of a group by date (the default) or by priority first.
    var byPriority = false
    private(set) var tasks: [TaskEntry] = []
    private(set) var isLoading = false
    var errorMessage: String?
    /// Pages of handwritten tasks, as their rows learn them ("p. 47").
    var pageNumbers: [String: Int] = [:]

    init(library: LibraryBackend, filters: TaskFilters = TaskFilters()) {
        self.library = library
        self.filters = filters
    }

    func load() async {
        guard let knowledge = library.knowledge else { return }
        isLoading = true
        var query = TaskQuery()
        query.includeDone = list != nil || includeDone
        let found = await Task.detached { try? knowledge.tasks(query) }.value
        tasks = found ?? []
        isLoading = false
    }

    var visible: [TaskEntry] {
        let today = DayString.today
        return tasks.filter { task in
            filters.matches(task) && (list?.contains(task, today: today, includeDone: includeDone) ?? true)
        }
    }

    /// Every open task, unfiltered: the counts of the menus and the sidebar.
    var openAll: [TaskEntry] { tasks.filter { !$0.done } }

    enum Group: String, CaseIterable, Identifiable {
        case overdue, today, tomorrow, week, later, noDate, done
        var id: String { rawValue }

        var title: String {
            switch self {
            case .overdue: KL.tr("Overdue")
            case .today: KL.tr("Today")
            case .tomorrow: KL.tr("Tomorrow")
            case .week: KL.tr("This week")
            case .later: KL.tr("Later")
            case .noDate: KL.tr("No date")
            // "Done today" needs the day a task was checked off, which the core doesn't give yet.
            case .done: KL.tr("Done")
            }
        }
    }

    /// The date a task is sorted by: due, then scheduled, then start.
    nonisolated static func day(_ task: TaskEntry) -> String? {
        task.due ?? task.scheduled ?? task.start
    }

    static func group(_ task: TaskEntry, today: String) -> Group {
        if task.done { return .done }
        guard let day = day(task) else { return .noDate }
        if day < today { return .overdue }
        if day == today { return .today }
        // Tomorrow on its own, then the rest of the coming week (f9_tasks: Tomorrow, This week).
        if day == DayString.adding(days: 1, to: today) { return .tomorrow }
        if day <= DayString.adding(days: 7, to: today) { return .week }
        return .later
    }

    struct GroupSection: Identifiable {
        var group: Group
        var tasks: [TaskEntry]
        var id: Group { group }
    }

    private static func rank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .high: 0
        case .medium: 1
        case .low: 2
        case .none: 3
        }
    }

    var groups: [GroupSection] {
        let today = DayString.today
        let byPriority = byPriority
        let sorted = visible.sorted { a, b in
            let da = Self.day(a) ?? "9999", db = Self.day(b) ?? "9999"
            let pa = Self.rank(TaskPriority(a)), pb = Self.rank(TaskPriority(b))
            if byPriority, pa != pb { return pa < pb }
            if da != db { return da < db }
            let ra = a.reminder ?? "99", rb = b.reminder ?? "99"
            if ra != rb { return ra < rb }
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
    var sourceCount: Int { Set(openAll.map(\.path)).count }

    static func openSummary(count: Int, sources: Int) -> String {
        if sources == 0 { return KL.tr("\(count) open") }
        if sources == 1 { return KL.tr("\(count) open, from one source") }
        return KL.tr("\(count) open, from \(sources) notes and files")
    }

    var isFiltered: Bool { !filters.isEmpty }

    /// Days that have open tasks, for the dots of the picker's month.
    var busyDays: Set<String> { Set(openAll.compactMap(Self.day)) }

    // MARK: Filter menus

    /// The folders, tags and projects of the library's tasks, with how
    /// many open tasks each has.
    var folderOptions: [String] {
        Array(Set(tasks.map(TaskFilters.folder).filter { !$0.isEmpty })).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var tagOptions: [String] {
        let all = Set(tasks.flatMap(TaskText.tokens))
        func rank(_ t: String) -> Int { t.hasPrefix("#") ? 0 : t.hasPrefix("+") ? 1 : 2 }
        return all.sorted { a, b in
            rank(a) != rank(b) ? rank(a) < rank(b) : a.localizedStandardCompare(b) == .orderedAscending
        }
    }

    func count(_ match: (TaskEntry) -> Bool) -> Int { openAll.filter(match).count }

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
            if let reminder = fields.reminder, reminder != task.reminder {
                ReminderBell.shared.ring(task.id)
                Task { _ = await ReminderScheduler.shared.requestPermission(); await ReminderScheduler.shared.refreshPermission() }
            }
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

    struct Draft {
        let title: String
        let due: String
        let time: String?
        let repeatRule: String?
        let tokens: [String]

        nonisolated init(_ text: String, lang: String, now: Date = .now) {
            let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let match = KnowledgeCore.parseNaturalDate(input, lang: lang, nowMs: now.epochMs)
            due = match?.date ?? DayString.today
            time = match?.time
            let repeatChoice = TaskRepeat(rule: match?.recurrence)
            repeatRule = repeatChoice == .custom ? nil : repeatChoice.rule(for: .todotxt)
            tokens = KnowledgeCore.todoSpans(input, today: DayString.today).compactMap { span in
                guard ["project", "context", "tag"].contains(span.kind),
                      let range = Range(span.range, in: input) else { return nil }
                return String(input[range])
            }
            guard let match, repeatChoice != .custom, let range = Range(match.range, in: input) else {
                title = input
                return
            }
            let phrase = String(input[range])
            let middle = Self.interveningText(phrase, match: match, lang: lang, now: now)
            let parts = [String(input[..<range.lowerBound]), middle, String(input[range.upperBound...])]
            let result = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
            title = tokens.allSatisfy { result.contains($0) } ? result : input
        }

        // Core returns a single enclosing UTF-16 range, even for "tomorrow call Sam at 5pm".
        // Ask it for the two spans separately before removing anything between them.
        nonisolated private static func interveningText(_ phrase: String, match: NaturalDateMatch, lang: String, now: Date) -> String {
            guard match.time != nil else { return "" }
            for split in phrase.indices.lazy.filter({ phrase[$0].isWhitespace }).prefix(8) {
                let left = String(phrase[..<split])
                guard let first = KnowledgeCore.parseNaturalDate(left, lang: lang, nowMs: now.epochMs),
                      first.start == 0, first.end == left.utf16.count else { continue }
                let right = String(phrase[split...])
                guard let second = KnowledgeCore.parseNaturalDate(right, lang: lang, nowMs: now.epochMs),
                      second.end == right.utf16.count, let span = Range(second.range, in: right) else { continue }
                let date = first.time == nil ? first : second
                let time = first.time == nil ? second : first
                guard date.time == nil, date.date == match.date, time.time == match.time else { continue }
                return String(right[..<span.lowerBound])
            }
            return ""
        }

        var line: String {
            var result = title
            if let time { result += " rem:" + due + "T" + time }
            if let repeatRule { result += " rec:" + repeatRule }
            return result
        }
    }

    func quickAdd(_ draft: Draft) async -> Bool {
        guard let knowledge = library.knowledge, let line = taskLine(draft.line, due: draft.due) else { return false }
        let path = KnowledgeSettings.shared.todoPath
        do {
            try await Task.detached(priority: .userInitiated) { try knowledge.todoAdd(path, text: line) }.value
        } catch {
            errorMessage = error.userMessage
            return false
        }
        await load()
        if draft.time != nil {
            Task {
                _ = await ReminderScheduler.shared.requestPermission()
                await ReminderScheduler.shared.refreshPermission()
                await ReminderScheduler.shared.reschedule(library: library)
            }
        }
        return true
    }

    /// A new task goes into todo.txt, with its due date (LRN-13).
    @discardableResult
    func addTask(_ text: String, due: String?) -> Bool {
        guard let knowledge = library.knowledge else { return false }
        guard let line = taskLine(text, due: due) else { return false }
        do {
            try knowledge.todoAdd(KnowledgeSettings.shared.todoPath, text: line)
            Task { await load() }
            return true
        } catch {
            errorMessage = error.userMessage
            return false
        }
    }

    private func taskLine(_ text: String, due: String?) -> String? {
        var line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }
        if KnowledgeSettings.shared.todoCreationDate { line = DayString.today + " " + line }
        if let due { line += " due:" + due }
        return line
    }

    /// The line of a Markdown or todo.txt task as it stands in its file.
    func rawLine(_ task: TaskEntry) -> String? {
        Self.rawLine(task, library: library)
    }

    nonisolated static func rawLine(_ task: TaskEntry, library: LibraryBackend) -> String? {
        guard task.source != .notebook, let note = try? KnowledgeText.open(library, path: task.path) else { return nil }
        let text = note.text() as NSString
        return MarkdownText.rangeOfLine(task.line, in: text).map { text.substring(with: $0) }
    }
}

/// The Tasks screen. `savedView` opens one of the saved filters.
struct TasksScreen: View {
    let library: LibraryBackend
    var savedView: SavedTaskView?
    let onOpen: (TaskEntry) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var screenTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(LibraryStore.self) private var store
    @State private var model: TasksModel?
    @State private var selected: TaskEntry?
    @State private var dating: TaskEntry?
    @State private var showingList = false
    @State private var taskFile: LumenTaskFile?
    @State private var adding = false
    @State private var saving = false
    /// Flow 9: Later and No date start folded.
    @State private var folded: Set<TasksModel.Group> = [.later, .noDate]
    @State private var reminders = ReminderScheduler.shared
    @State private var permissionBannerClosed = false

    /// The Lumen Tasks place (`LumenFlags.tasks`, off by default): the large title, the quick add, the tasks in
    /// grouped cards with round checkboxes and date and reminder chips, the Lumen empty state. Same model, same calls.
    private var lumen: Bool { LumenFlags.shared.tasks }

    var body: some View {
        Group {
            if let model {
                if lumen, savedView == nil {
                    GeometryReader { proxy in
                        let beside = sizeClass != .compact && proxy.size.width >= 760
                        HStack(spacing: 0) {
                            if beside || !showingList {
                                LumenTaskLists(model: model, selected: model.chosenView == nil ? model.list : nil) { list, view in
                                    model.list = list
                                    model.chosenView = view
                                    model.filters = view.map(TaskFilters.init(view:)) ?? TaskFilters()
                                    model.includeDone = false
                                    selected = nil
                                    folded = list == .all ? [.later, .noDate] : []
                                    showingList = true
                                } open: { taskFile = $0 }
                                .frame(width: beside ? 296 : nil)
                            }
                            if beside || showingList {
                                content(model, back: !beside)
                            }
                        }
                    }
                    .sheet(item: $taskFile, onDismiss: { Task { await model.load() } }) { file in
                        NavigationStack {
                            Group {
                                switch file {
                                case .todo: TodoTxtScreen(library: library, path: file.path)
                                case .calendar: CalendarTxtScreen(library: library, path: file.path)
                                }
                            }
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    InkBarButton { taskFile = nil } label: { Text(k: "Done") }
                                }
                            }
                        }
                        .inkThemed()
                    }
                } else {
                    content(model)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(lumen ? colors.surfaceGrouped : colors.surface)
        .task {
            if model == nil {
                let initial = TasksModel(library: library, filters: savedView.map(TaskFilters.init(view:)) ?? TaskFilters())
                if lumen, savedView == nil { initial.list = .all }
                model = initial
            }
            await model?.load()
            await reminders.refreshPermission()
        }
        .onChange(of: store.revision) { _, _ in Task { await model?.load() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await reminders.refreshPermission() } }
        }
    }

    @ViewBuilder
    private func content(_ model: TasksModel, back: Bool = false) -> some View {
        VStack(spacing: 0) {
            if back {
                InkTapArea { showingList = false } label: {
                    Label { Text(verbatim: LumenTasksStrings.tr("Lists")) } icon: { Image(systemName: "chevron.backward") }
                        .foregroundStyle(colors.accent).frame(minHeight: Tokens.Size.hitTarget)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Tokens.Spacing.s4)
            }
            header(model)
            if reminders.notificationsDenied, !permissionBannerClosed {
                NotificationsOffBanner { permissionBannerClosed = true }
                    .padding(.horizontal, Tokens.Spacing.s6)
                    .padding(.top, Tokens.Spacing.s3)
            }
            if lumen {
                LumenTaskQuickAdd(onAdd: model.quickAdd)
                    .padding(.horizontal, sizeClass == .compact ? Tokens.Spacing.s4 : Tokens.Spacing.s6)
                    .padding(.top, Tokens.Spacing.s3)
            }
            FilterBar(model: model, compact: selected != nil && sizeClass != .compact, lumen: lumen)
            if model.groups.isEmpty, !model.isLoading, lumen {
                LumenTasksEmpty(
                    title: Text(k: model.isFiltered ? "No open tasks match" : "Nothing left to do"),
                    message: Text(k: model.isFiltered ? "Try another filter, or clear them." : "New checkboxes in your notes show up here."),
                    clearFilters: model.isFiltered ? { model.filters = TaskFilters() } : nil
                )
            } else if model.groups.isEmpty, !model.isLoading {
                InkEmptyState(
                    systemImage: "checklist",
                    title: Text(k: model.isFiltered ? "No open tasks match" : "Nothing left to do"),
                    message: Text(k: model.isFiltered ? "Try another filter, or clear them." : "New checkboxes in your notes show up here."),
                    primary: model.isFiltered
                        ? .init(title: "Clear filters", identifier: "tasks.clearFilters") { model.filters = TaskFilters() }
                        : nil
                )
                .frame(maxHeight: .infinity)
            } else {
                list(model)
            }
        }
        .inspector(isPresented: Binding(get: { selected != nil && sizeClass != .compact }, set: { if !$0 { selected = nil } })) {
            if let task = selected {
                TaskPanel(task: current(task, in: model), model: model, onOpen: onOpen,
                          isDating: panelDating(task), picker: AnyView(picker(current(task, in: model), model: model)),
                          onClose: { selected = nil })
                    .inspectorColumnWidth(min: 300, ideal: 360, max: 440)
            }
        }
        .sheet(item: Binding(get: { sizeClass == .compact ? selected : nil }, set: { selected = $0 })) { task in
            NavigationStack {
                TaskPanel(task: current(task, in: model), model: model, onOpen: { selected = nil; onOpen($0) },
                          isDating: panelDating(task), picker: AnyView(picker(current(task, in: model), model: model)),
                          onClose: { selected = nil })
            }
            .presentationDetents([.medium, .large])
            .inkThemed()
        }
        .sheet(isPresented: $saving) {
            SaveTaskViewSheet(filters: model.filters, existing: savedView ?? model.chosenView,
                              count: { filters in model.count(filters.matches) })
                .inkThemed()
        }
        .inkAlert(
            Text(k: "Something went wrong"),
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            message: Text(verbatim: model.errorMessage ?? ""),
            actions: [InkAlertAction(Text(k: "OK"), role: .cancel)]
        )
    }

    /// The panel's Date: the picker beside the panel.
    private func panelDating(_ task: TaskEntry) -> Binding<Bool> {
        Binding(get: { dating?.id == task.id }, set: { on in dating = on ? task : nil })
    }

    /// The task as last loaded, so the panel follows a change made in it.
    private func current(_ task: TaskEntry, in model: TasksModel) -> TaskEntry {
        model.tasks.first { $0.id == task.id } ?? task
    }

    private func list(_ model: TasksModel) -> some View {
        List {
            ForEach(model.groups) { entry in
                Section {
                    ForEach(folded.contains(entry.group) ? [] : entry.tasks) { task in
                        TaskRow(task: task, isSelected: selected?.id == task.id, compact: selected != nil && sizeClass != .compact,
                                pageNumber: model.pageNumbers[task.id],
                                notificationsOff: reminders.notificationsDenied,
                                onToggle: { model.setDone(task, !task.done) },
                                onDate: { dating = task },
                                onPage: { model.pageNumbers[task.id] = $0 },
                                isDating: Binding(get: { dating?.id == task.id && selected?.id != task.id },
                                                  set: { if !$0 { dating = nil } }),
                                datePicker: { AnyView(picker(task, model: model)) },
                                lumen: lumen)
                            .contentShape(Rectangle())
                            .onTapGesture { selected = selected?.id == task.id ? nil : task }
                            .accessibilityAction(named: Text(k: "Show the task")) { selected = task }
                            .swipeActions(edge: .trailing) {
                                if entry.group == .overdue {
                                    InkBarButton { model.moveToToday(task) } label: { KLabel("Move to today", systemImage: "calendar") }
                                        .tint(colors.accent)
                                }
                            }
                            .swipeActions(edge: .leading) {
                                InkBarButton { model.setDone(task, !task.done) } label: {
                                    KLabel(task.done ? "Not done" : "Done", systemImage: "checkmark")
                                }
                                .tint(colors.success)
                            }
                            // Lumen: the group's tasks in one raised card with hairlines between them (board `pl-tlist`).
                            .listRowBackground(lumen ? colors.surfaceRaised : Color.clear)
                            .listRowSeparator(lumen ? .visible : .hidden)
                            .listRowSeparatorTint(TaskRowTokens.divider(colors))
                            .listRowInsets(lumen
                                ? EdgeInsets(top: 3, leading: 12, bottom: 3, trailing: 12)
                                : EdgeInsets(top: 3, leading: Tokens.Spacing.s6, bottom: 3, trailing: Tokens.Spacing.s6))
                    }
                } header: {
                    GroupHeader(group: entry.group, count: entry.tasks.count, isFolded: folded.contains(entry.group),
                                canMove: !entry.tasks.isEmpty, lumen: lumen) {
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
        .modifier(TaskListStyle(lumen: lumen))
        .scrollContentBackground(.hidden)
        .refreshable { await model.load() }
    }

    @ViewBuilder
    private func picker(_ task: TaskEntry, model: TasksModel) -> some View {
        if lumen {
            LumenLibraryRead(load: { TasksModel.rawLine(task, library: $0) }) { line in
                datePicker(task, model: model, raw: line)
            }
            .id(task)
        } else {
            datePicker(task, model: model, raw: model.rawLine(task))
        }
    }

    private func datePicker(_ task: TaskEntry, model: TasksModel, raw: String?) -> some View {
        let dataview = KnowledgeSettings.shared.taskSyntax == "dataview"
        return TaskDatePicker(
            title: TaskText.display(task.text), fields: TaskFieldValues(task), source: task.source, busyDays: model.busyDays,
            fileLabel: task.source == .todotxt ? KL.tr("Written to todo.txt as") : KL.tr("Written to the file as"),
            preview: { fields in raw.map { TaskLineWriter.written($0, source: task.source, fields: fields, dataview: dataview) } },
            onDone: { fields in
                dating = nil
                if fields != TaskFieldValues(task) { model.setFields(task, fields) }
            },
            onCancel: { dating = nil }
        )
        .presentationCompactAdaptation(.sheet)
        // Full height on an iPhone: at half height the quick days under the month (f9_date_picker's order) sat under
        // the pinned Clear and Done, out of reach without a scroll (r16). The iPad shows it as a popover.
        .presentationDetents([.large])
        .inkThemed()
    }

    private func header(_ model: TasksModel) -> some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: savedView?.name ?? model.chosenView?.name ?? model.list?.title ?? KL.tr("Tasks"))
                    .font(lumen ? .largeTitle.bold() : .title.bold())
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: subtitle(model))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer()
            // Flow 9: Save view while a filter is on; a saved view keeps a
            // way to rename or delete it.
            if savedView != nil || model.chosenView != nil {
                InkButton(variant: .secondary) { saving = true } label: { KLabel("Edit view", systemImage: "bookmark") }
                    .accessibilityIdentifier("tasks.editView")
            } else if model.isFiltered {
                InkButton(variant: .secondary) { saving = true } label: { KLabel("Save view", systemImage: "bookmark") }
                    .accessibilityIdentifier("tasks.saveView")
            }
            // As in the prototype: the magnifier opens Search.
            InkButton(variant: .secondary) { store.sectionRequest = .search } label: {
                Image(systemName: "magnifyingglass")
            }
            .accessibilityLabel(Text(k: "Search"))
            .accessibilityIdentifier("tasks.search")
            InkButton(variant: .primary) { adding = true } label: {
                // Lumen: "New task" on one line; the title and its count wrap beside it instead (review 3: the Arabic
                // button broke over two lines on an iPhone). At the accessibility sizes it may wrap as before.
                KLabel("New task", systemImage: "plus")
                    .fixedSize(horizontal: lumen && !screenTypeSize.isAccessibilitySize, vertical: false)
            }
                .accessibilityIdentifier("tasks.new")
                .popover(isPresented: $adding, arrowEdge: .top) {
                    NewTaskPopover { text, due in
                        adding = false
                        model.addTask(text, due: due)
                    } onCancel: {
                        adding = false
                    }
                    .presentationCompactAdaptation(.sheet)
                    .inkThemed()
                }
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s3)
        // Lumen: the title stands on the grouped ground without a rule under it.
        .overlay(alignment: .bottom) { if !lumen { Rectangle().fill(TaskRowTokens.divider(colors)).frame(height: 1) } }
    }

    /// "11 open, from 6 notes and files", "4 open, filtered" or "Saved view · 3 open".
    private func subtitle(_ model: TasksModel) -> String {
        if model.list == .done { return L10n.number(model.visible.count) }
        if savedView != nil || model.chosenView != nil { return KL.tr("Saved view · \(model.openCount) open") }
        if model.isFiltered { return KL.tr("\(model.openCount) of \(model.openAll.count) open, filtered") }
        if model.list != nil {
            let open = model.visible.filter { !$0.done }
            return TasksModel.openSummary(count: open.count, sources: Set(open.map(\.path)).count)
        }
        return TasksModel.openSummary(count: model.openAll.count, sources: model.sourceCount)
    }
}

/// The task list's style: plain as before, or Lumen's grouped cards (inset, rounded).
private struct TaskListStyle: ViewModifier {
    let lumen: Bool

    func body(content: Content) -> some View {
        if lumen {
            content.listStyle(.insetGrouped)
        } else {
            content.listStyle(.plain)
        }
    }
}

// MARK: - New task

/// New task (flow 9): a line for todo.txt with Today, Tomorrow or No date.
private struct NewTaskPopover: View {
    let onAdd: (String, String?) -> Void
    let onCancel: () -> Void

    @State private var text = ""
    @State private var due: String? = DayString.today
    @FocusState private var focused: Bool
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(k: "New task").font(.headline).accessibilityAddTraits(.isHeader)
            InkTextField(Text(k: "Name"), text: $text, focus: $focused)
                .onSubmit(add)
                .accessibilityIdentifier("tasks.new.field")
            HStack(spacing: Tokens.Spacing.s2) {
                choice(KL.tr("Today"), DayString.today)
                choice(KL.tr("Tomorrow"), DayString.adding(days: 1, to: DayString.today))
                choice(KL.tr("No date"), nil)
            }
            Text(k: "Goes to \(KnowledgeSettings.shared.todoPath) in your library. To add a task to a note, write a checkbox in the note.")
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                InkButton(variant: .secondary, action: onCancel) { Text(k: "Cancel") }
                InkButton(variant: .primary, action: add) { Text(k: "Add task") }
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("tasks.new.add")
            }
        }
        .padding(Tokens.Spacing.s6)
        .frame(width: 380)
        .onAppear { focused = true }
    }

    private func add() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        onAdd(text, due)
    }

    private func choice(_ title: String, _ day: String?) -> some View {
        let on = due == day
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        return InkTapArea { due = day } label: {
            Text(verbatim: title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(on ? colors.onAccentContainer : colors.onSurface)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: 36)
                .inkSelected(on, in: shape, unselectedFill: colors.surfaceRaised)
                .overlay { if !on { shape.strokeBorder(colors.outlineStrong, lineWidth: 1) } }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Filters

private struct FilterBar: View {
    @Bindable var model: TasksModel
    /// Beside the panel the chips lose their carets and "All sources" says "Sources".
    var compact: Bool
    /// Lumen (`LumenFlags.tasks`): on a compact width the order is said in the sort menu, not beside it, so the
    /// chips keep their room.
    var lumen = false

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    enum Menu: String { case sources, folder, tag, priority }
    @State private var open: Menu?
    @Environment(\.layoutDirection) private var layoutDirection

    /// The chips without carets and "Sources" for "All sources": beside the panel, and in Lumen on a compact width,
    /// where the third filter was cut to half its icon (review 3).
    private var narrow: Bool { compact || (lumen && sizeClass == .compact) }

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
            trailing
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s2)
    }

    @ViewBuilder
    private var trailing: some View {
        if model.isFiltered {
            // Flow 9: how many of all the open tasks the filters show.
            Text(k: "\(model.openCount) of \(model.openAll.count)")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(wrappingAtLargeSizes: 1)
                .accessibilityIdentifier("tasks.filterCount")
        } else if lumen, sizeClass == .compact {
            // Lumen, compact width: the sort menu with the order that is on checked.
            InkMenuButton {
                InkMenuItemButton { model.byPriority = false } label: {
                    Label { Text(k: "Sorted by date") } icon: { Image(systemName: model.byPriority ? "calendar" : "checkmark") }
                }
                .accessibilityIdentifier("tasks.sort.date")
                InkMenuItemButton { model.byPriority = true } label: {
                    Label { Text(k: "Sorted by priority") } icon: { Image(systemName: model.byPriority ? "checkmark" : "flag") }
                }
                .accessibilityIdentifier("tasks.sort.priority")
            } label: {
                sortIcon
            }
            .accessibilityLabel(Text(k: "Change sort order"))
            .accessibilityValue(Text(k: model.byPriority ? "Sorted by priority" : "Sorted by date"))
            .accessibilityIdentifier("tasks.sort")
        } else {
            HStack(spacing: Tokens.Spacing.s2) {
                // Flow 9: how the rows of a group are ordered.
                Text(k: model.byPriority ? "Sorted by priority" : "Sorted by date")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
                InkTapArea {
                    model.byPriority.toggle()
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
                        .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(k: "Change sort order"))
                .accessibilityValue(Text(k: model.byPriority ? "Sorted by priority" : "Sorted by date"))
            }
        }
    }

    /// The sort button's look: the arrows in a raised box.
    private var sortIcon: some View {
        Image(systemName: "arrow.up.arrow.down")
            .font(.subheadline)
            .foregroundStyle(colors.onSurface)
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) {
                chip(.sources, label: sourcesLabel, icon: "square.stack.3d.up", active: !model.filters.sources.isEmpty,
                     clear: { model.filters.sources = [] }) {
                    FilterMenu(title: KL.tr("Show tasks from"), options: TaskSource.menuOrder.map { source in
                        .init(id: source.rawValue, label: TaskFilters.sourceTitle(source), isOn: model.filters.sources.contains(source),
                              count: model.count { $0.source == source }) {
                            model.filters.sources.formSymmetricDifference([source])
                        }
                    })
                }
                chip(.folder, label: setLabel(model.filters.folders, base: KL.tr("Folder"), many: { KL.tr("\($0) folders") }),
                     icon: "folder", active: !model.filters.folders.isEmpty, clear: { model.filters.folders = [] }) {
                    FilterMenu(title: KL.tr("Folder"), options: model.folderOptions.map { folder in
                        .init(id: folder, label: folder, isOn: model.filters.folders.contains(folder),
                              count: model.count { TaskFilters.folder($0) == folder }) {
                            model.filters.folders.formSymmetricDifference([folder])
                        }
                    }, empty: KL.tr("Tasks in the top of the library have no folder."))
                }
                chip(.tag, label: setLabel(model.filters.tags, base: KL.tr("Tag"), many: { KL.tr("\($0) tags") }),
                     icon: "number", active: !model.filters.tags.isEmpty, clear: { model.filters.tags = [] }) {
                    FilterMenu(title: KL.tr("Tags and projects"), options: model.tagOptions.map { tag in
                        .init(id: tag, label: tag, isOn: model.filters.tags.contains(tag),
                              count: model.count { TaskText.tokens($0).contains(tag) }) {
                            model.filters.tags.formSymmetricDifference([tag])
                        }
                    }, empty: KL.tr("No tags or projects on your tasks yet."))
                }
                chip(.priority, label: priorityLabel, icon: "flag", active: !model.filters.priorities.isEmpty,
                     clear: { model.filters.priorities = [] }) {
                    FilterMenu(title: KL.tr("Priority"), options: TaskPriority.allCases.map { priority in
                        .init(id: priority.rawValue, label: priority.longTitle, isOn: model.filters.priorities.contains(priority),
                              count: model.count { TaskPriority($0) == priority },
                              flag: priority == .none ? nil : PriorityFlag.color(priority, colors)) {
                            model.filters.priorities.formSymmetricDifference([priority])
                        }
                    })
                }
                if model.list != .done {
                    InkChip(Text(k: "Show done"), isOn: Binding(get: { model.includeDone }, set: {
                        model.includeDone = $0
                        if model.list == nil { Task { await model.load() } }
                    }))
                }
                if model.isFiltered {
                    // The 44 pt height inside the tap area, so the button itself is that tall (r20b: 18 pt).
                    InkTapArea { model.filters = TaskFilters() } label: {
                        Text(k: "Clear")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.accent)
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("tasks.clear")
                }
            }
            .padding(.vertical, Tokens.Spacing.s1)
        }
        // Lumen, compact width: the row fades out at its end, so a chip at the edge reads as more to scroll to.
        .mask {
            if lumen, sizeClass == .compact {
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear],
                                   startPoint: layoutDirection == .rightToLeft ? .trailing : .leading,
                                   endPoint: layoutDirection == .rightToLeft ? .leading : .trailing)
                        .frame(width: 24)
                }
            } else {
                Rectangle()
            }
        }
    }

    private var sourcesLabel: String {
        let sources = model.filters.sources
        if sources.isEmpty { return narrow ? KL.tr("Sources") : KL.tr("All sources") }
        if sources.count == 1, let one = sources.first { return KL.tr("From \(TaskFilters.sourceTitle(one))") }
        return KL.tr("\(sources.count) sources")
    }

    private var priorityLabel: String {
        let set = model.filters.priorities
        if set.isEmpty { return KL.tr("Priority") }
        if set.count == 1, let one = set.first { return one.longTitle }
        return KL.tr("\(set.count) priorities")
    }

    private func setLabel(_ set: Set<String>, base: String, many: (Int) -> String) -> String {
        if set.isEmpty { return base }
        if set.count == 1, let one = set.first { return one }
        return many(set.count)
    }

    /// A filter chip of flow 9: icon, name and a caret on the raised
    /// surface; on the accent container with a clear button while it filters.
    private func chip<Content: View>(_ which: Menu, label: String, icon: String, active: Bool, clear: @escaping () -> Void,
                                     @ViewBuilder content: @escaping () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        return HStack(spacing: 0) {
            InkTapArea { open = open == which ? nil : which } label: {
                HStack(spacing: 6) {
                    Image(systemName: icon).font(.footnote)
                    Text(verbatim: label).lineLimit(wrappingAtLargeSizes: 1)
                    if !active && !narrow {
                        Image(systemName: "chevron.down").font(.caption2).foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .padding(.leading, Tokens.Spacing.s3)
                .padding(.trailing, active ? Tokens.Spacing.s1 : Tokens.Spacing.s3)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .accessibilityValue(Text(verbatim: active ? label : ""))
            .accessibilityHint(Text(k: "Shows the choices"))
            .accessibilityIdentifier("tasks.filter.\(which.rawValue)")
            .popover(isPresented: Binding(get: { open == which }, set: { if !$0 { open = nil } }), arrowEdge: .top) {
                content()
                    .presentationCompactAdaptation(.popover)
                    .inkThemed()
            }
            if active {
                InkTapArea(action: clear) {
                    Image(systemName: "xmark").font(.caption2.weight(.bold))
                        .frame(width: 28, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(k: "Clear \(label)"))
            }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(active ? colors.onAccentContainer : colors.onSurface)
        .inkSelected(active, in: shape, unselectedFill: colors.surfaceRaised)
        .overlay { if !active { shape.strokeBorder(colors.outlineStrong, lineWidth: 1) } }
    }
}

extension TaskSource {
    /// The order of the prototype's sources menu.
    static let menuOrder: [TaskSource] = [.notebook, .markdown, .todotxt]
}

/// A chip's menu (flow 9, Filters A1): its title, then each choice with a
/// checkbox and how many open tasks it has.
private struct FilterMenu: View {
    struct Option: Identifiable {
        let id: String
        let label: String
        let isOn: Bool
        let count: Int
        var flag: Color? = nil
        let toggle: () -> Void
    }

    let title: String
    let options: [Option]
    var empty: String? = nil

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.bottom, Tokens.Spacing.s1)
                    .accessibilityAddTraits(.isHeader)
                if options.isEmpty, let empty {
                    Text(verbatim: empty)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(options) { option in
                    InkTapArea(action: option.toggle) {
                        HStack(spacing: Tokens.Spacing.s3) {
                            Image(systemName: option.isOn ? "checkmark.square.fill" : "square")
                                .font(.body)
                                .foregroundStyle(option.isOn ? colors.accent : colors.outlineStrong)
                            if let flag = option.flag {
                                Image(systemName: "flag.fill").font(.caption).foregroundStyle(flag)
                            }
                            Text(verbatim: option.label)
                                .font(.subheadline.weight(option.isOn ? .semibold : .regular))
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(wrappingAtLargeSizes: 1)
                            Spacer(minLength: Tokens.Spacing.s4)
                            Text(option.count, format: .number.locale(AppSettings.shared.locale))
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .padding(.horizontal, Tokens.Spacing.s3)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .inkSelected(option.isOn, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(option.isOn ? .isSelected : [])
                    .accessibilityIdentifier("tasks.filter.option.\(option.id)")
                }
            }
            .padding(Tokens.Spacing.s2)
        }
        .frame(minWidth: 240, idealWidth: 260)
        .frame(maxHeight: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Rows and panel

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
    var canMove = true
    /// Lumen: over its card on the grouped ground, without a band of its own.
    var lumen = false
    let onToggle: () -> Void
    let onMoveToToday: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkTapArea(action: onToggle) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .rotationEffect(.degrees(isFolded ? (direction == .rightToLeft ? 90 : -90) : 0))
                    Text(verbatim: group.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(group == .overdue ? colors.danger : colors.onSurface)
                    Text(count, format: .number.locale(AppSettings.shared.locale))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .accessibilityValue(Text(k: isFolded ? "Folded" : "Unfolded"))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("tasks.group.\(group.rawValue)")
            Spacer()
            if group == .overdue, canMove {
                InkTapArea(action: onMoveToToday) { Text(k: "Move to today") }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(minHeight: 36)
            }
        }
        .textCase(nil)
        .padding(.horizontal, lumen ? Tokens.Spacing.s2 : Tokens.Spacing.s6)
        .listRowInsets(EdgeInsets())
        .background(lumen ? Color.clear : colors.surface)
    }
}

/// "School · The pendulum, line 19" or "School · Physics lab, p. 47": the
/// top folder (left out beside the panel), then the note, file or page.
enum TaskWhere {
    /// Lumen (`LumenFlags.tasks`): the file or notebook first, then its folder ("The pendulum.md, line 19 · School").
    static func fileFirst(_ task: TaskEntry, page: Int?, withFolder: Bool = true) -> String {
        let folder = TaskFilters.folder(task)
        let place = text(task, page: page, withFolder: false)
        return withFolder && !folder.isEmpty ? place + " · " + folder : place
    }

    static func text(_ task: TaskEntry, page: Int?, withFolder: Bool = true) -> String {
        let folder = TaskFilters.folder(task)
        // Files keep their extension ("Inbox.md, line 4", f9_tasks); a notebook is named without one.
        // The name is isolated, so a Latin name keeps its comma in an Arabic line (UI-08).
        let stem = PlacesBidi.name(task.source == .notebook ? LibraryPath.stem(task.path) : LibraryPath.lastComponent(task.path))
        let place: String
        switch task.source {
        case .notebook: place = page.map { KL.tr("\(stem), p. \($0)") } ?? stem
        default: place = KL.tr("\(stem), line \(task.line + 1)")
        }
        return withFolder && !folder.isEmpty ? folder + " · " + place : place
    }
}

/// One task as a card of flow 9: the checkbox, the line (or its ink, with
/// "Read as" under it) with where it comes from, and at the end its repeat,
/// reminder, date and priority.
struct TaskRow: View {
    let task: TaskEntry
    var isSelected = false
    /// Beside the panel: no folder, repeat or date, as in the prototype.
    var compact = false
    var pageNumber: Int? = nil
    var notificationsOff = false
    let onToggle: () -> Void
    let onDate: () -> Void
    var onPage: (Int) -> Void = { _ in }
    /// The date and reminder picker, beside the date (the Tasks screen).
    var isDating: Binding<Bool> = .constant(false)
    var datePicker: (() -> AnyView)? = nil
    /// The Lumen row (`LumenFlags.tasks`, the Tasks screen): a round checkbox, the date and reminder as chips, in the
    /// list's grouped card rather than a card of its own. Off, the row is as it was.
    var lumen = false

    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store
    /// The box grows with the text, up to 36.
    @ScaledMetric(relativeTo: .body) private var box: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var inkHeight: CGFloat = 30

    private var group: TasksModel.Group { TasksModel.group(task, today: DayString.today) }

    private var dueColor: Color {
        switch group {
        case .overdue: colors.danger
        case .today: colors.accent
        default: colors.onSurfaceMuted
        }
    }

    private var kindIcon: String {
        switch task.source {
        case .notebook: "pencil"
        case .markdown: "doc.text"
        case .todotxt: "doc.plaintext"
        }
    }

    private var isInk: Bool { task.source == .notebook && task.objectID != nil && store.backend != nil }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack(spacing: Tokens.Spacing.s2) {
            InkTapArea(action: onToggle) {
                Group {
                    if lumen {
                        LumenTaskCheckbox(done: task.done)
                    } else if task.done {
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
            // Notebook checkboxes tick on their page (NotebookTasks), so they
            // toggle here too (LRN-01).
            .accessibilityLabel(Text(k: task.done ? "Mark as not done" : "Mark as done"))
            VStack(alignment: .leading, spacing: 1) {
                if isInk, let library = store.backend {
                    // Done ink goes gray, not faint: no opacity, it stays readable (task-row.json).
                    TaskInkView(task: task, library: library, height: inkHeight, onPage: onPage)
                        .grayscale(task.done ? 1 : 0)
                } else {
                    TaskTitle(task: task)
                        .font(.body)
                        .strikethrough(task.done && KnowledgeSettings.shared.strikeChecked)
                }
                if lumen, task.source == .markdown, task.stepsTotal > 0 {
                    Text(verbatim: LumenTasksStrings.tr("Steps \(task.stepsDone) of \(task.stepsTotal)"))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                meta
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.vertical, 6)
            Spacer(minLength: Tokens.Spacing.s2)
            ViewThatFits(in: .horizontal) {
                trailing
                VStack(alignment: .trailing, spacing: 2) { trailing }
            }
            .font(.footnote.weight(.medium))
            // Lumen: the chips keep their words; the title wraps first.
            .layoutPriority(lumen ? 1 : 0)
        }
        .padding(.leading, Tokens.Spacing.s1)
        .padding(.trailing, Tokens.Spacing.s3)
        .frame(minHeight: lumen ? 62 : 60)
        // Lumen: the list's card is the row's ground; the chosen row still shows the selected look.
        .inkSelected(isSelected, in: shape, unselectedFill: lumen ? .clear : colors.surfaceRaised, edgeWidth: lumen ? 2 : 1.5)
        .accessibilityElement(children: .combine)
        // Lumen: the row says whether the task is done (the combined row leaves the checkbox's words out).
        .accessibilityValue(lumen ? Text(k: task.done ? "Done" : "Not done") : Text(verbatim: ""))
        .accessibilityIdentifier("tasks.row")
    }

    /// Lumen: the date as a chip, overdue with its warning sign and the word (never by color alone).
    @ViewBuilder private var lumenDate: some View {
        if let day = TasksModel.day(task) {
            switch group {
            case .overdue:
                LumenTaskChip(systemImage: "exclamationmark.triangle.fill",
                              text: Text(verbatim: KL.tr("Overdue, \(TaskDates.due(day))")), tone: .overdue)
            case .today:
                LumenTaskChip(systemImage: "calendar", text: Text(verbatim: TaskDates.due(day)), tone: .today)
            default:
                LumenTaskChip(systemImage: "calendar", text: Text(verbatim: TaskDates.due(day)), tone: .later)
            }
        } else {
            LumenTaskChip(systemImage: "calendar", text: Text(k: "Add date"), tone: .muted)
        }
    }

    /// Where the task is; in Lumen the file first, then its folder.
    private var place: String {
        lumen ? TaskWhere.fileFirst(task, page: pageNumber, withFolder: !compact)
              : TaskWhere.text(task, page: pageNumber, withFolder: !compact)
    }

    private var meta: some View {
        HStack(spacing: 4) {
            Image(systemName: kindIcon).font(.caption2).accessibilityHidden(true)
            Group {
                if isInk, !task.text.isEmpty {
                    Text(k: "Read as “\(task.text)”") + Text(verbatim: " · " + place)
                } else {
                    Text(verbatim: place)
                }
            }
            .lineLimit(wrappingAtLargeSizes: 1)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if let rule = task.recurrence, !compact {
                Label { Text(verbatim: Recurrence.display(rule)) } icon: { Image(systemName: "repeat") }
                    .foregroundStyle(colors.onSurfaceMuted)
                    .labelStyle(.titleAndIcon)
            }
            if let reminder = task.reminder, lumen {
                LumenTaskChip(systemImage: notificationsOff ? "bell.slash" : "bell",
                              text: Text(verbatim: TaskDates.reminderLabel(reminder, due: task.due)),
                              tone: notificationsOff ? .muted : .reminder)
                    .inkBellSwing(ReminderBell.shared.task == task.id ? ReminderBell.shared.count : 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(k: notificationsOff ? "Reminder \(TaskDates.reminderLabel(reminder, due: task.due)), notifications are off"
                                                                : "Reminder \(TaskDates.reminderLabel(reminder, due: task.due))"))
            } else if let reminder = task.reminder {
                Label { Text(verbatim: TaskDates.reminderLabel(reminder, due: task.due)).foregroundStyle(colors.onSurface) } icon: {
                    // Swings when the reminder was just set (design/motion.md, "Reminder").
                    Image(systemName: notificationsOff ? "bell.slash" : "bell")
                        .foregroundStyle(notificationsOff ? colors.onSurfaceMuted : colors.accent)
                        .inkBellSwing(ReminderBell.shared.task == task.id ? ReminderBell.shared.count : 0)
                }
                .labelStyle(.titleAndIcon)
                .accessibilityLabel(Text(k: notificationsOff ? "Reminder \(TaskDates.reminderLabel(reminder, due: task.due)), notifications are off"
                                                            : "Reminder \(TaskDates.reminderLabel(reminder, due: task.due))"))
            }
            if !compact {
                // A handwritten task's date is kept with its checkbox on the page.
                InkTapArea(action: onDate) {
                    if lumen {
                        lumenDate
                    } else if let day = TasksModel.day(task) {
                        // Overdue says so with a warning sign and a word, never by color alone (task-row.json).
                        Label { Text(verbatim: group == .overdue ? KL.tr("Overdue, \(TaskDates.due(day))") : TaskDates.due(day)) } icon: {
                            Image(systemName: group == .overdue ? "exclamationmark.triangle.fill" : "calendar")
                        }
                            .foregroundStyle(dueColor)
                            .fontWeight(group == .overdue || group == .today ? .semibold : .medium)
                    } else {
                        Label { Text(k: "Add date") } icon: { Image(systemName: "calendar") }
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .labelStyle(.titleAndIcon)
                .accessibilityHint(Text(k: "Date and reminder"))
                .accessibilityIdentifier("tasks.row.date")
                // To the side of the date, where the picker has the screen's height.
                .popover(isPresented: isDating, arrowEdge: .trailing) { datePicker?() }
            }
            let priority = TaskPriority(task)
            if priority != .none {
                // The flag and its letter (T1): the letter says it without the color.
                HStack(spacing: 2) {
                    Image(systemName: "flag.fill")
                        .font(.caption)
                    Text(verbatim: priority.title)
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(PriorityFlag.color(priority, colors))
                .frame(minWidth: 18)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: priority.longTitle))
            } else {
                Color.clear.frame(width: 18, height: 1)
            }
        }
        .lineLimit(wrappingAtLargeSizes: 1)
    }
}

/// A task's words with links by their names and its tags, projects and
/// contexts colored as the prototype does (+projects blue, @contexts green).
struct TaskTitle: View {
    let task: TaskEntry

    @Environment(\.inkColors) private var colors

    var body: some View {
        let words = TaskText.display(task.text.isEmpty && task.source == .notebook ? CanvasL10n.tr("Checkbox") : task.text)
            .split(separator: " ", omittingEmptySubsequences: false)
        words.enumerated().reduce(Text(verbatim: "")) { text, item in
            let (i, word) = item
            let piece = (i == 0 ? "" : " ") + word
            let color: Color
            if word.count > 1, word.hasPrefix("#") { color = colors.accent }
            else if word.count > 1, word.hasPrefix("+") { color = PriorityFlag.color(.low, colors) }
            else if word.count > 1, word.hasPrefix("@") { color = colors.success }
            else { color = task.done ? colors.onSurfaceMuted : colors.onSurface }
            return text + Text(verbatim: String(piece)).foregroundColor(color)
        }
    }
}

/// The panel beside the list (flow 9, Main): what kind of task it is, the
/// task with its ink or its line in the file, its date, reminder, repeat,
/// priority and tags, and the way to the task.
private struct TaskPanel: View {
    let task: TaskEntry
    let model: TasksModel
    let onOpen: (TaskEntry) -> Void
    @Binding var isDating: Bool
    let picker: AnyView
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var rawLine: String?
    @State private var checklist: ChecklistBatch?
    @State private var confirmsChecklistDelete = false
    /// "Correct" under "Read as" is open.
    @State private var correcting = false

    private func onDate() { isDating = true }
    @State private var pageNumber: Int?

    private var kindLabel: String {
        switch task.source {
        case .notebook: KL.tr("Handwritten")
        case .markdown: KL.tr("Markdown")
        case .todotxt: KL.tr("todo.txt")
        }
    }

    private var openLabel: String {
        switch task.source {
        case .notebook: pageNumber.map { KL.tr("Open page \($0)") } ?? KL.tr("Open the page")
        case .todotxt: KL.tr("Open \(LibraryPath.lastComponent(task.path))")
        case .markdown: KL.tr("Open \(LibraryPath.stem(task.path))")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    HStack {
                        Label { Text(verbatim: kindLabel) } icon: {
                            Image(systemName: task.source == .notebook ? "pencil" : task.source == .markdown ? "doc.text" : "doc.plaintext")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(colors.surfaceSunken))
                        Spacer()
                        if let checklist, checklist.hasItems {
                            checklistMenu(checklist)
                        }
                        InkTapArea(action: onClose) {
                            Image(systemName: "xmark").frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        }
                        .accessibilityLabel(Text(k: "Close"))
                    }
                    HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                        // The design system's Checkbox (InkDesign): only the box toggles.
                        InkCheckbox(
                            isOn: Binding(get: { task.done }, set: { model.setDone(task, $0) }),
                            label: Text(k: task.done ? "Mark as not done" : "Mark as done")
                        )
                        if task.source == .notebook, task.objectID != nil {
                            // The ink as the title, as on the row.
                            TaskInkView(task: task, library: model.library, height: 40)
                                .padding(.top, 2)
                        } else {
                            TaskTitle(task: task)
                                .font(.reading(.title3, weight: .semibold))
                                .strikethrough(task.done)
                                .padding(.top, 8)
                        }
                    }
                    if task.source == .notebook, !task.text.isEmpty {
                        HStack(spacing: Tokens.Spacing.s2) {
                            Label { Text(k: "Read as “\(task.text)”") } icon: { Image(systemName: "textformat") }
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("tasks.panel.readAs")
                            // Flow 9, Main: the words typed again; the ink stays.
                            if task.objectID != nil {
                                InkButton(CG.tr("Correct"), variant: .quiet) { correcting = true }
                                    .font(.footnote.weight(.semibold))
                                    .accessibilityIdentifier("tasks.panel.correct")
                                    .popover(isPresented: $correcting, arrowEdge: .trailing) {
                                        TaskCorrectView(task: task, library: model.library) { saved in
                                            correcting = false
                                            if saved { Task { await model.load() } }
                                        }
                                        .presentationCompactAdaptation(.sheet)
                                        .inkThemed()
                                    }
                            }
                        }
                        .padding(Tokens.Spacing.s2)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
                    }
                    #if canImport(InksteadCore)
                    if LumenFlags.shared.tasks, task.source == .markdown {
                        LumenTaskSteps(task: task, model: model)
                    }
                    #endif
                    Text(verbatim: TaskWhere.text(task, page: pageNumber))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                    if task.source == .notebook, task.objectID != nil {
                        TaskInkView(task: task, library: model.library, context: true) { pageNumber = $0 }
                    } else if let rawLine {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(k: "In the file, line \(task.line + 1)").font(.caption).foregroundStyle(colors.onSurfaceMuted)
                            Text(verbatim: rawLine)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(colors.onSurface)
                                .textSelection(.enabled)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                        .padding(Tokens.Spacing.s3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
                    }
                    VStack(spacing: 0) {
                        field("calendar", KL.tr("Due"), value: TasksModel.day(task).map { TaskDates.due($0) } ?? KL.tr("No date"),
                              color: dueColor, set: TasksModel.day(task) != nil)
                        field("bell", KL.tr("Reminder"), value: task.reminder.map { TaskDates.reminderLabel($0, due: task.due) } ?? KL.tr("None"),
                              set: task.reminder != nil)
                        field("repeat", KL.tr("Repeat"), value: task.recurrence.map(Recurrence.display) ?? KL.tr("Never"),
                              set: task.recurrence != nil)
                        let priority = TaskPriority(task)
                        field("flag", KL.tr("Priority"), value: priority == .none ? KL.tr("None") : priority.title,
                              color: priority == .none ? nil : PriorityFlag.color(priority, colors), set: priority != .none)
                        HStack(alignment: .firstTextBaseline) {
                            Label { Text(k: "Tags") } icon: { Image(systemName: "number") }
                                .frame(width: 120, alignment: .leading)
                                .foregroundStyle(colors.onSurfaceMuted)
                            let tokens = TaskText.tokens(task)
                            if tokens.isEmpty {
                                Text(k: "None").foregroundStyle(colors.onSurfaceMuted)
                            } else {
                                Text(verbatim: tokens.joined(separator: "  ")).foregroundStyle(colors.accent)
                            }
                            Spacer()
                        }
                        .font(.subheadline)
                        .frame(minHeight: Tokens.Size.hitTarget)
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            HStack(spacing: Tokens.Spacing.s2) {
                InkButton(variant: .primary) { onOpen(task) } label: {
                    Label { Text(verbatim: openLabel) } icon: { Image(systemName: "arrow.up.forward.square") }
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("tasks.panel.open")
                InkButton(variant: .secondary, action: onDate) { KLabel("Date", systemImage: "calendar") }
                    .popover(isPresented: $isDating, arrowEdge: .trailing) { picker }
                    .accessibilityHint(Text(k: "Date and reminder"))
                    .accessibilityIdentifier("tasks.panel.date")
            }
            .padding(Tokens.Spacing.s4)
        }
        .background(colors.surfaceRaised)
        .navigationTitle(Text(k: "Task"))
        .toolbar(.hidden, for: .navigationBar)
        .task(id: task.id + (task.reminder ?? "") + (task.due ?? "") + "\(task.priority)" + (task.recurrence ?? "")) {
            if LumenFlags.shared.tasks {
                rawLine = nil
                checklist = nil
                let library = model.library, entry = task
                let result = await Task.detached(priority: .userInitiated) { () -> (String?, ChecklistBatch?) in
                    let line = TasksModel.rawLine(entry, library: library)
                    guard entry.source == .markdown, let note = try? library.openNote(entry.path) else { return (line, nil) }
                    _ = note.takeRemoteEdits()
                    return (line, Self.batch(note.text(), task: entry, library: library))
                }.value
                guard !Task.isCancelled else { return }
                rawLine = result.0
                checklist = result.1
            } else {
                rawLine = model.rawLine(task)
                checklist = (try? openChecklist()).map { checklistBatch($0.text()) }
            }
        }
        .inkAlert(
            Text(k: "Delete checked items"),
            isPresented: $confirmsChecklistDelete,
            actions: [
                InkAlertAction(Text(k: "Cancel"), role: .cancel),
                InkAlertAction(Text(k: "Delete checked items"), role: .destructive) {
                    editChecklist { $0.deleteChecked() }
                },
            ]
        )
    }

    private func checklistMenu(_ checklist: ChecklistBatch) -> some View {
        InkMenuButton {
            InkMenuItemButton(Text(k: "Uncheck all"), systemImage: "square") {
                editChecklist { $0.uncheckAll() }
            }
            .disabled(!checklist.hasCheckedItems)
            InkMenuItemButton(Text(k: "Delete checked items"), systemImage: "trash", role: .destructive) {
                confirmsChecklistDelete = true
            }
            .disabled(!checklist.hasCheckedItems)
            InkMenuItemButton(Text(k: "Copy as text"), systemImage: "doc.on.doc") {
                do {
                    if let note = try openChecklist() { UIPasteboard.general.string = checklistBatch(note.text()).plainText }
                } catch {
                    model.errorMessage = error.userMessage
                }
            }
            .disabled(checklist.plainText.isEmpty)
        } label: {
            Image(systemName: "ellipsis.circle")
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
        }
        .accessibilityLabel(Text(k: "Checklist menu"))
        .accessibilityIdentifier("tasks.checklist.menu")
    }

    private func openChecklist() throws -> NoteBackend? {
        guard task.source == .markdown else { return nil }
        let note = try model.library.openNote(task.path)
        _ = note.takeRemoteEdits()
        return note
    }

    private func checklistBatch(_ text: String) -> ChecklistBatch {
        Self.batch(text, task: task, library: model.library)
    }

    nonisolated private static func batch(_ text: String, task: TaskEntry, library: LibraryBackend) -> ChecklistBatch {
        let isChecklist = library.noteProperties(text).contains { property in
            let value = property.value.trimmingCharacters(in: .whitespaces).lowercased()
            return (property.key == "checklist" && value == "true") || (property.key == "type" && value == "checklist")
        }
        return ChecklistBatch(text, around: isChecklist ? nil : task.line)
    }

    private func editChecklist(_ transform: (ChecklistBatch) -> String) {
        do {
            guard let note = try openChecklist() else { return }
            let before = note.text()
            let after = transform(checklistBatch(before))
            guard after != before else { return }
            try note.setTextInParts(after)
            try note.save()
            onClose()
            Task { await model.load(); await ReminderScheduler.shared.reschedule(library: model.library) }
        } catch {
            model.errorMessage = error.userMessage
        }
    }

    private var dueColor: Color? {
        switch TasksModel.group(task, today: DayString.today) {
        case .overdue: colors.danger
        case .today: colors.accent
        default: nil
        }
    }

    private func field(_ icon: String, _ title: String, value: String, color: Color? = nil, set: Bool) -> some View {
        InkTapArea(action: onDate) {
            HStack(alignment: .firstTextBaseline) {
                Label { Text(verbatim: title) } icon: { Image(systemName: icon) }
                    .frame(width: 120, alignment: .leading)
                    .foregroundStyle(colors.onSurfaceMuted)
                Text(verbatim: value)
                    .fontWeight(set ? .semibold : .regular)
                    .foregroundStyle(color ?? (set ? colors.onSurface : colors.onSurfaceMuted))
                Spacer()
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(colors.onSurfaceMuted)
            }
            .font(.subheadline)
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .overlay(alignment: .bottom) { Rectangle().fill(TaskRowTokens.divider(colors)).frame(height: 1) }
    }
}

// MARK: - Notifications off

/// Flow 9, Notify A3: reminders can't ring while Inkstead may not notify.
struct NotificationsOffBanner: View {
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s3) {
            Image(systemName: "bell.slash")
                .foregroundStyle(colors.warning)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(colors.surfaceRaised))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(k: "Notifications are off for Inkstead").font(.subheadline.weight(.semibold))
                Text(k: "Your tasks and dates still work. Reminders will not ring until you allow notifications.")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Tokens.Spacing.s2)
            InkButton(variant: .secondary) {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            } label: { Text(k: "Open Settings") }
                .accessibilityIdentifier("tasks.notificationsOff.settings")
            InkTapArea(action: onClose) {
                Image(systemName: "xmark").frame(width: 36, height: 36)
            }
            .accessibilityLabel(Text(k: "Close"))
        }
        .foregroundStyle(colors.onSurface)
        .padding(Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.warningContainer))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.notificationsOff")
    }
}

// MARK: - Saved views

struct SaveTaskViewSheet: View {
    let filters: TaskFilters
    let existing: SavedTaskView?
    /// Open tasks a filter shows, for "Shows".
    var count: (TaskFilters) -> Int = { _ in 0 }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var name = ""
    @State private var icon = "bookmark"
    @State private var showInSidebar = true
    @State private var morningSummary = false

    /// Flow 9's icons: Bookmark, Flag, Pen, Home, Book.
    private static let icons = ["bookmark", "flag", "pencil", "house", "book"]

    private static func iconName(_ icon: String) -> String {
        switch icon {
        case "flag": KL.tr("Flag")
        case "pencil": KL.tr("Pen")
        case "house": KL.tr("Home")
        case "book": KL.tr("Book")
        default: KL.tr("Bookmark")
        }
    }

    private var shown: TaskFilters { existing.map(TaskFilters.init(view:)) ?? filters }

    var body: some View {
        NavigationStack {
            Form {
                InkTextField(Text(k: "Name"), text: $name)
                    .accessibilityIdentifier("tasks.saveView.name")
                InkSegmentedControl(Text(k: "Icon"), selection: $icon,
                    segments: Self.icons.map { InkSegment($0, Text(verbatim: Self.iconName($0)), systemImage: $0) })
                Section {
                    Text(verbatim: shown.chipNames.joined(separator: ", "))
                    Text(k: "\(count(shown)) open").foregroundStyle(colors.onSurfaceMuted)
                } header: {
                    Text(k: "Shows")
                }
                Section {
                    InkToggle(isOn: $showInSidebar) {
                        VStack(alignment: .leading) {
                            Text(k: "Show under Tasks in the sidebar")
                            Text(k: "With the number of open tasks").font(.caption).foregroundStyle(.inkMuted)
                        }
                    }
                    InkToggle(isOn: $morningSummary) {
                        VStack(alignment: .leading) {
                            Text(k: "Remind me each morning")
                            Text(k: "A summary of this view at 9:00").font(.caption).foregroundStyle(.inkMuted)
                        }
                    }
                }
                // T6: saved views sync later, with todo.txt's saved filters; until then no word about syncing.
                if existing != nil {
                    InkTapArea(role: .destructive, inList: true) {
                        var views = KnowledgeSettings.shared.savedTaskViews
                        views.removeAll { $0.id == existing?.id }
                        KnowledgeSettings.shared.setSavedTaskViews(views)
                        dismiss()
                    } label: { Text(k: "Delete view").foregroundStyle(colors.danger) }
                }
            }
            .navigationTitle(Text(k: existing == nil ? "Save view" : "Edit view"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { InkBarButton { dismiss() } label: { Text(k: "Cancel") } }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: save) { Text(k: "Save") }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("tasks.saveView.save")
                }
            }
        }
        .onAppear {
            if let existing {
                name = existing.name
                icon = existing.icon
                showInSidebar = existing.showInSidebar
                morningSummary = existing.morningSummary
            } else {
                name = filters.chipNames.joined(separator: ", ")
            }
        }
    }

    private func save() {
        var views = KnowledgeSettings.shared.savedTaskViews
        let filters = shown
        var view = existing ?? SavedTaskView(id: UUID().uuidString, name: "", icon: icon, filter: filters.query,
                                             showInSidebar: true, morningSummary: false)
        view.name = name.trimmingCharacters(in: .whitespaces)
        view.icon = icon
        view.showInSidebar = showInSidebar
        view.morningSummary = morningSummary
        if existing == nil {
            view.sources = filters.sources.map(\.rawValue).sorted()
            view.tags = filters.tags.sorted()
            view.priorities = TaskPriority.allCases.filter(filters.priorities.contains).map(\.rawValue)
        }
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
