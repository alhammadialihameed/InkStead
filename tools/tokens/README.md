# Token generator

`generate.py` reads `design/tokens/*.json` and writes the token code for each app:

| Platform | File |
|---|---|
| iPadOS and iOS | `apple/InkDesign/Sources/InkDesign/Tokens.swift` (the app gets it through `Design/InkDesignExports.swift`) |
| Android | `android/inkdesign/src/main/kotlin/org/inkstead/app/design/Tokens.kt`, in the design system's library (same package, so the app's imports stay) |
| HarmonyOS | `harmony/inkdesign/src/main/ets/Tokens.ets`, in the design system's library; the app's `harmony/entry/src/main/ets/design/Tokens.ets` forwards every name |

The generated files are committed. Never edit them by hand; change the JSON and run the generator.

Python 3.9 or newer, standard library only.

```sh
python3 tools/tokens/generate.py          # write the files
python3 tools/tokens/generate.py --check  # exit 1 if a file is missing or out of date
python3 -m unittest discover -s tools/tokens
```

`--check` is what CI runs (`.github/workflows/tokens.yml`). Exit codes: 0 up to date, 1 out of date, 2 invalid tokens.

## What it checks

- Every `color.<theme>.json` has the same keys in the same order, and every theme is listed in `THEMES` at the top of `generate.py`. Adding a theme means adding a file and a line there.
- Colors are `#rrggbb`, `#rrggbbaa` or `rgba(r, g, b, a)`. Dimensions are `px`, durations `ms`.
- Kotlin that builds the theme colors by hand (`InkTokens.Colors(…)`, such as Increase contrast's `withMoreContrast()` in InkDesign) passes every color token by name. A new token that one leaves out stops the generator with the file, the line and the missing name, before the Android app stops compiling (answer-ink did, #916).

## What it generates

Colors per theme, the pen palette (`ink.json`), spacing, radius, sizes, type sizes, line heights and weights, and motion durations, easing curves, springs, the popover scale and the named animations of `design/motion.md` (`motion.animation`: a duration, an easing and an optional exit easing, or a spring; `crossfade` and `reduced-fade` must stay tweens because reduced motion uses them; `motion.token` adds the Lumen tokens with their Reduce Motion and e-ink fallbacks). Colors and sizes may differ per platform through `$extensions` `org.inkstead.platform` (`apple`, `android`, `harmony`), such as Android's Material 3 surface. Shadows and font families are not generated yet; they are CSS strings in the JSON and each platform needs its own form.

Names are camelCase versions of the JSON keys (`surface-raised` becomes `surfaceRaised`, `hc-light` becomes `hcLight`). Spacing keys are numbers on the 4pt grid, so they get an `s` prefix (`space.4` is `s4`, 16pt). Easings and springs get `ease` and `spring` prefixes because `in` is a keyword.

Units: points in Swift, `dp` and `sp` in Kotlin, `vp` in ArkTS with `fp` for font sizes and line heights. Durations are seconds in Swift (`TimeInterval`) and milliseconds in Kotlin and ArkTS.
