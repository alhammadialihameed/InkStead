// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import PDFKit
import XCTest
@testable import Inkstead

/// Every form answer that's shown is saved, and exported with the document. Made-up forms and answers, the in-memory
/// library, and fields of each test's own: never a real form.
@MainActor
final class FormAnswersTests: XCTestCase {
    private func field(_ id: String, name: String, kind: DocFieldKind = .text, rect: CGRect, value: String = "") -> DocFormField {
        DocFormField(id: id, name: name, kind: kind, page: 0, rect: rect, value: value, options: [], readOnly: false)
    }

    private let box = CGRect(x: 72, y: 100, width: 200, height: 20)
    private let lower = CGRect(x: 72, y: 200, width: 200, height: 20)

    // MARK: Which fields get a control

    /// A page with only a drop-down: it stays, read-only, and nothing editable is added.
    func testAFieldInksteadCantFillStaysAndCantBeEdited() {
        let plan = FormFieldMatch.plan(fields: [], widgets: [FormWidget(name: "choice", rect: box)])
        XCTAssertEqual(plan.keptWidgets, [0], "an unsupported field could be edited only in memory")
        XCTAssertTrue(plan.controlled.isEmpty)
        XCTAssertTrue(plan.replacedWidgets.isEmpty)
    }

    /// One supported field doesn't take the page's other fields, or their answers, with it.
    func testOneFieldDoesNotHideAnother() {
        let name = field("f1", name: "person.name", rect: box)
        let plan = FormFieldMatch.plan(fields: [name], widgets: [FormWidget(name: "name", rect: box), FormWidget(name: "choice", rect: lower)])
        XCTAssertEqual(plan.replacedWidgets, [0])
        XCTAssertEqual(plan.keptWidgets, [1], "one supported field hid another answer")
        XCTAssertEqual(plan.controlled.map(\.id), ["f1"])
    }

    /// A field that matches no widget gets no editable control over a widget that stays there.
    func testNoEditableControlLiesOverAReadOnlyField() {
        let shifted = field("f1", name: "person.name", rect: box.offsetBy(dx: 30, dy: 0))
        let plan = FormFieldMatch.plan(fields: [shifted], widgets: [FormWidget(name: "name", rect: box)])
        XCTAssertEqual(plan.keptWidgets, [0])
        XCTAssertTrue(plan.controlled.isEmpty, "an editable control lay over a read-only field")
    }

    /// A field with no widget at all keeps its control: nothing is underneath it.
    func testAFieldWithNoWidgetKeepsItsControl() {
        let plan = FormFieldMatch.plan(fields: [field("f1", name: "a", rect: box)], widgets: [])
        XCTAssertEqual(plan.controlled.map(\.id), ["f1"])
    }

    /// The same rectangle under another name isn't a match.
    func testANameMustMatchToo() {
        let plan = FormFieldMatch.plan(fields: [field("f1", name: "person.name", rect: box)], widgets: [FormWidget(name: "age", rect: box)])
        XCTAssertTrue(plan.replacedWidgets.isEmpty)
        XCTAssertEqual(plan.keptWidgets, [0])
        XCTAssertTrue(plan.controlled.isEmpty)
    }

    // MARK: Reading the fields

    /// A failed read isn't "no fields": it isn't cached, and the page is marked.
    func testAFailedReadIsNotNoFields() throws {
        let (model, backend) = try stubReader()
        backend.setUpForm(fields: [0: [field("f1", name: "a", rect: box)]], readFails: true)
        XCTAssertNil(model.readFormFields(onPage: 0))
        XCTAssertTrue(model.unreadableFieldPages.contains(0))
        backend.setUpForm(fields: [0: [field("f1", name: "a", rect: box)]])
        XCTAssertEqual(model.readFormFields(onPage: 0)?.map(\.id), ["f1"], "a failed read was kept as no fields")
        XCTAssertFalse(model.unreadableFieldPages.contains(0))
    }

    // MARK: Typed answers

