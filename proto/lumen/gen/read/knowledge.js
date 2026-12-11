// Read role: Knowledge artboards (iPad + iPhone). What the core's knowledge, graph and library-search modules offer:
// local graph of a note (depth 1 to 3, kind / folder / tag filters, missing notes), backlinks with linked and unlinked
// mentions, tags with nested tags (rename, merge, remove), daily notes with a calendar, and database views (.base)
// with table, kanban, list and cards layouts, filters, sort, group by, summaries and cell editing.
'use strict';
const L = require('./lib');
const { S, Th, C, icon, when, each, catcher, group, sw, toastSlot } = L;

// ---------- data ----------
const N = (id, label, kind, o) => Object.assign({ id, label, kind, folder: 'thesis', tags: [], area: null }, o || {});
const D = {
  nodes: [
    N('thesis', 'Thesis outline', 'note', { tags: ['#thesis', '#outline'], area: 'Markdown', where: 'Thesis · Note · edited yesterday' }),
    N('lab', 'Lab meeting 3 Dec', 'file', { tags: ['#thesis'], area: 'Voice', where: 'Thesis · Recording · 42:18' }),
    N('reading', 'Reading list', 'note', { tags: ['#thesis'], area: 'Markdown', where: 'Thesis · Note · Thu' }),
    N('plan', 'Thesis plan', 'notebook', { tags: ['#thesis'], area: 'Whiteboard', where: 'Thesis · Whiteboard · Fri' }),
    N('carnot', 'Carnot heat engine', 'note', { tags: ['#thesis', '#physics/thermo'], area: 'Markdown', where: 'Thesis · Web note · Fri 5 Dec' }),
    N('ch4', 'Chapter 4 — Results', 'note', { tags: ['#thesis'], area: 'Markdown', where: 'Thesis › Chapters · Note' }),
    N('morning', 'Morning pages', 'notebook', { folder: 'journal', tags: ['#ideas'], area: 'Notebook', where: 'Journal · Notebook · 7:12' }),
    N('d1208', '8 December', 'daily', { folder: 'journal', area: 'Markdown', where: 'Daily note · Monday' }),
    N('slides', 'Finite-time Carnot engines', 'note', { tags: ['#thesis'], area: 'Slides', where: 'Thesis · Note shown as slides' }),
    N('schmiedl', 'Schmiedl and Seifert 2008', 'missing', { where: 'Not created yet' }),
    N('blickle', 'Blickle and Bechinger 2012', 'note', { tags: ['#thesis', '#paper'], area: 'Markdown', where: 'Thesis › Papers · Note' }),
    N('curzon', 'Curzon–Ahlborn bound', 'missing', { where: 'Not created yet' }),
    N('lec14', 'Lecture 14 — Thermodynamics', 'notebook', { folder: 'physics', tags: ['#physics', '#physics/thermo', '#exam'], area: 'Notebook', where: 'Physics 201 · Notebook · 12 pages' }),
    N('lec13', 'Lecture 13', 'notebook', { folder: 'physics', tags: ['#physics'], area: 'Notebook', where: 'Physics 201 · Notebook · 9 pages' }),
    N('ch3', 'Ch. 3 — Kinetic theory', 'file', { folder: 'physics', tags: ['#physics'], area: 'PDF', where: 'Physics 201 · PDF · 38 pages' }),
    N('labbook', 'Lab book', 'notebook', { tags: ['#physics/lab'], area: 'Notebook', where: 'Thesis · Notebook · 41 pages' }),
    N('invoice', 'Trap mount invoice', 'file', { area: 'Scan', where: 'Thesis · Scan · 2 pages' }),
    N('sour', 'Sourdough ratios', 'note', { folder: 'recipes', tags: ['#recipes'], area: 'Markdown', where: 'Recipes · Note · Sun' }),
    N('dinners', 'Weeknight dinners', 'notebook', { folder: 'recipes', tags: ['#recipes'], area: 'Notebook', where: 'Recipes · Notebook · 18 pages' }),
    N('d1207', '7 December', 'daily', { folder: 'journal', area: 'Markdown', where: 'Daily note · Sunday' }),
    N('rye', 'Rye starter', 'missing', { where: 'Not created yet' }),
  ],
  // [from, to, context shown as a linked mention of `to`]
  edges: [
    ['lab', 'thesis', '“…put it in the [[Thesis outline]] as chapter 4.” · 31:05'], ['thesis', 'lab', ''],
    ['thesis', 'reading', ''], ['plan', 'thesis', 'Frame “Chapters” links the [[Thesis outline]]'], ['thesis', 'carnot', ''], ['thesis', 'ch4', ''],
    ['morning', 'thesis', 'Handwriting, page 2 · “[[Thesis outline]] first, then mail Okafor”'],
    ['d1208', 'thesis', '“Rewrote the chapter order in [[Thesis outline]].”'], ['slides', 'thesis', 'Slide 2 · “From the [[Thesis outline]]”'],
    ['reading', 'schmiedl', ''], ['reading', 'blickle', '“Next: [[Blickle and Bechinger 2012]], the colloid engine.”'], ['reading', 'curzon', ''],
    ['carnot', 'curzon', ''], ['carnot', 'lec14', '“Worked example in [[Lecture 14 — Thermodynamics]], page 3.”'],
    ['ch4', 'labbook', ''], ['ch4', 'blickle', '“Compare with [[Blickle and Bechinger 2012]], figure 3.”'], ['lab', 'labbook', '“Numbers are in the [[Lab book]], 3 Dec.”'],
    ['lec14', 'ch3', ''], ['lec14', 'lec13', ''], ['labbook', 'invoice', ''], ['plan', 'ch4', 'Frame “Results” links [[Chapter 4 — Results]]'],
    ['sour', 'dinners', ''], ['dinners', 'sour', 'Handwriting, page 6 · “bread from [[Sourdough ratios]]”'], ['d1207', 'sour', '“Bake Monday, see [[Sourdough ratios]].”'], ['dinners', 'rye', ''],
  ],
  unlinked: {
    thesis: [{ id: 'reading', ctx: '“…before I finish the thesis outline.”' }, { id: 'lec13', ctx: 'Handwriting, page 9 · “thesis outline due Friday”' }],
    lec14: [{ id: 'morning', ctx: 'Handwriting, page 4 · “redo lecture 14 problems”' }],
    sour: [{ id: 'd1208', ctx: '“Starter for the sourdough ratios test.”' }],
  },
  focusList: [['thesis', 'Thesis outline'], ['lec14', 'Lecture 14 — Thermodynamics'], ['sour', 'Sourdough ratios'], ['blickle', 'Blickle and Bechinger 2012']],
  tags: [
    { id: 'physics', name: '#physics', count: 18, depth: 0 }, { id: 'physics/thermo', name: '#physics/thermo', short: 'thermo', count: 7, depth: 1 }, { id: 'physics/lab', name: '#physics/lab', short: 'lab', count: 4, depth: 1 },
    { id: 'thesis', name: '#thesis', count: 11, depth: 0 }, { id: 'recipes', name: '#recipes', count: 12, depth: 0 }, { id: 'ideas', name: '#ideas', count: 9, depth: 0 },
    { id: 'exam', name: '#exam', count: 6, depth: 0 }, { id: 'flashcards', name: '#flashcards', count: 3, depth: 0 },
  ],
  tagItems: {
    physics: [['lec14', 'notebook', 'Lecture 14 — Thermodynamics', 'Physics 201 · Notebook · today', 'Notebook'], ['ch3', 'pdf', 'Ch. 3 — Kinetic theory', 'Physics 201 · PDF · page 12 of 38', 'PDF'], ['lec13', 'notebook', 'Lecture 13', 'Physics 201 · Notebook · Mon', 'Notebook'], ['carnot', 'note', 'Carnot heat engine', 'Thesis · Web note · #physics/thermo', 'Markdown'], ['labbook', 'notebook', 'Lab book', 'Thesis · Notebook · #physics/lab', 'Notebook']],
    'physics/thermo': [['lec14', 'notebook', 'Lecture 14 — Thermodynamics', 'Physics 201 · Notebook', 'Notebook'], ['carnot', 'note', 'Carnot heat engine', 'Thesis · Web note', 'Markdown']],
    'physics/lab': [['labbook', 'notebook', 'Lab book', 'Thesis · Notebook', 'Notebook']],
    thesis: [['thesis', 'note', 'Thesis outline', 'Thesis · Note · yesterday', 'Markdown'], ['lab', 'voice', 'Lab meeting 3 Dec', 'Thesis · Recording · 42:18', 'Voice'], ['plan', 'whiteboard', 'Thesis plan', 'Thesis · Whiteboard · Fri', 'Whiteboard'], ['reading', 'note', 'Reading list', 'Thesis · Note · Thu', 'Markdown']],
    recipes: [['sour', 'note', 'Sourdough ratios', 'Recipes · Note · Sun', 'Markdown'], ['dinners', 'notebook', 'Weeknight dinners', 'Recipes · Notebook · last week', 'Notebook']],
    ideas: [['morning', 'notebook', 'Morning pages', 'Journal · Notebook · today', 'Notebook']],
    exam: [['lec14', 'notebook', 'Lecture 14 — Thermodynamics', 'Physics 201 · Notebook', 'Notebook'], ['pset6', 'pdf', 'Problem set 6', 'Physics 201 · PDF · due Fri', 'PDF']],
    flashcards: [['orgchem', 'deck', 'Organic chemistry', 'Deck · 128 cards', 'Study']],
  },
  // Daily notes: which days have one, and what they say (rendered, never raw Markdown).
  daily: {
    '2026-12': { first: 1, days: 31, has: [1, 2, 3, 4, 5, 7, 8], label: 'December 2026' },
    '2026-11': { first: 7, days: 30, has: [3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 17, 18, 19, 20, 21, 24, 25, 26, 27, 28], label: 'November 2026' },
  },
  dayNotes: {
    '2026-12-08': { h: 'Monday 8 December', lines: [['t', 'Rewrote the chapter order in ', 'Thesis outline', '.'], ['x', 'Lab slot 13:00, ask Lena for the calibration file'], ['x', 'Problem set 6, questions 1 to 3'], ['o', 'Rye flour, 1 kilo']] },
    '2026-12-07': { h: 'Sunday 7 December', lines: [['t', 'Fed the starter at 9. Doubled by 14:00 at 24 °C. Bake Monday, see ', 'Sourdough ratios', '.'], ['o', 'Clean the trap mount before Tuesday']] },
    '2026-12-05': { h: 'Friday 5 December', lines: [['t', 'Seminar at 15:00, recorded as ', 'Seminar 5 Dec', '.'], ['x', 'Saved the Carnot heat engine page as a web note']] },
    '2026-12-04': { h: 'Thursday 4 December', lines: [['t', 'Office hours: the sign of W in Q3. Clockwise loop, net work by the gas.', '', ''], ['x', 'Reading list: finished Curzon and Ahlborn']] },
    '2026-12-03': { h: 'Wednesday 3 December', lines: [['t', 'Lab meeting. Chapter 4 moves before the drift section. Notes in ', 'Lab meeting 3 Dec', '.']] },
    '2026-12-02': { h: 'Tuesday 2 December', lines: [['t', 'Ten-minute walk after lunch helped. Sketched the piston for lecture 14.', '', '']] },
    '2026-12-01': { h: 'Monday 1 December', lines: [['t', 'New month. Three goals: chapter 4 draft, exam prep, bake rye.', '', '']] },
  },
  base: {
    reading: {
      title: 'Reading log', where: 'Journal · 23 notes', cols: ['author', 'year', 'status', 'rating'],
      rows: [
        ['Efficiency at maximum power', 'Schmiedl, Seifert', 2008, 'Reading', 4, '#thesis'], ['A micrometre-sized heat engine', 'Blickle, Bechinger', 2012, 'Done', 5, '#thesis'],
        ['A single-atom heat engine', 'Roßnagel et al.', 2016, 'To read', 0, '#thesis'], ['Efficiency of a Carnot engine at maximum power', 'Curzon, Ahlborn', 1975, 'Done', 5, '#thesis'],
        ['Brownian Carnot engine', 'Martínez et al.', 2016, 'Reading', 4, '#thesis'], ['Stochastic thermodynamics', 'Seifert', 2012, 'To read', 0, '#thesis'],
        ['The Overstory', 'Richard Powers', 2018, 'Reading', 4, '#books'], ['Seven Brief Lessons on Physics', 'Carlo Rovelli', 2014, 'Done', 4, '#books'],
        ['Thermodynamics of information', 'Parrondo, Horowitz, Sagawa', 2015, 'To read', 0, '#thesis'], ['Colloidal heat engines', 'Martínez, Roldán et al.', 2017, 'Reading', 0, '#thesis'],
        ['The Order of Time', 'Carlo Rovelli', 2017, 'Done', 4, '#books'], ['Optical tweezers, a primer', 'Jones, Maragò, Volpe', 2015, 'Done', 3, '#methods'],
        ['Fluctuation theorems', 'Seifert', 2005, 'Done', 4, '#thesis'], ['Flour Water Salt Yeast', 'Ken Forkish', 2012, 'Done', 5, '#books'],
        ['Landauer limit, measured', 'Bérut et al.', 2012, 'Done', 5, '#thesis'], ['Feedback cooling in optical traps', 'Li, Kheifets, Raizen', 2011, 'To read', 0, '#methods'],
        ['Entropy production in colloids', 'Speck, Blickle et al.', 2007, 'Done', 3, '#thesis'], ['Braiding Sweetgrass', 'Robin Wall Kimmerer', 2013, 'Done', 5, '#books'],
        ['Finite-time thermodynamics review', 'Andresen', 2011, 'Done', 4, '#thesis'], ['Stochastic energetics', 'Sekimoto', 2010, 'Done', 4, '#thesis'],
        ['Kinetic theory, lecture notes', 'Physics 201', 2026, 'Done', 3, '#physics'], ['The Making of the Atomic Bomb', 'Richard Rhodes', 1986, 'Done', 5, '#books'],
        ['Thermal fluctuations of a trapped bead', 'Volpe, Volpe', 2013, 'Done', 4, '#methods'],
      ],
    },
    chapters: {
      title: 'Thesis chapters', where: 'Thesis › Chapters · 4 notes', cols: ['status', 'words'],
      rows: [['1 Introduction', '', 0, 'Draft', 2140, '#thesis'], ['2 Theory', '', 0, 'Outline', 860, '#thesis'], ['3 Setup', '', 0, 'Notes', 410, '#thesis'], ['4 Results', '', 0, 'Waiting for data', 0, '#thesis']],
    },
  },
};

