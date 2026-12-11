// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// Knowledge in the Lumen design: behind its own flag (off by default, so Knowledge stays as it was, and on with
/// -lumen.all), the tag tree as lines in order, the legend's words, the pieces build, and the area's strings are in
/// English, Dutch and Arabic.
@MainActor
final class LumenKnowledgeTests: XCTestCase {
    private let suiteName = "LumenKnowledgeTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testTheFlagIsOffByDefaultAndOnWithEverything() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        XCTAssertEqual(LumenArea.knowledge.key, "lumen.knowledge")
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.knowledge, "flag off: Knowledge as it was")
        flags.set(.knowledge, true)
        XCTAssertTrue(flags.knowledge)
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: true).knowledge, "-lumen.all")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [LumenArea.markdown.key: true], allOn: false).knowledge,
                       "another area's flag leaves Knowledge alone")
        XCTAssertFalse(LumenArea.knowledge.title.isEmpty)
    }

    func testTheTagTreeBecomesLinesWithTheirDepth() {
        let tree = TagNode.tree([
            TagInfo(tag: "physics/thermo", count: 7), TagInfo(tag: "physics/lab", count: 4),
            TagInfo(tag: "physics", count: 18), TagInfo(tag: "thesis", count: 11),
        ])
        let lines = LumenTagLine.lines(tree)
        XCTAssertEqual(lines.map(\.node.tag), ["physics", "physics/lab", "physics/thermo", "thesis"])
        XCTAssertEqual(lines.map(\.depth), [0, 1, 1, 0])
        XCTAssertEqual(lines.first?.node.count, 18)
    }

    func testTheLegendNamesEveryKind() {
        for kind in [NoteGraphNodeKind.note, .notebook, .file, .missing] {
            XCTAssertFalse(LumenGraphLegend.word(kind).isEmpty)
        }
        XCTAssertEqual(LumenGraphMark.size(isCentre: true), 34)
        XCTAssertEqual(LumenGraphMark.size(isCentre: false), 18)
    }

    func testTheLumenPiecesBuild() {
        let line = LumenTagLine(node: TagNode(tag: "physics/thermo", count: 7, children: nil), depth: 1)
        let views: [AnyView] = [
            AnyView(LumenGraphMark(kind: .note, isCentre: true)),
            AnyView(LumenGraphMark(kind: .missing, isCentre: false)),
            AnyView(LumenGraphLegend(kinds: [.note, .notebook, .file, .missing])),
            AnyView(LumenDotGrid().frame(width: 200, height: 120)),
            AnyView(LumenToolPill(isOn: true) { Text(verbatim: "Filters") }),
            AnyView(LumenTagRow(line: line)),
        ]
        for (index, view) in views.enumerated() {
            let host = UIHostingController(rootView: view.inkThemed())
            host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 400)
            host.view.layoutIfNeeded()
            XCTAssertGreaterThan(host.sizeThatFits(in: CGSize(width: 390, height: CGFloat.infinity)).height, 0, "view \(index)")
        }
    }

    func testTheOwnStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Knowledge/LumenKnowledge.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        for key in ["Knowledge", "Note", "Notebook", "File", "Not made yet", "Filters", "Daily note"] {
            let entry = try XCTUnwrap(strings[key], key)
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
