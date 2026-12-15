// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
#if canImport(InksteadCore)
import func InksteadCore.newDeviceId
#endif
@testable import Inkstead

/// Flow 3 (Markdown) on the iPad: the new note gallery, the database
/// table and board, and the property chips of a note.
final class MarkdownFlow3Tests: XCTestCase {
    private let base = """
        filters:
          and:
            - file.inFolder("School/Lab notes")
        views:
          - type: table
            name: Table
            order:
              - file.name
              - course
              - status
          - type: kanban
            name: Kanban
            groupBy: status
            order: [file.name, course]

        """

    // MARK: Base file

    func testViewsAndTheirKeys() {
        let file = BaseFile(text: base)
        XCTAssertEqual(file.viewSpans.count, 2)
        XCTAssertEqual(file.viewName(0), "Table")
        XCTAssertEqual(file.viewName(1), "Kanban")
        XCTAssertEqual(file.order(view: 0), ["file.name", "course", "status"])
        XCTAssertEqual(file.order(view: 1), ["file.name", "course"])
        XCTAssertEqual(file.groupBy(view: 1), "status")
        XCTAssertNil(file.groupBy(view: 0))
        XCTAssertEqual(file.filterExpressions(view: 0), [])
        XCTAssertEqual(file.viewIndex(named: "Kanban"), 1)
    }

    func testSortIsWrittenIntoTheView() {
        var file = BaseFile(text: base)
        file.setSort(view: 0, property: "status", descending: true)
        XCTAssertEqual(file.sort(view: 0)?.property, "status")
        XCTAssertEqual(file.sort(view: 0)?.descending, true)
        // The other view and the base's own filter stay as they were.
        XCTAssertEqual(file.order(view: 1), ["file.name", "course"])
        XCTAssertTrue(file.text.hasPrefix("filters:\n  and:\n    - file.inFolder(\"School/Lab notes\")\n"))
        file.setSort(view: 0, property: nil, descending: false)
        XCTAssertNil(file.sort(view: 0))
        XCTAssertEqual(file.text, base)
    }

    func testFiltersAreChips() {
        var file = BaseFile(text: base)
        let course = BaseFilterChip(property: "course", operation: .equals, value: "Physics 2")
        let status = BaseFilterChip(property: "status", operation: .notEquals, value: "Planned")
        file.setFilterExpressions(view: 0, [course.expression, status.expression])
        XCTAssertEqual(file.filterExpressions(view: 0), ["course == \"Physics 2\"", "status != \"Planned\""])
        XCTAssertEqual(BaseFilterChip(expression: course.expression), course)
        XCTAssertEqual(BaseFilterChip(expression: status.expression), status)
        let tag = BaseFilterChip(property: "tags", operation: .contains, value: "lab")
        XCTAssertEqual(tag.expression, "tags.contains(\"lab\")")
        XCTAssertEqual(BaseFilterChip(expression: tag.expression), tag)
        XCTAssertNil(BaseFilterChip(expression: "file.inFolder(\"x\") || a > 2"))
        file.setFilterExpressions(view: 0, [])
        XCTAssertEqual(file.text, base)
        // An "or" is left alone.
        let or = BaseFile(text: "views:\n  - type: table\n    filters:\n      or:\n        - a == 1\n        - b == 2\n")
        XCTAssertNil(or.filterExpressions(view: 0))
    }

    func testColumnsGroupingAndViews() {
        var file = BaseFile(text: base)
        file.setOrder(view: 0, ["file.name", "status"])
        XCTAssertEqual(file.order(view: 0), ["file.name", "status"])
        file.setGroupBy(view: 0, "course")
        XCTAssertEqual(file.groupBy(view: 0), "course")
        file.appendView([("type", .scalar("cards")), ("name", .scalar("Cards")), ("order", .list([.scalar("file.name")]))])
        XCTAssertEqual(file.viewSpans.count, 3)
        XCTAssertEqual(file.viewName(2), "Cards")
        XCTAssertEqual(file.order(view: 2), ["file.name"])
        file.removeView(1)
        XCTAssertEqual(file.viewSpans.count, 2)
        XCTAssertEqual(file.viewName(1), "Cards")
        // A base with no views gets the key.
        var empty = BaseFile(text: "filters: 'a == 1'\n")
        empty.appendView([("type", .scalar("table")), ("name", .scalar("Table"))])
        XCTAssertEqual(empty.viewName(0), "Table")
    }

