// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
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
}
