# Lumen kit

Node modules that return markup strings for Claude Design artboards (`.dc.html`). You write a small
generator per Area in `$P/gen/<role>/`. It requires the kit, builds the body markup, calls
`artboard()` and writes the result with `write()`. Everything here has been rendered with
`render/play.js`, with no console errors. The working reference is `gen/foundation/kitproof.js`,
which builds `project/ipad/_KitProof.dc.html`.

```
P=/tmp/claude-1000/-home-aliha-Dev-InkStead/5316d28f-4c28-49a3-b7e3-3cd852c9ae40/scratchpad/proto/lumen
const KIT = P + '/kit';   // require(KIT + '/page') etc.
```

## Example generator (17 lines)

```js
'use strict';
const KIT = __dirname + '/../../kit';
const { artboard, write } = require(KIT + '/page');
const S = require(KIT + '/shell'), Th = require(KIT + '/tiles'), K = require(KIT + '/ink'), C = require(KIT + '/content');
const { icon } = require(KIT + '/icons');
const body = `${S.statusBar('iphone')}
${S.iphoneNavBar({ large: true, over: C.now.date, title: 'Today', trailing: [{ icon: 'search', label: 'Search', href: S.href('iphone', 'Search') }, { icon: 'more', label: 'More', onClick: 'openMenu' }] })}
<div style="position:absolute;left:16px;right:16px;top:170px">${S.list([S.listRow({ icon: 'notebook', title: 'Lecture 14', sub: 'Physics 201', chevron: true, href: S.href('iphone', 'Notebook') }), S.listRow({ title: 'AI summaries', sub: 'Labelled AI', toggle: 'aiOn', onToggle: 'flipAi' })])}
<div class="page paper-lined card-shadow" style="position:relative;height:220px;margin-top:16px;border-radius:20px;--gap:30px">
  <div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(370, 220, 'ink')}${S.inkSelBar('ink', 'bar')}</div>
  ${S.inkBar({ v: 'bar', tools: ['fountain', 'highlighter', 'lasso'], colors: ['a', 'r', 'b'], hls: ['y', 'gr', 'p'], widths: false, size: 40, style: 'position:absolute;left:50%;bottom:8px;transform:translateX(-50%)' })}</div></div>
<sc-if value="{{ menuOn }}" hint-placeholder-val="{{ false }}">${S.sheet({ device: 'iphone', title: 'Options', trailing: { label: 'Done', bold: true, onClick: 'close' }, onDismiss: 'close', body: S.list([S.listRow({ title: 'Select' })], { style: 'margin:8px 16px' }) })}</sc-if>
${S.iphoneTabBar({ active: 'today' })}${S.homeIndicator()}`;
const html = artboard({ title: 'Lumen · iPhone · Today', w: 402, h: 874, ink: true, state: { aiOn: false, menuOn: false }, body,
  logic: `vals() { return { ink: this.inkVals('strip'), bar: this.inkBar('strip'), aiOn: this.state.aiOn, flipAi: this.toggle('aiOn'),
    menuOn: this.state.menuOn, openMenu: this.on({ menuOn: true }), close: this.on({ menuOn: false }) }; }` });
write(__dirname + '/../../project/iphone/Today.dc.html', html);
```

## Ground rules the kit relies on

- **Handlers are hole names.** Any option called `onClick`, `onToggle`, `onDismiss`, `on` (a class
  hole), `check` or `disabled` takes the *name* of a value your `vals()` returns, for example
  `onClick: 'openNew'`. `href` takes a canvas-root path, built with `S.href(device, Area)`, which
  throws on an unknown Area.
- **Holes are dotted lookups only.** Compute every class string, style string, boolean and label in
  `vals()`. Whole style strings work as holes (`style="{{ ink.selStyle }}"` is verified). Class
  strings may interpolate (`class="gbtn {{ bar.t_lasso }}"`).
- **SVG `d` from state** must be written `sc-camel-d="{{ x.d }}"`. A plain `d="{{ }}"` logs a
  parse error in the browser. The runtime maps `sc-camel-d` to `d`.
- **Lists of items:** `<sc-for list="{{ items }}" as="it" hint-placeholder-count="3">…{{ it.title }}…</sc-for>`.
  **Branches:** `<sc-if value="{{ open }}" hint-placeholder-val="{{ false }}">…</sc-if>`.