    /// Text that's still being typed reaches the core before a save.
    func testAnOpenFieldIsSavedBeforeTheSave() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]])
        model.draftChanged("made-up answer 51", for: name)
        model.flushSaves()
        XCTAssertEqual(backend.storedFormValues["f1"], "made-up answer 51", "the open field wasn't saved")
        XCTAssertNil(model.fieldDraft("f1"))
    }

    /// An answer the core doesn't take stays as typed, with the reason.
    func testARefusedAnswerStays() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]], writeFails: true)
        model.draftChanged("made-up answer 52", for: name)
        XCTAssertFalse(model.commitFieldDrafts())
        XCTAssertEqual(model.fieldDraft("f1"), "made-up answer 52")
        XCTAssertNotNil(model.fieldProblems["f1"])
    }

    /// Closing the reader sends what's still being typed.
    func testClosingSendsTheOpenField() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]])
        model.draftChanged("made-up answer 56", for: name)
        model.closeNow()
        XCTAssertEqual(backend.storedFormValues["f1"], "made-up answer 56", "closing lost the open field")
    }

    /// Close with an answer the core didn't take: the reader stays, and the answer outlives it, back on the next open.
    func testCloseKeepsARefusedAnswer() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]], writeFails: true)
        model.draftChanged("made-up answer 61", for: name)
        XCTAssertNotNil(model.prepareClose(), "it closed with an answer that wasn't taken")
        XCTAssertTrue(model.untakenAnswers.contains("made-up answer 61"))
        // The reader goes anyway (Close anyway, or the screen going): the next one for this form has it again.
        model.closeNow()
        let again = PDFReaderModel(library: model.library, backend: backend, pdf: try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument())))
        XCTAssertEqual(again.fieldDraft("f1"), "made-up answer 61", "the answer was lost with the reader")
        // Taken now: it's in the document, and nothing is kept any more.
        backend.setUpForm(fields: [0: [name]])
        XCTAssertNil(again.prepareClose())
        XCTAssertEqual(backend.storedFormValues["f1"], "made-up answer 61")
        XCTAssertTrue(FormDrafts.shared.take(again.draftKey).isEmpty)
    }

    /// Kept answers belong to one library: the same form path in another library gets none of them.
    func testKeptAnswersStayInTheirLibrary() {
        let store = FormDrafts()
        let name = field("f1", name: "a", rect: box)
        let inA = FormDrafts.key(libraryID: "made-up library A", path: "Forms/Intake.pdf")
        let inB = FormDrafts.key(libraryID: "made-up library B", path: "Forms/Intake.pdf")
        store.keep(inA, ["f1": FieldDraft(field: name, text: "made-up answer 62")])
        XCTAssertEqual(store.take(inA)["f1"]?.text, "made-up answer 62")
        XCTAssertTrue(store.take(inB).isEmpty, "another library's answers came back here")
    }

    /// Two libraries with a form at the same path: an answer kept in one never comes back in the other. Through the
    /// readers themselves, so the key they really use is what's tested.
    func testAnAnswerKeptInOneLibraryStaysThere() throws {
        let (a, backendA) = try stubReader(named: "Intake.pdf")
        let name = field("f1", name: "a", rect: box)
        backendA.setUpForm(fields: [0: [name]], writeFails: true)
        a.draftChanged("made-up answer 65", for: name)
        XCTAssertFalse(a.commitFieldDrafts())
        let (b, backendB) = try stubReader(named: "Intake.pdf")
        XCTAssertEqual(a.path, b.path, "the two forms aren't at the same path")
        XCTAssertNil(b.fieldDraft("f1"), "another library's answer came back here")
        _ = backendB
        // The library it was typed in still has it.
        let again = PDFReaderModel(library: a.library, backend: backendA, pdf: try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument())))
        XCTAssertEqual(again.fieldDraft("f1"), "made-up answer 65")
        FormDrafts.shared.clear(a.draftKey)
    }

    /// Copies of one library (the same id) at two places on this device are two keys.
    func testTwoCopiesOfOneLibraryKeepTheirOwnAnswers() {
        let a = FormDrafts.key(libraryID: "made-up id", path: "Forms/Intake.pdf", file: URL(fileURLWithPath: "/made-up/A/Forms/Intake.pdf"))
        let b = FormDrafts.key(libraryID: "made-up id", path: "Forms/Intake.pdf", file: URL(fileURLWithPath: "/made-up/B/Forms/Intake.pdf"))
        XCTAssertNotEqual(a, b, "two copies of one library shared kept answers")
    }

    /// A read that fails after an earlier one shows the fields read last, read-only, so none goes missing.
    func testAFailedReadKeepsTheLastFields() throws {
        let (model, backend) = try stubReader()
        backend.setUpForm(fields: [0: [field("f1", name: "a", rect: box)]])
        XCTAssertEqual(model.readFormFields(onPage: 0)?.map(\.id), ["f1"])
        model.pullRemoteChanges()
        backend.setUpForm(fields: [0: [field("f1", name: "a", rect: box)]], readFails: true)
        XCTAssertNil(model.readFormFields(onPage: 0))
        XCTAssertEqual(model.lastFields(onPage: 0).map(\.id), ["f1"], "a field went missing after a failed read")
    }

    /// An answer that doesn't read back as typed isn't counted as saved: the text stays.
    func testAnAnswerThatDoesntReadBackStays() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]], writeChanges: true)
        XCTAssertFalse(model.setValue("made-up answer 57", for: name), "a changed answer counted as saved")
        XCTAssertEqual(model.fieldDraft("f1"), "made-up answer 57")
        XCTAssertNotNil(model.fieldProblems["f1"])
    }

    // MARK: Exports

    /// The whole-document export sends typed answers first, and doesn't go ahead when one isn't taken.
    func testTheWholeExportWaitsForTypedAnswers() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]], writeFails: true)
        model.draftChanged("made-up answer 58", for: name)
        XCTAssertFalse(model.prepareExport(), "the export went ahead without the typed answer")
        backend.setUpForm(fields: [0: [name]])
        XCTAssertTrue(model.prepareExport())
        XCTAssertEqual(backend.storedFormValues["f1"], "made-up answer 58")
    }

    /// A page export sends the open answer first, and comes from the core's export.
    func testAPageExportHasTheOpenAnswer() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]])
        model.draftChanged("made-up answer 53", for: name)
        XCTAssertNotNil(model.exportPage(0))
        XCTAssertEqual(backend.formCalls, ["set f1", "export"], "a shared form missed the open answer")
    }

    /// No page export while an answer isn't taken.
    func testNoPageExportWithARefusedAnswer() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]], writeFails: true)
        model.draftChanged("made-up answer 54", for: name)
        XCTAssertNil(model.exportPage(0))
        XCTAssertFalse(backend.formCalls.contains("export"))
    }

    /// The person's file never changes from reading, typing, saving, exporting or closing.
    func testThePersonsFileNeverChanges() throws {
        let (model, backend) = try stubReader()
        let url = try XCTUnwrap(model.library.fileURL(for: model.path))
        let before = SHA256.hash(data: try Data(contentsOf: url))
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]])
        _ = model.readFormFields(onPage: 0)
        model.draftChanged("made-up answer 55", for: name)
        model.flushSaves()
        _ = model.exportPage(0)
        model.closeNow()
        XCTAssertEqual(SHA256.hash(data: try Data(contentsOf: url)), before, "PDFKit's changes reached the file")
    }

    // MARK: Helpers

    // MARK: Closing after a failed save

    /// A PDF without a form closes as before, even when its save fails, and the failure doesn't speak of a form.
    func testAPDFWithoutAFormClosesAndDoesNotTalkOfAForm() throws {
        let (model, backend) = try stubReader()
        backend.failsSaves = true
        XCTAssertNil(model.prepareClose(), "a PDF without a form was held open")
        model.flushSaves()
        let replied = expectation(description: "main queue")
        DispatchQueue.main.async { replied.fulfill() }
        wait(for: [replied], timeout: 2)
        XCTAssertNotNil(model.errorMessage, "a failed save said nothing")
        XCTAssertFalse((model.errorMessage ?? "").contains(L10n.tr("This form couldn't be saved.")), "a form was named where there is none")
    }

    /// A form whose save fails stays open and says so, with no answers to offer for copying.
    func testAFormThatFailsToSaveStaysOpenWithNoAnswersToCopy() throws {
        let (model, backend) = try stubReader()
        backend.setUpForm(fields: [0: [field("f1", name: "a", rect: box)]])
        _ = model.readFormFields(onPage: 0)
        backend.failsSaves = true
        let problem = try XCTUnwrap(model.prepareClose(), "a form closed without being saved")
        XCTAssertTrue(problem.contains(L10n.tr("This form couldn't be saved.")), problem)
        XCTAssertTrue(model.untakenAnswers.isEmpty)
    }

    /// Close anyway after a refused answer: nothing is sent again, so no error comes up while the reader goes, and the
    /// answer stays kept.
    func testCloseAnywaySendsNothingAgain() throws {
        let (model, backend) = try stubReader()
        let name = field("f1", name: "a", rect: box)
        backend.setUpForm(fields: [0: [name]], writeFails: true)
        model.draftChanged("made-up answer 70", for: name)
        XCTAssertNotNil(model.prepareClose())
        XCTAssertNil(model.errorMessage, "the reader's error alert competes with the close alert")
        model.closeNow(sendingAnswers: false)
        XCTAssertNil(model.errorMessage, "an error came up while the reader closed")
        XCTAssertTrue(model.untakenAnswers.contains("made-up answer 70"))
    }

    private func stubReader(named: String? = nil) throws -> (PDFReaderModel, StubDocumentBackend) {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent(named ?? "Form \(UUID().uuidString.prefix(6)).pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let opened = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let backend = try XCTUnwrap(opened as? StubDocumentBackend)
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        return (PDFReaderModel(library: library, backend: backend, pdf: pdf), backend)
    }
}
