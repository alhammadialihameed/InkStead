// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// A note view's tab says the built-in view in the app's language (the core names the files in English and leaves the
/// tab names to the apps); a person's own view keeps the name they gave it.
@MainActor
final class NoteViewTitleTests: XCTestCase {
    func testBuiltInViewsAreNamedInTheAppsLanguage() {
        TestLanguage.pinEnglish(for: self)
        let settings = AppSettings.shared
        for (view, name) in StubAIService.builtInViews {
            XCTAssertEqual(NoteViewText.title(view: view, name: name), name, view)
        }
        for language in [AppLanguage.nl, .ar] {
            settings.setLanguage(language)
            for (view, name) in StubAIService.builtInViews {
                XCTAssertNotEqual(NoteViewText.title(view: view, name: name), name, "\(view) in \(language.rawValue)")
            }
        }
        settings.setLanguage(.ar)
        XCTAssertEqual(NoteViewText.title(view: "key-points", name: "Key points"), "النقاط الرئيسية")
    }

    func testAPersonsOwnViewKeepsItsName() {
        // Pinned first, so the language from before comes back after the test.
        TestLanguage.pinEnglish(for: self)
        AppSettings.shared.setLanguage(.ar)
        XCTAssertEqual(NoteViewText.title(view: "custom", name: "Lab questions"), "Lab questions")
        let view = AISavedView(name: "Lab questions", path: "Lab/Lab questions.md", view: "custom", made: "2026-12-12",
                               from: "", engine: "local", outOfDate: false)
        XCTAssertEqual(view.shownName, "Lab questions")
    }
}
