// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The local graph's kind filters (flow 3, the owner's kept rows): daily notes, handwriting pages and files are left
/// out with their links; the note itself always stays.
final class NoteGraphKindFilterTests: XCTestCase {
    private func node(_ path: String, _ kind: NoteGraphNodeKind, depth: Int = 1) -> NoteGraphNode {
        NoteGraphNode(path: path, title: path, kind: kind, depth: depth, encrypted: false, locked: false, links: 1, position: .zero)
    }

    private var graph: NoteGraph {
        NoteGraph(nodes: [node("The pendulum.md", .note, depth: 0), node("Daily notes/2026-11-09.md", .note),
                          node("Physics lab", .notebook), node("Mechanics.pdf", .file), node("Lab 3 springs.md", .note)],
                  edges: [NoteGraphEdge(from: 0, to: 1, both: false), NoteGraphEdge(from: 0, to: 2, both: false),
                          NoteGraphEdge(from: 0, to: 3, both: false), NoteGraphEdge(from: 4, to: 0, both: true),
                          NoteGraphEdge(from: 1, to: 4, both: false)])
    }

    func testNothingHiddenKeepsTheGraph() {
        XCTAssertEqual(graph.hiding([], dailyFolder: "Daily notes"), graph)
    }

    func testEachKindIsLeftOutWithItsLinks() {
        let noDaily = graph.hiding([.daily], dailyFolder: "Daily notes")
        XCTAssertEqual(noDaily.nodes.map(\.path), ["The pendulum.md", "Physics lab", "Mechanics.pdf", "Lab 3 springs.md"])
        XCTAssertEqual(noDaily.edges.count, 3, "the daily note's two links went with it")
        let noInkOrFiles = graph.hiding([.handwriting, .files], dailyFolder: "Daily notes")
        XCTAssertEqual(noInkOrFiles.nodes.map(\.path), ["The pendulum.md", "Daily notes/2026-11-09.md", "Lab 3 springs.md"])
        for edge in noInkOrFiles.edges {
            XCTAssertLessThan(edge.from, noInkOrFiles.nodes.count)
            XCTAssertLessThan(edge.to, noInkOrFiles.nodes.count)
        }
        XCTAssertTrue(noInkOrFiles.edges.contains(NoteGraphEdge(from: 2, to: 0, both: true)), "links are renumbered")
    }

    func testTheNoteItselfStays() {
        let daily = NoteGraph(nodes: [node("Daily notes/2026-11-09.md", .note, depth: 0)], edges: [])
        XCTAssertEqual(daily.hiding([.daily], dailyFolder: "Daily notes").nodes.count, 1)
    }
}
