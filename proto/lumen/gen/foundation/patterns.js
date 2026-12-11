// SPDX-License-Identifier: GPL-3.0-or-later
// System board: Patterns. The shared pieces the screens are built from and the rules that keep them the same
// everywhere: pen tray and docks, pen card, inspector, Draw with finger, tool fan, hero card, filter chips, PDF
// modes, lock and encryption, open tabs, toasts and coach marks, the iPhone tool sheet, sheets and the screen behind,
// appearance, and motion. Specimens are static drawings made
// from the same kit classes and pen figures the screens use; the screens are the live versions.
'use strict';
const { page, S, icon, T, OUT, header, THEME_VALS, sect, path } = require('./common');
const PEN = require('../pen/pen');

const W = 1440, H = 5840;
const M = T.motion;

const fig = (kind, on, dev = 'ipad') => {
  const g = PEN.G[dev];
  return `<span style="display:flex;width:${g.tool}px;justify-content:center;align-items:flex-start;height:${g.thick}px;overflow:hidden;filter:drop-shadow(0 2px 3px rgba(10,14,30,.14))"><span style="display:block;width:${g.aw}px;height:${g.ah}px;transform:translateY(${on ? g.offOn : g.off}px)">${PEN.figure(kind, dev)}</span></span>`;
};
const sw = (c, on) => `<span class="swatch swatch-s${on ? ' on' : ''}" style="--sw:var(--ink-${c})"><i style="background:var(--ink-${c})"></i></span>`;
const badge = `<i style="position:absolute;right:2px;top:12px;width:17px;height:17px;border-radius:50%;background:var(--tint);color:#fff;display:flex;align-items:center;justify-content:center">${icon('fingerDraw', 11, { sw: 2.2 })}</i>`;
// iPad tray: six tools at 68 pt; iPhone tray: three pens and the eraser at 62 pt (the rest sit behind More).
const tray = (o = {}) => { const dev = o.dev || 'ipad'; const h = PEN.G[dev].thick; const tools = dev === 'ipad' ? ['fountain', 'ballpoint', 'pencil', 'highlighter', 'eraser', 'lasso'] : ['fountain', 'ballpoint', 'highlighter', 'eraser'];
  return `<div class="glass thick${o.cls ? ' ' + o.cls : ''}" style="display:inline-flex;align-items:stretch;height:${h}px;border-radius:${h / 2 - 4}px;padding:0 ${dev === 'ipad' ? 10 : 6}px;overflow:hidden">
<span style="display:flex;align-items:center;width:20px;justify-content:center"><i style="width:4px;height:26px;border-radius:2px;background:var(--label4)"></i></span>
${tools.map((k, i) => fig(k, i === 0, dev)).join('')}
<span style="align-self:center;width:1px;height:26px;margin:0 8px;background:var(--sep-strong)"></span>
<span style="display:flex;align-items:center;gap:6px">${sw('a', true)}${sw('r')}${sw('b')}</span>
<span style="align-self:center;width:1px;height:26px;margin:0 8px;background:var(--sep-strong)"></span>
<span style="position:relative;display:flex;align-items:center"><span class="gbtn" style="width:44px">${icon('more', 22)}</span>${o.finger ? badge : ''}</span></div>`; };

// A small page with the tray docked on one side, or folded to one button.
function dock(where) {
  const page = '<div class="page paper-lined" style="position:absolute;inset:0;--gap:12px;border-radius:10px"></div>';
  const cap = { bottom: 'left:30px;right:30px;bottom:6px;height:16px', top: 'left:30px;right:30px;top:6px;height:16px', left: 'left:6px;top:20px;bottom:20px;width:16px', right: 'right:6px;top:20px;bottom:20px;width:16px', folded: 'right:8px;bottom:8px;width:22px;height:22px' }[where];
  const shift = where === 'top' ? 'transform:translateY(14px)' : '';
  return `<div style="text-align:center"><div style="position:relative;width:200px;height:136px;border-radius:12px;overflow:hidden;box-shadow:var(--sh-tile)"><div style="position:absolute;inset:0;${shift}">${page}</div><div style="position:absolute;${cap};border-radius:12px;background:var(--label2);opacity:.85"></div></div><div style="margin-top:8px;font:600 12px Inter">${where === 'folded' ? 'Folded' : where[0].toUpperCase() + where.slice(1)}</div></div>`;
}

