// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen library: behind its own flag (so the library stays as it was), its kind chips show only
/// the kinds that are there, a tile carries one badge from the item's live state, Recent groups by day, the pieces
/// build, and its own strings are in English, Dutch and Arabic.
@MainActor
final class LumenLibraryTests: XCTestCase {
    private let suiteName = "LumenLibraryTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func entry(_ path: String, _ kind: EntryKind, pinned: Bool = false, encrypted: Bool = false,
                       locked: Bool = false) -> LibraryEntry {
        var entry = LibraryEntry(path: path, name: path, kind: kind, parent: "", modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
        entry.pinned = pinned
        entry.encrypted = encrypted
        entry.locked = locked
        return entry
    }

    func testFolderCaptionHasContrastAgainstEveryStoredTint() {
        var environment = EnvironmentValues()
        for scheme in [ColorScheme.light, .dark] {
            environment.colorScheme = scheme
            for color in FolderColor.allCases {
                let tint = LumenFolderTile.captionTint(color.color.resolve(in: environment))
                let luminance = 0.2126 * tint.linearRed + 0.7152 * tint.linearGreen + 0.0722 * tint.linearBlue
                XCTAssertGreaterThanOrEqual(1.05 / (luminance + 0.05), 4.5, "\(color) in \(scheme)")
            }
        }
    }

    func testPreviewCannotFollowAReusedTileOrAnOldLibrary() throws {
        let store = LibraryStore(backend: StubLibraryBackend())
        let other = LibraryStore(backend: StubLibraryBackend())
        var note = entry("One.md", .note)
        let source = try XCTUnwrap(LibraryPreviewSource(note, in: store))
        XCTAssertNotEqual(source, LibraryPreviewSource(entry("Two.md", .note), in: store))
        XCTAssertNotEqual(source, LibraryPreviewSource(note, in: other))
        note.modifiedMs += 1
        XCTAssertNotEqual(source, LibraryPreviewSource(note, in: store))
        XCTAssertNil(LibraryPreviewSource(entry("One.md", .note, encrypted: true), in: store))
        XCTAssertNil(LibraryPreviewSource(entry("Book.ink", .notebook, locked: true), in: store))
    }

    func testSavedWelcomePageKeepsPositionedLinesAndNestedRuns() {
        let svg = """
        <svg><text x="20" y="40" font-size="16"><tspan x="20" dy="0">One &amp; <tspan font-weight="bold">two</tspan></tspan><tspan x="250" dy="21" direction="rtl">مرحبا</tspan></text></svg>
        """
        let lines = SamplePageArt.texts(in: svg)
        XCTAssertEqual(lines.map(\.text), ["One & two", "مرحبا"])
        XCTAssertEqual(lines.map(\.x), [20, 250])
        XCTAssertEqual(lines.map(\.y), [40, 61])
        XCTAssertEqual(lines.map(\.rightToLeft), [false, true])
    }

    func testWelcomePageUsesTheDirectionOfEachLineAtThumbnailScale() throws {
        let svg = #"<text x="525.25" y="95" direction="rtl">أهلاً بك في Inkstead</text><text x="70" y="145">Welcome</text>"#
        let lines = SamplePageArt.texts(in: svg)
        XCTAssertEqual(lines.count, 2)
        let arabic = try XCTUnwrap(lines.first)
        let english = try XCTUnwrap(lines.last)
        for scale: CGFloat in [0.25, 0.5, 1] {
            let width = 300 * scale
            XCTAssertEqual(arabic.left(scale: scale, width: width) + width, 525.25 * scale)
            XCTAssertEqual(english.left(scale: scale, width: width), 70 * scale)
        }
    }

    func testShelfHidesProtectedDescendantsEvenForStaleRecents() {
        var info = EncryptionInfo()
        info.encryptedFolders = ["School/Private"]
        info.encryptedNotes = ["Draft.md"]
        info.lockedNotebooks = ["Journal.ink"]
        let privacy = LumenLibraryPrivacy(info)
        XCTAssertFalse(privacy.allows(entry("School/Private", .folder)))
        XCTAssertFalse(privacy.allows(entry("School/Private/Plan.md", .note)))
        XCTAssertTrue(privacy.allows(entry("School/Private readings", .folder)))
        XCTAssertFalse(privacy.showsCount(in: "School"))
        XCTAssertFalse(privacy.allows(entry("Draft.md", .note)))
        XCTAssertFalse(privacy.allows(entry("Journal.ink", .notebook)))
        info.isUnlocked = true
        XCTAssertTrue(LumenLibraryPrivacy(info).allows(entry("Draft.md", .note)))
        XCTAssertFalse(LumenLibraryPrivacy(info).allows(entry("Journal.ink", .notebook)))
    }

    func testLibraryUsesLumenByDefault() {
        XCTAssertTrue(LumenFlags.shared.library)
    }

    func testTheChipsOfferOnlyTheKindsThatAreThere() {
        let items = [entry("a.inkj", .notebook), entry("b.md", .note), entry("c.pdf", .file), entry("Folder", .folder)]
        XCTAssertEqual(LumenKind.chips(for: items), [.all, .notebooks, .notes, .pdfs])
        XCTAssertEqual(LumenKind.chips(for: []), [.all])
        XCTAssertEqual(LumenKind.of(entry("book.EPUB", .file)), .books)
        XCTAssertEqual(LumenKind.of(entry("photo.png", .file)), .files)
        XCTAssertNil(LumenKind.of(entry("Folder", .folder)))
        XCTAssertTrue(LumenKind.notes.matches(entry("Folder", .folder)), "folders stay under every chip")
        XCTAssertFalse(LumenKind.notes.matches(entry("a.inkj", .notebook)))
        XCTAssertTrue(LumenKind.all.matches(entry("a.inkj", .notebook)))
    }

    func testATileCarriesOneBadgeFromTheLiveState() {
        XCTAssertEqual(LumenTileBadge.of(entry("a", .notebook, pinned: true, locked: true), isSample: true), .pinned)
        XCTAssertEqual(LumenTileBadge.of(entry("a", .notebook), isSample: true), .sample)
        XCTAssertEqual(LumenTileBadge.of(entry("a", .notebook, encrypted: true, locked: true), isSample: false), .locked)
        XCTAssertEqual(LumenTileBadge.of(entry("a", .note, encrypted: true), isSample: false), .encrypted)
        XCTAssertNil(LumenTileBadge.of(entry("a", .folder, encrypted: true), isSample: false), "a folder's lock is on its own art")
        XCTAssertNil(LumenTileBadge.of(entry("a", .notebook), isSample: false))
    }

    func testRecentGroupsByDayNewestFirst() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 12)))
        func ago(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: now)! }
        XCTAssertEqual(LumenRecentGroup.of(now, now: now, calendar: calendar), .today)
        XCTAssertEqual(LumenRecentGroup.of(ago(1), now: now, calendar: calendar), .yesterday)
        XCTAssertEqual(LumenRecentGroup.of(ago(4), now: now, calendar: calendar), .thisWeek)
        XCTAssertEqual(LumenRecentGroup.of(ago(30), now: now, calendar: calendar), .earlier)

        let dates = ["a": now, "b": ago(30), "c": now, "d": ago(1)]
        let entries = ["a", "b", "c", "d"].map { entry($0, .note) }
        let groups = LumenRecentGroup.grouped(entries, now: now) { dates[$0.path]! }
        XCTAssertEqual(groups.map(\.0), [.today, .yesterday, .earlier], "no empty group")
        XCTAssertEqual(groups.first?.1.map(\.path), ["a", "c"], "each group keeps the order it came in")
    }

    func testATemplatesTokensAreLeftOutOfTheTilePreview() {
        let lines = ["Week of {{date:MMM D}}", "Wins", "{{cursor}}", "{{title}} notes", "- ", "Next"]
        XCTAssertEqual(LumenPreview.withoutTemplateTokens(lines, count: 3), ["Week of", "Wins", "notes"])
        XCTAssertEqual(LumenPreview.withoutTemplateTokens(["Plain", "lines"], count: 3), ["Plain", "lines"])
        XCTAssertEqual(LumenPreview.withoutTemplateTokens(["{{a}}", "{{b}}"], count: 3), [])
    }

    func testTheLumenPiecesBuild() {
        let notebook = entry("Lecture.inkj", .notebook, pinned: true)
        let views: [AnyView] = [
            AnyView(LumenEntryTile(entry: notebook).frame(width: 130)),
            AnyView(LumenEntryRow(entry: notebook)),
            AnyView(LumenRecentTile(entry: notebook).environment(LibraryStore())),
            AnyView(LumenSectionHeading(title: Text(verbatim: "Recent"), count: 3)),
            AnyView(LumenPlaceHeading(title: Text(verbatim: "All notes"), line: Text(verbatim: "3 items"))),
            AnyView(LumenReadyCard(message: "It lives in On My iPad › Inkstead.", onHide: {}).environment(LibraryStore())),
            AnyView(LumenPlaceIcon(systemImage: "pin", fill: LumenPlaceIcon.fill(for: .pinned))),
        ]
        for (index, view) in views.enumerated() {
            for sizeClass in [UserInterfaceSizeClass.compact, .regular] {
                let host = UIHostingController(rootView: view.environment(\.horizontalSizeClass, sizeClass).inkThemed())
                host.view.frame = CGRect(x: 0, y: 0, width: 400, height: 600)
                host.view.layoutIfNeeded()
                XCTAssertGreaterThan(host.sizeThatFits(in: CGSize(width: 400, height: CGFloat.infinity)).height, 0, "view \(index)")
            }
        }
    }

    func testTheOwnStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Library/LumenLibrary.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
        for key in ["All", "Notebooks", "Notes", "PDFs", "Books", "Other files", "Sample", "Locked", "%lld folders"] {
            XCTAssertNotNil(strings[key], "\(key) is in the table")
        }
    }
}
