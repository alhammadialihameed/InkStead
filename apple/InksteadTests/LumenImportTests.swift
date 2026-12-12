// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen look of Import: behind its own flag (off by default), presentation only. The cards are the apps Import
/// has, each with its own tile; the Lumen files run no importer and reach no backend.
@MainActor
final class LumenImportTests: XCTestCase {
    private let suiteName = "LumenImportTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testTheFlagIsOffByDefaultAndItsOwn() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.importer, "Import keeps its look until the flag is on")
        flags.set(.importer, true)
        XCTAssertTrue(flags.importer)
        XCTAssertEqual(LumenArea.importer.key, "lumen.import")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [LumenArea.shell.key: true], allOn: false).importer)
    }

    func testFirstSourcesKeepEveryExistingImporterReachable() {
        let sources = LumenImportSource.matching(" ")
        XCTAssertEqual(Array(sources.prefix(3)), [.appleNotes, .app(.onenote), .notebooks])
        XCTAssertEqual(Set(sources.flatMap(\.routes)), Set(ImportApp.allCases))
        XCTAssertEqual(LumenImportSource.notebooks.routes, [.goodnotes, .notability])
        XCTAssertEqual(LumenImportSource.matching("notability"), [.notebooks])
        XCTAssertTrue(LumenImportSource.matching("Apple Notes").contains(.appleNotes))
    }

    func testHistoryKeepsOnlyThisLibrarysRecentReports() {
        let first = NSObject()
        let second = NSObject()
        let history = ImportHistory.session(for: first)
        for index in 0...20 {
            let summary = ImportSummary.make(app: .other, folder: "Folder \(index)", notebooks: [],
                                             files: [], exchange: [], failed: ["Item \(index)"])
            history.record(summary)
        }
        XCTAssertTrue(ImportHistory.session(for: second).reports.isEmpty)
        let reports = ImportHistory.session(for: first).reports
        XCTAssertEqual(reports.count, 20)
        XCTAssertTrue(reports[0].text.contains("Item 20"))
        XCTAssertTrue(reports[19].text.contains("Item 1"))
    }

    func testEveryAppHasItsCard() {
        for app in ImportApp.allCases {
            XCTAssertFalse(LumenImport.symbol(app).isEmpty, app.rawValue)
            for standing in [false, true] {
                let host = UIHostingController(rootView: LumenImportSourceCard(app: app, standing: standing).inkThemed())
                host.view.frame = CGRect(x: 0, y: 0, width: standing ? 200 : 360, height: 160)
                host.view.layoutIfNeeded()
            }
        }
    }

    /// The Lumen files draw; they do not import. A word from this list in them would mean the Lumen path does
    /// something the classic path doesn't.
    func testTheLumenViewsRunNoImporter() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Import")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for word in ["backend", "importFiles", "ImportRun", "fileImporter", "startImport", "store."] {
                XCTAssertFalse(code.contains(word), "\(file.lastPathComponent) uses \(word)")
            }
        }
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Import/LumenImport.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
