// SPDX-License-Identifier: GPL-3.0-or-later
// Notebook on Android: Lecture 14 with real drawing on the page, the shared pen tray (dock, collapse, colours, finger),
// the pen card with stylus notes (S Pen, USI, BOOX side button; palm rejection decided in the core, ADR 0001), all
// tools, lasso edit bar, page panel (pages, bookmarks, outline, layers), add page and paper, find, recording with
// the microphone and notification permissions, replay, versions, export through the system picker, the Android
// share sheet, notebook settings, locked notebook with the system biometric prompt, predictive back, Ctrl shortcuts
// and right-click menus. States: notebook, empty page, read only, locked notebook, cannot open.
'use strict';
const R = require('../../kit-extra/read');
const { S, when } = R;
const P = require('../../kit/paths');
const K = require(P.LUMEN_KIT + '/ink');
const T = require('../../kit/tokens');

// First-use tip: it belongs to the empty page, where it sits on bare canvas, and its caret points down at the
// "Draw with finger" button of the pen tray. Offsets are from the inline start (the tray mirrors in Arabic, so they do
// too): the button centre is 344 dp in on the phone, 856 dp on the tablet and 616 dp in tablet portrait; the tip is
// 312 / 340 dp wide and ends 52 dp past the button centre; --cx is the caret centre inside the tip.
const TIP = { phone: 'inset-inline-start:84px;--cx:255px', tablet: 'inset-inline-start:568px;width:340px;--cx:283px', tabletP: 'inset-inline-start:328px;width:340px;--cx:283px' };
// Tablet portrait: the Apple page is 1180 wide, so it sits on the canvas as a sheet scaled to the viewport width with 32 dp
// side margins (800 - 64 = 736 -> scale .6237, aspect kept). The sheet runs on past the bottom edge like a scrolled page.
const GEO = {
  phone: { w: 412, h: 819, src: 'iphone', dy: -96 },
  tablet: { w: 1280, h: 704, src: 'ipad', dy: -110 },
  tabletP: { w: 1180, h: 1873, src: 'ipad', dy: -110 },
};

// Ink already written on page 3 in class, as on the Apple board (its seedStrokes, same page coordinates): the loop round
// "Carnot", the underline under "next week", the tick before "read Ch. 3.4", the double underline under 3.46 kJ, and the
// "1 − 300 / 500 =" line that Live math answers. Drawn on the page art here; in Compose they are ordinary seeded strokes
// in the core ink document, so lasso and eraser work on them.
function page3Marks(src) {
  const pad = src === 'ipad'; let r0 = 7; const r = () => ((r0 = (r0 * 9301 + 49297) % 233280) / 233280);
  const loop = (cx, cy, rx, ry) => { const pts = []; for (let a = -2.7; a < -2.7 + Math.PI * 2 + 0.6; a += 0.09) { const j = 1 + (r() - 0.5) * 0.03; pts.push([cx + Math.cos(a) * rx * j * (a > 2 ? 1.04 : 1), cy + Math.sin(a) * ry * j + (a > 1 ? 2 : 0)]); } return pts; };
  const under = (x0, x1, y) => { const pts = []; for (let x = x0; x <= x1; x += 7) pts.push([x, y + Math.sin((x - x0) / 60) * 1.6 - (x - x0) * 0.008]); return pts; };
  const check = (x, y, k) => [[x, y], [x + 3 * k, y + 4 * k], [x + 6 * k, y + 8 * k], [x + 10 * k, y + 1 * k], [x + 15 * k, y - 7 * k], [x + 19 * k, y - 13 * k]];
  const L = pad ? [[loop(216, 515, 140, 20), 'r', 2.4], [under(88, 388, 640), 't', 2.4], [check(52, 654, 1.1), 't', 2.6], [under(886, 1010, 650), 'a', 1.4]]
    : [[loop(118, 664, 104, 18), 'r', 1.8], [under(24, 236, 744), 't', 1.8], [check(4, 787, 0.8), 't', 2]];
  const dv = K.DEV[src];
  const math = K.line(pad ? dv.X + 4 : 196, dv.R0 + dv.RULE * (pad ? 14 : 7) - 3, pad ? 28 : dv.F, '1 − 300 / 500 =', { rot: -0.3 });
  return K.svg(dv.W, dv.H, L.map(([pts, c, w], i) => K.P(K.stroke(pts, { w, seed: i + 3, raw: true }), c)).join('')).replace(/(\d\.\d)\d+/g, '$1') + math; // one decimal keeps the board under its size budget
}
function pageArt(dev) {
  const g = GEO[dev];
  return `<div class="page paper-lined nb-page" style="--gap:${g.src === 'ipad' ? 36 : 30}px">
${when('pg.p3', `<div class="nb-art no-mirror" style="transform:translate(${dev === 'tablet' ? 50 : 0}px,${g.dy}px)">${K.lecturePage(3, g.src)}${page3Marks(g.src)}</div>`, true)}
${when('pg.p2', `<div class="nb-art no-mirror" style="transform:translate(${dev === 'tablet' ? 50 : 0}px,${g.dy}px)">${K.lecturePage(2, g.src)}</div>`)}
${when('pg.p1', `<div class="nb-art no-mirror" style="transform:translate(${dev === 'tablet' ? 50 : 0}px,${g.dy}px)">${K.lecturePage(1, g.src)}</div>`)}
<div class="nb-ink" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(g.w, g.h, 'ink')}</div></div>`;
}

