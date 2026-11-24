# Watercolor

Feature specs: PEN-34 (watercolor brush, M12), PEN-28 (the other brushes), PEN-03 (pressure and tilt), PEN-09 (the pen
box), PEN-01 (latency).
Designs: M12 in flow 12, `f12-m12` and `f12-m12-phone`: "Watercolor: the brush" (the pen's panel) and "Watercolor
on the page".

Everything in [pen.md](pen.md) holds for the watercolor brush (latency, palms, pen gestures, hold to shape, undo).
This file adds what is the brush's own. The core's model is `ink::watercolor`.

## Behaviour

- **T1 In the pen box.** "Watercolor" sits with the other brushes (calligraphy, SoftPaint, brush) in the pen box and
  in More tools; on a phone it is in the tool fan's More list. Its pen's panel holds Width (default 14 mm on the
  design), the colors, Wetness (Dry · Medium · Wet, default Medium) and Paper texture (on).
- **T2 See-through, builds up between strokes, never within one.** The paint is drawn in layers the core describes
  (`ink::watercolor::paint`): a soft bleed into the paper, the body filled once, a darker rim along the edge, pools of
  pigment inside, and the paper texture over all of it. Where two strokes cross the paint is darker; where one stroke
  crosses itself it is not.
- **T3 Pressure and tilt.** Pressure makes the paint wetter: wider, and more so the wetter the brush. Tilting the pen
  under 40° lays the brush on its side, up to twice as wide.
- **T4 Wetness.** Wetter paint is paler, runs further into the paper and dries with a darker rim; Dry is a crisp,
  stronger tint.
- **T5 The same on every platform.** The core gives every app the same layers, pools and paper tile (64 × 64 cells
  of 0.75 pt, made by the core, so nothing outside is shipped). An app's render of a stroke differs from the core's
  reference render (`ink::watercolor::reference_rgba`) in under 2 % of its pixels.
- **T6 Writing stays fast.** While the pen is down the wet stroke is the plain see-through outline (the body), so
  the wet ink path is the same as every pen's and keeps PEN-01's budget; the full paint appears at pen-up.
- **T7 E-ink and dark pages.** In e-ink mode a stroke is a flat tint (no rim, pools, bleed or texture). On a dark page
  the paint is lightened 45 % towards white, so it stays visible.
- **T8 Export.** The PDF has the body, the rim (as strokes clipped to the outline), the pools (discs) and the paper (as
  cells that darken the paint), all as vectors every reader shows; a PDF has no blur, so the bleed is a faint halo.
  The SVG preview next to each page is the flat tint.
- **T9 Kept in the preset.** Wetness and texture are part of the stroke (`brush.wetness`, `brush.texture`) and of a
  pen box preset (PEN-09), so they sync.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): pressure and tilt change only how the mark looks (T3), never the tool;
  the brush follows the person's double tap and squeeze settings like every pen. HIG *Color*: the paint keeps its
  color in Display P3 where the stroke has one. HIG *Dark Mode*: content stays legible on dark backgrounds (T7).
- **Android** (developer.android.com *Stylus input*; *Advanced stylus features*): pressure from `AXIS_PRESSURE`,
  tilt from `AXIS_TILT`; front-buffered low-latency rendering draws the wet outline only (T6). Material 3 *Sliders*
  and *Segmented buttons* for Width and Wetness in the panel; *Switch* for Paper texture.
- **HarmonyOS** (HDS *平板*, stylus): the pen gives timely visual feedback with low latency (T6) and its tool panel
  opens from one icon; HDS *通用应用 UX 体验标准*: the panel's controls 48 × 48 vp recommended, 40 × 40 vp at least.

## Owner's feedback (#251)