- **Replaying an animation:** an element animates when it mounts. Put it inside
  `<sc-if value="{{ run }}">` and call `this.replay('run')` (sets the key false, then true after 40 ms).
- **Never** build DOM from script, use `<img>`/`<iframe>`, emoji, or global key handlers. `write()`
  lints for these and also checks holes, links, size and the dark tweak.

## page.js

- `artboard({ title, w, h, body, state, logic, ink, dark, props, extraCss, rootStyle, rootClass })`
  returns the full skeleton: the `support.js` line, the fonts link, `css()`, a root
  `<div class="lm" data-theme=… data-motion=… data-rt=… data-contrast=… data-pages=…>` of `w`×`h`, and
  `data-props` with the `dark` tweak (`dark: true` sets its default, as Studio needs) and `$preview`.
  - `state` is the initial state. `theme: null` and `run: true` are always added.
  - `logic` holds extra class methods. Define `vals(base)` returning your holes: it is merged over
    the base values. If you write your own `renderVals()`, call `this.baseVals()` yourself.
  - `ink: true` pastes INK_LOGIC into the class.
- Base methods available in your logic:
  - `this.themeName()` returns `'light'|'dark'`: `state.theme` if set, else the dark prop. Set
    `{ theme: 'dark' }` to switch live.
  - `this.on(patch | fn)` returns a handler that runs setState.
  - `this.toggle('key')` returns a handler that flips a boolean.
  - `this.set(patch)` and `this.replay('run')`.
  - `this.play([[ms, patch | fn], ...])` runs timed state changes (a motion sequence) and cancels
    a sequence that is already running. `this.stop()` cancels it, together with an interval stored
    in `this._tick`. Start a sequence from a Replay handler, and from `componentDidMount()` to
    autoplay.
- Base holes: `themeName`, `isDark`, `isLight`, plus `motionAttr`/`rtAttr`/`contrastAttr`/`pagesAttr`,
  driven by the state flags `reduceMotion`, `reduceTransparency`, `moreContrast`, `pagesLight`.
  The flags change the look live: cross-fade motion, solid glass, stronger separators, light pages
  in dark mode.
- `write(file, html)` writes the file and prints `ok|warn|ERROR name size`. It throws on errors.
  `lint(html)` returns `{ errors, warnings, kb }`.

## tokens.js

- `FONTS_LINK`: Inter, Inter Tight, Source Serif 4, Caveat. `artboard()` adds it for you.
- `family.ui|num|serif|hand`.
- `folders`: physics, thesis, journal, studio, recipes, each `{ name, dot, cover, spine }`.
- `ink`: ten pen colours, ids a, k, g, b, t, n, u, r, s, m (blue-black, black, graphite, blue, teal,
  green, purple, red, rose, margin grey), each `{ light, night }`.
- `highlighters`: y, gr, p, bl.
- `paper`: kinds and colours, with rule gaps of 36 on iPad and 30 on iPhone.
- `themes.light|dark|paper`. Selection blue is `#1F5EFF`. In dark it becomes tint `#5B8CFF` and
  text tint `#7DA3FF`.
- `type`: the HIG ramp. `space`, `radius`, `size` (44pt targets).
- `motion.dur`: tap 120, quick 180, base 260, sheet 420, page 560, flip 520, toast 320, stagger 40.
  `motion.ease` has out, inOut, in, snappy, smooth and bouncy curves.
- `z`: layers.

## css.js (all included by artboard())

- **Theme variables**:
  - Colours: `--bg --bg2 --card --card2 --label --label2 --label3 --label4 --sep --sep-strong
    --fill --fill2 --fill3 --tint --tint-text --tint-fill --tint-soft --danger --success --warn
    --record --ai --ai-soft --page --rule --pdf-page --scrim`.
  - Ink and highlighters: `--ink-<id>`, `--hl-<id>`.
  - Shadows: `--sh-tile --sh-card --sh-pop`.
- **Text**: `.t-large .t-title1/2/3 .t-headline .t-body .t-callout .t-subhead .t-footnote
  .t-caption .t-caption2 .t-over .t-serif .t-read .hand .num`.
- **Text colour**: `.sec .ter .qua .tint .danger .ok`.
- **Glass (controls only, never content)**:
  - Surfaces: `.glass` (capsule), `.glass.thick`, `.glass.tinted`.
  - Buttons on glass: `.gbtn` with `.on`, `.is-pressed`, `.is-disabled` or `[disabled]`. `.gsep` is a
    divider.
  - With Reduce Transparency the glass turns solid.