// ---------- logic ----------
class KnowledgeLogic {
  componentWillUnmount() { clearTimeout(this._toastT); }
  nodeById(id) { return this.D.nodes.find((n) => n.id === id); }
  allEdges() { return this.D.edges.concat((this.state.extraEdges || []).map((e) => [e[0], e[1], e[2]])); }
  // Local graph laid out around the focus: breadth first up to the chosen depth, rings by distance.
  graph(W, H) {
    const st = this.state, focus = st.focus;
    const vis = (n) => {
      if (!n) return false;
      if (n.id === focus) return true;
      if (n.kind === 'missing' && !st.fMissing) return false;
      if (n.kind === 'daily' && !st.fDaily) return false;
      if (n.kind === 'notebook' && !st.fInk) return false;
      if (n.kind === 'file' && !st.fFiles) return false;
      if (st.fFolder && n.folder !== st.fFolder) return false;
      if (st.fTag && !n.tags.some((t) => t === st.fTag || t.indexOf(st.fTag + '/') === 0)) return false;
      return true;
    };
    const E = this.allEdges();
    const nb = {};
    E.forEach(([a, b]) => { (nb[a] = nb[a] || []).push(b); (nb[b] = nb[b] || []).push(a); });
    const lvl = {}; lvl[focus] = 0; const order = [focus]; const parent = {};
    for (let i = 0; i < order.length; i++) {
      const id = order[i]; if (lvl[id] >= st.depth) continue;
      (nb[id] || []).forEach((m) => { if (lvl[m] === undefined && vis(this.nodeById(m))) { lvl[m] = lvl[id] + 1; parent[m] = id; order.push(m); } });
    }
    const cx = W / 2, cy = H / 2 - 6, rx = W / 2 - (W < 400 ? 58 : 70), ry = H / 2 - (W < 400 ? 40 : 44);
    const FR = { 1: [0, W < 400 ? 0.92 : 0.74], 2: [0, 0.6, 1], 3: W < 400 ? [0, 0.6, 1, 1.1] : [0, 0.42, 0.72, 1] }[st.depth];
    const pos = {}; pos[focus] = { x: cx, y: cy, a: -Math.PI / 2 };
    const TAU = Math.PI * 2;
    for (let k = 1; k <= st.depth; k++) {
      const ring = order.filter((id) => lvl[id] === k);
      if (!ring.length) continue;
      let want;
      if (k === 1) want = ring.map((id, i) => ({ id, a: -Math.PI / 2 + Math.PI / ring.length + (i / ring.length) * TAU }));
      else {
        const by = {}; ring.forEach((id) => { (by[parent[id]] = by[parent[id]] || []).push(id); });
        want = [];
        Object.keys(by).forEach((p) => { const kids = by[p]; const sep = 0.42; kids.forEach((id, j) => want.push({ id, a: pos[p].a + (j - (kids.length - 1) / 2) * sep })); });
        want.sort((x, y) => x.a - y.a);
        const minSep = Math.min(0.4, TAU / want.length);
        for (let it = 0; it < 4; it++) for (let i = 1; i < want.length; i++) if (want[i].a - want[i - 1].a < minSep) { const push = (minSep - (want[i].a - want[i - 1].a)) / 2; want[i].a += push; want[i - 1].a -= push; }
      }
      want.forEach(({ id, a }) => { pos[id] = { x: cx + Math.cos(a) * rx * FR[k], y: cy + Math.sin(a) * ry * FR[k], a }; });
    }
    // Labels must never touch: push overlapping label boxes apart (the focus stays put), inside the canvas.
    // On iPhone the third ring shows dots only (tap one to centre it), so the small canvas stays readable.
    const hid = {}; const bare = (id) => (W < 400 && lvl[id] === 3) || !!hid[id];
    const box = (id) => { if (bare(id)) return { w: 30, h: 30 }; const n = this.nodeById(id).label.length; const w = Math.min(118, 12 + Math.min(20, n) * 6.3); return { w, h: Math.min(20, n) * 6.3 + 12 > 118 ? 56 : 42 }; };
    const B = {}; order.forEach((id) => { B[id] = box(id); });
    const clamp = (id) => { const p = pos[id]; const hw = B[id].w / 2 + 2; p.x = Math.max(hw, Math.min(W - hw, p.x)); p.y = Math.max(24, Math.min(H - B[id].h + 4, p.y)); };
    const overlap = (ia, ib) => { const a = pos[ia], b = pos[ib]; const gx = W < 400 ? 7 : 6, gy = 4;
      const top = (p, id) => [p.y - (id === focus ? 26 : 12), p.y - 12 + B[id].h]; const [a0, a1] = top(a, ia), [b0, b1] = top(b, ib);
      return (B[ia].w + B[ib].w) / 2 + gx - Math.abs(a.x - b.x) > 0 && Math.min(a1, b1) - Math.max(a0, b0) + gy > 0; };
    for (let pass = 0; pass < 3; pass++) {
    for (let it = 0; it < 400; it++) {
      let moved = false;
      for (let i = 0; i < order.length; i++) for (let j = i + 1; j < order.length; j++) {
        const ia = order[i], ib = order[j]; const a = pos[ia], b = pos[ib];
        // The focus dot is larger (and sits above its label), so its box starts higher; small canvases keep wider gaps.
        const gx = W < 400 ? 7 : 6, gy = 4;
        const ox = (B[ia].w + B[ib].w) / 2 + gx - Math.abs(a.x - b.x);
        const top = (p, id) => { const t = p.y - (id === focus ? 26 : 12); return [t, p.y - 12 + B[id].h]; }; const [a0, a1] = top(a, ia), [b0, b1] = top(b, ib);
        const oy = Math.min(a1, b1) - Math.max(a0, b0) + gy;
        if (ox <= 0 || oy <= 0) continue; moved = true;
        const fa = ia === focus ? 0 : ib === focus ? 2 : 1, fb = ib === focus ? 0 : ia === focus ? 2 : 1;
        // vertical pushes first; if the stack has no room after 150 rounds, move sideways instead
        if (oy <= ox && it < 150) { const s = a.y <= b.y ? -1 : 1; a.y += s * (oy / 2 + 1) * fa; b.y -= s * (oy / 2 + 1) * fb; }
        else { const s = a.x <= b.x ? -1 : 1; a.x += s * (ox / 2 + 1) * fa; b.x -= s * (ox / 2 + 1) * fb; }
        clamp(ia); clamp(ib);
      }
      if (!moved) break;
    }
    // When a crowded canvas has no room left, the farther node keeps its dot and drops its label (tap to centre it),
    // so no two labels ever touch and nothing sits on the focus.
    if (pass < 2) { let any = false; const clash = {}; for (let i = 0; i < order.length; i++) for (let j = i + 1; j < order.length; j++) { const ia = order[i], ib = order[j]; if (overlap(ia, ib)) { clash[ia] = 1; clash[ib] = 1; } }
      // first round: outer-ring labels in a clash go; only if that is not enough, an inner one goes too
      for (let i = 0; i < order.length; i++) for (let j = i + 1; j < order.length; j++) { const ia = order[i], ib = order[j]; if (!overlap(ia, ib)) continue; let drop = ia === focus ? ib : ib === focus ? ia : (lvl[ib] > lvl[ia] || (lvl[ib] === lvl[ia] && j > i)) ? ib : ia; if (pass === 0) { const outer = order.filter((id) => clash[id] && lvl[id] >= 2 && !hid[id]); if (outer.length) { outer.forEach((id) => { hid[id] = 1; B[id] = { w: 30, h: 30 }; }); any = true; break; } } if (!hid[drop]) { hid[drop] = 1; B[drop] = { w: 30, h: 30 }; any = true; } } if (!any) break; }
    }
    const inGraph = (id) => lvl[id] !== undefined;
    const seen = {};
    const edges = [];
    E.forEach(([a, b]) => {
      if (!inGraph(a) || !inGraph(b)) return; const key = a < b ? a + '|' + b : b + '|' + a; if (seen[key]) return; seen[key] = 1;
      const p = pos[a], q = pos[b]; const hot = a === focus || b === focus;
      const mx = (p.x + q.x) / 2 + (q.y - p.y) * 0.08, my = (p.y + q.y) / 2 - (q.x - p.x) * 0.08;
      edges.push({ d: `M${p.x.toFixed(1)} ${p.y.toFixed(1)} Q${mx.toFixed(1)} ${my.toFixed(1)} ${q.x.toFixed(1)} ${q.y.toFixed(1)}`, cls: hot ? 'kg-e hot' : 'kg-e' + (this.nodeById(a).kind === 'missing' || this.nodeById(b).kind === 'missing' ? ' miss' : '') });
    });
    const nodes = order.map((id) => {
      const n = this.nodeById(id), p = pos[id], isF = id === focus;
      const lab = n.label.length > 20 ? n.label.slice(0, 18).trim() + '…' : n.label;
      return { id, label: lab, full: n.label, cls: 'kg-n k-' + n.kind + (isF ? ' focus' : '') + (bare(id) ? ' bare' : ''), style: `left:${(p.x - 60).toFixed(1)}px;top:${(p.y - 22).toFixed(1)}px`, pick: () => this.refocus(id), aria: n.label + ', ' + ({ note: 'note', notebook: 'notebook', file: 'file', missing: 'missing note', daily: 'daily note' })[n.kind] + (isF ? ', centre of the graph' : ', show its graph') };
    });
    return { nodes, edges, count: nodes.length };
  }
  refocus(id) {
    if (id === this.state.focus) return;
    this.setState({ focus: id, gRun: false }); setTimeout(() => this.setState({ gRun: true }), 40);
  }
  mentions() {
    const st = this.state, f = st.focus, E = this.allEdges();
    const linked = []; const seen = {};
    E.forEach(([a, b, ctx]) => { if (b === f && !seen[a]) { seen[a] = 1; const n = this.nodeById(a); linked.push(Object.assign({ title: n.label, sub: n.where }, this.splitCtx(ctx || '“…[[' + this.nodeById(f).label + ']]…”'), { cls: 'kd k-' + n.kind, href: this.areaHref(n.area), hasHref: !!n.area })); } });
    const done = (st.linkedDone || []).filter((x) => x.indexOf(f + '>') === 0).map((x) => x.split('>')[1]);
    const unl = (this.D.unlinked[f] || []).filter((u) => done.indexOf(u.id) < 0).map((u) => {
      const n = this.nodeById(u.id);
      return Object.assign({ title: n.label, sub: n.where, link: () => this.linkMention(f, u.id) }, this.splitCtx(u.ctx));
    });
    return { linked, unl };
  }
  splitCtx(c) { const m = /^(.*?)\[\[(.+?)\]\](.*)$/.exec(c); return m ? { pre: m[1], lk: m[2], post: m[3], hasLk: true } : { pre: c, lk: '', post: '', hasLk: false }; }
  linkMention(f, id) {
    const n = this.nodeById(id), t = this.nodeById(f);
    this.setState({ linkedDone: (this.state.linkedDone || []).concat([f + '>' + id]), extraEdges: (this.state.extraEdges || []).concat([[id, f, 'Linked just now · “…[[' + t.label + ']]…”']]) });
    this.toastShow('Linked in ' + n.label + '. It now shows in the graph.');
  }
  linkAll() {
    const f = this.state.focus; const list = (this.D.unlinked[f] || []).filter((u) => (this.state.linkedDone || []).indexOf(f + '>' + u.id) < 0);
    if (!list.length) return;
    const t = this.nodeById(f);
    this.setState({ linkedDone: (this.state.linkedDone || []).concat(list.map((u) => f + '>' + u.id)), extraEdges: (this.state.extraEdges || []).concat(list.map((u) => [u.id, f, 'Linked just now · “…[[' + t.label + ']]…”'])) });
    this.toastShow(list.length + (list.length === 1 ? ' mention linked' : ' mentions linked'));
  }
  areaHref(area) { const o = {}; ['Markdown', 'Notebook', 'PDF', 'Voice', 'Whiteboard', 'Slides', 'Scan', 'Study'].forEach((a) => { o[a] = a === area; }); return o; }
  // Tags with live rename / merge / remove.
  tagList() {
    const st = this.state; const ren = st.tagRen || {}; const gone = st.tagGone || [];
    return this.D.tags.filter((t) => gone.indexOf(t.id) < 0).map((t) => {
      const name = ren[t.id] || t.name; const plus = (st.tagPlus || {})[t.id] || 0;
      return { id: t.id, name, short: t.depth ? (ren[t.id] ? name : '#' + t.short) : name, count: t.count + plus, cls: 'kg-tag d' + t.depth + (st.tag === t.id ? ' on' : ''), pick: () => this.setState({ tag: t.id, scr: st.dev === 'iphone' ? 'tag' : st.scr, hist: st.dev === 'iphone' ? (st.hist || []).concat([st.scr]) : st.hist, ov: null }), more: () => this.setState({ tag: t.id, ov: 'tagMenu' }) };
    });
  }
  // Database view rows after search, filters, sort and the person's own edits.
  baseRows() {
    const st = this.state, B = this.D.base[st.base];
    const edits = st.cellEdits || {}; const added = (st.added || {})[st.base] || [];
    let rows = B.rows.concat(added).map((r, i) => ({ i, title: r[0], author: r[1], year: r[2], status: edits[st.base + i] || r[3], rating: r[4], words: r[4], tag: r[5] }));
    const q = (st.bq || '').trim().toLowerCase();
    if (q) rows = rows.filter((r) => r.title.toLowerCase().indexOf(q) >= 0 || r.author.toLowerCase().indexOf(q) >= 0);
    if (st.base === 'reading') {
      if (st.fNotDone) rows = rows.filter((r) => r.status !== 'Done');
      if (st.fThesisTag) rows = rows.filter((r) => r.tag === '#thesis');
      if (st.fAfter) rows = rows.filter((r) => r.year >= 2010);
    }
    const s = st.sort;
    if (s === 'title') rows.sort((a, b) => a.title.localeCompare(b.title));
    if (s === 'year') rows.sort((a, b) => b.year - a.year);
    if (s === 'rating') rows.sort((a, b) => b.rating - a.rating);
    return rows;
  }
  setCell(i, v) { const e = Object.assign({}, this.state.cellEdits); e[this.state.base + i] = v; this.setState({ cellEdits: e, ov: null, cellFor: null }); }
  newInColumn(col) {
    const a = Object.assign({}, this.state.added); const list = (a[this.state.base] || []).slice();
    list.push([this.state.base === 'reading' ? 'Untitled paper' : '5 Outlook', '', 2026, col, 0, '#thesis']); a[this.state.base] = list;
    this.setState({ added: a }); this.toastShow('New note in ' + col + ' · ' + (this.state.base === 'reading' ? 'Journal › Reading' : 'Thesis › Chapters'));
  }
  vals() {
    const st = this.state, D = this.D, ph = st.dev === 'iphone';
    const W = ph ? 370 : 560, H = ph ? 400 : 590;
    const g = this.graph(W, H);
    const f = this.nodeById(st.focus);
    const m = this.mentions();
    const tags = this.tagList(); const tagCur = tags.find((t) => t.id === st.tag) || tags[0];
    const tagItems = (D.tagItems[st.tag] || []).map((x) => ({ title: x[2], sub: x[3], icon: x[1], href: this.areaHref(x[4]) }));
    // Daily notes calendar.
    const mk = st.month; const M = D.daily[mk];
    const days = [];
    for (let i = 1; i < M.first; i++) days.push({ n: '', cls: 'kd-day blank', pick: () => {}, aria: '' });
    const made = st.todayMade;
    for (let d = 1; d <= M.days; d++) {
      const key = mk + '-' + String(d).padStart(2, '0');
      const has = M.has.indexOf(d) >= 0 || (made && key === '2026-12-09') || (st.madeDays || []).indexOf(key) >= 0;
      const today = key === '2026-12-09';
      days.push({ n: String(d), cls: 'kd-day' + (has ? ' has' : '') + (today ? ' today' : '') + (st.day === key ? ' on' : ''), pick: () => this.setState({ day: key }), aria: d + ' ' + M.label.split(' ')[0] + (has ? ', has a daily note' : '') + (today ? ', today' : '') });
    }
    const dn = (st.madeDays || []).indexOf(st.day) >= 0 ? { lines: [['t', 'Created from the Daily template.', '', '']] } : st.day === '2026-12-09' ? (made ? { h: 'Tuesday 9 December', lines: [['t', 'Created from the Daily template.', '', ''], ['o', 'Lecture 14 review, 10:00'], ['o', 'Chapter 4: efficiency spread plot']] } : null) : D.dayNotes[st.day];
    // The library's calendar (Tuesday 9 December), not the host clock: weekdays come from each month's first day.
    const WD = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const step = (n) => () => {
      let k = st.day.slice(0, 7), d = Number(st.day.slice(8)) + n;
      if (d < 1) { if (k === '2026-12') { k = '2026-11'; d = D.daily[k].days; } else d = 1; }
      if (d > D.daily[k].days) { if (k === '2026-11') { k = '2026-12'; d = 1; } else d = D.daily[k].days; }
      const key = k + '-' + String(d).padStart(2, '0'); this.setState({ day: key, month: k });
    };
    const dayLabel = (() => { const k = st.day.slice(0, 7), d = Number(st.day.slice(8)), MM = D.daily[k]; return WD[(MM.first - 1 + d - 1) % 7] + ' ' + d + ' ' + MM.label.split(' ')[0]; })();
    const dnLines = dn ? dn.lines.map((l) => ({ isT: l[0] === 't', isX: l[0] === 'x', isO: l[0] === 'o', a: l[1], link: l[2] || '', b: l[3] || '', hasLink: !!l[2] })) : [];
    // Database views.
    const B = D.base[st.base];
    const rows = this.baseRows();
    const statuses = st.base === 'reading' ? ['To read', 'Reading', 'Done'] : ['Draft', 'Outline', 'Notes', 'Waiting for data'];
    const rowV = rows.map((r) => ({
      title: r.title, author: r.author || '—', year: r.year ? String(r.year) : '', status: r.status, words: r.words ? r.words.toLocaleString('en-US') : '-',
      stars: r.rating ? '★★★★★'.slice(0, r.rating) : '', starsOff: r.rating ? '★★★★★'.slice(r.rating) : '', rated: !!r.rating,
      cover: 'background:' + ['#2F6FDB', '#C8642A', '#5F7F5B', '#B85577', '#A57A12', '#4F4DC9'][r.i % 6], pill: 'kb-pill s-' + r.status.replace(/\s/g, '').toLowerCase(), edit: () => this.setState({ ov: 'cell', cellFor: r.i }),
      down: () => this.setState({ drag: r.i }), dragCls: st.drag === r.i ? 'kb-card dragging' : 'kb-card',
    }));
    const cols = statuses.map((s) => {
      const list = rowV.filter((r) => r.status === s);
      return { name: s, n: String(list.length), cards: list, add: () => this.newInColumn(s), cls: 'kb-col' + (st.drag !== null && st.drag !== undefined && st.dropCol === s ? ' drop' : ''),
        enter: () => { if (st.drag !== null && st.drag !== undefined) this.setState({ dropCol: s }); },
        up: () => { if (st.drag !== null && st.drag !== undefined) { const i = st.drag; const e = Object.assign({}, this.state.cellEdits); e[st.base + i] = s; this.setState({ cellEdits: e, drag: null, dropCol: null }); this.toastShow('Status set to ' + s); } } };
    });
    const views = (st.views[st.base] || []);
    const vcur = views.find((v) => v.id === st.view) || views[0];
    const ratedRows = rows.filter((r) => r.rating);
    const avg = ratedRows.length ? (ratedRows.reduce((a, r) => a + r.rating, 0) / ratedRows.length).toFixed(1) : '-';
    const wordSum = rows.reduce((a, r) => a + (st.base === 'chapters' ? r.words : 0), 0);
    const total = B.rows.length + ((st.added || {})[st.base] || []).length;
    const cellRow = st.cellFor !== null && st.cellFor !== undefined ? rows.find((r) => r.i === st.cellFor) : null;
    const fCount = (st.fNotDone ? 1 : 0) + (st.fThesisTag ? 1 : 0) + (st.fAfter ? 1 : 0);
    const gFilters = (st.fMissing ? 0 : 1) + (st.fDaily ? 0 : 1) + (st.fInk ? 0 : 1) + (st.fFiles ? 0 : 1) + (st.fFolder ? 1 : 0) + (st.fTag ? 1 : 0);
    const tab = st.tab;
    return {
      is: this.flags(['hub', 'graph', 'mentions', 'tags', 'tag', 'daily', 'base'], st.scr),
      tab: this.flags(['graph', 'tags', 'daily', 'base'], tab), tabC: this.cls(['graph', 'tags', 'daily', 'base'], tab),
      setTab: { graph: this.on({ tab: 'graph', ov: null }), tags: this.on({ tab: 'tags', ov: null }), daily: this.on({ tab: 'daily', ov: null }), base: this.on({ tab: 'base', ov: null }) },
      go: { graph: this.go('graph'), mentions: this.go('mentions'), tags: this.go('tags'), daily: this.go('daily'), reading: this.go('base', { base: 'reading', view: 'all' }), chapters: this.go('base', { base: 'chapters', view: 'ctable' }) },
      back: this.back(),
      // graph
      gNodes: g.nodes, gEdges: g.edges, gCount: g.count + (g.count === 1 ? ' item' : ' items'), gRun: st.gRun !== false,
      focusTitle: f.label, focusWhere: f.where, focusHref: this.areaHref(f.area), focusHasArea: !!f.area, focusMissing: f.kind === 'missing',
      depthTxt: 'Filters · depth ' + st.depth, depthC: this.cls(['1', '2', '3'], String(st.depth)), setDepth: { 1: this.on({ depth: 1 }), 2: this.on({ depth: 2 }), 3: this.on({ depth: 3 }) },
      fMissing: !!st.fMissing, fDaily: !!st.fDaily, fInk: !!st.fInk, fFiles: !!st.fFiles,
      tgMissing: this.toggle('fMissing'), tgDaily: this.toggle('fDaily'), tgInk: this.toggle('fInk'), tgFiles: this.toggle('fFiles'),
      fFolderC: this.cls(['all', 'thesis', 'physics', 'journal'], st.fFolder || 'all'), setFolder: { all: this.on({ fFolder: null }), thesis: this.on({ fFolder: 'thesis' }), physics: this.on({ fFolder: 'physics' }), journal: this.on({ fFolder: 'journal' }) },
      fTagC: this.cls(['all', 'thesis', 'physics'], (st.fTag || '#all').slice(1)), setFTag: { all: this.on({ fTag: null }), thesis: this.on({ fTag: '#thesis' }), physics: this.on({ fTag: '#physics' }) },
      gFiltered: gFilters > 0, gFilterTxt: gFilters + (gFilters === 1 ? ' filter' : ' filters'),
      gReset: this.on({ fMissing: true, fDaily: true, fInk: true, fFiles: true, fFolder: null, fTag: null, depth: 2 }),
      focusPick: D.focusList.map(([id, t]) => ({ label: t, on: st.focus === id, pick: () => { this.setState({ ov: null }); this.refocus(id); } })),
      linked: m.linked, linkedN: String(m.linked.length), unl: m.unl, unlN: String(m.unl.length), unlAny: m.unl.length > 0, unlNone: m.unl.length === 0, linkedNone: m.linked.length === 0, linkedAny: m.linked.length > 0,
      linkAll: () => this.linkAll(),
      // tags
      tags, tagName: tagCur ? tagCur.name : '', tagCount: tagCur ? tagCur.count + ' items' : '', tagItems, tagSearchHref: '/' + st.dev + '/Search.dc.html',
      tagInGraph: () => { const n = tagCur.name.split('/')[0]; this.setState({ fTag: n === '#physics' || n === '#thesis' ? n : null, tab: 'graph', scr: ph ? 'graph' : st.scr, ov: null }); this.toastShow('Graph shows ' + n + ' only'); },
      renIn: st.renIn === undefined ? (tagCur ? tagCur.name : '') : st.renIn, renType: (e) => this.setState({ renIn: e.target.value }),
      renOpen: () => this.setState({ ov: 'tagRen', renIn: tagCur.name }),
      renSave: () => { let v = (this.state.renIn || '').trim(); if (!v) return; if (v[0] !== '#') v = '#' + v; const r = Object.assign({}, this.state.tagRen); r[st.tag] = v; this.setState({ tagRen: r, ov: null }); this.toastShow('Renamed in ' + tagCur.count + ' notes. Nested tags follow.'); },
      mergeOpen: this.on({ ov: 'tagMerge' }),
      mergeTargets: tags.filter((t) => tagCur && t.id !== tagCur.id && t.id.indexOf('/') < 0).map((t) => ({ name: t.name, count: String(t.count), go: () => { const p = Object.assign({}, this.state.tagPlus); p[t.id] = (p[t.id] || 0) + tagCur.count; this.setState({ tagPlus: p, tagGone: (this.state.tagGone || []).concat([st.tag]), tag: t.id, ov: null, scr: ph ? 'tags' : st.scr, hist: ph ? (st.hist || []).slice(0, -1) : st.hist }); this.toastShow(tagCur.name + ' merged into ' + t.name); } })),
      rmOpen: this.on({ ov: 'tagRm' }), rmGo: () => { const id = st.tag; const left = tags.filter((t) => t.id !== id); this.setState({ tagGone: (this.state.tagGone || []).concat([id]), tag: left[0] ? left[0].id : null, ov: null, scr: ph ? 'tags' : st.scr, hist: ph ? (st.hist || []).slice(0, -1) : st.hist }); this.toastShow(tagCur.name + ' removed from ' + tagCur.count + ' notes. The notes stay.'); },
      rmMsg: tagCur ? 'The tag is taken out of ' + tagCur.count + ' notes. The notes themselves stay.' : '',
      rmTitle: tagCur ? 'Remove ' + tagCur.name + '?' : '',
      // daily
      monthLabel: M.label, days, prevMonth: this.on({ month: '2026-11' }), nextMonth: this.on({ month: '2026-12' }), isDec: mk === '2026-12', isNov: mk === '2026-11',
      dayHas: !!dn, dayEmpty: !dn, dayLabel, dnLines, prevDay: step(-1), nextDay: step(1),
      todayMade: !!made, todayMissing: !made, makeToday: () => { this.setState({ todayMade: true, day: '2026-12-09', month: '2026-12' }); this.toastShow('Today’s note created in Journal › Daily'); },
      dayIsToday: st.day === '2026-12-09', canMakeDay: !dn && st.day !== '2026-12-09',
      makeDay: () => { this.setState({ madeDays: (this.state.madeDays || []).concat([st.day]) }); this.toastShow('Daily note for ' + dayLabel + ' created'); },
      launchOpen: !!st.launchOpen, tgLaunch: this.toggle('launchOpen'),
      fmtC: this.cls(['iso', 'long', 'dmy'], st.fmt), setFmt: { iso: this.on({ fmt: 'iso' }), long: this.on({ fmt: 'long' }), dmy: this.on({ fmt: 'dmy' }) },
      fmtPrev: { iso: '2026-12-09', long: 'Tuesday 9 December 2026', dmy: '09-12-2026' }[st.fmt],
      // bases
      baseTitle: B.title, baseWhere: B.where, isReading: st.base === 'reading', isChapters: st.base === 'chapters',
      baseC: this.cls(['reading', 'chapters'], st.base), setBase: { reading: this.on({ base: 'reading', view: 'all', ov: null, bq: '' }), chapters: this.on({ base: 'chapters', view: 'ctable', ov: null, bq: '' }) },
      views: views.map((v) => ({ name: v.name, cls: 'chip chip-s' + (v.id === vcur.id ? ' on' : ''), pick: this.on({ view: v.id }), icon: v.layout })),
      lay: this.flags(['table', 'kanban', 'list', 'cards'], vcur.layout), rows: rowV, cols, anyRows: rows.length > 0, noRows: rows.length === 0,
      summary: st.base === 'reading' ? rows.length + ' of ' + total + ' notes · average rating ' + avg : rows.length + ' of ' + total + ' notes · ' + wordSum.toLocaleString('en-US') + ' words',
      bq: st.bq || '', bqIn: (e) => this.setState({ bq: e.target.value }), clearAll: this.on({ bq: '', fNotDone: false, fThesisTag: false, fAfter: false }),
      colCls: (st.cAuthor === false ? ' h-author' : '') + (st.cYear === false ? ' h-year' : '') + (st.cRating === false ? ' h-rating' : ''), showAuthor: st.cAuthor !== false, showYear: st.cYear !== false, showRating: st.cRating !== false,
      tgAuthor: () => this.setState({ cAuthor: st.cAuthor === false }), tgYear: () => this.setState({ cYear: st.cYear === false }), tgRating: () => this.setState({ cRating: st.cRating === false }),
      grouped: !!st.groupBy, ungrouped: !st.groupBy, groupOn: this.on({ groupBy: true, ov: null }), groupOff: this.on({ groupBy: false, ov: null }),
      groups: statuses.map((s) => ({ name: s, rows: rowV.filter((r) => r.status === s), n: String(rowV.filter((r) => r.status === s).length) })).filter((x) => x.rows.length),
      sortC: this.cls(['none', 'title', 'year', 'rating'], st.sort || 'none'), setSort: { none: this.on({ sort: null, ov: null }), title: this.on({ sort: 'title', ov: null }), year: this.on({ sort: 'year', ov: null }), rating: this.on({ sort: 'rating', ov: null }) },
      sortTxt: { none: 'Sort', title: 'Title A to Z', year: 'Newest first', rating: 'Best rated' }[st.sort || 'none'],
      fNotDone: !!st.fNotDone, fThesisTag: !!st.fThesisTag, fAfter: !!st.fAfter, tgNotDone: this.toggle('fNotDone'), tgThesisTag: this.toggle('fThesisTag'), tgAfter: this.toggle('fAfter'),
      fTxt: fCount ? fCount + (fCount === 1 ? ' filter' : ' filters') : 'Filter', fOn: fCount ? 'kb-tool on' : 'kb-tool',
      statusOpts: statuses.map((s) => ({ label: s, on: cellRow && cellRow.status === s, pick: () => this.setCell(st.cellFor, s) })), cellTitle: cellRow ? cellRow.title : '',
      dragEnd: () => this.setState({ drag: null, dropCol: null }), dragging: st.drag !== null && st.drag !== undefined,
      dropHint: st.dropCol ? 'Drop to set Status to ' + st.dropCol : 'Drag a card to another column',
      nvName: st.nvName || '', nvType: (e) => this.setState({ nvName: e.target.value }), nvLayC: this.cls(['table', 'kanban', 'list', 'cards'], st.nvLay || 'cards'),
      nvLay: { table: this.on({ nvLay: 'table' }), kanban: this.on({ nvLay: 'kanban' }), list: this.on({ nvLay: 'list' }), cards: this.on({ nvLay: 'cards' }) },
      nvSave: () => { const name = (this.state.nvName || '').trim() || 'My view'; const id = 'v' + Date.now(); const v = Object.assign({}, this.state.views); v[st.base] = (v[st.base] || []).concat([{ id, name, layout: this.state.nvLay || 'cards' }]); this.setState({ views: v, view: id, ov: null, nvName: '' }); this.toastShow('View “' + name + '” saved in ' + B.title); },
      viewRen: () => { this.setState({ ov: null }); this.toastShow('Rename: type a new name in the view tab'); },
      viewDel: () => { const v = Object.assign({}, this.state.views); const list = v[st.base]; if (list.length < 2) { this.setState({ ov: null }); this.toastShow('A database view needs at least one view'); return; } v[st.base] = list.filter((x) => x.id !== vcur.id); this.setState({ views: v, view: v[st.base][0].id, ov: null }); this.toastShow('View “' + vcur.name + '” deleted. The notes stay.'); },
      vName: vcur.name,
      // overlays
      ov: this.flags(['gFilter', 'focus', 'tagMenu', 'tagRen', 'tagMerge', 'tagRm', 'dailySet', 'bFilter', 'bSort', 'bCols', 'bMore', 'cell', 'newView', 'basePick'], st.ov),
      open: ['gFilter', 'focus', 'dailySet', 'bFilter', 'bSort', 'bCols', 'bMore', 'newView', 'basePick'].reduce((o, k) => { o[k] = this.on({ ov: k }); return o; }, {}),
      close: this.on({ ov: null, cellFor: null }),
    };
  }
}

