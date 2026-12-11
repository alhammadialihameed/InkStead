# Platform check

The release step "UI and UX on every platform checked against design" (November 2026): where the iPad and
iPhone, Android and HarmonyOS apps differed from this folder and from each other, what was made the same, and
what is still open. Motion is a separate step (`motion.md`); timing and curves were left alone here.

Since 11 December 2026 Android ships one build without ML Kit or Google Play services (PLT-03). Where this report
speaks of Android's Play build and F-Droid build, the F-Droid side is now how every Android install behaves: no
system document scanner, no handwriting or text recognizer until the core engine (AUD-12, DOC-13), and Translate in
the person's own app.

How it was checked: the iPad app on the iPad Air 11-inch simulator and the Android app on the Inkstead_Tablet
emulator, both light, English, with before and after screenshots of the same screens; HarmonyOS by reading the
ArkUI code next to the other two (its phone and tablet emulators run only in mainland China) and with its
builds and hypium tests.

## Made the same

| Area | Was | Now |
|---|---|---|
| First launch (UI-15) | No first run on any platform: the app opened straight into an empty library (iPad: a "First notebook"). | The same three calm screens on all three: a welcome with the mark and "Your notes, by pen, in plain files."; "Where should your notes live?" with On this device (selected), In a folder you choose, From another device; for a new library "Sync your notes?" with Set up sync and Later at the same size. The library opens after it; a folder or pairing opens that settings page on top. Shown once per device (`ui.onboarding.completed`), and again from Settings › General › Show the welcome again. |
| Empty states (UI-16) | Three looks: the iPad's system `ContentUnavailableView` (large icon, bold title, line), Android one gray line, HarmonyOS a small icon and body text. The iPad's words were not the spec's ("Pin a note to keep it here.", "Trash is empty", "No tags yet"), and its empty folder sat at the top with three bordered buttons. | One component per platform with the same parts: a 48 line icon in `on-surface-muted`, the spec's sentence in headline type in `on-surface`, an optional muted line, and at most two actions (accent capsule, quiet accent text). The spec's copy everywhere (Recent, Pinned, Tags, Trash, empty library, empty folder, search). An empty folder offers New notebook and Import on all three. E-ink mode leaves the icon out. iPad: `Design/InkEmptyState.swift`; Android: `EmptyState` in `ui/LibraryComponents.kt`; HarmonyOS: `EmptyState` in `components/Overlays.ets`. |
| Settings order (UI-03) | Three orders: the iPad put Sync and devices before the pen and Markdown groups, Android put it between Markdown and the pen, HarmonyOS had no General group, language after the display, and Sync near the end. Encrypted notes and the app lock sat under Sync or Backup. | The spec's order on all three: General (language, the welcome again), Appearance, this device's display, the pen, Markdown and the knowledge features, audio and AI, Study, Sync and devices with the library's place and Backup, Privacy (encrypted notes, app lock, crash reports), About. |
| Settings length | Android showed every pen, Markdown, task, audio and AI option on the first page (about fifteen screens of scrolling). | The pen, Notes and tasks, and Audio, speech and AI open as pages of their own, as on the iPad. No option was removed. |
| Pages in dark theme | The iPad had a switch "Dark pages in dark mode"; Android and HarmonyOS a choice "Pages in dark theme: Paper / Tinted" (`dark-pages.md`). | The iPad has the same choice with the same words. |
| Sidebar | The iPad listed Tasks and, a few rows down, All tasks (the same screen); the iPad and HarmonyOS put Trash before Today, todo.txt and calendar.txt, Android after. | No duplicate; Trash is last on all three (`app-frame.md`). |
| Words | Android and HarmonyOS called the hosted plan "Inkstead Sync". | "Sync Plus", as `app-frame.md` says. |

## Made the same in the follow-up

Each screen here was laid next to its prototype in `design-flows` (flow 7 sync, flow 8 settings, flow 11
onboarding) and changed until the words, the order and the parts were the prototype's on all three platforms.

| Area | Was | Now |
|---|---|---|
| Sync and devices (flow 7) | Two designs: the iPad started with "This is my first device / I use Inkstead on another device", Android and HarmonyOS with "Choose how to sync". Android and HarmonyOS named the hosted way "Sync Plus" (the plan), the iPad "Inkstead Sync". | One design, `sync.md`: "Sync is off", then for a first device "Choose how to sync" with the four ways in the prototype's order and words (Inkstead Sync, Your own cloud, Your own server, Same Wi-Fi only, each with speed and price), the promise "Every option is end-to-end encrypted…" under them, then joining from another device and the recovery code. The hosted way is "Inkstead Sync" everywhere, dimmed with "Under a second · Not available yet" until the service exists; "Sync Plus" stays the plan's name. On the iPad Your own cloud opens in the list to Google Drive, OneDrive and Dropbox, as in the prototype. |
| Sample notebook (Q-UI-14, flow 11) | None: the iPad started a new library with an empty "First notebook", Android and HarmonyOS with nothing. | "Welcome to Inkstead" in the app language, four pages, made by `tools/sample/generate.py` and copied into a new library on this device before the core opens it (never into a picked folder or a joined library). Page 1 is the prototype's page, place for place: the handwritten "Hi, welcome to Inkstead." and its accent underline, the typed lines, "Try it: write your name here" with its arrow and dashed box, and "Three things to know". Pages 2 to 4: plain files, finding it again, an empty page. The handwritten lines are in Caveat (Naskh in Arabic), now bundled in the three apps (`design/fonts`). |
| Settings search (UI-03, flow 8) | Not built. | On all three: the count ("5 results for “dark”"), per result the group above the name, the matched part of the name on the search highlight, "matches “night”" when a synonym found it; names that start with the words first, at most eight; "Nothing found. Try another word, like dark, eraser or face id." on a sunken card (Android and HarmonyOS: fingerprint instead of face id). The row or group a result opens is on the search highlight for two seconds. Synonyms are translated. |
| Pen and audio settings on HarmonyOS | No pen and audio groups. | Pages of their own as on the iPad and Android: the pen (shapes, scribble to erase, the lasso, the ruler, the laser, text boxes, zoom and more) and audio (quality, lead-in, skip, speed), stored on the tablet and used by the editor. |
| Shared libraries in the sidebar | The iPad showed "My library" and "Share library…" under Tags, Android a "Libraries" row at the end, HarmonyOS nothing. | `app-frame.md` gives them a place, the libraries block under Tags, and all three show it there: the open library ("My library" or the shared one's name) and "Share library…". |

## Made the same in round 2

| Area | Was | Now |
|---|---|---|
| Settings layout (UI-03, flow 8) | One scrolling first page with the pen, notes and audio on pages of their own; the iPad also kept Sync, Backup, Eye comfort and the rest behind rows. | The fourteen groups of the prototype in its order (General, Appearance, Pen and handwriting, Toolbar, Gestures and keyboard, Markdown, PDF and ePub, Audio and AI, Study, Sync and devices, Backup and export, Privacy, Accessibility, About Inkstead) in a list on the leading side, with the search field above them and the results in their place while there is a query; the open group beside it under its name and the close button. The iPad shows it as a page-sized sheet. On a phone, in a narrow window or at the accessibility text sizes the list comes first and a group opens on top of it. A result opens its group and marks what it found for two seconds. |
| Follows you / This device only (UI-03) | Not shown; a few footers said which settings sync. | Every setting row or section says "Follows you" (accent, sync icon) or "This iPad only", "This tablet only", "This phone only" (muted, device icon), after what each app really syncs today: on the iPad theme, language, dark pages, eye comfort, the notes features and AI follow you; on Android also the notes features and AI, but not dark pages; on HarmonyOS also dark pages, the note view and the study timer. The pen, the toolbar, e-ink mode, audio, speech and the app lock stay on the device everywhere. |
| After the welcome (flow 11) | The library opened with nothing that said where it lives or that the notebook there is a sample. | "Your library is ready" under the notebooks after a first run that made a new library on this device: the mark, the title in the reading face, where the library lives, "Open the sample" and "New notebook" beside it (under it when narrow or with very large text), a close button, and "Don’t need the sample? Delete it", which moves the sample to the trash with Undo; the line then reads "Make your first notebook." It stays until it is closed. |
| First run (flow 11) | The welcome showed the sentence alone. | The three lines under "Your notes, by pen, in plain files.", each after an accent check mark: a file you can open without us, works offline, bring your notes. |

Photographed on the iPad Air 11-inch simulator (landscape) and the Android tablet emulator: Settings in light and
dark, in English and Arabic and at the largest text size, search with results, the card with and without the
sample, and the welcome. HarmonyOS was built and tested with hypium only.

## Made the same in round 3 (flows 4, 5, 6, 10)

Each screen was laid next to the clickable prototype of its flow in `design-flows` (with the boards marked chosen
for the parts the prototype leaves out) and changed until the parts, their order and their sizes were the
prototype's on all three platforms.

| Area | Was | Now |
|---|---|---|
| Study overview (flow 6) | A large "Study" title (iPad) or the streak alone (Android, HarmonyOS) above a row of chips and buttons: Decks and Statistics as a system segmented control or chips, New deck and Study all in the header, and on HarmonyOS the study timer and the quiz there too. The streak sat in the header, the goal and the week were two cards, "Decks" was a title, and the deck tiles were a two-card stack 140 high. | The prototype's layout: the two tabs alone at the top on a sunken track with the open one raised; the date with the streak beside it; the plan's buttons in one row, 40 high with 11 corners (Start studying filled, then Study timer, Quiz and New deck outlined); "Study all", which did the same as Start studying, is gone. Up next names each card's state (New, Learning, Due) in its color. The daily goal and the week share one card, today is marked (bold, its circle in the highlighter's yellow once studied), and "DECKS" is a small capital label over a shelf of three-card stacks 128 high with the question centred in the reading face. The waiting line on the iPad now says "1 card is waiting, about 1 minute" instead of "1 minutes". |
| Review session (flow 6) | A full-width Show answer bar (on the iPad its label was black on the accent), a card with 24 corners, a scratch area with its label above a rule, and Focus mode only in the More menu. The iPad card still had a 3D turn of 360 degrees, which played as a spin with the disclosure animation. | The card as the prototype draws it: 22 corners, 28 pt question with room for the corner buttons, "Tap the card to turn it" until it is turned, and the answer fading in below it (no turn on any platform, `motion.md` rule 2). The scratch area is lined paper with its label and Clear on the lines and "Write your answer here with the pen or a finger first" in the middle until something is written. Show answer is a centred button 58 high; the rating buttons are 60 high with 16 corners (Wrong and Right 64 and 18). Focus sits in the title bar with its name. |
| Search (flow 5) | Results as a plain list with dividers, source tabs as chips (accent container when on), the "still being recognized" note on a grey strip, and matches marked in the accent container (Android, HarmonyOS) or a pale yellow (iPad). | The prototype's results: each item a card (its kind's icon on a tinted square, name, folder, "N more" in the accent), its hits in sunken boxes with their place, two columns on a tablet and one on a phone or at the accessibility sizes. The source tabs sit on one sunken track with their counts, the open one raised; the note about pages still being recognized is on the warning container; matches are on the highlighter's yellow in dark ink in every theme. The iPad shows "Search" and the count above them, as the prototype does. |
| Study timer on HarmonyOS (motion) | The timer pill and the "Leave focus" button appeared and went at once. | The pill pops in and out like a popover (`popover`, from 0.94) and "Leave focus" slides from the top (`bar`), as on the iPad and Android. |

