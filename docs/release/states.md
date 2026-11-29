# Empty, error and offline states

The 1.0 checklist asks that "empty, error and offline states [are] seen for every screen that has them"
([ready-for-1.0.md](ready-for-1.0.md), section 5). This is the list of those states, flow by flow, and where each
platform stands.

**Where the list comes from.** The design notes' states audit of 9 November 2026 (`screens/AUDIT-states.md`, the
355 screens of flows 1 to 13): the states drawn before it ("already drawn") and the ones it found missing, which were
then drawn. Its long-content and large-text rows are not here: they belong to the large-text checklist line. Flow 14
(smart notes) came later; its states are added from the app.

**Columns.**
- *Design id*: the screen id in the prototype ("Inkstead app" and the canvas).
- *Apple*: where the iPad and iPhone app shows it, by its accessibility id or its words (`Localizable` and the other
  catalogs), or **not found** when neither is in `apple/Inkstead` (read on main, 29 November 2026). "Not found"
  means not built or built under other words: the first step for those rows is to look.
- *Apple test*: the UI test that opens the state and checks it. "—" is none yet.
- Android and HarmonyOS get their own columns when their parts of this item are done.

## Flow 1: Library and import

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Empty library (iPad) | `empty` | `empty.new`, `empty.import` | `LibraryFolderUITests` |
| Empty library (iPhone) | `library-phone-empty` | not found | — |
| Empty folder | `folder-empty` | "This folder is empty." | `LibraryFolderUITests` |
| Import fails | `import-error` | `import.onenote.error`; "The file is damaged: Inkstead couldn't read it." | — |
| Import partly fails | `import-report` | "Items that could not be read: %lld" | — |
| Recent, nothing opened yet | (library place) | "Notes you open show up here." | `StatesUITests.testRecentBeforeAnythingIsOpened` |
| Tags, no tags yet | (library place) | "Use #tags in your notes." | `StatesUITests.testTagsWithoutTagsSayHowToAddThem` |

