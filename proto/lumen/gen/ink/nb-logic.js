// Notebook logic shared by iPad and iPhone. Returns the class-method source for artboard({ logic }).
'use strict';
const { INK_PLUS, TRAY_LOGIC, COLOR_LOGIC, TOOLOPT_LOGIC, K } = require('./lib');
const NC = require('./nb-content');

module.exports = function nbLogic(dev) {
  const pad = dev === 'ipad'; const dv = K.DEV[dev];
  const W = dv.W, H = dv.H;
  const HITS = JSON.stringify(NC.hits(dev));
  const OUT = JSON.stringify(NC.OUTLINE);
  // time windows of the lecture recording per page, in seconds (page p covers 6.5 min)
  return `${INK_PLUS}
${TRAY_LOGIC}
${COLOR_LOGIC}
${TOOLOPT_LOGIC}
  componentDidMount() { this.play([[90, { open: 1 }], [${pad ? 700 : 640}, { open: 2 }]]); }
  componentWillUnmount() { this.stop(); if (this._rec) clearInterval(this._rec); if (this._pt) clearInterval(this._pt); if (this._toastT) clearTimeout(this._toastT); }
  say(msg) { if (this._toastT) clearTimeout(this._toastT); this.setState({ toast: msg, tip: false }); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  inkNote(m) { this.say(m); }
  screen() { return this.props.screen || 'Notebook'; }
  inkBlocked(s) { const st = this.state; const sc = this.screen(); return st.open < 2 || st.readMode || !!(st.locked || {})[st.cur] || st.lockedNb || sc !== 'Notebook' && sc !== 'Empty page'; }
  inkTouched(s) { const st = this.state; if (st.trayOpen || st.colorPop || st.moreTools || st.menu || st.tip || st.pop || st.zoomMove) this.setState({ trayOpen: false, colorPop: false, moreTools: false, menu: null, tip: false, pop: null }); }
  inkTextAt(p, s) { const st = this.state; const n = (st.objN || 0) + 1; this.setState({ objs: (st.objs || []).concat([{ id: n, s, kind: 'text', x: Math.round(p[0]), y: Math.round(p[1] - 18), text: '' }]), objN: n, focusObj: n }); }
  inkSelected_(n) { this.setState({ menu: null, pop: null }); }
  order() { return this.state.order || [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]; }
  keyOf(id) { return id < 100 ? id : id >= 1000 ? id % 1000 : 'blank'; }
  go(id) { if (id === this.state.cur) { this.setState({ menu: null }); return; } this.setState({ cur: id, menu: null, pop: null, turn: (this.state.turn || 0) + 1 }); if (this._ink().sel.length) this.inkSelectNone(); }
  step(d) { const o = this.order(); const i = o.indexOf(this.state.cur); const j = Math.max(0, Math.min(o.length - 1, i + d)); this.go(o[j]); }
  addPage() {
    const st = this.state; const o = this.order().slice(); const id = (st.nextId || 100) + 1; const where = st.where || 'after';
    const i = o.indexOf(st.cur); if (where === 'end') o.push(id); else o.splice(where === 'before' ? i : i + 1, 0, id);
    const paper = Object.assign({}, st.paper); paper[id] = { kind: st.newKind || 'lined', color: st.newColor || 'white' };
    this.setState({ order: o, nextId: id, paper, cur: id, sheet: null, menu: null, turn: (st.turn || 0) + 1 }); this.say(this._tf('Page {0} added', o.indexOf(id) + 1));
  }
  dupPage() { const st = this.state; const o = this.order().slice(); const k = this.keyOf(st.cur); if (k === 'blank') { this.addPage(); return; } const n = (st.dupN || 0) + 1; const id = n * 1000 + k; o.splice(o.indexOf(st.cur) + 1, 0, id); this.setState({ order: o, dupN: n, cur: id, menu: null, turn: (st.turn || 0) + 1 }); this.say('Page duplicated'); }
  delPage() { const st = this.state; const o = this.order().slice(); if (o.length < 2) return; const i = o.indexOf(st.cur); o.splice(i, 1); const del = [{ id: st.cur, at: i, when: 'Just now' }].concat(st.deleted || []); this.setState({ order: o, deleted: del, cur: o[Math.min(i, o.length - 1)], menu: null, alert: null, turn: (st.turn || 0) + 1 }); this.say('Page moved to Deleted pages'); }
  restorePage(d) { const st = this.state; const o = this.order().slice(); o.splice(Math.min(d.at, o.length), 0, d.id); this.setState({ order: o, deleted: (st.deleted || []).filter((x) => x.id !== d.id), cur: d.id }); this.say('Page restored'); }
  movePage(d) { const st = this.state; const o = this.order().slice(); const i = o.indexOf(st.cur); const j = i + d; if (j < 0 || j >= o.length) return; o.splice(i, 1); o.splice(j, 0, st.cur); this.setState({ order: o, menu: null }); }
  setPaper(patch) { const st = this.state; const p = Object.assign({}, st.paper); p[st.cur] = Object.assign({ kind: 'lined', color: 'white' }, p[st.cur] || {}, patch); this.setState({ paper: p }); }
  addObj(kind) {
    const st = this.state; const n = (st.objN || 0) + 1; const s = 'p' + st.cur;
    const o = { id: n, s, kind, x: ${pad ? 640 : 40}, y: ${pad ? 250 : 300}, text: kind === 'text' ? 'Type here' : kind === 'sticky' ? 'Ask about Q3' : '' };
    if (kind === 'sticky') { o.x = ${pad ? 880 : 220}; o.y = ${pad ? 520 : 600}; }
    if (kind === 'image') { o.x = ${pad ? 700 : 60}; o.y = ${pad ? 470 : 470}; }
    if (kind === 'table') { o.x = ${pad ? 660 : 30}; o.y = ${pad ? 520 : 520}; }
    if (kind === 'sticker') { o.x = ${pad ? 1040 : 330}; o.y = ${pad ? 200 : 150}; o.glyph = this.state.stickerPick || 'star'; }
    if (kind === 'check') { o.x = ${pad ? 620 : 40}; o.y = ${pad ? 650 : 560}; o.text = 'Email the lab report'; }
    if (kind === 'linkcard') { o.x = ${pad ? 810 : 40}; o.y = ${pad ? 530 : 470}; }
    if (kind === 'video') { o.x = ${pad ? 840 : 40}; o.y = ${pad ? 500 : 400}; o.vt = 0; }
    this.setState({ objs: (st.objs || []).concat([o]), objN: n, menu: null, sheet: null });
  }
  editObj(id, text) { this.setState({ objs: (this.state.objs || []).map((o) => o.id === id ? Object.assign({}, o, { text }) : o) }); }
  patchObj(id, p) { this.setState({ objs: (this.state.objs || []).map((o) => o.id === id ? Object.assign({}, o, p) : o) }); }
  ungroupSticky(id) { const st = this.state; const o = (st.objs || []).find((x) => x.id === id); if (!o) return; const n = (st.objN || 0) + 1; this.setState({ objN: n, objs: st.objs.filter((x) => x.id !== id).concat([{ id: n, s: o.s, kind: 'text', x: o.x + 10, y: o.y + 20, text: o.text }]) }); this.say('Ungrouped: the text is now its own text box'); }
  delObj(id) { this.setState({ objs: (this.state.objs || []).filter((o) => o.id !== id) }); }
  convertSel() {
    const s = 'p' + this.state.cur; const b = this.inkTakeSel(s); if (!b) return; const st = this.state; const n = (st.objN || 0) + 1;
    this.setState({ objs: (st.objs || []).concat([{ id: n, s, kind: 'text', x: b.x, y: b.y + Math.max(0, b.h / 2 - 20), w: Math.max(160, b.w), text: 'net work = area inside the loop' }]), objN: n, pop: 'readas', readId: n, menu: null });
  }
  startRec() { if (this._rec) clearInterval(this._rec); this.setState({ rec: 'rec', recT: 0, recN: 0, marks: [], menu: null, playing: false }); if (this._pt) { clearInterval(this._pt); this._pt = null; } this._rec = setInterval(() => { if (this.state.rec === 'rec') { const n = (this.state.recN || 0) + 1; this.setState({ recN: n, recT: Math.floor(n * 0.11) }); } }, 110); }
  // Capsule waveform: the Recording motion board in small (110 ms ticks, history fades left, newest three bars red).
  recWave(n) { const t = n * 0.45; return Array.from({ length: 14 }, (_, i) => { const k = i + n; return Math.max(0.12, Math.abs(Math.sin(k * 0.55) * 0.55 + Math.sin(k * 1.9 + t) * 0.3 + Math.sin(k * 0.17) * 0.2)); }); }
  stopRec() { if (this._rec) clearInterval(this._rec); this._rec = null; const st = this.state; const n = (st.recs || 1) + 1; this.setState({ rec: 'off', recs: n }); this.say('Saved "Recording ' + n + '" · ' + this.fmt(st.recT) + ' with ' + (st.marks || []).length + ' marks'); }
  fmt(t) { t = Math.max(0, Math.round(t)); const h = Math.floor(t / 3600), m = Math.floor(t % 3600 / 60), s = t % 60; return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(s).padStart(2, '0'); }
  openPlayer(t) { this.setState({ rec: 'player', playT: t ?? this.state.playT ?? 830, sheet: null, menu: null }); }
  togglePlay() { const st = this.state; if (st.playing) { clearInterval(this._pt); this._pt = null; this.setState({ playing: false }); return; } this.setState({ playing: true }); this._pt = setInterval(() => { const t = Math.min(4360, this.state.playT + (this.state.speed || 1)); const p = this.pageAt(t); const patch = { playT: t }; if (this.state.followPage !== false && p !== this.state.cur && this.order().indexOf(p) >= 0) patch.cur = p; this.setState(patch); }, 1000); }
  pageAt(t) { return Math.min(12, Math.floor(t / 390) + 1); }
  seek(t) { const p = this.pageAt(t); const patch = { playT: t }; if (this.state.followPage !== false && this.order().indexOf(p) >= 0) patch.cur = p; this.setState(patch); }
  vals() {
    const st = this.state; const sc = this.screen(); const o = this.order(); const cur = st.cur; const surf = 'p' + cur; const key = this.keyOf(cur);
    const ink = this.inkVals(surf); const k = this._ink(); const tb = this.trayVals(surf); const cp = this.colorVals();
    const lay = st.layerOff || {};
    if (lay.hl) ink.under = []; if (lay.ink) ink.over = [];
    const idx = o.indexOf(cur); const total = o.length;
    const paper = Object.assign({ kind: 'lined', color: 'white' }, (st.paper || {})[cur] || {});
    const v = {
      ink, tb, cp, pn: this.penVals(tb), noRecent: !(st.recent || []).length, noop: () => {},
      // inspector, Page tab: the current page's paper and the notebook's page settings
      ...(() => { const out = {}; ['blank', 'lined', 'dotted', 'grid'].forEach((x) => { out['ipk_' + x] = paper.kind === x ? 'on' : ''; out['isetPk_' + x] = () => this.setPaper({ kind: x }); });
        ['white', 'cream', 'gray', 'night'].forEach((x) => { out['ipc_' + x] = paper.color === x ? 'on' : ''; out['isetPc_' + x] = () => this.setPaper({ color: x }); });
        const lv = st.live || 'off'; out.liveOffC = lv === 'off' ? 'on' : ''; out.livePageC = lv === 'page' ? 'on' : ''; out.liveNbC = lv === 'nb' ? 'on' : '';
        out.paperLine = ({ blank: 'Blank', lined: 'Lined', dotted: 'Dotted', grid: 'Grid', cornell: 'Cornell', music: 'Music' })[paper.kind] + ' · ' + ({ white: 'White', cream: 'Cream', gray: 'Gray', night: 'Dark' })[paper.color] + ' · ' + ({ a4: 'A4', letter: 'Letter', a5: 'A5', endless: 'Endless' })[st.size || 'a4'];
        out.labelLine = (st.labels || {})[idx] || 'None'; out.flipLockPage = () => { const l = Object.assign({}, st.locked); l[cur] = !l[cur]; this.setState({ locked: l }); this.say(l[cur] ? 'Page locked' : 'Page unlocked'); };
        out.mirrorOff = !st.mirror; out.setMirOff = this.on({ mirror: false }); out.mirOffOn = st.mirror ? '' : 'on';
        return out; })(),
      // open animation
      opening: st.open < 2, chrome: st.open >= 2 && !st.focus, focusOn: !!st.focus, coverOn: st.open < 1,
      bookStyle: st.open >= 1 ? 'left:0;top:0;width:${W}px;height:${H}px;border-radius:0' : '${pad ? 'left:304px;top:200px;width:124px;height:164px;border-radius:7px' : 'left:20px;top:250px;width:116px;height:160px;border-radius:7px'}',
      pageScale: st.open >= 1 ? 'transform:none' : 'transform:scale(${pad ? (124 / W).toFixed(4) + ',' + (164 / H).toFixed(4) : (116 / W).toFixed(4) + ',' + (160 / H).toFixed(4)})',
      // page
      pageNo: idx + 1, pageTotal: total, pageLine: this._tf('Page {0} of {1}', idx + 1, total), subLine: 'Physics 201 · ' + this._tf('Page {0} of {1}', idx + 1, total) + ((st.labels || {})[idx] ? ' · ' + st.labels[idx] : ''),
      shLabel: st.sheet === 'label', toLabel: () => this.setState({ sheet: 'label', menu: null, labelDraft: (st.labels || {})[idx] || '' }), labelVal: st.labelDraft || '', onLabel: (e) => this.setState({ labelDraft: e.target.value }),
      labelChips: ['Lecture', 'Exercises', 'Summary', 'Exam prep'].map((t) => ({ t, cls: st.labelDraft === t ? 'on' : '', pick: () => this.setState({ labelDraft: t }) })),
      saveLabel: () => { const m = Object.assign({}, st.labels || {}); const v = (st.labelDraft || '').trim(); if (v) m[idx] = v; else delete m[idx]; this.setState({ labels: m, sheet: null }); this.say(v ? 'Page ' + (idx + 1) + ' labelled “' + v + '”' : 'Page label removed'); },
      pageCls: 'page paper-' + paper.kind + ' pc-' + paper.color, staticCls: lay.static ? 'ink-hide' : '',
      emptyPage: key === 'blank' && !ink.count && !(st.objs || []).some((x) => x.s === surf) || sc === 'Empty page',
      atFirst: idx === 0, atLast: idx === total - 1, prevPage: () => this.step(-1), nextPage: () => this.step(1),
      prevCls: idx === 0 ? 'is-disabled' : '', nextCls: idx === total - 1 ? 'is-disabled' : '',
      turnKey: 'anim-page',
      undo: () => this.inkUndo(), redo: () => this.inkRedo(), undoCls: k.undo.length ? '' : 'is-disabled', redoCls: k.redo.length ? '' : 'is-disabled',
      // tray
      trayOpen: !!st.trayOpen, openPenBox: this.on({ sheet: 'penbox', trayOpen: false, colorPop: false }), openColor: this.on({ colorPop: !st.colorPop }), closeColor: this.on({ colorPop: false }), colorPop: !!st.colorPop,
      openMore: this.on({ moreTools: !st.moreTools, trayOpen: false, colorPop: false }), moreTools: !!st.moreTools, closeMoreTools: this.on({ moreTools: false }),
      calSoft: this.on({ calC: 'soft' }), calMed: this.on({ calC: 'med' }), calSharp: this.on({ calC: 'sharp' }), calSoftOn: st.calC === 'soft' ? 'on' : '', calMedOn: (st.calC || 'med') === 'med' ? 'on' : '', calSharpOn: st.calC === 'sharp' ? 'on' : '',
      wetDry: this.on({ wet: 'dry' }), wetMed: this.on({ wet: 'med' }), wetWet: this.on({ wet: 'wet' }), wetDryOn: st.wet === 'dry' ? 'on' : '', wetMedOn: (st.wet || 'med') === 'med' ? 'on' : '', wetWetOn: st.wet === 'wet' ? 'on' : '',
      grainOn: st.grain !== false, flipGrain: () => this.setState({ grain: st.grain === false }),
      ...this.toolOptVals(surf),
      // ruler drawing
      rulerOn: !!st.ruler, rulerIsRuler: (st.aid || 'ruler') === 'ruler', rulerIsSet: st.aid === 'set', rulerIsProt: st.aid === 'prot',
      rulerStyle: 'left:' + (st.rulerX || 0) + 'px;top:' + (st.rulerY || 0) + 'px;transform:rotate(' + (st.rulerA || 0) + 'deg)',
      rulerNudge: () => this.setState({ rulerY: (st.rulerY || 0) + ${pad ? 36 : 30} }),
      // pen box
      boxPresets: (st.presets || [['fountain', 'a', 2.4, 'Lecture pen'], ['ballpoint', 'r', 1.4, 'Corrections'], ['highlighter', 'y', 3.8, 'Yellow highlighter'], ['pencil', 'g', 1.4, 'Sketch pencil'], ['calligraphy', 'k', 3.8, 'Headings'], ['watercolor', 't', 5.6, 'Wash']]).map((p, i) => ({
        name: p[3], meta: ({ fountain: 'Fountain pen', ballpoint: 'Ballpoint', highlighter: 'Highlighter', pencil: 'Pencil', calligraphy: 'Calligraphy pen', watercolor: 'Watercolor', brush: 'Brush', marker: 'Marker', softpaint: 'SoftPaint', tape: 'Tape' })[p[0]] + ' · ' + (({ 0.8: '0.3 mm', 1.4: '0.4 mm', 2.4: '0.6 mm', 3.8: '0.9 mm', 5.6: '1.3 mm' })[p[2]] || p[2] + ' pt'),
        sw: 'background:' + this.colorVar(p[1], p[0] === 'highlighter'), cls: k.tool === p[0] && (p[0] === 'highlighter' ? k.hl : k.color) === p[1] ? 'on' : '',
        pick: () => { const m = Object.assign({}, this.penColors()); m[p[0]] = p[1]; this.setState({ penCol: m }); this.inkPick(p[0], p[1], p[2]); } })),
      savePen: () => { const list = (st.presets || [['fountain', 'a', 2.4, 'Lecture pen'], ['ballpoint', 'r', 1.4, 'Corrections'], ['highlighter', 'y', 3.8, 'Yellow highlighter'], ['pencil', 'g', 1.4, 'Sketch pencil'], ['calligraphy', 'k', 3.8, 'Headings'], ['watercolor', 't', 5.6, 'Wash']]).concat([[k.tool, k.tool === 'highlighter' ? k.hl : k.color, k.width, 'My ' + (tb.toolName || 'pen').toLowerCase()]]); this.setState({ presets: list }); this.say('Saved to your pen box'); },
      widthV: Math.round(k.width * 10), widthVPct: Math.round((k.width * 10 - 4) / 76 * 100) + '%', widthLabel: (Math.round(k.width * 2.6) / 10).toFixed(1) + ' mm', onWidth: (e) => this.pickWidth(+e.target.value / 10),
      opV: this.penOp(), opVPct: Math.round((this.penOp() - 10) / 90 * 100) + '%', opLabel: this.penOp() + '%', onOp: (e) => this.setPenOp(+e.target.value),
      nibV: st.nib ?? 40, nibVPct: Math.round((st.nib ?? 40) / 90 * 100) + '%', nibLabel: (st.nib ?? 40) + '°', onNib: (e) => this.setState({ nib: +e.target.value }),
      gapV: st.gap ?? 20, gapVPct: (st.gap ?? 20) * 2 + '%', gapLabel: ((st.gap ?? 20) / 10).toFixed(1) + ' mm', onGap: (e) => this.setState({ gap: +e.target.value }),
      curveV: st.curve ?? 0, curveVPct: ((st.curve ?? 0) + 50) + '%', curveLabel: (st.curve ?? 0) < -15 ? 'Soft' : (st.curve ?? 0) > 15 ? 'Firm' : 'Natural', onCurve: (e) => this.setState({ curve: +e.target.value }),
      curveD: 'M8 92Q' + (70 - (st.curve ?? 0) * 1.1) + ' ' + (50 - (st.curve ?? 0) * 0.9) + ' 132 8', curveSoft: this.on({ curve: -40 }), curveLin: this.on({ curve: 0 }), curveFirm: this.on({ curve: 40 }),
      curveSoftOn: (st.curve ?? 0) < -15 ? 'on' : '', curveLinOn: Math.abs(st.curve ?? 0) <= 15 ? 'on' : '', curveFirmOn: (st.curve ?? 0) > 15 ? 'on' : '',
      heldLine: this.on({ held: 'line' }), heldFill: this.on({ held: 'fill' }), heldErase: this.on({ held: 'erase' }), heldNone: this.on({ held: 'none' }),
      heldLineOn: (st.held || 'line') === 'line' ? 'on' : '', heldFillOn: st.held === 'fill' ? 'on' : '', heldEraseOn: st.held === 'erase' ? 'on' : '', heldNoneOn: st.held === 'none' ? 'on' : '',
      heldLabel: { line: 'Straight line', fill: 'Fill within lines', erase: 'Other eraser mode', none: 'Nothing' }[st.held || 'line'],
      // selection bar and lasso menus
      selAsk: this.on({ pop: 'ask', menu: null }), selCut: () => { const n = this.inkCutSel(); this.say(n === 1 ? this._tf('Cut 1 stroke') : this._tf('Cut {0} strokes', n)); }, selCopy: () => { const n = this.inkCopySel(); this.say(n === 1 ? this._tf('Copied 1 stroke') : this._tf('Copied {0} strokes', n)); },
      selDup: () => this.inkDuplicateSel(), selDel: () => this.inkDeleteSel(), selNone: () => this.inkSelectNone(), selColor: this.on({ pop: st.pop === 'selcolor' ? null : 'selcolor', menu: null }), selMore: this.on({ menu: st.menu === 'lasso' ? null : 'lasso', pop: null }),
      selStop: (e) => { if (e && e.stopPropagation) e.stopPropagation(); },
      paste: () => { const n = this.inkPaste(surf); this.setState({ menu: null }); this.say(n ? this._tf('Pasted {0} strokes', n) : 'Nothing to paste'); },
      lassoArrange: this.on({ menu: 'arrange' }), lassoBack: this.on({ menu: 'lasso' }),
      straighten: () => { this.inkStraighten(); this.setState({ menu: null }); this.say('Straightened onto the line'); },
      restyleOpen: () => { this.inkRestyleStart(); this.setState({ menu: null, pop: 'restyle', restyleAmt: 0 }); },
      restyleV: st.restyleAmt || 0, restyleVPct: (st.restyleAmt || 0) + '%', restyleLabel: (st.restyleAmt || 0) + '%', onRestyle: (e) => { const a = +e.target.value; this.setState({ restyleAmt: a }); this.inkRestyle(a / 100); },
      restyleRestore: () => { this.inkRestore(); this.setState({ restyleAmt: 0 }); }, restyleDone: () => { this.inkRestyleDone(); this.setState({ pop: null }); this.say('Tidied'); },
      convertText: () => this.convertSel(), makeCard: this.on({ sheet: 'card', menu: null, pop: null }),
      readAs: (st.readOpts || ['net work = area inside the loop', 'net work = area inside the bop', 'net work - area inside the loop']).map((t, i) => ({ t, cls: i === (st.readPick || 0) ? 'on' : '', pick: () => { this.editObj(st.readId, t); this.setState({ readPick: i }); } })),
      closePop: this.on({ pop: null }),
      reflow: () => { this.setState({ menu: null }); this.say('Reflowed to the page width'); }, toShapes: () => { this.setState({ menu: null }); this.say('Converted to shapes'); },
      lookUp: () => { this.setState({ menu: null }); this.say('Opening Look Up'); }, translate: () => { this.setState({ menu: null }); this.say('Opening Translate'); }, webSearch: () => { this.setState({ menu: null }); this.say('Searching the web for the selection'); },
      toLayer: () => { this.setState({ menu: null }); this.say('Moved to layer "Annotations"'); }, toPage: () => { this.setState({ menu: null, panel: true, panelTab: 'pages' }); this.say('Tap a page to move the selection there'); },
      sticker: () => { this.setState({ menu: null }); this.say('Saved as a sticker'); }, addLink: () => { this.setState({ menu: null, sheet: 'link' }); }, shareImg: () => { this.setState({ menu: null }); this.say('Selection ready to share as an image'); },
      front: () => { this.setState({ menu: null }); this.say('Brought to front'); }, back: () => { this.setState({ menu: null }); this.say('Sent to back'); }, groupSel: () => { this.setState({ menu: null }); this.say('Grouped'); }, lockSel: () => { this.setState({ menu: null }); this.say('Locked in place'); }, alignSel: () => { this.setState({ menu: null }); this.say('Aligned left'); }, spaceSel: () => { this.setState({ menu: null }); this.say('Spaced evenly'); }, insertSpace: () => { this.setState({ menu: null }); this.say('Drag down to insert space above'); },
      mermaid: () => { this.setState({ menu: null }); this.say('Copied as Mermaid'); }, measure: () => { this.setState({ menu: null }); this.say('Length 6.2 cm · angle 12° · as a closed shape: area 18.4 cm², perimeter 17.1 cm'); },
      selPrev: this.inkSelPreview(surf), selN: k.sel.length, selLabel: k.sel.length + (k.sel.length === 1 ? ' stroke' : ' strokes'),
      selPopStyle: (() => { const b = this.inkSelBox(surf); if (!b) return 'display:none'; const x = Math.max(${pad ? 16 : 12}, Math.min(${W - (pad ? 376 : 390)}, b.x + b.w / 2 - ${pad ? 180 : 189})); const y = b.y > ${pad ? 380 : 420} ? Math.max(90, b.y - ${pad ? 300 : 330}) : b.y + b.h + 70; return 'left:' + x + 'px;top:' + y + 'px'; })(),
      // objects
      objs: (st.objs || []).filter((x) => x.s === surf).map((x) => ({ id: x.id, text: x.text, isText: x.kind === 'text', isSticky: x.kind === 'sticky', isImage: x.kind === 'image', isTable: x.kind === 'table', isSticker: x.kind === 'sticker', isCheck: x.kind === 'check', isLink: x.kind === 'linkcard', isVideo: x.kind === 'video',
        gStar: (x.glyph || 'star') === 'star', gBolt: x.glyph === 'bolt', gIdea: x.glyph === 'lightbulb', gHeart: x.glyph === 'heart', gFlag: x.glyph === 'flag', gTarget: x.glyph === 'target',
        done: !!x.done, tick: () => { this.patchObj(x.id, { done: !x.done }); this.say(x.done ? 'Unticked' : 'Ticked. Tasks shows it as done (read only)'); },
        extra: Array.from({ length: x.rows || 0 }, (_, i) => ({ i })), addRow: () => this.patchObj(x.id, { rows: (x.rows || 0) + 1 }),
        copyMd: () => this.say('Copied the table as Markdown'), copyTsv: () => this.say('Copied for a spreadsheet (tab separated)'), ungroup: () => this.ungroupSticky(x.id),
        openLink: () => this.say('Opens the course page in the browser'), vtText: Math.floor((x.vt || 0) / 60) + ':' + String((x.vt || 0) % 60).padStart(2, '0'), vPct: 'width:' + ((x.vt || 0) / 312 * 100).toFixed(1) + '%',
        vPlay: () => { this.patchObj(x.id, { vplay: !x.vplay }); }, vPlaying: !!x.vplay, vPaused: !x.vplay,
        seek42: () => { this.patchObj(x.id, { vt: 42 }); this.say('Jumped to 0:42, where this ink was written'); }, seek75: () => { this.patchObj(x.id, { vt: 75 }); this.say('Jumped to 1:15, where this ink was written'); },
        style: 'left:' + x.x + 'px;top:' + x.y + 'px' + (x.w ? ';width:' + x.w + 'px' : ''), edit: (e) => this.editObj(x.id, e.target.value), del: () => this.delObj(x.id),
        grab: (e) => { e.stopPropagation(); try { e.currentTarget.setPointerCapture(e.pointerId); } catch (er) {} this._og = { id: x.id, sx: e.clientX, sy: e.clientY, ox: x.x, oy: x.y }; },
        drag: (e) => { const g = this._og; if (!g || g.id !== x.id) return; const nx = Math.round(g.ox + e.clientX - g.sx), ny = Math.round(g.oy + e.clientY - g.sy); this.setState({ objs: (this.state.objs || []).map((o) => o.id === x.id ? Object.assign({}, o, { x: nx, y: ny }) : o) }); },
        drop: () => { this._og = null; } })),
      insText: () => this.addObj('text'), insSticky: () => this.addObj('sticky'), insImage: () => this.addObj('image'), insTable: () => this.addObj('table'), insSticker: this.on({ sheet: 'stickers', menu: null }), insCheck: () => this.addObj('check'), insLinkCard: () => this.addObj('linkcard'), insVideo: () => this.addObj('video'),
      shStickers: st.sheet === 'stickers', stQuery: st.stQ || '', onStQuery: (e) => this.setState({ stQ: e.target.value }), packHidden: !!st.packHidden, packShown: !st.packHidden,
      hidePack: () => { this.setState({ packHidden: true }); this.say('Science pack hidden. Show it again in Manage packs'); }, showPack: this.on({ packHidden: false }),
      exportPack: () => this.say('Exported Study pack as a zip'), importPack: () => this.say('Choose a sticker pack (.zip) to import'), stickerFromPng: () => this.say('Choose a PNG; it becomes a sticker in My stickers'), stickerFromSel: () => this.say('Lasso ink first, then choose Make sticker'),
      ...Object.fromEntries(['star', 'bolt', 'lightbulb', 'heart', 'flag', 'target'].map((g) => ['stk_' + g, () => { this.setState({ stickerPick: g }); setTimeout(() => this.addObj('sticker'), 0); }])),
      // menus and sheets
      menu: st.menu, menuMore: st.menu === 'more', menuInsert: st.menu === 'insert', menuShare: st.menu === 'share', menuLasso: st.menu === 'lasso', menuArrange: st.menu === 'arrange', menuPage: st.menu === 'page', menuReplay: st.menu === 'replay', menuNav: st.menu === 'nav',
      openMenuMore: this.on({ menu: st.menu === 'more' ? null : 'more', trayOpen: false }), openInsert: this.on({ menu: st.menu === 'insert' ? null : 'insert', trayOpen: false }), openShare: this.on({ menu: st.menu === 'share' ? null : 'share', trayOpen: false }), openPageMenu: this.on({ menu: st.menu === 'page' ? null : 'page' }), openReplayMenu: this.on({ menu: st.menu === 'replay' ? null : 'replay' }),
      closeMenu: this.on({ menu: null, pop: null }),
      sheet: st.sheet, closeSheet: this.on({ sheet: null }),
      shPenbox: st.sheet === 'penbox', shPaper: st.sheet === 'paper', shHistory: st.sheet === 'history', shOverview: st.sheet === 'overview', shSettings: st.sheet === 'settings', shExport: st.sheet === 'export', shCard: st.sheet === 'card', shRecs: st.sheet === 'recs', shDeleted: st.sheet === 'deleted', shInfo: st.sheet === 'info', shListen: st.sheet === 'listen', shCards: st.sheet === 'cards', shSummary: st.sheet === 'summary', shLink: st.sheet === 'link', shPanel: st.sheet === 'panel', shTray: st.sheet === 'tray', shAllTools: st.sheet === 'tools',
      toPaper: this.on({ sheet: 'paper', menu: null, paperMode: 'add' }), toChangePaper: this.on({ sheet: 'paper', menu: null, paperMode: 'change' }), toHistory: this.on({ sheet: 'history', menu: null }), toOverview: this.on({ sheet: 'overview', menu: null, ovSel: [] }),
      toSettings: this.on({ sheet: 'settings', menu: null }), toExport: this.on({ sheet: 'export', menu: null }), toRecs: this.on({ sheet: 'recs', menu: null }), toDeleted: this.on({ sheet: 'deleted', menu: null }),
      toInfo: this.on({ insp: true, inspTab: 'info', menu: null, sheet: null, trayOpen: false }), infoOn: false, toInspector: this.on({ insp: true, inspTab: st.inspTab || 'pen', menu: null, trayOpen: false }), toToolsSheet: this.on({ sheet: 'tools', trayOpen: false, colorPop: false }), toListen: this.on({ sheet: 'listen', menu: null }), toCards: this.on({ sheet: 'cards', menu: null }), toSummary: this.on({ sheet: 'summary', menu: null }),
      toTools: this.on({ sheet: 'tools', menu: null, trayOpen: false }), toTraySheet: this.on({ sheet: 'tray' }),
      paperAdd: st.paperMode !== 'change', paperChange: st.paperMode === 'change', paperTitle: st.paperMode === 'change' ? 'Change paper' : 'Add page',
      // paper picker
      ...(() => { const out = {}; const pk = st.paperMode === 'change' ? paper.kind : (st.newKind || 'lined'); const pc = st.paperMode === 'change' ? paper.color : (st.newColor || 'white');
        ['blank', 'lined', 'dotted', 'grid', 'cornell', 'music'].forEach((x) => { out['pk_' + x] = pk === x ? 'on' : ''; out['setPk_' + x] = () => st.paperMode === 'change' ? this.setPaper({ kind: x }) : this.setState({ newKind: x }); });
        ['white', 'cream', 'gray', 'night'].forEach((x) => { out['pcol_' + x] = pc === x ? 'on' : ''; out['setPc_' + x] = () => st.paperMode === 'change' ? this.setPaper({ color: x }) : this.setState({ newColor: x }); });
        ['after', 'before', 'end'].forEach((x) => { out['wh_' + x] = (st.where || 'after') === x ? 'on' : ''; out['setWh_' + x] = this.on({ where: x }); });
        ['a4', 'letter', 'a5', 'endless'].forEach((x) => { out['sz_' + x] = (st.size || 'a4') === x ? 'on' : ''; out['setSz_' + x] = this.on({ size: x }); });
        out.orPort = st.orient !== 'land' ? 'on' : ''; out.orLand = st.orient === 'land' ? 'on' : ''; out.setPort = this.on({ orient: 'port' }); out.setLand = this.on({ orient: 'land' });
        out.useDefault = !!st.useDefault; out.flipDefault = () => this.setState({ useDefault: !st.useDefault }); return out; })(),
      doAddPage: () => this.addPage(), paperDone: this.on({ sheet: null }),
      // page actions
      bookmarked: !!(st.bookmarks || {})[cur], toggleBookmark: () => { const b = Object.assign({}, st.bookmarks); b[cur] = !b[cur]; this.setState({ bookmarks: b, menu: null }); this.say(b[cur] ? 'Bookmarked page ' + (idx + 1) : 'Bookmark removed'); },
      lockedPage: !!(st.locked || {})[cur], lockPage: () => { const l = Object.assign({}, st.locked); l[cur] = true; this.setState({ locked: l, menu: null }); }, unlockPage: () => { const l = Object.assign({}, st.locked); l[cur] = false; this.setState({ locked: l }); },
      dupPage: () => this.dupPage(), delPageAsk: this.on({ alert: 'delpage', menu: null }), delPage: () => this.delPage(), moveUp: () => this.movePage(-1), moveDown: () => this.movePage(1),
      fitContent: () => { this.setState({ menu: null }); this.say('Zoomed to fit everything on the page'); },
      liveOff: this.on({ live: 'off' }), livePage: this.on({ live: 'page' }), liveNb: this.on({ live: 'nb' }), liveOffOn: (st.live || 'off') === 'off', livePageOn: st.live === 'page', liveNbOn: st.live === 'nb', liveAnsOn: (st.live || 'off') !== 'off',
      readOn: !!st.readMode, enterRead: this.on({ readMode: true, menu: null, trayOpen: false }), leaveRead: this.on({ readMode: false }),
      lockNb: () => { this.setState({ lockedNb: true, menu: null }); this.say('Locked with your library password · Face ID, Touch ID or the passcode opens it'); }, unlockNb: () => { this.setState({ lockedNb: false }); this.say('Unlocked with Face ID'); }, unlockPc: () => { this.setState({ lockedNb: false }); this.say('Passcode accepted'); }, lockedNb: !!st.lockedNb || sc === 'Locked notebook',
      focusMode: () => { this.setState({ focus: !st.focus, menu: null }); }, sideBySide: () => { this.setState({ menu: null }); this.say('Opened side by side with Ch. 3 — Kinetic theory'); },
      replayStrokes: () => { this.setState({ menu: null, replayN: (st.replayN || 0) + 1 }); this.say('Replaying the strokes on this page'); }, replayCls: st.replayN ? 'ink-replay' : '', replayKey: 'r' + (st.replayN || 0),
      copyLink: () => { this.setState({ menu: null }); this.say('Link to page ' + (idx + 1) + ' copied'); }, exportPage: this.on({ sheet: 'export', menu: null, expPages: 'this' }),
      // alerts
      alertClear: st.alert === 'clear', alertDel: st.alert === 'delpage', closeAlert: this.on({ alert: null }), doClear: () => { this.inkClear(surf); this.setState({ alert: null }); this.say('Page cleared · Undo brings it back'); },
      // find
      findOn: !!st.find, openFind: this.on({ find: true, findIdx: 0, menu: null, trayOpen: false }), closeFind: this.on({ find: false }),
      ...(() => { const hits = ${HITS}; const n = hits.length; const i = st.findIdx || 0; const cur = hits[i];
        return { findQ: st.findQ ?? 'carnot', onFindQ: (e) => this.setState({ findQ: e.target.value, findIdx: 0 }), hasHits: (st.findQ ?? 'carnot').toLowerCase().indexOf('carn') === 0, findCount: ((st.findQ ?? 'carnot').toLowerCase().indexOf('carn') === 0 ? (i + 1) + ' of ' + n : 'No results'),
          findHits: hits.filter((h) => h[0] === key).map((h) => ({ style: 'left:' + h[1] + 'px;top:' + h[2] + 'px;width:' + h[3] + 'px;height:' + h[4] + 'px', cls: h === cur ? 'cur' : '' })),
          findNext: () => { const j = (i + 1) % n; this.setState({ findIdx: j }); const p = this.order().find((x) => this.keyOf(x) === hits[j][0]); if (p) this.go(p); },
          findPrev: () => { const j = (i - 1 + n) % n; this.setState({ findIdx: j }); const p = this.order().find((x) => this.keyOf(x) === hits[j][0]); if (p) this.go(p); } }; })(),
      // panel (pages, bookmarks, outline, layers)
      panelOn: !!st.panel, togglePanel: this.on(${pad ? "{ panel: !st.panel, menu: null }" : "{ sheet: 'panel', menu: null }"}), closePanel: this.on({ panel: false, sheet: null }),
      tabPages: (st.panelTab || 'pages') === 'pages', tabBm: st.panelTab === 'bm', tabOut: st.panelTab === 'out', tabLay: st.panelTab === 'lay',
      tabPagesOn: (st.panelTab || 'pages') === 'pages' ? 'on' : '', tabBmOn: st.panelTab === 'bm' ? 'on' : '', tabOutOn: st.panelTab === 'out' ? 'on' : '', tabLayOn: st.panelTab === 'lay' ? 'on' : '',
      toTabPages: this.on({ panelTab: 'pages' }), toTabBm: this.on({ panelTab: 'bm' }), toTabOut: this.on({ panelTab: 'out' }), toTabLay: this.on({ panelTab: 'lay' }),
      thumbs: o.map((id, i) => ({ id, n: i + 1, label: 'Page ' + (i + 1), cls: id === cur ? 'on' : '', bm: !!(st.bookmarks || {})[id], go: () => this.go(id), sel: (st.ovSel || []).indexOf(id) >= 0, selCls: (st.ovSel || []).indexOf(id) >= 0 ? 'on' : '',
        pick: () => { const s2 = (st.ovSel || []).slice(); const j = s2.indexOf(id); if (j >= 0) s2.splice(j, 1); else s2.push(id); this.setState({ ovSel: s2 }); },
        ...(() => { const kk = this.keyOf(id); const r = {}; for (let q = 1; q <= 12; q++) r['k' + q] = kk === q; r.kb = kk === 'blank'; return r; })() })),
      ovCount: (st.ovSel || []).length, ovAny: (st.ovSel || []).length > 0, ovNone: !(st.ovSel || []).length, ovAll: () => this.setState({ ovSel: o.slice() }), ovClear: () => this.setState({ ovSel: [] }),
      ...(() => { const r = {}; [['ovRotL', 'Rotated left'], ['ovRotR', 'Rotated right'], ['ovDup', 'Duplicated'], ['ovPaper', 'Paper changed to Lined · Cream'], ['ovExport', 'Exported as PDF'], ['ovDel', 'Moved to Deleted pages'], ['ovMove', 'Moved to "Lecture 13". Undo puts them back']].forEach(([h, m]) => { r[h] = () => { const n = (st.ovSel || []).length; this.say(m + ': ' + n + (n === 1 ? ' page' : ' pages')); this.setState({ ovSel: [] }); }; }); return r; })(),
      bms: o.filter((id) => (st.bookmarks || {})[id]).map((id) => ({ label: 'Page ' + (o.indexOf(id) + 1), sub: ${JSON.stringify(Object.fromEntries(NC.OUTLINE.map(([p, t]) => [p, t])))}[this.keyOf(id)] || 'Lecture 14', go: () => this.go(id) })),
      hasBms: o.some((id) => (st.bookmarks || {})[id]), noBms: !o.some((id) => (st.bookmarks || {})[id]),
      outline: ${OUT}.filter(([p]) => o.indexOf(p) >= 0).map(([p, t], i) => ({ t, n: 'Page ' + (o.indexOf(p) + 1), cls: this.keyOf(cur) === p ? 'on' : '', go: () => this.go(p), sub: i > 0 && p === 4 })),
      addHeading: () => this.say('Write a line larger or underline it to add a heading'),
      layers: [['static', 'Lecture notes', 'Ink from 9:00'], ['ink', 'Your ink', ink.count + ' strokes on this page'], ['hl', 'Highlights', 'Under the ink']].concat((st.extraLayers || []).map((n) => ['x' + n, 'Layer ' + n, 'Empty'])).map(([id, t, sub]) => ({ t, sub, on: !lay[id], eyeIcon: lay[id] ? 'is-off' : '', active: (st.activeLayer || 'ink') === id ? 'on' : '',
        flip: () => { const l = Object.assign({}, lay); l[id] = !l[id]; this.setState({ layerOff: l }); }, pick: () => this.setState({ activeLayer: id }), lock: () => this.say(t + ' locked') })),
      addLayer: () => { const n = (st.extraLayers || []).length + 4; this.setState({ extraLayers: (st.extraLayers || []).concat([n]), activeLayer: 'x' + n }); },
      layOp: st.layOp ?? 100, layOpPct: (st.layOp ?? 100) + '%', layOpLabel: (st.layOp ?? 100) + '%', onLayOp: (e) => this.setState({ layOp: +e.target.value }),
      inkLayerStyle: 'opacity:' + ((st.activeLayer || 'ink') === 'ink' ? (st.layOp ?? 100) / 100 : 1),
      dupLayer: () => this.say('Layer duplicated'), mergeLayer: () => this.say('Merged into the layer below'), delLayer: () => this.say('Layer moved to Deleted layers · kept for 30 days'),
      deleted: (st.deleted || [{ id: 99, at: 12, when: 'Mon 8 Dec' }]).map((d) => ({ label: d.id === 99 ? 'Scratch page' : 'Page ' + (d.at + 1), when: d.when, restore: () => d.id === 99 ? this.say('Restored as the last page') : this.restorePage(d) })),
      // recording and player
      recOn: st.rec === 'rec' || st.rec === 'paused', recLive: st.rec === 'rec', recPaused: st.rec === 'paused', playerOn: st.rec === 'player', recBarsCls: st.rec === 'paused' ? 'ink-bars paused' : 'ink-bars', recBars: this.recWave(st.recN || 0).map((v, i) => ({ st: 'height:' + Math.round(4 + v * 20) + 'px;opacity:' + (i > 10 ? 1 : (0.35 + 0.65 * i / 14).toFixed(2)) + ';background:' + (i > 10 && st.rec === 'rec' ? 'var(--record)' : 'var(--label)') })),
      recTime: this.fmt(st.recT || 0), recState: st.rec === 'paused' ? 'Paused' : 'Recording', startRec: () => this.startRec(), stopRec: () => this.stopRec(),
      pauseRec: this.on({ rec: st.rec === 'paused' ? 'rec' : 'paused' }), markRec: () => { const m = (st.marks || []).concat([st.recT || 0]); this.setState({ marks: m }); this.say('Moment marked at ' + this.fmt(st.recT || 0)); },
      askRec: () => this.say('AI: ask about what was said so far (Ask during a recording)'), hideRec: () => this.say('Recording keeps going in the status bar'),
      playIcon: st.playing ? 'pause' : 'play', togglePlay: () => this.togglePlay(), playLabel: st.playing ? 'Pause' : 'Play',
      playTime: this.fmt(st.playT || 830) + ' / 1:12:40', scrubStyle: 'width:' + ((st.playT || 830) / 4360 * 100).toFixed(2) + '%', knobStyle: 'left:' + ((st.playT || 830) / 4360 * 100).toFixed(2) + '%',
      scrub: (e) => { const r = e.currentTarget.getBoundingClientRect(); const f = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)); this.seek(Math.round(f * 4360)); },
      back15: () => this.seek(Math.max(0, (st.playT || 830) - 15)), fwd15: () => this.seek(Math.min(4360, (st.playT || 830) + 15)),
      speedLabel: (st.speed || 1) + '×', cycleSpeed: () => this.setState({ speed: { 1: 1.25, 1.25: 1.5, 1.5: 2, 2: 1 }[st.speed || 1] }),
      closePlayer: () => { if (this._pt) clearInterval(this._pt); this._pt = null; this.setState({ rec: 'off', playing: false }); },
      playLecture: () => this.openPlayer(830),
      replayLabel: { follow: 'Follow', dim: 'Dim the future', build: 'Build up', off: 'Off' }[st.replay || 'dim'],
      rpFollow: this.on({ replay: 'follow', menu: null }), rpDim: this.on({ replay: 'dim', menu: null }), rpBuild: this.on({ replay: 'build', menu: null }), rpOff: this.on({ replay: 'off', menu: null }),
      rpFollowOn: st.replay === 'follow', rpDimOn: (st.replay || 'dim') === 'dim', rpBuildOn: st.replay === 'build', rpOffOn: st.replay === 'off',
      rpFollowCls: st.replay === 'follow' ? 'on' : '', rpDimCls: (st.replay || 'dim') === 'dim' ? 'on' : '', rpBuildCls: st.replay === 'build' ? 'on' : '', rpOffCls: st.replay === 'off' ? 'on' : '',
      ...(() => { const t = st.playT || 830; const p = this.pageAt(t); const on = st.rec === 'player' && this.keyOf(cur) === p && st.showInk !== false; const f = (t - (p - 1) * 390) / 390; const y = Math.round(${dv.R0 - (pad ? 60 : 50)} + f * ${(pad ? 17 : 22) * dv.RULE});
        const mode = st.replay || 'dim';
        return { veilOn: on && (mode === 'dim' || mode === 'build'), veilStyle: 'top:' + y + 'px;background:var(--page);opacity:' + (mode === 'build' ? 1 : 0.74), nowOn: on && mode !== 'off', nowStyle: 'top:' + (y - ${dv.RULE}) + 'px;height:' + ${dv.RULE} + 'px',
          stamps: st.rec === 'player' ? [0, 3, 6, 9, 12, 15].map((r) => { const tt = (this.keyOf(cur) - 1) * 390 + Math.round(r / ${pad ? 17 : 22} * 390); return { label: this.fmt(tt), style: 'top:' + (${dv.R0} + r * ${dv.RULE} - ${dv.RULE - 4}) + 'px', go: () => this.seek(tt + ${pad ? 0 : 0}) }; }) : [] }; })(),
      showInk: st.showInk !== false, flipShowInk: () => this.setState({ showInk: st.showInk === false }), followPage: st.followPage !== false, flipFollow: () => this.setState({ followPage: st.followPage === false }),
      leadIn: st.leadIn !== false, flipLeadIn: () => this.setState({ leadIn: st.leadIn === false }), skipSilence: !!st.skipSilence, flipSkip: () => this.setState({ skipSilence: !st.skipSilence }),
      keepPlaying: !!st.keepPlaying, flipKeep: () => this.setState({ keepPlaying: !st.keepPlaying }), writeAlong: !!st.writeAlong, flipWriteAlong: () => this.setState({ writeAlong: !st.writeAlong }),
      recCount: (st.recs || 1), extraRec: (st.recs || 1) > 1, extraRecName: 'Recording ' + (st.recs || 1),
      clearStamps: () => this.say('Audio time stamps cleared for this notebook'), importAudio: () => this.say('Choose an M4A file to import'),
      // settings toggles
      flowV: (st.flow || 'v') === 'v' ? 'on' : '', flowH: st.flow === 'h' ? 'on' : '', setFlowV: this.on({ flow: 'v' }), setFlowH: this.on({ flow: 'h' }),
      dirL: st.rtl ? '' : 'on', dirR: st.rtl ? 'on' : '', setLtr: this.on({ rtl: false }), setRtl: this.on({ rtl: true }),
      openRead: !!st.openRead, flipOpenRead: () => this.setState({ openRead: !st.openRead }), liveAll: !!st.liveAll, flipLiveAll: () => this.setState({ liveAll: !st.liveAll }),
      scribble: st.scribbleErase !== false, flipScribble: () => this.setState({ scribbleErase: st.scribbleErase === false }),
      fdAuto: (st.finger || 'auto') === 'auto' ? 'on' : '', fdAlways: st.finger === 'always' ? 'on' : '', fdNever: st.finger === 'never' ? 'on' : '', setFdAuto: this.on({ finger: 'auto' }), setFdAlways: this.on({ finger: 'always' }), setFdNever: this.on({ finger: 'never' }),
      holdOff: this.on({ hold: 'off' }), holdShort: this.on({ hold: 'short' }), holdLong: this.on({ hold: 'long' }), holdOffOn: st.hold === 'off' ? 'on' : '', holdShortOn: (st.hold || 'short') === 'short' ? 'on' : '', holdLongOn: st.hold === 'long' ? 'on' : '',
      tbFloat: (st.tbPos || 'float') === 'float' ? 'on' : '', tbTop: st.tbPos === 'top' ? 'on' : '', tbSide: st.tbPos === 'side' ? 'on' : '', setTbFloat: this.on({ tbPos: 'float' }), setTbTop: this.on({ tbPos: 'top' }), setTbSide: this.on({ tbPos: 'side' }),
      palmS: st.palm === 's' ? 'on' : '', palmM: (st.palm || 'm') === 'm' ? 'on' : '', palmL: st.palm === 'l' ? 'on' : '', setPalmS: this.on({ palm: 's' }), setPalmM: this.on({ palm: 'm' }), setPalmL: this.on({ palm: 'l' }),
      // export
      ...(() => { const out = {}; ['pdf', 'png', 'ink', 'md', 'zip'].forEach((x) => { out['fmt_' + x] = (st.fmt || 'pdf') === x ? 'on' : ''; out['setFmt_' + x] = this.on({ fmt: x }); });
        ['all', 'this', 'pick'].forEach((x) => { out['ep_' + x] = (st.expPages || 'all') === x ? 'on' : ''; out['setEp_' + x] = this.on({ expPages: x }); });
        ['links', 'text', 'hidden', 'tape', 'recs', 'hist'].forEach((x, i) => { const def = i < 2; const on = (st.inc || {})[x] ?? def; out['inc_' + x] = on; out['flipInc_' + x] = () => this.setState({ inc: Object.assign({}, st.inc, { [x]: !on }) }); });
        const base = (st.expPages === 'this' ? 0.4 : 4.2) * ({ pdf: 1, png: 1.6, ink: 1.1, md: 0.7, zip: 1.3 }[st.fmt || 'pdf']) + ((st.inc || {}).recs ? 38 : 0);
        out.expSize = 'About ' + (Math.round(base * 10) / 10) + ' MB'; return out; })(),
      doExport: () => { this.setState({ sheet: null }); this.say('Exported "Lecture 14 — Thermodynamics" · ' + ({ pdf: 'PDF', png: 'PNG images', ink: 'Inkstead notebook', md: 'Markdown and images', zip: 'Archive' })[st.fmt || 'pdf']); },
      // version history (per page)
      versions: [['Today, 9:41', 'Edited', 'Current version', 9], ['Today, 9:20', 'Before a large change', '4 lines and the diagram added after this', 5], ['Today, 9:05', 'Edited on Sam\\'s iPhone', 'Changed on another device', 3], ['Mon 8 Dec', 'Named: Before the lecture', 'Empty page with the title', 1]].map(([w, why, sub, lines], i) => ({ w, why, sub, cls: (st.ver || 0) === i ? 'on' : '', pick: this.on({ ver: i }), cur: i === 0 })),
      verLines: [9, 5, 3, 1][st.ver || 0], verIsCur: (st.ver || 0) === 0, verOld: (st.ver || 0) > 0,
      ...(() => { const r = {}; [0, 1, 2, 3].forEach((i) => { r['ver' + i] = (st.ver || 0) === i; }); return r; })(),
      restoreVer: () => { this.setState({ sheet: null, ver: 0 }); this.say('Page ' + (idx + 1) + ' restored · the newer version is kept in history'); },
      copyVer: () => { this.setState({ sheet: null }); this.say('Copied as a new notebook: "Lecture 14 (9:20)"'); }, nameVer: () => this.say('Named "Before exam edits"'),
      // cards, AI
      cardSave: () => { this.setState({ sheet: null }); this.inkSelectNone(); this.say('Card added to Thermodynamics · first review tomorrow'); },
      cardDeckOpen: () => this.say('Decks: Thermodynamics, Organic chemistry, German B1 verbs'),
      aiAdd: () => { this.setState({ sheet: null }); this.say('4 cards added to Thermodynamics'); }, aiInsert: () => { this.setState({ sheet: null }); this.say('Summary inserted at the top of page 1'); },
      draftQ: this.on({ draftKind: 'q' }), draftC: this.on({ draftKind: 'c' }), draftB: this.on({ draftKind: 'b' }), draftQOn: (st.draftKind || 'b') === 'q' ? 'on' : '', draftCOn: st.draftKind === 'c' ? 'on' : '', draftBOn: (st.draftKind || 'b') === 'b' ? 'on' : '',
      // misc
      toast: st.toast, toastOn: !!st.toast,
      tipOn: !!st.tip && st.open >= 2 && !st.readMode && !st.trayOpen && !st.colorPop && !st.moreTools && !st.menu && !st.sheet && !st.insp, closeTip: this.on({ tip: false }), fingerOn: st.finger === 'always', flipFinger: () => this.setState({ finger: st.finger === 'always' ? 'auto' : 'always' }),
      zoomOn: !!st.zoom, toggleZoom: this.on({ zoom: !st.zoom, menu: null }), zoomNext: () => this.setState({ zoomY: (st.zoomY || 0) + 1 }), zoomMove: () => this.setState({ zoomX: ((st.zoomX || 0) + 1) % 3 }),
      screenCant: sc === 'Cannot open', screenRO: sc === 'Read only', screenEmptyTip: sc === 'Empty page' || key === 'blank' && !ink.count,
      laser: () => { this.setState({ moreTools: false, sheet: null }); this.say('Laser: trail fades after 1.5 s'); },
      insSpace: () => { this.setState({ moreTools: false, sheet: null }); this.say('Insert space: drag down from where you want room'); },
      customize: () => { this.setState({ moreTools: false, sheet: null }); this.say('Drag tools into the tray. Up to 16 slots.'); },
      backToRead: this.on({ readMode: false }),
      ...this.extraVals(st),
    };
    const pk = {}; for (let q = 1; q <= 12; q++) pk['k' + q] = key === q; pk.kb = key === 'blank'; Object.assign(v, pk);
    return v;
  }
  extraVals() { return {}; }`;
};
