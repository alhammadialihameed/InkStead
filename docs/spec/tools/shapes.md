# Shapes

Feature specs: PEN-18 (shape recognition, hold to shape), PEN-19 (shape tools), PEN-33 (more shapes, M12),
PEN-31 (held finger keeps proportions).
Designs: `e2-shapes` (tablets); the shape panel in More tools on phones (`e2-moretools`, `e2-phone-more`); M12 (flow
12, `f12-m12` and `f12-m12-phone`): "Shapes: the new shapes", "Polyline: drawing", "Pie and corners".

## Behaviour

- **T1 Hold to shape.** Draw, then keep the pen (or one finger while Draw with finger is on) still for 0.5 s (Short,
  the default; Long is 1 s; moving less than 3 pt): the stroke becomes a clean shape with a haptic tap. While the pen
  stays down, moving it resizes the shape or moves the line's end.
- **T2 The five always work.** Straight line, circle, rectangle, triangle and arrow are recognized reliably on every
  platform (#179); ellipse, square, diamond, polygons up to eight corners, star and arcs follow.
- **T3 Never by accident.** A scroll that pauses never becomes a shape; strokes under 8 mm (an "o" in handwriting)
  are left alone; an unrecognized stroke stays as drawn, with no message.
- **T4 Snapping.** Lines snap to 0°, 45° and 90° within 5°; an ellipse within 10 % becomes a circle; rectangles under
  5° off are squared.
- **T5 The shape tool.** With a shape picked from the panel, a drag draws it corner to corner; a second finger, or a
  held finger, keeps proportions (square, circle); afterwards handles change size, rotation and the shape's own
  controls.
- **T6 Styling.** Stroke color, width, line style, fill and arrowheads; the last styling per shape is remembered.
- **T7 Same shape everywhere.** The same stroke gives the same shape on iPad, iPhone, Android and HarmonyOS (the
  core decides).
- **T8 Convert to shape** in the lasso menu does T1 for strokes already on the page.

### More shapes (PEN-33, M12)

- **T9 Three groups.** The panel shows its shapes in three groups, "Basic", "Lines and curves" (polyline, closed
  polyline, curve, arc, wave, axes) and "Marks" (pie, braces, callout, speech bubble), in the core's order
  (`shapes::PANEL_GROUPS`). The eight new shapes are ringed, with the hint "Ringed shapes are new. Hold the pen still
  at the end of a stroke to draw one by hand."
- **T10 Point by point.** With polyline, closed polyline or curve picked, each pen tap adds a point and the shape
  follows at once; the hint above the page reads "Tap the first point to close · Done" (phones: a Done button). A
  tap on the first point (three points or more) closes it; a double tap, a tap on the last point or Done finishes it.
  Switching tools finishes it at the last point, never discards it. One point makes nothing. Over 500 points the core
  thins them and the app says so once. A curve keeps a handle on every point.
- **T11 Their own handles.** Selected with the lasso, a new shape shows its handles (the core's
  `shapes::handles`): an arc's start, end and radius; a pie's angle (snapping to 5 %, the label "60 % · 40 %" next
  to the pen) and radius; a wave's amplitude, wavelength and end (quarter waves); a callout's tail tip. Braces are
  sized and turned with the selection box, and mirrored into `}`. A drag changes the shape in one undo step.
- **T12 Corners one by one.** Rectangle, rounded rectangle, square, triangle, diamond, parallelogram, trapezoid,
  the regular polygons, star and closed polyline get a radius handle on each corner ("Corner 40" while dragging);
  with a held finger (PEN-31) every corner takes the same radius.
- **T13 A wave on the axes.** A wave that starts within 12 pt of the origin of coordinate axes on the page starts at
  the origin and runs along their x-axis.
- **T14 Recognition learns four more.** Hold to shape also gives an arc, a polyline (three or more straight segments
  in one stroke, each at least 5 mm), a heart and a trapezoid; of the 300 drawings in the test set at least 90 % come
  out right, and none of the 300 handwritten words becomes a shape.
- **T15 Same shape everywhere.** Each new shape has one golden test in the core (points, box and area); the apps
  draw the outline the core returns. An older app draws the shape from its stored points.

## Platform guidelines

- **Apple** (HIG *Playing haptics*): an impact haptic fits "snaps into place", so the snap is a short impact on
  iPhone and Apple Pencil Pro, the same every time and optional; no long haptics on the Pencil. HIG *Apple Pencil and Scribble*: hold to shape keeps the pen in the person's hand; nothing
  else has to be picked first.
- **Android** (Material 3 *Gestures*; Android haptics): the shape follows the pen in real time while held; the snap
  uses a system constant (`CONFIRM`, API 30, or `GESTURE_THRESHOLD_ACTIVATE`, API 34, through
  `performHapticFeedback`), which the person's own vibration setting can turn off.
- **HarmonyOS** (HDS *Touchscreen gestures*, *平板*): the shape tool and panel are the visible way in, with timely
  visual and haptic feedback on the snap; hold to shape is the shortcut. HarmonyOS Pen
  Kit's own instant shape is not used, so the result matches the other platforms (T7).

### More shapes (PEN-33)

- **Apple** (HIG *Apple Pencil and Scribble*): a pen tap puts a point down at once, with no mode to switch first;
  double tap on the Pencil keeps the person's own setting and is not used to finish a polyline (a double tap on the
  screen is). HIG *Accessibility* and *Buttons*: handles are drawn small but take a 44 × 44 pt hit region (22 pt
  around their center). HIG *Playing haptics*: each 5 % step of a pie gives the same light impact as a snap. A corner's
  radius moves in whole points, so it gives none (a tick per point would be constant buzzing; HIG: use haptics
  sparingly); its "Corner 40" label shows the radius.