    func testKeyOnTheDashLine() {
        var file = BaseFile(text: "views:\n- name: Board\n  type: kanban\n  groupBy: status\n")
        XCTAssertEqual(file.viewName(0), "Board")
        file.set(view: 0, key: "name", to: .scalar("Lab board"))
        XCTAssertEqual(file.text, "views:\n- name: Lab board\n  type: kanban\n  groupBy: status\n")
        file.set(view: 0, key: "name", to: nil)
        XCTAssertEqual(file.text, "views:\n- type: kanban\n  groupBy: status\n")
        XCTAssertEqual(file.groupBy(view: 0), "status")
    }

    // MARK: Columns and summary

    func testColumnKinds() {
        XCTAssertEqual(BaseColumns.kind(key: "file.name", values: ["A"]), .name)
        XCTAssertEqual(BaseColumns.kind(key: "status", values: ["Draft"]), .status)
        XCTAssertEqual(BaseColumns.kind(key: "course", values: ["Physics 2"]), .choice)
        XCTAssertEqual(BaseColumns.kind(key: "date", values: ["2026-10-25", ""]), .date)
        XCTAssertEqual(BaseColumns.kind(key: "tags", values: ["[\"lab\"]"]), .tags)
        XCTAssertEqual(BaseColumns.kind(key: "pages", values: ["12", "3"]), .number)
        XCTAssertEqual(BaseColumns.kind(key: "partner", values: ["Sara"]), .text)
        XCTAssertEqual(BaseColumns.kind(key: BaseColumns.tasksKey, values: []), .tasks)
        XCTAssertEqual(BaseColumns.list("[\"lab\",\"lab\",\"physics/mechanics\"]"), ["lab", "physics/mechanics"])
        XCTAssertEqual(BaseColumns.listInput("lab, #physics"), "[\"lab\",\"physics\"]")
    }

    func testSummaryRow() {
        TestLanguage.pinEnglish(for: self)
        let locale = Locale(identifier: "en_US")
        let now = DayString.date("2026-11-06")!
        XCTAssertEqual(BaseColumns.summary(kind: .name, values: Array(repeating: "x", count: 9), tasks: [], locale: locale), "9 notes")
        XCTAssertEqual(BaseColumns.summary(kind: .status, values: ["Done", "Draft", "done", "Planned"], tasks: [], locale: locale), "2 of 4 done")
        XCTAssertEqual(BaseColumns.summary(kind: .choice, values: ["Physics 2", "Biology", "Physics 2", ""], tasks: [], locale: locale), "2 values")
        XCTAssertEqual(BaseColumns.summary(kind: .date, values: ["2026-10-25", "2026-10-04", "2026-11-01"], tasks: [], locale: locale, now: now),
                       "Oct 4 to Nov 1")
        XCTAssertEqual(BaseColumns.summary(kind: .tasks, values: [], tasks: [TaskProgress(done: 2, total: 4), TaskProgress(done: 5, total: 5)],
                                           locale: locale), "7 of 9 tasks")
        XCTAssertNil(BaseColumns.summary(kind: .text, values: ["Sara"], tasks: [], locale: locale))
        XCTAssertEqual(BaseColumns.dateLabel("2025-03-01", locale: locale, now: now), "Mar 1, 2025")
    }

    func testTasksAreCountedOutsideCode() {
        let text = "# Lab\n- [x] Set up\n- [ ] Measure\n* [X] Plot\n1. [ ] Write\n```\n- [ ] not a task\n```\n- [] nope\n"
        XCTAssertEqual(TaskProgress.count(in: text), TaskProgress(done: 2, total: 4))
        XCTAssertEqual(TaskProgress(done: 2, total: 4).label, "2/4")
    }

    func testBoardColumnsFollowTheWork() {
        let groups = ["Done", "Draft", "In review", "Planned", ""]
        XCTAssertEqual(BaseColumns.orderedGroups(groups, groupBy: "status"), ["Planned", "Draft", "In review", "Done", ""])
        XCTAssertEqual(BaseColumns.orderedGroups(groups, groupBy: "course"), groups)
        XCTAssertEqual(StatusTone.of("In review"), .open)
        XCTAssertEqual(StatusTone.of("done"), .done)
    }

    // MARK: Templates