- **Buttons**: `.btn` plus `-filled -tinted -gray -plain -dark -danger -danger-filled -s -l -wide
  -rect -icon`.
- **Lists**: `.list .row .row-icon .row-main .row-title .row-sub .row-value .row-chev .list-head
  .list-label .list-foot`.
- **Controls**: `input.switch` (checkbox), `.seg` (buttons with `.on`), `.slider` (`--v`),
  `.stepper`, `.search`, `.field`, `.input`, `.chip(.on)`, `.token`, `.badge(-soft/-red/-ai)`,
  `.progress` (`--v`).
- **Overlays**: `.menu .menu-item .menu-sep .menu-head .popover .scrim .sheet(.medium/.large/.small)
  .sheet-form .grabber .sheet-head .sheet-body .alert .toast`.
- **Bars**: `.tabbar .tab(.on) .title-pill .toolbar .nav-large .nav-over`.
- **Sidebar**: `.sidebar .sb-row(.on) .sb-head .sb-foot .sb-sync .sb-echo`.
- **Pen tray**: `.tray .tray-tools .tray-tool(.on) .swatch(.on, --sw) .swatch-s .swatch-wheel
  .wbtn(.on)`.
- **Ink**: `.ink-surface(.erasing) .lasso-path .sel-box .sel-bar`.
- **Theme-aware ink colours**: `.ik-<id>` sets the SVG fill, `.ic-<id>` sets the text colour,
  `.hl-<id> .hlr` are highlighter colours, and `.rl` is a rule line.
- **Paper**: `.page` uses `--page`, which follows the theme. Add
  `.paper-lined|.paper-dotted|.paper-grid` with `--gap` and `--top` for ruling.
- **Tiles and cards**: `.tile .tile-cell(.sel) .tile-check .tile-badge .tile-drop .card
  .card-shadow .well`.
- **Empty and loading**: `.empty .skel`.
- **Motion**: these classes animate on mount: `.anim-fade .anim-rise .anim-pop .anim-sheet
  .anim-sheet-form .anim-alert .anim-toast .anim-scrim .anim-page .anim-flip .anim-card-away
  .anim-card-up .anim-count .anim-pulse .anim-ring .anim-spin .anim-wave .anim-stagger` (each child
  is delayed by 40 ms), with delays `.d1`–`.d5`. Under reduced motion (the media query or
  `data-motion=reduced`) they all become a 160 ms cross-fade.
- **Dark-only overrides**: write them as `[data-theme=dark] .x{}` in `extraCss`.

## icons.js

- `icon(name, size = 22, { color, sw = 1.7, cls, style })` returns an inline stroke SVG with
  `aria-hidden`. It has 289 names. Browse the Icons board (`/system/Icons.dc.html`) or `GROUPS`.
- Common names:
  - Navigation: back, chevRight, chevDown, close, plus, more, search, sidebar, share.
  - Actions and files: trash, pin, tag, folder.
  - Places: notebook, note, pdf, epub, whiteboard, scan, slides, voice, study, tasks, today,
    calendar, mic.
  - Media: playFill, pauseFill, recordFill.
  - Sync and settings: cloud, cloudOff, sync, gear, lock, key, faceId.
  - AI and pens: ai, fountain, ballpoint, pencil, brush, highlighter, eraser, lasso, shapes.
  - Edit and appearance: undo, redo, duplicate, palette, moon, sun.
- `folderDot(color, size)`. `names` lists every name and `FILLED` the solid ones.

## shell.js

- `statusBar('ipad'|'iphone')` draws a subtle, theme-coloured status bar. `homeIndicator()` is for
  iPhone.
- `href(device, Area)` builds a link. `AREAS` lists the 22 Area names.
- `control(o, inner, cls, style)` returns `<a>` when `o.href` is set, else a `<button>` with
  `onClick`. It adds `aria-label` from `o.label`.
- **Glass buttons**:
  - `glassBtn({ icon, label, href|onClick, size: 44|52, tint, on })` makes a round glass button.
    Set `tint: true` for the blue plus.
  - `glassGroup([{ icon, label, onClick|href, on, disabled } | { sep: true }], { height })` makes a
    capsule of icon buttons.
  - `ipadToolbar([group | markup, …], { right, top })` places glass capsules at the top right
    (iPad). Arrays become `glassGroup`s.
  - `titlePill({ title, sub, backHref|onBack, panel })` is the editor title capsule (iPad).
