// SPDX-License-Identifier: GPL-3.0-or-later

import UniformTypeIdentifiers
import XCTest
@testable import Inkstead

/// Apple Wave 6B: Flow 1 import completeness and Flow 5 search/voice/quick-switcher parity.
final class Wave6ImportSearchParityTests: XCTestCase {

    // MARK: - 1. Flow 1: Import duplicates (Import anyway / Do the same for the other N)

    func testDuplicateDetectionMatchesDisplayNameAndFileName() throws {
        let library = StubLibraryBackend()
        _ = try library.createNote(in: "", title: "Biology")
        let names = ImportRun.existingNames(in: "", backend: library)

        XCTAssertTrue(ImportRun.isDuplicate(URL(fileURLWithPath: "/tmp/Biology.md"), existingNames: names))
        XCTAssertTrue(ImportRun.isDuplicate(URL(fileURLWithPath: "/tmp/biology.pdf"), existingNames: names))
        XCTAssertFalse(ImportRun.isDuplicate(URL(fileURLWithPath: "/tmp/Chemistry.pdf"), existingNames: names))
    }

    func testDuplicateBatchStateAppliesChoiceToRemainingDuplicates() async {
        var batch = ImportDuplicateBatchState()
        var promptCalls = 0

        let first = await batch.decision {
            promptCalls += 1
            return (.importAnyway, false)
        }
        XCTAssertEqual(first, .importAnyway)
        XCTAssertEqual(promptCalls, 1)
        XCTAssertNil(batch.rememberedChoice)

        let second = await batch.decision {
            promptCalls += 1
            return (.skip, true)
        }
        XCTAssertEqual(second, .skip)
        XCTAssertEqual(promptCalls, 2)
        XCTAssertEqual(batch.rememberedChoice, .skip)

        // Third duplicate reuses the remembered choice without prompting again.
        let third = await batch.decision {
            promptCalls += 1
            return (.importAnyway, false)
        }
        XCTAssertEqual(third, .skip)
        XCTAssertEqual(promptCalls, 2)
    }

    @MainActor
    func testImportRunDuplicateDecisionResumesContinuation() async {
        let run = ImportRun(app: .other, parent: "")
        XCTAssertFalse(run.needsDecision)

        let decisionTask = Task {
            await run.requestDuplicateDecision(for: "Biology", folderName: "All notes", remainingDuplicates: 2)
        }
        await Task.yield()

        XCTAssertTrue(run.needsDecision)
        XCTAssertEqual(run.duplicateRequest?.itemName, "Biology")
        XCTAssertEqual(run.duplicateRequest?.remainingDuplicates, 2)
        XCTAssertEqual(run.bannerActionTitle, L10n.tr("Decide"))

        run.resolveDuplicate(.importAnyway, applyToRemaining: true)
        let (choice, applyAll) = await decisionTask.value
        XCTAssertEqual(choice, .importAnyway)
        XCTAssertTrue(applyAll)
        XCTAssertFalse(run.needsDecision)
        XCTAssertEqual(run.bannerActionTitle, L10n.tr("Show progress"))
    }

    func testImportSummaryIncludesSkippedDuplicatesAndPasswordArchives() {
        let summary = ImportSummary.make(
            app: .other,
            folder: "",
            notebooks: [],
            files: [],
            exchange: [],
            failed: [],
            skippedDuplicates: ["Biology.pdf", "Physics.pdf"],
            skippedPassword: ["Secret.zip"]
        )
        XCTAssertEqual(summary.issues.count, 2)
        XCTAssertEqual(summary.issues.map(\.id), ["duplicates", "passwordSkipped"])
        XCTAssertTrue(summary.reportText.contains("Biology.pdf"))
        XCTAssertTrue(summary.reportText.contains("Secret.zip"))
    }

    // MARK: - 2. Flow 1: Password-protected .zip ("I don't know it")

