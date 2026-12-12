// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen Search place (`LumenFlags.search`): off by default with the classic place as it was, and with the flag on
/// the page builds, the results arrive one stagger token apart (six at most), the query's words are marked in titles, and its
/// strings are translated.
@MainActor
final class LumenSearchTests: XCTestCase {
    private var windows: [UIWindow] = []

    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows = []
        super.tearDown()
    }

    private func flags(_ launched: Set<LumenArea> = []) -> LumenFlags {
        LumenFlags(defaults: UserDefaults(suiteName: "LumenSearchTests")!, savedValues: [:], allOn: false, launched: launched)
    }

    // MARK: Flag off: the classic place, as it was

    func testTheSearchFlagIsOffByDefault() {
        XCTAssertFalse(flags().search)
        XCTAssertFalse(SearchScreen.showsLumen(flags()))
        XCTAssertFalse(SearchScreen.showsLumen(flags([.shell, .library])), "other areas leave Search classic")
        XCTAssertTrue(SearchScreen.showsLumen(flags([.search])))
        XCTAssertEqual(LumenArea.search.key, LumenFlagKey.search)
    }

    func testTheClassicPlaceIsUnchanged() throws {
        // The classic place's choices, as before the Lumen place.
        XCTAssertEqual(SearchSourceTab.allCases, [.all, .handwriting, .audio, .pdf, .typed, .scans])
        XCTAssertEqual(SearchKindFilter.classicKinds, [.all, .note, .notebook, .file])
        XCTAssertEqual(SearchKindFilter.notebook.apply(to: "carnot"), "carnot kind:notebook")
        let store = LibraryStore()
        let window = try host(NavigationStack { SearchScreen(lumenOverride: false) }.environment(store))
        XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
    }

    // MARK: Flag on: the Lumen place

    func testFileKindsMatchTitlesScansAndEmbeddedAudioWithoutChangingSource() {
        func hit(_ path: String, _ source: InkHitSource) -> InkSourceHit {
            InkSourceHit(path: path, title: path, kind: path.hasSuffix(".ink") ? .notebook : .file,
                         source: source, snippet: "", line: 0, boxes: [], likely: false)
        }
        let hits = [hit("A.PDF", .title), hit("B.pdf", .scan), hit("C.ink", .transcript),
                    hit("D.m4a", .title), hit("E.epub", .title), hit("C.ink", .handwriting)]
        let titles = [hit("C.ink", .title), hit("Silent.ink", .title)]
        let audio = SearchFilterSet(kind: .recording)
        XCTAssertEqual(audio.filterHits(titles, query: "", entriesByPath: [:], folderColors: [:],
                                        recordings: ["C.ink"]).map(\.path), ["C.ink"])
        for (kind, expected) in [(SearchKindFilter.pdf, ["A.PDF", "B.pdf"]), (.recording, ["C.ink", "D.m4a"])] {
            let filters = SearchFilterSet(kind: kind)
            XCTAssertEqual(filters.filterHits(hits, query: "", entriesByPath: [:], folderColors: [:]).map(\.path), expected)
            XCTAssertEqual(SavedSearchQuery.coreQuery(query: "light", kind: kind, folder: nil, tag: nil), "light")
            XCTAssertEqual(SavedSearchQuery.kindFilter(for: SavedSearchQuery.kindValue(for: kind)), kind)
        }
    }

    func testTheLumenPlaceBuildsOnBothWidths() throws {
        let store = LibraryStore()
        for sizeClass in [UserInterfaceSizeClass.regular, .compact] {
            let window = try host(NavigationStack { SearchScreen(lumenOverride: true) }
                .environment(\.horizontalSizeClass, sizeClass)
                .environment(store))
            XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
        }
    }

    func testTheLumenPlaceBuildsInRightToLeftAndDark() throws {
        let store = LibraryStore()
        let window = try host(NavigationStack { SearchScreen(lumenOverride: true) }
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.colorScheme, .dark)
            .environment(store))
        XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
    }

    // MARK: Motion

    func testResultsArriveOneStaggerApartAndOnlyTheFirstSixStagger() {
        XCTAssertEqual(Tokens.Motion.stagger, 0.04, accuracy: 0.0001, "the design tokens' stagger")
        XCTAssertEqual(LumenSearchMotion.delay(0, .full), 0)
        XCTAssertEqual(LumenSearchMotion.delay(1, .full), Tokens.Motion.stagger, accuracy: 0.0001)
        XCTAssertEqual(LumenSearchMotion.delay(5, .full), 5 * Tokens.Motion.stagger, accuracy: 0.0001)
        XCTAssertEqual(LumenSearchMotion.delay(9, .full), 5 * Tokens.Motion.stagger, accuracy: 0.0001, "the rest arrive with the sixth")
    }

    func testReduceMotionFadesTogetherAndEInkShowsAtOnce() {
        XCTAssertEqual(LumenSearchMotion.delay(4, .reduced), 0, "Reduce Motion: no stagger")
        XCTAssertNotNil(LumenMotion.animation(LumenMotion.reveal, .reduced), "Reduce Motion: the 160 ms fade")
        XCTAssertEqual(LumenSearchMotion.delay(4, .off), 0)
        XCTAssertNil(LumenMotion.animation(LumenMotion.reveal, .off), "e-ink: no motion")
    }

    // MARK: Marked words

    func testTheQueryWordsAreMarkedInTitlesIgnoringCaseAndAccents() {
        let parts = LumenSearchHighlight.parts("The Pendulum and the pendule", query: "pendul")
        XCTAssertEqual(parts.filter(\.isMatch).map(\.text), ["Pendul", "pendul"])
        XCTAssertEqual(parts.map(\.text).joined(), "The Pendulum and the pendule")
        XCTAssertEqual(LumenSearchHighlight.parts("Café notes", query: "cafe").first, SnippetText.Part(text: "Café", isMatch: true))
    }

    func testOperatorsAreNotMarked() {
        XCTAssertEqual(LumenSearchHighlight.words(in: "\"carnot cycle\" -draft in:handwriting tag:physics OR therm*"),
                       ["carnot", "cycle", "therm"])
        XCTAssertEqual(LumenSearchHighlight.parts("Draft", query: "-draft"), [SnippetText.Part(text: "Draft", isMatch: false)])
        XCTAssertTrue(LumenSearchHighlight.parts("", query: "x").isEmpty)
    }

    func testOverlappingWordsMakeOneMark() {
        let parts = LumenSearchHighlight.parts("pendulum", query: "pen pendulum")
        XCTAssertEqual(parts, [SnippetText.Part(text: "pendulum", isMatch: true)])
    }

    // MARK: Empty art and strings

    func testTheEmptyArtIsTwoStrokes() {
        let loop = LumenInkStroke(points: LumenSearchEmptyArt.loop, scale: 0.8).path(in: .zero)
        let handle = LumenInkStroke(points: LumenSearchEmptyArt.handle, scale: 0.8).path(in: .zero)
        XCTAssertFalse(loop.isEmpty)
        XCTAssertFalse(handle.isEmpty)
        XCTAssertLessThanOrEqual(loop.boundingRect.maxX, 96 + 1, "inside the 96 pt box")
    }

    func testTheLumenSearchStringsAreTranslated() throws {
        for language in ["nl", "ar"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for english in ["Clear filter", "Found in", "Show only"] {
                let translated = bundle.localizedString(forKey: english, value: nil, table: LumenSearchStrings.table)
                XCTAssertNotEqual(translated, english, "\(language): \(english)")
            }
        }
    }

    private func host(_ view: some View) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view.inkThemed())
        window.makeKeyAndVisible()
        windows.append(window)
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        return window
    }
}
