# Apple Lumen design audit

| Area | A | B | C | D | Verdict |
|---|---:|---:|---:|---:|---|
| shell | 0 | 2 | 0 | 0 | small fixes |
| firstRun | 0 | 2 | 2 | 0 | clear gaps |
| library | 0 | 1 | 0 | 1 | small fixes |
| today | 0 | 1 | 5 | 0 | clear gaps |
| search | 0 | 1 | 1 | 0 | clear gaps |
| markdown | 0 | 2 | 0 | 0 | small fixes |
| settings | 0 | 2 | 0 | 0 | small fixes |
| notebook | 2 | 2 | 0 | 0 | clear gaps |
| pdf | 0 | 1 | 2 | 0 | clear gaps |
| sync | 0 | 1 | 0 | 1 | small fixes |
| share | 0 | 0 | 2 | 1 | clear gaps |
| tasks | 0 | 0 | 2 | 1 | clear gaps |
| study | 0 | 2 | 1 | 0 | clear gaps |
| scan | 0 | 0 | 0 | 2 | matches |
| knowledge | 0 | 1 | 0 | 1 | small fixes |
| math | 0 | 1 | 0 | 1 | small fixes |
| ai | 0 | 1 | 2 | 0 | clear gaps |
| whiteboard | 0 | 1 | 1 | 0 | clear gaps |
| import | 0 | 2 | 2 | 0 | clear gaps |
| slides | 0 | 0 | 7 | 0 | clear gaps |
| epub | 0 | 2 | 0 | 1 | small fixes |
| **Total** | **2** | **25** | **27** | **9** | **54 confirmed, 9 to verify** |

**12 December 2026.** Compared Lumen-enabled Apple views on fetched `origin/main` at `f8e462d9d275` with `origin/review/lumen-apple-shots` at `8b6ad7841b2b`. Counts are per finding across the named devices. Shared problems count once. A means fix before testing, B a visible presentation difference, C a missing interaction or function in that surface, D a specific capture needed. A or C yields “clear gaps”, B alone yields “small fixes”. “Matches” means no confirmed discrepancy in comparable states. Scan remains provisional. Deferred functions count toward design distance only.

**Evidence.** Each board filename resolves under `boards/ (see the folder names there)` for the devices named. Shell uses the board that embeds it. Swift filenames and line numbers refer to `apple/Inkstead/` at the pinned revision. Image paths are relative to the screenshot branch root. Used the newer v2 folders and review-3 retakes where available. Rendered boards locally at 1180 × 820 and 402 × 874 with the supplied runtime. External web fonts were disabled, so no findings rely on exact font metrics. Compared screenshots and code only. No app runs, motion tests or hardware checks.

**Scope.** Applied the decisions in `lumen-mvp-plan.md`. Excluded Extras, Voice, the Knowledge place, the known iPhone PDF right edge, Study card flipping, third-party logos and light book pages with Dark pages off. Optional places, different sample content and prototype state selectors do not count as defects. AI captures include fixtures, so the production sheet code determines the Ask findings.

## Findings

### shell

- **shell 1 · B · iPhone** — Search is in the Notes header and list. The app reserves a separate bottom Search tab with a magnifier. This counts only Search placement, independent of which optional destinations are enabled. `Library.dc.html` · `LumenShellPlaces.swift:39–41`, `LumenPhoneRootView.swift:37`, `library/iphone-light-1-home.png`
- **shell 2 · B · iPad + iPhone** — The document header occupies one band with tabs inside the iPad toolbar. The app adds a full workspace strip with a second copy of the active title above the editor, even with one tab. `Markdown.dc.html` · `WorkspaceScreen.swift:70–84`, `markdown-v2/iphone-light-1-live.png`, `markdown-v2/ipad-light-1-live.png`

### firstRun

