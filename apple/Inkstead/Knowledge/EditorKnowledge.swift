// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Controls the Markdown editor gets in M6: the insert menu for rich blocks
// (MD-13 to MD-18), the task date button and the typed-date chip (LRN-01,
// LRN-02 step 3), the daily note bar (MD-12) and the template picker (MD-11).

// MARK: - Insert menu

/// The "+" menu in the editor's title bar (flow 3): the handwriting block
/// and the table first, then callouts, math and the other blocks.
struct InsertBlockMenu: View {
    let model: MarkdownEditorModel
    let onTemplate: () -> Void

    @Environment(\.inkColors) private var colors

    static let callouts = ["note", "tip", "info", "warning", "question", "success", "danger", "quote"]

    var body: some View {
        Menu {
            if InkBlockHost.canCreate {
                Button { model.insertInkBlock() } label: { KLabel("Handwriting block", systemImage: "pencil.tip") }
            }
            Button { Self.insertTable(model) } label: { KLabel("Table", systemImage: "tablecells") }
            Menu {
                Self.calloutButtons(model)
            } label: {
                KLabel("Callout", systemImage: "text.bubble")
            }
            Button { Self.insertMath(model) } label: { KLabel("Math block", systemImage: "sum") }
            Button { Self.insertCode(model) } label: {
                KLabel("Code block", systemImage: "chevron.left.forwardslash.chevron.right")
            }
            Button { model.insertBlock("```mermaid\nflowchart LR\n  A --> B\n```\n", caret: 24) } label: {
                KLabel("Diagram", systemImage: "point.3.connected.trianglepath.dotted")
            }
            Button { insertColumns(2) } label: { KLabel("Two columns", systemImage: "rectangle.split.2x1") }
            Button { insertColumns(3) } label: { KLabel("Three columns", systemImage: "rectangle.split.3x1") }
            Divider()
            Button(action: onTemplate) { KLabel("Insert template", systemImage: "doc.on.doc") }
        } label: {
            Image(systemName: "plus")
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(k: "Insert"))
        .accessibilityIdentifier("format.insert")
    }

    /// The callout types, for this menu and the formatting bar's callout button.
    @ViewBuilder
    static func calloutButtons(_ model: MarkdownEditorModel) -> some View {
        ForEach(callouts, id: \.self) { type in
            Button {
                let snippet = "> [!\(type)]\n> \n"
                model.insertBlock(snippet, caret: (snippet as NSString).length - 1)
            } label: {
                Label(CalloutCatalog.builtIn.resolve(type).defaultTitle,
                      systemImage: CalloutCatalog.builtIn.resolve(type).style.icon)
            }
        }
    }

    static func insertTable(_ model: MarkdownEditorModel) {
        model.insertBlock("| Column | Column |\n| --- | --- |\n|  |  |\n", caret: 36)
    }

    static func insertMath(_ model: MarkdownEditorModel) {
        model.insertBlock("$$\n\n$$\n", caret: 3)
    }

    static func insertCode(_ model: MarkdownEditorModel) {
        model.insertBlock("```\n\n```\n", caret: 3)
    }

    /// Pandoc columns (MD-17), with the cursor in the first column.
    private func insertColumns(_ count: Int) {
        let column = "::: column\n\n:::\n"
        let snippet = "::::: columns\n" + String(repeating: column, count: count) + ":::::\n"
        model.insertBlock(snippet, caret: ("::::: columns\n::: column\n" as NSString).length)
    }
}

// MARK: - Dates on tasks

/// The chip that offers to turn "tomorrow 9:00" into task fields.
struct DateSuggestionChip: View {
    let match: NaturalDateMatch
    let onAccept: () -> Void
    let onDismiss: () -> Void

    @Environment(\.inkColors) private var colors

    private var label: String {
        var text = TaskDates.display(match.date)
        if let time = match.time { text += " " + time }
        if let recurrence = match.recurrence { text += " · " + Recurrence.display(recurrence) }
        return text
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Button(action: onAccept) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: match.time == nil ? "calendar" : "bell")
                    Text(verbatim: label).lineLimit(1)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onAccentContainer)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: 36)
                .background(Capsule().fill(colors.accentContainer))
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(k: "Adds the date to the task"))
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(k: "Keep as text"))
        }
        .transition(.inkSlide(.bottom))
    }
}

