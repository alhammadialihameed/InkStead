// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 1: the empty library's checklist and the import sheet's search,
/// progress and report.
final class ImportFlowTests: XCTestCase {
    override func setUp() {
        super.setUp()
        TestLanguage.pinEnglish(for: self)
    }

    func testGetStartedCountsTheDoneSteps() {
        let fresh = GetStarted(imported: false, wrote: false, syncOn: false)
        XCTAssertEqual(fresh.doneCount, 1, "the library's place is always chosen")
        XCTAssertEqual(fresh.fraction, 0.25)
        XCTAssertEqual(fresh.progressText, "1 of 4 done")
        let all = GetStarted(imported: true, wrote: true, syncOn: true)
        XCTAssertEqual(all.doneCount, 4)
        XCTAssertEqual(GetStarted(imported: false, wrote: false, syncOn: true).doneCount, 2)
    }

    func testGetStartedRemembersImportAndWriting() throws {
        let suite = "inkstead-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(GetStarted.current(syncOn: false, defaults: defaults).doneCount, 1)
        GetStarted.markImported(defaults)
        GetStarted.markWrote(defaults)
        let state = GetStarted.current(syncOn: false, defaults: defaults)
        XCTAssertTrue(state.imported)
        XCTAssertTrue(state.wrote)
        XCTAssertEqual(state.doneCount, 3)
    }

    func testAppGroupsInTheDesignOrder() {
        let groups = ImportApp.groups(matching: "")
        XCTAssertEqual(groups.map(\.group), [.handwriting, .text, .other])
        XCTAssertEqual(groups[0].apps, [.goodnotes, .notability, .onenote, .noteful, .starnote])
        XCTAssertEqual(groups[1].apps, [.obsidian, .niman, .evernote])
        XCTAssertEqual(groups[2].apps, [.other])
    }

    func testSearchFiltersByNameAndWhatItTakes() {
        XCTAssertEqual(ImportApp.groups(matching: "good").flatMap(\.apps), [.goodnotes])
        XCTAssertEqual(ImportApp.groups(matching: "  NOTABILITY ").flatMap(\.apps), [.notability])
        // "PDF" is in the description of Noteful, StarNote and Other files.
        XCTAssertEqual(ImportApp.groups(matching: "pdf").flatMap(\.apps), [.noteful, .starnote, .other])
        XCTAssertEqual(ImportApp.groups(matching: "enex").flatMap(\.apps), [.evernote])
        XCTAssertTrue(ImportApp.groups(matching: "Zettelkasten 3000").isEmpty)
    }

    func testEachAppUsesAnImporterTheAppHas() {
        XCTAssertEqual(ImportApp.goodnotes.importer, .notebooks)
        XCTAssertEqual(ImportApp.notability.importer, .notebooks)
        XCTAssertEqual(ImportApp.onenote.importer, .appExport)
        XCTAssertEqual(ImportApp.evernote.importer, .appExport)
        XCTAssertEqual(ImportApp.obsidian.importer, .folder)
        XCTAssertEqual(ImportApp.niman.importer, .folder)
        XCTAssertEqual(ImportApp.noteful.importer, .pdfs)
        XCTAssertEqual(ImportApp.other.importer, .files)
        XCTAssertFalse(ImportApp.obsidian.allowsMultiple)
        XCTAssertTrue(ImportApp.goodnotes.makesFolder)
        XCTAssertFalse(ImportApp.other.makesFolder)
        for app in ImportApp.allCases {
            XCTAssertFalse(app.contentTypes.isEmpty, "\(app) has no file types")
            XCTAssertEqual(app.steps.count, 2)
        }
    }

    @MainActor
    func testProgressText() {
        XCTAssertEqual(ImportRun.progressText(app: .goodnotes, done: 2, total: 12, finished: false), "Notebook 3 of 12")
        XCTAssertEqual(ImportRun.progressText(app: .noteful, done: 0, total: 5, finished: false), "File 1 of 5")
        XCTAssertEqual(ImportRun.progressText(app: .obsidian, done: 0, total: 1, finished: false), "Reading the folder")
        XCTAssertEqual(ImportRun.progressText(app: .goodnotes, done: 12, total: 12, finished: false), "Finishing up")
        XCTAssertEqual(ImportRun.percent(done: 3, total: 12, finished: false), 25)
        XCTAssertEqual(ImportRun.percent(done: 12, total: 12, finished: false), 99)
        XCTAssertEqual(ImportRun.percent(done: 0, total: 0, finished: false), 0)
        XCTAssertEqual(ImportRun.percent(done: 1, total: 1, finished: true), 100)
    }

