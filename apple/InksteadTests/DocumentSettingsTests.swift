// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Settings › PDF and ePub (flow 8, the owner's kept rows): the defaults, the stored choices and Restore defaults.
@MainActor
final class DocumentSettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "DocumentSettingsTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testTheDefaultsAreTheDesigns() {
        XCTAssertEqual(DocumentSettings.newBookTextSize(defaults), 1, "100 % for new books")
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .scroll)
        XCTAssertTrue(DocumentSettings.showsStrip(defaults))
        XCTAssertTrue(DocumentSettings.offersRecognize(defaults))
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .nothing)
        XCTAssertEqual(DocumentSettings.newBookTextSizes, [0.9, 1, 1.15, 1.3])
    }

    func testChoicesAreReadBackAndRestoreClearsThem() {
        defaults.set(1.15, forKey: DocumentSettings.newBookTextSizeKey)
        defaults.set("pages", forKey: DocumentSettings.pageTurnKey)
        defaults.set(false, forKey: DocumentSettings.showsStripKey)
        defaults.set(false, forKey: DocumentSettings.offersRecognizeKey)
        defaults.set("strip", forKey: DocumentSettings.twoFingerTapKey)
        defaults.set(["fr"], forKey: RecognitionLanguages.key)
        XCTAssertEqual(DocumentSettings.newBookTextSize(defaults), 1.15)
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .pages)
        XCTAssertFalse(DocumentSettings.showsStrip(defaults))
        XCTAssertFalse(DocumentSettings.offersRecognize(defaults))
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .strip)

        DocumentSettings.restoreDefaults(defaults)
        XCTAssertEqual(DocumentSettings.newBookTextSize(defaults), 1)
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .scroll)
        XCTAssertTrue(DocumentSettings.showsStrip(defaults))
        XCTAssertTrue(DocumentSettings.offersRecognize(defaults))
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .nothing)
        XCTAssertNil(defaults.object(forKey: RecognitionLanguages.key))
    }

    func testAnUnknownValueFallsBackToTheDefault() {
        defaults.set("sideways", forKey: DocumentSettings.pageTurnKey)
        defaults.set("zoom", forKey: DocumentSettings.twoFingerTapKey)
        XCTAssertEqual(DocumentSettings.pageTurn(defaults), .scroll)
        XCTAssertEqual(DocumentSettings.twoFingerTap(defaults), .nothing)
    }

    // MARK: Recognition languages

    func testRecognitionLanguagesStartWithEnglishAndKeepAtLeastOne() {
        XCTAssertTrue(RecognitionLanguages.chosen(defaults).contains("en"), "English is in the first choice")
        RecognitionLanguages.set(["ar", "nl"], defaults)
        XCTAssertEqual(RecognitionLanguages.chosen(defaults), ["ar", "nl"])
        RecognitionLanguages.set([], defaults)
        XCTAssertEqual(RecognitionLanguages.chosen(defaults), ["ar", "nl"], "none chosen is not kept")
        RecognitionLanguages.set(["xx", "de"], defaults)
        XCTAssertEqual(RecognitionLanguages.chosen(defaults), ["de"], "only offered languages are kept")
    }

    func testRecognitionTagsAreTheRecognizersTags() {
        RecognitionLanguages.set(["en", "ar", "fr"], defaults)
        XCTAssertEqual(Set(RecognitionLanguages.tags(defaults)), ["en-US", "ar-SA", "fr-FR"])
    }
}