/// Date helpers for task rows and pickers.
enum TaskDates {
    /// "Today", "Tomorrow", "Yesterday", or a short date in the app language.
    static func display(_ day: String) -> String {
        let today = DayString.today
        if day == today { return KL.tr("Today") }
        if day == DayString.adding(days: 1, to: today) { return KL.tr("Tomorrow") }
        if day == DayString.adding(days: -1, to: today) { return KL.tr("Yesterday") }
        return date(day)
    }

    /// A short date in the app language, never a relative word.
    static func date(_ day: String) -> String {
        guard let date = DayString.date(day) else { return day }
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted).locale(AppSettings.shared.locale)
        return date.formatted(style)
    }

    /// A calendar day heading. Next to the Hijri date the Gregorian date
    /// always shows too, after "Today" and the other relative words.
    static func heading(_ day: String, withDate: Bool) -> String {
        let relative = display(day)
        guard withDate else { return relative }
        let full = date(day)
        return relative == full ? full : relative + " · " + full
    }

    static func time(_ value: String) -> String {
        guard let date = DayString.reminderDate(value) else { return value }
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppSettings.shared.locale))
    }
}

/// The date and reminder picker of flow 9: quick choices, a calendar, a
/// reminder time, repeat and priority.
struct TaskDateSheet: View {
    @State var fields: TaskFieldValues
    let onSave: (TaskFieldValues) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private var dueDate: Binding<Date> {
        Binding(
            get: { fields.due.flatMap { DayString.date($0) } ?? Date() },
            set: { fields.due = DayString.make($0) }
        )
    }

    private var hasReminder: Binding<Bool> {
        Binding(
            get: { fields.reminder != nil },
            set: { on in
                if on {
                    let day = fields.due ?? DayString.today
                    fields.due = day
                    fields.reminder = day + " " + KnowledgeSettings.shared.defaultReminderTime
                } else {
                    fields.reminder = nil
                }
            }
        )
    }

