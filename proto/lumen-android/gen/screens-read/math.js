// SPDX-License-Identifier: GPL-3.0-or-later
// Math on Android. The same handwritten "Problem set 6" page and the same behaviour as Apple: live answers after
// "=" (Off / This page / Notebook), "Read as" corrections that recompute, the math sheet (LaTeX, other readings,
// symbols, evaluate, solve, angles, number format, answer colour, on-device math model download, copy, insert)
// and the graph sheet (two functions, slider, zoom, Zero / Minimum / Maximum / Intersection, trace, insert).
// The page and its logic come from the Apple generator; the chrome, the selection bar, menus and the two sheets
// are Material 3. The page is content and stays left to right in Arabic.
'use strict';
const fs = require('fs');
const path = require('path');
const Module = require('module');
const R = require('../../kit-extra/read');
const { S, when, each } = R;

// Load the Apple build() and stop it before its own chrome: it hands back the page, the logic and positions.
function appleMath(dev) {
  const file = path.join(require('../../kit-extra/apple').APPLE_GEN, 'ink/math.js');
  let src = fs.readFileSync(file, 'utf8');
  src = src.replace('  const tray = `', '  return { pageHtml, logic, pre: (INK_PLUS + TRAY_LOGIC).length, W, H, X, RULE, R0 };\n  const tray = `');
  src = src.replace(/\nfor \(const dev of[\s\S]*$/, '\nmodule.exports = { build };\n');
  const m = new Module(file, module); m.filename = file; m.paths = Module._nodeModulePaths(path.dirname(file)); m._compile(src, file);
  return m.exports.build(dev);
}

function body(dev, M, geo) {
  const phone = dev === 'phone';
  const live = `<div class="mt-live" role="group" aria-label="Live math">${S.ms('function', 20)}<span class="m-labelL">Live math</span>${S.bgroup([{ label: 'Off', cls: '{{ segOff }}', onClick: 'liveOff' }, { label: 'This page', cls: '{{ segPage }}', onClick: 'livePage' }, { label: 'Notebook', cls: '{{ segNb }}', onClick: 'liveNb' }], { connected: true, size: 's' })}</div>`;
  const acts = phone ? [{ icon: 'undo', label: 'Undo', onClick: 'undo' }, { icon: 'monitoring', label: 'Graph', onClick: 'openGraphQ' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }]
    : [{ icon: 'undo', label: 'Undo', onClick: 'undo' }, { icon: 'redo', label: 'Redo', onClick: 'redo' }, { sep: true }, { icon: 'monitoring', label: 'Graph', onClick: 'openGraphQ' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }];
  const bar = `<div class="mt-top">${S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'Problem set 6', sub: phone ? 'Live math · {{ liveName }}' : 'Physics 201 · Page 2 of 4', actions: acts })}</div>`;
  const sel = when('rowSel', `<div class="ma-sel m-a-fade" style="{{ selBoxStyle }}"></div><div class="mt-selbar m-a-pop" style="{{ selBarStyle }}" role="toolbar" aria-label="Selection">${S.btn('Math', { kind: 'text', size: 's', icon: 'function', onClick: 'openFormula' })}${S.btn('Read as', { kind: 'text', size: 's', icon: 'spellcheck', onClick: 'openReadAs' })}${phone ? '' : S.btn('Copy LaTeX', { kind: 'text', size: 's', icon: 'content_copy', onClick: 'copyLatex' })}${S.btn(phone ? '' : 'Ask', { kind: 'text', size: 's', icon: 'auto_awesome', onClick: 'askAi' })}${S.ib('close', 'Clear selection', { onClick: 'clearSel' })}</div>`);
  const read = when('readPop', `<div class="rd-ctx-scrim" style="z-index:40" onClick="{{ closePop }}"></div><div class="m-menu m-a-pop mt-read" style="{{ readStyle }}" role="menu"><div class="m-menu-h">Read as · pick what you wrote</div>${each('readings', 'r', '<button class="m-mi mt-rd {{ r.cls }}" onClick="{{ r.pick }}"><span class="m-mi-t no-tr" translate="no">{{ r.t }}</span></button>', 3)}</div>`);
  // The Lumen pen tray (pen figures, draggable, docks on any edge) with the select hand in front. On a phone it
  // holds the hand and the pens only, as on iPhone, so it fits the width.
  const tray = S.trayDock({ v: 'pt', dev: phone ? 'phone' : 'tablet', kinds: ['fountain', 'ballpoint', 'highlighter', 'eraser', 'lasso'], colors: ['a', 'r', 'b'], bare: phone, more: false, lead: `<button class="tb {{ handCls }}" aria-label="Tap lines to select" onClick="{{ setHand }}">${S.ms('pan_tool_alt', 22)}</button><span class="sep"></span>` });
  return `<div class="mt-wrap"><div class="mt-page no-mirror" style="width:${M.W}px;height:${M.H}px;${geo}">${M.pageHtml}${sel}</div></div>${read}
${S.statusBar(phone)}${bar}${phone ? '' : live}${tray}${phone ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const phone = dev === 'phone';
  const symbols = ['π', '√', '∫', 'Σ', 'θ', '≤', '≥', '±', '∞', 'α', 'β', 'Δ', '·', '÷', '²', '°'];
  const seg = (items) => S.bgroup(items.map(([l, on, c]) => ({ label: l, cls: `{{ ${on} }}`, onClick: c })), { connected: true, size: 's' });
  const formula = `<div class="m-card mt-card"><span class="m-labelM m-v">Your handwriting</span><div class="hand ic-a no-tr" translate="no" style="font-size:${phone ? 28 : 34}px;line-height:1.1">{{ fHand }}</div></div>
<div class="m-titleS mt-h">Read as</div><div class="m-card mt-card"><div class="ma-tex no-tr" translate="no">{{ fType }}</div><label class="m-tf"><span>LaTeX</span><input class="no-tr" translate="no" dir="ltr" value="{{ fLatex }}" onInput="{{ onLatex }}" aria-label="LaTeX"></label></div>
<div class="m-chips mt-others"><span class="m-labelM m-v">Other readings</span>${each('others', 'o', '<button class="m-chip {{ o.cls }}" onClick="{{ o.pick }}"><span class="no-tr" translate="no">{{ o.t }}</span></button>', 2)}</div>
<div class="mt-acts">${[['function', 'Evaluate', 'evaluate', ''], ['functions', 'Solve for x', 'solve', '{{ canSolveCls }}'], ['monitoring', 'Graph', 'openGraph', ''], ['keyboard', 'Symbols', 'toggleSym', '{{ symOn }}']].map(([i, l, c, cl]) => `<button class="mt-act ${cl}" onClick="{{ ${c} }}">${S.ms(i, 24)}<span>${l}</span></button>`).join('')}</div>
${when('symOpen', `<div class="mt-sym m-a-rise">${symbols.map((c, i) => `<button onClick="{{ sym_${i} }}" aria-label="Insert ${c}"><span class="no-tr" translate="no">${c}</span></button>`).join('')}</div>`)}
${when('resOn', `<div class="mt-res m-a-rise"><span class="m-labelM">{{ resKind }}</span><div class="ma-tex no-tr" translate="no" data-roll="swap">{{ resText }}</div><div class="sd-hb">${S.btn('Insert result', { size: 's', onClick: 'insertRes' })}${S.btn('Copy as text', { kind: 'tonal', size: 's', onClick: 'copyPlain' })}</div></div>`)}
<div class="m-titleS mt-h">Settings</div>
<div class="mt-row"><span>Angles</span>${seg([['Radians', 'radOn', 'setRad'], ['Degrees', 'degOn', 'setDeg']])}</div>
<div class="mt-row"><span>Numbers</span>${seg([['Auto', 'fAutoOn', 'setFAuto'], ['2 decimals', 'f2On', 'setF2'], ['Fraction', 'fFracOn', 'setFFrac']])}</div>
<div class="mt-row"><span>Answer pen colour</span><span class="mt-sw">${[['r', 'var(--ink-r,#D2352B)'], ['b', 'var(--ink-b,#1F5EFF)'], ['n', 'var(--ink-n,#1E7A4C)'], ['t', 'var(--ink-t,#0F8A8A)']].map(([c, v]) => `<button class="mt-dot {{ ac.c_${c} }}" style="background:${v}" aria-label="Colour ${c}" onClick="{{ ac.pick_${c} }}"></button>`).join('')}</span></div>
${when('modelNone', `<div class="mt-row"><span><b>Better math reading</b><small>Download the math model · 38 MB · runs on this device</small></span>${S.btn('Get', { kind: 'tonal', size: 's', icon: 'download', onClick: 'dlModel' })}</div>`, true)}
${when('modelDl', `<div class="mt-row col"><span><b>Downloading the math model</b><small class="no-tr" translate="no">{{ dlLabel }}</small></span><div class="m-lp"><span class="a" style="{{ dlBar }}"></span><span class="b"></span></div></div>`)}
${when('modelDone', `<div class="mt-row"><span><b>Math model</b><small>Downloaded · 38 MB · used for all formulas</small></span>${S.btn('Delete', { kind: 'text', size: 's', onClick: 'delModel' })}</div>`)}
<div class="sd-hb">${S.btn('Copy LaTeX', { kind: 'tonal', size: 's', icon: 'content_copy', onClick: 'copyLatex' })}${S.btn('Copy as text', { kind: 'text', size: 's', onClick: 'copyPlain' })}<span style="flex:1"></span>${S.btn('Insert as formula', { size: 's', onClick: 'insertFormula' })}</div>`;
  const GW = phone ? 354 : 560, GH = phone ? 250 : 330;
  const graph = `<div class="ma-graph no-mirror" style="height:${GH}px" onClick="{{ trace }}" role="img" aria-label="Graph. Tap to trace.">
<svg width="100%" height="${GH}" sc-camel-view-box="0 0 ${GW} ${GH}" preserveAspectRatio="none" aria-hidden="true"><path sc-camel-d="{{ gGrid }}" class="ma-grid"/><path sc-camel-d="{{ gAxes }}" class="ma-axis"/>${when('f1On', '<path sc-camel-d="{{ g1 }}" class="ma-f1"/>', true)}${when('f2On', '<path sc-camel-d="{{ g2 }}" class="ma-f2"/>', true)}
<sc-for list="{{ marks }}" as="m" hint-placeholder-count="0"><circle sc-camel-cx="{{ m.x }}" sc-camel-cy="{{ m.y }}" r="5.5" class="ma-mark"/></sc-for>${when('traceOn', '<circle sc-camel-cx="{{ tr.x }}" sc-camel-cy="{{ tr.y }}" r="6" class="ma-trace"/>')}</svg>
<sc-for list="{{ marks }}" as="m" hint-placeholder-count="0"><span class="ma-mlabel no-tr" translate="no" style="{{ m.style }}">{{ m.label }}</span></sc-for>${when('traceOn', '<span class="ma-mlabel tr no-tr" translate="no" style="{{ tr.style }}">{{ tr.label }}</span>')}
<span class="ma-ticks no-tr" translate="no" style="left:6px;bottom:4px">{{ xminL }}</span><span class="ma-ticks no-tr" translate="no" style="right:6px;bottom:4px">{{ xmaxL }}</span></div>
<div class="m-chips mt-marks">${[['Zero', 'mkZero'], ['Minimum', 'mkMin'], ['Maximum', 'mkMax'], ['Intersection', 'mkInt']].map(([l, h]) => S.chip(l, { on: `${h}On`, onClick: h })).join('')}<span style="flex:1"></span>${S.ib('zoom_out', 'Zoom out', { onClick: 'gZoomOut' })}${S.ib('zoom_in', 'Zoom in', { onClick: 'gZoomIn' })}${S.btn('Reset view', { kind: 'text', size: 's', onClick: 'gReset' })}</div>
<div class="m-titleS mt-h">Functions</div>
<div class="mt-row"><span class="mt-fn"><i style="background:var(--ink-b,#1F5EFF)"></i><span class="ma-tex no-tr" translate="no" style="font-size:17px">y = x² − 5x + 6</span></span>${S.ib('visibility', 'Show or hide the first function', { onClick: 'flipF1', cls: '{{ f1Eye }}' })}</div>
<div class="mt-row"><span class="mt-fn"><i style="background:var(--ink-r,#D2352B)"></i><span class="ma-tex no-tr" translate="no" style="font-size:17px">y = a · sin x</span></span>${S.ib('visibility', 'Show or hide the second function', { onClick: 'flipF2', cls: '{{ f2Eye }}' })}</div>
<div class="m-titleS mt-h">Sliders</div><div class="mt-row col"><span class="mt-fn"><span class="ma-tex no-tr" translate="no" style="font-size:16px">a</span><span style="flex:1"></span><span class="no-tr" translate="no">{{ aText }}</span></span><input type="range" class="mt-range" min="0" max="40" value="{{ aV }}" onInput="{{ onA }}" aria-label="a" style="--v:{{ aPct }}"></div>
<div class="sd-hb"><span class="m-bodyS m-v" style="align-self:center">Tap the graph to trace a point.</span><span style="flex:1"></span>${S.btn('Insert graph', { size: 's', onClick: 'insertGraph' })}</div>`;
  const sh = (title, inner, extra) => R.sheet(dev, { title, onDismiss: 'closeSheet', w: 560, body: `<div class="mt-sheet">${extra || ''}${inner}</div>` });
  const more = S.menu([{ head: 'Live math' }, { label: 'Off', on: 'liveOffC', onClick: 'liveOff' }, { label: 'This page', on: 'livePageC', onClick: 'livePage' }, { label: 'Notebook', on: 'liveNbC', onClick: 'liveNb' }, { gap: true }, { label: 'Math settings…', icon: 'tune', onClick: 'openFormulaQ' }, { label: 'Graph…', icon: 'monitoring', onClick: 'openGraphQ' }, { label: 'Open in notebook', icon: 'book_2', onClick: 'openNb' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:270px' });
  return `${when('shFormula', sh('Math', formula))}${when('shGraph', sh('Graph', graph, `<div class="sd-row" style="margin:-4px 0 10px">${S.btn('Back to Math', { kind: 'text', size: 's', icon: 'arrow_back', onClick: 'backFormula', cls: 'flip' })}</div>`))}${when('menuMore', `<div class="rd-ctx-scrim" onClick="{{ closeMenu }}"></div>${more}`)}`;
}

const CSS = `
.mt-wrap{position:absolute;inset:0;overflow:hidden;background:var(--m-s2)}
.mt-page{position:absolute;left:0;top:0;transform-origin:0 0}
.mt-top{position:absolute;inset-inline:0;top:32px;z-index:20}.mt-top .m-tab{background:color-mix(in srgb,var(--m-s) 94%,transparent)}
.mt-live{position:absolute;left:50%;transform:translateX(-50%);top:104px;z-index:20;display:flex;align-items:center;gap:10px;padding:6px 6px 6px 16px;border-radius:28px;background:var(--m-s2);box-shadow:0 2px 8px rgba(10,14,30,.14);white-space:nowrap}
.mt-tray{position:absolute;left:50%;transform:translateX(-50%);bottom:24px;z-index:30;display:flex;align-items:center;gap:2px;padding:6px 10px;border-radius:32px;background:var(--m-s3);box-shadow:0 6px 20px rgba(10,14,30,.2)}
.rd[data-dev=phone] .mt-tray{bottom:30px}
.mt-tray .m-ib.on{background:var(--m-p);color:var(--m-onp)}
.mt-sep{width:1px;height:28px;background:var(--m-olv);margin:0 4px}
.mt-selbar{position:absolute;transform:translateX(-50%);z-index:12;display:flex;align-items:center;gap:0;padding:4px 6px;border-radius:24px;background:var(--m-s3);box-shadow:0 6px 18px rgba(10,14,30,.2);white-space:nowrap}
.mt-read{position:absolute;z-index:41;width:300px}.mt-rd.on{background:var(--m-sc)}
.mt-sheet{padding:0 16px 20px}
.mt-card{padding:12px 16px}.mt-h{margin:16px 4px 8px}
.ma-tex{font:italic 400 24px/1.3 'Source Serif 4',Georgia,serif;color:var(--m-on)}
.mt-others{margin-top:10px;align-items:center}
.mt-acts{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:8px;margin-top:14px}
.mt-act{height:72px;border:0;border-radius:20px;background:var(--m-s3);color:var(--m-on);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;font:500 13px/16px system-ui,sans-serif;cursor:pointer}.mt-act.on{background:var(--m-sc)}.mt-act.is-disabled{opacity:.45}
.mt-sym{display:grid;grid-template-columns:repeat(8,minmax(0,1fr));gap:6px;margin-top:10px;padding:10px;border-radius:20px;background:var(--m-s2)}
.mt-sym button{height:44px;border:0;border-radius:12px;background:var(--m-s);font:500 19px 'Source Serif 4',Georgia,serif;color:var(--m-on);cursor:pointer}
.mt-res{margin-top:12px;padding:12px 16px;border-radius:20px;background:var(--m-pc);color:var(--m-onpc)}
.mt-row{display:flex;align-items:center;gap:12px;min-height:56px;padding:4px 4px;border-bottom:1px solid var(--m-olv);flex-wrap:wrap}.mt-row>span:first-child{flex:1;min-width:120px;display:flex;flex-direction:column}.mt-row small{color:var(--m-onv);font-size:13px}
.mt-row.col{flex-direction:column;align-items:stretch;gap:8px;padding:10px 4px}
.mt-sw{display:flex;gap:8px;flex:none!important;flex-direction:row!important;min-width:0!important}.mt-dot{width:28px;height:28px;border:0;border-radius:50%;cursor:pointer}.mt-dot.on{box-shadow:0 0 0 2px var(--m-s),0 0 0 4px var(--m-p)}
.mt-fn{display:flex!important;flex-direction:row!important;align-items:center;gap:10px}.mt-fn i{width:12px;height:12px;border-radius:50%}
.mt-marks{margin-top:12px;align-items:center}
.mt-range{width:100%;accent-color:var(--m-p)}
.ma-graph{position:relative;border-radius:20px;background:var(--m-s1);overflow:hidden;cursor:crosshair}
.ma-grid{stroke:var(--m-olv);stroke-width:1;fill:none}.ma-axis{stroke:var(--m-onv);stroke-width:1.4;fill:none}
.ma-f1{stroke:var(--ink-b,#1F5EFF);stroke-width:2.6;fill:none}.ma-f2{stroke:var(--ink-r,#D2352B);stroke-width:2.6;fill:none}
.ma-mark{fill:var(--m-s);stroke:var(--m-on);stroke-width:2}.ma-trace{fill:var(--m-p);stroke:#fff;stroke-width:2}
.ma-mlabel{position:absolute;transform:translateX(-50%);padding:2px 8px;border-radius:8px;background:var(--m-on);color:var(--m-s);font:600 11.5px system-ui,sans-serif;white-space:nowrap;pointer-events:none}.ma-mlabel.tr{background:var(--m-p);color:var(--m-onp)}
.ma-ticks{position:absolute;font:500 11px system-ui,sans-serif;color:var(--m-onv)}
.ma-hit{cursor:pointer;border-radius:8px;padding:0 6px;margin-left:-6px}.ma-hit.is-sel{color:var(--m-p)}
.ma-ans{font-weight:600;display:inline-block;padding:0 4px;border-radius:6px;background:color-mix(in srgb,currentColor 8%,transparent)}
.ma-sel{position:absolute;border:2px dashed var(--m-p);border-radius:12px;background:color-mix(in srgb,var(--m-p) 6%,transparent);pointer-events:none;z-index:4}
.ma-gobj{position:absolute;background:var(--m-s);border-radius:16px;box-shadow:0 0 0 1px var(--m-olv);padding:10px 10px 26px;z-index:3}.ma-gcap{position:absolute;left:12px;bottom:6px;font:500 12px system-ui,sans-serif;color:var(--m-onv)}
.m-tf{display:flex;flex-direction:column;gap:4px;margin:10px 0 0;padding:8px 14px;border:1px solid var(--m-ol);border-radius:8px}.m-tf span{font-size:12px;color:var(--m-p)}.m-tf input{border:0;background:none;font:500 14px ui-monospace,monospace;color:var(--m-on);outline:0}
.m-bg .m-btn.on,.m-cbg .m-btn.on{background:var(--m-p);color:var(--m-onp)}
.m-ib.is-off{opacity:.4}
.sd-row{display:flex;align-items:center;gap:8px}.sd-hb{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px;align-items:center}
.lm[data-eink=on] .mt-tray,.lm[data-eink=on] .mt-live,.lm[data-eink=on] .mt-selbar{background:#fff;box-shadow:none;border:2px solid #000}
`;

const KEYS = [['Math', [['Read the selected line', 'Ctrl+M'], ['Graph', 'Ctrl+G'], ['Copy LaTeX', 'Ctrl+Shift+C']]], ['Pens', [['Fountain pen', '1'], ['Eraser', 'E'], ['Lasso', 'L'], ['Undo', 'Ctrl+Z']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  const ad = dev === 'tablet' ? 'ipad' : 'iphone'; const M = appleMath(ad); const d = R.DEV[dev];
  // Fit the Apple page geometry into this screen; centred, never cropped sideways.
  const k = dev === 'tabletP' ? Math.min(d.w / M.W, (d.h - 32) / M.H) : 1; const left = Math.round((d.w - M.W * k) / 2); const top = dev === 'tablet' ? 0 : dev === 'tabletP' ? Math.round((d.h - M.H * k) / 2) : 40;
  const geo = `transform:translate(${left}px,${top}px) scale(${k.toFixed(3)})`;
  const appleLogic = M.logic.slice(M.pre)
    .replace("liveOn, ansKey:", "liveName: ({ off: 'Off', page: 'This page', nb: 'Notebook' })[live], liveOffC: live === 'off' ? 'on' : '', livePageC: live === 'page' ? 'on' : '', liveNbC: live === 'nb' ? 'on' : '', liveOn, ansKey:")
    .replace(/\n {2}vals\(\) \{/, '\n  mVals() {').replace(/\n {2}componentWillUnmount\(\) \{/, '\n  mUnmount() {');
  const logic = appleLogic + `
  selectTool(t) { this.inkTool(t); }
  stop() {}
  componentWillUnmount() { this.mUnmount(); }
  get BACK_TO() { return 'Physics 201'; }
  get OVS() { return []; }
  vals(b) { const m = this.mVals(); return Object.assign(this.rdVals(), m, { toast: this.state.toast || '', askAi: () => { this.setState({ sel: null }); this.say('Ask about this line · AI'); }, openNb: () => { this.setState({ menu: null }); this.say('Opening Lecture 14, page 2'); }, pt: this.mpTray(m) }); }
  mpTray(m) { const pt = this.trayVals('mp', { top: 104, bottom: this.state.dev === 'phone' ? 30 : 24, key: 'pset6' }); ['fountain', 'ballpoint', 'highlighter', 'eraser', 'lasso'].forEach((t) => { pt['set_' + t] = m.pens['set_' + t]; pt['f_' + t] = m.pens['t_' + t]; }); return pt; }
  toastShow(t) { this.say(t); }`;
  R.board({ dev, area: 'Math', body: body(dev, M, geo), overlays: overlays(dev), logic, state: { dev, live: 'page' }, states: ['Math'], extraCss: CSS, ink: true, tray: true, back: 'Physics 201', keys: KEYS });
}
R.cover('Math', [
  { capability: 'Live math: answers after “=” (Off / This page / Notebook)', core: 'livemath', board: 'Math', state: 'Math', how: 'Live math group (tablet); More › Live math (phone)' },
  { capability: 'Read as: correct the recognition, answers recompute', core: 'livemath, recognize', board: 'Math', state: 'Math', how: 'Tap a line › Read as' },
  { capability: 'Math sheet: LaTeX, other readings, symbols, evaluate, solve for x, insert', core: 'math', board: 'Math', state: 'Math', how: 'Tap a line › Math' },
  { capability: 'Angles, number format, answer pen colour', core: 'math', board: 'Math', state: 'Math', how: 'Math sheet › Settings' },
  { capability: 'Math model download (on this device)', core: 'math (model)', board: 'Math', state: 'Math', how: 'Math sheet › Better math reading › Get' },
  { capability: 'Graph: functions, slider, zoom, zero / minimum / maximum / intersection, trace, insert', core: 'math (graph)', board: 'Math', state: 'Math', how: 'Graph button or Math sheet › Graph' },
  { capability: 'Copy LaTeX / copy as text', core: 'math', board: 'Math', state: 'Math', how: 'Selection bar; Math sheet' },
  { capability: 'Ask AI about a line, labelled AI, can be turned off', core: 'ai', board: 'Math', state: 'Math', how: 'Selection bar › Ask' },
]);