const rules = (list) => `<ul style="margin:14px 0 0;padding:0 0 0 18px;font:400 14px/21px Inter;color:var(--label2)">${list.map((t) => `<li style="margin-bottom:4px">${t}</li>`).join('')}</ul>`;
const card = (title, note, inner, list, span, cls) => `<section class="card${cls ? ' ' + cls : ''}" style="padding:26px 28px;${span ? 'grid-column:1 / -1' : ''}">${sect(title, note)}${inner}${list ? rules(list) : ''}</section>`;
const row = (title, sub, right) => `<div class="row"><span class="row-main"><span class="row-title" style="display:block">${title}</span>${sub ? `<span class="row-sub" style="white-space:normal">${sub}</span>` : ''}</span>${right || ''}</div>`;
const swOn = (on) => `<input type="checkbox" class="switch" ${on ? 'checked' : ''} tabindex="-1" aria-hidden="true">`;

function board() {
  const trayCard = card('Pen tray', 'Notebook, Whiteboard, PDF (Write) and ePub use this one tray.', `<div style="display:flex;gap:28px;align-items:center;flex-wrap:wrap">${tray({ finger: true, cls: 'ds-reg' })}${tray({ finger: true, dev: 'iphone', cls: 'ds-cmp ds-cmp-tray' })}<div class="sec t-footnote" style="max-width:300px">Pens are the DS pen figures, never icon glyphs. The active pen stands taller and shows the current colour. The More button carries a small finger badge while Draw with finger is on.</div></div>
<div class="no-mirror" style="display:flex;gap:18px;margin-top:22px;flex-wrap:wrap">${['bottom', 'left', 'right', 'top', 'folded'].map(dock).join('')}</div>`, [
    'Drag the handle to dock it at the bottom, left, right or top, or let go away from the edges to leave it floating. It snaps to an edge within 48 pt in 180 ms. Left and right are physical: the tray follows the writing hand and does not mirror in Arabic. The dock is kept per device class and synced.',
    'Thickness 68 pt on iPad, 62 pt on iPhone, the same in every dock. In a side dock the pen tails sink into the outer edge by the same amount as at the bottom.',
    'Top dock moves the page down (112 pt iPad, 88 pt iPhone) so the tray never covers the title.',
    'Tap the handle to fold the tray into one button that shows the active pen figure, at the same dock. Tap it to unfold.',
    'Colours sit inline at the right end: current colour, recent colours. The wheel opens the full colour picker.',
  ], true);

  const penCard = card('Pen card', 'Second tap on the active pen.', `<div class="popover" style="position:relative;width:360px;padding:14px 16px">
<div style="display:flex;justify-content:space-between;align-items:center"><b style="font:600 15px Inter">Fountain pen <span class="sec" style="font-weight:500;font-size:12px">0.5 mm</span></b><span class="tint" style="font:600 13px Inter">Pen box</span></div>
<div class="list-label" style="padding:12px 0 6px">Width</div><div style="display:grid;grid-template-columns:repeat(4,1fr);gap:6px">${['0.3', '0.5', '0.7', '1.0'].map((w, i) => `<span class="chip chip-s${i === 1 ? ' on' : ''}" style="justify-content:center">${w}</span>`).join('')}</div>
<div class="list-label" style="padding:12px 0 6px">Opacity</div><input type="range" class="slider" value="100" tabindex="-1" aria-hidden="true" style="width:100%">
<div style="display:flex;align-items:center;justify-content:space-between;margin-top:12px"><span style="font:600 14px Inter">Pressure</span>${S.segmented([{ label: 'Soft' }, { label: 'Natural', on: true }, { label: 'Firm' }], { small: true })}</div></div>`, [
    'Width presets 0.3 / 0.5 / 0.7 / 1.0 mm, opacity, pressure. More lives in the inspector (All pen settings).',
    'Grows out of the tray at the pen (300 ms ease out). Opening it closes the coach mark.',
    'Closing mirrors opening: the card shrinks back into the pen it came from (220 ms, ease in). Reduce Motion: 160 ms fade.',
    'iPad: a popover beside the tray. iPhone: the same settings sit at the top of the one tool sheet.',
  ], false, 'ds-reg');

  // iPhone tool sheet (owner decision 2): one sheet on Notebook, PDF and Whiteboard.
  const aidS = (ic, l) => `<span style="height:54px;border-radius:12px;background:var(--fill3);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;font:500 10.5px Inter;color:var(--label)">${icon(ic, 19)}<span>${l}</span></span>`;
  const phone = (inner, o = {}) => `<div style="position:relative;width:200px;height:400px;border-radius:30px;overflow:hidden;background:#000;box-shadow:var(--sh-tile)"><div class="ds-bg" style="position:absolute;inset:0;background:var(--bg);border-radius:${o.scaled ? 18 : 30}px;${o.scaled ? 'transform:scale(.94);transform-origin:50% 0' : ''}"><div class="page paper-lined" style="position:absolute;left:0;right:0;top:34px;bottom:0;--gap:14px"></div><div style="position:absolute;inset:0;background:rgba(0,0,0,${o.scaled ? 0.28 : 0.12})"></div></div>${inner}</div>`;
  const miniSheet = (top, title, inner, inset) => `<div style="position:absolute;left:${inset ? 5 : 0}px;right:${inset ? 5 : 0}px;bottom:${inset ? 5 : 0}px;top:${top}px;border-radius:${inset ? 24 : '22px 22px 0 0'};background:var(--card);box-shadow:var(--sh-sheet);padding:6px 10px 0;overflow:hidden"><i style="display:block;width:30px;height:4px;border-radius:2px;background:var(--label4);margin:0 auto 6px"></i><div style="display:flex;justify-content:space-between;font:600 11px Inter;margin-bottom:6px"><span style="width:28px"></span><span>${title}</span><span class="tint">Done</span></div>${inner}</div>`;
  const toolSheet = card('iPhone tool sheet', 'One sheet for pen settings and tools on every ink surface.', `<div style="display:flex;gap:26px;align-items:flex-start;flex-wrap:wrap">
<div style="width:300px" class="card card-shadow"><div style="padding:12px 14px"><div style="display:flex;justify-content:space-between;font:600 14px Inter"><span>Pens and tools</span><span class="tint">Done</span></div>
<div style="font:600 13px Inter;margin-top:12px">Fountain pen <span class="sec" style="font-weight:500;font-size:11.5px">0.6 mm · Blue-black</span></div>
<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:5px;margin-top:8px">${['0.3', '0.5', '0.7', '1.0'].map((w, i) => `<span class="chip chip-s${i === 1 ? ' on' : ''}" style="justify-content:center">${w}</span>`).join('')}</div>
<div class="list" style="margin-top:10px">${row('Draw with finger', 'A finger scrolls', swOn(false))}</div>
<div class="sec" style="font:600 11.5px Inter;margin:10px 0 6px">Pens and tools</div><div style="display:grid;grid-template-columns:repeat(4,1fr);gap:5px">${aidS('ballpoint', 'Ballpoint')}${aidS('pencil', 'Pencil')}${aidS('brush', 'Brush')}${aidS('markerPen', 'Marker')}</div>
<div class="sec" style="font:600 11.5px Inter;margin:10px 0 6px">For this notebook</div><div style="display:grid;grid-template-columns:repeat(4,1fr);gap:5px">${aidS('ruler', 'Ruler')}${aidS('zoomWindow', 'Zoom')}${aidS('laser', 'Laser')}${aidS('sliders', 'Inspector')}</div></div></div></div>`, [
    'Second tap on the active pen opens it with that pen first; the tray\'s More button opens it with the tools first. Same sheet on Notebook, PDF (Write) and Whiteboard.',
    'Order: current pen (width, opacity, pressure, Save to Pen box), Draw with finger, pens and tools, then the surface\'s own tools (For this notebook, For this PDF).',
    'Medium detent, inset, so the page behind does not scale. Done, the grabber or a tap outside closes it; a surface tool closes it as it runs.',
    'iPad keeps popovers: the pen card beside the tray and More tools. ePub ink notes are iPad only.',
  ], false, 'ds-cmp');

  const sheets = card('Sheets and the screen behind', 'Follows iOS.', `<div style="display:flex;gap:22px;align-items:flex-start;flex-wrap:wrap">
<div style="text-align:center">${phone(miniSheet(200, 'Medium', '', true))}<div class="sec t-footnote" style="margin-top:8px">Medium: screen stays</div></div>
<div style="text-align:center">${phone(miniSheet(30, 'Large', ''), { scaled: true })}<div class="sec t-footnote" style="margin-top:8px">Large: screen scales to .94</div></div></div>`, [
    'iPhone: only a full-height (large detent) sheet scales the screen behind it to .94 from the top edge, with rounded corners on black and a stronger dim.',
    'Medium and small detents float inset (8 pt, 40 pt corners) and leave the screen as it is, only dimmed.',
    'iPad: form sheets and popovers never scale the screen.',
    'Built once in the kit (.lm-screen), so every sheet follows it. Reduce Motion: the scale changes without movement.',
  ]);

  const appear = card('Appearance', 'Settings > Appearance, the same on iPad and iPhone.', `<div style="width:340px">${S.segmented([{ label: 'Light', on: true }, { label: 'Dark' }, { label: 'Automatic' }], { small: true })}<div class="list" style="margin-top:12px">${row('Keep pages light', 'In Dark: dark interface, white paper', swOn(false))}${row('Warm paper look', 'Cream interface and pages in Light', swOn(true))}</div></div>`, [
    'Light, Dark, Automatic (follows iPadOS / iOS). Warm paper look is a Light variant, not a fourth theme: in Dark it waits until Light returns.',
    'Keep pages light keeps the paper white under a dark interface, so ink colours look as written. Ink colours in files never change.',
    'Every screen takes its colours from the theme tokens; the Colors board shows Light, Dark and Warm paper look side by side.',
    'App Icon: five iOS alternate icons (Lumen Arch is the default) as rounded tiles with names; the current one has a tint ring and checkmark. A change shows the system alert “You have changed the icon for Inkstead.” App shell only; Android later uses an activity-alias.',
  ]);

  // Languages and long text (languages pass): the rules live in the kit components; the demos below follow the
  // board's language switch (EN, NL, AR; Pseudo via the tweak).
  const langs = card('Languages and long text', 'English, Dutch and Arabic in 1.0, plus a pseudo language for checks. Spec UI-08.', `<div style="display:flex;gap:26px;align-items:flex-start;flex-wrap:wrap">
<div style="width:300px"><div class="list-label">Fits: segmented control</div>${S.segmented([{ label: 'Day', on: true }, { label: 'Week' }, { label: 'Month' }])}
<div class="list-label" style="margin-top:14px">Does not fit: pull-down</div><div style="width:190px">${S.segmented([{ label: 'Automatic', on: true }, { label: 'Always' }, { label: 'Never' }])}</div></div>
<div style="width:300px"><div class="list-label">One line, same height in every language</div><div class="list"><div class="row"><span class="row-main"><span class="row-title">Sync on this device</span></span>${icon('chevRight', 16, { sw: 2 })}</div><div class="row"><span class="row-main"><span class="row-title">Show tips</span></span><input type="checkbox" class="switch" checked tabindex="-1" aria-hidden="true"></div></div>
<div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:12px"><button class="btn btn-filled btn-s">Continue</button><button class="btn btn-gray btn-s">Not now</button></div></div>
<div style="width:300px"><div class="list-label">Mixed direction in content</div><div class="card" style="padding:12px 14px"><p dir="auto" style="margin:0 0 6px;font:500 14px/22px Inter">الفكرة الأساسية: كفاءة <bdi>Carnot</bdi> لا تتجاوز 1 − Tc / Th.</p><p dir="auto" style="margin:0;font:500 14px/22px Inter">Carnot efficiency depends only on the two temperatures.</p></div></div></div>`, [
    'Every string lives in one table (kit/strings, English, Dutch, Arabic). A missing translation falls back to English, never to a key name.',
    'The English layout is the baseline. Dutch and Arabic keep the same structure, positions, heights and line counts; only the words differ.',
    'Long words: choose a shorter, natural translation first (Sync instead of Synchronisatie). Truncation is the last resort: only for trailing values and your own note titles, never mid-word on a button or tab, never on a screen title.',
    'A segmented control that no longer fits becomes a pull-down that shows the current choice. Same choices, same order.',
    'Toolbars keep their size: icons do not grow with the language. A text bar that runs out of room moves its last items into More.',
    'Buttons, chips, tabs and menu items keep one line and their height. Type never goes below the Dynamic Type size the user chose.',
    'See the Languages board for the full rules.',
  ], true);

  const insp = card('Inspector', 'Pen, Page, Info. iPad side panel, iPhone sheet.', `<div class="ds-insp" style="width:340px"><div class="ds-insp-head" aria-hidden="true"><i></i><span></span><b>Inspector</b><span class="tint">Done</span></div>${S.segmented([{ label: 'Pen', on: true }, { label: 'Page' }, { label: 'Info' }])}<div class="list" style="margin-top:12px">${row('Draw with finger', 'One finger draws, two scroll', swOn(true))}${row('Width', '0.5 mm', '')}${row('Nib angle', '30°', '')}${row('Wetness', 'Watercolour only', '')}</div></div>`, [
    'Pen: everything the pen box stores (core StrokeStyle). Page: paper, size, colour, page flow. Info: counts, versions, location.',
    'Draw with finger is the first Pen row, so it sits next to the pen it changes.',
  ]);

  const finger = card('Draw with finger', 'Core touch arbiter (ADR 0001): TouchSettings.finger_drawing.', `<div class="list" style="max-width:520px">${row('Draw with finger', 'On: one finger draws, two fingers scroll. Off: a finger scrolls, only the pencil draws.', swOn(false))}</div>`, [
    'Reachable in four places: tray More menu (first row, every dock, both devices), inspector Pen, Settings > Pen and handwriting (Automatic / Always / Never) and the first-time coach mark shortcut.',
    'Turning it on or off says so in one toast. The tray badge shows it is on.',
    'Core decides what a touch means (draw, scroll, palm, held finger); the shells only show the switch.',
  ]);

  const fan = card('Tool fan', 'Hold a pen in the tray.', `<div style="position:relative;height:170px;width:360px;margin-top:10px">${['pencil', 'ballpoint', 'fountain', 'highlighter', 'eraser'].map((k, i) => `<span style="position:absolute;left:158px;top:30px;transform-origin:22px 170px;transform:rotate(${(i - 2) * 16}deg)">${fig(k, k === 'fountain')}</span>`).join('')}</div>`, [
    'Hold 380 ms on a pen: the tools fan out above the finger. Slide to one and lift to pick it.',
    'Hold 420 ms on the handle instead: the tray lifts and can be docked elsewhere.',
  ]);

  const hero = card('Hero card', 'Study style. One per screen, on the main thing to do next.', `<div class="card card-shadow glow" style="padding:20px 22px;max-width:520px"><div class="t-over sec">Today · Organic chemistry</div><div style="font:700 22px/28px Inter;letter-spacing:-.4px;margin-top:6px">23 cards are waiting, about 9 minutes.</div><div style="display:flex;gap:10px;margin-top:14px"><span class="btn btn-filled">${icon('play', 16)}Start studying</span><span class="btn btn-gray">Practice</span></div></div>`, [
    'Glow family only here: Study still light, Today lamp, Sync pulse, AI aurora, First run dawn. See the Glow board.',
    'Increase Contrast removes the light; Reduce Motion keeps it still.',
  ]);

  const chips = card('Filter chips', 'Type filters in Library, Search and Tasks.', `<div style="display:flex;gap:8px;flex-wrap:wrap">${['All', 'Notebooks', 'Notes', 'PDFs', 'Books', 'Recordings', 'Whiteboards'].map((c, i) => `<span class="chip${i === 0 ? ' on' : ''}">${c}</span>`).join('')}</div>`, [
    'One row, scrolls sideways on iPhone. One chip on at a time; All resets.',
    'Counts follow the label only where results are counted (Search).',
  ]);

  const pdf = card('PDF modes and import choice', 'Read or Write like a notebook.', `<div style="display:flex;gap:24px;align-items:flex-start;flex-wrap:wrap">${S.segmented([{ label: 'Read', on: true }, { label: 'Write' }], { style: 'width:200px' })}
<div class="list" style="width:360px">${row('Read it', 'Text, highlights and notes. The tray stays away.', '<span class="tint">' + icon('check', 18, { sw: 2.4 }) + '</span>')}${row('Write on it', 'The pen tray, pages like a notebook.', '')}${row('Use this for all PDFs', 'Change it in Settings > PDF and ePub.', swOn(false))}</div></div>`, [
    'First import asks once; "Open as…" in the More menu switches later.',
    'Write shows the same tray as the notebook, docks included.',
  ]);

  const lock = card('Lock and encryption', 'Two different things, said plainly.', `<div style="display:flex;gap:20px;flex-wrap:wrap"><div class="list" style="width:320px">${row('Lock this notebook', 'Face ID or the device passcode opens it.', swOn(true))}</div>
<div class="card" style="width:340px;padding:16px;background:var(--bg2)"><div style="font:600 14px Inter">Encryption password</div><div class="input" style="margin-top:8px;height:40px;display:flex;align-items:center">••••••••••••</div><div style="display:flex;gap:4px;margin-top:8px">${[1, 1, 1, 0].map((on) => `<i style="flex:1;height:4px;border-radius:2px;background:${on ? 'var(--success)' : 'var(--fill2)'}"></i>`).join('')}</div><div class="sec t-footnote" style="margin-top:6px">Strong. Then save the recovery code: 24 words, shown once.</div></div></div>`, [
    'Notebook lock: device sign-in, nothing to remember. Library encryption: one password with a strength meter and a recovery code (Settings > Encryption).',
    'Keys live in Keychain / Keystore. A missing key opens recovery, never a new key.',
  ]);

  const tabs = card('Open tabs', 'Per core workspace, this device only.', `<div style="display:flex;gap:6px;flex-wrap:wrap">${['Lecture 14', 'Ch. 3 — Kinetic theory', 'Thesis outline', 'Lab book'].map((t, i) => `<span class="chip${i === 0 ? ' on' : ''}" style="gap:8px">${i === 3 ? icon('lock', 14) : ''}${t}${icon('close', 12, { sw: 2.4 })}</span>`).join('')}</div>`, [
    'Up to 24 tabs, never synced. A locked notebook shows "Locked notebook" until opened.',
    'iPad: split view and extra windows are remembered; iPhone: the tab list sits in the title menu.',
  ]);

  const toast = card('Toasts and coach marks', 'One transient message at a time.', `<div style="display:flex;gap:20px;align-items:flex-end;flex-wrap:wrap"><div class="toast" style="position:relative;inset:auto;transform:none">${icon('check', 18)}<span>Draw with finger is on</span></div>
<div class="popover" style="position:relative;width:300px;padding:14px 16px"><b style="font:600 14px Inter">Pen draws, finger scrolls</b><div class="sec t-footnote" style="margin-top:4px">Two fingers tap to undo, three to redo.</div><div style="display:flex;justify-content:space-between;align-items:center;margin-top:10px"><span style="font:500 13px Inter">Draw with finger</span>${swOn(false)}</div></div></div>`, [
    'A new toast replaces the one on screen; it never stacks. Toasts last 2.6 s and sit above the tray.',
    'Any message, and any tray action (pen card, colours, More, menus, sheets, inspector), closes the coach mark.',
    'A coach mark shows once per feature, never over content the person is writing.',
  ]);

  const mrow = (what, token, dur, ease, reduced) => `<tr><td>${what}</td><td class="num">${token}</td><td class="num">${dur}</td><td class="num">${ease}</td><td>${reduced}</td></tr>`;
  const motion = card('Motion', 'The Motion boards are the spec; these are the values the screens use.', `<div class="mtab-wrap"><table class="mtab"><thead><tr><th>Motion</th><th>Token</th><th>Duration</th><th>Easing</th><th>Reduce Motion</th></tr></thead><tbody>
${mrow('Button press, toggle', 'tap', M.dur.tap + ' ms', 'out', 'Same')}
${mrow('Popover, menu (grow from anchor, scale .94)', 'base', M.dur.base + ' ms', 'snappy', '160 ms fade')}
${mrow('Pen select (active pen rises)', 'base', M.dur.base + ' ms', 'out', 'Instant')}
${mrow('Tray unfold, pen card grows out of the tray', '–', '300 ms', 'out', 'Card fades 160 ms')}
${mrow('Pen card closes: shrinks back into its pen', '–', '220 ms', 'in', '160 ms fade')}
${mrow('Tray moves to another dock, top-dock page shift', 'sheet', M.dur.sheet + ' ms', 'out', 'Instant')}
${mrow('Sheet rises (inset at medium and small)', 'sheet', M.dur.sheet + ' ms', 'smooth', '160 ms fade')}
${mrow('Large sheet (iPhone): screen behind scales to .94', 'sheet', M.dur.sheet + ' ms', 'smooth', 'No movement')}
${mrow('Open notebook: cover grows into the page', 'page', M.dur.page + ' ms', 'smooth', '160 ms fade')}
${mrow('Study card flip', 'flip', M.dur.flip + ' ms', 'out', 'Cross-fade')}
${mrow('Search results arrive, one after another', 'stagger', M.dur.stagger + ' ms steps', 'out', 'One fade')}
${mrow('Sync: waiting change ticks off', 'base', M.dur.base + ' ms', 'snappy', 'Instant')}
${mrow('Recording waveform and timer', '–', '110 ms ticks', 'linear', 'No height easing')}
${mrow('Theme change (Light, Dark, Automatic)', '–', '420 ms', 'ease', '160 ms')}
${mrow('Toast in', 'toast', M.dur.toast + ' ms', 'snappy', '160 ms fade')}
</tbody></table></div>`, [
    'Easing: out ' + M.ease.out + ', smooth ' + M.ease.smooth + ', snappy ' + M.ease.snappy + '.',
    'Elements grow from their source; glass morphs instead of a second surface appearing.',
    'Nothing on the page animates while the pen is down. Entrance animations fill backwards only, so glass keeps its blur.',
    'Reduce Motion turns every move into a 160 ms cross-fade; live data (waveform, timer) still updates.',
  ], true);

  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg)"></div>${header('Patterns', 'The shared pieces every screen uses, and the rules that keep them the same on iPad and iPhone, in light and dark.')}
