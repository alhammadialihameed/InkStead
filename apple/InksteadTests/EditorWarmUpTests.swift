// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// #183: the editor built once out of sight after launch, so the first notebook opens as fast as
/// the next ones.
@MainActor
final class EditorWarmUpTests: XCTestCase {
    /// The test host is the app: its own warm-up after launch waits for a quiet moment and may still
    /// come; these tests start once it is done.
    override func setUp() async throws {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { !EditorWarmUp.isBusy }
        }, object: nil)
        await fulfillment(of: [done], timeout: 60)
        EditorWarmUp.forgetForTests()
    }

    func testTheEditorIsBuiltOutOfSightAndTakenDownAgain() throws {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        try XCTSkipIf(window == nil, "the test host has no key window")
        let subviews = window?.subviews.count ?? 0
        let tip = Tips.shared.current

        EditorWarmUp.run()
        XCTAssertTrue(EditorWarmUp.isRunning, "the editor was not built")
        XCTAssertEqual(window?.subviews.count, subviews + 1)
        XCTAssertEqual(window?.subviews.first?.alpha, 0, "the warm-up editor must not be seen")
        XCTAssertEqual(window?.subviews.first?.accessibilityElementsHidden, true)

        let gone = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !EditorWarmUp.isRunning }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "the warm-up editor was not taken down")
        XCTAssertEqual(window?.subviews.count, subviews)
        // Past the editor's 600 ms before it shows the pen settings tip: the warm-up shows none.
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        XCTAssertEqual(Tips.shared.current, tip)
    }

    func testItWaitsForAQuietMomentAndSkipsWhenNotNeeded() throws {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        try XCTSkipIf(window == nil, "the test host has no key window")
        // A notebook is open by then: nothing is built.
        let unbuilt = EditorWarmUp.builds
        EditorWarmUp.runWhenIdle(quiet: .zero) { true }
        XCTAssertEqual(EditorWarmUp.builds, unbuilt)
        XCTAssertFalse(EditorWarmUp.isBusy)
        // Nobody touches the screen in a unit test: it is built, then taken down.
        let before = EditorWarmUp.builds
        EditorWarmUp.runWhenIdle(quiet: .zero) { false }
        let done = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { EditorWarmUp.builds > before && !EditorWarmUp.isBusy }
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 10), .completed, "the warm-up did not run")
    }

    private func waitUntilDone(_ message: String) {
        let done = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { !EditorWarmUp.isBusy }
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 10), .completed, message)
    }

    /// Once per process: a second window or a library switch loads the store again, and the
    /// runtime's lookups are cached already.
    func testItRunsOncePerProcess() {
        EditorWarmUp.runWhenIdle(quiet: .zero) { false }
        waitUntilDone("the first warm-up")
        let built = EditorWarmUp.builds
        EditorWarmUp.runWhenIdle(quiet: .zero) { false }
        waitUntilDone("the second warm-up")
        XCTAssertEqual(EditorWarmUp.builds, built, "built again")
    }

    /// The stub notebook's page is remembered under its id like any notebook's; nothing of it stays.
    func testItLeavesNoSettingsBehind() {
        let before = Set(UserDefaults.standard.dictionaryRepresentation().keys)
        EditorWarmUp.run()
        waitUntilDone("the warm-up")
        let added = Set(UserDefaults.standard.dictionaryRepresentation().keys).subtracting(before)
        XCTAssertEqual(added.filter { $0.hasPrefix("editor.") }, [], "left behind")
    }

    /// VoiceOver hears nothing of an editor nobody sees: no layout change about 3 s after launch.
    func testItTellsVoiceOverNothing() {
        let post = InkPageView.postAccessibility
        var posts = 0
        InkPageView.postAccessibility = { _ in posts += 1 }
        defer { InkPageView.postAccessibility = post }
        EditorWarmUp.run()
        waitUntilDone("the warm-up")
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        XCTAssertEqual(posts, 0)
    }
}

