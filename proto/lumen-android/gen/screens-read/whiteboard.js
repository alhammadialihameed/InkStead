// SPDX-License-Identifier: GPL-3.0-or-later
// Whiteboard on Android. The same "Thesis plan" board as Apple (frames, sticky notes, shapes, text, a photo
// placeholder, straight / elbow / curved connectors with labels, real ink). Android chrome: top app bar, an M3
// Expressive floating toolbar for board tools (Select, Draw, Sticky note, Shape, Connector, Add), the shared pen
// tray while drawing, a selection toolbar, zoom control and minimap, Copy as Mermaid, export through the system
// picker, Share, Add photo through the system photo picker (no permission needed), ChromeOS mouse wheel zoom,
// Ctrl shortcuts and right-click menu. The canvas is content and stays left to right in Arabic.
'use strict';
const R = require('../../kit-extra/read');
const P = require('../../kit/paths');
const K = require(P.LUMEN_KIT + '/ink');
const { S, when, each } = R;
const A = R.apple('ink/whiteboard');
const WW = 2000, WH = 1300;

const STK = { yellow: '#FBE38E', blue: '#BFD7FF', green: '#C8EBC4', pink: '#F8C9D8', orange: '#FDD3AE', purple: '#DCCCF7' };

function canvas(dev) {
  const objs = `<sc-for list="{{ items }}" as="o" hint-placeholder-count="0"><div class="wb-obj {{ o.cls }}" style="{{ o.style }}" onPointerDown="{{ o.grab }}" onPointerMove="{{ o.move }}" onPointerUp="{{ o.up }}" onPointerCancel="{{ o.up }}" onContextMenu="{{ o.ctx }}">
${when('o.isFrame', '<div class="wb-frame"><span class="wb-ftab">{{ o.text }}</span></div>')}
${when('o.isSticky', '<div class="wb-sticky" style="{{ o.bg }}"><span class="hand">{{ o.text }}</span></div>')}
${when('o.isShape', `<svg class="wb-shape" width="100%" height="100%" sc-camel-view-box="{{ o.vb }}" preserveAspectRatio="none" aria-hidden="true"><path sc-camel-d="{{ o.path }}"/></svg><div class="wb-stext">{{ o.text }}</div>`)}
${when('o.isText', '<div class="wb-text">{{ o.text }}</div>')}
${when('o.isImage', `<div class="wb-img">${S.ms('image', 34)}<span>{{ o.text }}</span><small>Tap to choose a photo</small></div>`)}
</div></sc-for>`;
  const cons = `<svg width="${WW}" height="${WH}" style="position:absolute;left:0;top:0;overflow:visible" aria-hidden="true"><defs><marker id="wbArrA" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M1 1L9 5L1 9" fill="none" stroke="var(--m-onv)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></marker></defs>
<sc-for list="{{ lines }}" as="l" hint-placeholder-count="0"><path sc-camel-d="{{ l.d }}" class="wb-hit" onPointerDown="{{ l.pick }}"/><path sc-camel-d="{{ l.d }}" class="wb-con {{ l.cls }}" marker-end="url(#wbArrA)"/></sc-for></svg>
<sc-for list="{{ lines }}" as="l" hint-placeholder-count="0">${when('l.hasLabel', '<span class="wb-clabel no-tr" translate="no" style="{{ l.lstyle }}">{{ l.label }}</span>')}</sc-for>`;
  return `<div class="wb-vp {{ vpCls }}" onPointerDown="{{ bgDown }}" onPointerMove="{{ bgMove }}" onPointerUp="{{ bgUp }}" onPointerCancel="{{ bgUp }}" onWheel="{{ bgWheel }}" onContextMenu="{{ openCtx }}" aria-label="Board">
<div class="wb-world no-mirror" style="width:${WW}px;height:${WH}px;{{ worldStyle }}">${cons}${objs}
<div class="wb-inkl" style="width:${WW}px;height:${WH}px;{{ inkPE }}" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(WW, WH, 'ink')}</div></div>
${when('empty', `<div class="wb-empty">${R.stateView({ icon: 'dashboard', title: 'An empty board', text: 'Add a sticky note, a shape or write anywhere. Pinch to zoom, drag with two fingers to move around.', actions: [{ label: 'Sticky note', icon: 'sticky_note_2', onClick: 'addSticky' }] })}</div>`)}</div>`;
}