    func testPasswordProtectedZipHeaderDetection() {
        // Minimal ZIP local file header with general-purpose bit 0 = 1 (encrypted).
        var encryptedHeader = Data(repeating: 0, count: 30)
        encryptedHeader[0] = 0x50 // P
        encryptedHeader[1] = 0x4B // K
        encryptedHeader[2] = 0x03
        encryptedHeader[3] = 0x04
        encryptedHeader[6] = 0x01 // encrypted bit
        XCTAssertTrue(EncryptedArchiveHelper.isPasswordProtectedZipData(encryptedHeader))

        // Unencrypted ZIP local file header (bit 0 = 0).
        var plainHeader = encryptedHeader
        plainHeader[6] = 0x00
        XCTAssertFalse(EncryptedArchiveHelper.isPasswordProtectedZipData(plainHeader))

        // Non-ZIP bytes.
        XCTAssertFalse(EncryptedArchiveHelper.isPasswordProtectedZipData(Data("hello world".utf8)))
    }

    @MainActor
    func testImportRunSkipPasswordResumesAsSkipped() async {
        let run = ImportRun(app: .noteful, parent: "")
        let task = Task {
            await run.requestPassword(for: "LockedBackup.zip", error: nil)
        }
        await Task.yield()

        XCTAssertTrue(run.needsDecision)
        XCTAssertEqual(run.passwordRequest?.fileName, "LockedBackup.zip")
        XCTAssertEqual(run.bannerActionTitle, L10n.tr("Decide"))

        run.skipPassword()
        let outcome = await task.value
        XCTAssertEqual(outcome, .skipped)
        XCTAssertFalse(run.needsDecision)
    }

    // MARK: - 3. Flow 1: Import progress (Show progress & Decide)

    @MainActor
    func testReopenImportProgressOpensSheetForActiveRunOnly() {
        let store = LibraryStore()
        let run = ImportRun(app: .goodnotes, parent: "Courses")
        store.importRun = run
        store.importSheet = nil

        XCTAssertEqual(run.bannerActionTitle, L10n.tr("Show progress"))
        store.reopenImportProgress()
        XCTAssertNotNil(store.importSheet)
        XCTAssertEqual(store.importSheet?.folder, "Courses")
    }

    // MARK: - 4. Flow 1: "I only have PDFs"

    func testPDFOnlyEscapeHatchUsesPDFTypesAndDirectOtherImporter() {
        for app in ImportApp.allCases where app != .other {
            XCTAssertEqual(ImportFileChoice.pdfOnly.contentTypes(for: app), [.pdf])
            XCTAssertTrue(ImportFileChoice.pdfOnly.allowsMultiple(for: app))
            XCTAssertEqual(ImportFileChoice.pdfOnly.directImporter, .other)
        }
        XCTAssertNil(ImportFileChoice.export.directImporter)
        XCTAssertEqual(ImportFileChoice.export.contentTypes(for: .goodnotes), ImportApp.goodnotes.contentTypes)
    }

    // MARK: - 5. Flow 5: Voice notes ("Search voice notes")

    func testVoiceNotesFilterMatchesTranscriptDateAndConversationTitle() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let yesterday = now.addingTimeInterval(-86_400)
        let m1 = InkVoiceMessage(
            id: "1", kind: .voice, atMs: Int64(now.timeIntervalSince1970 * 1000),
            heading: "", audioPath: "a.m4a", photoPath: nil, durationMs: 4000,
            lang: "en", model: "base", text: "Review photosynthesis and cell respiration",
            transcript: .done, doneMs: 4000, message: ""
        )
        let m2 = InkVoiceMessage(
            id: "2", kind: .text, atMs: Int64(yesterday.timeIntervalSince1970 * 1000),
            heading: "", audioPath: nil, photoPath: nil, durationMs: 0,
            lang: "", model: "", text: "Buy lab notebook before Monday",
            transcript: .notStarted, doneMs: 0, message: ""
        )

