# Pen (ballpoint and fountain)

Feature specs: PEN-01 (low-latency ink), PEN-03 (pressure, tilt, speed), PEN-04 (pen only and palms), PEN-06 (pen
gestures), PEN-07 (pens), PEN-08 (width and color), PEN-09 (pen box), PEN-18 (hold to shape).
Designs: `e2-write` (tablets), `e2-phone-write` (phones), each platform's pen tray (Apple: the glass pen tray of
decision P5), `f12-fan-phone` (the iPhone tool fan).

## Behaviour

- **T1 Ink appears under the tip.** The first point shows in the next frame after the pen lands; every sample the
  system delivers is used (coalesced and historical points). Budgets: wet ink ≤ 1 frame median, ≤ 2 frames p95;
  pen-up to dry stroke ≤ 1 frame, with no visible jump (wet and dry within 0.5 px) (`docs/perf/budgets.md`).
- **T2 Writing never hitches.** No late frame at pen-up and none while writing a full page (< 1 % dropped frames on
  Apple and Android). Saving, sync, thumbnails and the search index never run on the input or render thread.
- **T3 Each pen has its own character.** Ballpoint: width 85–115 % with pressure, round tip. Fountain: 40–160 % with
  pressure, up to 15 % thinner when fast, tapered ends. Picking a pen restores its last width and color.
- **T4 Only the pen writes** (unless the person turns on Draw with finger). A finger scrolls, a palm does nothing,
  and a palm resting while the pen writes never scrolls, zooms or marks (PEN-04).
- **T5 Pen gestures follow the person's settings.** On Apple Pencil, double tap follows the system preference
  (switch to eraser by default) and squeeze opens the palette at the tip. On Android and HarmonyOS pens, holding the
  side button erases while held and the eraser end always erases. A double tap while the tip touches the screen is
  ignored.
- **T6 Hover shows the tip.** Where the pen reports hover, a circle shows the exact width and color at the current
  zoom before the pen lands.
- **T7 Hold to shape.** Keeping the pen still at the end of a stroke for 0.5 s (Short, the default) turns it into a
  clean shape (see [shapes.md](shapes.md)); a pause inside handwriting smaller than 8 mm never does.
- **T8 The tool tray shows the drawn pens of the design**, on phones too (the iPhone fan in `f12-fan-phone`, the
  Android and HarmonyOS phone bar in `e2-phone-write`), and the selected pen is marked. On the iPhone the pen in
  hand and every tool in the fan are drawn as on the iPad's tray, each in its round button; only More tools is a
  glyph (decided by the owner, 2026-11-27). E-ink keeps the glyphs.
- **T9 Undo and redo.** One stroke is one undo step. A two-finger tap undoes and a three-finger tap redoes, never
  while the pen writes.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): people can write the moment the Pencil touches the screen, without
  choosing a mode (T1, T4); double tap follows the person's own setting (by default current tool ↔ eraser) and double
  tap and squeeze are never destructive and easy to undo (T5); hover shows what the tool will draw and never triggers
  an action (T6); in compact width (iPhone) the app gives its own undo and redo buttons (T9); support left- and
  right-handed use, so the palette and tray don't sit under the writing hand (UI-06). HIG *Gestures*: respond at once (T1); three-finger swipe to undo and redo is a system gesture
  and keeps working (T9 adds the two- and three-finger taps on top).
