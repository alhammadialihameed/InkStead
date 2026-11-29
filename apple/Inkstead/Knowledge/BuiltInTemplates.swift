// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The template gallery's built-in templates (flow 3 `md-gallery`, the owner's kept rows): Daily note, Lab report,
/// Lecture notes, Meeting, Book notes, Weekly review and Project, in the categories Study, Work and Personal. Each
/// shows as a card until the templates folder has a template of that name; choosing it writes it there, at the path
/// its card already has, so it is a plain Markdown file like every other template from then on.
struct BuiltInTemplate: Equatable {
    /// The English name, a key of the KeptMarkdown table.
    let name: String
    /// The folder under the templates folder (the gallery's chip).
    let category: String
    /// The card's line, a key of the KeptMarkdown table.
    let line: String
    let text: String

    var localizedName: String { KeptMarkdownL10n.tr(name) }
    var localizedLine: String { KeptMarkdownL10n.tr(line) }

    /// Where it is written: `<templates>/<category>/<name>.md`.
    func path(in folder: String) -> String {
        LibraryPath.join(LibraryPath.join(folder, category), localizedName + ".md")
    }

    static let all: [BuiltInTemplate] = [
        BuiltInTemplate(name: "Daily note", category: "Personal", line: "Plan, log and links for today", text: """
            ---
            date: {{date}}
            tags: [daily]
            ---
            # {{date}}

            ## Plan
            - [ ] {{cursor}}

            ## Log

            ## Links
            """),
        BuiltInTemplate(name: "Lab report", category: "Study", line: "Goal, method, data, result", text: """
            ---
            course: {{prompt:Course}}
            date: {{date}}
            status: Draft
            tags: [lab]
            ---
            # {{title}}

            > [!note] Goal
            > {{cursor}}

            ## Method
            - [ ] Set up
            - [ ] Measure three times

            ## Data
            | Value | Run 1 | Run 2 | Run 3 |
            | --- | --- | --- | --- |
            |  |  |  |  |

            ## Result
            """),
        BuiltInTemplate(name: "Lecture notes", category: "Study", line: "Cornell style with a summary", text: """
            ---
            course: {{prompt:Course}}
            date: {{date}}
            ---
            # {{title}}

            ## Cues

            ## Notes
            {{cursor}}

            > [!summary] Summary
            >
            """),
        BuiltInTemplate(name: "Meeting", category: "Work", line: "Agenda, notes, decisions", text: """
            ---
            date: {{date}}
            ---
            # {{title}}

            ## Agenda
            - [ ] {{cursor}}

            ## Notes

            ## Decisions
            """),
        BuiltInTemplate(name: "Book notes", category: "Study", line: "Quotes, ideas and a rating", text: """
            ---
            author: {{prompt:Author}}
            rating:
            tags: [book]
            ---
            # {{title}}

            ## Quotes
            > {{cursor}}

            ## Ideas

            ## Rating
            """),
        BuiltInTemplate(name: "Weekly review", category: "Personal", line: "Wins, open loops, next week", text: """
            ---
            week: {{date}}
            ---
            # {{title}}

            ## Wins
            - {{cursor}}

            ## Open loops
            - [ ]

            ## Next week
            - [ ]
            """),
        BuiltInTemplate(name: "Project", category: "Work", line: "Goal, milestones and tasks", text: """
            ---
            status: Active
            tags: [project]
            ---
            # {{title}}

            ## Goal
            {{cursor}}

            ## Milestones
            - [ ]

            ## Tasks
            - [ ]
            """),
    ]

    /// The built-ins the templates folder has no template of the same name for.
    static func missing(from templates: [LibraryEntry]) -> [BuiltInTemplate] {
        let names = Set(templates.map { $0.name.lowercased() })
        return all.filter { !names.contains($0.localizedName.lowercased()) }
    }

    /// Writes the template to the templates folder (its category folder made when missing) and returns its entry.
    func write(to folder: String, library: LibraryBackend) throws -> LibraryEntry {
        let categoryFolder = LibraryPath.join(folder, category)
        for path in [folder, categoryFolder] where (try? library.item(path)) == nil {
            _ = try library.createFolder(in: LibraryPath.parent(path), name: LibraryPath.lastComponent(path))
        }
        let entry = try library.createNote(in: categoryFolder, title: localizedName)
        let note = try library.openNote(entry.path)
        try note.setText(text)
        try note.save()
        return entry
    }
}
