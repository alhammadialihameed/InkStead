// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The sample notebook "Welcome to Inkstead" of a new library (UI-15 step 5).
@MainActor
final class SampleNotebookTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("sample-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testANewLibraryGetsTheSampleWithItsOwnIDs() throws {
        FileManager.default.createFile(atPath: root.appendingPathComponent(".DS_Store").path, contents: Data())
        let folder = try XCTUnwrap(SampleNotebook.install(in: root, language: "nl"))
        XCTAssertEqual(folder, "Welkom bij Inkstead.ink")
        let dir = root.appendingPathComponent(folder, isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(names.count, 7)
        XCTAssertFalse(names.contains { $0.contains(SampleNotebook.placeholder) })
        let book = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("book.json"))) as? [String: Any])
        XCTAssertEqual(book["title"] as? String, "Welkom bij Inkstead")
        XCTAssertFalse((book["id"] as? String ?? SampleNotebook.placeholder).contains(SampleNotebook.placeholder))
        // A second start finds a library and leaves it alone.
        XCTAssertNil(SampleNotebook.install(in: root, language: "nl"))
    }

    func testAnExistingFolderNeverGetsIt() throws {
        FileManager.default.createFile(atPath: root.appendingPathComponent("Notes.md").path, contents: Data("# Notes\n".utf8))
        XCTAssertNil(SampleNotebook.install(in: root, language: "en"))
        try FileManager.default.removeItem(at: root.appendingPathComponent("Notes.md"))
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".inkstead"), withIntermediateDirectories: true)
        XCTAssertFalse(SampleNotebook.isNewLibrary(root))
    }

    func testArabicReadsRightToLeftAndOtherLanguagesGetEnglish() throws {
        let folder = try XCTUnwrap(SampleNotebook.install(in: root, language: "ar"))
        let book = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: root.appendingPathComponent(folder).appendingPathComponent("book.json"))
        ) as? [String: Any])
        XCTAssertEqual(book["direction"] as? String, "rtl")
        let other = root.appendingPathComponent("other", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        XCTAssertEqual(SampleNotebook.install(in: other, language: "fr"), "Welcome to Inkstead.ink")
    }

    func testFreshIDs() {
        let id = SampleNotebook.freshID()
        XCTAssertEqual(id.count, 16)
        XCTAssertTrue(id.allSatisfy { "0123456789ABCDEFGHJKMNPQRSTVWXYZ".contains($0) })
    }
}
