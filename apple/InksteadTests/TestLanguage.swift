// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// For tests that compare English strings: the in-app language is a synced setting, and the simulator can be left in
/// Arabic by another run (M12d: 21 iPad reds). `pinEnglish` sets English for the test and puts the language from
/// before back after it, so the test passes whatever the simulator or the library was left at. UI tests pin theirs
/// at launch instead (`UITestLaunch.fresh`, `-AppleLanguages (en)`).
enum TestLanguage {
    static func pinEnglish(for test: XCTestCase) {
        let settings = AppSettings.shared
        let before = settings.language
        settings.setLanguage(.en)
        test.addTeardownBlock { settings.setLanguage(before) }
    }
}
