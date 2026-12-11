  // ---- Whiteboard: infinite canvas (pan, zoom, minimap), sticky notes, shapes, text, frames, images, connectors, ink ----
  // __PAD__, __VW__, __VH__ are replaced by the generator (device flag and viewport size).
  componentDidMount() { this.inkLoad(__SEED__); }
  componentWillUnmount() { this.stop(); if (this._toastT) clearTimeout(this._toastT); }
  say(msg) { if (this._toastT) clearTimeout(this._toastT); this.setState({ toast: msg }); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  inkNote(m) { this.say(m); }
  inkTouched() { const st = this.state; if (st.trayOpen || st.menu || st.pop || st.sel) this.setState({ trayOpen: false, menu: null, pop: null, sel: null, editing: null }); }
  inkDrawn() { this.setState({ ops: (this.state.ops || []).concat(['ink']) }); }
  board() { const st = this.state; return { objs: st.objs || __OBJS__, cons: st.cons || __CONS__ }; }
  view() { const st = this.state; return { z: st.z ?? __Z0__, ox: st.ox ?? __OX0__, oy: st.oy ?? __OY0__ }; }
  saveBoard(patch, extra) {
    const b = this.board(); const st = this.state;
    this.setState(Object.assign({ objs: b.objs, cons: b.cons, ohist: (st.ohist || []).concat([{ objs: b.objs, cons: b.cons }]).slice(-40), ops: (st.ops || []).concat(['obj']), oredo: [] }, patch, extra || {}));
  }
  wbUndo() {
    const st = this.state; const ops = (st.ops || []).slice(); const last = ops.pop();
    if (last === 'obj' && (st.ohist || []).length) { const h = st.ohist.slice(); const prev = h.pop(); const b = this.board(); this.setState({ objs: prev.objs, cons: prev.cons, ohist: h, oredo: (st.oredo || []).concat([{ objs: b.objs, cons: b.cons }]), ops, sel: null }); return; }
    this.setState({ ops }); this.inkUndo();
  }
  wbRedo() {
    const st = this.state; if ((st.oredo || []).length) { const r = st.oredo.slice(); const nx = r.pop(); const b = this.board(); this.setState({ objs: nx.objs, cons: nx.cons, oredo: r, ohist: (st.ohist || []).concat([{ objs: b.objs, cons: b.cons }]), ops: (st.ops || []).concat(['obj']) }); return; }
    this.inkRedo();
  }
  // world point from a pointer event on the viewport
  wpt(e) { const r = e.currentTarget.getBoundingClientRect(); const s = (e.currentTarget.offsetWidth || r.width) / (r.width || 1); const v = this.view(); return [((e.clientX - r.left) * s - v.ox) / v.z, ((e.clientY - r.top) * s - v.oy) / v.z, (e.clientX - r.left) * s, (e.clientY - r.top) * s]; }
  bgDown(e) {
    const st = this.state; const mode = st.mode || 'select'; const p = this.wpt(e);
    if (st.menu || st.pop || st.trayOpen) { this.setState({ menu: null, pop: null, trayOpen: false }); }
    if (['sticky', 'shape', 'text', 'frame', 'image'].indexOf(mode) >= 0) { this.place(mode, p[0], p[1]); return; }
    try { e.currentTarget.setPointerCapture(e.pointerId); } catch (er) {}
    const v = this.view(); this._pan = { sx: p[2], sy: p[3], ox: v.ox, oy: v.oy, moved: false };
    if (st.sel || st.editing || st.connFrom) this.setState({ sel: null, editing: null, connFrom: null });
  }
  bgMove(e) {
    const g = this._pan; if (!g) return; const r = e.currentTarget.getBoundingClientRect(); const s = (e.currentTarget.offsetWidth || r.width) / (r.width || 1);
    const x = (e.clientX - r.left) * s, y = (e.clientY - r.top) * s; if (Math.abs(x - g.sx) + Math.abs(y - g.sy) > 3) g.moved = true;
    this.setState({ ox: Math.round(g.ox + x - g.sx), oy: Math.round(g.oy + y - g.sy) });
  }
  bgUp() { this._pan = null; }
  bgWheel(e) {
    const v = this.view();
    if (e.ctrlKey || e.metaKey) { const p = this.wpt(e); this.zoomAt(v.z * (e.deltaY < 0 ? 1.12 : 0.89), p[2], p[3]); return; }
    this.setState({ ox: Math.round(v.ox - e.deltaX), oy: Math.round(v.oy - e.deltaY) });
  }
  zoomAt(z, sx, sy) {
    const v = this.view(); z = Math.max(0.2, Math.min(4, z)); const wx = (sx - v.ox) / v.z, wy = (sy - v.oy) / v.z;
    this.setState({ z: Math.round(z * 1000) / 1000, ox: Math.round(sx - wx * z), oy: Math.round(sy - wy * z), menu: null });
  }
  fit() {
    const b = this.board(); if (!b.objs.length) { this.setState({ z: 1, ox: 0, oy: 0, menu: null }); return; }
    let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9; b.objs.forEach((o) => { x0 = Math.min(x0, o.x); y0 = Math.min(y0, o.y); x1 = Math.max(x1, o.x + o.w); y1 = Math.max(y1, o.y + o.h); });
    const top = __PAD__ ? 100 : 110, bot = __PAD__ ? 130 : 130; const aw = __VW__ - 60, ah = __VH__ - top - bot;
    const z = Math.min(aw / (x1 - x0), ah / (y1 - y0), 2);
    this.setState({ z: Math.round(z * 1000) / 1000, ox: Math.round((__VW__ - (x1 - x0) * z) / 2 - x0 * z), oy: Math.round(top + (ah - (y1 - y0) * z) / 2 - y0 * z), menu: null });
  }
  place(kind, x, y) {
    const b = this.board(); const st = this.state; const n = (st.oid || 100) + 1; const id = kind.charAt(0) + n;
    const sz = { sticky: [220, 170], shape: [200, 130], text: [260, 50], frame: [520, 360], image: [300, 200] }[kind];
    const o = { id, kind, x: Math.round(x - sz[0] / 2), y: Math.round(y - sz[1] / 2), w: sz[0], h: sz[1], color: st.stickyColor || 'yellow', shape: st.shapeKind || 'rect',
      text: kind === 'sticky' ? '' : kind === 'shape' ? '' : kind === 'text' ? 'Text' : kind === 'frame' ? 'Frame ' + (b.objs.filter((q) => q.kind === 'frame').length + 1) : 'Photo' };
    this.saveBoard({ objs: b.objs.concat([o]) }, { oid: n, sel: id, editing: kind === 'sticky' || kind === 'text' || kind === 'shape' ? id : null, mode: 'select' });
  }
  objGrab(e, id) {
    e.stopPropagation(); const st = this.state; const mode = st.mode || 'select';
    if (mode === 'connector') { this.connect(id); return; }
    if (['sticky', 'shape', 'text', 'frame', 'image'].indexOf(mode) >= 0) { const p = this.wpt2(e); this.place(mode, p[0], p[1]); return; }
    if (st.editing === id) return;
    try { e.currentTarget.setPointerCapture(e.pointerId); } catch (er) {}
    const o = this.board().objs.find((q) => q.id === id); const v = this.view();
    this._drag = { id, sx: e.clientX, sy: e.clientY, ox: o.x, oy: o.y, z: v.z, moved: false, before: this.board(), inside: o.kind === 'frame' ? this.board().objs.filter((q) => q.id !== id && q.x >= o.x && q.y >= o.y && q.x + q.w <= o.x + o.w && q.y + q.h <= o.y + o.h).map((q) => [q.id, q.x, q.y]) : [] };
    this.setState({ menu: null, pop: null, trayOpen: false });
  }
  wpt2(e) { const vp = e.currentTarget.closest('.wb-vp'); const r = vp.getBoundingClientRect(); const s = (vp.offsetWidth || r.width) / (r.width || 1); const v = this.view(); return [((e.clientX - r.left) * s - v.ox) / v.z, ((e.clientY - r.top) * s - v.oy) / v.z]; }
  objMove(e, id) {
    const d = this._drag; if (!d || d.id !== id) return; const k = (e.currentTarget.closest('.wb-vp').offsetWidth || 1) / (e.currentTarget.closest('.wb-vp').getBoundingClientRect().width || 1);
    const dx = (e.clientX - d.sx) * k / d.z, dy = (e.clientY - d.sy) * k / d.z; if (Math.abs(dx) + Math.abs(dy) > 2) d.moved = true; if (!d.moved) return;
    const snap = this.state.snap !== false ? 10 : 1; const nx = Math.round((d.ox + dx) / snap) * snap, ny = Math.round((d.oy + dy) / snap) * snap;
    const inside = {}; d.inside.forEach((q) => { inside[q[0]] = [q[1] + nx - d.ox, q[2] + ny - d.oy]; });
    this.setState({ objs: this.board().objs.map((q) => q.id === id ? Object.assign({}, q, { x: nx, y: ny }) : inside[q.id] ? Object.assign({}, q, { x: inside[q.id][0], y: inside[q.id][1] }) : q) });
  }
  objUp(e, id) {
    const d = this._drag; this._drag = null; if (!d || d.id !== id) return; const st = this.state;
    if (d.moved) { this.setState({ ohist: (st.ohist || []).concat([d.before]).slice(-40), ops: (st.ops || []).concat(['obj']), oredo: [], sel: id }); return; }
    const o = this.board().objs.find((q) => q.id === id);
    if (st.sel === id && (o.kind === 'sticky' || o.kind === 'text' || o.kind === 'shape' || o.kind === 'frame')) { this.setState({ editing: id }); return; }
    this.setState({ sel: id, editing: null, connFrom: null });
  }
  connect(id) {
    const st = this.state; if (!st.connFrom) { this.setState({ connFrom: id }); return; }
    if (st.connFrom === id) { this.setState({ connFrom: null }); return; }
    const b = this.board(); const n = (st.oid || 100) + 1;
    this.saveBoard({ cons: b.cons.concat([{ id: 'c' + n, a: st.connFrom, b: id, style: st.connStyle || 'curved', label: '' }]) }, { oid: n, connFrom: null, sel: 'c' + n });
  }
  editText(id, text) { this.setState({ objs: this.board().objs.map((q) => q.id === id ? Object.assign({}, q, { text }) : q) }); }
  setObj(patch) { const st = this.state; const b = this.board(); this.saveBoard({ objs: b.objs.map((q) => q.id === st.sel ? Object.assign({}, q, patch) : q) }); }
  setCon(patch) { const st = this.state; const b = this.board(); this.saveBoard({ cons: b.cons.map((q) => q.id === st.sel ? Object.assign({}, q, patch) : q) }); }
  delSel() {
    const st = this.state; const b = this.board(); const id = st.sel; if (!id) return;
    this.saveBoard({ objs: b.objs.filter((q) => q.id !== id), cons: b.cons.filter((c) => c.id !== id && c.a !== id && c.b !== id) }, { sel: null, editing: null });
    this.say('Deleted. Undo brings it back.');
  }
  dupSel() {
    const st = this.state; const b = this.board(); const o = b.objs.find((q) => q.id === st.sel); if (!o) return; const n = (st.oid || 100) + 1; const id = o.kind.charAt(0) + n;
    this.saveBoard({ objs: b.objs.concat([Object.assign({}, o, { id, x: o.x + 30, y: o.y + 30 })]) }, { oid: n, sel: id });
  }
  front(back) { const st = this.state; const b = this.board(); const o = b.objs.find((q) => q.id === st.sel); if (!o) return; const rest = b.objs.filter((q) => q.id !== st.sel); this.saveBoard({ objs: back ? [o].concat(rest) : rest.concat([o]) }, { menu: null }); }
  // edge point of rect o toward point (tx, ty)
  edge(o, tx, ty) {
    const cx = o.x + o.w / 2, cy = o.y + o.h / 2; const dx = tx - cx, dy = ty - cy; if (!dx && !dy) return [cx, cy];
    const sx = (o.w / 2 + 6) / Math.abs(dx || 1e-6), sy = (o.h / 2 + 6) / Math.abs(dy || 1e-6); const s = Math.min(sx, sy);
    return [cx + dx * s, cy + dy * s];
  }
  conPath(c, m) {
    const A = m[c.a], B = m[c.b]; if (!A || !B) return null;
    const ac = [A.x + A.w / 2, A.y + A.h / 2], bc = [B.x + B.w / 2, B.y + B.h / 2]; const horiz = Math.abs(bc[0] - ac[0]) >= Math.abs(bc[1] - ac[1]);
    let a, b, d, mid;
    if (c.style === 'elbow') {
      if (horiz) { a = [bc[0] > ac[0] ? A.x + A.w + 6 : A.x - 6, ac[1]]; b = [bc[0] > ac[0] ? B.x - 6 : B.x + B.w + 6, bc[1]]; const mx = (a[0] + b[0]) / 2; d = 'M' + a[0] + ' ' + a[1] + 'H' + mx + 'V' + b[1] + 'H' + b[0]; mid = [mx, (a[1] + b[1]) / 2]; }
      else { a = [ac[0], bc[1] > ac[1] ? A.y + A.h + 6 : A.y - 6]; b = [bc[0], bc[1] > ac[1] ? B.y - 6 : B.y + B.h + 6]; const my = (a[1] + b[1]) / 2; d = 'M' + a[0] + ' ' + a[1] + 'V' + my + 'H' + b[0] + 'V' + b[1]; mid = [(a[0] + b[0]) / 2, my]; }
    } else if (c.style === 'straight') { a = this.edge(A, bc[0], bc[1]); b = this.edge(B, ac[0], ac[1]); d = 'M' + a.map(Math.round).join(' ') + 'L' + b.map(Math.round).join(' '); mid = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]; }
    else {
      if (horiz) { a = [bc[0] > ac[0] ? A.x + A.w + 6 : A.x - 6, ac[1]]; b = [bc[0] > ac[0] ? B.x - 6 : B.x + B.w + 6, bc[1]]; const k = (b[0] - a[0]) * 0.45; d = 'M' + a[0] + ' ' + a[1] + 'C' + (a[0] + k) + ' ' + a[1] + ' ' + (b[0] - k) + ' ' + b[1] + ' ' + b[0] + ' ' + b[1]; }
      else { a = [ac[0], bc[1] > ac[1] ? A.y + A.h + 6 : A.y - 6]; b = [bc[0], bc[1] > ac[1] ? B.y - 6 : B.y + B.h + 6]; const k = (b[1] - a[1]) * 0.45; d = 'M' + a[0] + ' ' + a[1] + 'C' + a[0] + ' ' + (a[1] + k) + ' ' + b[0] + ' ' + (b[1] - k) + ' ' + b[0] + ' ' + b[1]; }
      mid = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
    }
    return { d, mid };
  }
  mermaid() {
    const b = this.board(); const q = (t) => (t || '').replace(/"/g, "'").replace(/\n/g, ' ');
    const lines = ['flowchart LR'];
    b.objs.filter((o) => o.kind !== 'frame' && o.kind !== 'image').forEach((o) => { const t = q(o.text) || o.id; lines.push('  ' + o.id + (o.kind === 'shape' && o.shape === 'diamond' ? '{"' + t + '"}' : o.kind === 'shape' && o.shape === 'ellipse' ? '(["' + t + '"])' : '["' + t + '"]')); });
    b.cons.forEach((c) => lines.push('  ' + c.a + (c.label ? ' -- ' + c.label + ' --> ' : ' --> ') + c.b));
    return lines;
  }
  vals() {
    const st = this.state; const b = this.board(); const v = this.view(); const mode = st.mode || 'select'; const sc = this.props.screen || 'Board';
    const empty = sc === 'Empty board'; const objs = empty ? [] : b.objs; const cons = empty ? [] : b.cons;
    const ink = this.inkVals('wb'); const tb = this.trayVals('wb'); const k = this._ink();
    if (empty) { ink.over = []; ink.under = []; }
    const m = {}; objs.forEach((o) => { m[o.id] = o; });
    const COL = { yellow: '#FFE58A', blue: '#BFE0FF', green: '#C9F0C2', pink: '#FFC9DD', orange: '#FFD3A8', purple: '#DCCBFF' };
    const selO = m[st.sel]; const selC = cons.find((c) => c.id === st.sel);
    const sx = (x) => Math.round(x * v.z + v.ox), sy = (y) => Math.round(y * v.z + v.oy);
    const modeBtn = (md) => ({ cls: mode === md ? 'on' : '', set: () => this.setState({ mode: mode === md && md !== 'select' ? 'select' : md, sel: null, editing: null, connFrom: null, trayOpen: false, pop: md === 'shape' && mode === 'shape' ? 'shape' : md === 'sticky' && mode === 'sticky' ? 'sticky' : md === 'connector' && mode === 'connector' ? 'conn' : null }) });
    const pen = (t) => ({ cls: mode === 'ink' && k.tool === t ? 'on' : '', set: () => { if (mode !== 'ink') { this.setState({ mode: 'ink', sel: null, editing: null, pop: null }); if (k.tool !== t) this.selectTool(t); } else this.selectTool(t); } });
    const pens = {}; ['fountain', 'marker', 'highlighter', 'eraser', 'lasso', 'brush', 'pencil'].forEach((t) => { const p = pen(t); pens['t_' + t] = p.cls; pens['set_' + t] = p.set; });
    const items = objs.map((o) => {
      const sel = st.sel === o.id; const editing = st.editing === o.id; const isSticky = o.kind === 'sticky', isShape = o.kind === 'shape', isText = o.kind === 'text', isFrame = o.kind === 'frame', isImage = o.kind === 'image';
      // Canvas objects and connector labels are the user's content: _noTr keeps them as written in every language
      return { _noTr: true, id: o.id, text: o.text, isSticky, isShape, isText, isFrame, isImage, editing, notEditing: !editing, isRect: isShape && o.shape === 'rect', isEllipse: isShape && o.shape === 'ellipse', isDiamond: isShape && o.shape === 'diamond',
        style: 'left:' + o.x + 'px;top:' + o.y + 'px;width:' + o.w + 'px;height:' + o.h + 'px' + (isSticky ? ';background:' + COL[o.color] : ''),
        cls: (sel ? 'sel ' : '') + (st.connFrom === o.id ? 'from ' : '') + (mode === 'connector' ? 'connectable ' : ''),
        diamond: 'M' + o.w / 2 + ' 3L' + (o.w - 3) + ' ' + o.h / 2 + 'L' + o.w / 2 + ' ' + (o.h - 3) + 'L3 ' + o.h / 2 + 'Z', vb: '0 0 ' + o.w + ' ' + o.h, rx: o.w / 2 - 2, ry: o.h / 2 - 2, cx: o.w / 2, cy: o.h / 2, w2: o.w - 4, h2: o.h - 4,
        grab: (e) => this.objGrab(e, o.id), move: (e) => this.objMove(e, o.id), up: (e) => this.objUp(e, o.id), edit: (e) => this.editText(o.id, e.target.value), stop: (e) => e.stopPropagation() };
    });
    const lines = cons.map((c) => { const p = this.conPath(c, m); if (!p) return null; return { _noTr: true, d: p.d, cls: st.sel === c.id ? 'sel' : '', label: c.label, hasLabel: !!c.label, lstyle: 'left:' + Math.round(p.mid[0]) + 'px;top:' + Math.round(p.mid[1]) + 'px', pick: (e) => { e.stopPropagation(); this.setState({ sel: c.id, editing: null }); } }; }).filter(Boolean);
    // minimap: world 0..2000 x 0..1300 at 0.09
    const MS = 0.09; const mm = objs.map((o) => ({ style: 'left:' + Math.round(o.x * MS) + 'px;top:' + Math.round(o.y * MS) + 'px;width:' + Math.max(3, Math.round(o.w * MS)) + 'px;height:' + Math.max(3, Math.round(o.h * MS)) + 'px;background:' + (o.kind === 'sticky' ? COL[o.color] : o.kind === 'frame' ? 'transparent' : 'var(--label3)') + (o.kind === 'frame' ? ';box-shadow:inset 0 0 0 1px var(--label3)' : '') }));
    const vpS = 'left:' + Math.round(-v.ox / v.z * MS) + 'px;top:' + Math.round(-v.oy / v.z * MS) + 'px;width:' + Math.round(__VW__ / v.z * MS) + 'px;height:' + Math.round(__VH__ / v.z * MS) + 'px';
    const bar = selO ? 'left:' + Math.max(__PAD__ ? 180 : 160, Math.min(__VW__ - (__PAD__ ? 180 : 160), sx(selO.x + selO.w / 2))) + 'px;top:' + Math.max(__PAD__ ? 96 : 110, sy(selO.y) - 62) + 'px' : selC ? (() => { const p = this.conPath(selC, m); return 'left:' + Math.max(170, Math.min(__VW__ - 170, sx(p.mid[0]))) + 'px;top:' + Math.max(110, sy(p.mid[1]) - 70) + 'px'; })() : 'display:none';
    const bg = st.bg || 'dots'; const gs = 24 * v.z;
    const mer = this.mermaid();
    return {
      ink, tb, noop: () => {}, pn: this.penVals(tb), cp: this.colorVals(),
      openColor: this.on({ colorPop: !st.colorPop, trayOpen: false }), closeColor: this.on({ colorPop: false }), colorPop: !!st.colorPop,
      erPrecise: this.on({ eraserMode: 'precise' }), erWhole: this.on({ eraserMode: 'whole' }), erPreciseOn: st.eraserMode === 'precise' ? 'on' : '', erWholeOn: st.eraserMode !== 'precise' ? 'on' : '',
      lsFree: this.on({ lassoRect: false }), lsRect: this.on({ lassoRect: true }), lsFreeOn: st.lassoRect ? '' : 'on', lsRectOn: st.lassoRect ? 'on' : '',
      ...(() => { // minimap and zoom step aside when the pen tray docks on their side
        const g = __SIDE__; const d = this.penDock(); const fold = !!st.trayMin; const off = g.m + g.thick + 12;
        const l = d === 'left' && !fold ? off : (g.pad ? 24 : 12), r = d === 'right' && !fold ? off : (g.pad ? 24 : 12), b = g.pad ? 24 : (d === 'bottom' ? 118 : 26);
        return { mapPos: 'left:' + l + 'px;bottom:' + b + 'px', zoomPos: 'right:' + r + 'px;bottom:' + b + 'px', zoomMenuPos: 'right:' + r + 'px;bottom:' + (b + (g.pad ? 60 : 50)) + 'px' }; })(), empty, notEmpty: !empty, items, lines, mm, vpS,
      worldStyle: 'transform:translate(' + v.ox + 'px,' + v.oy + 'px) scale(' + v.z + ')',
      bgStyle: bg === 'plain' ? '' : 'background-image:' + (bg === 'grid' ? 'linear-gradient(var(--rule) 1px,transparent 1px),linear-gradient(90deg,var(--rule) 1px,transparent 1px)' : 'radial-gradient(circle,color-mix(in srgb,var(--label) 24%,transparent) 1.1px,transparent 1.4px)') + ';background-size:' + gs + 'px ' + gs + 'px;background-position:' + (v.ox % gs) + 'px ' + (v.oy % gs) + 'px',
      inkPE: mode === 'ink' ? 'auto' : 'none', vpCls: 'wb-vp mode-' + mode,
      zoomLabel: Math.round(v.z * 100) + '%', zoomIn: () => this.zoomAt(v.z * 1.25, __VW__ / 2, __VH__ / 2), zoomOut: () => this.zoomAt(v.z / 1.25, __VW__ / 2, __VH__ / 2), fit: () => this.fit(),
      zoom100: () => this.zoomAt(1, __VW__ / 2, __VH__ / 2), zoom50: () => this.zoomAt(0.5, __VW__ / 2, __VH__ / 2), zoom200: () => this.zoomAt(2, __VW__ / 2, __VH__ / 2),
      openZoom: this.on({ menu: st.menu === 'zoom' ? null : 'zoom' }), menuZoom: st.menu === 'zoom',
      bgDown: (e) => this.bgDown(e), bgMove: (e) => this.bgMove(e), bgUp: () => this.bgUp(), bgWheel: (e) => this.bgWheel(e),
      mSelect: modeBtn('select'), mSticky: modeBtn('sticky'), mShape: modeBtn('shape'), mConn: modeBtn('connector'), mText: modeBtn('text'), mFrame: modeBtn('frame'), mImage: modeBtn('image'), pens,
      // mode hint
      hint: mode === 'sticky' ? 'Tap the board to add a sticky note' : mode === 'shape' ? 'Tap the board to add a ' + ({ rect: 'box', ellipse: 'ellipse', diamond: 'decision' })[st.shapeKind || 'rect'] : mode === 'text' ? 'Tap the board to add text' : mode === 'frame' ? 'Tap the board to add a frame' : mode === 'image' ? 'Tap the board to place a photo' : mode === 'connector' ? (st.connFrom ? 'Now tap the second note' : 'Tap a note, then another to connect them') : '',
      hasHint: ['sticky', 'shape', 'text', 'frame', 'image', 'connector'].indexOf(mode) >= 0,
      // pen popover
      penPop: mode === 'ink' && !!st.trayOpen, closePen: this.on({ trayOpen: false }), toolName: tb.toolName,
      // selection bar
      selOn: !!selO && !st.editing, selConOn: !!selC, barStyle: bar, selSticky: !!selO && selO.kind === 'sticky', selShape: !!selO && selO.kind === 'shape', selNotFrame: !!selO && selO.kind !== 'frame',
      sc: ['yellow', 'blue', 'green', 'pink', 'orange', 'purple'].map((c) => ({ c, bg: 'background:' + COL[c], cls: selO && selO.color === c ? 'on' : '', pick: () => this.setObj({ color: c }), aria: c.charAt(0).toUpperCase() + c.slice(1) })),
      shp: ['rect', 'ellipse', 'diamond'].map((s) => ({ cls: (selO ? selO.shape === s : (st.shapeKind || 'rect') === s) ? 'on' : '', pick: () => selO ? this.setObj({ shape: s }) : this.setState({ shapeKind: s, pop: null }), isR: s === 'rect', isE: s === 'ellipse', isD: s === 'diamond', aria: { rect: 'Box', ellipse: 'Ellipse', diamond: 'Decision' }[s] })),
      stk: ['yellow', 'blue', 'green', 'pink', 'orange', 'purple'].map((c) => ({ bg: 'background:' + COL[c], cls: (st.stickyColor || 'yellow') === c ? 'on' : '', pick: () => this.setState({ stickyColor: c, pop: null }), aria: c.charAt(0).toUpperCase() + c.slice(1) })),
      neverTrue: false, ...Object.fromEntries(['yellow', 'blue', 'green', 'pink', 'orange', 'purple'].flatMap((c) => { const N = c.charAt(0).toUpperCase() + c.slice(1); return [['col' + N, () => { this.setObj({ color: c }); this.setState({ menu: null }); }], ['col' + N + 'On', !!selO && selO.color === c]]; })),
      dupSel: () => this.dupSel(), delSel: () => this.delSel(), editSel: () => this.setState({ editing: st.sel }), connectSel: () => this.setState({ mode: 'connector', connFrom: st.sel, sel: null }),
      selMore: this.on({ menu: st.menu === 'sel' ? null : 'sel' }), menuSel: st.menu === 'sel', toFront: () => this.front(false), toBack: () => this.front(true),
      lockSel: () => { this.setState({ menu: null }); this.say('Locked in place. Unlock from the same menu.'); }, linkSel: () => { this.setState({ menu: null }); this.say('Link copied to this note'); },
      cStraight: () => this.setCon({ style: 'straight' }), cElbow: () => this.setCon({ style: 'elbow' }), cCurved: () => this.setCon({ style: 'curved' }),
      cStraightOn: selC && selC.style === 'straight' ? 'on' : '', cElbowOn: selC && selC.style === 'elbow' ? 'on' : '', cCurvedOn: selC && (selC.style || 'curved') === 'curved' ? 'on' : '',
      cYes: () => this.setCon({ label: 'yes' }), cNo: () => this.setCon({ label: 'no' }), cNoLabel: () => this.setCon({ label: '' }),
      connPop: st.pop === 'conn', shapePop: st.pop === 'shape', stickyPop: st.pop === 'sticky', closePop: this.on({ pop: null }),
      dStraight: () => this.setState({ connStyle: 'straight', pop: null }), dElbow: () => this.setState({ connStyle: 'elbow', pop: null }), dCurved: () => this.setState({ connStyle: 'curved', pop: null }),
      dStraightOn: st.connStyle === 'straight' ? 'on' : '', dElbowOn: st.connStyle === 'elbow' ? 'on' : '', dCurvedOn: (st.connStyle || 'curved') === 'curved' ? 'on' : '',
      // chrome
      undo: () => this.wbUndo(), redo: () => this.wbRedo(), undoCls: (st.ops || []).length || k.undo.length ? '' : 'is-disabled', redoCls: (st.oredo || []).length || k.redo.length ? '' : 'is-disabled',
      subLine: this._tf('Whiteboard · {0} notes · {1}%', objs.filter((o) => o.kind === 'sticky').length, Math.round(v.z * 100)),
      menuMore: st.menu === 'more', openMore: this.on({ menu: st.menu === 'more' ? null : 'more' }), menuAdd: st.menu === 'add', openAdd: this.on({ menu: st.menu === 'add' ? null : 'add' }), closeMenu: this.on({ menu: null }),
      showMap: st.map !== false, flipMap: () => this.setState({ map: st.map === false, menu: null }), mapBtnCls: st.map !== false ? 'on' : '',
      mapJump: (e) => { const r = e.currentTarget.getBoundingClientRect(); const s = (e.currentTarget.offsetWidth || r.width) / (r.width || 1); const wx = (e.clientX - r.left) * s / MS, wy = (e.clientY - r.top) * s / MS; this.setState({ ox: Math.round(__VW__ / 2 - wx * v.z), oy: Math.round(__VH__ / 2 - wy * v.z) }); },
      bgDots: () => this.setState({ bg: 'dots', menu: null }), bgGrid: () => this.setState({ bg: 'grid', menu: null }), bgPlain: () => this.setState({ bg: 'plain', menu: null }),
      bgDotsOn: bg === 'dots', bgGridOn: bg === 'grid', bgPlainOn: bg === 'plain', snapOn: st.snap !== false, flipSnap: () => this.setState({ snap: st.snap === false, menu: null }),
      sheetMer: st.sheet === 'mermaid', toMermaid: this.on({ sheet: 'mermaid', menu: null }), closeSheet: this.on({ sheet: null }), merLines: mer.map((t, i) => ({ t, n: i + 1 })), merCount: mer.length + ' lines',
      copyMer: () => { this.setState({ sheet: null }); this.say(this._tf('Copied as Mermaid · {0} lines', mer.length)); },
      sheetExport: st.sheet === 'export', toExport: this.on({ sheet: 'export', menu: null }), doExport: () => { this.setState({ sheet: null }); this.say('Exported “Thesis plan.' + (st.efmt || 'png') + '” to Files'); },
      ef_png: (st.efmt || 'png') === 'png' ? 'on' : '', ef_pdf: st.efmt === 'pdf' ? 'on' : '', ef_svg: st.efmt === 'svg' ? 'on' : '', set_png: this.on({ efmt: 'png' }), set_pdf: this.on({ efmt: 'pdf' }), set_svg: this.on({ efmt: 'svg' }),
      ea_board: (st.earea || 'board') === 'board' ? 'on' : '', ea_view: st.earea === 'view' ? 'on' : '', ea_frame: st.earea === 'frame' ? 'on' : '', setEaBoard: this.on({ earea: 'board' }), setEaView: this.on({ earea: 'view' }), setEaFrame: this.on({ earea: 'frame' }),
      eBg: st.ebg !== false, flipEBg: () => this.setState({ ebg: st.ebg === false }),
      toNotebook: () => { this.setState({ menu: null }); this.say('Added as a whiteboard page to Lecture 14'); }, toHistory: () => { this.setState({ menu: null }); this.say('Version history: Today 9:41, Fri 16:20, Thu 11:05'); },
      lockBoard: () => { this.setState({ menu: null, locked: !st.locked }); this.say(st.locked ? 'Board unlocked' : 'Board locked: you can pan and zoom, not edit'); }, lockedOn: !!st.locked,
      clearAsk: this.on({ alert: 'clear', menu: null }), alertClear: st.alert === 'clear', closeAlert: this.on({ alert: null }),
      doClear: () => { this.saveBoard({ objs: [], cons: [] }, { alert: null, sel: null }); this.inkClear(); this.say('Board cleared. Undo brings it back.'); },
      toast: st.toast, toastOn: !!st.toast,
      addSticky: () => this.setState({ mode: 'sticky', menu: null }), addShape: () => this.setState({ mode: 'shape', menu: null }), addText: () => this.setState({ mode: 'text', menu: null }), addConn: () => this.setState({ mode: 'connector', menu: null }), addFrame: () => this.setState({ mode: 'frame', menu: null }), addImage: () => this.setState({ mode: 'image', menu: null }),
      cancelMode: () => this.setState({ mode: 'select', connFrom: null }),
    };
  }
