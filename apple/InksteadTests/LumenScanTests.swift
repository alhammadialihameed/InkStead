// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Scan in Lumen (`LumenFlags.scan`): off by default, in `-lumen.all` like every area, and presentation only: the
/// Lumen file reaches no scan, camera, VisionKit, OCR or Keychain API.
@MainActor
final class LumenScanTests: XCTestCase {
    func testUnfinishedScanSurvivesReopeningAndSuccessfulSaveRemovesAllDraftFiles() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = StubLibraryBackend()
        let origin = ScanOrigin.library(folder: "")
        let ids: [UUID]
        do {
            let session = ScanSession(origin: origin, library: library, lumen: true, draftRoot: root)
            let photo = ScanSamples.photo(title: "Reading", lines: ["Page"], tilt: 0)
            await session.add([photo, photo], findEdges: false)
            session.setFilter(.greyscale)
            session.rotate()
            session.move(from: 0, to: 1)
            await session.flushDraft()
            ids = session.pages.map(\.id)
            XCTAssertNil(session.draftWarning)
            XCTAssertEqual(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
            for url in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
                let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                let protection = attributes[.protectionKey] as? FileProtectionType
                #if targetEnvironment(simulator)
                // The simulator's file system keeps no data protection class and may report none; a weaker class
                // than Complete still fails here.
                XCTAssertTrue(protection == nil || protection == .complete, "\(url.lastPathComponent): \(String(describing: protection))")
                #else
                XCTAssertEqual(protection, .complete)
                #endif
            }
        }
        let reopened = ScanSession(origin: origin, library: library, lumen: true, draftRoot: root)
        await reopened.begin()
        XCTAssertEqual(reopened.screen, .resume)
        reopened.continueDraft()
        XCTAssertEqual(reopened.pages.map(\.id), ids)
        XCTAssertEqual(reopened.pages.last?.turns, 3)
        XCTAssertEqual(reopened.pages.last?.filter, .greyscale)
        reopened.recognize = false
        let saved = await reopened.save()
        XCTAssertNotNil(saved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testDiscardWaitsForOutstandingEditsAndRemovesTheDraft() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let session = ScanSession(origin: .library(folder: ""), library: StubLibraryBackend(), lumen: true, draftRoot: root)
        await session.add([ScanSamples.photo(title: "Test", lines: [], tilt: 0)], findEdges: false)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.path))
        session.rotate()
        let removed = await session.discardDraft()
        XCTAssertTrue(removed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testEveryRotationReturnsTheDisplayedCropToTheSamePhotoCorners() {
        let quad = ScanQuad.whole.moving(0, to: CGPoint(x: 0.125, y: 0.25))
        XCTAssertEqual(quad.turned(1).points[1], CGPoint(x: 0.75, y: 0.125))
        for turns in 0..<4 {
            XCTAssertEqual(quad.turned(turns).turned(4 - turns), quad)
            XCTAssertTrue(quad.turned(turns).isConvex)
        }
    }

    func testTwentyPagesKeepCompressedSourcesAndBoundedThumbnails() async throws {
        let session = ScanSession(origin: .library(folder: ""), library: StubLibraryBackend(), lumen: true)
        let sample = ScanSamples.photo(title: "Page", lines: ["Test"], tilt: 0)
        await session.addCaptures(count: 20, findEdges: false) { _ in sample }
        XCTAssertEqual(session.pages.count, 20)
        let ids = session.pages.map(\.id)
        for page in session.pages {
            guard case .encoded = page.source else { return XCTFail("full raster retained") }
            let image = await ScanPreviewRenderer.shared.render(page, maxSide: 216)
            let thumb = try XCTUnwrap(image)
            XCTAssertLessThanOrEqual(max(thumb.size.width, thumb.size.height), 216)
        }
        session.screen = .review
        session.select(18)
        session.rotate()
        session.setFilter(.greyscale)
        session.filterAll()
        await session.begin()
        XCTAssertEqual(session.selected, 18)
        XCTAssertEqual(session.pages.map(\.id), ids)
        XCTAssertTrue(session.pages.allSatisfy { $0.filter == .greyscale })
        session.delete()
        session.undo()
        XCTAssertEqual(session.pages.map(\.id), ids)
        XCTAssertEqual(session.current?.turns, 3)
    }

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

    /// Review 3: the file name's left-to-right runs held between left-to-right marks in the display text, the Arabic around them as it is.
    func testTheFileNamePreviewIsolatesItsLeftToRightRuns() {
        XCTAssertEqual(LumenScanText.isolatingRuns("مسح 2026-12-11.pdf"), "مسح \u{200E}2026-12-11.pdf\u{200E}")
        XCTAssertEqual(LumenScanText.isolatingRuns("دروس/Lab 4 worksheet.pdf"), "دروس/\u{200E}Lab 4 worksheet.pdf\u{200E}")
        XCTAssertEqual(LumenScanText.isolatingRuns("مسح"), "مسح")
        // The name as the Arabic format makes it, the date already isolated: one run with the extension.
        XCTAssertEqual(LumenScanText.isolatingRuns("مسح \u{2068}2026-12-11\u{2069}.pdf"), "مسح \u{200E}2026-12-11.pdf\u{200E}")
    }
}
