// Slides (iPad + iPhone): a Markdown note shown as slides. Deck overview, split sheet (slide breaks /
// level 1 / level 2 headings / one scrolling slide), presenter view (previous / next, slide n of N, laser
// pointer, pen with colours and clear, speaker notes with text size, next slide, timer with pause and reset,
// end presentation), "Slide only" audience mode on iPad, export as PDF with progress, and the empty state.
'use strict';
const L = require('./lib');
const { page, S, icon, OUT, path, ifv, group, INK_PLUS, INK_CSS } = L;
const K = L.K;

// ---------- deck content (the note "Finite-time Carnot engines") ----------
const sub = (s) => s.replace(/_(\w+)/g, '<sub>$1</sub>');
const SL = [
  { t: 'Finite-time Carnot engines', kind: 'title', sub: 'How fast can a heat engine run before its efficiency drops?', foot: 'Physics 201 seminar · 9 December', notes: 'Welcome. One question for the next fifteen minutes: what does it cost to run a heat engine at a useful speed?' },
  { t: 'Why finite time?', kind: 'bul', items: ['A Carnot cycle reaches η = 1 − T_c / T_h only when it runs infinitely slowly', 'Infinitely slow means zero power', 'Real engines give up some efficiency to deliver power'], notes: 'Stress the paradox: the most efficient engine is useless because it never finishes a cycle.' },
  { t: 'The Carnot limit', kind: 'f', f: 'η_C = 1 − T_c / T_h', cap: 'With 500 K and 300 K: η_C = 0.40', notes: 'Same numbers as problem set 6, question 2. Ask who got 0.4.' },
  { t: 'The endoreversible model', kind: 'bul', items: ['Heat flows through finite thermal conductances', 'The working fluid itself runs reversibly', 'Introduced by Curzon and Ahlborn in 1975'], notes: 'All irreversibility sits in the two heat contacts. Inside, everything is ideal.' },
  { t: 'Heat flow on the hot side', kind: 'f', f: 'Q̇_h = κ_h (T_h − T_hw)', cap: 'T_hw is the working fluid temperature on the hot side', notes: 'Newton cooling. The gap T_h − T_hw is what lets heat flow in finite time.' },
  { t: 'Power against efficiency', kind: 'fig', notes: 'Walk along the loop: zero power at both ends, a maximum in between.' },
  { t: 'Efficiency at maximum power', kind: 'f', f: 'η_CA = 1 − √(T_c / T_h)', cap: 'It does not depend on the conductances', notes: 'This is the result people remember. Point out the square root.' },
  { t: 'Our example: 500 K and 300 K', kind: 'cmp', rows: [['Carnot limit', 'η_C = 0.40'], ['At maximum power', 'η_CA = 0.225']], notes: 'Almost half of the Carnot efficiency is lost when we ask for maximum power.' },
  { t: 'Real power plants', kind: 'tab', notes: 'Data from the 1975 paper. Observed efficiencies sit close to η_CA, far from η_C.' },
  { t: 'Where entropy is produced', kind: 'bul', items: ['At the hot contact: heat crosses T_h − T_hw', 'At the cold contact: heat crosses T_cw − T_c', 'Faster cycles mean larger gaps and more entropy'], notes: 'Connect to the second law lecture from week 4.' },
  { t: 'Low-dissipation engines', kind: 'f', f: 'η_C / 2 ≤ η* ≤ η_C / (2 − η_C)', cap: 'Esposito, Kawai, Lindenberg and Van den Broeck, 2010', notes: 'A wider class of engines. Curzon-Ahlborn falls inside these bounds.' },
  { t: 'Bounds for our example', kind: 'f', f: '0.20 ≤ η* ≤ 0.25', cap: 'η_CA = 0.225 lies inside the bounds', notes: 'Quick check with the 500 K and 300 K numbers.' },
  { t: 'Takeaways', kind: 'bul', items: ['Maximum power sets a practical efficiency well below the Carnot limit', 'η_CA matches real plants within a few percent', 'The bounds hold for a wide class of engines'], notes: 'Leave two minutes for questions.' },
  { t: 'Questions', kind: 'title', sub: 'Thank you', foot: 'Curzon and Ahlborn, Am. J. Phys. 43, 22 (1975) · Esposito et al., Phys. Rev. Lett. 105, 150603 (2010)', notes: 'If nobody asks: what happens when the conductances are very unequal?' },
];
const SECS = [['Introduction', [0, 1, 2]], ['The model', [3, 4, 5, 6]], ['Results', [7, 8, 9, 10, 11]], ['Wrap-up', [12, 13]]];
const H2 = [[0], [1], [2], [3], [4, 5], [6], [7], [8, 9], [10, 11], [12], [13]];

// slide variants keyed for the static markup
const V = {};
SL.forEach((s, i) => { V['b' + i] = Object.assign({ k: 'b' + i }, s); });
SECS.forEach(([name, ids], i) => { V['h' + i] = { k: 'h' + i, t: name, kind: 'grp', ids, notes: ids.map((j) => SL[j].notes).join(' ') }; });
H2.filter((g) => g.length > 1).forEach((g) => { V['m' + g.join('')] = { k: 'm' + g.join(''), t: SL[g[0]].t, kind: 'grp', ids: g, notes: g.map((j) => SL[j].notes).join(' ') }; });
V.sc = { k: 'sc', t: 'Finite-time Carnot engines', kind: 'scroll', notes: 'One long slide. Scroll as you talk.' };
V.rs = { k: 'rs', t: 'Reading notes · week 6', kind: 'scrollR', notes: 'No speaker notes.' };
const DECKS = { breaks: SL.map((_, i) => 'b' + i), h1: ['h0', 'h1', 'h2', 'h3'], h2: H2.map((g) => (g.length > 1 ? 'm' + g.join('') : 'b' + g[0])), scroll: ['sc'] };
const KEYS = Object.keys(V);
const NOTES = Object.fromEntries(KEYS.map((k) => [k, sub(V[k].notes)]));
const TITLES = Object.fromEntries(KEYS.map((k) => [k, V[k].t]));