// ---------- CSS ----------
const CSS = `
.kcol{position:absolute;overflow-y:auto;overflow-x:hidden;scrollbar-width:none}.kcol::-webkit-scrollbar{display:none}
.kg-canvas{position:relative;border-radius:28px;background:var(--card);box-shadow:var(--sh-card);overflow:hidden}
.kg-canvas svg{position:absolute;inset:0}
.kg-dots{position:absolute;inset:0;background-image:radial-gradient(circle,var(--sep) 1px,transparent 1.3px);background-size:22px 22px;opacity:.55}
.kg-e{fill:none;stroke:var(--label4);stroke-width:1.3}
.kg-e.hot{stroke:color-mix(in srgb,var(--tint) 70%,transparent);stroke-width:1.8}
.kg-e.miss{stroke-dasharray:3 4}
.lm .kg-n{position:absolute;width:120px;height:62px;display:flex;flex-direction:column;align-items:center;gap:5px;padding-top:12px;background:none;border:0;cursor:pointer;color:var(--label);transition:transform 180ms}
.lm .kg-n:active{transform:scale(.94)}
.lm .kg-n i{display:block;width:18px;height:18px;border-radius:50%;background:var(--tint);box-shadow:0 0 0 3px var(--card),0 1px 4px rgba(10,14,30,.25)}
.lm .kg-n.k-notebook i{border-radius:6px;background:#E8772E}
.lm .kg-n.k-file i{border-radius:4px;background:var(--label3)}
.lm .kg-n.k-daily i{background:#7E9C7A}
.lm .kg-n.k-missing i{background:var(--card);border:1.6px dashed var(--label3);box-shadow:0 0 0 3px var(--card)}
.lm .kg-n.focus{padding-top:4px}
.lm .kg-n.focus i{width:34px;height:34px;box-shadow:0 0 0 4px var(--card),0 0 0 7px color-mix(in srgb,var(--tint) 30%,transparent),0 2px 10px rgba(10,14,30,.25)}
.lm .kg-n.bare span{display:none}
.lm .kg-n span{font:500 12px/14px Inter;letter-spacing:-.1px;text-align:center;max-width:108px;padding:1px 5px;border-radius:6px;background:color-mix(in srgb,var(--card) 86%,transparent)}
.lm .kg-n.focus span{font-weight:700;font-size:13px}
.lm .kg-n.k-missing span{color:var(--label2);font-style:italic}
.kg-legend{display:flex;gap:14px;flex-wrap:wrap;font:500 12px Inter;color:var(--label2)}
.kg-legend b{display:inline-block;width:10px;height:10px;border-radius:50%;background:var(--tint);margin-right:5px;vertical-align:-1px}
.kg-legend b.nb{border-radius:3px;background:#E8772E}.kg-legend b.fl{border-radius:2px;background:var(--label3)}.kg-legend b.dy{background:#7E9C7A}.kg-legend b.ms{background:none;border:1.4px dashed var(--label3)}
.km{display:block;padding:12px 14px;border-radius:16px;background:var(--card);margin-bottom:8px;color:var(--label);text-decoration:none}
.km b{display:flex;align-items:center;gap:8px;font:600 15px/20px Inter;letter-spacing:-.15px}
.km small{display:block;font:500 12px/16px Inter;color:var(--label2);margin-top:1px}
.km q{display:block;quotes:none;font:400 14px/20px 'Source Serif 4',Georgia,serif;color:var(--label);margin-top:6px}
.kd{width:10px;height:10px;border-radius:50%;background:var(--tint);flex:none}.kd.k-notebook{border-radius:3px;background:#E8772E}.kd.k-file{border-radius:2px;background:var(--label3)}.kd.k-daily{background:#7E9C7A}.kd.k-missing{background:none;border:1.4px dashed var(--label3)}
.km-row{display:flex;align-items:center;gap:10px}
.lm .kg-tag{display:flex;align-items:center;gap:10px;width:100%;height:48px;padding:0 6px 0 14px;border-radius:14px;background:none;border:0;color:var(--label);font:600 15px Inter;letter-spacing:-.15px;text-align:left;cursor:pointer}
.lm .kg-tag.d1{padding-left:38px;font-weight:500}
.lm .kg-tag.on{background:var(--tint-soft);color:var(--tint-text)}
.lm .kg-tag .grow{flex:1;min-width:0}
.lm .kg-tag .num{font:500 14px Inter;color:var(--label2)}
.kd-cal{display:grid;grid-template-columns:repeat(7,1fr);gap:4px}
.kd-wd{font:600 11px Inter;color:var(--label3);text-align:center;letter-spacing:.04em;padding-bottom:4px}
.lm .kd-day{position:relative;height:44px;border-radius:12px;background:none;border:0;font:500 15px Inter;color:var(--label);cursor:pointer}
.lm .kd-day.blank{pointer-events:none}
.lm .kd-day.has::after{content:"";position:absolute;left:50%;bottom:6px;width:5px;height:5px;margin-left:-2.5px;border-radius:50%;background:var(--tint)}
.lm .kd-day.today{color:var(--tint-text);font-weight:700}
.lm .kd-day.on{background:var(--label);color:var(--bg)}
.lm .kd-day.on.has::after{background:var(--bg)}
.kd-line{display:flex;gap:10px;align-items:flex-start;font:400 16px/23px 'Source Serif 4',Georgia,serif;margin:0 0 8px}
.kd-txt{font:400 16px/23px 'Source Serif 4',Georgia,serif;margin:0 0 10px}
.kd-box{flex:none;width:18px;height:18px;border-radius:6px;border:1.6px solid var(--label3);margin-top:3px;display:flex;align-items:center;justify-content:center}
.kd-box.x{background:var(--tint);border-color:var(--tint);color:#fff}
.kd-line s{color:var(--label2)}
.wl{color:var(--tint-text);text-decoration:none;font-weight:500}
.lm .kb-tool{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border-radius:999px;background:var(--fill);border:0;font:600 13.5px Inter;color:var(--label);white-space:nowrap;cursor:pointer}
.lm .kb-tool.on{background:var(--tint-soft);color:var(--tint-text)}
.kb-table{background:var(--card);border-radius:18px;overflow:hidden;font:400 14px/19px Inter}
.kb-tr{display:flex;align-items:center;gap:12px;min-height:46px;padding:6px 14px;border-bottom:.5px solid var(--sep)}
.kb-tr:last-child{border-bottom:0}
.kb-tr>.t{flex:1;min-width:0;font-weight:600;letter-spacing:-.1px}
.kb-tr>.t small{display:block;font:500 12px Inter}
.kb-tr .c-author{width:190px;flex:none}.kb-tr .c-year{width:48px;flex:none}.kb-tr .c-status{width:136px;flex:none}.kb-tr .c-rating{width:86px;flex:none}.kb-tr .c-words{width:70px;flex:none;text-align:right}
.kb-th{min-height:36px;background:var(--card2);font:600 12px Inter;color:var(--label2)}
.kb-th>.t{font-weight:600;letter-spacing:0}
.h-author .c-author,.h-year .c-year,.h-rating .c-rating{display:none}
.kb-grp{background:var(--bg2);font:700 12px Inter;color:var(--label2);letter-spacing:.03em;padding:8px 14px;border-bottom:.5px solid var(--sep)}
.lm .kb-pill{display:inline-flex;align-items:center;gap:4px;height:28px;padding:0 10px;border-radius:999px;border:0;font:600 12.5px Inter;white-space:nowrap;cursor:pointer;background:var(--fill);color:var(--label)}
.lm .kb-pill.s-reading,.lm .kb-pill.s-draft{background:var(--tint-soft);color:var(--tint-text)}
.lm .kb-pill.s-done{background:color-mix(in srgb,#2E9E6A 16%,transparent);color:#1F7A50}
[data-theme=dark] .kb-pill.s-done{color:#6FD3A0}
.lm .kb-pill.s-toread,.lm .kb-pill.s-outline{background:color-mix(in srgb,#E3AE2A 22%,transparent);color:#7A5800}
[data-theme=dark] .kb-pill.s-toread,[data-theme=dark] .kb-pill.s-outline{color:#F0C860}
.kb-stars{color:#D99A1E;letter-spacing:1px}.kb-stars i{font-style:normal;color:var(--label4)}
.kb-cols{display:flex;gap:12px;align-items:flex-start}
.kb-col{flex:none;border-radius:20px;background:var(--fill3);padding:10px;transition:background-color 160ms,box-shadow 160ms}
.kb-col.drop{background:var(--tint-soft);box-shadow:inset 0 0 0 2px var(--tint)}
.kb-col h3{display:flex;justify-content:space-between;font:700 14px Inter;margin:2px 4px 10px}
.kb-col h3 span{color:var(--label2);font-weight:500}
.kb-card{display:block;width:100%;text-align:left;padding:10px 12px;border-radius:14px;background:var(--card);box-shadow:var(--sh-tile);margin-bottom:8px;border:0;color:var(--label);cursor:grab;touch-action:none;user-select:none}
.kb-card.dragging{opacity:.55;transform:rotate(-1.5deg) scale(1.02)}
.kb-card b{display:block;font:600 14px/18px Inter;letter-spacing:-.1px}
.kb-card small{display:block;font:500 12px/16px Inter;color:var(--label2);margin-top:2px}
.lm .kb-add{display:flex;align-items:center;gap:6px;height:40px;width:100%;padding:0 8px;border:0;background:none;color:var(--tint-text);font:600 14px Inter;cursor:pointer}
.kb-gal{display:grid;gap:12px}
.kb-gcard{border-radius:18px;background:var(--card);box-shadow:var(--sh-tile);overflow:hidden}
.kb-cover{height:84px;display:flex;align-items:flex-end;padding:10px 12px;font:700 13px/16px 'Source Serif 4',Georgia,serif;color:#fff}
.kb-gcard div.m{padding:10px 12px 12px}
.kb-gcard b{display:block;font:600 14px/18px Inter;letter-spacing:-.1px}
.kb-gcard small{display:block;font:500 12px/16px Inter;color:var(--label2);margin:2px 0 8px}
.kb-li{display:flex;align-items:center;gap:12px;min-height:56px;padding:8px 14px;border-bottom:.5px solid var(--sep)}
.kb-li:last-child{border-bottom:0}
.kb-li span.grow{flex:1;min-width:0}
.kb-li b{display:block;font:600 15px/20px Inter;letter-spacing:-.15px}
.kb-li small{display:block;font:500 12.5px/16px Inter;color:var(--label2)}
.kh-hero{border-radius:28px;background:var(--card);box-shadow:var(--sh-card);padding:22px 24px}
.kh-hero .t-over{color:var(--tint-text)}
.kh-sum{font:500 13px Inter;color:var(--label2)}
.ktabs{display:inline-flex}
.lm .k-focusbtn{display:inline-flex;align-items:center;gap:6px;height:36px;padding:0 12px;border-radius:999px;background:var(--fill);border:0;font:600 14px Inter;color:var(--label);cursor:pointer;max-width:260px}
`;

