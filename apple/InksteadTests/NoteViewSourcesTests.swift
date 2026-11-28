// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 14, note views: the Sources rows as the design groups them, a view's lines with their source numbers, which
/// page changed, the address "Add a web page" fetches, and the trash item Undo of Remove brings back.
final class NoteViewSourcesTests: XCTestCase {
    // These compare English strings; the in-app language is a synced setting that an Arabic UI run can leave behind.
    private var languageBefore = AppLanguage.system

    override func setUp() {
        super.setUp()
        languageBefore = AppSettings.shared.language
        AppSettings.shared.setLanguage(.en)
    }

    override func tearDown() {
        AppSettings.shared.setLanguage(languageBefore)
        super.tearDown()
    }

    private func source(_ id: String, _ kind: AINoteSource.Kind, _ title: String, path: String = "Lab.ink",
                        page: String? = nil, url: String? = nil) -> AINoteSource {
        AINoteSource(id: id, kind: kind, title: title, path: path, pageId: page, url: url, addedMs: 0)
    }

    func testPagesAreOneRangeAndPicturesOneRow() {
        let rows = NoteViewSourceText.rows([
            source("page:a", .page, "Page 1", page: "a"),
            source("page:b", .page, "Page 2", page: "b"),
            source("page:c", .page, "Page 3", page: "c"),
            source("recording:Lab.ink/rec.m4a", .recording, "Recording, 14:06", path: "Lab.ink/rec.m4a"),
            source("picture:1", .picture, "p1", path: "Lab.ink/1.jpg", page: "a"),
            source("picture:2", .picture, "p2", path: "Lab.ink/2.jpg", page: "b"),
            source("web:pendulum.md", .web, "Pendulum", path: "Lab.views/sources/pendulum.md",
                   url: "https://en.wikipedia.org/wiki/Pendulum"),
        ])
        XCTAssertEqual(rows.map(\.id), ["pages", "recording:Lab.ink/rec.m4a", "pictures", "web:pendulum.md"])
        XCTAssertEqual(rows[0].title, "Pages 1–3")
        XCTAssertEqual(rows[0].detail, "Handwriting, recognized")
        XCTAssertEqual(rows[0].pageId, "a")
        XCTAssertEqual(rows[1].detail, "Transcript on this device")
        XCTAssertEqual(rows[2].title, "2 pictures")
        XCTAssertEqual(rows[3].title, "Pendulum · en.wikipedia.org")
        XCTAssertEqual(rows[3].detail, "Saved web page")
        // Only a web page can be removed.
        XCTAssertEqual(rows.compactMap(\.removableId), ["web:pendulum.md"])
    }

    func testOnePageIsNamedAsOne() {
        let rows = NoteViewSourceText.rows([source("page:a", .page, "Page 1", page: "a")])
        XCTAssertEqual(rows.map(\.title), ["Page 1"])
    }

    func testAWebTitleDropsWWW() {
        let web = source("web:x", .web, "Clocks", url: "https://www.example.org/clocks")
        XCTAssertEqual(NoteViewSourceText.webTitle(web), "Clocks · example.org")
    }

    func testTheAddressGetsHTTPSAndMustBeAWebAddress() {
        XCTAssertEqual(NoteViewSourceText.address("en.wikipedia.org/wiki/Pendulum"), "https://en.wikipedia.org/wiki/Pendulum")
        XCTAssertEqual(NoteViewSourceText.address("  https://example.org/a  "), "https://example.org/a")
        XCTAssertNil(NoteViewSourceText.address(""))
        XCTAssertNil(NoteViewSourceText.address("https://"))
        XCTAssertNil(NoteViewSourceText.address("pendulum lab"))
        XCTAssertNil(NoteViewSourceText.address("file:///etc/hosts"))
        XCTAssertNil(NoteViewSourceText.address("localhost"))
    }

    func testTheCoresErrorsGetWords() {
        XCTAssertEqual(NoteViewSourceText.addFailure("no-readable-part: mostly script"), "This page has no readable text to add.")
        XCTAssertEqual(NoteViewSourceText.addFailure("network: timed out"),
                       "The page could not be loaded. Check the address and your connection.")
    }

    func testOneChangedPageIsNamedAndShortOnThePhone() {
        let change = AIViewChange(pageId: "b", pageNumber: 2, kind: .changed)
        XCTAssertEqual(NoteViewSourceText.staleLine([change], short: false), "Page 2 changed since this view was made.")
        XCTAssertEqual(NoteViewSourceText.staleLine([change], short: true), "Page 2 changed.")
        XCTAssertEqual(NoteViewSourceText.staleLine([AIViewChange(pageId: "d", pageNumber: 4, kind: .added)], short: true),
                       "Page 4 added.")
    }

    func testSeveralChangesAreCountedAndNoneKeepsTheGeneralLine() {
        let changes = [AIViewChange(pageId: "a", pageNumber: 1, kind: .changed), AIViewChange(pageId: "c", pageNumber: 3, kind: .removed)]
        XCTAssertEqual(NoteViewSourceText.staleLine(changes, short: false), "2 pages changed since this view was made.")
        XCTAssertNil(NoteViewSourceText.staleLine([], short: false))
    }

    func testLinesCountAsTheCoreCountsThemAndLoseTheirLinks() {
        let view = """
        ---
        view: key-points
        sources: []
        ---
        # Key points
        - The period depends on length [[Lab.ink#p-a|1]].
        - Not on the mass [[Lab.ink#p-b|2]] [[Voice.md|3]]
        - See [[Biology/Cells#Walls|cell walls]] and [[Biology/Cells]]
        """
        // The core numbers line 1 and 2 (the heading is line 0).
        let shown = NoteViewSourceText.shown(view, refs: [AIViewLineRefs(line: 1, refs: [1]), AIViewLineRefs(line: 2, refs: [2, 3])])
        XCTAssertEqual(shown.map(\.text), [
            "# Key points",
            "- The period depends on length.",
            "- Not on the mass",
            "- See cell walls and Cells",
        ])
        XCTAssertEqual(shown.map(\.refs), [[], [1], [2, 3], []])
    }

    func testWithoutTheCoresLinesTheNumbersComeFromTheText() {
        let shown = NoteViewSourceText.shown("# Overview\nSwings slow down [[Lab.ink#p-a|4]]", refs: [])
        XCTAssertEqual(shown.last, NoteViewSourceText.Line(text: "Swings slow down", refs: [4]))
    }

    func testTheLegendLine() {
        XCTAssertEqual(NoteViewSourceText.legendLine(AIViewLegendEntry(n: 1, title: "Pendulum lab, p. 2", path: "Lab.ink")),
                       "1 · Pendulum lab, p. 2")
    }

    func testUndoOfRemoveFindsTheNewestTrashItemOfThatFile() {
        let items = [
            TrashItem(id: "old", name: "pendulum.md", kind: .note, originalParent: "Lab.views/sources", trashedMs: 1, daysLeft: 30),
            TrashItem(id: "new", name: "pendulum.md", kind: .note, originalParent: "Lab.views/sources", trashedMs: 9, daysLeft: 30),
            TrashItem(id: "other", name: "pendulum.md", kind: .note, originalParent: "Other.views/sources", trashedMs: 20, daysLeft: 30),
        ]
        XCTAssertEqual(NoteViewSourceText.trashed("Lab.views/sources/pendulum.md", in: items)?.id, "new")
        XCTAssertNil(NoteViewSourceText.trashed("Lab.views/sources/clocks.md", in: items))
    }
}