- **iPad sidebar**: `ipadSidebar({ active, handlers, sync })`.
  - `active`: `'search'|'today'|'recent'|'pinned'|'all'|'folder:physics'|…|'tags'|'voice'|'study'|'tasks'|'trash'`.
  - Rows link to their Areas by default. `handlers: { all: 'goAll', 'folder:thesis': 'openThesis',
    settings, sync, library, hide }` turns a row into an in-artboard button.
  - `sync`: `'ok'|'offline'|'syncing'`.
  - Place `sidebarEcho()` first in the body: it is the blurred content tint behind the glass.
- `searchPill({ href|onClick, left, bottom, width, placeholder })` is the floating search capsule
  (iPad).
- **iPhone bars**:
  - `iphoneTabBar({ active: 'today'|'notes'|'study'|'tasks'|'voice', handlers })`. Notes links to
    Library.
  - `iphoneNavBar({ title, large, over, sub, leading: [btn], trailing: [btn] | markup, top })`.
    Buttons are `glassBtn` options. Two or more trailing buttons merge into one capsule.
- **Overlays** (wrap each in `<sc-if>`):
  - `menu({ items, style, origin, cls })`. Items are `{ label, icon, onClick|href, danger, check:
    true|false|'hole', value, aria }`, `{ sep: true }`, `{ head: 'Title' }`, or
    `{ row: [{icon,label,onClick}] }`. Position it with `style: 'right:84px;top:88px'`, and add a
    full-size transparent div with `onClick` behind it to close it.
  - `popover({ title, body, width, style, origin })`.
  - `sheet({ device, title, leading, trailing: { label, bold, onClick, icon }, body, detent:
    'small'|'medium'|'large', onDismiss, width, height, plain })`. It has its own scrim. On iPad it
    is a centred form sheet, on iPhone a bottom sheet with a grabber. The background is grouped by
    default; `plain` uses the card colour.
  - `alert({ title, message, actions: [{ label, onClick, kind: 'filled'|'gray'|'danger' }] })`.
  - `toast({ text, icon, action, bottom })`.
- **Rows and controls**:
  - `listRow({ icon, iconBg, dot, lead, title, sub, value, chevron, right, href|onClick, toggle:
    'hole', onToggle, danger })` and `list(rows, { style })`.
  - `segmented([{ label, icon, onClick, on: true|'hole', aria }], { small })`.
  - `emptyState({ art, title, body, actions })`. `emptyArt('notebook'|'search'|'check'|'cards'|'mic'|'trash', size)`
    draws a small ink illustration.
- **Ink controls**:
  - `inkBar({ v, tools, colors, hls, widths, undo, clear, size, style })`. Width is about
    size × buttons + 32 per swatch: on iPhone keep to 3 tools and 3 colours without widths. Add
    `bar: this.inkBar('<surface>')` to `vals()`. Tool ids: fountain, ballpoint, pencil, brush,
    highlighter, eraser, lasso, shape. With the highlighter selected, highlighter colours show
    instead of pen colours.
  - `inkSelBar('ink', 'bar', extraButtons)` puts Duplicate, Delete and Deselect above a lasso
    selection. Place it inside the surface element.

## ink.js

- **Drawable surface** (state lives in `state.ink`; several surfaces can share it by name):
  - Markup: `<div style="position:absolute;inset:0" ${INK_SURFACE_ATTRS('ink')}>${INK_SVG(w, h, 'ink')}</div>`
    inside a positioned `.page`. In `vals()`: `ink: this.inkVals('<surfaceName>')`.
  - `inkVals` returns `{ under, over, lassoOn, lassoD, selOn, selStyle, selBarStyle, selCount,
    empty, count, canUndo, canRedo, tool, color, hl, width, surfaceCls, down, move, up }`.
  - Methods: `inkTool(id)`, `inkColor(id)` (recolours a lasso selection), `inkWidth(n)`,
    `inkUndo()`, `inkRedo()`, `inkClear(surface)`, `inkDeleteSel()`, `inkDuplicateSel()`,
    `inkSelectNone()`, `inkLoad(strokes)`.
  - Stroke width follows speed and the pen's nib. The eraser removes whole strokes. The lasso
    selects strokes and dragging inside the selection moves them. The shape tool snaps to a line,
    rectangle or ellipse. Coordinates are corrected for canvas zoom.