// ---------- markup ----------
// Links must be static: one <a> per possible Area, shown by a flag on the item.
const AREA_SET = ['Markdown', 'Notebook', 'PDF', 'Voice', 'Whiteboard', 'Slides', 'Scan', 'Study'];
let DEV = 'ipad';
const alink = (pre, inner, cls, style = '') => AREA_SET.map((a) => `<sc-if value="{{ ${pre}.${a} }}" hint-placeholder-val="{{ ${a === 'Markdown'} }}"><a class="${cls}" style="${style}" href="/${DEV}/${a}.dc.html">${inner}</a></sc-if>`).join('');
const legend = `<div class="kg-legend"><span><b></b>Note</span><span><b class="nb"></b>Notebook</span><span><b class="fl"></b>File</span><span><b class="dy"></b>Daily note</span><span><b class="ms"></b>Missing</span></div>`;
function graphCanvas(W, H) {
  return `<div class="kg-canvas" style="width:${W}px;height:${H}px"><div class="kg-dots"></div>
${when('gRun', `<div class="anim-fade" style="position:absolute;inset:0"><svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" aria-hidden="true">${each('gEdges', 'e', `<path class="{{ e.cls }}" sc-camel-d="{{ e.d }}"></path>`, 8)}</svg>
${each('gNodes', 'n', `<button class="{{ n.cls }}" style="{{ n.style }}" onClick="{{ n.pick }}" aria-label="{{ n.aria }}"><i></i><span>{{ n.label }}</span></button>`, 8)}</div>`, true)}</div>`;
}
const focusBtn = `<button class="k-focusbtn" onClick="{{ open.focus }}" aria-label="Choose the note at the centre">${icon('target', 16)}<span class="ellip">{{ focusTitle }}</span>${icon('chevDown', 14, { sw: 2.2 })}</button>`;
const filterBtn = `<button class="kb-tool" aria-label="Graph filters" onClick="{{ open.gFilter }}">${icon('filter', 16)}<span>{{ depthTxt }}</span>${when('gFiltered', `<span class="badge" style="margin-left:2px">{{ gFilterTxt }}</span>`)}</button>`;

