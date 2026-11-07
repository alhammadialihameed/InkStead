// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Flow 9, a reminder that arrives: opening it lands on the task (Notify A4,
// the note scrolled to the line and the line flashed, with the bar "Reminder,
// today 16:00 · Opened at the task on line 20" and Done, Later and Tasks),
// and reminders that rang while the tablet was off come together as one
// "3 missed reminders" (Notify A2).

/// The reminder the app was just opened from.
@MainActor
@Observable
final class ReminderArrival {
    static let shared = ReminderArrival()

    struct Arrival: Equatable {
        var path: String
        var line: Int
        var taskID: String
        var fireAt: Date
        /// A handwritten task: its page and checkbox in the notebook at `path`.
        var pageID: String? = nil
        var objectID: String? = nil
    }

    var current: Arrival?

    /// "Reminder, today 16:00" or "Reminder, Fri, Oct 23 16:00".
    static func title(_ fireAt: Date, now: Date = Date(), locale: Locale = AppSettings.shared.locale) -> String {
        let time = fireAt.formatted(Date.FormatStyle(locale: locale).hour().minute())
        if Calendar.current.isDate(fireAt, inSameDayAs: now) { return KL.tr("Reminder, today \(time)") }
        return KL.tr("Reminder, \(TaskDates.weekdayDate(DayString.make(fireAt), locale: locale)) \(time)")
    }
}

extension MarkdownEditorModel {
    /// The task on line `line` (from 0), if that line is one.
    func taskLine(_ line: Int) -> (range: NSRange, task: TaskLine)? {
        let ns = text as NSString
        guard let range = MarkdownText.rangeOfLine(line, in: ns), let task = TaskLine(ns.substring(with: range)) else { return nil }
        return (range, task)
    }

    /// Writes `fields` on the task on line `line`, as the core would.
    func setFields(onLine line: Int, _ fields: TaskFieldValues) {
        guard let current = taskLine(line) else { return }
        let written = TaskLineWriter.markdown((text as NSString).substring(with: current.range), fields: fields,
                                              dataview: KnowledgeSettings.shared.taskSyntax == "dataview")
        let caret = NSRange(location: current.range.location + (written as NSString).length, length: 0)
        apply(MarkdownFormatting.Edit(range: current.range, replacement: written, selection: caret))
    }
}

