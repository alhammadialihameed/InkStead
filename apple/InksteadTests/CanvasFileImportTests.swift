// SPDX-License-Identifier: GPL-3.0-or-later

import UniformTypeIdentifiers
import XCTest
@testable import Inkstead

/// Insert › From Files and Insert › Video share one file picker (SwiftUI shows only one
/// `.fileImporter` per view; the second, for videos, never opened).
final class CanvasFileImportTests: XCTestCase {
    func testBothInsertItemsOpenThePickerWithTheirOwnTypes() {
        XCTAssertEqual(CanvasFileImport(.files), .image)
        XCTAssertEqual(CanvasFileImport(.files)?.contentTypes, [.image])
        XCTAssertEqual(CanvasFileImport(.videos), .video)
        XCTAssertEqual(CanvasFileImport(.videos)?.contentTypes, [.movie])
        // The other sheets open no picker.
        XCTAssertNil(CanvasFileImport(.shapes))
        XCTAssertNil(CanvasFileImport(nil))
    }
}
