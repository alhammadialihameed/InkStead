# Elements

The finished elements of the design system: one file per element. This folder is the truth about an element
(decided in "Where the truth lives: artifact or repository", #239). The design system artifact is made from it.

- `<id>.json`: the element's data. Its parts, its element tokens, its states, the check table, variants, Arabic,
  large text, motion, screen reader and each platform.
- `pages/`: the element pages, generated. Never edit them by hand.
- Drawings live in `tools/elements/draw/<id>.py`. They are code, colored only by the element tokens, so a drawing
  can't show a color the tokens don't have.

```sh
python3 tools/elements/build.py           # write pages/
python3 tools/elements/build.py --check   # exit 1 if a page is out of date
python3 -m unittest discover -s tools/tokens -p "test_*.py"   # contrast of every part, state and theme
```

The list of elements, their groups and the build order are in `design/inventory/elements-1-0.md` on the branch
`wayfinder/elements-1-0` (#234).

## The rules

From "Contrast rules for each part and state" (#237) and "Our own element or the platform's control?" (#236):

| Kind of part | Light, dark, paper | High contrast and e-ink |
|---|---|---|
| `text`: text and icons that carry meaning | 4.5:1 | 7:1 |
| `part`: edges, tracks, knobs, selection marks | 3:1 | 4.5:1 |
| `disabled`: text and parts of a disabled element | 3:1 | 4.5:1 |
| `focus`: the focus ring | 3:1 | 4.5:1 |
| `decoration`: carries nothing | none | none |

- **States.** Six kinds: `rest`, `hover`, `pressed`, `selected`, `disabled`, `focused`. Every interactive element
  has at least rest, disabled and focused. An element that can't be focused or disabled sets
  `"not_interactive": true`.
- **Selected.** Always shown by a selection mark that reaches 3:1: a check, a bar, an edge or a raised thumb.
  A colored fill alone never shows selection; it may stay, with the kind `decoration`.
  In the apps the usual mark is the `accent-container` fill with a 1.5 pt `accent` edge (on Apple InkDesign's
  `.inkSelected`; `accent-container` alone is 1.15 to 1.57:1 against the surfaces). `tools/design/check_selected_edge.py`
  fails on a selected fill drawn without its edge.
- **Edges.** `outline` (1.31:1 light, 1.45:1 dark) is decoration only: dividers, and the edges of containers and
  pictures (a bar, a panel, a page thumbnail's frame inside a cell that has its own edge). The edge of anything a
  person taps or types into (a button, chip, swatch, tile, field, an unselected card) is `outline-strong` (3:1 on
  every surface) or the element's own edge token. `tools/design/check_outline_edges.py` fails on an edge in
  `outline` in the editor and InkDesign unless the line says `// outline-ok:` and why.
- **No opacity on tokens.** Disabled uses `on-surface-disabled`. Hover and pressed are the platform's own feedback
  (state layer, highlight, press effect). Drawings may imitate that feedback, but no element token carries opacity.
- **Focus.** A 2 pt ring with a 2 pt gap in `focus-ring`.
- **Surfaces.** `surfaces` lists where the element may sit. A check `against: "surfaces"` is measured against
  each of them. An element may not be placed on a surface it doesn't list.
- **Platform.** `step` is how far down the ladder each platform has to go: `native`, `uikit` (iOS only),
  `own-style`, `own-control`, or `none` when no platform has such a control. Each platform keeps its own shape;
  only colors are shared. Drawings take `platform` (`apple`, `android`, `harmony`) and draw that shape.

## The file

| Key | What it holds |
|---|---|
| `id` | File name without `.json`. Element tokens start with `<id>-`. |
| `name`, `group`, `order` | Name as in the element list, group number 1 to 10, order inside the group. |
| `purpose` | What it is for and when to use something else. |
| `surfaces` | Shared surface tokens it may sit on. |
| `parts` | Part name → what it is. Every check names one of these parts. |
| `tokens` | Element token → the shared token in `design/tokens` it points to. |
| `states` | `key`, `label`, `kind`. `main_state` names the state shown in the theme, Arabic and platform rows. |
| `checks` | `state`, `part`, `token`, `against` (a token or `surfaces`), `kind`. |
| `variants` | `name`, `use`. A drawing may list `VARIANT_STATES` to show them. |
| `rtl`, `large_text`, `motion` | What happens in Arabic, at the largest text size, and in motion, reduced motion and e-ink. |
| `reader` | What VoiceOver, TalkBack and the HarmonyOS screen reader say. |
| `platforms` | Per platform: `step`, `control`, `colors`, `behaviour`. |
| `icons`, `sources` | Icons from `design/icons`; the canvas boards, catalog page and guidelines it is built from. |

## The design system artifact

The design system artifact is a view of this folder and `design/tokens`, made again and republished after every
change (#239): the "Inkstead design system" artifact on the owner's account (artifact id `FrTKkriLUNDQHBCsn91vVb`)

```sh
python3 tools/elements/design_system.py --out DIR --stamp "$(git rev-parse HEAD)" --index published.json
```

It writes `DIR/project/` in the Design System format: `tokens.json`, the brand book `README.md`, one
`components/<Name>/` per element (guidelines and a preview drawn by `tools/elements/draw`) and the cover. `--index`
takes the published `project/design-system.json`, so its keys are kept; leave it out only for a new artifact.
Publish every file under `project/` to the url above, `project/design-system.json` last. Edits made on the artifact's
page are overwritten by the next publish: change the repository instead.

## Finished

An element counts as finished when:

- its page is here;
- the test passes;
- the owner has approved how it looks and behaves;
- if a platform uses step `own-style` or `own-control`, it has been checked on a device with the screen reader,
  a keyboard and Reduce Motion (#236).
