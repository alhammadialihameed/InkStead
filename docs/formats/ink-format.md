# Ink format (`.inkj`), version 1

Every handwritten page is one `.inkj` file: plain UTF-8 JSON that any program can read. This document describes version 1 exactly as `inkstead-core` reads and writes it (`core/crates/inkstead-core/src/ink/`), including how a stroke's shape is computed from its points and the SVG preview written next to each page. The folder around the page files is described in [library-format.md](library-format.md).

## Where page files live

A notebook is a folder `Name.ink/`. Each page is `Name.ink/<page-id>.inkj`, with its preview `Name.ink/<page-id>.svg` next to it, where the page id is `p-` followed by a ULID, for example `p-01JBX4Q8RW3KZ5V7N2M4C6T8E0.inkj`. The page order is not in the page files; it is in `book.json` (see [library-format.md](library-format.md#bookjson)).

## Example

```json
{
  "format": "inkj",
  "version": 1,
  "generator": "Inkstead 0.1.0",
  "page": {
    "id": "p-01JBX4Q8RW3KZ5V7N2M4C6T8E0",
    "width": 595.28,
    "height": 841.89,
    "unit": "pt"
  },
  "strokes": [
    {
      "id": "s-01JBX4R2D9F0A7Q1W5Y3H8K6M2",
      "layer": "l-main",
      "z": "a0",
      "tool": "fountain",
      "brush": {
        "formula": 1,
        "smoothing": 30,
        "taper": true
      },
      "color": "#1A1A1AFF",
      "width": 1.98,
      "lineStyle": "solid",
      "created": 1761390000123,
      "author": "d-01JBX4P0000000000000000000",
      "layout": ["x", "y", "p", "alt", "azi", "t"],
      "encoding": "delta",
      "pts": [12050, 30400, 412, 5200, 13500, 0, 35, 12, 20, 0, -10, 4, 41, 15, 18, -5, -8, 4],
      "bbox": [120.5, 304.0, 121.26, 304.27],
      "group": "g-1"
    }
  ],
  "objects": []
}
```

The stroke has three points. Decoded:

| Point | x (pt) | y (pt) | pressure | altitude | azimuth | t (ms) |
|---|---|---|---|---|---|---|
| 1 | 120.50 | 304.00 | 0.412 | 52.00° | 135.00° | 0 |
| 2 | 120.85 | 304.12 | 0.432 | 52.00° | 134.90° | 4 |
| 3 | 121.26 | 304.27 | 0.450 | 51.95° | 134.82° | 8 |

`group` is not a field this version knows. It is kept as it is (see [Unknown fields](#unknown-fields)). This exact file is the test fixture `core/crates/inkstead-core/tests/fixtures/example.inkj`, and reading and rewriting it gives the same bytes.

## Top level

| Field | Type | Required | Meaning |
|---|---|---|---|
| `format` | string | yes | Always `"inkj"`. Any other value: the file is refused. |
| `version` | integer | yes | Format version, `1`. A file with a higher version is refused by this core (the apps open it read-only with "Created with a newer version of Inkstead"). |
| `generator` | string | no | The program that wrote the file. The core writes `"Inkstead <core version>"` with no platform name, so iPad, Android and HarmonyOS write identical bytes. When missing, it reads as `""`. |
| `page` | object | yes | See [Page](#page). |
| `strokes` | array | no | See [Strokes](#strokes). Missing means none. |
| `objects` | array | no | Text boxes, images, stickers and other objects. See [Objects](#objects). Missing means none. |

## Page

| Field | Type | Required | Meaning |
|---|---|---|---|
| `id` | string | yes | The page id, the same as the file name without `.inkj`. |
| `width` | number or null | yes | Paper width in pt. `null` for a page that is infinite in that direction. |
| `height` | number or null | yes | Paper height in pt. `null` for a page that is infinite in that direction. |
| `unit` | string | no | Always `"pt"` (1/72 inch). Missing reads as `"pt"`; any other value is refused. |

Sizes the core creates, in pt (portrait; landscape swaps them): A4 595.28 × 841.89, A5 419.53 × 595.28, Letter 612 × 792.

## Strokes

A stroke is a committed line of ink (after pen-up). Nothing is stored while the pen is still down.

| Field | Type | Required | Meaning |
|---|---|---|---|
| `id` | string | no | Stroke id, unique across devices: `s-` followed by a ULID (time plus randomness). When missing, the reader assigns a new id. |
| `layer` | string | no | Layer id, defined in `book.json`. Missing reads as `"l-main"`. |
| `z` | string | no | Order within the layer, a fractional index key (see [Order keys](#order-keys)). Missing or invalid: the reader assigns a key after the highest one seen earlier in the file. |
| `tool` | string | yes | Pen type: `ballpoint`, `fountain`, `pencil`, `highlighter`, and since M4 `calligraphy`, `softpaint`, `brush`, `tape`. Other values are kept and written back unchanged. |
| `brush` | object | no | Pen parameters, see below. Missing reads as `{ "formula": 1, "smoothing": 0, "taper": false }`. |
| `color` | string | yes | sRGB color `#RRGGBBAA`. Readers also accept `#RRGGBB` (alpha `FF`) and lowercase hex; writers always write eight uppercase hex digits. |
| `colorP3` | array of 4 numbers | no | Display P3 color `[r, g, b, a]`, each 0 to 1, for wide-gamut colors. `color` is the sRGB fallback. Written only when set. |
| `opacity` | number | no | Stroke opacity 0 to 1, on top of the color's alpha. Missing means 1. Written only when set. |
| `width` | number | yes | Base width in pt. |
| `lineStyle` | string | no | `solid`, `dashed` or `dotted`; other values are kept. Missing reads as `"solid"`. |
| `created` | integer | no | Creation time, Unix milliseconds. Missing reads as `0`. |
| `author` | string | no | Id of the device (`d-...`) or person that made the stroke. Missing reads as `""`. |
| `transform` | array of 6 numbers | no | Affine transform `[a, b, c, d, e, f]` applied to the points after a lasso move, scale or rotate: `x' = a·x + c·y + e`, `y' = b·x + d·y + f`, with `e` and `f` in pt. Written only when set. |
| `layout` | array of strings | yes | The channel of each value in `pts`, see [Points](#points). |
| `encoding` | string | no | `"delta"` or `"absolute"`. Missing reads as `"delta"`. Any other value is refused. |
| `pts` | array of integers | yes | The points, flattened. |
| `bbox` | array of 4 numbers | no | `[minX, minY, maxX, maxY]` in pt: the box around the sampled points after `transform`, rounded to 0.01 pt. It does not include the stroke width. It is only a lookup aid: readers ignore it and writers recompute it. Written for every stroke that has points. |
| `from` | string | no | Set on the pieces a precise eraser leaves of a stroke: the id of the stroke they were cut from (PEN-10). Pieces keep the original's `layer`, `z`, style, `created`, `author` and `transform`. |

`brush`:

| Field | Type | Required | Meaning |
|---|---|---|---|
| `formula` | integer | no | Version of the pen geometry formula the stroke was drawn with, so a later improvement never changes old strokes. Missing reads as `1` (legacy). |
| `smoothing` | integer | no | Smoothing strength, 0 to 100. Missing reads as `0`. |
| `taper` | boolean | no | Tapered start and end. Missing reads as `false`. |

Unknown `brush` fields are kept. The calligraphy pen adds `nibAngle` (degrees, missing reads as 30) and `ratio` (thick to thin, at least 1, missing reads as 6).

New strokes made by the core get `formula` 2, the pen's default `smoothing` (ballpoint 25, fountain 30, pencil 15, highlighter 40) and `taper` true for the fountain pen. Strokes saved by earlier builds keep `formula` 1 (or omit `formula`, which reads as `1`) and continue to render with formula 1 unchanged. Older clients that predate formula 2 still read `formula` 2 strokes without error, preserve `formula` 2 on re-save, and fall back to formula 1 rendering; rolling back a client or core release keeps all strokes readable.

### Points

Each point is a set of integer channels. `layout` names the channels in the order they appear in `pts`, and `pts` holds the values of point 1, then point 2, and so on, so `pts` has `layout.length × number of points` values.

| Channel | Unit | Range | Unknown |
|---|---|---|---|
| `x` | 1/100 pt from the left edge of the page | any integer | always present |
| `y` | 1/100 pt from the top edge of the page (y grows downward) | any integer | always present |
| `p` | pressure, normalized: 0 = barely touching, 1000 = the pen's maximum | 0 to 1000 | `-1` |
| `alt` | altitude in 1/100 degree: 0 = pen flat on the glass, 9000 = upright | 0 to 9000 | `-1` |
| `azi` | azimuth in 1/100 degree, the direction the pen leans, clockwise from the page's +x axis as seen on screen | 0 to 35999 | `-1` |
| `t` | milliseconds since the stroke's first point | 0 and up | `0` when the channel is missing |
| `roll` | barrel roll in 1/100 degree (Apple Pencil Pro) | 0 to 35999 | `-1` |

Tilt is stored as altitude: a pen tilted 30° away from upright has an altitude of 60° (`alt` 6000). Pressure `-1` means the pen reported no pressure and the stored shape does not depend on it; a core that simulates pressure from speed still writes `-1`. Values are integers so that a stroke has exactly the same numbers on every device; the platform rounds to the nearest unit before handing points to the core.

Encodings:

- `delta`: the first point holds absolute values; every following point holds, per channel, the difference from the previous point. Unknown values take part like any other number: going from `412` to unknown is `-413`.
- `absolute`: every point holds absolute values.

Readers:

- `layout` must contain `x` and `y`; otherwise the file is refused.
- Channels in `layout` that this version does not know are skipped. They are not written back (see [Limits of version 1 in M0](#limits-of-version-1-in-m0)).
- Channels missing from `layout` read as their unknown value.
- `pts.length` must be a multiple of `layout.length`; otherwise the file is refused.

Writers (the core) always write `"encoding": "delta"` and the layout `["x", "y", "p", "alt", "azi", "t"]`, with `"roll"` appended when any point of that stroke has a known roll.

### Order keys

`z` is a fractional index: a string that sorts with plain byte comparison, so a stroke can be placed between two others without renumbering anything. The keys use the base-62 digits `0-9A-Za-z`; the first key is `a0`, keys appended after it are `a1`, `a2`, ..., and the key between `a0` and `a1` is `a0V`. This is the scheme of David Greenspan's "Implementing Fractional Indexing", the same as the `fractional-indexing` JavaScript package. Strokes are drawn from the lowest key up within their layer; layers are drawn in the order given in `book.json`. Two strokes with the same key (written on two devices at the same moment) are ordered by `id`.

## Stroke fields added in M4

These fields are optional and sit next to the M1 fields. A core that does not know them keeps them (see [Unknown fields](#unknown-fields)), so `version` stays 1.

| Field | Type | Meaning |
|---|---|---|
| `shape` | object | A drawn or recognized shape (PEN-18, PEN-19), see below. The stroke's points hold the shape's centerline, so an older reader still draws a line where the shape is; a newer reader computes the outline from `shape`. |
| `fill` | string | Fill of a closed shape, `#RRGGBBAA`. |
| `heads` | string | Arrowheads: `none`, `start`, `end` or `both`, optionally followed by `:closed` (the default), `:open` or `:circle`, for example `end:open`. |
| `pattern` | string | Tape pattern: `solid`, `stripes`, `dots`, `checks`, `washi`. Only on `tape` strokes. |
| `mirrorOf` | string | Id of the stroke this one mirrors (PEN-29). |
| `group` | string | Group id `g-<ULID>`, shared by strokes and objects grouped together. |
| `anchor` | object | `{ "object": "o-...", "cell": "r1:c1" }`: the stroke started in a table cell and moves with the table. Its points stay in page coordinates. |

`shape`, all values in pt and degrees:

| `type` | Fields |
|---|---|
| `line`, `arrow`, `doubleArrow` | `points: [[x1, y1], [x2, y2]]` |
| `curvedArrow` | `points: [start, control, end]`, a quadratic curve |
| `curve` | `points`: the curve passes through every point (Catmull-Rom); `closed` |
| `polyline` | `points`: straight segments from point to point (M12, PEN-33) |
| `polygon` | `points`, `closed` (the shape panel's "Closed polyline" is a `polygon` with `closed: true`) |
| `arc` | `cx`, `cy`, `r`, `start`, `sweep` (positive angles turn from +x towards +y, down the page) |
| `pie` | `cx`, `cy`, `r`, `start`, `sweep`: a closed sector (M12) |
| `sine` | `points: [start, end]` (the wave's axis), `amp` (positive: the first crest left of the direction of travel), `periods` (M12) |
| `circle`, `ellipse` | `cx`, `cy`, `rx`, `ry`, `rot` |
| every other shape of the shape panel | `x`, `y`, `w`, `h`, `rot`, `flip`; `r` (corner radius) for `roundedRectangle` and `callout`; `n` and `inner` for `star`; `inset` (how far in each top corner is, as a share of the width; default 0.2) for `trapezoid`; `tail: [tx, ty]` for `callout`, the tail's tip in fractions of the box (`[0, 0]` its top left corner, so the tail turns and scales with it). `brace` is a curly brace `{` spanning the box's height, `}` when `flip` is true. |

Shapes with corners (`rectangle`, `roundedRectangle`, `square`, `triangle`, `rightTriangle`, `diamond`,
`parallelogram`, `trapezoid`, `pentagon`, `hexagon`, `octagon`, `star`, `polygon`) may carry `radii`: one radius in pt
per corner, in the order of the shape's corners (a rectangle's are top left, top right, bottom right, bottom left).
A `roundedRectangle` with `radii` uses them instead of `r`.

A shape type this core does not know is drawn from its points.

## Fields added in M5

| Field | Type | Meaning |
|---|---|---|
| `audio` | object | `{ "rec": "r_<ULID>", "at": 754120 }`: the stroke was drawn while recording `rec` of this notebook (AUD-01). `at` is the time of the first point in ms within the recording, pauses left out; point times stay relative to the stroke start. |
| `source` | object | On a text box taken from a transcript (AUD-11, "Insert as text box"): `{ "rec": "r_<ULID>", "fromMs": 754120, "toMs": 761800 }`, the recording and the stretch the text was said in. Written by the apps; readers that do not know it keep it. |

Text boxes, shapes and other objects added while recording get the same field. Strokes and objects without it are written exactly as before. Moving, scaling or recoloring keeps it; the pieces of a precise erase and "Convert to shape" keep the original's. In the page document a stroke's `audio` is part of its `extra` value and an object's is its own key. Recordings are described in [audio-format.md](audio-format.md).

## Objects

`objects` holds text boxes, tables, images, stickers, links, link cards, frames, connectors and checkboxes (PAG-12 to PAG-21), since M5 formulas and graphs (AUD-18, AUD-19), and since M10 fills (PEN-32). Every object has these base fields:

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `text`, `table`, `image`, `sticker`, `link`, `linkcard`, `frame`, `connector`, `checkbox`, `math`, `graph`, `fill`. Another type (from a newer version) is shown as a gray box, kept unchanged, and can only be moved. |
| `id` | string | `o-<ULID>`. A reader adds an id to an object that has none. |
| `layer` | string | Layer id. Missing reads as `l-main`. |
| `z` | string | Order key, shared with the strokes of the layer. |
| `x`, `y`, `w`, `h` | numbers | The box in pt before rotation. `h` `null` means the height follows the content. |
| `rot` | number | Rotation in degrees, clockwise, around the center of the box. |
| `locked` | boolean | Cannot be selected or changed until unlocked. |
| `group` | string | Group id, as on strokes. |
| `link` | string | Where a tap goes, written like the inside of a wikilink: `#page=p-...` (a page of this notebook), `Biology#page=p-...`, `Biology` (a notebook), `Cells#Mitosis` (a note and heading), `Paper.pdf#page=12` (a document page, from 1) or a web address. |

Fields per type:

- `text`: `md`, the text as a Markdown subset (inline formatting, headings, lists, tasks), and `style` `{ font, size, color, bg, border, align, dir }`.
- `table`: `cols` (`[{ id, w }]`), `rows` (`[{ id, h, header }]`), `cells` keyed `row:col` with `{ md, bg }`, and `style` `{ borders, dir }`. In a table with `dir` `rtl` the first column is on the right. No merged cells.
- `image`: `src`, an asset of the notebook (`assets/<hash>.<ext>`), and optionally `flipH` and `flipV` (mirror the shown picture horizontally or vertically around the box centre; `flip`, which a mirror transform toggles, also mirrors horizontally, so `flip` and `flipH` together cancel out) and `crop`, `[x, y, w, h]` as fractions of the upright image (0 to 1): the part of the image that is shown, stretched to the object's box.
- `sticker`: `src`, an asset: an `.inkj` fragment, an `.svg` or a `.png`.
- `link`: `text` and `link`. `linkcard`: `link` and the text shown on the card.
- `frame` (whiteboards): `title`. Exported and presented as a page of its own.
- `connector`: `from` and `to`, each `{ "object": "<id>", "anchor": "<name>" }` (anchors `top`, `right`, `bottom`, `left`, `topLeft`, `topRight`, `bottomRight`, `bottomLeft`, `center`; the object may also be a shape stroke) or `{ "point": [x, y] }`; `route` (`straight`, `elbow`, `curved`), `radius`, `heads`, `waypoints`, `label` and `style` `{ color, width }`. The route is computed from the ends whenever either end moves.
- `checkbox`: `checked`, `size`.
- `math` (M5): `latex`, the formula, and `fromStrokes`, the ids of the handwritten strokes it was read from (they stay on the page). New formulas are 160 by 40 pt. The page SVG and the PDF export show the formula as one line of text (`3/4 + 2⁵`); the apps render the LaTeX.
- `fill` (M10): a fill within lines (PEN-32). `color` (`#RRGGBB` or `#RRGGBBAA`), `opacity` (0 to 1, 0.6 when missing), `paths` (closed rings, each a flat `[x0, y0, x1, y1, ...]` list in pt, page coordinates as drawn; outer rings run clockwise on screen, holes the other way, filled with the nonzero rule) and `bbox` (`[x0, y0, x1, y1]` of `paths`). `x`, `y`, `w`, `h` start equal to `bbox`; moving, scaling or rotating the object changes them and `rot`, and the paths are drawn mapped from `bbox` to that box. A fill is drawn under every highlight and stroke of its layer. The page SVG and the PDF export contain it as one path. Example: `{ "type": "fill", "id": "o-01J…", "layer": "l-main", "z": "Zz", "color": "#F2B8A8", "opacity": 0.6, "paths": [[120, 80, 260, 80, 260, 160, 120, 160]], "bbox": [120, 80, 260, 160], "x": 120, "y": 80, "w": 140, "h": 80 }`.
- `graph` (M5): `view` `{ xmin, xmax, ymin, ymax, grid, equal }` (`ymin` and `ymax` are a number or `"auto"`; `equal` is equal x and y scale, off when missing), `series` `[{ expr, color, style, tmin, tmax }]` and `params` `{ name: { value, min, max } }`. `expr` is `y = f(x)` (or just `f(x)`), `x = c`, `(x(t), y(t))` with optional `tmin` and `tmax`, or points (`(1, 2), (3, 5)`, or one `x y` pair per line); typed or LaTeX. `style` is `solid`, `dashed` or `dotted`. Every other letter in a series is a parameter with a slider in `params`. New graphs are 440 by 360 pt, x from -10 to 10, y automatic, grid on. The core samples the series (see `core/crates/inkstead-core/src/math/graph.rs`) and the page SVG and PDF export contain the graph as paths.

Assets are files in the notebook folder, `Name.ink/assets/<first 16 hex digits of the SHA-256>.<ext>`: the same bytes are stored once, however many objects use them. A missing asset (still on its way from another device) is drawn as a gray box.

In the page's CRDT document each object is a nested map with one key per field, so a move on one device and a recolor on another both survive. `md` is a `Y.Text` (per-character merge); table `cells` is a map of nested maps whose `md` is a `Y.Text`; `rows` and `cols` are maps keyed by id with an `order` key. An M1 core stored each object as one plain value: such an object still reads, and is converted to the nested form in the transaction of its first edit. An M1 core that meets nested objects keeps them in the CRDT but leaves them out of the `.inkj` it writes, until a newer core saves the page again.

## Whiteboard pages

A whiteboard page has `"width": null` and `"height": null` and the size `whiteboard` in `book.json`. Content stays within ±500,000 pt of the origin, because the apps use 32-bit floats for points.

## Fragments

The clipboard (type `org.inkstead.inkj`) and ink stickers use a fragment: a complete `.inkj` file whose `page` is the box of the selection, with its top left corner as the origin. Pasting gives every stroke and object a new id and keeps the links between them (groups, anchors, connector ends, mirror pairs).

## Handwriting blocks

A handwriting block in a Markdown note is a standalone page `_ink/<note>-<6 characters>.inkj` next to the note, with the drawing as `_ink/<note>-<6 characters>.svg`, which the note embeds: `![[_ink/Cells-k3x9qa.svg]]`. The `.inkj` is a normal page file. Its top level may carry `background` (`blank`, `lined`, `dotted`, `grid`). The `.svg` is rewritten every time the page is saved.

## Unknown fields

Readers ignore fields they don't know and writers keep them. This applies to the top level, `page`, each stroke, each stroke's `brush` and each object. New optional fields do not change `version`; only a change that older readers would misread does.

## How the core writes a file

The output is deterministic, so the same content gives the same bytes on every platform:

1. Two-space indentation. Arrays that contain only numbers, strings, booleans or `null` stay on one line, with `", "` between values. Empty arrays and objects are `[]` and `{}`. The file ends with a newline.
2. Known fields come in the order of the tables above; optional fields that are not set are left out (`colorP3`, `opacity`, `transform`, `bbox` when a stroke has no points).
3. Unknown fields come after the known fields of the same object, sorted by name. An object in `objects` has all its fields sorted by name.
4. Strokes are sorted by `z`, then `id`. Objects are sorted by their `z` field (missing counts as `""`), then `id`.
5. Numbers are written in the shortest form that reads back to the same value (`1.98`, `304.0`). Integers stay integers.
6. The file is written atomically: to `.<name>.inkstead-tmp` in the same folder, synced to disk, then renamed over the old file. When the content has not changed, the file is not touched.

## The page in the CRDT

The `.inkj` file is the readable mirror. The source of truth is a Yrs document with id `page:<page-id>`, stored in the CRDT log (see [library-format.md](library-format.md#crdt-log)). Its root types:

| Root | Type | Content |
|---|---|---|
| `meta` | map | `schema` (integer, 1), `width`, `height` (number or null), `extra` and `pageExtra` (unknown top-level and `page` fields, when there are any) |
| `strokes` | map | stroke id → nested map, see below |
| `objects` | map | object id → the object as one value |

Each stroke is a nested map:

| Key | Value |
|---|---|
| `d` | the points, a binary block (below). Never changes after the stroke is added. |
| `style` | one value with `tool`, `brush`, `color`, `colorP3`, `opacity`, `width`, `lineStyle`, using the same names and values as the file. A recolor or width change replaces it. |
| `layer` | layer id |
| `z` | order key |
| `created`, `author` | as in the file |
| `xf` | the transform, 6 numbers, when set |
| `extra` | unknown stroke fields, when there are any |

Keeping `xf`, `style`, `layer` and `z` as separate keys means that a move on one device and a recolor on another both survive the merge. Adding a stroke is one transaction that sets one key of `strokes`; erasing a whole stroke deletes that key.

The binary point block `d`:

```text
byte 0   version, 1
byte 1   channel mask: bit 0 x, bit 1 y, bit 2 p, bit 3 alt, bit 4 azi, bit 5 t, bit 6 roll
varint   number of points (unsigned LEB128)
then     for each point, for each channel in the mask from the lowest bit up:
         the difference from the previous point's value in that channel
         (the first point is relative to 0), zigzag-encoded, as unsigned LEB128
```

The core writes mask `0x3F`, or `0x7F` when any point has a known roll. Channels missing from the mask read as their unknown value; `x` and `y` must be present.

## Stroke geometry (formulas 1 and 2)

The core turns the stored points into a filled outline; the apps and the SVG preview fill that polygon with the nonzero winding rule. Only the stored integers and the style go in, so a stroke looks the same everywhere. Implemented in `core/crates/inkstead-core/src/ink/geometry.rs`:

1. Consecutive points at the same `x`, `y` are merged (the later pressure and angles win).
2. Pressure: a three-point median removes spikes. When no point of the stroke has a pressure, it is simulated from speed `v` (pt per ms, smoothed): `0.62 − 0.24 · min(v / 0.8, 1)`.
3. Positions are smoothed with a causal exponential filter, `s = s + α_eff (p − s)` where the base factor is `α = 1 − 0.8 · min(smoothing, 100) / 100`:
   - **Formula 1 (`brush.formula <= 1`, legacy default when missing):** `α_eff = α`.
   - **Formula 2 (`brush.formula >= 2`, current default for new strokes):** for step length `d = |p − s|` (pt) and maximum lag `L_max = min(0.50, 0.25 · max(width, 0.01))` (pt), `α_eff = 1 − (1 − α) / (1 + (1 − α) · d / L_max)`. Small and moderate steps damp jitter across smoothing settings while fast tight turns stay bounded within `L_max` of the recorded samples.

   The last raw point is appended, so the line ends at the pen tip. Points closer than 0.05 pt to the previous one are dropped.
4. Radius per point, as a factor of half the base `width` (`p` is pressure 0 to 1):

   | Pen | Factor |
   |---|---|
   | `ballpoint` (and unknown pens) | `0.85 + 0.3 p` |
   | `fountain` | `(0.4 + 1.2 p) · (1 − 0.15 · min(v / 0.8, 1))`, times `1 − 0.3 · lean · abs(cos(direction − azimuth))` when altitude and azimuth are known (`lean = clamp((90° − altitude) / 60°, 0, 1)`), times the taper `0.3 + 0.7 · smoothstep` over the first `min(0.3 L, 3 width)` and last `min(0.2 L, 2 width)` of the length `L` when `taper` is set |
   | `pencil` | `0.7 + 0.4 p`, times `1 + 3 (30° − altitude) / 30°` below 30° altitude |
   | `highlighter` | `1` |

   The radius is at least 0.05 pt.
5. Each side is offset by the radius along the normal. Bends under 0.3 rad get one mitered point per side; sharper turns get a round join on the outer side. A point on the inner side that would move against the direction of travel (a turn tighter than the radius) is skipped, so a small loop is filled rather than folded into a hole. Ends get round caps; the highlighter gets flat ends. A single point is a circle (a square for the highlighter). Arcs use steps that keep the chord within 0.02 pt.
6. The outline is built from the untransformed points and then mapped through `transform`, so a lasso scale scales the line width too.

Opacity when drawing: the color's alpha, times `opacity` (1 when missing), times the pen's own opacity: highlighter 0.35, pencil 0.9, others 1. Within a layer, fill objects (M10) are drawn first, then highlights, then the other strokes and objects by `z` and `id`. A highlight is one polygon, so it does not darken where it crosses itself.

A later formula gets a new `brush.formula` number; strokes keep the formula they were drawn with.

## SVG preview

Next to every page the core writes `<page-id>.svg` when the page is saved (and when a page is created, duplicated or its template changes). It is a plain SVG 1.1 file:

- `width` and `height` in pt and `viewBox="0 0 <width> <height>"`, so one unit is one pt.
- A `<rect>` with the paper color (`#FFFFFF`), then the template pattern in `#BCD0E2` (see [library-format.md](library-format.md#templates)).
- One `<path>` per stroke in draw order, with `data-id` set to the stroke id, `fill` the stroke's `#RRGGBB`, `fill-opacity` when the effective opacity is below 1, and `style="mix-blend-mode:multiply"` for highlights. The path is the outline above, with coordinates rounded to 0.01 pt.

The preview is for thumbnails and for reading a notebook without Inkstead. Readers never parse it; it is rewritten from the page.

## Limits of version 1 in M1

- Channels in `layout` that this version does not know are dropped when the core rewrites the file.
- A stroke in the CRDT that this core cannot decode (written by a newer version) stays in the CRDT but is left out of the file.
- External-change detection (PEN-16 step 4) and the JSON Schema `ink-format.schema.json` are not done yet.
- Stroke ids are a full ULID (`s-` and 26 characters), not the 12 characters mentioned in the PEN-16 summary.
- Pencil grain is drawn by the apps; it is not part of the outline.
