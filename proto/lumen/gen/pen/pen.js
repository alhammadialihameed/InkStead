// Shared pen surfaces for Lumen: one pen tray (dockable, foldable, inline colours), the pen card that opens on a
// second tap of the active pen, the colour picker position, and the inspector (Pen / Page / Info).
// Used by Notebook, Whiteboard, PDF and ePub. Builds on gen/ink/lib.js (INK_PLUS, TRAY_LOGIC, COLOR_LOGIC).
'use strict';
const L = require('../ink/lib');
const { S, T, icon, ifv, barrel, PENS, trayPanels } = L;

// ---------- geometry ----------
// One table so the tray length, the drop zones and the card positions agree.
const G = {
  // Side docks use the same thickness, tail sink and lift as the bottom tray, so a side tray reads as the same tray
  // turned on its side (owner: side pens looked clipped). padV is the extra room at both ends of a vertical tray.
  ipad: { thick: 68, thickV: 68, padV: 12, mini: 64, pad: 8, grip: 26, tool: 44, sep: 13, btn: 44, cur: 40, sw: 34, wheel: 34, fold: 44, m: 16, aw: 28, ah: 64, off: 13, offOn: 3 },
  iphone: { thick: 62, thickV: 62, padV: 10, mini: 58, pad: 4, grip: 22, tool: 38, sep: 9, btn: 38, cur: 36, sw: 32, wheel: 32, fold: 0, m: 12, aw: 26, ah: 58, off: 12, offOn: 3 },
};
const INK_HEX = Object.fromEntries(T.ink.map((k) => [k.id, k.light]).concat(T.highlighters.map((k) => [k.id, k.light])));
const NAMES = Object.fromEntries(L.INKS.concat(L.HLS).map((x) => [x.id, x.name]));
// How often each colour is used in Sam's library (shown as "used on N pages").
const USED = { a: 9, k: 4, g: 2, b: 5, t: 3, n: 2, u: 1, r: 6, s: 1, m: 1, y: 5, gr: 2, p: 1, bl: 1 };
const PRESETS = [0.3, 0.5, 0.7, 1.0];

// Tray length along its main axis for a given item list.
function trayLen(g, o, vertical) {
  // Docked left or right on iPad the tray keeps two recent colours and drops the wheel (the colour ring opens it).
  const rec = vertical && o.recents > 2 ? 2 : o.recents; const wheel = o.wheel && !vertical;
  const tools = o.tools.length - (o.replaceBySlot ? 1 : 0);
  return (vertical ? g.padV : g.pad) * 2 + g.grip + (o.lead || []).length * g.btn + (o.lead && o.lead.length ? g.sep : 0) + tools * g.tool + (o.slot ? g.tool : 0)
    + ((o.btns || []).length ? g.sep + o.btns.length * g.btn : 0) + g.sep + g.cur + rec * g.sw + (wheel ? g.wheel : 0) + (o.fold && g.fold && !(vertical && o.foldV === false) ? g.fold : 0);
}

// cfg: everything the logic needs to place the tray, its card, the drop zones and the folded button.
function cfgFor(dev, o) {
  const pad = dev === 'ipad'; const g = G[dev];
  const W = pad ? 1180 : 402, H = pad ? 820 : 874;
  return {
    pad, W, H, thick: g.thick, thickV: g.thickV, miniLen: g.mini, m: g.m,
    len: trayLen(g, o, false), lenV: trayLen(g, o, true),
    top: o.top ?? (pad ? 96 : 112), bottom: o.bottom ?? (pad ? 16 : 26), bottomV: o.bottomV ?? (pad ? 16 : 26), leftKey: o.leftKey || '', leftW: o.leftW || 0,
    inspW: pad ? 340 : 0, cardW: o.cardW || (pad ? 360 : 378),
    topShift: o.topShift ?? (pad ? 112 : 88),
    insp: !!o.inspector, penBox: !!o.penBox, mini: pad ? 56 : 52, recents: o.recents || (pad ? 4 : 2), alignH: o.alignH || 'center', colors: o.colors || null, hls: o.hls || null,
  };
}