function body(dev) {
  const phone = dev === 'phone';
  const acts = phone ? [{ icon: 'undo', label: 'Undo', onClick: 'bar.undo' }, { icon: 'mic', label: 'Record', onClick: 'recStart' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }]
    : [{ icon: 'undo', label: 'Undo', onClick: 'bar.undo' }, { icon: 'redo', label: 'Redo', onClick: 'bar.redo' }, { sep: true }, { icon: 'view_sidebar', label: 'Pages', onClick: 'openPanel' }, { icon: 'search', label: 'Find in notebook', onClick: 'openFind' }, { icon: 'bookmark', label: 'Bookmark this page', onClick: 'bmFlip', on: 'bmC' }, { icon: 'mic', label: 'Record', onClick: 'recStart' }, { icon: 'share', label: 'Share', onClick: 'openShare' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }];
  const bar = S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · Page {{ pgN }} of 12', actions: acts });
  const kinds = phone ? ['fountain', 'highlighter', 'eraser', 'lasso'] : ['fountain', 'ballpoint', 'pencil', 'highlighter', 'eraser', 'lasso', 'shapes'];
  const pos = { bottom: 'left:50%;bottom:20px;transform:translateX(-50%)', top: 'left:50%;top:108px;transform:translateX(-50%)', left: 'left:16px;top:50%;transform:translateY(-50%)', right: 'right:16px;top:50%;transform:translateY(-50%)' };
  // The pen tray drags by its grip and docks on any edge (bottom, top, start, end) or floats; see kit/shell.js trayDock.
  const trays = S.trayDock({ v: 'pt', dev: phone ? 'phone' : 'tablet', kinds, colors: phone ? ['a', 'r'] : ['a', 'r', 'b', 'n'], more: !phone });
  const mini = '';
  const lasso = when('lassoOn', `<div class="nb-lbar m-a-pop" role="toolbar" aria-label="Selection">${[['open_with', 'Move'], ['palette', 'Recolour'], ['content_copy', 'Duplicate'], ['delete', 'Delete']].map(([i, t]) => S.ib(i, t, { onClick: 'lassoDo' })).join('')}<span class="rp-sep"></span>${S.btn('To text', { kind: 'text', size: 's', onClick: 'toText' })}${phone ? '' : S.btn('Make card', { kind: 'text', size: 's', onClick: 'makeCard' })}${S.btn('Ask AI', { kind: 'text', size: 's', icon: 'auto_awesome', onClick: 'askAi' })}${S.ib('more_vert', 'More', { onClick: 'openLassoMore' })}</div>`);
  const tip = when('tipOn', S.richTooltip({ title: 'Pen draws, finger scrolls', text: 'Two fingers tap to undo, three to redo. Tap the active pen again for its settings.', body: `<div style="display:flex;align-items:center;gap:12px;margin-top:8px"><span class="m-bodyM" style="flex:1">Draw with finger</span>${S.sw('pt.fingerCls', 'pt.finger', 'Draw with finger')}</div><i class="nb-caret" aria-hidden="true"></i>`, actions: [{ label: 'Got it', onClick: 'tipOff' }], style: `position:absolute;z-index:31;bottom:104px;${TIP[dev]}` }));
  const rec = when('recOn', `<div class="nb-rec m-a-pop" role="status"><span class="nb-dot"></span><span class="no-tr" translate="no" dir="ltr">{{ recTime }}</span><span class="nb-lvl" aria-hidden="true">${[6, 12, 18, 10, 16, 8, 14].map((h) => `<i style="height:${h}px"></i>`).join('')}</span>${S.ib('{{ recPauseIc }}', 'Pause', { onClick: 'recPause' })}${S.ib('flag', 'Mark this moment', { onClick: 'recMark' })}${S.ib('stop_circle', 'Stop', { onClick: 'recStop', f: 1 })}</div>`);
  const findBar = when('findOn', `<div class="nb-find m-a-fade">${S.searchBar({ query: 'entropy', lead: 'search', trailing: [{ icon: 'keyboard_arrow_up', label: 'Previous match' }, { icon: 'keyboard_arrow_down', label: 'Next match' }, { icon: 'close', label: 'Close find', onClick: 'findOff' }] })}<span class="m-labelM m-v nb-findn">2 of 5 · handwriting included</span></div>`);
  const ro = when('st.ro', `<div class="m-banner nb-ro" role="status">${S.ms('visibility', 22)}<span style="flex:1">Read only. Shared with you by Dr. Okafor; you can read and copy.</span></div>`);
  const states = `${when('st.empty', `<div class="nb-empty">${R.stateView({ icon: 'stylus', title: 'A fresh page', text: 'Start writing anywhere. Your pen draws; a finger scrolls.', actions: [{ label: 'Change paper', kind: 'tonal', icon: 'texture', onClick: 'openPaper' }] })}</div>`)}
${when('st.locked', `<div class="rd-state">${'<span class="rd-state-ic">' + S.ms('lock', 32) + '</span>'}<div class="m-titleL">Lecture 14 is locked</div><p class="m-bodyM m-v">Unlock with your fingerprint, face or screen lock. There is no separate notebook password.</p><div class="rd-state-acts">${S.btn('Unlock', { icon: 'fingerprint', onClick: 'bioOpen' })}</div></div>`)}
${when('st.bad', R.stateView({ icon: 'error', title: 'This notebook can\'t be opened', text: 'One page file is damaged. The rest are safe; the copy on your other devices may still be fine.', actions: [{ label: 'Open the other pages', onClick: 'stClear' }, { label: 'Close', kind: 'text', onClick: 'peekBack' }] }))}
${when('bioOn', `<div class="m-scrim m-a-fade"></div><div class="nb-bio m-a-rise" role="dialog" aria-label="Unlock notebook"><div class="m-titleL">Unlock notebook</div><p class="m-bodyM m-v" style="margin:4px 0 22px">Lecture 14 — Thermodynamics</p><button class="nb-fp" onClick="{{ bioOk }}" aria-label="Touch the fingerprint sensor">${S.ms('fingerprint', 52)}</button><p class="m-bodyM m-v">Touch the fingerprint sensor</p>${S.btn('Use screen lock', { kind: 'text', onClick: 'bioOk' })}${S.btn('Cancel', { kind: 'text', onClick: 'bioOff' })}</div>`)}`;
  return `${S.statusBar(phone)}<div class="nb-bar">${bar}</div><div class="nb-stage" onContextMenu="{{ openCtx }}">${pageArt(dev)}</div>${ro}${findBar}
${when('notRo', trays + mini, true)}${lasso}${tip}${rec}${states}${phone ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const phone = dev === 'phone';
  const more = S.menu([{ label: 'Add page', icon: 'note_add', onClick: 'openPaper', key: 'Ctrl+Shift+N' }, { label: 'All tools', icon: 'construction', onClick: 'openTools' }, phone ? { label: 'Pages', icon: 'view_sidebar', onClick: 'openPanel' } : { label: 'Present', icon: 'slideshow', onClick: 'present' },
    phone ? { label: 'Find in notebook', icon: 'search', onClick: 'openFind' } : { label: 'Open side by side', icon: 'splitscreen_right', onClick: 'sideBySide' }, { label: 'Recordings', icon: 'graphic_eq', onClick: 'openRecs' }, { gap: true },
    { label: 'Export…', icon: 'ios_share', onClick: 'openExport', key: 'Ctrl+E' }, { label: 'Share', icon: 'share', onClick: 'openShare' }, { label: 'Version history', icon: 'history', onClick: 'openVersions' }, { label: 'Lock this notebook', icon: 'lock', onClick: 'lockNb' }, { label: 'Notebook settings', icon: 'settings', onClick: 'openSettings' },
    { gap: true }, { head: 'AI · turn off in Settings' }, { label: 'Summarize this notebook', icon: 'auto_awesome', onClick: 'aiSum' }, { label: 'Make cards from this note', icon: 'style', onClick: 'makeCards' }, { label: 'Listen', icon: 'headphones', onClick: 'listen' }].map((x) => phone ? Object.assign({}, x, { key: undefined }) : x),
    { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:8px;top:92px;z-index:45;width:290px;max-height:calc(100% - 120px);overflow:auto' });
  const penCard = R.sheet(dev, { title: '{{ penName }}', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">
<div class="m-labelL m-v" style="margin:2px 0 8px">Width</div><div class="m-cbg" role="group" aria-label="Width">${['0.3', '0.5', '0.7', '1.0'].map((w, i) => `<button class="m-btn tonal xs {{ wC.w${i} }}" onClick="{{ wSet.w${i} }}"><span class="no-tr" translate="no">${w} mm</span></button>`).join('')}</div>
<div class="m-labelL m-v" style="margin:16px 0 8px">Opacity</div>${S.slider(0.9, { label: 'Opacity' })}
<div class="m-labelL m-v" style="margin:16px 0 8px">Colour</div><div class="nb-sw">${T.ink.slice(0, 8).map((x) => `<button aria-label="${x.name}" onClick="{{ pt.pick_${x.id} }}" class="{{ pt.s_${x.id} }}"><i style="background:${x.light}"></i></button>`).join('')}</div>
<div class="m-labelL m-v" style="margin:16px 0 8px">Wetness</div><div class="m-cbg" role="group" aria-label="Wetness">${['Dry', 'Medium', 'Wet'].map((t, i) => `<button class="m-btn tonal xs {{ wetC.w${i} }}" onClick="{{ wetSet.w${i} }}">${t}</button>`).join('')}</div>
<p class="m-bodyS m-v" style="margin:6px 4px 0">Wet ink spreads and pools like watercolour where strokes overlap.</p>
${S.list([{ title: 'Paper texture', sub: 'The pen picks up the grain of the paper', toggle: true }, { icon: 'touch_app', title: 'Held finger', sub: 'Hold a finger on the screen while you draw', value: '{{ heldName }}', chevron: true, onClick: 'heldNext' }], { style: 'margin-top:12px' })}
${when('heldFill', `<div class="m-labelL m-v" style="margin:12px 4px 6px">Close gaps up to <span class="no-tr" translate="no">{{ gapLabel }}</span></div><div class="m-cbg" role="group" aria-label="Close gaps">${[0, 1, 2, 3, 5].map((g) => `<button class="m-btn tonal xs {{ gapC.g${g} }}" onClick="{{ gapSet.g${g} }}"><span class="no-tr" translate="no">${g} mm</span></button>`).join('')}</div><p class="m-bodyS m-v" style="margin:6px 4px 0">Hold a finger and tap inside a shape with the pen to fill it, even if the lines do not quite meet.</p>`)}
${S.list([{ title: 'Pressure', sub: 'Width follows how hard you press', value: '{{ curveName }}', chevron: true, onClick: 'curveNext' }, { title: 'Draw with finger', sub: 'Off: the pen draws, a finger scrolls and pinches', toggle: 'pt.fingerCls', onToggle: 'pt.finger' }], { style: 'margin-top:16px' })}
<div class="m-titleS" style="margin:18px 4px 8px">Stylus</div>${S.list([{ icon: 'stylus', title: 'Stylus button', sub: 'S Pen, USI pens and the BOOX side button', value: 'Hold to erase', chevron: true, onClick: 'btnNext' }, { icon: 'back_hand', title: 'Palm rejection', sub: 'The core decides what each touch means, the same on every device', value: '{{ palmName }}', onClick: 'palmNext', chevron: true }, { icon: 'gesture', title: 'Hold to shape', value: '{{ holdName }}', onClick: 'holdNext', chevron: true }])}</div>` });
  const tools = R.sheet(dev, { title: 'All tools', onDismiss: 'closeOv', w: 400, body: `<div style="padding:0 16px 16px"><div class="nb-tools">${[['shapes', 'Shapes', 'openShapes'], ['straighten', 'Ruler'], ['architecture', 'Set square'], ['explore', 'Protractor'], ['open_with', 'Insert space'], ['auto_fix_high', 'Tidy handwriting'], ['wrap_text', 'Reflow to width'], ['flip', 'Mirror'], ['square_foot', 'Measure'], ['highlight', 'Laser pointer'], ['zoom_in', 'Zoom window'], ['format_color_fill', 'Fill'],
    ['text_fields', 'Text box'], ['sticky_note_2', 'Sticky note'], ['image', 'Photo'], ['table', 'Table'], ['add_reaction', 'Stickers'], ['link', 'Link card'], ['check_box', 'Checkbox'], ['videocam', 'Video'], ['functions', 'Live math'], ['dashboard', 'Whiteboard page'], ['document_scanner', 'Scan paper'], ['account_tree', 'Copy as Mermaid']].map(([i, t, h]) => `<button class="nb-tool" onClick="{{ ${h || 'toolDo'} }}">${S.ms(i, 24)}<span>${t}</span></button>`).join('')}</div>
${S.list([{ title: 'Toolbar position', value: '{{ dockName }}', chevron: true, onClick: 'dockNext' }, { title: 'Customize toolbar', chevron: true, onClick: 'toolDo' }, { title: 'Two-finger tap undoes, three-finger tap redoes', toggle: true }], { style: 'margin-top:16px' })}</div>` });
  const panel = R.sheet(dev, { title: 'Lecture 14 — Thermodynamics', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.tabs([{ label: 'Pages', on: 'pnC.pages', onClick: 'pnT.pages' }, { label: 'Bookmarks', on: 'pnC.bm', onClick: 'pnT.bm' }, { label: 'Outline', on: 'pnC.ol', onClick: 'pnT.ol' }, { label: 'Layers', on: 'pnC.ly', onClick: 'pnT.ly' }])}
${when('pn.pages', `<div class="nb-thumbs">${[1, 2, 3, 4, 5, 6].map((n) => `<button class="nb-th {{ thC.p${n} }}" onClick="{{ goPg.p${n} }}"><span class="paper-lined" style="--gap:7px"></span><small>${n}</small></button>`).join('')}</div>${S.btn('Add page', { kind: 'tonal', icon: 'add', onClick: 'openPaper', style: 'width:100%;margin-top:12px' })}`, true)}
${when('pn.bm', S.list([{ icon: 'bookmark', title: 'Page 3 · Carnot cycle', chevron: true, onClick: 'goPg.p3' }]))}
${when('pn.ol', S.list([{ title: 'First law', value: '1' }, { title: 'Carnot cycle', value: '3' }, { title: 'Entropy', value: '5' }]) + S.btn('Add heading', { kind: 'text', icon: 'add', onClick: 'toolDo' }))}
${when('pn.ly', S.list([{ icon: 'layers', title: 'Ink', sub: '112 strokes', toggle: true }, { icon: 'layers', title: 'Highlights', sub: '6 strokes', toggle: true }, { icon: 'layers', title: 'Diagram', sub: 'Locked', toggle: true }]) + S.btn('Add layer', { kind: 'text', icon: 'add', onClick: 'toolDo' }) + '<p class="m-bodyS m-v">Up to 64 layers. Deleted layers stay for 30 days.</p>')}</div>` });
  const paper = R.sheet(dev, { title: 'Add page', onDismiss: 'closeOv', w: 400, body: `<div style="padding:0 16px 16px"><div class="nb-paper">${[['Lined', 'paper-lined'], ['Dotted', 'paper-dotted'], ['Grid', 'paper-grid'], ['Blank', '']].map(([t, c], i) => `<button class="nb-pp {{ ppC.p${i} }}" onClick="{{ ppSet.p${i} }}"><span class="${c}" style="--gap:9px"></span><small>${t}</small></button>`).join('')}</div>
${S.list([{ title: 'Colour', value: 'White' }, { title: 'Size', value: 'A4' }, { title: 'Endless page', toggle: false }, { title: 'Where', value: 'After this page' }, { title: 'Use for new pages', toggle: true }])}${S.btn('Add page', { onClick: 'addPage', style: 'width:100%;margin-top:12px' })}</div>` });
  const exp = R.sheet(dev, { title: 'Export', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px"><div class="m-chips" style="margin-bottom:12px">${S.chip('PDF', { on: true })}${S.chip('PNG')}${S.chip('Markdown')}</div>${S.list([{ title: 'Pages', value: 'All 12' }, { title: 'Page template', toggle: true }, { title: 'Recordings', toggle: false }])}${S.btn('Choose where to save', { icon: 'folder_open', onClick: 'exportGo', style: 'width:100%;margin-top:12px' })}<p class="m-bodyS m-v">Android asks where to save, in Files or any storage app you use.</p></div>` });
  const versions = R.sheet(dev, { title: 'Version history', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.list([{ title: 'Today 9:41', sub: 'This phone · current', value: 'Now' }, { title: 'Today 9:12', sub: 'Tablet', chevron: true, onClick: 'restoreV' }, { title: 'Yesterday 16:40', sub: '“Before the exam”', chevron: true, onClick: 'restoreV' }])}<p class="m-bodyS m-v">Restore one page, or copy a version as a new notebook. Deleted pages stay for 30 days.</p></div>` });
  const settings = R.sheet(dev, { title: 'Notebook settings', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.list([{ title: 'New pages get', value: 'Lined' }, { title: 'Reading direction', value: 'Left to right' }, { title: 'Page flow', sub: 'How pages follow each other while you scroll', value: '{{ flowName }}', chevron: true, onClick: 'flowNext' }, { title: 'Open in read mode', toggle: false }, { title: 'Live math', sub: 'Answers after “=”', toggle: true }])}</div>` });
  const shapes = R.sheet(dev, { title: 'Shapes', onDismiss: 'closeOv', w: 400, body: `<div style="padding:0 16px 16px"><div class="m-labelL m-v" style="margin:0 4px 8px">Basic</div><div class="nb-tools">${[['crop_square', 'Rectangle'], ['circle', 'Ellipse'], ['change_history', 'Triangle'], ['diamond', 'Diamond'], ['pentagon', 'Polygon'], ['star', 'Star']].map(([i, t]) => `<button class="nb-tool" onClick="{{ shapeDo }}">${S.ms(i, 24)}<span>${t}</span></button>`).join('')}</div>
<div class="m-labelL m-v" style="margin:14px 4px 8px">Lines and marks</div><div class="nb-tools">${[['horizontal_rule', 'Line'], ['arrow_right_alt', 'Arrow'], ['sync_alt', 'Double arrow'], ['timeline', 'Polyline'], ['check', 'Tick'], ['close', 'Cross']].map(([i, t]) => `<button class="nb-tool" onClick="{{ shapeDo }}">${S.ms(i, 24)}<span>${t}</span></button>`).join('')}</div>
<div class="m-labelL m-v" style="margin:14px 4px 8px">Line style</div><div class="m-cbg" role="group" aria-label="Line style">${['Solid', 'Dashed', 'Dotted'].map((t, i) => `<button class="m-btn tonal xs {{ lsC.l${i} }}" onClick="{{ lsSet.l${i} }}">${t}</button>`).join('')}</div>
${S.list([{ title: 'Fill', sub: 'Fill closed shapes with the pen colour', toggle: 'shFillC', onToggle: 'shFill' }, { title: 'Hold to shape', sub: 'Draw and hold: the stroke snaps to a clean shape', value: '{{ holdName }}', chevron: true, onClick: 'holdNext' }], { style: 'margin-top:12px' })}</div>` });
  const recs = R.sheet(dev, { title: 'Recordings', onDismiss: 'closeOv', w: 400, body: `<div style="padding:0 16px 16px">${S.list([{ icon: 'graphic_eq', title: 'Lecture 14 audio', sub: 'Today 9:00 · 1:12:40', chevron: true, onClick: 'replay' }, { icon: 'graphic_eq', title: '{{ newRec }}', sub: 'Just now', chevron: true, onClick: 'replay' }])}
<div class="m-labelL m-v" style="margin:14px 4px 8px">Replay</div><div class="m-cbg" role="group" aria-label="Replay">${[['follow', 'Follow'], ['dim', 'Dim the future'], ['build', 'Build up'], ['off', 'Off']].map(([k, t]) => `<button class="m-btn tonal xs {{ rpC.${k} }}" onClick="{{ rpSet.${k} }}">${t}</button>`).join('')}</div>
${S.list([{ title: 'Skip silence', toggle: true }, { title: 'Follow the page', toggle: true }, { title: 'Write along with imported audio', chevron: true, onClick: 'importAudio' }], { style: 'margin-top:12px' })}</div>` });
  const lassoMore = S.menu([{ label: 'Look up', icon: 'search', onClick: 'lassoDo' }, { label: 'Translate', icon: 'translate', onClick: 'lassoDo' }, { label: 'Math on selection', icon: 'functions', onClick: 'lassoDo' }, { label: 'Tidy handwriting', icon: 'auto_fix_high', onClick: 'lassoDo' }, { label: 'Move to page or layer', icon: 'drive_file_move', onClick: 'lassoDo' }, { label: 'Group', icon: 'select_all', onClick: 'lassoDo' }, { label: 'Lock in place', icon: 'lock', onClick: 'lassoDo' }, { label: 'Share', icon: 'share', onClick: 'openShare' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;bottom:170px;z-index:45;width:260px' });
  const notifAsk = R.modal({ icon: 'notifications', title: 'Keep recording in the background?', text: 'Android shows a notification while Inkstead records with the screen off, so you can pause or stop it from there.', actions: [{ label: 'Not now', onClick: 'notifLater' }, { label: 'Continue', onClick: 'notifAsk' }] });
  const micWhy = `<div class="m-scrim m-a-fade"></div><div class="rd-center"><div class="m-dlg center m-a-pop" style="max-width:340px">${'<div class="ic">' + S.ms('mic', 24) + '</div>'}<h2>{{ micTitle }}</h2><p>{{ micText }}</p><div class="acts">{{ micActs }}</div></div></div>`;
  return `${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.pen', penCard)}${when('ovIs.tools', tools)}${when('ovIs.shapes', shapes)}${when('ovIs.panel', panel)}${when('ovIs.paper', paper)}${when('ovIs.exp', exp)}${when('ovIs.versions', versions)}${when('ovIs.settings', settings)}${when('ovIs.recs', recs)}
${when('ovIs.lmore', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${lassoMore}`)}${when('ovIs.notif', notifAsk)}
${when('ovIs.micWhy', `<div class="m-scrim m-a-fade" onClick="{{ closeOv }}"></div><div class="rd-center"><div class="m-dlg center m-a-pop" style="max-width:340px"><div class="ic">${S.ms('mic', 24)}</div><h2>Record with your ink</h2><p>Inkstead uses the microphone only while you record. The audio stays in this notebook, on this device.</p><div class="acts">${S.btn('Not now', { kind: 'text', onClick: 'closeOv' })}${S.btn('Continue', { kind: 'text', onClick: 'micAsk' })}</div></div></div>`)}
${when('ovIs.micDenied', `<div class="m-scrim m-a-fade" onClick="{{ closeOv }}"></div><div class="rd-center"><div class="m-dlg center m-a-pop" style="max-width:340px"><div class="ic">${S.ms('mic_off', 24)}</div><h2>Microphone is off for Inkstead</h2><p>Turn it on in Android Settings to record. Everything else keeps working.</p><div class="acts">${S.btn('Close', { kind: 'text', onClick: 'closeOv' })}${S.btn('Open app settings', { kind: 'text', onClick: 'openAppSettings' })}</div></div></div>`)}
${R.ctxMenu([{ label: 'Paste', icon: 'content_paste', key: 'Ctrl+V', onClick: 'ctxDo' }, { label: 'Insert space', icon: 'open_with', onClick: 'ctxDo' }, { label: 'Add text box', icon: 'text_fields', onClick: 'ctxDo' }, { label: 'Add page after', icon: 'note_add', onClick: 'openPaper' }, { gap: true }, { label: 'Select all on page', icon: 'select_all', key: 'Ctrl+A', onClick: 'ctxDo' }], 'inset-inline-start:38%;top:34%')}`;
}

const CSS = `
.nb-bar{position:absolute;inset-inline:0;top:32px;z-index:22;background:var(--m-s)}
.nb-stage{position:absolute;inset:96px 0 0 0;overflow:hidden;background:var(--m-s2)}
.nb-page{position:absolute;inset:0;overflow:hidden}
.rd[data-dev=tablet] .nb-page,.rd[data-dev=tabletP] .nb-page{inset:0 0 0 0}
.rd[data-dev=tabletP] .nb-page{inset:auto;left:50%;top:16px;width:1180px;height:1873px;transform-origin:50% 0;transform:translateX(-50%) scale(.6237);border-radius:24px 24px 0 0;box-shadow:0 1px 3px rgba(0,0,0,.18)}
.nb-caret{position:absolute;bottom:-5px;inset-inline-start:var(--cx,255px);width:10px;height:10px;margin-inline-start:-5px;background:var(--m-s2);transform:rotate(45deg);border-radius:0 0 2px 0}
.nb-art{position:absolute;left:0;top:0;transform-origin:0 0}
.nb-ink{position:absolute;inset:0;z-index:3}
.nb-lbar{position:absolute;left:50%;transform:translateX(-50%);bottom:104px;z-index:31;display:flex;align-items:center;gap:2px;padding:4px 8px;border-radius:28px;background:var(--m-s3);box-shadow:0 6px 18px rgba(10,14,30,.2);white-space:nowrap}
.rp-sep{width:1px;height:24px;background:var(--m-olv);margin:0 6px}
.nb-rec{position:absolute;left:50%;transform:translateX(-50%);top:104px;z-index:31;display:flex;align-items:center;gap:6px;padding:4px 6px 4px 16px;border-radius:28px;background:var(--m-inv);color:var(--m-oninv);font-weight:500;font-variant-numeric:tabular-nums}
.nb-rec .m-ib{color:var(--m-oninv)}
.nb-dot{width:10px;height:10px;border-radius:50%;background:#E5483B}
.nb-lvl{display:flex;align-items:center;gap:2px;margin:0 4px}.nb-lvl i{display:block;width:3px;border-radius:2px;background:var(--m-oninv)}
.nb-find{position:absolute;inset-inline:16px;top:104px;z-index:25;display:flex;flex-direction:column;gap:4px;max-width:560px}
.nb-findn{padding-inline-start:16px}
.nb-ro{position:absolute;inset-inline:16px;top:104px;z-index:25}
.nb-empty .rd-state{background:transparent;top:0;bottom:200px}
.nb-empty{position:absolute;inset:96px 0 0 0;z-index:4;background:var(--m-s)}
.nb-bio{position:absolute;inset-inline:0;bottom:0;z-index:41;background:var(--m-s1);border-radius:28px 28px 0 0;padding:28px 24px 36px;display:flex;flex-direction:column;align-items:center;text-align:center;max-width:560px;margin-inline:auto}
.nb-fp{display:grid;place-items:center;width:84px;height:84px;border-radius:50%;border:0;background:var(--m-pc);color:var(--m-onpc);cursor:pointer;margin-bottom:12px}
.nb-sw{display:flex;gap:8px;flex-wrap:wrap}.nb-sw button{width:40px;height:40px;border-radius:50%;border:0;background:none;padding:4px;cursor:pointer}.nb-sw button i{display:block;width:100%;height:100%;border-radius:50%}.nb-sw button.on{box-shadow:0 0 0 2px var(--m-p)}
.nb-tools{display:grid;grid-template-columns:repeat(auto-fill,minmax(84px,1fr));gap:8px}
.nb-tool{display:flex;flex-direction:column;align-items:center;gap:6px;min-height:76px;padding:10px 4px;border:0;border-radius:16px;background:var(--m-s3);color:var(--m-on);cursor:pointer;font:inherit;font-size:12px;text-align:center}
.nb-thumbs{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-top:14px}
.nb-th{display:flex;flex-direction:column;align-items:center;gap:4px;border:0;background:none;cursor:pointer;color:var(--m-onv);font:inherit;font-size:12px}
.nb-th>span{display:block;width:84px;height:112px;border-radius:8px;background-color:var(--paper,#fff);box-shadow:0 0 0 1px var(--m-olv)}
.nb-th.on>span{box-shadow:0 0 0 3px var(--m-p)}
.nb-paper{display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-bottom:12px}
.nb-pp{display:flex;flex-direction:column;align-items:center;gap:6px;border:0;background:none;cursor:pointer;color:var(--m-onv);font:inherit;font-size:12px}
.nb-pp>span{display:block;width:100%;aspect-ratio:3/4;border-radius:8px;background-color:#fff;box-shadow:0 0 0 1px var(--m-olv)}.nb-pp.on>span{box-shadow:0 0 0 3px var(--m-p)}
.lm[data-eink=on] .nb-lbar,.lm[data-eink=on] .nb-rec{box-shadow:none;border:2px solid #000}
`;

class NotebookAndroid {
  get OVS() { return ['more', 'pen', 'tools', 'panel', 'paper', 'exp', 'versions', 'settings', 'recs', 'lmore', 'notif', 'micWhy', 'micDenied', 'shapes']; }
  get BACK_TO() { return 'Physics 201'; }
  onGrant(k) { if (k === 'mic') this.startRec(); if (k === 'notif') this.toastShow('Recording keeps going with the screen off'); }
  startRec() { clearInterval(this._rec); this.setState({ rec: true, recPaused: false, recS: 0, ov: null }); this._rec = setInterval(() => { if (!this.state.recPaused) this.setState({ recS: (this.state.recS || 0) + 1 }); }, 1000); }
  vals(b) {
    const s = this.state; const st = this.rdState; const stId = st === 'Empty page' ? 'empty' : st === 'Read only' ? 'ro' : st === 'Locked notebook' && !s.unlocked ? 'locked' : st === 'Cannot open' ? 'bad' : '';
    const pg = s.pg || 3; const ink = this.inkVals('nb'); const pt = this.trayVals('nb', { top: 104, bottom: 20, key: 'lec14' });
    const tool = (s.ink && s.ink.tool) || 'fountain';
    const goPg = {}, thC = {}; [1, 2, 3, 4, 5, 6].forEach((n) => { goPg['p' + n] = () => this.setState({ pg: n, ov: null }); thC['p' + n] = n === pg ? 'on' : ''; });
    // Tapping the active pen again opens its card.
    const tapPen = (k) => () => { if (tool === k && this.state.ov !== 'pen') this.setState({ ov: 'pen' }); else this.inkTool(k); };
    ['fountain', 'ballpoint', 'pencil', 'highlighter'].forEach((k) => { pt['set_' + k] = tapPen(k); });
    const pn = s.pnT || 'pages'; const w = s.w == null ? 1 : s.w; const rp = s.rp || 'dim'; const pp = s.pp || 0;
    const sec = s.recS || 0; const mm = Math.floor(sec / 60), ss = sec % 60;
    const micGranted = (s.granted || {}).mic; const micDenied = (s.denied || {}).mic;
    return Object.assign(this.rdVals(), { ink, bar: this.inkBar('nb'), pt,
      pg: { p1: pg === 1, p2: pg === 2, p3: pg === 3 || pg > 3 }, pgN: String(pg), goPg, thC,
      st: { empty: stId === 'empty', ro: stId === 'ro', locked: stId === 'locked', bad: stId === 'bad' }, notRo: stId !== 'ro', stClear: () => this.setState({ st: 'Notebook' }),
      openMore: this.open('more'), openTools: this.open('tools'), openPanel: this.open('panel'), openPaper: this.open('paper'), openExport: this.open('exp'), openVersions: this.open('versions'), openSettings: this.open('settings'), openRecs: this.open('recs'),
      openLassoMore: this.open('lmore'), openFind: () => this.setState({ find: true, ov: null }), findOn: !!s.find, findOff: () => this.setState({ find: false }),
      bmC: (s.bm || {})[pg] ? 'on' : '', bmFlip: () => { const bm = Object.assign({}, s.bm); bm[pg] = !bm[pg]; this.setState({ bm }); this.toastShow(bm[pg] ? 'Page ' + pg + ' bookmarked' : 'Bookmark removed'); },
      penName: { fountain: 'Fountain pen', ballpoint: 'Ballpoint', pencil: 'Pencil', highlighter: 'Highlighter' }[tool] || 'Pen',
      wC: this.cls(['w0', 'w1', 'w2', 'w3'], 'w' + w), wSet: { w0: this.on({ w: 0 }), w1: this.on({ w: 1 }), w2: this.on({ w: 2 }), w3: this.on({ w: 3 }) },
      curveName: ['Natural', 'Firm', 'Soft', 'Custom'][s.curve || 0], curveNext: () => this.setState({ curve: ((s.curve || 0) + 1) % 4 }),
      btnNext: this.toastH('Stylus button: Hold to erase · Tap for lasso · Off'), palmName: ['Medium', 'Large', 'Small'][s.palm || 0], palmNext: () => this.setState({ palm: ((s.palm || 0) + 1) % 3 }),
      holdName: ['Short', 'Long', 'Off'][s.hold || 0], holdNext: () => this.setState({ hold: ((s.hold || 0) + 1) % 3 }),
      dockName: pt.dock === 'float' ? 'Floating' : { bottom: 'Bottom', top: 'Top', left: 'Left', right: 'Right' }[pt.phys], dockNext: () => { const d = ['bottom', 'start', 'end', 'top']; pt['dock_' + d[(d.indexOf(pt.dock) + 1) % 4]](); },
      toolDo: this.toastH('Tool ready on the page'), openShapes: this.open('shapes'), shapeDo: () => { this.setState({ ov: null }); this.toastShow('Shape ready · draw it on the page'); },
      lsC: this.cls(['l0', 'l1', 'l2'], 'l' + (s.ls || 0)), lsSet: { l0: this.on({ ls: 0 }), l1: this.on({ ls: 1 }), l2: this.on({ ls: 2 }) }, shFillC: s.shFill ? 'on' : '', shFill: () => this.setState({ shFill: !s.shFill }),
      wetC: this.cls(['w0', 'w1', 'w2'], 'w' + (s.wet == null ? 1 : s.wet)), wetSet: { w0: this.on({ wet: 0 }), w1: this.on({ wet: 1 }), w2: this.on({ wet: 2 }) },
      heldName: ['Fill within lines', 'Straight line', 'Other eraser', 'Add to selection', 'Remove from selection', 'Keep proportions', 'Snap to angle', 'Off'][s.held || 0], heldNext: () => this.setState({ held: ((s.held || 0) + 1) % 8 }), heldFill: !(s.held || 0),
      gapLabel: (s.gap == null ? 2 : s.gap) + ' mm', gapC: this.cls(['g0', 'g1', 'g2', 'g3', 'g5'], 'g' + (s.gap == null ? 2 : s.gap)), gapSet: { g0: this.on({ gap: 0 }), g1: this.on({ gap: 1 }), g2: this.on({ gap: 2 }), g3: this.on({ gap: 3 }), g5: this.on({ gap: 5 }) },
      flowName: ['Vertical', 'Horizontal', 'Two pages side by side'][s.flow || 0], flowNext: () => this.setState({ flow: ((s.flow || 0) + 1) % 3 }), lassoOn: tool === 'lasso' && !!(s.ink && s.ink.strokes && s.ink.strokes.length) || (tool === 'lasso' && !!s.lassoDemo),
      lassoDo: this.toastH('Done on the selection'), toText: this.toastH('“dU = δQ − δW” copied as text'), makeCard: this.toastH('Card added to Physics 201'), askAi: this.toastH('Ask AI opens with the selection'),
      tipOn: !s.tipSeen && stId === 'empty', tipOff: () => this.setState({ tipSeen: true }),
      recOn: !!s.rec, recTime: mm + ':' + String(ss).padStart(2, '0'), recPauseIc: s.recPaused ? 'play_arrow' : 'pause', recPause: () => this.setState({ recPaused: !s.recPaused }),
      recMark: () => this.toastShow('Moment marked at ' + mm + ':' + String(ss).padStart(2, '0')),
      recStop: () => { clearInterval(this._rec); this.setState({ rec: false, newRec: 'Recording ' + (mm + ':' + String(ss).padStart(2, '0')) }); this.toastShow('Recording saved with this page'); },
      recStart: () => { if (s.rec) return; if (micGranted) this.startRec(); else if (micDenied) this.setState({ ov: 'micDenied' }); else this.setState({ ov: 'micWhy' }); },
      micAsk: () => this.setState({ ov: null, perm: 'mic' }), notifAsk: () => this.setState({ ov: null, perm: 'notif' }), notifLater: () => this.setState({ ov: null }),
      newRec: s.newRec || 'Recording 0:42',
      pnC: this.cls(['pages', 'bm', 'ol', 'ly'], pn), pn: this.is(['pages', 'bm', 'ol', 'ly'], pn), pnT: { pages: this.on({ pnT: 'pages' }), bm: this.on({ pnT: 'bm' }), ol: this.on({ pnT: 'ol' }), ly: this.on({ pnT: 'ly' }) },
      ppC: this.cls(['p0', 'p1', 'p2', 'p3'], 'p' + pp), ppSet: { p0: this.on({ pp: 0 }), p1: this.on({ pp: 1 }), p2: this.on({ pp: 2 }), p3: this.on({ pp: 3 }) },
      addPage: this.toastH('Page 4 added after page 3'),
      rpC: this.cls(['follow', 'dim', 'build', 'off'], rp), rpSet: { follow: this.on({ rp: 'follow' }), dim: this.on({ rp: 'dim' }), build: this.on({ rp: 'build' }), off: this.on({ rp: 'off' }) },
      replay: this.toastH('Replaying with the ink'), importAudio: () => this.setState({ ov: null, pick: 'open' }),
      exportGo: () => this.setState({ ov: null, pick: 'create' }), pickDone: () => { const k = this.state.pick; this.setState({ pick: null }); this.toastShow(k === 'open' ? 'Audio imported. Write along as it plays.' : 'Exported to Files › Inkstead'); },
      restoreV: this.toastH('Page 3 restored from Yesterday 16:40'), lockNb: this.toastH('Locked. Opens with your fingerprint, face or screen lock.'),
      bioOn: !!s.bio, bioOpen: () => this.setState({ bio: true }), bioOff: () => this.setState({ bio: false }), bioOk: () => { this.setState({ bio: false, unlocked: true }); this.toastShow('Unlocked'); },
      present: this.toastH('Presenting the notebook'), sideBySide: this.toastH('Opens next to another note in split screen'),
      aiSum: this.toastH('Summary ready · AI'), makeCards: this.toastH('6 cards drafted · AI'), listen: this.toastH('Listening · AI voice'), ctxDo: this.toastH('Done'),
    });
  }
}

const KEYS = [['Ink', [['Undo', 'Ctrl+Z'], ['Redo', 'Ctrl+Shift+Z'], ['Pen', 'P'], ['Eraser', 'E'], ['Lasso', 'L'], ['Highlighter', 'H']]], ['Pages', [['Add page', 'Ctrl+Shift+N'], ['Next page', 'Page Down'], ['Previous page', 'Page Up'], ['Find in notebook', 'Ctrl+F']]], ['File', [['Export', 'Ctrl+E'], ['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  R.board({ dev, area: 'Notebook', body: body(dev), overlays: overlays(dev), logic: R.classSrc(NotebookAndroid) + '\n  componentWillUnmount() { clearInterval(this._rec); }',
    state: { pg: 3, dock: 'bottom' }, states: ['Notebook', 'Empty page', 'Read only', 'Locked notebook', 'Cannot open'], extraCss: CSS, ink: true, tray: true, back: 'Physics 201', keys: KEYS,
    picker: { kind: 'audio', filter: 'Audio files' }, pickerCreate: { kind: 'pdf', filter: 'Save as PDF', fileName: 'Lecture 14 — Thermodynamics.pdf' },
    share: { title: 'Lecture 14 — Thermodynamics', sub: 'Notebook · 12 pages · PDF', icon: 'stylus_note' } });
}

R.cover('Notebook', [
  { capability: 'Handwritten notebook with real ink: pens, highlighter, eraser, lasso, undo and redo', core: 'ink, canvas', board: 'Notebook', state: 'Notebook', how: 'Pen tray on the page' },
  { capability: 'Pen tray: dock bottom / side / top, collapse, colours, draw with finger', core: 'ink', board: 'Notebook', state: 'Notebook', how: 'Tray; All tools › Toolbar position' },
  { capability: 'Pen options: width, opacity, colour, pressure curve', core: 'ink (stroke style), pressure', board: 'Notebook', state: 'Notebook', how: 'Tap the active pen › pen sheet' },
  { capability: 'Wet ink (Dry / Medium / Wet) and paper texture', core: 'watercolor, ink', board: 'Notebook', state: 'Notebook', how: 'Pen sheet › Wetness, Paper texture' },
  { capability: 'Held finger map: 8 behaviours, fill within lines and close gaps up to 0 to 5 mm', core: 'fill', board: 'Notebook', state: 'Notebook', how: 'Pen sheet › Held finger › Fill within lines › Close gaps up to' },
  { capability: 'Stylus button, palm rejection decided in core, hold to shape', core: 'touch (arbiter), shapes', board: 'Notebook', state: 'Notebook', how: 'Pen sheet › Stylus' },
  { capability: 'Shapes: basic, lines and marks, line style Solid / Dashed / Dotted, fill', core: 'shapes, canvas', board: 'Notebook', state: 'Notebook', how: 'More › All tools › Shapes' },
  { capability: 'All tools: ruler, set square, protractor, insert space, tidy, reflow, fill, text, sticky, photo, table, live math, scan', core: 'canvas (aids, tidy), fill', board: 'Notebook', state: 'Notebook', how: 'More › All tools' },
  { capability: 'Pages, bookmarks, outline and layers', core: 'ink (layers), paper', board: 'Notebook', state: 'Notebook', how: 'Pages panel (tablet side, phone More › Pages)' },
  { capability: 'Add page: paper, colour, size, endless page, use for new pages', core: 'paper', board: 'Notebook', state: 'Notebook', how: 'More › Add page' },
  { capability: 'Notebook settings: new pages get, reading direction, page flow, open in read mode, live math', core: 'paper, pageflow, livemath', board: 'Notebook', state: 'Notebook', how: 'More › Notebook settings › Page flow Vertical / Horizontal / Two pages' },
  { capability: 'Lasso: look up, translate, math on selection, tidy, move to page or layer, copy as text, make a card', core: 'canvas, recognize', board: 'Notebook', state: 'Notebook', how: 'Lasso a stroke › selection bar and More' },
  { capability: 'Audio recording synced with ink, replay modes, background recording notification', core: 'audio, speech', board: 'Notebook', state: 'Notebook', how: 'Record; More › Recordings (microphone and notification permissions)' },
  { capability: 'Export PDF / PNG / Markdown through the system picker; Share', core: 'export', board: 'Notebook', state: 'Notebook', how: 'More › Export…, Share' },
  { capability: 'Version history and page restore', core: 'versions', board: 'Notebook', state: 'Notebook', how: 'More › Version history' },
  { capability: 'Lock this notebook (Android Keystore, BiometricPrompt)', core: 'notebookaccess, keystore, biometricprompt', board: 'Notebook', state: 'Locked notebook', how: 'More › Lock this notebook; screen prop Locked notebook' },
  { capability: 'Empty page, read only and cannot open states', core: 'ink', board: 'Notebook', state: 'Empty page', how: 'Screen prop' },
  { capability: 'AI summary, cards and listen, labelled AI, can be turned off', core: 'ai', board: 'Notebook', state: 'Notebook', how: 'More › AI section' },
]);

module.exports = { CSS };
