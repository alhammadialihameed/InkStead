# The element list for 1.0

The answer to "The full element list, its groups and build order" (issue #234) on the map "Design system complete for 1.0". Decided with the owner on 18 November 2026. It merges [needs-1-0.md](needs-1-0.md) (what 1.0 needs, issue #233) with the app inventory (issue #232, branch `wayfinder/apps-element-inventory`), and takes in M12, which is built before 1.0 (ROADMAP, Phases 2 and 4).

Words as in [GLOSSARY.md](../../GLOSSARY.md). "In design system today?" says where the element stands now; the catalog (the artifact "Finished element pages") is only a drawing to start from. An element is finished when its element page is in `design/elements/` and the contrast test passes (issues #237, #239).

## Rules

- **What is an element:** anything with its own edge, header, state or behaviour that appears in more than one place. A screen arrangement of elements (the Recent shelf: a row of Notebook tiles) is not.
- **Not elements:** page content (planner pages, paper templates, the Welcome notebook); how ink is drawn (fill within lines, mirrored ink, watercolor paint, find marks); the ring that grows under a long press (motion); what the platform draws (notifications, system pickers, permission prompts, app icon actions, assistant results). Back gestures (predictive back, the back-gesture toast) and Liquid Glass with its fallbacks are written on the pages of the elements they belong to.
- **Every view an app draws today** becomes exactly one element of this list, or it goes and an element replaces it. There is no third way. A view that fits nothing means the design is extended first: design system first, then the app.
- **Design first:** Author colors and mounts ("Show in My library", M8) have no drawing yet; they are drawn on every platform and approved by the owner before group 9 is built. The flow 8 canvas note for the encrypted notes recovery code is corrected to twelve words (decision 3) before Recovery code is drawn.
- **Build order:** the groups in the order below. Groups 1 to 4 are needed by every screen; within group 1 the Switch and the Button come first. Groups 5 to 10 follow the order of the flows in Phase 4.

## 1 Controls (17)

Every screen; the switch and the buttons are built first (the beta readability faults).

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Button | primary, secondary, quiet, danger, icon; floating action button and extended FAB (Android, P3); text buttons in sheet headers (decision 25) | All flows, all milestones | yes: `Button` | catalog |
| Switch | in a settings row with hint | Settings (M2b, M9) f8; Sync f7; Tasks reminders f9 | yes: `Switch` | catalog |
| Checkbox | settings choice; task in a note or list; on-page checkbox object and "Make a checkbox" offer next to a drawn square | Settings f8; Markdown tasks (M2) f3; Keep-style checklists and handwritten checkboxes (M6) f2, f9 | yes: `Checkbox` | catalog; on iOS a checkmark in the row or a switch (#236); task boxes in notes are note content drawn the same everywhere |
| Segmented control | on a sunken track | Pages panel (M1) f2; Summarize form (M5) f5; Gestures (M9) f8; backup password or recovery code f8 | yes: `SegmentedControl` | catalog |
| Tabs | view tabs on a sunken track (Markdown views, Study Decks / Statistics) | Markdown views (M2) f3; Study (M7) f6 | yes: `Tabs` | catalog; switches views in one screen; native per platform (#234); apart from Document tabs |
| Slider | target retention, eye comfort strength, graph variables, color opacity | Deck presets (M7) f6; Eye comfort (M9) f8; Graphing (M5) f12; Color picker (M1) f2 | prototype only | `WidthSlider` covers pen width only |
| Stepper | daily limits | Deck presets (M7) f6 | prototype only |  |
| Text field | label above, with Clear, error, disabled action after Clear, password with strength bar, multi-line (edit a cue), template fields | All flows; Encryption (M8) f8; Templates with variables (M6) f3 | yes: `TextField` | catalog |
| Search field | sidebar, inside sheets and pickers, settings search | Search (M2, M5) f5; Settings f8; pickers f1, f10 | yes: `SearchField` | catalog |
| Tag and filter chip | tag, selected, with clear (×), speaker chip, parsed chip (date, +project, @context), alternative-word chip, "New" chip | Tags (M2) f1, f3; Search (M5) f5; Tasks (M6) f9; Transcript (M5) f5; Recognition (M5) f5 | yes: `Tag` | catalog |
| Filter menu chip | chip with chevron and value | Search filters (M5) f5; Tasks filters (M6) f9; Table view filters (M6) f3; quiz deck, timer "counts toward" (M7) f6 | prototype only | catalog |
| Choice card | radio card, recommended card, theme card (small pages in each theme), hand card, export format card, sync way card; web page As note or As PDF (M12) | Onboarding (M9) f11; import choices (M8) f1; Appearance (M2, M9) f8; Export (M8) f13; Sync ways (M2b) f7; Web page as a note (DOC-16) f4 | prototype only | Plan cards is a separate catalog element |
| Date quick picks | quick dates, month, Remind me, Repeat, Priority | Task dates and reminders (M6) f3, f9 | prototype only | catalog; opens the Calendar for Pick a date (#234) |
| Calendar | month grid, week columns, week strip, year of study days | calendar.txt and Today (M6) f9; Daily notes calendar (M6) f3; Planners (M6) f2; Statistics (M7) f6 | prototype only | the grid to see or pick a day; Date quick picks opens it (#234) |
| Composer | chat field with microphone that becomes Send; voice-note hold-to-record row with Lock; quick-add bar (todo.txt, calendar.txt, New task) | Ask (M5) f5; Voice notes (M5) f5; todo.txt and calendar.txt (M6) f9 | prototype only | catalog; quick-add bar is a variant (#234) |
| Dialog | asks first: delete, clear, sign out; destructive and cancel actions | All flows | new (was a Sheet variant) | the platform's own alert in our colors (#236, #234) |
| Font picker | font menu with More fonts…, font catalog with preview, fonts in this library | More fonts (UI-27) f2, f3, f8 (M12) | prototype only | M12 |

## 2 Containers and navigation (16)

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Toolbar | editor title bar (decision 6), Markdown title bar with views, reader bar, library heading, selection mode, narrow-window Insert, Android top app bar, Liquid Glass (P4) with solid fallbacks | All flows (M0, M9) | yes: `Toolbar` | catalog |
| Tab bar | iPhone tab bar, Android navigation bar, HarmonyOS tab bar (five tabs, P8, P11), Android navigation rail | Phone layouts (M9) f1, f5, f6, f8, f9 | prototype only | not in catalog |
| Sidebar | library sidebar with library switcher, pinned, folders, tags, saved searches and views, shared libraries, sync card at the foot | Library (M0, M2, M9) f1, f5, f7, f9 | prototype only | element (#234) |
| Side panel | pages panel, note info, transcript, PDF sidebar, source page, card editor; a sheet on phones | Editor (M1) f2; Markdown (M2) f3; PDF (M3) f4; Transcript (M5) f5; Study (M7) f6 | prototype only | element (#234) |
| Sheet | form sheet, bottom sheet on phones, full-screen cover, pushed page inside a sheet, share extension sheet | All flows | yes: `Sheet` | catalog |
| Popover | pen settings, quick menus, card mark details, speaker name | All canvas flows | yes: `Popover` | catalog |
| List menu | overflow (More), item menu, long press at a spot, sort with ticks, filters with tick boxes and counts, note menu with submenus (#174) | All flows | yes: `Menu` | catalog |
| Edit bar | lasso bar, text selection bar (decision 30), object bars (image, shape, text box, table), "what was said" bar under the lasso | Lasso (M1) f2; objects (M4) f2; Markdown (M2) f3; Recording (M5) f5 | yes, as a style of `Menu` today | own element, apart from Menu (#234) |
| Document tabs | tab strip, tab menu, count and All tabs, locked tab, deleted note's tab, tabs pill in the library | Tabs (M9) f13 | prototype only | catalog; the strip of open notes (#234) |
| Split view | divider with grip, Split view menu, top and bottom | Side by side (M9) f13, f4 | prototype only | catalog |
| Floating window | floating tab with grab bar, picture-in-picture window | Picture-in-picture (M9) f13 | prototype only |  |
| Quick switcher | names, commands (>), tags (#), no match | Quick switcher (M2, M9) f5, f13 | prototype only | catalog |
| Find bar | in a notebook, a note, a PDF; counts, previous and next, spoken matches | Search in notebooks and notes (M2, M5) f2, f3, f4, f5, f10 | prototype only |  |
| Page position pill | page number pill, zoom pill, page scrubber with go to page | Page flow (M1, #199) f2; PDF (M3) f4 | prototype only |  |
| Card | status card, library ready card, today's study plan, info cards, quick action card; plan (Inkstead Sync, decision 4: one plan); AI turn-on card (M12) | Sync (M2b) f7; Onboarding (M9) f11; Study (M7) f6; Notebook and PDF info f2, f4; Inkstead Sync (M8, Before release) f7 | prototype only | element (#234); billing period is a choice list with a check in Settings rows |
| Section header | group header, foldable group with count | Tasks (M6) f9; Settings f8; Recent by day (M2) f1 | prototype only | element (#234) |

## 3 Feedback and status (12)

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Banner | danger, warning, success, quiet (handoff, join request), banner that stays | All flows | yes: `Banner` | catalog |
| Toast | plain, with Undo, with one action (Rename, Open, Reopen) | All flows | yes: `Toast` | catalog |
| Tip | raised bubble (decision 5), tip pill, first-open hint over the page | Tips (M9) f2, f11; Circle to lasso (M12) f12 | prototype only | catalog |
| Sync status | pill, sync card at the sidebar foot, Needs attention, indexing bar | Sync (M2b, M8) f7, f11 | yes: `SyncStatus` | catalog |
| Progress | linear bar, bar with count and Cancel, model download with Pause, loader (the mark drawing itself) | Import (M8) f1; Export f13; Backup (M8) f8; Speech models (M5) f5; Moving servers f7 | prototype only | the loader is in `Motion` |
| Empty state | dot-grid drawing, title, line, up to two actions | All flows | yes: `EmptyState` | catalog |
| Context bar | focus mode; also the other bars under the title: practice not saved, quick mode, recognize this scan, reminder at the task, read-only, quick note while locked | Focus mode (M7) f6; Scanning f10; Reminders (M6) f9; App lock (M9) f8 | prototype only | one element, seven variants (#234) |
| Badge | count, Pinned, Sample, New, "Leaves this device", encrypted | Library (M9) f1; Ask (M5) f5; Encryption (M8) f8 | prototype only | Lock badge is apart |
| Reminder card | in-app reminder from the top edge with Done and Later | Reminders (M6) f9 | prototype only |  |
| Stat tile | a number with its label | Import report (M8) f1; Statistics (M7) f6; Free up space f13 | prototype only | coverage marks the import report ready |
| Numbered steps | steps that tick as they happen | Import how-to (M8) f1; Add a device (M2b) f7 | prototype only |  |
| Consent sheet | first recording notice, Send to your engine?, crash report prompt; AI turn-on and turn-off (M12) | Recording, own key (M5) f5; Crash reporting (Before release) f8 | prototype only | catalog |

## 4 Lists, rows and tiles (10)

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| List row | sidebar row, folder row, model row with size and state, recording row, agenda row, shortcut row, drag handle | All flows | yes: `ListRow` | catalog |
| Settings rows | value with chevron, switch row, choice list with check, "Follows you / This device only", Restore defaults, icon tile; AI master switch row (M12) | Settings (M2b, M9) f8; AI on and off (AUD-22) f8 | prototype only | catalog |
| Notebook tile | notebook, note card, PDF and ePub, folder, whiteboard, dashed New notebook tile, Sample, locked, just added | Library (M1, M2, M9) f1, f4, f10, f11 | yes: `NotebookTile` | catalog |
| Cover picker | colors, patterns, a photo, built-in covers | Covers (M9) f1 | prototype only | catalog; a `Cover` preview is in the canvas's design system copy |
| Folder look picker | color and symbol grid | Folder colors (M9) f1 | prototype only |  |
| Search result | snippet with marked words, handwriting label, spoken word that plays | Search (M2, M5) f5, f10 | prototype only | catalog |
| Trash row | days left, Restore, Delete forever | Trash (M2) f13 | prototype only | catalog |
| Version history | timeline row, show changes (added and removed), named version; web page Refresh with changes (M12) | Version history (M8) f13 | prototype only | catalog |
| Quick capture | New sheet tiles (Notebook, Note, Whiteboard) | Quick capture (M6) f1, f13 | prototype only | widgets and the Control Center control are their own elements in group 10; app icon actions are the platform's |
| Template tile | paper template, Markdown template card | Templates (M1, M6) f2, f3 | prototype only | catalog |

## 5 Canvas and ink tools (34)

Phase 4 flows 2 and 12.

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Swatch | round pen, square highlighter | Pens (M1) f2 | yes: `Swatch` | catalog |
| Width picker | three widths | Pens (M1) f2 | yes: `WidthPicker` | catalog |
| Width slider |  | Pens (M1) f2 | yes: `WidthSlider` | catalog |
| Tool button | with ink bar, Draw with finger toggle (decision 13) | Pens (M1) f2; finger drawing (M4) f2 | yes: `ToolButton` | catalog |
| Tool tray | floating tray (glass, P5), side rail, docked top, iPhone floating bar with pen fan (decisions 7, 22), HarmonyOS collapsed pen panel, More tools | Pens (M1), custom toolbar (M9) f2, f4, f12 | yes: `ToolTray` | catalog |
| Pen box | pen tiles in named groups; watercolor: width, wetness, paper texture (M12) | Presets (M1) f2; Watercolor (PEN-34) f12 | prototype only | catalog |
| Color picker | eyedropper, palette, spectrum, sliders, opacity, recent, own palettes | Pens (M1) f2, f4 | prototype only | built from `Popover` and `Swatch` |
| Quick palette | ring at the pen tip (squeeze) | Pens (M9, Apple Pencil) f2 | prototype only |  |
| Tool options panel | eraser options, tape options, text box style, highlighter; bar at the top with the side rail | Eraser (M1, M4), tape (M4), text boxes (M4) f2 | prototype only | coverage: "shape tool options" |
| Lasso selection | dashed outline, handles, count, transform box, selected object frame (image, text box, table); corner radius handles (M12) | Lasso (M1), objects (M4) f2, f5, f12 | prototype only | catalog |
| Shape picker | shape grid with hint; three groups, polyline, pie with angle chip, corner radius handles (M12) | Shapes (M4) f2, f12; More shapes (PEN-33) f12 | prototype only | catalog |
| Layers panel | layer rows, layer menu, deleted layers | Layers (M4) f2 | prototype only | catalog |
| Ruler | ruler with angle, protractor, set square, exact angle | Ruler (M4, #168) f2 | prototype only | catalog |
| Guide line | insert space line and handle, mirror axis | Insert space (M4), mirrored ink (M4) f2 | prototype only | on-page overlay in lasso color |
| Zoom window |  | Small handwriting (M4) f2 | prototype only | catalog |
| Laser pointer |  | Laser (M4, #170) f2, f3 | prototype only | catalog |
| Finger chip |  | Finger modifiers (M10) f12 | prototype only | catalog (chip A1, decision 8) |
| Page strip | editor strip, PDF strip, scan review strip | Pages (M1) f2; PDF (M3) f4; Scanning f10 | prototype only | catalog |
| Page thumbnail | page overview, bookmarks, version previews, page menu chevron (decision 29) | Pages (M1) f2, f4, f10, f13 | yes: `PageThumbnail` | catalog |
| Add page options | paper color, size, orientation, use for new pages, my templates | Templates (M1, Before release) f2 | prototype only | catalog |
| Outline | pages by heading, Markdown outline, PDF and ePub contents | Outline (M3, M4) f2, f3, f4 | prototype only | catalog |
| Text box | editing frame, font menu | Text boxes (M4) f2 | prototype only | catalog |
| Table | table with add row and column | Tables (M4, #173) f2 | prototype only | catalog |
| Sticker picker | picker, sticker on the page | Stickers (M4) f2 | prototype only | catalog |
| Link chip | on-page link, Back to page pill, Linked from | Links between pages (M4) f2, f4 | prototype only | catalog |
| Whiteboard minimap |  | Whiteboard (M4, #187) f2 | prototype only | catalog |
| Connector |  | Diagrams with connectors (M4) f2 | prototype only | catalog |
| Lock badge | on a tile, on a locked page | Locked objects (M4), locked notebooks (M9) f1, f2 | prototype only | catalog |
| Tape strip | covered, peeled (dashed, numbered), occlusion on a picture | Tape (M4, M7, #169) f6 | prototype only |  |
| Presence cursor | named cursor, who's here bar, Follow | Collaboration (M8) f2, f3 | prototype only | catalog |
| Sticky note | open, folded, five paper colors, with an answer in it | Sticky notes (PAG-26) f2, f14 (M12) | prototype only | M12 |
| Video on the page | first frame with play and length, playing with ink linked | Videos on the page (PAG-27) f2 (M12) | prototype only | M12 |
| Live math answer | inline answer, answer card, trace, what changed, errors (undefined, can't read, same name twice) | Live math (M10) f12 | prototype only | catalog |
| Formula and graph | formula preview (KaTeX), formula on the page, graph with sliders, graph on the page | Math recognition and graphing (M5) f12 | prototype only |  |

## 6 Writing and documents (16)

Phase 4 flows 3 and 4: Markdown, PDF, ePub.

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Editor blocks | heading, text, callout types, quote, task, code with copy, embed, handwriting block, diagram, formula, photo with resize | Markdown (M2), KaTeX, Mermaid, callouts (M6), handwriting blocks (M4) f3 | prototype only | catalog |
| Format bar | floating bar, keyboard bar with hide key (decision 27), text styles (Aa) | Markdown (M2), simple editor (decision 10) f3 | prototype only | catalog |
| Link suggestions | [[ list, link to a heading, note picker | Wikilinks (M2) f3 | prototype only | catalog |
| Backlinks | mention card with snippet | Backlinks (M2) f3 | prototype only | catalog |
| Note info | property rows, add property with types | YAML properties (M2) f2, f3 | prototype only | catalog |
| Local graph | in the panel, full screen | Local graph (M9) f3 | prototype only |  |
| Table view | table, filters and column menu, cards, list | Table views (M6) f3 | prototype only | catalog |
| Kanban board | card lifted while dragged | Kanban views (M6) f3 | prototype only | catalog |
| Presenter bar | slide bar with pen, presenter view | Slides (M6) f3 | prototype only |  |
| PDF selection menu | four named colors, Note, Copy, Look up, More | PDF text marks (M3) f4 | prototype only | catalog |
| Highlight colors | named list with check (five colors, decision 2) | PDF and ePub (M3) f4 | prototype only | catalog |
| Extra margin |  | Extra margin (M3) f4 | prototype only | catalog |
| Excerpt | excerpt on a page, collection | Excerpt pen (M3) f4 | prototype only | catalog |
| PDF form field | text, checkbox, radio | PDF forms (M3) f4 | prototype only | catalog |
| ePub reader settings | text size, typeface, page color | ePub reader (M3) f4 | prototype only | catalog |
| Look up card | look up, footnote; translation (M12) | PDF and ePub (M3) f4; Translate (UI-28) f3, f4 | prototype only |  |

## 7 Study and tasks (10)

Phase 4 flows 6 and 9.

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Flashcard | question, answer below a dashed rule, cloze, long answer, scratch area, session segments, new card form, card types; card drafts with tick, edit, Keep (M12) | Flashcards (M7) f6, f3, f4; Cards from a note (LRN-16) f6 | prototype only | catalog |
| Review buttons | four ratings with intervals | Spaced repetition (M7) f6 | prototype only | catalog |
| Study statistics | reviews a day, retention, year of study days, ratings bar, empty and faded | Statistics (M7) f6 | prototype only | catalog |
| Streak |  | Study (M7) f6 | prototype only | catalog |
| Study timer | ring, title-bar pill, break | Study timer (M7) f6, f13 | prototype only | catalog |
| Deck tile | deck on the shelf with counts | Study (M7) f6 | prototype only |  |
| Quiz | question with segments, answer options marked with icon and words, true or false, typed answer, score ring | Quizzes (M7) f6 | prototype only | one element; answer option and score ring are parts (#234) |
| Card mark | margin mark with its popover | Cards from handwriting (M7) f6 | prototype only |  |
| Writing pad | onboarding practice strip; Check your pen page; scratch area in a review | First run (M9) f11; Pressure curve (Before release) f8; Flashcards review (M7) f6 | prototype only | merged: practice strip, Check your pen, review scratch area; nothing written is saved (#234) |
| Task row | handwritten task with its reading, typed task, todo.txt line, overdue, done, checklist row with drag handle | Tasks (M6) f9 | prototype only | catalog |

## 8 Audio, AI and recognition (7)

Phase 4 flows 5 and 14.

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Recording bar | capsule in the title bar, recording card with timeline and numbered marks, paused, live transcript | Audio recording (M5), live transcript (Before release) f5 | prototype only | catalog |
| Audio player | floating player with waveform, speed and options, fetching, mini player in the library, voice-note player, stroke replay; listen: read aloud, as a conversation (M12) | Audio (M5) f5; Stroke replay (M4) f2; Listen to a note (AUD-26) f5 | prototype only | catalog |
| Transcript | passages with speaker and time, word playing, search, while it is made, edit a cue | Transcription and speaker labels (M5, Before release) f5 | prototype only | catalog |
| Assistant messages | your message, answer with numbered sources, voice note, photo, typed note | Voice notes, Summaries and Q&A (M5) f5 | prototype only | catalog |
| Recognition result | recognized text with unsure words underlined and alternatives | Handwriting to text (M5) f5 | prototype only |  |
| Ask card | suggestions and field next to a selection, streaming answer, Put on page | Ask about a selection (AUD-24) f14, f4; Ask during a recording (AUD-25) f5 (M12) | prototype only | M12 |
| Note views panel | view tabs, key points with source numbers, action items, Cornell sheet, mind map, out of date, add a view, new view | Note views (AUD-23) f14 (M12) | prototype only | M12 |

## 9 Sync, security and first start (9)

Phase 4 flows 10, 7, 8 and 11.

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Camera controls | shutter, filter menu, last page with count, page outline | Scanning f10 | prototype only | the cameras are open under "Before release" |
| Crop handles | crop a scan, crop an image | Scanning f10; Images (M4) f2 | prototype only |  |
| QR pairing | code with countdown ring, six words, six digits, camera frame | Device pairing (M2b) f7, f11 | prototype only | catalog |
| Recovery code | twelve numbered words, type two back | Sync (M2b) f7; Encryption (M8) f8 | prototype only | twelve numbered words for sync and encrypted notes (decision 3); fix the flow 8 canvas note first (#234) |
| Device row | state as icon and words, device details | Sync (M2b) f7 | prototype only | catalog |
| Sharing row | person with role chip, join request | Collaboration (M8) f7 | prototype only | catalog |
| Author colors | text and strokes colored by person | Collaboration, Show authors (M8) | new | design first, owner approves before group 9 is built (#234) |
| App lock | lock screen, app switcher shield, Face ID failed, locked notebook tab | App lock (M9) f8, f13 | prototype only | catalog |
| Onboarding step | welcome, step count | First run (M9) f11 | prototype only | catalog |

## 10 System surfaces (3)

Drawn by us on the system: flow 13.

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Widget | home screen, lock screen, quick capture, today's tasks, study | Quick capture (M6) f1, f13 | prototype only | drawn by us in our tokens (#234) |
| Live Activity | recording, study timer | Audio recording (M5) f5; Study timer (M7) f6 | prototype only | drawn by us in our tokens; check which activities the canvas draws (#234) |
| Control Center control |  | Quick capture (M6) f13 | prototype only | system surface drawn by us (#234) |

## Counts

| | Count |
|---|---|
| Elements | 134 |
| A design system component today | 25 |
| Drawn only in the flow prototypes | 107 |
| New (no drawing, or no component of its own yet) | 2 |
| Group 1 Controls | 17 |
| Group 2 Containers and navigation | 16 |
| Group 3 Feedback and status | 12 |
| Group 4 Lists, rows and tiles | 10 |
| Group 5 Canvas and ink tools | 34 |
| Group 6 Writing and documents | 16 |
| Group 7 Study and tasks | 10 |
| Group 8 Audio, AI and recognition | 7 |
| Group 9 Sync, security and first start | 9 |
| Group 10 System surfaces | 3 |
