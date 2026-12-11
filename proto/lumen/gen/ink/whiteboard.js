// Whiteboard (iPad + iPhone): "Thesis plan" infinite canvas with sticky notes, shapes, text, frames, photo
// placeholders, connectors (straight, elbow, curved, labels), real ink, pan, zoom, fit, minimap and Copy as Mermaid.
'use strict';
const fs = require('fs');
const L = require('./lib');
const { page, S, K, icon, OUT, path, ifv, group, segRow, INK_PLUS, TRAY_LOGIC, COLOR_LOGIC, INK_CSS, colorPicker } = L;
const PEN = require('../pen/pen');

const SRC = fs.readFileSync(path.join(__dirname, 'wb-logic.src.js'), 'utf8');
const WW = 2000, WH = 1300;

const OBJS = [
  { id: 'f1', kind: 'frame', x: 40, y: 40, w: 1200, h: 640, text: 'Chapter 3 · Method' },
  { id: 's1', kind: 'sticky', x: 90, y: 130, w: 220, h: 170, color: 'yellow', text: 'Is the Carnot bound tight for a tiny engine?' },
  { id: 's2', kind: 'sticky', x: 450, y: 130, w: 220, h: 170, color: 'blue', text: 'Setup: optical trap, one bead. Heat bath = laser noise' },
  { id: 's3', kind: 'sticky', x: 810, y: 130, w: 220, h: 170, color: 'green', text: 'Data: 10^5 cycles per run' },
  { id: 'd1', kind: 'shape', shape: 'diamond', x: 820, y: 420, w: 200, h: 140, text: 'Enough data?' },
  { id: 's4', kind: 'sticky', x: 450, y: 405, w: 220, h: 170, color: 'pink', text: 'Analysis: fluctuating work, efficiency spread vs. cycle time' },
  { id: 'e1', kind: 'shape', shape: 'ellipse', x: 1340, y: 170, w: 230, h: 120, text: 'Write chapter 4' },
  { id: 's5', kind: 'sticky', x: 1345, y: 400, w: 220, h: 170, color: 'orange', text: 'Figures by Jan 20' },
  { id: 'i1', kind: 'image', x: 1320, y: 720, w: 300, h: 200, text: 'Trap photo' },
  { id: 't1', kind: 'text', x: 90, y: 720, w: 360, h: 50, text: 'Sketch: lens focuses the laser on one bead' },
];
const CONS = [
  { id: 'c1', a: 's1', b: 's2', style: 'curved', label: '' }, { id: 'c2', a: 's2', b: 's3', style: 'curved', label: '' },
  { id: 'c3', a: 's3', b: 'd1', style: 'elbow', label: '' }, { id: 'c4', a: 'd1', b: 's4', style: 'straight', label: 'yes' },
  { id: 'c5', a: 's4', b: 's2', style: 'curved', label: 'no' }, { id: 'c6', a: 'd1', b: 'e1', style: 'curved', label: '' }, { id: 'c7', a: 'e1', b: 's5', style: 'straight', label: '' },
];

// a few real ink strokes: the lens and bead sketch under the text label
function seed() {
  let t = 1000; const P = (x, y) => [x, y, (t += 9), 0.5];
  const arc = (cx, cy, rx, ry, a0, a1) => { const o = []; for (let a = a0; a <= a1; a += 0.12) o.push(P(Math.round(cx + Math.cos(a) * rx), Math.round(cy + Math.sin(a) * ry))); return o; };
  const ln = (x0, y0, x1, y1) => { const o = []; for (let i = 0; i <= 10; i++) o.push(P(Math.round(x0 + (x1 - x0) * i / 10), Math.round(y0 + (y1 - y0) * i / 10 + Math.sin(i) * 1.2))); return o; };
  return [
    [arc(250, 880, 26, 70, 0, Math.PI * 2 + 0.2), 'a', 2.4], [ln(90, 880, 222, 880), 'r', 2], [ln(278, 880, 400, 850), 'r', 2], [ln(278, 880, 400, 910), 'r', 2],
    [arc(430, 880, 16, 16, 0, Math.PI * 2 + 0.3), 'b', 2.6], [ln(470, 960, 560, 1000), 'g', 1.4],
  ].map(([pts, color, width], i) => ({ id: i + 1, s: 'wb', pts, tool: 'fountain', color, width }));
}