Photographed on the iPad Air 11-inch simulator (landscape) and the Android tablet emulator: the Study overview
and its shelf, a review card with and without the answer, and search with results, in light, dark, Arabic and at
the largest text size. HarmonyOS was built and tested with hypium only. At the largest sizes the side column of
Study and the search results go to one column; on the iPad the side column also goes under the plan in portrait.

## Made the same in round 3 (flows 1, 2, 3, 9)

Laid next to the prototypes of flow 1 (library and import) and flow 9 (tasks) in `design-flows`, which are the
same files as the owner's design canvases. Flows 2 (editor) and 3 (Markdown) were not taken in this round; they
are under "Still open".

| Area | Was | Now |
|---|---|---|
| Tasks, head (flow 9) | The iPad: the title in the reading face, "11 open", Save view always shown (dimmed without a filter), and a filter field in the chip row. Android: "New task" and Save view as chips, no count. HarmonyOS: no count. | The title in the sans face with "11 open, from 6 notes and files" under it ("4 open, filtered" with a filter, "Saved view · 3 open" in a saved view); Save view only while a filter is on (and in a saved view on the iPad, to rename or delete it); on the iPad a search button that shows the filter field, and New task as the 44 accent button. On Android Save view and New task are the same 44 buttons beside the count; the title stays in the app's top bar. |
| Tasks, filters (flow 9) | Capsule chips ("Source", "Folder"...) without icons. | Rounded chips with the prototype's icon, name and caret, on the accent container while they filter; the source chip reads "All sources" until one is picked. At the end of the row "Sorted by date" or "Sorted by priority" and the sort button that switches them. |
| Tasks, groups (flow 9) | Plain headers; the iPad offered "Move to today" only with two or more overdue tasks; HarmonyOS had none. | A fold chevron, the name (Overdue in the danger color), the count, and "Move to today" on Overdue on all three. Later and No date start folded, as in the prototype. |
| Tasks, rows (flow 9) | List rows with a round box; date, reminder, repeat and the file name together in the line under the text. | Cards on the screen surface: a rounded square box, the text, and under it the kind of source (pen, note, text file) with "School · The pendulum, line 19"; at the end the repeat, the reminder (bell in the accent), the date (red when overdue, accent today, with a calendar icon) and the priority flag (red, amber, blue). |
| Tasks, empty (flow 9) | "No open tasks" / "No tasks match". | "Nothing left to do" with "New checkboxes in your notes show up here.", and with a filter "No open tasks match" with "Try another filter, or clear them." |
| Library tiles (flow 1) | The sample notebook was a colored cover on the iPad, an empty page icon on Android and HarmonyOS; a notebook without a cover was a colored block on the iPad and an icon card on Android; PDF and EPUB labels on the accent container on the iPad. | The sample shows its first page, from the page's saved preview on the page color, with "Sample" on it on all three. A plain notebook cover carries its title on a white label (iPad and Android; HarmonyOS draws its covers in the core). File kinds sit on the quiet sunken chip. |
| Library, above the grid (flow 1, iPad) | Sort as an icon in the toolbar. | "All notes, 16 shown" over the items with the order beside it ("Date modified ⌄"), as in the prototype; grid or list, Import and New stay in the toolbar as icons (the iPadOS 26 toolbar keeps no room for their names). |
| Largest text (flow 1) | The iPad tile broke a title inside a word; Android's sidebar cut long rows ("Share libra…"), and the notebook title bar ran into its context line. | The iPad grid's tiles grow with the text size, so a word fits; Android's sidebar rows wrap to a second line at 150% and up, and the title bar grows past 60 dp when the text needs it. |

Photographed on the iPad Air 11-inch simulator (portrait, light, English): the library with the sample's first
page and Tasks with all groups (`inkstead-round3a-screens` next to the repository). The dark theme, Arabic and
the largest text on the iPad, and the Android emulator, followed in round 4 (below). HarmonyOS was built and
tested with hypium only.

## Made the same in round 4 (flow 3)

Laid next to the Markdown prototype of flow 3 in `design-flows` and its chosen boards (Writing A1, Links A1,
Properties A2). The round 3 screens of flows 1 and 9 were photographed in the dark theme, in Arabic and at the
largest text size, and what broke there is fixed here too.