    private let lab = """
        ---
        course: {{prompt:Course}}
        date: {{date}}
        status: Draft
        ---
        # {{title}}

        > [!note] Goal
        > {{cursor}}

        ## Method
        - [ ] Set up
        - [ ] Measure {{date:YYYY}} \\{{literal}}

        ## Data
        | Value | Run 1 |
        """

    func testTemplateFields() {
        XCTAssertEqual(TemplateGallery.fields(in: lab), ["Course", "date", "title", "cursor"])
        XCTAssertEqual(TemplateGallery.segments("date: {{date:MMM D}}"),
                       [TemplateSegment(text: "date: ", isField: false), TemplateSegment(text: "date", isField: true)])
        XCTAssertEqual(TemplateGallery.segments("{{unknown}} x"), [TemplateSegment(text: "{{unknown}} x", isField: false)])
        XCTAssertEqual(TemplateGallery.fieldName("select:Mood|good,bad"), "Mood")
    }

    func testTemplateCategories() {
        let paths = ["Templates/Study/Lab report.md", "Templates/Work/Meeting.md", "Templates/Weekly review.md", "Templates/Study/Lecture.md"]
        XCTAssertEqual(TemplateGallery.chips(for: paths, folder: "Templates"), ["Study", "Work", TemplateGallery.mine])
        XCTAssertEqual(TemplateGallery.chips(for: ["Templates/A.md", "Templates/B.md"], folder: "Templates"), [])
        XCTAssertEqual(TemplateGallery.chips(for: ["Templates/Study/A.md"], folder: "Templates"), ["Study"])
        XCTAssertTrue(TemplateGallery.matches("Templates/Weekly review.md", chip: TemplateGallery.mine, folder: "Templates"))
        XCTAssertFalse(TemplateGallery.matches("Templates/Study/Lecture.md", chip: TemplateGallery.mine, folder: "Templates"))
        XCTAssertTrue(TemplateGallery.matches("Templates/Study/Lecture.md", chip: "Study", folder: "Templates"))
        XCTAssertTrue(TemplateGallery.matches("Templates/Study/Lecture.md", chip: nil, folder: "Templates"))
    }

    func testTemplateCardLineAndPreview() {
        XCTAssertEqual(TemplateGallery.summary(lab), "Goal, Method, Data")
        XCTAssertEqual(TemplateGallery.summary("# {{title}}\n\nPlan the day.\n"), "Plan the day.")
        let preview = TemplateGallery.preview(lab)
        XCTAssertEqual(preview.first, .properties(0.45))
        XCTAssertTrue(preview.contains(.block))
        XCTAssertTrue(preview.contains { if case .task = $0 { true } else { false } })
        XCTAssertTrue(preview.contains { if case .title = $0 { true } else { false } })
    }

    // MARK: Board and note properties

    @MainActor
    func testMovingACardWritesTheProperty() async throws {
        let backend = StubLibraryBackend()
        let entry = try backend.createNote(in: "", title: "Lab")
        let note = try backend.openNote(entry.path)
        try note.setText("---\nstatus: Draft\n---\n# Lab\n")
        try note.save()
        let model = BaseModel(library: backend, source: "Lab notes.base")
        await model.load()
        model.viewName = "Board"
        XCTAssertEqual(model.currentView?.groupBy, "status")
        model.move(entry.path, toGroup: "In review")
        XCTAssertTrue(try backend.openNote(entry.path).text().contains("status: In review"))
    }