function build(dev) {
  const pad = dev === 'ipad'; const dv = K.DEV[dev]; const W = dv.W, H = dv.H;
  const z0 = pad ? 0.66 : 0.42; const ox0 = pad ? 50 : -20; const oy0 = pad ? 92 : 130;
  // The shared pen tray: select first, then the pens, then board objects; text, frame and photo live in the Add menu.
  const sel = { icon: 'hand', label: 'Select and move', onClick: 'mSelect.set', on: 'mSelect.cls' };
  const add = { icon: 'plus', label: 'Add text, frame or photo', onClick: 'openAdd', sw: 2.2 };
  // No More menu on the board tray, so Draw with finger is a toggle at its end (highlighted while on).
  const finger = { icon: 'fingerDraw', label: 'Draw with finger', onClick: 'pn.flipFinger', on: 'pn.fingerCls' };
  const trayO = pad
    ? { dev, v: 'pens', label: 'Board tools', tools: ['fountain', 'marker', 'highlighter', 'eraser', 'lasso'], lead: [sel],
      btns: [{ icon: 'sticky', label: 'Sticky note', onClick: 'mSticky.set', on: 'mSticky.cls' }, { icon: 'shapes', label: 'Shape', onClick: 'mShape.set', on: 'mShape.cls' }, { icon: 'connector', label: 'Connector', onClick: 'mConn.set', on: 'mConn.cls' }, add, finger],
      recents: 3, wheel: false, fold: true, foldV: false }
    : { dev, v: 'pens', label: 'Board tools', tools: ['fountain', 'highlighter', 'eraser', 'lasso'], lead: [sel], btns: [add, finger], recents: 1, wheel: false, fold: true };
  const cfg = PEN.cfgFor(dev, Object.assign({ top: pad ? 92 : 112, bottomV: pad ? 88 : 26 }, trayO));
  const logic = INK_PLUS + TRAY_LOGIC + COLOR_LOGIC + PEN.penLogic(cfg) + `
  inkBlocked() { return !!this.state.locked; }
` + SRC.replace(/__PAD__/g, String(pad)).replace(/__VW__/g, W).replace(/__VH__/g, H).replace('__SEED__', JSON.stringify(seed()))
    .replace(/__OBJS__/g, JSON.stringify(OBJS)).replace(/__CONS__/g, JSON.stringify(CONS)).replace('__Z0__', z0).replace('__OX0__', ox0).replace('__OY0__', oy0)
    .replace('__SIDE__', JSON.stringify({ pad, m: cfg.m, thick: cfg.thick }))
    .replace("const st = this.state; const mode = st.mode || 'select'; const p = this.wpt(e);", "const st = this.state; const mode = st.mode || 'select'; if (mode === 'ink') return; const p = this.wpt(e);");

  const sheet = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'closeSheet' }, o));

  // ---------- canvas ----------
  const objMarkup = `<sc-for list="{{ items }}" as="o" hint-placeholder-count="0"><div class="wb-obj {{ o.cls }}" style="{{ o.style }}" onPointerDown="{{ o.grab }}" onPointerMove="{{ o.move }}" onPointerUp="{{ o.up }}" onPointerCancel="{{ o.up }}">
${ifv('o.isFrame', `<div class="wb-frame"><span class="wb-ftab">{{ o.text }}</span></div>`)}
${ifv('o.isSticky', `<div class="wb-sticky">${ifv('o.notEditing', `<span class="hand">{{ o.text }}</span>`, true)}${ifv('o.editing', `<textarea class="hand" value="{{ o.text }}" onInput="{{ o.edit }}" onPointerDown="{{ o.stop }}" aria-label="Sticky note text" placeholder="Write a note" autofocus></textarea>`)}</div>`)}
${ifv('o.isShape', `<svg class="wb-shape" width="100%" height="100%" sc-camel-view-box="{{ o.vb }}" preserveAspectRatio="none" aria-hidden="true">${ifv('o.isRect', `<rect x="2" y="2" sc-camel-width="{{ o.w2 }}" sc-camel-height="{{ o.h2 }}" rx="14"/>`)}${ifv('o.isEllipse', `<ellipse sc-camel-cx="{{ o.cx }}" sc-camel-cy="{{ o.cy }}" sc-camel-rx="{{ o.rx }}" sc-camel-ry="{{ o.ry }}"/>`)}${ifv('o.isDiamond', `<path sc-camel-d="{{ o.diamond }}"/>`)}</svg><div class="wb-stext">${ifv('o.notEditing', `<span>{{ o.text }}</span>`, true)}${ifv('o.editing', `<input value="{{ o.text }}" onInput="{{ o.edit }}" onPointerDown="{{ o.stop }}" aria-label="Shape text" placeholder="Label">`)}</div>`)}
${ifv('o.isText', `<div class="wb-text">${ifv('o.notEditing', `<span>{{ o.text }}</span>`, true)}${ifv('o.editing', `<input value="{{ o.text }}" onInput="{{ o.edit }}" onPointerDown="{{ o.stop }}" aria-label="Text">`)}</div>`)}
${ifv('o.isImage', `<div class="wb-img">${icon('image', 34)}<span>{{ o.text }}</span><span class="sub">Tap to choose · Crop · Alt text</span></div>`)}
</div></sc-for>`;
  const conMarkup = `<svg width="${WW}" height="${WH}" style="position:absolute;left:0;top:0;overflow:visible" aria-hidden="true"><defs><marker id="wbArr" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M1 1L9 5L1 9" fill="none" stroke="var(--label2)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></marker></defs>
<sc-for list="{{ lines }}" as="l" hint-placeholder-count="0"><path sc-camel-d="{{ l.d }}" class="wb-hit" onPointerDown="{{ l.pick }}"/><path sc-camel-d="{{ l.d }}" class="wb-con {{ l.cls }}" marker-end="url(#wbArr)"/></sc-for></svg>
<sc-for list="{{ lines }}" as="l" hint-placeholder-count="0">${ifv('l.hasLabel', `<span class="wb-clabel" style="{{ l.lstyle }}">{{ l.label }}</span>`)}</sc-for>`;
  const canvas = `<div class="{{ vpCls }}" style="position:absolute;inset:0;overflow:hidden;touch-action:none;background-color:var(--bg);{{ bgStyle }}" onPointerDown="{{ bgDown }}" onPointerMove="{{ bgMove }}" onPointerUp="{{ bgUp }}" onPointerCancel="{{ bgUp }}" onWheel="{{ bgWheel }}" aria-label="Board">
<div class="wb-world no-mirror" style="position:absolute;left:0;top:0;width:${WW}px;height:${WH}px;transform-origin:0 0;{{ worldStyle }}">
${conMarkup}
${objMarkup}
<div style="position:absolute;left:0;top:0;width:${WW}px;height:${WH}px;pointer-events:{{ inkPE }}" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(WW, WH, 'ink')}</div>
</div>
${ifv('empty', `<div class="anim-fade" style="position:absolute;left:0;right:0;top:${pad ? 300 : 330}px;text-align:center;pointer-events:none">${S.emptyArt('whiteboard', 96)}<div class="t-title3" style="font-weight:700;margin-top:14px">An empty board</div><div class="sec t-subhead" style="margin-top:4px">Add a sticky note, a shape or write anywhere.<br>Pinch to zoom, drag to move around.</div></div>`)}
</div>`;

  // ---------- selection bars ----------
  const selBar = ifv('selOn', `<div class="glass wb-bar anim-pop" style="{{ barStyle }}" role="toolbar" aria-label="Selection" onPointerDown="{{ noop }}">
${pad ? '' : ''}${ifv(pad ? 'selSticky' : 'neverTrue', `<sc-for list="{{ sc }}" as="c" hint-placeholder-count="6"><button class="wb-dot {{ c.cls }}" style="{{ c.bg }}" onClick="{{ c.pick }}" aria-label="{{ c.aria }}"></button></sc-for><span class="gsep"></span>`)}
${ifv('selShape', `<sc-for list="{{ shp }}" as="s" hint-placeholder-count="3"><button class="gbtn {{ s.cls }}" onClick="{{ s.pick }}" aria-label="{{ s.aria }}">${ifv('s.isR', icon('rect', 19))}${ifv('s.isE', icon('ellipse', 19))}${ifv('s.isD', icon('diamond', 19))}</button></sc-for><span class="gsep"></span>`)}
<button class="gbtn" onClick="{{ editSel }}" aria-label="Edit text">${icon('edit', 19)}</button><button class="gbtn" onClick="{{ connectSel }}" aria-label="Connect to another note">${icon('connector', 19)}</button><button class="gbtn" onClick="{{ dupSel }}" aria-label="Duplicate">${icon('duplicate', 19)}</button><button class="gbtn" onClick="{{ delSel }}" aria-label="Delete">${icon('trash', 19)}</button><button class="gbtn" onClick="{{ selMore }}" aria-label="More for this note">${icon('more', 19, { sw: 2.6 })}</button></div>`)
    + ifv('selConOn', `<div class="glass wb-bar anim-pop" style="{{ barStyle }}" role="toolbar" aria-label="Connector">
${S.segmented([{ label: 'Straight', onClick: 'cStraight', on: 'cStraightOn' }, { label: 'Elbow', onClick: 'cElbow', on: 'cElbowOn' }, { label: 'Curved', onClick: 'cCurved', on: 'cCurvedOn' }], { small: true, style: 'width:' + (pad ? 250 : 200) + 'px' })}<span class="gsep"></span>
<button class="btn btn-plain btn-s" onClick="{{ cYes }}">yes</button><button class="btn btn-plain btn-s" onClick="{{ cNo }}">no</button><button class="gbtn" onClick="{{ cNoLabel }}" aria-label="Remove label">${icon('close', 16)}</button><button class="gbtn" onClick="{{ delSel }}" aria-label="Delete connector">${icon('trash', 19)}</button></div>`)
    + ifv('menuSel', `<div style="position:absolute;inset:0;z-index:70" onClick="{{ closeMenu }}"></div>${S.menu({ style: '{{ barStyle }};z-index:71;width:250px;margin-top:58px;transform:translateX(-50%)', items: [...(pad ? [] : [{ head: 'Colour' }, ...['Yellow', 'Blue', 'Green', 'Pink', 'Orange', 'Purple'].map((c) => ({ label: c, icon: 'circle', onClick: 'col' + c, check: 'col' + c + 'On' })), { sep: true }]), { label: 'Bring to front', icon: 'layers', onClick: 'toFront' }, { label: 'Send to back', icon: 'layers', onClick: 'toBack' }, { label: 'Lock in place', icon: 'lock', onClick: 'lockSel' }, { label: 'Copy link to this note', icon: 'link', onClick: 'linkSel' }, { label: 'Copy board as Mermaid', icon: 'diagram', onClick: 'toMermaid' }] })}`);

  // ---------- popovers for tools ----------
  const head = `<div class="pen-chead"><span class="pen-ctitle">{{ tb.toolName }}</span><span class="pen-cdesc">{{ tb.desc }}</span></div>`;
  const other = ifv('tb.isEraser', `${head}<div class="pen-row" style="margin-top:10px"><span class="pen-lbl">Erase</span>${S.segmented([{ label: 'Precise', onClick: 'erPrecise', on: 'erPreciseOn' }, { label: 'Whole stroke', onClick: 'erWhole', on: 'erWholeOn' }], { small: true, style: 'width:220px' })}</div>
<div class="sec" style="font:500 12.5px/17px Inter;margin-top:10px">The eraser takes ink only. Notes, shapes and connectors stay.</div><div style="display:flex;margin-top:12px"><span style="flex:1"></span><button class="btn btn-danger btn-s" onClick="{{ clearAsk }}">Clear the board</button></div>`)
    + ifv('tb.isLasso', `${head}<div class="pen-row" style="margin-top:10px"><span class="pen-lbl">Shape</span>${S.segmented([{ label: 'Freeform', onClick: 'lsFree', on: 'lsFreeOn' }, { label: 'Rectangle', onClick: 'lsRect', on: 'lsRectOn' }], { small: true, style: 'width:220px' })}</div>
<div class="sec" style="font:500 12.5px/17px Inter;margin-top:10px">Draw around ink to move, resize or recolour it. To move notes and shapes, use Select.</div>`);
  const penPop = PEN.zones(cfg) + PEN.card({ dev, other, grid: [] })
    + ifv('colorPop', `<div style="position:absolute;inset:0;z-index:35" onClick="{{ closeColor }}"></div>${colorPicker({ style: '{{ pn.popStyle }}' })}`);
  const shapePop = ifv('shapePop', `<div style="position:absolute;inset:0;z-index:35" onClick="{{ closePop }}"></div>${S.popover({ width: 250, style: (pad ? 'left:560px;bottom:120px' : 'left:80px;bottom:122px') + ';z-index:36', origin: 'bottom center', body: `<div style="padding:14px 16px 16px"><div style="font:600 15px Inter;margin-bottom:10px">Shape</div><div style="display:flex;gap:8px"><sc-for list="{{ shp }}" as="s" hint-placeholder-count="3"><button class="ink-aid {{ s.cls }}" onClick="{{ s.pick }}" style="flex:1;height:64px">${ifv('s.isR', icon('rect', 22))}${ifv('s.isE', icon('ellipse', 22))}${ifv('s.isD', icon('diamond', 22))}<span>{{ s.aria }}</span></button></sc-for></div></div>` })}`);
  const stickyPop = ifv('stickyPop', `<div style="position:absolute;inset:0;z-index:35" onClick="{{ closePop }}"></div>${S.popover({ width: 300, style: (pad ? 'left:470px;bottom:120px' : 'left:40px;bottom:122px') + ';z-index:36', origin: 'bottom center', body: `<div style="padding:14px 16px 16px"><div style="font:600 15px Inter;margin-bottom:12px">Sticky note colour</div><div style="display:flex;justify-content:space-between"><sc-for list="{{ stk }}" as="c" hint-placeholder-count="6"><button class="wb-dot big {{ c.cls }}" style="{{ c.bg }}" onClick="{{ c.pick }}" aria-label="{{ c.aria }}"></button></sc-for></div></div>` })}`);
  const connPop = ifv('connPop', `<div style="position:absolute;inset:0;z-index:35" onClick="{{ closePop }}"></div>${S.popover({ width: 300, style: (pad ? 'left:600px;bottom:120px' : 'left:60px;bottom:122px') + ';z-index:36', origin: 'bottom center', body: `<div style="padding:14px 16px 16px"><div style="font:600 15px Inter;margin-bottom:12px">New connectors</div>${S.segmented([{ label: 'Straight', onClick: 'dStraight', on: 'dStraightOn' }, { label: 'Elbow', onClick: 'dElbow', on: 'dElbowOn' }, { label: 'Curved', onClick: 'dCurved', on: 'dCurvedOn' }], { small: true })}</div>` })}`);

  // ---------- dock ----------
  const dockIpad = PEN.tray(trayO), dockIphone = dockIpad;

  const hint = ifv('hasHint', `<div class="glass anim-rise" style="position:absolute;left:50%;transform:translateX(-50%);bottom:${pad ? 112 : 118}px;height:40px;display:flex;align-items:center;gap:8px;padding:0 6px 0 16px;z-index:29;white-space:nowrap;font:500 13.5px Inter">{{ hint }}<button class="btn btn-plain btn-s" onClick="{{ cancelMode }}" style="height:32px">Done</button></div>`);

  const zoomCtl = `<div class="glass" style="position:absolute;{{ zoomPos }};height:${pad ? 52 : 44}px;display:flex;align-items:center;padding:0 4px;z-index:28" aria-label="Zoom">
<button class="gbtn" onClick="{{ zoomOut }}" aria-label="Zoom out">${icon('zoomOut', 20)}</button><button class="num" onClick="{{ openZoom }}" style="font:600 13.5px Inter;min-width:52px;height:44px" aria-label="Zoom options">{{ zoomLabel }}</button><button class="gbtn" onClick="{{ zoomIn }}" aria-label="Zoom in">${icon('zoomIn', 20)}</button>${pad ? `<button class="gbtn" onClick="{{ fit }}" aria-label="Fit the board">${icon('fitContent', 20)}</button>` : ''}</div>
${ifv('menuZoom', `<div style="position:absolute;inset:0;z-index:80" onClick="{{ closeMenu }}"></div>${S.menu({ style: `{{ zoomMenuPos }};z-index:81;width:220px`, origin: 'bottom right', items: [{ label: 'Fit the board', icon: 'fitContent', onClick: 'fit' }, { label: '50%', icon: 'zoomOut', onClick: 'zoom50' }, { label: '100%', icon: 'search', onClick: 'zoom100' }, { label: '200%', icon: 'zoomIn', onClick: 'zoom200' }] })}`)}`;
  const minimap = ifv('showMap', `<div class="glass wb-map" style="position:absolute;{{ mapPos }};z-index:28;padding:8px;border-radius:16px"><div style="position:relative;width:180px;height:117px;cursor:pointer" onClick="{{ mapJump }}" role="button" aria-label="Minimap: tap to jump"><sc-for list="{{ mm }}" as="m" hint-placeholder-count="0"><i style="position:absolute;border-radius:2px;{{ m.style }}"></i></sc-for><b class="wb-vpbox" style="{{ vpS }}"></b></div></div>`, true);

  const moreItems = [{ label: 'Copy as Mermaid', icon: 'diagram', onClick: 'toMermaid' }, { label: 'Export…', icon: 'export', onClick: 'toExport' }, { label: 'Add to a notebook', icon: 'notebook', onClick: 'toNotebook' }, { label: 'Present frames', icon: 'present', href: S.href(dev, 'Slides') }, { sep: true }, { head: 'Background' }, { label: 'Dots', icon: 'paperDotted', onClick: 'bgDots', check: 'bgDotsOn' }, { label: 'Grid', icon: 'paperGrid', onClick: 'bgGrid', check: 'bgGridOn' }, { label: 'Plain', icon: 'paperBlank', onClick: 'bgPlain', check: 'bgPlainOn' }, { sep: true }, { label: 'Snap to grid', icon: 'grid', onClick: 'flipSnap', check: 'snapOn' }, { label: 'Minimap', icon: 'minimap', onClick: 'flipMap', check: 'showMap' }, { label: 'Version history', icon: 'history', onClick: 'toHistory' }, { label: 'Lock board', icon: 'lock', onClick: 'lockBoard', check: 'lockedOn' }, { label: 'Share…', icon: 'people', href: S.href(dev, 'Share') }, { label: 'Clear board', icon: 'trash', onClick: 'clearAsk', danger: true }];
  const menus = ifv('menuMore', `<div style="position:absolute;inset:0;z-index:80" onClick="{{ closeMenu }}"></div>${S.menu({ style: pad ? 'right:24px;top:88px;z-index:81;width:270px;max-height:700px;overflow:auto' : 'right:12px;top:104px;z-index:81;width:270px;max-height:680px;overflow:auto', items: moreItems })}`)
    + ifv('menuAdd', `<div style="position:absolute;inset:0;z-index:80" onClick="{{ closeMenu }}"></div>${S.menu({ style: '{{ pn.popStyle }};z-index:81;width:240px', origin: 'bottom right', items: [{ label: 'Sticky note', icon: 'sticky', onClick: 'addSticky' }, { label: 'Shape', icon: 'shapes', onClick: 'addShape' }, { label: 'Connector', icon: 'connector', onClick: 'addConn' }, { label: 'Text', icon: 'textBox', onClick: 'addText' }, { label: 'Frame', icon: 'fullscreen', onClick: 'addFrame' }, { label: 'Photo', icon: 'image', onClick: 'addImage' }, { sep: true }, { label: 'Fit the board', icon: 'fitContent', onClick: 'fit' }] })}`);

  const merBody = `<div class="sec" style="font:500 13px Inter;margin:2px 4px 10px">Notes, shapes and connectors as a Mermaid flowchart. Paste into a note to render it.</div>
<pre class="wb-code"><sc-for list="{{ merLines }}" as="l" hint-placeholder-count="8"><span class="ln num">{{ l.n }}</span>{{ l.t }}
</sc-for></pre><div style="display:flex;align-items:center;margin-top:14px"><span class="sec num" style="font:500 13px Inter">{{ merCount }}</span><span style="flex:1"></span><button class="btn btn-filled" onClick="{{ copyMer }}">${icon('copy', 17)}Copy</button></div>`;
  const expBody = `<div style="display:flex;gap:8px;flex-wrap:wrap;padding:4px 4px 0">${[['PNG image', 'ef_png', 'set_png'], ['PDF', 'ef_pdf', 'set_pdf'], ['SVG', 'ef_svg', 'set_svg']].map(([l, c, o]) => `<button class="chip {{ ${c} }}" onClick="{{ ${o} }}">${l}</button>`).join('')}</div>
${group('', [segRow('Area', [['Whole board', 'setEaBoard', 'ea_board'], ['This view', 'setEaView', 'ea_view'], ['Frame', 'setEaFrame', 'ea_frame']], { w: pad ? 300 : 230 }), `<label class="row" for="wb-ebg"><span class="row-main"><span class="row-title" style="display:block">Include background</span></span><input id="wb-ebg" type="checkbox" class="switch" checked="{{ eBg }}" onChange="{{ flipEBg }}"></label>`])}
<button class="btn btn-filled btn-wide" style="margin-top:16px" onClick="{{ doExport }}">Export</button>`;
  const sheets = ifv('sheetMer', sheet({ title: 'Copy as Mermaid', leading: { label: 'Cancel', onClick: 'closeSheet' }, width: 600, detent: pad ? 'large' : 'medium', height: pad ? 560 : undefined, body: merBody }))
    + ifv('sheetExport', sheet({ title: 'Export board', leading: { label: 'Cancel', onClick: 'closeSheet' }, width: 520, detent: 'medium', body: expBody }));
  const alerts = ifv('alertClear', S.alert({ title: 'Clear the whole board?', message: 'Removes every note, shape and stroke. Undo brings them back.', actions: [{ label: 'Cancel', onClick: 'closeAlert' }, { label: 'Clear', kind: 'danger', onClick: 'doClear' }] }));
  const toast = ifv('toastOn', S.toast({ text: '{{ toast }}', bottom: pad ? 116 : 122 }));

  let chrome;
  if (pad) {
    chrome = `<div class="glass title-pill" style="position:absolute;left:16px;top:28px;max-width:460px;z-index:20"><a class="gbtn" href="${S.href(dev, 'Library')}" aria-label="Back to library">${icon('back', 22, { sw: 2 })}</a><div class="tp-text" style="padding-left:4px"><span class="tp-title">Thesis plan</span><span class="tp-sub">{{ subLine }}</span></div></div>
<div style="position:absolute;right:24px;top:28px;display:flex;gap:12px;z-index:20"><div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="gbtn {{ undoCls }}" onClick="{{ undo }}" aria-label="Undo">${icon('undo', 22)}</button><button class="gbtn {{ redoCls }}" onClick="{{ redo }}" aria-label="Redo">${icon('redo', 22)}</button></div>
<div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="gbtn {{ mapBtnCls }}" onClick="{{ flipMap }}" aria-label="Minimap">${icon('minimap', 21)}</button><a class="gbtn" href="${S.href(dev, 'Share')}" aria-label="Share">${icon('share', 21)}</a><button class="gbtn" onClick="{{ openMore }}" aria-label="More">${icon('more', 22, { sw: 2.6 })}</button></div></div>
${dockIpad}`;
  } else {
    chrome = `<div style="position:absolute;left:16px;top:56px;z-index:20">${S.glassBtn({ icon: 'back', label: 'Back to library', href: S.href(dev, 'Library') })}</div>
<div style="position:absolute;left:80px;right:150px;top:58px;text-align:center;line-height:1.2;z-index:20;pointer-events:none"><div style="font:600 15px Inter;letter-spacing:-.2px">Thesis plan</div><div class="sec num" style="font:500 12px Inter">{{ zoomLabel }}</div></div>
<div class="glass" style="position:absolute;right:12px;top:56px;height:44px;display:flex;align-items:center;padding:0 2px;z-index:20"><button class="gbtn {{ undoCls }}" onClick="{{ undo }}" aria-label="Undo">${icon('undo', 21)}</button><button class="gbtn {{ redoCls }}" onClick="{{ redo }}" aria-label="Redo">${icon('redo', 21)}</button><button class="gbtn" onClick="{{ openMore }}" aria-label="More">${icon('more', 21, { sw: 2.6 })}</button></div>
${dockIphone}`;
  }

  const body = `${canvas}
${S.statusBar(dev)}
${chrome}
${minimap}${zoomCtl}${hint}
${selBar}${penPop}${shapePop}${stickyPop}${connPop}
${menus}${sheets}${alerts}${toast}
${pad ? '' : S.homeIndicator()}`;

  const css = INK_CSS + PEN.PEN_CSS(dev) + `
.wb-obj{position:absolute;touch-action:none;cursor:grab;user-select:none;-webkit-user-select:none}
.mode-ink .wb-obj{cursor:default}
.wb-obj.sel{outline:2.5px solid var(--tint);outline-offset:4px;border-radius:6px}
.wb-obj.from{outline:2.5px dashed var(--tint);outline-offset:5px}
.mode-connector .wb-obj:not(.wb-objframe):hover{outline:2px solid var(--tint-ring);outline-offset:4px}
.wb-sticky{position:absolute;inset:0;padding:16px 18px;border-radius:4px;box-shadow:0 1px 2px rgba(0,0,0,.12),0 14px 22px -14px rgba(0,0,0,.45);color:#2E2A1E;font-size:27px;line-height:1.08;overflow:hidden}
.wb-sticky textarea{width:100%;height:100%;border:0;background:none;resize:none;font-size:27px;line-height:1.08;color:#2E2A1E;outline:none}
.wb-shape{position:absolute;inset:0;overflow:visible}
.wb-shape rect,.wb-shape ellipse,.wb-shape path{fill:var(--card);stroke:var(--label);stroke-width:2.4}
.wb-stext{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;text-align:center;padding:0 30px;font:600 21px/1.2 Inter;color:var(--label)}
.wb-stext input,.wb-text input{width:100%;border:0;background:none;outline:none;text-align:inherit;font:inherit;color:inherit}
.wb-text{position:absolute;inset:0;display:flex;align-items:center;font:600 24px/1.2 Inter;color:var(--label);letter-spacing:-.3px}
.wb-frame{position:absolute;inset:0;border:2px dashed var(--label4);border-radius:22px;background:color-mix(in srgb,var(--fill) 45%,transparent)}
.wb-ftab{position:absolute;left:18px;top:-17px;height:32px;padding:0 14px;border-radius:10px;background:var(--label);color:var(--bg);font:600 16px/32px Inter}
.wb-img{position:absolute;inset:0;border-radius:12px;background:linear-gradient(160deg,#BFD3E6,#E9EEF4);box-shadow:0 0 0 1px var(--tint-ring);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:6px;color:#3E5670;font:600 17px Inter}
.wb-img .sub{font:500 13px Inter;opacity:.8}
.wb-con{fill:none;stroke:var(--label2);stroke-width:2.2;stroke-linecap:round;pointer-events:none}
.wb-con.sel{stroke:var(--tint);stroke-width:3}
.wb-hit{fill:none;stroke:transparent;stroke-width:18;pointer-events:stroke;cursor:pointer}
.wb-clabel{position:absolute;transform:translate(-50%,-50%);padding:2px 10px;border-radius:10px;background:var(--bg);box-shadow:0 0 0 1px var(--sep-strong);font:600 15px Inter;color:var(--label2);pointer-events:none}
.wb-bar{position:absolute;transform:translateX(-50%);height:52px;display:flex;align-items:center;gap:2px;padding:0 6px;z-index:40;white-space:nowrap}
.wb-dot{width:30px;height:30px;margin:0 3px;border-radius:50%;box-shadow:inset 0 0 0 1px rgba(0,0,0,.15)}
.wb-dot.big{width:36px;height:36px}
.wb-dot.on{box-shadow:inset 0 0 0 1px rgba(0,0,0,.15),0 0 0 2px var(--bg),0 0 0 4px var(--tint)}
.wb-vpbox{position:absolute;border:1.5px solid var(--tint);border-radius:3px;background:rgba(31,94,255,.08)}
.wb-map{overflow:hidden}
.wb-code{background:var(--fill);border-radius:14px;padding:14px 16px;font:500 13.5px/1.6 'JetBrains Mono',ui-monospace,monospace;white-space:pre;overflow:auto;max-height:${pad ? 330 : 300}px;color:var(--label)}
.wb-code .ln{display:inline-block;width:24px;color:var(--label3)}
.wb-world{will-change:transform}
/* the canvas is content: no-mirror keeps it left to right in Arabic; its image placeholder hint is interface */
.lm[dir=rtl] .wb-img .sub{direction:rtl}`;

  return page.artboard({ title: `Lumen · ${pad ? 'iPad' : 'iPhone'} · Whiteboard`, w: W, h: H, body, logic, extraCss: css, rootClass: pad ? '' : 'lm-iphone',
    state: pad ? {} : { map: false }, props: { screen: { editor: 'enum', options: ['Board', 'Empty board'], default: 'Board' } } });
}

for (const dev of ['ipad', 'iphone']) page.write(path.join(OUT, dev, 'Whiteboard.dc.html'), build(dev));
