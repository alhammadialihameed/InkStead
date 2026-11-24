# Highlighter and fill within lines

Feature specs: PEN-07 (highlighter), PEN-31 (held finger), PEN-32 (fill within lines), PEN-35 (circle to lasso is
off while filling).
Designs: `e2-write`, the pen tray per platform; flow 12 fill screens `f12-fill*` (chosen: fill A1) and the chip
`f12-chip*` (chip A1).

## Behaviour

- **T1 A highlight sits under the ink.** 35 % opacity, chisel tip at a fixed 30°; it is drawn under pen and pencil
  even when added later, and stays under after a lasso move.
- **T2 No darker overlaps.** A highlight that crosses itself has one color everywhere.
- **T3 Dark pages.** On a dark page the highlighter uses screen blending so it stays visible.
- **T4 Fill within lines, two ways in.** Hold one finger still while the highlighter draws (the chip says "Fill"),
  or switch the highlighter panel from Stroke to Fill within lines.
- **T5 The paint stays inside.** Starting inside a shape drawn in ink, the wide brush fills only the starting side of
  every line it meets; gaps up to 2 mm (setting 0–5 mm) count as closed; starting outside paints around shapes.
  A dashed ring at the tip shows the brush width.
- **T6 A fill is an object under the ink.** After pen-up it can be selected, recolored, moved and erased like a
  stroke; moving its lines later does not reshape it (Q-PEN-17).
- **T7 Wet fill keeps up.** The fill follows the pen at 60 fps on a page with 2,000 strokes.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): the switch to fill is a held finger or the tool's own panel, never a
  hidden pen gesture; the held-finger chip is the visible state (T4).
- **Android** (Material 3 *Gestures*): the fill follows the pen in real time (T7); the held finger is a second
  pointer the app tracks, and a cancelled pointer ends the modifier.
- **HarmonyOS** (HDS *Touchscreen gestures*): the held finger is a custom gesture, so the panel switch (T4) is the
  other way to reach fill; a gesture is never the only way.

## Owner's feedback (#251)

- **#175 Tool icons on iPhone are wrong** (open): the iPhone fan shows a line glyph for the highlighter; see
  [pen.md](pen.md) T8.

No other highlighter feedback. Fill within lines was built in M10 and has not been in the owner's hands yet; Phase 2
checks it on the iPad, iPhone and Android with the tests below.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 under the ink | `highlights_are_drawn_first`, `a_highlight_stays_under_the_ink_after_a_lasso_move` | `InkToolsTests.testAFillStaysInsideDrawnLinesAndIsKeptUnderTheInk` (fill), `HighlighterToolTests.testAHighlightAddedAfterTheInkIsDrawnUnderIt` | `HighlighterTest.aHighlightAddedAfterTheInkIsDrawnUnderIt` | |
| T2 one color | `a_self_crossing_highlight_is_one_fill` (one outline, nonzero winding, opacity once) | `HighlighterToolTests.testASelfCrossingHighlightHasOneColor` | `InkImageTest.aSelfCrossingHighlightHasOneColor` | |
| T3 dark page | | `HighlighterToolTests.testAHighlightIsScreenedOnADarkPage` | `HighlighterTest.aHighlightIsScreenedOnADarkPageOnly`, `InkImageTest.aHighlightIsScreenedOnADarkPage` | |
| T4 two ways in | `ink::modifier` (`a_still_finger_is_the_modifier_until_it_lifts`) | `InkToolsUITests.testTheHighlighterFillsInsteadOfDrawingAStroke`, `InkToolsTests.testTheRuleGivesEachToolItsSecondBehavior` | `HighlighterFillTest.aHeldFingerWithTheHighlighterMakesAFillAndShowsTheFillChip` (the native core) | |
| T5 stays inside | `ink::fill` (`stays_inside_a_closed_box`, `closes_gaps_up_to_two_mm`, `fifty_sketchy_shapes_never_leak`, `starting_outside_paints_around_shapes`, `a_wider_gap_than_the_setting_lets_paint_through`, `pdf_lines_count_as_borders`) | `InkToolsTests.testAFillObjectIsRecognizedAndPainted`, `InkToolsTests.testAFillStaysInsideDrawnLinesAndIsKeptUnderTheInk` | `HighlighterFillTest.aHeldFingerWithTheHighlighterMakesAFillAndShowsTheFillChip` (the native core) |  |
| T6 fill object | `precise_eraser_cuts_a_fill`, `a_shape_inside_becomes_a_hole`, `a_fill_is_recolored_like_a_stroke` | `InkToolsTests.testAFillStaysInsideDrawnLinesAndIsKeptUnderTheInk` (kept under the ink) | `HighlighterFillTest.theLassoSelectsAFillAndANewColorAppliesToIt` (the native core) |  |
| T7 speed | `wet_fill_speed` | | | |

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T1 `Canvas.test` `ordersHighlightsInkObjectsAndTapeByLayer`; T3 `DarkPages.test` `aHighlightIsDimmedOnADarkPageOnly`; T4 `CanvasInput.test` `theHighlighterFillsTwoWays`. One color where it crosses (T2: each stroke is filled once) and speed (T7) need a device; staying inside and the fill object (T5, T6) are the core's.
