// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Math in Lumen (`LumenFlags.math`): off by default, on with `-lumen.all`, formulas kept left to right, and
/// presentation only: the Lumen file reaches no math engine, recognition, insert, save or Keychain API, and works out
/// nothing itself.
@MainActor
final class LumenMathTests: XCTestCase {
    func testTheMathFlagIsOffByDefaultAndOnWithAll() {
        let suite = UserDefaults(suiteName: "LumenMathTests")!
        suite.removePersistentDomain(forName: "LumenMathTests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).math)
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: true, launched: []).math)
        XCTAssertEqual(LumenArea.math.key, "lumen.math")
        XCTAssertEqual(LumenFlags.argument(for: .math), "-lumen.math")
    }

    func testTypingLeavesCorrectedInkAndItsSourceIntact() {
        let source = MathSource.strokes(["first", "second"])
        var draft = MathReadingDraft()
        XCTAssertEqual(draft.insertion(for: source), source)
        XCTAssertEqual(draft.switchInput(from: "v = 3"), "")
        XCTAssertEqual(draft.insertion(for: source), .typed)
        XCTAssertEqual(draft.switchInput(from: "x + 1"), "v = 3")
        XCTAssertEqual(draft.insertion(for: source), source)
        XCTAssertEqual(draft.switchInput(from: "v = 8"), "x + 1")
        XCTAssertEqual(draft.switchInput(from: "x + 2"), "v = 8")
    }

    func testDistinctReadingsKeepTheSelectedFormulaFirst() {
        let candidates = [InkMathCandidate(latex: "v = 3", conf: 0.9), InkMathCandidate(latex: "v = 8", conf: 0.6),
                          InkMathCandidate(latex: "v = 3", conf: 0.5), InkMathCandidate(latex: "", conf: 0.1)]
        XCTAssertEqual(MathReadingDraft.choices(candidates, current: "v = 8"), ["v = 8", "v = 3"])
        XCTAssertTrue(MathReadingDraft.choices([], current: "").isEmpty)
    }

    /// "= 7.5" between a left-to-right isolate and its end, so it stays whole in an Arabic line.
    func testAFormulaIsIsolatedLeftToRight() {
        let text = LumenMathText.isolated("= 7.5")
        XCTAssertEqual(text.unicodeScalars.first?.value, 0x2066)
        XCTAssertEqual(text.unicodeScalars.last?.value, 0x2069)
        XCTAssertTrue(text.contains("= 7.5"))
    }

    func testTheLumenFileOnlyDraws() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let lumen = try String(contentsOf: apple.appendingPathComponent("Inkstead/Lumen/Math/LumenMath.swift"), encoding: .utf8)
        for call in ["MathEngine", "engine.", "MathBackend", "recogni", "evaluate(", "solve(", "insertFormula", "saveGraph",
                     "model.", "Keychain", "NSExpression", "pow(", "sqrt("] {
            XCTAssertFalse(lumen.contains(call), "LumenMath.swift reaches \(call)")
        }
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Math/LumenMath.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
