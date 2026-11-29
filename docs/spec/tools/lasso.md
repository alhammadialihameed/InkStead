# Lasso

Feature specs: PEN-13 (select and edit), PEN-24 (smart alignment), PEN-35 (circle to lasso, M12), PAG-19 (objects).
Designs: `e2-lasso` (tablets) and the lasso in the phone bar of `e2-phone-write`; flow 12 `f12-lasso` (lasso then
Math); M12 (`f12-m12`, `f12-m12-phone`): "Circle to lasso: hold" and "Circle to lasso: selected".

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

### Circle to lasso (PEN-35, M12)

- **T11 Loop and hold.** With a pen, pencil, brush or the highlighter, a loop drawn around ink or objects and held
  still at its end for the hold of hold to shape (0.5 s by default, PEN-18) selects what it holds, by T1's rule (more
  than half of a stroke inside). The loop's ink disappears and the box with its handles and the lasso's menu appear,
  as after a lasso loop (`f12-m12` "Circle to lasso: selected").
- **T12 Only real loops, only around something.** The loop must close (end within 8 mm of where it started), be at
  least 8 mm across and turn at least 270° on its way round. A loop that holds nothing goes on to hold to shape as
  before (it becomes a circle or an ellipse); a loop that is not closed is ink or a shape as before.
- **T13 Never while filling.** The highlighter in "Fill within lines" (PEN-32) never selects, since filling moves in
  loops; tape never does.
- **T14 Nothing to undo.** Undo after a circle to lasso puts nothing back: nothing was drawn. The selection is
  cleared as any lasso selection is.
- **T15 The tip and the setting.** The first three times the hold could select, a short tip shows above the loop:
  "Hold still to select what's inside" (phones: "Hold still to select"); it can be turned off. "Circle to select" in
  Settings › Pen and handwriting is on by default and belongs to the device.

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

### Circle to lasso (PEN-35)

- **Apple** (HIG *Apple Pencil and Scribble*): selecting by the pen's own gesture keeps the Pencil in the hand, with
  no mode switch first; the result shows in the system edit menu as after any lasso (T5). HIG *Playing haptics*: the
  moment the loop turns into a selection gives the same light impact as hold to shape's snap.
- **Android** (Material 3 *Gestures*): the selection appears in real time at the hold; haptics through
  `performHapticFeedback` with `GESTURE_THRESHOLD_ACTIVATE` (API 34; `CONFIRM` before), which the person's vibration
  setting can turn off.
- **HarmonyOS** (HDS *Touchscreen gestures*): a custom gesture is fine for drawing but never the only way: the lasso
  tool stays the visible way to select. HDS *即时反馈*: the tip is short and goes by itself.

## Owner's feedback (#251)

