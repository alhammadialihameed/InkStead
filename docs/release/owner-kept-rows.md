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
