// Math (iPad + iPhone): a handwritten problem page with live math answers (Off / This page / Notebook),
// "Read as" corrections that recompute, the formula sheet (LaTeX, other readings, symbols, evaluate, solve,
// angles, number format, answer colour, math model download, copy, insert) and the graph sheet (functions,
// slider, reset view, Zero / Minimum / Maximum / Intersection marks, trace, insert graph). Pens draw on the page.
'use strict';
const L = require('./lib');
const { page, S, K, icon, OUT, path, ifv, group, segRow, INK_PLUS, TRAY_LOGIC, INK_CSS, barrelBtn, swatches } = L;

function build(dev) {
  const pad = dev === 'ipad'; const dv = K.DEV[dev]; const W = dv.W, H = dv.H;
  const X = dv.X, F = dv.F, RULE = dv.RULE, R0 = dv.R0; const base = (k) => R0 + RULE * k - 3;
  const GW = pad ? 560 : 354, GH = pad ? 330 : 250;

  // ---------- the page: handwriting rows; some rows are tappable and carry live answers ----------
  const ans = (hole) => `${ifv('liveOn', `<span class="ma-ans {{ ansCls }}" sc-key="{{ ansKey }}">{{ ${hole} }}</span>`)}`;
  const rowsIpad = [
    [1, '1)&nbsp; v = {{ vText }} m/s', 'rowV'], [2, '&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; t = 2.5 s'], [3, '&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; s = v · t = ' + ans('aS'), 'rowS'],
    [5, '2)&nbsp; T<sub>h</sub> = 500 K,&nbsp; T<sub>c</sub> = 300 K'], [6, '&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; η = 1 − T<sub>c</sub> / T<sub>h</sub> = ' + ans('aEta'), 'rowEta'],
    [8, '3)&nbsp; W = 2 · 8.31 · 300 · ln 2 = ' + ans('aW'), 'rowW'],
    [10, '4)&nbsp; x² − 5x + 6 = 0', 'rowQ'], [12, '5)&nbsp; sin 30° = ' + ans('aSin'), 'rowSin'],
  ];
  const fs = pad ? F : F - 1;
  const lines = rowsIpad.map(([r, html, hit]) => {
    const l = K.line(X, base(r), fs, html, { color: 'a', rot: [-0.3, 0.2, -0.2, 0.3][r % 4] });
    return hit ? l.replace('<div class="hand ic-a" style="', `<div class="hand ic-a ma-hit {{ ${hit}Cls }}" onClick="{{ ${hit} }}" role="button" aria-label="Select this line" style="`) : l;
  }).join('');
  const solved = ifv('solvedOn', `<div class="anim-rise">${K.line(X + (pad ? 40 : 24), base(11), fs, '<span class="ma-ans {{ ansCls }}">x = 2 or x = 3</span>', { color: 'a', rot: -0.2 })}</div>`);
  const graphObj = ifv('graphOn', `<div class="anim-pop ma-gobj" style="${pad ? `left:640px;top:${base(3) - 40}px;width:440px;height:280px` : `left:${X}px;top:${base(13) + 8}px;width:340px;height:168px`}"><svg width="100%" height="100%" sc-camel-view-box="0 0 ${GW} ${GH}" preserveAspectRatio="none" aria-hidden="true"><path sc-camel-d="{{ gAxes }}" class="ma-axis"/><path sc-camel-d="{{ g1 }}" class="ma-f1"/><path sc-camel-d="{{ g2 }}" class="ma-f2"/></svg><span class="ma-gcap">y = x² − 5x + 6 &nbsp;·&nbsp; y = {{ aText }} sin x</span></div>`);
  const title = K.line(X, pad ? 152 : 162, dv.TF, 'Problem set 6', { color: 'a', rot: -0.6 }) + K.line(pad ? 860 : 270, pad ? 120 : 160, pad ? 24 : 18, 'Tue 9 Dec', { color: 'm' });
  const pageHtml = `<div class="page paper-lined pc-white" style="position:absolute;inset:0;--gap:${RULE}px;--top:${R0 - RULE + 1}px">${title}${lines}${solved}${graphObj}
<div style="position:absolute;inset:0;pointer-events:{{ inkPE }}" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(W, H, 'ink')}</div></div>`;

  // selection outline + bar for a tapped row
  const selBox = ifv('rowSel', `<div class="ma-sel anim-fade" style="{{ selBoxStyle }}"></div><div class="sel-bar" style="{{ selBarStyle }}" role="toolbar" aria-label="Selection">
<button onClick="{{ openFormula }}">${icon('math', 17)}Math</button><span class="sb-sep"></span><button onClick="{{ openReadAs }}">${icon('inkToText', 17)}Read as</button>${pad ? `<button onClick="{{ copyLatex }}">${icon('copy', 17)}Copy LaTeX</button>` : ''}<a href="${S.href(dev, 'AI')}" aria-label="Ask AI about this line">${icon('sparkle', 17)}${pad ? 'Ask' : ''}</a><button onClick="{{ clearSel }}" aria-label="Clear selection">${icon('close', 16)}</button></div>`);
  const readPop = ifv('readPop', `<div style="position:absolute;inset:0;z-index:70" onClick="{{ closePop }}"></div>${S.popover({ width: 320, style: '{{ readStyle }};z-index:71', body: `<div style="padding:14px 16px 14px"><div style="font:600 15px Inter">Read as</div><div class="sec" style="font:500 12.5px Inter;margin-top:2px">Pick what you wrote. Answers update.</div><div style="display:flex;flex-direction:column;gap:6px;margin-top:10px"><sc-for list="{{ readings }}" as="r" hint-placeholder-count="3"><button class="chip {{ r.cls }}" style="justify-content:flex-start;height:40px;font-family:'Source Serif 4',Georgia,serif;font-size:16px" onClick="{{ r.pick }}">{{ r.t }}</button></sc-for></div></div>` })}`);

  // ---------- formula sheet ----------
  const symbols = ['π', '√', '∫', 'Σ', 'θ', '≤', '≥', '±', '∞', 'α', 'β', 'Δ', '·', '÷', '²', '°'];
  const formulaBody = `<div class="ma-card"><div class="sec" style="font:600 12px Inter;margin-bottom:6px">Your handwriting</div><div class="hand ic-a" style="font-size:${pad ? 34 : 28}px;line-height:1.1">{{ fHand }}</div></div>
<div class="list-head" style="padding:14px 6px 6px;font:600 13px Inter;color:var(--label2)">Read as</div>
<div class="ma-card"><div class="ma-tex">{{ fType }}</div><input class="input ma-latex" value="{{ fLatex }}" onInput="{{ onLatex }}" aria-label="LaTeX"></div>
<div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:10px;align-items:center"><span class="sec" style="font:500 12.5px Inter;margin-right:2px">Other readings</span><sc-for list="{{ others }}" as="o" hint-placeholder-count="2"><button class="chip chip-s {{ o.cls }}" onClick="{{ o.pick }}" style="font-family:'JetBrains Mono',monospace;font-size:12px">{{ o.t }}</button></sc-for></div>
<div style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:8px;margin-top:16px">
<button class="ink-aid" onClick="{{ evaluate }}" style="height:64px">${icon('function', 21)}<span>Evaluate</span></button><button class="ink-aid {{ canSolveCls }}" onClick="{{ solve }}" style="height:64px">${icon('sigma', 21)}<span>Solve for x</span></button><button class="ink-aid" onClick="{{ openGraph }}" style="height:64px">${icon('graphChart', 21)}<span>Graph</span></button><button class="ink-aid {{ symOn }}" onClick="{{ toggleSym }}" style="height:64px">${icon('keyboard', 21)}<span>Symbols</span></button></div>
${ifv('symOpen', `<div class="ma-sym anim-rise">${symbols.map((c) => `<button onClick="{{ sym_${symbols.indexOf(c)} }}" aria-label="Insert ${c}">${c}</button>`).join('')}</div>`)}
${ifv('resOn', `<div class="ma-res anim-rise"><div class="sec" style="font:600 12px Inter">{{ resKind }}</div><div class="ma-tex" style="margin-top:4px">{{ resText }}</div><div style="display:flex;gap:8px;margin-top:10px"><button class="btn btn-filled btn-s" onClick="{{ insertRes }}">Insert result</button><button class="btn btn-gray btn-s" onClick="{{ copyPlain }}">Copy as text</button></div></div>`)}
${group('Settings', [segRow('Angles', [['Radians', 'setRad', 'radOn'], ['Degrees', 'setDeg', 'degOn']], { w: 200 }), segRow('Numbers', [['Auto', 'setFAuto', 'fAutoOn'], ['2 decimals', 'setF2', 'f2On'], ['Fraction', 'setFFrac', 'fFracOn']], { w: pad ? 280 : 230 }),
    `<div class="row"><span class="row-main"><span class="row-title" style="display:block">Answer pen colour</span></span><span style="display:flex;gap:2px">${swatches('ac', ['r', 'b', 'n', 't'], { small: true })}</span></div>`,
    ifv('modelNone', `<div class="row"><span class="row-main"><span class="row-title" style="display:block">Better math reading</span><span class="row-sub">Download the math model · 38 MB · runs on this device</span></span><button class="btn btn-tinted btn-s" onClick="{{ dlModel }}">${icon('download', 15)}Get</button></div>`, true),
    ifv('modelDl', `<div class="row" style="flex-direction:column;align-items:stretch;gap:8px"><div style="display:flex"><span class="row-title">Downloading the math model</span><span style="flex:1"></span><span class="sec num" style="font:500 13px Inter">{{ dlLabel }}</span></div><div class="sc-prog" style="margin-top:0"><b style="{{ dlBar }}"></b></div></div>`),
    ifv('modelDone', `<div class="row"><span class="row-main"><span class="row-title" style="display:block">Math model</span><span class="row-sub">Downloaded · 38 MB · used for all formulas</span></span><button class="btn btn-plain btn-s" onClick="{{ delModel }}" style="color:var(--danger)">Delete</button></div>`)])}
<div style="display:flex;gap:8px;margin-top:16px;flex-wrap:wrap"><button class="btn btn-gray btn-s" onClick="{{ copyLatex }}">${icon('copy', 15)}Copy LaTeX</button><button class="btn btn-gray btn-s" onClick="{{ copyPlain }}">Copy as text</button><span style="flex:1"></span><button class="btn btn-filled btn-s" onClick="{{ insertFormula }}">Insert as formula</button></div>`;

  // ---------- graph sheet ----------
  const graphBody = `<div class="ma-graph" style="width:100%;height:${GH}px" onClick="{{ trace }}" role="img" aria-label="Graph. Tap to trace.">
<svg width="100%" height="${GH}" sc-camel-view-box="0 0 ${GW} ${GH}" preserveAspectRatio="none" aria-hidden="true"><path sc-camel-d="{{ gGrid }}" class="ma-grid"/><path sc-camel-d="{{ gAxes }}" class="ma-axis"/>${ifv('f1On', `<path sc-camel-d="{{ g1 }}" class="ma-f1"/>`, true)}${ifv('f2On', `<path sc-camel-d="{{ g2 }}" class="ma-f2"/>`, true)}
<sc-for list="{{ marks }}" as="m" hint-placeholder-count="0"><circle sc-camel-cx="{{ m.x }}" sc-camel-cy="{{ m.y }}" r="5.5" class="ma-mark"/></sc-for>${ifv('traceOn', `<circle sc-camel-cx="{{ tr.x }}" sc-camel-cy="{{ tr.y }}" r="6" class="ma-trace"/>`)}</svg>
<sc-for list="{{ marks }}" as="m" hint-placeholder-count="0"><span class="ma-mlabel num" style="{{ m.style }}">{{ m.label }}</span></sc-for>${ifv('traceOn', `<span class="ma-mlabel num tr" style="{{ tr.style }}">{{ tr.label }}</span>`)}
<span class="ma-ticks num" style="left:6px;bottom:4px">{{ xminL }}</span><span class="ma-ticks num" style="right:6px;bottom:4px">{{ xmaxL }}</span></div>
<div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:12px;align-items:center">${[['Zero', 'mkZero'], ['Minimum', 'mkMin'], ['Maximum', 'mkMax'], ['Intersection', 'mkInt']].map(([l, h]) => `<button class="chip chip-s {{ ${h}On }}" onClick="{{ ${h} }}">${l}</button>`).join('')}<span style="${pad ? 'flex:1' : 'flex-basis:100%;height:0'}"></span><button class="gbtn" onClick="{{ gZoomOut }}" aria-label="Zoom out">${icon('zoomOut', 19)}</button><button class="gbtn" onClick="{{ gZoomIn }}" aria-label="Zoom in">${icon('zoomIn', 19)}</button><button class="btn btn-plain btn-s" onClick="{{ gReset }}">Reset view</button></div>
${group('Functions', [`<div class="row" style="gap:10px"><i class="ma-dot" style="background:var(--ink-b)"></i><span class="row-main ma-tex" style="font-size:17px">y = x² − 5x + 6</span><button class="gbtn {{ f1Eye }}" onClick="{{ flipF1 }}" aria-label="Show or hide the first function">${icon('eye', 19)}</button></div>`,
    `<div class="row" style="gap:10px"><i class="ma-dot" style="background:var(--ink-r)"></i><span class="row-main ma-tex" style="font-size:17px">y = a · sin x</span><button class="gbtn {{ f2Eye }}" onClick="{{ flipF2 }}" aria-label="Show or hide the second function">${icon('eye', 19)}</button></div>`])}
${group('Sliders', [`<div class="row" style="flex-direction:column;align-items:stretch;gap:2px;padding-top:12px"><div style="display:flex;justify-content:space-between"><span class="row-title ma-tex" style="font-size:16px">a</span><span class="sec num" style="font:500 14px Inter">{{ aText }}</span></div><input type="range" class="slider" min="0" max="40" value="{{ aV }}" onInput="{{ onA }}" aria-label="a" style="--v:{{ aPct }}"></div>`])}
<div style="display:flex;margin-top:16px"><span class="sec" style="font:500 12.5px Inter;align-self:center">Tap the graph to trace a point.</span><span style="flex:1"></span><button class="btn btn-filled btn-s" onClick="{{ insertGraph }}">Insert graph</button></div>`;

  const sheet = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'closeSheet' }, o));
  const sheets = ifv('shFormula', sheet({ title: 'Math', leading: { label: 'Done', onClick: 'closeSheet' }, width: 640, height: pad ? 740 : undefined, body: formulaBody }))
    + ifv('shGraph', sheet({ title: 'Graph', leading: { label: 'Back', onClick: 'backFormula' }, trailing: { label: 'Done', bold: true, onClick: 'closeSheet' }, width: 640, height: pad ? 740 : undefined, body: graphBody }));

  const moreMenu = ifv('menuMore', `<div style="position:absolute;inset:0;z-index:80" onClick="{{ closeMenu }}"></div>${S.menu({ style: pad ? 'right:24px;top:88px;z-index:81;width:290px' : 'right:12px;top:104px;z-index:81;width:290px', items: [{ head: 'Live math' }, { label: 'Off', icon: 'minus', onClick: 'liveOff', check: 'liveOffOn' }, { label: 'This page', icon: 'math', onClick: 'livePage', check: 'livePageOn' }, { label: 'Notebook', icon: 'notebook', onClick: 'liveNb', check: 'liveNbOn' }, { sep: true }, { label: 'Math settings…', icon: 'sliders', onClick: 'openFormulaQ' }, { label: 'Graph…', icon: 'graphChart', onClick: 'openGraphQ' }, { label: 'Open in notebook', icon: 'notebook', href: S.href(dev, 'Notebook') }] })}`);

  const logic = INK_PLUS + TRAY_LOGIC + `
  componentWillUnmount() { this.stop(); if (this._toastT) clearTimeout(this._toastT); if (this._dl) clearInterval(this._dl); }
  say(msg) { if (this._toastT) clearTimeout(this._toastT); this.setState({ toast: msg }); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  inkTouched() { const st = this.state; if (st.sel || st.pop || st.menu || st.trayOpen) this.setState({ sel: null, pop: null, menu: null, trayOpen: false }); }
  setLive(m) { const n = m === 'off' ? 0 : 4; this.setState({ live: m, menu: null, ansKey: (this.state.ansKey || 0) + 1 }); this.say(m === 'off' ? 'Live math off' : 'Live math on' + (m === 'nb' ? ' for the whole notebook' : ' for this page') + ' · ' + n + ' answers'); }
  num(x, unit) {
    const f = this.state.fmt || 'auto';
    if (f === 'frac') { for (let d = 1; d <= 12; d++) { const n = x * d; if (Math.abs(n - Math.round(n)) < 1e-9) return (d === 1 ? Math.round(n) : Math.round(n) + '/' + d) + (unit ? ' ' + unit : ''); } }
    const s = f === '2' ? x.toFixed(2) : (Math.abs(x) >= 1000 ? String(Math.round(x)) : String(Math.round(x * 1000) / 1000));
    return s.replace('-', '−') + (unit ? ' ' + unit : '');
  }
  formulas() {
    const st = this.state; const v = st.vRead || 3; const deg = (st.angle || 'deg') === 'deg';
    return {
      rowS: { hand: 's = v · t =', type: 's = v · t', latex: 's = v \\\\cdot t', res: ['Value', 's = ' + this.num(v * 2.5, 'm')], others: ['s = v t', 's = v + t'] },
      rowEta: { hand: 'η = 1 − Tc / Th =', type: 'η = 1 − Tc / Th', latex: '\\\\eta = 1 - T_c / T_h', res: ['Value', 'η = ' + this.num(0.4)], others: ['n = 1 - Tc/Th', 'η = 1 - Tc - Th'] },
      rowW: { hand: 'W = 2 · 8.31 · 300 · ln 2 =', type: 'W = 2 · 8.31 · 300 · ln 2', latex: 'W = 2 \\\\cdot 8.31 \\\\cdot 300 \\\\cdot \\\\ln 2', res: ['Value', 'W = ' + this.num(2 * 8.31 * 300 * Math.LN2, 'J')], others: ['W = 2 · 8.31 · 300 · In 2'] },
      rowQ: { hand: 'x² − 5x + 6 = 0', type: (st.qRead || 0) === 1 ? 'x² − 5x + b = 0' : (st.qRead || 0) === 2 ? 'x2 − 5x + 6 = 0' : 'x² − 5x + 6 = 0', latex: (st.qRead || 0) === 1 ? 'x^2 - 5x + b = 0' : (st.qRead || 0) === 2 ? 'x2 - 5x + 6 = 0' : 'x^2 - 5x + 6 = 0',
        res: (st.qRead || 0) === 1 ? ['Solve for x', 'Needs a value for b'] : (st.qRead || 0) === 2 ? ['Solve for x', 'x = 2'] : ['Solve for x', 'x = 2 or x = 3'], others: ['x^2 - 5x + b = 0', 'x2 - 5x + 6 = 0'], solve: true },
      rowSin: { hand: 'sin 30° =', type: 'sin 30°', latex: '\\\\sin 30^\\\\circ', res: ['Value', 'sin 30° = ' + this.num(deg ? 0.5 : Math.sin(30), '')], others: ['sin 30', 'sin 3o'] },
      rowV: { hand: 'v = ' + v + ' m/s', type: 'v = ' + v + ' m/s', latex: 'v = ' + v + '\\\\,\\\\mathrm{m/s}', res: ['Value', 'v = ' + v + ' m/s'], others: ['v = 8 m/s', 'ν = 3 m/s'] },
    };
  }
  gx(x) { const v = this.gview(); return (x - v[0]) / (v[1] - v[0]) * ${GW}; }
  gy(y) { const v = this.gview(); return ${GH} - (y - v[2]) / (v[3] - v[2]) * ${GH}; }
  gview() { const z = this.state.gz || 1; const cx = 2.5, cy = 2.5; return [cx - 3.5 * z, cx + 3.5 * z, cy - 4.5 * z, cy + 4.5 * z]; }
  path(f) { const v = this.gview(); let d = ''; for (let i = 0; i <= 140; i++) { const x = v[0] + (v[1] - v[0]) * i / 140; const y = f(x); const py = Math.max(-200, Math.min(${GH} + 200, this.gy(y))); d += (i ? 'L' : 'M') + this.gx(x).toFixed(1) + ' ' + py.toFixed(1); } return d; }
  roots(f) { const v = this.gview(); const out = []; let px = v[0], py = f(px); for (let i = 1; i <= 400; i++) { const x = v[0] + (v[1] - v[0]) * i / 400; const y = f(x); if (py === 0 || py * y < 0) { let a = px, b = x; for (let k = 0; k < 40; k++) { const m = (a + b) / 2; if (f(a) * f(m) <= 0) b = m; else a = m; } out.push((a + b) / 2); } px = x; py = y; } return out; }
  vals() {
    const st = this.state; const ink = this.inkVals('mp'); const tb = this.trayVals('mp'); const k = this._ink(); const pad = ${pad};
    const live = st.live || 'page'; const liveOn = live !== 'off'; const v = st.vRead || 3; const deg = (st.angle || 'deg') === 'deg';
    const F = this.formulas(); const sel = st.sel; const cur = F[st.fid || sel || 'rowQ'];
    const a = (st.aV ?? 15) / 10; const f1 = (x) => x * x - 5 * x + 6, f2 = (x) => a * Math.sin(x);
    const gv = this.gview(); const mk = st.marks || {}; const marks = [];
    const pt = (x, y, label) => { const px = this.gx(x), py = this.gy(y); if (px < 0 || px > ${GW} || py < 0 || py > ${GH}) return; marks.push({ x: px.toFixed(1), y: py.toFixed(1), label, style: 'left:' + (px / ${GW} * 100).toFixed(2) + '%;top:' + (py - 30).toFixed(0) + 'px' }); };
    const r2 = (n) => (Math.round(n * 100) / 100).toString().replace('-', '−');
    if (mk.zero) this.roots(f1).forEach((x) => pt(x, 0, '(' + r2(x) + ', 0)'));
    if (mk.min) pt(2.5, -0.25, 'min (2.5, −0.25)');
    if (mk.max && a > 0) { [Math.PI / 2, Math.PI / 2 + 2 * Math.PI].forEach((x) => pt(x, a, 'max (' + r2(x) + ', ' + r2(a) + ')')); }
    if (mk.inter) this.roots((x) => f1(x) - f2(x)).forEach((x) => pt(x, f1(x), '(' + r2(x) + ', ' + r2(f1(x)) + ')'));
    let grid = ''; for (let x = Math.ceil(gv[0]); x <= gv[1]; x++) grid += 'M' + this.gx(x).toFixed(1) + ' 0V${GH}'; for (let y = Math.ceil(gv[2]); y <= gv[3]; y++) grid += 'M0 ' + this.gy(y).toFixed(1) + 'H${GW}';
    const axes = 'M0 ' + this.gy(0).toFixed(1) + 'H${GW}M' + this.gx(0).toFixed(1) + ' 0V${GH}';
    const tr = st.tx != null ? (() => { const y = f1(st.tx); const px = this.gx(st.tx), py = this.gy(y); return { x: px.toFixed(1), y: py.toFixed(1), label: '(' + r2(st.tx) + ', ' + r2(y) + ')', style: 'left:' + (px / ${GW} * 100).toFixed(2) + '%;top:' + Math.max(0, py - 32).toFixed(0) + 'px' }; })() : null;
    const rows = ['rowV', 'rowS', 'rowEta', 'rowW', 'rowQ', 'rowSin'];
    const rowIdx = { rowV: 1, rowS: 3, rowEta: 6, rowW: 8, rowQ: 10, rowSin: 12 };
    const rowW = { rowV: pad ? 250 : 190, rowS: pad ? 360 : 250, rowEta: pad ? 420 : 300, rowW: pad ? 520 : 352, rowQ: pad ? 300 : 210, rowSin: pad ? 300 : 210 };
    const by = sel ? ${R0} + ${RULE} * rowIdx[sel] - 3 : 0;
    const out = {
      ink, tb, noop: () => {}, inkPE: (k.tool === 'lasso' || ['fountain', 'ballpoint', 'highlighter', 'eraser'].indexOf(k.tool) >= 0) && st.pen ? 'auto' : 'none',
      liveOn, ansKey: st.ansKey || 0, ansCls: 'ic-' + (st.ac || 'r'), vText: String(v), aText: r2(a),
      aS: this.num(v * 2.5, 'm'), aEta: this.num(0.4), aW: this.num(2 * 8.31 * 300 * Math.LN2, 'J'), aSin: this.num(deg ? 0.5 : Math.sin(30)),
      liveOff: () => this.setLive('off'), livePage: () => this.setLive('page'), liveNb: () => this.setLive('nb'), liveOffOn: live === 'off', livePageOn: live === 'page', liveNbOn: live === 'nb',
      segOff: live === 'off' ? 'on' : '', segPage: live === 'page' ? 'on' : '', segNb: live === 'nb' ? 'on' : '',
      rowSel: !!sel && !st.sheet, selBoxStyle: sel ? 'left:' + (${X} - 12) + 'px;top:' + (by - ${RULE} + 2) + 'px;width:' + (rowW[sel] + 24) + 'px;height:' + (${RULE} + 10) + 'px' : '',
      selBarStyle: sel ? 'left:' + Math.max(${pad ? 200 : 160}, Math.min(${W} - ${pad ? 200 : 160}, ${X} + rowW[sel] / 2)) + 'px;top:' + (by - ${RULE} - 58) + 'px' : 'display:none',
      clearSel: this.on({ sel: null }), openFormula: () => this.setState({ sheet: 'formula', fid: sel, res: null, pop: null }), openFormulaQ: () => this.setState({ sheet: 'formula', fid: 'rowQ', res: null, menu: null }),
      openGraphQ: () => this.setState({ sheet: 'graph', fid: 'rowQ', menu: null }),
      openReadAs: this.on({ pop: 'read' }), readPop: st.pop === 'read' && !!sel, closePop: this.on({ pop: null }),
      readStyle: sel ? 'left:' + Math.max(12, Math.min(${W} - 332, ${X})) + 'px;top:' + (by + 16) + 'px' : 'display:none',
      readings: sel === 'rowV' ? [3, 8, 'ν'].map((x) => ({ t: x === 'ν' ? 'ν = 3 m/s (Greek nu)' : 'v = ' + x + ' m/s', cls: (x === v) ? 'on' : '', pick: () => { if (x === 'ν') { this.setState({ pop: null }); this.say('Read as ν: s now needs a value for v'); return; } this.setState({ vRead: x, pop: null, ansKey: (st.ansKey || 0) + 1 }); this.say('Read as v = ' + x + ' m/s · s updated'); } }))
        : sel === 'rowQ' ? ['x² − 5x + 6 = 0', 'x² − 5x + b = 0', 'x2 − 5x + 6 = 0'].map((t, i) => ({ t, cls: (st.qRead || 0) === i ? 'on' : '', pick: () => this.setState({ qRead: i, pop: null }) }))
        : sel ? [F[sel].type].concat(F[sel].others).map((t, i) => ({ t, cls: i ? '' : 'on', pick: () => this.setState({ pop: null }) })) : [],
      toast: st.toast, toastOn: !!st.toast,
      // formula sheet
      shFormula: st.sheet === 'formula', shGraph: st.sheet === 'graph', closeSheet: this.on({ sheet: null, sel: null, sym: false }), backFormula: this.on({ sheet: 'formula' }),
      fHand: cur.hand, fType: st.latexEdit != null && st.latexFor === (st.fid || sel) ? st.latexEdit.replace(/\\^2/g, '²').replace(/\\\\cdot/g, '·') : cur.type, fLatex: st.latexEdit != null && st.latexFor === (st.fid || sel) ? st.latexEdit : cur.latex,
      onLatex: (e) => this.setState({ latexEdit: e.target.value, latexFor: st.fid || sel }),
      others: cur.others.map((t, i) => ({ t, cls: '', pick: () => { if ((st.fid || sel) === 'rowQ') this.setState({ qRead: i + 1, res: null }); else this.say('Read as ' + t); } })),
      evaluate: () => this.setState({ res: 'eval' }), solve: () => cur.solve ? this.setState({ res: 'solve' }) : this.say('Nothing to solve: there is no unknown here'), canSolveCls: cur.solve ? '' : 'is-disabled',
      resOn: !!st.res, resKind: st.res === 'solve' ? 'Solve for x' : 'Evaluate', resText: st.res === 'solve' ? cur.res[1] : cur.solve ? 'x² − 5x + 6 (no single value; use Solve)' : cur.res[1],
      insertRes: () => { this.setState({ sheet: null, sel: null, solved: (st.fid || sel) === 'rowQ' ? true : st.solved, res: null }); this.say('Inserted the result on the page'); },
      insertFormula: () => { this.setState({ sheet: null, sel: null }); this.say('Inserted as a typed formula'); },
      copyLatex: () => { this.setState({ sel: null }); this.say('Copied LaTeX: ' + (sel ? F[sel].latex : cur.latex).replace(/\\\\\\\\/g, '\\\\')); }, copyPlain: () => this.say('Copied as text'),
      toggleSym: () => this.setState({ sym: !st.sym }), symOpen: !!st.sym, symOn: st.sym ? 'on' : '',
      ...Object.fromEntries(${JSON.stringify(symbols)}.map((c, i) => ['sym_' + i, () => this.setState({ latexEdit: (st.latexEdit != null && st.latexFor === (st.fid || sel) ? st.latexEdit : cur.latex) + c, latexFor: st.fid || sel })])),
      setRad: () => { this.setState({ angle: 'rad', ansKey: (st.ansKey || 0) + 1 }); }, setDeg: () => this.setState({ angle: 'deg', ansKey: (st.ansKey || 0) + 1 }), radOn: deg ? '' : 'on', degOn: deg ? 'on' : '',
      setFAuto: this.on({ fmt: 'auto' }), setF2: this.on({ fmt: '2' }), setFFrac: this.on({ fmt: 'frac' }), fAutoOn: (st.fmt || 'auto') === 'auto' ? 'on' : '', f2On: st.fmt === '2' ? 'on' : '', fFracOn: st.fmt === 'frac' ? 'on' : '',
      ac: Object.fromEntries(['r', 'b', 'n', 't'].flatMap((c) => [['c_' + c, (st.ac || 'r') === c ? 'on' : ''], ['pick_' + c, () => this.setState({ ac: c, ansKey: (st.ansKey || 0) + 1 })]])),
      modelNone: !st.model, modelDl: st.model === 'dl', modelDone: st.model === 'done', dlLabel: (st.dlPct || 0) + '% of 38 MB', dlBar: 'width:' + (st.dlPct || 0) + '%',
      dlModel: () => { this.setState({ model: 'dl', dlPct: 0 }); if (this._dl) clearInterval(this._dl); this._dl = setInterval(() => { const p = (this.state.dlPct || 0) + 9; if (p >= 100) { clearInterval(this._dl); this._dl = null; this.setState({ model: 'done', dlPct: 100 }); this.say('Math model ready'); } else this.setState({ dlPct: p }); }, 260); },
      delModel: () => { this.setState({ model: null }); this.say('Math model deleted · 38 MB freed'); },
      // graph
      openGraph: this.on({ sheet: 'graph' }), g1: this.path(f1), g2: this.path(f2), gGrid: grid, gAxes: axes, marks, traceOn: !!tr, tr: tr || {},
      xminL: r2(gv[0]), xmaxL: r2(gv[1]),
      trace: (e) => { const r = e.currentTarget.getBoundingClientRect(); const x = gv[0] + (e.clientX - r.left) / r.width * (gv[1] - gv[0]); this.setState({ tx: Math.round(x * 100) / 100 }); },
      ...Object.fromEntries([['mkZero', 'zero'], ['mkMin', 'min'], ['mkMax', 'max'], ['mkInt', 'inter']].flatMap(([h, key]) => [[h, () => this.setState({ marks: Object.assign({}, mk, { [key]: !mk[key] }) })], [h + 'On', mk[key] ? 'on' : '']])),
      gZoomIn: () => this.setState({ gz: Math.max(0.4, (st.gz || 1) / 1.4) }), gZoomOut: () => this.setState({ gz: Math.min(3, (st.gz || 1) * 1.4) }), gReset: this.on({ gz: 1, tx: null, marks: {} }),
      f1On: st.f1 !== false, f2On: st.f2 !== false, flipF1: () => this.setState({ f1: st.f1 === false }), flipF2: () => this.setState({ f2: st.f2 === false }), f1Eye: st.f1 === false ? 'is-off' : '', f2Eye: st.f2 === false ? 'is-off' : '',
      aV: st.aV ?? 15, aPct: ((st.aV ?? 15) / 40 * 100) + '%', onA: (e) => this.setState({ aV: +e.target.value }),
      insertGraph: () => { this.setState({ sheet: null, sel: null, graph: true }); this.say('Graph inserted on the page'); }, graphOn: !!st.graph, solvedOn: !!st.solved,
      // chrome
      undo: () => this.inkUndo(), redo: () => this.inkRedo(), undoCls: k.undo.length ? '' : 'is-disabled', redoCls: k.redo.length ? '' : 'is-disabled',
      menuMore: st.menu === 'more', openMore: this.on({ menu: st.menu === 'more' ? null : 'more' }), closeMenu: this.on({ menu: null }),
      pens: Object.fromEntries(['fountain', 'ballpoint', 'highlighter', 'eraser', 'lasso'].flatMap((t) => [['t_' + t, st.pen && k.tool === t ? 'on' : ''], ['set_' + t, () => { this.setState({ pen: true, sel: null }); if (k.tool !== t) this.selectTool(t); }]])),
      handCls: st.pen ? '' : 'on', setHand: this.on({ pen: false }),
    };
    rows.forEach((r) => { out[r] = () => { if (st.pen) return; this.setState({ sel: st.sel === r ? null : r, pop: null }); }; out[r + 'Cls'] = st.sel === r ? 'is-sel' : ''; });
    return out;
  }
  inkSelected_(n) { if (n) { this.setState({ sheetHint: true }); this.say('Tap Math in the bar to read the selection as a formula'); } }`;

  const tray = `<div class="glass" role="toolbar" aria-label="Tools" style="position:absolute;${pad ? 'left:50%;transform:translateX(-50%);bottom:16px;height:84px;padding:0 14px' : 'left:12px;right:12px;bottom:26px;height:80px;padding:0 10px;justify-content:space-between'};border-radius:30px;display:flex;align-items:flex-end;gap:4px;z-index:30;{{ tb.vars }}">
<span style="align-self:center"><button class="gbtn {{ handCls }}" onClick="{{ setHand }}" aria-label="Tap lines to select">${icon('hand', 22)}</button></span>
${['fountain', 'ballpoint', 'highlighter', 'eraser', 'lasso'].map((t) => barrelBtn(t, 'pens', pad ? { w: 46, h: 78, aw: 32, ah: 74 } : { w: 42, h: 74, aw: 30, ah: 70 })).join('')}
${pad ? `<span class="gsep" style="align-self:center;margin:0 6px"></span><span style="align-self:center;display:flex">${swatches('tb', ['a', 'r', 'b'], { small: true })}</span>` : ''}</div>`;
  const liveSeg = S.segmented([{ label: 'Off', onClick: 'liveOff', on: 'segOff' }, { label: 'This page', onClick: 'livePage', on: 'segPage' }, { label: 'Notebook', onClick: 'liveNb', on: 'segNb' }], { small: true, style: 'width:250px' });
  const chrome = pad
    ? `<div class="glass title-pill" style="position:absolute;left:16px;top:28px;max-width:420px;z-index:20"><a class="gbtn" href="${S.href(dev, 'Notebook')}" aria-label="Back to the notebook">${icon('back', 22, { sw: 2 })}</a><div class="tp-text" style="padding-left:4px"><span class="tp-title">Problem set 6</span><span class="tp-sub">Physics 201 · Page 2 of 4</span></div></div>
<div class="glass" style="position:absolute;left:50%;transform:translateX(-50%);top:28px;height:52px;display:flex;align-items:center;gap:8px;padding:0 6px 0 14px;z-index:20">${icon('math', 18)}<span style="font:600 13.5px Inter;white-space:nowrap">Live math</span>${liveSeg}</div>
<div style="position:absolute;right:24px;top:28px;display:flex;gap:12px;z-index:20"><div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="gbtn {{ undoCls }}" onClick="{{ undo }}" aria-label="Undo">${icon('undo', 22)}</button><button class="gbtn {{ redoCls }}" onClick="{{ redo }}" aria-label="Redo">${icon('redo', 22)}</button></div><div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="gbtn" onClick="{{ openGraphQ }}" aria-label="Graph">${icon('graphChart', 21)}</button><button class="gbtn" onClick="{{ openMore }}" aria-label="More">${icon('more', 22, { sw: 2.6 })}</button></div></div>`
    : `<div style="position:absolute;left:16px;top:56px;z-index:20">${S.glassBtn({ icon: 'back', label: 'Back to the notebook', href: S.href(dev, 'Notebook') })}</div>
<div style="position:absolute;left:80px;right:150px;top:58px;text-align:center;line-height:1.2;z-index:20;pointer-events:none"><div style="font:600 15px Inter">Problem set 6</div><div class="sec" style="font:500 12px Inter">Live math · {{ liveName }}</div></div>
<div class="glass" style="position:absolute;right:12px;top:56px;height:44px;display:flex;align-items:center;padding:0 2px;z-index:20"><button class="gbtn {{ undoCls }}" onClick="{{ undo }}" aria-label="Undo">${icon('undo', 21)}</button><button class="gbtn" onClick="{{ openGraphQ }}" aria-label="Graph">${icon('graphChart', 21)}</button><button class="gbtn" onClick="{{ openMore }}" aria-label="More">${icon('more', 21, { sw: 2.6 })}</button></div>`;
  const tip = ifv('tipOn', `<div class="ink-tip" style="${pad ? 'left:560px;top:430px;width:330px' : 'left:40px;top:560px;width:322px'}"><div style="font:600 15px Inter">Answers appear after “=”</div><div style="font:500 13px/18px Inter;opacity:.8;margin-top:2px">Tap a line to read it as a formula, solve it or graph it. Tap a wrong reading to fix it.</div><div style="display:flex;justify-content:flex-end;margin-top:8px"><button class="btn btn-plain btn-s" onClick="{{ closeTip }}">Got it</button></div></div>`);

  const body = `${pageHtml}
${S.statusBar(dev)}
${chrome}${tray}
${selBox}${readPop}${tip}
${moreMenu}${sheets}
${ifv('toastOn', S.toast({ text: '{{ toast }}', bottom: pad ? 116 : 122 }))}
${pad ? '' : S.homeIndicator()}`;

  const css = INK_CSS + `
.sel-bar button,.sel-bar a{white-space:nowrap}
.ma-hit{cursor:pointer;border-radius:8px;padding:0 6px;margin-left:-6px}
.ma-hit.is-sel{color:var(--tint-text)}
.ma-ans{font-weight:600;display:inline-block;animation:ink-ans 620ms cubic-bezier(.2,.8,.2,1) both;padding:0 4px;border-radius:6px;background:color-mix(in srgb,currentColor 8%,transparent)}
.ma-sel{position:absolute;border:2px dashed var(--tint);border-radius:12px;background:rgba(31,94,255,.05);pointer-events:none;z-index:4}
.ma-card{background:var(--card);border-radius:14px;padding:12px 16px;box-shadow:0 0 0 .5px var(--sep-strong)}
.ma-tex{font:400 24px/1.3 'Source Serif 4',Georgia,serif;font-style:italic;color:var(--label)}
.ma-latex{margin-top:10px;height:40px;font:500 13.5px 'JetBrains Mono',ui-monospace,monospace!important}
.ma-sym{display:grid;grid-template-columns:repeat(8,minmax(0,1fr));gap:6px;margin-top:10px;padding:10px;background:var(--fill);border-radius:14px}
.ma-sym button{height:44px;border-radius:10px;background:var(--card);font:500 19px 'Source Serif 4',Georgia,serif;color:var(--label)}
.ma-res{margin-top:12px;padding:12px 16px;border-radius:14px;background:var(--tint-soft);box-shadow:inset 0 0 0 1px var(--tint-ring)}
.ma-graph{position:relative;border-radius:14px;background:var(--card);box-shadow:0 0 0 .5px var(--sep-strong);overflow:hidden;cursor:crosshair}
.ma-grid{stroke:var(--sep);stroke-width:1;fill:none}
.ma-axis{stroke:var(--label3);stroke-width:1.4;fill:none}
.ma-f1{stroke:var(--ink-b);stroke-width:2.6;fill:none}
.ma-f2{stroke:var(--ink-r);stroke-width:2.6;fill:none}
.ma-mark{fill:var(--card);stroke:var(--label);stroke-width:2}
.ma-trace{fill:var(--tint);stroke:#fff;stroke-width:2}
.ma-mlabel{position:absolute;transform:translateX(-50%);padding:2px 8px;border-radius:8px;background:var(--label);color:var(--bg);font:600 11.5px Inter;white-space:nowrap;pointer-events:none}
.ma-mlabel.tr{background:var(--tint);color:#fff}
.ma-ticks{position:absolute;font:500 11px Inter;color:var(--label3)}
.ma-dot{width:12px;height:12px;border-radius:50%;flex-shrink:0}
.ma-gobj{position:absolute;background:var(--card);border-radius:12px;box-shadow:0 0 0 1px var(--sep-strong);padding:10px 10px 26px;z-index:3}
.ma-gcap{position:absolute;left:12px;bottom:6px;font:500 12px Inter;color:var(--label2)}
.gbtn.is-off{color:var(--label4)}
.sc-prog{height:6px;border-radius:3px;background:var(--fill);overflow:hidden}.sc-prog b{display:block;height:100%;background:var(--tint);border-radius:3px;transition:width 240ms}`;

  return page.artboard({ title: `Lumen · ${pad ? 'iPad' : 'iPhone'} · Math`, w: W, h: H, body, logic: logic.replace("liveOn, ansKey:", "liveName: ({ off: 'Off', page: 'This page', nb: 'Notebook' })[live], tipOn: !st.tipDone && (() => { /* the coach mark closes on the first real action (a line, a pen, a menu): one transient message at a time */ const snap = JSON.stringify(Object.keys(st).filter((k) => ['theme', 'run', 'tipDone', 'toast'].indexOf(k) < 0).sort().map((k) => [k, st[k]])); if (this._tip0 === undefined) this._tip0 = snap; return snap === this._tip0; })(), closeTip: this.on({ tipDone: true }), liveOn, ansKey:"), extraCss: css, rootClass: pad ? '' : 'lm-iphone', state: {} });
}

for (const dev of ['ipad', 'iphone']) page.write(path.join(OUT, dev, 'Math.dc.html'), build(dev));