    private var reminderTime: Binding<Date> {
        Binding(
            get: { fields.reminder.flatMap { DayString.reminderDate($0) } ?? Date() },
            set: { time in
                let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                fields.reminder = (fields.due ?? DayString.today) + String(format: " %02d:%02d", c.hour ?? 9, c.minute ?? 0)
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: Tokens.Spacing.s2) {
                        quick(KL.tr("Today"), DayString.today)
                        quick(KL.tr("Tomorrow"), DayString.adding(days: 1, to: DayString.today))
                        quick(KL.tr("Next week"), DayString.adding(days: 7, to: DayString.today))
                        quick(KL.tr("No date"), nil)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    DatePicker(selection: dueDate, displayedComponents: .date) { Text(k: "Due") }
                        .datePickerStyle(.graphical)
                        .environment(\.locale, AppSettings.shared.locale)
                }
                Section {
                    Toggle(isOn: hasReminder) { KLabel("Remind me", systemImage: "bell") }
                    if fields.reminder != nil {
                        DatePicker(selection: reminderTime, displayedComponents: .hourAndMinute) { Text(k: "Time") }
                    }
                } footer: {
                    if fields.reminder != nil, !KnowledgeSettings.shared.remindersOnThisDevice {
                        Text(k: "Reminders are off on this device.")
                    }
                }
                Section {
                    Picker(selection: Binding(get: { fields.recurrence ?? "" }, set: { fields.recurrence = $0.isEmpty ? nil : $0 })) {
                        Text(k: "Never").tag("")
                        ForEach(Recurrence.presets, id: \.self) { rule in
                            Text(verbatim: Recurrence.display(rule)).tag(rule)
                        }
                        if let custom = fields.recurrence, !Recurrence.presets.contains(custom) {
                            Text(verbatim: custom).tag(custom)
                        }
                    } label: {
                        KLabel("Repeat", systemImage: "repeat")
                    }
                    Picker(selection: $fields.priority) {
                        Text(k: "None").tag(0)
                        Text(k: "Highest").tag(1)
                        Text(k: "High").tag(2)
                        Text(k: "Medium").tag(3)
                        Text(k: "Low").tag(4)
                        Text(k: "Lowest").tag(5)
                    } label: {
                        KLabel("Priority", systemImage: "flag")
                    }
                }
            }
            .navigationTitle(Text(k: "Date and reminder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text(k: "Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSave(fields)
                        dismiss()
                    } label: { Text(k: "Done") }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func quick(_ title: String, _ day: String?) -> some View {
        let selected = fields.due == day
        return Button {
            fields.due = day
            if day == nil { fields.reminder = nil }
            if let day, let reminder = fields.reminder {
                fields.reminder = day + " " + (reminder.split(separator: " ").dropFirst().joined(separator: " "))
            }
        } label: {
            Text(verbatim: title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(selected ? colors.onAccentContainer : colors.onSurface)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(selected ? colors.accentContainer : colors.surfaceSunken))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Daily notes

/// Previous and next day and a month calendar above a daily note (MD-12 step 3).
struct DailyNoteBar: View {
    let model: MarkdownEditorModel
    let onOpenNote: (String, Int?, String?) -> Void

    @Environment(\.inkColors) private var colors
    @State private var showsCalendar = false
    @State private var picked = Date()
    @State private var marked: Set<String> = []

    /// True when the note sits in the daily notes folder.
    static func applies(to path: String) -> Bool {
        let folder = KnowledgeSettings.shared.dailyFolder
        return LibraryPath.parent(path) == folder && path.lowercased().hasSuffix(".md")
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            Button { step(-1) } label: {
                Image(systemName: "chevron.backward").frame(width: Tokens.Size.hitTarget, height: 36)
            }
            .accessibilityLabel(Text(k: "Previous day"))
            Button { showsCalendar = true } label: {
                Label {
                    Text(verbatim: LibraryPath.stem(model.path))
                } icon: {
                    Image(systemName: "calendar")
                }
                .font(.subheadline.weight(.medium))
            }
            .accessibilityLabel(Text(k: "Choose a day"))
            .popover(isPresented: $showsCalendar) {
                VStack(spacing: Tokens.Spacing.s2) {
                    DatePicker(selection: $picked, displayedComponents: .date) { Text(k: "Day") }
                        .datePickerStyle(.graphical)
                        .environment(\.locale, AppSettings.shared.locale)
                    if !marked.isEmpty {
                        Text(k: "\(marked.count) daily notes this month")
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    Button { open(DayString.make(picked)) } label: { Text(k: "Open") }
                        .buttonStyle(.inkProminent)
                }
                .padding()
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.sheet)
                .task(id: DayString.month(picked)) {
                    let month = DayString.month(picked)
                    marked = Set((try? model.library.knowledge?.dailyNoteDates(month: month)) ?? [])
                }
            }
            Button { step(1) } label: {
                Image(systemName: "chevron.forward").frame(width: Tokens.Size.hitTarget, height: 36)
            }
            .accessibilityLabel(Text(k: "Next day"))
            Spacer(minLength: 0)
            Button { open(DayString.today) } label: { Text(k: "Today") }
                .font(.subheadline)
        }
        .foregroundStyle(colors.accent)
        .padding(.horizontal, Tokens.Spacing.s2)
    }

    private func step(_ delta: Int) {
        model.saveNow()
        guard let knowledge = model.library.knowledge else { return }
        do {
            if let entry = try knowledge.adjacentDaily(model.path, step: delta) {
                onOpenNote(entry.path, nil, nil)
            }
        } catch {
            model.errorMessage = error.userMessage
        }
    }

    private func open(_ day: String) {
        showsCalendar = false
        model.saveNow()
        do {
            guard let entry = try model.library.knowledge?.dailyNote(date: day) else { return }
            if entry.path != model.path { onOpenNote(entry.path, nil, nil) }
        } catch {
            model.errorMessage = error.userMessage
        }
    }
}

// MARK: - Templates

/// The answer of the template picker: the template, the context with the
/// prompt answers, and the expanded text.
struct TemplateChoice {
    var path: String
    var context: NoteTemplateContext
    var result: NoteTemplateResult
}

/// Picks a template from the templates folder and asks its questions (MD-11).
struct NoteTemplatePickerSheet: View {
    let library: LibraryBackend
    let title: String
    let folder: String
    /// A template to use right away (the folder's default); the sheet then
    /// only asks its questions.
    var preselected: String? = nil
    let onPick: (TemplateChoice) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var templates: [LibraryEntry] = []
    @State private var folderDefault: String?
    @State private var loaded = false
    @State private var asking: (path: String, prompts: [NoteTemplatePrompt])?
    @State private var answers: [String: String] = [:]
    @State private var failure: String?

    private static let clipboardMarker = "\u{1}clipboard\u{1}"

    var body: some View {
        NavigationStack {
            Group {
                if let asking {
                    Form {
                        ForEach(asking.prompts) { prompt in
                            if prompt.options.isEmpty {
                                TextField(text: binding(prompt.key)) { Text(verbatim: prompt.question) }
                            } else {
                                Picker(selection: binding(prompt.key)) {
                                    ForEach(prompt.options, id: \.self) { Text(verbatim: $0).tag($0) }
                                } label: {
                                    Text(verbatim: prompt.question)
                                }
                            }
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button { expand(asking.path) } label: { Text(k: "Continue") }
                        }
                    }
                } else if loaded && templates.isEmpty {
                    ContentUnavailableView {
                        Label { Text(k: "No templates yet") } icon: { Image(systemName: "doc.on.doc") }
                    } description: {
                        Text(k: "Put notes in the “\(KnowledgeSettings.shared.templatesFolder)” folder to use them as templates.")
                    }
                } else {
                    List(templates) { entry in
                        Button { expand(entry.path) } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: entry.name).foregroundStyle(colors.onSurface)
                                    if entry.parent != KnowledgeSettings.shared.templatesFolder {
                                        Text(verbatim: entry.parent).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                                    }
                                    if entry.path == folderDefault {
                                        Text(k: "Default for this folder").font(.caption).foregroundStyle(colors.accent)
                                    }
                                }
                            } icon: {
                                Image(systemName: entry.path == folderDefault ? "star.fill" : "doc.text")
                            }
                        }
                        // MD-11 step 7: every new note in the folder starts from it.
                        .contextMenu {
                            if entry.path == folderDefault {
                                Button { setDefault(nil) } label: {
                                    KLabel("Stop using for new notes here", systemImage: "star.slash")
                                }
                            } else {
                                Button { setDefault(entry.path) } label: {
                                    KLabel("Use for new notes in this folder", systemImage: "star")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(Text(k: "Templates"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text(k: "Cancel") }
                }
            }
            .alert(Text(k: "This template can't be used"), isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button(role: .cancel) {} label: { Text(k: "OK") }
            } message: {
                Text(verbatim: failure ?? "")
            }
        }
        .task {
            templates = (try? library.knowledge?.templates()) ?? []
            folderDefault = KnowledgeSettings.shared.folderTemplate(folder)
            loaded = true
            if let preselected, asking == nil { expand(preselected) }
        }
    }

    private func setDefault(_ template: String?) {
        KnowledgeSettings.shared.setFolderTemplate(folder, template: template)
        folderDefault = KnowledgeSettings.shared.folderTemplate(folder)
    }

    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { answers[key] ?? "" }, set: { answers[key] = $0 })
    }

    private func context(clipboard: String) -> NoteTemplateContext {
        NoteTemplateContext(title: title, folder: folder, nowMs: Date().epochMs, lang: KL.lang,
                            clipboard: clipboard, answers: answers)
    }

    private func expand(_ path: String) {
        guard let knowledge = library.knowledge else { return }
        do {
            // The clipboard is read only when the template uses it, so the
            // paste notice doesn't show for every template.
            var ctx = context(clipboard: Self.clipboardMarker)
            var result = try knowledge.expandTemplate(path, context: ctx)
            if result.text.contains(Self.clipboardMarker) {
                ctx = context(clipboard: UIPasteboard.general.string ?? "")
                result = try knowledge.expandTemplate(path, context: ctx)
            }
            let open = result.prompts.filter { answers[$0.key] == nil }
            if !open.isEmpty {
                for prompt in open { answers[prompt.key] = prompt.options.first ?? "" }
                asking = (path, open)
                return
            }
            if let warning = result.warning { ToastCenter.post(warning) }
            onPick(TemplateChoice(path: path, context: ctx, result: result))
            dismiss()
        } catch {
            failure = error.userMessage
        }
    }
}

/// Short notices from M6 screens, shown by the library's toast when there is one.
@MainActor
enum ToastCenter {
    static var handler: ((String) -> Void)?

    static func post(_ message: String) {
        handler?(message)
    }
}