function body(dev) {
  const phone = dev === 'phone';
  const acts = phone ? [{ icon: 'undo', label: 'Undo', onClick: 'undo' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }]
    : [{ icon: 'undo', label: 'Undo', onClick: 'undo' }, { icon: 'redo', label: 'Redo', onClick: 'redo' }, { sep: true }, { icon: 'map', label: 'Minimap', onClick: 'flipMap', on: 'mapC' }, { icon: 'share', label: 'Share', onClick: 'openShare' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }];
  const bar = `<div class="wb-top">${S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'Thesis plan', sub: 'Whiteboard · {{ zoomLabel }}', actions: acts })}</div>`;
  const tb = (icon, label, k) => `<button class="wb-tbtn {{ modeC.${k} }}" aria-label="${label}" onClick="{{ setMode.${k} }}">${S.ms(icon, 24)}</button>`;
  const tools = `<div class="wb-ftb m-a-rise" role="toolbar" aria-label="Board tools">${tb('arrow_selector_tool', 'Select and move', 'select')}${tb('stylus', 'Draw', 'ink')}${tb('sticky_note_2', 'Sticky note', 'sticky')}${tb('shapes', 'Shape', 'shape')}${tb('arrow_right_alt', 'Connector', 'conn')}<span class="wb-sep"></span><button class="wb-tbtn wb-add" aria-label="Add text, frame or photo" onClick="{{ openAdd }}">${S.ms('add', 26)}</button></div>`;
  const tray = when('modeIs.ink', S.trayDock({ v: 'pt', dev: phone ? 'phone' : 'tablet', kinds: phone ? ['fountain', 'highlighter', 'eraser', 'lasso'] : ['fountain', 'ballpoint', 'highlighter', 'eraser', 'lasso'], colors: phone ? ['a', 'r'] : ['a', 'r', 'b', 'n'], more: false }));
  const sel = when('selOn', `<div class="wb-selbar m-a-pop" style="{{ barStyle }}" role="toolbar" aria-label="Selection">${when('selSticky', `${['yellow', 'blue', 'green', 'pink'].map((c) => `<button class="wb-dot {{ colC.${c} }}" style="background:${STK[c]}" aria-label="${c[0].toUpperCase() + c.slice(1)}" onClick="{{ setCol.${c} }}"></button>`).join('')}<span class="wb-sep"></span>`)}${S.ib('edit', 'Edit text', { onClick: 'editSel' })}${S.ib('arrow_right_alt', 'Connect to another note', { onClick: 'connectSel' })}${S.ib('content_copy', 'Duplicate', { onClick: 'dupSel' })}${S.ib('delete', 'Delete', { onClick: 'delSel' })}</div>`);
  const selCon = when('selConOn', `<div class="wb-selbar m-a-pop" style="{{ barStyle }}" role="toolbar" aria-label="Connector">${S.bgroup([{ label: 'Straight', cls: '{{ cs.straight }}', onClick: 'setCs.straight' }, { label: 'Elbow', cls: '{{ cs.elbow }}', onClick: 'setCs.elbow' }, { label: 'Curved', cls: '{{ cs.curved }}', onClick: 'setCs.curved' }], { connected: true, size: 's' })}<span class="wb-sep"></span>${S.btn('yes', { kind: 'text', size: 's', onClick: 'lbl.yes' })}${S.btn('no', { kind: 'text', size: 's', onClick: 'lbl.no' })}${S.ib('delete', 'Delete connector', { onClick: 'delSel' })}</div>`);
  const zoom = `<div class="wb-zoom" aria-label="Zoom">${S.ib('remove', 'Zoom out', { onClick: 'zoomOut' })}<button class="wb-zl" onClick="{{ fit }}" aria-label="Fit the board"><span class="no-tr" translate="no">{{ zoomLabel }}</span></button>${S.ib('add', 'Zoom in', { onClick: 'zoomIn' })}</div>`;
  const map = when('mapOn', `<div class="wb-map" role="button" aria-label="Minimap: tap to jump" onClick="{{ mapJump }}">${A.OBJS.map((o) => `<i style="left:${(o.x / WW * 180).toFixed(1)}px;top:${(o.y / WH * 117).toFixed(1)}px;width:${Math.max(3, o.w / WW * 180).toFixed(1)}px;height:${Math.max(3, o.h / WH * 117).toFixed(1)}px;${o.kind === 'frame' ? 'border:1px dashed var(--m-onv)' : `background:${o.kind === 'sticky' ? STK[o.color] : 'var(--m-onv)'};opacity:${o.kind === 'sticky' ? 1 : 0.35}`}"></i>`).join('')}<b style="{{ vpBox }}"></b></div>`);
  const hint = when('hasHint', `<div class="wb-hint m-a-rise" role="status"><span>{{ hint }}</span>${S.btn('Done', { kind: 'text', size: 's', onClick: 'cancelMode' })}</div>`);
  return `${canvas(dev)}${S.statusBar(phone)}${bar}${map}${zoom}${hint}${sel}${selCon}${tray}${tools}${phone ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const add = S.menu([{ label: 'Sticky note', icon: 'sticky_note_2', onClick: 'addSticky' }, { label: 'Shape', icon: 'shapes', onClick: 'addShape' }, { label: 'Text', icon: 'title', onClick: 'addText' }, { label: 'Frame', icon: 'crop_free', onClick: 'addFrame' }, { label: 'Photo…', icon: 'add_photo_alternate', onClick: 'addPhoto' }, { label: 'Note or file…', icon: 'note_stack', onClick: 'addFile' }], { cls: 'm-a-pop', style: 'position:absolute;left:50%;bottom:96px;transform:translateX(-50%);z-index:45;width:240px' });
  const more = S.menu([{ label: 'Copy as Mermaid', icon: 'account_tree', onClick: 'openMer' }, { label: 'Export…', icon: 'file_save', onClick: 'openExp' }, { label: 'Add to a notebook', icon: 'book_2', onClick: 'toNb' }, { label: 'Present frames', icon: 'slideshow', onClick: 'present' }, { gap: true }, { head: 'Background' }, { label: 'Dots', on: 'bgC.dots', onClick: 'setBg.dots' }, { label: 'Grid', on: 'bgC.grid', onClick: 'setBg.grid' }, { label: 'Plain', on: 'bgC.plain', onClick: 'setBg.plain' }, { gap: true }, { label: 'Clear the board', icon: 'delete_sweep', danger: true, onClick: 'askClear' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:260px' });
  const mer = R.sheet(dev, { title: 'Copy as Mermaid', onDismiss: 'closeOv', w: 520, body: `<div style="padding:0 16px 18px"><p class="m-bodyM m-v" style="margin:0 4px 10px">Notes, shapes and connectors as a Mermaid flowchart. Paste into a note to render it.</p><pre class="wb-code no-tr" translate="no" dir="ltr">${['flowchart LR', '  s1["Is the Carnot bound tight for a tiny engine?"]', '  s2["Setup: optical trap, one bead"]', '  s3["Data: 10^5 cycles per run"]', '  d1{"Enough data?"}', '  s4["Analysis: fluctuating work"]', '  e1(["Write chapter 4"])', '  s1 --> s2 --> s3 --> d1', '  d1 -- yes --> s4', '  s4 -- no --> s2', '  d1 --> e1 --> s5["Figures by Jan 20"]'].map((l, i) => `<span class="ln">${i + 1}</span>${l.replace(/</g, '&lt;')}`).join('\n')}</pre><div class="sd-hb">${S.btn('Copy', { icon: 'content_copy', onClick: 'copyMer' })}${S.btn('Insert in a note', { kind: 'tonal', onClick: 'toNote' })}</div></div>` });
  const exp = R.sheet(dev, { title: 'Export board', onDismiss: 'closeOv', w: 420, body: `<div style="padding:0 16px 18px"><div class="m-chips" style="margin-bottom:12px">${['PNG image', 'PDF', 'SVG'].map((t, i) => S.chip(t, { on: `exC.e${i}`, onClick: `exSet.e${i}` })).join('')}</div><div class="m-titleS" style="margin:6px 4px 8px">Area</div>${S.bgroup([{ label: 'Whole board', cls: '{{ eaC.board }}', onClick: 'eaSet.board' }, { label: 'This view', cls: '{{ eaC.view }}', onClick: 'eaSet.view' }, { label: 'Frame', cls: '{{ eaC.frame }}', onClick: 'eaSet.frame' }], { connected: true, size: 's' })}${S.list([{ title: 'Include background', toggle: true }])}<div class="sd-hb">${S.btn('Save to Files', { icon: 'folder_open', onClick: 'exportGo' })}${S.btn('Share', { kind: 'tonal', icon: 'share', onClick: 'openShare' })}</div></div>` });
  const clear = R.modal({ icon: 'delete_sweep', title: 'Clear the whole board?', text: 'Removes every note, shape and stroke. Undo brings them back.', actions: [{ label: 'Cancel', onClick: 'closeOv' }, { label: 'Clear', onClick: 'doClear' }] });
  const photo = `<div class="m-scrim m-a-fade" onClick="{{ closeOv }}"></div>${R.sheet(dev, { title: 'Select a photo', onDismiss: 'closeOv', w: 440, body: `<div style="padding:0 16px 18px"><p class="m-bodyS m-v" style="margin:0 4px 10px">Android photo picker · Inkstead only sees the photo you pick</p><div class="wb-pp">${['#BFD3E6', '#E8D7C3', '#C9DCC4', '#D9CBE8', '#F0D2C6', '#C4D4E4'].map((c, i) => `<button class="wb-ppi" style="background:linear-gradient(160deg,${c},#F3F1EC)" aria-label="Photo ${i + 1}" onClick="{{ photoPick }}">${S.ms('image', 28)}</button>`).join('')}</div></div>` })}`;
  return `${when('ovIs.add', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${add}`)}${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.mer', mer)}${when('ovIs.exp', exp)}${when('ovIs.clear', clear)}${when('ovIs.photo', photo)}
${R.ctxMenu([{ label: 'Paste', icon: 'content_paste', key: 'Ctrl+V', onClick: 'ctxDone' }, { label: 'Sticky note here', icon: 'sticky_note_2', onClick: 'addSticky' }, { label: 'Select all', icon: 'select_all', key: 'Ctrl+A', onClick: 'ctxDone' }, { gap: true }, { label: 'Fit the board', icon: 'fit_screen', key: 'Ctrl+0', onClick: 'fit' }], 'inset-inline-start:45%;top:40%')}`;
}

const CSS = K.INK_CSS ? '' : '';
const WCSS = `
.wb-vp{position:absolute;inset:0;overflow:hidden;touch-action:none;background-color:var(--m-s)}
.wb-vp.bg-dots{background-image:radial-gradient(circle,color-mix(in srgb,var(--m-onv) 32%,transparent) 1.2px,transparent 1.4px);background-size:24px 24px}
.wb-vp.bg-grid{background-image:linear-gradient(color-mix(in srgb,var(--m-onv) 14%,transparent) 1px,transparent 1px),linear-gradient(90deg,color-mix(in srgb,var(--m-onv) 14%,transparent) 1px,transparent 1px);background-size:32px 32px}
.wb-world{position:absolute;left:0;top:0;transform-origin:0 0;will-change:transform}
.wb-inkl{position:absolute;left:0;top:0}
.wb-obj{position:absolute;touch-action:none;cursor:grab;user-select:none}
.mode-ink .wb-obj{pointer-events:none}
.wb-obj.sel{outline:3px solid var(--m-p);outline-offset:5px;border-radius:8px}
.wb-obj.from{outline:3px dashed var(--m-p);outline-offset:6px}
.wb-sticky{position:absolute;inset:0;padding:16px 18px;border-radius:6px;box-shadow:0 1px 2px rgba(0,0,0,.12),0 14px 22px -14px rgba(0,0,0,.45);color:#2E2A1E;font-size:27px;line-height:1.1;overflow:hidden}
.wb-shape{position:absolute;inset:0;overflow:visible}.wb-shape path{fill:var(--m-s1);stroke:var(--m-on);stroke-width:2.4}
.wb-stext{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;text-align:center;padding:0 30px;font-weight:600;font-size:21px;line-height:1.2}
.wb-text{position:absolute;inset:0;display:flex;align-items:center;font-weight:600;font-size:24px}
.wb-frame{position:absolute;inset:0;border:2px dashed color-mix(in srgb,var(--m-onv) 50%,transparent);border-radius:28px;background:color-mix(in srgb,var(--m-s3) 45%,transparent)}
.wb-ftab{position:absolute;left:20px;top:-18px;height:34px;padding:0 16px;border-radius:17px;background:var(--m-on);color:var(--m-s);font-weight:600;font-size:16px;line-height:34px}
.wb-img{position:absolute;inset:0;border-radius:16px;background:linear-gradient(160deg,#BFD3E6,#E9EEF4);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:6px;color:#3E5670;font-weight:600;font-size:17px}.wb-img small{font-weight:500;font-size:13px;opacity:.8}
.wb-con{fill:none;stroke:var(--m-onv);stroke-width:2.2;stroke-linecap:round;pointer-events:none}.wb-con.sel{stroke:var(--m-p);stroke-width:3.2}
.wb-hit{fill:none;stroke:transparent;stroke-width:18;pointer-events:stroke;cursor:pointer}
.wb-clabel{position:absolute;transform:translate(-50%,-50%);padding:2px 10px;border-radius:10px;background:var(--m-s);box-shadow:0 0 0 1px var(--m-olv);font-weight:600;font-size:15px;color:var(--m-onv);pointer-events:none}
.wb-top{position:absolute;inset-inline:0;top:32px;z-index:20}.wb-top .m-tab{background:color-mix(in srgb,var(--m-s) 92%,transparent)}
.wb-ftb{position:absolute;left:50%;bottom:22px;transform:translateX(-50%);z-index:31;display:flex;align-items:center;gap:4px;padding:6px;border-radius:32px;background:var(--m-pc);box-shadow:0 6px 20px rgba(10,14,30,.2)}
.rd[data-dev=phone] .wb-ftb{bottom:30px}
.wb-tbtn{width:52px;height:52px;border:0;border-radius:26px;background:none;color:var(--m-onpc);display:grid;place-items:center;cursor:pointer;transition:border-radius .2s,background .2s}
.wb-tbtn.on{background:var(--m-p);color:var(--m-onp);border-radius:16px}
.wb-add{background:var(--m-p);color:var(--m-onp);border-radius:16px}
.wb-sep{width:1px;height:28px;background:color-mix(in srgb,currentColor 25%,transparent);margin:0 4px}
.wb-selbar{position:absolute;transform:translateX(-50%);z-index:32;display:flex;align-items:center;gap:2px;padding:4px 8px;border-radius:28px;background:var(--m-s3);box-shadow:0 6px 18px rgba(10,14,30,.2);white-space:nowrap}
.wb-dot{width:28px;height:28px;margin:0 3px;border:0;border-radius:50%;box-shadow:inset 0 0 0 1px rgba(0,0,0,.15);cursor:pointer}.wb-dot.on{box-shadow:inset 0 0 0 1px rgba(0,0,0,.15),0 0 0 2px var(--m-s3),0 0 0 4px var(--m-p)}
.wb-zoom{position:absolute;inset-inline-end:16px;bottom:24px;z-index:28;display:flex;align-items:center;padding:2px;border-radius:24px;background:var(--m-s2);box-shadow:0 2px 8px rgba(10,14,30,.14)}
.rd[data-dev=phone] .wb-zoom{bottom:auto;top:104px;inset-inline-end:12px}
.wb-zl{min-width:56px;height:40px;border:0;background:none;color:var(--m-on);font-weight:600;font-size:14px;cursor:pointer;font-variant-numeric:tabular-nums}
.wb-map{position:absolute;inset-inline-end:16px;bottom:84px;z-index:28;width:180px;height:117px;padding:8px;border-radius:20px;background:var(--m-s2);box-shadow:0 2px 8px rgba(10,14,30,.14);cursor:pointer}
.an .wb-map{transform-origin:100% 100%;animation:wb-mapin 200ms cubic-bezier(.05,.7,.1,1) backwards}.lm[dir=rtl] .wb-map{transform-origin:0 100%}
@keyframes wb-mapin{from{opacity:0;transform:scale(.6)}}
.an[data-motion=reduced] .wb-map{animation:m-fade 150ms linear backwards}.an[data-eink=on] .wb-map{animation:none}
.wb-map i{position:absolute;border-radius:2px;margin:8px}.wb-map b{position:absolute;margin:8px;border:1.5px solid var(--m-p);border-radius:3px;background:color-mix(in srgb,var(--m-p) 10%,transparent)}
.wb-hint{position:absolute;left:50%;transform:translateX(-50%);bottom:96px;z-index:29;display:flex;align-items:center;gap:8px;padding:4px 6px 4px 16px;border-radius:24px;background:var(--m-ivs,#2F3036);color:var(--m-ivon,#F1F0F7);white-space:nowrap;font-size:14px}
.wb-empty{position:absolute;inset:120px 0 120px;z-index:5}
.wb-code{background:var(--m-s2);border-radius:16px;padding:14px 16px;font:500 13px/1.6 ui-monospace,monospace;white-space:pre;overflow:auto;max-height:300px;margin:0}.wb-code .ln{display:inline-block;width:24px;color:var(--m-onv)}
.wb-pp{display:grid;grid-template-columns:repeat(3,1fr);gap:6px}.wb-ppi{aspect-ratio:1;border:0;border-radius:12px;display:grid;place-items:center;color:#3E5670;cursor:pointer}
.sd-hb{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px}
.lm[data-eink=on] .wb-ftb,.lm[data-eink=on] .wb-selbar,.lm[data-eink=on] .wb-zoom,.lm[data-eink=on] .wb-map{background:#fff;box-shadow:none;border:2px solid #000}
.lm[data-eink=on] .wb-tbtn.on,.lm[data-eink=on] .wb-add{background:#000;color:#fff}
`;

class WhiteboardAndroid {
  get OVS() { return ['add', 'more', 'mer', 'exp', 'clear', 'photo']; }
  get BACK_TO() { return 'Thesis'; }
  get OBJS0() { return __OBJS__; }
  // The Apple board's real ink under the text label: lens, laser and bead (same strokes, Android ink surface).
  componentDidMount() { const strokes = __SEED__; this._inkSet({ strokes, n: strokes.reduce((m, s) => Math.max(m, s.id), 1) + 1 }); }
  get CONS0() { return __CONS__; }
  get STK() { return __STK__; }
  board() { const s = this.state; return { objs: s.objs || this.OBJS0, cons: s.cons || this.CONS0 }; }
  view() { const s = this.state; return { z: s.z == null ? __Z0__ : s.z, ox: s.ox == null ? __OX0__ : s.ox, oy: s.oy == null ? __OY0__ : s.oy }; }
  wpt(e) { const r = e.currentTarget.closest('.wb-vp').getBoundingClientRect(); const v = this.view(); const k = r.width / e.currentTarget.closest('.wb-vp').offsetWidth || 1; return { x: ((e.clientX - r.left) / k - v.ox) / v.z, y: ((e.clientY - r.top) / k - v.oy) / v.z }; }
  push() { const b = this.board(); this._undo = (this._undo || []).concat([JSON.stringify(b)]).slice(-30); this._redo = []; }
  setBoard(objs, cons) { this.push(); this.setState({ objs, cons: cons || this.board().cons }); }
  bgDown(e) {
    const s = this.state; const mode = s.mode || 'select'; if (mode === 'ink') return; const p = this.wpt(e); const b = this.board();
    if (mode === 'sticky' || mode === 'shape') { const id = 'n' + Date.now(); const o = mode === 'sticky' ? { id, kind: 'sticky', x: p.x - 110, y: p.y - 85, w: 220, h: 170, color: s.stk || 'yellow', text: 'New note' } : { id, kind: 'shape', shape: 'rect', x: p.x - 110, y: p.y - 60, w: 220, h: 120, text: 'Shape' }; this.setBoard(b.objs.concat([o])); this.setState({ sel: id, selCon: null, mode: 'select' }); return; }
    this._pan = { x: e.clientX, y: e.clientY, v: this.view() }; this.setState({ sel: null, selCon: null, from: null });
  }
  bgMove(e) { if (!this._pan) return; const k = this.scaleK(e); const p = this._pan; this.setState({ ox: p.v.ox + (e.clientX - p.x) / k, oy: p.v.oy + (e.clientY - p.y) / k }); }
  bgUp() { this._pan = null; this._drag = null; }
  scaleK(e) { const vp = e.currentTarget.closest('.wb-vp') || e.currentTarget; return vp.getBoundingClientRect().width / vp.offsetWidth || 1; }
  zoomBy(f) { const v = this.view(); const z = Math.max(0.25, Math.min(2.5, v.z * f)); const cx = __VW__ / 2, cy = __VH__ / 2; this.setState({ z, ox: cx - (cx - v.ox) * z / v.z, oy: cy - (cy - v.oy) * z / v.z }); }
  objGrab(o) { return (e) => { e.stopPropagation(); const s = this.state; if ((s.mode || 'select') === 'conn' || s.from) { if (s.from && s.from !== o.id) { const b = this.board(); this.setBoard(b.objs, b.cons.concat([{ id: 'c' + Date.now(), a: s.from, b: o.id, style: s.cstyle || 'curved', label: '' }])); this.setState({ from: null, mode: 'select', selCon: null }); this.toastShow('Connected'); } else this.setState({ from: o.id }); return; } this._drag = { id: o.id, x: e.clientX, y: e.clientY, ox: o.x, oy: o.y, k: this.scaleK(e), moved: false }; this.setState({ sel: o.id, selCon: null }); }; }
  objMove(e) { const d = this._drag; if (!d) return; e.stopPropagation(); const v = this.view(); const dx = (e.clientX - d.x) / d.k / v.z, dy = (e.clientY - d.y) / d.k / v.z; if (!d.moved && Math.abs(dx) + Math.abs(dy) < 3) return; if (!d.moved) { this.push(); d.moved = true; } const objs = this.board().objs.map((o) => (o.id === d.id ? Object.assign({}, o, { x: Math.round(d.ox + dx), y: Math.round(d.oy + dy) }) : o)); this.setState({ objs }); }
  conPath(c, objs) {
    const a = objs.find((o) => o.id === c.a), b = objs.find((o) => o.id === c.b); if (!a || !b) return null;
    const ac = [a.x + a.w / 2, a.y + a.h / 2], bc = [b.x + b.w / 2, b.y + b.h / 2]; const horiz = Math.abs(bc[0] - ac[0]) > Math.abs(bc[1] - ac[1]);
    const pa = horiz ? [bc[0] > ac[0] ? a.x + a.w : a.x, ac[1]] : [ac[0], bc[1] > ac[1] ? a.y + a.h : a.y];
    const pb = horiz ? [bc[0] > ac[0] ? b.x - 6 : b.x + b.w + 6, bc[1]] : [bc[0], bc[1] > ac[1] ? b.y - 6 : b.y + b.h + 6];
    let d; if (c.style === 'straight') d = `M${pa[0]} ${pa[1]}L${pb[0]} ${pb[1]}`;
    else if (c.style === 'elbow') { const m = horiz ? (pa[0] + pb[0]) / 2 : (pa[1] + pb[1]) / 2; d = horiz ? `M${pa[0]} ${pa[1]}H${m}V${pb[1]}H${pb[0]}` : `M${pa[0]} ${pa[1]}V${m}H${pb[0]}V${pb[1]}`; }
    else { const k = horiz ? Math.abs(pb[0] - pa[0]) / 2 : Math.abs(pb[1] - pa[1]) / 2; d = horiz ? `M${pa[0]} ${pa[1]}C${pa[0] + Math.sign(pb[0] - pa[0]) * k} ${pa[1]} ${pb[0] - Math.sign(pb[0] - pa[0]) * k} ${pb[1]} ${pb[0]} ${pb[1]}` : `M${pa[0]} ${pa[1]}C${pa[0]} ${pa[1] + Math.sign(pb[1] - pa[1]) * k} ${pb[0]} ${pb[1] - Math.sign(pb[1] - pa[1]) * k} ${pb[0]} ${pb[1]}`; }
    return { d, mx: (pa[0] + pb[0]) / 2, my: (pa[1] + pb[1]) / 2 };
  }
  vals(b) {
    const s = this.state; const dev = s.dev; const B = this.board(); const v = this.view(); const mode = s.mode || 'select'; const empty = this.props.screen === 'Empty board';
    const objs = empty ? [] : B.objs; const cons = empty ? [] : B.cons;
    const ink = this.inkVals('wb'); const pt = this.trayVals('wb', { top: 104, bottom: 92, key: 'thesisplan' }); if (empty) { ink.under = []; ink.over = []; }
    const items = objs.map((o) => {
      const sh = o.shape === 'diamond' ? `M${o.w / 2} 2L${o.w - 2} ${o.h / 2}L${o.w / 2} ${o.h - 2}L2 ${o.h / 2}Z` : o.shape === 'ellipse' ? `M2 ${o.h / 2}A${o.w / 2 - 2} ${o.h / 2 - 2} 0 1 0 ${o.w - 2} ${o.h / 2}A${o.w / 2 - 2} ${o.h / 2 - 2} 0 1 0 2 ${o.h / 2}Z` : `M16 2H${o.w - 16}Q${o.w - 2} 2 ${o.w - 2} 16V${o.h - 16}Q${o.w - 2} ${o.h - 2} ${o.w - 16} ${o.h - 2}H16Q2 ${o.h - 2} 2 ${o.h - 16}V16Q2 2 16 2Z`;
      return { cls: (o.id === s.sel ? 'sel ' : '') + (o.id === s.from ? 'from ' : '') + 'k-' + o.kind, style: `left:${o.x}px;top:${o.y}px;width:${o.w}px;height:${o.h}px;z-index:${o.kind === 'frame' ? 0 : 2}`,
        isFrame: o.kind === 'frame', isSticky: o.kind === 'sticky', isShape: o.kind === 'shape', isText: o.kind === 'text', isImage: o.kind === 'image', text: o.text, bg: `background:${this.STK[o.color] || '#FBE38E'}`,
        vb: `0 0 ${o.w} ${o.h}`, path: sh, grab: this.objGrab(o), move: (e) => this.objMove(e), up: () => { this._drag = null; }, ctx: (e) => { if (e && e.preventDefault) e.preventDefault(); this.setState({ sel: o.id, ctx: true }); } };
    });
    const lines = cons.map((c) => { const p = this.conPath(c, objs); if (!p) return null; return { d: p.d, cls: c.id === s.selCon ? 'sel' : '', pick: (e) => { e.stopPropagation(); this.setState({ selCon: c.id, sel: null }); }, hasLabel: !!c.label, label: c.label, lstyle: `left:${p.mx}px;top:${p.my}px` }; }).filter(Boolean);
    const so = objs.find((o) => o.id === s.sel); const sc = cons.find((c) => c.id === s.selCon);
    let barStyle = 'left:50%;top:110px';
    if (so) barStyle = `left:${Math.round(Math.min(__VW__ - 180, Math.max(180, (so.x + so.w / 2) * v.z + v.ox)))}px;top:${Math.round(Math.max(104, (so.y) * v.z + v.oy - 70))}px`;
    else if (sc) { const p = this.conPath(sc, objs); if (p) barStyle = `left:${Math.round(Math.min(__VW__ - 200, Math.max(200, p.mx * v.z + v.ox)))}px;top:${Math.round(Math.max(104, p.my * v.z + v.oy - 70))}px`; }
    const setSel = (patch) => { if (!so) return; this.setBoard(objs.map((o) => (o.id === so.id ? Object.assign({}, o, patch) : o))); };
    const setCon = (patch) => { if (!sc) return; this.setBoard(objs, cons.map((c) => (c.id === sc.id ? Object.assign({}, c, patch) : c))); };
    const modes = ['select', 'ink', 'sticky', 'shape', 'conn']; const setMode = {}; modes.forEach((m) => { setMode[m] = () => this.setState({ mode: m, sel: null, selCon: null, from: null, ov: null }); });
    const bg = s.bg || 'dots'; const ex = s.ex || 0; const ea = s.ea || 'board';
    const hints = { sticky: 'Tap the board to place a sticky note', shape: 'Tap the board to place a shape', conn: s.from ? 'Now tap the note to connect to' : 'Tap the first note' };
    const z = v.z; const vw = __VW__, vh = __VH__;
    return Object.assign(this.rdVals(), {
      ink, pt, items, lines, empty, worldStyle: `transform:translate(${v.ox}px,${v.oy}px) scale(${z})`, vpCls: `mode-${mode} bg-${bg}`, inkPE: mode === 'ink' ? 'pointer-events:auto' : 'pointer-events:none',
      bgDown: (e) => this.bgDown(e), bgMove: (e) => this.bgMove(e), bgUp: () => this.bgUp(), bgWheel: (e) => { if (e.ctrlKey || e.metaKey) { e.preventDefault(); this.zoomBy(e.deltaY < 0 ? 1.1 : 0.9); } else this.setState({ ox: v.ox - e.deltaX, oy: v.oy - e.deltaY }); },
      zoomLabel: Math.round(z * 100) + '%', zoomIn: () => this.zoomBy(1.25), zoomOut: () => this.zoomBy(0.8), fit: () => this.setState({ z: __Z0__, ox: __OX0__, oy: __OY0__, ctx: false }),
      modeC: this.cls(modes, mode), setMode, modeIs: { ink: mode === 'ink' }, hasHint: !!hints[mode], hint: hints[mode] || '', cancelMode: () => this.setState({ mode: 'select', from: null }),
      selOn: !!so && mode === 'select', selSticky: !!so && so.kind === 'sticky', selConOn: !!sc, barStyle,
      colC: this.cls(['yellow', 'blue', 'green', 'pink'], so && so.color), setCol: ['yellow', 'blue', 'green', 'pink'].reduce((o, c) => { o[c] = () => setSel({ color: c }); return o; }, {}),
      editSel: this.toastH('Type to edit · Enter for a new line'), connectSel: () => this.setState({ mode: 'conn', from: so && so.id }),
      dupSel: () => { if (!so) return; const id = 'd' + Date.now(); this.setBoard(objs.concat([Object.assign({}, so, { id, x: so.x + 30, y: so.y + 30 })])); this.setState({ sel: id }); },
      delSel: () => { if (so) { this.setBoard(objs.filter((o) => o.id !== so.id), cons.filter((c) => c.a !== so.id && c.b !== so.id)); this.setState({ sel: null }); } else if (sc) { this.setBoard(objs, cons.filter((c) => c.id !== sc.id)); this.setState({ selCon: null }); } },
      cs: this.cls(['straight', 'elbow', 'curved'], sc && sc.style), setCs: { straight: () => setCon({ style: 'straight' }), elbow: () => setCon({ style: 'elbow' }), curved: () => setCon({ style: 'curved' }) }, lbl: { yes: () => setCon({ label: 'yes' }), no: () => setCon({ label: 'no' }) },
      undo: () => { const u = this._undo || []; if (!u.length) { this.inkUndo(); return; } const last = JSON.parse(u.pop()); this._redo = (this._redo || []).concat([JSON.stringify(this.board())]); this.setState({ objs: last.objs, cons: last.cons }); },
      redo: () => { const r = this._redo || []; if (!r.length) return; const nx = JSON.parse(r.pop()); this._undo = (this._undo || []).concat([JSON.stringify(this.board())]); this.setState({ objs: nx.objs, cons: nx.cons }); },
      mapOn: s.map !== false && dev !== 'phone', mapC: s.map !== false ? 'on' : '', flipMap: () => this.setState({ map: s.map === false }), mapJump: () => this.setState({ z: __Z0__, ox: __OX0__, oy: __OY0__ }),
      vpBox: `left:${Math.max(0, -v.ox / z / vw * 180).toFixed(1)}px;top:${Math.max(0, -v.oy / z / vh * 117).toFixed(1)}px;width:${Math.min(180, __VW__ / z / vw * 180).toFixed(1)}px;height:${Math.min(117, __VH__ / z / vh * 117).toFixed(1)}px`,
      openAdd: this.open('add'), openMore: this.open('more'), openMer: this.open('mer'), openExp: this.open('exp'), askClear: this.open('clear'),
      addSticky: () => { const id = 's' + Date.now(); const c = { x: (__VW__ / 2 - v.ox) / z - 110, y: (__VH__ / 2 - v.oy) / z - 85 }; this.setBoard(objs.concat([{ id, kind: 'sticky', x: Math.round(c.x), y: Math.round(c.y), w: 220, h: 170, color: 'yellow', text: 'New note' }])); this.setState({ sel: id, ov: null, ctx: false, mode: 'select' }); },
      addShape: () => this.setState({ mode: 'shape', ov: null }), addText: () => { const id = 't' + Date.now(); this.setBoard(objs.concat([{ id, kind: 'text', x: Math.round((__VW__ / 2 - v.ox) / z - 150), y: Math.round((__VH__ / 2 - v.oy) / z), w: 300, h: 50, text: 'Text' }])); this.setState({ sel: id, ov: null }); },
      addFrame: this.toastH('Drag on the board to draw a frame'), addPhoto: this.open('photo'), addFile: () => this.setState({ ov: null, pick: 'open' }),
      photoPick: () => { const id = 'p' + Date.now(); this.setBoard(objs.concat([{ id, kind: 'image', x: Math.round((__VW__ / 2 - v.ox) / z - 150), y: Math.round((__VH__ / 2 - v.oy) / z - 100), w: 300, h: 200, text: 'Photo' }])); this.setState({ sel: id, ov: null }); },
      bgC: this.cls(['dots', 'grid', 'plain'], bg), setBg: { dots: this.on({ bg: 'dots', ov: null }), grid: this.on({ bg: 'grid', ov: null }), plain: this.on({ bg: 'plain', ov: null }) },
      exC: this.cls(['e0', 'e1', 'e2'], 'e' + ex), exSet: { e0: this.on({ ex: 0 }), e1: this.on({ ex: 1 }), e2: this.on({ ex: 2 }) }, eaC: this.cls(['board', 'view', 'frame'], ea), eaSet: { board: this.on({ ea: 'board' }), view: this.on({ ea: 'view' }), frame: this.on({ ea: 'frame' }) },
      exportGo: () => this.setState({ ov: null, pick: 'create' }), pickDone: () => { const k = this.state.pick; this.setState({ pick: null }); this.toastShow(k === 'open' ? 'Added “Thesis outline” as a card' : 'Saved to Files › Documents'); },
      copyMer: this.toastH('Copied 11 lines'), toNote: this.toastH('Inserted in Thesis outline'), toNb: this.toastH('Added to Lecture 14 as a page'), present: this.toastH('Presenting 1 frame'),
      doClear: () => { this.setBoard([], []); this.setState({ ov: null }); this.toastShow('Board cleared. Undo brings it back.'); }, ctxDone: () => this.setState({ ctx: false }),
    });
  }
}

const KEYS = [['Tools', [['Select', 'V'], ['Draw', 'P'], ['Sticky note', 'S'], ['Shape', 'R'], ['Connector', 'C']]], ['Board', [['Zoom in or out', 'Ctrl+wheel'], ['Fit the board', 'Ctrl+0'], ['Duplicate', 'Ctrl+D'], ['Delete', 'Delete'], ['Undo', 'Ctrl+Z']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  const d = R.DEV[dev]; // Phone opens at 42 % like iPhone, so the frame fills the width and the notes stay readable.
  const z0 = dev === 'phone' ? 0.42 : dev === 'tablet' ? 0.56 : 0.4; const ox0 = dev === 'phone' ? -10 : 50; const oy0 = dev === 'phone' ? 140 : 120;
  const logic = R.classSrc(WhiteboardAndroid).replace('__SEED__', JSON.stringify(A.seed())).replace('__OBJS__', JSON.stringify(A.OBJS)).replace('__CONS__', JSON.stringify(A.CONS)).replace('__STK__', JSON.stringify(STK))
    .replace(/__Z0__/g, z0).replace(/__OX0__/g, ox0).replace(/__OY0__/g, oy0).replace(/__VW__/g, d.w).replace(/__VH__/g, d.h);
  R.board({ dev, area: 'Whiteboard', body: body(dev), overlays: overlays(dev), logic, state: { dev, mode: 'select', bg: 'dots' }, states: ['Board', 'Empty board'],
    extraCss: CSS + WCSS, ink: true, tray: true, back: 'Thesis', keys: KEYS,
    picker: { kind: 'md', filter: 'Notes and files' }, pickerCreate: { kind: 'png', filter: 'PNG image', fileName: 'Thesis plan.png' },
    share: { title: 'Thesis plan', sub: 'Whiteboard · PNG', icon: 'dashboard' } });
}
R.cover('Whiteboard', [
  { capability: 'Infinite board: pan, zoom, fit, minimap', core: 'whiteboard', board: 'Whiteboard', state: 'Board', how: 'Drag the background; zoom control; Ctrl+wheel on ChromeOS' },
  { capability: 'Sticky notes, shapes (rect, ellipse, diamond), text, frames, photo', core: 'whiteboard', board: 'Whiteboard', state: 'Board', how: 'Floating toolbar; Add menu' },
  { capability: 'Connectors: straight, elbow, curved, labels', core: 'whiteboard', board: 'Whiteboard', state: 'Board', how: 'Connector tool; tap a connector › selection toolbar' },
  { capability: 'Move, recolour, duplicate, delete objects; undo / redo', core: 'whiteboard', board: 'Whiteboard', state: 'Board', how: 'Select › drag; selection toolbar' },
  { capability: 'Ink on the board with the pen tray, eraser, lasso', core: 'ink', board: 'Whiteboard', state: 'Board', how: 'Draw tool › pen tray' },
  { capability: 'Photo from the Android photo picker (no storage permission)', core: 'whiteboard, files', board: 'Whiteboard', state: 'Board', how: 'Add › Photo…' },
  { capability: 'Copy as Mermaid', core: 'whiteboard (mermaid)', board: 'Whiteboard', state: 'Board', how: 'More › Copy as Mermaid' },
  { capability: 'Export PNG / PDF / SVG (board, view, frame)', core: 'export', board: 'Whiteboard', state: 'Board', how: 'More › Export › Save to Files' },
  { capability: 'Background dots / grid / plain', core: 'whiteboard', board: 'Whiteboard', state: 'Board', how: 'More › Background' },
  { capability: 'Present frames as slides', core: 'slides', board: 'Whiteboard', state: 'Board', how: 'More › Present frames' },
  { capability: 'Empty board state', core: 'whiteboard', board: 'Whiteboard', state: 'Empty board', how: 'Screen prop Empty board' },
]);