- **Android** (developer.android.com *Stylus input* and Material 3 *Gestures*): respond in real time; use every
  historical sample and unbuffered dispatch for low latency (T1); a cancelled pointer (`ACTION_CANCEL` or
  `FLAG_CANCELED`, the system's palm rejection) removes the stroke it started and redraws (T4); hover distance comes
  from `AXIS_DISTANCE` and previews the width, without relying on exact distances (T6); `TOOL_TYPE_ERASER` and the stylus
  button act as the spec says (T5); predictive back never starts from the pen (decision P7).
- **HarmonyOS** (HDS *Touchscreen gestures*): a pen stroke near the edge never becomes the system's back swipe; a
  custom gesture (two-finger undo) is fine but undo also stays a visible button (T9). HDS *平板* (stylus): the pen is
  intuitive, works together with touch, mouse and keyboard, and gives timely feedback (low latency, T1); the tool panel
  opens from one icon.

## Owner's feedback (#251)

- **#182 Writing with pen and finger hitches** (open). Measured in Phase 0: every pen-up stopped the main thread for
  about 180 ms on the iPad simulator and 110–125 ms on iPhone. Phase 1 brought writing to 0–3 late frames per 2 s
  (worst 33–50 ms) on the iPad simulator; the Pencil check on the owner's iPad is the Phase 1 gate. Closes with T1/T2
  measured on the iPad with the Pencil and on an Android pen tablet.
- **#247 Scrolling taken as a straight line or a page tap** (open): see [held-finger.md](held-finger.md); for the
  pen it means T4 and T7 (a scroll never becomes a stroke or a shape).
- **#175 Tool icons on iPhone are wrong** (closed by #307): T8. The iPhone fan of `f12-fan-phone` is round buttons;
  #307 put each tool's glyph in them, and since the owner's decision of 2026-11-27 they hold the drawn tools, as the
  iPad's tray and the Android phone tray do (More tools stays a glyph). Phase 2 checks both with the T8 tests; a
  screenshot next to `f12-fan-phone` comes with the Phase 3 screenshot diff.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 latency | `wet_ink` (work per event flat), `latency` | `WetInkTests`, `PerfUITests` (clock) | `PerfFrames` via `tools/perf/android-baseline.sh` | a UI test that writes a line with argent-recorded pen input and asserts the frame counter's ink latency against the budget, iPad and Android tablet |
| T2 no hitch at pen-up | | `PerfUITests.testWritingWithAFinger` | `android-baseline.sh` | assert 0 late frames > 1 frame at pen-up in a Release build (iPad, iPhone, Android) |
| T3 pens | `ink::pressure` tests (`pressure_changes_width_per_pen`, `straight_ballpoint_has_the_base_width`), `same_outline_on_every_platform` | `PenToolTests.testBallpointAndFountainAreDrawnAsTheCoresOutline`, `PhoneToolsUITests.testThePenTheHighlighterAndTheEraserOnAPhone` (iPhone) | `InkImageTest.theBallpointAndFountainAreDrawnAsTheCoresOutline` | |
| T4 pen only, palms | `touch` tests (`a_large_contact_is_a_palm`, `scrolling_waits_while_the_pen_writes_or_a_palm_rests`, `a_cancelled_touch_ends_like_a_lift`), recording `palm-while-writing` | `TouchInputUITests.testAOneFingerDragScrollsWithoutAStrokeOrTheChip`, `PhoneToolsUITests.testAOneFingerDragScrollsWithoutAStrokeOnAPhone` (iPhone) | `TouchRulesTest.aPalmDragNeitherScrollsNorDraws`, `PageTouchTest.aLoneFingerScrollsAndThePenDraws`, `PenToolTest.aPenTouchTheSystemTakesBackLeavesNoStroke`, `PenRulesTest.aPointerTheSystemTakesBackIsCancelled` | |
| T5 pen gestures | | `PenToolTests.testDoubleTapFollowsTheSystemPreference` (a fake preference), `testDoubleTapIsTheSystemsUnlessTheSettingSaysOtherwise` | `PenToolTest.theSideButtonHeldErases`, `theEraserEndErases` (synthetic stylus events) | a real Apple Pencil (double tap, squeeze) and an Android pen with a side button, on a device |
| T6 hover | | `PenToolTests.testTheHoverCircleIsAsWideAsTheLineAt50100And400Percent` | `PenRulesTest.theHoverTipIsAsWideAsTheLineAt50100And400Percent` | hovering itself needs a Pencil or pen that hovers, on a device |
| T7 hold to shape | `a_drawing_stroke_that_rests_becomes_a_shape_after_the_hold_time`, `a_scroll_that_pauses_never_becomes_a_shape` | `InkToolsTests.testADrawingStrokeThatRestsBecomesAShapeAndAScrollNever`, `TouchInputUITests.testAScrollThatPausesNeverBecomesAShape` | `CanvasControllerTest.holdToSnapTurnsAStrokeIntoAShape` | |
| T8 tray images | | `PenToolTests.testTheFanShowsEachToolsOwnGlyph`, `PhoneUITests.testTheFanHoldsEachToolWithItsName` | `PenToolTest.aPhoneTrayShowsTheDrawnPens` | |
| T9 undo, redo | `two_fingers_undo_and_three_redo_but_not_while_the_pen_writes` | `PenToolUITests.testATwoFingerTapUndoesOneStroke`, `PhoneGateUITests.testATwoFingerTapUndoesOneStrokeOnAPhone` | `TouchRulesTest.thePenDrawsAndATwoFingerTapUndoesIt` |  |

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T3 `CanvasInput.test` `theBallpointAndFountainAreDrawnAsTheOutline`, `InkEditor.test` `drawsAClosedOutline`; T4 `PageTouch.test` `aLargeContactIsAPalmAndThePalmSizeSetsHowLarge`, `scrollingWaitsWhileThePenWritesOrAPalmRests`, `aFingerDragWithoutAPenIsAScroll`; T7 `PageTouch.test` `aDrawingStrokeThatRestsBecomesAShapeAndAScrollNever`, `CanvasInput.test` `snapsToShapeOnHold`; T9 `PageTouch.test` `twoFingersUndoAndThreeRedoButNotWhileThePenWrites`, `InkEditor.test` `undoesAndRedoesStrokes`. Latency (T1, T2 and #434's `WetInk.test`), pen buttons (T5), hover (T6) and the tray (T8) need a device.

## Questions for the owner

None yet.