- **firstRun 1 · B · iPad + iPhone** — Welcome offers Start and “I already use Inkstead”. The app shows Start alone and moves “From another device” to the next step. Pairing exists. `FirstRun.dc.html` · `LumenFirstRunView.swift:11–13,410`, `firstrun-v2/iphone-light-1-welcome.png`
- **firstRun 2 · B · iPad + iPhone** — The location step gives iCloud Drive its own row. The app mentions it under “In a folder you choose” and opens the general folder picker. `FirstRun.dc.html` · `LumenFirstRunView.swift:406–407,428`
- **firstRun 3 · C · iPad + iPhone** — Sync Plus is a selectable hosted route. The app has no hosted subscription route. A configured cloud provider is a separate choice. `FirstRun.dc.html` · `LumenFirstRunView.swift:435–448`
- **firstRun 4 · C · iPad + iPhone** — The ready card links to Library, Import and Sync. The in-library card offers only Got it, with no onward shortcuts. `FirstRun.dc.html` · `LumenReadyCard.swift:8–35`, `library/iphone-light-2-allnotes.png`

### library

- **library 1 · B · iPad** — All notes has a floating search field at the bottom. The app leaves the bottom of the grid clear and routes search through the sidebar. `Library.dc.html` · `library/ipad-light-1-allnotes.png`, `FolderScreen.swift:448–472`, `LumenShellPlaces.swift:22`
- **library 2 · D · iPad** — The populated board has Recent, Folders and Everything else together. The grid capture has no Recent shelf. Code renders it conditionally. Retake with both recent opens and subfolders, after dismissing the ready card. `Library.dc.html` · `FolderScreen.swift:411–412,463–472,597`, `library/ipad-light-1-allnotes.png`

### today

- **today 1 · C · iPad + iPhone** — The week strip selects other days and opens a calendar. The app shows a date heading and loads a single day fixed to today. `Today.dc.html` · `LumenTodayView.swift:43–54,122–134`, `LumenTodayModel.swift:43–54`
- **today 2 · C · iPad + iPhone** — Continue identifies the originating device and reading position. The app picks the first item opened or edited today and shows its type and metadata. No handoff or reading progress appears on this card. `Today.dc.html` · `LumenTodayModel.swift:34–36,43–54`, `LumenTodayView.swift:140–167`
- **today 3 · C · iPad + iPhone** — Today’s note previews the entry and its time. The app card contains the heading and capture actions only, even when a daily note exists. `Today.dc.html` · `LumenTodayView.swift:189–201`
- **today 4 · C · iPad + iPhone** — Cards due shows workload, streak and Start between the note and tasks. The app goes straight to tasks or agenda and loads no study data for Today. `Today.dc.html` · `LumenTodayView.swift:54–70`, `LumenTodayModel.swift:43–56`
- **today 5 · C · iPad + iPhone** — The agenda has a current-time marker and “Add to calendar.txt”. The app draws read-only rows with times and separators, without an add action or time marker. `Today.dc.html` · `LumenTodayView.swift:230–262`
- **today 6 · B · iPhone** — The board groups Write, Type and Photo horizontally with Open at the edge. The app leads with a long Open button and stacks the buttons on the captured phone. Photo depends on camera availability. `Today.dc.html` · `LumenTodayView.swift:202–225`, `today/iphone-light.png`

### search

- **search 1 · B · iPad + iPhone** — Result-source tabs sit above the kind pills. The app puts kind pills first and the underlined source tabs below them. `Search.dc.html` · `LumenSearchPage.swift:90–99`, `search/iphone-light-results.png`
- **search 2 · C · iPad + iPhone** — The kind row can isolate PDFs and recordings. The app offers All, Notes, Notebooks and Files. A PDF text hit in the source row is a different filter. `Search.dc.html` · `SearchScreen.swift:29–40`, `LumenSearchPage.swift:137–160`

### markdown

- **markdown 1 · B · iPad + iPhone** — Live mode shows property names and values in an editable block above the heading. The app uses a compact value strip there and puts the named rows and Add property in Note info. `Markdown.dc.html` · `PropertiesOverlay.swift:139–143`, `NoteInfoPanel.swift:300–307`, `markdown-v2/ipad-light-1-live.png`, `markdown-v2/iphone-light-2-info.png`
- **markdown 2 · B · iPhone** — Note info has a centered title, Done on the right and a full-width Info/Graph switch. The app uses a leading title, a close cross and a short leading switch. `Markdown.dc.html` · `NoteInfoPanel.swift:129–154`, `markdown-v2/iphone-light-2-info.png`

### settings

