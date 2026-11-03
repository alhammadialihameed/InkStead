// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The M6 rows of Settings: notes and blocks, templates and daily notes,
/// tasks and reminders, todo.txt and calendar.txt, slides and quick capture.
/// Most settings sync with the library (SYN-10); the reminder switch stays
/// on this device.
struct KnowledgeSettingsSection: View {
    var body: some View {
        Section {
            NavigationLink { MarkdownBlockSettings() } label: { KLabel("Formulas, diagrams and code", systemImage: "function") }
            NavigationLink { TemplateSettings() } label: { KLabel("Templates and daily notes", systemImage: "doc.on.doc") }
            NavigationLink { TaskSettings() } label: { KLabel("Tasks and reminders", systemImage: "checklist") }
            NavigationLink { TextFileSettings() } label: { KLabel("todo.txt and calendar.txt", systemImage: "text.badge.checkmark") }
            NavigationLink { SlideSettings() } label: { KLabel("Slides", systemImage: "play.rectangle") }
            NavigationLink { CaptureSettings() } label: { KLabel("Quick capture", systemImage: "square.and.pencil") }
        } header: {
            SettingsSectionHeader(Text(k: "Notes and tasks"), scope: .followsYou)
        }
        .accessibilityIdentifier("settings.knowledge")
    }
}

