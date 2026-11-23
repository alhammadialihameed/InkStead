// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// UI-28: the web search goes to the default browser's own search engine.
final class SelectionActionsTests: XCTestCase {
    func testWebSearchUsesTheSystemSearch() {
        XCTAssertEqual(SelectionActions.webSearchURL("cell nucleus")?.absoluteString, "x-web-search://?cell%20nucleus")
        XCTAssertEqual(SelectionActions.webSearchURL("a&b")?.absoluteString, "x-web-search://?a%26b")
        XCTAssertNotNil(SelectionActions.webSearchURL("الخلية"))
    }
}
