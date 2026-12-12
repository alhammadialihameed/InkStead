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

/// What the Lumen Today shows, from the same sources as the old Today screen: the items opened or edited today
/// (`TodayItems`), the open tasks due today or earlier and today's agenda (the knowledge index, as
/// `TodayKnowledgeView` loads them). No new data: what the app has, laid out the Lumen way.
@MainActor
@Observable
final class LumenTodayModel {
    private(set) var items: [LibraryEntry] = []
    private(set) var tasks: [TaskEntry] = []
    private(set) var agenda: [AgendaEntry] = []
    private(set) var isLoaded = false
    /// Tasks ticked a moment ago: their line is struck through while the tick settles, then they leave the list.
    private(set) var struck: Set<String> = []
    /// Ticked tasks already written to their files: Undo opens these again in the file.
    private(set) var written: Set<String> = []

    /// The open tasks, without the ones being ticked off: the number the count rolls to.
    var openCount: Int { tasks.filter { !struck.contains($0.id) }.count }

    /// The item the hero card offers to continue: the one opened or edited last today.
    var hero: LibraryEntry? { items.first }

    /// Nothing at all for today: no item, task or agenda entry. Today then shows its empty state under the note card.
    var isEmpty: Bool { isLoaded && items.isEmpty && tasks.isEmpty && agenda.isEmpty }

    /// How long a ticked task stays struck through before it leaves, so the strike can be seen and undone.
    static let settle: Duration = .milliseconds(900)

    func load(_ backend: LibraryBackend?) async {
        guard let backend else { return }
        let box = UncheckedSendable(backend)
        let today = DayString.today
        let found = await Task.detached(priority: .userInitiated) { () -> ([LibraryEntry], [TaskEntry], [AgendaEntry]) in
            let items = TodayItems.select(TodayItems.candidates(box.value))
            guard let knowledge = box.value.knowledge else { return (items, [], []) }
            let tasks = ((try? knowledge.tasks(TaskQuery())) ?? []).filter { !$0.done && Self.isDue($0, today: today) }
            return (items, tasks, (try? knowledge.agenda(from: today, to: today)) ?? [])
        }.value
        items = found.0
        tasks = found.1
        agenda = found.2
        struck = struck.intersection(Set(tasks.map(\.id)))
        isLoaded = true
    }

    /// A task Today lists: dated today or earlier, the date being due, then scheduled, then start (the old Today's
    /// rule, `TasksModel.day`, which is main-actor bound and so can't run in the load off the main thread).
    nonisolated static func isDue(_ task: TaskEntry, today: String) -> Bool {
        (task.due ?? task.scheduled ?? task.start).map { $0 <= today } ?? false
    }

    /// Marks `task` as being ticked: its line strikes through now; Today writes it to the file after the settle.
    func strike(_ task: TaskEntry) {
        struck.insert(task.id)
    }

    /// Takes a strike back.
    func unstrike(_ task: TaskEntry) {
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
