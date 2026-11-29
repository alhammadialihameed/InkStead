// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The M6 rows of Settings: notes and blocks, templates and daily notes,
/// tasks and reminders, todo.txt and calendar.txt, slides and quick capture.
/// Most settings sync with the library (SYN-10); the reminder switch stays
/// on this device.
struct KnowledgeSettingsSection: View {
    var body: some View {
        Section {
            NavigationLink { MarkdownBlockSettings().settingsDone() } label: { KLabel("Formulas, diagrams and code", systemImage: "function") }
            NavigationLink { TemplateSettings().settingsDone() } label: { KLabel("Templates and daily notes", systemImage: "doc.on.doc") }
            NavigationLink { TaskSettings().settingsDone() } label: { KLabel("Tasks and reminders", systemImage: "checklist") }
            NavigationLink { TextFileSettings().settingsDone() } label: { KLabel("todo.txt and calendar.txt", systemImage: "text.badge.checkmark") }
            NavigationLink { SlideSettings().settingsDone() } label: { KLabel("Slides", systemImage: "play.rectangle") }
            NavigationLink { CaptureSettings().settingsDone() } label: { KLabel("Quick capture", systemImage: "square.and.pencil") }
        } header: {
            SettingsSectionHeader(Text(k: "Notes and tasks"), scope: .followsYou)
        }
        .accessibilityIdentifier("settings.knowledge")
    }
}

/// Settings › Markdown: the editor new and opened notes use on this device (#184). A note
/// switched on its own in More › Editor keeps its choice.
struct MarkdownEditorSettingsSection: View {
    @AppStorage(MarkdownEditorModeStore.defaultKey) private var editorMode = MarkdownEditorMode.simple

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text(k: "Editor for new and opened notes")
                InkSegmentedControl(Text(k: "Editor for new and opened notes"), selection: $editorMode, segments: [
                    InkSegment(MarkdownEditorMode.simple, Text(k: "Simple")),
                    InkSegment(MarkdownEditorMode.advanced, Text(k: "Advanced")),
                ])
            }
            .padding(.vertical, Tokens.Spacing.s1)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.markdownEditor")
        } header: {
            SettingsSectionHeader(Text(k: "Editor"), scope: .thisDevice)
        } footer: {
            Text(k: "Simple is like a notes app; Advanced shows Markdown with every tool. A note switched on its own in More › Editor keeps its choice.")
        }
    }
}

private struct MarkdownBlockSettings: View {
    private var s: KnowledgeSettings { .shared }

    var body: some View {
        Form {
            Section {
                InkToggle(isOn: s.binding("markdown.renderMath", true)) { Text(k: "Show formulas") }
                InkToggle(isOn: s.binding("markdown.renderDiagrams", true)) { Text(k: "Show diagrams") }
            } footer: {
                if !RenderService.hasAssets {
                    Text(k: "Formulas and diagrams can't be drawn in this build.")
                } else {
                    Text(k: "Drawn on this device, without a network connection.")
                }
            }
            Section {
                InkToggle(isOn: s.binding("markdown.codeLineNumbers", false)) { Text(k: "Line numbers in code") }
                InkToggle(isOn: s.binding("markdown.codeWrap", false)) { Text(k: "Wrap long code lines") }
                InkStepper(Text(k: "Tab width"), value: s.binding("markdown.tabWidth", 4), in: 1...8)
            } header: {
                Text(k: "Code")
            }
            Section {
                InkToggle(isOn: s.binding("markdown.stackColumns", true)) { Text(k: "Stack columns on narrow screens") }
            } header: {
                Text(k: "Columns")
            }
        }
        .navigationTitle(Text(k: "Formulas, diagrams and code"))
    }
}

private struct TemplateSettings: View {
    private var s: KnowledgeSettings { .shared }

    var body: some View {
        Form {
            Section {
                InkTextField(Text(k: "Templates folder"), text: s.binding("templates.folder", "Templates"), leftToRight: true)
            } footer: {
                Text(k: "Notes in this folder show up when you insert a template (Cmd-T).")
            }
            Section {
                InkTextField(Text(k: "Daily notes folder"), text: s.binding("daily.folder", "Daily notes"), leftToRight: true)
                InkTextField(Text(k: "File name format"), text: s.binding("daily.format", "YYYY-MM-DD"), leftToRight: true)
                    .environment(\.layoutDirection, .leftToRight)
                InkToggle(isOn: s.binding("daily.openOnLaunch", false)) { Text(k: "Open today's note at launch") }
            } header: {
                Text(k: "Daily notes")
            } footer: {
                Text(k: "A vault from Obsidian keeps its own daily note settings; Inkstead reads them.")
            }
        }
        .navigationTitle(Text(k: "Templates and daily notes"))
    }
}

private struct TaskSettings: View {
    private var s: KnowledgeSettings { .shared }
    @State private var reminderTime = Date()

