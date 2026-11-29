# The pen box's three width steps

The owner chose three width steps in the pen box (2026-11-24) instead of five. Every platform shows the same three for
each pen, thin to thick, with the pen's default width in the middle, drawn as the Width picker element
(`design/elements/width-picker.json`: three dots, the chosen one marked). Any other width comes from the Width slider
(a long press, or Width in the pen box): 0.1 to 20 mm for pens, 1 to 30 mm for the highlighter, 3 to 30 mm for tape.

| Pen | Thin | Default (middle) | Thick |
|---|---|---|---|
| Ballpoint | 0.3 mm | 0.5 mm | 1.0 mm |
| Fountain | 0.5 mm | 0.7 mm | 1.4 mm |
| Pencil | 0.3 mm | 0.6 mm | 1.2 mm |
| Highlighter | 3 mm | 5 mm | 8 mm |
| Calligraphy | 1 mm | 2 mm | 4 mm |
| Soft paint | 2 mm | 4 mm | 8 mm |
| Brush | 0.8 mm | 1.5 mm | 3 mm |
| Masking tape | 5 mm | 8 mm | 12 mm |
| Watercolor | 8 mm | 14 mm | 20 mm |

The eraser keeps its own three sizes (2, 5 and 12 mm, PEN-10). The middle step is each pen's default
(`PenDefaults.defaultStyle` on Android); a pen restores its last width when picked again (pen.md, T3), which may be
none of the three, and then no step is marked.

Where it lives: Android `PenDefaults.widthOptions` (android/app/src/main/java/org/inkstead/app/ink/PenDefaults.kt).
Apple and HarmonyOS copy these numbers.

## Tests

HarmonyOS (local ArkTS tests; not part of the gate), `WidthSteps.test`: `everyPenHasTheTablesThreeSteps` (the table
above, thin to thick, every pen of the pen box in it), `eachPenStartsOnItsMiddleStep`, `theStepsAreKeptInPoints`,
`aWidthFromTheSliderMarksNoStep`, `theWidthSliderHasThePensRange` (0.1 to 20, 1 to 30 and 3 to 30 mm, every step
inside), `theEraserKeepsItsOwnThreeSizes` (2, 5 and 12 mm across). The Width picker's dots and the slider are a screen,
on a device.
