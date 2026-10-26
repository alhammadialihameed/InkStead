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

    func testSearchResultsAreGroupedByItem() {
        let hits = [
            SearchResult(path: "A.md", title: "A", kind: .note, snippet: "one", line: 1),
            SearchResult(path: "B.md", title: "B", kind: .note, snippet: "two", line: 0),
            SearchResult(path: "A.md", title: "A", kind: .note, snippet: "three", line: 5),
        ]
        let groups = SearchGroup.group(hits)
        XCTAssertEqual(groups.map(\.path), ["A.md", "B.md"])
        XCTAssertEqual(groups[0].hits.map(\.line), [1, 5])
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
