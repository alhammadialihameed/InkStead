// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The named animations of design/motion.md, and that the app moves only
/// with them (Design/Motion.swift), like the Android and HarmonyOS apps.
final class MotionTests: XCTestCase {
    func testNamedAnimationsUseTheSpecsTokens() {
        // Lumen: an ordinary crossfade is the fade (180 ms ease-out); Reduce Motion has its own 160 ms linear fade.
        XCTAssertEqual(InkMotion.timing(Tokens.Motion.crossfade).0, Tokens.Motion.medium)
        XCTAssertEqual(InkMotion.timing(Tokens.Motion.reducedFade).0, Tokens.Motion.reducedCrossfade)
        XCTAssertEqual(InkMotion.timing(Tokens.Motion.toast).0, Tokens.Motion.toastRise)
        XCTAssertEqual(InkMotion.timing(Tokens.Motion.popover).0, Tokens.Motion.medium)
        XCTAssertEqual(InkMotion.timing(Tokens.Motion.pageTurn).0, Tokens.Motion.long)
        XCTAssertEqual(InkMotion.timing(Tokens.Motion.openNotebook).0, Tokens.Motion.extraLong)
        XCTAssertEqual(InkMotion.timing(Tokens.Motion.openNotebook).1.x1, Tokens.Motion.easeEmphasized.x1)
        guard case .tween(_, _, let exit) = Tokens.Motion.toast else { return XCTFail("the toast is a tween") }
        XCTAssertEqual(exit.x2, Tokens.Motion.easeIn.x2)
        guard case .spring(let sheet) = Tokens.Motion.sheet else { return XCTFail("the sheet is a spring") }
        XCTAssertEqual(sheet.response, Tokens.Motion.springSmooth.response)
        guard case .spring(let shelf) = Tokens.Motion.recentShelf else { return XCTFail("the recent shelf is a spring") }
        XCTAssertEqual(shelf.response, Tokens.Motion.springSmooth.response)
        XCTAssertEqual(Tokens.Motion.scaleEnter, 0.94)
        XCTAssertEqual(Tokens.Motion.toastHold, 4)
    }

    /// The Lumen motion tokens: a crossfade with Reduce Motion (breathe holds still), nothing in e-ink mode.
    func testLumenMotionTokensFallBack() {
        for token in [Tokens.Motion.quick, Tokens.Motion.standard, Tokens.Motion.emphasized, Tokens.Motion.fade] {
            XCTAssertNotNil(token.animation(reduced: true, eink: false))
            XCTAssertNil(token.animation(reduced: false, eink: true))
        }
        XCTAssertTrue(Tokens.Motion.breathe.loops)
        XCTAssertEqual(Tokens.Motion.breathePeriod, 3.8)
        XCTAssertNil(Tokens.Motion.breathe.animation(reduced: true, eink: false))
        XCTAssertNil(Tokens.Motion.breathe.animation(reduced: false, eink: true))
    }

    /// Rule 4: a toast waits while the pen is down.
    @MainActor
    func testToastsWaitWhileThePenIsDown() async {
        InkPen.shared.isDown = true
        let waiting = Task { @MainActor in await InkMotion.penLifted() }
        try? await Task.sleep(for: .milliseconds(80))
        InkPen.shared.isDown = false
        await waiting.value
        XCTAssertFalse(InkPen.shared.isDown)
    }

    @MainActor
    func testTheBellSwingsForTheTaskWhoseReminderWasSet() {
        let before = ReminderBell.shared.count
        ReminderBell.shared.ring("todo.txt:3")
        XCTAssertEqual(ReminderBell.shared.task, "todo.txt:3")
        XCTAssertEqual(ReminderBell.shared.count, before + 1)
    }

    /// SwiftUI's own animations (`.default`, `.spring()`, `.move(edge:)`)
    /// would move differently from the other apps and ignore Reduce Motion.
    func testTheAppAnimatesOnlyWithTheNamedAnimations() throws {
        let app = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead")
        // The recording dot pulses (it stops with Reduce Motion) and the level
        // meter follows the microphone, like ink follows the pen.
        let allowed: Set<String> = ["Motion.swift", "Tokens.swift", "RecordingViews.swift"]
        let raw = try NSRegularExpression(pattern: [
            #"withAnimation(?!\(InkMotion\.)\s*[({]"#,
            #"\.animation\("#,
            #"\.transition\(\.(move|scale|opacity|slide|push|offset|asymmetric)"#,
            #"UIView\.animate\("#,
            #"\.(spring|easeOut|easeIn|easeInOut|linear|timingCurve)\("#,
        ].joined(separator: "|"))
        var offenders: [String] = []
        let files = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)
        while let url = files?.nextObject() as? URL {
            guard url.pathExtension == "swift", !allowed.contains(url.lastPathComponent) else { continue }
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                if raw.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                    offenders.append("\(url.lastPathComponent):\(i + 1)")
                }
            }
        }
        XCTAssertFalse(files == nil, "the app's sources are next to the tests")
        XCTAssertEqual(offenders, [], "use withInkAnimation, .inkAnimation, .inkSlide, .inkPop or .inkFade")
    }
}
