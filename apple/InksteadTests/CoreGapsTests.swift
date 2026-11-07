// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import XCTest
@testable import Inkstead

/// The parts the core added in PR #137, on the iPad: the flashcard star,
/// dates and reminders on handwritten tasks, "Correct" under "Read as", the
/// Welcome notebook again, your own PDF outline, inserted pages, underline
/// and strikethrough, and the last change on the sync card.
@MainActor
final class CoreGapsTests: XCTestCase {
    // MARK: Sync (flow 7)

    private func syncInfo(lastChange device: String?, at ms: Int64) -> SyncInfo {
        SyncInfo(phase: .online, server: nil, pending: 0, lastSyncedMs: ms, deviceCount: 3, message: nil,
                 transports: [.lan], lastChangeDevice: device, lastChangeMs: ms)
    }

    private let devices = [
        SyncDevice(id: "dev-ipad", name: "Ali's iPad", platform: "ipados", lastSeenMs: 0, isThisDevice: true),
        SyncDevice(id: "dev-tab", name: "Galaxy Tab", platform: "android", lastSeenMs: 0, isThisDevice: false),
        SyncDevice(id: "dev-blank", name: "  ", platform: "android", lastSeenMs: 0, isThisDevice: false),
    ]

    func testTheLastChangeNamesTheOtherDeviceAndWhen() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let twoMinutesAgo = Int64((now.timeIntervalSince1970 - 120) * 1000)
        let line = try XCTUnwrap(SyncFacts.lastChange(syncInfo(lastChange: "dev-tab", at: twoMinutesAgo), devices: devices, now: now))
        let when = SyncTime.relative(Date(timeIntervalSince1970: Double(twoMinutesAgo) / 1000), now: now).localizedLowercase
        XCTAssertEqual(line, CG.tr("Last change from \("Galaxy Tab"), \(when)"))
        XCTAssertTrue(line.contains("Galaxy Tab"), line)
    }

    func testTheLastChangeIsHiddenWithoutAKnownOtherDevice() {
        let ms = Int64(Date().timeIntervalSince1970 * 1000)
        XCTAssertNil(SyncFacts.lastChange(syncInfo(lastChange: nil, at: ms), devices: devices), "none arrived yet")
        XCTAssertNil(SyncFacts.lastChange(syncInfo(lastChange: "dev-tab", at: 0), devices: devices), "no time")
        XCTAssertNil(SyncFacts.lastChange(syncInfo(lastChange: "dev-gone", at: ms), devices: devices), "a removed device")
        XCTAssertNil(SyncFacts.lastChange(syncInfo(lastChange: "dev-ipad", at: ms), devices: devices), "this device")
        XCTAssertNil(SyncFacts.lastChange(syncInfo(lastChange: "dev-blank", at: ms), devices: devices), "no name")
        var off = syncInfo(lastChange: "dev-tab", at: ms)
        off.phase = .off
        XCTAssertNil(SyncFacts.lastChange(off, devices: devices), "sync is off")
    }

    // MARK: Handwritten tasks (flow 9)

    private func word(_ text: String, _ x: CGFloat, _ width: CGFloat = 50, y: CGFloat = 100, strokes: [String]) -> RecognizedWordInfo {
        RecognizedWordInfo(text: text, rect: CGRect(x: x, y: y, width: width, height: 24), line: 0, strokes: strokes)
    }

    func testTheTaskIsTheWordsBesideItsBoxUpToTheNextBox() {
        let box = CGRect(x: 40, y: 104, width: 18, height: 18)
        let words = [
            word("Buy", 70, strokes: ["s1"]), word("milc", 130, strokes: ["s2", "s3"]),
            word("far", 400, strokes: ["s4"]),
            word("other", 600, strokes: ["s5"]),
            word("below", 70, y: 200, strokes: ["s6"]),
        ]
        XCTAssertEqual(TaskWords.of(box: box, label: [], otherBoxes: [], words: words).map(\.text), ["Buy", "milc"],
                       "a word too far after the last one ends the task")
        let next = CGRect(x: 120, y: 104, width: 18, height: 18)
        XCTAssertEqual(TaskWords.of(box: box, label: [], otherBoxes: [next], words: words).map(\.text), ["Buy"],
                       "the next box on the line ends it")
        XCTAssertEqual(TaskWords.of(box: box, label: ["s3", "s4"], otherBoxes: [], words: words).map(\.text), ["milc", "far"],
                       "strokes the box names come first")
        XCTAssertTrue(TaskWords.of(box: CGRect(x: 40, y: 400, width: 18, height: 18), label: [], otherBoxes: [], words: words).isEmpty)
    }

    func testARightToLeftTaskIsReadFromTheBoxLeftwards() {
        let box = CGRect(x: 500, y: 104, width: 18, height: 18)
        let words = [word("حليب", 380, strokes: ["a1"]), word("اشترِ", 440, strokes: ["a2"])]
        XCTAssertEqual(TaskWords.of(box: box, label: [], otherBoxes: [], words: words).map(\.text), ["اشترِ", "حليب"])
    }

    func testOnlyChangedWordsAreCorrected() {
        let words = [word("Buy", 70, strokes: ["s1"]), word("milc", 130, strokes: ["s2", "s3"]), word("now", 190, strokes: ["s4"])]
        let changes = TaskWords.changes(words, typed: ["Buy", " milk ", ""])
        XCTAssertEqual(changes.map(\.strokes), [["s2", "s3"], ["s4"]])
        XCTAssertEqual(changes.map(\.text), ["milk", ""], "an empty word takes its correction off")
    }

    // MARK: PDF (flow 4)

    func testAMarkTakesTheColorsOfItsKind() {
        let blue = HighlightPalette.all.first { $0.name == "Blue" }!.hex
        let yellow = HighlightPalette.defaultHex
        // A strikethrough is always red; an underline is its highlighter's deeper ink.
        XCTAssertEqual(DocMarkStyle.stroke(for: yellow, kind: .strikethrough), DocMarkStyle.stroke(for: DocMarkStyle.strikethroughHex, kind: .underline))
        XCTAssertEqual(DocMarkStyle.stroke(for: blue, kind: .underline), DocMarkStyle.stroke(for: DocMarkStyle.underlineHex, kind: .underline))
        // Becoming a highlight needs a highlighter color; others keep theirs.
        XCTAssertEqual(DocMarkStyle.color(DocMarkStyle.underlineHex, becoming: .highlight), blue)
        XCTAssertEqual(DocMarkStyle.color(DocMarkStyle.strikethroughHex, becoming: .highlight), yellow)
        XCTAssertNil(DocMarkStyle.color(yellow, becoming: .highlight))
        XCTAssertNil(DocMarkStyle.color(yellow, becoming: .underline))
    }

    func testUnderlineSitsUnderTheWordsAndStrikethroughThroughThem() {
        let rect = CGRect(x: 10, y: 100, width: 200, height: 20)
        let under = DocMarkStyle.line(for: rect, kind: .underline)
        let through = DocMarkStyle.line(for: rect, kind: .strikethrough)
        XCTAssertEqual(under.minX, rect.minX)
        XCTAssertEqual(under.width, rect.width)
        XCTAssertGreaterThan(under.midY, rect.midY + rect.height * 0.3)
        XCTAssertLessThanOrEqual(under.maxY, rect.maxY)
        XCTAssertEqual(through.midY, rect.midY, accuracy: 0.01)
        XCTAssertLessThan(through.height, rect.height / 4)
        XCTAssertEqual(DocMarkStyle.color(for: .underline), DocMarkStyle.underlineHex)
        XCTAssertEqual(DocMarkStyle.color(for: .strikethrough), DocMarkStyle.strikethroughHex)
    }

    func testInsertedPagesFollowTheirPageInReadingOrder() {
        let order = [
            DocReadingPage(pdfPage: 0, inkPage: nil), DocReadingPage(pdfPage: nil, inkPage: "p-a"),
            DocReadingPage(pdfPage: nil, inkPage: "p-b"), DocReadingPage(pdfPage: 1, inkPage: "p-doc-1"),
            DocReadingPage(pdfPage: 2, inkPage: nil), DocReadingPage(pdfPage: nil, inkPage: "p-c"),
        ]
        XCTAssertEqual(ReaderPages.entries(order, pageCount: 3), [
            .pdf(0), .inserted(id: "p-a", after: 0, number: 1), .inserted(id: "p-b", after: 0, number: 2),
            .pdf(1), .pdf(2), .inserted(id: "p-c", after: 2, number: 1),
        ])
        XCTAssertEqual(ReaderPages.entries([], pageCount: 2), [.pdf(0), .pdf(1)], "before the order is read")
    }

    func testTheStubKeepsYourOutlineInsertedPagesAndMarks() throws {
        let model = try stubReader()
        let backend = model.backend
        let first = try backend.setOwnOutlineEntry(id: nil, title: "Exam: damping", level: 1, page: 2, href: nil)
        _ = try backend.setOwnOutlineEntry(id: nil, title: "Formulas", level: 1, page: 0, href: nil)
        XCTAssertEqual(backend.ownOutline().map(\.title), ["Formulas", "Exam: damping"], "in page order")
        XCTAssertThrowsError(try backend.setOwnOutlineEntry(id: nil, title: "  ", level: 1, page: 1, href: nil))

        model.ownOutline = backend.ownOutline()
        let entry = try XCTUnwrap(model.ownOutline.first { $0.id == first })
        model.updateOwnOutlineEntry(entry, title: "Exam questions", level: 2)
        XCTAssertEqual(model.ownOutline.last?.title, "Exam questions")
        XCTAssertEqual(model.ownOutline.last?.level, 2)
        model.removeOwnOutlineEntry(try XCTUnwrap(model.ownOutline.last))
        XCTAssertEqual(model.ownOutline.map(\.title), ["Formulas"])

        model.insertPage(after: 0)
        let inserted = try XCTUnwrap(model.insertedPageShown, "the new page shows")
        XCTAssertEqual(model.pageEntries, [.pdf(0), .inserted(id: inserted, after: 0, number: 1), .pdf(1), .pdf(2)])
        XCTAssertEqual(model.insertedAfterPage(inserted), 0)
        XCTAssertTrue(model.insertedLabel(inserted).hasSuffix("+1"))

        // Writing on it: its own ink page, undone like any other.
        XCTAssertEqual(model.insertedPaper(inserted).paper, ReaderPages.paper)
        let key = model.inkKey(inserted: inserted)
        XCTAssertLessThan(key, 0)
        let points = (0..<8).map { InkSample(x: 80 + Float($0) * 10, y: 120, pressure: 0.5, altitude: -1, azimuth: .nan, tMs: UInt32($0 * 16)) }
        XCTAssertNotNil(model.commitStroke(page: key, style: model.style(for: .ballpoint), points: points))
        XCTAssertEqual(model.strokes(onPage: key).count, 1)
        XCTAssertEqual(try backend.openInsertedPage(inserted).strokes().count, 1, "kept on the inserted page")
        XCTAssertTrue(model.strokes(onPage: 0).isEmpty, "not on the PDF page")
        XCTAssertFalse(model.inkedPages.contains { $0 < 0 })
        model.undo()
        XCTAssertTrue(model.strokes(onPage: key).isEmpty)
        model.redo()
        XCTAssertEqual(model.strokes(onPage: key).count, 1)
        XCTAssertThrowsError(try backend.openInsertedPage("p-not-inserted"))
        model.deleteInsertedPage(inserted)
        XCTAssertFalse(model.canRedo)
        XCTAssertNil(model.insertedPageShown)
        XCTAssertEqual(model.pageEntries, [.pdf(0), .pdf(1), .pdf(2)])

        let mark = try backend.addAnnotation(kind: .strikethrough, page: 1, rects: [CGRect(x: 10, y: 10, width: 90, height: 12)],
                                             cfi: nil, quote: "", color: DocMarkStyle.strikethroughHex, note: "")
        XCTAssertEqual(mark.kind, .strikethrough)

        // Mark A2: it becomes a highlight, with a highlighter color.
        model.setKind(mark, .highlight)
        let switched = try XCTUnwrap(try backend.highlights().first { $0.id == mark.id })
        XCTAssertEqual(switched.kind, .highlight)
        XCTAssertEqual(switched.color, HighlightPalette.defaultHex)
        XCTAssertEqual(model.highlights.first { $0.id == mark.id }?.kind, .highlight)
    }

    // MARK: With the core

    private func coreLibrary() throws -> (LibraryBackend, URL) {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-gaps-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let root = folder.appendingPathComponent("Library", isDirectory: true)
        return (try CoreBridge.openLibrary(path: root.path(percentEncoded: false)), root)
    }

    func testAStarIsKeptWithTheCardAndTakenOffAgain() throws {
        let (library, _) = try coreLibrary()
        let folder = try library.createFolder(in: "", name: "Flashcards")
        let note = try library.createNote(in: folder.path, title: "Pendulum")
        let opened = try library.openNote(note.path)
        try opened.setText("#flashcards/physics\n\nPeriod of a pendulum::Two pi root L over g\n")
        try opened.save()
        let study = try XCTUnwrap(library.study)
        let now = Date().studyMs
        let card = try XCTUnwrap(try study.studyQueue(deck: "", extraNew: 10, nowMs: now).cards.first)
        XCTAssertFalse(try study.studyCardState(card: card.id, nowMs: now).starred)
        let due = try study.studyCardState(card: card.id, nowMs: now).dueMs
        try study.studyStar(card: card.id, starred: true, nowMs: now)
        let starred = try study.studyCardState(card: card.id, nowMs: now)
        XCTAssertTrue(starred.starred)
        XCTAssertEqual(starred.dueMs, due, "the schedule is not touched")
        try study.studyStar(card: card.id, starred: false, nowMs: now + 1)
        XCTAssertFalse(try study.studyCardState(card: card.id, nowMs: now + 1).starred)
    }

    /// A notebook with a checkbox, its task as the core lists it.
    private func checkboxTask(_ library: LibraryBackend, words: String? = nil) throws -> TaskEntry {
        let entry = try library.createNotebook(in: "", title: "Lab book")
        let notebook = try library.openNotebook(id: try XCTUnwrap(entry.notebookID))
        let pageID = try XCTUnwrap(try notebook.pages().first?.id)
        let page = try notebook.openPage(id: pageID)
        let board = try XCTUnwrap(page as? CanvasPageBackend)
        _ = try board.addObject(json: InkObject.json(type: "checkbox", rect: CGRect(x: 40, y: 146, width: 18, height: 18),
                                                     extra: ["checked": false, "label": [String]()]))
        if let words {
            let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2.2)
            for line in DemoContent.inkRows(words, at: CGPoint(x: 72, y: 120)) {
                _ = try page.addStroke(style: style, points: line)
            }
        }
        try page.save()
        if words != nil { _ = try page.recognizePage() }
        let knowledge = try XCTUnwrap(library.knowledge)
        return try XCTUnwrap(try knowledge.tasks(TaskQuery()).first { $0.source == .notebook && $0.path == entry.path })
    }

    func testAHandwrittenTaskTakesADateReminderRepeatAndPriority() throws {
        let (library, _) = try coreLibrary()
        let knowledge = try XCTUnwrap(library.knowledge)
        let task = try checkboxTask(library)
        let fields = TaskFieldValues(due: "2030-11-12", recurrence: "every week", reminder: "2030-11-12 18:00", priority: 2)
        try knowledge.setTaskFields(task.id, fields: fields)
        let read = try XCTUnwrap(try knowledge.tasks(TaskQuery()).first { $0.objectID == task.objectID })
        XCTAssertEqual(TaskFieldValues(read), TaskFieldValues(due: "2030-11-12", scheduled: read.scheduled, recurrence: "every week",
                                                                 reminder: "2030-11-12 18:00", priority: 2))
        // Its reminder is scheduled like a Markdown task's, and opens a page.
        let reminders = try knowledge.reminders(fromMs: Date().epochMs, limit: 50)
        let reminder = try XCTUnwrap(reminders.first { $0.taskID == read.id })
        XCTAssertTrue(NotebookTasks.isNotebook(reminder.path), reminder.path)
        XCTAssertEqual(read.pageID, task.pageID)

        // Later moves it; Done from the reminder ticks the box on its page.
        let later = Date(timeIntervalSince1970: 1_950_000_000)
        try knowledge.snoozeTask(read.id, untilMs: later.epochMs)
        XCTAssertEqual(try knowledge.tasks(TaskQuery()).first { $0.objectID == task.objectID }?.reminder, DayString.reminderValue(later))
        try NotebookTasks.complete(taskID: read.id, library: library)
        var all = TaskQuery()
        all.includeDone = true
        let done = try XCTUnwrap(try knowledge.tasks(all).first { $0.objectID == task.objectID })
        XCTAssertTrue(done.done)

        // Cleared again.
        try knowledge.setTaskFields(done.id, fields: TaskFieldValues())
        let cleared = try XCTUnwrap(try knowledge.tasks(all).first { $0.objectID == task.objectID })
        XCTAssertNil(cleared.due)
        XCTAssertNil(cleared.reminder)
        XCTAssertEqual(cleared.priority, 0)
    }

    func testACorrectedWordIsReadAsTypedUntilTakenOff() throws {
        let (library, _) = try coreLibrary()
        let knowledge = try XCTUnwrap(library.knowledge)
        let task = try checkboxTask(library, words: "Forest")
        let words = TaskCorrection.words(of: task, library: library)
        try XCTSkipIf(words.isEmpty, "the handwriting was not read on this simulator")
        XCTAssertEqual(words.map(\.text).joined(separator: " "), task.text)

        try TaskCorrection.save(task, changes: [(words[0].strokes, "Woodland")], library: library)
        let corrected = try XCTUnwrap(try knowledge.tasks(TaskQuery()).first { $0.objectID == task.objectID })
        XCTAssertEqual(corrected.text, "Woodland")
        XCTAssertEqual(TaskCorrection.words(of: corrected, library: library).first?.text, "Woodland")

        // Empty takes the correction off; the word reads as recognized again.
        try TaskCorrection.save(corrected, changes: [(words[0].strokes, "")], library: library)
        let back = try XCTUnwrap(try knowledge.tasks(TaskQuery()).first { $0.objectID == task.objectID })
        XCTAssertNotEqual(back.text, "Woodland")
        XCTAssertFalse(back.text.isEmpty)
    }

    func testTheWelcomeNotebookCanBeAddedAgain() throws {
        let (library, _) = try coreLibrary()
        let samples = try XCTUnwrap(library as? SampleNotebookBackend)
        let json = try XCTUnwrap(SampleNotebook.json(language: "en"))
        let first = try samples.addSampleNotebook(parent: "", sampleJSON: json)
        let second = try samples.addSampleNotebook(parent: "", sampleJSON: json)
        XCTAssertEqual(first.kind, .notebook)
        XCTAssertEqual(second.kind, .notebook)
        XCTAssertNotEqual(first.path, second.path, "a free name for the second copy")
        XCTAssertNotEqual(first.notebookID, second.notebookID, "fresh ids")
        let listed = try library.listFolder("", sort: SortSpec()).map(\.path)
        XCTAssertTrue(listed.contains(first.path) && listed.contains(second.path), "\(listed)")
        XCTAssertFalse(try library.openNotebook(id: try XCTUnwrap(second.notebookID)).pages().isEmpty)
        XCTAssertNotNil(SampleNotebook.json(language: "xx"), "English for a language without a sample")
    }

    func testThePDFKeepsYourOutlineInsertedPagesAndMarks() throws {
        let (library, _) = try coreLibrary()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Mechanics.pdf")
        try StubPDF.blankDocument().write(to: url)
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let documents = try XCTUnwrap(library.documents)
        let document = try documents.openDocument(entry.path)
        try XCTSkipIf(document.pageCount() < 2, "no PDF engine")

        let id = try document.setOwnOutlineEntry(id: nil, title: "Formulas for Lab 2", level: 1, page: 1, href: nil)
        XCTAssertEqual(document.ownOutline().map(\.title), ["Formulas for Lab 2"])
        try document.setOwnOutlineEntry(id: id, title: "Lab 2", level: 2, page: 1, href: nil)
        XCTAssertEqual(document.ownOutline().first?.level, 2)

        let inserted = try document.insertPageAfter(0, paper: ReaderPages.paper)
        let entries = ReaderPages.entries(document.readingOrder(), pageCount: document.pageCount())
        XCTAssertEqual(Array(entries.prefix(3)), [.pdf(0), .inserted(id: inserted, after: 0, number: 1), .pdf(1)])
        // Writing on the inserted page: its own ink, kept after reopening.
        let ink = try document.openInsertedPage(inserted)
        XCTAssertEqual(try ink.summary().template, ReaderPages.paper)
        let points = (0..<8).map { InkSample(x: 80 + Float($0) * 10, y: 120, pressure: 0.5, altitude: -1, azimuth: .nan, tMs: UInt32($0 * 16)) }
        _ = try ink.addStroke(style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4), points: points)
        try ink.save()
        try document.save()
        XCTAssertThrowsError(try document.openInsertedPage("p-doc-not-inserted"))
        let reopened = try documents.openDocument(entry.path)
        XCTAssertEqual(try reopened.openInsertedPage(inserted).strokes().count, 1)
        XCTAssertTrue(try reopened.openInkPage(0).strokes().isEmpty, "not on the PDF page")
        try document.deleteInsertedPage(inserted)
        XCTAssertFalse(document.readingOrder().contains { $0.inkPage == inserted })

        // The kind comes with the mark, and switches (Mark A2).
        let mark = try document.addAnnotation(kind: .underline, page: 0, rects: [CGRect(x: 72, y: 72, width: 200, height: 14)],
                                              cfi: nil, quote: "", color: DocMarkStyle.underlineHex, note: "")
        XCTAssertEqual(try document.highlights().first { $0.id == mark.id }?.kind, .underline)
        try document.setHighlightKind(id: mark.id, kind: .strikethrough)
        XCTAssertEqual(try document.highlights().first { $0.id == mark.id }?.kind, .strikethrough)
        let note = try document.addAnnotation(kind: .note, page: 1, rects: [CGRect(x: 72, y: 72, width: 20, height: 20)],
                                              cfi: nil, quote: "", color: HighlightPalette.defaultHex, note: "A note")
        try? document.setHighlightKind(id: note.id, kind: .underline)
        XCTAssertEqual(try document.highlights().first { $0.id == note.id }?.kind, .note, "a note keeps its kind")

        try document.removeOwnOutlineEntry(id: id)
        XCTAssertTrue(document.ownOutline().isEmpty)
        try document.close()
    }

    // MARK: Helpers

    private func stubReader() throws -> PDFReaderModel {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Gaps \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        let model = PDFReaderModel(library: library, backend: backend, pdf: pdf)
        model.readingOrder = backend.readingOrder()
        return model
    }
}