## Flow 2: Editor

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Loading | `e2-loading` | not found | — |
| Damaged page | `e2-error` | not found | — |
| Locked (iPad, iPhone) | `e2-locked`, `e2-phone-locked` | not found | — |
| Find, no matches | `e2-find-none` | "No matches" (NotebookFind) | `AudioUITests` (the find bar's "No matches") |
| Pages panel, no headings | `e2-panel-outline-empty` | "No headings yet" | — |
| Pages panel, no bookmarks | `e2-panel-bookmarks-empty` | "No bookmarks yet" | — |
| Deleted pages, none | (Deleted pages) | "No deleted pages" | — |
| Stickers, Mine empty | `e2-sticker-mine-empty` | not found ("No stickers found" is the search's) | — |
| Insert image, Photos access off | `e2-image-denied` | not found | — |
| Export in progress or failed | `e2-export-progress` | not found | — |
| Shared notebook offline | `e2-presence-offline` | not found | — |
| Make a planner, calendar access off | `e2-planner-nocal` | "Inkstead can't read your calendar. You can allow it in Settings." | — |

## Flow 3: Markdown

| State | Design id | Apple | Apple test |
|---|---|---|---|
| New empty note | `md-simple-empty` | not found | — |
| Changed on disk by another app | `md-conflict` | not found | — |
| Typing a link, no match | `md-link-none` | "Create note “%@”" | — |
| Links, none yet | `md-links-empty` | "No notes link here yet" | — |
| Graph, no links | `md-graph-empty` | `graph.empty` | — |
| Diagram can't be drawn | `md-diagram-error` | not found | — |
| Base, filters match nothing | `base-empty` | "No notes match" | — |

## Flow 4: PDF and ePub

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Loading a long PDF | `pdf-loading` | not found | — |
| Protected PDF | `pdf-password` | not found | — |
| Damaged PDF | `pdf-error` | `pdf.damaged`; "This file is damaged" | — |
| Search, no results | `pdf-search-none` | `pdf.search.none` | `PDFPanelsUITests` |
| No contents | `pdf-contents-none` | `pdf.contents.none`; "This PDF has no contents" | — |
| No bookmarks | (PDF sidebar) | `pdf.bookmarks.none` | — |
| No notes yet | `pdf-notes-empty` | `pdf.notes.none`; "No notes on this PDF yet" | `PDFPanelsUITests`, `CoreGapsUITests` |
| Excerpt collection empty | `pdf-collection-empty` | `pdf.collection.empty` | `PDFPanelsUITests` |
| Look up offline | `pdf-lookup` | "No connection. Try again when you're online." | — |
| Export in progress | `pdf-export-progress` | not found | — |
| ePub can't be opened (DRM, damaged) | `epub-error` | not found | — |
| ePub without contents | (ePub contents) | "No contents" | — |

## Flow 5: Recording and search

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Microphone access off | `rec-mic-off` | "Microphone access is off" | — |
| Recording interrupted | `rec-interrupted` | "A call took the microphone. Everything up to %@ is saved." | — |
| No recordings | `recordings-empty` | "No recordings yet" | — |
| Transcript can't be made | `transcript-error` | "It may be silent or too quiet. Try again with another language or a more accurate model." | — |
| Voice, no notes yet (iPad, iPhone) | `voice-empty`, `voice-phone-empty` | not found | — |
| Search, nothing found | `search-none`, `search-none-ipad` | "Nothing found for ‘%@’." | `StatesUITests.testASearchThatFindsNothingSaysSo` |
| Quick switcher, no match | `quick-switcher-none` | not found | — |
| Summarize working | `summarize-loading` | not found | — |
| Ask or Summarize can't reach the engine | `ask-error` | "No connection" | — |

## Flow 6: Flashcards and study

| State | Design id | Apple | Apple test |
|---|---|---|---|
| No flashcards (iPad, iPhone) | `study-empty`, `study-empty-phone` | "No flashcards yet" | `StatesUITests.testStudyWithoutCardsSaysHowToMakeThem` |
| All done for today | (iPhone, already drawn), `study-done-ipad` | "All done for today." | `StatesStudySyncUITests.testAllDoneForTodaySaysSo` |
| Statistics before the first review | `stats-empty` | `stats.empty`: "No reviews yet", a dash in the tiles, faded charts, Add cards (`stats.addCards`) | `StatesStudySyncUITests.testStatisticsBeforeTheFirstReviewOfferAddCards` |
| Quiz end | `quiz-result` | `quiz.score`, `quiz.done` | `QuizUITests.testTakeAQuiz` |
| Quiz with too few cards | `quiz-setup-few` | `quiz.fewCards`; Multiple choice and Mix and match off, at most 3 questions | `StatesStudySyncUITests.testAQuizFromAFewCardsSaysWhyTwoKindsAreOff` |
| Card from ink that can't be read | `card-maker-unread` | `card.unread`, Question as text (#1001) | `KeptStudyUITests.testUnreadableHandwritingOffersQuestionAsText` (#1001) |

## Flow 7: Sync

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Sync off | `sync-off`, `sync-off-dim` | `sync.off` | `LargeTextRTLPlacesUITests` |
| Wrong recovery word | (recovery) | `sync.recoveryCheck.wrong` | `InkGalleryUITests.testARecoveryWordIsCheckedWhenTypedBack` (the check follows a server or own-cloud sign-up, which a simulator can't make) |
| Own server can't be reached | `own-server-error` | `sync.inlineError`; "Your server can't be reached." and Try again | `StatesStudySyncUITests.testAServerThatCantBeReachedSaysSo` |
| WebDAV sign-in refused | `webdav-error` | `webdav.error` | `StatesStudySyncUITests.testAWebDAVServerThatDoesNotAnswerSaysWhy` |
| Own cloud sign-in failed | `own-cloud-error` | `sync.cloud.cancelled`; "Sign-in didn't finish. Nothing changed." and Try again | `StatesStudySyncUITests.testACancelledCloudSignInSaysNothingChanged` |
| Add a device, code expired | `add-device-expired` | `sync.codeExpired`; "This code is no longer valid. Show a new code." (`sync.newCode`) | `StatesStudySyncUITests.testAnExpiredPairingCodeOffersANewOne` |
| Same page changed on two devices | `sync-conflict` | not built: needs the core's list of pages it kept twice (plan in the PR) | — |
| Share library offline | `share-library-offline` | the share sheet says inviting waits for a connection (#1004, flow 13 `share-menu-offline`) | `StatesTasksToolsUITests.testSharingOfflineSaysInvitingWaits` (#1004) |

## Flow 8: Settings and app lock

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Settings search, no results | `set-search-none` | `settings.search.none` | `StatesUITests.testASettingsSearchThatFindsNothingSaysSo` |
| Backup not set up | (backup) | `backup.none` | `StatesStudySyncUITests.testBackupBeforeItIsSetUpSaysSo` |
| Backup failed | `set-backup-error` | `backup.failed`: "The last backup didn't work", why, "Your notes on this device are fine.", Try again (`backup.tryAgain`) | `StatesStudySyncUITests.testAFailedBackupSaysWhyAndOffersTryAgain` |
| Library folder can't be opened | `library-location` | `location.denied`; "Inkstead can’t open “%@” yet", the three steps, `location.pickAgain` | `StatesTasksToolsUITests.testAFolderThatCantBeOpenedSaysHowToGiveAccess` (#1004, flow 11) |
| No crash reports | `crash-reports-empty` | "No crash reports on this iPad." | `StatesStudySyncUITests.testCrashReportsWithoutReportsSaySo` |
| App lock failed | `app-locked-failed` | `applock.failed`; "Didn't unlock. Try again, or use your passcode.", the lock in the danger colors | `StatesStudySyncUITests.testAnAppLockThatDidNotUnlockSaysWhatToDo` |
| Encrypted notes, wrong password | `enc-unlock-wrong` | `lock.error`; "Wrong password. Try again." | — (needs a DEBUG seed of encrypted notes, as flow 2's Locked; plan in the PR) |
| Check your pen, no pen | `check-pen-nopen` | `penTest.pad`; "No pen on iPhone: write with a finger. Only speed shows." | `StatesStudySyncUITests.testCheckYourPenWithoutAPenSaysWhatAFingerShows` |
| Study reminder, notifications off | (Study settings) | `settings.studyReminder.denied` | `StatesStudySyncUITests.testTheStudyReminderWithNotificationsOffSaysHowToTurnThemOn` |

## Flow 9: Tasks

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Nothing left (iPad, iPhone) | `tasks-empty`, `tasks-phone-empty` | "Nothing left to do" | `StatesUITests.testTasksWithNothingLeftSayWhereTasksComeFrom` |
| A filter that matches nothing | `tasks-filtered-none` | "No open tasks match", `tasks.clearFilters` | — |
| Notifications off | (tasks) | `tasks.notificationsOff` | — |
| Today with nothing | `today-empty` | not found | — |
| Today, calendar access off | `today-nocal` | "Inkstead can't read your calendar. You can allow it in Settings." | — |
| todo.txt line can't be read | `todotxt-error` | "This line can't be read yet" | — |
| Handwriting correction, nothing to correct | (correct) | `tasks.correct.none` | — |

## Flow 10: Scanning

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Camera access off (iPad, iPhone) | `scan-camera-off`, `scan-camera-off-phone` | "Camera access is off" | `ScanUITests` |
| No pages left | (review) | "No pages yet", `scan.empty.add` | — |
| Text recognition failed | `scan-ocr-error` | not found | — |
| Can't save | `save-error` | `scan.save.error` | — |

## Flow 11: Onboarding

| State | Design id | Apple | Apple test |
|---|---|---|---|
| No pen | (hand step) | "No pen?" | `FirstRunUITests` |
| Folder can't be opened (iPad, iPhone) | (already drawn), `folder-access-phone` | "%@ can't be opened" | — |
| iCloud Drive off | `where-icloud-off` | not found | — |

## Flow 12: Ink tools and live math

| State | Design id | Apple | Apple test |
|---|---|---|---|
| A sum that can't be read | (live math) | "Couldn't read the sum. Write it a bit larger." | — |
| Formula can't be read | (formula) | `math.readFailed`; "Inkstead could not read a formula here. Type it instead." | — |
| Live math still reading | `f12-math-reading` | not found | — |
| Nothing to plot | `f12-graph-error` | not found | — |
| LaTeX can't be rendered | `f12-mathsheet-error` | not found | — |
| Fill, shape not closed | `f12-fill-open` | not found | — |

## Flow 13: Other

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Trash empty | (trash, already drawn) | `trash.empty`; "The trash is empty." | `TrashFlow13UITests` |
| Version history empty | `version-history-empty` | "No versions yet" | — |
| Version history loading | `version-history-loading` | not found | — |
| Export in progress or failed | `export-progress` | not found | — |
| Widget empty or locked | `widgets-empty` | not found | — |
| Share offline | `share-menu-offline` | not found | — |

## Flow 14: Smart notes

| State | Design id | Apple | Apple test |
|---|---|---|---|
| A view with nothing in it | (views panel) | `views.empty` | `SmartNotesUITests`, `AccessibilityUITests` |
| AI log empty | (Settings › AI) | `ai.log.empty` | — |

## Next

1. **Apple, the rows with words but no test**: a test each in `StatesUITests`, seeding what the state needs (a PDF
   without contents, a recording that fails, a sync address that can't be reached).
2. **Apple, the "not found" rows**: look for each under other words. A state that is really missing is built to its
   design screen, or given an issue.
3. **Android and HarmonyOS**: the same two columns each.