function mentionsBody() {
  return `<div class="list-label" style="padding:4px 6px 8px;display:flex;justify-content:space-between"><span>Linked mentions · {{ linkedN }}</span></div>
${when('linkedAny', each('linked', 'l', alink('l.href', `<b><span class="{{ l.cls }}"></span><span class="ellip">{{ l.title }}</span></b><small>{{ l.sub }}</small><q>{{ l.pre }}<span class="wl">{{ l.lk }}</span>{{ l.post }}</q>`, 'km'), 3))}
${when('linkedNone', `<div class="km sec" style="font:500 14px Inter">No other note links here yet.</div>`)}
<div class="list-label" style="padding:14px 6px 8px;display:flex;justify-content:space-between;align-items:center"><span>Unlinked mentions · {{ unlN }}</span>${when('unlAny', `<button class="btn btn-plain btn-s" onClick="{{ linkAll }}" style="height:32px">Link all</button>`)}</div>
${when('unlAny', each('unl', 'u', `<div class="km"><div class="km-row"><span style="flex:1;min-width:0"><b>{{ u.title }}</b><small>{{ u.sub }}</small></span><button class="btn btn-tinted btn-s" onClick="{{ u.link }}" aria-label="Link this mention">${icon('link', 14)}Link</button></div><q>{{ u.pre }}<span class="wl">{{ u.lk }}</span>{{ u.post }}</q></div>`, 2))}
${when('unlNone', `<div class="km sec" style="font:500 14px Inter">The title is not written anywhere without a link.</div>`)}`;
}