// ---------- logic (class methods) ----------
function penLogic(cfg) {
  return `
  penCfg() { return ${JSON.stringify(cfg)}; }
  penDock() { return this.state.dock || 'bottom'; }
  // Where the tapped pen sits (artboard px), so the pen card grows out of it and shrinks back into it (owner 4).
  penAnchor(e) { try { const el = e && e.currentTarget; if (!el || !el.getBoundingClientRect || !el.closest('.pen-tray')) return; const root = el.closest('.lm'); const r = root.getBoundingClientRect(); const b = el.getBoundingClientRect(); const s = (root.offsetWidth || r.width) / (r.width || 1); this._penFrom = [Math.round((b.left + b.width / 2 - r.left) * s), Math.round((b.top + b.height / 2 - r.top) * s)]; } catch (_) { /* optional */ } }
  // Closing mirrors opening: the card shrinks into its pen (220 ms), then leaves the tree. Reduce Motion: fade.
  penCardClose() { if (!this.state.trayOpen || this.state.cardOut) return; this.setState({ cardOut: true, colorPop: false }); clearTimeout(this._cardT); this._cardT = setTimeout(() => this.setState({ trayOpen: false, cardOut: false, sheetFrom: null }), this.state.reduceMotion ? 160 : 220); }
  // Where the tray sits for a dock. With the inspector open on iPad the right edge moves in.
  penRect(dock) {
    const c = this.penCfg(); const st = this.state; const right = c.W - (st.insp && c.pad ? c.inspW + 28 : 0); const left = c.pad && c.leftKey && st[c.leftKey] ? c.leftW : 0;
    if (dock === 'left' || dock === 'right') { const h = c.lenV; const top = Math.max(c.top, Math.round(c.top + (c.H - c.top - c.bottomV - h) / 2)); return { x: dock === 'left' ? left + c.m : right - c.m - c.thickV, y: top, w: c.thickV, h }; }
    // Floating: horizontal, centred where it was let go, kept whole on the page (core: floating { x, y } in 0..1).
    if (dock === 'float') { const f = st.penFloat || { x: (left + right) / 2, y: c.H / 2 }; return { x: Math.round(Math.max(left + c.m, Math.min(right - c.m - c.len, f.x - c.len / 2))), y: Math.round(Math.max(c.top, Math.min(c.H - c.bottom - c.thick, f.y - c.thick / 2))), w: c.len, h: c.thick }; }
    const x = c.alignH === 'end' && dock !== 'top' ? right - c.m - c.len : Math.round(left + (right - left - c.len) / 2); return { x: Math.max(c.m, x), y: dock === 'top' ? c.top : c.H - c.bottom - c.thick, w: c.len, h: c.thick };
  }
  // Snaps to an edge when let go within 48 pt of it, else floats. Left and right are physical: the tray follows the
  // writing hand and does not mirror in Arabic. One dock per device class, synced (spec UI-06).
  penZone(x, y) { const c = this.penCfg(); if (Math.min(x, c.W - x, y - c.top, c.H - y) > 48 + c.thick / 2) return 'float'; const d = [['top', y / c.H], ['bottom', (c.H - y) / c.H], ['left', x / c.W * 1.15], ['right', (c.W - x) / c.W * 1.15]]; d.sort((a, b) => a[1] - b[1]); return d[0][0]; }
  _penPt(e) { const el = e.currentTarget; const root = (el.closest && el.closest('.lm')) || el.parentNode; const r = root.getBoundingClientRect(); const s = (root.offsetWidth || r.width) / (r.width || 1); return [(e.clientX - r.left) * s, (e.clientY - r.top) * s]; }
  // Long-press anywhere on the tray lifts it; the handle lifts at once. Then drag to a dock.
  penDown(e) {
    if (e.button) return; const p = this._penPt(e); const grip = !!(e.target && e.target.closest && e.target.closest('.pen-grip'));
    this._pd = { x0: p[0], y0: p[1], el: e.currentTarget, id: e.pointerId, grip, lifted: false, moved: false };
    clearTimeout(this._plt);
    // the grip owns the pointer from the first contact so a fast drag cannot slip off the narrow tray
    if (grip) { try { e.currentTarget.setPointerCapture(e.pointerId); } catch (_) { /* optional */ } }
    // iPhone: holding a tool opens the tool fan instead of lifting the tray
    const onTool = !this.penCfg().pad && !grip && !!(e.target && e.target.closest && e.target.closest('.pen-tool'));
    if (onTool) { this._pd.fan = true; this._plt = setTimeout(() => { const d = this._pd; if (!d || d.moved) return; d.fanOn = true; try { d.el.setPointerCapture(d.id); } catch (_) { /* optional */ } this.setState({ fan: { x: d.x0, y: d.y0 }, fanHover: this._ink().tool, trayOpen: false, colorPop: false }); }, 380); return; }
    this._plt = setTimeout(() => { const d = this._pd; if (!d || d.moved) return; d.lifted = true; try { d.el.setPointerCapture(d.id); } catch (_) { /* optional */ } this.setState({ penDrag: { x: d.x0, y: d.y0, dx: 0, dy: 0 }, trayOpen: false, colorPop: false }); }, 420);
  }
  penMove(e) {
    const d = this._pd; if (!d) return; const p = this._penPt(e); const dist = Math.hypot(p[0] - d.x0, p[1] - d.y0);
    if (d.fanOn) { const el = document.elementFromPoint(e.clientX, e.clientY); const it = el && el.closest && el.closest('[data-fan]'); const k = it ? it.getAttribute('data-fan') : null; if (k !== this.state.fanHover) this.setState({ fanHover: k }); return; }
    if (d.fan) { if (dist >= 8) { clearTimeout(this._plt); this._pd = null; } return; }
    if (!d.lifted) { if (dist < 8) return; if (!d.grip) { clearTimeout(this._plt); this._pd = null; return; } d.lifted = true; try { d.el.setPointerCapture(d.id); } catch (_) { /* optional */ } }
    d.moved = true; this.setState({ penDrag: { x: p[0], y: p[1], dx: p[0] - d.x0, dy: p[1] - d.y0 }, trayOpen: false, colorPop: false });
  }
  penUp(e) {
    clearTimeout(this._plt); const d = this._pd; this._pd = null; if (!d) return;
    if (d.fanOn) { const k = this.state.fanHover; this._fanEndT = Date.now(); this.setState({ fan: null, fanHover: null }); if (k) { this.selectTool(k); const m = (${JSON.stringify(Object.fromEntries(FAN_KINDS.map((k) => [k, PENS[k].name])))})[k] + ' · picked from the fan'; if (this.say) this.say(m); else if (this.toastShow) this.toastShow(m); } return; }
    // a tap on the grip folds the tray; capture retargets the click to the tray, so handle it here
    if (d.grip && !d.moved) { this.setState({ penDrag: null }); this._gripTapT = Date.now(); this.penFold(); return; }
    if (!d.lifted) return;
    const pd = this.state.penDrag; if (!pd || !d.moved) { this.setState({ penDrag: null }); return; }
    const dock = this.penZone(pd.x, pd.y); this._penDropT = Date.now();
    this.setState(Object.assign({ dock, penDrag: null, trayMin: false }, dock === 'float' ? { penFloat: { x: pd.x, y: pd.y } } : {}));
    if (this.say) this.say(dock === 'float' ? 'Pen tray floating' : 'Pen tray docked ' + ({ bottom: 'at the bottom', top: 'at the top', left: 'on the left', right: 'on the right' })[dock]); else if (this.toastShow) this.toastShow('Pen tray docked ' + dock);
  }
  // A quick flick that leaves the tray before the hold time is not a lift: forget it (else the lift fires after the
  // pointer is gone and the tray stays in drag mode).
  penLeave() { const d = this._pd; if (d && !d.lifted && !d.fanOn) { clearTimeout(this._plt); this._pd = null; } }
  penFold() { this.setState({ trayMin: true, trayOpen: false, colorPop: false }); }
  penWidthMm() { const k = this._ink(); return Math.round(k.width * 0.26 * 100) / 100; }
  penOp() { const t = this._ink().tool; const m = this.state.penOp || {}; return m[t] == null ? 100 : m[t]; }
  setPenOp(v) { const t = this._ink().tool; const m = Object.assign({}, this.state.penOp || {}); m[t] = v; this.setState({ penOp: m }); }
  penVals(tb) {
    const c = this.penCfg(); const st = this.state; const k = this._ink(); const t = k.tool; const dock = this.penDock(); const vert = dock === 'left' || dock === 'right';
    const r = this.penRect(dock); const pd = st.penDrag; const o = {};
    const vars = (tb && tb.vars) || '';
    o.dock = dock; o.vert = vert; o.min = !!st.trayMin && !pd; o.full = !o.min; o.dragging = !!pd;
    // Docked at the top, the page moves down under the tray so the title stays readable (boards apply pn.shiftStyle).
    o.shiftStyle = dock === 'top' && !pd ? 'transform:translateY(' + c.topShift + 'px)' : 'transform:none';
    o.trayCls = (dock === 'float' ? 'pen-bottom pen-float' : 'pen-' + dock) + ' ' + (vert ? 'pen-v' : 'pen-h') + (pd ? ' pen-drag' : '');
    o.trayStyle = 'left:' + r.x + 'px;top:' + r.y + 'px;width:' + r.w + 'px;height:' + r.h + 'px;' + (pd ? 'transform:translate(' + Math.round(pd.dx) + 'px,' + Math.round(pd.dy) + 'px) scale(1.03);' : '') + vars;
    const hot = pd ? this.penZone(pd.x, pd.y) : '';
    ['bottom', 'top', 'left', 'right'].forEach((z) => { o['z_' + z] = hot === z ? 'hot' : ''; });
    // folded: the tray shrinks to its active pen, at the same dock (same figure, same colour, same orientation)
    const mw = vert ? c.thickV : c.miniLen, mh = vert ? c.miniLen : c.thick;
    const mx = vert ? r.x : Math.round(r.x + r.w / 2 - mw / 2); const my = vert ? Math.round(r.y + r.h / 2 - mh / 2) : r.y;
    o.miniStyle = 'left:' + mx + 'px;top:' + my + 'px;width:' + mw + 'px;height:' + mh + 'px;' + vars;
    o.miniCls = (dock === 'float' ? 'pen-bottom pen-float' : 'pen-' + dock) + ' ' + (vert ? 'pen-v' : 'pen-h');
    o.miniLabel = 'Show the pen tray. Current tool: ' + (tb && tb.toolName ? tb.toolName : 'pen');
    o.collapse = () => { const t = Date.now(); if (t - (this._penDropT || 0) < 400 || t - (this._gripTapT || 0) < 400) return; this.penFold(); };
    o.expand = () => this.setState({ trayMin: false });
    o.down = (e) => this.penDown(e); o.move = (e) => this.penMove(e); o.up = (e) => this.penUp(e); o.leave = () => this.penLeave();
    // the tool fan (iPhone): opens where the finger holds, arcs toward the page, clamped to the screen
    const fan = st.fan; o.fanOn = !!fan;
    if (fan) { const R = ${FAN_R + 52}; const fx = vert ? (dock === 'left' ? r.x + r.w / 2 : r.x + r.w / 2) : Math.max(c.m + R - 30, Math.min(c.W - c.m - R + 30, fan.x)); const fy = vert ? Math.max(c.top + R, Math.min(c.H - R, fan.y)) : r.y + r.h / 2;
      o.fanStyle = 'left:' + Math.round(fx) + 'px;top:' + Math.round(fy) + 'px'; o.fanArc = 'pen-fan-' + dock;
      const hx = dock === 'left' ? 30 : dock === 'right' ? -230 : -100; const hy = dock === 'bottom' ? -${FAN_R + 96} : dock === 'top' ? ${FAN_R + 66} : -16;
      o.fanHint = 'left:' + Math.max(c.m - fx, Math.min(c.W - c.m - 200 - fx, hx)) + 'px;top:' + hy + 'px';
      const names = ${JSON.stringify(Object.fromEntries(FAN_KINDS.map((k) => [k, PENS[k].name])))}; o.fanName = st.fanHover ? names[st.fanHover] + ' · lift to pick' : 'Slide to a tool and lift'; }
    ${JSON.stringify(FAN_KINDS)}.forEach((x) => { o['fh_' + x] = st.fanHover === x ? 'hot' : ''; });
    ['fountain', 'ballpoint', 'pencil', 'brush', 'marker', 'calligraphy', 'watercolor', 'softpaint', 'highlighter', 'tape', 'eraser', 'lasso', 'shape', 'text', 'ruler'].forEach((x) => { o['k_' + x] = t === x; });
    // card + colour popover beside the tray, on the side that faces the page
    // on iPhone a side-docked tray leaves too little room beside it, so the card spans the screen above the tray
    const narrow = vert && c.W - c.thick - c.m * 2 - 12 < c.cardW;
    const cw = narrow ? c.W - c.m * 2 : c.cardW;
    const cx = narrow ? c.m : vert ? (dock === 'left' ? r.x + r.w + 12 : r.x - 12 - cw) : Math.max(c.m, Math.min(c.W - c.m - cw, Math.round(r.x + r.w / 2 - cw / 2)));
    const pos = dock === 'bottom' ? 'bottom:' + (c.H - r.y + 12) + 'px' : dock === 'top' ? 'top:' + (r.y + r.h + 12) + 'px' : 'top:' + Math.max(c.top, Math.min(r.y, c.H - (c.pad ? 520 : 560))) + 'px';
    const origin = dock === 'bottom' ? 'bottom center' : dock === 'top' ? 'top center' : dock === 'left' ? 'center left' : 'center right';
    // The card's transform origin is the pen it came from (tapped pen centre, else the tray centre).
    const pf = this._penFrom || [r.x + r.w / 2, r.y + r.h / 2]; const px = Math.max(r.x, Math.min(r.x + r.w, pf[0])), py = Math.max(r.y, Math.min(r.y + r.h, pf[1]));
    const cTop = dock === 'top' ? r.y + r.h + 12 : dock === 'bottom' ? null : Math.max(c.top, Math.min(r.y, c.H - (c.pad ? 520 : 560)));
    const ox = Math.round(px - cx) + 'px'; const oy = cTop === null ? 'calc(100% + ' + Math.round(Math.max(0, py - r.y + 12)) + 'px)' : Math.round(py - cTop) + 'px';
    const penOrigin = narrow ? origin : ox + ' ' + oy;
    o.cardStyle = 'left:' + cx + 'px;' + pos + ';width:' + cw + 'px;--origin:' + penOrigin + ';' + vars;
    o.cardCls = st.cardOut ? 'pen-card-out' : ''; o.scrimCls = st.cardOut ? 'pen-scrim-out' : '';
    o.popStyle = 'left:' + (!c.pad ? Math.round((c.W - 360) / 2) : vert ? cx : Math.max(c.m, Math.min(c.W - c.m - 360, Math.round(r.x + r.w - 300)))) + 'px;' + pos + ';z-index:36;--origin:' + origin;
    o.card = !!st.trayOpen && !pd && !st.trayMin;
    o.closeCard = () => this.penCardClose();
    // iPhone: the tray's More button opens the same tool sheet as a second tap, with the tools first.
    o.openSheet = () => this.setState({ trayOpen: t || 'fountain', sheetFrom: 'more', colorPop: false, moreTools: false, tip: false });
    o.fromMore = st.sheetFrom === 'more'; o.fromPen = !o.fromMore;
    const pen = ['fountain', 'ballpoint', 'pencil', 'brush', 'marker', 'calligraphy', 'watercolor', 'softpaint'].indexOf(t) >= 0;
    o.isPen = pen; o.isHl = t === 'highlighter'; o.cardPen = pen || t === 'highlighter'; o.notPenCard = !o.cardPen; o.noSlot = !st.slot; o.hasNib = t === 'fountain' || t === 'calligraphy';
    o.isCalli = t === 'calligraphy'; o.isWater = t === 'watercolor'; o.isPencil = t === 'pencil';
    // width, opacity, pressure
    const mmv = this.penWidthMm(); o.mm = mmv; o.mmLabel = mmv.toFixed(1) + ' mm';
    o.wV = Math.round(mmv * 10); o.wVPct = Math.round((Math.min(20, Math.max(1, mmv * 10)) - 1) / 19 * 100) + '%';
    o.onW = (e) => this.pickWidth(Math.round(+e.target.value / 10 / 0.26 * 100) / 100);
    o.presets = ${JSON.stringify(PRESETS)}.map((p, i) => ({ label: p.toFixed(1), cls: Math.abs(mmv - p) < 0.05 ? 'on' : '', dot: 'width:' + (4 + i * 2.5) + 'px;height:' + (4 + i * 2.5) + 'px', pick: () => this.pickWidth(Math.round(p / 0.26 * 100) / 100), aria: 'Width ' + p.toFixed(1) + ' mm' }));
    const op = this.penOp(); o.opV = op; o.opVPct = Math.round((op - 10) / 90 * 100) + '%'; o.opLabel = op + '%'; o.onOp = (e) => this.setPenOp(+e.target.value);
    const cv = st.curve ?? 0; o.curveLabel = cv < -15 ? 'Soft' : cv > 15 ? 'Firm' : 'Natural';
    o.cvSoft = cv < -15 ? 'on' : ''; o.cvNat = Math.abs(cv) <= 15 ? 'on' : ''; o.cvFirm = cv > 15 ? 'on' : '';
    o.setSoft = () => this.setState({ curve: -40 }); o.setNat = () => this.setState({ curve: 0 }); o.setFirm = () => this.setState({ curve: 40 });
    o.curveD = 'M14 84C' + (70 - cv * 1.2) + ' ' + (80 + cv * 0.2) + ' ' + (150 + cv * 0.9) + ' ' + (36 - cv * 0.6) + ' 246 12';
    o.curveMini = 'M3 25C' + (12 - cv * 0.2) + ' ' + (24 + cv * 0.05) + ' ' + (26 + cv * 0.15) + ' ' + (10 - cv * 0.12) + ' 41 3';
    o.nowLabel = 'Now ' + Math.round(62 - cv * 0.3) + '%';
    o.curveDot = 'left:' + (54 + cv * 0.12) + '%;top:' + Math.round(46 - cv * 0.4) + 'px';
    const nib = st.nib ?? 40; o.nibV = nib; o.nibVPct = Math.round(nib / 90 * 100) + '%'; o.nibLabel = nib + '°'; o.onNib = (e) => this.setState({ nib: +e.target.value });
    // live preview stroke (same outline the page uses)
    const pts = []; for (let i = 0; i <= 40; i++) { const x = 14 + i * 7.2; pts.push([x, 34 + Math.sin(i / 40 * Math.PI * 2.2) * 15, i * 22, 0]); }
    o.prevD = this._inkOutline({ tool: t === 'eraser' || t === 'lasso' || t === 'shape' || t === 'text' || t === 'ruler' ? 'fountain' : t, pts, width: k.width * (1 - cv / 160) * 1.25 });
    const isHl = t === 'highlighter'; const cur = isHl ? k.hl : k.color;
    o.prevStyle = 'fill:' + this.colorVar(cur, isHl) + ';opacity:' + (op / 100 * (t === 'watercolor' ? 0.5 : 1));
    // colour facts and inline recent colours
    const hex = ${JSON.stringify(INK_HEX)}; const names = ${JSON.stringify(NAMES)}; const used = ${JSON.stringify(USED)};
    o.colorName = cur && cur.charAt(0) === '#' ? 'Custom colour' : (names[cur] || 'Colour');
    o.hexLine = 'Hex ' + (cur && cur.charAt(0) === '#' ? cur.toUpperCase() : (hex[cur] || '')).replace('#', '#') + ' · used on ' + (used[cur] || 1) + (used[cur] === 1 ? ' page' : ' pages');
    const base = isHl ? (c.hls || ['y', 'gr', 'p', 'bl']) : (c.colors || ['r', 'b', 't', 'k', 'n']);
    const pool = (st.recent || []).filter((x) => isHl ? base.indexOf(x) >= 0 : ['y', 'gr', 'p', 'bl'].indexOf(x) < 0).concat(base);
    const seen = {}; const rec = []; pool.forEach((x) => { if (x !== cur && !seen[x] && rec.length < ${cfg.recents}) { seen[x] = 1; rec.push(x); } });
    o.recents = rec.map((x, i) => ({ style: '--sw:' + this.colorVar(x, isHl), fill: 'background:' + this.colorVar(x, isHl), pick: () => this.pickColor(x), label: (names[x] || 'Custom colour') + (isHl ? ' highlighter' : ''), cls: i >= 2 ? 'pen-rx' : '' }));
    o.palette = (isHl ? (c.hls || ['y', 'gr', 'p', 'bl']) : (c.colors || ['a', 'k', 'b', 'r', 't', 'u'])).map((x) => ({ style: '--sw:' + this.colorVar(x, isHl), fill: 'background:' + this.colorVar(x, isHl), cls: x === cur ? 'on' : '', pick: () => this.pickColor(x), label: names[x] }));
    // options shared with the Pen box
    o.scribble = st.scribbleErase !== false; o.flipScribble = () => this.setState({ scribbleErase: st.scribbleErase === false });
    o.circle = !!st.circleLasso; o.flipCircle = () => this.setState({ circleLasso: !st.circleLasso });
    o.holdOff = (st.hold || 'short') === 'off' ? 'on' : ''; o.holdShort = (st.hold || 'short') === 'short' ? 'on' : ''; o.holdLong = st.hold === 'long' ? 'on' : '';
    o.setHoldOff = () => this.setState({ hold: 'off' }); o.setHoldShort = () => this.setState({ hold: 'short' }); o.setHoldLong = () => this.setState({ hold: 'long' });
    const HELD = ['line', 'fill', 'erase', 'none']; const hl = st.held || 'line';
    o.heldLabel = { line: 'Straight line', fill: 'Fill within lines', erase: 'Other eraser mode', none: 'Nothing' }[hl];
    o.heldNext = () => this.setState({ held: HELD[(HELD.indexOf(hl) + 1) % HELD.length] });
    o.calSoft = st.calC === 'soft' ? 'on' : ''; o.calMed = (st.calC || 'med') === 'med' ? 'on' : ''; o.calSharp = st.calC === 'sharp' ? 'on' : '';
    o.setCalSoft = () => this.setState({ calC: 'soft' }); o.setCalMed = () => this.setState({ calC: 'med' }); o.setCalSharp = () => this.setState({ calC: 'sharp' });
    o.wetDry = st.wet === 'dry' ? 'on' : ''; o.wetMed = (st.wet || 'med') === 'med' ? 'on' : ''; o.wetWet = st.wet === 'wet' ? 'on' : '';
    o.setWetDry = () => this.setState({ wet: 'dry' }); o.setWetMed = () => this.setState({ wet: 'med' }); o.setWetWet = () => this.setState({ wet: 'wet' });
    o.grain = st.grain !== false; o.flipGrain = () => this.setState({ grain: st.grain === false });
    o.savePen = () => { const n = (st.savedPens || 0) + 1; this.setState({ savedPens: n }); this.penCardClose(); const m = 'Saved to Pen box: ' + (tb ? tb.toolName : 'Pen') + ', ' + o.mmLabel + ', ' + o.colorName; if (this.say) this.say(m); else if (this.toastShow) this.toastShow(m); };
    // inspector
    const tab = st.inspTab || 'pen'; o.insp = !!st.insp; o.inspTab = tab;
    o.tPen = tab === 'pen'; o.tPage = tab === 'page'; o.tInfo = tab === 'info';
    o.tPenC = tab === 'pen' ? 'on' : ''; o.tPageC = tab === 'page' ? 'on' : ''; o.tInfoC = tab === 'info' ? 'on' : '';
    o.toPen = () => this.setState({ inspTab: 'pen' }); o.toPage = () => this.setState({ inspTab: 'page' }); o.toInfo = () => this.setState({ inspTab: 'info' });
    o.openInsp = () => this.setState({ insp: !st.insp, inspTab: st.insp ? tab : (st.inspTab || 'pen'), trayOpen: false, colorPop: false, menu: null, info: false });
    o.openInspPen = () => this.setState({ insp: true, inspTab: 'pen', trayOpen: false, colorPop: false });
    o.openInspInfo = () => this.setState({ insp: true, inspTab: 'info', menu: null, ov: null });
    o.openInspPage = () => this.setState({ insp: true, inspTab: 'page', menu: null, ov: null });
    o.closeInsp = () => this.setState({ insp: false });
    o.inspBtn = st.insp ? 'on' : '';
    // Draw with finger (core TouchSettings.finger_drawing, ADR 0001): reachable from the tray's More button in every
    // dock, from the inspector and from Settings. Boards keep either 'auto'|'always'|'never' or a boolean.
    const fv = st.finger; o.fingerOn = fv === 'always' || fv === true; o.fingerCls = o.fingerOn ? 'on' : '';
    o.fingerSub = o.fingerOn ? 'One finger draws, two scroll' : 'A finger scrolls';
    o.flipFinger = () => { const on = !o.fingerOn; this.setState({ finger: typeof fv === 'boolean' ? on : on ? 'always' : 'auto', tip: false }); const m = on ? 'Draw with finger is on' : 'Draw with finger is off. A finger scrolls'; if (this.say) this.say(m); else if (this.toastShow) this.toastShow(m); };
    return o;
  }`;
}

