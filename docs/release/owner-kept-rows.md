> Kept here from the design notes (screens/OWNER-KEPT-ROWS.md, 11 November 2026) so the 1.0 checklist can point to it.
> The list is as it was then: rows built since are still listed. Mark each row built (with its PR) or give it an issue.

# Kept rows and options the app code doesn't have yet (decision 9 = A, 11 Nov 2026)

The owner kept the proposed rows, options and controls (decision 9, option A). Each line below is drawn on the canvas
but has no matching string in the app code on origin/main (`apple/Inkstead`: the Swift sources and the `.xcstrings`
catalogs, searched on 11 Nov 2026 by exact text and by key words). Each line can become one issue at code polish.
Sample content (note names, deck names, dates) and wording that only differs from an existing control are left out,
except where a "Wording" line says so. Android and HarmonyOS follow the same groups.

Format: **row, option or control** — screen id(s) — what it does — code it would touch (paths under `apple/Inkstead/`).

## Flow 1: Library and import
- **Clear Recent** — `1:recent`, `1:recent-phone` — empties the Recent list without touching the notes. —
  `Library/FolderScreen.swift`.
- **New in this folder / Move here on an empty folder** — `1:folder-empty`, `1:folder-empty-phone` — the empty folder
  offers to make a note in it or to move notes into it. — `Library/FolderScreen.swift`.
- **Add library… and Manage libraries… in the library switcher** — `1:library-switch` — next to the libraries, add a new
  one or manage the list (the code has Switch library… only). — `Sync/LibrarySwitch.swift`.
- **Name clash: Use “Biology (2)” or Choose another name** — `1:name-clash` — when a name is taken, offers the next free
  name or lets you type another. — `Library/` naming (the stub only says "already exists").
- **Import duplicates: Import anyway / Do the same for the other 2** — `1:import-duplicate(-phone)` — an import that
  matches notebooks already here asks first, and the answer can apply to the rest. — `Library/ImportFlowModel.swift`.
- **Password-protected .zip: I don't know it** — `1:import-zip-password(-phone)` — asks for the archive's password,
  with a way to skip the archive. — `Library/ImportFlowModel.swift`.
- **Import progress: Stop import, Show progress, Decide** — `1:import-progress(-phone)`, `1:import-running-phone` and the
  per-app variants — a long import can be stopped, reopened from a banner, and asks its questions mid-way. —
  `Library/ImportFlowModel.swift`, `Library/ImportSheet.swift`.
- **I only have PDFs** — `1:import-steps` and the per-app steps (Notability, Noteful, StarNote, …) — a way out of the
  other app's export steps to the PDF import. — `Library/ImportSheet.swift`.

## Flow 2: Editor export (the same options in the editor's own sheet)
- **Export format, Page template, Links and bookmarks, Hidden layers** — `2:e2-export`, `2:e2-phone-export` — the same
  choices as flow 13's export, from More › Export… on iPad and the overview on iPhone. — `Canvas/CanvasSheets.swift`.

