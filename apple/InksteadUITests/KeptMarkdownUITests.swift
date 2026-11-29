// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The owner's kept rows built in Markdown (flow 3): Insert › Embed a note or file, Callout › Foldable, and the
/// template gallery's search with its no-match state (Start blank, Save this note as a template).
final class KeptMarkdownUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// Insert › Embed a note or file writes `![[` and offers the notes to embed.
    @MainActor
    func testInsertEmbedOffersTheNotesToEmbed() throws {
        let app = launch()
        let text = newNote(app)
        openInsert(app)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Embed a note or file")).firstMatch, "no Embed in Insert")
        XCTAssertTrue(waitUntil { (text.value as? String ?? "").contains("![[") }, "no embed written: \(text.value ?? "")")
        XCTAssertTrue(app.buttons["linkPicker.note"].firstMatch.waitForExistence(timeout: 5), "the notes to embed are not offered")
    }

    /// Callout › Foldable: the next callout is written folded.
    @MainActor
    func testAFoldableCalloutIsWrittenFolded() throws {
        let app = launch()
        let text = newNote(app)
        openCallouts(app)
        tap(app.buttons["format.calloutFoldable"], "no Foldable in Callout")
        openCallouts(app)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tip")).firstMatch, "no Tip in Callout")
        XCTAssertTrue(waitUntil { (text.value as? String ?? "").contains("> [!tip]-") }, "the callout is not folded: \(text.value ?? "")")
    }

    /// A template search with no match says so; Start blank makes an empty note.
    @MainActor
    func testATemplateSearchWithNoMatchStartsBlank() throws {
        let app = launch()
        openGallery(app)
        search(app, "field trip")
        let none = app.descendants(matching: .any)["template.noMatch"].firstMatch
        XCTAssertTrue(none.waitForExistence(timeout: 5), "no no-match state")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "No template called")).firstMatch.exists)
        tap(app.buttons["template.startBlank"], "no Start blank")
        XCTAssertTrue(app.textViews["markdown.text"].firstMatch.waitForExistence(timeout: 10), "Start blank made no note")
    }

    /// Save this note as a template: the last note shown becomes a template, chosen in the gallery.
    @MainActor
    func testSaveThisNoteAsATemplate() throws {
        let app = launch()
        let text = newNote(app)
        text.tap()
        app.typeText("Field trip\n\n- [ ] Permission slip\n- [ ] Packed lunch")
        let name = app.descendants(matching: .any)["markdown.title"].firstMatch.label.components(separatedBy: ", ").last ?? ""
        tap(app.buttons["markdown.back"], "no Back in the note")
        openGallery(app)
        search(app, "zzqx outing")
        tap(app.buttons["template.saveNote"], "no Save this note as a template")
        XCTAssertTrue(waitUntil { !app.descendants(matching: .any)["template.noMatch"].firstMatch.exists }, "the no-match state stayed")
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "template.card.")).matching(NSPredicate(format: "isSelected == true")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "no template chosen after saving")
        if !name.isEmpty { XCTAssertTrue(card.identifier.contains(name), "\(card.identifier) is not \(name)") }
    }

    /// The gallery's built-ins: Project (not among the seeded templates) makes a note with its sections.
    @MainActor
    func testABuiltInTemplateMakesANote() throws {
        let app = launch()
        openGallery(app)
        tap(app.descendants(matching: .any)["template.card.Project"], "no Project among the templates")
        tap(app.buttons["template.use"], "no Use template")
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "no note from the template")
        XCTAssertTrue(waitUntil { (text.value as? String ?? "").contains("## Milestones") }, "not the Project template: \(text.value ?? "")")
    }

    /// Graph filters: unticking PDFs and files leaves the linked PDF out of the note's graph.
    @MainActor
    func testTheGraphLeavesOutFilesWhenUnticked() throws {
        let app = launch(["-demo.coreGaps"])
        let text = newNote(app)
        app.typeText("See [[Mechanics.pdf]] for the derivation.")
        tap(app.descendants(matching: .any)["markdown.graph"], "no graph in the note")
        XCTAssertTrue(app.descendants(matching: .any)["graph.panel"].firstMatch.waitForExistence(timeout: 5), "the graph did not open")
        let nodes = app.descendants(matching: .any).matching(identifier: "graph.node")
        XCTAssertTrue(waitUntil(timeout: 10) { nodes.count >= 1 }, "the linked PDF is not in the graph")
        let before = nodes.count
        tap(app.buttons["graph.filter"], "no graph filter")
        tap(app.descendants(matching: .any)["graph.show.files"], "no PDFs and files in the filter")
        XCTAssertTrue(waitUntil(timeout: 10) { nodes.count == before - 1 }, "the PDF stayed: \(nodes.count) of \(before)")
        _ = text
    }

    /// Code block: Block options holds Copy code and Make a base instead; the base replaces the Dataview query.
    @MainActor
    func testADataviewQueryBecomesABase() throws {
        let app = launch()
        let text = newNote(app)
        // The block, then a line below it, so the cursor leaves it and the block shows as a block.
        app.typeText("Labs\n\n```dataview\nTABLE status, date FROM #lab\n```\n\nEnd")
        let options = app.buttons["code.options"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 10), "no Block options on the code block")
        options.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", "Copy code")).firstMatch.waitForExistence(timeout: 5),
                      "no Copy code in Block options")
        let make = app.buttons.matching(NSPredicate(format: "label == %@", "Make a base instead")).firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 5), "no Make a base instead in Block options")
        make.tap()
        XCTAssertTrue(waitUntil(timeout: 10) {
            let value = text.value as? String ?? ""
            return value.contains(".base]]") && !value.contains("```dataview")
        }, "the query was not replaced by a base: \(text.value ?? "")")
    }

    /// Present a note without --- lines: it asks how to split, and level 2 headings make three slides.
    @MainActor
    func testPresentingANoteWithoutBreaksAsksHowToSplit() throws {
        let app = launch()
        _ = newNote(app)
        app.typeText("# Lab\n\nIntro\n\n## Method\n\nSteps\n\n## Result\n\nDone")
        tap(app.buttons["markdown.more"], "no More in the note")
        tap(app.buttons.matching(NSPredicate(format: "label == %@", "Present")).firstMatch, "no Present in More")
        XCTAssertTrue(app.descendants(matching: .any)["slides.split"].firstMatch.waitForExistence(timeout: 5), "it did not ask how to split")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "At level 2 headings")).firstMatch, "no level 2 headings")
        tap(app.buttons["slides.split.start"], "no Start")
        XCTAssertTrue(app.staticTexts["1 / 3"].firstMatch.waitForExistence(timeout: 10), "not three slides")
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed", "-markdown.editorMode", "advanced", "-markdown.calloutFoldable", "NO"] + extra
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    /// A new Markdown note from All notes, its text focused.
    @MainActor
    private func newNote(_ app: XCUIApplication) -> XCUIElement {
        LibraryTestSteps.showAllNotes(app)
        tap(app.buttons["library.new"], "no New")
        tap(app.buttons["new.note"], "no Note in New")
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the note did not open")
        text.tap()
        return text
    }

    @MainActor
    private func openInsert(_ app: XCUIApplication) {
        tap(app.buttons["format.insert"], "no Insert in the formatting bar")
    }

    @MainActor
    private func openCallouts(_ app: XCUIApplication) {
        openInsert(app)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Callout")).firstMatch, "no Callout in Insert")
    }

    /// New › More › New note from template, from All notes.
    @MainActor
    private func openGallery(_ app: XCUIApplication) {
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.fromTemplate").tap()
        XCTAssertTrue(app.buttons["template.cancel"].firstMatch.waitForExistence(timeout: 10), "the gallery did not open")
    }

    @MainActor
    private func search(_ app: XCUIApplication, _ words: String) {
        let field = app.descendants(matching: .any)["template.search"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no template search")
        field.tap()
        app.typeText(words)
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