// ---------- pen figures ----------
// The one pen figure set: the DS "Pens and tools" drawings (kit toolArt via barrel()). Every tray, the folded
// tray and the DS test strip take their pens from here. Rule: tray pens = DS pen figures, never icon glyphs.
const figure = (kind, dev = 'ipad') => barrel(kind, G[dev].aw, G[dev].ah);

// A plain horizontal figure tray for boards that use the kit's inkBar holes (bar.t_x, bar.set_x, bar.c_x,
// bar.pick_x, bar.isPen, bar.isHl, undo/redo/clear) instead of the full dockable tray: the DS Ink test strip
// and the DS Overview hero. o: { v, tools, colors, hls, dev, clear, undo, style, varsHole }
function figureBar(o = {}) {
  const v = o.v || 'bar'; const dev = o.dev || 'ipad';
  const tool = (t) => `<button class="pen-tool {{ ${v}.t_${t} }}" onClick="{{ ${v}.set_${t} }}" aria-label="${PENS[t].name}"><span class="pen-art">${figure(t, dev)}</span></button>`;
  const name = (id) => (T.ink.find((k) => k.id === id) || T.highlighters.find((k) => k.id === id) || { name: id }).name;
  const sw = (id, hl) => `<button class="swatch swatch-s pen-sw {{ ${v}.c_${id} }}" style="--sw:var(--${hl ? 'hl' : 'ink'}-${id})" onClick="{{ ${v}.pick_${id} }}" aria-label="${name(id)}${hl ? ' highlighter' : ''}"><i style="background:var(--${hl ? 'hl' : 'ink'}-${id})"></i></button>`;
  const colors = `<span class="pen-colors"><sc-if value="{{ ${v}.isPen }}" hint-placeholder-val="{{ true }}">${(o.colors || ['a', 'k', 'r', 'b', 'n']).map((c) => sw(c)).join('')}</sc-if><sc-if value="{{ ${v}.isHl }}" hint-placeholder-val="{{ false }}">${(o.hls || ['y', 'gr', 'p', 'bl']).map((c) => sw(c, true)).join('')}</sc-if></span>`;
  const g = (ic, label, on, cls) => `<button class="gbtn pen-btn${cls ? ` {{ ${v}.${cls} }}` : ''}" onClick="{{ ${v}.${on} }}" aria-label="${label}">${icon(ic, 21)}</button>`;
  const tail = (o.undo === false ? '' : g('undo', 'Undo', 'undo', 'undoCls') + g('redo', 'Redo', 'redo', 'redoCls')) + (o.clear ? g('trash', 'Clear strokes', 'clear') : '');
  return `<div class="glass pen-fig pen-fig-${dev}" role="toolbar" aria-label="Pens" style="${o.varsHole ? `{{ ${o.varsHole} }}` : ''};${o.style || ''}"><span class="pen-tools">${(o.tools || ['fountain', 'highlighter', 'eraser', 'lasso']).map(tool).join('')}</span><span class="pen-sep"></span>${colors}${tail ? `<span class="pen-sep"></span><span class="pen-btns">${tail}</span>` : ''}</div>`;
}
// JS (class body) for the figure colours of a figureBar: the active pen shows the current colour.
const FIGURE_VARS_JS = `figVars() { const k = this._ink(); const d = { fountain: 'a', ballpoint: 'b', pencil: 'g', brush: 'r', highlighter: 'y' }; let s = '--c-lasso:var(--tint);--c-shape:var(--label2);--c-eraser:var(--label3);'; Object.keys(d).forEach((t) => { const hl = t === 'highlighter'; const c = k.tool === t ? (hl ? k.hl : k.color) : d[t]; s += '--c-' + t + ':var(--' + (hl ? 'hl' : 'ink') + '-' + c + ');'; }); return s; }`;
const FIG_CSS = ['ipad', 'iphone'].map((dev) => { const g = G[dev]; return `
.pen-fig-${dev}{height:${g.thick}px;padding:0 ${g.pad + 6}px}.pen-fig-${dev} .pen-tool{width:${g.tool}px}.pen-fig-${dev} .pen-art{width:${g.aw}px;height:${g.ah}px;transform:translateY(${g.off}px)}.pen-fig-${dev} .pen-tool.on .pen-art{transform:translateY(${g.offOn}px)}.pen-fig-${dev} .pen-sw{width:${g.sw}px}.pen-fig-${dev} .pen-btn{width:${g.btn}px}`; }).join('') + `
.pen-fig{display:flex;align-items:stretch;border-radius:30px;overflow:hidden}
.pen-fig .pen-tools,.pen-fig .pen-btns,.pen-fig .pen-colors{display:flex;align-items:center;flex-shrink:0}.pen-fig .pen-tools{align-items:stretch}
.pen-fig .pen-tool{position:relative;flex-shrink:0;display:flex;justify-content:center;align-items:flex-start;filter:drop-shadow(0 2px 3px rgba(10,14,30,.14))}
.pen-fig .pen-art{display:block;flex-shrink:0;transition:transform 260ms cubic-bezier(.2,.8,.2,1)}.pen-fig .pen-art svg{display:block}
.pen-fig .pen-sep{flex-shrink:0;align-self:center;width:1px;height:26px;margin:0 6px;background:var(--sep-strong)}
.pen-fig .pen-btn{height:44px}
[data-motion=reduced] .pen-fig .pen-art{transition:none}`;