- **Static ink**:
  - `P(d, colorId)` returns a filled path with the theme-aware class.
  - Building blocks: `stroke(pts, { w, seed, nib, raw, taperStart, taperEnd })`, `catmull(pts, n)`,
    `handLine`, `handLoop`, `arrowHead`, `highlight`.
  - Inline helpers: `glyphs(seq, fs, colorId)`, `arrow(w, fs)`, `hl(html, id)`, `circled(html)`,
    `line(x, baseline, fs, html, { rot, color: id, weight })`, `marginNote`, `brace`, `underline`,
    `circle`, `inkArrow`.
  - Drawings: `pvDiagram`, `pistonSketch`, `isobarGraph`, `chemMarkovnikov(scale)`, `chemBenzene`,
    `brandStroke(size)`, `whiteboardSketch(W, H)`.
- **Pages**:
  - `DEV.ipad|iphone` gives page metrics.
  - `rulesSVG(DEV.ipad)`.
  - `lecturePage(1|2|3, 'ipad'|'iphone')` returns full-page inner markup of Lecture 14. Page 3 is
    the round 2 page.
  - `morningPage(W, H, { scale })`.
- **Pen tray art**: `toolArt(kind, color, w, h)` draws the barrels for the tray and
  `strokeSample(width, { color })` a short sample stroke.

## tiles.js

- `tileCell(w, h, inner, title, meta, { cell, boxH, href|onClick, sel, badge, r, bare, center, aria })`
  is a library cell with its label. `tile(w, h, inner, o)` is the frame only.
- **Inner drawings**:
  - Pages: `scaled(pageMarkup, srcW, srcH, w, h, { paper })` (use it with `lecturePage`),
    `pdfPage(w, h, { v: 0..7, hl, ink })`, `psetPage`, `mdPage(w, h, MD.thesis|sourdough|reading|labmeeting)`,
    `journalPage`, `scribblePage(w, h, { seed, lines, diagram, ruled })`.
  - Covers: `epubCover`, `epubCover2`, `cover(w, h, color, spine, label, sub)`,
    `coverFor(w, h, folderKey, label, sub)`.
  - Other kinds: `deckTile(w, h, { title, q, due })`, `waveBars(n, w, h, { played })`,
    `recordingTile`, `whiteboardTile`, `scanTile`, `slidesTile`, `folderTile(w, h, folderKey, count)`.
- The round 2 Library sizes:
  - Recent row: height 172, lecture width 247.
  - Grid: height 152, cells 130 wide.

## content.js (Sam Rivera's library; use these facts so numbers agree)

- `now` is Tuesday 9 December, 9:41. `owner` is Sam Rivera.
- `folders` (with counts and sub-folders) and `counts`: all 48, pinned 6, voice 4, study due 23,
  tasks open 7 (3 today), trash 5.
- `docs` holds 24 entries `{ id, title, kind, folder, edited, when, area, … }`. Look one up with
  `doc(id)` or `folder(id)`.
- Also: `recent`, `thisWeek`, `tags`, `decks`, `study` (streak 12), `heat`, `cards`, `tasks`,
  `tasksDone`, `agenda`, `recordings`, `conversations`, `voiceMessages`, `transcript`, `devices`,
  `sync`, `search` (the query is "carnot"), `settings`, `highlightsCh3`.

## Layout constants (round 2)

- **iPad** 1180×820:
  - Sidebar: glass at 10,10, size 264×800, radius 28.
  - Content: x 304, width 852. Title at top 86. Toolbar at top 28, right 24.
  - Search pill: bottom 26.
- **iPhone** 402×874:
  - Nav buttons: top 56.
  - Large title: top 108 when there is an over-line.
  - Content: from top 170, side margin 16.
  - Tab bar: 16 from each side, bottom 20, height 64.
- **Theme**:
  - Pages follow the theme: dark pages with light ink.
  - PDF pages always stay white (`--pdf-page`).
  - `state.pagesLight = true` keeps pages light in dark mode.

## Glow (owner request, round 2)

