// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Tasks place in the Lumen design (board places/tasks.js), behind `LumenFlags.tasks`, off by default.
// Presentation only: the tasks, their dates, reminders (and their privacy rules) and the checkbox written back into
// the note or file are the TasksModel's and the core's, unchanged. These views draw the same values and call the same actions.

/// The Lumen Tasks place's own words (table "LumenTasks").
enum LumenTasksStrings {
    static let table = "LumenTasks"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// A task's checkbox in Lumen (board `pl-check`): a ring, filled with the check when done, popping in as it ticks.
/// Reduce Motion and e-ink: it changes at once (`inkAnimation`).
struct LumenTaskCheckbox: View {
    let done: Bool

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 24

    var body: some View {
        let size = min(side, 36)
        ZStack {
            Circle()
                .strokeBorder(TaskRowTokens.boxEdge(colors), lineWidth: 2)
                .opacity(done ? 0 : 1)
            Circle()
                .fill(TaskRowTokens.boxOn(colors))
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.5, weight: .bold))
                        .foregroundStyle(TaskRowTokens.check(colors))
                )
                .scaleEffect(done ? 1 : 0.4)
                .opacity(done ? 1 : 0)
        }
        .frame(width: size, height: size)
        .inkAnimation(Tokens.Motion.select, value: done)
        .accessibilityHidden(true)
    }
}

/// How a chip in a task row reads: the day it is due (overdue, today, later) or its reminder.
enum LumenTaskChipTone {
    case overdue, today, later, reminder, muted
}

/// A due date or reminder as a chip in a task row (board `pl-due`, `pl-tok`): the symbol and the words on a soft
/// capsule; overdue in the danger colors with its warning sign, so it never says it by color alone.
struct LumenTaskChip: View {
    let systemImage: String
    let text: Text
    let tone: LumenTaskChipTone

    @Environment(\.inkColors) private var colors
    @Environment(\.colorSchemeContrast) private var contrast

    private var fill: Color {
        switch tone {
        case .overdue: colors.dangerContainer
        case .today, .reminder: colors.accentContainer
        case .later, .muted: colors.surfaceSunken
        }
    }

    private var ink: Color {
        switch tone {
        case .overdue: colors.danger
        case .today, .reminder: colors.onAccentContainer
        case .later: colors.onSurface
        case .muted: colors.onSurfaceMuted
        }
    }

    var body: some View {
        Label { text } icon: { Image(systemName: systemImage) }
            .labelStyle(.titleAndIcon)
            .font(.footnote.weight(tone == .overdue || tone == .today ? .semibold : .medium))
            .foregroundStyle(ink)
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, 3)
            // Whole words always: the chip keeps its width and the task's title wraps beside it (Arabic "Add date").
            .fixedSize()
            .background(Capsule().fill(fill))
            .overlay {
                // With Increase Contrast the chip keeps an edge of its own color.
                if contrast == .increased { Capsule().strokeBorder(ink, lineWidth: 1) }
            }
    }
}

/// Parse the preview off the UI thread, and submit the exact text present at the tap.
struct LumenTaskQuickAdd: View {
    let onAdd: (TasksModel.Draft) async -> Bool

    @State private var parsed: (text: String, lang: String, draft: TasksModel.Draft)?
    @State private var saving = false

    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.inkColors) private var colors

    var body: some View {
        let lang = KL.lang
        let draft = parsed?.text == text && parsed?.lang == lang ? parsed?.draft : nil
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            input(draft)
                .padding(.horizontal, 12)
                .frame(minHeight: 56)
                .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18))
            if let draft, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let date = TaskDates.due(draft.due) + (draft.time.map { " " + $0 } ?? "")
                let reading = [LumenTasksStrings.tr("Read as"), date] + draft.tokens
                Text(verbatim: reading.joined(separator: " · "))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.onAccentContainer)
                    .padding(Tokens.Spacing.s2)
                    .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityIdentifier("tasks.quickAdd.preview")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.quickAdd")
        .task(id: lang + "|" + text) {
            let input = text
            guard !input.isEmpty else { parsed = nil; return }
            let value = await Task.detached(priority: .userInitiated) { TasksModel.Draft(input, lang: lang) }.value
            guard !Task.isCancelled, input == text else { return }
            parsed = (input, lang, value)
        }
    }

    private func input(_ draft: TasksModel.Draft?) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "plus.circle.fill")
                .font(.title3)
                .foregroundStyle(colors.accent)
                .accessibilityHidden(true)
            InkTextField(Text(verbatim: LumenTasksStrings.tr("New task")), text: $text,
                         prompt: Text(verbatim: LumenTasksStrings.tr("New task")), focus: $focused, labelHidden: true)
                .onSubmit { add() }
                .accessibilityIdentifier("tasks.quickAdd.field")
            InkButton(variant: .primary, action: { add() }) { Text(verbatim: LumenTasksStrings.tr("Add")) }
                .disabled(saving || text.isEmpty || draft?.title.isEmpty == true)
                .accessibilityIdentifier("tasks.quickAdd.add")
        }
    }

    private func add() {
        guard !saving, !text.isEmpty else { return }
        let input = text, lang = KL.lang
        saving = true
        Task {
            defer { saving = false }
            // Return can arrive before the last preview has finished parsing.
            let draft = await Task.detached(priority: .userInitiated) { TasksModel.Draft(input, lang: lang) }.value
            guard !draft.title.isEmpty, await onAdd(draft), input == text else { return }
            text = ""
            focused = false
        }
    }
}

/// The empty Tasks list in Lumen (board `emptyState` with the check art): the art, the same title and message as
/// before, and Clear filters when a filter hides every task.
struct LumenTasksEmpty: View {
    let title: Text
    let message: Text
    var clearFilters: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .largeTitle) private var art: CGFloat = 90

    var body: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            Circle()
                .fill(colors.accentContainer)
                .frame(width: art, height: art)
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: art * 0.4, weight: .semibold))
                        .foregroundStyle(colors.onAccentContainer)
                )
                .accessibilityHidden(true)
            title
                .font(.title3.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            message
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let clearFilters {
                InkButton(variant: .secondary, action: clearFilters) { Text(k: "Clear filters") }
                    .accessibilityIdentifier("tasks.clearFilters")
            }
        }
        .padding(Tokens.Spacing.s6)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.empty")
    }
}
