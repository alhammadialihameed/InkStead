// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// ORG-20: the actions reach the open library; the core's tests cover its rules.
final class AssistantTests: XCTestCase {
    func testDueDatesAreDays() {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 12
        parts.day = 1
        parts.hour = 9
        let date = Calendar(identifier: .gregorian).date(from: parts)
        XCTAssertEqual(AssistantLibrary.day(date), "2026-12-01")
        XCTAssertNil(AssistantLibrary.day(nil))
    }

    func testAddingToANoteWhileLocked() throws {
        let library = StubLibraryBackend.shared
        let path = try library.assistantNewNote(text: "First.", lock: .open)
        XCTAssertThrowsError(try library.assistantAddToNote(path, text: "x", appLocked: true, capturesWhileLocked: false))
        try library.assistantAddToNote(path, text: "Second.", appLocked: false, capturesWhileLocked: false)
        XCTAssertEqual(try library.openNote(path).text(), "First.\n\nSecond.")
    }

    /// While the app is locked nothing is found, and nothing new is written
    /// unless quick capture while locked is on.
    func testWhileLockedNothingIsFoundOrWritten() throws {
        let library = StubLibraryBackend.shared
        let locked = AssistantLock(appLocked: true, capturesWhileLocked: false)
        XCTAssertThrowsError(try library.assistantFindNotes("First", limit: 5, appLocked: true))
        XCTAssertThrowsError(try library.assistantNewNote(text: "x", lock: locked))
        XCTAssertThrowsError(try library.assistantAddTask("x", due: nil, lock: locked))
        _ = try library.assistantNewNote(text: "Allowed", lock: AssistantLock(appLocked: true, capturesWhileLocked: true))
    }
}

/// ORG-20: New notebook from Siri and Shortcuts.
final class AssistantNotebookTests: XCTestCase {
    func testANewNotebookHasTheTitleSaid() throws {
        let library = StubLibraryBackend.shared
        let path = try library.assistantNewNotebook(title: "  Lab book ", lock: .open)
        let entry = try library.item(path)
        XCTAssertEqual(entry.kind, .notebook)
        XCTAssertEqual(entry.name, "Lab book")
        XCTAssertEqual(entry.parent, "")
    }

    func testANotebookWithoutATitleIsUntitled() {
        XCTAssertEqual(AssistantLibrary.notebookTitle(""), L10n.tr("Untitled notebook"))
        XCTAssertEqual(AssistantLibrary.notebookTitle(" \n"), L10n.tr("Untitled notebook"))
        XCTAssertEqual(AssistantLibrary.notebookTitle("Physics"), "Physics")
    }

    /// Not while the app is locked, also not with quick capture while locked: a notebook isn't quick capture.
    func testNoNotebookWhileLocked() {
        let library = StubLibraryBackend.shared
        XCTAssertThrowsError(try library.assistantNewNotebook(title: "x", lock: AssistantLock(appLocked: true, capturesWhileLocked: false)))
        XCTAssertThrowsError(try library.assistantNewNotebook(title: "x", lock: AssistantLock(appLocked: true, capturesWhileLocked: true)))
    }
}

/// ORG-20: the intents themselves run, as Siri and Shortcuts run them, against the stub library.
final class AssistantIntentTests: XCTestCase {
    private var previous: AssistantBackend?

    @MainActor
    override func setUp() {
        previous = AssistantLibrary.current
        AssistantLibrary.current = StubLibraryBackend.shared
        _ = AssistantRequests.take()
    }

    @MainActor
    override func tearDown() {
        AssistantLibrary.current = previous
        _ = AssistantRequests.take()
    }

    @MainActor
    func testNewNotebookIntentMakesAndOpensTheNotebook() async throws {
        var intent = NewNotebookIntent()
        intent.name = "From Siri"
        _ = try await intent.perform()
        guard case .open(let path) = AssistantRequests.take() else {
            return XCTFail("New notebook did not ask the app to open the notebook")
        }
        let entry = try StubLibraryBackend.shared.item(path)
        XCTAssertEqual(entry.kind, .notebook)
        XCTAssertEqual(entry.name, "From Siri")
    }

    @MainActor
    func testNewNoteIntentWritesTheText() async throws {
        let before = Set(try StubLibraryBackend.shared.listFolder("", sort: SortSpec()).map(\.path))
        var intent = NewNoteIntent()
        intent.text = "Said to Siri."
        _ = try await intent.perform()
        let made = try StubLibraryBackend.shared.listFolder("", sort: SortSpec()).map(\.path).filter { !before.contains($0) }
        XCTAssertEqual(made.count, 1)
        XCTAssertEqual(try StubLibraryBackend.shared.openNote(made[0]).text(), "Said to Siri.")
    }

    @MainActor
    func testAnIntentWithoutALibrarySaysSo() async {
        AssistantLibrary.current = nil
        var intent = NewNotebookIntent()
        intent.name = "Nowhere"
        do {
            _ = try await intent.perform()
            XCTFail("New notebook ran without a library")
        } catch {
            XCTAssertEqual(error as? AssistantFailure, .noLibrary)
        }
    }
}

/// ORG-20: the App Shortcuts Siri offers; the system takes at most ten.
final class AppShortcutsTests: XCTestCase {
    func testThereAreAtMostTenShortcuts() {
        XCTAssertLessThanOrEqual(InksteadShortcuts.appShortcuts.count, 10)
        XCTAssertGreaterThanOrEqual(InksteadShortcuts.appShortcuts.count, 6)
    }
}

/// ORG-20: requests from Siri and Shortcuts wait until the app takes them.
final class AssistantRequestTests: XCTestCase {
    @MainActor
    func testARequestIsTakenOnce() {
        AssistantRequests.keep(.record)
        XCTAssertEqual(AssistantRequests.take(), .record)
        XCTAssertNil(AssistantRequests.take())
        AssistantRequests.post(.open("Biology/Cells.md"))
        XCTAssertEqual(AssistantRequests.take(), .open("Biology/Cells.md"))
    }
}
