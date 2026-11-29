# Held finger

Feature specs: PEN-31 (held finger while writing), PEN-04 (pen only and palms), PEN-05 (touch gestures while
writing), PEN-32 (fill), ADR 0001 (one touch model in the core).
Designs (flow 12, chosen: chip A1, settings A1): `f12-chip*`, `f12-held-*`, `f12-settings` (tablets and phones).

## Behaviour

- **T1 Only with the pen.** A finger resting still while the pen writes, or resting when the pen lands, is the held
  finger. A finger on its own scrolls and never shows the chip; a finger that already scrolled stays a scroll when
  the pen lands.
- **T2 The chip says what will happen.** A small pill above the finger shows the icon and name of the second
  behavior ("Fill", "Straight line", "Whole stroke", "Add to selection", "Keep proportions"); near the edge it moves
  inward to stay whole; it fades when the finger lifts.
- **T3 One second behavior per tool.** Highlighter: fill within lines. Pen, pencil, calligraphy: straight line,
  snapping to 15° steps. Eraser: the other eraser mode. Lasso: add to the selection. Shapes: keep proportions.
- **T4 It may land mid-stroke.** Landing while the pen draws switches from that point (a fill takes the whole
  stroke).
- **T5 It must stay still.** Moving more than 10 pt lets go and the pen goes back to normal; until it lifts it counts
  as a palm and never scrolls or zooms.
- **T6 Never a palm, never two.** A palm-sized contact is never a held finger; a second finger while the pen writes
  is a palm; with Draw with finger on there is no held finger; in read mode there is none.
- **T7 Settings.** Settings › Pen and handwriting › Finger held: one switch, then a row per tool with its second
  behavior and Nothing last; synced.
- **T8 Reliable.** With a pen and one held finger the second behavior starts in 98 of 100 tries and never scrolls or
  zooms.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): marking needs no mode switch first; the held finger is an optional
  shortcut on top, shown by the chip so the state is never hidden. HIG *Gestures*: a custom gesture is fine when it
  doesn't conflict with system gestures and the same function is reachable another way (the tool panels, T7).
- **Android** (developer.android.com *Advanced stylus features*): the pen and finger are separate pointers in one
  `MotionEvent` (`getToolType`); a cancelled pointer (`ACTION_CANCEL`, `FLAG_CANCELED`) ends the held finger and its
  effect is undone, as for a cancelled stroke.
- **HarmonyOS** (HDS *Touchscreen gestures* and *平板* stylus principles): a custom gesture may not be the only way to
  reach a function (the tool panels are the other way); the stylus works together with touch and gives timely visual
  feedback (the chip).

## Owner's feedback (#251)

- **#247 Scrolling is taken as a straight line or a page tap** (open). Phase 0: ten core recordings (scroll, flick,
  pause, scroll on a table, scroll after writing, two fingers, pinch, palm) all mean the right thing, so what is left
  is in the apps or in touches only a real hand makes. Phase 1 checked the app path with recorded touches on iPad,
  iPhone and Android. Closes with device recordings (`-touch.record`) from the owner's iPad and an Android pen tablet
  added to `core/crates/inkstead-core/tests/fixtures/touch` and passing, so that a scroll never becomes a straight
  line (T1, T5) or a page tap.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 only with the pen | `a_finger_on_its_own_is_never_a_held_finger`, `a_still_finger_while_the_pen_writes_is_a_held_finger`, `a_still_finger_resting_when_the_pen_lands_becomes_the_held_finger`, `a_finger_that_scrolled_stays_a_scroll_when_the_pen_lands`, recordings | `InkToolsTests.testAFingerOnItsOwnScrollsAndAStillOneWhileThePenWritesIsHeld`, `TouchInputUITests.testAOneFingerDragScrollsWithoutAStrokeOrTheChip` | `PageTouchTest.aFingerIsHeldOnlyWhileThePenWrites`, `aFingerRestingStillWhenThePenLandsIsHeld`, `TouchRulesTest.aOneFingerDragScrollsAndCreatesNoStroke` | device recordings for #247 |
