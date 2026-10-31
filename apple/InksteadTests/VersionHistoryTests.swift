// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Version history (ORG-12) through the stub, and the timeline's grouping.
final class VersionHistoryTests: XCTestCase {
    private var library: StubLibraryBackend!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
    }

    private func history() throws -> HistoryBackend {
        try XCTUnwrap(library.history)
    }

    func testFirstVersionCheckpointAndRestore() throws {
        let entry = try library.createNote(in: "", title: "Essay")
        let note = try library.openNote(entry.path)
        try note.setText("one two")
        let first = try history().noteVersions(entry.path)
        XCTAssertEqual(first.map(\.reason), [.first])

        try note.setText("one three four")
        XCTAssertTrue(try history().checkpointNote(entry.path))
        XCTAssertFalse(try history().checkpointNote(entry.path))
        let versions = try history().noteVersions(entry.path)
        XCTAssertEqual(versions.map(\.reason), [.edited, .first])

        let changes = try history().versionChanges(entry.path, version: versions[0].id)
        XCTAssertEqual(changes.filter { $0.kind == .removed }.map(\.text).joined(), "two")
        XCTAssertEqual(changes.filter { $0.kind == .added }.map(\.text).joined(), "three four")

        try history().restoreVersion(entry.path, version: versions[1].id)
        XCTAssertEqual(note.text(), "one two")
        let after = try history().noteVersions(entry.path)
        XCTAssertEqual(after.first?.reason, .restored)
        XCTAssertEqual(after.first?.restoredFromMs, versions[1].timeMs)
    }

    func testNames() throws {
        let entry = try library.createNote(in: "", title: "Essay")
        let version = try XCTUnwrap(history().noteVersions(entry.path).first)
        try history().nameVersion(entry.path, version: version.id, name: "  Before the exam ")
        XCTAssertEqual(try history().noteVersions(entry.path).first?.name, "Before the exam")
        try history().nameVersion(entry.path, version: version.id, name: "")
        XCTAssertNil(try history().noteVersions(entry.path).first?.name)
        XCTAssertThrowsError(try history().nameVersion(entry.path, version: "v-none", name: "x"))
    }

    func testGroupsByDayNewestFirst() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let day: Int64 = 86_400_000
        let noon: Int64 = 1_761_912_000_000 // 31 Oct 2025, 13:00 in Amsterdam
        func version(_ id: String, _ ms: Int64) -> NoteVersionInfo {
            NoteVersionInfo(id: id, timeMs: ms, deviceName: "", thisDevice: true, reason: .edited, name: nil, restoredFromMs: nil, length: 0)
        }
        let days = VersionDay.group(
            [version("a", noon - day), version("b", noon), version("c", noon + 60_000), version("d", noon - 3 * day)],
            calendar: calendar
        )
        XCTAssertEqual(days.map { $0.versions.map(\.id) }, [["c", "b"], ["a"], ["d"]])
    }

    func testStubWordDiffKeepsSpaces() {
        let spans = StubHistoryDiff.words(from: "a b c", to: "a x c")
        XCTAssertEqual(spans.map(\.text).joined(), "a bx c")
        XCTAssertEqual(spans.filter { $0.kind == .removed }.map(\.text), ["b"])
        XCTAssertEqual(spans.filter { $0.kind == .added }.map(\.text), ["x"])
    }
}
