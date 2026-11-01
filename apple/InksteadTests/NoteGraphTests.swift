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
        options.tags = ["biology"]
        options.save(to: library)
        let loaded = NoteGraphOptions.load(from: library)
        XCTAssertEqual(loaded.depth, 3)
        XCTAssertFalse(loaded.showMissing)
        XCTAssertEqual(loaded.tags, [])
    }
}
