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
| New empty note | `md-simple-empty` | "Start writing, or type / for blocks." | `StatesNotesUITests.testANewNoteSaysHowToStart` |
| Changed on disk by another app | `md-conflict` | not built: needs the core to say a file changed on disk while the note has unsaved edits (plan in the PR) | — |
| Typing a link, no match | `md-link-none` | `linkPicker.create`; "Create note “%@”" | `StatesNotesUITests.testALinkWithNoMatchOffersToMakeTheNote` |
| Links, none yet | `md-links-empty` | "No notes link here yet" | `StatesNotesUITests.testNoteInfoOfANewNoteSaysNothingLinksHereYet` |
| Graph, no links | `md-graph-empty` | `graph.empty` | `StatesNotesUITests.testNoteInfoOfANewNoteSaysNothingLinksHereYet` |
| Diagram can't be drawn | `md-diagram-error` | `markdown.diagram`: the last diagram grayed, Mermaid's reason under it and as its value | `StatesNotesUITests.testADiagramWithAMistakeSaysWhatIsWrong` |
| Base, filters match nothing | `base-empty` | "No notes match" (also when its search matches nothing) | `StatesNotesUITests.testABaseThatMatchesNothingSaysSo` |

## Flow 4: PDF and ePub

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Loading a long PDF | `pdf-loading` | `pdf.opening`; "Opening %@" on the page's shape. The page count while it reads needs the core (plan in the PR) | `StatesNotesUITests.testAPDFThatTakesAWhileSaysItIsOpening` |
| Protected PDF | `pdf-password` | `pdf.password` | `PDFReaderUITests.testAWrongPasswordClearsTheFieldAndSaysWhatToCheck` |
| Damaged PDF | `pdf-error` | `pdf.damaged`; "%@ can't be opened" | `PDFReaderUITests.testADamagedFileOffersTryAgain` |
| Search, no results | `pdf-search-none` | `pdf.search.none` | `PDFPanelsUITests` |
| No contents | `pdf-contents-none` | `pdf.contents.none`; "This PDF has no contents" | `StatesNotesUITests.testAPDFWithoutContentsBookmarksOrNotesSaysSo` |
| No bookmarks | (PDF sidebar) | `pdf.bookmarks.none` | `StatesNotesUITests.testAPDFWithoutContentsBookmarksOrNotesSaysSo` |
| No notes yet | `pdf-notes-empty` | `pdf.notes.none`; "No notes on this PDF yet" | `StatesNotesUITests.testAPDFWithoutContentsBookmarksOrNotesSaysSo`, `PDFPanelsUITests`, `CoreGapsUITests` |
| Excerpt collection empty | `pdf-collection-empty` | `pdf.collection.empty` | `PDFPanelsUITests` |
| Look up offline | `pdf-lookup` | the Look up card: the dictionary works offline, the web row waits for a connection | `InkGalleryUITests.testTheLookUpCardOffersItsWaysOn` |
| Export in progress | `pdf-export-progress` | not built: needs the core's export to report pages and take a cancel (plan in the PR) | — |
| ePub can't be opened (DRM, damaged) | `epub-error` | `epub.drm`, `epub.damaged`; "“%@” can't be opened" | `StatesNotesUITests.testABookWithDRMSaysWhyItCantBeOpened` |
| ePub without contents | (ePub contents) | "No contents" | `StatesNotesUITests.testABookWithoutContentsSaysSo` |

## Flow 5: Recording and search

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Microphone access off | `rec-mic-off` | "Microphone access is off" | `StatesNotesUITests.testRecordingWithTheMicrophoneOffSaysHowToTurnItOn` |
| Recording interrupted | `rec-interrupted` | "A call took the microphone. Everything up to %@ is saved." | `StatesNotesUITests.testACallThatTakesTheMicrophoneSaysWhatIsSaved` |
| No recordings | `recordings-empty` | "No recordings yet" | `StatesNotesUITests.testATranscriptWithoutRecordingsSaysHowToGetOne` |
| Transcript can't be made | `transcript-error` | "No speech found in this recording"; "It may be silent or too quiet. Try again with another language or a more accurate model." | `StatesNotesUITests.testARecordingWithoutSpeechSaysWhatToTry` |
| Voice, no notes yet (iPad, iPhone) | `voice-empty`, `voice-phone-empty` | "Say it, and it is written down" | `StatesNotesUITests.testVoiceNotesBeforeTheFirstSayHowToStart` |
| Search, nothing found | `search-none`, `search-none-ipad` | "Nothing found for ‘%@’." | `StatesUITests.testASearchThatFindsNothingSaysSo` |
| Quick switcher, no match | `quick-switcher-none` | `switcher.create`; "Create note “%@”" first (Search everywhere under it: #998) | `StatesNotesUITests.testTheQuickSwitcherWithoutAMatchOffersANewNote` |
| Summarize working | `summarize-loading` | "Gathering the text", "Part %lld of %lld", "Writing the summary"; Stop (`ai.stop`) | `StatesNotesUITests.testASummaryShowsItsStepsAndStop` |
| Ask or Summarize can't reach the engine | `ask-error` | "Can't reach the engine: %@" and Try again | `StatesNotesUITests.testAnEngineThatCantBeReachedSaysSo` |

## Flow 6: Flashcards and study

| State | Design id | Apple | Apple test |
|---|---|---|---|
| No flashcards (iPad, iPhone) | `study-empty`, `study-empty-phone` | "No flashcards yet" | `StatesUITests.testStudyWithoutCardsSaysHowToMakeThem` |
| All done for today | (iPhone, already drawn), `study-done-ipad` | "All done for today." | — |
| Statistics before the first review | `stats-empty` | not found | — |
| Quiz end | `quiz-result` | not found | — |
| Quiz with too few cards | `quiz-setup-few` | not found | — |
| Card from ink that can't be read | `card-maker-unread` | not found | — |

## Flow 7: Sync

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Sync off | `sync-off`, `sync-off-dim` | `sync.off` | `LargeTextRTLPlacesUITests` |
| Wrong recovery word | (recovery) | `sync.recoveryCheck.wrong` | — |
| Own server can't be reached | `own-server-error` | `sync.inlineError` | — |
| WebDAV sign-in refused | `webdav-error` | `webdav.error` | — |
| Own cloud sign-in failed | `own-cloud-error` | not found | — |
| Add a device, code expired | `add-device-expired` | not found | — |
| Join, camera off | `join-camera-off` | "Camera access is off" (shared with Scan) | — |
| Same page changed on two devices | `sync-conflict` | not found | — |
| Share library offline | `share-library-offline` | not found | — |

## Flow 8: Settings and app lock

| State | Design id | Apple | Apple test |
|---|---|---|---|
| Settings search, no results | `set-search-none` | `settings.search.none` | `StatesUITests.testASettingsSearchThatFindsNothingSaysSo` |
| Backup not set up | (backup) | `backup.none` | — |
| Backup failed | `set-backup-error` | `backup.error` | — |
| Library folder can't be opened | `library-location` | "%@ can't be opened" | — |
| No crash reports | `crash-reports-empty` | not found | — |
| App lock failed | `app-locked-failed` | `lock.error` | — |
| Encrypted notes, wrong password | `enc-unlock-wrong` | not found | — |
| Check your pen, no pen | `check-pen-nopen` | "No pen on iPhone: write with a finger. Only speed shows." | — |
| Study reminder, notifications off | (Study settings) | `settings.studyReminder.denied` | — |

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
