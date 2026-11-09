# Elements the apps draw today

The answer to "Which elements do the apps draw today?" on the map "Design system complete for 1.0". Measured on `main` on 9 November 2026. The full list, one row per element, is in [apps-today-elements.md](apps-today-elements.md). [inventory.py](inventory.py) rebuilds it:

```sh
python3 -I design/inventory/inventory.py . /tmp/inventory.json
```

## How it was measured

- An **element** here is a view whose name ends in an element word (Button, Row, Chip, Bar, Panel, Tile, Sheet, Toggle and so on): a SwiftUI `struct …: View`, a Compose `@Composable fun`, or an ArkUI `@Component struct` or `@Builder`. Screens and helpers with other names are left out, so the counts are a floor.
- For each element the script reads the tokens of its **parts** from the source: fill (`fill`, `background`, `backgroundColor`, `containerColor`), edge (`stroke`, `border`, `borderColor`) and foreground (`foregroundStyle`, `color`, `fontColor`, `fillColor`), with any opacity.
- Contrast uses the WCAG formula of `tools/tokens/test_contrast.py`, against `surface` and `surface-raised`, in the light and dark themes.
- Source text can't tell which background a piece of text finally sits on, so text contrast inside an element isn't judged here. Fills, edges and translucent tokens can be judged, and those are the findings below.
- "Design system (by name)" is a guess from the name, such as a `…Row` matching `ListRow`. It still needs a look.

## In numbers

| | iPad and iPhone | Android | HarmonyOS |
|---|---|---|---|
| Element-like views | 203 | 443 | 372 |
| Of which interactive | 122 | 287 | 302 |
| Name matches a design system component | 118 | 267 | 239 |
| Interactive, with no design system match | 45 | 84 | 98 |
| Interactive, with a contrast finding | 62 | 78 | 99 |
| Uses of `outline` / `outline-strong` | 263 / 32 | 328 / 36 | 384 / 45 |

**Many copies of one component.** The design system has one `ListRow`, yet the apps have 24 (iPad and iPhone), 67 (Android) and 74 (HarmonyOS) separate row views. The same holds for buttons (6, 31, 48), chips and tags (15, 31, 20) and sheets (37, 69, 25). Each screen made its own copy while coding.

## Native controls in use

| Control | iPad and iPhone | Android | HarmonyOS |
|---|---|---|---|
| Switch | `Toggle` 125, tint `accent` only | `Switch` 51, 45 with `SwitchDefaults.colors` | `Toggle` 54, `selectedColor` 50, knob color never set |
| Buttons | `.plain` 342, `.borderless` 29, `.bordered` 28, `.borderedProminent` 11, `.inkProminent` 29, `.inkBar` 25, `StudyActionStyle` 7 | `TextButton` 250, `IconButton` 147, `OutlinedButton` 63, `Button` 61 | `Button` 615 |
| Segmented / tabs | `Picker(.segmented)` 29 | `SegmentedButton` 23 | `Tabs` 8 |
| Text input | `TextField` 89, `SecureField` 8, `TextEditor` 3 | `OutlinedTextField` 70, `BasicTextField` 10 | `TextInput` 53, `Search` 36, `TextArea` 5 |
| Menus | `Menu` 144, `contextMenu` 25 | `DropdownMenu` 63 | `Menu` 177, `bindMenu` 42, `bindContextMenu` 16 |
| Checkbox / radio | (as `Toggle`) | `Checkbox` 24, `RadioButton` 13 | `Checkbox` 22, `Radio` 11 |
| Slider / stepper | `Slider` 8, `Stepper` 7 | `Slider` 16 | `Slider` 8 |
| Progress | `ProgressView` 70 | circular 36, linear 12 | `Progress` 67, `LoadingProgress` 29 |
| Sheets, dialogs | `sheet` 76, `alert` 54, `confirmationDialog` 20, `popover` 17, `fullScreenCover` 12 | `AlertDialog` 67, `ModalBottomSheet` 1, `Snackbar` 122 | `bindSheet` 44, `bindPopup` 7, `AlertDialog` 3 |

Apart from the native ones, the shared styles in the iPad and iPhone code are `InkProminentButtonStyle`, `InkBarButtonStyle`, `InkMutedStyle`, `StudyActionStyle`, `ScopeLabelStyle` and `TipConfirmationStyle`. Every other element is drawn inline in its own screen. A `.plain` button means the screen draws the button itself.

## Contrast findings

| Finding | What it is | Light | Dark | Elements (iPad and iPhone / Android / HarmonyOS) |
|---|---|---|---|---|
| Decorative edge on a control | An interactive element whose only edge is `outline`. The design system keeps `outline` for dividers and cards, and asks `outline-strong` for control edges | 1.31 | 1.30 | 36 / 49 / 57 |
| Selected state carried by a fill alone | An interactive element that shows its selected state with `accent-container` and has no strong edge | 1.15–1.23 | 1.41 | 26 / 33 / 64 |
| Translucent tokens | Tokens with opacity: `outline` at 0.7 as an edge, `accent-container` at 0.3 to 0.6 as a fill, `on-surface-muted` at 0.5 as text | from 1.04 | from 1.04 | 24 / 18 / 0 |
| Native switch, off | iOS `Toggle` off track (system fill) | 1.27 | 1.56 | all 125 switches |
| Native switch, on | White knob on `accent` (iOS `Toggle`, HarmonyOS `Toggle`) | 6.44 | 1.96 | 125 / 0 / 54 |
| Raw prominent button | `.borderedProminent` outside `InkProminentButtonStyle`: white label on `accent` | 6.44 | 1.96 | 11 / 0 / 0 |

The minimum is 3:1 for edges, fills that carry a state, and knobs, and 4.5:1 for text. The Android switches follow the Switch spec (off track `surface-sunken` with an `outline-strong` border and knob, on knob `on-accent`). They have no switch finding.

## What this means for "The full element list, its groups and build order"

- The apps hold about 1,000 element-like views across the three platforms, where the design system has about 27 components. Most of the difference is copies of the same few components (row, button, chip, sheet, menu), not new elements.
- 45, 84 and 98 interactive elements have no design system counterpart by name. These are the candidates to become new elements or to disappear. The most used are the quick action card, panels (pages, outline, search, contents, graph, tasks), page strips and tiles, title bars and tool bars, day headers and hand cards.
- Three contrast faults account for almost every finding, and none of them comes from the tokens themselves: control edges drawn with `outline`, selected states shown by `accent-container` alone, and opacity on tokens.
