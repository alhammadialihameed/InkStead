// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// DOC-16 from Share: the link in what was shared, and the app group hand-off (the extension leaves, the app takes,
/// once; stale links are dropped).
final class SharedWebPagesTests: XCTestCase {
    private let suite = "SharedWebPagesTests"

    func testAURLOrALinkInsideText() {
        XCTAssertEqual(SharedWebPages.address(in: "https://en.wikipedia.org/wiki/Pendulum"), "https://en.wikipedia.org/wiki/Pendulum")
        XCTAssertEqual(SharedWebPages.address(in: "Look at this: https://example.org/a?b=1 for the lab"), "https://example.org/a?b=1")
        XCTAssertNil(SharedWebPages.address(in: "no link here"))
        XCTAssertNil(SharedWebPages.address(in: "file:///etc/hosts"))
    }

    func testTheAppTakesWhatTheExtensionLeftOnce() {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date()
        SharedWebPages.leave("https://example.org/old", now: now.addingTimeInterval(-2 * 24 * 60 * 60), in: defaults)
        SharedWebPages.leave("https://example.org/a", now: now, in: defaults)
        SharedWebPages.leave("https://example.org/b", now: now, in: defaults)
        XCTAssertEqual(SharedWebPages.take(now: now, from: defaults), ["https://example.org/a", "https://example.org/b"])
        XCTAssertEqual(SharedWebPages.take(now: now, from: defaults), [], "taken twice")
    }
}