function figure() {
  // power against efficiency for an endoreversible engine: a closed loop from (0,0) through max power to (η_C, 0)
  const W = 520, H = 300, X0 = 60, Y0 = 260;
  const ex = (e) => X0 + e / 0.42 * (W - 90), py = (p) => Y0 - p * 220;
  let d = ''; for (let i = 0; i <= 60; i++) { const u = i / 60; const e = 0.4 * Math.sin(Math.PI * u / 2) ** 1.2; const p = Math.sin(Math.PI * u) * (1 - 0.35 * u); d += (i ? 'L' : 'M') + ex(e * (u < 0.5 ? 1 : 1)).toFixed(1) + ' ' + py(p).toFixed(1); }
  let d2 = ''; for (let i = 0; i <= 60; i++) { const u = i / 60; const e = 0.4 * u; const p = 4 * u * (1 - u) * (0.98 - 0.2 * u); d2 += (i ? 'L' : 'M') + ex(e).toFixed(1) + ' ' + py(p * 0.9).toFixed(1); }
  return `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" aria-hidden="true" style="display:block;margin:6px auto 0">
<path d="M${X0} 20V${Y0}H${W - 10}" fill="none" stroke="#9AA0AB" stroke-width="2"/>
<path d="${d2}" fill="none" stroke="#2F5BD3" stroke-width="5" stroke-linecap="round"/>
<line x1="${ex(0.225)}" y1="${py(0.9 * 0.978)}" x2="${ex(0.225)}" y2="${Y0}" stroke="#C7372F" stroke-width="2" stroke-dasharray="6 6"/>
<circle cx="${ex(0.225)}" cy="${py(0.88)}" r="9" fill="#C7372F"/><circle cx="${ex(0.4)}" cy="${Y0}" r="9" fill="#1B1F2A"/>
<text x="${ex(0.225) + 14}" y="${py(0.88) - 10}" font-family="Inter" font-size="19" fill="#C7372F">maximum power, η = 0.225</text>
<text x="${ex(0.4) - 8}" y="${Y0 - 18}" text-anchor="end" font-family="Inter" font-size="19" fill="#1B1F2A">η = 0.40, no power</text>
<text x="${W - 10}" y="${Y0 + 30}" text-anchor="end" font-family="Inter" font-size="18" fill="#5B6270">Efficiency η</text>
<text x="${X0 - 14}" y="30" text-anchor="end" font-family="Inter" font-size="18" fill="#5B6270">P</text></svg>`;
}

// One slide at its native 960 x 540 size.
function slideHtml(v) {
  const head = `<div class="sl-t">${sub(v.t)}</div><i class="sl-rule"></i>`;
  let body = '';
  if (v.kind === 'title') body = `<div class="sl-cover"><div class="sl-title">${v.t}</div><i class="sl-rule"></i><div class="sl-subt">${v.sub}</div><div class="sl-foot2">${v.foot}</div></div>`;
  else if (v.kind === 'bul') body = head + `<ul class="sl-ul">${v.items.map((x) => `<li>${sub(x)}</li>`).join('')}</ul>`;
  else if (v.kind === 'f') body = head + `<div class="sl-f">${sub(v.f)}</div><div class="sl-cap">${sub(v.cap)}</div>`;
  else if (v.kind === 'fig') body = head + figure();
  else if (v.kind === 'cmp') body = head + `<div class="sl-cmp">${v.rows.map(([a, b]) => `<div><span>${a}</span><b>${sub(b)}</b></div>`).join('')}</div>`;
  else if (v.kind === 'tab') body = head + `<table class="sl-tab"><tr><th>Plant</th><th>T${'<sub>c</sub>'}</th><th>T<sub>h</sub></th><th>η<sub>C</sub></th><th>η<sub>CA</sub></th><th>Observed</th></tr>${[['West Thurrock, coal (UK)', '298 K', '838 K', '0.64', '0.40', '0.36'], ['CANDU, nuclear (Canada)', '298 K', '573 K', '0.48', '0.28', '0.30'], ['Larderello, geothermal (Italy)', '353 K', '523 K', '0.33', '0.18', '0.16']].map((r) => `<tr>${r.map((c, i) => `<td${i === 5 ? ' class="obs"' : ''}>${c}</td>`).join('')}</tr>`).join('')}</table><div class="sl-cap" style="margin-top:18px">Curzon and Ahlborn, 1975</div>`;
  else if (v.kind === 'grp') body = `<div class="sl-t">${v.k.charAt(0) === 'h' ? v.t : sub(v.t)}</div><i class="sl-rule"></i><div class="sl-grp${v.ids.length > 2 ? ' dense' : ''}">${v.ids.map((j) => { const s = SL[j]; const line = s.items ? s.items[0] : s.f || s.sub || (s.kind === 'fig' ? 'Power against efficiency: zero at both ends, a maximum in between' : s.kind === 'tab' ? 'Observed efficiencies of three plants sit close to η_CA' : s.rows ? s.rows.map((r) => r[0] + ' ' + r[1]).join(' · ') : ''); return `<div><b>${sub(s.t)}</b><span>${sub(line)}</span></div>`; }).join('')}</div>`;
  else if (v.kind === 'scroll') body = `<div class="sl-scroll"><div class="sl-title" style="font-size:46px">${v.t}</div><i class="sl-rule"></i>${SL.slice(1).map((s) => `<div class="sl-sec"><b>${sub(s.t)}</b><span>${sub(s.items ? s.items.join('. ') : s.f || s.sub || s.cap || '')}</span></div>`).join('')}</div>`;
  else if (v.kind === 'scrollR') body = `<div class="sl-scroll"><div class="sl-title" style="font-size:46px">${v.t}</div><i class="sl-rule"></i>${['Chapter 4 of Callen, sections 4.1 to 4.5', 'Questions for Thursday: why is the Carnot cycle reversible? What sets the limit?', 'Look up the Curzon-Ahlborn paper', 'Bring the problem set'].map((x) => `<div class="sl-sec"><span>${x}</span></div>`).join('')}</div>`;
  const num = v.kind === 'title' || v.kind.startsWith('scroll') ? '' : `<span class="sl-num">{{ num.${v.k} }}</span>`;
  return `<div class="sl-in">${body}${num}<span class="sl-deck">Finite-time Carnot engines</span></div>`;
}

