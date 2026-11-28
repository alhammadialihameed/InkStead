// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The small models behind the library, search and settings screens.
final class LibraryUITypesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        suiteName = "inkstead-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    @MainActor
    func testLibraryPaths() {
        XCTAssertEqual(LibraryPath.parent("A/B/C.md"), "A/B")
        XCTAssertEqual(LibraryPath.parent("C.md"), "")
        XCTAssertEqual(LibraryPath.lastComponent("A/B/C.md"), "C.md")
        XCTAssertEqual(LibraryPath.stem("A/B/C.md"), "C")
        XCTAssertEqual(LibraryPath.stem(".hidden"), ".hidden")
        XCTAssertEqual(LibraryPath.join("", "A"), "A")
        XCTAssertEqual(LibraryPath.ancestors("A/B"), ["", "A", "A/B"])
        XCTAssertTrue(LibraryPath.isInside("A/B", folder: "A"))
        XCTAssertFalse(LibraryPath.isInside("AB", folder: "A"))
        XCTAssertEqual(MarkdownEditorView.normalize("A/B/../C/./D.md"), "A/C/D.md")
    }

    func testTagTree() {
        let tree = TagNode.tree([
            TagInfo(tag: "course/biology", count: 2),
            TagInfo(tag: "course/physics", count: 1),
            TagInfo(tag: "todo", count: 4),
        ])
        XCTAssertEqual(tree.map(\.tag), ["course", "todo"])
        XCTAssertEqual(tree[0].count, 3, "a parent without notes counts its children")
        XCTAssertEqual(tree[0].children?.map(\.name), ["biology", "physics"])
        XCTAssertNil(tree[1].children)
    }

    func testFolderViewOptionsAreKeptPerFolder() {
        var options = FolderViewOptions()
        options.layout = .list
        options.sort = SortSpec(key: .modified, ascending: false, foldersFirst: false)
        options.save(for: "School", defaults: defaults)

        XCTAssertEqual(FolderViewOptions.load(for: "School", defaults: defaults), options)
        XCTAssertEqual(FolderViewOptions.load(for: "Work", defaults: defaults), FolderViewOptions())
    }

    func testAppSettingsPersistThemeAndLanguage() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.theme, .system)
        XCTAssertEqual(settings.language, .system)
        XCTAssertNil(settings.localeOverride)

        settings.setTheme(.dark)
        settings.setLanguage(.ar)
        XCTAssertEqual(settings.layoutDirectionOverride, .rightToLeft)
        XCTAssertEqual(settings.localeOverride?.language.languageCode?.identifier, "ar")
        XCTAssertEqual(defaults.stringArray(forKey: "AppleLanguages"), ["ar"])

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.theme, .dark)
        XCTAssertEqual(reloaded.language, .ar)

        reloaded.setLanguage(.system)
        XCTAssertNil(defaults.persistentDomain(forName: suiteName)?["AppleLanguages"])
        reloaded.setLanguage(.nl)
        XCTAssertEqual(reloaded.layoutDirectionOverride, .leftToRight)
    }

    /// L10n asks for the strings bundle on every string: it is made once per language, and again after a change.
    func testTheStringsBundleIsMadeOncePerLanguage() {
        let cache = StringsBundleCache()
        var made: [AppLanguage] = []
        let make = { (language: AppLanguage) -> Bundle in
            made.append(language)
            return AppSettings.stringsBundle(code: language.resolvedCode)
        }
        let first = cache.bundle(for: .nl, make: make)
        XCTAssertTrue(cache.bundle(for: .nl, make: make) === first, "a new bundle for the same language")
        XCTAssertEqual(made, [.nl])
        _ = cache.bundle(for: .ar, make: make)
        _ = cache.bundle(for: .ar, make: make)
        XCTAssertEqual(made, [.nl, .ar], "made again only after the language changed")

        let settings = AppSettings(defaults: defaults)
        settings.setLanguage(.nl)
        let dutch = settings.stringsBundle
        XCTAssertTrue(settings.stringsBundle === dutch)
        XCTAssertTrue(dutch.bundlePath.hasSuffix("nl.lproj"), dutch.bundlePath)
        settings.setLanguage(.ar)
        XCTAssertTrue(settings.stringsBundle.bundlePath.hasSuffix("ar.lproj"), "the old language's bundle after a change")
        settings.setLanguage(.system)
    }

    /// Strings are read from any thread: many readers at once get the one bundle.
    func testTheStringsBundleCacheIsSafeAcrossThreads() {
        let cache = StringsBundleCache()
        let first = cache.bundle(for: .en) { AppSettings.stringsBundle(code: $0.resolvedCode) }
        DispatchQueue.concurrentPerform(iterations: 200) { i in
            let language: AppLanguage = i % 2 == 0 ? .en : .nl
            let bundle = cache.bundle(for: language) { AppSettings.stringsBundle(code: $0.resolvedCode) }
            XCTAssertTrue(bundle.bundlePath.hasSuffix("\(language.rawValue).lproj"), bundle.bundlePath)
        }
        XCTAssertTrue(cache.bundle(for: .en) { AppSettings.stringsBundle(code: $0.resolvedCode) }.bundlePath == first.bundlePath)
    }

    func testRecentSearches() {
        var list: [String] = []
        for query in ["cells", "plants", "cells", "  "] {
            list = RecentSearches.add(query, to: list)
        }
        XCTAssertEqual(list, ["cells", "plants"])
        for n in 0..<30 { list = RecentSearches.add("q\(n)", to: list) }
        XCTAssertEqual(list.count, RecentSearches.limit)
        XCTAssertEqual(list.first, "q29")

        RecentSearches.save(list, defaults)
        XCTAssertEqual(RecentSearches.load(defaults), list)
    }

    func testKindFilterAddsToTheQuery() {
        XCTAssertEqual(SearchKindFilter.all.apply(to: " cells "), "cells")
        XCTAssertEqual(SearchKindFilter.note.apply(to: "cells"), "cells kind:note")
        XCTAssertEqual(SearchKindFilter.file.apply(to: ""), "")
    }

    private func sourceHit(
        _ path: String, _ source: InkHitSource, line: Int = 0, page: Int? = nil, atMs: Int64? = nil
    ) -> InkSourceHit {
        InkSourceHit(
            path: path, title: path, kind: path.hasSuffix(".md") ? .note : .notebook, source: source,
            snippet: "a \u{2}word\u{3}", line: line, page: page, pageID: nil, target: nil, atMs: atMs,
            endMs: nil, speaker: nil, boxes: [], likely: false
        )
    }

    func testSearchResultsAreGroupedByItem() {
        let hits = [
            sourceHit("A.md", .text, line: 1),
            sourceHit("B.ink", .handwriting, page: 2),
            sourceHit("A.md", .text, line: 5),
        ]
        let groups = SearchGroup.group(hits)
        XCTAssertEqual(groups.map(\.path), ["A.md", "B.ink"])
        XCTAssertEqual(groups[0].hits.map(\.line), [1, 5])
    }

    func testSourceTabsCountTheirHits() {
        let hits = [
            sourceHit("A.md", .text),
            sourceHit("A.md", .title),
            sourceHit("B.ink", .handwriting),
            sourceHit("B.ink", .transcript),
            sourceHit("C.pdf", .pdf),
            sourceHit("C.pdf", .scan),
        ]
        XCTAssertEqual(SearchSourceTab.all.count(in: hits), 6)
        XCTAssertEqual(SearchSourceTab.typed.count(in: hits), 2)
        XCTAssertEqual(SearchSourceTab.handwriting.count(in: hits), 1)
        XCTAssertEqual(SearchSourceTab.audio.count(in: hits), 1)
        XCTAssertEqual(SearchSourceTab.pdf.count(in: hits), 1)
        XCTAssertEqual(SearchSourceTab.scans.count(in: hits), 1)
    }

    func testHitLabelsSayWhereTheHitIs() {
        // Compared with the app's own strings, so the test passes in every app language.
        XCTAssertEqual(SearchHitLabel.text(sourceHit("B.ink", .handwriting, page: 2)), SearchL10n.format("Handwriting, p. %lld", Int64(3)))
        XCTAssertEqual(SearchHitLabel.text(sourceHit("C.pdf", .pdf, page: 112)), SearchL10n.format("PDF, p. %lld", Int64(113)))
        XCTAssertEqual(SearchHitLabel.text(sourceHit("D.jpg", .scan)), SearchL10n.tr("Scan, photo"))
        XCTAssertEqual(SearchHitLabel.text(sourceHit("B.ink", .transcript, atMs: 1_004_600)), SearchL10n.format("Audio, %@", AudioTime.clock(1_004_600)))
        XCTAssertEqual(SearchHitLabel.text(sourceHit("A.md", .text, line: 13)), SearchL10n.format("Text, line %lld", Int64(14)))
    }

    func testStubSearchFindsNamesAndText() throws {
        let backend = StubLibraryBackend()
        let note = try backend.createNote(in: "", title: "Damping")
        let results = try backend.searchAll("damping", limit: 10)
        XCTAssertEqual(results.pendingPages, 0)
        XCTAssertTrue(results.hits.contains { $0.path == note.path })
        XCTAssertTrue(results.hits.allSatisfy { $0.source == .text || $0.source == .title })
    }

    @MainActor
    func testWordCountSkipsFrontMatter() {
        XCTAssertEqual(NoteInfoPanel.wordCount("---\ntitle: A long title\n---\nTwo words"), 2)
        XCTAssertEqual(NoteInfoPanel.wordCount(""), 0)
    }

    @MainActor
    func testNavigatorJumpsToAFolderInsideItsRoot() {
        let navigator = LibraryNavigator(rootFolder: "School")
        navigator.goToFolder("School/Labs/Optics")
        XCTAssertEqual(navigator.stack, [.folder("School/Labs"), .folder("School/Labs/Optics")])

        var elsewhere: String?
        navigator.showElsewhere = { elsewhere = $0 }
        navigator.goToFolder("Work")
        XCTAssertEqual(elsewhere, "Work")
        XCTAssertTrue(navigator.stack.isEmpty)
    }

    func testIndexStateFraction() {
        XCTAssertEqual(IndexState(indexed: 5, total: 10, ready: false).fraction, 0.5)
        XCTAssertEqual(IndexState(indexed: 0, total: 0, ready: true).fraction, 1)
        XCTAssertEqual(IndexState.empty.fraction, 0)
    }
}
