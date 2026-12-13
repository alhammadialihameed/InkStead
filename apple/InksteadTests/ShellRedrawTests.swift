// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Train 5, iPad PDF: the main thread sat in the split view's layout. The cause is not proven; these keep the waste
/// that was taken out from coming back. The real check is LumenPDFUITests/testWriteKeepsThePensOutAndReadPutsThemAway
/// on a quiet iPad simulator.
@MainActor
final class ShellRedrawTests: XCTestCase {
    func testTheShellTimelinesKeepOneStart() {
        XCTAssertEqual(ShellClock.start, ShellClock.start)
    }

    /// A 30-second timeline that starts `.now` is a new schedule on every body run of the sidebar or a tile.
    func testNoShellTimelineStartsNow() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for file in ["Inkstead/Library/LibraryTiles.swift", "Inkstead/Lumen/Shell/LumenSidebar.swift",
                     "Inkstead/Lumen/Sync/LumenSync.swift", "Inkstead/Sync/HandoffBanner.swift",
                     "Inkstead/Sync/SyncOnPage.swift", "Inkstead/Sync/SyncStatusViews.swift"] {
            let source = try String(contentsOf: apple.appendingPathComponent(file), encoding: .utf8)
            XCTAssertFalse(source.contains(".periodic(from: .now, by: 30)"), "\(file) re-arms its timeline on each redraw")
        }
    }
}
