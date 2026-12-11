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

    /// The design's six callouts, shown first (flow 3, M6).
    static let callouts = ["note", "tip", "warning", "danger", "example", "quote"]
    /// The other built-in types, under "More types…".
    static var moreCallouts: [String] {
        StubKnowledge.builtInCallouts.map(\.name).filter { !callouts.contains($0) }
    }

    /// The blocks this menu offers on this device, in its order. The "/" popover (flow 3, M9) shows the same list.
    /// Not a default argument: a default is evaluated outside the main actor, and `InkBlockHost` is on it (Swift 6).
    @MainActor static func items() -> [InsertBlockItem] {
        items(canInk: InkBlockHost.canCreate)
    }

    /// The blocks, with the handwriting block first when `canInk`.
    static func items(canInk: Bool) -> [InsertBlockItem] {
        var items: [InsertBlockItem] = []
        if canInk {
            items.append(InsertBlockItem(id: "handwriting", title: "Handwriting block", systemImage: "pencil.tip", kind: .handwriting))
        }
        items += [
            InsertBlockItem(id: "table", title: "Table", systemImage: "tablecells", kind: .table),
            InsertBlockItem(id: "callout", title: "Callout", systemImage: "text.bubble", kind: .callout),
            InsertBlockItem(id: "math", title: "Math block", systemImage: "sum", kind: .math),
            InsertBlockItem(id: "code", title: "Code block", systemImage: "chevron.left.forwardslash.chevron.right", kind: .code),
            InsertBlockItem(id: "diagram", title: "Diagram", systemImage: "point.3.connected.trianglepath.dotted", kind: .diagram),
            InsertBlockItem(id: "columns2", title: "Two columns", systemImage: "rectangle.split.2x1", kind: .columns(2)),
            InsertBlockItem(id: "columns3", title: "Three columns", systemImage: "rectangle.split.3x1", kind: .columns(3)),
            InsertBlockItem(id: "embed", title: "Embed a note or file", systemImage: "doc.badge.plus", kind: .embed),
            InsertBlockItem(id: "template", title: "Insert template", systemImage: "doc.on.doc", kind: .template),
        ]
        return items
    }

    /// Inserts `item` at the cursor. The callout of the "/" popover is a note callout; the menu
    /// offers every type in its Callout submenu.
    static func perform(_ item: InsertBlockItem, model: MarkdownEditorModel, onTemplate: () -> Void) {
        switch item.kind {
        case .handwriting: model.insertInkBlock()
        case .table: insertTable(model)
        case .callout: insertCallout("note", foldable: false, model: model)
        case .math: insertMath(model)
        case .code: insertCode(model)
        case .diagram: model.insertBlock("```mermaid\nflowchart LR\n  A --> B\n```\n", caret: 24)
        case .columns(let count): insertColumns(count, model)
        case .embed: insertEmbed(model)
        case .template: onTemplate()
        }
    }

    var body: some View {
        InkMenuButton {
            ForEach(Self.items()) { item in
                switch item.kind {
                case .callout:
                    InkMenuButton {
                        Self.calloutButtons(model)
                    } label: {
                        KLabel(item.titleKey, systemImage: item.systemImage)
                    }
                case .template:
                    Divider()
                    InkMenuItemButton(action: onTemplate) { KLabel(item.titleKey, systemImage: item.systemImage) }
                default:
                    InkMenuItemButton { Self.perform(item, model: model, onTemplate: onTemplate) } label: {
                        KLabel(item.titleKey, systemImage: item.systemImage)
                    }
                }
            }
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
            calloutButton(type, foldable: false, model)
        }
        InkMenuButton {
            ForEach(moreCallouts, id: \.self) { type in
                calloutButton(type, foldable: false, model)
            }
        } label: {
            Text(k: "More types…")
        }
        .accessibilityIdentifier("format.calloutMore")
        Divider()
        InkMenuButton {
            ForEach(callouts, id: \.self) { type in
                calloutButton(type, foldable: true, model)
            }
            InkMenuButton {
                ForEach(moreCallouts, id: \.self) { type in
                    calloutButton(type, foldable: true, model)
                }
            } label: {
                Text(k: "More types…")
            }
        } label: {
            KLabel("Foldable", systemImage: "chevron.right.square")
        }
        .accessibilityIdentifier("format.calloutFoldable")
    }

    /// The Markdown snippet for a callout of `type`, starting folded (`> [!type]-`) when `foldable`.
    static func calloutSnippet(_ type: String, foldable: Bool = false) -> String {
        "> [!\(type)]\(foldable ? "-" : "")\n> \n"
    }

    static func insertCallout(_ type: String, foldable: Bool = false, model: MarkdownEditorModel) {
        let snippet = calloutSnippet(type, foldable: foldable)
        model.insertBlock(snippet, caret: (snippet as NSString).length - 1)
    }

    /// Inserts `![[]]` and leaves the cursor between the brackets so the note and file picker opens (`3:md-insert`).
    static func insertEmbed(_ model: MarkdownEditorModel) {
        if model.mode == .reading { model.setMode(.live) }
        model.insertBlock("![[]]\n", caret: 3)
        model.updateLinkQuery()
    }

    /// One callout type, with the syntax it writes under its name.
    private static func calloutButton(_ type: String, foldable: Bool, _ model: MarkdownEditorModel) -> some View {
        InkMenuItemButton {
            insertCallout(type, foldable: foldable, model: model)
        } label: {
            Label {
                Text(verbatim: CalloutCatalog.builtIn.resolve(type).defaultTitle)
                Text(verbatim: "> [!\(type)]\(foldable ? "-" : "")")
            } icon: {
                Image(systemName: CalloutCatalog.builtIn.resolve(type).style.icon)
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
    static func insertColumns(_ count: Int, _ model: MarkdownEditorModel) {
        let column = "::: column\n\n:::\n"
        let snippet = "::::: columns\n" + String(repeating: column, count: count) + ":::::\n"
        model.insertBlock(snippet, caret: ("::::: columns\n::: column\n" as NSString).length)
    }
}

/// One block of the Insert menu and the "/" popover.
struct InsertBlockItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case handwriting, table, callout, math, code, diagram, columns(Int), embed, template
    }

    let id: String
    /// The English title, a key of the Knowledge table.
    let title: String
    let systemImage: String
    let kind: Kind

    var titleKey: LocalizedStringKey { LocalizedStringKey(title) }
    /// The title in the app's language.
    var localizedTitle: String { KL.tr(String.LocalizationValue(title)) }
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
            InkTapArea(action: onAccept) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: match.time == nil ? "calendar" : "bell")
                    Text(verbatim: label).lineLimit(wrappingAtLargeSizes: 1)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onAccentContainer)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(minHeight: 36)
                .background(Capsule().fill(colors.accentContainer))
            }
            .accessibilityHint(Text(k: "Adds the date to the task"))
            InkTapArea(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: 36, height: 36)
            }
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

