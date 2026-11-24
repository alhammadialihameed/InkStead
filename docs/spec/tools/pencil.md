# Pencil

Feature specs: PEN-07 (pens), PEN-03 (pressure and tilt), PEN-08 (width and color).
Designs: `e2-write`, `e2-phone-write`, the pen tray per platform, `f12-fan-phone`.

Everything in [pen.md](pen.md) holds for the pencil (latency, palms, pen gestures, hover, hold to shape, undo). This
file adds what is the pencil's own.

## Behaviour

- **T1 It looks like graphite.** Width 70–110 % with pressure; opacity 30–100 % with pressure; a grain texture.
- **T2 Tilting shades.** With the pen tilted (altitude under 30°) the line widens up to 4×, so the side of the tip
  shades as a real pencil does. Pens without tilt draw the upright line.
- **T3 The same grain on every device.** The grain is seeded with the stroke's id, so a page synced to another
  device or platform shows the same texture, and a PDF export keeps it as a vector pattern. The grain shows while
  the line is written, not only once the pen lifts: the app makes the stroke's id at pen-down, draws the wet line
  through that id's grain, and the commit gives the stroke the same id, so nothing changes when the pen lifts.
  Mirror images show the same grain mirrored while written and their own grain once kept.
- **T4 Hover shows the tilted width.** Where the pen reports hover and tilt, the hover preview shows the width the
  tilt will give.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): use the Pencil's tilt (altitude) and, on Pencil Pro, barrel roll only
  to change how the mark looks (T2), never to switch tools.
- **Android** (developer.android.com *Stylus input*): read `AXIS_TILT` and `AXIS_ORIENTATION` from the
  `MotionEvent`; pens without tilt report 0 and draw the upright line.
- **HarmonyOS**: tilt comes with the stylus touch events where the pen reports it; a device check (no emulator).

## Owner's feedback (#251)

- **#175 Tool icons on iPhone are wrong** (closed by #307): the iPhone tool fan of `f12-fan-phone` shows the
  pencil's glyph in a round button. See [pen.md](pen.md) T8.

No pencil-specific feedback beyond that.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 width and opacity | `pressure_changes_width_per_pen`, `light_is_above_default_and_firm_below` | | | |
| T2 tilt | `tilted_pencil_is_wider` | `PencilToolTests.testATiltedPencilIsDrawnWiderThanAnUprightOne`, `testTheTiltFactorFollowsTheCore` | `InkImageTest.aTiltedPencilIsDrawnWiderThanAnUprightOne`, `PencilTiltTest.theTiltWidensThePencilAsTheCoreDoes`, `aTiltedPencilStrokeIsWiderThanAnUprightOne` | a tilted Pencil and Android pen on a device |
| T3 same grain | `same_outline_on_every_platform`, `same_points_give_the_same_outline`, `ink::grain` (`the_grain_seed_comes_from_the_stroke_id`, `the_grain_sits_on_the_paper`, `shaders_can_check_themselves_against_these_values`); PDF export: `the_pdf_grain_is_the_cores_grain`, `the_pdf_grain_follows_the_outline`, `pencil_strokes_carry_their_grain_into_the_pdf`; wet: `a_stroke_keeps_the_id_the_app_gave_it_at_pen_down`, `new_stroke_id_is_a_stroke_id` | `PencilGrainTests` (wet: `testAWetBlockHoldsEachCellsGrainTopToBottom`, `testTheWetPencilGetsItsGrainAsItReachesNewPaper`, `testTheCommittedStrokeKeepsThePenDownId`) | `PencilGrainTest`, `WetPencilGrainTest`, `PencilGrainShaderTest` (wet: `theWetPencilShowsEachCellsGrainAcrossBlocks`, `theWetPencilDrawsItsOutlineOncePerFrame`) | the wet grain on HarmonyOS; the look under the Pencil and the frame time while writing a full page in pencil, on a device |
| T4 hover width | | `PencilToolTests.testTheHoverCircleShowsTheTiltedWidth` | `PencilTiltTest.theHoverTipShowsTheTiltedWidth` | hovering with tilt needs a Pencil or pen on a device |

HarmonyOS (local ArkTS tests; not part of the gate): T2 the core widens a tilted pencil (`tilted_pencil_is_wider`); HarmonyOS hands it the tilt, `InkEditor.test` `turnsTiltIntoAltitudeAndAzimuth`; T3 `InkTools.test` `thePencilGrainMatchesTheCoresReferenceValues`, `thePencilGrainImageHoldsTheCoresCells`. T1 width and opacity (core) and T4 hover need a device.
