// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Folder colors and symbols, covers and pins (M9): the names the core uses
/// map to the app's colors and SF Symbols, and the stub orders pins like the
/// core.
final class LooksTests: XCTestCase {
    func testCoreNamesMapToTheApp() {
        XCTAssertEqual(FolderColor.allCases.map(\.rawValue),
                       ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "brown", "gray"])
        XCTAssertEqual(FolderSymbol.allCases.count, 12)
        for symbol in FolderSymbol.allCases {
            XCTAssertNotNil(UIImage(systemName: symbol.systemImage), symbol.rawValue)
        }
        XCTAssertNil(FolderColor(rawValue: "#FF0000"))
        XCTAssertEqual(BuiltinCoverInfo.known.count, 12)
    }

    func testCoverValues() {
        XCTAssertEqual(NotebookCover("page"), .firstPage)
        XCTAssertEqual(NotebookCover("builtin:kraft"), .builtin("kraft"))
        XCTAssertEqual(NotebookCover("image:assets/0123456789abcdef.jpg"), .image("assets/0123456789abcdef.jpg"))
        XCTAssertNil(NotebookCover(nil))
        XCTAssertNil(NotebookCover("something-newer"))
    }

    func testStubPinsComeFirstInPinOrder() throws {
        let library = StubLibraryBackend()
        _ = try library.createFolder(in: "", name: "Archive")
        _ = try library.createNote(in: "", title: "Alpha")
        _ = try library.createNote(in: "", title: "Zulu")
        XCTAssertTrue(try library.setPinned("Zulu.md", pinned: true).pinned)
        _ = try library.setPinned("Archive", pinned: true)

        let root = try library.listFolder("", sort: SortSpec())
        XCTAssertEqual(root.map(\.name), ["Archive", "Zulu", "Alpha"])
        XCTAssertEqual(try library.pinnedItems().map(\.name), ["Zulu", "Archive"])

        let folder = try library.setFolderColor("Archive", color: "teal")
        XCTAssertEqual(folder.folderColor, .teal)
        XCTAssertThrowsError(try library.setFolderColor("Alpha.md", color: "teal"))
        XCTAssertThrowsError(try library.setFolderSymbol("Archive", symbol: "rocket"))
    }

    func testCoverPicturesAreScaledDown() throws {
        let big = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 2000)).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 3000, height: 2000))
        }
        let jpeg = try XCTUnwrap(CoverPicture.jpeg(from: big))
        let image = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(max(image.size.width * image.scale, image.size.height * image.scale), 1200, accuracy: 1)
        XCTAssertNil(CoverPicture.jpeg(from: Data("nope".utf8)))
    }
}
