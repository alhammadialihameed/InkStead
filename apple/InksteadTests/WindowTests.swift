// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// A second Inkstead window (M9): each window keeps its own tabs, and edits
/// in one window show in the others.
@MainActor
final class WindowTests: XCTestCase {
    private func open(_ model: WorkspaceModel, _ paths: [String]) {
        for path in paths { model.open(.note(path: path, line: nil), path: path) }
    }

    private func restored(_ backend: WorkspaceBackend, window: String) -> WorkspaceModel {
        let model = WorkspaceModel(window: window)
        model.restore(from: backend) { .note(path: $0, line: nil) }
        return model
    }

    func testEachWindowKeepsItsOwnTabs() {
        let backend = StubLibraryBackend()
        let main = WorkspaceModel(backend: backend)
        open(main, ["a.md", "b.md"])
        let side = WorkspaceModel(backend: backend, window: "w-2")
        open(side, ["c.md"])

        XCTAssertEqual(restored(backend, window: WorkspaceState.mainWindow).tabs.map(\.path), ["a.md", "b.md"])
        XCTAssertEqual(restored(backend, window: "w-2").tabs.map(\.path), ["c.md"])
        // The main window's tabs are the plain workspace, as before windows.
        XCTAssertEqual(backend.workspace().tabs.map(\.path), ["a.md", "b.md"])
        XCTAssertEqual(backend.workspaceWindows(), ["w-2"])
    }

    func testClosingAWindowForgetsItsTabs() {
        let backend = StubLibraryBackend()
        let side = WorkspaceModel(backend: backend, window: "w-2")
        open(side, ["c.md"])
        backend.closeWorkspaceWindow("w-2")
        XCTAssertTrue(backend.workspaceWindows().isEmpty)
        XCTAssertTrue(restored(backend, window: "w-2").tabs.isEmpty)
    }

    func testMovingATabToAnotherWindow() {
        let backend = StubLibraryBackend()
        let main = WorkspaceModel(backend: backend)
        open(main, ["a.md", "b.md"])
        // What "Open in New Window" does once the new window is asked for.
        XCTAssertTrue(main.close(main.tabs[1].id))
        let side = WorkspaceModel(backend: backend, window: "w-2")
        open(side, ["b.md"])
        XCTAssertEqual(restored(backend, window: "").tabs.map(\.path), ["a.md"])
        XCTAssertEqual(restored(backend, window: "w-2").tabs.map(\.path), ["b.md"])
    }

    func testRequestsSurviveTheSession() {
        let request = InksteadWindows.Request(window: "w-9", path: "Work/Plan.md", page: "p-2", from: "")
        XCTAssertEqual(InksteadWindows.Request(userInfo: request.userInfo), request)
        let plain = InksteadWindows.Request(window: "w-9", path: "Plan.md")
        XCTAssertEqual(InksteadWindows.Request(userInfo: plain.userInfo), plain)
        XCTAssertNil(InksteadWindows.Request(userInfo: ["window": "w-9"]))
        XCTAssertNil(InksteadWindows.Request(userInfo: nil))
        XCTAssertEqual(InksteadWindows.coreID("main"), WorkspaceState.mainWindow)
        XCTAssertEqual(InksteadWindows.coreID("w-9"), "w-9")
    }

    func testTheActivityCarriesTheRequest() {
        let request = InksteadWindows.Request(window: "w-3", path: "Sketches.ink", from: "w-1")
        let activity = InksteadWindows.activity(for: request)
        XCTAssertEqual(activity.activityType, InksteadWindows.activityType)
        XCTAssertEqual(InksteadWindows.Request(userInfo: activity.userInfo), request)
        XCTAssertEqual(activity.title, "Sketches")
    }

    // MARK: Edits between windows

    private func applied(_ old: String, _ new: String) -> String {
        guard let edit = WindowSync.edit(from: old, to: new) else { return old }
        return RemoteEdits.apply([edit], to: old, selection: NSRange(location: 0, length: 0)).text
    }

    func testTheEditBetweenTwoTexts() {
        XCTAssertNil(WindowSync.edit(from: "same", to: "same"))
        XCTAssertEqual(WindowSync.edit(from: "Hello world", to: "Hello brave world"), RemoteTextEdit(start: 6, length: 0, text: "brave "))
        XCTAssertEqual(WindowSync.edit(from: "abc", to: "ac"), RemoteTextEdit(start: 1, length: 1, text: ""))
        for (old, new) in [("", "x"), ("x", ""), ("aaa", "aaaa"), ("😀a", "😃a"), ("a😀", "a😀😀"), ("# Plan\n\nOne", "# Plans\n\nOne two")] {
            XCTAssertEqual(applied(old, new), new, "\(old) → \(new)")
        }
    }

    func testTheCursorStaysOnItsWordsWhenAnotherWindowTypes() {
        let old = "One\nTwo\nThree"
        let cursor = NSRange(location: (old as NSString).range(of: "Three").location, length: 0)
        let edit = WindowSync.edit(from: old, to: "Zero\nOne\nTwo\nThree")!
        let result = RemoteEdits.apply([edit], to: old, selection: cursor)
        XCTAssertEqual((result.text as NSString).substring(from: result.selection.location), "Three")
    }

    func testAnotherWindowsChangeReachesOnlyTheOthers() {
        let mine = NSObject()
        let theirs = NSObject()
        var seen: [String] = []
        let token = WindowSync.observe(WindowSync.noteChanged, for: mine) { info in
            seen.append(info[WindowSync.pathKey] ?? "")
        }
        defer { NotificationCenter.default.removeObserver(token) }
        WindowSync.post(WindowSync.noteChanged, from: mine, [WindowSync.pathKey: "a.md"])
        WindowSync.post(WindowSync.noteChanged, from: theirs, [WindowSync.pathKey: "b.md"])
        XCTAssertEqual(seen, ["b.md"])
    }

    func testTwoStoresOfOneLibraryReloadTogether() {
        let backend = StubLibraryBackend()
        let first = LibraryStore(backend: backend)
        let second = LibraryStore(backend: backend)
        first.load()
        second.load()
        let before = second.revision
        first.changed()
        XCTAssertGreaterThan(second.revision, before)
        // A store of another library does not follow.
        let other = LibraryStore(backend: StubLibraryBackend())
        other.load()
        let otherBefore = other.revision
        first.changed()
        XCTAssertEqual(other.revision, otherBefore)
    }
}
