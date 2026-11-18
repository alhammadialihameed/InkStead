# Lasso

Feature specs: PEN-13 (select and edit), PEN-24 (smart alignment), PEN-35 (circle to lasso, M12), PAG-19 (objects).
Designs: `e2-lasso` (tablets) and the lasso in the phone bar of `e2-phone-write`; flow 12 `f12-lasso` (lasso then
Math).

## Behaviour

- **T1 Circle to select.** A loop around content selects what is mostly inside (60 % of its points by default); on
  release a box with handles and an action menu appear (above the box, below when there is no room).
- **T2 Tap to select one item.** Tapping a stroke or object with the lasso selects just that item.
- **T3 Move, scale, rotate.** Drag inside to move; corner handles keep proportions, side handles are free; the
  rotation handle snaps every 15° with a haptic tap, and a second finger allows free rotation. Line widths scale
  along (setting).
- **T4 Across pages.** In continuous scroll, dragging past the page edge moves the selection to the next or previous
  page; one undo puts everything back.
- **T5 The action menu does what it says.** Cut, copy, duplicate, delete, color, width, layer, order, align,
  straighten, convert to shape, Math (`f12-lasso`), link, sticker, share as image.
- **T6 Paste where you point.** A long press on an empty spot, or Cmd/Ctrl+V, pastes at the finger or in the middle of
  the screen; copy and paste between notebooks keeps pen, pressure, time and layer.
- **T7 Big selections stay smooth.** Moving 1,000 strokes runs at the display's frame rate (120 fps on iPad Pro, at
  least 60 fps on Android).
- **T8 Locked items are left out**, with a message saying how many.
- **T9 Rectangle mode** selects with a rectangle, handy for tables and text boxes.
- **T10 Held finger adds to the selection** (PEN-31): see [held-finger.md](held-finger.md).

## Platform guidelines

- **Apple**: the action menu is the system edit menu (`UIEditMenuInteraction`), so it looks, reads with VoiceOver
  and takes the keyboard as in every iPad app; drag to other apps uses `UIDragInteraction`. HIG *Playing haptics*:
  an impact haptic fits "a view snaps into place", so the 15° step is a short impact, the same every time, optional,
  and never a long haptic on Apple Pencil Pro (T3). HIG *Menus*: most-used actions first, related actions grouped.
- **Android** (Material 3): the actions use a floating toolbar or menu with 48 dp targets; the snap tick uses a
  system constant through `performHapticFeedback` (Android haptics principles: `SEGMENT_TICK` or `CLOCK_TICK` for
  discrete steps, kept subtle for frequent events); drag to other apps uses `View.startDragAndDrop`.
- **HarmonyOS** (HDS *菜单*): most-used actions on top; 48 vp targets recommended, 40 vp minimum (HDS *通用应用 UX
  体验标准*); drag uses the ArkUI drag API, whose long-press lift vibrates (HDS *拖拽*). HDS has no haptics page of its
  own; the snap tick follows the stylus principle of timely feedback (HDS *平板*).

## Owner's feedback (#251)

No lasso item in the owner's feedback. The lasso's Math action is part of the formula tool, see
[formula.md](formula.md) (#171).

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 loop selects | `edit::select` `a_loop_around_half_a_word_takes_what_is_mostly_inside` | | | Apple and Android UI: a loop shows the box and menu |
| T2 tap one item | `a_pen_tap_on_an_object_is_an_object_tap_and_a_dash_is_a_stroke` | | `CanvasControllerTest.aLassoTapOrLongPressSelectsTheObjectUnderIt` | Apple: lasso tap on a stroke selects only it |
| T3 move, scale, rotate | `objects::transform_moves_scales_and_turns` | | | Apple and Android: rotation snaps to 15° steps; corner handle keeps the aspect ratio |
| T4 across pages | | | | Apple and Android: drag past the page edge lands on the next page; one undo restores |
| T5 actions | | | `CanvasControllerTest.lassoActionsReorderGroupLockAndAlign`, `convertToShapeReplacesARoughRectangle` | Apple: each menu action is present and does its job (one UI test per group) |
| T6 paste | `edit::fragment` `paste_into_another_notebook_keeps_pen_pressure_and_time` | `TouchInputUITests.testALongPressOnAnEmptySpotInsertsThere` | `CanvasControllerTest.copyAndPasteAFragment` | the layer: see the question below |
| T7 smooth move | | | | frame counter while moving a 1,000-stroke selection (Release build) |
| T8 locked left out | | | | Apple and Android: a loop around a locked object leaves it out and says so |
| T9 rectangle | | | | Apple and Android UI |
| T10 held finger | | `InkToolsTests.testTheRuleGivesEachToolItsSecondBehavior` (the rule) | | see held-finger.md |

## Questions for the owner

- **T6, the layer on paste between notebooks.** PEN-13 says copy and paste between notebooks keeps the layer. The
  core pastes onto the active layer of the page pasted into, because a notebook's own layers don't exist in another
  notebook (only the main layer does). Keep it that way, or put pasted strokes on the layer with the same name when
  the other notebook has one?