- **settings 1 · B · iPad + iPhone** — Appearance places Keep pages light above Warm paper look as adjacent switches. The app groups Warm paper look with the theme and puts Keep light/Dark in a separate segmented row below it. `Settings.dc.html` · `LumenSettingsViews.swift:212–244`, `SettingsGroups.swift:622–646`, `settings-v2/iphone-light-en-appearance.png`
- **settings 2 · B · iPad + iPhone** — The board separates Audio and speech from AI in the settings index. The app combines them into one Audio and AI row, so Study follows it immediately. `Settings.dc.html` · `SettingsGroups.swift:23`, `settings-v2/ipad-light-en-appearance.png`, `settings-v2/iphone-light-en-list.png`

### notebook

- **notebook 1 · A · iPhone** — The board keeps the title legible with a page subtitle. In the compact toolbar both lines collapse to “Page 1…” and “Wel…” even at normal size. The same layout produces “Whi…” on Whiteboard. Counted once. `Notebook.dc.html` · `NotebookEditorView.swift:894–914,997–1017`, `notebook/iphone-light-en-bottom.png`, `whiteboard/iphone-light-2-board.png`
- **notebook 2 · A · iPhone** — The tray keeps its tools distinct. In dark mode over light paper the More tools grid is nearly white on white, between the palette and finger button. It is clear in the light shot. Whiteboard shares this failure. `Notebook.dc.html` · `LumenPenTray.swift:177–182`, `ToolTray.swift:407–410,644–650`, `notebook/iphone-dark-en-bottom.png`, `whiteboard/iphone-dark-2-board.png`
- **notebook 3 · B · iPad** — With the tray at the bottom the page counter sits beside it at lower right. The app places the counter over the upper leading edge of the page and moves it down only for a top tray. `Notebook.dc.html` · `NotebookEditorView.swift:753–761`, `notebook/ipad-light-en-bottom.png`
- **notebook 4 · B · iPhone** — Several pen tips are visible together on the board. The app shows a single active pen, quick colors and More tools. The remaining tools are behind the fan or sheet. `Notebook.dc.html` · `ToolTray.swift:345–358,385–414`, `notebook/iphone-light-en-bottom.png`

### pdf

- **pdf 1 · B · iPad** — Pages uses a broad two-column thumbnail panel headed by the filename. The app opens a narrow, single-column page rail. `PDF.dc.html` · `PDFReaderParts.swift:14–33`, `pdf/ipad-light-en-pdf-reading.png`
- **pdf 2 · C · iPad** — The Pages rail itself filters All, Annotated or Bookmarked. The app rail iterates the page entries without those filters. This concerns the rail, not whether bookmarks exist. `PDF.dc.html` · `PDFReaderParts.swift:20–48`, `PDFReaderUI.swift:130`
- **pdf 3 · C · iPad + iPhone** — The Page inspector offers blank, lined, dotted or grid paper for inserted pages. The app reports Lined as a fixed fact above Add a page. `PDF.dc.html` · `LumenPDFInspector.swift:188`, `pdf/iphone-light-en-pdf-inspector-page.png`

### sync

- **sync 1 · B · iPad + iPhone** — The healthy status card has a blue glow and device count in its overline. The app uses a flat raised list row and puts the count in the headline. `Sync.dc.html` · `LumenSync.swift:78–95,257–264`, `sync-v2/iphone-light-en-state-synced.png`
- **sync 2 · D · iPad** — The wide synced card shows a green check with rings. The archived isolated state lacks it, but current code draws it for regular width. Retake the full synced settings screen at regular width. `Sync.dc.html` · `LumenSync.swift:109–118`, `sync-v2/ipad-light-en-state-synced.png`

### share

- **share 1 · C · iPad + iPhone** — Sharing collects multiple libraries, requests, Shared by me and Shared with me. The app manages members, requests and invites for the open library. The cross-library overview is the gap. It was deferred in the plan. `Share.dc.html` · `ShareLibraryView.swift:6–30,254–328`, `JoinInviteView.swift:315`
- **share 2 · D · iPad + iPhone** — The board shows the people and role controls on Share Thesis. The supplied Lumen captures show file export and its result. Retake an open library with a pending request and two roles to compare the actual rows. `Share.dc.html` · `ShareLibraryView.swift:254–328`, `share-v2/iphone-light-en-share-notebook-exported.png`
- **share 3 · C · iPad + iPhone** — Notebook export has an intermediate “Making PDF…” state. The app calls export directly and swaps the action and estimate for the finished file and Share. There is no in-progress branch. `Share.dc.html` · `CanvasSheets.swift:616–618,636–656`, `share-v2/iphone-light-en-share-notebook-exported.png`