<div class="ds-main ds-grid2 ds-pat" style="position:absolute;left:64px;right:64px;top:250px;display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:24px;align-items:start">
${trayCard}${penCard}${toolSheet}${insp}${finger}${fan}${sheets}${appear}${langs}${hero}${chips}${pdf}${lock}${tabs}${toast}${motion}</div>`;
  const css = `
/* size classes: iPad shows the inspector as a side column, iPhone as a sheet (grabber, title, Done) */
.ds-insp-head{display:none}
.lm[data-sc=compact] .ds-insp{background:var(--card);border-radius:24px;box-shadow:var(--sh-sheet);padding:6px 14px 12px}
.lm[data-sc=compact] .ds-insp-head{display:grid;grid-template-columns:1fr auto 1fr;align-items:center;font:600 15px Inter;margin-bottom:10px}
.lm[data-sc=compact] .ds-insp-head>i{grid-column:1 / -1;justify-self:center;width:36px;height:5px;border-radius:3px;background:var(--label4);margin-bottom:8px}
.lm[data-sc=compact] .ds-insp-head>.tint{justify-self:end}
.lm[data-dev=canvas] .ds-cmp-tray{display:none !important}
@container ds (max-width: 700px){.lm .ds-pat :is([style*="width:300px"],[style*="width:320px"],[style*="width:340px"],[style*="width:360px"],[style*="width:190px"]):not(.ds-mini *){width:auto !important;max-width:100% !important}
  .lm .ds-pat .card{padding:20px 16px !important}.lm .ds-pat .mtab th:nth-child(2),.lm .ds-pat .mtab td:nth-child(2){display:none}}
.ds-pat .mtab-wrap{overflow-x:auto}
.mtab{width:100%;border-collapse:collapse;font:400 14px/20px Inter}.mtab th{text-align:left;font:600 12px Inter;color:var(--label2);padding:8px 10px;border-bottom:1px solid var(--sep-strong)}.mtab td{padding:9px 10px;border-bottom:.5px solid var(--sep)}`;
  return page.artboard({ ds: true, title: 'Lumen · System · Patterns', w: W, h: H, body, logic: `${THEME_VALS}\n  vals() { return this.themeVals(); }`, extraCss: css });
}

page.write(path.join(OUT, 'system', 'Patterns.dc.html'), board());
