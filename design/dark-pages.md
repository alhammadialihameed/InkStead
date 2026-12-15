# Pages in the dark theme

The dark theme changes the app around the page. The page itself is a separate choice, under
Settings › Appearance › Pages in dark theme:

- **Keep light** (default). Pages stay white and ink is shown exactly as it was written.
- **Dark**. Pages turn dark gray (`page-tinted`) and ink is adjusted for display.

The words say what happens to the page (Ali, 2026-11-27, A8-3); "Paper" and "Tinted" are only the stored values.

**Notebooks (Apple, train 5).** Notebook pages, whiteboards and handwriting inside Markdown stay white in the dark
theme with either choice, and their ink is shown exactly as written. The editor tinted only the page in front while
the pages around it, drawn from the core's page pictures, stayed white, and the ink was not adjusted. Until the ink
rules below live in the core and every page picture follows them, one light rendering is used for every page. Dark
still applies to PDF and ePub.

The setting (`ui.theme.darkPages`: `paper` or `tinted`) is stored once per device and applies to every
document: notebooks, handwriting inside Markdown, PDF and ePub, study cards and scans. It has no effect in
the light and paper themes.

Everything below is display only. Stored strokes keep their real colors, and export, print and share
always use those.

## Tokens

| Token | Dark | Use |
|---|---|---|
| `page-tinted` | `#25292a` | Page color with Tinted. 1.23:1 against `surface`, so it always gets the edge below. |
| `template-line-tinted` | `#434a4e` | Ruled lines, dots and grids on a tinted page. 1.63:1 on the page, the same weight as `template-line` on white (1.58:1). |
| `page-edge-tinted` | `#ffffff14` | 1px inset hairline around a tinted page. |
| `ink-display-cap` | `#ececec` | The lightest color a dark neutral ink is shown at. |

High contrast dark has its own values for the same keys. The light themes carry the keys too, so code can
read them in every theme, but they are never used there.

## Ink on a tinted page

L is HSL lightness and C is chroma (max minus min channel, from 0 to 1).

1. **Neutral ink** (C below 0.10) flips its lightness onto the page: shown as
   `mix(ink-display-cap, page-tinted, L)`. Black becomes `#ececec`, gray stays a mid gray.
2. **White ink** would vanish under rule 1. It is shown as `#f4f6f6` with a 1px outline in `page-tinted`
   darkened by 40%.
3. **Colored ink** keeps its hue. Its lightness is raised until it reaches 5:1 against `page-tinted`.
   Colors that already reach 5:1 are left alone.
4. **Highlighters** (`hl-*`, and any fill with L of 0.72 or more) are dimmed:
   `mix(fill, page-tinted, 0.62)`. A translucent highlighter keeps its color and its alpha is multiplied
   by 0.62.
5. **Typed text on a dimmed highlight** is shown in `ink-display-cap`, so it keeps at least 4.5:1.
   Handwriting on a highlight follows rules 1 to 3; it lands between 3.6:1 and 4.5:1, which is fine for
   strokes.
6. **Images, scans, photos and covers** are never changed.
7. **PDF** pages use Dark PDF, which is on by default with Tinted. PDF highlights follow rule 4.

## Contrast

Measured as WCAG 2 ratios.

| Stored ink | Shown on tinted | On tinted page | On white page |
|---|---|---|---|
| ink-black `#1a1a1a` | `#d8d8d8` | 10.31 | 17.40 |
| ink-gray `#6b6b6b` | `#989a9b` | 5.20 | 5.33 |
| ink-blue `#1f5fbf` | `#6599e6` | 5.07 | 6.09 |
| ink-light-blue `#3fa7e0` | unchanged | 5.47 | 2.69 |
| ink-red `#d62828` | `#e67777` | 5.09 | 5.01 |
| ink-pink `#e0559b` | `#e570ab` | 5.06 | 3.53 |
| ink-green `#2a9d4b` | `#2fae53` | 5.11 | 3.49 |
| ink-olive `#7a8b2e` | `#8da135` | 5.09 | 3.78 |
| ink-orange `#f07f1a` | unchanged | 5.43 | 2.71 |
| ink-brown `#8a5a2b` | `#c88a4d` | 5.04 | 5.87 |
| ink-purple `#7b3fb8` | `#ad86d5` | 5.00 | 6.47 |

| Highlighter | Shown on tinted | Shown black ink on it |
|---|---|---|
| hl-yellow `#ffe14d` | `#786f37` | 3.57 |
| hl-green `#9be67a` | `#527148` | 3.86 |
| hl-pink `#ff9ccb` | `#785567` | 4.47 |
| hl-blue `#8ccbff` | `#4c677b` | 4.17 |

The dark UI itself uses `color.dark.json` unchanged: text on surface 15.21, muted text on raised surface
7.37, accent on surface 9.20, text on accent 8.13, toast text 11.99.