        // Empty query returns all messages.
        XCTAssertEqual(
            VoiceNotesModel.filter(messages: [m1, m2], query: "  ", conversationTitle: "Biology", conversationPath: "Voice notes/Biology.md", now: now).map(\.id),
            ["1", "2"]
        )
        // Transcript match (case-insensitive).
        XCTAssertEqual(
            VoiceNotesModel.filter(messages: [m1, m2], query: "PHOTOSYNTHESIS", conversationTitle: "Biology", conversationPath: "Voice notes/Biology.md", now: now).map(\.id),
            ["1"]
        )
        // Conversation title match returns all messages in that conversation.
        XCTAssertEqual(
            VoiceNotesModel.filter(messages: [m1, m2], query: "biology", conversationTitle: "Biology", conversationPath: "Voice notes/Biology.md", now: now).map(\.id),
            ["1", "2"]
        )
        // Date match ("Today").
        XCTAssertEqual(
            VoiceNotesModel.filter(messages: [m1, m2], query: SpeechL10n.tr("Today"), conversationTitle: "Inbox", conversationPath: "Voice notes/Inbox.md", now: now).map(\.id),
            ["1"]
        )
        // No match yields empty list.
        XCTAssertTrue(
            VoiceNotesModel.filter(messages: [m1, m2], query: "quantum", conversationTitle: "Inbox", conversationPath: "Voice notes/Inbox.md", now: now).isEmpty
        )
    }

    // MARK: - 6. Flow 5: Search filters (Folder, Tag, Date, Color, Titles) & Saved Searches

    func testSearchFiltersDateColorAndTitlesOnly() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let twoDaysAgoMs = Int64(now.addingTimeInterval(-2 * 86_400).timeIntervalSince1970 * 1000)
        let twentyDaysAgoMs = Int64(now.addingTimeInterval(-20 * 86_400).timeIntervalSince1970 * 1000)

        let recentEntry = LibraryEntry(
            path: "Science/Cells.md", name: "Cells", kind: .note, parent: "Science",
            modifiedMs: twoDaysAgoMs, createdMs: twoDaysAgoMs, size: 100, childCount: 0, color: nil
        )
        let oldEntry = LibraryEntry(
            path: "History/Rome.md", name: "Rome", kind: .note, parent: "History",
            modifiedMs: twentyDaysAgoMs, createdMs: twentyDaysAgoMs, size: 100, childCount: 0, color: "red"
        )
        let entriesByPath = [recentEntry.path: recentEntry, oldEntry.path: oldEntry]
        let folderColors = ["Science": "blue"]

        let hits = [
            InkSourceHit(path: recentEntry.path, title: "Cells", kind: .note, source: .title, snippet: "Cells", line: 0, page: nil, pageID: nil, target: nil, atMs: nil, endMs: nil, speaker: nil, boxes: [], likely: false),
            InkSourceHit(path: recentEntry.path, title: "Cells", kind: .note, source: .text, snippet: "Cells divide", line: 2, page: nil, pageID: nil, target: nil, atMs: nil, endMs: nil, speaker: nil, boxes: [], likely: false),
            InkSourceHit(path: oldEntry.path, title: "Rome", kind: .note, source: .title, snippet: "Rome", line: 0, page: nil, pageID: nil, target: nil, atMs: nil, endMs: nil, speaker: nil, boxes: [], likely: false),
        ]

        // Titles only keeps only title hits.
        let titlesFilter = SearchFilterSet(titlesOnly: true)
        XCTAssertEqual(
            titlesFilter.filterHits(hits, query: "", entriesByPath: entriesByPath, folderColors: folderColors, now: now).map(\.source),
            [.title, .title]
        )

        // Date filter (opened in last 7 days) excludes 20-day-old item.
        let dateFilter = SearchFilterSet(date: .openedLast7Days)
        XCTAssertEqual(
            Set(dateFilter.filterHits(hits, query: "", entriesByPath: entriesByPath, folderColors: folderColors, now: now).map(\.path)),
            ["Science/Cells.md"]
        )

        // Color filter resolves inherited folder color ("Science" -> "blue") and direct color ("red").
        let blueFilter = SearchFilterSet(color: .blue)
        XCTAssertEqual(
            Set(blueFilter.filterHits(hits, query: "", entriesByPath: entriesByPath, folderColors: folderColors, now: now).map(\.path)),
            ["Science/Cells.md"]
        )
        let redFilter = SearchFilterSet(color: .red)
        XCTAssertEqual(
            Set(redFilter.filterHits(hits, query: "", entriesByPath: entriesByPath, folderColors: folderColors, now: now).map(\.path)),
            ["History/Rome.md"]
        )
    }

    func testSavedSearchRoundTripsExtendedFiltersAndKeepsCoreQueryClean() {
        let saved = SavedSearchQuery.entry(
            name: "Blue recent titles",
            query: "mitosis",
            kind: .note,
            folder: "Science",
            tag: "#bio",
            date: .openedLast7Days,
            color: .blue,
            titlesOnly: true
        )
        XCTAssertEqual(saved.folder, "Science")
        XCTAssertEqual(saved.tag, "bio")
        XCTAssertEqual(saved.kind, "note")

        let parsed = SavedSearchQuery.extractExtendedFilters(from: saved.query)
        XCTAssertEqual(parsed.baseQuery, "mitosis")
        XCTAssertEqual(parsed.date, .openedLast7Days)
        XCTAssertEqual(parsed.color, .blue)
        XCTAssertTrue(parsed.titlesOnly)

        // Core query strips client-side tokens so FTS5 only receives supported operators.
        let core = SavedSearchQuery.coreQuery(query: saved.query, kind: .note, folder: saved.folder, tag: saved.tag)
        XCTAssertEqual(core, "mitosis folder:Science tag:bio kind:note")

        let summary = SavedSearchQuery.summary(for: saved)
        XCTAssertTrue(summary.contains("mitosis"))
        XCTAssertTrue(summary.contains("Science"))
        XCTAssertTrue(summary.contains("#bio"))
    }

    // MARK: - 7. Flow 5: Quick switcher ("Search everywhere" & commands)

    func testQuickSwitcherCommandsRespectAISettingAndFilterByQuery() {
        let withoutAI = QuickSwitcherCommand.matching(query: "", isAIEnabled: false)
        XCTAssertEqual(withoutAI, [.darkTheme, .exportPDF, .startRecording])
        XCTAssertFalse(withoutAI.contains(.summarizeNotebook))

        let withAI = QuickSwitcherCommand.matching(query: "", isAIEnabled: true)
        XCTAssertEqual(withAI, [.darkTheme, .exportPDF, .startRecording, .summarizeNotebook])
        XCTAssertTrue(QuickSwitcherCommand.summarizeNotebook.isAI)

        XCTAssertEqual(QuickSwitcherCommand.matching(query: "pdf", isAIEnabled: true), [.exportPDF])
        XCTAssertEqual(QuickSwitcherCommand.matching(query: "dark", isAIEnabled: true), [.darkTheme])
        XCTAssertEqual(QuickSwitcherCommand.matching(query: "record", isAIEnabled: true), [.startRecording])
        XCTAssertEqual(QuickSwitcherCommand.matching(query: "summ", isAIEnabled: true), [.summarizeNotebook])
        XCTAssertTrue(QuickSwitcherCommand.matching(query: "summ", isAIEnabled: false).isEmpty)
    }

    @MainActor
    func testQuickSwitcherOpenSearchAndDarkThemeCommand() {
        let store = LibraryStore()
        store.openSearch(query: "  thermodynamics  ")
        XCTAssertEqual(store.searchRequest?.query, "thermodynamics")
        XCTAssertEqual(store.sectionRequest, .search)

        let originalTheme = AppSettings.shared.theme
        defer { AppSettings.shared.setTheme(originalTheme) }

        AppSettings.shared.setTheme(.light)
        store.runQuickCommand(.darkTheme)
        XCTAssertEqual(AppSettings.shared.theme, .dark)

        store.runQuickCommand(.startRecording)
        XCTAssertEqual(store.sectionRequest, .voiceNotes)
    }
}
