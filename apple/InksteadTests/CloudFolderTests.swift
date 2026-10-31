// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Libraries in picked folders and iCloud sync (M8).
final class CloudFolderTests: XCTestCase {
    func testICloudIsAFolderWithoutSignIn() {
        XCTAssertTrue(CloudService.iCloud.isFolder)
        XCTAssertFalse(CloudService.googleDrive.isFolder)
        XCTAssertEqual(CloudService.iCloud.name, "iCloud")
        XCTAssertEqual(CloudService.iCloud.transport, .iCloud)
        XCTAssertEqual(SyncTransport.iCloud.cloud, .iCloud)
        XCTAssertEqual(CloudConfig.clientID(for: .iCloud, info: ["InksteadGoogleClientID": "x"]), "")
        XCTAssertEqual(CloudConfig.redirectURI(for: .iCloud, info: [:]), "")
    }

    func testAPickedFolderIsRememberedAndForgotten() throws {
        let saved = LibraryPlace.folder
        defer { LibraryPlace.folder = saved }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let folder = try LibraryPlace.make(from: dir, subpath: "Notes")
        XCTAssertEqual(folder.name, "Notes")
        LibraryPlace.folder = folder
        XCTAssertEqual(LibraryPlace.folder, folder)
        XCTAssertEqual(LibraryPlace.resolve(folder)?.lastPathComponent, "Notes")
        LibraryPlace.folder = nil
        XCTAssertNil(LibraryPlace.folder)
    }

    func testConflictCopiesAreNamedNextToTheFile() {
        let name = CoreBridge.conflictCopyName(path: "Pictures/Photo.png", deviceName: "iPad", at: Date(timeIntervalSince1970: 0))
        XCTAssertTrue(name.hasPrefix("Pictures/Photo (conflict iPad"), name)
        XCTAssertTrue(name.hasSuffix(").png"), name)
        XCTAssertTrue(CoreBridge.rebuiltFromLog(path: "Plan.md"))
        XCTAssertFalse(CoreBridge.rebuiltFromLog(path: "Pictures/Photo.png"))
    }
}