| T2 chip | | `InkToolsTests.testTheChipNamesTheBehaviorAndStaysWholeNearTheEdge` | `HeldFingerTest.theChipNamesTheBehaviorWhileHeldAndGoesAfterLifting`, `nearTheEdgeTheChipStaysWhole`; `FingerChipTest.theChipNamesWhatWillHappen`, `nearTheEdgeTheChipMovesInwardToStayWhole` | Apple UI with a pen: XCUITest has no Apple Pencil touches (device check) |
| T3 per tool | `ink::modifier` (`a_still_finger_is_the_modifier_until_it_lifts`), `straight_lines_snap_to_fifteen_degrees` | `InkToolsTests.testTheRuleGivesEachToolItsSecondBehavior`, `testStraightLinesSnapToFifteenDegrees` | `InkToolsTest.straightLinesSnapTo15Degrees`, `StraightLineFingerTest.aHeldFingerMakesTheLineStraightInFifteenDegreeSteps`, `HeldFingerTest.theEraserSwitchesToItsOtherModeWhileHeld`, `theLassoAddsToTheSelectionWhileHeld`, `ShapeFingerTest.aHeldFingerMakesTheRectangleSquare`, `CanvasControllerTest.aHeldFingerKeepsProportionsOrGrowsTheShapeFromItsCenter` | Apple UI with a pen: XCUITest has no Apple Pencil touches (device check) |
| T4 mid-stroke | `ink::modifier` `a_finger_landing_mid_stroke_switches_from_that_sample` (`straighten_from`) | `InkToolsTests.testAFingerLandingMidStrokeSwitchesFromThatSample` | `InkToolsTest.aFingerLandingMidStrokeSwitchesFromThatSample`; HarmonyOS `InkTools.test.ets` `aFingerLandingMidStrokeSwitchesFromThatSample`, `aHeldFingerStraightensTheStroke` | |
| T5 stay still | `a_held_finger_that_moves_or_a_second_finger_is_a_palm`, `a_moving_finger_becomes_a_gesture` | | | |
| T6 palms, two fingers | `a_large_contact_is_a_palm`, `a_hundred_still_fingers_all_become_modifiers` (one at a time), `finger_drawing_read_mode_and_the_switch_turn_it_off` | | `PageTouchTest.aPalmIsWideAndFollowsThePalmSize` | |
| T7 settings | `settings_round_trip_through_synced_values` | `InkToolsTests.testFingerModifierAndGapSettingsAreSynced` | `InkToolsTest.settingsRowsAndChoices` | |
| T8 98 of 100 | | | | device check with the owner's iPad and a pen tablet (Before release) |

HarmonyOS (local ArkTS tests; not part of the gate): T1 `PageTouch.test` `aStillFingerWhileThePenWritesIsAHeldFinger`, `aFingerOnItsOwnIsNeverAHeldFinger`, `aStillFingerRestingWhenThePenLandsBecomesTheHeldFinger`; T3 `InkTools.test` `aHeldFingerStraightensTheStroke`, `aTwentyDegreeLineSnapsToFifteen`, `aHeldFingerKeepsShapeProportionsOrGrowsFromTheCenter`; T5 `PageTouch.test` `aHeldFingerThatMovesOrASecondFingerIsAPalm`, `aFingerDragWithoutAPenIsAScroll`; T6 `PageTouch.test` `aLargeContactIsAPalmAndThePalmSizeSetsHowLarge`, `aHundredStillFingersAllBecomeTheHeldFinger`, `withFingerDrawingOneFingerDraws`, `inReadModeThePenScrollsAndTapsObjects`; T7 `InkTools.test` `settingsAndStraightLines`.

The chip (T2) is a screen, on a device; T4 is in the table above; 98 of 100 (T8) is the device check.