function build(dev) {
  const pad = dev === 'ipad'; const W = pad ? 1180 : 402, H = pad ? 820 : 874;
  // sizes
  const TW = pad ? 254 : 179; const TS = TW / 960;
  const CW = pad ? 760 : 370; const CS = CW / 960; const CH = 540 * CS;
  const NW = pad ? 348 : 150; const NS = NW / 960;
  const FW = 1180; const FS = FW / 960; const FH = 540 * FS;

  const scaled = (k, s, cls = '') => `<div class="sl ${cls}" style="transform:scale(${s.toFixed(5)})">${slideHtml(V[k])}</div>`;

  // ---------- deck overview ----------
  const thumbs = KEYS.map((k) => `<button class="sd-th" style="{{ th.${k} }}" onClick="{{ go.${k} }}" aria-label="Present from ${TITLES[k].replace(/"/g, '')}"><span class="sd-frame" style="width:${TW}px;height:${(TW * 9 / 16).toFixed(1)}px">${scaled(k, TS)}</span><span class="sd-cap"><span class="num">{{ num.${k} }}</span><span class="sd-name">${TITLES[k]}</span>${['grp'].includes(V[k].kind) && V[k].ids.length > 2 ? '<span class="sd-warn">Shrunk to fit</span>' : ''}${V[k].kind.startsWith('scroll') ? '<span class="sd-warn">Scrolls</span>' : ''}</span></button>`).join('');
  const empty = S.emptyState({ title: 'No slides yet', body: 'Separate slides with a line of three dashes (---)', art: S.emptyArt('notebook', 120), actions: [{ label: 'Edit the note', icon: 'edit', href: S.href(dev, 'Markdown'), kind: 'filled' }, { label: 'Split by headings', onClick: 'openSplit' }], style: pad ? 'position:absolute;left:0;right:0;top:220px' : 'position:absolute;left:0;right:0;top:250px' });
  const deckHead = pad
    ? `<div class="glass title-pill" style="position:absolute;left:16px;top:28px;max-width:470px;z-index:20"><a class="gbtn" href="${S.href(dev, 'Markdown')}" aria-label="Back to the note">${icon('back', 22, { sw: 2 })}</a><button class="tp-text" onClick="{{ openNotes }}" style="padding-left:4px;text-align:left" aria-label="Choose a note"><span class="tp-title">{{ noteTitle }} ${icon('chevDown', 13, { sw: 2.4 })}</span><span class="tp-sub">{{ deckSub }}</span></button></div>
<div style="position:absolute;right:24px;top:28px;display:flex;gap:12px;z-index:20"><div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="btn btn-plain" onClick="{{ openSplit }}" style="height:44px;gap:6px">${icon('split', 19)}<span>Split: {{ splitName }}</span></button><button class="gbtn" onClick="{{ openExport }}" aria-label="Export as PDF">${icon('export', 21)}</button></div><button class="btn btn-filled {{ presentCls }}" onClick="{{ present }}" style="height:52px;padding:0 22px;border-radius:26px">${icon('playFill', 17)}Present</button></div>`
    : `<div style="position:absolute;left:16px;top:56px;z-index:20">${S.glassBtn({ icon: 'back', label: 'Back to the note', href: S.href(dev, 'Markdown') })}</div>
<button onClick="{{ openNotes }}" aria-label="Choose a note" style="position:absolute;left:72px;right:72px;top:56px;height:44px;text-align:center;line-height:1.2;z-index:20"><div style="font:600 15px Inter;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{ noteTitle }} ${icon('chevDown', 12, { sw: 2.4 })}</div><div class="sec" style="font:500 12px Inter">{{ deckSub }}</div></button>
<div style="position:absolute;right:16px;top:56px;z-index:20">${S.glassBtn({ icon: 'more', label: 'Slide options', onClick: 'openMore' })}</div>
<button class="btn btn-filled {{ presentCls }}" onClick="{{ present }}" style="position:absolute;left:50%;transform:translateX(-50%);bottom:42px;height:54px;padding:0 30px;border-radius:27px;z-index:25;box-shadow:var(--sh-pop)">${icon('playFill', 17)}Present</button>`;
  const deckView = `<div class="sd-scroll" style="position:absolute;left:0;right:0;top:0;bottom:0;overflow-y:auto;padding:${pad ? '104px 40px 40px' : '116px 16px 120px'}">
${ifv('hasSlides', `<div class="sd-tip anim-rise">${icon('info', 17)}<span>Slides come from the note. Edit the note to change them; nothing here changes the note.</span><a class="btn btn-plain btn-s" href="${S.href(dev, 'Markdown')}">Edit the note</a></div><div class="sd-grid" style="grid-template-columns:repeat(${pad ? 4 : 2},${TW}px)">${thumbs}</div>`)}</div>
${ifv('noSlides', empty)}`;

  // ---------- presenter ----------
  const slideStack = (s, v, cls) => KEYS.map((k) => `<div class="sl-v {{ ${v}.${k} }}">${scaled(k, s, cls)}</div>`).join('');
  const inkLayer = (w, h) => `<div style="position:absolute;left:0;top:0;width:960px;height:540px;transform:scale(${(w / 960).toFixed(5)});transform-origin:0 0;pointer-events:{{ penPE }}" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(960, 540, 'ink')}</div>`;
  const laser = ifv('laserVis', `<i class="sl-laser" style="{{ laserStyle }}"></i>`);
  const stage = (w, h, s) => `<div class="pv-stage" style="width:${w}px;height:${h.toFixed(1)}px" onClick="{{ stageTap }}" onPointerMove="{{ laserMove }}" onPointerLeave="{{ laserOut }}" role="img" aria-label="Current slide. Tap to go to the next slide.">${slideStack(s, 'cur', 'sl-anim')}${inkLayer(w, h)}${laser}</div>`;
  const toolBtns = (big) => `<button class="pv-b {{ laserCls }}" onClick="{{ toggleLaser }}" aria-label="Laser pointer">${icon('laser', 22)}${big ? '<span>Laser</span>' : ''}</button><button class="pv-b {{ penCls }}" onClick="{{ togglePen }}" aria-label="Pen">${icon('pen', 22)}${big ? '<span>Pen</span>' : ''}</button>
${ifv('penOn', `<span class="pv-cols anim-fade">${[['r', 'Red'], ['b', 'Blue'], ['y', 'Highlighter']].map(([c, n]) => `<button class="pv-col {{ pc_${c} }}" onClick="{{ pick_${c} }}" aria-label="${n}"><i style="background:${c === 'y' ? 'var(--hl-y)' : 'var(--ink-' + c + ')'}"></i></button>`).join('')}<button class="pv-b {{ undoCls }}" onClick="{{ undo }}" aria-label="Undo">${icon('undo', 20)}</button><button class="pv-b {{ clearCls }}" onClick="{{ clearMarks }}" aria-label="Clear marks on this slide">${icon('eraser', 20)}${big ? '<span>Clear</span>' : ''}</button></span>`)}`;
  const timer = `<span class="pv-timer num" aria-label="Elapsed time">{{ timeText }}</span><button class="pv-b sm" onClick="{{ togglePause }}" aria-label="{{ pauseLabel }}">${ifv('pausedOn', icon('playFill', 16))}${ifv('runningOn', icon('pauseFill', 16), true)}</button><button class="pv-b sm" onClick="{{ resetTimer }}" aria-label="Reset timer">${icon('restore', 18)}</button>`;
  const notesCard = (h) => `<div class="pv-notes" style="height:${h}px"><div class="pv-nh"><span>Speaker notes</span><span style="flex:1"></span><button class="pv-b sm" onClick="{{ notesSmaller }}" aria-label="Smaller text">A<sup>−</sup></button><button class="pv-b sm" onClick="{{ notesBigger }}" aria-label="Larger text">A<sup>+</sup></button></div><div class="pv-nt" style="font-size:{{ notesPx }}px">{{ notesText }}</div></div>`;
  const nextCard = (w) => `<div class="pv-next"><div class="pv-lab">{{ nextLabel }}</div><div class="pv-nframe" style="width:${w}px;height:${(w * 9 / 16).toFixed(1)}px">${slideStack(w / 960, 'nx', '')}${ifv('atEnd', `<div class="pv-endcard">End of slides</div>`)}</div></div>`;
  const presenterPad = `<div class="pv" style="position:absolute;inset:0">
<div class="pv-top"><button class="btn pv-end" onClick="{{ endShow }}">End</button>${S.segmented([{ label: 'Presenter view', onClick: 'modePresenter', on: 'mPres' }, { label: 'Slide only', onClick: 'modeSlide', on: 'mSlide' }], { small: true, style: 'width:250px;margin-left:12px' })}<span style="flex:1"></span><span class="pv-count num">Slide {{ curN }} of {{ total }}</span><span style="flex:1"></span>${timer}</div>
<div style="position:absolute;left:24px;top:92px">${stage(CW, CH, CS)}</div>
<div class="pv-ctl" style="position:absolute;left:24px;top:${(92 + CH + 16).toFixed(0)}px;width:${CW}px"><button class="pv-nav {{ prevCls }}" onClick="{{ prev }}" aria-label="Previous slide">${icon('chevLeft', 26, { sw: 2.4 })}</button><button class="pv-nav wide {{ nextCls }}" onClick="{{ next }}" aria-label="Next slide">${icon('chevRight', 26, { sw: 2.4 })}<span>Next</span></button><span style="flex:1"></span>${toolBtns(true)}</div>
<div style="position:absolute;left:808px;top:92px;width:${NW}px">${nextCard(NW)}${notesCard(820 - 92 - 230 - 24)}</div>
</div>`;
  const slideOnlyPad = `<div class="pv pv-solo" style="position:absolute;inset:0">
<div style="position:absolute;left:0;top:${((820 - FH) / 2).toFixed(1)}px">${stage(FW, FH, FS)}</div>
<div class="glass pv-float" role="toolbar" aria-label="Slide controls"><button class="gbtn {{ prevCls }}" onClick="{{ prev }}" aria-label="Previous slide">${icon('chevLeft', 22, { sw: 2.4 })}</button><span class="num" style="font:600 14px Inter;min-width:64px;text-align:center">{{ curN }} / {{ total }}</span><button class="gbtn {{ nextCls }}" onClick="{{ next }}" aria-label="Next slide">${icon('chevRight', 22, { sw: 2.4 })}</button><span class="gsep"></span><button class="gbtn {{ laserCls }}" onClick="{{ toggleLaser }}" aria-label="Laser pointer">${icon('laser', 21)}</button><button class="gbtn {{ penCls }}" onClick="{{ togglePen }}" aria-label="Pen">${icon('pen', 21)}</button><span class="gsep"></span><button class="btn btn-plain btn-s" onClick="{{ modePresenter }}">Presenter view</button><button class="btn btn-plain btn-s" onClick="{{ endShow }}" style="color:var(--danger)">End</button></div>
</div>`;
  const presenterPhone = `<div class="pv" style="position:absolute;inset:0">
<div class="pv-top" style="top:54px;left:16px;right:16px;height:44px"><button class="btn pv-end" onClick="{{ endShow }}">End</button><span style="flex:1"></span><span class="pv-count num" style="font-size:14px">{{ curN }} of {{ total }}</span><span style="flex:1"></span>${timer}</div>
<div style="position:absolute;left:16px;top:112px">${stage(CW, CH, CS)}</div>
<div class="pv-ctl" style="position:absolute;left:16px;right:16px;top:${(112 + CH + 12).toFixed(0)}px">${toolBtns(false)}</div>
<div style="position:absolute;left:16px;right:16px;top:${(112 + CH + 72).toFixed(0)}px;display:flex;gap:12px;align-items:flex-start">${nextCard(NW)}<div style="flex:1;min-width:0;padding-top:20px"><div class="pv-lab">Slide title</div><div style="font:600 15px/20px Inter;color:#fff;margin-top:2px">{{ curTitle }}</div></div></div>
<div style="position:absolute;left:16px;right:16px;top:${(112 + CH + 72 + 128).toFixed(0)}px">${notesCard(874 - (112 + CH + 72 + 128) - 130)}</div>
<div style="position:absolute;left:16px;right:16px;bottom:34px;display:flex;gap:12px"><button class="pv-nav {{ prevCls }}" onClick="{{ prev }}" aria-label="Previous slide" style="flex:1">${icon('chevLeft', 26, { sw: 2.4 })}<span>Back</span></button><button class="pv-nav wide {{ nextCls }}" onClick="{{ next }}" aria-label="Next slide" style="flex:2">${icon('chevRight', 26, { sw: 2.4 })}<span>Next</span></button></div>
</div>`;

  // ---------- sheets, menus, alerts ----------
  const splitRows = [['breaks', 'Slide breaks (---)', 'A line of three dashes starts a new slide'], ['h1', 'Level 1 headings', 'Each # heading starts a new slide'], ['h2', 'Level 2 headings', 'Each ## heading starts a new slide'], ['scroll', 'One scrolling slide', 'The whole note on one slide that scrolls']];
  const splitBody = `<div class="sec" style="font:500 13.5px/19px Inter;padding:4px 6px 12px">Choose where a new slide starts. The note itself does not change.</div>
<div class="list">${splitRows.map(([k, t, d]) => `<button class="row" onClick="{{ sp_${k} }}" style="min-height:64px"><span class="row-main"><span class="row-title" style="display:block">${t}</span><span class="row-sub">${d}</span></span><span class="row-value num">{{ spn_${k} }}</span><span class="sp-check {{ spOn_${k} }}">${icon('check', 18, { sw: 2.4 })}</span></button>`).join('')}</div>
<div class="sp-strip">${[0, 1, 2, 3, 4, 5].map((i) => `<i style="{{ strip.s${i} }}"></i>`).join('')}<span class="sec num" style="font:500 12.5px Inter;margin-left:6px">{{ stripText }}</span></div>`;
  const expBody = `${ifv('expIdle', `<div class="list-head" style="padding:4px 6px 6px;font:600 13px Inter;color:var(--label2)">Layout</div>
${S.segmented([{ label: 'Slides', onClick: 'ex_slides', on: 'exOn_slides' }, { label: 'With notes', onClick: 'ex_notes', on: 'exOn_notes' }, { label: 'Handout', onClick: 'ex_hand', on: 'exOn_hand' }], { style: 'width:100%' })}
<div class="ex-prev">${ifv('exIs_slides', `<div class="ex-pg land"><i class="ex-s" style="inset:8px"></i></div><div class="ex-pg land"><i class="ex-s" style="inset:8px"></i></div>`, true)}${ifv('exIs_notes', `<div class="ex-pg"><i class="ex-s" style="left:8px;right:8px;top:8px;height:52px"></i><i class="ex-l" style="top:70px"></i><i class="ex-l" style="top:80px"></i><i class="ex-l" style="top:90px;right:30px"></i></div><div class="ex-pg"><i class="ex-s" style="left:8px;right:8px;top:8px;height:52px"></i><i class="ex-l" style="top:70px"></i><i class="ex-l" style="top:80px;right:24px"></i></div>`)}${ifv('exIs_hand', `<div class="ex-pg">${[0, 1, 2].map((i) => `<i class="ex-s" style="left:8px;width:46px;top:${8 + i * 30}px;height:26px"></i><i class="ex-l" style="left:60px;top:${14 + i * 30}px"></i><i class="ex-l" style="left:60px;top:${22 + i * 30}px"></i>`).join('')}</div>`)}<span class="sec num" style="font:500 12.5px Inter;align-self:center">{{ exPages }}</span></div>
${group('Options', [`<label class="row" for="ex-marks"><span class="row-main"><span class="row-title" style="display:block">Include pen marks</span><span class="row-sub">{{ marksSub }}</span></span><input id="ex-marks" type="checkbox" class="switch" checked="{{ exMarks }}" onChange="{{ flipMarks }}"></label>`, `<label class="row" for="ex-num"><span class="row-main"><span class="row-title">Slide numbers</span></span><input id="ex-num" type="checkbox" class="switch" checked="{{ exNum }}" onChange="{{ flipNum }}"></label>`])}
<button class="btn btn-filled" onClick="{{ runExport }}" style="width:100%;height:50px;margin-top:18px">Export PDF</button>`, true)}
${ifv('expRun', `<div style="padding:30px 8px 10px;text-align:center"><div style="font:600 17px Inter">Making the PDF</div><div class="sec num" style="font:500 13.5px Inter;margin-top:4px">{{ expLabel }}</div><div class="sc-prog" style="margin-top:18px"><b style="{{ expBar }}"></b></div><button class="btn btn-plain" onClick="{{ cancelExport }}" style="margin-top:14px">Cancel</button></div>`)}
${ifv('expDone', `<div class="anim-rise" style="padding:18px 4px 6px;text-align:center"><span style="color:var(--success);display:inline-flex">${icon('checkCircle', 40)}</span><div style="font:600 17px Inter;margin-top:8px">PDF ready</div><div class="sec" style="font:500 13.5px Inter;margin-top:4px">{{ expFile }}</div><div style="display:flex;gap:10px;justify-content:center;margin-top:18px"><a class="btn btn-gray" href="${S.href(dev, 'Share')}">${icon('share', 17)}Share</a><button class="btn btn-gray" onClick="{{ saveFiles }}">${icon('folder', 17)}Save to Files</button></div></div>`)}`;
  const sheet = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'closeSheet' }, o));
  const sheets = ifv('shSplit', sheet({ title: 'Split into slides', trailing: { label: 'Done', bold: true, onClick: 'closeSheet' }, width: 540, body: splitBody, detent: 'medium' }))
    + ifv('shExport', sheet({ title: 'Export as PDF', leading: { label: 'Cancel', onClick: 'closeSheet' }, width: 540, body: expBody, detent: 'large' }));
  const notesMenu = ifv('menuNotes', `<div style="position:absolute;inset:0;z-index:80" onClick="{{ closeMenu }}"></div>${S.menu({ style: pad ? 'left:24px;top:88px;z-index:81;width:320px' : 'left:50%;margin-left:-150px;top:104px;z-index:81;width:300px', origin: pad ? 'top left' : 'top center', items: [{ head: 'Present a note' }, { label: 'Finite-time Carnot engines', icon: 'slides', onClick: 'noteCarnot', check: 'isCarnot' }, { label: 'Reading notes · week 6', icon: 'note', onClick: 'noteReading', check: 'isReading' }, { sep: true }, { label: 'Open the note', icon: 'edit', href: S.href(dev, 'Markdown') }] })}`);
  const moreMenu = pad ? '' : ifv('menuMore', `<div style="position:absolute;inset:0;z-index:80" onClick="{{ closeMenu }}"></div>${S.menu({ style: 'right:12px;top:104px;z-index:81;width:260px', items: [{ label: 'Split into slides…', icon: 'split', onClick: 'openSplitM' }, { label: 'Export as PDF…', icon: 'export', onClick: 'openExportM' }, { label: 'Choose a note…', icon: 'note', onClick: 'openNotes' }] })}`);
  const endAlert = ifv('alertEnd', S.alert({ title: 'Keep your pen marks?', message: 'Pen marks are not part of the note. Export them with the slides as a PDF, or discard them.', actions: [{ label: 'Export PDF with marks', onClick: 'endExport', kind: 'filled' }, { label: 'Discard marks', onClick: 'endDiscard', kind: 'danger' }, { label: 'Keep presenting', onClick: 'endCancel' }] }));

  const logic = INK_PLUS + `
  componentWillUnmount() { this.stop(); clearInterval(this._tick); clearInterval(this._ex); if (this._toastT) clearTimeout(this._toastT); }
  componentDidMount() { this._tick = setInterval(() => { if (this.view() === 'present' && !this.state.paused) this.setState({ tk: (this.state.tk || 0) + 1 }); }, 1000); if (this.props.screen === 'Presenting') this.setState({ cur: 2, tk: 252 }); }
  say(msg) { if (this._toastT) clearTimeout(this._toastT); this.setState({ toast: msg }); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  view() { const st = this.state; if (st.view) return st.view; return this.props.screen === 'Presenting' ? 'present' : 'deck'; }
  note() { return this.state.note || (this.props.screen === 'No slides' ? 'reading' : 'carnot'); }
  deck() { const sp = this.state.split || 'breaks'; if (this.note() === 'reading') return sp === 'scroll' ? ['rs'] : []; return ${JSON.stringify(DECKS)}[sp]; }
  goTo(i) { const d = this.deck(); const n = Math.max(0, Math.min(d.length - 1, i)); if (n === (this.state.cur || 0)) return; this.setState({ cur: n, lzOn: false }); }
  inkBlocked() { return !this.state.pen; }
  vals() {
    const st = this.state; const pad = ${pad}; const d = this.deck(); const keys = ${JSON.stringify(KEYS)}; const view = this.view();
    const cur = Math.min(st.cur || 0, Math.max(0, d.length - 1)); const ck = d[cur]; const nk = d[cur + 1];
    const k = this._ink(); const surf = 'sl' + (ck || ''); const ink = this.inkVals(surf);
    const marks = k.strokes.length; const curMarks = k.strokes.filter((x) => x.s === surf).length;
    const sp = st.split || 'breaks'; const NAMES = { breaks: 'Slide breaks', h1: 'Level 1 headings', h2: 'Level 2 headings', scroll: 'One scrolling slide' };
    const counts = this.note() === 'reading' ? { breaks: 0, h1: 0, h2: 0, scroll: 1 } : { breaks: 14, h1: 4, h2: 11, scroll: 1 };
    const th = {}, go = {}, num = {}, curV = {}, nx = {};
    keys.forEach((key) => { const i = d.indexOf(key); th[key] = i < 0 ? 'display:none' : 'order:' + i + ';animation-delay:' + Math.min(i * 30, 300) + 'ms'; num[key] = i < 0 ? '' : String(i + 1); go[key] = () => { this.setState({ view: 'present', cur: i, tk: 0, paused: false }); }; curV[key] = key === ck ? 'on' : ''; nx[key] = key === nk ? 'on' : ''; });
    const t = st.tk || 0; const mm = Math.floor(t / 60), ss = t % 60;
    const NOTES = ${JSON.stringify(NOTES)}; const TITLES = ${JSON.stringify(TITLES)};
    const ex = st.ex || 'slides'; const pages = ex === 'hand' ? Math.ceil(d.length / 3) : d.length;
    const strip = {}; const n = counts[sp]; for (let i = 0; i < 6; i++) strip['s' + i] = i < Math.min(n, 6) ? '' : 'opacity:.18';
    return {
      ink, th, go, num, cur: curV, nx, toast: st.toast, toastOn: !!st.toast,
      noteTitle: this.note() === 'reading' ? 'Reading notes · week 6' : 'Finite-time Carnot engines', deckSub: d.length ? d.length + (d.length === 1 ? ' slide' : ' slides') + ' · ' + NAMES[sp] : 'No slides · ' + NAMES[sp],
      hasSlides: d.length > 0, noSlides: d.length === 0, presentCls: d.length ? '' : 'is-disabled', splitName: NAMES[sp],
      deckOn: view === 'deck', presOn: view === 'present' && (!pad || (st.mode || 'presenter') === 'presenter'), soloOn: pad && view === 'present' && st.mode === 'slide',
      present: () => { if (!d.length) return; this.setState({ view: 'present', cur: 0, tk: 0, paused: false, menu: null }); },
      openSplit: this.on({ sheet: 'split', menu: null }), openExport: this.on({ sheet: 'export', exState: null, menu: null }), openSplitM: this.on({ sheet: 'split', menu: null }), openExportM: this.on({ sheet: 'export', exState: null, menu: null }),
      closeSheet: () => { clearInterval(this._ex); this.setState({ sheet: null, exState: null }); }, shSplit: st.sheet === 'split', shExport: st.sheet === 'export',
      openNotes: this.on({ menu: 'notes' }), openMore: this.on({ menu: 'more' }), menuNotes: st.menu === 'notes', menuMore: st.menu === 'more', closeMenu: this.on({ menu: null }),
      noteCarnot: () => { this.setState({ note: 'carnot', menu: null, cur: 0 }); }, noteReading: () => { this.setState({ note: 'reading', menu: null, cur: 0 }); }, isCarnot: this.note() === 'carnot', isReading: this.note() === 'reading',
      ...Object.fromEntries(['breaks', 'h1', 'h2', 'scroll'].flatMap((x) => [['sp_' + x, () => { this.setState({ split: x, cur: 0 }); this.say(NAMES[x] + ' · ' + (counts[x] ? counts[x] + (counts[x] === 1 ? ' slide' : ' slides') : 'no slides')); }], ['spn_' + x, counts[x] === 1 ? '1 slide' : counts[x] + ' slides'], ['spOn_' + x, sp === x ? 'on' : '']])),
      strip, stripText: n > 6 ? '+' + (n - 6) + ' more' : '',
      // presenter
      curN: String(cur + 1), total: String(d.length), curTitle: ck ? TITLES[ck] : '', notesText: ck ? NOTES[ck] : '', nextLabel: nk ? 'Next: ' + TITLES[nk] : 'Next', atEnd: !nk,
      prev: () => this.goTo(cur - 1), next: () => { if (!nk) { this.say('This is the last slide'); return; } this.goTo(cur + 1); }, prevCls: cur > 0 ? '' : 'is-disabled', nextCls: nk ? '' : 'is-dim',
      stageTap: (e) => { if (st.pen || st.laser) return; const r = e.currentTarget.getBoundingClientRect(); if (e.clientX - r.left < r.width * 0.3) this.goTo(cur - 1); else if (nk) this.goTo(cur + 1); },
      modePresenter: this.on({ mode: 'presenter' }), modeSlide: this.on({ mode: 'slide' }), mPres: (st.mode || 'presenter') === 'presenter' ? 'on' : '', mSlide: st.mode === 'slide' ? 'on' : '',
      timeText: String(mm).padStart(2, '0') + ':' + String(ss).padStart(2, '0'), togglePause: () => this.setState({ paused: !st.paused }), pauseLabel: st.paused ? 'Resume timer' : 'Pause timer', pausedOn: !!st.paused, runningOn: !st.paused,
      resetTimer: () => { this.setState({ tk: 0 }); this.say('Timer reset'); },
      notesPx: st.npx || (pad ? 18 : 16), notesSmaller: () => this.setState({ npx: Math.max(13, (st.npx || (pad ? 18 : 16)) - 2) }), notesBigger: () => this.setState({ npx: Math.min(28, (st.npx || (pad ? 18 : 16)) + 2) }),
      toggleLaser: () => this.setState({ laser: !st.laser, pen: false, lzOn: false }), laserCls: st.laser ? 'on' : '', laserVis: !!st.laser && !!st.lzOn,
      laserMove: (e) => { if (!st.laser) return; const r = e.currentTarget.getBoundingClientRect(); this.setState({ lzOn: true, lx: (e.clientX - r.left) / r.width * 100, ly: (e.clientY - r.top) / r.height * 100 }); },
      laserOut: () => { if (st.lzOn) this.setState({ lzOn: false }); }, laserStyle: 'left:' + (st.lx || 50).toFixed(2) + '%;top:' + (st.ly || 50).toFixed(2) + '%',
      togglePen: () => { const on = !st.pen; this.setState({ pen: on, laser: false }); if (on) { const c = st.penC || 'r'; this.inkPick(c === 'y' ? 'highlighter' : 'ballpoint', c, c === 'y' ? 14 : 3.2); } }, penCls: st.pen ? 'on' : '', penOn: !!st.pen, penPE: st.pen ? 'auto' : 'none',
      ...Object.fromEntries(['r', 'b', 'y'].flatMap((c) => [['pc_' + c, (st.penC || 'r') === c ? 'on' : ''], ['pick_' + c, () => { this.setState({ penC: c }); this.inkPick(c === 'y' ? 'highlighter' : 'ballpoint', c, c === 'y' ? 14 : 3.2); }]])),
      undo: () => this.inkUndo(), undoCls: k.undo.length ? '' : 'is-disabled', clearMarks: () => { if (!curMarks) return; this.inkClear(surf); this.say('Cleared the marks on this slide'); }, clearCls: curMarks ? '' : 'is-disabled',
      endShow: () => { if (marks) { this.setState({ alert: 'end' }); return; } this.setState({ view: 'deck', pen: false, laser: false }); this.say('Presentation ended · ' + String(mm).padStart(2, '0') + ':' + String(ss).padStart(2, '0')); },
      alertEnd: st.alert === 'end', endCancel: this.on({ alert: null }),
      endDiscard: () => { keys.forEach((x) => this.inkClear('sl' + x)); this.setState({ alert: null, view: 'deck', pen: false, laser: false }); this.say('Pen marks discarded'); },
      endExport: () => { this.setState({ alert: null, view: 'deck', pen: false, laser: false, sheet: 'export', exState: null, exMarks: true }); },
      // export
      ...Object.fromEntries(['slides', 'notes', 'hand'].flatMap((x) => [['ex_' + x, this.on({ ex: x })], ['exOn_' + x, ex === x ? 'on' : ''], ['exIs_' + x, ex === x]])),
      exPages: pages + (pages === 1 ? ' page' : ' pages'), exMarks: st.exMarks ?? (marks > 0), flipMarks: () => this.setState({ exMarks: !(st.exMarks ?? (marks > 0)) }), marksSub: marks ? marks + (marks === 1 ? ' mark' : ' marks') + ' from this presentation' : 'No pen marks yet',
      exNum: st.exNum !== false, flipNum: () => this.setState({ exNum: st.exNum === false }),
      expIdle: !st.exState, expRun: st.exState === 'run', expDone: st.exState === 'done', expLabel: 'Page ' + Math.max(1, Math.ceil((st.exPct || 0) / 100 * pages)) + ' of ' + pages, expBar: 'width:' + (st.exPct || 0) + '%',
      expFile: (this.note() === 'reading' ? 'Reading notes week 6' : 'Finite-time Carnot engines') + '.pdf · ' + pages + ' pages · ' + (0.18 * pages + 0.3).toFixed(1) + ' MB',
      runExport: () => { if (!d.length) { this.say('No slides to export'); return; } this.setState({ exState: 'run', exPct: 0 }); clearInterval(this._ex); this._ex = setInterval(() => { const p = (this.state.exPct || 0) + 12; if (p >= 100) { clearInterval(this._ex); this.setState({ exState: 'done', exPct: 100 }); } else this.setState({ exPct: p }); }, 180); },
      cancelExport: () => { clearInterval(this._ex); this.setState({ exState: null }); this.say('Export cancelled'); }, saveFiles: () => { this.setState({ sheet: null, exState: null }); this.say('Saved to Files · Inkstead / Exports'); },
      sbColor: view === 'present' ? '#fff' : '',
    };
  }`;

  const body = `${ifv('deckOn', `<div class="anim-fade" style="position:absolute;inset:0">${deckView}${deckHead}</div>`, true)}
${ifv('presOn', `<div class="anim-fade" style="position:absolute;inset:0">${pad ? presenterPad : presenterPhone}</div>`)}
${pad ? ifv('soloOn', `<div class="anim-fade" style="position:absolute;inset:0">${slideOnlyPad}</div>`) : ''}
${S.statusBar(dev, { color: '{{ sbColor }}' })}
${notesMenu}${moreMenu}${sheets}${endAlert}
${ifv('toastOn', S.toast({ text: '{{ toast }}', bottom: pad ? 40 : 112 }))}
${pad ? '' : S.homeIndicator()}`;

  const css = INK_CSS + `
.sd-grid{display:grid;gap:${pad ? '28px 22px' : '20px 12px'};justify-content:center}
.alert-actions .btn{min-height:44px;flex-shrink:0}
.sd-th{width:${TW}px;min-width:0;display:flex;flex-direction:column;gap:8px;text-align:left;animation:lm-rise 420ms cubic-bezier(.2,.8,.2,1) both;border-radius:12px}
.sd-frame{position:relative;display:block;border-radius:${pad ? 10 : 8}px;overflow:hidden;box-shadow:0 0 0 .5px var(--sep-strong),0 6px 18px rgba(20,24,40,.10);transition:transform 200ms}
.sd-th:active .sd-frame{transform:scale(.97)}
.sd-cap{display:flex;align-items:center;gap:8px;font:500 ${pad ? 13.5 : 12.5}px Inter;color:var(--label2);min-width:0;max-width:100%}
.sd-cap .num{font-weight:600;color:var(--label);min-width:14px}
.sd-name{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;flex:1;min-width:0}
.sd-warn{flex-shrink:0;font:600 11px Inter;padding:2px 7px;border-radius:8px;background:var(--fill);color:var(--label2)}
.sd-tip{display:flex;align-items:center;gap:10px;max-width:${pad ? 760 : 370}px;margin:0 auto ${pad ? 26 : 18}px;padding:${pad ? '10px 10px 10px 16px' : '10px 12px'};border-radius:16px;background:var(--card);box-shadow:0 0 0 .5px var(--sep-strong);font:500 13.5px/18px Inter;color:var(--label2)${pad ? '' : ';flex-wrap:wrap'}}
.sd-tip span{flex:1;min-width:0}
.sl{position:absolute;inset:0 auto auto 0;width:960px;height:540px;transform-origin:0 0;background:#FBFAF6;color:#1B1F2A;overflow:hidden}
.sl-in{position:absolute;inset:0;padding:58px 72px 50px}
.sl-t{font:600 46px/1.15 'Source Serif 4',Georgia,serif;letter-spacing:-.6px}
.sl-rule{display:block;width:72px;height:4px;border-radius:2px;background:#2F5BD3;margin:18px 0 26px}
.sl-cover{position:absolute;left:84px;right:84px;top:150px}
.sl-title{font:600 62px/1.08 'Source Serif 4',Georgia,serif;letter-spacing:-1px}
.sl-subt{font:400 28px/1.35 Inter;color:#4A5160;max-width:700px}
.sl-foot2{position:absolute;top:290px;left:0;right:0;font:500 18px/1.4 Inter;color:#7A808C}
.sl-ul{margin:0;padding:0 0 0 30px;font:400 29px/1.4 Inter}
.sl-ul li{margin-bottom:16px}.sl-ul li::marker{color:#2F5BD3}
.sl-f{margin:40px 0 0;font:italic 400 60px/1.2 'Source Serif 4',Georgia,serif;text-align:center}
.sl-cap{margin-top:34px;text-align:center;font:400 22px/1.4 Inter;color:#5B6270}
.sl-cmp{display:flex;flex-direction:column;gap:18px;margin-top:30px}
.sl-cmp div{display:flex;align-items:baseline;padding:22px 28px;border-radius:18px;background:#F0EEE7}
.sl-cmp span{flex:1;font:500 28px Inter;color:#4A5160}.sl-cmp b{font:italic 500 44px 'Source Serif 4',Georgia,serif}
.sl-tab{width:100%;border-collapse:collapse;font:400 21px Inter}
.sl-tab th{text-align:left;font-weight:600;color:#5B6270;padding:10px 8px;border-bottom:2px solid #D8D5CC}
.sl-tab td{padding:14px 8px;border-bottom:1px solid #E6E3DB}.sl-tab td.obs{font-weight:700;color:#2F5BD3}
.sl-grp{display:flex;flex-direction:column;gap:16px}
.sl-grp div{display:flex;flex-direction:column;gap:2px}
.sl-grp b{font:600 26px Inter}.sl-grp span{font:400 22px/1.35 Inter;color:#4A5160}
.sl-grp.dense{gap:9px}.sl-grp.dense b{font-size:20px}.sl-grp.dense span{font-size:16.5px}
.sl-scroll{position:absolute;inset:0;padding:54px 72px;overflow-y:auto}
.sl-sec{display:flex;flex-direction:column;gap:4px;margin-bottom:22px}.sl-sec b{font:600 26px Inter}.sl-sec span{font:400 21px/1.4 Inter;color:#4A5160}
.sl-num{position:absolute;right:40px;bottom:26px;font:600 16px Inter;color:#9AA0AB}
.sl-deck{position:absolute;left:72px;bottom:26px;font:500 15px Inter;color:#9AA0AB}
.sl-v{display:none;position:absolute;inset:0}.sl-v.on{display:block}
.sl-v.on .sl-anim{animation:sl-in 360ms cubic-bezier(.2,.8,.2,1) both}
@keyframes sl-in{from{opacity:0;transform:scale(${CS.toFixed(5)}) translateX(30px)}to{opacity:1}}
.pv-solo .sl-v.on .sl-anim{animation-name:sl-in2}
@keyframes sl-in2{from{opacity:0;transform:scale(${FS.toFixed(5)}) translateX(30px)}to{opacity:1}}
[data-motion=reduced] .sl-v.on .sl-anim,[data-motion=reduced] .sd-th{animation:lm-fade-in 160ms both!important}
@media (prefers-reduced-motion:reduce){.sl-v.on .sl-anim,.sd-th{animation:lm-fade-in 160ms both!important}}
.pv{background:#0D0F13;color:#fff}
.pv-top{position:absolute;left:24px;right:24px;top:28px;height:52px;display:flex;align-items:center;gap:8px}
.pv-end{height:40px;padding:0 18px;border-radius:20px;background:#E5483D;color:#fff;font:600 15px Inter}
.pv .seg{background:rgba(255,255,255,.1)}.pv .seg button{color:#fff}.pv .seg button.on{background:rgba(255,255,255,.24);color:#fff}
.pv-count{font:600 16px Inter;color:#fff}
.pv-timer{font:600 ${pad ? 22 : 18}px Inter;letter-spacing:.5px;min-width:${pad ? 70 : 56}px;text-align:right;color:#fff}
.pv-stage,.sd-grid,.pv-nframe{user-select:none;-webkit-user-select:none}
.pv-stage{position:relative;border-radius:${pad ? 14 : 10}px;overflow:hidden;box-shadow:0 0 0 1px rgba(255,255,255,.12);touch-action:none;cursor:pointer}
.pv-solo .pv-stage{border-radius:0;box-shadow:none}
.pv-b{height:44px;min-width:44px;padding:0 12px;border-radius:22px;display:inline-flex;align-items:center;justify-content:center;gap:6px;color:#fff;font:600 14px Inter;background:rgba(255,255,255,.08)}
.pv-b.sm{height:36px;min-width:44px;padding:0 10px;font:600 14px Inter}
.pv-b.on{background:#fff;color:#0D0F13}
.pv-b.is-disabled{opacity:.35}
.pv-ctl{display:flex;align-items:center;gap:10px;flex-wrap:nowrap}
.pv-nav{height:56px;min-width:64px;padding:0 18px;border-radius:28px;background:rgba(255,255,255,.12);color:#fff;display:inline-flex;align-items:center;justify-content:center;gap:6px;font:600 16px Inter}
.pv-nav.wide{background:var(--tint);min-width:150px}
.pv-nav.is-disabled{opacity:.35}.pv-nav.is-dim{opacity:.55}
.pv-cols{display:inline-flex;align-items:center;gap:6px}
.pv-col{width:44px;height:44px;border-radius:22px;display:inline-flex;align-items:center;justify-content:center}
.pv-col i{width:24px;height:24px;border-radius:12px;box-shadow:inset 0 0 0 1.5px rgba(255,255,255,.4)}
.pv-col.on i{box-shadow:0 0 0 2.5px #0D0F13,0 0 0 4.5px #fff}
.pv-lab{font:600 12.5px Inter;color:rgba(255,255,255,.6);margin-bottom:8px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.pv-nframe{position:relative;border-radius:10px;overflow:hidden;background:#1C1F26;box-shadow:0 0 0 1px rgba(255,255,255,.1)}
.pv-endcard{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font:600 14px Inter;color:rgba(255,255,255,.6)}
.pv-notes{margin-top:${pad ? 20 : 0}px;border-radius:16px;background:#181B21;display:flex;flex-direction:column;overflow:hidden}
.pv-nh{display:flex;align-items:center;gap:6px;padding:8px 8px 4px 16px;font:600 12.5px Inter;color:rgba(255,255,255,.6)}
.pv-nt{padding:4px 16px 16px;line-height:1.45;color:#F2F3F5;overflow-y:auto;flex:1}
.sl-laser{position:absolute;width:18px;height:18px;margin:-9px 0 0 -9px;border-radius:50%;background:#FF3B30;box-shadow:0 0 0 4px rgba(255,59,48,.28),0 0 22px 8px rgba(255,59,48,.45);pointer-events:none;z-index:5}
.pv-float{position:absolute;left:50%;transform:translateX(-50%);bottom:26px;height:56px;display:flex;align-items:center;gap:4px;padding:0 8px;border-radius:28px;z-index:20}
.sp-check{width:24px;display:inline-flex;justify-content:center;color:var(--tint);opacity:0}.sp-check.on{opacity:1}
.sp-strip{display:flex;align-items:center;gap:6px;padding:14px 6px 2px}
.sp-strip i{width:40px;height:22.5px;border-radius:4px;background:var(--card);box-shadow:0 0 0 1px var(--sep-strong);transition:opacity 200ms}
.ex-prev{display:flex;gap:12px;justify-content:center;padding:18px 0 6px}
.ex-pg{position:relative;width:84px;height:110px;border-radius:6px;background:var(--card);box-shadow:0 0 0 1px var(--sep-strong),0 4px 12px rgba(0,0,0,.06)}
.ex-pg.land{width:120px;height:72px}
.ex-s{position:absolute;border-radius:3px;background:var(--tint-soft);box-shadow:inset 0 0 0 1px var(--tint-ring)}
.ex-l{position:absolute;left:8px;right:12px;height:3px;border-radius:2px;background:var(--fill)}
.sc-prog{height:6px;border-radius:3px;background:var(--fill);overflow:hidden}.sc-prog b{display:block;height:100%;background:var(--tint);border-radius:3px;transition:width 160ms}`;

  return page.artboard({ title: `Lumen · ${pad ? 'iPad' : 'iPhone'} · Slides`, w: W, h: H, body, logic, extraCss: css, rootClass: pad ? '' : 'lm-iphone', state: {},
    props: { screen: { editor: 'enum', options: ['Slides', 'Presenting', 'No slides'], default: 'Slides' } } });
}

for (const dev of ['ipad', 'iphone']) page.write(path.join(OUT, dev, 'Slides.dc.html'), build(dev));
