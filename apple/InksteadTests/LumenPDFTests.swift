// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The Lumen PDF reader (`LumenFlags.pdf`): off by default, and its annotation tray is the notebook's tray, in the
/// same place: one position per device class, kept through the core.
@MainActor
final class LumenPDFTests: XCTestCase {
    func testThePDFFlagIsOffByDefault() {
        let suite = UserDefaults(suiteName: "LumenPDFTests")!
        suite.removePersistentDomain(forName: "LumenPDFTests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).pdf)
        XCTAssertEqual(LumenFlags.argument(for: .pdf), "-lumen.pdf")
    }

    #if canImport(InksteadCore)
    /// A tray docked in a notebook is docked there in a PDF of the same library too, and back.
    func testThePDFTrayKeepsTheNotebookTraysPlace() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "pdftray-\(UUID().uuidString)")
        let data = temp.appending(path: "pdftray-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let notebook = LumenTrayState(store: LumenTrayStores.store(for: library), deviceClass: .tablet, classic: .floating)
        notebook.place(.left)
        let pdf = LumenTrayState(store: LumenTrayStores.store(for: library), deviceClass: .tablet, classic: .floating)
        XCTAssertEqual(pdf.dock, .left)
        pdf.place(.floating(x: 0.3, y: 0.7))
        XCTAssertEqual(LumenTrayState(store: LumenTrayStores.store(for: library), deviceClass: .tablet, classic: .top).dock,
                       .floating(x: 0.3, y: 0.7))
    }
    #endif
}
