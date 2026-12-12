// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Share and export in Lumen (`LumenFlags.share`): off by default, the same choices as the classic sheets, and only
/// presentation: the export calls and the app lock's gates on the share sheets stay where they were.
@MainActor
final class LumenShareTests: XCTestCase {
    func testCopyPickerExcludesProtectedEntriesAndTheirContainingFolders() {
        var encryption = EncryptionInfo()
        encryption.lockedNotebooks = ["School/Book.ink"]
        encryption.encryptedFolders = ["Private"]
        func eligible(_ path: String, _ kind: EntryKind) -> Bool {
            let item = LibraryEntry(path: path, name: "Item", kind: kind, parent: "", modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
            return LumenSharingHome.permitted(item, encryption: encryption)
        }
        XCTAssertFalse(eligible("School", .folder))
        XCTAssertFalse(eligible("School/Book.ink", .notebook))
        XCTAssertFalse(eligible("Private/Plan.md", .note))
        XCTAssertTrue(eligible("School/Public.md", .note))
        XCTAssertTrue(eligible("Private reading", .folder))
    }

    func testTheShareFlagIsOffByDefault() {
        let suite = UserDefaults(suiteName: "LumenShareTests")!
        suite.removePersistentDomain(forName: "LumenShareTests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).share)
        XCTAssertEqual(LumenArea.share.key, "lumen.share")
        XCTAssertEqual(LumenFlags.argument(for: .share), "-lumen.share")
    }

    /// The tiles offer every format of the classic pickers, each once, in the same order.
    func testTheTilesOfferTheSameChoices() {
        XCTAssertEqual(ExportSheet.lumenFormats.map(\.value), NotebookExportFormat.allCases)
        XCTAssertEqual(PDFExportSheet.lumenKinds.map(\.value), PDFExportKind.allCases)
        XCTAssertEqual(Set(ExportSheet.lumenFormats.map(\.id)).count, NotebookExportFormat.allCases.count)
    }

    /// The Lumen views export nothing and present no share sheet of their own: the sheets still export through the
    /// model and present the system share sheet behind the app lock, as before.
    func testTheLumenViewsOnlyDraw() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let lumen = try String(contentsOf: apple.appendingPathComponent("Inkstead/Lumen/Share/LumenShare.swift"), encoding: .utf8)
        for call in ["exportNotebook(", "exportPDF(", "UIActivityViewController", "ShareSheet(", "AppLockController",
                     "protectedPresentation", "allowsSensitiveUI", "Keychain"] {
            XCTAssertFalse(lumen.contains(call), "LumenShare.swift reaches \(call)")
        }
        let pdf = try String(contentsOf: apple.appendingPathComponent("Inkstead/Documents/DocumentSheets.swift"), encoding: .utf8)
        XCTAssertTrue(pdf.contains("AppLockController.shared.protectedPresentation("), "the PDF share sheet lost its lock gate")
        XCTAssertTrue(pdf.contains("&& !isLockedOut"), "the PDF export lost its locked-out check")
        let editor = try String(contentsOf: apple.appendingPathComponent("Inkstead/Editor/NotebookEditorView.swift"), encoding: .utf8)
        XCTAssertTrue(editor.contains("AppLockController.shared.protectedPresentation($sharedFile, blocked: nil)"),
                      "the notebook share sheet lost its lock gate")
    }

    /// The area's words are in English, Dutch and Arabic, the placeholders kept.
    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Share/LumenShare.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: [String: [String: String]]], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
            for (language, unit) in localizations {
                let value = try XCTUnwrap(unit["stringUnit"]?["value"], "\(key) \(language)")
                for mark in ["%@", "%lld"] {
                    XCTAssertEqual(value.components(separatedBy: mark).count, key.components(separatedBy: mark).count,
                                   "\(key) \(language)")
                }
            }
        }
    }
}
