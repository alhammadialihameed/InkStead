// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen first run: behind its own flag (off by default, so the first run stays as it was), it builds, its mark
/// draws as one stroke and then fills, and its own strings are in English, Dutch and Arabic.
@MainActor
final class LumenFirstRunTests: XCTestCase {
    private let suiteName = "LumenFirstRunTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testReturningUserActionFollowsTheWelcomeLanguage() {
        XCTAssertEqual(LumenFirstRunView.returningTitle(language: "nl"), "Ik gebruik Inkstead al")
        XCTAssertEqual(LumenFirstRunView.returningTitle(language: "ar"), "أستخدم Inkstead بالفعل")
        XCTAssertEqual(LumenFirstRunView.returningTitle(language: "en"), "I already use Inkstead")
    }

    func testTheFlagIsOffByDefaultSoTheFirstRunStaysAsItWas() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(FirstRunView.showsLumen(flags), "flag off: the classic first run")
        flags.set(.firstRun, true)
        XCTAssertTrue(FirstRunView.showsLumen(flags), "flag on: the Lumen first run")
        flags.set(.firstRun, false)
        XCTAssertFalse(FirstRunView.showsLumen(flags))
        XCTAssertTrue(FirstRunView.showsLumen(LumenFlags(defaults: suite, savedValues: [:], allOn: true)), "-lumen.all")
        // Another area's flag leaves the first run alone.
        let library = LumenFlags(defaults: suite, savedValues: [LumenArea.library.key: true], allOn: false)
        XCTAssertFalse(FirstRunView.showsLumen(library))
    }

    func testTheLumenFirstRunBuildsOnAPhoneAndATablet() {
        for sizeClass in [UserInterfaceSizeClass.compact, .regular] {
            let host = UIHostingController(rootView: LumenFirstRunView { _ in }
                .environment(\.horizontalSizeClass, sizeClass)
                .inkThemed())
            host.view.frame = CGRect(x: 0, y: 0, width: sizeClass == .regular ? 820 : 390, height: 1000)
            host.view.layoutIfNeeded()
            let size = host.sizeThatFits(in: CGSize(width: host.view.frame.width, height: .infinity))
            XCTAssertGreaterThan(size.height, 0, "\(sizeClass)")
        }
        // The classic first run still builds as well.
        let classic = UIHostingController(rootView: FirstRunView { _ in }.inkThemed())
        classic.view.frame = CGRect(x: 0, y: 0, width: 390, height: 1000)
        classic.view.layoutIfNeeded()
    }

    func testTheStepDotsCountTheThreeStepsAfterTheWelcome() {
        XCTAssertNil(LumenFirstRunView.dotIndex(.welcome), "the welcome has no count (QA-11-5)")
        XCTAssertEqual(LumenFirstRunView.dotIndex(.place), 0)
        XCTAssertEqual(LumenFirstRunView.dotIndex(.hand), 1)
        XCTAssertEqual(LumenFirstRunView.dotIndex(.sync), 2)
    }

    func testTheMarkDrawsInOnePointTwoSecondsThenFills() {
        XCTAssertEqual(LumenInkMark.drawDuration, 1.2, accuracy: 0.0001)
        XCTAssertEqual(LumenInkMark.strokeProgress(at: 0), 0)
        XCTAssertEqual(LumenInkMark.strokeProgress(at: 1.2), 1)
        XCTAssertEqual(LumenInkMark.strokeProgress(at: 5), 1)
        let half = LumenInkMark.strokeProgress(at: 0.6)
        XCTAssertGreaterThan(half, 0.5, "the emphasized curve is past half way at half time")
        XCTAssertLessThan(half, 1)
        // The stroke only grows.
        var last = 0.0
        for step in 0...24 {
            let value = LumenInkMark.strokeProgress(at: Double(step) * 0.05)
            XCTAssertGreaterThanOrEqual(value, last - 1e-9)
            last = value
        }
        XCTAssertEqual(LumenInkMark.fillProgress(at: 1.0), 0, "nothing fills while the outline draws")
        XCTAssertEqual(LumenInkMark.fillProgress(at: 1.2 + LumenInkMark.fillDuration), 1)
    }

    func testTheCurveMeetsItsEnds() {
        let curve = Tokens.Motion.easeEmphasized
        XCTAssertEqual(curve.value(at: 0), 0)
        XCTAssertEqual(curve.value(at: 1), 1)
        XCTAssertEqual(Tokens.Motion.easeLinear.value(at: 0.3), 0.3, accuracy: 0.001)
    }

    func testTheOwnStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/FirstRun/LumenFirstRun.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
