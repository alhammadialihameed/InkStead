// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

@MainActor
final class DocumentPreferencesTests: XCTestCase {
    func testEachNewBookKeepsItsStartingTextSize() throws {
        let suite = "book-preferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(DocumentPreferences.bookTextSizes, [90, 100, 115, 130])
        XCTAssertEqual(DocumentPreferences.bookFontScale(in: defaults), 1)
        for size in DocumentPreferences.bookTextSizes {
            defaults.set(size, forKey: DocumentPreferences.bookTextKey)
            XCTAssertEqual(EpubReaderModel.initialFontScale(book: "book-\(size)", defaults: defaults), Double(size) / 100)
        }
        XCTAssertEqual(EpubReaderModel.initialFontScale(book: "book-90", defaults: defaults), 0.9)
        defaults.set(1.7, forKey: "book-90.font")
        XCTAssertEqual(EpubReaderModel.initialFontScale(book: "book-90", defaults: defaults), 1.7)
        defaults.set(120, forKey: DocumentPreferences.bookTextKey)
        XCTAssertEqual(EpubReaderModel.initialFontScale(book: "another-book", defaults: defaults), 1)
    }

    func testPageStripStartsAtTheDefaultAndCanBeToggledForThisReader() {
        var reader = PDFPageStripVisibility()
        XCTAssertFalse(reader.isEnabled(default: false))
        XCTAssertTrue(reader.isEnabled(default: true))
        reader.setEnabled(true)
        XCTAssertTrue(reader.isEnabled(default: false))
        reader.setEnabled(false)
        XCTAssertFalse(reader.isEnabled(default: true))
        XCTAssertTrue(PDFPageStripVisibility().isEnabled(default: true))
    }

    func testPageStripDefaultsToVisibleOnWideLayoutsAndHonorsStoredChoice() throws {
        let suite = "page-strip-preferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertTrue(DocumentPreferences.pageStripDefault(stored: nil, isNarrow: false))
        XCTAssertFalse(DocumentPreferences.pageStripDefault(stored: nil, isNarrow: true))
        XCTAssertFalse(DocumentPreferences.pageStripDefault(stored: false, isNarrow: false))
        XCTAssertTrue(DocumentPreferences.pageStripDefault(stored: true, isNarrow: true))

        XCTAssertTrue(DocumentPreferences.pageStripDefault(isNarrow: false, in: defaults))
        XCTAssertFalse(DocumentPreferences.pageStripDefault(isNarrow: true, in: defaults))
        defaults.set(false, forKey: DocumentPreferences.pageStripKey)
        XCTAssertFalse(DocumentPreferences.pageStripDefault(isNarrow: false, in: defaults))
        defaults.set(true, forKey: DocumentPreferences.pageStripKey)
        XCTAssertTrue(DocumentPreferences.pageStripDefault(isNarrow: true, in: defaults))
    }

    func testScanPromptHonorsPreferenceAndPriorRecognition() throws {
        let suite = "scan-preferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func phase(scanned: Bool = true, recognized: Bool = false, declined: Bool = false) -> DocumentOCR.Phase {
            DocumentOCR.initialPhase(looksScanned: scanned, isRecognized: recognized, declined: declined, defaults: defaults)
        }
        XCTAssertEqual(phase(), .asking)
        XCTAssertEqual(phase(scanned: false), .none)
        XCTAssertEqual(phase(declined: true), .none)
        defaults.set(false, forKey: DocumentPreferences.offerOCRKey)
        XCTAssertEqual(phase(), .none)
        XCTAssertEqual(phase(recognized: true), .done)
        defaults.set(true, forKey: DocumentPreferences.offerOCRKey)
        XCTAssertEqual(phase(), .asking)
    }

    func testTwoFingerTapDispatchesOnlyTheConfiguredAction() {
        var undos = 0
        var toggles = 0
        func tap(_ action: DocumentPreferences.TwoFingerTap) {
            action.perform(undo: { undos += 1 }, toggleStrip: { toggles += 1 })
        }
        tap(.nothing)
        XCTAssertEqual(undos, 0)
        XCTAssertEqual(toggles, 0)
        tap(.undo)
        XCTAssertEqual(undos, 1)
        XCTAssertEqual(toggles, 0)
        tap(.pages)
        XCTAssertEqual(undos, 1)
        XCTAssertEqual(toggles, 1)
    }
}