    var body: some View {
        Form {
            Section {
                InkToggle(isOn: Binding(get: { s.remindersOnThisDevice }, set: { on in
                    UserDefaults.standard.set(on, forKey: "knowledge.tasks.remindersEnabled")
                    s.pull()
                    Task { await ReminderScheduler.shared.reschedule(library: ReminderScheduler.shared.libraryProvider()) }
                })) { Text(k: "Reminders on this device") }
                InkDatePicker(selection: Binding(get: { Self.time(s.defaultReminderTime) }, set: { date in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                    s.set("tasks.defaultReminderTime", String(format: "%02d:%02d", c.hour ?? 9, c.minute ?? 0))
                }), kind: .time) { Text(k: "Default reminder time") }
                InkToggle(isOn: s.binding("tasks.timeSensitive", false)) { Text(k: "Time sensitive") }
            } header: {
                Text(k: "Reminders")
            } footer: {
                Text(k: "Inkstead keeps the next 60 reminders scheduled on this device.")
            }
            Section {
                InkToggle(isOn: s.binding("tasks.naturalLanguage", true)) { Text(k: "Recognize dates while typing") }
                InkPicker(selection: s.binding("tasks.syntax", "emoji")) {
                    Text(k: "Tasks plugin (📅 2026-10-30)").tag("emoji")
                    Text(k: "Dataview ([due:: 2026-10-30])").tag("dataview")
                    // Flow 8 `pick-dates`: a typed date stays plain text where it was typed.
                    Text(kept: "Plain date (2026-10-30)").tag("plain")
                } label: { Text(k: "Write dates as") }
            } header: {
                Text(k: "Tasks")
            }
            Section {
                InkToggle(isOn: s.binding("tasks.checklistMoveChecked", true)) { Text(k: "Move checked items to the bottom") }
                InkToggle(isOn: s.binding("tasks.checklistCollapsed", false)) { Text(k: "Collapse checked items") }
                InkToggle(isOn: s.binding("tasks.checklistStrike", true)) { Text(k: "Strike through checked items") }
            } header: {
                Text(k: "Checklists")
            }
        }
        .navigationTitle(Text(k: "Tasks and reminders"))
    }

    static func time(_ value: String) -> Date {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: parts.first ?? 9, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: Date()) ?? Date()
    }
}

private struct TextFileSettings: View {
    private var s: KnowledgeSettings { .shared }

    var body: some View {
        Form {
            Section {
                InkTextField(Text(k: "File"), text: s.binding("todo.path", "todo.txt"), leftToRight: true)
                InkTextField(Text(k: "Done file"), text: s.binding("todo.donePath", "done.txt"), leftToRight: true)
                InkPicker(selection: s.binding("todo.defaultView", "list")) {
                    Text(k: "List").tag("list")
                    Text(k: "Text").tag("text")
                } label: { Text(k: "Open as") }
                InkToggle(isOn: s.binding("todo.creationDate", true)) { Text(k: "Add the creation date") }
                InkToggle(isOn: s.binding("todo.hideFuture", true)) { Text(k: "Hide tasks that start later") }
            } header: {
                Text(verbatim: "todo.txt")
            }
            Section {
                InkTextField(Text(k: "File"), text: s.binding("calendar.path", "calendar.txt"), leftToRight: true)
                InkPicker(selection: s.binding("calendar.defaultView", "list")) {
                    Text(k: "List").tag("list")
                    Text(k: "Week").tag("week")
                    Text(k: "Month").tag("month")
                    Text(k: "Text").tag("text")
                } label: { Text(k: "Open as") }
                InkToggle(isOn: s.binding("calendar.reminders", false)) { Text(k: "Remind me of entries with a time") }
                InkStepper(Text(k: "How long before"), value: s.binding("calendar.leadMinutes", 15), in: 0...120, step: 5,
                           valueText: Text(k: "\(s.calendarLeadMinutes) minutes before"))
                InkToggle(isOn: s.binding("calendar.hijri", false)) { Text(k: "Show Hijri dates") }
            } header: {
                Text(verbatim: "calendar.txt")
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .navigationTitle(Text(k: "todo.txt and calendar.txt"))
    }
}

private struct SlideSettings: View {
    private var s: KnowledgeSettings { .shared }

    var body: some View {
        Form {
            InkStepper(Text(k: "Ink on slides"), value: s.binding("slides.inkSeconds", 3), in: 1...30,
                       valueText: Text(k: "Ink fades after \(s.slideInkSeconds) seconds"))
            InkToggle(isOn: s.binding("slides.pencilDoubleTapNext", true)) { Text(k: "Double tap on the pencil for the next slide") }
            InkPicker(selection: s.binding("slides.presentOnExternal", "ask")) {
                Text(k: "Ask").tag("ask")
                Text(k: "Always").tag("always")
                Text(k: "Never").tag("never")
            } label: { Text(k: "Use an external display") }
            InkToggle(isOn: s.binding("slides.autoFit", true)) { Text(k: "Shrink text to fit the slide") }
        }
        .navigationTitle(Text(k: "Slides"))
    }
}

private struct CaptureSettings: View {
    private var s: KnowledgeSettings { .shared }

    var body: some View {
        Form {
            InkPicker(selection: s.binding("quickCapture.defaultKind", s.captureKind)) {
                Text(k: "Handwritten note").tag("notebook")
                Text(k: "Typed note").tag("note")
            } label: { Text(k: "Quick note starts as") }
            InkToggle(isOn: s.binding("quickCapture.openAfterUnlock", true)) { Text(k: "Open the note after unlocking") }
            Section {
                Text(k: "Add the Quick capture widget to the Home Screen or the Lock Screen, or the Quick note control to Control Center.")
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
        }
        .navigationTitle(Text(k: "Quick capture"))
    }
}