    func testStatusCycleAndPropertyEdits() {
        XCTAssertEqual(NoteProperties.nextStatus("Draft"), "In review")
        XCTAssertEqual(NoteProperties.nextStatus("draft"), "in review")
        XCTAssertEqual(NoteProperties.nextStatus("Done"), "Planned")
        XCTAssertEqual(NoteProperties.nextStatus("doing"), "done")
        XCTAssertEqual(NoteProperties.nextStatus("Reading"), "Draft")
        XCTAssertEqual(NoteProperties.nextStatus("reading"), "draft")
        let text = "---\ncourse: Physics 2\nstatus: Draft\ntags:\n  - lab\n---\n# The pendulum\n"
        let status = NoteProperties.set("status", to: "In review", in: text)
        XCTAssertEqual((text as NSString).replacingCharacters(in: status.range, with: status.replacement),
                       "---\ncourse: Physics 2\nstatus: In review\ntags:\n  - lab\n---\n# The pendulum\n")
        let tags = NoteProperties.set("tags", to: NoteProperties.list(["lab", "optics"]), in: text)
        XCTAssertEqual((text as NSString).replacingCharacters(in: tags.range, with: tags.replacement),
                       "---\ncourse: Physics 2\nstatus: Draft\ntags: [lab, optics]\n---\n# The pendulum\n")
        let added = NoteProperties.set("partner", to: "Sara", in: text)
        XCTAssertEqual((text as NSString).replacingCharacters(in: added.range, with: added.replacement),
                       "---\ncourse: Physics 2\nstatus: Draft\ntags:\n  - lab\npartner: Sara\n---\n# The pendulum\n")
        let fresh = NoteProperties.set("status", to: "Draft", in: "# Note\n")
        XCTAssertEqual(fresh.replacement, "---\nstatus: Draft\n---\n")
        XCTAssertEqual(NoteProperties.yaml("Physics 2"), "Physics 2")
        XCTAssertEqual(NoteProperties.yaml("a: b"), "\"a: b\"")
        XCTAssertEqual(NoteProperties.yaml("true"), "\"true\"")
    }

    // MARK: Flow 3 parity items

    @MainActor
    func testInsertEmbedOpensPickerAndCompletes() throws {
        let backend = StubLibraryBackend()
        let entry = try backend.createNote(in: "", title: "Draft")
        let note = try backend.openNote(entry.path)
        try note.setText("")
        try note.save()
        let model = try MarkdownEditorModel(library: backend, path: entry.path)

        InsertBlockMenu.insertEmbed(model)
        XCTAssertEqual(model.text, "![[]]\n")
        XCTAssertEqual(model.selection, NSRange(location: 3, length: 0))
        XCTAssertNotNil(model.linkQuery)
        XCTAssertTrue(model.isEmbedLinkQuery)

        model.completeLink(with: "Diagram.png")
        XCTAssertEqual(model.text, "![[Diagram.png]]\n")
        XCTAssertNil(model.linkQuery)
    }

    @MainActor
    func testFoldableCalloutSnippetAndInsertion() throws {
        XCTAssertEqual(InsertBlockMenu.calloutSnippet("note", foldable: false), "> [!note]\n> \n")
        XCTAssertEqual(InsertBlockMenu.calloutSnippet("tip", foldable: true), "> [!tip]-\n> \n")

        let backend = StubLibraryBackend()
        let entry = try backend.createNote(in: "", title: "Callouts")
        let note = try backend.openNote(entry.path)
        try note.setText("")
        try note.save()
        let model = try MarkdownEditorModel(library: backend, path: entry.path)

        InsertBlockMenu.insertCallout("warning", foldable: true, model: model)
        XCTAssertEqual(model.text, "> [!warning]-\n> \n")
        XCTAssertEqual(model.selection, NSRange(location: (model.text as NSString).length - 1, length: 0))
    }

    func testBuiltInTemplateStartersAndSaveAsTemplate() throws {
        let names = TemplateGallery.builtIns.map(\.name)
        XCTAssertEqual(names, ["Daily note", "Lecture notes (Cornell)", "Meeting", "Book notes", "Weekly review", "Project"])

        let backend = StubLibraryBackend()
        let existingMeeting = try backend.createNote(in: "", title: "Meeting")
        let remaining = TemplateGallery.availableBuiltIns(excluding: [existingMeeting]).map(\.name)
        XCTAssertFalse(remaining.contains("Meeting"))
        XCTAssertTrue(remaining.contains("Daily note"))
        XCTAssertTrue(remaining.contains("Book notes"))

        // Expanding a built-in with a prompt asks for the prompt first, then fills it in.
        let initialContext = NoteTemplateContext(title: "Waves", folder: "School", nowMs: 1_762_387_200_000,
                                                 lang: "en", clipboard: "", answers: [:])
        let askResult = try XCTUnwrap(TemplateGallery.expandBuiltIn("builtin:lecture-cornell", context: initialContext))
        XCTAssertEqual(askResult.prompts.map(\.question), ["Course"])

        let answeredContext = NoteTemplateContext(title: "Waves", folder: "School", nowMs: 1_762_387_200_000,
                                                  lang: "en", clipboard: "", answers: ["course": "Physics 2"])
        let expanded = try XCTUnwrap(TemplateGallery.expandBuiltIn("builtin:lecture-cornell", context: answeredContext))
        XCTAssertTrue(expanded.prompts.isEmpty)
        XCTAssertTrue(expanded.text.contains("course: Physics 2"))
        XCTAssertTrue(expanded.text.contains("# Waves"))
        XCTAssertNotNil(expanded.cursor)

        // Saving a note as a template copies it into the templates folder, creating the folder if needed.
        let source = try backend.createNote(in: "", title: "Sprint retro")
        let sourceNote = try backend.openNote(source.path)
        try sourceNote.setText("# {{title}}\n\n## Went well\n")
        try sourceNote.save()

        let saved = try TemplateGallery.saveNoteAsTemplate(from: source.path, in: backend, templatesFolder: "Templates")
        XCTAssertEqual(saved.parent, "Templates")
        XCTAssertEqual(saved.name, "Sprint retro")
        XCTAssertEqual(try backend.openNote(saved.path).text(), "# {{title}}\n\n## Went well\n")
    }