/// The bar over a note opened from a reminder (Notify A4).
struct ReminderArrivalBar: View {
    let model: MarkdownEditorModel
    let arrival: ReminderArrival.Arrival
    let onTasks: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var checked = false

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: checked ? "checkmark.circle.fill" : "bell")
                .foregroundStyle(checked ? colors.success : colors.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: checked ? KL.tr("Checked off") : ReminderArrival.title(arrival.fireAt))
                    .font(.subheadline.weight(.semibold))
                Text(k: checked ? "In the file, on all your devices" : "Opened at the task on line \(arrival.line + 1)")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            if !checked, let task = model.taskLine(arrival.line), !task.task.done {
                Button {
                    model.toggleTask(line: arrival.line)
                    withInkAnimation(Tokens.Motion.crossfade) { checked = true }
                    Task {
                        try? await Task.sleep(for: .seconds(2.5))
                        if ReminderArrival.shared.current == arrival { ReminderArrival.shared.current = nil }
                    }
                } label: { KLabel("Done", systemImage: "checkmark") }
                    .buttonStyle(.inkProminent)
                    .accessibilityIdentifier("reminder.bar.done")
                Menu {
                    ForEach(ReminderLater.allCases) { choice in
                        Button(choice.title) { later(choice, task: task.task) }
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
    }

    /// Later writes the new time into the line, so every device follows.
    private func later(_ choice: ReminderLater, task: TaskLine) {
        var fields = task.fields
        let at = choice.date(from: Date())
        fields.reminder = DayString.reminderValue(at)
        model.setFields(onLine: arrival.line, fields)
        model.saveNow()
        ToastCenter.post(KL.tr("Reminder moved to \(TaskDates.reminderLabel(DayString.reminderValue(at), due: DayString.today))"))
        ReminderArrival.shared.current = nil
    }
}

/// Reminders that rang while the tablet was off and are still open (Notify A2).
struct MissedRemindersSheet: View {
    let reminders: [ReminderEntry]
    let onOpen: (ReminderEntry) -> Void
    let onTasks: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store
    @State private var handled: Set<String> = []
    @State private var allLater = false

    private var left: Int { reminders.filter { !handled.contains($0.taskID) }.count }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                BrandMark()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: allLater ? KL.tr("Later, in 1 hour") : left == 0 ? KL.tr("All handled") : MissedReminders.title(left))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(k: allLater ? "They ring again in an hour." : left == 0 ? "Checked off in their files." : "Your tablet was off when these were due.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                Spacer()
            }
            .padding(Tokens.Spacing.s4)
            .background(colors.surface)
            Divider()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(reminders) { reminder in
                        row(reminder)
                        Divider()
                    }
                }
            }
            HStack(spacing: 0) {
                Button {
                    dismiss()
                    onTasks()
                } label: { Text(k: "Open Tasks").frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget) }
                    .accessibilityIdentifier("missed.openTasks")
                Divider().frame(height: Tokens.Size.hitTarget)
                Button { laterAll() } label: {
                    Text(k: allLater ? "Moved by an hour" : "All later, 1 hour").frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                }
                .disabled(allLater || left == 0)
                .accessibilityIdentifier("missed.allLater")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.accent)
            .buttonStyle(.plain)
            .padding(.vertical, Tokens.Spacing.s1)
        }
        .background(colors.surfaceRaised)
        .presentationDetents([.medium, .large])
    }

    private func row(_ reminder: ReminderEntry) -> some View {
        let done = handled.contains(reminder.taskID)
        return HStack(spacing: Tokens.Spacing.s3) {
            Button { onOpen(reminder) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: TaskText.display(reminder.title))
                        .font(.body)
                        .strikethrough(done)
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: meta(reminder))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if done {
                Text(k: "Done").font(.footnote.weight(.semibold)).foregroundStyle(colors.success)
            } else {
                Button { check(reminder) } label: { KLabel("Done", systemImage: "checkmark") }
                    .buttonStyle(.inkBar)
                    .disabled(allLater)
                    .accessibilityLabel(Text(k: "Check off \(TaskText.display(reminder.title))"))
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s2)
    }

    /// "todo.txt, line 2 · Yesterday 18:00".
    private func meta(_ reminder: ReminderEntry) -> String {
        let name = reminder.path.lowercased().hasSuffix(".md") ? LibraryPath.stem(reminder.path) : LibraryPath.lastComponent(reminder.path)
        // A handwritten task has a page, not a line.
        let place = NotebookTasks.isNotebook(reminder.path) ? LibraryPath.stem(reminder.path) : KL.tr("\(name), line \(reminder.line + 1)")
        let day = DayString.make(reminder.fireAt)
        let time = reminder.fireAt.formatted(Date.FormatStyle(locale: AppSettings.shared.locale).hour().minute())
        let when = day == DayString.today ? time
            : day == DayString.adding(days: -1, to: DayString.today) ? KL.tr("Yesterday") + " " + time
            : TaskDates.weekdayDate(day) + " " + time
        return place + " · " + when
    }

    private func check(_ reminder: ReminderEntry) {
        guard let backend = store.backend else { return }
        try? NotebookTasks.complete(taskID: reminder.taskID, library: backend)
        withInkAnimation(Tokens.Motion.crossfade) { _ = handled.insert(reminder.taskID) }
        store.changed()
    }

    private func laterAll() {
        let now = Date()
        for reminder in reminders where !handled.contains(reminder.taskID) {
            ReminderScheduler.shared.later(.hour, taskID: reminder.taskID, now: now)
        }
        withInkAnimation(Tokens.Motion.crossfade) { allLater = true }
        store.changed()
    }
}