### tasks

- **tasks 1 · C · iPad + iPhone** — Today, Upcoming, Flagged, All and Done are counted shortcuts above saved views and task files, beside the list on iPad. The app opens a grouped list with filters and quick add. Saved filters exist, but this landing view does not. `Tasks.dc.html` · `TasksScreen.swift:210–232,265–273,309`, `review-3/iphone-light-en-tasks-list.png`
- **tasks 2 · C · iPad + iPhone** — Quick add parses “tomorrow at 5pm +thesis”. The app labels the field due today, passes the trimmed string and appends today’s due date. `Tasks.dc.html` · `LumenTasks.swift:116–132`, `TasksScreen.swift:187–196,266`
- **tasks 3 · D · iPad + iPhone** — The board lists actionable items. The captures include template and quiz fragments such as {{cursor}} and False. The plan records a later shared-core fix in #1155. Retake with rebuilt core and the same library before calling this a current defect. `Tasks.dc.html` · `review-3/ipad-light-en-tasks-list.png`, `review-3/iphone-light-en-tasks-list.png`

### study

- **study 1 · B · iPad + iPhone** — The board moves directly from the title to a tinted due card. The app inserts a Decks/Statistics switch and overflow row, then a plain raised card headed Today. `Study.dc.html` · `StudyScreen.swift:305–320`, `LumenStudy.swift:42–82`, `review-3/iphone-light-en-study-home.png`
- **study 2 · B · iPhone** — The board puts the streak, goal and heatmap before tool shortcuts. The app places From handwriting, Quiz and Study timer before the heatmap. Streak and goal are conditional inside the hero. `Study.dc.html` · `StudyScreen.swift:575–637`, `LumenStudy.swift:71–81`
- **study 3 · C · iPad + iPhone** — Practice is available beside Start while cards are due. The app only exposes that hero action once the waiting count reaches zero and a deck exists. `Study.dc.html` · `StudyScreen.swift:586–600`

### scan

- **scan 1 · D · iPad + iPhone** — Capture has edge feedback, Auto/Manual and a shutter over the camera feed. The app switches between camera implementations and overlays a mode bar. The archive starts at review. Check capture framing and status placement on a camera-enabled run. `Scan.dc.html` · `ScanViews.swift:20–49`, `review-3/iphone-light-en-scan-review.png`
- **scan 2 · D · iPhone** — Review includes Retake and filter actions. The capture shows Crop, Rotate, Original and Delete. Retake depends on camera availability and Apply to all is in a menu. Check the full camera-enabled row with the menu open. `Scan.dc.html` · `ScanViews.swift:401–415,438–456`, `review-3/iphone-light-en-scan-review.png`

### knowledge

- **knowledge 1 · B · iPhone** — In Tags the board indents children with a hash and explains how nested counts work below the list. The app uses blue turn arrows for children and ends the card without the explanation. Only the standalone tag list was assessed here. `Knowledge.dc.html` · `LumenKnowledge.swift:204–215`, `TagsScreen.swift:211–231`, `knowledge/iphone-light-1-tags.png`
- **knowledge 2 · D · iPad** — The board graph distinguishes several node types and a missing target. The inspector capture shows a small note-only graph. Retake with mixed linked files and a broken link to check node and legend colors independently of the surrounding place. `Knowledge.dc.html` · `LumenKnowledge.swift:29–50,86–129`, `knowledge/ipad-light-1-graph.png`

### math

- **math 1 · B · iPad + iPhone** — The live-math mode is in the top bar, a three-way control on iPad and a mode button on iPhone. The app places Off, This page and Notebook in the page menu. `Math.dc.html` · `PagePanel.swift:544–554`, `NotebookSettingsSheet.swift:168–179`
- **math 2 · D · iPad + iPhone** — The board draws answers after the equals sign and shows a coaching tip on the page. The archive shows the formula sheet. A live answer layer and card exist. Capture the canvas with a solved line and its open card to judge styling. `Math.dc.html` · `InkCanvasView+InkTools.swift:233–274,442`, `review-3/iphone-light-en-math-answer.png`

