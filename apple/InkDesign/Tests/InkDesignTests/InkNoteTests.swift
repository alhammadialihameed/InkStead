// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 6 Notes and reading: each part draws its element tokens in all six themes.
@MainActor
final class InkNoteTests: XCTestCase {
    func testEveryCalloutHasItsFillAndIcon() throws {
        for theme in Tokens.Theme.allCases {
            for kind in InkCalloutKind.allCases {
                let image = try Pixels(InkCallout(kind, title: Text("Tip"), content: Text("Words")).frame(width: 300), theme: theme)
                try image.assert(x: 150, y: 4, is: InkCalloutKind.look(kind, theme.colors).fill, "\(kind), \(theme.rawValue)")
            }
        }
        XCTAssertEqual(Set(InkCalloutKind.allCases.map(\.systemImage)).count, 4, "each kind its own icon")
    }

    func testTheTaskBoxTicks() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkTaskBlock.look(done: false, enabled: true, c).box, EditorBlocksTokens.box(c))
            XCTAssertNil(InkTaskBlock.look(done: false, enabled: true, c).fill)
            XCTAssertEqual(InkTaskBlock.look(done: true, enabled: true, c).fill, EditorBlocksTokens.boxOn(c))
            XCTAssertEqual(InkTaskBlock.look(done: true, enabled: false, c).check, EditorBlocksTokens.checkDisabled(c))
        }
    }

    func testTheOnFormatToolHasItsFillAndEdge() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let on = try Pixels(InkFormatToolBody(label: Label("Bold", systemImage: "bold"), isOn: true, pressed: false), theme: theme)
            try on.assert(x: 7, y: 22, is: FormatBarTokens.onFill(c), "fill, \(theme.rawValue)")
            try on.assert(x: 22, y: 4.75, is: FormatBarTokens.onEdge(c), "edge, \(theme.rawValue)")
        }
    }

    func testTheTypedLettersAndTheLinkAreMarked() {
        let c = Tokens.Theme.light.colors
        let name = InkLinkSuggestions.marked("Pendulum", typed: "pen", c)
        XCTAssertEqual(name.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }.map { String(name[$0.range].characters) }, ["Pen"])
        let snippet = InkMentionCard.marked("We repeat the method from Pendulum.", link: "Pendulum", c)
        XCTAssertEqual(snippet.runs.filter { $0.backgroundColor == BacklinksTokens.markFill(c) }.map { String(snippet[$0.range].characters) }, ["Pendulum"])
    }

    func testTheMentionCardAndReadyRowUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let card = try Pixels(InkMentionCard(Text("Lab 5"), snippet: "From Pendulum.", link: "Pendulum", onOpen: {}).frame(width: 300), theme: theme)
            try card.assert(x: 150, y: 4, is: BacklinksTokens.card(c), "card, \(theme.rawValue)")
            try card.assert(x: 150, y: 0.5, is: BacklinksTokens.cardEdge(c), "card edge, \(theme.rawValue)")
            let list = try Pixels(InkLinkSuggestions([InkLinkSuggestion("p", name: "Pendulum", folder: "Physics")], typed: "", ready: 0,
                                                     createLabel: Text("Create"), onChoose: { _ in }, onCreate: {}).frame(width: 300), theme: theme)
            try list.assert(x: 150, y: 2, is: LinkSuggestionsTokens.panel(c), "panel, \(theme.rawValue)")
            try list.assert(x: 150, y: 4 + 3, is: LinkSuggestionsTokens.readyFill(c), "ready, \(theme.rawValue)")
        }
    }

    func testGraphShapesTellKindsApart() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let square = try Pixels(InkGraphShape(kind: .handwriting).fill(LocalGraphTokens.node(c)).frame(width: 22, height: 22), theme: theme)
            try square.assert(x: 2, y: 11, is: LocalGraphTokens.node(c), "square reaches its side, \(theme.rawValue)")
            let red = SwiftUI.Color(red: 1, green: 0, blue: 0)
            let diamond = try Pixels(ZStack { red; InkGraphShape(kind: .file).fill(LocalGraphTokens.node(c)) }.frame(width: 22, height: 22), theme: theme)
            try diamond.assert(x: 2, y: 2, is: red, "diamond leaves its corner, \(theme.rawValue)")
            try diamond.assert(x: 11, y: 11, is: LocalGraphTokens.node(c), "diamond's middle, \(theme.rawValue)")
        }
    }
}
