// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Before 1.0: the pressure curve (PEN-03) and dragging an image out of a
/// note (M9).
@MainActor
final class EditorExtrasTests: XCTestCase {
    override func tearDown() {
        PenPressure.set(.standard)
        super.tearDown()
    }

    // MARK: Pressure curve

    func testThePresetsShapeThePressure() {
        let light = PenPressure.makeTable("light")
        let standard = PenPressure.makeTable("default")
        let firm = PenPressure.makeTable("firm")
        XCTAssertEqual(PenPressure.interpolate(standard, 0.25), 0.25, accuracy: 0.001)
        XCTAssertEqual(PenPressure.interpolate(light, 0.25), 0.5, accuracy: 0.01)
        XCTAssertEqual(PenPressure.interpolate(firm, 0.5), 0.25, accuracy: 0.01)
        for table in [light, standard, firm] {
            XCTAssertEqual(table.first ?? -1, 0, accuracy: 0.0001)
            XCTAssertEqual(table.last ?? -1, 1, accuracy: 0.0001)
        }
    }

    func testTheChoiceIsKeptAndMapsPencilSamples() {
        PenPressure.set(.firm)
        XCTAssertEqual(PenPressure.choice, .firm)
        XCTAssertEqual(UserDefaults.standard.string(forKey: PenPressure.key), "firm")
        // A half press through the gentle base curve, then firm.
        let base = Float(pow(0.5, 0.7))
        XCTAssertEqual(PenPressure.pencil(force: 2, maximum: 4), base * base, accuracy: 0.01)
        // Unknown stays unknown.
        XCTAssertEqual(PenPressure.map(-1), -1)
        XCTAssertEqual(PenPressure.pencil(force: 1, maximum: 0), -1)

        PenPressure.set(.light)
        XCTAssertEqual(PenPressure.pencil(force: 2, maximum: 4), base.squareRoot(), accuracy: 0.01)

        // Default removes the key, as the other settings of this device do.
        PenPressure.set(.standard)
        XCTAssertNil(UserDefaults.standard.string(forKey: PenPressure.key))
        XCTAssertEqual(PenPressure.choice, .standard)
        XCTAssertEqual(PenPressure.pencil(force: 2, maximum: 4), base, accuracy: 0.01)
    }

    func testOlderNamesAndCustomCurvesReadAsTheCoreSays() {
        XCTAssertEqual(PenPressure.name("soft"), "light")
        XCTAssertEqual(PenPressure.name("normal"), "default")
        XCTAssertEqual(PenPressure.name("custom:0,0.6,0.4,1"), "custom")
        XCTAssertEqual(PenPressure.name("bouncy"), "default")
        UserDefaults.standard.set("custom:0,0.6,0.4,1", forKey: PenPressure.key)
        XCTAssertNil(PenPressure.choice, "a custom curve selects no card")
    }

    func testRestoringPenDefaultsResetsTheCurve() {
        PenPressure.set(.firm)
        SettingsRestore.restore(.pen)
        XCTAssertEqual(PenPressure.choice, .standard)
    }

    func testThePressureCardsAreInSettingsSearch() {
        TestLanguage.pinEnglish(for: self)
        XCTAssertTrue(SettingsSearch.index.contains { $0.title == L10n.tr("Pressure curve") })
        XCTAssertTrue(SettingsSearch.results("pressure curve").contains { $0.title == L10n.tr("Pressure curve") })
    }

    // MARK: Image out of a note

    func testTheImageEmbedAtTheCaretIsFound() {
        let text = "Intro\n\n![[photo.png|300]]\n\nSee ![sketch](img/Sketch.JPG) and [[Other note]].\n![[notes.pdf]]"
        let ns = text as NSString
        let wiki = ns.range(of: "![[photo.png|300]]")
        XCTAssertEqual(NoteImageEmbed.at(text, offset: wiki.location + 3)?.target, "photo.png")
        XCTAssertEqual(NoteImageEmbed.at(text, offset: wiki.location)?.range, wiki)
        let md = ns.range(of: "![sketch](img/Sketch.JPG)")
        XCTAssertEqual(NoteImageEmbed.at(text, offset: md.location + 5)?.target, "img/Sketch.JPG")
        XCTAssertNil(NoteImageEmbed.at(text, offset: 2))
        XCTAssertNil(NoteImageEmbed.at(text, offset: ns.range(of: "notes.pdf").location))
        XCTAssertNil(NoteImageEmbed.at(text, offset: ns.range(of: "Other note").location))
    }

    func testADraggedRangeTouchingAnEmbedDragsTheImage() {
        let text = "Before ![[a.webp]] after"
        let ns = text as NSString
        let embed = ns.range(of: "![[a.webp]]")
        // The whole line, part of the embed, or just the caret on it.
        XCTAssertEqual(NoteImageEmbed.touching(text, range: NSRange(location: 0, length: ns.length))?.target, "a.webp")
        XCTAssertEqual(NoteImageEmbed.touching(text, range: NSRange(location: embed.location + 2, length: 3))?.target, "a.webp")
        XCTAssertEqual(NoteImageEmbed.touching(text, range: NSRange(location: embed.location + 4, length: 0))?.target, "a.webp")
        // Plain text next to it does not.
        XCTAssertNil(NoteImageEmbed.touching(text, range: NSRange(location: 0, length: 5)))
    }
}
