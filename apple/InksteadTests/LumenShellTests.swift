// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen shell (`LumenFlags.shell`): its places, its tabs, the extra places behind their own flag, and that the
/// old shell is what shows while the flag is off.
@MainActor
final class LumenShellTests: XCTestCase {
    private var windows: [UIWindow] = []

    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows = []
        super.tearDown()
    }

    // MARK: Flag off: the old shell, as it was

    func testLumenEdgesFollowContrastAndNonColourCues() {
        for increased in [true, false] {
            for differentiate in [true, false] {
                for eink in [true, false] {
                    XCTAssertEqual(LumenControlContrast.requiresEdge(increased: increased, differentiate: differentiate, eink: eink),
                                   increased || differentiate || eink)
                }
            }
        }
    }

    func testTheShellFlagIsOffByDefault() {
        let flags = LumenFlags(defaults: UserDefaults(suiteName: "LumenShellTests")!, savedValues: [:], allOn: false, launched: [])
        XCTAssertFalse(flags.shell)
        XCTAssertTrue(flags.showsExtraPlaces, "without the Lumen shell every place shows")
    }

    func testTheOldSidebarAndTabsAreUnchanged() {
        XCTAssertEqual(LibrarySection.libraryGroup, [.recent, .pinned, .allNotes])
        XCTAssertEqual(LibrarySection.toolGroup, [.voiceNotes, .study, .tasks])
        XCTAssertFalse(LibrarySection.libraryGroup.contains(.today), "the old sidebar shows Today among the knowledge places")
        XCTAssertEqual(PhoneSectionRoute.destination(.voiceNotes).tab, .voice)
        XCTAssertEqual(PhoneSectionRoute.destination(.study).tab, .study)
        XCTAssertEqual(PhoneSectionRoute.destination(.tasks).tab, .tasks)
        XCTAssertEqual(PhoneSectionRoute.destination(.allNotes).tab, .notes)
        XCTAssertEqual(PhoneSectionRoute.destination(.allNotes).routes, [.folder("")])
        XCTAssertEqual(PhoneSectionRoute.destination(.trash).routes, [.section(.trash)])
        XCTAssertEqual(PhoneSectionRoute.destination(.today).tab, .today)
    }

    // MARK: Flags from launch arguments (Debug)

    func testAreaArgumentsTurnSingleAreasOn() {
        XCTAssertEqual(LumenFlags.argument(for: .shell), "-lumen.shell")
        XCTAssertEqual(LumenFlags.argument(for: .extraPlaces), "-lumen.extraPlaces")
        let arguments: Set = ["-lumen.shell"]
        let launched = LumenFlags.launchedAreas(has: arguments.contains)
        XCTAssertEqual(launched, [.shell])
        let flags = LumenFlags(defaults: UserDefaults(suiteName: "LumenShellTests")!, savedValues: [:], allOn: false, launched: launched)
        XCTAssertTrue(flags.shell)
        XCTAssertFalse(flags.library)
        XCTAssertFalse(flags.showsExtraPlaces, "the extra places hide under the Lumen shell")
        let both = LumenFlags(defaults: UserDefaults(suiteName: "LumenShellTests")!, savedValues: [:], allOn: false,
                              launched: LumenFlags.launchedAreas(has: ["-lumen.shell", "-lumen.extraPlaces"].contains))
        XCTAssertTrue(both.showsExtraPlaces)
        XCTAssertTrue(LumenFlags.launchedAreas(has: { _ in false }).isEmpty)
    }

    // MARK: Places

    func testTheSidebarKeepsTrashInBothLayouts() {
        XCTAssertEqual(LumenShellPlaces.topGroup, [.search, .today, .recent, .pinned, .allNotes])
        XCTAssertEqual(LumenShellPlaces.moreGroup(showsExtraPlaces: false), [.trash], "Trash stays: deleting stays undoable")
        XCTAssertFalse(LumenShellPlaces.showsTags(showsExtraPlaces: false))
        XCTAssertFalse(LumenShellPlaces.showsSavedViews(showsExtraPlaces: false))
        XCTAssertEqual(LumenShellPlaces.moreGroup(showsExtraPlaces: true), [.voiceNotes, .study, .tasks, .trash])
        XCTAssertTrue(LumenShellPlaces.showsTags(showsExtraPlaces: true))
        XCTAssertTrue(LumenShellPlaces.showsSavedViews(showsExtraPlaces: true))
    }

    func testFullAndReducedPhoneTabs() {
        XCTAssertEqual(LumenShellPlaces.phoneTabs(showsExtraPlaces: false), [.today, .notes, .search])
        XCTAssertEqual(LumenShellPlaces.phoneTabs(showsExtraPlaces: true),
                       [.today, .notes, .study, .tasks, .voice])
        for tab in LumenPhoneTab.allCases {
            XCTAssertFalse(tab.title.isEmpty, tab.rawValue)
            XCTAssertNotNil(UIImage(systemName: tab.systemImage), tab.systemImage)
        }
        XCTAssertNotNil(UIImage(systemName: LibrarySection.today.systemImage))
    }

    func testTheStartTabIsTheLastOneThatStillShows() {
        let tabs = LumenShellPlaces.phoneTabs(showsExtraPlaces: false)
        XCTAssertEqual(LumenPhoneTab.start(saved: nil, tabs: tabs), .notes)
        XCTAssertEqual(LumenPhoneTab.start(saved: "search", tabs: tabs), .search)
        XCTAssertEqual(LumenPhoneTab.start(saved: "study", tabs: tabs), .notes, "a hidden tab is not opened")
        XCTAssertEqual(LumenPhoneTab.start(saved: "settings", tabs: tabs), .notes, "Settings is no tab")
        XCTAssertFalse(LumenPhoneTab.lastKey.hasPrefix("test."))
    }

    func testAPlaceAskedForAlwaysOpensSomewhere() {
        func dest(_ section: LibrarySection, _ extra: Bool) -> (LumenPhoneTab, [LibraryRoute]) {
            let place = LumenShellPlaces.phoneDestination(section, showsExtraPlaces: extra)
            return (place.tab, place.routes)
        }
        XCTAssertEqual(dest(.today, false).0, .today)
        XCTAssertEqual(dest(.search, false).0, .search)
        XCTAssertEqual(dest(.search, true).0, .notes)
        XCTAssertEqual(dest(.search, true).1, [.section(.search)])
        XCTAssertEqual(dest(.allNotes, false).0, .notes)
        XCTAssertEqual(dest(.allNotes, false).1, [.folder("")])
        XCTAssertEqual(dest(.trash, false).1, [.section(.trash)])
        // Hidden places open on the Notes stack; with the extra places on, in their own tab.
        XCTAssertEqual(dest(.voiceNotes, false).0, .notes)
        XCTAssertEqual(dest(.voiceNotes, false).1, [.section(.voiceNotes)])
        XCTAssertEqual(dest(.voiceNotes, true).0, .voice)
        XCTAssertEqual(dest(.tasks, false).1, [.section(.tasks)])
        XCTAssertEqual(dest(.tasks, true).0, .tasks)
        XCTAssertEqual(dest(.study, true).0, .study)
    }

    func testTheShellStringsAreTranslated() throws {
        for language in ["nl", "ar"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for english in ["Today", "Notes", "Search", "Study", "Tasks", "Voice"] {
                let translated = bundle.localizedString(forKey: english, value: nil, table: LumenShellStrings.table)
                XCTAssertNotEqual(translated, english, "\(language): \(english)")
            }
        }
    }

    // MARK: The Lumen views build with the flag on

    func testTheLumenPhoneShellBuilds() throws {
        let window = try host(LumenPhoneRootView(showsExtraPlaces: false))
        XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
    }

    func testTheLumenPhoneShellBuildsWithTheExtraPlaces() throws {
        let window = try host(LumenPhoneRootView(showsExtraPlaces: true))
        XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
    }

    func testSidebarRowStacksAndCapsIconAtAccessibilitySizes() {
        XCTAssertFalse(LumenSidebarLayout.stacksHeader(.large))
        XCTAssertFalse(LumenSidebarLayout.stacksHeader(.xxxLarge))
        XCTAssertTrue(LumenSidebarLayout.stacksHeader(.accessibility1))
        XCTAssertTrue(LumenSidebarLayout.stacksHeader(.accessibility5))
        XCTAssertEqual(LumenSidebarLayout.iconWidth(scaled: 22, typeSize: .large), 22)
        XCTAssertEqual(LumenSidebarLayout.iconWidth(scaled: 68, typeSize: .accessibility5), LumenSidebarLayout.maxIconWidth)
    }

    func testTheLumenSidebarBuilds() throws {
        let store = LibraryStore()
        for extra in [false, true] {
            let window = try host(NavigationSplitView {
                LumenSidebar(selection: .section(.today), showsExtraPlaces: extra, onSelect: { _ in }, onSettings: {})
            } detail: {
                TodayView()
            }.environment(store))
            XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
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