// ---------- markup ----------
// The tray. o: { dev, v: vals prefix for barrels ('tb'), tools, slot (show the slot tool), lead: [btn], btns: [btn],
// recents (count), wheel, fold, label }. btn: { icon, label, onClick, on (class hole) }.
function tray(o) {
  const g = G[o.dev]; const v = o.v || 'tb';
  const b = (x) => `<button class="gbtn pen-btn${x.on ? ` {{ ${x.on} }}` : ''}" onClick="{{ ${x.onClick} }}" aria-label="${x.label}">${icon(x.icon, o.dev === 'ipad' ? 22 : 21, x.sw ? { sw: x.sw } : undefined)}${x.badge ? ifv(x.badge, `<i class="pen-badge" aria-label="Draw with finger is on">${icon('fingerDraw', 11, { sw: 2.2 })}</i>`) : ''}</button>`;
  const tool = (kind, hide) => `<button class="pen-tool {{ ${v}.t_${kind} }}" onClick="{{ ${v}.set_${kind} }}" aria-label="${PENS[kind].name}"><span class="pen-art">${figure(kind, o.dev)}</span></button>`;
  const tools = o.tools.map((t) => o.replaceBySlot === t ? ifv('pn.noSlot', tool(t), true) : tool(t)).join('')
    + (o.slot ? L.SLOT_TOOLS.concat(['text']).map((t) => ifv(`${v}.slot_${t}`, tool(t))).join('') : '');
  const rec = `<sc-for list="{{ pn.recents }}" as="r" hint-placeholder-count="${o.recents}"><button class="swatch swatch-s pen-sw {{ r.cls }}" style="{{ r.style }}" onClick="{{ r.pick }}" aria-label="{{ r.label }}"><i style="{{ r.fill }}"></i></button></sc-for>`;
  return `<sc-if value="{{ pn.full }}" hint-placeholder-val="{{ true }}"><div class="glass thick pen-tray {{ pn.trayCls }}" role="toolbar" aria-label="${o.label || 'Pen tray'}" style="{{ pn.trayStyle }}" onPointerDown="{{ pn.down }}" onPointerMove="{{ pn.move }}" onPointerUp="{{ pn.up }}" onPointerCancel="{{ pn.up }}" onPointerLeave="{{ pn.leave }}">
<button class="pen-grip" onClick="{{ pn.collapse }}" aria-label="Tray handle: drag to move the tray, tap to fold it"><i></i></button>
${o.lead && o.lead.length ? `<span class="pen-btns">${o.lead.map(b).join('')}</span><span class="pen-sep"></span>` : ''}<span class="pen-tools">${tools}</span>
${o.btns && o.btns.length ? `<span class="pen-sep"></span><span class="pen-btns">${o.btns.map(b).join('')}</span>` : ''}<span class="pen-sep"></span>
<span class="pen-colors"><button class="pen-cur" onClick="{{ openColor }}" aria-label="Colour: {{ pn.colorName }}. Open colours"><i></i></button>${rec}${o.wheel ? `<button class="swatch swatch-s swatch-wheel pen-sw pen-wheel" onClick="{{ openColor }}" aria-label="All colours"><i></i></button>` : ''}</span>
${o.fold && g.fold ? `<button class="gbtn pen-fold${o.foldV === false ? ' pen-fold-nov' : ''}" onClick="{{ pn.collapse }}" aria-label="Fold the pen tray">${icon('chevDown', 20, { sw: 2.2 })}</button>` : ''}</div></sc-if>
<sc-if value="{{ pn.min }}" hint-placeholder-val="{{ false }}"><button class="glass thick pen-mini {{ pn.miniCls }} anim-pop" style="{{ pn.miniStyle }}" onClick="{{ pn.expand }}" aria-label="{{ pn.miniLabel }}"><span class="pen-tool on">${MINI_KINDS.map((t) => ifv('pn.k_' + t, `<span class="pen-art">${figure(t, o.dev)}</span>`)).join('')}</span></button></sc-if>${o.dev === 'iphone' ? fanMarkup(o) : ''}`;
}
function fanMarkup(o) {
  const n = FAN_KINDS.length;
  return `<sc-if value="{{ pn.fanOn }}" hint-placeholder-val="{{ false }}"><div class="pen-fan" style="{{ pn.fanStyle }}" aria-live="polite"><div class="pen-fan-arc {{ pn.fanArc }}">${FAN_KINDS.map((k, i) => `<span class="pen-fan-i {{ pn.fh_${k} }}" data-fan="${k}" style="--a:${((i - (n - 1) / 2) * FAN_STEP).toFixed(1)}deg" aria-label="${PENS[k].name}"><span class="pen-art">${figure(k, o.dev)}</span></span>`).join('')}</div><div class="glass pen-fan-hint" style="{{ pn.fanHint }}">{{ pn.fanName }}</div></div></sc-if>`;
}