    func testReportOfNotebooks() {
        let issue = NotebookImportIssue(code: "shape-as-ink", count: 3, pages: [2])
        let reports = [
            NotebookImportReport(format: "goodnotes", title: "Physics lab", items: [], pages: 48, strokes: 900, images: 0, texts: 0, issues: [issue]),
            NotebookImportReport(format: "goodnotes", title: "Ideas", items: [], pages: 9, strokes: 50, images: 0, texts: 0, issues: []),
        ]
        let summary = ImportSummary.make(
            app: .goodnotes, folder: "Imported from Goodnotes", notebooks: reports, files: [], exchange: [],
            failed: ["Journal.goodnotes"]
        )
        XCTAssertEqual(summary.noun, .notebooks)
        XCTAssertEqual(summary.headline, "2 notebooks are here")
        XCTAssertEqual(summary.subtitle, "Imported from Goodnotes into the folder “Imported from Goodnotes”.")
        XCTAssertEqual(summary.tiles.map(\.value), [2, 57])
        XCTAssertEqual(summary.tiles.map(\.label), ["notebooks, 1 skipped", "pages, ink kept as strokes"])
        XCTAssertEqual(summary.issues.count, 2, "the notebook with an issue and the one that failed")
        XCTAssertEqual(summary.issuesTitle, "2 things need a look")
        XCTAssertEqual(summary.toastMessage, "2 notebooks imported. 2 items need a look.")
        XCTAssertTrue(summary.reportText.contains("Physics lab"))
        XCTAssertTrue(summary.reportText.contains("Journal.goodnotes"))
    }

    func testReportOfAnExportAndOfFiles() {
        let report = ImportReport(
            source: .evernote, folder: "Work", notes: 1, notebooks: 0, files: 4, folders: 0, relinked: 0,
            issues: [], issueCount: 0, unresolvedLinks: 0, plugins: []
        )
        let notes = ImportSummary.make(app: .evernote, folder: "", notebooks: [], files: [], exchange: [report], failed: [])
        XCTAssertEqual(notes.headline, "1 note is here")
        XCTAssertEqual(notes.folder, "Work", "the export made its own folder")
        XCTAssertEqual(notes.subtitle, "Imported from Evernote into the folder “Work”.")
        XCTAssertEqual(notes.toastMessage, "1 note imported.")
        XCTAssertEqual(ImportSummary.make(report).appName, "Evernote")

        let file = LibraryEntry(path: "Scan.pdf", name: "Scan", kind: .file, parent: "", modifiedMs: 0, createdMs: 0, size: 10, childCount: 0)
        let files = ImportSummary.make(app: .other, folder: "", notebooks: [], files: [file, file], exchange: [], failed: [])
        XCTAssertNil(files.appName)
        XCTAssertEqual(files.headline, "2 files are here")
        XCTAssertEqual(files.subtitle, "Imported into the folder “All notes”.")
        XCTAssertTrue(files.issues.isEmpty)
    }

    // MARK: Finishing ORG-19

    func testOptionsShownPerApp() {
        XCTAssertEqual(ImportApp.goodnotes.options, [.folders, .ink, .recognize])
        XCTAssertEqual(ImportApp.notability.options, [.folders, .ink, .recordings, .recognize])
        XCTAssertEqual(ImportApp.onenote.options, [.folders, .ink, .recordings, .recognize])
        XCTAssertEqual(ImportApp.noteful.options, [.folders, .ink, .recognize])
        XCTAssertTrue(ImportApp.obsidian.options.isEmpty)
        // Everything kept, nothing recognized yet, as in the prototype.
        let choices = ImportChoices()
        XCTAssertEqual(ImportOption.allCases.map { $0.isOn(choices) }, [true, true, true, false])
        let off = ImportOption.ink.toggled(choices)
        XCTAssertFalse(off.keepInk)
        XCTAssertTrue(off.keepFolders)
        XCTAssertEqual(ImportOption.recognize.label, "Recognize handwriting now")
    }

    func testNotefulAndStarNoteTakeBackupsAndOneNoteSignsIn() {
        XCTAssertTrue(ImportApp.onenote.signsIn)
        XCTAssertFalse(ImportApp.evernote.signsIn)
        XCTAssertEqual(ImportApp.onenote.signInSteps.count, 2)
        XCTAssertTrue(ImportApp.noteful.contentTypes.contains(.zip))
        XCTAssertEqual(ImportApp.starnote.folderExtensions, ["pdf", "zip", "nbk"])
        XCTAssertTrue(BackupFileTypes.isBackup(URL(fileURLWithPath: "/tmp/Noteful.NBK")))
        XCTAssertFalse(BackupFileTypes.isBackup(URL(fileURLWithPath: "/tmp/Notes.pdf")))
    }