function focusCard(dev) {
  return `<div class="card" style="padding:16px 18px;border-radius:22px;margin-bottom:14px">
<div class="t-over sec" style="margin-bottom:4px">Centre of the graph</div>
<div style="font:700 19px/24px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.3px">{{ focusTitle }}</div><div class="sec" style="font:500 13px Inter;margin-top:2px">{{ focusWhere }}</div>
${alink('focusHref', `${icon('note', 15)}Open`, 'btn btn-gray btn-s', 'margin-top:12px')}
${when('focusMissing', `<button class="btn btn-tinted btn-s" style="margin-top:12px" onClick="{{ close }}">${icon('plus', 15)}Create this note</button>`)}</div>`;
}

const tagList = (dev) => `<div class="list" style="padding:6px">${each('tags', 't', `<div style="display:flex;align-items:center"><button class="{{ t.cls }}" onClick="{{ t.pick }}" aria-label="{{ t.name }}, {{ t.count }} items">${icon('hash', 18)}<span class="grow ellip">{{ t.short }}</span><span class="num">{{ t.count }}</span>${dev === 'iphone' ? icon('chevRight', 16, { color: 'var(--label3)' }) : ''}</button>${dev === 'ipad' ? `<button class="gbtn" style="width:40px;height:40px;flex:none" onClick="{{ t.more }}" aria-label="Actions for {{ t.name }}">${icon('more', 18)}</button>` : ''}</div>`, 6)}</div>
<div class="list-foot sec">Nested tags like #physics/thermo count toward #physics. Search finds them with tag:physics.</div>`;

const tagItemsList = () => `<div class="list">${each('tagItems', 'it', alink('it.href', `<span class="row-main"><span class="row-title" style="display:block">{{ it.title }}</span><span class="row-sub">{{ it.sub }}</span></span><span class="row-chev">${icon('chevRight', 16)}</span>`, 'row'), 4)}</div>`;

function dailyHero(dev) {
  const ip = dev === 'ipad';
  return `<div class="kh-hero" style="${ip ? '' : 'padding:20px'}">
<div class="t-over">Today’s note</div>
<div style="font:700 ${ip ? 26 : 22}px/1.2 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.5px;margin:4px 0 6px">Tuesday 9 December</div>
${when('todayMissing', `<div class="kh-sum" style="margin-bottom:14px">No note for today yet. It uses the Daily template and is saved in Journal › Daily.</div>
<div style="display:flex;gap:10px;flex-wrap:wrap"><button class="btn btn-filled" onClick="{{ makeToday }}">${icon('plus', 17, { sw: 2.2 })}Create today’s note</button>${ip ? `<button class="btn btn-gray" onClick="{{ open.dailySet }}" aria-label="Daily note settings">${icon('gear', 17)}Settings</button>` : `<button class="btn btn-gray" onClick="{{ go.daily }}">${icon('calendar', 17)}Calendar</button>`}</div>`, true)}
${when('todayMade', `<div class="kh-sum anim-fade" style="margin-bottom:14px">Created from the Daily template · Journal › Daily</div>
<div style="display:flex;gap:10px;flex-wrap:wrap" class="anim-fade"><a class="btn btn-filled" href="${S.href(dev, 'Markdown')}">${icon('note', 17)}Open today’s note</a>${ip ? `<button class="btn btn-gray" onClick="{{ open.dailySet }}" aria-label="Daily note settings">${icon('gear', 17)}Settings</button>` : `<button class="btn btn-gray" onClick="{{ go.daily }}">${icon('calendar', 17)}Calendar</button>`}</div>`)}</div>`;
}

function calendar() {
  return `<div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:10px"><div style="font:700 18px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.3px">{{ monthLabel }}</div>
<div style="display:flex;gap:4px">${when('isDec', `<button class="gbtn" onClick="{{ prevMonth }}" aria-label="Previous month">${icon('chevLeft', 20)}</button>`, true)}${when('isNov', `<button class="gbtn" onClick="{{ nextMonth }}" aria-label="Next month">${icon('chevRight', 20)}</button>`)}</div></div>
<div class="kd-cal">${['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'].map((d) => `<div class="kd-wd">${d}</div>`).join('')}${each('days', 'd', `<button class="{{ d.cls }}" onClick="{{ d.pick }}" aria-label="{{ d.aria }}">{{ d.n }}</button>`, 31)}</div>
<div class="sec" style="font:500 12.5px Inter;margin-top:10px;display:flex;align-items:center;gap:6px"><span style="width:5px;height:5px;border-radius:50%;background:var(--tint);display:inline-block"></span>Days with a daily note</div>`;
}

function dayPreview(dev) {
  return `<div class="card" style="padding:18px 20px;border-radius:22px">
<div style="display:flex;align-items:center;gap:6px;margin-bottom:10px"><button class="gbtn" onClick="{{ prevDay }}" aria-label="Previous day">${icon('chevLeft', 20)}</button><div style="flex:1;text-align:center;font:700 16px Inter;letter-spacing:-.2px">{{ dayLabel }}</div><button class="gbtn" onClick="{{ nextDay }}" aria-label="Next day">${icon('chevRight', 20)}</button></div>
${when('dayHas', `<div class="anim-fade">${each('dnLines', 'l', `<sc-if value="{{ l.isT }}" hint-placeholder-val="{{ true }}"><p class="kd-txt">{{ l.a }}<sc-if value="{{ l.hasLink }}" hint-placeholder-val="{{ false }}"><a class="wl" href="${S.href(dev, 'Markdown')}">{{ l.link }}</a></sc-if>{{ l.b }}</p></sc-if><sc-if value="{{ l.isX }}" hint-placeholder-val="{{ false }}"><p class="kd-line"><span class="kd-box x">${icon('check', 12, { sw: 2.6 })}</span><s>{{ l.a }}</s></p></sc-if><sc-if value="{{ l.isO }}" hint-placeholder-val="{{ false }}"><p class="kd-line"><span class="kd-box"></span>{{ l.a }}</p></sc-if>`, 3)}
<a class="btn btn-gray btn-s" style="margin-top:6px" href="${S.href(dev, 'Markdown')}">${icon('note', 15)}Open note</a></div>`, true)}
${when('dayEmpty', `<div class="sec" style="font:500 14px/20px Inter;text-align:center;padding:14px 0 6px">No daily note for this day.</div>
${when('dayIsToday', `<div style="text-align:center"><button class="btn btn-tinted btn-s" onClick="{{ makeToday }}">${icon('plus', 15)}Create today’s note</button></div>`)}${when('canMakeDay', `<div style="text-align:center"><button class="btn btn-gray btn-s" onClick="{{ makeDay }}">${icon('plus', 15)}Create a note for this day</button></div>`)}`)}</div>`;
}