// Every tool the folded tray can show.
// iPhone tool fan: hold a tool in the tray, slide to a tool and lift (the tray stays small on a phone).
const FAN_KINDS = ['fountain', 'ballpoint', 'pencil', 'brush', 'marker', 'calligraphy', 'highlighter', 'eraser', 'lasso'];
const FAN_R = 150, FAN_STEP = 17;
const MINI_KINDS = ['fountain', 'ballpoint', 'pencil', 'brush', 'marker', 'calligraphy', 'watercolor', 'softpaint', 'highlighter', 'tape', 'eraser', 'lasso', 'shape', 'text', 'ruler'];

// Drop zones while the tray is lifted.
function zones(cfg) {
  const { W, H, m, thick, top, bottom, pad } = cfg; const z = thick + 20; const L1 = pad ? 520 : 300, V1 = pad ? 520 : 460;
  const box = (id, s, label) => `<div class="pen-zone {{ pn.z_${id} }}" style="${s}"><span>${label}</span></div>`;
  return ifv('pn.dragging', `<div class="pen-zones anim-fade" aria-hidden="true">
${box('bottom', `left:${(W - L1) / 2}px;top:${H - bottom - z + 10}px;width:${L1}px;height:${z}px`, 'Bottom')}
${box('top', `left:${(W - L1) / 2}px;top:${top - 10}px;width:${L1}px;height:${z}px`, 'Top')}
${box('left', `left:${m - 10}px;top:${Math.round(top + (H - top - bottom - V1) / 2)}px;width:${z}px;height:${V1}px`, 'Left')}
${box('right', `left:${W - m - z + 10}px;top:${Math.round(top + (H - top - bottom - V1) / 2)}px;width:${z}px;height:${V1}px`, 'Right')}</div>`);
}

// Width, opacity, pressure: the controls the card and the inspector share.
function widthBlock(o = {}) {
  return `<div class="pen-row"><span class="pen-lbl">${icon('widthIcon', 16)}Width</span><span class="pen-val num">{{ pn.mmLabel }}</span></div>
<input type="range" class="slider" min="1" max="20" step="1" value="{{ pn.wV }}" onInput="{{ pn.onW }}" aria-label="Width in tenths of a millimetre" style="--v:{{ pn.wVPct }}">
<div class="pen-presets"><sc-for list="{{ pn.presets }}" as="p" hint-placeholder-count="4"><button class="pen-preset {{ p.cls }}" onClick="{{ p.pick }}" aria-label="{{ p.aria }}"><i style="{{ p.dot }}"></i>{{ p.label }}</button></sc-for></div>`;
}
function opacityBlock() {
  return `<div class="pen-row"><span class="pen-lbl">${icon('opacity', 16)}Opacity</span><span class="pen-val num">{{ pn.opLabel }}</span></div>
<input type="range" class="slider pen-op" min="10" max="100" step="5" value="{{ pn.opV }}" onInput="{{ pn.onOp }}" aria-label="Opacity" style="--v:{{ pn.opVPct }}">`;
}
function pressureBlock(big) {
  const seg = S.segmented([{ label: 'Soft', onClick: 'pn.setSoft', on: 'pn.cvSoft' }, { label: 'Natural', onClick: 'pn.setNat', on: 'pn.cvNat' }, { label: 'Firm', onClick: 'pn.setFirm', on: 'pn.cvFirm' }], { small: true, style: big ? 'margin-top:10px' : 'flex:1' });
  if (!big) return `<div class="pen-row" style="margin-top:12px"><span class="pen-lbl">${icon('pressure', 16)}Pressure</span><svg class="pen-cmini" width="44" height="28" viewBox="0 0 44 28" aria-hidden="true"><path sc-camel-d="{{ pn.curveMini }}"/></svg>${seg}</div>`;
  return `<div class="pen-row"><span class="pen-lbl">${icon('pressure', 16)}Pressure</span><span class="pen-val tint">{{ pn.curveLabel }}</span></div>
<div class="pen-curve"><svg width="100%" height="106" viewBox="0 0 260 106" preserveAspectRatio="none" aria-hidden="true"><path d="M10 26H250M10 61H250M60 10V96M130 10V96M200 10V96" class="pen-grid"/><path sc-camel-d="{{ pn.curveD }}" class="pen-cline"/></svg><i class="pen-cdot" style="{{ pn.curveDot }}"></i><span class="pen-cl">Light</span><span class="pen-cn num">{{ pn.nowLabel }}</span><span class="pen-cr">Firm</span></div>${seg}`;
}
function extrasBlock() {
  const seg = (label, a) => `<div class="pen-row" style="margin-top:12px"><span class="pen-lbl">${label}</span>${S.segmented(a.map(([l, on, cls]) => ({ label: l, onClick: on, on: cls })), { small: true, style: 'width:210px' })}</div>`;
  return ifv('pn.isCalli', seg('Contrast', [['Soft', 'pn.setCalSoft', 'pn.calSoft'], ['Medium', 'pn.setCalMed', 'pn.calMed'], ['Sharp', 'pn.setCalSharp', 'pn.calSharp']]))
    + ifv('pn.isWater', seg('Wetness', [['Dry', 'pn.setWetDry', 'pn.wetDry'], ['Medium', 'pn.setWetMed', 'pn.wetMed'], ['Wet', 'pn.setWetWet', 'pn.wetWet']]))
    + ifv('pn.isPencil', `<label class="pen-row" style="margin-top:12px" for="pg-grain"><span class="pen-lbl">Paper grain</span><input id="pg-grain" type="checkbox" class="switch" checked="{{ pn.grain }}" onChange="{{ pn.flipGrain }}"></label>`);
}
const preview = (h = 68) => `<div class="pen-prev" style="height:${h}px"><svg width="100%" height="${h}" viewBox="0 0 320 68" preserveAspectRatio="xMidYMid meet" aria-hidden="true"><path sc-camel-d="{{ pn.prevD }}" style="{{ pn.prevStyle }}"/></svg></div>`;

