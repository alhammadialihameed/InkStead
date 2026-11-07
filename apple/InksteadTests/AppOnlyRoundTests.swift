// SPDX-License-Identifier: GPL-3.0-or-later

import UserNotifications
import XCTest
@testable import Inkstead

/// The app-only gaps of flows 1, 6, 8 and 11 on the iPad: the import line in
/// the sidebar, the library's default order, the text size, tap timeout and
/// study reminder that follow you, restoring a group's defaults, the tips
/// seen, the core's crates under Licenses, and quick mode's and tape's study
/// helpers.
@MainActor
final class AppOnlyRoundTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "apponly.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Flow 1

    func testTheSidebarSaysHowFarTheImportIs() {
        let line = ImportRun.sidebarLabel(percent: 62)
        XCTAssertTrue(line.contains(AO.percent(62)), line)
        XCTAssertEqual(line, AO.tr("Importing, \(AO.percent(62))"))
        XCTAssertNotEqual(ImportRun.sidebarLabel(percent: 0), ImportRun.sidebarLabel(percent: 99))
    }

    func testTheLibraryShowsTheLastEditedFirstUnlessAFolderChoseItsOwnOrder() {
        let defaults = freshDefaults()
        let fresh = FolderViewOptions.load(for: "Somewhere", defaults: defaults)
        XCTAssertEqual(fresh.sort.key, .modified)
        XCTAssertFalse(fresh.sort.ascending, "newest first")
        XCTAssertTrue(fresh.sort.foldersFirst)
        var named = FolderViewOptions()
        named.sort = SortSpec(key: .name, ascending: true, foldersFirst: true)
        named.save(for: "School", defaults: defaults)
        XCTAssertEqual(FolderViewOptions.load(for: "School", defaults: defaults).sort.key, .name, "a folder keeps its own order")
    }

    // MARK: Flow 8

    func testTextSizeSnapsToItsStopsAndMovesDynamicType() {
        XCTAssertEqual(TextScale.clean(nil), 100)
        XCTAssertEqual(TextScale.clean(120), 115)
        XCTAssertEqual(TextScale.clean(500), 150)
        XCTAssertEqual(TextScale.size(.large, percent: 100), .large)
        XCTAssertEqual(TextScale.size(.large, percent: 85), .medium)
        XCTAssertEqual(TextScale.size(.large, percent: 130), .xxLarge)
        XCTAssertEqual(TextScale.size(.xSmall, percent: 85), .xSmall, "never below the smallest size")
        XCTAssertEqual(TextScale.size(.accessibility5, percent: 150), .accessibility5, "never above the largest size")
    }

    func testTapTimeoutTakesTheNearestChoice() {
        XCTAssertEqual(TapTimeout.from(ms: nil), .normal)
        XCTAssertEqual(TapTimeout.from(ms: 180), .short)
        XCTAssertEqual(TapTimeout.from(ms: 400), .long)
        XCTAssertEqual(TapTimeout.long.seconds, 0.35, accuracy: 0.001)
        XCTAssertEqual(SyncedSetting.int("350"), 350)
        XCTAssertEqual(SyncedSetting.int("\"200\""), 200)
        XCTAssertNil(SyncedSetting.int("fast"))
    }

    func testTheStudyReminderIsATimeOfDayOrOff() throws {
        XCTAssertEqual(StudyReminderTime.encode(nil), "off")
        XCTAssertEqual(StudyReminderTime.encode(StudyReminderTime.standard), "19:00")
        XCTAssertEqual(StudyReminderTime.decode("07:05"), StudyReminderTime(hour: 7, minute: 5))
        XCTAssertNil(StudyReminderTime.decode("off"))
        XCTAssertNil(StudyReminderTime.decode("25:00"))
        // The next time: today while it is still ahead, else tomorrow.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let morning = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 8)))
        let evening = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 20)))
        let time = StudyReminderTime.standard
        XCTAssertEqual(calendar.component(.day, from: time.next(after: morning, calendar: calendar)), 28)
        let next = time.next(after: evening, calendar: calendar)
        XCTAssertEqual(calendar.component(.day, from: next), 29)
        XCTAssertEqual(calendar.component(.hour, from: next), 19, "the time of day stays across the change to summer time")
        // One repeating notification at that time.
        let request = StudyReminder.request(time)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 19)
        XCTAssertEqual(trigger.dateComponents.minute, 0)
        XCTAssertEqual(request.identifier, StudyReminder.identifier)
    }

    func testTheNewSettingsAreKeptAndFollowYou() {
        let defaults = freshDefaults()
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.textScale, 100)
        XCTAssertEqual(settings.tapTimeout, .normal)
        XCTAssertNil(settings.studyReminder)
        settings.setTextScale(130)
        settings.setTapTimeout(.long)
        settings.setStudyReminder(StudyReminderTime(hour: 7, minute: 30))
        let again = AppSettings(defaults: defaults)
        XCTAssertEqual(again.textScale, 130)
        XCTAssertEqual(again.tapTimeout, .long)
        XCTAssertEqual(again.studyReminder, StudyReminderTime(hour: 7, minute: 30))
    }

    func testRestoreDefaultsPutsBackOnlyThatGroup() {
        let settings = AppSettings.shared
        let knowledge = KnowledgeSettings.shared
        let audio = AudioSettings.shared
        let speech = SpeechSettings.shared
        let display = DisplaySettings.shared
        let model = speech.model
        defer {
            settings.setTextScale(100)
            settings.setTapTimeout(.normal)
            settings.setStudyReminder(nil)
        }
        settings.setTextScale(150)
        settings.setTapTimeout(.short)
        knowledge.set("markdown.codeWrap", true)
        knowledge.set("markdown.tabWidth", 2)
        audio.skipSeconds = 30
        speech.liveTranscript = true

        SettingsRestore.restore(.markdown)
        XCTAssertFalse(knowledge.codeWrap)
        XCTAssertEqual(knowledge.tabWidth, 4)
        XCTAssertEqual(audio.skipSeconds, 30, "Markdown leaves audio alone")

        SettingsRestore.restore(.audio)
        XCTAssertEqual(audio.skipSeconds, 15)
        XCTAssertFalse(speech.liveTranscript)
        XCTAssertEqual(speech.model, model, "the speech model stays chosen")
        XCTAssertEqual(settings.textScale, 150, "Audio leaves the text size alone")

        SettingsRestore.restore(.appearance)
        XCTAssertEqual(settings.textScale, 100)
        XCTAssertEqual(settings.tapTimeout, .short, "Appearance leaves the tap timeout alone")
        SettingsRestore.restore(.gestures)
        XCTAssertEqual(settings.tapTimeout, .normal)

        settings.setStudyReminder(StudyReminderTime.standard)
        SettingsRestore.restore(.study)
        XCTAssertNil(settings.studyReminder)

        display.setToolbar(ToolbarSetup(tools: display.toolbar.tools.reversed(), placement: .left))
        SettingsRestore.restore(.toolbar)
        XCTAssertEqual(display.toolbar, DisplayRules.parseToolbar(nil, choices: DisplaySettings.toolbarChoices))

        LanPreference.isEnabled = false
        SyncStopAlert.isEnabled = true
        SettingsRestore.restore(.sync)
        XCTAssertTrue(LanPreference.isEnabled)
        XCTAssertFalse(SyncStopAlert.isEnabled)
        XCTAssertTrue(SettingsRestore.groups.isSuperset(of: [.markdown, .documents, .audio, .toolbar, .sync, .backup]))
        XCTAssertFalse(SettingsRestore.groups.contains(.about))
    }

    func testLicensesListTheCoresCrates() {
        let crates = CoreCrates.all
        XCTAssertGreaterThan(crates.count, 100, "the list from core/Cargo.lock ships with the app")
        XCTAssertTrue(crates.contains { $0.name == "serde" && !$0.license.isEmpty })
        XCTAssertFalse(crates.contains { $0.name.hasPrefix("inkstead") }, "Inkstead's own crates are not third-party")
        let parsed = CoreCrates.parse(Data(#"{"source":"core/Cargo.lock","crates":[{"name":"a","version":"1.0.0","license":"MIT"}]}"#.utf8))
        XCTAssertEqual(parsed, [CoreCrates.Crate(name: "a", version: "1.0.0", license: "MIT")])
    }

    // MARK: Flow 11

    func testTipsSeenAreListedNewestFirstWithTheirDay() throws {
        let defaults = freshDefaults()
        let tips = Tips(defaults: defaults)
        XCTAssertTrue(tips.seenList().isEmpty)
        let now = Date()
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: now))
        tips.show(.lasso, at: yesterday)
        tips.dismiss()
        tips.appOpened()
        tips.show(.twoFingerUndo, at: now)
        let list = Tips(defaults: defaults).seenList(now: now)
        XCTAssertEqual(list.map(\.tip), [.twoFingerUndo, .lasso])
        XCTAssertEqual(list.map(\.when), [AO.tr("Today"), AO.tr("Yesterday")])
        XCTAssertEqual(list.first?.title, AO.tr("Two-finger tap to undo"))
        tips.reset()
        XCTAssertTrue(Tips(defaults: defaults).seenList().isEmpty, "Show tips again empties the list")
    }

    // MARK: Flow 6

    func testQuickModeSaysWhatToLassoAndKeepsTheNewestCardFirst() {
        XCTAssertEqual(QuickSteps.step(nil), .question)
        var draft = CardDraft(answerMode: .select, quick: true)
        XCTAssertEqual(QuickSteps.step(draft), .question)
        draft.question = LassoSide(selection: InkSelectionInfo(notebook: "n", page: "p", strokes: ["s"], bbox: .zero, png: nil), image: nil)
        XCTAssertEqual(QuickSteps.step(draft), .answer)
        XCTAssertEqual(QuickSteps.add([1, 2], 3), [3, 1, 2])
        XCTAssertEqual(QuickSteps.add(Array(1...30), 0).count, 30)
    }

    func testStudyThemNowTakesOnlyTheCardsTheTapeMade() {
        func card(_ id: String, block: String, path: String) -> FlashcardEntry {
            FlashcardEntry(id: id, block: block, path: path, line: 0, deck: "", form: "occlusion", side: 0, front: "", back: "",
                           image: nil, masks: [], mode: "", asked: 0, source: nil)
        }
        let cards = [
            card("c1", block: "b1", path: "Flashcards/The heart.md"),
            card("c2", block: "b2", path: "Flashcards/The heart.md"),
            card("c3", block: "b1", path: "Flashcards/Other.md"),
            card("c4", block: "b1", path: "Flashcards/The heart.md"),
        ]
        let made = MadeCardInfo(deckFile: "Flashcards/The heart.md", block: "b1", line: 0)
        XCTAssertEqual(OnlyMade.filter(cards, made).map(\.id), ["c1", "c4"])
        XCTAssertEqual(OnlyMade.deckName("Flashcards/The heart.md"), "The heart")
        let request = StudySessionRequest(deck: "", title: "The heart", only: made)
        XCTAssertNotEqual(request.id, StudySessionRequest(deck: "", title: "All decks").id)
    }
}
