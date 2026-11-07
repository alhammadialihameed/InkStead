// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Flow 9 for handwritten tasks: a checkbox in a notebook takes a date, a
// reminder, a repeat and a priority like a Markdown task; the core keeps them
// in the checkbox's task map on the page, where every device reads them. Its
// reminder opens the notebook at the page with the task's line ringed and the
// reminder's bar (Notify A4 as it applies to a page): Done ticks the box,
// Later moves the reminder, Tasks goes back.

extension NotebookTasks {
    /// A notebook's path (`Name.ink`): its reminders open a page, not a line.
    static func isNotebook(_ path: String) -> Bool { path.lowercased().hasSuffix(".ink") }

    /// Done from a reminder (its notification, the missed list): a notebook
    /// checkbox is ticked on its page, other tasks in their file.
    static func complete(taskID: String, library: LibraryBackend) throws {
        guard let knowledge = library.knowledge else { return }
        if let task = try knowledge.tasks(TaskQuery()).first(where: { $0.id == taskID }), task.source == .notebook {
            try setDone(task, true, library: library)
        } else {
            _ = try knowledge.setTaskDone(taskID, done: true)
        }
    }
}

extension ReminderArrival {
    /// Opens what a reminder is for: a note at the task's line, a notebook
    /// at the task's page with its line ringed, both with the reminder's bar
    /// when the time it rang is known; anything else as it is.
    static func open(path: String, line: Int, taskID: String?, fireAt: Date?, store: LibraryStore) {
        if path.lowercased().hasSuffix(".md") {
            if let taskID, let fireAt { shared.current = .init(path: path, line: line, taskID: taskID, fireAt: fireAt) }
            store.open(path: path, line: line)
            return
        }
        guard NotebookTasks.isNotebook(path), let taskID, let backend = store.backend else {
            store.open(path: path)
            return
        }
        let library = UncheckedSendable(backend)
        Task {
            let found = await Task.detached(priority: .userInitiated) { () -> (task: TaskEntry, line: CGRect?)? in
                guard let task = (try? library.value.knowledge?.tasks(TaskQuery()))?.first(where: { $0.id == taskID }) else {
                    return nil
                }
                if case .success(let place) = TaskInkLoader.place(task, library: library.value) { return (task, place.line) }
                return (task, nil)
            }.value
            guard let found, let pageID = found.task.pageID else {
                store.open(path: path)
                return
            }
            if let fireAt {
                shared.current = .init(path: path, line: found.task.line, taskID: taskID, fireAt: fireAt,
                                       pageID: pageID, objectID: found.task.objectID)
            }
            store.open(path: path, pageID: pageID, searchBoxes: found.line.map { [$0] } ?? [])
        }
    }
}

extension NotebookEditorModel {
    /// The object `id` on the page on screen; nil when it is not there.
    func object(_ id: String) -> InkObject? {
        (try? board?.objects())?.first { $0.id == id }
    }

    /// Ticks the checkbox `id` on the page on screen, as a tap on it would.
    /// False when that checkbox is not on the page shown.
    @discardableResult
    func tickCheckbox(_ id: String) -> Bool {
        guard let box = object(id), box.kind == .checkbox else { return false }
        if box.bool("checked") != true { toggleCheckbox(box) }
        return true
    }
}

/// The bar over a notebook opened from a reminder of a handwritten task
/// (flow 9, Notify A4): "Reminder, today 16:00 · Opened at the task on page
/// 3" with Done, Later and Tasks.
struct NotebookReminderBar: View {
    let model: NotebookEditorModel
    let arrival: ReminderArrival.Arrival
    let onTasks: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var checked = false
    /// The box was already ticked when the page opened.
    @State private var wasDone = false

    private var pageNumber: Int? {
        model.pages.firstIndex { $0.id == arrival.pageID }.map { $0 + 1 }
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: checked ? "checkmark.circle.fill" : "bell")
                .foregroundStyle(checked ? colors.success : colors.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: checked ? KL.tr("Checked off") : ReminderArrival.title(arrival.fireAt))
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: checked ? CG.tr("On the page, on all your devices")
                    : pageNumber.map { CG.tr("Opened at the task on page \($0)") } ?? CG.tr("Opened at the task"))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("reminder.bar.where")
            }
            if !checked, !wasDone {
                Button(action: done) { KLabel("Done", systemImage: "checkmark") }
                    .buttonStyle(.inkProminent)
                    .accessibilityIdentifier("reminder.bar.done")
                Menu {
                    ForEach(ReminderLater.allCases) { choice in
                        Button(choice.title) { later(choice) }
                    }
                } label: {
                    KLabel("Later", systemImage: "clock")
                }
                .buttonStyle(.inkBar)
                .accessibilityIdentifier("reminder.bar.later")
            }
            Button(action: onTasks) { KLabel("Tasks", systemImage: "chevron.backward") }
                .buttonStyle(.inkBar)
                .accessibilityIdentifier("reminder.bar.tasks")
            Button { ReminderArrival.shared.current = nil } label: {
                Image(systemName: "xmark").frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityLabel(Text(k: "Close"))
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 8, y: 2))
        .overlay(Capsule().strokeBorder(colors.outline))
        .foregroundStyle(colors.onSurface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reminder.bar")
        .task(id: arrival.taskID) {
            if let id = arrival.objectID, let box = model.object(id) { wasDone = box.bool("checked") == true }
        }
    }

    /// Ticks the box on the page; on another page through the core.
    private func done() {
        var ticked = false
        if let id = arrival.objectID, model.currentPage?.id == arrival.pageID {
            ticked = model.tickCheckbox(id)
        }
        if !ticked {
            model.flushSaves()
            do {
                try NotebookTasks.complete(taskID: arrival.taskID, library: model.library)
            } catch {
                model.toast = EditorToast(message: error.userMessage)
                return
            }
        }
        withInkAnimation(Tokens.Motion.crossfade) { checked = true }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if ReminderArrival.shared.current == arrival { ReminderArrival.shared.current = nil }
        }
    }

    /// Later writes the new time with the checkbox, so every device follows.
    private func later(_ choice: ReminderLater) {
        let at = choice.date(from: Date())
        do {
            try model.library.knowledge?.snoozeTask(arrival.taskID, untilMs: at.epochMs)
        } catch {
            model.toast = EditorToast(message: error.userMessage)
            return
        }
        model.toast = EditorToast(message: KL.tr("Reminder moved to \(TaskDates.reminderLabel(DayString.reminderValue(at), due: DayString.today))"))
        ReminderArrival.shared.current = nil
        Task { await ReminderScheduler.shared.reschedule(library: model.library) }
    }
}
