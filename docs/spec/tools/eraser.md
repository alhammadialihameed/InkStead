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
| T1 precise cut | `eraser_hit_test`, `precise_eraser_cuts_a_fill`, `a_cut_through_the_middle_matches_the_stroke_outside_the_circle` | | | |
| T2 whole stroke toggle | | | | Apple and Android UI: tapping the active eraser toggles the mode (label and icon change) |
| T3 one undo | | | | Apple and Android: erase across three strokes, one undo restores all three |
| T4 what it erases | `edit::erase` `the_eraser_leaves_objects_and_locked_or_hidden_layers_alone` | | | |
| T5 paper-scale size | | | | Apple and Android: the eraser circle doubles on screen at 200 % zoom |
| T6 filters | | | `CanvasControllerTest.eraseAllHighlightsKeepsInk` | Apple: the highlights filter keeps the ink under a highlight |
| T7 confirm, one undo | | | | Apple and Android UI: Clear page shows a confirmation; Cancel leaves the page; one undo restores it |
| T8 scribble | `smartink::scribbles_and_words` | | `CanvasHelpersTest.checkMarksAndScribblesAreTold` | |
| T9 eraser end, button | | | | Android instrumented: `TOOL_TYPE_ERASER` events erase; stylus button held erases and release returns to the pen |
| T10 big page | `whole_stroke_erasing_on_10000_strokes_fits_in_a_frame` (release: `cargo test --release -p inkstead-core -- --ignored whole_stroke_erasing`) | | | |