## Flow 3: Markdown
- **Editor: Simple / Advanced per note, and Use for every note** — `3:md-mode(-phone)`, `3:md-simple-more(-phone)`,
  `3:md-more(-phone)` — switches a note between the simple and the advanced editor (decision 10; the setting is in
  flow 8's list). — `Markdown/MarkdownEditorView.swift`.
- **Simple editor's Text style sheet (Aa)** — `3:md-simple-aa`, `3:md-simple(-phone)` — headings, bold, lists and
  quote from one sheet in simple mode. — `Markdown/MarkdownEditorView.swift`.
- **Insert › Embed a note or file** — `3:md-insert` — inserts `![[…]]` from the insert menu. —
  `Knowledge/EditorKnowledge.swift`.
- **Embed actions: Edit here, Create heading, Show pictures in this vault** — `3:md-embeds`, `3:md-embed-states` —
  edit an embedded note in place, create a missing heading, allow a vault's pictures. — `Markdown/BlockOverlays.swift`.
- **Graph filters: Show daily notes, Show handwriting pages, Show PDFs and files** — `3:md-graph-panel`, `3:md-graph` —
  three switches next to the code's Folders, Tags and Depth. — `Markdown/NoteGraphPanel.swift`.
- **Template gallery: Daily note, Lecture notes (Cornell), Meeting, Book notes, Weekly review, Project** —
  `3:md-gallery`, `3:md-template-phone` — built-in templates beside Blank and Lab report. —
  `Knowledge/TemplateGallery.swift`.
- **Start blank / Save this note as a template** — `3:md-template-none` — when a folder has no templates. —
  `Knowledge/TemplateGallery.swift`.
- **Code block: Block options, Make a base instead** — `3:md-code`, `3:md-code-copied` — a block menu beside Copy
  code, and turning a table-like block into a base. — `Markdown/BlockOverlays.swift`.
- **Callout: Foldable** — `3:md-callout-types` — a callout that starts folded. — `Knowledge/EditorKnowledge.swift`.
- **After a rename: Update links / Don't update** — `3:md-rename-links` — renaming a note offers to fix the links to
  it. — the link index in `Markdown/`.
- **Tag sheet: Rename tag…, Merge tags, Remove from this note, Board view** — `3:md-tag-sheet(-phone)`,
  `3:md-tag-rename(-phone)` — act on a tag from its sheet, including nested tags. — `Knowledge/` tags.
- **Open as a page (a handwriting block)** — `3:md-ink-select` — opens the block's ink as a full page. —
  `Markdown/` handwriting blocks.
- **Present: split at level 1 headings, level 2 headings, or one scrolling slide** — `3:md-present-split` — how a note
  becomes slides. — `Slides/SlideShow.swift`.
- **Can't open a note: View as text, Convert to UTF-8** — `3:md-error(-phone)`, `3:md-encoding(-phone)` — read a broken
  or non-UTF-8 file read-only, and convert it. — `Markdown/` file loading.
- **File gone: Save again** — `3:md-file-gone` — the open note's file was deleted outside; save it back. — file watcher.
- **Conflict: Keep both, Keep mine, Take theirs** — `3:md-conflict` — a note changed here and outside at once. —
  file watcher.
- **Open a vault: summary, View file, Rename N files** — `3:md-vault-open`, `3:md-vault-warnings` — what Inkstead leaves
  alone and fixes when it opens an Obsidian vault. — `Library/` import, `Markdown/` vault handling.

## Flow 4: PDF and ePub (`Documents/DocumentSheets.swift` export today: Type, Save next to the original, Share)
- **Export: Pages (All, the chapter, With notes, Range…)** — `4:pdf-export(-phone)` — which pages to export. —
  DocumentSheets.swift.
- **Export: Include (Highlights and notes, Ink, Inserted pages, Notes as an appendix)** — `4:pdf-export(-phone)` — what
  comes along. — DocumentSheets.swift.
- **Export: Add searchable text** — `4:pdf-export(-phone)` — recognized text in the exported PDF. — DocumentSheets.swift.
- **Export: Extra margins (Keep, Fit to page, Leave out)** — `4:pdf-export(-phone)` — what happens to added margins. —
  DocumentSheets.swift.
- **Export: Protect with a password** — `4:pdf-export(-phone)` — an encrypted PDF. — DocumentSheets.swift.
- **Export: File name** — `4:pdf-export(-phone)` — name the new file before saving. — DocumentSheets.swift.
- **Password-protected PDF: Remember on this device** — `4:pdf-password(-phone)`, `4:pdf-password-wrong(-phone)` — keeps
  the PDF's password in the Keychain. — `Documents/PDFReaderUI.swift`.
- **Another app's annotations: Take over, Ask again for other pages** — `4:pdf-takeover`, `4:pdf-takeover-done` —
  make a PDF's existing marks editable here. — `Documents/PDFReaderUI.swift`.
- **Look up: Search the web** — `4:pdf-lookup(-phone)`, `4:epub-lookup(-phone)` — beside this book and my notes, opens
  the web search after asking. — `Documents/PDFReaderParts.swift`.
- **Office documents: as A PDF to read and write on, or A Markdown note** — `4:docs-office(-phone)` — the choice when
  importing a Word or Pages file. — `Documents/DocumentImport.swift`.
- **Web page: Also save as a Markdown note** — `4:docs-webpage(-phone)` — next to Web page as PDF. —
  `Documents/DocumentImport.swift`.
- **Import a copy (a PDF that is already here)** — `4:docs-duplicate(-phone)` — keep both. —
  `Documents/DocumentImport.swift`.
- **Excerpt collection: Make a note, Pick the excerpt pen** — `4:pdf-collection`, `4:pdf-collection-empty` — turn the
  collection into a note; start one with the excerpt pen. — `Documents/` excerpts.
- **ePub More: Ink notes beside the text** — `4:epub-more` — a margin to write in beside an ePub. —
  `Documents/EpubReaderScreen.swift`.

## Flow 5: Recording and search
- **Long recording: keep going or Stop recording** — `5:rec-keep-going` — asks after hours of recording. —
  `Audio/AudioRecorder.swift`.
- **Recording storage: Free up space** — `5:rec-storage`, `5:speech-models-error(-phone)` — when the device is nearly
  full. — `Audio/`, `AI/LocalModelsSection.swift`.
- **Export with transcript (a recording's menu)** — `5:recordings-menu(-phone)`, `5:transcript-export` — audio with its
  transcript in one export. — `Audio/PlayerViews.swift`.
- **Convert to text: Insert into note / Replace with text box** — `5:to-text(-phone)` — where the recognized text goes. —
  `Canvas/LassoBar.swift`.
- **Transcript options; Change language or model; Re-transcribe with another model or language** — `5:transcript`,
  `5:transcript-empty(-phone)`, `5:voice-retranscribe(-ipad)` — redo a transcript with other settings. —
  `Speech/TranscriptPanel.swift`.
- **Speech models: Pause download, More models** — `5:speech-models(-phone)`, `5:speech-first-model(-phone)` — pause a
  model download; see more models. — `Speech/` models.
- **Speech language: Detect per passage** — `5:speech-settings-lang` — a language per passage instead of one per
  recording. — `Speech/SpeechSettingsView.swift`.
- **Voice notes: Search voice notes, Message options** — `5:voice`, `5:voice-menu`, `5:voice-edit-ipad` — search and a
  menu per voice note. — `Audio/` voice notes.
- **Search: Save search (a smart folder)** — `5:search`, `5:search-save(-phone)`, `5:search-saved(-phone)` — keep a
  search in Notes. — `Search/`.
- **Search: All libraries** — `5:search`, `5:search-none` — search every library, not only the open one. — `Search/`.
- **Search filters: Folder, Tag, Date (Opened in the last 7 days, Created in…, Choose dates…), Color, Titles** —
  `5:search-filters-*` — beside the code's Kind and sources. — `Search/`.
- **Quick switcher: Create note “…”, Search everywhere for “…”, and commands (Dark theme, Export as PDF, Start
  recording, Summarize this notebook)** — `5:quick-switcher(-phone)`, `5:quick-switcher-commands`,
  `5:quick-switcher-none` — act from the switcher. — `Library/` quick switcher.

## Flow 6: Flashcards and study
- **Deck presets: order (Reviews first, New first, Mixed), rating buttons (Two, Four), Revert to defaults** —
  `6:deck-settings(-phone)`, `6:deck-revert(-phone)`, `6:study-more(-phone)` — per-preset study order and buttons. —
  `Study/` presets.
- **After a session: Review the cards you missed** — `6:summary(-phone)` — a short round of just the missed cards. —
  `Study/ReviewSession.swift`.
- **Card mark on the page: Review now** — `6:card-mark(-phone)` — review that card from its source lines. —
  `Study/` card marks.
- **Tape: Cover all, Color and pattern…** — `6:tape-peeled`, `6:tape-menu`, `6:tape-peeled-menu` — cover the peeled
  strips again; style the tape from its menu. — `Study/FlashcardPanel.swift`.
- **Handwriting can't be read: Question as text** — `6:card-maker-unread(-phone)` — type the question instead. —
  `Study/FlashcardPanel.swift`.
- **Study timer presets (Focus 25, Break 5, Long 15, Stopwatch)** — `6:timer`, `6:timer-subject`, `6:timer-run-phone`,
  `6:timer-subject-phone` — timer presets beside the code's Start study timer. — `Canvas/CanvasEditorSheets.swift`.

## Flow 7: Sync (proposed rows and pages the code doesn't have yet)
- **Move to another server** — `7:sync-on(-phone)` (Options), `7:move-server`, `7:move-progress`,
  `7:move-delete-old` (and `-phone`) — moves the library to a new inkstead-sync server, with the upload, the files that
  can't be moved, and deleting from the old server (spec 08 SYN-27). — `Sync/SyncSettingsView.swift`.
- **Device details with the fingerprint** — `7:device-this`, `7:device-other`, `7:device-galaxy`, `7:device-mac`
  (and `-phone`) — each device's kind, join date, how it syncs, what waits, and a fingerprint to compare (spec 08 SYN-07). —
  `Sync/SyncSettingsView.swift`.
- **Diagnostics › Recent notices** — `7:diagnostics(-phone)` — the sync notices of the last 30 days, each reopening as
  it was shown. — `Sync/DiagnosticsView.swift`.

## Flow 8: Settings

### PDF and ePub (`Settings/SettingsGroups.swift`, documents group; today it has only "ePub theme" and "Scroll instead of pages")
- **Text size for new books** — `8:set-documents`, `8:set-phone-documents`, `8:pick-booktext(-phone)` — the text size
  an ePub starts with the first time it opens (90, 100, 115, 130 %); each book keeps its own afterwards. —
  `Documents/EpubReaderScreen.swift` (per-book text size), SettingsGroups.swift.
- **Page turn (Scroll / Page by page) for PDFs** — `8:set-documents`, `8:set-phone-documents` — whether a PDF scrolls
  continuously or turns page by page. — `Documents/PDFReaderUI.swift`.
- **Show the page strip** — `8:set-documents`, `8:set-phone-documents` — shows or hides the thumbnail strip in the PDF
  reader by default. — `Documents/PDFReaderUI.swift`.
- **Offer to recognize text in scans** — `8:set-documents`, `8:set-phone-documents` — turns the "This looks like a
  scan. Recognize text?" prompt on or off. — `Documents/PDFReaderUI.swift`, `Scan/ScanOCR.swift`.
- **Two-finger tap in a PDF (Nothing / Undo / Show or hide the page strip)** — `8:set-documents`,
  `8:pick-pdftap(-phone)` — what a two-finger tap does in the PDF reader. — `Documents/PDFReaderUI.swift`.
- **Recognition languages** — `8:set-documents`, `8:set-ocr-languages(-phone)` — the languages used to recognize text
  in scans and photos (several at once; English and Arabic ticked). Flow 10's request. — `Scan/ScanOCR.swift`.

### Accessibility (`Settings/SettingsGroups.swift`, accessibility group)
- **Increase contrast and Reduce motion as System / On / Off** — `8:set-accessibility(-phone)` — a three-way choice
  instead of a switch, following the system by default (spec 09 UI-22). — SettingsGroups.swift, `Core/DisplayRules.swift`.
- **Colors for color blindness** — `8:set-accessibility(-phone)` — highlight and status colors told apart by more than
  hue (spec 09 UI-22). — theme tokens, `Core/DisplayRules.swift`.
- **Read recognized handwriting aloud** — `8:set-accessibility(-phone)` — VoiceOver reads a stroke's recognized text
  (spec 09 UI-20). — `Search/HandwritingQueue.swift`, the canvas accessibility elements.

### Markdown (`Settings/KnowledgeSettingsSection.swift`)
- **New notes open in (Simple / Advanced)** — `8:set-markdown(-phone)` — the editor mode every new note starts in, for
  all notes on the device, with a per-note override in More (decision 10). — KnowledgeSettingsSection.swift.
- **Write dates as: Plain date** — `8:pick-dates(-phone)` — a third choice next to Tasks plugin and Dataview that saves
  a typed date as plain text. — KnowledgeSettingsSection.swift.

### Toolbar (`Editor/ToolTray.swift`)
- **The tools in the bar as drag rows in Settings** — `8:set-toolbar(-phone)` — reorder the tools with handles (Move up
  / Move down for VoiceOver) right in Settings; the code has only "Customize toolbar…", which opens the editor. —
  ToolTray.swift, SettingsGroups.swift.

### Pen and handwriting (`Canvas/CanvasSettings.swift`)
- **Double tap: Switch to the last tool** — `8:pick-doubletap` (iPad) — a choice for Apple Pencil's double tap. —
  CanvasSettings.swift.
- **Squeeze: Show tool palette** — `8:pick-squeeze` (iPad) — a choice for Apple Pencil Pro's squeeze. —
  CanvasSettings.swift.

### Appearance (`Settings/DisplaySettingsView.swift`)
- **Eye comfort schedule: Sunset to sunrise** — `8:pick-schedule(-phone)` — a schedule choice next to fixed times
  (the code has fixed times only). — DisplaySettingsView.swift, `Core/DisplayRules.swift`.

### Privacy (`Settings/SettingsGroups.swift`, privacy group)
- **What leaves this device (a page)** — `8:set-privacy(-phone)`, `8:set-privacy-data(-phone)` — per feature (Sync, AI,
  crash reports, speech), what can leave the device and when, each opening its own settings (spec 10 PLT-13); the code
  has the row "What Inkstead collects" without a page. — SettingsGroups.swift, `AI/AIViews.swift`.
- **Encrypted notes, Lock after: When Inkstead closes** — `8:pick-enc-lockafter(-phone)` — locks encrypted notes when
  the app closes instead of after a time. — `Encryption/EncryptionSettingsView.swift`.

### Backup and export (`Settings/BackupSettingsView.swift`)
- **Export the whole library (row in Backup and export)** — `8:set-backup(-phone)`, `8:set-backup-off(-phone)`,
  `8:export-library(-phone)`, `8:export-progress(-phone)` — one file with every note and its history, from Settings; the
  code has "Export library as .zip" in the folder screen only. — BackupSettingsView.swift, `Library/FolderScreen.swift`.
- **Export as an encrypted .zip.age** — `8:export-library(-phone)` — the same export locked with a password you choose
  (spec 08 SYN-21). — BackupSettingsView.swift, `Library/FolderScreen.swift`.

### Wording that differs from the code (not new rows)
- General: "Show the welcome again" for the code's "Start the welcome tour again" (`FirstRun.showAgain`), flow 11's
  request — `8:set-general(-phone)`.
- Pen: "Held finger" for the code's "Finger held" — `8:set-pen(-phone)`.
- Lasso and objects: "Snap objects to the grid" for the code's "Snap to template grid" — `8:set-lasso(-phone)`.

## Flow 9: Tasks
- **Show in todo.txt** — `9:task-panel-typed`, `9:task-sheet` — open a task's line in its todo.txt. —
  `Tasks/TextFileScreens.swift`.
- **todo.txt list: Group, sort and filter (Due date, File order, a project only), Change file…** —
  `9:todotxt-list(-phone)`, `9:todotxt-filter(-phone)` — how a todo.txt list is ordered and which file it shows. —
  `Tasks/TextFileScreens.swift`.
- **Create todo.txt / Use another folder** — `9:todotxt-create(-phone)` — when no todo.txt exists yet. —
  `Tasks/TextFileScreens.swift`.
- **calendar.txt: Go to today, Go to a date…, month view** — `9:caltxt-more(-phone)`, `9:caltxt-month(-phone)`,
  `9:today-more(-phone)` — move around the calendar file. — `Tasks/TextFileScreens.swift`.
- **Today: Show events from Calendar, Open calendar.txt** — `9:today-more(-phone)` — the system calendar's events on
  Today, and the file behind it. — `Planner/PlannerCalendar.swift`.
- **Checklist menu: Uncheck all, Delete checked items, Copy as text** — `9:checklist-menu(-phone)` — act on a whole
  checklist. — `Tasks/NotebookTasks.swift`.

## Flow 10: Scanning
- **Capture: Manual (besides automatic)** — `10:scan-camera(-phone)` — take each page by hand. —
  `Scan/DocumentScanner.swift`.
- **Filter: Grayscale** — `10:scan-camera-filter(-phone)`, `10:scan-review`, `10:scan-filter-phone` — next to Color and
  Black and white. — `Scan/ScanModel.swift`.
- **Recognition languages for the scan** — `10:save-languages(-phone)` — the languages used for this scan's text (the
  same list as flow 8's Recognition languages). — `Scan/ScanOCR.swift`.
- **Saving failed: Pick another folder** — `10:save-error(-phone)` — when the chosen folder can't be written. —
  `Scan/ScanSave.swift`.
- **Recognition paused on low battery: Resume now** — `10:scan-ocr-battery(-phone)` — continue recognizing anyway. —
  `Scan/ScanOCR.swift`.

## Flow 11: Onboarding
- **Language on the welcome screen** — `11:welcome`, `11:welcome-language(-phone)` — change the app's language before
  starting. — `App/FirstRunView.swift`.

## Flow 12: Ink tools and live math
- **Held finger: Per tool, When the finger is held, Show what the pen does** — `12:f12-settings(-phone)` — what a held
  finger does for each tool, and a hint on the page. — `Canvas/CanvasSettings.swift`.
- **Live math: Previous answer / Next answer** — `12:f12-card(-phone)`, `12:f12-card-t(-phone)`, `12:f12-card-v` — step
  through a result's answers. — `Math/MathSheet.swift`.
- **Live math: correct a recognized value (Value of t)** — `12:f12-correct(-phone)` — fix one symbol's reading. —
  `Math/MathSheet.swift`.
- **Math settings: answer pen color** — `12:f12-math-settings(-phone)`, `12:f12-toggle(-phone)` — the color answers
  are written in. — `Math/`.
- **Solve: Insert result** — `12:f12-recognize-result(-phone)` — write the solved value on the page. —
  `Math/MathSheet.swift`.

## Flow 13: Export (`Canvas/CanvasSheets.swift`; today: All pages / This page, Layers, Include tape, Make PDF, Share PDF)
- **Format: Images (one PNG per page)** — `13:export-images(-phone)` — exports the chosen pages as images. —
  CanvasSheets.swift.
- **Format: Inkstead notebook (the file itself)** — `13:export-nb(-phone)` — exports the notebook file with its audio
  and history. — CanvasSheets.swift.
- **Choose pages…** — `13:export(-phone)`, `13:export-page(-phone)` — a page range besides All pages and This page. —
  CanvasSheets.swift.
- **Include: Page template** — `13:export(-phone)`, `13:export-images(-phone)` — keep or drop the lines and grid. —
  CanvasSheets.swift.
- **Include: Links and bookmarks** — `13:export(-phone)` — a switch; the code always turns the outline into bookmarks. —
  CanvasSheets.swift.
- **Include: Recognized text** — `13:export(-phone)` — adds the recognized handwriting so the PDF can be searched. —
  CanvasSheets.swift, `Search/HandwritingQueue.swift`.
- **Include: Hidden layers** — `13:export(-phone)`, `13:export-images(-phone)` — exports layers that are hidden on
  the page. — CanvasSheets.swift (Layers).
- **Include: Recordings** — `13:export-nb(-phone)` — keeps the audio linked to the pages in the notebook file. —
  CanvasSheets.swift.
- **Include: Version history (named versions only)** — `13:export-nb(-phone)` — keeps the named versions in the
  notebook file. — CanvasSheets.swift, version history.
- **Size estimate on the button area** — all `13:export*` sheets — the file size updates as options change. —
  CanvasSheets.swift.

## Flow 13: Other
- **Workspace: Scroll together (side by side), Close all tabs, Group notes** — `13:ws-split-menu`, `13:ws-tabs-all`,
  `13:ws-many-tabs` — link the scrolling of two panes; close every tab; group tabs. —
  `Core/CoreAdapter+Workspace.swift`, `Library/TabletRootView.swift`.
- **Version history: Make a copy** — `13:version-more(-phone)` — a version becomes a new notebook. —
  `History/VersionHistorySheet.swift`.
- **Share menu: Copy link to this item, Export this page…** — `13:share-menu(-phone)` — a link to the notebook, note or
  PDF; export only the current page. — share menu, `Canvas/CanvasSheets.swift`.
- **Errors: Copy details; many errors: View list, Try these again** — `13:error-details(-phone)`,
  `13:error-many(-phone)`, `13:error-list(-phone)` — copy an error's details; retry a group of failures. —
  `Core/ErrorText.swift`.
- **Storage full: Free up space, Inkstead's cache, Largest items** — `13:storage-full(-phone)`,
  `13:storage-cleared(-phone)`, `13:export-failed(-phone)` — what takes space and clearing the cache. — storage.
- **Picture in Picture for a video** — `13:pip`, `13:pip-window`, `13:pip-unsupported` — keep a video playing above
  the notes. — media playback.
- **Share extension: Save to, Add to a note…** — `13:share-in(-phone)` — choose where shared content lands. — a share
  extension target.
- **Home-screen icon actions: New handwritten note, New voice note** — `13:icon-actions` — quick actions on the app
  icon. — `App/` quick actions.
- **Quick capture: Move to a folder** — `13:quick-capture-phone`, `13:quick-type-phone`, `13:quick-photo-phone` — file a
  quick note right away. — `Capture/QuickCapture.swift`.

## Status on main, 8 December 2026 (`7bc972d5c` — 1.0 RC1)

All active 1.0 rows are **built and merged on `main`** for both **Apple (116/116 plus M12 `UI-27`/`UI-28` in `#1090`)** and **Android (114/114; the two Apple Pencil rows are n/a on Android)**, and all RustSec advisories in `core/` and `sync-server/` are resolved (`#1089`). HarmonyOS NEXT (`harmony/`, `core/crates/inkstead-ohos/`) is paused/deferred by the owner and kept intact for later resumption.

**One Android build, 11 December 2026 (PLT-03).** Android now ships one build for Google Play, F-Droid, BOOX and Huawei without ML Kit or any Google Play services. Rows that need a handwriting or text recognizer are built but stay hidden on Android until the core's own engine exists (AUD-12, DOC-13, deferred): flow 5 Convert to text, flow 8 Offer to recognize text in scans and Recognition languages, flow 10 Recognition languages for the scan and Recognition paused on low battery, flow 12 Live math from handwriting (Math still works with the downloaded math model), flow 13 Include: Recognized text (works with text recognized on another device). Flow 10 Capture is manual only on Android (Inkstead's camera).

### Merged parity PRs since the 29 November 2026 audit

| Area / Flow | Core | Apple | Android |
|---|---|---|---|
| App Lock hardening | — | `#1064` | `#1058` |
| Core Windows CRDT/USN, `.zip.age`, History copy, Graph filters, Tags & Saved searches, Flow 7 Sync | `#1059`, `#1060`, `#1061`, `#1063`, `#1071` | `#1070`, `#1072`, `#1074` | `#1073`, `#1075` |
| Flow 1 Library, Import & Flow 11 Welcome language | — | `#1065`, `#1077` | `#1068`, `#1081` |
| Flow 3 Markdown (embeds, templates, code/callout, rename links, encoding/conflict/vault, tags) | `#1061`, `#1063` | `#1066`, `#1070`, `#1072` | `#1062`, `#1073`, `#1075` |
| Flow 4 PDF & ePub (password Keychain/Keystore, look up web, Office/Web/duplicate import, excerpts, ePub ink margin, external PDF takeover, full PDF export) | — | `#1080`, `#1082`, `#1084` | `#1086`, `#1087` |
| Flow 5 Recording, Speech, Search filters, Quick switcher & All libraries | `#1063` | `#1077`, `#1080`, `#1084` | `#1083`, `#1087` |
| Flow 6 Flashcards/Study & Flow 9 Tasks (`todo.txt`, `calendar.txt`, Today, checklists) | — | `#1067` | `#1079` |
| Flow 8 Settings (Documents, Accessibility, Markdown, Toolbar, Appearance, Privacy, Backup/Export) | `#1060` | `#1065`, `#1070` | `#1069`, `#1073` |
| Flow 10 Scanning & Flow 12 Ink tools / Live math | — | `#1076` | `#1081` |
| Flow 2 & Flow 13 Export, Workspace, Share, Errors, Storage, PiP, Share extension, Home actions & Quick capture | `#1061` | `#1078`, `#1080`, `#1082`, `#1085` | `#1086`, `#1087` |
| RustSec dependency security upgrades (`core/` + `sync-server/`) & Apple M12 completion (`UI-27`/`UI-28`) | `#1089` | `#1090` | — |

- Verified on `7bc972d5c` (1.0 RC1): Rust `core/` 1,605/1,605 + `sync-server/` 26/26 passing (`cargo fmt`, `cargo clippy -- -D warnings`, `cargo audit` 0 vulnerabilities); Apple full `InksteadTests` 1,243/1,243 passing + `touch-replay.sh` 10/10 + Release Candidates (arm64 270 MB, sim 272 MB) live-verified on iPad (`Inkstead 1025 iPad Air 11`) and iPhone (`Inkstead 1016 Release gate`) with 0 crashes (TestFlight build 3 staged for upload approval; 8 partial `InksteadUITests` failures tracked); Android Release Candidate APK (`app-release.apk`, 287.4 MB, R8/ProGuard) + `lintDebug`/`lintVitalRelease` 0 errors + 422/422 unit tests passing + live-verified on Tablet (`Inkstead_Pixel_Tablet_API_36`) and Phone (`Inkstead_Pixel_9_API_36`) with 0 crashes; all 13 repo-root token/element/design/skip gates green.

---

## Historical baseline snapshot, 29 November 2026

Checked against origin/main (7ce00621f and later) on all three platforms, by searching each row's text, key words and screens in `apple/`, `android/` and `harmony/`. **Built** means the control is there and does what the row says; **partly** names what is missing. Evidence is a file and line on main, or a PR. The two Apple Pencil rows are n/a on Android and HarmonyOS. Sizes: S under a day, M one to three days, L more.

Updated after each merge since then: #975 (HarmonyOS flow 8, 11 rows built and 1 still partly; checked on main at cfc9f90ee, corrected on 30 November).

**116 rows: 8 built on every platform that has them, 108 not built (or only partly built) on at least one platform** (46 S, 50 M, 12 L). By platform, rows with something missing: Apple 88, Android 102, HarmonyOS 92.

### Not built

| Flow | Row | Platforms | Size |
|---|---|---|---|
| 1 | **Clear Recent** | Apple, Android, HarmonyOS | S |
| 1 | **New in this folder / Move here (empty folder)** | Apple (partly), Android (partly) | S |
| 1 | **Add library… / Manage libraries… in switcher** | HarmonyOS (partly) | S |
| 1 | **Name clash: Use "Biology (2)" / Choose another name** | Android (partly) | S |
| 1 | **Import duplicates: Import anyway / Do the same for the other N** | Apple, Android, HarmonyOS | M |
| 1 | **Password-protected .zip: I don't know it** | Apple, Android, HarmonyOS | M |
| 1 | **Import progress: Stop import, Show progress, Decide** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 1 | **I only have PDFs** | Apple, Android, HarmonyOS | S |
| 2 | **Editor export: Format, Page template, Links and bookmarks, Hidden layers** | Apple (partly), Android (partly), HarmonyOS (partly) | L |
| 3 | **Insert › Embed a note or file** | Apple, Android, HarmonyOS | S |
| 3 | **Embed actions: Edit here, Create heading, Show pictures** | Apple, Android, HarmonyOS | M |
| 3 | **Graph filters: daily notes, handwriting pages, PDFs and files** | Apple, Android, HarmonyOS | M |
| 3 | **Template gallery built-ins (Daily note, Cornell, Meeting, Book notes, Weekly review, Project)** | Apple (partly), Android, HarmonyOS | M |
| 3 | **Start blank / Save this note as a template** | Apple, Android, HarmonyOS | S |
| 3 | **Code block: Block options, Make a base instead** | Apple, Android, HarmonyOS | M |
| 3 | **Callout: Foldable** | Apple (partly), Android (partly), HarmonyOS (partly) | S |
| 3 | **After a rename: Update links / Don't update** | Apple (partly), Android (partly), HarmonyOS (partly) | S |
| 3 | **Tag sheet: Rename tag…, Merge tags, Remove from this note, Board view** | Apple, Android, HarmonyOS | L |
| 3 | **Open as a page (handwriting block)** | Apple, Android, HarmonyOS | M |
| 3 | **Present: split at H1 / H2 / one scrolling slide** | Apple, Android, HarmonyOS | M |
| 3 | **Can't open a note: View as text, Convert to UTF-8** | Apple, Android, HarmonyOS | M |
| 3 | **File gone: Save again** | Apple, Android, HarmonyOS | M |
| 3 | **Conflict: Keep both, Keep mine, Take theirs** | Apple, Android, HarmonyOS | L |
| 3 | **Open a vault: summary, View file, Rename N files** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 4 | **Export: Pages (All, the chapter, With notes, Range…)** | Apple, Android, HarmonyOS | M |
| 4 | **Export: Include (Highlights and notes, Ink, Inserted pages, Notes as an appendix)** | Apple, Android, HarmonyOS | M |
| 4 | **Export: Add searchable text** | Apple, Android, HarmonyOS | L |
| 4 | **Export: Extra margins (Keep, Fit to page, Leave out)** | Apple, Android, HarmonyOS | M |
| 4 | **Export: Protect with a password** | Apple, Android, HarmonyOS | M |
| 4 | **Export: File name** | Apple, Android, HarmonyOS | S |
| 4 | **Password-protected PDF: Remember on this device** | Android, HarmonyOS | M |
| 4 | **Another app's annotations: Take over, Ask again for other pages** | Apple, Android, HarmonyOS | L |
| 4 | **Look up: Search the web** | Android (partly), HarmonyOS (partly) | M |
| 4 | **Office documents: A PDF or A Markdown note** | Apple, Android, HarmonyOS | M |
| 4 | **Web page: Also save as a Markdown note** | Apple (partly), Android (partly), HarmonyOS (partly) | S |
| 4 | **Import a copy (a PDF already here)** | Apple, Android, HarmonyOS | M |
| 4 | **Excerpt collection: Make a note, Pick the excerpt pen** | Android, HarmonyOS | S |
| 4 | **ePub More: Ink notes beside the text** | Apple, Android, HarmonyOS | L |
| 5 | **Long recording: keep going or Stop recording** | Android, HarmonyOS | S |
| 5 | **Recording storage: Free up space** | Apple (partly), Android, HarmonyOS | S |
| 5 | **Export with transcript (a recording's menu)** | Android, HarmonyOS | M |
| 5 | **Convert to text: Insert into note / Replace with text box** | Apple (partly), Android, HarmonyOS | M |
| 5 | **Transcript options; Change language or model; Re-transcribe** | Android (partly), HarmonyOS (partly) | M |
| 5 | **Speech models: Pause download, More models** | Apple (partly), Android (partly), HarmonyOS | M |
| 5 | **Speech language: Detect per passage** | Android (partly), HarmonyOS (partly) | S |
| 5 | **Voice notes: Search voice notes, Message options** | Apple (partly), Android (partly), HarmonyOS (partly) | S |
| 5 | **Search: Save search (a smart folder)** | Apple, Android, HarmonyOS | L |
| 5 | **Search: All libraries** | Apple, Android, HarmonyOS | L |
| 5 | **Search filters: Folder, Tag, Date, Color, Titles** | Apple, Android (partly), HarmonyOS (partly) | M |
| 5 | **Quick switcher: Create note, Search everywhere, commands** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 6 | **Deck presets: order, rating buttons, Revert to defaults** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 6 | **Card mark on the page: Review now** | Apple, Android, HarmonyOS | M |
| 6 | **Tape: Cover all, Color and pattern…** | Apple (partly) | S |
| 6 | **Handwriting can't be read: Question as text** | Apple (partly), Android, HarmonyOS | S |
| 6 | **Study timer presets (Focus 25, Break 5, Long 15, Stopwatch)** | Apple (partly), Android (partly), HarmonyOS (partly) | S |
| 7 | **Move to another server** | Apple, Android, HarmonyOS | L |
| 7 | **Device details with the fingerprint** | Apple, Android, HarmonyOS | M |
| 7 | **Diagnostics › Recent notices** | Apple, Android, HarmonyOS | M |
| 8 | **Text size for new books** | Apple, Android | S |
| 8 | **Page turn (Scroll / Page by page) for PDFs** | Apple, Android | M |
| 8 | **Show the page strip** | Apple, Android | S |
| 8 | **Offer to recognize text in scans** | Apple, Android | S |
| 8 | **Two-finger tap in a PDF (Nothing / Undo / Show or hide the page strip)** | Apple, Android | S |
| 8 | **Recognition languages** | Apple (partly), Android, HarmonyOS | M |
| 8 | **Increase contrast and Reduce motion as System / On / Off** | Android (partly) | S |
| 8 | **Colors for color blindness** | Android | M |
| 8 | **Read recognized handwriting aloud** | Android (partly) | S |
| 8 | **Write dates as: Plain date** | Apple, Android | S |
| 8 | **Tools in the bar as drag rows in Settings** | Android (partly) | S |
| 8 | **Eye comfort schedule: Sunset to sunrise** | Android | S |
| 8 | **What leaves this device (a page)** | Android (partly) | S |
| 8 | **Export the whole library (row in Backup and export)** | Android (partly), HarmonyOS (partly) | S |
| 8 | **Export as an encrypted .zip.age** | Apple, Android, HarmonyOS | M |
| 9 | **Show in todo.txt** | Apple (partly) | S |
| 9 | **todo.txt list: Group, sort and filter, Change file…** | Apple, Android (partly), HarmonyOS (partly) | M |
| 9 | **Create todo.txt / Use another folder** | Apple, Android, HarmonyOS | S |
| 9 | **calendar.txt: Go to today, Go to a date…, month view** | Apple (partly), Android (partly), HarmonyOS (partly) | S |
| 9 | **Today: Show events from Calendar, Open calendar.txt** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 9 | **Checklist menu: Uncheck all, Delete checked items, Copy as text** | Apple, HarmonyOS (partly) | S |
| 10 | **Capture: Manual (besides automatic)** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 10 | **Recognition languages for the scan** | Apple (partly), Android (partly), HarmonyOS | S |
| 10 | **Saving failed: Pick another folder** | Apple, Android, HarmonyOS | S |
| 10 | **Recognition paused on low battery: Resume now** | Apple, Android, HarmonyOS | M |
| 11 | **Language on the welcome screen** | Android, HarmonyOS | S |
| 12 | **Held finger: Per tool, When the finger is held, Show what the pen does** | Android (partly), HarmonyOS (partly) | S |
| 12 | **Live math: Previous answer / Next answer** | HarmonyOS | S |
| 12 | **Live math: correct a recognized value (Value of t)** | Apple, Android, HarmonyOS | M |
| 12 | **Math settings: answer pen color** | Apple, HarmonyOS | S |
| 12 | **Solve: Insert result** | Android, HarmonyOS | S |
| 13 Export | **Format: Images (one PNG per page)** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 13 Export | **Format: Inkstead notebook (the file itself)** | Apple, Android, HarmonyOS | L |
| 13 Export | **Choose pages…** | Apple, Android, HarmonyOS | S |
| 13 Export | **Include: Page template** | Apple, Android, HarmonyOS | M |
| 13 Export | **Include: Links and bookmarks** | Apple, Android, HarmonyOS | S |
| 13 Export | **Include: Recognized text** | Apple, Android, HarmonyOS | M |
| 13 Export | **Include: Hidden layers** | Apple (partly), Android (partly), HarmonyOS (partly) | S |
| 13 Export | **Include: Recordings** | Apple, Android, HarmonyOS | M |
| 13 Export | **Include: Version history (named versions only)** | Apple, Android, HarmonyOS | M |
| 13 Export | **Size estimate on the button area** | Apple, Android, HarmonyOS | M |
| 13 Other | **Workspace: Scroll together, Close all tabs, Group notes** | Apple, Android, HarmonyOS | L |
| 13 Other | **Version history: Make a copy** | Apple, Android, HarmonyOS | M |
| 13 Other | **Share menu: Copy link to this item, Export this page…** | Apple, Android, HarmonyOS | M |
| 13 Other | **Errors: Copy details; View list, Try these again** | Apple, Android, HarmonyOS | M |
| 13 Other | **Storage full: Free up space, Inkstead's cache, Largest items** | Apple, Android, HarmonyOS | L |
| 13 Other | **Picture in Picture for a video** | Apple, Android, HarmonyOS | M |
| 13 Other | **Share extension: Save to, Add to a note…** | Apple (partly), Android (partly), HarmonyOS (partly) | M |
| 13 Other | **Home-screen icon actions: New handwritten note, New voice note** | Apple, Android (partly), HarmonyOS (partly) | S |
| 13 Other | **Quick capture: Move to a folder** | Apple, Android, HarmonyOS | S |

### Every row

| Flow | Row | Apple | Android | HarmonyOS | Size if not built |
|---|---|---|---|---|---|
| 1 | **Clear Recent** | not built (Recent strip has no clear control, `apple/Inkstead/Library/FolderScreen.swift:396`) | not built | not built | S |
| 1 | **New in this folder / Move here (empty folder)** | partly: New in this folder and Import are there, Move here is missing `apple/Inkstead/Library/FolderScreen.swift:462` | partly: New in this folder and Import are there, Move here is missing `android/app/src/main/java/org/inkstead/app/ui/LibraryScreen.kt:470` | built `harmony/entry/src/main/ets/components/LibraryView.ets:556` (Move here at :1130) | S |
| 1 | **Add library… / Manage libraries… in switcher** | built `apple/Inkstead/Collaboration/PresenceViews.swift:45` (Manage at :57; PR #753) | built `android/app/src/main/java/org/inkstead/app/ui/RailHeader.kt:162` (Manage at :181) | partly: Manage libraries… is there, Add library… is missing `harmony/entry/src/main/ets/components/Sidebar.ets:282` | S |
| 1 | **Name clash: Use "Biology (2)" / Choose another name** | built `apple/Inkstead/Library/FolderScreen.swift:233` (rename; `Library/NewFolderSheet.swift:77`, `Library/LibraryNaming.swift:43`) | partly: a new folder silently becomes "(2)"; no clash dialog with Use / Choose another name `android/app/src/main/java/org/inkstead/app/ink/InkCore.kt:212` | built `harmony/entry/src/main/ets/components/LibraryView.ets:2465` | S |
| 1 | **Import duplicates: Import anyway / Do the same for the other N** | not built | not built | not built | M |
| 1 | **Password-protected .zip: I don't know it** | not built (only "how to remove the password" help for encrypted sources, `apple/Inkstead/Library/ImportFlowModel.swift:256`) | not built | not built | M |
| 1 | **Import progress: Stop import, Show progress, Decide** | partly: Stop import and the sidebar's "Importing, 62%" are there; no Show progress to reopen the import, no Decide for questions mid-way `apple/Inkstead/Library/ImportSheet.swift:714`, `apple/Inkstead/Sync/SyncStatusViews.swift:152` | partly: no Stop import, no Show progress banner (the import only comes back when Import is opened again), no Decide `android/app/src/main/java/org/inkstead/app/ui/ImportSheet.kt:323` | partly: Stop import and the "how far it got" banner are there; no Show progress, no Decide `harmony/entry/src/main/ets/components/ImportSheet.ets:1389` | M |
| 1 | **I only have PDFs** | not built | not built | not built | S |
| 2 | **Editor export: Format, Page template, Links and bookmarks, Hidden layers** | partly: only All pages / This page, a Layers picker (hidden layers can be ticked) and Include tape; no Format, Page template or Links and bookmarks `apple/Inkstead/Canvas/CanvasSheets.swift:378` | partly: same (pages, Layers checkboxes, tape); no Format, Page template or Links and bookmarks `android/app/src/main/java/org/inkstead/app/canvas/CanvasDialogs.kt:260` | partly: same (pages, Layers, tape); no Format, Page template or Links and bookmarks `harmony/entry/src/main/ets/canvas/InsertSheets.ets:388` | L |
| 3 | **Editor: Simple / Advanced per note, Use for every note** | built `apple/Inkstead/Markdown/SimpleFormattingBar.swift:155`, `apple/Inkstead/Markdown/MarkdownEditorView.swift:311` (PR #789) | built `android/app/src/main/java/org/inkstead/app/markdown/SimpleEditor.kt:210`, `android/app/src/main/java/org/inkstead/app/markdown/MarkdownEditorScreen.kt:1392` | built `harmony/entry/src/main/ets/markdown/SimpleEditor.ets:203` (port of #343) | - |
| 3 | **Simple editor's Text style (Aa)** | built `apple/Inkstead/Markdown/SimpleFormattingBar.swift:107` (Bold and List are on the same bar) | built `android/app/src/main/java/org/inkstead/app/markdown/SimpleEditor.kt:147` | built `harmony/entry/src/main/ets/markdown/SimpleEditor.ets:55` | - |
| 3 | **Insert › Embed a note or file** | not built (Insert has callouts, math, table and other blocks; no embed item, `apple/Inkstead/Knowledge/EditorKnowledge.swift:41`) | not built | not built | S |
| 3 | **Embed actions: Edit here, Create heading, Show pictures** | not built | not built | not built | M |
| 3 | **Graph filters: daily notes, handwriting pages, PDFs and files** | not built (only Missing, Tags, Folders and Depth, `apple/Inkstead/Markdown/NoteGraphPanel.swift:119`) | not built | not built | M |
| 3 | **Template gallery built-ins (Daily note, Cornell, Meeting, Book notes, Weekly review, Project)** | partly: the gallery only lists the templates folder; Lab report, Lecture notes, Meeting and Weekly review exist only as seeded sample-library files; no built-in Daily note, Book notes or Project `apple/Inkstead/Library/LibraryStore.swift:877`, `apple/Inkstead/Knowledge/TemplateGallery.swift:342` | not built (gallery shows Blank plus the templates folder, `android/app/src/main/java/org/inkstead/app/knowledge/TemplateGalleryUi.kt:253`) | not built (`harmony/entry/src/main/ets/knowledge/Flow3Logic.ets:488`) | M |
| 3 | **Start blank / Save this note as a template** | not built (empty state only says "Put notes in the … folder", `apple/Inkstead/Knowledge/TemplateGallery.swift:349`) | not built | not built | S |
| 3 | **Code block: Block options, Make a base instead** | not built (Copy code only, `apple/Inkstead/Markdown/BlockOverlays.swift:765`) | not built | not built (Copy code only, `harmony/entry/src/main/ets/markdown/MarkdownEditor.ets:1503`) | M |
| 3 | **Callout: Foldable** | partly: `> [!x]-` callouts render folded and toggle, but the callout picker has no Foldable option `apple/Inkstead/Knowledge/EditorKnowledge.swift:117`, `apple/Inkstead/Markdown/RichBlockStyling.swift:448` | partly: collapsed callouts render; no Foldable option when inserting `android/app/src/main/java/org/inkstead/app/markdown/RichBlocks.kt:596` | partly: fold state is parsed and rendered; no Foldable option in the callout menu `harmony/entry/src/main/ets/markdown/BlockModel.ets:232`, `harmony/entry/src/main/ets/markdown/MarkdownEditor.ets:1537` | S |
| 3 | **After a rename: Update links / Don't update** | partly: links are always updated, then a toast "N links updated" with Undo; no choice `apple/Inkstead/Markdown/MarkdownEditorModel.swift:636` | partly: links are always updated, then a notice with Undo; no choice `android/app/src/main/java/org/inkstead/app/markdown/MarkdownEditorScreen.kt:553` | partly: links are always updated, then a toast; no choice and no Undo `harmony/entry/src/main/ets/markdown/MarkdownEditor.ets:3412` | S |
| 3 | **Tag sheet: Rename tag…, Merge tags, Remove from this note, Board view** | not built (the tag sheet only lists the tagged items, `apple/Inkstead/Markdown/MarkdownEditorView.swift:274`) | not built | not built | L |
| 3 | **Open as a page (handwriting block)** | not built | not built | not built | M |
| 3 | **Present: split at H1 / H2 / one scrolling slide** | not built | not built | not built | M |
| 3 | **Can't open a note: View as text, Convert to UTF-8** | not built | not built | not built | M |
| 3 | **File gone: Save again** | not built | not built | not built | M |
| 3 | **Conflict: Keep both, Keep mine, Take theirs** | not built (Keep mine exists only for web-note refresh, `apple/Inkstead/Documents/WebNote.swift:214`) | not built (other devices' edits are merged automatically, `android/app/src/main/java/org/inkstead/app/library/NoteSession.kt:60`) | not built | L |
| 3 | **Open a vault: summary, View file, Rename N files** | partly: the import report shows what was left out (.obsidian settings, trash, plugins); no View file, no Rename N files, and only on import, not when opening a vault `apple/Inkstead/Library/ExchangeViews.swift:436` | partly: same import findings; no View file or Rename N files `android/app/src/main/java/org/inkstead/app/ui/ExchangeUi.kt:204` | partly: same import findings; no View file or Rename N files `harmony/entry/src/main/ets/components/ImportReportView.ets:53` | M |
| 4 | **Export: Pages (All, the chapter, With notes, Range…)** | not built (sheet has only Type + Save next to the original) `apple/Inkstead/Documents/DocumentSheets.swift:392` | not built `android/app/src/main/java/org/inkstead/app/reader/PdfSheets.kt:118` | not built `harmony/entry/src/main/ets/document/PdfReader.ets:1636` | M |
| 4 | **Export: Include (Highlights and notes, Ink, Inserted pages, Notes as an appendix)** | not built `apple/Inkstead/Documents/DocumentSheets.swift:358` | not built `android/app/src/main/java/org/inkstead/app/reader/PdfSheets.kt:122` | not built `harmony/entry/src/main/ets/document/PdfReader.ets:1636` | M |
| 4 | **Export: Add searchable text** | not built | not built | not built | L |
| 4 | **Export: Extra margins (Keep, Fit to page, Leave out)** | not built | not built | not built | M |
| 4 | **Export: Protect with a password** | not built | not built | not built | M |
| 4 | **Export: File name** | not built (fixed name "(annotated).pdf") `apple/Inkstead/Documents/DocumentSheets.swift:468` | not built | not built | S |
| 4 | **Password-protected PDF: Remember on this device** | built `apple/Inkstead/Documents/DocumentReaderScreen.swift:265` (Keychain at :342) | not built (there is no PDF password prompt at all) | not built (there is no PDF password prompt at all) | M |
| 4 | **Another app's annotations: Take over, Ask again for other pages** | not built | not built | not built | L |
| 4 | **Look up: Search the web** | built (PDF and ePub) `apple/Inkstead/Documents/LookUpCard.swift:95`, ePub `apple/Inkstead/Documents/EpubReaderScreen.swift:805` | partly: PDF only, no Look up in the ePub reader `android/app/src/main/java/org/inkstead/app/reader/PdfSheets.kt:489` | partly: PDF only, no Look up in the ePub reader `harmony/entry/src/main/ets/document/PdfReader.ets:1082` | M |
| 4 | **Office documents: A PDF or A Markdown note** | not built (Office files always become a PDF) `apple/Inkstead/Documents/DocumentImport.swift:354` | not built `android/app/src/main/java/org/inkstead/app/document/OfficeImport.kt` | not built `harmony/entry/src/main/ets/document/OfficeImport.ets` | M |
| 4 | **Web page: Also save as a Markdown note** | partly: you pick note OR PDF, not both `apple/Inkstead/Documents/DocumentImport.swift:507` | partly: you pick note OR PDF, not both `android/app/src/main/java/org/inkstead/app/document/WebNote.kt:300` | partly: you pick note OR PDF, not both `harmony/entry/src/main/ets/document/WebPageSheet.ets:127` | S |
| 4 | **Import a copy (a PDF already here)** | not built (no duplicate check) | not built | not built | M |
| 4 | **Excerpt collection: Make a note, Pick the excerpt pen** | built `apple/Inkstead/Documents/PDFExcerptViews.swift:181`, `:195` | not built (the collection panel has neither button) `android/app/src/main/java/org/inkstead/app/reader/ReaderFlow4bViews.kt:340` | not built (the collection sheet has neither button) `harmony/entry/src/main/ets/document/PdfReader.ets:1182` | S |
| 4 | **ePub More: Ink notes beside the text** | not built (the iPhone menu only says "Ink notes beside the text are on iPad."; the iPad has no such control) `apple/Inkstead/Documents/EpubReaderScreen.swift:1012` | not built | not built | L |
| 5 | **Long recording: keep going or Stop recording** | built `apple/Inkstead/Audio/RecordingController.swift:291`, `apple/Inkstead/Audio/EditorAudioViews.swift:211` | not built | not built | S |
| 5 | **Recording storage: Free up space** | partly: the recording toast is built; the speech-model download error has no Free up space `apple/Inkstead/Audio/EditorAudioViews.swift:73` | not built (low-storage alert offers only Record anyway/Cancel) `android/app/src/main/java/org/inkstead/app/audio/EditorAudio.kt:525` | not built | S |
| 5 | **Export with transcript (a recording's menu)** | built `apple/Inkstead/Audio/PlayerViews.swift:719` | not built (only Export audio) `android/app/src/main/java/org/inkstead/app/audio/AudioUi.kt:1058` | not built (no export in the recordings panel) `harmony/entry/src/main/ets/audio/AudioPanel.ets:296` | M |
| 5 | **Convert to text: Insert into note / Replace with text box** | partly: always replaces the ink with a text box; no Insert into note choice `apple/Inkstead/Editor/NotebookEditorModel+Flow2.swift:250` | not built (no Convert to text on the lasso menu) `android/app/src/main/java/org/inkstead/app/canvas/CanvasBars.kt:301` | not built `harmony/entry/src/main/ets/editor/NotebookEditor.ets:4895` | M |
| 5 | **Transcript options; Change language or model; Re-transcribe** | built `apple/Inkstead/Speech/TranscriptPanel.swift:232`, `:349`, `apple/Inkstead/Speech/VoiceNoteSheets.swift:20` | partly: no re-transcribe with another model (only another language, voice notes only) `android/app/src/main/java/org/inkstead/app/speech/TranscriptSheet.kt:309`, `android/app/src/main/java/org/inkstead/app/speech/VoiceNotesScreen.kt:480` | partly: only Transcribe again with the same settings; no Transcript options, Change language or model, or other model/language `harmony/entry/src/main/ets/speech/VoiceNotesView.ets:465` | M |
| 5 | **Speech models: Pause download, More models** | partly: More models is built; downloads can only be stopped, not paused `apple/Inkstead/Speech/FirstSpeechModelSheet.swift:58`, `apple/Inkstead/Speech/SpeechSettingsView.swift:199` | partly: More models is built; Stop only, no Pause `android/app/src/main/java/org/inkstead/app/speech/FirstModelSheet.kt:153`, `android/app/src/main/java/org/inkstead/app/speech/SpeechSettingsSection.kt:194` | not built (no first-model sheet/More models; Stop only) `harmony/entry/src/main/ets/speech/SpeechSettingsSection.ets:343` | M |
| 5 | **Speech language: Detect per passage** | built `apple/Inkstead/Speech/SpeechSettings.swift:169` | partly: the core detects language per piece (`core/crates/inkstead-core/src/speech/engine.rs:42`), but the option is labelled "Detect automatically" `android/app/src/main/java/org/inkstead/app/speech/SpeechSettingsSection.kt:58` | partly: same, labelled "Detect automatically" `harmony/entry/src/main/ets/speech/SpeechSettingsSection.ets:565` | S |
| 5 | **Voice notes: Search voice notes, Message options** | partly: Message options is built; no Search voice notes `apple/Inkstead/Speech/VoiceNotesScreen.swift:462` | partly: message actions are built; no search `android/app/src/main/java/org/inkstead/app/speech/VoiceNotesScreen.kt:470` | partly: More menu is built; no search `harmony/entry/src/main/ets/speech/VoiceNotesView.ets:395` | S |
| 5 | **Search: Save search (a smart folder)** | not built | not built | not built | L |
| 5 | **Search: All libraries** | not built | not built | not built | L |
| 5 | **Search filters: Folder, Tag, Date, Color, Titles** | not built (only Kind and source tabs) `apple/Inkstead/Search/SearchScreen.swift:29` | partly: Folder and Tag are built; Date, Color and Titles missing ("Date and Color wait for the core") `android/app/src/main/java/org/inkstead/app/ui/SearchFilters.kt:120` | partly: Folder and Tag are built; Date, Color and Titles missing `harmony/entry/src/main/ets/components/SearchView.ets:217` | M |
| 5 | **Quick switcher: Create note, Search everywhere, commands** | partly: Create note “…” only; no Search everywhere and no commands `apple/Inkstead/Search/QuickSwitcher.swift:53` | partly: Create note only `android/app/src/main/java/org/inkstead/app/ui/SearchScreen.kt:574` | partly: Create note only `harmony/entry/src/main/ets/components/SearchView.ets:849` | M |
| 6 | **Deck presets: order, rating buttons, Revert to defaults** | partly: the core preset has `order` and `buttons` fields, but no deck-settings UI to pick them and no Revert to defaults; Settings only has New cards per day `apple/Inkstead/Core/StudyTypes.swift:160`, `apple/Inkstead/Settings/SettingsGroups.swift:836` | partly: review honours a two-button preset, but no UI to set order or buttons and no Revert `android/app/src/main/java/org/inkstead/app/study/ReviewSession.kt:442` | partly: same, two buttons are honoured but cannot be set `harmony/entry/src/main/ets/study/ReviewModel.ets:94` | M |
| 6 | **After a session: Review the cards you missed** | built `apple/Inkstead/Study/ReviewSession.swift:868` | built `android/app/src/main/java/org/inkstead/app/study/ReviewSession.kt:1006` | built `harmony/entry/src/main/ets/study/ReviewSession.ets:580` | - |
| 6 | **Card mark on the page: Review now** | not built (page card marks are only drawn) `apple/Inkstead/Editor/InkCanvasView.swift:4334` | not built (the card-mark menu only shows info) `android/app/src/main/java/org/inkstead/app/study/CardMarks.kt:125` | not built | M |
| 6 | **Tape: Cover all, Color and pattern…** | partly: color and pattern are in the tape tool options, but no Cover all in the tape menu; the study card's Peel all only becomes "Put all back" once every strip is peeled `apple/Inkstead/Study/FlashcardPanel.swift:420`, `apple/Inkstead/Canvas/ToolOptions.swift:127` | built (colors, patterns and open-all/close-all on the tape bar) `android/app/src/main/java/org/inkstead/app/canvas/CanvasBars.kt:599` | built (patterns and Cover all tape) `harmony/entry/src/main/ets/canvas/ToolPanels.ets:424` | S |
| 6 | **Handwriting can't be read: Question as text** | partly: a "Convert question to text" toggle with an editable field exists, but no can't-read state or "Question as text" action `apple/Inkstead/Study/FlashcardPanel.swift:74` | not built (no recognizer, so no convert option) `android/app/src/main/java/org/inkstead/app/study/FlashcardPanel.kt:90` | not built | S |
| 6 | **Study timer presets (Focus 25, Break 5, Long 15, Stopwatch)** | partly: the core can start any phase, including stopwatch, but the UI only starts "focus" and has no preset picker `apple/Inkstead/Study/StudyScreen.swift:434` | partly: same `android/app/src/main/java/org/inkstead/app/study/StudyTimerViews.kt:288` | partly: same `harmony/entry/src/main/ets/study/StudyTimerViews.ets:278` | S |
| 7 | **Move to another server** | not built | not built | not built | L |
| 7 | **Device details with the fingerprint** | not built (device rows only offer revoke) `apple/Inkstead/Sync/SyncOnPage.swift:99` | not built | not built | M |
| 7 | **Diagnostics › Recent notices** | not built | not built (Diagnostics is a dialog with no notices) `android/app/src/main/java/org/inkstead/app/ui/sync/SyncDialogs.kt:755` | not built | M |
| 8 | **Text size for new books** | not built (text size is per book in the reader only) `apple/Inkstead/Documents/EpubReaderScreen.swift:1652` | not built (the Documents group is only a static title) `android/app/src/main/java/org/inkstead/app/ui/SettingsScreen.kt:583` | built `harmony/entry/src/main/ets/components/DocumentSettingsSection.ets:47` (used at `harmony/entry/src/main/ets/document/EpubReader.ets:257`; #975) | S |
| 8 | **Page turn (Scroll / Page by page) for PDFs** | not built (fixed `.singlePageContinuous`) `apple/Inkstead/Documents/PDFKitContainer.swift:94` | not built | built `harmony/entry/src/main/ets/components/DocumentSettingsSection.ets:73` (used at `harmony/entry/src/main/ets/document/PdfCanvas.ets:1125`; #975) | M |
| 8 | **Show the page strip** | not built (the strip exists, no default setting) `apple/Inkstead/Documents/PDFReaderUI.swift:93` | not built | built `harmony/entry/src/main/ets/components/DocumentSettingsSection.ets:88` (the pages panel beside a PDF, used at `harmony/entry/src/main/ets/document/PdfReader.ets:263`; #975) | S |
| 8 | **Offer to recognize text in scans** | not built (the prompt exists but cannot be turned off) `apple/Inkstead/Scan/ScanOCR.swift:316` | not built `android/app/src/main/java/org/inkstead/app/scan/ScanTextBar.kt:64` | built `harmony/entry/src/main/ets/components/DocumentSettingsSection.ets:91` (used at `harmony/entry/src/main/ets/scan/ScanReaderBar.ets:88`; #975) | S |
| 8 | **Two-finger tap in a PDF (Nothing / Undo / Show or hide the page strip)** | not built | not built | built `harmony/entry/src/main/ets/components/DocumentSettingsSection.ets:117` (used at `harmony/entry/src/main/ets/document/PdfCanvas.ets:1105`; #975) | S |
| 8 | **Recognition languages** | partly: a 3-way picker (Automatic / English / English, Arabic) in the scan sheet and bar; not a multi-select row in Settings `apple/Inkstead/Scan/ScanModel.swift:163` | not built (automatic only) `android/app/src/main/java/org/inkstead/app/scan/ScanOcr.kt:75` | not built (automatic only) `harmony/entry/src/main/ets/scan/ScanOcr.ets:25` | M |
| 8 | **Increase contrast and Reduce motion as System / On / Off** | built `apple/Inkstead/Settings/SettingsGroups.swift:981` | partly: Reduce motion is 3-way, Increase contrast is still a switch `android/app/src/main/java/org/inkstead/app/ui/SettingsScreen.kt:653` | built `harmony/entry/src/main/ets/components/SettingsView.ets:1698` (System keeps the theme's colors, as HarmonyOS doesn't report its high-contrast text; themes at `harmony/entry/src/main/ets/design/Theme.ets:33`; #975) | S |
| 8 | **Colors for color blindness** | built `apple/Inkstead/Settings/SettingsGroups.swift:1005` | not built | built `harmony/entry/src/main/ets/components/SettingsView.ets:1712` (shapes on the highlight swatches, `harmony/entry/src/main/ets/document/HighlightShapes.ets:24`; #975) | M |
| 8 | **Read recognized handwriting aloud** | built `apple/Inkstead/Settings/SettingsGroups.swift:1034` | partly: TalkBack always reads recognized text; no Settings switch `android/app/src/main/java/org/inkstead/app/editor/InkSurfaceView.kt:707` | built `harmony/entry/src/main/ets/components/SettingsView.ets:1768` (used at `harmony/entry/src/main/ets/editor/PageCanvas.ets:1212`; #975) | S |
| 8 | **New notes open in (Simple / Advanced)** | built `apple/Inkstead/Settings/KnowledgeSettingsSection.swift:33` | built `android/app/src/main/java/org/inkstead/app/markdown/SimpleEditor.kt:239` | built `harmony/entry/src/main/ets/components/SettingsView.ets:1272` | - |
| 8 | **Write dates as: Plain date** | not built (only emoji/dataview) `apple/Inkstead/Settings/KnowledgeSettingsSection.swift:131` | not built `android/app/src/main/java/org/inkstead/app/knowledge/KnowledgeSettingsSection.kt:88` | built `harmony/entry/src/main/ets/knowledge/KnowledgeSettingsSection.ets:104` (used at `harmony/entry/src/main/ets/markdown/MarkdownEditor.ets:3144`; #975) | S |
| 8 | **Tools in the bar as drag rows in Settings** | built (Settings › Toolbar reorder list with Move up / Move down) `apple/Inkstead/Settings/SettingsGroups.swift:332`, `apple/Inkstead/Settings/DisplaySettingsView.swift:59` | partly: the Settings row opens the ToolbarEditor dialog instead of rows in place `android/app/src/main/java/org/inkstead/app/display/DisplaySettingsSection.kt:137` | built `harmony/entry/src/main/ets/components/DisplaySettingsSection.ets:241` | S |
| 8 | **Double tap: Switch to the last tool** | built (as "Switch to previous tool") `apple/Inkstead/Canvas/CanvasSettings.swift:291` | n/a (Apple Pencil) | n/a (Apple Pencil) | - |
| 8 | **Squeeze: Show tool palette** | built (as "Context palette") `apple/Inkstead/Canvas/CanvasSettings.swift:303` | n/a (Apple Pencil) | n/a (Apple Pencil) | - |
| 8 | **Eye comfort schedule: Sunset to sunrise** | built `apple/Inkstead/Settings/DisplaySettingsView.swift:196` | not built (fixed-times schedule only) `android/app/src/main/java/org/inkstead/app/display/DisplaySettingsSection.kt:98` | built `harmony/entry/src/main/ets/components/DisplaySettingsSection.ets:169` (estimated from the time zone, `harmony/entry/src/main/ets/common/SunTimes.ets:35`; #975) | S |
| 8 | **What leaves this device (a page)** | built `apple/Inkstead/Settings/SettingsPieces.swift:557` | partly: the page lists each feature, but the rows don't open their own settings `android/app/src/main/java/org/inkstead/app/ui/SettingsScreen.kt:1069` | built `harmony/entry/src/main/ets/components/SettingsView.ets:1637` (the sheet at :459; #975) | S |
| 8 | **Encrypted notes, Lock after: When Inkstead closes** | built (as "When you leave Inkstead") `apple/Inkstead/Core/EncryptionTypes.swift:34` | built `android/app/src/main/java/org/inkstead/app/encryption/EncryptionSettingsScreen.kt:71` | built `harmony/entry/src/main/ets/encryption/EncryptionSettingsView.ets:30` | - |
| 8 | **Export the whole library (row in Backup and export)** | built `apple/Inkstead/Settings/BackupSettingsView.swift:347` | partly: only in the library import sheet, not in Backup `android/app/src/main/java/org/inkstead/app/ui/ImportSheet.kt:874` | partly: the row exports the whole library but without the history its line promises (`withHistory` is `false`, `harmony/entry/src/main/ets/components/SettingsView.ets:1447`; row at :1407; #975) | S |
| 8 | **Export as an encrypted .zip.age** | not built | not built | not built | M |
| 9 | **Show in todo.txt** | partly: "Open todo.txt" opens the file but not at the task's line `apple/Inkstead/Knowledge/KnowledgeShell.swift:64` | built `android/app/src/main/java/org/inkstead/app/tasks/TaskInspector.kt:214` | built `harmony/entry/src/main/ets/tasks/TasksView.ets:1566` | S |
| 9 | **todo.txt list: Group, sort and filter, Change file…** | not built (fixed priority sort) `apple/Inkstead/Tasks/TextFileScreens.swift:284` | partly: project and context filter chips, but fixed sort, no grouping, no Change file… `android/app/src/main/java/org/inkstead/app/tasks/TxtScreens.kt:251` | partly: groups by priority, project, context, due date or file order; no Change file… `harmony/entry/src/main/ets/tasks/TodoView.ets:101` | M |
| 9 | **Create todo.txt / Use another folder** | not built | not built | not built | S |
| 9 | **calendar.txt: Go to today, Go to a date…, month view** | partly: month view with previous/next; no Go to today and no Go to a date… `apple/Inkstead/Tasks/TextFileScreens.swift:372` | partly: month view and a Today chip; no Go to a date… `android/app/src/main/java/org/inkstead/app/tasks/TxtScreens.kt:606` | partly: month view and Back to today; no Go to a date… `harmony/entry/src/main/ets/tasks/CalendarView.ets:229` | S |
| 9 | **Today: Show events from Calendar, Open calendar.txt** | partly: system calendar events appear on planner pages only, not on Today; no Open calendar.txt `apple/Inkstead/Editor/NotebookEditorModel+Canvas.swift:1380` | partly: same `android/app/src/main/java/org/inkstead/app/editor/CanvasEditor.kt:471` | partly: same `harmony/entry/src/main/ets/planner/PlannerCalendar.ets:56` | M |
| 9 | **Checklist menu: Uncheck all, Delete checked items, Copy as text** | not built | built `android/app/src/main/java/org/inkstead/app/tasks/ChecklistView.kt:125` | partly: uncheckAll and deleteChecked helpers exist but no menu calls them; no Copy as text `harmony/entry/src/main/ets/knowledge/TextEdits.ets:160` | S |
| 10 | **Capture: Manual (besides automatic)** | partly: only the VisionKit system camera's own Auto/Manual switch, no Inkstead control `apple/Inkstead/Scan/DocumentScanner.swift:45` | partly: manual only. Inkstead's own camera (CameraX) is the only scanner since the one build without Google Play services (PLT-03, 11 December 2026); Automatic came from the ML Kit scanner and was removed with it `android/app/src/main/java/org/inkstead/app/scan/ScanCamera.kt:213` | partly: the system DocumentScanner is fixed to `ShootingMode.AUTO`; no Manual option `harmony/entry/src/main/ets/scan/ScanView.ets:132` | M |
| 10 | **Filter: Grayscale** | built `apple/Inkstead/Scan/ScanModel.swift:41`, `apple/Inkstead/Scan/ScanViews.swift:413` | built `android/app/src/main/java/org/inkstead/app/scan/ScanCamera.kt:275` | built `harmony/entry/src/main/ets/scan/ScanModel.ets:7` | - |
| 10 | **Recognition languages for the scan** | partly: a picker with three fixed choices, not flow 8's language list `apple/Inkstead/Scan/ScanSaveSheet.swift:276` | partly: read-only "Languages: Automatic (…)" text, no choice `android/app/src/main/java/org/inkstead/app/scan/ScanSaveSheet.kt:323` | not built (the Recognize switch only) `harmony/entry/src/main/ets/scan/ScanView.ets:832` | S |
| 10 | **Saving failed: Pick another folder** | not built (inline error text only) `apple/Inkstead/Scan/ScanSaveSheet.swift:36` | not built (toast) `android/app/src/main/java/org/inkstead/app/scan/ScanHost.kt:110` | not built (toast) `harmony/entry/src/main/ets/scan/ScanView.ets:257` | S |
| 10 | **Recognition paused on low battery: Resume now** | not built (battery pause exists only for speech, `apple/Inkstead/Speech/SpeechQueue.swift:128`) | not built | not built | M |
| 11 | **Language on the welcome screen** | built `apple/Inkstead/App/FirstRunView.swift:181` | not built (`android/app/src/main/java/org/inkstead/app/ui/FirstRun.kt` has no language control) | not built (`harmony/entry/src/main/ets/components/FirstRunView.ets` has no language control) | S |
| 12 | **Held finger: Per tool, When the finger is held, Show what the pen does** | built `apple/Inkstead/Canvas/CanvasSettings.swift:515`, `:552` | partly: no "Show what the pen does" switch `android/app/src/main/java/org/inkstead/app/ui/FingerHeldSettings.kt:75` | partly: no "Show what the pen does" switch `harmony/entry/src/main/ets/components/FingerHeldSection.ets:121` | S |
| 12 | **Live math: Previous answer / Next answer** | built `apple/Inkstead/Editor/InkCanvasView+InkTools.swift:537` | built `android/app/src/main/java/org/inkstead/app/editor/InkToolsLayer.kt:495` | not built (the card has only Keep/Copy/Hide) `harmony/entry/src/main/ets/editor/PageCanvas.ets:3787` | S |
| 12 | **Live math: correct a recognized value (Value of t)** | not built ("Read as" shows LaTeX only) `apple/Inkstead/Editor/InkCanvasView+InkTools.swift:504` | not built (read-only) `android/app/src/main/java/org/inkstead/app/editor/InkToolsLayer.kt:534` | not built | M |
| 12 | **Math settings: answer pen color** | not built (only Decimal places and Angles) `apple/Inkstead/Math/MathSheet.swift:339` | built `android/app/src/main/java/org/inkstead/app/math/MathSettingsSheet.kt:64` | not built (`harmony/entry/src/main/ets/math/MathModel.ets:34` stores only decimals and degrees) | S |
| 12 | **Solve: Insert result** | built `apple/Inkstead/Math/MathSheet.swift:254` | not built (Solve shows the result only) `android/app/src/main/java/org/inkstead/app/math/MathSheets.kt:346` | not built | S |
| 13 Export | **Format: Images (one PNG per page)** | partly: PNG export exists only from the library Export menu for a whole notebook, not in the notebook's export sheet `apple/Inkstead/Core/ExchangeTypes.swift:17` | partly: same, library menu only `android/app/src/main/java/org/inkstead/app/exchange/ExchangeApi.kt:15` | partly: same, library menu only `harmony/entry/src/main/ets/core/ExchangeBridge.ets:26` | M |
| 13 Export | **Format: Inkstead notebook (the file itself)** | not built | not built | not built | L |
| 13 Export | **Choose pages…** | not built (All pages / This page only) `apple/Inkstead/Canvas/CanvasSheets.swift:373` | not built `android/app/src/main/java/org/inkstead/app/canvas/CanvasDialogs.kt:253` | not built `harmony/entry/src/main/ets/canvas/InsertSheets.ets:384` | S |
| 13 Export | **Include: Page template** | not built | not built | not built | M |
| 13 Export | **Include: Links and bookmarks** | not built (always on; note only) `apple/Inkstead/Canvas/CanvasSheets.swift:406` | not built | not built (note only) `harmony/entry/src/main/ets/canvas/InsertSheets.ets:425` | S |
| 13 Export | **Include: Recognized text** | not built (`exportPDF` takes pages, layers and tape only) `apple/Inkstead/Core/CoreAdapter+Canvas.swift:467` | not built `android/app/src/main/java/org/inkstead/app/ink/CanvasApi.kt:254` | not built | M |
| 13 Export | **Include: Hidden layers** | partly: a hidden layer can be ticked in the Layers list, but no Hidden layers switch `apple/Inkstead/Canvas/CanvasSheets.swift:378` | partly: same `android/app/src/main/java/org/inkstead/app/canvas/CanvasDialogs.kt:243` | partly: same `harmony/entry/src/main/ets/canvas/InsertSheets.ets:377` | S |
| 13 Export | **Include: Recordings** | not built | not built | not built | M |
| 13 Export | **Include: Version history (named versions only)** | not built | not built | not built | M |
| 13 Export | **Size estimate on the button area** | not built (a byte estimate exists only for scans, `apple/Inkstead/Scan/ScanSave.swift:206`) | not built | not built | M |
| 13 Other | **Workspace: Scroll together, Close all tabs, Group notes** | not built (only "Close other tabs") `apple/Inkstead/Workspace/WorkspaceScreen.swift:415` | not built (only Close others) `android/app/src/main/java/org/inkstead/app/workspace/WorkspaceScreen.kt:504` | not built (only Close others) `harmony/entry/src/main/ets/workspace/WorkspaceView.ets:286` | L |
| 13 Other | **Version history: Make a copy** | not built (Name version… and Restore only) `apple/Inkstead/History/VersionHistorySheet.swift:405` | not built | not built | M |
| 13 Other | **Share menu: Copy link to this item, Export this page…** | not built | not built | not built | M |
| 13 Other | **Errors: Copy details; View list, Try these again** | not built | not built | not built | M |
| 13 Other | **Storage full: Free up space, Inkstead's cache, Largest items** | not built (only the recording toast's "Free up space" that opens Trash, `apple/Inkstead/Audio/EditorAudioViews.swift:73`) | not built | not built | L |
| 13 Other | **Picture in Picture for a video** | not built | not built (`PipWindow` is a floating note window, not video) | not built (`pipWindow` is a floating note window) | M |
| 13 Other | **Share extension: Save to, Add to a note…** | partly: takes web links only, saves them as a note or PDF; no Save to folder, no Add to a note `apple/InksteadShare/ShareViewController.swift:7` | partly: same, SEND text/plain links only `android/app/src/main/AndroidManifest.xml:72` | partly: same, link share target only `harmony/entry/src/main/module.json5:127` | M |
| 13 Other | **Home-screen icon actions: New handwritten note, New voice note** | not built (no UIApplicationShortcutItems; only App Shortcuts, `apple/Inkstead/Capture/QuickCapture.swift:11`) | partly: "New handwritten page" exists, no New voice note `android/app/src/main/res/xml/shortcuts_knowledge.xml:43` | partly: "Write by hand" exists, no New voice note `harmony/entry/src/main/resources/base/profile/shortcuts_config.json:20` | S |
| 13 Other | **Quick capture: Move to a folder** | not built (captures go to the fixed capture folder from settings) | not built | not built (settings default only, `harmony/entry/src/main/ets/knowledge/KnowledgeSettings.ets:43`) | S |