private struct MarkdownBlockSettings: View {
    private var s: KnowledgeSettings { .shared }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: s.binding("markdown.renderMath", true)) { Text(k: "Show formulas") }
                Toggle(isOn: s.binding("markdown.renderDiagrams", true)) { Text(k: "Show diagrams") }
            } footer: {
                if !RenderService.hasAssets {
                    Text(k: "Formulas and diagrams can't be drawn in this build.")
                } else {
                    Text(k: "Drawn on this device, without a network connection.")
                }
            }
            Section {
                Toggle(isOn: s.binding("markdown.codeLineNumbers", false)) { Text(k: "Line numbers in code") }
                Toggle(isOn: s.binding("markdown.codeWrap", false)) { Text(k: "Wrap long code lines") }
                Stepper(value: s.binding("markdown.tabWidth", 4), in: 1...8) {
                    Text(k: "Tab width: \(s.tabWidth)")
                }
            } header: {
                Text(k: "Code")
            }
            Section {
                Toggle(isOn: s.binding("markdown.stackColumns", true)) { Text(k: "Stack columns on narrow screens") }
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
                TextField(text: s.binding("templates.folder", "Templates")) { Text(k: "Templates folder") }
            } footer: {
                Text(k: "Notes in this folder show up when you insert a template (Cmd-T).")
            }
            Section {
                TextField(text: s.binding("daily.folder", "Daily notes")) { Text(k: "Daily notes folder") }
                TextField(text: s.binding("daily.format", "YYYY-MM-DD")) { Text(k: "File name format") }
                    .environment(\.layoutDirection, .leftToRight)
                Toggle(isOn: s.binding("daily.openOnLaunch", false)) { Text(k: "Open today's note at launch") }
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
                Toggle(isOn: Binding(get: { s.remindersOnThisDevice }, set: { on in
                    UserDefaults.standard.set(on, forKey: "knowledge.tasks.remindersEnabled")
                    s.pull()
                    Task { await ReminderScheduler.shared.reschedule(library: ReminderScheduler.shared.libraryProvider()) }
                })) { Text(k: "Reminders on this device") }
                DatePicker(selection: Binding(get: { Self.time(s.defaultReminderTime) }, set: { date in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                    s.set("tasks.defaultReminderTime", String(format: "%02d:%02d", c.hour ?? 9, c.minute ?? 0))
                }), displayedComponents: .hourAndMinute) { Text(k: "Default reminder time") }
                Toggle(isOn: s.binding("tasks.timeSensitive", false)) { Text(k: "Time sensitive") }
            } header: {
                Text(k: "Reminders")
            } footer: {
                Text(k: "Inkstead keeps the next 60 reminders scheduled on this device.")
            }
            Section {
                Toggle(isOn: s.binding("tasks.naturalLanguage", true)) { Text(k: "Recognize dates while typing") }
                Picker(selection: s.binding("tasks.syntax", "emoji")) {
                    Text(k: "Tasks plugin (📅 2026-10-30)").tag("emoji")
                    Text(k: "Dataview ([due:: 2026-10-30])").tag("dataview")
                } label: { Text(k: "Write dates as") }
            } header: {
                Text(k: "Tasks")
            }
            Section {
                Toggle(isOn: s.binding("tasks.checklistMoveChecked", true)) { Text(k: "Move checked items to the bottom") }
                Toggle(isOn: s.binding("tasks.checklistCollapsed", false)) { Text(k: "Collapse checked items") }
                Toggle(isOn: s.binding("tasks.checklistStrike", true)) { Text(k: "Strike through checked items") }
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
                TextField(text: s.binding("todo.path", "todo.txt")) { Text(k: "File") }
                TextField(text: s.binding("todo.donePath", "done.txt")) { Text(k: "Done file") }
                Picker(selection: s.binding("todo.defaultView", "list")) {
                    Text(k: "List").tag("list")
                    Text(k: "Text").tag("text")
                } label: { Text(k: "Open as") }
                Toggle(isOn: s.binding("todo.creationDate", true)) { Text(k: "Add the creation date") }
                Toggle(isOn: s.binding("todo.hideFuture", true)) { Text(k: "Hide tasks that start later") }
            } header: {
                Text(verbatim: "todo.txt")
            }
            Section {
                TextField(text: s.binding("calendar.path", "calendar.txt")) { Text(k: "File") }
                Picker(selection: s.binding("calendar.defaultView", "list")) {
                    Text(k: "List").tag("list")
                    Text(k: "Week").tag("week")
                    Text(k: "Month").tag("month")
                    Text(k: "Text").tag("text")
                } label: { Text(k: "Open as") }
                Toggle(isOn: s.binding("calendar.reminders", false)) { Text(k: "Remind me of entries with a time") }
                Stepper(value: s.binding("calendar.leadMinutes", 15), in: 0...120, step: 5) {
                    Text(k: "\(s.calendarLeadMinutes) minutes before")
                }
                Toggle(isOn: s.binding("calendar.hijri", false)) { Text(k: "Show Hijri dates") }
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
            Stepper(value: s.binding("slides.inkSeconds", 3), in: 1...30) {
                Text(k: "Ink fades after \(s.slideInkSeconds) seconds")
            }
            Toggle(isOn: s.binding("slides.pencilDoubleTapNext", true)) { Text(k: "Double tap on the pencil for the next slide") }
            Picker(selection: s.binding("slides.presentOnExternal", "ask")) {
                Text(k: "Ask").tag("ask")
                Text(k: "Always").tag("always")
                Text(k: "Never").tag("never")
            } label: { Text(k: "Use an external display") }
            Toggle(isOn: s.binding("slides.autoFit", true)) { Text(k: "Shrink text to fit the slide") }
        }
        .navigationTitle(Text(k: "Slides"))
    }
}

private struct CaptureSettings: View {
    private var s: KnowledgeSettings { .shared }

    var body: some View {
        Form {
            Picker(selection: s.binding("quickCapture.defaultKind", s.captureKind)) {
                Text(k: "Handwritten note").tag("notebook")
                Text(k: "Typed note").tag("note")
            } label: { Text(k: "Quick note starts as") }
            Toggle(isOn: s.binding("quickCapture.openAfterUnlock", true)) { Text(k: "Open the note after unlocking") }
            Section {
                Text(k: "Add the Quick capture widget to the Home Screen or the Lock Screen, or the Quick note control to Control Center.")
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
        }
        .navigationTitle(Text(k: "Quick capture"))
    }
}