### ai

- **ai 1 · C · iPad + iPhone** — The board opens a dedicated AI home with engine selection, six entry tiles and privacy links. The app exposes Ask, consent, Summary and Views as separate sheets or panels without that destination. The plan defers the hub. `AI.dc.html` · `LumenShellPlaces.swift:21–41`, `AIViews.swift:425,636,835`, `NoteViewsPanel.swift:254–273`
- **ai 2 · C · iPad + iPhone** — An empty Ask offers three tappable example questions above the composer. The app shows an engine badge and guidance text with a blank composer, without prompt shortcuts. `AI.dc.html` · `AIViews.swift:647–684,739–748`
- **ai 3 · B · iPad + iPhone** — Ask places scope and engine beneath the composer, with chat actions in the header. The app puts a segmented scope first, the badge in the scroll view, the composer at the bottom and chat actions in a menu. `AI.dc.html` · `AIViews.swift:644–658,684–705,739–748`

### whiteboard

- **whiteboard 1 · B · iPad** — On a populated board the minimap occupies the lower leading corner opposite the zoom controls. The app stacks the map above zoom at the trailing edge. `Whiteboard.dc.html` · `LumenWhiteboard.swift:36–43`, `whiteboard/ipad-dark-2-board.png`
- **whiteboard 2 · C · iPad + iPhone** — The zoom pill offers minus, plus and zoom options around the percentage. The app shows a read-only percentage and Fit the board. Pinch zoom is separate. `Whiteboard.dc.html` · `LumenWhiteboard.swift:85–110`

### import

- **import 1 · B · iPad + iPhone** — The board starts with Apple Notes and OneNote and groups GoodNotes with Notability. The app leads with a banner and search, puts Goodnotes and Notability in separate rows before OneNote and lists Apple Notes under Other files. `Import.dc.html` · `ImportSheet.swift:155–182`, `ImportFlowModel.swift:30–33,86`, `import/iphone-light-2-more.png`
- **import 2 · B · iPad** — The board uses the full detail column beside the sidebar. The app centers a narrow modal above a dimmed library, leaving only the first source group in the initial viewport. `Import.dc.html` · `import/ipad-light-1-home.png`, `ImportSheet.swift:155–182`
- **import 3 · C · iPad + iPhone** — Earlier imports reopens past reports. The app clears a finished run when its report closes and has no history section in the picker. Saving a text report is available. `Import.dc.html` · `ImportSheet.swift:95–99,155–188,1145–1152`
- **import 4 · C · iPad + iPhone** — The report offers Undo import with confirmation. The app offers Save full report and Show, without a batch undo action. `Import.dc.html` · `ImportSheet.swift:1109–1137`

### slides

- **slides 1 · C · iPad + iPhone** — The opening deck grid previews numbered slides and offers Edit, Split and Present. The app loads a deck directly or opens the split chooser and proceeds to presentation. `Slides.dc.html` · `SlideShow.swift:475–486,513–538`, `slides/iphone-light-en-1-split.png`
- **slides 2 · C · iPad** — Presenter view and Slide only are selectable on the board. The app chooses automatically based on an external display and capture status. The privacy safeguard must remain intact. `Slides.dc.html` · `SlideShow.swift:477–483`
- **slides 3 · C · iPad + iPhone** — The presenter timer has pause and reset. The app displays elapsed time from a fixed start with no timer controls. `Slides.dc.html` · `SlideShow.swift:764–780`
- **slides 4 · C · iPad + iPhone** — Speaker notes have smaller and larger text buttons. The app uses a scrollable fixed text style with no local size controls. `Slides.dc.html` · `LumenSlides.swift:283–303`
- **slides 5 · C · iPad + iPhone** — The board offers a pen palette, undo, clear and an end-of-show choice to keep marks. The app uses a fixed red marker on stage and closes directly. Presenter controls offer the laser without this pen workflow. `Slides.dc.html` · `SlideShow.swift:631–634,649–658,805–819,946`
- **slides 6 · C · iPad + iPhone** — PDF export offers slides, notes or handouts with marks and page-number options. The app directly renders each slide’s HTML as one page, with no format/options step. `Slides.dc.html` · `SlideShow.swift:918–923,1079–1088`
- **slides 7 · C · iPad + iPhone** — No slides yet offers Split by headings alongside editing. The app’s empty-state card only opens the note. Heading splitting exists in the separate chooser. `Slides.dc.html` · `LumenSlides.swift:325–340`, `SlideShow.swift:485–486,546–551`

