# Ruler (straight strokes)

Feature specs: PEN-21 (ruler, set square and protractor).
Designs: `e2-ruler`, `e2-ruler-angle` (tablets); on phones the ruler is in More tools (`e2-phone-more`).

## Behaviour

- **T1 Strokes along the edge are straight.** With the ruler shown, a stroke that starts within 4 mm of an edge
  becomes a perfectly straight line along that edge, from where the pen went down to where it lifted; its length shows
  next to the pen while drawing.
- **T2 Away from the ruler nothing changes.** Strokes further than 4 mm from every edge are drawn as written.
- **T3 Every long edge works**, on the ruler and the set square, also after moving and rotating the tool.
- **T4 Fingers move it, the pen draws.** One finger moves the ruler, two fingers rotate it about its middle; a palm
  resting on it does not move it; the pen never moves it.
- **T5 Angles snap.** 0°, 15°, 30°, 45°, 60° and 90° with a haptic tap; the angle shows to 0.1°; tapping it lets the
  person type an exact angle (37.5° can be entered and drawn).
- **T6 Paper scale.** 1:1 at paper scale (cm/mm, inches for en-US); a 10.0 cm line along the ruler measures 10.0 cm
  in a PDF export (within 0.2 mm). Eastern Arabic digits are an option in Arabic.
- **T7 It stays reachable.** Dragged past the screen edge, at least 2 cm stays visible; × on the tool or the toolbar
  button closes it; its place per notebook comes back on reopen.

## Platform guidelines

- **Apple**: PencilKit's own ruler is the reference people know on iPad: the pen draws along the edge, fingers move
  and turn it. HIG *Playing haptics*: a short impact on each angle step, the same every time and optional (T5); the trackpad's
  Alignment pattern is Apple's own example for a drawing app. HIG *Gestures*: one and two finger drags
  mean move and rotate, as in every iPad app.
- **Android** (Material 3 *Gestures*): drag and two-finger rotate in real time; the angle snap uses
  `SEGMENT_TICK` (API 34) or `CLOCK_TICK`, kept subtle; the ruler's angle label and close button meet the 48 dp target.
- **HarmonyOS** (HDS *Touchscreen gestures*): two-finger rotate is a standard gesture; the close button keeps the
  ruler from being reachable only by a gesture; targets 48 vp recommended, 40 vp minimum.

## Owner's feedback (#251)

- **#168 Ruler on, strokes not straight** (closed, fixed in #226). Its acceptance criteria are T1 (core test with
  sample points), T3 (moving or rotating changes the direction), T2 (strokes away are unaffected) and "the same on
  iPad, Android and HarmonyOS". Phase 0 saw it fixed with a finger on the simulator. Evidence for Phase 2: the tests
  below green on iPad, iPhone and Android, plus a screen recording of a ruled line on the iPad simulator next to
  `e2-ruler`. The owner's Pencil check stays under Before release.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 straight along the edge | `measure::strokes_follow_the_ruler` | `RulerTests.testCoreStrokesFollowEveryLongEdge`, `testStubStrokesFollowEveryLongEdge`; `RulerUITests.testAStrokeAlongTheEdgeIsARuledLine` | `CanvasControllerTest.rulerAndMirrorGoIntoTheCommit`; `RulerToolTest.aPenStrokeAlongTheEdgeIsStoredAsALine` (instrumented) | |
| T2 away unaffected | | `RulerTests.testStubStrokeTenMillimetresAwayKeepsItsPoints`, `testCoreStrokeTenMillimetresAwayKeepsItsPoints` | `CanvasControllerTest.aStrokeTenMillimetresFromTheRulerKeepsItsPoints` | |
| T3 every edge, after rotating | `measure::the_line_turns_with_the_ruler` | `RulerTests.testTurningKeepsTheMiddleInPlace` | `CanvasControllerTest.aStrokeAlongTheRulerAt30DegreesFollows30` | |
| T4 fingers move, palm doesn't | | `RulerUITests.testOneFingerMovesTheRuler`, `RulerTests.testAPalmDoesNotMoveTheRuler` | `RulerToolTest.oneFingerMovesTheRuler`, `aPalmOnTheRulerDoesNotMoveIt` (instrumented) | Apple UI: a palm-sized contact (XCUITest can't make one; a device check) |
| T5 angle snap, typed angle | | `RulerTests.testTurningSnapsTo15DegreeSteps`, `testATypedAngleIsKept` | `CanvasControllerTest.turningTheRulerSnapsTo15DegreeSteps`, `aTypedAngleIsKept`; `RulerRulesTest.aTypedAngleReadsCommasDegreesAndEasternDigits` | Apple and Android: the field to type the angle (a new control, waits for the owner) |
| T6 paper scale | `pdf::notebook` `a_ten_cm_ruler_line_is_ten_cm_in_the_pdf`, `edit::pen` `ruler_lines_measure_exactly` | `RulerTests.testTheLengthReadsInCentimetresInchesAndEasternDigits` | `CanvasHelpersTest.rulerMeasuresInCentimetresAndEasternDigits`, `theRulerMeasuresInInchesInTheUs`; HarmonyOS `InkTools.test.ets` `theRulerMeasuresInInchesInTheUs` |  |
| T7 reachable | | `RulerTests.testTheRulerKeepsTwoCentimetresOnScreen` | `RulerRulesTest.theRulerKeepsTwoCentimetresOnEachSide`, `aRulerOffScreenAfterAZoomMayComeBack`; `CanvasControllerTest.draggedPastTheScreenTheRulerKeepsTwoCentimetres` | |

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T1 `CanvasInput.test` `rulerPreviewAndMirror`; T2 `CanvasInput.test` `aStrokeTenMillimetresFromTheRulerKeepsItsPoints`; T3 `CanvasInput.test` `aStrokeAlongTheRulerAt30DegreesFollows30`, `everyLongEdgeOfTheSetSquareWorks`; T5 `Canvas.test` `snapsRulerAngles`; T6 `Canvas.test` `measuresALineInCentimeters`, `InkTools.test` `theRulerMeasuresInInchesInTheUs`. Moving it with fingers (T4) and keeping it reachable (T7) need a device.
