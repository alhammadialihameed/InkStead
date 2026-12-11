// Ink role helpers (Lumen): the kit's INK_LOGIC extended with the pen-engine options of the core
// (precise eraser with filters, scribble-to-erase, circle-to-lasso, rectangle lasso, mostly/fully inside,
// ruler snapping, mirror axes, straighten, restyle with live preview and restore, copy/cut/paste,
// convert to text objects), plus the pen tray, colour picker and shared sheet pieces.
// Everything here is prefixed "ink" in names so it never collides with the kit.
'use strict';
const path = require('path');
const KIT = path.join(__dirname, '../../kit');
const page = require(KIT + '/page');
const S = require(KIT + '/shell');
const K = require(KIT + '/ink');
const T = require(KIT + '/tokens');
const Th = require(KIT + '/tiles');
const C = require(KIT + '/content');
const { icon } = require(KIT + '/icons');

const OUT = path.join(__dirname, '../../project');
const PNG = path.join(__dirname, '../../png/ink');

// ---------- logic: kit INK_LOGIC with renamed base handlers + our extensions ----------
const BASE = K.INK_LOGIC
  .replace(/\b_inkDown\(e, s\) \{/, '_inkDownBase(e, s) {')
  .replace(/\b_inkMove\(e, s\) \{/, '_inkMoveBase(e, s) {')
  .replace(/\b_inkUp\(e, s\) \{/, '_inkUpBase(e, s) {')
  .replace(/\b_inkErase\(p, s\) \{/, '_inkEraseBase(p, s) {');
if (!/_inkUpBase\(e, s\) \{/.test(BASE) || !/_inkEraseBase\(p, s\) \{/.test(BASE)) throw new Error('INK_LOGIC rename failed');
// Strokes remember the pen's opacity and pressure curve (set in the pen card / inspector, see gen/pen).
const PEN_PATCH = [
  ["const st = { id: n, s, pts, tool: k.tool, color: k.tool === 'highlighter' ? k.hl : k.color, width: k.width };", "const st = { id: n, s, pts, tool: k.tool, color: k.tool === 'highlighter' ? k.hl : k.color, width: k.width, op: this.penOp ? this.penOp() / 100 : 1, cv: this.state.curve || 0 };"],
  ["live: { s, pts: [p], tool: k.tool, color: k.tool === 'highlighter' ? k.hl : k.color, width: k.width, id: 0 }", "live: { s, pts: [p], tool: k.tool, color: k.tool === 'highlighter' ? k.hl : k.color, width: k.width, id: 0, op: this.penOp ? this.penOp() / 100 : 1, cv: this.state.curve || 0 }"],
  ["const op = st.tool === 'pencil' ? '.82' : st.tool === 'watercolor' ? '.38' : st.tool === 'marker' ? '.92' : st.tool === 'tape' ? '.8' : '1';\n    return { id: st.id, d: this._inkOutline(st), cls, fill: known ? '' : st.color, op };",
   "const op0 = st.tool === 'pencil' ? .82 : st.tool === 'watercolor' ? .38 : st.tool === 'marker' ? .92 : st.tool === 'tape' ? .8 : 1;\n    const op = String(Math.round(op0 * (st.op == null ? 1 : st.op) * 100) / 100);\n    return { id: st.id, d: this._inkOutline(st.cv ? Object.assign({}, st, { width: st.width * (1 - st.cv / 160) }) : st), cls, fill: known ? '' : st.color, op };"],
];
let BASE2 = BASE;
PEN_PATCH.forEach(([a, b]) => { const a2 = a.replace(/\\n/g, '\n'); if (BASE2.indexOf(a2) < 0) throw new Error('pen patch failed: ' + a.slice(0, 40)); BASE2 = BASE2.replace(a2, b.replace(/\\n/g, '\n')); });

const EXT = `
  _inkDown(e, s) {
    if (this.inkBlocked && this.inkBlocked(s)) return;
    if (this.inkTouched) this.inkTouched(s);
    if (this._ink().tool === 'text' && this.inkTextAt) { if (!e.button) this.inkTextAt(this._inkPt(e), s); return; }
    this._inkDownBase(e, s);
  }
  _inkMove(e, s) {
    const d = this._drag;
    if (d && d.s === s && d.mode === 'lasso' && this.state.lassoRect) {
      const p = this._inkPt(e), a = d.pts[0];
      d.pts = [a, [p[0], a[1], p[2], 0], p, [a[0], p[1], p[2], 0]];
      this._inkSet({ lasso: { s, pts: d.pts.slice() } });
      return;
    }
    this._inkMoveBase(e, s);
  }
  _inkKind(x) { return x.tool === 'highlighter' ? 'hl' : x.tool === 'shape' ? 'shapes' : x.tool === 'tape' ? 'tape' : 'ink'; }
  _inkBounds(pts) { let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9, len = 0; pts.forEach((p, i) => { x0 = Math.min(x0, p[0]); y0 = Math.min(y0, p[1]); x1 = Math.max(x1, p[0]); y1 = Math.max(y1, p[1]); if (i) len += Math.hypot(p[0] - pts[i - 1][0], p[1] - pts[i - 1][1]); }); return { x0, y0, x1, y1, w: x1 - x0, h: y1 - y0, len }; }
  _inkPick(poly, s, full) {
    const k = this._ink(); const st = this.state; const kinds = st.lassoKinds || { ink: true, hl: true, shapes: true, tape: true };
    const need = full || st.lassoFull ? 1 : 0.6;
    const inside = (x, y) => { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) { const a = poly[i], b = poly[j]; if ((a[1] > y) !== (b[1] > y) && x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1] || 1e-6) + a[0]) c = !c; } return c; };
    if (poly.length < 3) return [];
    return k.strokes.filter((x) => x.s === s && kinds[this._inkKind(x)] !== false && x.pts.filter((q) => inside(q[0], q[1])).length >= x.pts.length * need - 1e-6).map((x) => x.id);
  }
  _inkIsScribble(pts) {
    if (pts.length < 12) return false;
    const b = this._inkBounds(pts); let rev = 0, dir = 0, ax = pts[0][0];
    pts.forEach((p) => { const dx = p[0] - ax; if (Math.abs(dx) > 6) { const sg = dx > 0 ? 1 : -1; if (dir && sg !== dir) rev += 1; dir = sg; ax = p[0]; } });
    return rev >= 5 && b.len > 4 * Math.max(b.w, b.h, 1) && b.w > 24;
  }
  _inkUnder(pts, s) {
    const b = this._inkBounds(pts); const k = this._ink();
    return k.strokes.filter((x) => x.s === s && x.pts.filter((q) => q[0] > b.x0 - 4 && q[0] < b.x1 + 4 && q[1] > b.y0 - 6 && q[1] < b.y1 + 6).length >= x.pts.length * 0.5).map((x) => x.id);
  }
  _inkIsLoop(pts) { const b = this._inkBounds(pts); const a = pts[0], z = pts[pts.length - 1]; return b.len > 140 && Math.hypot(z[0] - a[0], z[1] - a[1]) < 0.12 * b.len && b.w * b.h > 2500; }
  _inkSnapRuler(pts) {
    const st = this.state; const a = (st.rulerA || 0) * Math.PI / 180; const ux = Math.cos(a), uy = Math.sin(a); const cx = st.rulerX || 0, cy = st.rulerY || 0;
    const dist = (p) => (p[0] - cx) * -uy + (p[1] - cy) * ux;
    const near = pts.filter((p) => Math.abs(dist(p)) < 26).length;
    if (near < pts.length * 0.7) return pts;
    return pts.map((p) => { const d = dist(p); return [p[0] + uy * d, p[1] - ux * d, p[2], p[3]]; });
  }
  _inkUp(e, s) {
    const d = this._drag; const st = this.state;
    if (!d || d.s !== s) { this._inkUpBase(e, s); return; }
    const k = this._ink();
    if (d.mode === 'lasso') { this._drag = null; const sel = this._inkPick(d.pts, s); this._inkSet({ lasso: null, sel }); if (this.inkSelected_) this.inkSelected_(sel.length); return; }
    if (d.mode === 'draw') {
      const pen = ['highlighter', 'shape', 'tape'].indexOf(k.tool) < 0;
      if (st.scribbleErase !== false && pen && this._inkIsScribble(d.pts)) {
        const hit = this._inkUnder(d.pts, s);
        if (hit.length) { this._drag = null; this._inkCommit(k.strokes.filter((x) => hit.indexOf(x.id) < 0), { live: null, sel: [] }); if (this.inkNote) this.inkNote(hit.length === 1 ? this._tf('Scribbled out 1 stroke') : this._tf('Scribbled out {0} strokes', hit.length)); return; }
      }
      if (st.circleLasso && pen && this._inkIsLoop(d.pts)) {
        const sel = this._inkPick(d.pts, s, true);
        if (sel.length) { this._drag = null; this._inkSet({ live: null, sel, tool: 'lasso' }); if (this.inkSelected_) this.inkSelected_(sel.length); return; }
      }
      if (st.ruler && st.rulerSnap !== false && ['eraser', 'lasso'].indexOf(k.tool) < 0) d.pts = this._inkSnapRuler(d.pts);
    }
    this._inkUpBase(e, s);
    if (d.mode === 'draw' && st.mirror) this._inkMirrorLast(s);
    if (d.mode === 'draw' && this.inkDrawn) this.inkDrawn(s);
  }
  _inkMirrorLast(s) {
    const st = this.state; const W = st.mirrorW || 1180, H = st.mirrorH || 820; const ax = st.mirror;
    setTimeout(() => {
      const k = this._ink(); const last = k.strokes[k.strokes.length - 1]; if (!last || last.s !== s) return;
      let n = k.n; const add = [];
      const mk = (fx, fy) => { n += 1; add.push(Object.assign({}, last, { id: n, pts: last.pts.map((p) => [fx ? W - p[0] : p[0], fy ? H - p[1] : p[1], p[2], p[3]]) })); };
      if (ax === 'lr' || ax === 'four') mk(true, false);
      if (ax === 'tb' || ax === 'four') mk(false, true);
      if (ax === 'four') mk(true, true);
      this._inkSet({ strokes: k.strokes.concat(add), n });
    }, 0);
  }
  _inkErase(p, s) {
    const st = this.state, k = this._ink(); const kinds = st.eraseKinds || { ink: true, hl: true, shapes: true, tape: true };
    const only = st.eraseOnlyColor ? k.color : null; const r = st.eraserSize || 12;
    const ok = (x) => x.s === s && kinds[this._inkKind(x)] !== false && (!only || x.color === only);
    if (st.eraserMode === 'precise') {
      let n = k.n, changed = false; const out = [];
      k.strokes.forEach((x) => {
        if (!ok(x)) { out.push(x); return; }
        const near = (q) => Math.hypot(q[0] - p[0], q[1] - p[1]) < r + (x.width || 2) / 2;
        if (!x.pts.some(near)) { out.push(x); return; }
        changed = true; let cur = [];
        x.pts.forEach((q) => { if (near(q)) { if (cur.length > 1) { n += 1; out.push(Object.assign({}, x, { id: n, pts: cur })); } cur = []; } else cur.push(q); });
        if (cur.length > 1) { n += 1; out.push(Object.assign({}, x, { id: n, pts: cur })); }
      });
      if (changed) this._inkSet({ strokes: out, n, sel: [] });
      return;
    }
    const keep = k.strokes.filter((x) => !ok(x) || !x.pts.some((q) => Math.hypot(q[0] - p[0], q[1] - p[1]) < r + (x.width || 2)));
    if (keep.length !== k.strokes.length) this._inkSet({ strokes: keep, sel: [] });
  }
  inkEraseKind(s, kind) { const k = this._ink(); const ids = k.strokes.filter((x) => x.s === s && this._inkKind(x) === kind).map((x) => x.id); if (ids.length) this._inkCommit(k.strokes.filter((x) => ids.indexOf(x.id) < 0), { sel: [] }); return ids.length; }
  inkCountKind(s, kind) { return this._ink().strokes.filter((x) => x.s === s && this._inkKind(x) === kind).length; }
  // pick a tool and its remembered colour and width in one state write
  inkPick(tool, color, width) {
    const k = this._ink(); const patch = { tool, sel: [], lasso: null };
    if (tool === 'highlighter') { if (color) patch.hl = color; } else if (color) patch.color = color;
    if (width) patch.width = width;
    this._inkSet(patch);
  }
  _inkSelStrokes() { const k = this._ink(); return k.strokes.filter((x) => k.sel.indexOf(x.id) >= 0); }
  inkCopySel() { this._clip = this._inkSelStrokes().map((x) => JSON.parse(JSON.stringify(x))); return this._clip.length; }
  inkCutSel() { const n = this.inkCopySel(); this.inkDeleteSel(); return n; }
  inkPaste(s) {
    if (!this._clip || !this._clip.length) return 0; const k = this._ink(); let n = k.n; const ids = [];
    const add = this._clip.map((x) => { n += 1; ids.push(n); return Object.assign({}, x, { id: n, s, pts: x.pts.map((p) => [p[0] + 30, p[1] + 30, p[2], p[3]]) }); });
    this._inkCommit(k.strokes.concat(add), { sel: ids, n, tool: 'lasso' }); return add.length;
  }
  inkStraighten() {
    const k = this._ink(); const sel = this._inkSelStrokes(); if (!sel.length) return;
    const all = []; sel.forEach((x) => x.pts.forEach((p) => all.push(p)));
    const mx = all.reduce((a, p) => a + p[0], 0) / all.length, my = all.reduce((a, p) => a + p[1], 0) / all.length;
    let sxx = 0, sxy = 0; all.forEach((p) => { sxx += (p[0] - mx) * (p[0] - mx); sxy += (p[0] - mx) * (p[1] - my); });
    const ang = Math.atan2(sxy, sxx || 1); const c = Math.cos(-ang), sn = Math.sin(-ang);
    const ids = k.sel; this._inkCommit(k.strokes.map((x) => ids.indexOf(x.id) < 0 ? x : Object.assign({}, x, { pts: x.pts.map((p) => [mx + (p[0] - mx) * c - (p[1] - my) * sn, my + (p[0] - mx) * sn + (p[1] - my) * c, p[2], p[3]]) })));
  }
  inkRestyleStart() { const k = this._ink(); this._orig = {}; k.strokes.forEach((x) => { if (k.sel.indexOf(x.id) >= 0) this._orig[x.id] = x.pts; }); this._origStrokes = k.strokes; }
  _inkTidy(pts, amt) {
    let out = pts.map((p) => p.slice()); const passes = Math.round(amt * 6);
    for (let j = 0; j < passes; j++) out = out.map((p, i) => { if (i === 0 || i === out.length - 1) return p; const a = out[i - 1], b = out[i + 1]; return [(a[0] + p[0] * 2 + b[0]) / 4, (a[1] + p[1] * 2 + b[1]) / 4, p[2], p[3]]; });
    return out;
  }
  inkRestyle(amt) {
    if (!this._orig) this.inkRestyleStart(); const k = this._ink(); const o = this._orig;
    const ys = []; Object.keys(o).forEach((id) => o[id].forEach((p) => ys.push(p[1]))); const my = ys.reduce((a, b) => a + b, 0) / (ys.length || 1);
    this._inkSet({ strokes: k.strokes.map((x) => o[x.id] ? Object.assign({}, x, { pts: this._inkTidy(o[x.id], amt).map((p) => [p[0], p[1] + (my - p[1]) * amt * 0.12, p[2], p[3]]) }) : x) });
  }
  inkRestore() { if (!this._orig) return; const k = this._ink(); const o = this._orig; this._inkSet({ strokes: k.strokes.map((x) => o[x.id] ? Object.assign({}, x, { pts: o[x.id] }) : x) }); }
  inkRestyleDone() { if (!this._orig) return; const k = this._ink(); this._inkSet({ undo: k.undo.concat([this._origStrokes]).slice(-60), redo: [] }); this._orig = null; this._origStrokes = null; }
  inkSelBox(s) { const k = this._ink(); return k.sel.length ? this._inkBox(k.sel, s) : null; }
  // selected strokes as paths plus a viewBox, to show a selection inside a card or sheet
  inkSelPreview(s) {
    const k = this._ink(); const b = this.inkSelBox(s);
    const items = k.strokes.filter((x) => k.sel.indexOf(x.id) >= 0).map((x) => this._inkItem(x));
    return { items, viewBox: b ? b.x + ' ' + b.y + ' ' + b.w + ' ' + b.h : '0 0 10 10', has: items.length > 0 };
  }
  // remove the selection and return its box (convert to text, to shapes)
  inkTakeSel(s) { const b = this.inkSelBox(s); this.inkDeleteSel(); return b; }`;

const INK_PLUS = BASE2 + EXT;

// ---------- palettes, pens ----------
const INKS = T.ink.map((k) => ({ id: k.id, name: k.name }));
const HLS = T.highlighters.map((k) => ({ id: k.id, name: k.name }));
const PENS = {
  fountain: { name: 'Fountain pen', icon: 'fountain' }, ballpoint: { name: 'Ballpoint', icon: 'ballpoint' }, pencil: { name: 'Pencil', icon: 'pencil' },
  brush: { name: 'Brush', icon: 'brush' }, marker: { name: 'Marker', icon: 'markerPen' }, highlighter: { name: 'Highlighter', icon: 'highlighter' },
  calligraphy: { name: 'Calligraphy pen', icon: 'calligraphy' }, watercolor: { name: 'Watercolor', icon: 'watercolor' }, softpaint: { name: 'SoftPaint', icon: 'softpaint' },
  tape: { name: 'Tape', icon: 'tape' }, eraser: { name: 'Eraser', icon: 'eraser' }, lasso: { name: 'Lasso', icon: 'lasso' },
  ruler: { name: 'Ruler', icon: 'ruler' }, shape: { name: 'Shapes', icon: 'shapes' }, text: { name: 'Text box', icon: 'textBox' },
};
const WIDTHS = [0.8, 1.4, 2.4, 3.8, 5.6];
const MM = { 0.8: '0.2 mm', 1.4: '0.4 mm', 2.4: '0.6 mm', 3.8: '1.0 mm', 5.6: '1.5 mm' };

// Barrel art whose colour band follows a CSS variable (--c-<kind>), so one static drawing serves every colour.
function barrel(kind, w = 36, h = 84) {
  return K.toolArt(kind === 'shape' ? 'shapes' : kind, '#010203', w, h).replace(/fill="#010203"/g, `style="fill:var(--c-${kind})"`);
}

// ---------- tiny markup helpers ----------
const ifv = (hole, inner, ph = false) => `<sc-if value="{{ ${hole} }}" hint-placeholder-val="{{ ${ph} }}">${inner}</sc-if>`;
const btn = (o, inner, cls, style) => S.control(o, inner, cls, style);
const ai = (label = 'AI') => `<span class="badge-ai">${label}</span>`;
// A list section with a heading, matching the kit's list style.
const group = (head, rows, foot) => `${head ? `<div class="list-head" style="padding:16px 16px 6px;font:600 13px Inter;color:var(--label2)">${head}</div>` : ''}${S.list(rows)}${foot ? `<div class="list-foot" style="padding:6px 16px 0;font:500 12.5px/17px Inter;color:var(--label2)">${foot}</div>` : ''}`;
// A row whose right side is a segmented control (2–4 options). opts: [[label, onHole, onClassHole]]
const segRow = (title, opts, o = {}) => `<div class="row" style="gap:12px">${o.icon ? `<span class="row-icon" style="background:${o.iconBg || 'var(--tint-fill)'}">${icon(o.icon, 18, { color: '#fff', sw: 1.9 })}</span>` : ''}<span class="row-main"><span class="row-title" style="display:block">${title}</span>${o.sub ? `<span class="row-sub">${o.sub}</span>` : ''}</span>${S.segmented(opts.map(([label, on, cls]) => ({ label, onClick: on, on: cls })), { small: true, style: `width:${o.w || opts.length * 86}px;flex-shrink:0` })}</div>`;
// slider row: hole names for value (0..100 for --v), handler and label text
const sliderRow = (title, valHole, onHole, labelHole, o = {}) => `<div class="row" style="flex-direction:column;align-items:stretch;gap:2px;padding-top:12px"><div style="display:flex;justify-content:space-between"><span class="row-title">${title}</span><span class="sec num" style="font:500 14px Inter">{{ ${labelHole} }}</span></div><input type="range" class="slider" min="${o.min ?? 0}" max="${o.max ?? 100}" step="${o.step ?? 1}" value="{{ ${valHole} }}" onInput="{{ ${onHole} }}" aria-label="${title}" style="--v:{{ ${valHole}Pct }}"></div>`;

// Colour swatch buttons for a hole prefix `v` (vals provide c_<id> class + pick_<id> handler).
function swatches(v, ids, o = {}) {
  return ids.map((id) => {
    const hl = HLS.some((h) => h.id === id) && o.hl; const nm = (hl ? HLS : INKS).find((k) => k.id === id).name;
    return `<button class="swatch${o.small ? ' swatch-s' : ''} {{ ${v}.c_${id} }}" style="--sw:var(--${hl ? 'hl' : 'ink'}-${id})" onClick="{{ ${v}.pick_${id} }}" aria-label="${nm}${hl ? ' highlighter' : ''}"><i style="background:var(--${hl ? 'hl' : 'ink'}-${id})"></i></button>`;
  }).join('');
}
// Width buttons with real stroke samples in the current colour (class hole `${v}.sampleCls`).
function widthBtns(v, o = {}) {
  const w = o.w || 64; return WIDTHS.map((x, i) => `<button class="wbtn {{ ${v}.w${i} }}" onClick="{{ ${v}.width${i} }}" aria-label="Width ${MM[x]}" style="width:${w}px;height:40px"><svg width="${w - 20}" height="24" viewBox="0 0 ${w - 20} 24" aria-hidden="true"><path d="${K.stroke(K.catmull([[4, 16], [(w - 20) * 0.3, 8], [(w - 20) * 0.6, 16], [w - 24, 8]], 8), { w: x * 1.1, nib: -0.6, nibMin: 0.5, seed: 90 + i, raw: true })}" class="{{ ${v}.sampleCls }}"/></svg></button>`).join('');
}

// ---------- vals for the tray (JS source for the class; call this.trayVals(surface)) ----------
const TRAY_LOGIC = `
  penColors() { return this.state.penCol || { fountain: 'a', ballpoint: 'b', pencil: 'g', brush: 'r', marker: 'n', calligraphy: 'k', watercolor: 't', softpaint: 'u', highlighter: 'y', tape: 's' }; }
  penWidths() { return this.state.penW || { fountain: 1.92, ballpoint: 1.4, pencil: 1.4, brush: 3.8, marker: 3.8, calligraphy: 3.8, watercolor: 5.6, softpaint: 5.6, highlighter: 3.8, tape: 3.8 }; }
  colorVar(id, hl) { if (!id) return 'var(--ink-a)'; if (id.charAt(0) === '#') return id; return hl ? 'var(--hl-' + id + ')' : 'var(--ink-' + id + ')'; }
  selectTool(t) {
    const k = this._ink(); const st = this.state;
    if (t === 'ruler') { this.setState({ ruler: !st.ruler, trayOpen: !st.ruler ? 'ruler' : false }); return; }
    if (k.tool === t && !st.trayOpen) { this.setState({ trayOpen: t, colorPop: false, moreTools: false, tip: false, sheetFrom: null }); return; }
    if (k.tool === t && st.trayOpen) { if (this.penCardClose) this.penCardClose(); else this.setState({ trayOpen: false, colorPop: false }); return; }
    const col = this.penColors()[t]; const w = this.penWidths()[t];
    // any tray action closes the first-time coach mark (one transient message at a time)
    this.setState({ tip: false, trayOpen: st.trayOpen ? t : false, colorPop: false, moreTools: false, slot: ['brush', 'marker', 'calligraphy', 'watercolor', 'softpaint', 'tape', 'text'].indexOf(t) >= 0 ? t : st.slot });
    this.inkPick(t, col, w);
  }
  pickColor(id) {
    const k = this._ink(); const t = k.tool;
    const m = Object.assign({}, this.penColors()); if (t !== 'eraser' && t !== 'lasso') m[t] = id;
    const rec = [id].concat((this.state.recent || []).filter((x) => x !== id)).slice(0, 8);
    this.setState({ penCol: m, recent: rec, tip: false }); this.inkColor(id);
  }
  pickWidth(w) { const k = this._ink(); const m = Object.assign({}, this.penWidths()); m[k.tool] = w; this.setState({ penW: m }); this.inkWidth(w); }
  trayVals(surface) {
    const k = this._ink(); const st = this.state; const o = {}; const t = k.tool;
    const PEN = ${JSON.stringify(Object.fromEntries(Object.entries(PENS).map(([a, b]) => [a, b.name])))};
    const MM = ${JSON.stringify(MM)};
    const names = ${JSON.stringify(Object.fromEntries(INKS.concat(HLS).map((x) => [x.id, x.name])))};
    const isHl = t === 'highlighter';
    const cur = isHl ? k.hl : k.color;
    ${JSON.stringify(Object.keys(PENS))}.forEach((x) => { o['t_' + x] = (x === 'ruler' ? !!st.ruler : t === x) ? 'on' : ''; o['set_' + x] = (e) => { if (this.penAnchor) this.penAnchor(e); this.selectTool(x); }; });
    ${JSON.stringify(INKS.concat(HLS).map((x) => x.id))}.forEach((c) => { o['c_' + c] = cur === c ? 'on' : ''; o['pick_' + c] = () => this.pickColor(c); });
    ${JSON.stringify(WIDTHS)}.forEach((w, i) => { o['w' + i] = Math.abs(k.width - w) < 0.01 ? 'on' : ''; o['width' + i] = () => this.pickWidth(w); });
    const pc = this.penColors(); let vars = '';
    Object.keys(pc).forEach((x) => { vars += '--c-' + x + ':' + this.colorVar(pc[x], x === 'highlighter') + ';'; });
    vars += '--c-cur:' + this.colorVar(cur, isHl) + ';';
    o.vars = vars;
    o.sampleCls = cur && cur.charAt(0) !== '#' ? (isHl ? 'hl-' + cur : 'ik-' + cur) : '';
    o.toolName = PEN[t] || 'Pen';
    const other = { eraser: st.eraserMode === 'precise' ? 'Precise' : 'Whole stroke', lasso: 'Select, move, convert', shape: 'Hold at the end of a line', text: 'Type on the page', ruler: 'Lines snap to the edge', tape: 'Tap to reveal' };
    o.desc = other[t] ? other[t] : (isHl ? 'Paints under the ink' : (Math.round(k.width * 2.6) / 10).toFixed(1) + ' mm') + ' · ' + (names[cur] || 'Custom colour');
    o.isPen = ['fountain', 'ballpoint', 'pencil', 'brush', 'marker', 'calligraphy', 'watercolor', 'softpaint'].indexOf(t) >= 0;
    o.isHl = isHl; o.isEraser = t === 'eraser'; o.isLasso = t === 'lasso'; o.isShape = t === 'shape'; o.isTape = t === 'tape'; o.isText = t === 'text';
    o.isCalli = t === 'calligraphy'; o.isWater = t === 'watercolor'; o.isPencil = t === 'pencil';
    o.open = st.trayOpen; const tO = st.trayOpen && st.trayOpen !== 'ruler'; o.openPen = tO && o.isPen; o.openHl = tO && isHl; o.openEraser = tO && o.isEraser;
    o.openLasso = tO && o.isLasso; o.openShape = tO && o.isShape; o.openTape = tO && o.isTape; o.openRuler = st.trayOpen === 'ruler';
    o.openText = st.trayOpen && o.isText;
    ['brush', 'marker', 'calligraphy', 'watercolor', 'softpaint', 'tape', 'text'].forEach((x) => { o['slot_' + x] = st.slot === x; });
    o.slotAny = !!st.slot;
    o.recent = (st.recent || []).map((c) => ({ style: '--sw:' + this.colorVar(c) + ';', fill: 'background:' + this.colorVar(c), pick: () => this.pickColor(c), label: names[c] || c }));
    o.hasRecent = o.recent.length > 0;
    return o;
  }`;

// ---------- the pen tray (iPad, floating, bottom centre) ----------
// Holes used: tb.* (trayVals), trayStyle, panelH style, toggles for eraser/lasso/shape options, openPenBox, openColor, openMore.
const IPAD_TOOLS = ['fountain', 'ballpoint', 'pencil', 'highlighter', 'eraser', 'lasso', 'ruler'];
const SLOT_TOOLS = ['brush', 'marker', 'calligraphy', 'watercolor', 'softpaint', 'tape'];
function barrelBtn(kind, v = 'tb', o = {}) {
  const w = o.w || 50, h = o.h || 88;
  return `<button class="tray-tool ink-barrel {{ ${v}.t_${kind} }}" onClick="{{ ${v}.set_${kind} }}" aria-label="${PENS[kind].name}" style="width:${w}px;height:${h}px">${barrel(kind, o.aw || 36, o.ah || 84)}<span class="tt-dot"></span></button>`;
}
function trayPanels(v = 'tb', o = {}) {
  const narrow = o.narrow; const pad = narrow ? '0' : '0 22px';
  const head = (extra = '') => `<div style="display:flex;align-items:center;justify-content:space-between;height:28px"><span><span style="font:600 15px Inter;letter-spacing:-.2px">{{ ${v}.toolName }}</span><span class="sec" style="font:500 13px Inter;margin-left:8px">{{ ${v}.desc }}</span></span>${extra}</div>`;
  const boxLink = `<button class="btn btn-plain btn-s" onClick="{{ openPenBox }}" style="height:36px;padding:0 4px">Pen box${icon('chevRight', 14, { sw: 2.4 })}</button>`;
  const wheel = `<button class="swatch swatch-wheel" onClick="{{ openColor }}" aria-label="More colours"><i></i></button>`;
  const penInks = ['a', 'k', 'g', 'b', 't', 'n', 'u', 'r', 's'];
  const colRow = (ids, hl) => `<div style="display:flex;align-items:center;justify-content:space-between;margin-top:12px">${swatches(v, ids, { hl })}${wheel}</div>`;
  const wRow = `<div style="display:flex;justify-content:space-between;margin-top:12px">${widthBtns(v, { w: narrow ? 62 : 92 })}</div>`;
  const extraSeg = (label, opts) => `<div style="display:flex;align-items:center;justify-content:space-between;margin-top:12px;gap:12px"><span class="sec" style="font:600 13px Inter">${label}</span>${S.segmented(opts.map(([l, on, cls]) => ({ label: l, onClick: on, on: cls })), { small: true, style: 'width:260px' })}</div>`;
  const toggle = (label, hole, on) => `<label class="ink-tg" for="tg-${hole}"><span>${label}</span><input id="tg-${hole}" type="checkbox" class="switch" checked="{{ ${hole} }}" onChange="{{ ${on} }}"></label>`;
  const chips = (list) => `<div style="display:flex;flex-wrap:wrap;gap:8px;margin-top:10px">${list.map(([l, cls, on]) => `<button class="chip chip-s {{ ${cls} }}" onClick="{{ ${on} }}">${l}</button>`).join('')}</div>`;
  const pen = `${head(boxLink)}${colRow(penInks)}${wRow}
${ifv(v + '.isCalli', extraSeg('Contrast', [['Soft', 'calSoft', 'calSoftOn'], ['Medium', 'calMed', 'calMedOn'], ['Sharp', 'calSharp', 'calSharpOn']]))}
${ifv(v + '.isWater', extraSeg('Wetness', [['Dry', 'wetDry', 'wetDryOn'], ['Medium', 'wetMed', 'wetMedOn'], ['Wet', 'wetWet', 'wetWetOn']]))}
${ifv(v + '.isPencil', `<div style="margin-top:10px">${toggle('Paper grain', 'grainOn', 'flipGrain')}</div>`)}`;
  const hl = `${head(boxLink)}${colRow(['y', 'gr', 'p', 'bl'].concat([]), true).replace(wheel, '<span style="flex:1"></span>' + wheel)}${wRow}<div class="sec" style="font:500 12.5px/17px Inter;margin-top:10px">Hold a finger on the page while you paint to fill an area within its lines (closes gaps up to 2 mm).</div>`;
  const eraser = `${head()}${extraSeg('Erase', [['Precise', 'erPrecise', 'erPreciseOn'], ['Whole stroke', 'erWhole', 'erWholeOn']])}
<div class="sec" style="font:600 13px Inter;margin-top:12px">What the eraser takes</div>${chips([['Ink', 'ekInk', 'flipEkInk'], ['Highlights', 'ekHl', 'flipEkHl'], ['Shapes', 'ekShapes', 'flipEkShapes'], ['Tape', 'ekTape', 'flipEkTape']])}
<div style="margin-top:12px">${toggle('Only this colour', 'onlyColor', 'flipOnlyColor')}</div><div style="display:flex;gap:8px;margin-top:10px;align-items:center;flex-wrap:wrap"><button class="btn btn-gray btn-s" onClick="{{ eraseHl }}">Erase all highlights · {{ hlCount }}</button><span style="flex:1"></span><button class="btn btn-danger btn-s" onClick="{{ askClear }}">Clear page</button></div>`;
  const lasso = `${head()}${extraSeg('Shape', [['Freeform', 'lsFree', 'lsFreeOn'], ['Rectangle', 'lsRect', 'lsRectOn']])}
<div class="sec" style="font:600 13px Inter;margin-top:12px">What it picks up</div>${chips([['Ink', 'lkInk', 'flipLkInk'], ['Highlights', 'lkHl', 'flipLkHl'], ['Shapes', 'lkShapes', 'flipLkShapes'], ['Tape', 'lkTape', 'flipLkTape'], ['Images', 'lkOn', 'noop'], ['Text', 'lkOn', 'noop'], ['Stickers', 'lkOn', 'noop']])}
${extraSeg('Selection rule', [['Mostly inside', 'lsMost', 'lsMostOn'], ['Fully inside', 'lsFull', 'lsFullOn']])}
<div style="margin-top:10px">${toggle('Circle with the pen to select', 'circleLassoOn', 'flipCircleLasso')}</div>`;
  const shapeGlyphs = SHAPES.map(([id, label, d], i) => `<button class="ink-shape {{ shp.s${i} }}" onClick="{{ shp.p${i} }}" aria-label="${label}"><svg width="26" height="26" viewBox="0 0 26 26" aria-hidden="true"><path d="${d}" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/></svg></button>`).join('');
  const shape = `${head()}<div class="ink-shapes" style="margin-top:8px">${shapeGlyphs}</div>
<div style="display:flex;gap:10px;margin-top:10px;align-items:center">${S.segmented([{ label: 'No fill', onClick: 'fillOff', on: 'fillOffOn' }, { label: 'Fill', onClick: 'fillOn', on: 'fillOnOn' }], { small: true, style: 'width:150px' })}${S.segmented([{ label: 'Solid', onClick: 'lsSolid', on: 'lsSolidOn' }, { label: 'Dashed', onClick: 'lsDash', on: 'lsDashOn' }, { label: 'Dotted', onClick: 'lsDot', on: 'lsDotOn' }], { small: true, style: 'width:220px' })}<span class="sec" style="font:500 12.5px Inter">Hold to shape: {{ holdLabel }}</span></div>`;
  const tape = `${head(boxLink)}<div class="sec" style="font:600 13px Inter;margin-top:12px">Pattern</div>${chips([['Stripes', 'tpStripes', 'setTpStripes'], ['Dots', 'tpDots', 'setTpDots'], ['Grid', 'tpGrid', 'setTpGrid'], ['Checks', 'tpChecks', 'setTpChecks'], ['Washi', 'tpWashi', 'setTpWashi'], ['Plain', 'tpPlain', 'setTpPlain']])}<div class="sec" style="font:500 12.5px/17px Inter;margin-top:10px">Cover an answer with tape, then tap the strip to peel it and check yourself.</div>`;
  const ruler = `<div style="display:flex;align-items:center;justify-content:space-between;height:28px"><span style="font:600 15px Inter">Aids</span><span class="sec" style="font:500 13px Inter">Drag the ruler with two fingers · {{ rulerAngle }}</span></div>
<div style="display:flex;gap:8px;margin-top:12px">${[['Ruler', 'ruler', 'aidRuler', 'aidRulerOn'], ['Set square', 'setSquare', 'aidSet', 'aidSetOn'], ['Protractor', 'protractor', 'aidProt', 'aidProtOn'], ['Mirror', 'mirror', 'aidMirror', 'aidMirrorOn']].map(([l, ic, on, cls]) => `<button class="ink-aid {{ ${cls} }}" onClick="{{ ${on} }}">${icon(ic, 22)}<span>${l}</span></button>`).join('')}</div>
<div style="display:flex;gap:10px;margin-top:12px;align-items:center">${toggle('Snap strokes to the edge', 'snapOn', 'flipSnap')}<span style="flex:1"></span>${S.segmented([{ label: 'cm', onClick: 'unitCm', on: 'unitCmOn' }, { label: 'in', onClick: 'unitIn', on: 'unitInOn' }], { small: true, style: 'width:110px' })}<button class="btn btn-gray btn-s" onClick="{{ rotRuler }}">Rotate 15°</button></div>
${ifv('mirrorOn', `<div style="display:flex;align-items:center;gap:10px;margin-top:10px"><span class="sec" style="font:600 13px Inter">Mirror</span>${S.segmented([{ label: 'Left–right', onClick: 'mirLR', on: 'mirLROn' }, { label: 'Top–bottom', onClick: 'mirTB', on: 'mirTBOn' }, { label: 'Four ways', onClick: 'mirFour', on: 'mirFourOn' }], { small: true, style: 'width:330px' })}</div>`)}`;
  const text = `${head()}<div class="sec" style="font:500 13px/18px Inter;margin-top:10px">Tap the page to place a text box. Fonts: Inter, Source Serif, Handwriting.</div>`;
  return `<div style="padding:${pad}">
${o.skipPen ? '' : ifv(v + '.openPen', pen) + ifv(v + '.openHl', hl)}${ifv(v + '.openEraser', eraser)}${ifv(v + '.openLasso', lasso)}${ifv(v + '.openShape', shape)}${ifv(v + '.openTape', tape)}${ifv(v + '.openRuler', ruler)}${ifv(v + '.openText', text)}
</div>`;
}

// Shapes the core offers (basic, lines, marks), drawn as small glyphs.
const SHAPES = [
  ['line', 'Line', 'M4 21L22 5'], ['arrow', 'Arrow', 'M4 21L22 5M13 5h9v9'], ['darrow', 'Double arrow', 'M4 22L22 4M13 4h9v9M4 13v9h9'],
  ['carrow', 'Curved arrow', 'M4 20C6 8 16 6 21 9M16 5l5 4-4 5'], ['rect', 'Rectangle', 'M4 7h18v12H4z'], ['rrect', 'Rounded rectangle', 'M8 6h10a4 4 0 0 1 4 4v6a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4v-6a4 4 0 0 1 4-4z'],
  ['circle', 'Circle', 'M13 4a9 9 0 1 0 0 18a9 9 0 1 0 0-18z'], ['ellipse', 'Ellipse', 'M13 7c5 0 9 2.7 9 6s-4 6-9 6-9-2.7-9-6 4-6 9-6z'], ['tri', 'Triangle', 'M13 4l9 17H4z'],
  ['rtri', 'Right triangle', 'M5 4v17h17z'], ['diamond', 'Diamond', 'M13 3l9 10-9 10-9-10z'], ['para', 'Parallelogram', 'M8 6h15l-5 14H3z'],
  ['trap', 'Trapezoid', 'M8 6h10l5 14H3z'], ['penta', 'Pentagon', 'M13 3l10 7-4 12H7L3 10z'], ['hexa', 'Hexagon', 'M8 4h10l5 9-5 9H8l-5-9z'],
  ['star', 'Star', 'M13 3l3 6.5 7 .8-5.2 4.8 1.5 7L13 18.6 6.7 22l1.5-7L3 10.3l7-.8z'], ['heart', 'Heart', 'M13 21S4 15 4 9.5A4.5 4.5 0 0 1 13 7a4.5 4.5 0 0 1 9 2.5C22 15 13 21 13 21z'],
  ['cloud', 'Cloud', 'M8 20h11a4 4 0 0 0 0-8 6 6 0 0 0-11.5-1.5A4.5 4.5 0 0 0 8 20z'], ['bubble', 'Speech bubble', 'M5 5h16v11H11l-5 4v-4H5z'], ['cyl', 'Cylinder', 'M5 7c0-2 16-2 16 0v12c0 2-16 2-16 0zM5 7c0 2 16 2 16 0'],
  ['cube', 'Cube', 'M5 9l8-4 8 4v9l-8 4-8-4zM5 9l8 4 8-4M13 13v9'], ['poly', 'Polyline', 'M3 20l6-9 5 5 4-10 5 6'], ['curve', 'Curve', 'M3 18C8 2 18 24 23 8'],
  ['arc', 'Arc', 'M4 19a10 10 0 0 1 18 0'], ['wave', 'Wave', 'M2 13c3-6 5-6 8 0s5 6 8 0 4-5 6-3'], ['axes', 'Axes', 'M5 3v18h18M2 6l3-3 3 3M20 18l3 3-3 3'],
  ['pie', 'Pie', 'M13 4a9 9 0 1 0 9 9h-9z'], ['brace', 'Braces', 'M10 3c-3 0-2 5-2 7s-2 3-3 3c1 0 3 1 3 3s-1 7 2 7M16 3c3 0 2 5 2 7s2 3 3 3c-1 0-3 1-3 3s1 7-2 7'], ['callout', 'Callout', 'M4 4h18v12H12l-3 5-1-5H4z'],
];

// ---------- tool options shared by every surface that uses trayPanels (Notebook, PDF) ----------
const TOOLOPT_LOGIC = `
  _optNote(m) { if (this.say) this.say(m); else if (this.toastShow) this.toastShow(m); }
  toolOptVals(surf) {
    const st = this.state; const chip = (key, def) => { const m = Object.assign({}, def, st[key] || {}); const o = {};
      Object.keys(def).forEach((x) => { const n = x.charAt(0).toUpperCase() + x.slice(1); o[n] = m[x] ? 'on' : ''; o['flip' + n] = () => { const c = Object.assign({}, def, this.state[key] || {}); c[x] = !c[x]; this.setState({ [key]: c }); }; }); return o; };
    const ek = chip('eraseKinds', { ink: true, hl: true, shapes: true, tape: true }), lk = chip('lassoKinds', { ink: true, hl: true, shapes: true, tape: true });
    const sp = {}; ${JSON.stringify(SHAPES.map((x) => x[0]))}.forEach((id, i) => { sp['s' + i] = (st.shapeKind || 'auto') === id ? 'on' : ''; sp['p' + i] = () => { this.setState({ shapeKind: id }); this._optNote('Draw the ' + id + ': it snaps when you lift'); }; });
    const tp = {}; ['Stripes', 'Dots', 'Grid', 'Checks', 'Washi', 'Plain'].forEach((x) => { tp['tp' + x] = (st.tape || 'Stripes') === x ? 'on' : ''; tp['setTp' + x] = () => this.setState({ tape: x }); });
    return Object.assign({
      erPrecise: this.on({ eraserMode: 'precise' }), erWhole: this.on({ eraserMode: 'whole' }), erPreciseOn: st.eraserMode === 'precise' ? 'on' : '', erWholeOn: st.eraserMode !== 'precise' ? 'on' : '',
      onlyColor: !!st.eraseOnlyColor, flipOnlyColor: () => this.setState({ eraseOnlyColor: !st.eraseOnlyColor }),
      hlCount: this.inkCountKind(surf, 'hl'), eraseHl: () => { const n = this.inkEraseKind(surf, 'hl'); this._optNote(n ? this._tf('Erased {0} highlights', n) : 'No highlights on this page'); },
      askClear: this.on({ alert: 'clear', trayOpen: false }),
      lsFree: this.on({ lassoRect: false }), lsRect: this.on({ lassoRect: true }), lsFreeOn: st.lassoRect ? '' : 'on', lsRectOn: st.lassoRect ? 'on' : '',
      lsMost: this.on({ lassoFull: false }), lsFull: this.on({ lassoFull: true }), lsMostOn: st.lassoFull ? '' : 'on', lsFullOn: st.lassoFull ? 'on' : '', lkOn: 'on',
      circleLassoOn: !!st.circleLasso, flipCircleLasso: () => this.setState({ circleLasso: !st.circleLasso }),
      fillOff: this.on({ shapeFill: false }), fillOn: this.on({ shapeFill: true }), fillOffOn: st.shapeFill ? '' : 'on', fillOnOn: st.shapeFill ? 'on' : '',
      lsSolid: this.on({ lineStyle: 'solid' }), lsDash: this.on({ lineStyle: 'dash' }), lsDot: this.on({ lineStyle: 'dot' }), lsSolidOn: (st.lineStyle || 'solid') === 'solid' ? 'on' : '', lsDashOn: st.lineStyle === 'dash' ? 'on' : '', lsDotOn: st.lineStyle === 'dot' ? 'on' : '',
      holdLabel: { off: 'Off', short: 'Short (0.5 s)', long: 'Long (1 s)' }[st.hold || 'short'],
      rulerAngle: ((st.rulerA || 0) + 360) % 360 + '°', aidRuler: this.on({ aid: 'ruler', ruler: true }), aidSet: this.on({ aid: 'set', ruler: true }), aidProt: this.on({ aid: 'prot', ruler: true }), aidMirror: () => this.setState({ mirror: st.mirror ? false : 'lr' }),
      aidRulerOn: st.ruler && (st.aid || 'ruler') === 'ruler' ? 'on' : '', aidSetOn: st.ruler && st.aid === 'set' ? 'on' : '', aidProtOn: st.ruler && st.aid === 'prot' ? 'on' : '', aidMirrorOn: st.mirror ? 'on' : '',
      snapOn: st.rulerSnap !== false, flipSnap: () => this.setState({ rulerSnap: st.rulerSnap === false }), unitCm: this.on({ unit: 'cm' }), unitIn: this.on({ unit: 'in' }), unitCmOn: st.unit !== 'in' ? 'on' : '', unitInOn: st.unit === 'in' ? 'on' : '',
      rotRuler: () => this.setState({ rulerA: ((st.rulerA || 0) + 15) % 360 }),
      mirrorOn: !!st.mirror, mirLR: this.on({ mirror: 'lr' }), mirTB: this.on({ mirror: 'tb' }), mirFour: this.on({ mirror: 'four' }), mirLROn: st.mirror === 'lr' ? 'on' : '', mirTBOn: st.mirror === 'tb' ? 'on' : '', mirFourOn: st.mirror === 'four' ? 'on' : '',
      mirV: st.mirror === 'lr' || st.mirror === 'four', mirH: st.mirror === 'tb' || st.mirror === 'four',
      ekInk: ek.Ink, flipEkInk: ek.flipInk, ekHl: ek.Hl, flipEkHl: ek.flipHl, ekShapes: ek.Shapes, flipEkShapes: ek.flipShapes, ekTape: ek.Tape, flipEkTape: ek.flipTape,
      lkInk: lk.Ink, flipLkInk: lk.flipInk, lkHl: lk.Hl, flipLkHl: lk.flipHl, lkShapes: lk.Shapes, flipLkShapes: lk.flipShapes, lkTape: lk.Tape, flipLkTape: lk.flipTape,
      shp: sp }, tp);
  }`;

// ---------- colour picker (popover body). Holes: cp.* from COLOR_LOGIC ----------
const COLOR_LOGIC = `
  colorVals() {
    const st = this.state; const tab = st.cpTab || 'palette'; const h = st.cpH ?? 220, s = st.cpS ?? 70, l = st.cpL ?? 38;
    const hex = this.hslHex(h, s, l);
    return { tabPal: tab === 'palette' ? 'on' : '', tabSpec: tab === 'spectrum' ? 'on' : '', isPal: tab === 'palette', isSpec: tab === 'spectrum',
      toPal: this.on({ cpTab: 'palette' }), toSpec: this.on({ cpTab: 'spectrum' }),
      h, s, l, hPct: (h / 360 * 100) + '%', sPct: s + '%', lPct: l + '%', hex, hexSw: 'background:' + hex,
      hueBg: 'background:linear-gradient(90deg,#f00,#ff0,#0f0,#0ff,#00f,#f0f,#f00)', satBg: 'background:linear-gradient(90deg,' + this.hslHex(h, 0, l) + ',' + this.hslHex(h, 100, l) + ')', litBg: 'background:linear-gradient(90deg,#000,' + this.hslHex(h, s, 50) + ',#fff)',
      onH: (e) => this.setState({ cpH: +e.target.value }), onS: (e) => this.setState({ cpS: +e.target.value }), onL: (e) => this.setState({ cpL: +e.target.value }),
      useCustom: () => { this.pickColor(hex); this.setState({ colorPop: false }); },
      eyedrop: () => this.setState({ colorPop: false, toast: 'Tap anywhere on the page to pick up its colour' }) };
  }
  hslHex(h, s, l) { s /= 100; l /= 100; const k = (n) => (n + h / 30) % 12; const a = s * Math.min(l, 1 - l); const f = (n) => Math.round(255 * (l - a * Math.max(-1, Math.min(k(n) - 3, Math.min(9 - k(n), 1))))).toString(16).padStart(2, '0'); return '#' + f(0) + f(8) + f(4); }`;
function colorPicker(o = {}) {
  const pal = `<div style="display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:10px;justify-items:center;margin-top:14px">${swatches('tb', INKS.map((x) => x.id))}</div>`;
  const slider = (label, hole, bg, on, max) => `<div style="margin-top:12px"><div style="display:flex;justify-content:space-between;font:600 12.5px Inter" class="sec"><span>${label}</span><span class="num">{{ cp.${hole} }}</span></div><input type="range" class="ink-cslider" min="0" max="${max}" value="{{ cp.${hole} }}" onInput="{{ cp.${on} }}" aria-label="${label}" style="{{ cp.${bg} }}"></div>`;
  const spec = `<div style="display:flex;align-items:center;gap:14px;margin-top:14px"><span style="width:52px;height:52px;border-radius:50%;box-shadow:inset 0 0 0 .5px rgba(0,0,0,.2);{{ cp.hexSw }}"></span><div><div style="font:600 15px Inter" class="num">{{ cp.hex }}</div><div class="sec" style="font:500 12.5px Inter">Custom colour</div></div><span style="flex:1"></span><button class="btn btn-filled btn-s" onClick="{{ cp.useCustom }}">Use</button></div>
${slider('Hue', 'h', 'hueBg', 'onH', 360)}${slider('Saturation', 's', 'satBg', 'onS', 100)}${slider('Lightness', 'l', 'litBg', 'onL', 100)}`;
  const recent = `<div class="sec" style="font:600 12.5px Inter;margin-top:16px">Recent</div><div style="display:flex;gap:8px;margin-top:8px;min-height:36px;align-items:center">${ifv('tb.hasRecent', `<sc-for list="{{ tb.recent }}" as="r" hint-placeholder-count="0"><button class="swatch" style="{{ r.style }}" onClick="{{ r.pick }}" aria-label="{{ r.label }}"><i style="{{ r.fill }}"></i></button></sc-for>`)}<sc-if value="{{ noRecent }}" hint-placeholder-val="{{ true }}"><span class="sec" style="font:500 13px Inter">Colours you pick show up here.</span></sc-if></div>`;
  return S.popover({ width: o.width || 340, style: o.style, origin: o.origin || 'bottom center', body: `<div style="padding:16px 18px 18px">
<div style="display:flex;align-items:center;gap:10px">${S.segmented([{ label: 'Palette', onClick: 'cp.toPal', on: 'cp.tabPal' }, { label: 'Spectrum', onClick: 'cp.toSpec', on: 'cp.tabSpec' }], { small: true, style: 'flex:1' })}<button class="gbtn" onClick="{{ cp.eyedrop }}" aria-label="Pick a colour from the page" style="background:var(--fill)">${icon('eyedropper', 20)}</button></div>
${ifv('cp.isPal', pal, true)}${ifv('cp.isSpec', spec)}${recent}</div>` });
}

// Extra CSS for the Ink role (prefixed ink-).
const INK_CSS = `
.ink-barrel{padding-top:16px;border-radius:14px}
.ink-barrel.on{padding-top:0}
.ink-barrel:active svg{transform:translateY(-3px)}
.ink-tg{display:inline-flex;align-items:center;gap:10px;font:500 13.5px Inter;color:var(--label);cursor:pointer}
.ink-tg .switch{transform:scale(.82);transform-origin:right center}
.ink-shapes{display:grid;grid-template-columns:repeat(15,minmax(0,1fr));gap:2px}
.ink-shape{height:36px;border-radius:10px;display:flex;align-items:center;justify-content:center;color:var(--label)}
.ink-shape.on{background:var(--tint-soft);color:var(--tint-text)}
.ink-aid{flex:1;height:64px;border-radius:16px;background:var(--fill);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;font:600 12px Inter;color:var(--label)}
.ink-aid.on{background:var(--tint-soft);color:var(--tint-text);box-shadow:inset 0 0 0 1.5px var(--tint)}
.ink-cslider{-webkit-appearance:none;appearance:none;width:100%;height:24px;border-radius:12px;margin-top:6px;box-shadow:inset 0 0 0 .5px rgba(0,0,0,.15)}
.ink-cslider::-webkit-slider-thumb{-webkit-appearance:none;width:24px;height:24px;border-radius:50%;background:#fff;box-shadow:0 0 0 .5px rgba(0,0,0,.1),0 2px 6px rgba(0,0,0,.3)}
.ink-hide{display:none!important}
.ink-veil{position:absolute;left:0;right:0;bottom:0;pointer-events:none;transition:top 600ms cubic-bezier(.2,.8,.2,1),opacity 300ms}
.ink-nowline{position:absolute;left:0;width:6px;border-radius:0 3px 3px 0;background:var(--tint);transition:top 600ms cubic-bezier(.2,.8,.2,1)}
.ink-hit{position:absolute;border-radius:6px;background:rgba(255,204,0,.34);box-shadow:0 0 0 1.5px rgba(214,160,0,.7);pointer-events:none}
.ink-hit.cur{background:rgba(255,170,0,.48);box-shadow:0 0 0 2.5px #E08A00;animation:lm-pop-in 260ms cubic-bezier(.2,.8,.2,1) both}
[data-theme=dark] .ink-hit{background:rgba(255,204,0,.22)}
.ink-panel{position:absolute;background:var(--bg2);box-shadow:var(--sh-card);overflow:hidden;display:flex;flex-direction:column;animation:ink-slide-in 420ms cubic-bezier(.2,.8,.2,1) both}
@keyframes ink-slide-in{from{transform:translateX(-24px);opacity:0}to{transform:none;opacity:1}}
@keyframes ink-slide-in-r{from{transform:translateX(24px);opacity:0}to{transform:none;opacity:1}}
.ink-panel.right{animation-name:ink-slide-in-r}
.ink-thumb{position:relative;display:flex;flex-direction:column;align-items:center;gap:6px;font:600 12px Inter;color:var(--label2)}
.ink-thumb>.pg{position:relative;width:100%;border-radius:8px;overflow:hidden;box-shadow:var(--sh-tile);background:var(--page)}
.ink-thumb.on>.pg{box-shadow:0 0 0 3px var(--tint),var(--sh-tile)}
.ink-thumb.on{color:var(--tint-text)}
.ink-ribbon{position:absolute;right:8px;top:0;width:12px;height:18px;background:var(--record);clip-path:polygon(0 0,100% 0,100% 100%,50% 75%,0 100%)}
.ink-rec{display:flex;align-items:center;gap:6px;height:52px;padding:0 6px 0 16px}
.ink-dot{width:10px;height:10px;border-radius:50%;background:var(--record)}
.ink-bars{display:flex;align-items:center;gap:2px;height:24px}
.ink-bars i{width:3px;border-radius:2px;transition:height 110ms linear}
.ink-bars.paused i{opacity:.4!important;background:var(--label)!important}
[data-motion=reduced] .ink-bars i{transition:none}
.ink-scrub{position:relative;height:4px;border-radius:2px;background:var(--fill3)}
.ink-scrub>b{position:absolute;left:0;top:0;bottom:0;border-radius:2px;background:var(--tint)}
.ink-scrub>i{position:absolute;top:-5px;width:14px;height:14px;margin-left:-7px;border-radius:50%;background:#fff;box-shadow:0 1px 4px rgba(0,0,0,.3)}
.ink-mark{position:absolute;top:-3px;width:2px;height:10px;background:var(--record);border-radius:1px}
.ink-stk{width:56px;height:56px;border-radius:50%;display:inline-flex;align-items:center;justify-content:center;box-shadow:0 0 0 3px #fff,0 4px 10px rgba(0,0,0,.18)}
.ink-stgrid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px}.ink-stgrid button{height:84px;border-radius:14px;background:var(--card);box-shadow:0 0 0 .5px var(--sep-strong);display:flex;align-items:center;justify-content:center}
.ink-tblbar{display:flex;gap:4px;padding:6px;background:var(--fill)}.ink-tblbar button{height:32px;padding:0 10px;border-radius:8px;background:var(--card);font:600 12px Inter;color:var(--label);display:inline-flex;align-items:center;gap:4px}
.ink-ug{position:absolute;left:8px;bottom:-34px;height:28px;padding:0 10px;border-radius:14px;background:var(--card);box-shadow:var(--sh-pop);font:600 12px Inter;color:var(--label)}
.ink-cbx{display:flex;align-items:center;gap:10px;padding:4px 8px}.ink-cbx .hand{font-size:24px;color:var(--ink-a)}.ink-cb{width:26px;height:26px;accent-color:var(--tint)}
.ink-cbx input:checked+.hand{text-decoration:line-through;opacity:.55}
.ink-lcard{width:330px;padding:12px 14px;border-radius:14px;background:var(--card);box-shadow:0 0 0 1px var(--sep-strong),0 6px 16px rgba(0,0,0,.06)}
.ink-lcard b{display:block;font:600 14.5px Inter;color:var(--label)}.ink-lcard span span{display:block;font:500 12.5px/17px Inter;color:var(--label2);margin-top:2px}.ink-lcard i{display:block;font:500 11.5px Inter;font-style:normal;color:var(--tint-text);margin-top:4px}
.ink-lfav{width:44px;height:44px;border-radius:12px;background:var(--tint-soft);color:var(--tint-text);display:inline-flex;align-items:center;justify-content:center;flex-shrink:0}
.ink-vid{width:300px;border-radius:14px;overflow:hidden;background:#14161B;box-shadow:0 8px 22px rgba(0,0,0,.25);color:#fff}
.ink-vscr{position:relative;height:150px;background:linear-gradient(135deg,#2A3140,#4B5568)}.ink-vplay{position:absolute;left:50%;top:50%;width:52px;height:52px;margin:-26px 0 0 -26px;border-radius:50%;background:rgba(0,0,0,.45);display:flex;align-items:center;justify-content:center}
.ink-vcap{position:absolute;left:10px;bottom:8px;font:600 12px Inter;opacity:.85}
.ink-vbar{display:flex;align-items:center;gap:8px;padding:8px 10px;font:600 11.5px Inter}.ink-vbar i{position:relative;flex:1;height:4px;border-radius:2px;background:rgba(255,255,255,.2)}.ink-vbar b{display:block;height:100%;background:#fff;border-radius:2px;transition:width 300ms}.ink-vbar em{position:absolute;top:-3px;width:10px;height:10px;margin-left:-5px;border-radius:50%;background:var(--ink-r)}
.ink-vlinks{display:flex;align-items:center;gap:6px;padding:0 10px 10px;font:500 12px Inter;opacity:.9}.ink-vlinks button{height:28px;padding:0 10px;border-radius:14px;background:rgba(255,255,255,.14);color:#fff;font:600 12px Inter}
.ink-tip{position:absolute;border-radius:22px;background:var(--toast);color:var(--on-toast);box-shadow:var(--sh-pop);padding:14px 16px 12px;animation:lm-rise 420ms cubic-bezier(.2,.8,.2,1) both;z-index:60}
.ink-tip:after{content:'';position:absolute;left:50%;bottom:-7px;width:14px;height:14px;margin-left:-7px;background:inherit;transform:rotate(45deg);border-radius:2px}
.ink-tip .btn-plain{color:#8EB0FF}
.ink-obj{position:absolute;border-radius:6px}
.ink-obj.text{font:400 22px/1.35 'Source Serif 4',Georgia,serif;color:var(--label);padding:4px 8px;box-shadow:0 0 0 1px var(--tint-ring);background:color-mix(in srgb,var(--page) 85%,transparent)}
.ink-obj.text:focus{outline:none;box-shadow:0 0 0 2px var(--tint)}
.ink-ruler{position:absolute;height:76px;border-radius:10px;background:rgba(236,240,247,.72);backdrop-filter:blur(6px);box-shadow:0 0 0 .5px rgba(10,14,30,.25),0 10px 24px -10px rgba(10,14,30,.35);transform-origin:0 0;pointer-events:none;overflow:hidden}
[data-theme=dark] .ink-ruler{background:rgba(60,64,76,.72)}
.ink-ruler .tk{position:absolute;top:0;width:1px;background:var(--label2)}
.ink-ruler .nm{position:absolute;top:26px;font:600 10px Inter;color:var(--label2);transform:translateX(-50%)}
.ink-axis{position:absolute;pointer-events:none;border:0 dashed var(--tint);opacity:.7}
.ink-lock{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;background:color-mix(in srgb,var(--page) 70%,transparent);backdrop-filter:blur(10px);z-index:12}
.ink-replay{animation:ink-reveal 2600ms cubic-bezier(.4,0,.2,1) both}
@keyframes ink-reveal{from{clip-path:inset(0 0 100% 0)}to{clip-path:inset(0 0 0 0)}}
.paper-cornell{background-image:linear-gradient(90deg,transparent calc(var(--cue,240px) - 1px),var(--margin-rule,#F3C9C4) calc(var(--cue,240px) - 1px),var(--margin-rule,#F3C9C4) var(--cue,240px),transparent var(--cue,240px)),linear-gradient(0deg,transparent 150px,var(--rule) 150px,var(--rule) 152px,transparent 152px),repeating-linear-gradient(180deg,transparent 0,transparent calc(var(--gap,36px) - 1px),var(--rule) calc(var(--gap,36px) - 1px),var(--rule) var(--gap,36px));background-position:0 0,0 0,0 var(--top,0)}
.paper-music{background-image:repeating-linear-gradient(180deg,transparent 0,transparent 60px,var(--rule) 60px,var(--rule) 61px,transparent 61px,transparent 70px,var(--rule) 70px,var(--rule) 71px,transparent 71px,transparent 80px,var(--rule) 80px,var(--rule) 81px,transparent 81px,transparent 90px,var(--rule) 90px,var(--rule) 91px,transparent 91px,transparent 100px,var(--rule) 100px,var(--rule) 101px,transparent 101px,transparent 130px)}
[data-theme=light] .pc-cream,[data-theme=paper] .pc-cream{--page:#FBF7EE;--rule:#E6DCC6}
[data-theme=light] .pc-gray,[data-theme=paper] .pc-gray{--page:#F1F2F4;--rule:#DADDE3}
.pc-night{--page:#15171D;--rule:#262A34}
[data-theme=dark] .pc-white,[data-theme=dark] .pc-cream,[data-theme=dark] .pc-gray{--page:#15171D;--rule:#262A34}
.ink-cam{position:absolute;inset:0;background:radial-gradient(120% 90% at 50% 40%,#5B5145 0%,#3B342C 55%,#221E19 100%);overflow:hidden}
@keyframes ink-flash{0%{opacity:.95}100%{opacity:0}}
.ink-flash{position:absolute;inset:0;background:#fff;animation:ink-flash 420ms ease-out both;pointer-events:none;z-index:40}
@keyframes ink-quad{0%{opacity:0;transform:scale(1.06)}100%{opacity:1;transform:none}}
.ink-quad{animation:ink-quad 500ms cubic-bezier(.2,.8,.2,1) both;transform-origin:50% 50%}
@keyframes ink-scanline{0%{top:8%}100%{top:88%}}
.ink-scanline{position:absolute;left:6%;right:6%;height:2px;background:linear-gradient(90deg,transparent,#7DA3FF,transparent);animation:ink-scanline 1400ms ease-in-out infinite alternate}
@keyframes ink-ans{0%{opacity:0;transform:translateY(6px);filter:blur(2px)}60%{opacity:1;filter:none}100%{opacity:1;transform:none}}
.ink-ans{animation:ink-ans 520ms cubic-bezier(.2,.8,.2,1) both}
@keyframes ink-laser{0%{opacity:1}100%{opacity:0}}
[data-motion=reduced] .ink-panel,[data-motion=reduced] .ink-tip,[data-motion=reduced] .ink-quad,[data-motion=reduced] .ink-ans,[data-motion=reduced] .ink-replay{animation:lm-fade-in 160ms both!important}
@media (prefers-reduced-motion:reduce){.ink-panel,.ink-tip,.ink-quad,.ink-ans,.ink-replay{animation:lm-fade-in 160ms both!important}.ink-scanline{animation:none}}
`;

module.exports = { path, page, S, K, T, Th, C, icon, OUT, PNG, INK_PLUS, TRAY_LOGIC, COLOR_LOGIC, TOOLOPT_LOGIC, INK_CSS, PENS, INKS, HLS, WIDTHS, MM, SHAPES, IPAD_TOOLS, SLOT_TOOLS,
  barrel, barrelBtn, trayPanels, colorPicker, swatches, widthBtns, ifv, btn, ai, group, segRow, sliderRow };