### epub

- **epub 1 · B · iPad** — The book title and chapter sit in the leading back capsule. The app puts Contents beside Back and centers the title and subtitle above the page. `ePub.dc.html` · `EpubReaderScreen.swift:887–917`, `epub/ipad-light-2-reader.png`
- **epub 2 · B · iPad + iPhone** — Text and display shows a black filled selected font, a plain numerical size and Theme. The app outlines the selected font in blue, uses a percentage and labels the swatches Page color. `ePub.dc.html` · `EpubReaderScreen.swift:1885–1894`, `epub/ipad-light-3-settings.png`, `epub/iphone-light-3-settings.png`
- **epub 3 · D · iPad** — The board shows two populated landscape columns with margin ink. The screenshot contains a short chapter with an empty right side. The app requests automatic columns when enabled. Retake with enough flowing text and a margin annotation. `ePub.dc.html` · `EpubNavigatorController.swift:414`, `epub/ipad-light-2-reader.png`, `epub/ipad-light-3-settings.png`

## Six independent fixes for A and B

Each task owns only the files in its row. Keep shared tokens, generated files, translations and shared control implementations outside these changes. Coordinate the combined layout check after integration. The two A findings take priority over the B items in the same task.

| Task | Findings | File ownership and acceptance check |
|---|---|---|
| 1. Compact editor and canvas | notebook 1–4, math 1, whiteboard 1 | `NotebookEditorView.swift`, `LumenPenTray.swift`, `ToolTray.swift`, `PagePanel.swift`, `LumenWhiteboard.swift`. Fix both A items first. Verify readable title and page context, visible idle grid on light paper in dark mode, pen choices, mode access and overlay separation at each dock. |
| 2. Navigation and setup | shell 1–2, firstRun 1–2, library 1 | `LumenShellPlaces.swift`, `LumenPhoneRootView.swift`, `WorkspaceScreen.swift`, `LumenFirstRunView.swift`, `FolderScreen.swift`. Reuse existing search, pairing and folder actions. Keep single-document navigation accessible and verify multi-tab switching. |
| 3. Daily work and discovery | today 6, search 1, study 1–2, knowledge 1 | `LumenTodayView.swift`, `LumenSearchPage.swift`, `StudyScreen.swift`, `LumenStudy.swift`, `LumenKnowledge.swift`, `TagsScreen.swift`. Check capture actions, filter order, heatmap placement and nested tag styling at compact and regular widths. |
| 4. Document surfaces | markdown 1–2, pdf 1, epub 1–2 | `PropertiesOverlay.swift`, `NoteInfoPanel.swift`, `PDFReaderParts.swift`, `PDFReaderUI.swift`, `EpubReaderScreen.swift`, `LumenEpub.swift`. Keep editing, selection and chapter text accessible. Check the iPad thumbnail grid and long book titles before moving the title. |
| 5. Settings and sync | settings 1–2, sync 1 | `SettingsGroups.swift`, `SettingsView.swift`, `LumenSettingsViews.swift`, `LumenSync.swift`, `SyncOnPage.swift`. Preserve current preferences and sync actions. Check the healthy card in Settings and keep warning states distinct. |
| 6. Import and Ask | import 1–2, ai 3 | `ImportSheet.swift`, `ImportFlowModel.swift`, `LumenImport.swift`, `AIViews.swift`. Reorder existing source routes without changing supported formats. Verify the actual empty and populated Ask sheet with the keyboard open. |

The file groups cover the visible work. If a board action needs a new service, data model or platform capability, schedule that part separately with the C findings. Capture D states before filing implementation work.
