// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import UIKit
import XCTest
@testable import Inkstead

/// Wave 6A parity tests for Flow 10 (Scanning) and Flow 12 (Live Math).
@MainActor
final class ScanMathWave6Tests: XCTestCase {
    func testLiveMathReview() throws {
        let rect = CGRect(x: 10, y: 20, width: 90, height: 24)
        func markers(_ text: String, excluding lines: [LiveMathLine] = []) -> [LiveMathLine] {
            LiveMathReview.markers([RecognizedWordInfo(text: text, rect: rect, line: 2, strokes: [])], excluding: lines)
        }
        for raw in ["=8-3", "=3-8", "=616", "＝٦/٦"] {
            let marker = try XCTUnwrap(markers(raw).first)
            XCTAssertEqual(marker.text, raw)
            XCTAssertEqual(marker.shown, "?")
            XCTAssertTrue(marker.answer.isEmpty)
            XCTAssertNil(LiveMathReview.evaluate(raw))
            XCTAssertTrue(markers(raw, excluding: [marker]).isEmpty)
        }
        let page = InkPageView(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
        page.liveMathLayer.show(LiveMathReading(on: true, lines: markers("=8-3")), hidden: [], flash: false)
        let button = try XCTUnwrap(page.liveMathElements().first as? UIAccessibilityElement)
        XCTAssertTrue(button.accessibilityTraits.contains(.button))
        XCTAssertEqual(button.accessibilityLabel, LumenMathStrings.tr("Review expression") + ", " + LumenMathText.isolated("=8-3"))
        for ordinary in ["8-3=", "616", "616=", "x = 42", "6/6="] {
            XCTAssertTrue(markers(ordinary).isEmpty)
        }
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        for (expression, value) in [("8-3", 5.0), ("3-8", -5.0), ("6/6", 1.0), ("616", 616.0)] {
            XCTAssertEqual(try XCTUnwrap(LiveMathReview.evaluate(expression)).value, value)
        }
        XCTAssertNil(LiveMathReview.evaluate("6/"))
    }

    // MARK: - Flow 10.1: Capture Automatic vs Manual

    func testScanCaptureModeDefaultsToAutomaticAndPersistsSelection() throws {
        let suite = "scan-capture-mode-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let library = StubLibraryBackend()
        let first = ScanSession(origin: .library(folder: ""), library: library, defaults: defaults)
        XCTAssertEqual(first.captureMode, .automatic)

        first.setCaptureMode(.manual)
        XCTAssertEqual(first.captureMode, .manual)
        XCTAssertEqual(ScanCaptureMode.stored(in: defaults), .manual)

        let second = ScanSession(origin: .library(folder: ""), library: library, defaults: defaults)
        XCTAssertEqual(second.captureMode, .manual)

        second.setCaptureMode(.automatic)
        XCTAssertEqual(ScanCaptureMode.stored(in: defaults), .automatic)
        XCTAssertFalse(ScanCaptureMode.manual.title.isEmpty)
        XCTAssertFalse(ScanCaptureMode.manual.detail.isEmpty)
    }

    // MARK: - Flow 10.2: Multi-select Recognition languages for scan & OCR

    func testMultiSelectRecognitionLanguagesPersistAndFlowToScanOCR() throws {
        let suite = "scan-ocr-languages-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let enLocale = Locale(identifier: "en_US")
        XCTAssertEqual(DocumentPreferences.recognitionLanguages(in: defaults, appLocale: enLocale), ["en-US"])

        // Legacy 3-way scan.languages migrates cleanly when no multi-select array is stored yet.
        defaults.set("englishArabic", forKey: "scan.languages")
        XCTAssertEqual(DocumentPreferences.recognitionLanguages(in: defaults, appLocale: enLocale), ["en-US", "ar-SA"])

        // Toggling adds/removes languages while refusing to remove the last one.
        let added = DocumentPreferences.toggledRecognitionLanguage("nl-NL", in: ["en-US", "ar-SA"])
        XCTAssertEqual(added, ["en-US", "ar-SA", "nl-NL"])
        let removed = DocumentPreferences.toggledRecognitionLanguage("ar-SA", in: added)
        XCTAssertEqual(removed, ["en-US", "nl-NL"])
        let keptLast = DocumentPreferences.toggledRecognitionLanguage("en-US", in: ["en-US"])
        XCTAssertEqual(keptLast, ["en-US"])

        // ScanSession stores multi-select languages and hands them to ScanOpenRequests.
        let library = StubLibraryBackend()
        let session = ScanSession(origin: .library(folder: ""), library: library, defaults: defaults)
        session.toggleRecognitionLanguage("nl-NL")
        XCTAssertTrue(session.recognitionLanguages.contains("en-US"))
        XCTAssertTrue(session.recognitionLanguages.contains("ar-SA"))
        XCTAssertTrue(session.recognitionLanguages.contains("nl-NL"))
        XCTAssertEqual(DocumentPreferences.recognitionLanguages(in: defaults), session.recognitionLanguages)

        let entry = LibraryEntry(path: "School/Lab.pdf", name: "Lab", kind: .file, parent: "School", modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
        ScanResult.prepare(.pdf(entry), session: session)
        let pending = ScanOpenRequests.pending.removeValue(forKey: entry.path)
        XCTAssertEqual(pending?.recognize, session.recognitionLanguages)
    }

    // MARK: - Flow 10.3: Saving failed -> Pick another folder

    func testSavingFailedCanRecoverByPickingAnotherFolder() async throws {
        let suite = "scan-save-recovery-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let pdfPlan = ScanSavePlan(destination: .pdf, name: "Lab", folder: "Locked", notebook: nil, notePath: nil, pages: 1)
        XCTAssertTrue(pdfPlan.canPickAnotherFolder)
        let newNotebookPlan = ScanSavePlan(destination: .notebook, name: "Lab", folder: "Locked", notebook: nil, notePath: nil, pages: 1)
        XCTAssertTrue(newNotebookPlan.canPickAnotherFolder)
        let existingNotebookPlan = ScanSavePlan(
            destination: .notebook, name: "Lab", folder: "Locked",
            notebook: (id: "nb-1", title: "Physics", after: 0), notePath: nil, pages: 1
        )
        XCTAssertFalse(existingNotebookPlan.canPickAnotherFolder)
        let attachmentPlan = ScanSavePlan(destination: .attachment, name: "Lab", folder: "Locked", notebook: nil, notePath: "Notes/Lab.md", pages: 1)
        XCTAssertFalse(attachmentPlan.canPickAnotherFolder)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-wave6-save-\(UUID().uuidString)", isDirectory: true)
        defer {
            let lockedURL = root.appendingPathComponent("ReadOnly", isDirectory: true)
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: lockedURL.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: root)
        }
        let library = try CoreBridge.openLibrary(path: root.path(percentEncoded: false))
        _ = try library.createFolder(in: "", name: "ReadOnly")
        _ = try library.createFolder(in: "", name: "Inbox")
        let lockedURL = root.appendingPathComponent("ReadOnly", isDirectory: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: lockedURL.path(percentEncoded: false))

        let session = ScanSession(origin: .library(folder: "ReadOnly"), library: library, defaults: defaults)
        session.name = "Physics Scan"
        await session.add([ScanSamples.photo(title: "Test", lines: ["Line 1"], tilt: 0)], findEdges: false)

        let firstAttempt = await session.save()
        XCTAssertNil(firstAttempt)
        XCTAssertNotNil(session.saveError)
        XCTAssertTrue(session.canPickAnotherFolder)

        let recovered = await session.retrySave(in: "Inbox")
        guard case .pdf(let entry) = recovered else { return XCTFail("expected recovered PDF save") }
        XCTAssertNil(session.saveError)
        XCTAssertEqual(session.folder, "Inbox")
        XCTAssertEqual(entry.path, "Inbox/Physics Scan.pdf")
    }

    // MARK: - Flow 10.4: Recognition paused on low battery -> Resume now

    func testScanOCRPausesOnLowBatteryAndResumesNowForSession() async throws {
        TestLanguage.pinEnglish(for: self)
        let suite = "scan-ocr-battery-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        DocumentPreferences.setRecognitionLanguages(["en-US", "ar-SA"], in: defaults)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-wave6-ocr-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = try CoreBridge.openLibrary(path: root.path(percentEncoded: false))
        let page = ScanPage(photo: ScanSamples.photo(title: "Lab 4", lines: ["Measure the pendulum"], tilt: 0), found: nil)
        let plan = ScanSavePlan(destination: .pdf, name: "BatteryScan", folder: "", notebook: nil, notePath: nil, pages: 1)
        guard case .pdf(let entry) = try ScanSaver.save([page], plan: plan, library: library) else {
            return XCTFail("expected saved PDF")
        }
        let pdfURL = try XCTUnwrap(library.fileURL(for: entry.path))
        let pdf = try XCTUnwrap(PDFDocument(url: pdfURL))

        let stubLib: LibraryBackend = StubLibraryBackend()
        let stubDocs = try XCTUnwrap(stubLib.documents)
        let stubEntry = try stubLib.importFile(at: pdfURL.path(percentEncoded: false), into: "")
        let doc = try stubDocs.openDocument(stubEntry.path)
        let reader = PDFReaderModel(library: library, backend: doc, pdf: pdf)
        let ocr = DocumentOCR()
        var lowBattery = true
        ocr.batteryMonitor = ScanBatteryMonitor { lowBattery }
        ocr.attach(reader, defaults: defaults)

        XCTAssertEqual(ocr.phase, .asking)
        XCTAssertEqual(ocr.languages, ["en-US", "ar-SA"])

        // Starting while battery is low pauses immediately with lowBattery reason.
        ocr.start()
        XCTAssertEqual(ocr.phase, .paused)
        XCTAssertEqual(ocr.pauseReason, .lowBattery)
        XCTAssertTrue(ocr.isPausedForLowBattery)
        XCTAssertEqual(ScanRules.ocrTitle(done: 0, total: 1, paused: true, lowBattery: true), "Recognition paused on low battery")
        XCTAssertEqual(ocr.done, 0)

        // "Resume now" lifts the low-battery pause for this session and runs OCR to completion.
        ocr.resumeNow()
        XCTAssertTrue(ocr.ignoreLowBatteryForSession)
        XCTAssertFalse(ocr.isPausedForLowBattery)

        for _ in 0..<250 where ocr.phase != .done {
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(ocr.phase, .done)
        XCTAssertEqual(ocr.done, 1)

        // Verify automatic resume when battery stops being low on a fresh scan.
        let plan2 = ScanSavePlan(destination: .pdf, name: "BatteryScan2", folder: "", notebook: nil, notePath: nil, pages: 1)
        guard case .pdf(let entry2) = try ScanSaver.save([page], plan: plan2, library: library) else {
            return XCTFail("expected second saved PDF")
        }
        let pdf2URL = try XCTUnwrap(library.fileURL(for: entry2.path))
        let pdf2 = try XCTUnwrap(PDFDocument(url: pdf2URL))
        let stubEntry2 = try stubLib.importFile(at: pdf2URL.path(percentEncoded: false), into: "")
        let doc2 = try stubDocs.openDocument(stubEntry2.path)
        let reader2 = PDFReaderModel(library: library, backend: doc2, pdf: pdf2)
        let ocr2 = DocumentOCR()
        lowBattery = true
        ocr2.batteryMonitor = ScanBatteryMonitor { lowBattery }
        ocr2.attach(reader2, defaults: defaults)
        ocr2.start()
        XCTAssertTrue(ocr2.isPausedForLowBattery)
        lowBattery = false
        ocr2.handleBatteryChange()
        XCTAssertFalse(ocr2.isPausedForLowBattery)
        ocr2.pause()
    }

    // MARK: - Flow 12.5: Live math correct a recognized value (Value of t)

    func testLiveMathCorrectRecognizedValueRecomputesDependentAnswers() {
        let lineL = LiveMathLine(
            line: 0, text: "L = 0.5", bbox: CGRect(x: 10, y: 10, width: 80, height: 24),
            name: "L", nameSpan: nil, showsAnswer: false, status: "ok", answer: "0.5",
            answerAt: .zero, missing: [], loopLines: [], duplicates: [], active: true,
            uses: [], latex: "L = 0.5", filled: "L = 0.5"
        )
        let lineT = LiveMathLine(
            line: 1, text: "t = 1.4", bbox: CGRect(x: 10, y: 50, width: 80, height: 24),
            name: "t", nameSpan: nil, showsAnswer: false, status: "ok", answer: "1.4",
            answerAt: .zero, missing: [], loopLines: [], duplicates: [], active: true,
            uses: [], latex: "t = 1.4", filled: "t = 1.4"
        )
        let lineG = LiveMathLine(
            line: 2, text: "g = L + t =", bbox: CGRect(x: 10, y: 90, width: 120, height: 24),
            name: "g", nameSpan: nil, showsAnswer: true, status: "ok", answer: "1.9",
            answerAt: CGPoint(x: 130, y: 90), missing: [], loopLines: [], duplicates: [], active: true,
            uses: ["L", "t"], latex: "g = L + t", filled: "0.5 + 1.4"
        )
        let reading = LiveMathReading(on: true, lines: [lineL, lineT, lineG], changed: [], updated: [])

        let editable = LiveMathCorrection.editableValues(for: lineG, in: reading.lines, corrections: [:])
        XCTAssertEqual(editable.map(\.symbol), ["L", "t"])
        XCTAssertEqual(editable.map(\.currentValue), ["0.5", "1.4"])

        // Ensure standalone identifier substitution does not corrupt functions like tan(t).
        XCTAssertEqual(LiveMathCorrection.substitute(["t": "2"], in: "tan(t) + t"), "tan((2)) + (2)")

        var settings = InkMathSettings()
        settings.decimals = 2
        settings.separator = "."
        let corrected = LiveMathCorrection.apply(["t": "2.5"], to: reading, engine: MathEngine.shared, settings: settings)
        XCTAssertEqual(corrected.changed, ["t"])
        XCTAssertTrue(corrected.updated.contains(1))
        XCTAssertTrue(corrected.updated.contains(2))
        XCTAssertEqual(corrected.lines[1].answer, "2.5")
        XCTAssertEqual(corrected.lines[2].answer, "3")
    }

    // MARK: - Flow 12.6: Math settings answer pen color

    func testMathAnswerPenColorPersistsAndResolvesPaletteAndPenColor() throws {
        let suite = "math-answer-color-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(InkMathAnswerColor.stored(in: defaults), .inkBlue)
        XCTAssertEqual(InkMathAnswerColor.inkBlue.resolvedHex(penHex: nil), "#1F5FBFFF")

        InkMathSettings.setAnswerColor(.crimson, in: defaults)
        XCTAssertEqual(InkMathAnswerColor.stored(in: defaults), .crimson)
        XCTAssertEqual(InkMathAnswerColor.crimson.resolvedHex(penHex: "#112233"), "#B42318FF")

        InkMathSettings.setAnswerColor(.penColor, in: defaults)
        XCTAssertEqual(InkMathAnswerColor.stored(in: defaults), .penColor)
        XCTAssertEqual(InkMathAnswerColor.penColor.resolvedHex(penHex: "#224466"), "#224466FF")
        XCTAssertEqual(InkMathAnswerColor.penColor.resolvedHex(penHex: "#224466CC"), "#224466CC")
        XCTAssertEqual(InkMathAnswerColor.penColor.resolvedHex(penHex: nil), "#1F5FBFFF")

        // Verify LiveMathLayer renders with a custom answer pen color without issue.
        let layer = LiveMathLayer()
        let line = LiveMathLine(
            line: 0, text: "2 + 2 =", bbox: CGRect(x: 10, y: 10, width: 80, height: 24),
            name: nil, nameSpan: nil, showsAnswer: true, status: "ok", answer: "4",
            answerAt: CGPoint(x: 92, y: 10), missing: [], loopLines: [], duplicates: [], active: true,
            uses: [], latex: "2 + 2", filled: "2 + 2"
        )
        let reading = LiveMathReading(on: true, lines: [line], changed: [], updated: [])
        layer.show(reading, hidden: [], flash: false, answerColor: InkMathAnswerColor.teal.resolvedUIColor(penHex: nil, highContrast: false))
        XCTAssertEqual(layer.answerRects.count, 1)
    }
}
