// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// M6 logic that runs in the app: task lines, checklists, recurrence,
/// templates and the reading view's render placeholders.
final class KnowledgeTests: XCTestCase {
    // MARK: Task lines

    func testTaskLineReadsAndWritesTasksPluginFields() throws {
        let line = "  - [ ] Buy milk ⏫ 🔁 every week 📅 2026-10-30 (@2026-10-30 09:00)"
        let task = try XCTUnwrap(TaskLine(line))
        XCTAssertEqual(task.indent, "  ")
        XCTAssertFalse(task.done)
        XCTAssertEqual(task.text, "Buy milk")
        XCTAssertEqual(task.fields.due, "2026-10-30")
        XCTAssertEqual(task.fields.recurrence, "every week")
        XCTAssertEqual(task.fields.reminder, "2026-10-30 09:00")
        XCTAssertEqual(task.fields.priority, 2)
        XCTAssertEqual(task.write(syntax: "emoji"), "  - [ ] Buy milk ⏫ 🔁 every week 📅 2026-10-30 (@2026-10-30 09:00)")
        XCTAssertEqual(task.prefixLength, 8)
    }

    func testTaskLineReadsDataviewFields() throws {
        let task = try XCTUnwrap(TaskLine("- [x] Report [due:: 2026-11-02] [completion:: 2026-11-01]"))
        XCTAssertTrue(task.done)
        XCTAssertEqual(task.text, "Report")
        XCTAssertEqual(task.fields.due, "2026-11-02")
        XCTAssertEqual(task.doneDate, "2026-11-01")
        XCTAssertEqual(task.write(syntax: "dataview"), "- [x] Report [due:: 2026-11-02] [completion:: 2026-11-01]")
    }

    func testPlainListItemIsNotATask() {
        XCTAssertNil(TaskLine("- Buy milk"))
        XCTAssertNil(TaskLine("Some text"))
        XCTAssertNotNil(TaskLine("1. [ ] Numbered"))
    }

    // MARK: Recurrence

    func testRecurrence() {
        XCTAssertEqual(Recurrence.next("every day", after: "2026-10-31"), "2026-11-01")
        XCTAssertEqual(Recurrence.next("every 2 weeks", after: "2026-10-27"), "2026-11-10")
        XCTAssertEqual(Recurrence.next("every month", after: "2026-01-31"), "2026-02-28")
        // 2026-10-30 is a Friday.
        XCTAssertEqual(Recurrence.next("every weekday", after: "2026-10-30"), "2026-11-02")
        XCTAssertEqual(Recurrence.next("every monday", after: "2026-10-27"), "2026-11-02")
        XCTAssertNil(Recurrence.next("sometimes", after: "2026-10-27"))
    }

    // MARK: Checklists

    func testCheckingMovesTheItemToTheBottom() throws {
        let text = "# List\n- [ ] a\n  - sub\n- [ ] b\n- [x] c\n"
        let edit = try XCTUnwrap(ChecklistEditing.toggle(text: text, line: 1, moveChecked: true, today: "2026-10-27", syntax: "emoji"))
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        XCTAssertEqual(result, "# List\n- [ ] b\n- [x] c\n- [x] a\n  - sub\n")
    }

    func testUncheckingPutsTheItemAboveTheCheckedOnes() throws {
        let text = "- [ ] b\n- [x] c\n- [x] a"
        let edit = try XCTUnwrap(ChecklistEditing.toggle(text: text, line: 2, moveChecked: true, today: "2026-10-27", syntax: "emoji"))
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        XCTAssertEqual(result, "- [ ] b\n- [ ] a\n- [x] c")
    }

    func testCheckingStampsTheDateOutsideChecklists() throws {
        let text = "- [ ] Call 📅 2026-10-27"
        let edit = try XCTUnwrap(ChecklistEditing.toggle(text: text, line: 0, moveChecked: false, today: "2026-10-27", syntax: "emoji"))
        XCTAssertEqual(edit.replacement, "- [x] Call 📅 2026-10-27 ✅ 2026-10-27")
    }