    @MainActor
    func testSubfoldersOfAPickedBackup() {
        let root = URL(fileURLWithPath: "/tmp/Goodnotes backup")
        XCTAssertEqual(ImportRun.subfolder(of: root.appendingPathComponent("Year 2/Biology/Cells.goodnotes"), in: root), "Year 2/Biology")
        XCTAssertEqual(ImportRun.subfolder(of: root.appendingPathComponent("Ideas.goodnotes"), in: root), "")
        XCTAssertEqual(ImportRun.subfolder(of: URL(fileURLWithPath: "/elsewhere/x.pdf"), in: root), "")
    }

    func testOneNoteClientIdComesFromTheBuild() {
        XCTAssertEqual(OneNoteConfig.clientID(info: [:]), "")
        XCTAssertFalse(OneNoteConfig.isConfigured(info: ["CFBundleIdentifier": "org.inkstead.app"]) && !ProcessInfo.processInfo.arguments.contains("-onenote.stub"))
        // An unexpanded build setting counts as none.
        XCTAssertEqual(OneNoteConfig.clientID(info: [OneNoteConfig.clientIDKey: "$(INKSTEAD_ONENOTE_CLIENT_ID)"]), "")
        let own = [OneNoteConfig.clientIDKey: "abc", "CFBundleIdentifier": "org.inkstead.app"]
        XCTAssertEqual(OneNoteConfig.clientID(info: own), "abc")
        XCTAssertEqual(OneNoteConfig.redirectURI(info: own), "msauth.org.inkstead.app://auth")
        XCTAssertTrue(OneNoteConfig.isConfigured(info: own))
        // Without its own id the OneDrive app registration is used.
        let shared = [CloudConfig.oneDriveClientIDKey: "drive", "CFBundleIdentifier": "org.inkstead.app"]
        XCTAssertEqual(OneNoteConfig.clientID(info: shared), "drive")
        let redirect = [OneNoteConfig.clientIDKey: "abc", OneNoteConfig.redirectKey: "inkstead-onenote://auth"]
        XCTAssertEqual(OneNoteConfig.redirectURI(info: redirect), "inkstead-onenote://auth")
    }

    func testFindingsHaveTheirButtons() {
        let issue = NotebookImportIssue(code: "shape-as-ink", count: 3, pages: [2])
        let notebook = LibraryEntry(path: "Imported/Physics lab.ink", name: "Physics lab", kind: .notebook, parent: "Imported", modifiedMs: 0, createdMs: 0, size: 0, childCount: 0)
        let report = NotebookImportReport(format: "goodnotes", title: "Physics lab", items: [notebook], pages: 48, strokes: 900, images: 0, texts: 0, issues: [issue])
        let locked = ImportReport(
            source: .onenote, folder: "School", notes: 3, notebooks: 0, files: 0, folders: 1, relinked: 0,
            issues: [ImportIssue(kind: .encrypted, path: "School/Diary", detail: "")], issueCount: 1,
            unresolvedLinks: 0, plugins: []
        )
        let summary = ImportSummary.make(app: .onenote, folder: "", notebooks: [report], files: [], exchange: [locked], failed: [])
        XCTAssertEqual(summary.issues.first?.action, .open("Imported/Physics lab.ink"))
        XCTAssertEqual(summary.issues.first?.actionTitle, "Open pages")
        let unlock = summary.issues.first { $0.action == .howToUnlock("OneNote") }
        XCTAssertEqual(unlock?.actionTitle, "How to unlock")
        XCTAssertTrue(ImportSummary.unlockSteps(appName: "OneNote").contains("Review"))
    }

    @MainActor
    func testOneNoteRunReadsTheAccountAndSignsOut() async throws {
        let backend = StubLibraryBackend()
        let store = LibraryStore(backend: backend)
        let session = StubOneNoteSession()
        let books = try session.notebooks()
        XCTAssertEqual(books.map(\.name), ["School", "Home"])
        XCTAssertEqual(books[0].sectionsText, "2 sections")
        let run = ImportRun(app: .onenote, parent: "", choices: ImportChoices())
        let finished = expectation(description: "finished")
        var result: ImportSummary?
        run.startOneNote(session, notebooks: ["nb-school"], store: store) { summary in
            result = summary
            finished.fulfill()
        }
        await fulfillment(of: [finished], timeout: 10)
        XCTAssertEqual(result?.headline, "2 notes are here")
        XCTAssertEqual(result?.folder, "School")
        XCTAssertEqual(run.total, 2)
        XCTAssertEqual(run.percent, 100)
        XCTAssertTrue(session.signedOut, "the sign-in is forgotten after the import")
        XCTAssertNotNil(try? backend.item("School/Biology"))
    }
}
