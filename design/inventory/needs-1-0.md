# Elements 1.0 needs

The answer to "Which elements does 1.0 need?" (issue #233) on the map "Design system complete for 1.0". One list of
design-system elements, each with the features that need it. Made on 18 November 2026. Nothing here is decided; open
questions are under [Unclear](#unclear).

Words as in [GLOSSARY.md](../../GLOSSARY.md): an **element** is one finished piece the apps show, a **variant** is a
style of one element (listed under it, not as its own row), a **part** is a drawn piece of an element.

## Sources

| Source | What was read | Version |
|---|---|---|
| [ROADMAP.md](../../ROADMAP.md) | M0 to M10 and "Before release" for 1.0; M12 for its own section; M11 left out | `main` at 87764f33 |
| [design/coverage.md](../coverage.md) | every "new" and "prototype" entry | `main` at 87764f33 |
| Canvas "Inkstead screens" (artifact `SmbuNP2guXR5N1WXyjaBGS`) | `project/canvas.json`: all 436 board titles, all 2,541 screen notes (with their "Based on … element" lines) and the 41 decisions (1–30, P1–P11); 14 screen files opened for structure. The canvas is redrawn after each decision, so it shows the chosen variants | 1794958542-4469 |
| Prototype "Inkstead app" (artifact `YCTQUWrvUZdePACukyjTz5`) | file list only: the same screens as data per device and language | 1794840805-7df9 |
| Design system (artifact `2XMZnugj82wjcD32QsAo5m`) | `project/README.md`: the 24 components (plus Motion and four logo cards, not counted as elements) | 1793304180-7dbb |
| Canvas's copy of the design system (artifact `YD9Sqm93ERXoZbUFwKjDLw`) | file list: the same components, plus a `Cover` preview | 1793318201-13f1 |
| "Finished element pages" (artifact `32HfCCG8hZ9whGjbjBKAVE`) | its index of 91 elements and one line each. The canvas notes call it "the catalog". Used for names only | 1794255104-66dc |
| App inventory, branch `wayfinder/apps-element-inventory` | `design/inventory/apps-today-elements.md` and `apps-today.md`, for names | a59eb9bd |

Not read: the per-flow artifacts 1 to 12 and the local copies in `design-flows`. The canvas holds the chosen variants of all flows and is newer.

## How to read the table

- **Element** uses the catalog's name. Where the design system already has the component, its name is in the
  fourth column, as the app inventory writes it (`ListRow`, `Sheet`), so the next ticket can merge on it.
- **Needed by**: feature, milestone, then flow number (f1 to f13 on the canvas; f13 is "Other"). "All" means every
  flow.
- **In design system today?**: **yes** plus the component name; **prototype only** when it is drawn on the canvas
  (and often in the catalog) but is not a design system component; **new** when no drawing of it was found.
  coverage.md still calls many of the prototype-only rows "new". It was written before the canvas drew them.
- **Notes**: "catalog" means the element has a page in Finished element pages.

## Elements for 1.0

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Button | primary, secondary, quiet, danger, icon; floating action button and extended FAB (Android, P3); text buttons in sheet headers (decision 25) | All flows, all milestones | yes: `Button` | catalog |
| Switch | in a settings row with hint | Settings (M2b, M9) f8; Sync f7; Tasks reminders f9 | yes: `Switch` | catalog |
| Checkbox | settings choice; task in a note or list; on-page checkbox object and "Make a checkbox" offer next to a drawn square | Settings f8; Markdown tasks (M2) f3; Keep-style checklists and handwritten checkboxes (M6) f2, f9 | yes: `Checkbox` | catalog. The on-page object takes the page colors, see Unclear |
| Segmented control | on a sunken track | Pages panel (M1) f2; Summarize form (M5) f5; Gestures (M9) f8; backup password or recovery code f8 | yes: `SegmentedControl` | catalog |
| Tabs | view tabs on a sunken track (Markdown views, Study Decks / Statistics) | Markdown views (M2) f3; Study (M7) f6 | yes: `Tabs` | catalog; overlaps Document tabs, see Unclear |
| Choice card | radio card, recommended card, theme card (small pages in each theme), hand card, export format card, sync way card | Onboarding (M9) f11; import choices (M8) f1; Appearance (M2, M9) f8; Export (M8) f13; Sync ways (M2b) f7 | prototype only | Plan cards is a separate catalog element |
| Slider | target retention, eye comfort strength, graph variables, color opacity | Deck presets (M7) f6; Eye comfort (M9) f8; Graphing (M5) f12; Color picker (M1) f2 | prototype only | `WidthSlider` covers pen width only |
| Stepper | daily limits | Deck presets (M7) f6 | prototype only | |
| Text field | label above, with Clear, error, disabled action after Clear, password with strength bar, multi-line (edit a cue), template fields | All flows; Encryption (M8) f8; Templates with variables (M6) f3 | yes: `TextField` | catalog |
| Search field | sidebar, inside sheets and pickers, settings search | Search (M2, M5) f5; Settings f8; pickers f1, f10 | yes: `SearchField` | catalog |
| Tag and filter chip | tag, selected, with clear (×), speaker chip, parsed chip (date, +project, @context), alternative-word chip, "New" chip | Tags (M2) f1, f3; Search (M5) f5; Tasks (M6) f9; Transcript (M5) f5; Recognition (M5) f5 | yes: `Tag` | catalog |
| Filter menu chip | chip with chevron and value | Search filters (M5) f5; Tasks filters (M6) f9; Table view filters (M6) f3; quiz deck, timer "counts toward" (M7) f6 | prototype only | catalog |
| Date quick picks | quick dates, month, Remind me, Repeat, Priority | Task dates and reminders (M6) f3, f9 | prototype only | catalog |
| Calendar | month grid, week columns, week strip, year of study days | calendar.txt and Today (M6) f9; Daily notes calendar (M6) f3; Planners (M6) f2; Statistics (M7) f6 | prototype only | overlaps Date quick picks |
| Composer | chat field with microphone that becomes Send; voice-note hold-to-record row with Lock; quick-add bar (todo.txt, calendar.txt, New task) | Ask (M5) f5; Voice notes (M5) f5; todo.txt and calendar.txt (M6) f9 | prototype only | catalog. Quick-add bar may be its own element |
| Toolbar | editor title bar (decision 6), Markdown title bar with views, reader bar, library heading, selection mode, narrow-window Insert, Android top app bar, Liquid Glass (P4) with solid fallbacks | All flows (M0, M9) | yes: `Toolbar` | catalog |
| Tab bar | iPhone tab bar, Android navigation bar, HarmonyOS tab bar (five tabs, P8, P11), Android navigation rail | Phone layouts (M9) f1, f5, f6, f8, f9 | prototype only | not in catalog |
| Sidebar | library sidebar with library switcher, pinned, folders, tags, saved searches and views, shared libraries, sync card at the foot | Library (M0, M2, M9) f1, f5, f7, f9 | prototype only | see Unclear |
| Side panel | pages panel, note info, transcript, PDF sidebar, source page, card editor; a sheet on phones | Editor (M1) f2; Markdown (M2) f3; PDF (M3) f4; Transcript (M5) f5; Study (M7) f6 | prototype only | see Unclear |
| Document tabs | tab strip, tab menu, count and All tabs, locked tab, deleted note's tab, tabs pill in the library | Tabs (M9) f13 | prototype only | catalog |
| Split view | divider with grip, Split view menu, top and bottom | Side by side (M9) f13, f4 | prototype only | catalog |
| Floating window | floating tab with grab bar, picture-in-picture window | Picture-in-picture (M9) f13 | prototype only | |
| Quick switcher | names, commands (>), tags (#), no match | Quick switcher (M2, M9) f5, f13 | prototype only | catalog |
| Find bar | in a notebook, a note, a PDF; counts, previous and next, spoken matches | Search in notebooks and notes (M2, M5) f2, f3, f4, f5, f10 | prototype only | |
| Page position pill | page number pill, zoom pill, page scrubber with go to page | Page flow (M1, #199) f2; PDF (M3) f4 | prototype only | |
| Section header | group header, foldable group with count | Tasks (M6) f9; Settings f8; Recent by day (M2) f1 | prototype only | see Unclear |
| List menu | overflow (More), item menu, long press at a spot, sort with ticks, filters with tick boxes and counts, note menu with submenus (#174) | All flows | yes: `Menu` | catalog |
| Edit bar | lasso bar, text selection bar (decision 30), object bars (image, shape, text box, table), "what was said" bar under the lasso | Lasso (M1) f2; objects (M4) f2; Markdown (M2) f3; Recording (M5) f5 | yes: `Menu` (edit bar style) | catalog lists it apart, see Unclear |
| Popover | pen settings, quick menus, card mark details, speaker name | All canvas flows | yes: `Popover` | catalog |
| Sheet | form sheet, bottom sheet on phones, full-screen cover, pushed page inside a sheet, "asks first" confirmation, share extension sheet | All flows | yes: `Sheet` | catalog |
| Card | status card, library ready card, today's study plan, info cards, quick action card | Sync (M2b) f7; Onboarding (M9) f11; Study (M7) f6; Notebook and PDF info f2, f4 | prototype only | see Unclear |
| Tip | raised bubble (decision 5), tip pill, first-open hint over the page | Tips (M9) f2, f11; Circle to lasso (M12) f12 | prototype only | catalog |
| Banner | danger, warning, success, quiet (handoff, join request), banner that stays | All flows | yes: `Banner` | catalog |
| Toast | plain, with Undo, with one action (Rename, Open, Reopen) | All flows | yes: `Toast` | catalog |
| Sync status | pill, sync card at the sidebar foot, Needs attention, indexing bar | Sync (M2b, M8) f7, f11 | yes: `SyncStatus` | catalog |
| Progress | linear bar, bar with count and Cancel, model download with Pause, loader (the mark drawing itself) | Import (M8) f1; Export f13; Backup (M8) f8; Speech models (M5) f5; Moving servers f7 | prototype only | the loader is in `Motion` |
| Empty state | dot-grid drawing, title, line, up to two actions | All flows | yes: `EmptyState` | catalog |
| Focus bar | focus mode; also the other bars under the title: practice not saved, quick mode, recognize this scan, reminder at the task, read-only, quick note while locked | Focus mode (M7) f6; Scanning f10; Reminders (M6) f9; App lock (M9) f8 | prototype only | catalog has focus only, see Unclear |
| Badge | count, Pinned, Sample, New, "Leaves this device", encrypted | Library (M9) f1; Ask (M5) f5; Encryption (M8) f8 | prototype only | Lock badge is apart |
| Reminder card | in-app reminder from the top edge with Done and Later | Reminders (M6) f9 | prototype only | |
| Stat tile | a number with its label | Import report (M8) f1; Statistics (M7) f6; Free up space f13 | prototype only | coverage marks the import report ready |
| Numbered steps | steps that tick as they happen | Import how-to (M8) f1; Add a device (M2b) f7 | prototype only | |
| List row | sidebar row, folder row, model row with size and state, recording row, agenda row, shortcut row, drag handle | All flows | yes: `ListRow` | catalog |
| Notebook tile | notebook, note card, PDF and ePub, folder, whiteboard, dashed New notebook tile, Sample, locked, just added | Library (M1, M2, M9) f1, f4, f10, f11 | yes: `NotebookTile` | catalog |
| Cover picker | colors, patterns, a photo, built-in covers | Covers (M9) f1 | prototype only | catalog; a `Cover` preview is in the canvas's design system copy |
| Folder look picker | color and symbol grid | Folder colors (M9) f1 | prototype only | |
| Search result | snippet with marked words, handwriting label, spoken word that plays | Search (M2, M5) f5, f10 | prototype only | catalog |
| Trash row | days left, Restore, Delete forever | Trash (M2) f13 | prototype only | catalog |
| Version history | timeline row, show changes (added and removed), named version | Version history (M8) f13 | prototype only | catalog |
| Quick capture | New sheet tiles (Notebook, Note, Whiteboard), widgets, lock screen widget, Control Center control, app icon actions | Quick capture (M6) f1, f13 | prototype only | catalog; system surfaces, see Unclear |
| Swatch | round pen, square highlighter | Pens (M1) f2 | yes: `Swatch` | catalog |
| Width picker | three widths | Pens (M1) f2 | yes: `WidthPicker` | catalog |
| Width slider | | Pens (M1) f2 | yes: `WidthSlider` | catalog |
| Tool button | with ink bar, Draw with finger toggle (decision 13) | Pens (M1) f2; finger drawing (M4) f2 | yes: `ToolButton` | catalog |
| Tool tray | floating tray (glass, P5), side rail, docked top, iPhone floating bar with pen fan (decisions 7, 22), HarmonyOS collapsed pen panel, More tools | Pens (M1), custom toolbar (M9) f2, f4, f12 | yes: `ToolTray` | catalog |
| Pen box | pen tiles in named groups | Presets (M1) f2 | prototype only | catalog |
| Color picker | eyedropper, palette, spectrum, sliders, opacity, recent, own palettes | Pens (M1) f2, f4 | prototype only | built from `Popover` and `Swatch` |
| Quick palette | ring at the pen tip (squeeze) | Pens (M9, Apple Pencil) f2 | prototype only | |
| Tool options panel | eraser options, tape options, text box style, highlighter; bar at the top with the side rail | Eraser (M1, M4), tape (M4), text boxes (M4) f2 | prototype only | coverage: "shape tool options" |
| Lasso selection | dashed outline, handles, count, transform box, selected object frame (image, text box, table) | Lasso (M1), objects (M4) f2, f5, f12 | prototype only | catalog |
| Shape picker | shape grid with hint | Shapes (M4) f2, f12 | prototype only | catalog |
| Layers panel | layer rows, layer menu, deleted layers | Layers (M4) f2 | prototype only | catalog |
| Ruler | ruler with angle, protractor, set square, exact angle | Ruler (M4, #168) f2 | prototype only | catalog |
| Guide line | insert space line and handle, mirror axis | Insert space (M4), mirrored ink (M4) f2 | prototype only | on-page overlay in lasso color |
| Zoom window | | Small handwriting (M4) f2 | prototype only | catalog |
| Laser pointer | | Laser (M4, #170) f2, f3 | prototype only | catalog |
| Finger chip | | Finger modifiers (M10) f12 | prototype only | catalog (chip A1, decision 8) |
| Live math answer | inline answer, answer card, trace, what changed, errors (undefined, can't read, same name twice) | Live math (M10) f12 | prototype only | catalog |
| Formula and graph | formula preview (KaTeX), formula on the page, graph with sliders, graph on the page | Math recognition and graphing (M5) f12 | prototype only | |
| Page strip | editor strip, PDF strip, scan review strip | Pages (M1) f2; PDF (M3) f4; Scanning f10 | prototype only | catalog |
| Page thumbnail | page overview, bookmarks, version previews, page menu chevron (decision 29) | Pages (M1) f2, f4, f10, f13 | yes: `PageThumbnail` | catalog |
| Add page options | paper color, size, orientation, use for new pages, my templates | Templates (M1, Before release) f2 | prototype only | catalog |
| Template tile | paper template, Markdown template card | Templates (M1, M6) f2, f3 | prototype only | catalog |
| Outline | pages by heading, Markdown outline, PDF and ePub contents | Outline (M3, M4) f2, f3, f4 | prototype only | catalog |
| Text box | editing frame, font menu | Text boxes (M4) f2 | prototype only | catalog |
| Table | table with add row and column | Tables (M4, #173) f2 | prototype only | catalog |
| Sticker picker | picker, sticker on the page | Stickers (M4) f2 | prototype only | catalog |
| Link chip | on-page link, Back to page pill, Linked from | Links between pages (M4) f2, f4 | prototype only | catalog |
| Whiteboard minimap | | Whiteboard (M4, #187) f2 | prototype only | catalog |
| Connector | | Diagrams with connectors (M4) f2 | prototype only | catalog |
| Lock badge | on a tile, on a locked page | Locked objects (M4), locked notebooks (M9) f1, f2 | prototype only | catalog |
| Tape strip | covered, peeled (dashed, numbered), occlusion on a picture | Tape (M4, M7, #169) f6 | prototype only | |
| Card mark | margin mark with its popover | Cards from handwriting (M7) f6 | prototype only | |
| Presence cursor | named cursor, who's here bar, Follow | Collaboration (M8) f2, f3 | prototype only | catalog |
| Editor blocks | heading, text, callout types, quote, task, code with copy, embed, handwriting block, diagram, formula, photo with resize | Markdown (M2), KaTeX, Mermaid, callouts (M6), handwriting blocks (M4) f3 | prototype only | catalog |
| Format bar | floating bar, keyboard bar with hide key (decision 27), text styles (Aa) | Markdown (M2), simple editor (decision 10) f3 | prototype only | catalog |
| Link suggestions | [[ list, link to a heading, note picker | Wikilinks (M2) f3 | prototype only | catalog |
| Backlinks | mention card with snippet | Backlinks (M2) f3 | prototype only | catalog |
| Note info | property rows, add property with types | YAML properties (M2) f2, f3 | prototype only | catalog |
| Local graph | in the panel, full screen | Local graph (M9) f3 | prototype only | |
| Table view | table, filters and column menu, cards, list | Table views (M6) f3 | prototype only | catalog |
| Kanban board | card lifted while dragged | Kanban views (M6) f3 | prototype only | catalog |
| Presenter bar | slide bar with pen, presenter view | Slides (M6) f3 | prototype only | |
| PDF selection menu | four named colors, Note, Copy, Look up, More | PDF text marks (M3) f4 | prototype only | catalog |
| Highlight colors | named list with check (five colors, decision 2) | PDF and ePub (M3) f4 | prototype only | catalog |
| Extra margin | | Extra margin (M3) f4 | prototype only | catalog |
| Excerpt | excerpt on a page, collection | Excerpt pen (M3) f4 | prototype only | catalog |
| PDF form field | text, checkbox, radio | PDF forms (M3) f4 | prototype only | catalog |
| ePub reader settings | text size, typeface, page color | ePub reader (M3) f4 | prototype only | catalog |
| Look up card | look up, footnote | PDF and ePub (M3) f4 | prototype only | |
| Recording bar | capsule in the title bar, recording card with timeline and numbered marks, paused, live transcript | Audio recording (M5), live transcript (Before release) f5 | prototype only | catalog |
| Audio player | floating player with waveform, speed and options, fetching, mini player in the library, voice-note player, stroke replay | Audio (M5) f5; Stroke replay (M4) f2 | prototype only | catalog |
| Transcript | passages with speaker and time, word playing, search, while it is made, edit a cue | Transcription and speaker labels (M5, Before release) f5 | prototype only | catalog |
| Assistant messages | your message, answer with numbered sources, voice note, photo, typed note | Voice notes, Summaries and Q&A (M5) f5 | prototype only | catalog |
| Consent sheet | first recording notice, Send to your engine?, crash report prompt | Recording, own key (M5) f5; Crash reporting (Before release) f8 | prototype only | catalog |
| Recognition result | recognized text with unsure words underlined and alternatives | Handwriting to text (M5) f5 | prototype only | |
| Flashcard | question, answer below a dashed rule, cloze, long answer, scratch area, session segments, new card form, card types | Flashcards (M7) f6, f3, f4 | prototype only | catalog |
| Review buttons | four ratings with intervals | Spaced repetition (M7) f6 | prototype only | catalog |
| Study statistics | reviews a day, retention, year of study days, ratings bar, empty and faded | Statistics (M7) f6 | prototype only | catalog |
| Streak | | Study (M7) f6 | prototype only | catalog |
| Study timer | ring, title-bar pill, break | Study timer (M7) f6, f13 | prototype only | catalog |
| Deck tile | deck on the shelf with counts | Study (M7) f6 | prototype only | |
| Quiz | question with segments, answer options marked with icon and words, true or false, typed answer, score ring | Quizzes (M7) f6 | prototype only | see Unclear |
| Task row | handwritten task with its reading, typed task, todo.txt line, overdue, done, checklist row with drag handle | Tasks (M6) f9 | prototype only | catalog |
| QR pairing | code with countdown ring, six words, six digits, camera frame | Device pairing (M2b) f7, f11 | prototype only | catalog |
| Recovery code | twelve numbered words, type two back | Sync (M2b) f7; Encryption (M8) f8 | prototype only | catalog; see Unclear |
| Device row | state as icon and words, device details | Sync (M2b) f7 | prototype only | catalog |
| Sharing row | person with role chip, join request | Collaboration (M8) f7 | prototype only | catalog |
| Plan cards | one plan (decision 4), billing period | Inkstead Sync (M8, Before release) f7 | prototype only | catalog |
| Settings rows | value with chevron, switch row, choice list with check, "Follows you / This device only", Restore defaults, icon tile | Settings (M2b, M9) f8 | prototype only | catalog |
| App lock | lock screen, app switcher shield, Face ID failed, locked notebook tab | App lock (M9) f8, f13 | prototype only | catalog |
| Onboarding step | welcome, step count | First run (M9) f11 | prototype only | catalog |
| Practice strip | onboarding strip, Check your pen page | First run (M9) f11; Pressure curve (Before release) f8 | prototype only | see Unclear |
| Camera controls | shutter, filter menu, last page with count, page outline | Scanning f10 | prototype only | the cameras are open under "Before release" |
| Crop handles | crop a scan, crop an image | Scanning f10; Images (M4) f2 | prototype only | |
| Author colors | text and strokes colored by person | Collaboration, Show authors (M8) | new | no drawing found |

## M12 only (scope to be decided by the owner)

M12 is signed off but not in the stated 1.0 scope. These elements, or variants, appear only in M12's design (flow 14
and the M12 boards of flows 2 to 6, 8 and 12).

| Element | Variants | Needed by | In design system today? | Notes |
|---|---|---|---|---|
| Ask card | suggestions and field next to a selection, streaming answer, Put on page | Ask about a selection (AUD-24) f14, f4; Ask during a recording (AUD-25) f5 | prototype only | new element |
| Sticky note | open, folded, five paper colors, with an answer in it | Sticky notes (PAG-26) f2, f14 | prototype only | new element |
| Video on the page | first frame with play and length, playing with ink linked | Videos on the page (PAG-27) f2 | prototype only | new element |
| Note views panel | view tabs, key points with source numbers, action items, Cornell sheet, mind map, out of date, add a view, new view | Note views (AUD-23) f14 | prototype only | new element |
| Font picker | font menu with More fonts…, font catalog with preview, fonts in this library | More fonts (UI-27) f2, f3, f8 | prototype only | new element |
| Look up card: translation | translation in the look up card, right to left for Arabic | Translate (UI-28) f3, f4 | prototype only | variant of Look up card |
| Audio player: listen | read aloud, as a conversation with the line highlighted | Listen to a note (AUD-26) f5 | prototype only | variant of Audio player |
| Card drafts | draft cards with tick, edit, Keep | Cards from a note (LRN-16) f6 | prototype only | may be a Flashcard variant |
| Shape picker: new shapes | three groups, polyline, pie with angle chip, corner radius handles | More shapes (PEN-33) f12 | prototype only | variants of Shape picker and Lasso selection |
| Circle to lasso ring | hold ring with tip | Circle to lasso (PEN-35) f12 | prototype only | may be motion, not an element |
| Pen box: watercolor | width, wetness, paper texture | Watercolor (PEN-34) f12 | prototype only | variant of Pen box, uses Slider |
| AI features | master switch row, turn-on card in the library, turn-on and turn-off sheets | AI on and off (AUD-22) f8, f14 | prototype only | variants of Settings rows, Card and Consent sheet |
| Web page as a note | As note or As PDF choice, Refresh with changes | Web page as a note (DOC-16) f4 | prototype only | variants of Choice card and Version history |
| Assistant results | Siri, Google Assistant and Celia showing notes | Assistants (ORG-20) f8 | prototype only | system surface, see Unclear |

Rotating pages (PAG-28) adds menu rows only, no element.

## Unclear

Listed with the question; not decided here.

1. **Sidebar**: one element, or a screen layout made of List rows?
2. **Side panel** (pages panel, note info, transcript, PDF sidebar, source page): one container element, or layout?
3. **Card** (status card, ready card, study plan card, info cards): an element, or only the raised surface plus layout? The app inventory found many cards with no design system match.
4. **Section header**: an element, or a type style (`headline`)?
5. **Focus bar and the other bars under the title** (practice, quick mode, recognize, reminder, read-only, quick note while locked): one element with variants, or several?
6. **Tabs and Document tabs**: the catalog has both, and both describe open documents. Which one is the design system's `Tabs`?
7. **Edit bar**: `components.css` has `ik-editbar` and coverage.md counts it under `Menu`, but the catalog lists it as its own element. Existing or new?
8. **The catalog** (Finished element pages, 91 elements): counted here as "prototype only". Does it count as "in the design system"?
9. **Confirmation dialogs** ("asks first"): a Sheet variant, or the platform's own alert as an element?
10. **System surfaces**: widgets, Live Activity, Control Center control, notifications, app icon actions, share extension, system pickers and permission prompts, assistant results. Our elements, or the platform's?
11. **Canvas content**: planner pages, paper templates (Cornell, grids), the Welcome notebook. Elements, or page content?
12. **Ink, not chrome**: fill within lines, mirrored ink, watercolor paint, the yellow marks of find. Elements, or how ink is drawn?
13. **Practice strip, Check your pen and the review scratch area**: one writing-pad element?
14. **Recent shelf** in the library: an element, or a row of Notebook tiles?
15. **Choice card and Plan cards**: one element with variants (theme, hand, format, plan), or separate as in the catalog?
16. **Quiz**: one element, or several (answer option, score ring)?
17. **Recovery code**: decision 3 chose twelve words for sync and for encrypted notes, yet the canvas note for "Encrypted notes: your recovery code" (f8) still says twelve groups of four characters. Which is drawn?
18. **Not drawn**: "Show authors" (author colors) and mounts ("Show in My library", M8) have no screen on the canvas. Do they need a design first?
19. **Hold ring** (the ring that grows under a long press or circle to lasso): an element, or motion?
20. **Platform behavior**: predictive back and side-swipe back previews, the back-gesture toast (P7), Liquid Glass and its fallbacks. Behavior and material of other elements, or elements?
21. **Quick-add bar** (todo.txt, calendar.txt, New task): a Composer variant, or its own element?
22. **Template fields** (fill in a template, coverage "template variables"): a form of Text fields, or an element?
23. **Scanning** (flow 10) has no milestone line in the roadmap; only "the cameras themselves (flow 10)" under Before release. Which milestone does it belong to?

## Counts

| | Count |
|---|---|
| Elements for 1.0 | 126 |
| In the design system today (yes) | 25 (all 24 components; Edit bar counted as `Menu`) |
| Prototype only | 100 |
| New | 1 |
| Of the 126, with a catalog page | 91 (all of the catalog's 91 elements) |
| Of the 126, drawn on the canvas but in neither the design system nor the catalog | 34 |
| M12 only (rows) | 14 (5 new elements, 9 variants of 1.0 elements) |
| Unclear | 23 |
