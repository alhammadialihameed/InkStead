// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// DOC-16: a web note's properties, what changed on "Refresh from the web", the core's failures and the remembered
/// choice of "Save this web page".
final class WebNoteTests: XCTestCase {
    private let saved = """
    ---
    source: https://en.wikipedia.org/wiki/Pendulum
    site: Wikipedia
    saved: 2026-11-16
    ---
    # Pendulum

    A pendulum is a weight hung from a fixed point so that it can swing freely.

    For small swings the period is close to T = 2π √(L / g).
    """

    func testAWebNoteIsKnownByItsSource() {
        XCTAssertTrue(WebNoteText.isWebNote(saved))
        XCTAssertEqual(WebNoteText.source(saved), "https://en.wikipedia.org/wiki/Pendulum")
        XCTAssertEqual(WebNoteText.saved(saved), "2026-11-16")
        XCTAssertFalse(WebNoteText.isWebNote("# Lab notes\n\nNo properties."))
        XCTAssertFalse(WebNoteText.isWebNote("---\ntags: [lab]\n---\nText"))
    }

    func testRefreshListsTheParagraphsThatDiffer() {
        let now = saved.replacingOccurrences(of: "For small swings", with: "For swings under about 15°")
        let changes = WebNoteText.changes(saved: saved, now: now)
        XCTAssertEqual(changes, [WebNoteText.Change(
            removed: "For small swings the period is close to T = 2π √(L / g).",
            added: "For swings under about 15° the period is close to T = 2π √(L / g).")])
        XCTAssertTrue(WebNoteText.changes(saved: saved, now: saved).isEmpty, "an unchanged page differs")
    }

    func testAParagraphOnlyOnOneSideStillCounts() {
        let now = saved + "\n\nA new paragraph."
        XCTAssertEqual(WebNoteText.changes(saved: saved, now: now), [WebNoteText.Change(removed: "", added: "A new paragraph.")])
    }

    /// "Update the note" applies the core's merge part by part: the note
    /// takes the merged text, it is saved, and one Undo brings back what was there.
    @MainActor
    func testUpdateTheNoteIsOneUndoStep() throws {
        let library = StubLibraryBackend()
        let entry = try library.createNote(in: "", title: "Pendulum")
        let note = try library.openNote(entry.path)
        try note.setText(saved)
        try note.save()
        let model = try MarkdownEditorModel(library: library, path: entry.path)
        let merged = saved.replacingOccurrences(of: "For small swings", with: "For swings under about 15°")
        model.applyWebUpdate(merged)
        XCTAssertEqual(model.text, merged)
        XCTAssertEqual(try library.openNote(entry.path).text(), merged, "saved at once")
        model.undo()
        XCTAssertEqual(model.text, saved)
    }

    /// Without the core nothing is fetched: the merge fails as offline, and the note is untouched.
    func testTheStubMergeIsOffline() throws {
        let library = StubLibraryBackend()
        let documents = try XCTUnwrap(library.documents)
        XCTAssertThrowsError(try documents.mergeWebNote("Web/Pendulum.md")) {
            XCTAssertEqual(WebNoteText.failure("\($0) \($0.userMessage)"), .offline)
        }
    }

    func testTheCoresFailuresAreTold() {
        XCTAssertEqual(WebNoteText.failure("no-readable-part: mostly script"), .noReadablePart)
        XCTAssertEqual(WebNoteText.failure("network: timed out"), .offline)
        XCTAssertEqual(WebNoteText.failure("disk full"), .other("disk full"))
    }

    func testTheAddressShowsWithoutSchemeAndWWW() {
        XCTAssertEqual(WebNoteText.shown("https://www.example.org/a"), "example.org/a")
        XCTAssertEqual(WebNoteText.shown("en.wikipedia.org/wiki/Pendulum"), "en.wikipedia.org/wiki/Pendulum")
    }

    func testRememberMyChoice() {
        let defaults = UserDefaults(suiteName: "WebNoteTests")!
        defaults.removePersistentDomain(forName: "WebNoteTests")
        XCTAssertNil(WebSaveChoice.remembered(defaults))
        WebSaveChoice.remember(.pdf, defaults)
        XCTAssertEqual(WebSaveChoice.remembered(defaults), .pdf)
        WebSaveChoice.remember(nil, defaults)
        XCTAssertNil(WebSaveChoice.remembered(defaults))
        defaults.removePersistentDomain(forName: "WebNoteTests")
    }
}