No lasso item in the owner's feedback. The lasso's Math action is part of the formula tool, see
[formula.md](formula.md) (#171).

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 loop selects | `edit::select` `a_loop_around_half_a_word_takes_what_is_mostly_inside` | `LassoToolUITests.testALassoTapShowsTheBoxAndTheMenu` (the box and menu after a selection), `PhoneUITests.testTheSelectionBarFitsThePhone`, `PenPathUITests.testAFreeformLoopSelectsTheStrokeInside` | `LassoToolTest.aLoopShowsTheBoxAndTheMenu` (a drawn loop) | |
| T2 tap one item | `a_pen_tap_on_an_object_is_an_object_tap_and_a_dash_is_a_stroke` | `LassoToolTests.testALassoTapOnAStrokeSelectsOnlyIt` | `CanvasControllerTest.aLassoTapOrLongPressSelectsTheObjectUnderIt` | |
| T3 move, scale, rotate | `objects::transform_moves_scales_and_turns` | `LassoToolTests.testTheRotationHandleSnapsTo15DegreeSteps`, `testACornerHandleKeepsTheAspectRatio` | `LassoRulesTest.theRotationHandleSnapsTo15DegreeSteps`, `aCornerHandleKeepsTheAspectRatio` | the haptic tap on each step and free rotation with a second finger, on a device |
| T4 across pages | `edit::canvas` `move_to_another_page_is_one_undo_step` | `LassoToolTests.testADragPastThePageEdgeLandsOnTheNextPage`, `testTheDroppedSelectionLeavesThePageInOneStep` | `LassoRulesTest.aDragPastThePageEdgeLandsOnTheNextPage`, `CanvasControllerTest.aSelectionDroppedOnTheNextPageMovesThere` | the drag itself in the continuous page flow, then one undo, on the simulators and emulators (the stub core has no linked undo) |
| T5 actions | | `LassoToolTests.testCutDuplicateAndPasteDoTheirJob`, `testColorAndWidthRestyleTheSelection`, `testArrangeAndGroupDoTheirJob`, `LassoToolUITests.testTheBarsActionsDoTheirJob`, `testTheMoreMenuHoldsTheStrokeActions` | `CanvasControllerTest.lassoActionsReorderGroupLockAndAlign`, `convertToShapeReplacesARoughRectangle` | |
| T6 paste | `edit::fragment` `paste_into_another_notebook_keeps_pen_pressure_and_time` | `TouchInputUITests.testALongPressOnAnEmptySpotInsertsThere`, `PhoneGateUITests.testALongPressOnEmptyPaperInsertsThereOnAPhone` | `CanvasControllerTest.copyAndPasteAFragment` | the layer: see the question below |
| T7 smooth move | | | | frame counter while moving a 1,000-stroke selection (Release build) |
| T8 locked left out | | `LassoToolTests.testALoopAroundALockedObjectLeavesItOutAndSaysSo` | `CanvasControllerTest.aLoopAroundALockedObjectLeavesItOutAndSaysSo` | |
| T9 rectangle | | `LassoToolTests.testTheRectangleSelectsWhatIsInsideIt`, `LassoToolUITests.testTheRectangleSelectsAndShowsTheMenu` | `CanvasControllerTest.theRectangleLassoSelectsWhatIsInsideIt`, `LassoToolTest.theRectangleSelectsWithAStraightDrag`, `aStraightDragWithTheFreeformLassoSelectsNothing` | |
| T10 held finger |  | `InkToolsTests.testTheRuleGivesEachToolItsSecondBehavior` (the rule) | `LassoHeldFingerTest.aHeldFingerAddsToTheSelectionOrTakesFromIt`, `takingAwayWithNothingSelectedSelectsNothing` | see held-finger.md |
| T11 loop and hold | `edit::circle` `loops_around_ink_select_it_and_empty_loops_never_do` (95 % of loops around ink, 0 % of empty loops), `a_loop_around_part_of_a_word_follows_the_lasso_rule`; `tests/m12_tools.rs` `circle_to_lasso_decides_within_the_frame_after_the_hold_on_a_full_page` | `CircleToLassoTests.testAHeldLoopAroundInkSelectsItAndLeavesNoInk`, `testTheCoreSelectsALoopAroundInk`, `PenPathUITests.testAHeldPenLoopRoundInkSelectsItAndLeavesNoInk` | `CircleToLassoTest.aHeldLoopAroundAShapeSelectsItAndDrawsNothing` | Android: a held loop with a recorded pen path on the emulators |
| T12 only real loops | `only_closed_loops_that_turn_round_count` | `CircleToLassoTests.testAnEmptyLoopOrAnOpenOneGoesOnToHoldToShape` | `CircleToLassoTest.onlyRealLoopsCount`, `anEmptyLoopAnOpenStrokeOrTheSwitchOffGoOnToHoldToShape` | |
| T13 never while filling | `the_tools_it_works_with` | `CircleToLassoTests.testTapeAndAFillingHighlighterNeverSelect` | `CircleToLassoTest.tapeAndTheFillingHighlighterNeverSelect` | |
| T14 nothing to undo | (nothing is committed) | `CircleToLassoTests.testUndoAfterACircleToLassoPutsNothingBack` | `CircleToLassoTest.aHeldLoopAroundAShapeSelectsItAndDrawsNothing` | |
| T15 tip and setting | | `CircleToLassoTests.testTheTipShowsThreeTimesAndTheSettingTurnsItOff`, `testCircleToSelectIsOnByDefaultAndBelongsToTheDevice` | `CircleToLassoTest.theTipShowsThreeTimes` | the tip's look and the Settings switch wait for the design system approval (#308–#341) |

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T1 `CanvasInput.test` `lassoSelectsAndMoves`, `InkEditor.test` `selectsMovesAndDeletesWithTheLasso`; T2 and T9 `CanvasInput.test` `rectLassoAndTapSelect`; T3 `Canvas.test` `snapsRotationEvery15Degrees`, `rotatesAboutTheCenter`, `keepsProportionsOnCornerHandles`, `hitsHandlesBeforeTheBox`, `selectsRotatesAndUndoesInOneStep`; T4 `CanvasInput.test` `aSelectionDraggedPastThePageEdgeGoesToTheNextPage`; T5 `CanvasInput.test` `lassoBarCommands`; T6 `Canvas.test` `copiesAndPastesAFragment`; T8 `Canvas.test` `skipsLockedObjects`; T10 `InkTools.test` `theLassoAddsToTheSelection`; T11 to T15 `CircleLasso.test` `onlyAClosedLoopThatTurnsRoundIsALoop`, `aHeldLoopAroundInkSelectsItAndLeavesNoInk`, `aLoopAroundNothingGoesOnToHoldToShape`, `withTheSettingOffAHeldLoopIsAShape`, `thePenMovesWhatItCircledAndWritesElsewhere`. A smooth move (T7) needs a device.

## Questions for the owner

- **T6, the layer on paste between notebooks.** PEN-13 says copy and paste between notebooks keeps the layer. The
  core pastes onto the active layer of the page pasted into, because a notebook's own layers don't exist in another
  notebook (only the main layer does). Keep it that way, or put pasted strokes on the layer with the same name when
  the other notebook has one?
- **When the circle-to-lasso tip shows.** PEN-35 says the tip shows the first three times the hold could select. The
  apps show it as their usual toast right after a hold selected (HIG would rather show a hint before the action).
  Show it before, above the loop, instead?
