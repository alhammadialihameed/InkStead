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
    func testHelpTopics() {
        let topics = LumenGuide.help.topics
        XCTAssertEqual(topics.map(\.id), ["mentions", "tags", "search", "trash"])
        XCTAssertTrue(topics.allSatisfy { !$0.text.isEmpty })
    }
}
