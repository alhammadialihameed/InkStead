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
  device or platform shows the same texture, and a PDF export keeps it as a vector pattern.
- **T4 Hover shows the tilted width.** Where the pen reports hover and tilt, the hover preview shows the width the
  tilt will give.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): use the Pencil's tilt (altitude) and, on Pencil Pro, barrel roll only
  to change how the mark looks (T2), never to switch tools.
- **Android** (developer.android.com *Stylus input*): read `AXIS_TILT` and `AXIS_ORIENTATION` from the
  `MotionEvent`; pens without tilt report 0 and draw the upright line.
- **HarmonyOS**: tilt comes with the stylus touch events where the pen reports it; a device check (no emulator).

## Owner's feedback (#251)

- **#175 Tool icons on iPhone are wrong** (open): the iPhone tool fan shows a line glyph for the pencil instead of
  the drawn pencil of the design. See [pen.md](pen.md) T8.

No pencil-specific feedback beyond that.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 width and opacity | `pressure_changes_width_per_pen`, `light_is_above_default_and_firm_below` | | | |
| T2 tilt | `tilted_pencil_is_wider` | | | Apple and Android: a synthetic tilted stroke is drawn wider than an upright one (renderer test on the dry layer) |
| T3 same grain | `same_outline_on_every_platform`, `same_points_give_the_same_outline`, `ink::grain` (`the_grain_seed_comes_from_the_stroke_id`, `the_grain_sits_on_the_paper`, `shaders_can_check_themselves_against_these_values`); PDF export: `the_pdf_grain_is_the_cores_grain`, `the_pdf_grain_follows_the_outline`, `pencil_strokes_carry_their_grain_into_the_pdf` | `PencilGrainTests` | `PencilGrainTest` | the iPad and Android renderers draw the grain on the wet and dry pencil, after the Phase 1 Pencil test (HarmonyOS: `PencilGrain` in the canvas) |
| T4 hover width | | | | with pen.md T6 |
