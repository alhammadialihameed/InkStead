// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The local graph (MD-22): the stub walks links like the core, and the
/// viewport fits, zooms and pans the core's positions.
final class NoteGraphTests: XCTestCase {
    private var library: StubLibraryBackend!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
    }

    private func note(_ title: String, text: String) throws {
        let entry = try library.createNote(in: "", title: title)
        let note = try library.openNote(entry.path)
        try note.setText(text)
        try note.save()
    }

    func testStubGraphFollowsLinksBothWays() throws {
        try note("Cells", text: "See [[Membrane]] and [[Organelles]].")
        try note("Membrane", text: "Part of [[Cells]]. Made of [[Proteins]].")
        try note("Proteins", text: "Chains.")
        try note("Lecture", text: "Today: [[Cells]].")

        let one = try library.localGraph("Cells.md", options: NoteGraphOptions())
        XCTAssertEqual(one.nodes.first?.path, "Cells.md")
        XCTAssertEqual(Set(one.nodes.map(\.path)), ["Cells.md", "Membrane.md", "Organelles", "Lecture.md"])
        XCTAssertEqual(one.nodes.first { $0.path == "Organelles" }?.kind, .missing)
        let membrane = try XCTUnwrap(one.nodes.firstIndex { $0.path == "Membrane.md" })
        XCTAssertTrue(one.edges.contains { $0.from == 0 && $0.to == membrane && $0.both })

        var options = NoteGraphOptions()
        options.depth = 2
        options.showMissing = false
        let two = try library.localGraph("Cells.md", options: options)
        XCTAssertTrue(two.nodes.contains { $0.path == "Proteins.md" })
        XCTAssertFalse(two.nodes.contains { $0.kind == .missing })
    }

    func testViewportFitsTheGraph() {
        let nodes = [
            NoteGraphNode(path: "a", title: "a", kind: .note, depth: 0, encrypted: false, locked: false, links: 1,
                          position: .zero),
            NoteGraphNode(path: "b", title: "b", kind: .note, depth: 1, encrypted: false, locked: false, links: 1,
                          position: CGPoint(x: 200, y: 100)),
        ]
        let view = GraphViewport(size: CGSize(width: 400, height: 300), nodes: nodes)
        let a = view.point(nodes[0].position), b = view.point(nodes[1].position)
        for p in [a, b] {
            XCTAssertTrue((GraphViewport.margin - 0.5...400 - GraphViewport.margin + 0.5).contains(p.x), "\(p)")
            XCTAssertTrue((0...300).contains(p.y), "\(p)")
        }
        // Zooming keeps the point under the fingers in place.
        let anchor = CGPoint(x: 120, y: 90)
        let zoomed = view.zoomed(by: 2, at: anchor)
        XCTAssertEqual(zoomed.zoom, 2)
        let before = view.point(nodes[1].position), after = zoomed.point(nodes[1].position)
        XCTAssertEqual(after.x - anchor.x, (before.x - anchor.x) * 2, accuracy: 0.001)
        XCTAssertEqual(after.y - anchor.y, (before.y - anchor.y) * 2, accuracy: 0.001)
    }

    func testDepthAndDeadLinksAreKeptAsASyncedSetting() throws {
        var options = NoteGraphOptions()
        options.depth = 3
        options.showMissing = false
        options.showDailyNotes = false
        options.showHandwritingPages = false
        options.showPDFsAndFiles = false
        options.tags = ["biology"]
        options.save(to: library)
        let loaded = NoteGraphOptions.load(from: library)
        XCTAssertEqual(loaded.depth, 3)
        XCTAssertFalse(loaded.showMissing)
        XCTAssertFalse(loaded.showDailyNotes)
        XCTAssertFalse(loaded.showHandwritingPages)
        XCTAssertFalse(loaded.showPDFsAndFiles)
        XCTAssertEqual(loaded.tags, [])
    }

    func testLegacyGraphSettingDefaultsTypeFiltersToTrue() throws {
        try library.setSetting(NoteGraphOptions.settingKey, value: #"{"depth":2,"showMissing":false}"#)
        let loaded = NoteGraphOptions.load(from: library)
        XCTAssertEqual(loaded.depth, 2)
        XCTAssertFalse(loaded.showMissing)
        XCTAssertTrue(loaded.showDailyNotes)
        XCTAssertTrue(loaded.showHandwritingPages)
        XCTAssertTrue(loaded.showPDFsAndFiles)
    }

    func testStubGraphTypeFiltersHideDailyNotesHandwritingAndFiles() throws {
        let dailyFolder = try library.createFolder(in: "", name: "Daily notes")
        _ = try library.createNote(in: dailyFolder.path, title: "2026-10-25")
        _ = try library.createNotebook(in: "", title: "Sketches")
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("paper-\(UUID().uuidString).pdf")
        try Data("%PDF-1.4".utf8).write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let pdf = try library.importFile(at: tmp.path, into: "")
        try note("Regular", text: "Plain note.")
        try note("Hub", text: "[[Daily notes/2026-10-25]] [[Sketches.ink]] [[\(pdf.path)]] [[Regular]]")

        let all = try library.localGraph("Hub.md", options: NoteGraphOptions())
        let allPaths = Set(all.nodes.map(\.path))
        XCTAssertTrue(allPaths.contains("Daily notes/2026-10-25.md"))
        XCTAssertTrue(allPaths.contains("Sketches.ink"))
        XCTAssertTrue(allPaths.contains(pdf.path))
        XCTAssertTrue(allPaths.contains("Regular.md"))

        var noDaily = NoteGraphOptions()
        noDaily.showDailyNotes = false
        let dailyFiltered = try library.localGraph("Hub.md", options: noDaily)
        XCTAssertFalse(dailyFiltered.nodes.contains { $0.path == "Daily notes/2026-10-25.md" })
        XCTAssertTrue(dailyFiltered.nodes.contains { $0.path == "Sketches.ink" })
        XCTAssertTrue(dailyFiltered.nodes.contains { $0.path == pdf.path })

        var noInk = NoteGraphOptions()
        noInk.showHandwritingPages = false
        let inkFiltered = try library.localGraph("Hub.md", options: noInk)
        XCTAssertFalse(inkFiltered.nodes.contains { $0.path == "Sketches.ink" })
        XCTAssertTrue(inkFiltered.nodes.contains { $0.path == "Daily notes/2026-10-25.md" })

        var noFiles = NoteGraphOptions()
        noFiles.showPDFsAndFiles = false
        let filesFiltered = try library.localGraph("Hub.md", options: noFiles)
        XCTAssertFalse(filesFiltered.nodes.contains { $0.path == pdf.path })
        XCTAssertTrue(filesFiltered.nodes.contains { $0.path == "Sketches.ink" })
    }

    #if canImport(InksteadCore)
    func testCoreGraphTypeFilters() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dailyDir = dir.appendingPathComponent("Daily notes")
        try FileManager.default.createDirectory(at: dailyDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        try Data("[[Daily notes/2026-10-25]] [[Sketches.ink]] [[paper.pdf]] [[Regular]]\n".utf8)
            .write(to: dir.appendingPathComponent("Hub.md"))
        try Data("Day.\n".utf8).write(to: dailyDir.appendingPathComponent("2026-10-25.md"))
        try Data("Regular.\n".utf8).write(to: dir.appendingPathComponent("Regular.md"))
        try Data("%PDF-1.4".utf8).write(to: dir.appendingPathComponent("paper.pdf"))

        let core = try CoreBridge.openLibrary(path: dir.path(percentEncoded: false))
        _ = try core.createNotebook(in: "", title: "Sketches")
        try core.reindex()
        let graphBackend = try XCTUnwrap(core.graph)

        let all = try graphBackend.localGraph("Hub.md", options: NoteGraphOptions())
        XCTAssertEqual(Set(all.nodes.map(\.path)), [
            "Hub.md", "Daily notes/2026-10-25.md", "Regular.md", "Sketches.ink", "paper.pdf",
        ])

        var none = NoteGraphOptions()
        none.showDailyNotes = false
        none.showHandwritingPages = false
        none.showPDFsAndFiles = false
        let filtered = try graphBackend.localGraph("Hub.md", options: none)
        XCTAssertEqual(filtered.nodes.map(\.path), ["Hub.md", "Regular.md"])
    }
    #endif
}