    func testRecurringTaskGetsItsNextCopy() throws {
        let text = "- [ ] Water plants 🔁 every week 📅 2026-10-27 (@2026-10-27 08:00)"
        let edit = try XCTUnwrap(ChecklistEditing.toggle(text: text, line: 0, moveChecked: false, today: "2026-10-27", syntax: "emoji"))
        XCTAssertEqual(edit.replacement, """
        - [ ] Water plants 🔁 every week 📅 2026-11-03 (@2026-11-03 08:00)
        - [x] Water plants 🔁 every week 📅 2026-10-27 ✅ 2026-10-27 (@2026-10-27 08:00)
        """)
    }

    func testCheckedGroup() throws {
        let text = "- [ ] a\n- [x] b\n- [x] c"
        let group = try XCTUnwrap(ChecklistEditing.checkedGroup(in: text))
        XCTAssertEqual(group.count, 2)
        XCTAssertEqual(group.range.location, 8)
        XCTAssertNil(ChecklistEditing.checkedGroup(in: "- [ ] a\n- [ ] b"))
    }

    // MARK: Templates

    func testTemplateFrontMatterMergesIntoTheNote() {
        let note = "---\ntags: [a]\n---\nBody\n"
        let template = "---\ntags: [b]\nstatus: draft\n---\n## Agenda\n"
        let merged = TemplateMerge.merge(template: template, into: note, at: (note as NSString).length, cursor: nil)
        let result = (note as NSString).replacingCharacters(in: merged.range, with: merged.replacement)
        XCTAssertEqual(result, "---\ntags: [a]\nstatus: draft\n---\nBody\n## Agenda\n")
        XCTAssertEqual(merged.selection.location, (result as NSString).length)
    }

    func testTemplateWithoutFrontMatterInsertsAtTheCursor() {
        let merged = TemplateMerge.merge(template: "Hello", into: "ab", at: 1, cursor: 2)
        XCTAssertEqual(merged.range, NSRange(location: 1, length: 0))
        XCTAssertEqual(merged.replacement, "Hello")
        XCTAssertEqual(merged.selection.location, 3)
    }

    // MARK: Reading view placeholders

    @MainActor
    func testReadingViewFindsPendingFormulasAndDiagrams() {
        let html = """
        <p><span class="math math-inline" data-key="mabc" data-tex="x &lt; 1" dir="ltr">x &lt; 1</span></p>
        <span class="math math-inline rendered" data-key="mdone" data-tex="y" dir="ltr"><span>y</span></span>
        <div class="mermaid" data-key="dkey" data-theme="dark" dir="ltr"><pre class="mermaid-source">graph TD; A--&gt;B</pre></div>
        """
        let pending = ReadingRender.pending(in: html)
        XCTAssertEqual(pending.map(\.key), ["mabc", "dkey"])
        XCTAssertEqual(pending.first?.source, "x < 1")
        XCTAssertEqual(pending.last?.source, "graph TD; A-->B")
        XCTAssertEqual(pending.last?.dark, true)
    }

    // MARK: Stub parsers

    func testStubFindsRichBlocks() {
        let text = "$$\nE = mc^2\n$$\n\n```mermaid\ngraph TD\n```\n\n> [!tip] Title\n> body\n"
        let kinds = StubKnowledge.markdownBlocks(text).map(\.kind)
        XCTAssertEqual(kinds, [.math, .mermaid, .callout])
    }

    func testDeepLinks() async {
        await MainActor.run {
            let actions = KnowledgeActions.shared
            XCTAssertTrue(actions.handle(URL(string: "inkstead://capture?kind=notebook&via=widget")!))
            XCTAssertEqual(actions.request, .capture(kind: "notebook", via: "widget"))
            // Taken by a window first: the next one would wait behind it.
            actions.request = nil
            XCTAssertTrue(actions.handle(URL(string: "inkstead://daily")!))
            XCTAssertEqual(actions.request, .daily)
            XCTAssertFalse(actions.handle(URL(string: "https://example.org")!))
            actions.request = nil
        }
    }
}