// MARK: - Daily notes

/// Previous and next day and a month calendar above a daily note (MD-12 step 3).
struct DailyNoteBar: View {
    let model: MarkdownEditorModel
    let onOpenNote: (String, Int?, String?) -> Void

    @Environment(\.inkColors) private var colors
    @State private var showsCalendar = false
    @State private var picked = Date()
    @State private var marked: Set<String> = []
    /// A day stepped to that has no note yet (flow 3, M10): browsing makes no file; the bar
    /// offers "Create daily note" instead.
    @State private var emptyDay: String?

    /// True when the note sits in the daily notes folder.
    static func applies(to path: String) -> Bool {
        let folder = KnowledgeSettings.shared.dailyFolder
        return LibraryPath.parent(path) == folder && path.lowercased().hasSuffix(".md")
    }

    /// The open note's day, when its name is one (YYYY-MM-DD).
    private var noteDay: String? {
        let stem = LibraryPath.stem(model.path)
        return DayString.date(stem) == nil ? nil : String(stem.prefix(10))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            bar
            if let emptyDay {
                emptyDayCard(emptyDay)
            }
        }
    }

    /// Lumen (LumenFlags.knowledge, off by default): round glass steppers, the day as a pill in words and Today as a
    /// pill; the same actions.
    private var lumen: Bool { LumenKnowledge.isOn }

    /// "Monday 8 December" for a day (YYYY-MM-DD); the text as it is otherwise.
    private func dayWords(_ day: String) -> String {
        DayString.date(day).map {
            $0.formatted(Date.FormatStyle(locale: AppSettings.shared.locale).weekday(.wide).day().month(.wide))
        } ?? day
    }

    private func lumenStep(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.onSurface)
            .frame(width: 36, height: 36)
            .lumenGlass(in: Circle())
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
    }

    private var bar: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            InkTapArea { step(-1) } label: {
                if lumen {
                    lumenStep("chevron.backward")
                } else {
                    Image(systemName: "chevron.backward").frame(width: Tokens.Size.hitTarget, height: 36)
                }
            }
            .accessibilityLabel(Text(k: "Previous day"))
            InkTapArea { showsCalendar = true } label: {
                if lumen {
                    LumenToolPill {
                        Label {
                            Text(verbatim: dayWords(emptyDay ?? LibraryPath.stem(model.path)))
                                .lineLimit(wrappingAtLargeSizes: 1)
                        } icon: {
                            Image(systemName: "calendar")
                        }
                    }
                    .frame(minHeight: Tokens.Size.hitTarget)
                } else {
                    Label {
                        Text(verbatim: emptyDay ?? LibraryPath.stem(model.path))
                    } icon: {
                        Image(systemName: "calendar")
                    }
                    .font(.subheadline.weight(.medium))
                }
            }
            .accessibilityLabel(Text(k: "Choose a day"))
            .popover(isPresented: $showsCalendar) {
                VStack(spacing: Tokens.Spacing.s2) {
                    InkDatePicker(selection: $picked, kind: .graphical) { Text(k: "Day") }
                        .environment(\.locale, AppSettings.shared.locale)
                    if !marked.isEmpty {
                        Text(k: "\(marked.count) daily notes this month")
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    let day = DayString.make(picked)
                    if hasNote(day) {
                        InkButton { open(day) } label: { Text(k: "Open") }
                    } else {
                        InkButton { open(day) } label: { Text(k: "Create daily note") }
                            .accessibilityIdentifier("daily.create")
                    }
                }
                .padding()
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.sheet)
                .task(id: DayString.month(picked)) {
                    let month = DayString.month(picked)
                    marked = Set((try? model.library.knowledge?.dailyNoteDates(month: month)) ?? [])
                }
            }
            InkTapArea { step(1) } label: {
                if lumen {
                    lumenStep("chevron.forward")
                } else {
                    Image(systemName: "chevron.forward").frame(width: Tokens.Size.hitTarget, height: 36)
                }
            }
            .accessibilityLabel(Text(k: "Next day"))
            Spacer(minLength: 0)
            InkTapArea { open(DayString.today) } label: {
                if lumen {
                    LumenToolPill { Text(k: "Today") }
                        .frame(minHeight: Tokens.Size.hitTarget)
                } else {
                    Text(k: "Today")
                }
            }
            .font(.subheadline)
        }
        .foregroundStyle(colors.accent)
        .padding(.horizontal, Tokens.Spacing.s2)
    }

    /// "No note for Tuesday 10 November", a line on the template, and Create daily note.
    private func emptyDayCard(_ day: String) -> some View {
        let name = DayString.date(day).map {
            $0.formatted(Date.FormatStyle(locale: AppSettings.shared.locale).weekday(.wide).day().month(.wide))
        } ?? day
        let shape = RoundedRectangle(cornerRadius: lumen ? 28 : Tokens.Radius.m, style: .continuous)
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            if lumen {
                // Lumen: the board's hero card (`kh-hero`): the over-line in tint, the day, the line, Create.
                Text(verbatim: LumenKnowledgeStrings.tr("Daily note"))
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .foregroundStyle(colors.accent)
                Text(verbatim: name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Text(k: "No note for \(name)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
            }
            Text(k: "Make it from your Daily note template: plan, log and links.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
            InkButton { open(day) } label: {
                if lumen {
                    Label { Text(k: "Create daily note") } icon: { Image(systemName: "plus") }
                } else {
                    Text(k: "Create daily note")
                }
            }
            .padding(.top, lumen ? Tokens.Spacing.s1 : 0)
            .accessibilityIdentifier("daily.create")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(lumen ? Tokens.Spacing.s5 : Tokens.Spacing.s3)
        .background(lumen ? colors.surfaceRaised : colors.surfaceSunken, in: shape)
        .modifier(LumenCardShadowIf(on: lumen, shape: shape))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("daily.empty")
    }

    /// True when `day` (YYYY-MM-DD) has a daily note, without making one.
    private func hasNote(_ day: String) -> Bool {
        if day.hasPrefix(DayString.month(picked)), marked.contains(where: { $0.hasPrefix(day) }) { return true }
        let dates = (try? model.library.knowledge?.dailyNoteDates(month: String(day.prefix(7)))) ?? []
        return dates.contains { $0.hasPrefix(day) }
    }

    private func step(_ delta: Int) {
        model.saveNow()
        guard let knowledge = model.library.knowledge else { return }
        if let current = noteDay {
            // Flow 3, M10: only days that have a note open; others show the empty day.
            let target = DayString.adding(days: delta, to: emptyDay ?? current)
            if target == current {
                emptyDay = nil
            } else if hasNote(target) {
                emptyDay = nil
                open(target)
            } else {
                emptyDay = target
            }
            return
        }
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
        emptyDay = nil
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
                                InkTextField(Text(verbatim: prompt.question), text: binding(prompt.key))
                            } else {
                                InkPicker(selection: binding(prompt.key), kind: .menu) {
                                    ForEach(prompt.options, id: \.self) { Text(verbatim: $0).tag($0) }
                                } label: {
                                    Text(verbatim: prompt.question)
                                }
                            }
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            InkBarButton { expand(asking.path) } label: { Text(k: "Continue") }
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
                        InkTapArea(inList: true) { expand(entry.path) } label: {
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
                                Image(systemName: entry.path == folderDefault ? "star.fill" : "doc.text").foregroundStyle(colors.accent)
                            }
                        }
                        // MD-11 step 7: every new note in the folder starts from it.
                        .contextMenu {
                            if entry.path == folderDefault {
                                InkMenuItemButton { setDefault(nil) } label: {
                                    KLabel("Stop using for new notes here", systemImage: "star.slash")
                                }
                            } else {
                                InkMenuItemButton { setDefault(entry.path) } label: {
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
                    InkBarButton { dismiss() } label: { Text(k: "Cancel") }
                }
            }
            .inkAlert(
                Text(k: "This template can't be used"),
                isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }),
                message: Text(verbatim: failure ?? ""),
                actions: [InkAlertAction(Text(k: "OK"), role: .cancel)]
            )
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