- **Android** (Material 3 *Accessibility*; Make apps more accessible): handle hit regions of at least 48 × 48 dp.
  Android haptics: a pie's 5 % steps use `SEGMENT_TICK` (discrete steps, kept subtle), through
  `performHapticFeedback`. Material 3 *Gestures*: the shape follows each tap and drag in real time.
- **HarmonyOS** (HDS *通用应用 UX 体验标准*): handle hit regions 48 × 48 vp recommended, 40 × 40 vp at least; HDS
  *平板* (stylus): timely visual feedback for every tap and drag; HDS *即时反馈*: "Very many points, thinned" is a
  toast without buttons, at most 3 s.

## Owner's feedback (#251)

No row of its own in #251. The shape item is in #179 (the touch input spec, open), which asks that the five basic
shapes are recognized reliably on every platform and that a scroll never becomes one; for shapes it closes when T2
and T3 hold on iPad, iPhone and Android with the tests below.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 hold to shape | `a_drawing_stroke_that_rests_becomes_a_shape_after_the_hold_time`, `shapes::adjust_snaps_lines_and_grows_boxes` | `InkToolsTests.testADrawingStrokeThatRestsBecomesAShapeAndAScrollNever`, `testHoldToShapeKeepsAnOldSwitchedOffSetting`, `ShapeToolTests.testAHeldRoundStrokeBecomesACircle`, `PenPathUITests.testAHeldRoundPenStrokeBecomesACircle` | `CanvasControllerTest.holdToSnapTurnsAStrokeIntoAShape`, `CanvasHelpersTest.holdToShapeReadsTheOldSwitch`, `ShapeToolTest.aHeldRoundStrokeBecomesACircle` (instrumented), `PenRulesTest.aShapeSnapUsesTheSystemsConfirmHaptic` | the snap haptic on a device |
| T2 the five | `shapes::each_of_the_five_shapes_is_recognized`, `recognizes_shapes_and_leaves_words` | `ShapeToolTests.testTheFiveBasicShapesAreRecognizedByTheCore` (recorded points), `PenPathUITests.testTheFiveHeldPenShapesBecomeTheirShapes` | `ShapeToolTest.eachOfTheFiveBecomesItsShapeWithTheCore` (instrumented, drawn and held) | |
| T3 never by accident | `a_scroll_that_pauses_never_becomes_a_shape`, `hold_to_shape_off_and_a_resting_dot_make_no_shape`, `small_strokes_and_highlighter` | `TouchInputUITests.testAScrollThatPausesNeverBecomesAShape`, `PhoneGateUITests.testAScrollThatPausesNeverBecomesAShapeOnAPhone` | `ShapeToolTest.aScrollThatPausesLeavesNoShape` |  |
| T4 snapping | `straight_lines_snap_to_fifteen_degrees` (held finger), `adjust_snaps_lines_and_grows_boxes` | `InkToolsTests.testStraightLinesSnapToFifteenDegrees` | `InkToolsTest.straightLinesSnapTo15Degrees` | |
| T5 shape tool | `shapes::every_panel_shape_has_lines` | `ShapeToolTests.testAPanelDragDrawsCornerToCornerAndAHeldFingerMakesItSquare`, `ShapeToolUITests.testARectangleFromThePanelIsDraggedCornerToCorner` | `CanvasControllerTest.theShapeToolDrawsPanelShapesAndConnectors`, `ShapeFingerTest.aHeldFingerMakesTheRectangleSquare` | Apple UI: a held finger during the drag needs two touches at once on the simulator |
| T6 styling | `shapes::filled_rectangle_area`, `dashes_split_a_line` | `ShapeToolTests.testTheLastStylingPerShapeIsRemembered` | `CanvasControllerTest.theLastStylingPerShapeIsRemembered` | kept for the session; across launches and devices (PEN-19 "Synced") needs a synced setting in the core |
| T7 same everywhere | `shapes::same_points_same_shape` | | | |
| T8 convert |  | `ShapeToolUITests.testConvertToShapesInTheLassoMenu`, `PhoneGateUITests.testConvertToShapesInTheLassoMenuOnAPhone` | `CanvasControllerTest.convertToShapeReplacesARoughRectangle` |  |
| T9 three groups | `shapes::the_panel_has_three_groups_and_every_new_shape`, `the_apps_spellings_name_the_same_shapes` | `MoreShapesTests.testThePanelHasThreeGroupsAndRingsTheEightNewShapes`, `testTheAppsKindsHaveTheCoresNames`, `testTheCoresPanelMatchesTheApps` | `MoreShapesTest.thePanelHasThreeGroupsWithEveryNewShapeAndAName` | the ring on new shapes and the hint wait for the design system approval (#308–#341) |
| T10 point by point | `a_point_shape_is_made_tap_by_tap`, `very_many_points_are_thinned_once`; `tests/m12_tools.rs` `shape_handles_and_point_shapes_are_quick` | `MoreShapesTests.testAPolylineIsMadeTapByTapAndClosesOnItsFirstPoint`, `testADoubleTapOrAnotherToolFinishesItAndOnePointMakesNothing`, `testAnotherShapeFinishesTheOneInHand`, `testAnotherPageFinishesTheShapeOnItsOwnPage`, `testVeryManyPointsAreThinnedAndSaidOnce`, `PenPathUITests.testAPolylineIsMadeTapByTapWithThePen` | `MoreShapesTest.aClosedPolylineIsMadeTapByTapAndClosesOnItsFirstPoint`, `aTapOnTheLastPointOrADoubleTapFinishesAndOnePointMakesNothing`, `switchingToolsOrShapesFinishesTheShapeAtItsLastPoint`, `anotherPageFinishesTheShapeOnItsOwnPage`, `overFiveHundredPointsAreThinnedAndSaidOnce` | Android: taps with a recorded pen on the emulators; the Done button (phones) waits for #308–#341 |
| T11 handles | `shapes::handles` (`point_shapes_have_a_handle_per_point_and_move_it`, `arc_handles_change_the_sweep_and_the_radius`, `the_pie_angle_snaps_to_five_percent_and_shows_it`, `wave_handles_set_amplitude_wavelength_and_periods`, `the_callout_tail_tip_follows_the_handle_and_turns_with_the_box`, `handle_at_finds_the_nearest`), `edit::pen` `a_dragged_handle_reshapes_in_one_undo_step`, `a_turned_or_mirrored_shape_has_no_handles` | `MoreShapesTests.testTheLabelsNextToThePen`, `testHandlesFollowAMovedShapeAndNotAScaledOne`, `testADraggedHandleReshapesInOneUndoStep`, `testAStrokeThatIsNoShapeCannotBeReshaped`, `PenPathUITests.testAHandleDraggedWithThePenReshapesTheShape` | `MoreShapesTest.aPiesAngleHandleSnapsShowsItsShareAndReshapesInOneUndoStep`, `aMovedShapeKeepsItsHandlesOnItAndAScaledOneHasNone`, `handleLabelsAndTheSegmentTick` | Android: dragging handles with the pen on the emulators |
| T12 corners | `each_corner_takes_its_own_radius_and_a_held_finger_sets_all`, `triangles_stars_and_polygons_have_corner_handles_too` | `MoreShapesTests.testADraggedHandleReshapesInOneUndoStep`, `testHandlesFollowAMovedShapeAndNotAScaledOne`, `testTheNearestHandleWinsOverTheBoxCorner` | `MoreShapesTest.aPiesAngleHandleSnapsShowsItsShareAndReshapesInOneUndoStep`, `aMovedShapeKeepsItsHandlesOnItAndAScaledOneHasNone`, `theNearestHandleWinsOverTheBoxCorner` | a held finger while dragging a corner (two touches) on a device |
| T13 wave on axes | `edit::pen` `a_wave_started_on_the_axes_sits_on_them`, `braces_callouts_and_waves_draw_what_they_say` | | | |
| T14 recognition | `recognizes_shapes_and_leaves_words` (300 drawings, ≥ 90 %), `arcs_polylines_hearts_and_trapezoids_are_recognized`, `a_zigzag_of_handwriting_is_no_polyline`, `a_trapezoid_keeps_its_top_and_lies_on_its_base`; `tests/m12_tools.rs` `recognizing_a_held_stroke_fits_in_the_frame_after_the_hold` | | | |
| T15 golden | `shapes::golden_new_shapes`, `an_arc_through_three_points` | | | |

The app tests for T9 to T12 (`MoreShapesTests`, `MoreShapesTest`, `MoreShapes.test`) run against each app's
in-memory stub of the core (`StubCanvas`, `StubCanvasGeometry`, `StubMoreShapes`), not the core itself: they check
what the app does with the core's answers. The core's own tests above check the answers; a drag on a device checks
both together.

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T1 `CanvasInput.test` `snapsToShapeOnHold`, `PageTouch.test` `aDrawingStrokeThatRestsBecomesAShapeAndAScrollNever`; T2 `Canvas.test` `recognizesLinesAndCirclesInTheStub`; T3 `PageTouch.test` `aDrawingStrokeThatRestsBecomesAShapeAndAScrollNever`; T4 `InkTools.test` `aTwentyDegreeLineSnapsToFifteen`; T5 `CanvasInput.test` `panelShapeDrags`, `InkTools.test` `aHeldFingerKeepsShapeProportionsOrGrowsFromTheCenter`; T6 `Canvas.test` `drawsAShapeWithFill`; T9 `MoreShapes.test` `thePanelHasTheCoresThreeGroupsWithEveryShape`, `theAppsSpellingsNameTheCoresShapes`, `Canvas.test` `hasThirtyTwoShapesWithOutlines`; T10 `MoreShapes.test` `aPolylineIsMadeTapByTapAndClosesOnItsFirstPoint`, `aTapOnTheFirstPointClosesAndOnTheLastFinishes`, `aDoubleTapOrATapOnTheLastPointFinishesOpen`, `switchingToolsFinishesItAndOnePointMakesNothing`, `anotherPageFinishesTheShapeOnItsOwnPage`, `veryManyPointsAreThinnedAndSaidOnce`; T11 and T12 `MoreShapes.test` `aSelectedShapeShowsItsHandlesAndADragReshapesInOneStep`, `handlesFollowAMovedShapeAndHideOnAScaledOne`, `theNearestHandleWinsOverTheBoxCorner`. The same core decides the shape (T7, T13 to T15); convert (T8) is the lasso bar on a device.

## Questions for the owner

- **PEN-33 data names.** PEN-33 lists `polygon-free` for the freeform polygon. The core already stored closed
  polygons as `polygon` (recognized triangles and polygons), so the panel's "Closed polyline" is a `polygon` with
  `closed: true`; the core also reads `polygon-free` (and the panel's own names, `wave`, `braces`). Keep `polygon`,
  or write `polygon-free`?
- **Pie labels.** The design shows "62 % · 38 %"; PEN-33 says the pie snaps to 5 %, so the label reads in 5 % steps
  ("60 % · 40 %"). Keep the snap?
- **Braces.** PEN-33 gives no handles of their own to braces; they are sized and turned with the selection box and
  mirrored into `}`. Is that enough?
- **Handles on scaled or turned shapes.** The apps place a shape's handles from its `shape` fields and its box; a
  shape that was only moved shows them. One that was scaled, turned or mirrored (its box can keep its size, so the
  apps could not tell) is marked `transformed` in its `shape` JSON by the core, which then gives it no handles: it
  keeps only the selection box. Placing the handles through the stroke's transform is a follow-up.
- **Done on tablets.** The design writes "Tap the first point to close · Done" as one hint; the apps make Done a
  text button in the hint (phones and tablets alike). It is a new control, so it waits for #308–#341 with the ring
  and the hint text on the iPad.