The owner loved the soft blue light behind the Study hero card and wants it used across Lumen "where it fits and never disturbs".
- `.glow` on a hero card or header block: two radial lights in `--tint` behind its content (it sets `position:relative; overflow:hidden; isolation:isolate` and uses `::before/::after`, so do not put it on an element that already uses those pseudo-elements). `.glow.glow-soft` is lighter.
- `.glow-bg` is a free-floating light (720x520) you position absolutely behind a page area (e.g. top of Today, FirstRun welcome, an empty state, the Sync or AI hero). Put it first inside a `position:relative` container.
- Increase Contrast (`data-contrast=more`) hides every glow.
- Rules: at most one or two per screen; only on hero/summary/empty/onboarding surfaces; never behind note pages, PDF/ePub text, ink, lists of content, sheets or menus.

**Owner correction (round 2b):** do not put the glow everywhere. Use it only as on Study: `.glow` on the one primary hero card (headline + primary action) of a top-level screen. Do not use `.glow-bg` in screens; most screens have no glow.

**Final placement list (owner delegated the choice to the lead):** Study hero + Study session-complete card, Today hero card, FirstRun welcome card, Sync status hero card, AI intro/status hero card. Always plain `.glow` at Study strength.

## Final pass additions

- `menu()` items take `if: 'hole'` to show an item only when the hole is true (used for AI items).
- `artboard({ aiTweak: true })` adds the `aiFeatures` prop (master AI switch). `baseVals` gives `aiShow`,
  `aiHidden`, `listenShow` (AI on and Listen not turned off) and `listenTurnOff`.
- Entrance animations (fade, pop, rise, scrim, page, stagger, card-up, count) fill `backwards`, never `both`: a
  finished animation must not leave a transform/opacity effect, or glass inside becomes a backdrop root and loses
  its blur.
- iPhone sheets: medium and small detents float 8 px inset with 40 px corners (Motion-SheetPresent); large meets
  the edges.
- One hole per `style` attribute: the DC runtime drops a style that holds two holes. Join them in a val.

## Languages and RTL (i18n pass)

- Every artboard has a `language` tweak: EN, NL, AR, Pseudo. Generators keep writing plain English; `kit/i18n.js`
  localizes at build time. Rows live in `kit/strings/*.txt` as `English ¦ Dutch ¦ Arabic`; `#` starts a comment.
- Text nodes and `aria-label` / `placeholder` / `title` that match a row become `{{ _tr.kN }}`. Text with values
  ("Streak of {{ streak }} days") matches a template row `Streak of {0} days`. Strings computed in logic are
  translated at render time by exact match. Pseudo is computed (+40%, accented, bracketed).
- Content never translates or mirrors: `.page`, `.pageink`, `.pdf-*`, `.epage`, `.espread`, `.sl` (slides),
  `.t-read`, `.hand`, `md-*`, `.tile-inner`, `.no-tr`, `translate="no"`. Untranslated Latin text is wrapped in
  `<bdi>` and holes use `unicode-bidi:plaintext`, so English content keeps its order inside Arabic lines.
- CSS is made logical at write time (`left` -> `inset-inline-start`, margins, paddings, radii, text-align).
  Styles that contain a hole stay physical on purpose (ink, drags, pen tray dock). Use `inset:0 auto auto 0`
  for content that must stay at the physical top-left.
- `icon()` adds `ic-dir` to directional glyphs (back, chevrons, undo/redo, sidebar, lists); they flip in RTL.
  Pass `noFlip: true` to keep one.
- Long text, built into the kit: `.row-title`, `.sb-label`, tab labels and `.tile-meta` wrap to two lines before
  truncating; `.row-sub` wraps; `.row-value` gives way to the title; buttons grow in height; menu items wrap;
  chip rows wrap; `segmented()` folds into a pull-down when its labels do not fit (`fit: false` opts out).
- Arabic type: Inter / Inter Tight / Source Serif 4 / Caveat get an Arabic `unicode-range` (SF Arabic, then
  Noto Sans / Naskh Arabic); line height +15% for UI, 1.8 for reading text; no letter spacing, no caps.

## Brand (Lumen Arch)

- `kit/brand.js` holds the mark and the five app icons (SVGs in `kit/brand/`). `K.brandStroke()` now returns
  the Lumen Arch icon art that fills a `.sb-mark` tile; `{ current: true }` shows the icon picked in
  Settings > Appearance > App Icon (root `data-appicon`). `brand.appIcon(id, size)` gives a rounded tile,
  `brand.mark(h)` the bare mark (light and dark).
