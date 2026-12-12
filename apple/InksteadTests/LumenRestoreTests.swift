// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

final class LumenRestoreTests: XCTestCase {
    private func item(_ kind: EntryKind) -> TrashItem {
        TrashItem(id: "a", name: "A", kind: kind, originalParent: "", trashedMs: 0, daysLeft: 30)
    }

    @MainActor
    func testOnlyCoreLockedEntriesCountAsSkipped() {
        let settings = AppSettings.shared
        let saved = settings.language
        defer { settings.setLanguage(saved) }
        settings.setLanguage(.en)
        var folder = item(.folder)
        folder.locked = true
        var file = item(.file)
        file.locked = true
        let text = LumenRestoreResult.confirmation([folder, file, item(.note), item(.notebook)])
        XCTAssertTrue(text.contains("To restore 2 · To skip 2"))
        XCTAssertTrue(text.contains("folders containing locked items"))
        XCTAssertEqual(LumenRestoreResult.confirmation([item(.folder)]), "To restore 1 · To skip 0")
    }
}
