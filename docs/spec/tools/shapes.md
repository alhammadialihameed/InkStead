# Shapes

Feature specs: PEN-18 (shape recognition, hold to shape), PEN-19 (shape tools), PEN-33 (more shapes, M12),
PEN-31 (held finger keeps proportions).
Designs: `e2-shapes` (tablets); the shape panel in More tools on phones (`e2-moretools`, `e2-phone-more`).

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

## Owner's feedback (#251)

No row of its own in #251. The shape item is in #179 (the touch input spec, open), which asks that the five basic
shapes are recognized reliably on every platform and that a scroll never becomes one; for shapes it closes when T2
and T3 hold on iPad, iPhone and Android with the tests below.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 hold to shape | `a_drawing_stroke_that_rests_becomes_a_shape_after_the_hold_time`, `shapes::adjust_snaps_lines_and_grows_boxes` | `InkToolsTests.testADrawingStrokeThatRestsBecomesAShapeAndAScrollNever`, `testHoldToShapeKeepsAnOldSwitchedOffSetting`, `ShapeToolTests.testAHeldRoundStrokeBecomesACircle` | `CanvasControllerTest.holdToSnapTurnsAStrokeIntoAShape`, `CanvasHelpersTest.holdToShapeReadsTheOldSwitch`, `ShapeToolTest.aHeldRoundStrokeBecomesACircle` (instrumented), `PenRulesTest.aShapeSnapUsesTheSystemsConfirmHaptic` | Apple UI: a held round stroke needs a recorded pen path on the simulator (XCUITest drags in straight lines); the snap haptic on a device |
| T2 the five | `shapes::each_of_the_five_shapes_is_recognized`, `recognizes_shapes_and_leaves_words` | `ShapeToolTests.testTheFiveBasicShapesAreRecognizedByTheCore` (recorded points) | `ShapeToolTest.eachOfTheFiveBecomesItsShapeWithTheCore` (instrumented, drawn and held) | Apple UI: drawing the five needs a recorded pen path on the simulator |
| T3 never by accident | `a_scroll_that_pauses_never_becomes_a_shape`, `hold_to_shape_off_and_a_resting_dot_make_no_shape`, `small_strokes_and_highlighter` | `TouchInputUITests.testAScrollThatPausesNeverBecomesAShape` | `ShapeToolTest.aScrollThatPausesLeavesNoShape` | |
| T4 snapping | `straight_lines_snap_to_fifteen_degrees` (held finger), `adjust_snaps_lines_and_grows_boxes` | `InkToolsTests.testStraightLinesSnapToFifteenDegrees` | `InkToolsTest.straightLinesSnapTo15Degrees` | |
| T5 shape tool | `shapes::every_panel_shape_has_lines` | `ShapeToolTests.testAPanelDragDrawsCornerToCornerAndAHeldFingerMakesItSquare`, `ShapeToolUITests.testARectangleFromThePanelIsDraggedCornerToCorner` | `CanvasControllerTest.theShapeToolDrawsPanelShapesAndConnectors`, `ShapeFingerTest.aHeldFingerMakesTheRectangleSquare` | Apple UI: a held finger during the drag needs two touches at once on the simulator |
| T6 styling | `shapes::filled_rectangle_area`, `dashes_split_a_line` | `ShapeToolTests.testTheLastStylingPerShapeIsRemembered` | `CanvasControllerTest.theLastStylingPerShapeIsRemembered` | kept for the session; across launches and devices (PEN-19 "Synced") needs a synced setting in the core |
| T7 same everywhere | `shapes::same_points_same_shape` | | | |
| T8 convert | | `ShapeToolUITests.testConvertToShapesInTheLassoMenu` | `CanvasControllerTest.convertToShapeReplacesARoughRectangle` | |

HarmonyOS: nothing for shapes in Phase 2; the same core decides the shape (T7), and the screens need a device.