// The pen card: opens on a second tap of the active tool. Pens and the highlighter get width, opacity and
// pressure; the other tools show their own options. o: { dev, inspector, penBox }
function card(o) {
  const head = `<div class="pen-chead"><span class="pen-ctitle">{{ tb.toolName }}</span><span class="pen-cdesc">{{ tb.desc }}</span><span style="flex:1"></span>${o.penBox ? `<button class="btn btn-plain btn-s" onClick="{{ openPenBox }}" style="height:32px;padding:0 4px">Pen box${icon('chevRight', 14, { sw: 2.4 })}</button>` : ''}</div>`;
  const penBody = `${preview(54)}${widthBlock()}<div style="height:6px"></div>${opacityBlock()}${ifv('pn.isPen', pressureBlock(false), true)}${extrasBlock()}
<div class="pen-cfoot">${o.inspector ? `<button class="btn btn-gray btn-s" onClick="{{ pn.openInspPen }}">${icon('sidebarRight', 16)}All pen settings</button>` : ''}<span style="flex:1"></span><button class="btn btn-tinted btn-s" onClick="{{ pn.savePen }}">${icon('plus', 14, { sw: 2.4 })}Save to Pen box</button></div>`;
  if (o.dev === 'iphone') return toolSheet(o, head, penBody);
  return ifv('pn.card', `<div class="pen-scrim {{ pn.scrimCls }}" onClick="{{ pn.closeCard }}"></div><div class="popover pen-card {{ pn.cardCls }}" role="dialog" aria-label="Pen settings" style="{{ pn.cardStyle }}">
${ifv('pn.cardPen', head + penBody, true)}${ifv('pn.notPenCard', `<div class="pen-other">${o.other || trayPanels('tb', { narrow: true, skipPen: true })}</div>`)}</div>`);
}

// iPhone: one tool sheet on every ink surface (owner decision 2). A second tap on the active pen opens it with that
// pen's settings first; the tray's More button opens it with the tools first. Medium detent, so the screen behind
// does not scale. o.grid: tool ids for the tool grid; o.extras: [[icon, label, hole, clsHole?]] for this surface
// (o.extrasTitle). An extra closes the sheet (the click bubbles to its grid).
const SHEET_GRID = ['ballpoint', 'pencil', 'brush', 'marker', 'calligraphy', 'watercolor', 'softpaint', 'tape', 'shape', 'text'];
function toolSheet(o, head, penBody) {
  const grid = o.grid === undefined ? SHEET_GRID : o.grid;
  const aid = (ic, label, on, cls) => `<button class="ink-aid ${cls ? `{{ ${cls} }}` : ''}" onClick="{{ ${on} }}" style="height:60px">${icon(ic, 21)}<span>${label}</span></button>`;
  const tools = grid.length ? `<div class="pen-slh">Pens and tools</div><div class="pen-sgrid">${grid.map((t) => aid(PENS[t].icon, PENS[t].name.replace(' pen', ''), 'tb.set_' + t, 'tb.t_' + t)).join('')}</div>` : '';
  const extras = (o.extras || []).length ? `<div class="pen-slh">${o.extrasTitle || 'More'}</div><div class="pen-sgrid" onClick="{{ pn.closeCard }}">${o.extras.map(([ic, l, on, cls]) => aid(ic, l, on, cls)).join('')}</div>` : '';
  const penSec = `<div class="pen-ssec">${ifv('pn.cardPen', head + penBody, true)}${ifv('pn.notPenCard', `<div class="pen-other">${o.other || trayPanels('tb', { narrow: true, skipPen: true })}</div>`)}</div>`;
  const rest = (fr) => `${fingerRow(fr)}${tools}${extras}`;
  const body = ifv('pn.fromPen', penSec + rest('margin:14px 0 4px'), true) + ifv('pn.fromMore', rest('margin:0 0 4px') + `<div class="pen-slh">Current tool</div>` + penSec);
  return ifv('pn.card', `<div class="pen-tsheet {{ pn.cardCls }}" style="{{ tb.vars }}">${S.sheet({ device: 'iphone', detent: 'medium', height: 470, title: 'Pens and tools', onDismiss: 'pn.closeCard', trailing: { label: 'Done', bold: true, onClick: 'pn.closeCard' }, plain: true, body })}</div>`);
}

// Inspector Pen tab (Studio-like): everything about the current pen in one column.
function penTab(o = {}) {
  const tg = (id, label, hole, on) => `<label class="row" for="${id}"><span class="row-main"><span class="row-title" style="display:block">${label}</span></span><input id="${id}" type="checkbox" class="switch" checked="{{ ${hole} }}" onChange="{{ ${on} }}"></label>`;
  return `<div class="pen-ihead"><span class="pen-ititle">{{ tb.toolName }}</span>${o.penBox ? `<button class="btn btn-plain btn-s" onClick="{{ openPenBox }}" style="height:32px;padding:0 2px">Pen box${icon('chevRight', 14, { sw: 2.4 })}</button>` : ''}</div>
${preview(72)}
<div class="pen-sec">${widthBlock()}</div>
<div class="pen-sec">${opacityBlock()}</div>
${ifv('pn.isPen', `<div class="pen-sec">${pressureBlock(true)}</div>`, true)}
<div class="pen-sec"><div class="pen-row"><span class="pen-lbl">${icon('palette', 16)}Colour</span><span class="pen-val">{{ pn.colorName }}</span></div><div class="pen-pal"><sc-for list="{{ pn.palette }}" as="c" hint-placeholder-count="6"><button class="swatch {{ c.cls }}" style="{{ c.style }}" onClick="{{ c.pick }}" aria-label="{{ c.label }}"><i style="{{ c.fill }}"></i></button></sc-for><button class="swatch swatch-wheel" onClick="{{ openColor }}" aria-label="All colours"><i></i></button></div><div class="pen-hex num">{{ pn.hexLine }}</div></div>
${ifv('pn.hasNib', `<div class="pen-sec"><div class="pen-row"><span class="pen-lbl">${icon('nib', 16)}Nib angle</span><span class="pen-val num">{{ pn.nibLabel }}</span></div><input type="range" class="slider" min="0" max="90" step="5" value="{{ pn.nibV }}" onInput="{{ pn.onNib }}" aria-label="Nib angle" style="--v:{{ pn.nibVPct }}"></div>`, true)}
${extrasBlock()}
<div class="pen-lh">Pen options</div>
<div class="list"><label class="row" for="pi-fing"><span class="row-main"><span class="row-title" style="display:block">Draw with finger</span><span class="row-sub">{{ pn.fingerSub }}</span></span><input id="pi-fing" type="checkbox" class="switch" checked="{{ pn.fingerOn }}" onChange="{{ pn.flipFinger }}"></label>${tg('pi-scr', 'Scribble to erase', 'pn.scribble', 'pn.flipScribble')}${tg('pi-cir', 'Circle to select', 'pn.circle', 'pn.flipCircle')}
<div class="row" style="gap:10px"><span class="row-main"><span class="row-title" style="display:block">Hold to shape</span></span>${S.segmented([{ label: 'Off', onClick: 'pn.setHoldOff', on: 'pn.holdOff' }, { label: 'Short', onClick: 'pn.setHoldShort', on: 'pn.holdShort' }, { label: 'Long', onClick: 'pn.setHoldLong', on: 'pn.holdLong' }], { small: true, style: 'width:168px;flex-shrink:0' })}</div>
<button class="row" onClick="{{ pn.heldNext }}"><span class="row-main"><span class="row-title" style="display:block">Held finger</span><span class="row-sub">Keep a finger on the screen while you write</span></span><span class="row-value tint" style="white-space:nowrap">{{ pn.heldLabel }}</span></button></div>
<button class="btn btn-tinted btn-wide" style="margin-top:14px" onClick="{{ pn.savePen }}">${icon('plus', 15, { sw: 2.4 })}Save to Pen box</button>`;
}

// Inspector: iPad right side panel, iPhone large sheet. o: { dev, tabs: [['pen','Pen'],['page','Page'],['info','Info']], bodies: { pen, page, info }, title }
function inspector(o) {
  const pad = o.dev === 'ipad';
  const H = { pen: ['toPen', 'tPenC', 'tPen'], page: ['toPage', 'tPageC', 'tPage'], info: ['toInfo', 'tInfoC', 'tInfo'] };
  const tabs = o.tabs.length > 1 ? S.segmented(o.tabs.map(([id, l]) => ({ label: l, onClick: 'pn.' + H[id][0], on: 'pn.' + H[id][1] })), { small: true }) : '';
  const bodies = o.tabs.map(([id]) => ifv('pn.' + H[id][2], o.bodies[id], id === 'pen')).join('');
  if (pad) return ifv('pn.insp', `<aside class="ink-panel right pen-insp" aria-label="Inspector" style="right:16px;top:${o.top || 92}px;bottom:${o.bottom ?? 16}px;width:340px;border-radius:28px;z-index:25"><div style="display:flex;align-items:center;justify-content:space-between;padding:14px 12px 0 18px"><span style="font:700 17px Inter;letter-spacing:-.3px">${o.title || 'Inspector'}</span><button class="gbtn" onClick="{{ pn.closeInsp }}" aria-label="Close inspector">${icon('close', 18)}</button></div>${tabs ? `<div style="padding:10px 14px 6px">${tabs}</div>` : ''}<div class="pen-ibody">${bodies}</div></aside>`);
  return ifv('pn.insp', S.sheet({ device: 'iphone', detent: 'large', title: o.title || 'Inspector', onDismiss: 'pn.closeInsp', trailing: { label: 'Done', bold: true, onClick: 'pn.closeInsp' }, plain: true, body: `${tabs ? `<div style="margin:0 0 10px">${tabs}</div>` : ''}<div class="pen-ibody pen-iph">${bodies}</div>` }));
}

