// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// #181: zooming follows the pinch. A layout pass never sets the zoom while the fingers or the
/// bounce change it, so a pinch that starts at page width doesn't jump back under the fingers.
final class ZoomTests: XCTestCase {
    func testALayoutPassLeavesThePinchAlone() {
        XCTAssertFalse(InkCanvasView.layoutFitsZoom(atFit: true, firstFit: false, zooming: true),
                       "a layout pass during a pinch set the zoom back to the fit")
        // Otherwise the view follows the fit at first and while it is at the fit (a new width).
        XCTAssertTrue(InkCanvasView.layoutFitsZoom(atFit: true, firstFit: false, zooming: false))
        XCTAssertTrue(InkCanvasView.layoutFitsZoom(atFit: false, firstFit: true, zooming: false))
        XCTAssertFalse(InkCanvasView.layoutFitsZoom(atFit: false, firstFit: false, zooming: false))
    }

    /// The core's limits: 50 % to 400 % of page width in a notebook, 10 % to 800 % on a whiteboard.
    func testTheZoomLimits() {
        let model = PageTouches.makeModel()
        let page = model.zoomLimits(pageWidth: 1.6, wholePage: nil)
        XCTAssertEqual(page.lowerBound, 0.8, accuracy: 0.001)
        XCTAssertEqual(page.upperBound, 6.4, accuracy: 0.001)
        model.setWhiteboard(true)
        let board = model.zoomLimits(pageWidth: 1, wholePage: nil)
        XCTAssertEqual(board.lowerBound, 0.1, accuracy: 0.001)
        XCTAssertEqual(board.upperBound, 8, accuracy: 0.001)
    }
}
