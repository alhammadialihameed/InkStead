# Tool behaviour specs (Phase 2)

One file per tool, written before Phase 2 starts so that each tool is built and checked against the same three
things: what the tool must do, what each platform's own guidelines ask of it, and the owner's feedback on it. Phase 2
starts once the Phase 1 gate holds (the owner's Pencil test on the iPad); until then these files change no behaviour
in the apps.

The feature specs (`01-pen-and-ink.md`, `02-pages-and-canvas.md`, `05-audio-and-recognition.md`) stay the source of
what a tool does. These files pick out, per tool, the behaviour a person notices, say how each platform expects it to
feel, and name the test that proves it. Where a tool file and a feature spec disagree, the feature spec wins until the
owner decides otherwise.

| Tool | File | Feature specs | Owner's feedback |
|---|---|---|---|
| Pen (ballpoint, fountain) | [pen.md](pen.md) | PEN-01, PEN-03, PEN-06, PEN-07, PEN-08, PEN-18 | #182, #247, #175 |
| Pencil | [pencil.md](pencil.md) | PEN-07 | #175 |
| Watercolor (M12) | [watercolor.md](watercolor.md) | PEN-34, PEN-28, PEN-03 | none |
| Highlighter and fill within lines | [highlighter.md](highlighter.md) | PEN-07, PEN-32 | #175 |
| Eraser | [eraser.md](eraser.md) | PEN-10, PEN-11, PEN-12 | none |
| Lasso | [lasso.md](lasso.md) | PEN-13, PEN-35 | none |
| Shapes | [shapes.md](shapes.md) | PEN-18, PEN-19, PEN-33 | #179 |
| Ruler (straight strokes) | [ruler.md](ruler.md) | PEN-21 | #168 |
| Laser pointer | [laser.md](laser.md) | PEN-23 | #170 |
| Masking tape | [tape.md](tape.md) | PEN-22 | #169 |
| Text box | [text.md](text.md) | PAG-15 | none |
| Table (finger and pen) | [table.md](table.md) | PAG-16 | #173 |
| Formula | [formula.md](formula.md) | AUD-18, AUD-19 | #171 |
| Live math | [live-math.md](live-math.md) | AUD-21 | #172, #248 |
| Held finger | [held-finger.md](held-finger.md) | PEN-31, PEN-04 | #247 |
| The note's menu ("!" / ⋯ menu) | [note-menu.md](note-menu.md) | UI-02, PAG-12, PAG-20, AUD-21 | #174 |
| Pen box width steps (three per pen) | [width-steps.md](width-steps.md) | PEN-08 | owner's choice 2026-11-24 |
| Rotating pages (M12) | [rotate-pages.md](rotate-pages.md) | PAG-28, PAG-08, PEN-14 | #287 |
| Sticky notes (M12) | [sticky-notes.md](sticky-notes.md) | PAG-26, PAG-15, PEN-13 | none |
| Videos on the page (M12) | [videos.md](videos.md) | PAG-27, AUD-01, UI-14, UI-23 | none |
| More fonts (M12) | [fonts.md](fonts.md) | UI-27, PAG-15, PAG-26, MD-01, AUD-09 | none |

The owner's feedback is the table in PR #251 (Phase 0), which reproduced every item of the first beta's feedback on
the simulators and named where its test lives.

## How each file is built

1. **Behaviour.** Numbered statements (T1, T2, …) a tester can check by hand and a test can check by machine. They
   name the design screens (`e2-…`, `f12-…`; the same id under each platform switch of the "Inkstead app" design,
   unless a statement says otherwise).
2. **Platform guidelines.** What Apple's Human Interface Guidelines, Material 3 with Android's own guidance, and
   HarmonyOS Design (HDS) ask of this kind of tool, with the section that says so. The BOUW-PROMPT rule applies: when a
   drawing and a guideline disagree, the owner decides; those points are listed under "Questions for the owner".
3. **Owner's feedback.** The #251 row for this tool, its issue, and what closing it with evidence takes.
4. **Tests.** Per behaviour: the test that already proves it, or the test to write in Phase 2, per layer:
   - core: `core/crates/inkstead-core` (Rust), shared by every app, run with `cargo test`;
   - Apple: `apple/InksteadTests` (logic) and `apple/InksteadUITests` (the running app), on the iPad Air 11-inch
     and iPhone simulators;
   - Android: `android/app/src/test` (logic) and `android/app/src/androidTest` (the running app), on the
     `Inkstead_Tablet` and `Inkstead_Phone` emulators;
   - HarmonyOS: `harmony/entry/src/test`; the screens need a device (no phone or tablet emulator outside China), so
     HarmonyOS checks are listed but are not part of the Phase 2 gate.

## HarmonyOS tests per tool

Every tool has HarmonyOS tests; each file's Tests section names them per behaviour. The local ones run on the Mac
(`harmony/entry/src/test`); the ohosTest ones need a device and stay under "Before release".

| Tool | Local test files | Tests named | On a device (ohosTest) |
|---|---|---|---|
| Pen | CanvasInput, InkEditor, PageTouch | 9 | PenWriting |
| Pencil | InkEditor, InkTools | 3 | |
| Watercolor | Watercolor | 8 | |
| Highlighter | Canvas, CanvasInput, DarkPages | 3 | |
| Eraser | Canvas, CanvasInput, InkEditor | 8 | |
| Lasso | Canvas, CanvasInput, CircleLasso, InkEditor, InkTools | 18 | |
| Shapes | Canvas, CanvasInput, InkTools, MoreShapes, PageTouch | 19 | |
| Ruler | Canvas, CanvasInput, InkTools | 7 | |
| Laser pointer | Canvas, CanvasInput | 5 | |
| Masking tape | Canvas, CanvasInput | 5 | Tape |
| Text box | Canvas, CanvasInput | 4 | |
| Table | Canvas, CanvasInput, PageTouch | 6 | |
| Formula | SearchMath | 2 | |
| Live math | InkTools | 1 | LiveMath |
| Held finger | InkTools, PageTouch | 13 | |
| The note's menu | PageMenu, Paper | 7 | PageMenu |
| Width steps | WidthSteps | 6 | |
| Rotating pages | PageRotate | 4 | |
| Sticky notes | StickyNote | 4 | |
| Videos | CanvasInput, PageVideo | 3 | |
| More fonts | CatalogFonts | 1 | |

## Guideline sections used

These are the pages the tool files point to. Each was read on the official site in November 2026 (Apple's
developer.apple.com/design/human-interface-guidelines, Material 3 at m3.material.io and developer.android.com,
HarmonyOS Design at developer.huawei.com).

**Apple (Human Interface Guidelines)**
- *Apple Pencil and Scribble*: a mark the moment the Pencil touches the screen, no mode switch first; hover shows
  what the tool will draw and never triggers an action; double tap follows the person's setting (by default current
  tool ↔ eraser); double tap and squeeze are never destructive and easy to undo; in compact width the app gives its own
  undo and redo buttons; Scribble works in every standard text field except passwords, without tapping first.
