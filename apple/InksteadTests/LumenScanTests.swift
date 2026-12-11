// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Scan in Lumen (`LumenFlags.scan`): off by default, in `-lumen.all` like every area, and presentation only: the
/// Lumen file reaches no scan, camera, VisionKit, OCR or Keychain API.
@MainActor
final class LumenScanTests: XCTestCase {
    func testTheScanFlagIsOffByDefaultAndOnWithAll() {
        let suite = UserDefaults(suiteName: "LumenScanTests")!
        suite.removePersistentDomain(forName: "LumenScanTests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).scan)
        XCTAssertTrue(LumenFlags(defaults: suite, savedValues: [:], allOn: true, launched: []).scan)
        XCTAssertEqual(LumenArea.scan.key, "lumen.scan")
        XCTAssertEqual(LumenFlags.argument(for: .scan), "-lumen.scan")
    }

    func testTheLumenFileOnlyDraws() throws {
        let apple = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let lumen = try String(contentsOf: apple.appendingPathComponent("Inkstead/Lumen/Scan/LumenScan.swift"), encoding: .utf8)
        for call in ["VisionKit", "VNDocumentCamera", "AVCapture", "AVAuthorization", "ScanCamera", "ScanOCR", "recognize(",
                     "session.", "save(", "Keychain", "import Vision"] {
            XCTAssertFalse(lumen.contains(call), "LumenScan.swift reaches \(call)")
        }
    }

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Scan/LumenScan.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
