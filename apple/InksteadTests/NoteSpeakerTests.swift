// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-26 "Save as recording": a spoken file that fails halfway is removed, since it holds the
/// note's text as audio, outside any encryption.
final class NoteSpeakerTests: XCTestCase {
    func testAFailedWriteLeavesNoFile() {
        let url = SpokenSave.temporaryFile()
        FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: Data("partial".utf8))
        let done = expectation(description: "done")
        NoteSpeaker().write([], speed: 1, voice: { _, _ in nil }, to: url) { result in
            if case .success = result { XCTFail("an empty script was written") }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)), "the partial file stayed")
    }
}
