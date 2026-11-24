# Eraser

Feature specs: PEN-10 (precise and whole stroke), PEN-11 (selective eraser), PEN-12 (scribble to erase), PEN-06
(eraser end, side button, double tap).
Designs: `e2-eraser`, `e2-eraseall` (tablets); the eraser in the phone bar of `e2-phone-write`.

## Behaviour

- **T1 Precise by default.** Only what passes under the eraser circle is cut away; a stroke erased through the middle
  becomes two strokes that match the original outside the circle.
- **T2 Whole stroke one tap away.** Tapping the active eraser button toggles precise and whole stroke; in whole-stroke
  mode a touched stroke flashes for 80 ms and disappears.
- **T3 One motion, one undo.** Everything erased between pen-down and pen-up comes back with one undo.
- **T4 What it erases.** Ink, highlights, shapes, fills and tape; never images, text boxes, stickers or tables, and
  nothing on a locked or hidden layer or a locked object.
- **T5 Size at paper scale.** 2, 5 and 12 mm quick sizes, slider 1–50 mm; the circle grows on screen when zoomed in,
  and the hover circle shows it before touching.
- **T6 Erase only.** Filters (pen ink, highlights, shapes, tape, a color within ΔE 5, the active layer) show as a
  badge on the eraser and keep working after switching tools and back.
- **T7 Clear page and Erase all of this kind** ask for confirmation first and are one undo step.
- **T8 Scribble to erase.** A fast narrow zigzag over ink (four direction changes within 800 ms) removes the strokes
  it covers by at least 30 %, with the scribble; writing "w", "m" or Arabic letters never triggers it.
- **T9 Reaching the eraser without the tray.** Apple Pencil double tap (when the person's setting says so), the side
  button held or the eraser end on Android and HarmonyOS pens.
- **T10 Fast on big pages.** Whole-stroke erasing on 10,000 strokes responds within one frame.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): double tap switches to the eraser only when that is the person's
  system preference; it is a tool switch, never destructive, and easy to undo. HIG *Undo and redo*: the undo
  gestures (three-finger swipe, shake) keep their system meaning, undo says what it undoes and shows the result, and
  more than one undo is possible (T3). The confirmation for Clear page comes from PEN-10 (a whole page of work at
  once), not from the HIG, which does not weigh confirming against undo.
- **Android** (developer.android.com *Stylus input*): `TOOL_TYPE_ERASER` erases without a tool switch; the stylus
  button held erases while held (T9). Material 3 *Snackbar* offers Undo for reversible choices; Clear page still
  asks first in a dialog (PEN-10), and an undo snackbar may follow it.
- **HarmonyOS** (HDS *弹出框*): a confirmation dialog is for serious actions such as delete or reset; Clear page
  is undoable but removes a page of work at once, so it asks in a dialog as PEN-10 says; HDS *即时反馈*: a toast has no buttons and shows at most 3 s, so an undo can't go in a toast. The eraser end
  works where the pen reports it.

## Owner's feedback (#251)

No eraser item in the owner's feedback. Phase 2 still proves T1–T10 on every platform, since the eraser is one of
the most-used tools.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 precise cut | `eraser_hit_test`, `precise_eraser_cuts_a_fill`, `a_cut_through_the_middle_matches_the_stroke_outside_the_circle` | `PhoneToolsUITests.testThePenTheHighlighterAndTheEraserOnAPhone` (iPhone: one motion cuts a pen stroke and a highlight in two) | | |
| T2 whole stroke toggle | | `EraserToolTests.testTappingTheActiveEraserTogglesTheMode`, `EraserToolUITests.testTappingTheActiveEraserTogglesTheMode` (the button's value and the tray's mode) | `EraserToolTest.tappingTheActiveEraserTogglesTheMode` (the button's state) | |
| T3 one undo | | `EraserToolTests.testOneMotionAcrossThreeStrokesIsOneUndo`, `EraserToolUITests.testOneMotionAcrossThreeStrokesIsOneUndo`, `PhoneToolsUITests.testThePenTheHighlighterAndTheEraserOnAPhone` (iPhone) | `CanvasControllerTest.oneEraserMotionAcrossThreeStrokesIsOneUndo`, `EraserToolTest.oneMotionAcrossThreeStrokesIsOneUndo` | |
| T4 what it erases | `edit::erase` `the_eraser_leaves_objects_and_locked_or_hidden_layers_alone` | | | |
| T5 paper-scale size | | `EraserToolTests.testTheEraserCircleDoublesOnScreenAt200Percent` | `EraserRulesTest.theEraserCircleDoublesOnScreenAt200Percent` (the hover circle) | hovering itself needs a Pencil or pen that hovers, on a device |
| T6 filters | | `EraserToolTests.testTheHighlightsFilterKeepsTheInkUnderAHighlight` | `CanvasControllerTest.eraseAllHighlightsKeepsInk` | |
| T7 confirm, one undo | | `EraserToolTests.testClearPageIsOneUndo`, `EraserToolUITests.testClearPageAsksFirstAndIsOneUndo` | `CanvasControllerTest.clearPageTakesEveryStrokeInOneUndo`, `EraserToolTest.clearPageAsksFirstAndIsOneUndo` | |
| T8 scribble | `smartink::scribbles_and_words` | `EraserToolTests.testAScribbleOverInkErasesItInOneUndo` | `CanvasHelpersTest.checkMarksAndScribblesAreTold` |  |
| T9 eraser end, button | | `PenToolTests.testDoubleTapFollowsTheSystemPreference` (a fake preference) | `PenToolTest.theEraserEndErases`, `theSideButtonHeldErases`, `EraserToolTest.theSideButtonErasesOnlyWhileHeld` (synthetic stylus events) | a real Apple Pencil double tap and an Android pen's eraser end and side button, on a device |
| T10 big page | `whole_stroke_erasing_on_10000_strokes_fits_in_a_frame` (release: `cargo test --release -p inkstead-core -- --ignored whole_stroke_erasing`) | | | |

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T1 `InkEditor.test` `splitsStrokesWithThePreciseEraser`; T3 `InkEditor.test` `erasesWholeStrokes`; T4 `CanvasInput.test` `theEraserRemovesTape`, `Canvas.test` `erasesOnlyHighlightsWithTheFilter`; T6 `CanvasInput.test` `eraserFilterSkipsHighlights`, `Canvas.test` `marksAnActiveEraserFilter`; T7 `CanvasInput.test` `clearingThePageTakesEveryStrokeInOneUndo`; T8 `CanvasInput.test` `scribbleErases`. The mode switch in the tray (T2), the size on screen (T5) and the pen's eraser end and button (T9) need a device; T10 is the core's.

