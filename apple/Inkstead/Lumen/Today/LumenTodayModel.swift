// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// Strings of the Lumen Today, in Resources/LumenToday.xcstrings (en, nl, ar), in the in-app language like `L10n`.
enum LumenTodayStrings {
    static let table = "LumenToday"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

@MainActor
@Observable
final class LumenTodayModel {
    private(set) var isLoaded = false
    /// Tasks ticked a moment ago: their line is struck through while the tick settles, then they leave the list.
    private(set) var struck: Set<String> = []
    /// Ticked tasks already written to their files: Undo opens these again in the file.
    private(set) var written: Set<String> = []

    /// The open tasks, without the ones being ticked off: the number the count rolls to.
    var openCount: Int { tasks.filter { !struck.contains($0.id) }.count }

    /// The item the hero card offers to continue: the one opened or edited last today.
    var hero: LibraryEntry? { snapshot.remote ?? items.first }

    /// Nothing at all for today: no item, task or agenda entry. Today then shows its empty state under the note card.
    var isEmpty: Bool { isLoaded && snapshot.taskError == nil && snapshot.agendaError == nil && snapshot.dailyError == nil && isToday && hero == nil && tasks.isEmpty && agenda.isEmpty && snapshot.study == nil && snapshot.modified == nil }

    var showsEmptyDay: Bool {
        isLoaded && hero == nil && tasks.isEmpty && agenda.isEmpty && snapshot.study == nil
            && snapshot.taskError == nil && snapshot.agendaError == nil && snapshot.planner == nil
            && snapshot.daily?.note == .missing && snapshot.dailyError == nil
    }

    /// How long a ticked task stays struck through before it leaves, so the strike can be seen and undone.
    nonisolated static let settle: Duration = .milliseconds(900)

    struct Snapshot {
        var items: [LibraryEntry] = []
        var tasks: [TaskEntry] = []
        var agenda: [AgendaEntry] = []
        var planner: (path: String, page: String)?
        var days: [CalendarDayEntry] = []
        var daily: LumenDay?
        var taskError: String?
        var agendaError: String?
        var dailyError: String?
        var preview: String? {
            if case .available(_, let excerpt) = daily?.note { return excerpt }
            return nil
        }
        var modified: Date?
        var study: StudyOverviewInfo?
        var minutes = 0
        var remote: LibraryEntry?
        var page: Int?
        var position: LumenReadingPosition?
    }

    private(set) var snapshot = Snapshot()
    var items: [LibraryEntry] { snapshot.items }
    var tasks: [TaskEntry] { snapshot.tasks }
    var agenda: [AgendaEntry] { snapshot.agenda }
    var selected = Date.now {
        didSet {
            if DayString.make(oldValue) != day {
                snapshot = Snapshot()
                isLoaded = false
            }
        }
    }
    var day: String { DayString.make(selected) }
    var isToday: Bool { day == DayString.today }
    private var generation = 0

