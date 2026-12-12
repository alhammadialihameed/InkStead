// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

final class LumenRestoreTests: XCTestCase {
    private func item(_ kind: EntryKind) -> TrashItem {
        TrashItem(id: "a", name: "A", kind: kind, originalParent: "", trashedMs: 0, daysLeft: 30)
    }

    func testClosedVaultSkipsPotentiallyProtectedItems() {
        let closed = EncryptionInfo(isSetUp: true)
        for kind in [EntryKind.note, .notebook, .folder] {
            XCTAssertFalse(LumenRestoreResult.canRestore(item(kind), encryption: closed))
        }
        XCTAssertTrue(LumenRestoreResult.canRestore(item(.file), encryption: closed))
    }

    func testOpenVaultAndPlainLibraryAllowEveryKind() {
        for kind in EntryKind.allCases {
            XCTAssertTrue(LumenRestoreResult.canRestore(item(kind), encryption: .off))
            XCTAssertTrue(LumenRestoreResult.canRestore(item(kind), encryption: EncryptionInfo(isSetUp: true, isUnlocked: true)))
        }
    }
}