// Database view: toolbar, views, and four layouts.
function baseTools(dev) {
  const ip = dev === 'ipad';
  return `<div style="display:flex;gap:8px;align-items:center;flex-wrap:${ip ? 'nowrap' : 'wrap'};margin-bottom:12px">
<div style="position:relative;${ip ? 'flex:1;min-width:180px' : 'flex:0 0 100%'}">${icon('search', 16, { color: 'var(--label3)', style: 'position:absolute;left:12px;top:11px' })}<input class="input" style="width:100%;height:38px;padding-left:34px" aria-label="Search in this view" placeholder="Search in this view" value="{{ bq }}" onInput="{{ bqIn }}"></div>
${when('isReading', `<button class="{{ fOn }}" onClick="{{ open.bFilter }}">${icon('filter', 16)}{{ fTxt }}</button><button class="kb-tool" onClick="{{ open.bSort }}">${icon('sort', 16)}{{ sortTxt }}</button>`, true)}
${when('lay.table', `<button class="kb-tool" onClick="{{ open.bCols }}" aria-label="Columns and grouping">${icon('columns', 16)}${ip ? 'Columns' : ''}</button>`, true)}
<button class="kb-tool" onClick="{{ open.bMore }}" aria-label="View options" style="width:36px;padding:0;justify-content:center">${icon('more', 16)}</button></div>`;
}
function viewChips() {
  return `<div style="display:flex;gap:8px;overflow-x:auto;scrollbar-width:none;margin-bottom:12px;padding-bottom:2px">${each('views', 'v', `<button class="{{ v.cls }}" onClick="{{ v.pick }}">{{ v.name }}</button>`, 4)}<button class="chip chip-s" onClick="{{ open.newView }}" aria-label="New view">${icon('plus', 14, { sw: 2.2 })}View</button></div>`;
}
function baseLayouts(dev) {
  const ip = dev === 'ipad';
  const statusCell = `<button class="{{ r.pill }}" onClick="{{ r.edit }}" aria-label="Status {{ r.status }}, change">{{ r.status }}</button>`;
  const rowReading = ip
    ? `<div class="kb-tr"><span class="t ellip">{{ r.title }}</span><span class="c-author sec ellip">{{ r.author }}</span><span class="c-year num sec">{{ r.year }}</span><span class="c-status">${statusCell}</span><span class="c-rating kb-stars">{{ r.stars }}<i>{{ r.starsOff }}</i></span></div>`
    : `<div class="kb-tr"><span class="t"><span class="ellip" style="display:block">{{ r.title }}</span><small class="sec ellip">{{ r.author }}</small></span><span class="c-status" style="text-align:right">${statusCell}</span></div>`;
  const headReading = ip
    ? `<div class="kb-tr kb-th"><span class="t">Title</span><span class="c-author">Author</span><span class="c-year">Year</span><span class="c-status">Status</span><span class="c-rating">Rating</span></div>`
    : `<div class="kb-tr kb-th"><span class="t">Title</span><span class="c-status" style="text-align:right">Status</span></div>`;
  const rowCh = `<div class="kb-tr"><span class="t">{{ r.title }}</span><span class="c-status">${statusCell}</span><span class="c-words num sec">{{ r.words }}</span></div>`;
  const table = `${when('isReading', `<div class="kb-table {{ colCls }}">${headReading}
${when('ungrouped', each('rows', 'r', rowReading, 8), true)}
${when('grouped', each('groups', 'gr', `<div class="kb-grp">{{ gr.name }} · {{ gr.n }}</div>${each('gr.rows', 'r', rowReading, 3)}`, 3))}</div>`, true)}
${when('isChapters', `<div class="kb-table"><div class="kb-tr kb-th"><span class="t">Chapter</span><span class="c-status">Status</span><span class="c-words">Words</span></div>${each('rows', 'r', rowCh, 4)}</div>`)}`;
  const kanban = `<div class="sec" style="font:500 12.5px Inter;margin:-2px 0 10px;display:flex;align-items:center;gap:6px">${icon('drag', 14)}<span>{{ dropHint }}</span></div>
<div class="kb-cols" style="${ip ? '' : 'overflow-x:auto;scrollbar-width:none;padding-bottom:6px'}" onPointerUp="{{ dragEnd }}" onPointerLeave="{{ dragEnd }}">${each('cols', 'c', `<div class="{{ c.cls }}" style="width:${ip ? 250 : 236}px" onPointerEnter="{{ c.enter }}" onPointerUp="{{ c.up }}"><h3>{{ c.name }}<span>{{ c.n }}</span></h3>${each('c.cards', 'r', `<div class="{{ r.dragCls }}" role="button" tabindex="0" onPointerDown="{{ r.down }}" aria-label="{{ r.title }}, status {{ r.status }}. Drag to another column."><b>{{ r.title }}</b><small>{{ r.author }}</small><sc-if value="{{ r.rated }}" hint-placeholder-val="{{ false }}"><small class="kb-stars">{{ r.stars }}<i>{{ r.starsOff }}</i></small></sc-if></div>`, 3)}<button class="kb-add" onClick="{{ c.add }}">${icon('plus', 15, { sw: 2.2 })}New note</button></div>`, 3)}</div>`;
  const cards = `<div class="kb-gal" style="grid-template-columns:repeat(${ip ? 4 : 2},1fr)">${each('rows', 'r', `<div class="kb-gcard"><div class="kb-cover" style="{{ r.cover }}">{{ r.author }}</div><div class="m"><b class="ellip">{{ r.title }}</b><small class="ellip">{{ r.author }} · {{ r.year }}</small>${statusCell}</div></div>`, 6)}</div>`;
  const list = `<div class="list">${each('rows', 'r', `<div class="kb-li"><span class="grow"><b class="ellip">{{ r.title }}</b><small class="ellip">{{ r.author }} · {{ r.year }}</small></span>${statusCell}</div>`, 6)}</div>`;
  return `${when('anyRows', `${when('lay.table', table, true)}${when('lay.kanban', kanban)}${when('lay.cards', cards)}${when('lay.list', list)}
<div class="sec" style="font:500 13px Inter;padding:12px 4px 0">{{ summary }}</div>`, true)}
${when('noRows', `<div class="empty" style="padding:56px 20px">${S.emptyArt('search', 90)}<div class="empty-title" style="font-size:19px">No notes match</div><div class="empty-body">Change the search or the filters of this view.</div><div class="empty-actions"><button class="btn btn-gray" onClick="{{ clearAll }}">Clear search and filters</button></div></div>`)}`;
}