- *Gestures*: respond at once; standard gestures keep their meaning; Back in the toolbar, the edge swipe only as a
  shortcut.
- *Undo and redo*: never redefine three-finger swipe or shake to undo; say what will be undone, show the result, allow
  more than one undo; extra undo and redo buttons in a toolbar with system symbols when needed.
- *Menus*: most-used items first, related items grouped with separators, long menus split, submenus sparingly and one
  level deep (about five items at most), unavailable items dimmed rather than removed.
- *Playing haptics*: system patterns only for their meaning, consistently, short and optional; an impact fits "snaps
  into place"; no long haptics on Apple Pencil Pro.
- *Accessibility* and *Buttons*: 44 × 44 pt default control size and hit region, 28 × 28 pt minimum.
- *Virtual keyboards*: a bar of custom controls above the keyboard when it serves the task, placed with the keyboard
  layout guide.
- *Scroll views* and *Modality*: default scrolling, elastic edges, sensible zoom limits; a modal with an obvious way
  out (top-bar button or swipe down).

**Android (Material 3 and developer.android.com)**
- *Gestures* (M3): respond in real time; pinch and double tap to zoom.
- *Predictive back*: on by default, the last enabled callback wins, a preview follows the finger; decision P7 keeps
  the pen from triggering back.
- *Accessibility* (M3 structure; Make apps more accessible): touch targets at least 48 × 48 dp.
- *Menus* (M3): items 48 dp high, menus 112–280 dp wide, items disabled rather than removed; cascading submenus are
  for large screens, a bottom sheet on compact screens; Compose has no cascading submenu yet.
- *Snackbar* (M3): one action, such as Undo; with an action it stays until used or dismissed, without one it goes
  after 4–10 s.
- *Haptics design principles* and `HapticFeedbackConstants`: use the predefined constants, consistently, subtle for
  frequent events (`SEGMENT_TICK`, `CLOCK_TICK`, `GESTURE_THRESHOLD_ACTIVATE`, `CONFIRM`, `REJECT`).
- *Stylus input in text fields*: stylus handwriting in every text field from Android 14. *Advanced stylus
  features*: `ACTION_CANCEL` and `FLAG_CANCELED` remove that pointer's stroke; hover distance from `AXIS_DISTANCE`
  previews the brush without relying on exact values; front-buffered low-latency rendering.

**HarmonyOS (HDS)**
- *Touchscreen gestures*: inward edge swipe goes back; no system gestures for the app's own features; a custom
  gesture is fine for drawing but never the only way; damping past an edge.
- *通用应用 UX 体验标准* (general UX standard): touch targets 48 × 48 vp recommended, 40 × 40 vp required; dialogs and
  half-modal panels clear of the navigation bar.
- *菜单* (menus): most-used items on top, unrelated items left out; submenus expand in place, cascade or open as a
  context menu; phone menus 224 vp wide.
- *平板* (tablets, stylus section): the pen is intuitive, works together with touch, mouse and keyboard, and gives
  timely feedback (low latency, visual, haptic, sound); the stylus tool panel opens from one icon.
- *弹出框* (dialogs): a confirmation dialog for serious actions such as delete or reset, non-modal UI otherwise.
  *即时反馈* (toasts): no buttons or links, at most 3 s.
- HDS has no page of its own on haptics; *拖拽* (drag) vibrates when a long press lifts an item.

## The Phase 2 gate

All the tests named in these files are green on the iPad, iPhone and Android simulators and emulators, and every row
of the owner's tool feedback is closed with evidence: the test, and a screenshot or recording of the fixed behaviour
next to the design screen it follows. The owner's own device check stays under "Before release" in the roadmap.