    @MainActor
    func testRenameLinkUpdateChoice() throws {
        let backend = StubLibraryBackend()
        let target = try backend.createNote(in: "", title: "Alpha")
        let linker = try backend.createNote(in: "", title: "Index")
        let linkerNote = try backend.openNote(linker.path)
        try linkerNote.setText("See [[Alpha]] for details.\n")
        try linkerNote.save()

        let model = try MarkdownEditorModel(library: backend, path: target.path)

        let pending = try XCTUnwrap(model.pendingRename(to: "Beta"))
        XCTAssertEqual(pending.links, 1)
        XCTAssertEqual(pending.notes, 1)

        // Choosing "Don't update" renames the note while keeping incoming links untouched.
        let kept = try XCTUnwrap(model.rename(to: "Beta", updateLinks: false))
        XCTAssertEqual(model.title, "Beta")
        XCTAssertFalse(kept.updatedLinks)
        XCTAssertEqual(try backend.openNote(linker.path).text(), "See [[Alpha]] for details.\n")

        // Restore link to Beta, then rename with "Update links".
        let relink = try backend.openNote(linker.path)
        try relink.setText("See [[Beta]] for details.\n")
        try relink.save()

        let updated = try XCTUnwrap(model.rename(to: "Gamma", updateLinks: true))
        XCTAssertEqual(model.title, "Gamma")
        XCTAssertTrue(updated.updatedLinks)
        XCTAssertEqual(try backend.openNote(linker.path).text(), "See [[Gamma]] for details.\n")
    }

    func testSlideSplitModes() throws {
        let markdown = """
            ---
            theme: dark
            ---
            # Intro
            Welcome

            ## First part
            ```python
            # not a heading
            print("hi")
            ```

            ## Second part
            Details

            # Outro
            Thanks
            """
        #if canImport(InksteadCore)
        XCTAssertFalse(SlideSplitter.hasDividers(in: markdown))
        XCTAssertTrue(SlideSplitter.hasDividers(in: "# One\n\n---\n\n# Two\n"))

        let info = SlideSplitter.info(in: markdown)
        XCTAssertEqual(info.headingOne, 2)
        XCTAssertEqual(info.headingTwo, 3)
        XCTAssertEqual(info.scroll, 1)

        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let backend = try CoreLibraryBackend(path: folder.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: folder.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let knowledge = try XCTUnwrap(backend.knowledge)

        let h1Deck = try SlideSplitter.deck(notePath: "Talk.md", text: markdown, mode: .heading1, knowledge: knowledge)
        XCTAssertEqual(h1Deck.slides.count, 2)

        let h2Deck = try SlideSplitter.deck(notePath: "Talk.md", text: markdown, mode: .heading2, knowledge: knowledge)
        XCTAssertEqual(h2Deck.slides.count, 3)

        let singleDeck = try SlideSplitter.deck(notePath: "Talk.md", text: markdown, mode: .singleScrolling, knowledge: knowledge)
        XCTAssertEqual(singleDeck.slides.count, 1)

        let scrollingHTML = SlidePage.document(singleDeck.slides[0], deck: singleDeck, colors: Tokens.light, scrolling: true)
        XCTAssertTrue(scrollingHTML.contains("overflow-y: auto"))
        #endif
    }
}