function overlays(dev) {
  const ip = dev === 'ipad';
  const sh = (o) => S.sheet(Object.assign({ device: dev, onDismiss: 'close' }, o));
  const pad = ip ? 'padding:4px 20px 24px' : 'padding:4px 16px 30px';
  const gFilter = sh({ title: 'Graph filters', detent: 'large', leading: { label: 'Reset', onClick: 'gReset' }, trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">
<div class="list-label">Depth</div><div class="seg"><button class="{{ depthC.1 }}" onClick="{{ setDepth.1 }}">1 step</button><button class="{{ depthC.2 }}" onClick="{{ setDepth.2 }}">2 steps</button><button class="{{ depthC.3 }}" onClick="{{ setDepth.3 }}">3 steps</button></div>
${group('Show', [sw('Missing notes', 'fMissing', 'tgMissing', 'Links to notes that do not exist yet'), sw('Daily notes', 'fDaily', 'tgDaily'), sw('Notebooks and handwriting pages', 'fInk', 'tgInk'), sw('PDFs and files', 'fFiles', 'tgFiles', 'Also recordings and scans')])}
<div class="list-label">Folder</div><div style="display:flex;gap:8px;flex-wrap:wrap"><button class="chip {{ fFolderC.all }}" onClick="{{ setFolder.all }}">All folders</button><button class="chip {{ fFolderC.thesis }}" onClick="{{ setFolder.thesis }}">Thesis</button><button class="chip {{ fFolderC.physics }}" onClick="{{ setFolder.physics }}">Physics 201</button><button class="chip {{ fFolderC.journal }}" onClick="{{ setFolder.journal }}">Journal</button></div>
<div class="list-label">Tag</div><div style="display:flex;gap:8px;flex-wrap:wrap"><button class="chip {{ fTagC.all }}" onClick="{{ setFTag.all }}">Any tag</button><button class="chip {{ fTagC.thesis }}" onClick="{{ setFTag.thesis }}">#thesis</button><button class="chip {{ fTagC.physics }}" onClick="{{ setFTag.physics }}">#physics</button></div>
<div class="list-foot sec" style="padding-top:14px">Shows up to 300 notes. The graph is laid out on this device.</div></div>` });
  const focusMenu = `<div class="menu anim-pop" role="menu" style="--origin:top left;${ip ? 'left:330px;top:146px' : 'left:16px;top:160px'};z-index:90;width:300px"><div class="menu-head">Show the graph of</div>${each('focusPick', 'p', `<button class="menu-item" onClick="{{ p.pick }}"><span class="mi-check"><sc-if value="{{ p.on }}" hint-placeholder-val="{{ false }}">${icon('check', 16, { sw: 2.2 })}</sc-if></span><span class="grow">{{ p.label }}</span></button>`, 4)}</div>`;
  const tagMenu = S.menu({ style: 'left:520px;top:200px;z-index:90;width:260px', items: [{ label: 'Rename…', icon: 'rename', onClick: 'renOpen' }, { label: 'Merge into…', icon: 'move', onClick: 'mergeOpen' }, { label: 'Show in graph', icon: 'graph', onClick: 'tagInGraph' }, { label: 'Search this tag', icon: 'search', href: S.href(dev, 'Search') }, { sep: true }, { label: 'Remove from all notes', icon: 'trash', danger: true, onClick: 'rmOpen' }] });
  const tagRen = sh({ title: 'Rename tag', detent: 'small', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Rename', bold: true, onClick: 'renSave' }, body: `<div style="${pad}"><input class="input" style="width:100%" aria-label="Tag name" value="{{ renIn }}" onInput="{{ renType }}"><div class="list-foot sec" style="padding:10px 4px 0">Every note with this tag is updated. Nested tags keep their place under it.</div></div>` });
  const tagMerge = sh({ title: 'Merge into', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="${pad}"><div class="list-foot sec" style="padding:0 4px 10px">{{ tagName }} is replaced by the tag you pick, in every note.</div><div class="list">${each('mergeTargets', 't', `<button class="row" onClick="{{ t.go }}"><span class="row-main"><span class="row-title">{{ t.name }}</span></span><span class="row-value">{{ t.count }}</span></button>`, 4)}</div></div>` });
  const tagRm = `<div class="scrim anim-scrim"></div><div class="alert anim-alert" role="alertdialog" aria-label="Remove tag"><div class="alert-title">{{ rmTitle }}</div><div class="alert-msg">{{ rmMsg }}</div><div class="alert-actions"><button class="btn btn-gray" onClick="{{ close }}">Cancel</button><button class="btn btn-danger-filled" onClick="{{ rmGo }}">Remove</button></div></div>`;
  const dailySet = sh({ title: 'Daily notes', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">
${group('', [S.listRow({ title: 'Folder', value: 'Journal › Daily', chevron: true }), S.listRow({ title: 'Template', value: 'Daily', chevron: true, href: S.href(dev, 'Markdown') })])}
<div class="list-label">File name</div><div class="seg"><button class="{{ fmtC.iso }}" onClick="{{ setFmt.iso }}">YYYY-MM-DD</button><button class="{{ fmtC.long }}" onClick="{{ setFmt.long }}">Long date</button><button class="{{ fmtC.dmy }}" onClick="{{ setFmt.dmy }}">DD-MM-YYYY</button></div>
<div class="list-foot sec">Today’s note is named “{{ fmtPrev }}”.</div>
${group('', [sw('Open today’s note at launch', 'launchOpen', 'tgLaunch')], 'Daily notes sync like every other note.')}</div>` });
  const bFilter = sh({ title: 'Filters', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${group('Show notes where', [sw('Status is not Done', 'fNotDone', 'tgNotDone'), sw('Tags has #thesis', 'fThesisTag', 'tgThesisTag'), sw('Year is 2010 or later', 'fAfter', 'tgAfter')], 'Filters are saved with this view.')}</div>` });
  const bSort = S.menu({ style: (ip ? 'right:150px;top:150px' : 'right:16px;top:230px') + ';z-index:90;width:240px', items: [{ head: 'Sort by' }, { label: 'As in the file', check: 'sortC.none', onClick: 'setSort.none' }, { label: 'Title A to Z', check: 'sortC.title', onClick: 'setSort.title' }, { label: 'Newest first', check: 'sortC.year', onClick: 'setSort.year' }, { label: 'Best rated', check: 'sortC.rating', onClick: 'setSort.rating' }] });
  const bCols = S.menu({ style: (ip ? 'right:60px;top:150px' : 'right:16px;top:230px') + ';z-index:90;width:250px', items: [{ head: 'Columns' }, { label: 'Author', check: 'showAuthor', onClick: 'tgAuthor' }, { label: 'Year', check: 'showYear', onClick: 'tgYear' }, { label: 'Rating', check: 'showRating', onClick: 'tgRating' }, { sep: true }, { head: 'Group by' }, { label: 'No grouping', check: 'ungrouped', onClick: 'groupOff' }, { label: 'Status', check: 'grouped', onClick: 'groupOn' }] });
  const bMore = S.menu({ style: (ip ? 'right:24px;top:150px' : 'right:16px;top:230px') + ';z-index:90;width:250px', items: [{ label: 'New view…', icon: 'plus', onClick: 'open.newView' }, { label: 'Rename view', icon: 'rename', onClick: 'viewRen' }, { label: 'Share', icon: 'share', href: S.href(dev, 'Share') }, { sep: true }, { label: 'Delete view', icon: 'trash', danger: true, onClick: 'viewDel' }] });
  const cell = sh({ title: 'Status', detent: 'small', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="${pad}"><div class="list-foot sec" style="padding:0 4px 10px">{{ cellTitle }}</div><div class="list">${each('statusOpts', 'o', `<button class="row" onClick="{{ o.pick }}"><span class="row-main"><span class="row-title">{{ o.label }}</span></span><sc-if value="{{ o.on }}" hint-placeholder-val="{{ false }}"><span class="tint">${icon('check', 18, { sw: 2.2 })}</span></sc-if></button>`, 3)}</div><div class="list-foot sec">Saved as the note’s status property.</div></div>` });
  const newView = sh({ title: 'New view', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'nvSave' }, body: `<div style="${pad}"><input class="input" style="width:100%" aria-label="View name" placeholder="Shelf for the bus" value="{{ nvName }}" onInput="{{ nvType }}">
<div class="list-label">Layout</div><div class="seg"><button class="{{ nvLayC.table }}" onClick="{{ nvLay.table }}">${icon('table', 15)}Table</button><button class="{{ nvLayC.kanban }}" onClick="{{ nvLay.kanban }}">${icon('kanban', 15)}Board</button><button class="{{ nvLayC.list }}" onClick="{{ nvLay.list }}">${icon('list', 15)}List</button><button class="{{ nvLayC.cards }}" onClick="{{ nvLay.cards }}">${icon('grid', 15)}Cards</button></div>
<div class="list-foot sec">The view keeps its own filters, sort and columns. It is saved in the .base file next to the notes.</div></div>` });
  const basePick = S.menu({ style: (ip ? 'left:330px;top:150px' : 'left:16px;top:160px') + ';z-index:90;width:270px', items: [{ head: 'Database views' }, { label: 'Reading log', value: '23', check: 'isReading', onClick: 'setBase.reading' }, { label: 'Thesis chapters', value: '4', check: 'isChapters', onClick: 'setBase.chapters' }] });
  return [
    when('ov.gFilter', gFilter), when('ov.focus', catcher('close', 85) + focusMenu), when('ov.tagMenu', catcher('close', 85) + tagMenu), when('ov.tagRen', tagRen), when('ov.tagMerge', tagMerge), when('ov.tagRm', tagRm),
    when('ov.dailySet', dailySet), when('ov.bFilter', bFilter), when('ov.bSort', catcher('close', 85) + bSort), when('ov.bCols', catcher('close', 85) + bCols), when('ov.bMore', catcher('close', 85) + bMore),
    when('ov.cell', cell), when('ov.newView', newView), when('ov.basePick', catcher('close', 85) + basePick),
  ].join('\n');
}

// ---------- iPad ----------
function ipadBody() {
  const tabs = `<div class="seg ktabs" style="width:460px"><button class="{{ tabC.graph }}" onClick="{{ setTab.graph }}">${icon('graph', 16)}Graph</button><button class="{{ tabC.tags }}" onClick="{{ setTab.tags }}">${icon('tag', 16)}Tags</button><button class="{{ tabC.daily }}" onClick="{{ setTab.daily }}">${icon('calendar', 16)}Daily notes</button><button class="{{ tabC.base }}" onClick="{{ setTab.base }}">${icon('base', 16)}Databases</button></div>`;
  const head = `<div style="position:absolute;left:304px;top:26px;right:24px;display:flex;align-items:center;justify-content:space-between;z-index:10"><h1 style="font:700 30px/36px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.6px;margin:0">Knowledge</h1>${tabs}</div>`;
  const graph = `<div class="anim-fade" style="position:absolute;left:304px;top:88px;right:24px;bottom:20px">
<div style="position:absolute;left:0;top:0;width:560px;display:flex;align-items:center;gap:8px;height:40px">${focusBtn}<span style="flex:1"></span>${filterBtn}</div>
<div style="position:absolute;left:0;top:52px">${graphCanvas(560, 590)}</div>
<div style="position:absolute;left:8px;top:656px">${legend}</div>
<div class="kcol" style="left:580px;right:0;top:0;bottom:0;padding-bottom:20px">${focusCard('ipad')}${mentionsBody()}</div></div>`;
  const tags = `<div class="anim-fade" style="position:absolute;left:304px;top:88px;right:24px;bottom:20px">
<div class="kcol" style="left:0;width:340px;top:0;bottom:0">${tagList('ipad')}</div>
<div class="kcol" style="left:364px;right:0;top:0;bottom:0"><div style="display:flex;align-items:center;justify-content:space-between;margin:6px 4px 12px"><div><div style="font:700 24px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.4px">{{ tagName }}</div><div class="sec" style="font:500 13px Inter">{{ tagCount }}</div></div>
<div style="display:flex;gap:8px"><button class="btn btn-gray btn-s" onClick="{{ tagInGraph }}">${icon('graph', 15)}Show in graph</button><button class="btn btn-gray btn-s" onClick="{{ renOpen }}">${icon('rename', 15)}Rename</button></div></div>${tagItemsList()}</div></div>`;
  const daily = `<div class="anim-fade" style="position:absolute;left:304px;top:88px;right:24px;bottom:20px">
<div class="kcol" style="left:0;width:420px;top:0;bottom:0">${dailyHero('ipad')}<div class="card" style="padding:18px 18px 16px;border-radius:22px;margin-top:16px">${calendar()}</div></div>
<div class="kcol" style="left:444px;right:0;top:0;bottom:0">${dayPreview('ipad')}</div></div>`;
  const base = `<div class="anim-fade" style="position:absolute;left:304px;top:88px;right:24px;bottom:20px">
<div style="display:flex;align-items:center;gap:10px;margin-bottom:12px"><button class="k-focusbtn" onClick="{{ open.basePick }}" aria-label="Choose a database view">${icon('base', 16)}<span>{{ baseTitle }}</span>${icon('chevDown', 14, { sw: 2.2 })}</button><span class="sec" style="font:500 13px Inter">{{ baseWhere }}</span></div>
${viewChips()}${baseTools('ipad')}<div class="kcol" style="left:0;right:0;top:150px;bottom:0;padding-bottom:20px">${baseLayouts('ipad')}</div></div>`;
  return `${S.statusBar('ipad')}${S.sidebarEcho()}${S.ipadSidebar({ active: 'knowledge' })}${head}
${when('tab.graph', graph, true)}${when('tab.tags', tags)}${when('tab.daily', daily)}${when('tab.base', base)}
${overlays('ipad')}${toastSlot(40)}`;
}

// ---------- iPhone ----------
function iphoneBody() {
  const bg = `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div>`;
  const hub = `${bg}${S.iphoneNavBar({ large: true, title: 'Knowledge', leading: [{ icon: 'back', label: 'Notes', href: S.href('iphone', 'Library') }] })}
<div class="kcol anim-page" style="left:16px;right:16px;top:170px;bottom:0;padding-bottom:120px">${dailyHero('iphone')}
${group('Explore', [S.listRow({ icon: 'graph', iconBg: '#1F5EFF', title: 'Graph', sub: 'Around {{ focusTitle }}', chevron: true, onClick: 'go.graph' }), S.listRow({ icon: 'link', iconBg: '#5E5CE6', title: 'Linked and unlinked mentions', sub: '{{ linkedN }} linked · {{ unlN }} unlinked', chevron: true, onClick: 'go.mentions' }), S.listRow({ icon: 'calendar', iconBg: '#7E9C7A', title: 'Daily notes', sub: 'Calendar of every day', chevron: true, onClick: 'go.daily' }), S.listRow({ icon: 'tag', iconBg: '#E8772E', title: 'Tags', value: '8', chevron: true, onClick: 'go.tags' })])}
${group('Database views', [S.listRow({ icon: 'base', iconBg: '#2F6FDB', title: 'Reading log', sub: 'Journal · 23 notes', chevron: true, onClick: 'go.reading' }), S.listRow({ icon: 'base', iconBg: '#2F6FDB', title: 'Thesis chapters', sub: 'Thesis › Chapters · 4 notes', chevron: true, onClick: 'go.chapters' })], 'Create one from New › New database view in any folder.')}</div>
<div class="tabbar-fade"></div>${S.iphoneTabBar({ active: 'notes' })}`;
  const nav = (title, sub, trailing) => S.iphoneNavBar({ title, sub, leading: [{ icon: 'back', label: 'Back', onClick: 'back' }], trailing: trailing || [] });
  const graph = `${bg}${nav('Graph', '{{ gCount }}', [{ icon: 'filter', label: 'Graph filters', onClick: 'open.gFilter' }])}
<div class="kcol anim-page" style="left:16px;right:16px;top:110px;bottom:0;padding-bottom:40px"><div style="display:flex;gap:8px;align-items:center;margin-bottom:10px">${focusBtn}<span style="flex:1"></span>${filterBtn}</div>${graphCanvas(370, 400)}<div style="margin:10px 4px 14px">${legend}</div>
${focusCard('iphone')}${S.list([S.listRow({ title: 'Linked mentions', value: '{{ linkedN }}', chevron: true, onClick: 'go.mentions' }), S.listRow({ title: 'Unlinked mentions', value: '{{ unlN }}', chevron: true, onClick: 'go.mentions' })])}</div>`;
  const mentions = `${bg}${nav('Mentions', '{{ focusTitle }}')}<div class="kcol anim-page" style="left:16px;right:16px;top:110px;bottom:0;padding-bottom:40px">${mentionsBody()}</div>`;
  const tags = `${bg}${nav('Tags')}<div class="kcol anim-page" style="left:16px;right:16px;top:110px;bottom:0;padding-bottom:40px">${tagList('iphone')}</div>`;
  const tag = `${bg}${nav('{{ tagName }}', '{{ tagCount }}')}<div class="kcol anim-page" style="left:16px;right:16px;top:110px;bottom:0;padding-bottom:40px">
<div style="display:flex;gap:8px;margin-bottom:12px;flex-wrap:wrap"><button class="btn btn-gray btn-s" onClick="{{ tagInGraph }}">${icon('graph', 15)}Show in graph</button><button class="btn btn-gray btn-s" onClick="{{ renOpen }}">${icon('rename', 15)}Rename</button><button class="btn btn-gray btn-s" onClick="{{ mergeOpen }}">${icon('move', 15)}Merge</button></div>${tagItemsList()}
<button class="btn btn-plain" style="color:var(--danger);margin-top:12px" onClick="{{ rmOpen }}">${icon('trash', 16)}Remove from all notes</button></div>`;
  const daily = `${bg}${nav('Daily notes', '', [{ icon: 'gear', label: 'Daily note settings', onClick: 'open.dailySet' }])}<div class="kcol anim-page" style="left:16px;right:16px;top:110px;bottom:0;padding-bottom:40px">
<div class="card" style="padding:16px 14px 14px;border-radius:22px;margin-bottom:14px">${calendar()}</div>${dayPreview('iphone')}</div>`;
  const base = `${bg}${nav('{{ baseTitle }}', '{{ baseWhere }}')}<div class="kcol anim-page" style="left:16px;right:16px;top:110px;bottom:0;padding-bottom:40px">${viewChips()}${baseTools('iphone')}${baseLayouts('iphone')}</div>`;
  return `${when('is.hub', hub, true)}${when('is.graph', graph)}${when('is.mentions', mentions)}${when('is.tags', tags)}${when('is.tag', tag)}${when('is.daily', daily)}${when('is.base', base)}
${S.statusBar('iphone')}${overlays('iphone')}${toastSlot(120)}${S.homeIndicator()}`;
}

function build(device) {
  DEV = device;
  const ip = device === 'ipad';
  const views = { reading: [{ id: 'all', name: 'All', layout: 'table' }, { id: 'board', name: 'By status', layout: 'kanban' }, { id: 'shelf', name: 'Shelf', layout: 'cards' }, { id: 'quick', name: 'Quick list', layout: 'list' }], chapters: [{ id: 'ctable', name: 'Table', layout: 'table' }, { id: 'cboard', name: 'Board', layout: 'kanban' }] };
  const st = { dev: device, scr: ip ? 'graph' : 'hub', home: ip ? 'graph' : 'hub', tab: 'graph', focus: 'thesis', depth: ip ? 2 : 1, gRun: true, fMissing: true, fDaily: true, fInk: true, fFiles: true, fFolder: null, fTag: null,
    tag: 'physics', month: '2026-12', day: '2026-12-08', todayMade: false, fmt: 'iso', launchOpen: false,
    base: 'reading', view: 'all', views, sort: null, groupBy: false, drag: null, dropCol: null, cellFor: null, ov: null, hist: [] };
  let logic = L.logicFrom(KnowledgeLogic, D).replace('vals() {', 'vals() {\n    this.D;');
  const html = L.page.artboard({ title: `Lumen · ${ip ? 'iPad' : 'iPhone'} · Knowledge`, w: ip ? 1180 : 402, h: ip ? 820 : 874, state: st, body: ip ? ipadBody() : iphoneBody(), logic, extraCss: CSS, rootStyle: 'background:var(--bg2)' });
  return L.out(device, 'Knowledge', html);
}
build('ipad');
build('iphone');