| Area | Was | Now |
|---|---|---|
| Editor title bar (flow 3) | The view as a system segmented control (iPad) or a menu behind one icon (Android, HarmonyOS); Insert sat in the formatting bar; no rules between the groups. | Undo and redo, a rule, the views (Live, Source, Reading) on a sunken track with the open one raised in the accent, the Insert button (+), Note info, a rule, then share and more, as in the prototype. On a phone, in a narrow window and at the accessibility text sizes the views stay a menu; the iPad bar grows taller when the text needs it. |
| Insert menu (flow 3) | Formula, diagram, code block, columns, table and the handwriting block in the formatting bar's "+" (Android: callout, math, diagram, columns and code as separate buttons). | In the title bar: Handwriting block, Table, Callout, Math block, Code block, Diagram, Columns, then Insert template. Android and HarmonyOS gained the table, the iPad had it. |
| Formatting bar (flow 3) | A bar of up to fourteen symbols in the app's order (H, B, I, S, ==, code, link, wikilink, task, list, numbered, quote, …), docked full width on Android and HarmonyOS. | One floating card with 18 corners in the prototype's groups: heading (showing the line's level, "H2"), bold, italic, link to a note; bulleted list, task, quote; callout, code block, math, table; the handwriting block. The heading, task and link buttons sit on the accent container while they apply. Strikethrough, highlight, inline code, web link and numbered list are under "More formatting" (…) at the end, so none of them is lost; the task's date button and the date chip stay where they were. |
| Link picker (flow 3, Links A1) | A list headed "Link to a note" (iPad: with a bare number), the create row in the accent, no way to close it but moving the cursor; full width on Android and HarmonyOS. | A floating card: "Link to a note" with "3 matches", the typed part of each name in bold accent, the first match marked, the folder at the end; "Create note “Sim”" with "in Lab notes"; "Tap a note to link it" and Cancel at the foot. |
| Note info (flow 3, Properties A2) | iPad: a system list with "Done" and the Info/Graph switch in its bar; Android: the Material segmented row; HarmonyOS: two chips. Properties as plain rows, the path as a line of text. | "Note info" (or "Graph") with a close button, the two tabs on a sunken track, then small-capital labels over cards: Properties with "Edit as YAML" beside the label, name and value rows with the status and course as chips; Tags; linked and unlinked mentions as cards with the line in the reading face; Details (words, tasks done, links out, and on the iPad modified); the file path in the code face on the sunken surface. HarmonyOS keeps its outline inside the panel. |
| Property chips (iPad) | Every value on the raised surface. | 24 high with 7 corners; a `status` of draft, planned or doing on the warning container, done on the success container, tags on the accent container. |
| Largest text, iPad (flows 1, 3, 9) | The ready card's two buttons stayed side by side and made the whole library wider than the screen (cut off at the leading edge); the sidebar's icons covered their names; "Name" broke inside the word; the Recent tiles broke titles; the Markdown title bar covered the tab strip; the Tasks order covered the filter chips. | The ready card's buttons and its delete line go under each other; the sidebar's icon slots grow with the text; the order and the Recent tiles keep whole words; the title bar grows; the Tasks order goes under the chips and the task box grows with the text. |
| Math button (iPad, Arabic) | The sigma was mirrored. | It reads the same in both directions. |

Photographed on the iPad Air 11-inch simulator: the Markdown editor with the link picker and Note info (landscape)
in light, dark, Arabic and at the largest text size, and the round 3 library and Tasks (portrait) in dark, Arabic
and at the largest size (`inkstead-round4b-screens` and `inkstead-round3a-screens`). On the Android tablet
emulator the same Markdown screens and the round 3 library (with the sample) and Tasks in light, dark, Arabic and
at the largest text (200%); there the title bar now grows instead of cutting the title, the views become a menu
and "Edit as YAML" goes under its label at the largest sizes. HarmonyOS was built and tested with hypium only.

## Made the same in round 4 (flow 2)

Laid next to the editor prototype of flow 2 in `design-flows` (the clickable board and the five boards on the
"Chosen design" page: Writing A2 and A3, Pen settings A2 and A4, Lasso A3 and A2, Pages A1 and A4, Templates A1).

| Area | Was | Now |
|---|---|---|
| Page strip (Writing A3) | With the document panel closed the page had the whole width; the iPad moved between pages with up and down buttons in the title bar. | A 128-wide strip on the leading side while the panel is closed, on all three tablets: the pages at 84 wide with their number, the open one ringed in the accent (2.5) with its number in the accent, and a dashed Add page at the end. The panel button switches between the strip and the full panel. The iPad's page up and down buttons are gone; on a phone nothing changes. |
| Title bar (Writing) | The iPad: page up and down, the microphone, Audio and the bookmark in the bar. Android: read mode, guides and Insert, then undo and redo, the microphone, the bookmark and Add page. HarmonyOS: the microphone and Audio before undo, the bookmark and Add page at the end. | Undo and redo, then the prototype's insert group on a sunken track with 38 buttons: Text box, Shapes and Image in notebooks with the canvas, and the microphone. The bookmark and Add page moved into More on all three. Audio, read mode, guides and Android's and HarmonyOS's Insert menu stay as they were. |
| Pen tray (Writing A2) | Android drew the tools as the prototype's objects standing in the tray; the iPad and HarmonyOS showed line icons on an accent square with a color bar, and HarmonyOS had no color wheel. | The iPad and HarmonyOS draw the same objects (ballpoint, fountain pen, pencil, highlighter, eraser, lasso, ruler and the art pens) in the prototype's 34 by 100 grid, the chosen one raised, their band in the pen's color, in an 86-high tray with 30 corners. HarmonyOS has the color wheel after the three colors; it opens the pen box. E-ink mode and the side rails keep the icons. |
| Pen box (Pen settings A2 and A4) | The iPad: a popover with an arrow from the tray; the pen kind chosen on a dark capsule, widths as bars on the accent container. HarmonyOS: a 400-wide panel with presets as chips, "Save preset" as a text button, round width dots. Android: close to the prototype, without the pen's name in the kinds row. | A panel 620 wide above the floating tray, 22 corners, on all three: "Pen box" with its hint and a close button; the saved pens as 68-wide tiles with a wave in their color and width (the chosen one outlined in the accent) and a dashed + to save the current pen; a divider; the pen's name before its kinds (the chosen kind on the accent container); five 56 by 48 width buttons with a wave, the chosen one dark; then the colors. The docked toolbars keep the popover on the iPad. |
| Lasso (Lasso A3 and A2) | The iPad: the count, then icon menus (color, copy, arrange, tidy, more), Delete and Done. Android: the count, icon buttons and two menus, Done. HarmonyOS: a pill at the top of the page with words only. | The bar above the tray on all three: Freeform and Rectangle on a sunken track, then Cut, Copy, Duplicate, Color, Delete (in the danger color) and More, each an icon over its name, 58 wide. More opens the rest as the prototype's two-column menu above the bar on the iPad and Android (Straighten lines, Convert to shapes, Make flashcard, Save as sticker, Add link, Move to layer, then arrange, align, group, lock and the others the apps have); HarmonyOS keeps a system menu. The count is a dark tag over the bar. Done is a VoiceOver and TalkBack action. |
| Pages panel (Pages A1 and A4) | The iPad: a system segmented control with Pages, Bookmarks, Outline, Layers. Android: two rows of tabs with a notebook that has the canvas (Pages, Layers, Outline, and inside Pages again Pages and Bookmarks). HarmonyOS: the same two rows, and Add page as a dashed tile in the grid. | One sunken track in the prototype's order, Pages, Outline, Bookmarks, with Layers last where the canvas has them (HarmonyOS: Pages, Outline, Layers above Pages and Bookmarks), the open one raised in the accent. The current page is ringed at 2.5, and Add page is the button at the foot of the panel on all three. |
| Add page (Templates A1) | The iPad: a navigation sheet with Cancel and Add page in its bar and "Where" as a segmented control. Android: a dialog with the papers, "Where" as radio buttons in a row and text buttons. HarmonyOS: a half-height sheet with three columns and "After this page / At the end" as chips. | The prototype's sheet on all three: a close button and the title, the papers in a grid of five with their names (the chosen one ringed in the accent), "Where" as radio buttons beside them with "Every page can have its own paper. You can change it later from the page menu.", and at the foot the chosen paper's name, Cancel and Add page (52 high, 14 corners). Narrow windows and very large text put the options under the papers. |

Photographed on the iPad Air 11-inch simulator (landscape) and the Android tablet emulator
(`inkstead-round4a-screens` next to the repository): in light the editor with the strip and the pen box, the
lasso bar with its menu, the pages panel and the Add page sheet; in dark the pen box; in Arabic the lasso menu
(and the pen box on the iPad); at the largest text the lasso bar (and the pen box on the iPad). HarmonyOS was built
and tested with hypium only. At the largest sizes the iPad's lasso bar and count stop growing at the largest
standard size (the Large Content Viewer shows the names); the title bar of the editor still runs over its context
line there, as before this round.

## Made the same in round 5 (flow 4)

Laid next to the PDF and ePub boards of flow 4 (Read A1 with A3 always available, Mark A1, Nav A1 to A4, Margin
A1 to A4, ePub A1 to A4), with a 40-page PDF that has an outline and a ten-chapter ePub with a footnote.

| Area | Was | Now |
|---|---|---|
| PDF title bar (flow 4, Read A1) | The page number in the title, the pens in the bar, no page field. | Library, the sidebar, "Chapter 4 · Page 21 of 40" over the title in the reading face (the chapter only when the PDF has an outline), the "21 / 40" page field that opens Go to page, undo and redo, then Annotate, Search, Bookmark, Share and More. In a narrow pane the page field and Share move into More. |
| Pen tray (flow 4, Read A1) | The pens in the title bar. | Annotate brings up the tray at the foot of the page: ballpoint, fountain pen, pencil, highlighter, eraser, the excerpt pen, three quick colors and the color wheel. With Annotate off a finger selects text and "Press and drag to select text" says so. |
| Page strip (flow 4, Read A1) | Pages only in the sidebar. | A strip of pages on the leading side while the sidebar is closed, the current page ringed, bookmarked pages with a ribbon. |
| Beside a note (flow 4, Read A3) | Only through the workspace split. | "Side by side" picks a note and opens it beside the pages; Swap sides and Close note (iPad in the note's header, Android and HarmonyOS in the tab strip). |
| Selection menu (flow 4, Mark A1) | The system menu with Highlight, Note and Copy. | A card by the selection: five highlight colors over a rule, then Copy, Add note, Look up, Clip to note, Flashcard (iPad) and More. On the iPad Flashcard writes `front::back` with a link to the page into `Flashcards/<file>.md`. |
| Sidebar (flow 4, Nav A1 to A4) | Contents and thumbnails as a list. | Tabs Contents, Pages, Bookmarks, Notes with "Go to page … of N". Contents folds by chapter with page numbers and "Here" on the current section; Pages filters All, Annotated, Bookmarked and the chapter, with Copy page as image and Export page on each page; Notes groups by page with a color filter and the card naming the `.pdf.md` file beside the PDF. Bookmarks use the core's bookmarks on all three. |
| PDF search (flow 4, Nav A3) | A plain result list. | A floating card with Whole book, This chapter and My notes, the count, results grouped by chapter with the match on the highlighter's yellow, and "3 of 27" with previous and next. |
| Jumping (flow 4, Nav A1, A4) | No way back after a jump. | The page scrubber shows "Page 21 · 4.2 The simple pendulum" while it moves; "Back to page N" appears after a jump. |
| Extra margin and excerpts (flow 4, Margin A1, A3) | A sheet with the width alone. | Width, Apply to This page or All pages, and "The PDF file is not changed." The excerpt menu: Copy, Send to…, Add to collection, with "Keeps a link back to …, p. N". |
| ePub title bar and footer (flow 4, ePub A1) | The book title, the chapter in the footer. | Library, "7 · The pendulum clock" over the book title, Contents, Search, Text and display, Bookmark, More; at the foot a thin progress bar over "Page 37 of 61 · 59 % · 16 min left in book". |
| Text and display (flow 4, ePub A1) | Size, theme and page turn in a sheet. | One panel: text size, font (Publisher, Serif, Sans, Dyslexia, Arabic), line spacing, margins, Justify text, Hyphenation, Two columns in landscape, Scroll instead of turning pages, and the themes. "Like the app" stays as a fifth theme, so a book can follow the app again. |
| Footnotes and contents (flow 4, ePub A2, A3) | Footnotes opened as a page; contents as a list. | A footnote opens in a card with Go to notes and Copy. The contents panel has the cover, the author, "59 % read · 16 min left", tabs Contents, Highlights and Bookmarks, "Search in this book", and numbered chapters with the minutes left. On the iPad a tap in the middle hides the bars and leaves a running head (ePub A2). |

HarmonyOS follows Android in the bar order, words, Annotate, bookmarks, "Here", the page filters, the search
scopes, the selection and excerpt menus and the ePub bar, footer and hyphenation; it keeps its margin and export
sheets and has no Look up. It was built and tested with hypium only.

## Made the same in round 5 (flow 5)

Laid next to the flow 5 prototype (recording while you write, tapping a stroke to hear it, the transcript and
voice notes), with a recording of about 40 seconds of spoken English, five strokes and one marked moment.

| Area | Was | Now |
|---|---|---|
| Recording (flow 5) | The capsule and card, Pause with an icon. | Pause without an icon, toasts for a marked moment and for "Recording saved (0:41). Transcribing on this iPad, nothing leaves the device." The capsule keeps its contrast in the dark theme; at the largest text sizes the card widens, stacks and scrolls. On Android the level runs from the end of the line in right-to-left. |
| Player (flow 5) | The transcript behind a button in the player. | The transcript is a button in the title bar. On Android the recording is a waveform with the played part in the accent, the marks as flags and a dark playhead. |
| Stroke menu (flow 5) | Play from here. | Show in transcript (all three); Android adds Select strokes and Make flashcard, and lassoed ink written while recording gets "Written at 0:37" with Play this part. |
| Transcript (flow 5) | A system list (iPad) or a sheet (Android). | A panel beside the page (420 dp on an Android tablet): "On this iPad · model · language" or how far transcription is, the transcribing card, speaker chips with "Name this speaker" and Rename all, passages with their speaker and time, the word playing now on the accent, and Insert as text box, Copy and Play for what was said while lassoed ink was written. |
| Voice notes (flow 5) | Stacked controls, the microphone under the field. | Conversation chips with icon and count, day rules, bubbles with a play button, More and "time · language · On device", typed notes on the accent tint, the live transcript as the newest message, and one composer row with the large microphone, Release here to cancel, the Lock pill and Send. |
| Speech errors (flow 5) | "not found: the model list is not available; connect and try again" for a model list that is not online, and "Transcription failed: invalid argument: transcription: …". | A model list that answers "not there" says it is not online yet; no answer says to check the connection. Transcription failures show the reason without the core's prefixes. |

HarmonyOS follows Android for the capsule and recording card, the transcript's speaker dots, accent word,
transcribing and waiting cards, the voice notes and the speech errors; it has no waveform player, transcript side
panel or speaker dialog yet. It was built and tested with hypium only.

The transcript with real words was not seen on any platform: the signed model list is not published
(`speech-models` release, HTTP 404), and the simulator does not allow Apple's recognizer. The passages, speakers,
word highlight, lasso bar and Show in transcript were checked against the prototype's layout only, without a
finished transcript.

## Made the same in round 6 (flow 1)

Laid next to the flow 1 prototype (Empty A1, Choose app A1, Choose backup A1, Importing A2, Report A2, Library
A1) with an empty library, two PDFs through Noteful, an Obsidian vault with a dangling link and an Evernote `.enex`.

| Area | Was | Now |
|---|---|---|
| Empty library (flow 1, Empty A1) | One line with New notebook and Import. | Four quick action cards (New notebook, Quick note, Record, Import) on their tinted squares, the "Get started" card in the reading face with "1 of 4 done", a bar and the four steps (where the library lives is done; Import, Start and Set up), and "Your shelf is empty" on dotted paper with the ink line. Step 4 is done when sync or a cloud folder is on. |
| Choose an app (flow 1, Choose A1) | The Import menu with a picker per app. | The "Import notes" sheet: "Bring your notes along", "Search apps and file types" with the no-match line, and the groups Handwriting apps (Goodnotes, Notability, OneNote, Noteful, StarNote), Text and Markdown (Obsidian, Niman, Evernote) and Anything else (Other files), each on the importer the app already had. |
| Choose the export (flow 1, Backup A1) | The system picker straight away. | The app's name, "1. Get your notes out of …" with its steps, "2. Choose the export" with Choose in Files and what it accepts, the picked file with Change, and Start import. |
| Importing (flow 1, Importing A2) | A spinner. | "Bringing your notebooks over" with "Notebook 3 of 12", the percent, the bar, the "Just arrived" shelf that fills with the covers and "N of M notebooks". On the iPad "Continue in background" keeps it going and the toast says when it is done. |
| Report (flow 1, Report A2) | A list sheet. | The check on dotted paper, "N notebooks are here", "Imported from … into the folder “…”.", the counts from the core's report, "N things need a look" with the findings, Save full report and Show in library; afterwards the toast "N notebooks imported. N items need a look." with View report. |
| Library (flow 1, Library A1) | No counts, Recent with its own tiles, icon-only Import and New. | Counts beside All notes, Pinned and the folders; Recent as horizontal cards with cover, title and when; "All notes, N shown" over the grid with the sort as a text menu; Import and New with their words (New filled); grid or list as a two-part control. |

HarmonyOS follows Android in all of this except Quick note, which it has no in-app path for; it was built and
tested with hypium only. Android keeps "Export library as .zip" as a link at the foot of the import sheet and an
"Inkstead" row for a `.zip` of the library; the iPad keeps Files…, .zip archive… and Export as .zip on a long press
of Import.

## Made the same in round 7 (flow 8)

Laid next to the flow 8 prototype, group by group. A setting went in only where it changes something the app
can do without the core.

| Area | Was | Now |
|---|---|---|
| General (flow 8) | Language and the welcome again. | Open at startup (Last notebook, Library, New note) and Resume where you left off, both following you (`ui.startup`, `ui.resumeLastNote`); the library card with "Switch library…"; "Start the welcome tour again". Resume brings back the page, not zoom or tool, and its line says so. |
| Appearance (flow 8, Appearance A1) | A theme menu. | Theme cards with small pages: Light, Paper (iPad), Dark, Match system; "Pages in dark theme" as Keep light or Dark. A synced "paper" shows as Light on Android and HarmonyOS. |
| Pen and handwriting (flow 8, Pen A1) | Pen settings spread over other groups. | Draw with finger (Automatic, Always, Never), Palm sensitivity (iPad and Android), Double tap and Squeeze on the iPad, and "Check your pen", a test page with pressure and tilt (and speed on the iPad). |
| Gestures and keyboard (flow 8) | — | Two-finger tap (Undo) and three-finger tap (Redo), following you; the list of the keyboard shortcuts each app handles. |
| Privacy (flow 8, Privacy A1) | The lock on its own page. | Lock Inkstead, quick capture while locked and Lock after (Immediately, 1, 5, 15 minutes) on the page, the note on what the lock covers, "See what others see" with Preview lock screen, and "What Inkstead collects". |
| Accessibility (flow 8) | — | Increase contrast through the theme tokens (iPad and Android); Reduce motion on the iPad. |
| Study, Sync, About (flow 8) | — | New cards per day and Show streak on the iPad; the sync status and devices with Add a device inside the group on Android and HarmonyOS; Licenses for the fonts and libraries the repo records. |
| Every group (flow 8, Search A1) | — | "Restore … defaults" at the foot of the groups with settings, resetting only that group; search lists results with their group and jumps to the row with a short highlight. |

## Made the same in round 8 (flow 11)

Laid next to the flow 11 prototype (onboarding): the steps between the welcome and the first stroke. A control
went in only where it changes something the app can do without the core.

| Area | Was | Now |
|---|---|---|
| Step labels (flow 11, Overview) | "Step 1 of 2" and "Step 2 of 2". | Welcome and the library choice are Step 1 of 3, Hand and pen Step 2 of 3, sync Step 3 of 3; every step but the library choice can be skipped. On Android and HarmonyOS a folder or paired library, which has no sync step, says "Step 2 of 2". |
| Writing hand (UI-06, flow 8 and 11) | — | `pen.writingHand` on the device (left or right; not set works as right and keeps today's layout). A left hand puts the page panel and page strip on the right and the pen box away from the hand; sides are physical, also in Arabic. Settings › Pen and handwriting shows the two hand cards and finds them in search. |
| Hand and pen step (flow 11, Hand) | — | "Which hand do you write with?" with the hand cards, the practice strip that draws and is not saved (Clear), the palm line, the pen row ("No pen?" turns on drawing with the finger, "Use a pen" turns it back), the double-tap row on the iPad, Skip and Continue. The palm guess ("we suggest the right hand") on the iPad and Android from palm-sized touches while the pen writes. |
| Tips (flow 11, Tips A1) | No tips. | At most one tip per app open, never again once seen, as the dark bubble at its tool with Got it and Turn off tips: "Tap with two fingers to undo" after the first eraser stroke, and the lasso tip when the lasso is first picked. Settings › General › Tips: Show tips (`ui.tips`) and Reset tips (`ui.tips.seen`). |
| First open (flow 11, First) | — | "Write anywhere on the page. It saves as you go." on the first new notebook until the first stroke; on the iPad, leaving it unnamed shows "Saved as Untitled notebook. Rename it any time." |
| Big folder (flow 11, Library A3) | The index built without a word in the sidebar. | The sidebar's library card shows "Indexing, 26%" with a thin bar while a picked folder is indexed (iPad and Android), and once "Indexing runs here. You can use the library now." |
| Folder access (flow 11, Library A4) | A plain error. | On the iPad the Library A4 card ("Inkstead can't open “…” yet", the three steps, "Choose the folder again"); on Android and HarmonyOS "Choose the folder again", and on Android "Access to the folder wasn't given. Nothing was changed." |

## Made the same in round 9 (flow 7)

Laid next to the chosen flow 7 boards: Choose A4, Add a device A1 then A2, the status popover (Status A1) and the
Sync and devices page with sync on. A way or option this build cannot offer stays dimmed with its reason.

| Area | Was | Now |
|---|---|---|
| First run, Step 3 of 3 (flow 7, Choose A4) | "Sync your notes?" with Set up sync and Later. | "Choose how to sync" with Not now at the top: the four ways inline with their speed and price, the promise line, and one button that names the choice ("Continue with …", "Connect a server", "Use same Wi-Fi only"), opening that way in Sync and devices. Inkstead Sync ("Not available yet") and Your own cloud ("Not configured in this build") are dimmed and cannot be picked. |
| Add a device (flow 7, Pair A1 to A3) | The code with a line of text. | The QR code with the mark in its middle, the five-minute countdown ring ("Works once, for the next 5 minutes · waiting for a scan…"), "Scan this code with your other tablet" and three numbered steps; "Can't scan? Use six words instead" swaps the code for the six numbered words (Pair A3); when a device answers, the request beside the code: the ticks, "… wants to join", the six digits in boxes, "Add …" and "Not mine". |
| Joining (flow 7) | A scanner and a field. | "Set up this tablet", "Pair with your other tablet", three steps that tick as they happen, the camera frame with "Point at the code on your other tablet" and "The camera is only used to read the code" (iPad and Android; HarmonyOS keeps Scan Kit's own camera screen). |
| Status popover (flow 7, Status A1) | The sidebar card opened Settings. | The card opens a popover: the state and its line, Sync, Connection and Waiting to send, your devices with last seen, Add device and Sync settings. |
| Sync and devices, sync on (flow 7) | Status, ways and devices in one list. | The status card ("Your N devices are in step", the last sync, the ways, end-to-end encrypted, Sync now, the devices diagram by platform), Devices (this device first, then by last seen, Revoke, Add a device) and Options with "Tell me when sync stops": one notification after a day offline with unsent changes (off by default on the iPad, which asks for permission; on by default on Android and HarmonyOS, while the app runs). |

## Made the same in round 10 (flow 6)

Laid next to the chosen flow 6 boards that round 3b had not compared: the statistics tab, the session summary,
the card maker, tape, the source page and the plan's third button.

| Area | Was | Now |
|---|---|---|
| Statistics (flow 6, Stats A1) | Tiles and charts in their own order, with Year as a range. | The dashboard: All decks and 7 days / 30 days beside the Decks / Statistics tabs; Streak with best, Reviews with a day's average, Retention with the target, Time a day with seconds per card; a year of study days by weekday with the months named and Less…More; Reviews a day as Right / Again with today in yellow; Next 7 or 30 days of cards due. Each chart has a spoken summary. Numbers come from the study log. |
| Session summary (flow 6, Stats A2) | A plain end screen. | The card over the dimmed session: the streak line, Cards, Time, Right and New learned, the ratings bar, the week, "Study 10 more new", Done, and "Review the N cards you missed" (a practice round of the cards rated Again, saving no ratings). |
| Making cards (flow 6, Make A1) | The card maker from the lasso menu. | "Lasso picks cards" in the note's title bar (the page menu on phones); each lasso opens the New flashcard panel: "Ink, kept as drawn", Answer as Type / Write / Select on page, Deck, Direction One way / Both ways, Quick mode, Cancel and Save. |
| Tape (flow 6, Tape A2 and A3) | Strips that peel, cards made from the menu. | The card beside the page: "N tape strips on this page", "Make N occlusion cards" and "Peel all" (iPad: "Put all back" once all are off; a Tape button in the title bar); in review the other covers numbered, the answer as a chip and "Shape N of M · the other covers stay on". |
| Review session (flow 6, Review A3) | Source only in More. | "Source" in the bar opens the page a handwriting card was made from beside the card, the card's strokes outlined, with Open; typed cards open their note as before. |
| Study overview (flow 6, Home A3) | Start studying, Study timer, New deck and Quiz. | Start studying, Study timer and "Make cards" (the last notebook with the lasso picking cards, or New deck when there is none); New deck and Quiz in a More menu beside them. |

## Made the same in round 11 (flow 2)

Laid the editor next to the chosen flow 2 boards again and closed what round 4 left and the apps can now do
without the core.

| Area | Was | Now |
|---|---|---|
| Title bar (flow 2, Write A2) | "Page N of M" over the title; no Notebook info; Export as PDF in the page section. | "Folder · Page N of M"; Notebook info (the i) opens what the app knows (folder, created, paper, pages, bookmarks, recordings, cards made from it, size, modified, path; HarmonyOS shows fewer rows in a sheet); Share sends the notebook as a PDF (iPad, Android); More starts with Notebook info, Find in notebook (flow 5 search within this notebook, iPad and Android) and Export as PDF. |
| First-use hint (flow 2) | None. | "Write on the page. Tap the active pen again for its settings." as the dark pill above the tray, a flow 11 tip: once, never with Show tips off. Tapping the active pen now really opens the pen box (iPad). |
| Pen box (flow 2, Pen A4) | Saved pens fixed in order; a width slider under the widths. | "Tap to switch, hold to reorder" (drag on iPad and Android, a hold menu on HarmonyOS, Move actions for VoiceOver and TalkBack); a trash button; the saved pen's name as a field; five widths with Opacity and its slider (iPad; Android in canvas notebooks); the colors row ending in the color wheel (iPad, Android). The width slider is gone. |
| Lasso (flow 2, Lasso A3 and A2) | The count over the bar; More in the app's own order. | The count tag over the selection's top edge; More in the board's order with Insert space above on all three, Share as image (iPad, Android) and Convert to text (iPad, with on-device recognition, the ink replaced by a text box); the toasts in Main's words. Android and HarmonyOS say where to paste after Cut, because paste works differently there. |
| Pages panel (flow 2, Pages A1) | The plain grid; bookmarks by page number. | "N pages, grouped by your headings" under the outline's top-level headings with "p. N" (the plain grid and "N pages" without headings); the grid/list switch (iPad, Android); the ribbon on bookmarked thumbnails; Bookmarks listed by heading. |
| Add page sheet (flow 2, Templates A1) | The core's papers as "Dots" and others. | One Paper chip; Blank, Lined, Grid, Dotted; the summary at the foot ("Lined, A4 portrait") with the size the new page will really get. |

## Made the same in round 12 (flow 3)

Laid the Markdown screens next to the flow 3 artifact's chosen boards: Templates A1, the four Views boards (table,
kanban, column menu and filters, dragging a card), which round 4 had not compared, and what round 4 left open.

| Area | Was | Now |
|---|---|---|
| New note gallery (flow 3, Templates A1) | A list of template names. | "New note" with "in Folder / Subfolder"; chips for All, the Templates folder's subfolders and My templates (iPad); cards with a preview drawn from the template, its name and its sections, Blank first; beside them the template's name, "N fields" and its markdown with the fields marked in the accent; "Use as the default for this folder", Cancel and Use template. Inserting a template into a note keeps the old list. |
| Table (flow 3, Views A1) | The base's rows as plain text. | The folder line over the base's name, the views on a sunken track (iPad: "+" for a new view), filter, sort and columns menus and New note; a type icon per column, status chips in Main's tones (Planned grey, Draft yellow, In review blue, Done green), course and tag chips, "Empty", tasks as a bar with "2/4"; a New note row and a summary row; the tip "Tap a cell to change the property in the note itself"; a cell tap writes the property into the note. |
| Filters and column menu (flow 3, Views A3) | None. | Filter chips ("Course is Physics 2 ×"), "+ Add filter" and the base's file name; the column menu with Sort A to Z, Sort Z to A, Filter by, Group by and Hide column. Filters (and-joined), sort, grouping and columns are written into the view's own keys in the `.base` file, leaving other keys as they were. |
| Kanban (flow 3, Views A2 and A4) | Columns without order or color. | "Grouped by Status"; columns in the order work moves with a colored dot, the count and "+"; cards with the title in the reading face, the course chip, the date, the person's initial and the tasks bar; a held card lifts and tilts over a dashed placeholder, the target column is outlined, "Drop to set Status to In review" shows, and the drop writes the property. Values are matched without case. |
| Markdown note (flow 3, Main) | Properties as chips above the text. | The properties as chips under the note's title; tapping Status moves it Planned → Draft → In review → Done ("Status: In review"); Note info has Add property, Add tag and Created; the formatting bar has an image button. |

## Made the same in round 13 (flow 4)

Laid the PDF and ePub readers next to the flow 4 boards again after the later rounds, fixed what had drifted and
built what round 5 left that the apps can do without the core.

| Area | Was | Now |
|---|---|---|
| Drift (flow 4, Read A1, Nav A3, ePub A1) | The readers ignored the writing hand; iPad search hits were orange; iPad ePub line spacing and "33%" differed from the boards. | With a left hand the sidebar, page strip, ePub contents and (Android) the search, margin and collection cards and the pen box move to the other side; search hits are on the highlighter's yellow with the current one deeper; ePub line spacing is 1.4 / 1.63 / 1.9 and percentages read "33 %". |
| Extra margin (flow 4, Margin A1, A2) | iPad: "All pages" widened only the first page; Android: a new margin stayed off screen. | Both fixed. A grip on the page edge pulls the margin out with "Margin N %", "Release to add" or "Pull further" and the board's hint; it goes on every page and pulling it back removes it (Android asks first when there is ink in it). The grip opens the margin panel for VoiceOver, TalkBack and keyboards. iPad and Android. |
| Excerpt pen (flow 4, Margin A3) | A rectangle and a sheet. | A dashed loop, then the menu by it with Copy, Send to…, Add to collection and Cancel over "Quote · keeps a link back to …, p. N" (iPad also Drag to note, as a button). The clip is the box around the loop. |
| Excerpt collection (flow 4, Margin A4) | Saved to `Excerpts - File.md`, not shown; on Android "Add to collection" always failed. | Android fixed. The collection beside the pages (a sheet on HarmonyOS) with "N excerpts · N sources", Grid and List, each excerpt with its picture or quote and "File, p. N"; a tap goes back to the page. |
| PDF tray (flow 4, Read A1) | No lasso on the iPad. | Lasso on all three: circle ink, move it, undo. |
| Flashcard (flow 4, Mark A1) | iPad only. | Android and HarmonyOS too: "Make a flashcard" with Front, Back and "Linked to …" writes `front::back` with a link to the page into `Flashcards/<file>.md`. |
| ePub running head (flow 4, ePub A2) | iPad only. | Android and HarmonyOS too: a tap in the middle hides the bars and leaves the book and chapter with "Tap the middle of the page for controls". |

## Made the same in round 14 (flow 5)

Laid all of flow 5 next to its prototype again, with search inside a notebook and the handwriting hits of the
search boards for the first time, and closed what round 5 left that the apps can do without the core.

| Area | Was | Now |
|---|---|---|
| Handwriting search (iPad) | The iPad never ran the core's handwriting recognition for search, so handwriting was never found and search said pages were still being recognized. | Opening the find bar reads the notebook's unread pages on the device ("Reading handwriting…") and searches again. |
| Search inside a notebook (flow 5, Main, Search A3) | A sheet (iPad) or a side list (Android). | The bar under the title bar: the field, "2 of 7" with previous and next, Ink / Ink and audio (when the notebook has recordings) and Done, opened from a magnifier beside Transcript; a yellow match count on each page in the strip (and the iPad's Pages panel); placed words on the highlighter yellow, the current one ringed in the accent; with Ink and audio the passages that said the words as yellow marks on the waveform, or "Said N times · Tap a mark to hear it" when the player is hidden. iPad and Android. |
| Handwriting hits (flow 5, Search A1) | Recognized words as text. | A strip of the ink with the word on yellow and ringed, beside "Handwriting, p. N", where the word's place is known; otherwise the words with why they are text. Android no longer boxes the whole page for a word without a place. iPad and Android. |
| Player (flow 5, Main) | No Skip silence; HarmonyOS had no waveform player. | Skip silence in the player's options on all three (iPad and HarmonyOS from the recording's levels, Android with the player's own silence skipping). HarmonyOS has the capsule player with a waveform from real levels, speed, options and Hide. |
| Marked moments (flow 5) | Unnumbered on the waveform. | Numbered on the recording card, the waveform (with spoken labels) and as red flags on transcript passages. |
| Lassoed ink (flow 5, Main) | "Written at" only on Android; iPad had no Select strokes or Make flashcard. | "Said at 0:12, 0:37" from the passages said while the ink was written, else "Written at", with Play this part (iPad and Android); the iPad stroke menu has Select strokes and Make flashcard. |
| Transcript (flow 5, Transcript A1, A4) | HarmonyOS had no side panel or speaker dialog; Android squeezed the second speaker chip; the iPad title bar overflowed with the transcript open. | HarmonyOS has the 420 vp panel with speaker chips and "Name this speaker" with Rename all; Android's chips fit; the iPad's narrow title bar keeps Back, the title and More. |

## Made the same in round 15 (flow 9)

Laid all of flow 9 next to the artifact's prototype (Main), with the date and reminder picker, the filter menus
and the arriving reminder compared for the first time.

| Area | Was | Now |
|---|---|---|
| Tasks list (flow 9, Main) | Dates as "6 Nov 2026"; links as raw `[[…]]`; tags in the text. | "Today", "Tomorrow", "Fri, Oct 23" (localized), a reminder on another day with its weekday; links by name; +projects and @contexts in Main's colors; "N of M" while filtering, otherwise "Sorted by date". |
| Handwritten tasks (flow 9, Main) | Their recognized text. | The line of ink beside the box with "Read as “…”" under it (iPad and Android); the iPad panel shows the page around the task with the line ringed and "Open page N". |
| Saved views (flow 9, Main, Filters A4) | Chips in the filter row (Android, HarmonyOS); the iPad's search button showed a filter field. | Under Tasks in the sidebar with open counts on all three; Save view only while a filter is on; the magnifier opens Search. |
| Filter menus (flow 9, Filters A1) | Plain menus or a sheet (HarmonyOS). | Main's menus with tick boxes and counts for sources, folders, tags and projects, and priority; a filtered chip names what it shows and has its own clear button. |
| Date and reminder picker (flow 9, Reminder A1) | A sheet with a date. | A popover at the date (a sheet on HarmonyOS): the month, Today / Tomorrow / the day after / Next week, Remind me (None, 9:00, 13:00, 18:00, Other), Repeat (Never, Daily, Weekly, Monthly, Custom), Priority, Clear and Done, and the line as it will be written to the file. |
| Arriving reminder (flow 9, Notify A1, A2, A4) | A plain notification; on the iPad Done or Later closed the app. | Done and Later (In 10 minutes, In 1 hour, Tomorrow 9:00) write into the file (iPad and Android); several missed come as one "N missed reminders" with All later and Open Tasks (iPad with Done per task); opening lands on the line with "Reminder, today 16:00 · Opened at the task on line 9" and Done, Later and Tasks; with notifications off, Tasks says so with Open Settings. HarmonyOS has a New task button and Main's wording for its banner and missed card. |

## Made the same in round 16 (flow 10 and search)

Scanning existed in no app, so flow 10 is built here for the first time from its prototype (Main, with the
Capture, Review, Save and Result boards for detail). The same round gave all three apps a background queue that
reads handwriting for search.

| Area | Was | Now |
|---|---|---|
| Starting a scan (flow 10) | No scanning. | New › Scan in the library (into the open folder) and Scan in a notebook's Add page / Insert (Capture A3), where the device can scan. |
| Capture (flow 10, Capture A1, A4) | — | The system scanner where there is one: VisionKit on the iPad, the ML Kit document scanner on Android's Play build (falling back to Inkstead's camera when its module can't be had), the system DocScan on HarmonyOS. Inkstead's own camera (Capture A4: manual capture, flash, filter, grid, "Page N", "Review N") on Android's F-Droid build, which stays free of Google code. |
| Review (flow 10, Main, Review A1) | — | "Review scan" with "N pages · New PDF in <folder>", Add pages and "Save N pages"; the page strip with "Drag to reorder" (and Move up / Move down for screen readers); four crop corners with perspective correction and "Whole photo" / "Find edges" as non-drag ways; Rotate, Original / Greyscale / Black and white, Use for all pages, Retake, Delete and a discard check. |
| Save as (flow 10, Save A1–A3) | — | "Save scan" with New PDF (through the core's import), Notebook pages (each scan a locked picture to write on, in a new notebook or before/after a page of the open one) and Note attachment (`![[file.pdf]]` added to the note); name, folder, the path line, Recognize text with an estimate; the button names the choice. |
| Result (flow 10, Result A1–A3) | — | The PDF opens with "Saved to <folder> as <name>.pdf"; recognition runs through the core's OCR with "Recognizing text · page N of M"; the words are then found by search and selectable; any PDF without a text layer offers "This looks like a scan. Recognize text?" with Not now and Recognize. |
| Camera access off (flow 10, Result A4) | — | A screen with Open Settings and "Import a photo or PDF instead" (iPad and Android; HarmonyOS's system scanner asks for the camera itself). |
| Handwriting search (flow 5) | Handwriting was found only on pages read when their notebook was open. | A queue reads every notebook's unread pages in the background, open notebooks first, one page at a time; it pauses while writing or recording, in Low Power Mode / Battery Saver and when the device is hot, and skips locked notebooks. Search's "N pages are still being recognized" counts down with the reason when paused, and results fill in. Android's Play build and HarmonyOS; iPad. |

## Made the same in round 17 (scanned pages)

| Area | Was | Now |
|---|---|---|
| Scanned notebook pages (flow 10) | Read only when Recognize text was on at save (Android, HarmonyOS) or never (iPad); a hit opened the notebook at no page; thumbnails blank. | Read at save with Recognize text (now offered for Notebook pages on the iPad too) with a toast in the editor, and otherwise by the background queue, which counts them in "N pages are still being recognized"; global search shows "Scan, p. N" and opens the page with the words boxed, and the find bar finds and boxes them (iPad, Android); the page strip and pages panel draw the scan; a notebook made from a scan has it as its cover on the iPad; Android's "N pages added" shows over the editor. |

## Made the same in round 18 (app-only)

Closed the gaps of "Still open" that needed no core change: flows 1, 8 and 11 on all three apps, flow 6's quick
mode and tape, and HarmonyOS's gaps in flows 5 and 9.

| Area | Was | Now |
|---|---|---|
| Library (flow 1) | No Scan quick action; Record opened Voice notes; no import progress in the sidebar; Android and HarmonyOS kept the import sheet open; folders sorted by Name. | Scan among the empty library's quick actions where the device can scan; Record starts a recording in a new voice note in the Inbox; "Importing, 62%" with a bar on the sidebar card while an import runs, with the sheet closed (all three); Android and HarmonyOS count pages while importing; a folder without its own saved view sorts by Last edited, newest first. |
| Settings (flow 8) | No text size, tap timeout or study reminder; Restore defaults on some groups; Paper, Reduce motion and Show streak on the iPad only; Licenses without the core's crates. | Text size (85–150 % on top of the system's, `md.fontScale`), Tap timeout (200/250/350 ms, `ui.gestures.tapTimeout`) and a daily study reminder (`study.dailyReminder`) on all three; Restore defaults on every group, asking first; Paper, Reduce motion and Show streak on Android and HarmonyOS; Licenses list the core's Rust crates from `tools/licenses/write-licenses.py`. |
| First run (flow 11) | No list of tips seen; Android and HarmonyOS named a notebook before it opened; Android's pen was "Your pen". | "Show tips again" with "N of 4 tips seen" and "Tips you have seen" with the day; the first notebook opens as "Untitled notebook" with "Saved as Untitled notebook. Rename it any time." on Android and HarmonyOS; Android shows a paired pen's own name. |
| Study (flow 6, Make A2, Tape A3) | Quick mode in the card panel; no way to study the tape's cards at once; no Tape pill on Android and HarmonyOS. | Quick mode as the pill over the page with the "Made here" strip and "Study them now" on the tape card, starting a session of just those cards (iPad, Android); the Tape pill in the title bar on Android and HarmonyOS. The iPad no longer crashes when quick mode is turned on in the card panel. |
| HarmonyOS (flows 5, 9) | No find bar in a notebook; handwritten tasks as text; no bar when a reminder opened a task. | Find in this notebook with "2 of 7", Ink / Ink and audio, counts in the strip, boxed words and "Said at"; handwritten tasks as their ink with "Read as"; a reminder opens the note at the task with the "Opened at the task" bar. |

## Made the same in round 19 (core gaps)

Wired the core calls of #137 and #142 into the iPad (#146), Android (#143) and HarmonyOS (#144), and closed
HarmonyOS's gaps in flows 4, 5 and 6. #142 added the two calls this round found missing: writing on an inserted
page, and a mark's kind.

| Area | Was | Now |
|---|---|---|
| Study (flow 6, Review A1) | No star on a card; HarmonyOS had no quick mode, "Made here" or "Study them now". | The star beside Read aloud, amber when on, kept by the core (`study_star`), so it syncs and survives a reset, also in practice runs (all three). HarmonyOS has quick mode's pill with the "Made here" strip and the tape card's "N cards in Deck" with "Study them now". |
| Tasks (flow 9) | Handwritten tasks took no date or reminder, so a reminder never opened a page; no Correct under "Read as". | The date and reminder picker works on notebook checkboxes (`set_task_fields`): date, reminder, repeat and priority; their reminders are scheduled like Markdown ones, Done ticks the box on its page, and a reminder opens the notebook at that page with the task's line boxed and "Opened at the task on page N". Correct beside "Read as" opens one field per word and stores the fix by the word's strokes (`correct_recognized_word`); clearing a field reads the word again and takes the fix off (all three). |
| Settings (flow 8) | No "Add the Welcome notebook again". | The row under "Start the welcome tour again" in General, also found by settings search; the notebook shows in the library at once (`add_sample_notebook`), on all three. |
| PDF and ePub (flow 4, Mark A1/A2) | No Your outline, Insert page after, Underline or Strikethrough; HarmonyOS had no page-edge pull. | "Your outline" under the contents: add this page (ePub: this chapter), rename, heading or subheading, remove. "Insert page after" adds a lined page that sits in reading order ("112 +1"), shows over the PDF with "Inserted after page N · the PDF file stays the same", Back and Delete page, and takes the reader's pens and eraser (`open_inserted_page`, #142). Underline and Strikethrough beside the colors in the selection menu, drawn as lines and shown underlined or struck through in the notes list; a mark's menu switches it between highlight, underline and strikethrough (`set_highlight_kind`, #142). HarmonyOS has a grip on the page's right edge to pull the margin out. |
| Sync (flow 7, Status A2) | No "Last change from …". | "Last change from Galaxy Tab, 2 min ago" on the status card, from `last_change_device`; "Last sync" when there is none yet, the device is unknown, or the change came from this device (all three). |
| HarmonyOS search (flow 5) | No ink in global search results. | A handwriting hit shows its line as ink with the found words marked, where the core gives word places. |

## Made the same in M10 (flow 12, Android and HarmonyOS)

Flow 12 "Ink tools and live math" on Android (#153) and HarmonyOS, against the chosen variants (chip A1, fill A1,
settings A1, live math A1, card A1, errors A1, page-menu switch A2). The core parts are #150 and #151. The iPad
has its own round.

| Area | Was | Now |
|---|---|---|
| Finger modifiers (PEN-31, chip A1) | No second behavior for the pen. | A finger resting on the page while the pen writes, or landing just before it, is the modifier; the core's tracker decides (palm, 10 pt, one finger). The core's rule gives the behavior per tool: fill for the highlighter, straight lines in 15° steps from where the finger landed, the other eraser mode, add to or take away from the lasso selection. A pill above the finger shows the behavior's icon in the accent color and its name, shifted inward near the edges, and fades when the finger lifts. |
| Fill within lines (PEN-32, fill A1) | The highlighter only drew strokes. | The highlighter's panel has Stroke and Fill within lines, Close gaps 0 to 5 mm (synced) and the line about the held finger. The wet fill comes from the core's outline with a dashed ring at the pen tip; pen-up keeps it as one object under the ink, drawn from its outline in its color and opacity. |
| Settings (settings A1) | — | Pen and handwriting has Finger held: the switch, then a row per tool with its choices and Nothing last, marked "Follows you"; settings search finds it. |
| Live math (AUD-21, page A1, switch A2) | — | Page menu: Live math with Off, This page and Notebook, and "Each page keeps its own variables". Answers in light blue after the =, soft accent highlights on declared names, the warm flash and the toast "p changed, 3 answers updated". The page is read again about a second after the pen lifts and when it opens. |
| Answer card and errors (card A1, errors A1) | — | Tap an answer: a ring and the card with the values filled in, Read as (the LaTeX), Uses, and Keep as ink, Copy, Hide (above the line when the tray leaves no room below). "?" and "Loop" in the warning color with a dotted underline; tapping says which name is missing, which lines loop, or why it is undefined. Keep as ink writes the answer as strokes in the current pen. |
| Android handwriting places | ML Kit's words had no place on the page, so every word got the whole page as its box. | Pages are read line by line and each word gets its line's box, so live math knows where a line ends (and search hits sit on their line). |
| HarmonyOS stubs | The core's M10 calls in `index.d.ts` (#150, #151) had no stub, so the app did not build. | The stubs answer them (no fill, live math off, the switch kept in memory). |

Seen on the Android tablet emulator: fill stops at the lines and lies under the ink; the switch is stored per page
and for the notebook in `book.json`; `1+1=` gives 2; `X=7` and `X+1=` give 8 with X highlighted; the card, Keep as
ink, "X isn't on this page" for `X=T`, and "X changed, 1 answer updated" after undo and redo; Settings shows Finger
held. HarmonyOS was built and tested with hypium only (574 tests).

Shapes with a held finger, the last part of PEN-31 there, came later in their own PR:

| Area | Was | Now |
|---|---|---|
| Shape panel with a held finger (PEN-31) | Shapes kept their own handling; a held finger did nothing. | The synced `gestures.fingerModifier.shapes` applies while a panel shape is dragged, as on the iPad: Keep proportions makes the box square on its longer side, towards the pen (square, circle); From the center grows it around the pen-down point; Nothing leaves it. A finger landing mid-drag changes the preview at once and the behavior holds until pen-up. Lines and arrows still run from pen-down to the pen, and free drawing and connectors don't take the finger. The chip shows a square or a circle with its center. Android: `CanvasGestures.shapeRect`, hooked in `InkSurfaceView`; HarmonyOS: `shapeDragRect` in `ShapeCatalog.ets`, hooked in `CanvasInput` and `PageCanvas`. |

## M10 on the iPad (flow 12)

Built against the chosen boards of flow 12 ("Chosen design") and PEN-31, PEN-32 and AUD-21, on the core of #150 and
#151. Android and HarmonyOS follow in their own round.

| Area | Now on the iPad |
|---|---|
| Finger chip (chip A1) | A finger held still on the page while the Pencil writes is the modifier (`UITouch.type` `.direct` next to `.pencil`, through the core's `FingerModifierTracker`): the pill above the finger shows the behavior's icon in the accent color and its name, shifts inward near the edges and fades when the finger lifts. A held finger never scrolls; past 10 pt it is a normal gesture again; palms don't count; off while fingers draw and in read mode. |
| Second behaviors (PEN-31 table) | Highlighter: fill within lines (a finger landing mid-stroke turns the whole stroke into a fill). Pens: straight line from that point, 15° steps. Eraser: the other mode while held. Lasso: add to or take from the selection. Shapes: keep proportions or grow from the center. |
| Settings (settings A1) | Pen and handwriting → Finger held: the switch and one row per tool with its choices, Nothing last; "Follows you" (synced through `gestures.fingerModifier.*`). |
| Fill (fill A1) | The highlighter panel above the tray has Stroke \| Fill within lines and, with Fill, the gap closing (0–5 mm, synced) and the hint about the held finger. The wet fill follows the pen inside the lines with a dashed ring at the tip; the kept fill is an object under the ink, drawn from its outline, undone in one step and reached by both erasers. |
| Live math page (live math A1) | The page menu has Live math: Off, This page, Notebook, with the line about variables per page (switch A2). After the pen lifts the page is read (`recognizeForSearch`, then `live_math`): names get the soft accent tint, answers come after `=` in light blue handwriting, a changed value flashes warm with its answers and the toast says "p changed, 3 answers updated". |
| Answer card (card A1) | Tapping an answer rings it and opens the card under it: the line with the values filled in, the LaTeX it was read as, the names it uses, and Keep as ink (the answer becomes strokes, one undo step), Copy and Hide. |
| Errors (errors A1) | "?" and "Loop" in the warning color with a dotted underline; a tap explains which name is missing and what to write, or which lines need each other. Duplicate declarations are both marked. |

Not seen yet: the modifier with a real Apple Pencil (the simulator has none; unit tests cover the rule and the
tracker), and live math answers in the simulator depend on Vision reading the handwriting.

## Before 1.0: pressure curve, images out of a note, the math model

| Area | Was | Now |
|---|---|---|
| Pressure (flow 8, Pen A1; PEN-03) | No pressure curve; the pen's pressure went to the core as measured. | Pen and handwriting › Pressure, under Writing hand as in the prototype: three cards, Light, Default and Firm, each with its curve drawn (left to right in every language), "This device only", and the line that it changes new strokes only. The pen's pressure goes through the curve before the core stores it (iPad: the canvas, PDF pages, the zoom window and the study scratch pad; Android: the ink surface; HarmonyOS: pages, PDF pages and handwriting blocks). "Check your pen" draws with the curve and says "Pressure now: Firm". Settings search finds it ("pressure", "firm", "curve"); Restore defaults sets Default. The curve is the core's (`ink::pressure`, device key `pen.pressureCurve`); a custom curve is applied but has no editor yet and selects no card. |
| Image out of a note (UI-12) | Images could be dragged into a note, not out. | On the iPad dragging the embed line (`![[photo.png]]`) drags the image file itself; on Android and HarmonyOS the formatting bar shows a "Drag image" chip while the caret is on an image embed. The image goes to other apps and to the other side: a page makes it an image object, a note embeds a copy. |
| Handwritten math (AUD-18) | Math read handwriting through the text recognizer only; the F-Droid build could not read it at all. | Audio and AI › Handwritten math lists the math model from the signed model list with Download, progress, Stop and Delete, like the speaker model. With it, Math reads the lassoed strokes in the core (fractions and roots too) on all three apps and in the F-Droid build. |

Not seen yet: the curve with a real pen (simulators and emulators give no pressure), the image drag to another app
on a device, and the math model's download through a published list (tried with a test list in the core's tests).

## Backup and folder sync (flow 8, SYN-19)

| Area | Was | Now |
|---|---|---|
| Automatic backup and its location (flow 8) | The schedule only worked with a WebDAV server; no "Backup location", and HarmonyOS backed up only while the app was open. | Backup › "Back up to a folder" on all three, next to the server sign-in: iCloud Drive or a folder from Files on the iPad, the system folder picker on Android, the document picker on HarmonyOS. The set-up page then shows "Backup location" with the folder's name, Back up now, Automatic backup, Encrypt backup, "Choose another folder", Restore and Disconnect. Scheduled backups run in the background while charging on all three (HarmonyOS through WorkScheduler). |
| Signing in to a server | Address, user name and app password only. | A Nextcloud / Other WebDAV switch: Nextcloud opens its own sign-in page in the browser and waits ("Sign in and allow access in the browser…", Cancel, a 20-minute limit); Other WebDAV keeps the three fields. The same card for backups, for sync and for joining. |
| Folder sync over WebDAV | Not built. | Sync and devices › Change method (iPad) or the ways list (Android, HarmonyOS): "WebDAV or Nextcloud" with the server and user, Sign in again and Disconnect, or Set up; the join page has "Continue with WebDAV or Nextcloud". |

Not seen yet: these screens were built and unit tested, not photographed; on HarmonyOS they were built and
tested with hypium only.

## Before 1.0: headings from the handwriting, notebook settings, paper options (flow 2)

Laid next to flow 2's chosen boards (Templates A1, Pages A1 + A4 tabs) and the prototype's More menu.

| Screen or behavior | Was | Now |
|---|---|---|
| Add page (Templates A1) | Papers and Where only; a new page took the size of the page before. | Beside the papers: Paper color (white, cream, gray, dark swatches), Size (A4, Letter, A5, Endless chips), Orientation (Portrait, Landscape; not for Endless), Where, "Use for new pages", and the foot line "Lined, cream, A4 portrait". The previews take the color and the size. The sheet starts with the notebook's paper for new pages, or the paper of the page before (the core's `new_page_paper`). Change paper picks the template and color; the page keeps its size. |
| Paper on the page | White (or the tinted page of the dark theme) on every page. | Each page shows its color: cream and gray on light pages (a tinted dark page stays tinted), dark paper with light lines in every theme. The SVG previews and thumbnails carry the color (core `paperColor`). |
| Endless pages (PAG-02) | Not offered. | An endless page is A4 wide and grows by half a page whenever ink comes within half a page of its foot; leaving the page trims it back to its ink (never under A4). |
| Notebook settings (More) | "Not part of this prototype yet"; no sheet. | More → Notebook settings, built from the Add page sheet's parts because no board draws it: "New pages get" the paper of the page before or this notebook's paper (with the paper's line, Change, and the Add page sheet as "Paper for new pages" with Save), Reading direction (Left to right, Right to left; lined paper's margin moves), and "Live math on every page" where live math exists. |
| Headings (Pages A4, Outline tab) | The outline's own headings only. | Under the outline's items: "Headings found in your handwriting. Tap one to jump there." on the accent container, then the found headings in Caveat (22 pt, level 1 at 20 pt and indented), the page number at the end, the open page's top heading raised; a tap opens the page at the line. Without items of its own the pages panel groups the pages under the found top-level headings ("48 pages, grouped by your headings"). |
| The margin's side | The iPad put lined paper's margin on the right in Arabic, Android and HarmonyOS always on the left. | All three follow the notebook's reading direction (PAG-03 asks for the notebook's direction, not the app's language). |

Not seen yet: these screens were built and unit tested (core, iPad with the real core, Android with the stub,
HarmonyOS hypium and assembleHap), not photographed. New notebooks still start left to right, also in Arabic, so an
Arabic notebook needs Right to left once in Notebook settings. Ink on dark paper keeps its stored color (the tinted
page's ink adjustment is not applied to dark paper).

## Photographed

The screens above on the iPad Air 11-inch simulator (landscape) and the Android tablet emulator, each in the
dark theme in English, in Arabic (right to left) and at the largest text size: the library with the sample
and the sidebar, the sample's first page, settings search with results and with none, and Sync and devices
with sync off. Arabic found one fault, fixed here: the iPad's "1 result" and "2 results" in Arabic leave out
the number, and the string still passed it first, so the app crashed; the Arabic forms now name their
arguments by position.

## Checked and already the same

- Tokens: all three read `Tokens.swift`, `Tokens.kt` and `Tokens.ets` from `tools/tokens`; the Material type roles on
  Android map to the type scale (`InksteadTheme.kt`), and HarmonyOS uses `TypeSize` and `FontWeights` directly.
- Sheets, dialogs and menus are tinted on Android (`InkWindows`) and HarmonyOS (`SheetStyle`).
- Library tiles, the sync status line in the sidebar footer, the lock screen ("Inkstead is locked", Unlock), the
  voice notes screen ("Say it, and it is written down") and the search field's words match.
- Touch targets use the `hit-target` token (44 pt, 48 dp, 48 vp); new controls here do too, and every new
  screen has headings and labels for VoiceOver, TalkBack and the HarmonyOS screen reader.

## Made the same before 1.0 (flow 1, import)

Laid next to flow 1's prototype (Choose backup A1, Report A2) for what the import sheet still lacked.

| Screen or behavior | Was | Now |
|---|---|---|
| OneNote, step 2 (Backup A1, OneNote) | "Choose in Files" for `.one`, `.onepkg` and `.mht`. | "2. Connect your account" with Sign in with Microsoft (the system browser sheet on the iPad, a Custom Tab on Android, the browser on HarmonyOS; dimmed with "Not configured in this build" without a client id), the read-only line, then "Signed in to Microsoft" with Sign out and the notebooks with their section count to tick (all ticked). The steps say "Sign in with the Microsoft account that holds your notebooks" and "Pick the notebooks to bring over". "Or choose a OneNote file" keeps the file route. Importing counts "Page N of M". |
| Options (Backup A1, "3. Options") | — | Keep the folder structure, Keep handwriting as ink, Bring recordings along, Recognize handwriting now, each with its line, as switches under the export; only the ones that do something for the app (none for Obsidian, Niman, Evernote and Other files). |
| Noteful and StarNote | PDFs copied as they are. | PDFs with their handwriting back as ink, a folder of PDFs with its folders, or a backup archive (`.zip`, `.nbk`). |
| Goodnotes and Notability | Notebook files (the iPad also a folder of them, flattened). | A whole backup folder with its folders kept (Android and HarmonyOS: "Or choose a whole backup folder"). |
| Choose an app (Choose A1) | — | "How to export from each app" under the apps. |
| Report (Report A2) | Findings without buttons. | "Open pages" opens the notebook a finding is about; "How to unlock" says how to remove the password in OneNote, Evernote or the app named. |

## Made the same before 1.0 (accessibility, app lock, motion)

The last code of "Code still to write before 1.0" for the screen reader, locked notebooks and two animations.

| Area | Was | Now |
|---|---|---|
| Saying the tool (UI-20 item 11) | Only Android said the tool when it changed. | VoiceOver and the HarmonyOS screen reader say it too, also from a pencil's double tap or a shortcut, never when the editor opens. Settings › Accessibility › "Say the tool when it changes", on by default, follows you. |
| New content from another device (UI-20) | Nothing was said when another device's ink arrived. | "New content from Galaxy Tab" (the device whose change arrived last, by its name in the device list, or "another device") when strokes land on the page on screen, at most once per 30 seconds; a restored page version says nothing. "Say when another device adds to the page" turns it off. All three. |
| Large toolbar label (UI-21 item 3) | A long press on a toolbar button at the largest text did nothing (the iPad lasso bar had the Large Content Viewer). | Past 1.5 times the text size the name shows large: the Large Content Viewer on the iPad's tool tray, title bars and formatting bar, a tooltip on Android's tray, title bar buttons and insert group, a popup on HarmonyOS's tool tray. |
| Hidden titles with the real core (PAG-25) | Checked with the stub core only. | Checked against the real core on the iPad simulator and the Android emulator: a closed locked notebook is "Locked notebook" in the library, Recent, the quick switcher (not found by its name), search and the graph, its tab lists it as locked, and its name comes back once it is opened or "Show titles of locked notebooks" is on (a unit test on the iPad and an instrumented test on Android, both with the real core). |
| The system check before a locked notebook opens | The iPad's Face ID or passcode sheet said "Open “Lab”" and Android's prompt named the notebook, also while its title was hidden: anyone holding the tablet saw it before being checked. | "Open “Locked notebook”" (iPad) and no name under Android's prompt while titles are hidden; HarmonyOS already said "Open locked notebook". Seen on the iPad simulator with the real core. |
| Recent shelf (motion) | A plain row that stopped wherever the fling ended. | It settles on a card after a fling and a notebook opened again slides to the front, with `recent-shelf` (spring-smooth), on all three. |
| HarmonyOS tabs (motion) | Changed at once. | The strip scrolls to the open tab, as on Android, and the open tab's background fades in with `select`. |

## Still open

Against the prototypes, these parts still differ. They are larger than this pass and are listed so the next
one can take them flow by flow.

- **Ink tools and live math** (flow 12): the finger modifier and its chip were not seen working on a device (an
  emulator can't hold a finger while a pen writes). HarmonyOS reads no contact size before API 15, so a palm is kept out only by the guard after
  the pen lifts, and its answers use the system font instead of a handwriting-like one. HarmonyOS screens were not
  seen on a device.

- **Settings, per group** (flow 8): not built yet: the Sync Plus plan row. Automatic backup's location is a folder
  or a server, chosen on the Backup page rather than in a row of its own; the iPad's iCloud Drive choice needs the
  owner's iCloud container. The pressure curve has no editor for a custom curve. Text size reaches no dropdown menus on Android and needs API 13 on HarmonyOS
  (the system size stays on API 12); the study reminder was seen scheduled, not firing. Palm sensitivity is not on HarmonyOS (its touch events
  carry no size), Increase contrast not on HarmonyOS. On the iPad the header "Apple Pencil Pro connected" is not
  shown (the app cannot tell which pencil is paired), Language keeps the in-app picker, the library card shows no
  count or size, and the Sync group keeps its own page. Some scope tags differ where the app stores the setting differently (Double tap and
  Squeeze stay on the iPad; Increase contrast stays on the device). The pen test page was tried with a finger
  only; the simulator and emulator give no pencil pressure. HarmonyOS was built and tested with hypium only.
- **First run** (flow 11): tips seen before round 18 show without the day they were seen
  (it was not kept then); HarmonyOS has no pen name (no stylus detection, so no pressure or tilt line and no palm
  guess), and Android names a pen only when the system gives a name a person would know. The writing hand does not move the iPad's flashcard
  panel or the tool tray's system popovers. HarmonyOS shows its tip bubble centred above the tray and has no
  indexing percentage (its reindex runs in one call, `refreshIndex`). The palm guess was not seen on a device
  (simulator and emulator touches are never palm-sized). Opening a folder of new Markdown files blocks the iPad
  for minutes while the core adopts them (seen with 30,000 notes; in the core's open, there before this round).
- **Sync** (flow 7): Six words (Pair A3) come from the core (EFF short word list, `spake2`) on all three apps. Unlike
  the prototype, the new device asks for the server address under the six fields and the old device shows it under
  its words, because the words do not carry it; over the same Wi-Fi without a server there are no words, only the
  QR code (the new device cannot find the old one by words alone). Storage in the popover (the core does not report it), and "Last change from …" shows on the status card only, not in the sidebar card or the popover; the
  options Attachments and audio Wi-Fi only / Always (no network rule for attachments in the core) and Keep
  everything offline (every notebook is already a file on the device); Your own cloud has no provider client ids
  in this build, so it stays dimmed, and the server screens of Own A1–A4 (invites, the server test) are not
  built; Inkstead Sync plans (Plans A2–A4) wait for the hosted service. The sidebar card keeps its own words, not
  "Synced" / "Up to date · N devices". "Tell me when sync stops" differs in its default between the iPad and
  Android/HarmonyOS, and fires on Android and HarmonyOS only while the app runs. HarmonyOS was built and tested
  with hypium only; the Arabic and largest-text screens of this round were not photographed.
- **Library and import** (flow 1): The OneNote sign-in picks whole notebooks, as the prototype does, not single
  sections, and was only tried against a made-up account (no Microsoft app in this build); a page with typed text
  and handwriting becomes a note and a notebook beside it, not one notebook page with a text block as the spec
  says. "How to export from each app" is a list sheet on the iPad and a dialog on Android and HarmonyOS, not a
  page of its own. Recordings are not counted while importing (no import report has a recording
  count), and Notability's recordings are not imported at all. The All notes count is the items at the top of the library, not every note in it. A folder whose view was saved only for a
  grid/list change keeps Name as its order. On the iPad the import sheet keeps its full height when the
  content is shorter and the toolbar shows icons only at the largest text sizes. HarmonyOS keeps its plain
  notebook tile under a core-drawn cover, other notebooks show their cover, not their first page, and no Arabic
  screenshot of the new screens was taken on the iPad.
- **Editor** (flow 2): bookmark ribbons are always red because the core keeps no bookmark color. The Add page
  sheet's other categories (Planners, Study, Music, My templates) and "Import PDF page" wait for templates; Before
  this page is missing on HarmonyOS (After this page and At the end only). Headings are found from the recognized
  text the search queue writes, so a page that was never read has none. Saved pens keep no opacity (Android), and
  Android and HarmonyOS have no "Convert to text" for a selection, because recognition there reads a whole
  page without word positions. HarmonyOS has no Share, Find in notebook, opacity, color wheel, Share as image,
  pages list or "Before this page", and keeps its More menu as a system menu and its sheets as half-sheets.
  The strip shows the saved previews, so a page that was never saved shows its paper only. No Arabic or
  largest-text screenshots of the new screens were taken.
- **Markdown** (flow 3): the source view is the same text view in the code face, not a card with line numbers;
  the link picker sits above the formatting bar, not under the caret; the formatting bar has no voice note button
  (the editors cannot record into a note); Note info shows no "Synced". Bases have no Calendar view and no
  "Property type" (a base stores no types); only and-joined filters become chips; a base block inside a note keeps
  its view settings only while open; Android and HarmonyOS have no "+" for a new view. HarmonyOS keeps its outline
  in the info panel, has no "Move to" accessibility action (ArkUI has no custom actions), its screen readers don't
  read the chips in the live view, Backspace at the start of the first line deletes a chip until the next redraw,
  and none of the new HarmonyOS screens were seen on a device. On Android in Arabic the editor lays out English
  lines right to left, and the live formula block on the iPad simulator shows a KaTeX error.
- **Tasks** (flow 9): a handwritten task's reminder was checked by tests, not with a real notification on a
  device; clearing a correction gives the word as read from its strokes alone, not the page's first reading; on
  Android Correct needs the word's strokes, which ML Kit's whole-page reading rarely gives (it then asks to open the
  page first), and the F-Droid build cannot read a word again, so a cleared correction stays until the page is read
  again; the iPad's date picker shows no "written to the file as" line for a handwritten task;
  the iPad has no ink or "This evening" / "Pick a date" in the notification (a Notification Content extension) and
  no lock-screen missed summary; Android has no Done per line in the missed summary and no ring around the opened
  task; saved views stay on the device that made them; HarmonyOS keeps the system's Dismiss and 10-minute Later
  (Done as a notification action is a system API there), does not recolor task ink for the dark theme, and none of its new screens was seen on a device.
- **Language button** on the welcome: the language is in Settings › General on all three.
- **Settings icon**: a gear on the iPad, the sliders icon on Android and HarmonyOS (`design/icons` has no
  gear yet).
- **Study** (flow 6): there is no filter for starred cards (only Home A4, which was not chosen, shows one);
  the quick-mode header does not say "· Quick mode"; the scheduler note gives no review
  count (the preset does not keep one); the source page shows the page's
  saved preview, so typed text boxes may be missing, and pages of locked notebooks are not drawn there ("This page
  can't be shown here."). HarmonyOS was built and tested with hypium only; no Arabic or largest-text screens of
  this round on Android, and only the light theme on the iPad.
- **Recording and search** (flow 5): the transcript with real words is unseen until the signed model list is
  published (the `speech-models` release returns 404, so no model can be downloaded), so the spoken search marks,
  "Said at" with passages and the transcript flags are checked by unit tests only; global search finds handwriting
  once the background queue has read the page (see the queue below); Android boxes a word only when the core can give it its own strokes, which ML
  Kit's whole-page reading rarely allows; Android shows the "waiting for a speech model" card beside a finished
  transcript while a job is queued; HarmonyOS shows a handwriting hit as ink only where the core gave word places,
  and none of its new player, panel, dialog or find bar was seen on a device.
- **PDF and ePub** (flow 4): the fifth highlight color is still orange where the boards show purple (each highlight stores its color and the
  core writes "orange" into the notes file, so purple would change stored data); an inserted page takes the pens and eraser only (no lasso or excerpt pen;
  HarmonyOS has no undo there and Android's undo acts on the PDF page), shows over the PDF instead of inline and
  can't be zoomed, and its tiles show its paper, not its ink; HarmonyOS has no page strip, so Insert page after is
  in the page grid only; Android and HarmonyOS switch a mark's kind in the PDF reader only, not in the ePub reader;
  the extra margin keeps one right-hand lined margin (Side Left or Both, the paper and
  "Selected pages" need the core); the Ruler is not in the PDF tray (PDF ink is saved without the ruler, which
  lives in the notebook canvas); the excerpt pen cuts the box around the loop and can't name what it caught
  ("Figure 4.3"); ink notes beside ePub text (ePub A4) need the core; HarmonyOS's page-edge pull sets the margin on every page (its pages share one
  canvas) and does not ask before removing a margin that has ink in it, and none of its new reader screens were seen on a device; the iPad ePub outer margin is
  narrower than the board's, because Readium uses one gutter for the margin and the column gap.
- **Scan** (flow 10): the cameras themselves were not seen (the simulator has no document camera, the emulator's
  ML Kit module would not download, and there is no HarmonyOS device), so capture was checked with sample photos fed
  into Review; HarmonyOS has not run at all. Android's F-Droid build has no edge finding (manual corners) and no
  text recognition, so it offers no Recognize text; ML Kit reads Latin script only, so Arabic is not recognized on
  Android; HarmonyOS's Core Vision Kit takes no language choice. Recognized words cannot be corrected (the core has
  no call to store a correction); the core's Scan hit for a notebook picture names only the picture, so the
  apps find its page themselves, and boxes are left out for a rotated picture (iPad); HarmonyOS does not find a
  synced scan whose page has no preview yet and was not seen running; the iPad's Recent strip shows the cover
  color, not the scan; the iPad has no "Add to a notebook" picker from the library; HarmonyOS's note
  attachment always goes at the end of the note.
- **Background handwriting queue**: the core's count of pages to read includes locked notebooks, so with one the
  search note never fully goes away; ink on PDF pages (`File.pdf.ink`) is not read, because the core has no list of
  those pages; Android's F-Droid build has no handwriting recognizer, so no queue runs there.
- **HarmonyOS** screens were not seen running (no emulator here); check them on a device.