No watercolor item: the brush is new in M12.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 pen box and panel | `display` toolbar tools include `watercolor`; `ink::modifier` (the held finger draws a straight line, as with every pen) | `WatercolorTests.testTheBrushIsInThePenBoxAndMoreTools` | `WatercolorTest.theBrushHasItsPlaceInTheApp`, `theWetnessStepsAndTheBlurRadius` | the panel's Wetness and Paper texture controls wait for the design system approval (#308–#341) |
| T2 layers, build up | `ink::watercolor` `the_reference_render_shows_the_layers`, `two_strokes_build_up_where_they_cross_one_never_on_itself` | `WatercolorTests.testTheRimIsDarkerThanTheMiddleAndTheBleedShowsOutside`, `testPoolsDarkenOnlyInsideAndThePaperChangesTheAlpha`, `testTheBlurSpreadsEvenlyAndKeepsThePaint` | `WatercolorTest.theTextureMaskKeepsTheFactorAndTheLayerScalesItBack` | an image diff of two crossing strokes on the iPad and iPhone simulators and the Android emulators |
| T3 pressure and tilt | `ink::geometry` (watercolor radius), `pressure_changes_width_per_pen` | | | a tilted Pencil and Android pen on a device |
| T4 wetness | `wetter_paint_is_paler_runs_further_and_has_a_darker_rim` | `WatercolorTests.testWetnessAndTextureAreThePensAndGoToTheCore`, `testTheRimIsDarkerThanTheMiddleAndTheBleedShowsOutside` | `WatercolorTest.wetterPaintIsPalerRunsFurtherAndHasADarkerRim` |  |
| T5 same everywhere | `the_same_stroke_has_the_same_pools_everywhere`, `the_tile_repeats_without_a_seam_and_has_fixed_values`, `image_diff_counts_differing_pixels` | `WatercolorTests.testTheTileRepeatsFromThePageCorner`, `testTheRenderIsWithinTwoPercentOfTheCoresReference` (runs on the simulator) | `WatercolorTest.theTileIsTheCoresSeamlessTile`, `theSameStrokeHasTheSamePoolsInsideItsOutline`; instrumented `WatercolorRenderTest.aMediumStrokeOnPaperMatchesTheCore`, `dryAndWetStrokesWithoutPaperMatchTheCore` (run on the emulator) | the < 2 % image diff of each app's render against `watercolor_reference` on the simulators, emulators and a HarmonyOS device |
| T6 latency | `tests/wet_ink.rs` (watercolor in `styles()`), `tests/m12_tools.rs` `a_watercolor_strokes_paint_is_made_within_the_frame_after_pen_up` | | | frame times while painting on a device |
| T7 e-ink, dark pages | `e_ink_and_dark_pages` | `WatercolorTests.testEInkIsAFlatTintAndADarkPageLightensThePaint` (the core when linked) | `WatercolorTest.eInkIsAFlatTintAndADarkPageLightensThePaint` | |
| T8 export | `pdf::notebook` `a_watercolor_stroke_has_its_rim_pools_and_paper_in_the_pdf` | | | |
| T9 preset | `ink::watercolor` `wetness`/`texture_on` read the stroke's brush; the FFI `PenStyle` carries both | `WatercolorTests.testWetnessAndTextureAreThePensAndGoToTheCore` | `WatercolorTest.strokesCarryWetnessAndTextureAndTheStubPaintsThem` | the apps keep wetness and texture per device: their pen box presets hold tool, color and width only (a follow-up) | |

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T1 `Watercolor.test` `watercolorIsABrushOfFourteenMillimetres`; T2 `theTextureScalesEachPixelsAlphaByThePaperUnderIt`; T4 `wetterPaintIsPalerRunsFurtherAndHasADarkerRim`; T5 `thePaperTileHasTheCoresReferenceValuesAndRepeats`, `theSameStrokeHasTheSamePoolsInsideIt`, `theRenderersBlurAndSizeFollowTheReference`; T7 `eInkIsAFlatTintAndADarkPageLightensThePaint`; T9 `aStrokeCarriesItsWetnessAndTextureToThePaint`. Pressure and tilt (T3), latency (T6) and the < 2 % image diff (T5) need a device; export (T8) is the core's.

## Questions for the owner

- **SVG.** PEN-34 says the texture is a pattern in SVG and PDF exports. The PDF has it; the SVG written next to each
  page (a preview, not an export the person picks) has the flat tint. Add the pattern there too?
- **Haptics on HarmonyOS.** The HarmonyOS app has no vibration permission today, so no haptic anywhere (also not
  for circle to lasso or a pie's steps). HDS asks for timely feedback; add the permission?
- **Wetness steps.** The design shows Dry · Medium · Wet with "Very wet" at the scale's end; the core stores any
  value from 0 to 1 and the panel offers three steps (0, 0.5, 1). Keep three steps?
