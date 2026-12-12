// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

@MainActor
final class LumenGuideTests: XCTestCase {
    func testNewsTopics() {
        let topics = LumenGuide.news.topics
        XCTAssertEqual(topics.map(\.id), ["graph", "daily", "trash"])
        XCTAssertTrue(topics.allSatisfy { !$0.text.isEmpty })
    }
}