// The Draw with finger row at the top of the tray's More tools (iPad popover, iPhone Pens and tools sheet).
let fingerN = 0;
const fingerRow = (style = '') => { fingerN += 1; return `<div class="list pen-fingrow" style="${style}"><label class="row" for="pf-${fingerN}"><span class="row-icon" style="background:var(--tint)">${icon('fingerDraw', 18, { color: '#fff' })}</span><span class="row-main"><span class="row-title" style="display:block">Draw with finger</span><span class="row-sub">{{ pn.fingerSub }}</span></span><input id="pf-${fingerN}" type="checkbox" class="switch" checked="{{ pn.fingerOn }}" onChange="{{ pn.flipFinger }}"></label></div>`; };
// Small helpers for Page / Info tabs built by each board.
const sec = (inner) => `<div class="pen-sec">${inner}</div>`;
const lh = (t) => `<div class="pen-lh">${t}</div>`;
const facts = (rows) => `<div class="list">${rows.map(([t, v]) => `<div class="row"><span class="row-main"><span class="row-title" style="display:block">${t}</span></span><span class="row-value" style="text-align:right">${v}</span></div>`).join('')}</div>`;

const PEN_CSS = (dev) => { const g = G[dev];
  // Side docks: the barrel lies with its tail sunk into the outer edge by the same amount as in the bottom tray
  // (clip) and its tip the same distance (off) from the page-side edge; the active pen lifts by the same step.
  const clip = g.ah + g.off - g.thick; const TX = g.ah / 2 - clip - g.thickV / 2; const LIFT = g.off - g.offOn; return `
.pen-shift{transition:transform 420ms cubic-bezier(.2,.8,.2,1)}[data-motion=reduced] .pen-shift{transition:none}
.pen-fan{position:absolute;z-index:70;width:0;height:0;pointer-events:none}
.pen-fan-arc{position:absolute;left:0;top:0;width:0;height:0}
.pen-fan-top{transform:rotate(180deg)}.pen-fan-left{transform:rotate(90deg)}.pen-fan-right{transform:rotate(-90deg)}
.pen-fan-i{position:absolute;left:-${g.aw / 2 + 8}px;top:-${g.ah / 2 + 8}px;width:${g.aw + 16}px;height:${g.ah + 16}px;display:flex;align-items:center;justify-content:center;pointer-events:auto;border-radius:16px;transform-origin:50% 50%;transform:rotate(var(--a)) translateY(-${FAN_R}px);animation:pen-fan-in 220ms cubic-bezier(.2,.8,.2,1) both;filter:drop-shadow(0 2px 3px rgba(0,0,0,.25))}
.pen-fan-i::before{content:'';position:absolute;inset:4px;border-radius:14px;background:var(--card);box-shadow:0 0 0 .5px var(--sep-strong),0 8px 18px -8px rgba(0,0,0,.35);z-index:-1}
.pen-fan-i.hot{transform:rotate(var(--a)) translateY(-${FAN_R + 14}px) scale(1.16)}
.pen-fan-i.hot::before{box-shadow:0 0 0 2px var(--tint),0 10px 22px -8px rgba(0,0,0,.4)}
.pen-fan-i .pen-art{display:block;position:relative}
.pen-fan-hint{position:absolute;white-space:nowrap;padding:8px 14px;border-radius:999px;font:600 14px Inter;color:var(--label)}
@keyframes pen-fan-in{from{opacity:0;transform:rotate(0deg) translateY(-20px) scale(.6)}}
@media (prefers-reduced-motion:reduce){.pen-fan-i{animation:none}}
.pen-tray{position:absolute;z-index:30;display:flex;align-items:stretch;border-radius:${dev === 'ipad' ? 30 : 28}px;overflow:hidden;padding:0 ${g.pad}px;touch-action:none;user-select:none;-webkit-user-select:none;transition:left 420ms cubic-bezier(.2,.8,.2,1),top 420ms cubic-bezier(.2,.8,.2,1),width 420ms cubic-bezier(.2,.8,.2,1),height 420ms cubic-bezier(.2,.8,.2,1),transform 420ms cubic-bezier(.2,.8,.2,1),box-shadow 260ms}
.pen-tray.pen-v{flex-direction:column;padding:${g.padV}px 0}
.pen-tray.pen-drag{transition:box-shadow 200ms;box-shadow:0 0 0 1px var(--tint),0 24px 60px -12px rgba(10,14,30,.45);z-index:60;cursor:grabbing}
.pen-tools,.pen-btns,.pen-colors{display:flex;align-items:center;flex-shrink:0}
.pen-tools{align-items:stretch}
.pen-v .pen-tools,.pen-v .pen-btns,.pen-v .pen-colors{flex-direction:column}
.pen-grip{flex-shrink:0;width:${g.grip}px;display:flex;align-items:center;justify-content:center;cursor:grab}
.pen-grip>i{width:5px;height:22px;border-radius:3px;background:var(--label4)}
.pen-v .pen-grip{width:auto;height:${g.grip}px}.pen-v .pen-grip>i{width:22px;height:5px}
.pen-tool{position:relative;width:${g.tool}px;flex-shrink:0;display:flex;justify-content:center;align-items:flex-start;overflow:visible}
.pen-tool .pen-art{display:block;width:${g.aw}px;height:${g.ah}px;flex-shrink:0;transition:transform 260ms cubic-bezier(.2,.8,.2,1)}
.pen-tool .pen-art svg{display:block}
.pen-tool{filter:drop-shadow(0 2px 3px rgba(10,14,30,.14))}
.pen-bottom .pen-art{transform:translateY(${g.off}px)}.pen-bottom .pen-tool.on .pen-art{transform:translateY(${g.offOn}px)}
.pen-top .pen-tool{align-items:flex-end}.pen-top .pen-art{transform:rotate(180deg) translateY(${g.off}px)}.pen-top .pen-tool.on .pen-art{transform:rotate(180deg) translateY(${g.offOn}px)}
.pen-v .pen-tool{width:100%;height:${g.tool}px;display:block}
.pen-v .pen-art{position:absolute;left:50%;top:50%;margin:-${g.ah / 2}px 0 0 -${g.aw / 2}px}
.pen-left .pen-art{transform:translateX(${TX}px) rotate(90deg)}.pen-left .pen-tool.on .pen-art{transform:translateX(${TX + LIFT}px) rotate(90deg)}
.pen-right .pen-art{transform:translateX(${-TX}px) rotate(-90deg)}.pen-right .pen-tool.on .pen-art{transform:translateX(${-TX - LIFT}px) rotate(-90deg)}
.pen-sep{flex-shrink:0;align-self:center;width:1px;height:26px;margin:0 ${(g.sep - 1) / 2}px;background:var(--sep-strong)}
.pen-v .pen-sep{width:26px;height:1px;margin:${(g.sep - 1) / 2}px 0}
.pen-btn{width:${g.btn}px;height:44px;position:relative}
.pen-badge{position:absolute;right:2px;top:4px;width:17px;height:17px;border-radius:50%;background:var(--tint);color:#fff;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 2px var(--card)}
.pen-fingrow .row-icon{width:30px;height:30px;border-radius:8px;display:flex;align-items:center;justify-content:center;flex-shrink:0}
.pen-cur{width:${g.cur}px;height:44px;flex-shrink:0;display:flex;align-items:center;justify-content:center}
.pen-cur>i{width:${dev === 'ipad' ? 24 : 22}px;height:${dev === 'ipad' ? 24 : 22}px;border-radius:50%;background:var(--c-cur);box-shadow:0 0 0 2.5px var(--card),0 0 0 5px var(--c-cur),inset 0 0 0 .5px rgba(0,0,0,.15)}
.pen-sw{width:${g.sw}px}
.pen-v .pen-cur{height:${g.cur}px;width:44px}.pen-v .pen-sw{height:${g.sw}px;width:44px}.pen-v .pen-btns>.gbtn{height:${g.btn}px;min-height:0}
.pen-v .pen-rx,.pen-v .pen-wheel,.pen-v .pen-fold-nov{display:none}
.pen-fold{width:${g.fold || 44}px;height:44px;align-self:center}
.pen-top .pen-fold svg{transform:rotate(180deg)}.pen-left .pen-fold svg{transform:rotate(90deg)}.pen-right .pen-fold svg{transform:rotate(-90deg)}
.pen-mini{position:absolute;z-index:30;border-radius:${dev === 'ipad' ? 30 : 28}px;overflow:hidden;display:flex;justify-content:center;padding:0;color:var(--label)}
.pen-mini.pen-h .pen-tool{height:100%}.pen-mini.pen-top{align-items:flex-end}.pen-mini.pen-bottom{align-items:flex-start}
.pen-mini.pen-v .pen-tool{height:100%}
.pen-zones{position:absolute;inset:0;z-index:55;pointer-events:none}
.pen-zone{position:absolute;border-radius:28px;border:1.5px dashed color-mix(in srgb,var(--tint) 55%,transparent);background:color-mix(in srgb,var(--tint) 7%,transparent);display:flex;align-items:center;justify-content:center;transition:background-color 160ms,border-color 160ms}
.pen-zone>span{font:600 12px Inter;color:var(--tint-text);opacity:.8}
.pen-zone.hot{background:color-mix(in srgb,var(--tint) 18%,transparent);border-style:solid;border-color:var(--tint)}
.pen-scrim{position:absolute;inset:0;z-index:35}
.pen-card{z-index:36;padding:14px 16px 14px;max-height:${dev === 'ipad' ? 560 : 600}px;overflow:auto}
.pen-chead{display:flex;align-items:baseline;gap:8px;min-height:30px}
.pen-ctitle{font:600 15px Inter;letter-spacing:-.2px;white-space:nowrap}.pen-cdesc{font:500 12.5px Inter;color:var(--label2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}
.pen-prev{margin:6px 0 8px;border-radius:14px;background:var(--page);box-shadow:inset 0 0 0 .5px var(--sep-strong);display:flex;align-items:center;overflow:hidden}
.pen-row{display:flex;align-items:center;gap:10px;min-height:30px}
.pen-lbl{display:inline-flex;align-items:center;gap:6px;font:600 13.5px Inter;color:var(--label);white-space:nowrap;flex-shrink:0}.pen-lbl svg{color:var(--label2)}
.pen-val{margin-left:auto;font:500 13.5px Inter;color:var(--label2)}.pen-val.tint{color:var(--tint-text)}
.pen-presets{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:6px;margin-top:4px}
.pen-preset{height:34px;border-radius:10px;background:var(--fill);display:flex;align-items:center;justify-content:center;gap:6px;font:600 12.5px Inter;color:var(--label);font-variant-numeric:tabular-nums}
.pen-preset>i{border-radius:50%;background:var(--label)}
.pen-preset.on{background:var(--tint-soft);color:var(--tint-text);box-shadow:inset 0 0 0 1.5px var(--tint)}.pen-preset.on>i{background:var(--tint)}
.pen-cmini{flex-shrink:0}.pen-cmini path,.pen-cline{fill:none;stroke:var(--tint);stroke-width:2.2;stroke-linecap:round}
.pen-cfoot{display:flex;align-items:center;gap:8px;margin-top:14px;padding-top:12px;border-top:.5px solid var(--sep)}
.pen-other .ink-shapes{grid-template-columns:repeat(8,minmax(0,1fr))}
.pen-other .seg{width:auto!important;flex:1;min-width:0}
.pen-other [style*="justify-content:space-between"]{flex-wrap:wrap}
.pen-other .btn-s{white-space:nowrap}
.pen-insp .pen-ibody,.pen-ibody{flex:1;overflow:auto;padding:4px 16px 20px}
.pen-ibody.pen-iph{padding:0 0 24px}
.pen-ihead{display:flex;align-items:center;justify-content:space-between;margin:6px 0 2px}.pen-ititle{font:700 16px Inter;letter-spacing:-.2px}
.pen-sec{padding:10px 0 12px;border-bottom:.5px solid var(--sep)}
.pen-lh{font:600 13px Inter;color:var(--label2);padding:16px 4px 6px}
.pen-curve{position:relative;margin-top:6px;border-radius:12px;background:var(--fill);overflow:hidden;height:106px}
.pen-grid{stroke:var(--sep-strong);stroke-width:1;fill:none}
.pen-cdot{position:absolute;width:12px;height:12px;margin:-6px 0 0 -6px;border-radius:50%;background:#fff;box-shadow:0 0 0 2px var(--tint),0 1px 3px rgba(0,0,0,.25);transition:left 260ms,top 260ms}
.pen-cl,.pen-cr,.pen-cn{position:absolute;bottom:5px;font:600 10.5px Inter;color:var(--label3)}.pen-cl{left:10px}.pen-cr{right:10px}.pen-cn{left:50%;transform:translateX(-50%);color:var(--label2)}
.pen-pal{display:flex;justify-content:space-between;margin-top:6px}
.pen-hex{font:500 12px Inter;color:var(--label3);margin-top:6px}
.pen-paper{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px;margin-top:6px}
.pen-paper>button{display:flex;flex-direction:column;align-items:center;gap:5px;font:600 12px Inter;color:var(--label2)}
.pen-paper>button>span.page{width:100%;aspect-ratio:3/4;border-radius:8px;box-shadow:var(--sh-tile)}
.pen-paper>button.on{color:var(--tint-text)}.pen-paper>button.on>span.page{box-shadow:0 0 0 2.5px var(--tint),var(--sh-tile)}
.pen-pc{display:flex;gap:12px;margin-top:6px}
.pen-pc>button{width:34px;height:34px;border-radius:50%;box-shadow:inset 0 0 0 1px var(--sep-strong)}
.pen-pc>button.on{box-shadow:inset 0 0 0 1px var(--sep-strong),0 0 0 2.5px var(--bg2),0 0 0 4.5px var(--tint)}
.pen-aids{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:8px;margin-top:6px}
.pen-aids .ink-aid{height:58px;font-size:11.5px}
[data-motion=reduced] .pen-tray,[data-motion=reduced] .pen-tool .pen-art{transition:none}
@media (prefers-reduced-motion:reduce){.pen-tray,.pen-tool .pen-art{transition:none}}
[data-contrast=more] .pen-zone{border-width:2px}
[data-contrast=more] .pen-tray,[data-contrast=more] .pen-mini{box-shadow:0 0 0 1.5px var(--label)}[data-contrast=more] .pen-grip>i{background:var(--label)}[data-contrast=more] .pen-preset.on{box-shadow:inset 0 0 0 2px var(--label)}
/* Motion-PenTray is the spec (300 ms, ease out): the glass morphs. Unfolding grows the tray out of the folded
   button along its length; the pen card grows out of the tray at its anchor (--origin). Fill backwards only, so a
   finished animation never makes the tray a backdrop root (glass blur stays). */
@keyframes pen-unfold-h{from{opacity:0;scale:.22 1}}@keyframes pen-unfold-v{from{opacity:0;scale:1 .22}}
@keyframes pen-card-in{from{opacity:0;transform:scale(.62,.3)}45%{opacity:1}}
.pen-tray.pen-h{animation:pen-unfold-h 300ms cubic-bezier(.2,.8,.2,1) backwards}.pen-tray.pen-v{animation:pen-unfold-v 300ms cubic-bezier(.2,.8,.2,1) backwards}
.pen-card{animation:pen-card-in 300ms cubic-bezier(.2,.8,.2,1) backwards}
.pen-tray.pen-drag{animation:none}
[data-motion=reduced] .pen-mini,[data-motion=reduced] .pen-zones,[data-motion=reduced] .pen-tray{animation:none}
[data-motion=reduced] .pen-card{animation:lm-fade-in 160ms linear backwards}
@keyframes pen-card-out{to{opacity:0;transform:scale(.12)}}@keyframes pen-card-fade{to{opacity:0}}
.pen-card.pen-card-out{animation:pen-card-out 220ms cubic-bezier(.4,0,1,1) forwards;pointer-events:none}.pen-scrim-out{pointer-events:none}
[data-motion=reduced] .pen-card.pen-card-out{animation:pen-card-fade 160ms linear forwards}
.pen-slh{font:600 12.5px Inter;color:var(--label2);margin:16px 0 8px}
.pen-sgrid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:8px}
.pen-ssec{padding:2px 0 0}
@keyframes pen-sheet-out{to{transform:translateY(calc(100% + 12px))}}@keyframes pen-scrim-out{to{opacity:0}}
.pen-tsheet.pen-card-out .sheet{animation:pen-sheet-out 220ms cubic-bezier(.4,0,1,1) forwards;pointer-events:none}.pen-tsheet.pen-card-out .scrim{animation:pen-scrim-out 220ms linear forwards;pointer-events:none}
[data-motion=reduced] .pen-tsheet.pen-card-out .sheet{animation:pen-card-fade 160ms linear forwards}
@media (prefers-reduced-motion:reduce){.pen-tray,.pen-card{animation:none}}
`; };

module.exports = { toolSheet, fingerRow, figure, figureBar, FIGURE_VARS_JS, FIG_CSS, G, cfgFor, penLogic, tray, zones, card, penTab, inspector, PEN_CSS, sec, lh, facts, widthBlock, opacityBlock, pressureBlock };