    nonisolated static func week(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    nonisolated static func weeklyPlanner(in library: LibraryBackend, entries: [LibraryEntry], day: String)
        -> (path: String, page: String)? {
        guard let date = PlannerDates.parse(day) else { return nil }
        // A Saturday or Sunday start can put the selected date in the next ISO week.
        let keys = [0, 7].compactMap { PlannerDates.iso.date(byAdding: .day, value: $0, to: date) }.map(PlannerDates.week)
        var seen = Set<String>()
        for entry in entries where !entry.locked && !entry.encrypted && !entry.titleHidden {
            guard let id = entry.notebookID, seen.insert(id).inserted,
                  let book = try? library.openNotebook(id: id) as? CanvasNotebookBackend else { continue }
            for key in keys {
                // A missing week can resolve to a month or year. Only a week has seven day slots.
                guard let page = book.plannerPage(date: key), let slots = book.templateArt(pageID: page)?.slots,
                      slots.count == 7, slots.contains(where: { $0.date == day }) else { continue }
                return (entry.path, page)
            }
        }
        return nil
    }

    func openSource(_ item: AgendaEntry, store: LibraryStore) {
        guard access == LumenAccess(store) else { return }
        let page = tasks.first { $0.path == item.path && $0.line == item.line && $0.text == item.title }?.pageID
        store.open(path: item.path, line: item.line, pageID: page)
        if case .knowledge(let path) = store.presented, path == item.path {
            store.requestedTextLine = item.line
        }
    }

    nonisolated static func marker(in agenda: [AgendaEntry], time: String) -> Int {
        agenda.firstIndex { ($0.start ?? "24:00") > time } ?? agenda.count
    }

    nonisolated static func matches(_ task: TaskEntry, day: String, today: String) -> Bool {
        guard !task.done else { return false }
        if day == today { return isDue(task, today: today) }
        return (task.due ?? task.scheduled ?? task.start) == day
    }

    private(set) var access: LumenAccess?

    func load(_ backend: LibraryBackend?, handoff: HandoffInfo? = nil, access: LumenAccess? = nil,
              readTasks: @escaping @Sendable (KnowledgeBackend) throws -> [TaskEntry] = { try $0.tasks(TaskQuery()) },
              readAgenda: @escaping @Sendable (KnowledgeBackend, String) throws -> [AgendaEntry] = { try $0.agenda(from: $1, to: $1) }) async {
        if self.access != access {
            snapshot = Snapshot()
            isLoaded = false
            operations.removeAll()
            struck.removeAll()
            written.removeAll()
            self.access = access
        }
        generation += 1
        let request = generation
        guard access?.locked != true else { return }
        guard let backend else {
            snapshot = Snapshot(taskError: LumenReadError.unavailable.userMessage, agendaError: LumenReadError.unavailable.userMessage)
            isLoaded = true
            return
        }
        let box = UncheckedSendable(backend)
        let date = selected
        let day = self.day
        let today = DayString.today
        let path = KnowledgeSettings.shared.calendarPath
        let week = Self.week(containing: date).map { DayString.make($0) }
        let found = await Task.detached(priority: .userInitiated) {
            var result = Snapshot()
            let library = box.value
            let privacy = LumenLibraryPrivacy(library.encryptionInfo())
            let entries = TodayItems.candidates(library).filter { privacy.allows($0) && !$0.encrypted }
            if day == today {
                result.items = TodayItems.select(entries)
                if let handoff, let entry = try? library.item(handoff.path), privacy.allows(entry), !entry.encrypted {
                    result.remote = entry
                    if let id = entry.notebookID, let page = handoff.pageID,
                       let pages = try? library.openNotebook(id: id).pages(),
                       let index = pages.firstIndex(where: { $0.id == page }) {
                        result.page = index + 1
                    }
                }
                if let hero = result.remote ?? result.items.first,
                   hero.kind == .notebook || DocumentKind(fileName: hero.path) != nil {
                    result.position = try? LumenReadingPosition.read(library, path: hero.path)
                }
                let now = Date.now.studyMs
                if let study = library.study, let overview = try? study.studyOverview(nowMs: now), overview.waiting > 0 {
                    result.study = overview
                    let stats = try? study.studyStats(deck: "", days: 7, nowMs: now)
                    result.minutes = StudyModel.minutes(waiting: overview.waiting, msPerCard: Double(stats?.msPerCard ?? 0))
                }
            }
            result.planner = Self.weeklyPlanner(in: library, entries: entries, day: day)
            guard let knowledge = library.knowledge else {
                result.taskError = LumenReadError.unavailable.userMessage
                result.agendaError = result.taskError
                return result
            }
            do {
                result.tasks = try readTasks(knowledge).filter { !privacy.hides($0.path) && Self.matches($0, day: day, today: today) }
            } catch { result.taskError = error.userMessage }
            do {
                result.days = privacy.hides(path) ? [] : try knowledge.calendarDays(path, from: week.first ?? day, to: week.last ?? day)
                result.agenda = try readAgenda(knowledge, day).filter { !privacy.hides($0.path) }
                // Agenda scans calendar.txt files. A custom file name can be outside that scan.
                if !result.agenda.contains(where: { $0.path == path && $0.source == "calendar" }),
                   let selected = result.days.first(where: { $0.date == day }) {
                    result.agenda += selected.items.map {
                        AgendaEntry(date: day, start: $0.start, end: $0.end, title: $0.text, source: "calendar", path: path, line: selected.line)
                    }
                    result.agenda.sort { ($0.start ?? "24:00") < ($1.start ?? "24:00") }
                }
            } catch { result.agendaError = error.userMessage }
            do {
                let daily = try LumenDay.read(library, date: day)
                if case .available(let path, _) = daily.note, privacy.hides(path) {
                    result.daily = LumenDay(note: .locked, tasks: 0, events: 0, agenda: [])
                    return result
                }
                result.daily = daily
                if case .available(let path, _) = daily.note, let entry = try? library.item(path), entry.modifiedMs > 0 {
                    result.modified = entry.modified
                }
            } catch { result.dailyError = error.userMessage }
            return result
        }.value
        guard !Task.isCancelled, generation == request, self.day == day else { return }
        struck.subtract(written)
        snapshot = found
        isLoaded = true
    }

    func retry() {
        isLoaded = false
        snapshot.taskError = nil
        snapshot.agendaError = nil
    }

    /// A task Today lists: dated today or earlier, the date being due, then scheduled, then start (the old Today's
    /// rule, `TasksModel.day`, which is main-actor bound and so can't run in the load off the main thread).
    nonisolated static func isDue(_ task: TaskEntry, today: String) -> Bool {
        (task.due ?? task.scheduled ?? task.start).map { $0 <= today } ?? false
    }

    // A second tick of the same row must not inherit the first tick's timer or Undo.
    private var operations: [String: UUID] = [:]

    @discardableResult
    func tick(_ task: TaskEntry, store: LibraryStore, delay: Duration = settle) -> Task<Void, Never>? {
        let origin = LumenAccess(store)
        guard origin == access, !origin.locked, let library = store.backend else { return nil }
        if struck.contains(task.id), let token = operations[task.id] {
            undo(task, token: token, origin: origin, store: store)
            return nil
        }
        let token = UUID()
        operations[task.id] = token
        written.remove(task.id)
        strike(task)
        let toast = LibraryToast(message: LumenTodayStrings.tr("Task done"), actionTitle: LumenTodayStrings.tr("Undo")) { [weak store] in
            guard let store else { return }
            self.undo(task, token: token, origin: origin, store: store)
        }
        store.toast = toast
        return Task {
            try? await Task.sleep(for: delay)
            guard operations[task.id] == token else { return }
            guard !Task.isCancelled, origin == LumenAccess(store), library === store.backend else {
                unstrike(task)
                if store.toast == toast { store.toast = nil }
                return
            }
            do {
                try NotebookTasks.setDone(task, true, library: library)
                markWritten(task)
                store.changed()
            } catch {
                unstrike(task)
                if store.toast == toast { store.toast = nil }
                store.errorMessage = error.userMessage
            }
        }
    }

    private func undo(_ task: TaskEntry, token: UUID, origin: LumenAccess, store: LibraryStore) {
        guard operations[task.id] == token, origin == LumenAccess(store), let library = store.backend else { return }
        do {
            if undoNeedsWrite(task) {
                try NotebookTasks.setDone(task, false, library: library)
                store.changed()
            }
            unstrike(task)
        } catch {
            store.errorMessage = error.userMessage
            store.changed()
        }
    }

    /// Marks `task` as being ticked: its line strikes through now; Today writes it to the file after the settle.
    func strike(_ task: TaskEntry) {
        struck.insert(task.id)
    }

    /// Takes a strike back.
    func unstrike(_ task: TaskEntry) {
        operations.removeValue(forKey: task.id)
        struck.remove(task.id)
        written.remove(task.id)
    }

    /// The tick of `task` is in its file now.
    func markWritten(_ task: TaskEntry) {
        written.insert(task.id)
    }

    /// What Undo does for `task`: only take the strike back, or also open the task again in its file.
    func undoNeedsWrite(_ task: TaskEntry) -> Bool {
        written.contains(task.id) || !struck.contains(task.id)
    }
}
