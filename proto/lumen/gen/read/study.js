// Study (iPad + iPhone): home, deck, playable review with FSRS intervals, session end, statistics,
// presets, card syntax, backlog, quiz (deck or AI from a note), timer, cards from a note (AI), from handwriting.
'use strict';
const L = require('./lib');
const { S, K, C, icon, when, each, ai, gb, catcher, group, rowCtl, stepper } = L;
const D = require('./study-data');
const { StudyLogic } = require('./study-logic');
const SX = require('./study-extra');

const CSS = `
.rd-face{position:absolute;inset:0;backface-visibility:hidden;-webkit-backface-visibility:hidden;border-radius:32px;background:var(--card);box-shadow:var(--sh-card);overflow:hidden;display:flex;flex-direction:column}
[data-motion=reduced] .rd-face{transition:opacity 160ms!important}
.rd-top{display:flex;align-items:center;justify-content:space-between;height:44px}
.rd-q{font:700 28px/34px Inter;letter-spacing:-.7px;text-wrap:pretty}
.rd-a{font:700 32px/38px Inter;letter-spacing:-.8px;text-wrap:pretty}
.rd-div{display:flex;align-items:center;gap:12px;margin:18px 0 14px;font:600 11.5px Inter;letter-spacing:.09em;color:var(--label2)}
.rd-div::before,.rd-div::after{content:'';flex:1;height:.5px;background:var(--sep-strong)}
.rd-rate{flex:1;height:66px;border-radius:24px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:1px}
.rd-rate b{font:700 16px Inter;letter-spacing:-.2px}
.rd-rate span{font:500 12.5px 'Inter Tight',Inter;color:var(--label2)}
.rd-gap{display:inline-block;min-width:120px;height:30px;vertical-align:-4px;border-radius:8px;background:var(--tint-soft);box-shadow:inset 0 -2px 0 var(--tint)}
.rd-mark{background:var(--tint-soft);color:var(--tint-text);border-radius:8px;padding:0 6px}
.rd-cov{position:absolute;border-radius:7px;background:var(--label3)}
.rd-cov.t{background:var(--tint);opacity:1;color:#fff;display:flex;align-items:center;justify-content:center;font:700 15px Inter}
.rd-flash{position:relative;height:32px;padding:0 14px;border-radius:16px;display:flex;align-items:center;gap:6px;font:600 13px Inter;background:var(--toast);color:var(--on-toast);z-index:40;white-space:nowrap}
.heat{display:grid;grid-template-rows:repeat(7,var(--c));grid-auto-flow:column;grid-auto-columns:var(--c);gap:var(--g)}
.heat i{border-radius:4px;background:var(--fill)}
.heat .l1{background:color-mix(in srgb,var(--tint) 28%,transparent)}.heat .l2{background:color-mix(in srgb,var(--tint) 50%,transparent)}.heat .l3{background:color-mix(in srgb,var(--tint) 74%,transparent)}.heat .l4{background:var(--tint)}
.st-new{background:color-mix(in srgb,var(--easy) 14%,transparent);color:var(--easy)}.st-learning{background:color-mix(in srgb,var(--hard) 14%,transparent);color:var(--hard)}.st-young{background:color-mix(in srgb,var(--good) 14%,transparent);color:var(--good)}.st-mature{background:var(--fill2);color:var(--label3)}.st-suspended{background:var(--fill);color:var(--label2)}
.qopt{width:100%;min-height:56px;border-radius:18px;background:var(--fill);display:flex;align-items:center;gap:12px;padding:0 18px;font:600 16px Inter;text-align:left;transition:background-color 180ms,box-shadow 180ms,opacity 180ms}
.qopt.ok{background:var(--success-soft);box-shadow:inset 0 0 0 2px var(--good);color:var(--good)}
.qopt.bad{background:var(--danger-soft);box-shadow:inset 0 0 0 2px var(--again);color:var(--again);animation:rd-shake 320ms}
.qopt.dim{opacity:.45}
.mt{width:100%;min-height:52px;border-radius:16px;background:var(--fill);padding:0 14px;font:600 15px Inter;text-align:left;transition:all 180ms}
.mt.sel{background:var(--tint-soft);box-shadow:inset 0 0 0 2px var(--tint);color:var(--tint-text)}
.mt.done{background:var(--success-soft);color:var(--good);opacity:.7}
.mt.bad{animation:rd-shake 320ms;box-shadow:inset 0 0 0 2px var(--again)}
@keyframes rd-shake{0%,100%{transform:none}25%{transform:translateX(-6px)}75%{transform:translateX(6px)}}
.qr-right{color:var(--good)}.qr-wrong,.qr-skipped{color:var(--again)}.qr-almost{color:var(--hard)}
.rd-tool{display:flex;flex-direction:column;align-items:flex-start;gap:3px;padding:14px 16px;border-radius:22px;background:var(--card);box-shadow:var(--sh-tile);text-align:left;transition:transform 120ms}
.rd-tool:active{transform:scale(.97)}
.rd-tool .ti{width:32px;height:32px;border-radius:10px;display:flex;align-items:center;justify-content:center;color:#fff;margin-bottom:6px}
.rd-tool b{font:600 14.5px Inter;letter-spacing:-.2px;display:flex;align-items:center;gap:6px}
.rd-tool span{font:500 12.5px/16px Inter;color:var(--label2)}
.rd-bar{display:flex;align-items:flex-end;gap:3px}
.rd-bar>div{flex:1;display:flex;flex-direction:column-reverse;gap:1px}
.rd-bar>div i{display:block;border-radius:3px 3px 1px 1px;background:var(--good)}
.rd-bar>div i+i{background:var(--again)}
.rd-hist{display:flex;align-items:flex-end;gap:6px;height:96px}
.rd-hist>div{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:flex-end;gap:5px;height:100%;font:500 10.5px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label2)}
.rd-hist>div i{width:100%;border-radius:5px;background:var(--tint)}
.rd-stat{background:var(--card);border-radius:22px;padding:14px 16px;box-shadow:var(--sh-tile)}
.rd-stat b{display:block;font:700 26px/32px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.6px}
.rd-stat>span{font:500 12.5px Inter;color:var(--label2)}
.rd-panel{background:var(--card);border-radius:26px;box-shadow:var(--sh-tile);padding:16px 18px}
.rd-panel h3{font:600 15px Inter;letter-spacing:-.2px}
.rd-lasso{position:absolute;border-radius:14px;border:2px dashed var(--tint);background:transparent;transition:background-color 200ms}
.rd-lasso.pick{animation:lm-pulse 1.4s infinite;background:var(--tint-soft)}
.rd-lasso.got{border-style:solid;background:color-mix(in srgb,var(--tint) 10%,transparent)}
.rd-occ{position:absolute;border-radius:8px;background:color-mix(in srgb,var(--tint) 82%,transparent);color:#fff;font:700 13px Inter;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 1.5px var(--card)}
.rd-occ.live{background:color-mix(in srgb,var(--tint) 35%,transparent);border:1.5px dashed var(--tint)}
.rd-hero{overflow:hidden;isolation:isolate}
.rd-hero::before,.rd-hero::after{content:'';position:absolute;z-index:-1;pointer-events:none;border-radius:50%}
.rd-hero::before{left:-18%;top:-10%;width:92%;height:230%;background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 36%,transparent),color-mix(in srgb,var(--tint) 15%,transparent) 55%,transparent)}
.rd-hero::after{right:-12%;top:-70%;width:52%;height:170%;background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 18%,transparent),transparent)}
[data-theme=dark] .rd-hero::before{background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 40%,transparent),color-mix(in srgb,var(--tint) 16%,transparent) 55%,transparent)}
[data-theme=dark] .rd-hero::after{background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 20%,transparent),transparent)}
.rd-dkrow{display:flex;align-items:center;padding-right:6px}
.rd-dkrow>.row{flex:1;min-width:0;padding-right:4px}
.rd-dkrow+.rd-dkrow{border-top:.5px solid var(--sep)}
.rd-lbtn{width:auto!important;padding:0 16px 0 12px;gap:8px;font:600 15px Inter;letter-spacing:-.2px}
.rd-wv{display:inline-flex;gap:2px;align-items:center;height:16px}.rd-wv i{width:3px;height:14px;border-radius:2px;background:currentColor;animation:lm-wave .9s infinite}.rd-wv i:nth-child(2){animation-delay:.15s}.rd-wv i:nth-child(3){animation-delay:.3s}
`;

// ---------- drawings ----------
// Bromine adding to ethene, three labels; `reveal` uncovers the target label.
function occlArt(w, reveal) {
  const s = w / 330; const o = []; const add = (d, c = 'a') => o.push(K.P(d, c));
  const seg = (a, b, sd, wd = 2.2) => add(K.stroke(K.handLine([a[0] * s, a[1] * s], [b[0] * s, b[1] * s], { seed: sd, bow: 0.4, k: 4 }), { w: wd * s, seed: sd, nib: -0.6, nibMin: 0.55 }));
  seg([14, 60], [58, 60], 1); seg([14, 68], [58, 68], 2);
  add(K.stroke(K.handLine([76 * s, 64 * s], [110 * s, 63 * s], { seed: 3 }), { w: 1.9 * s, seed: 3 }));
  K.arrowHead([110 * s, 63 * s], 0, 8 * s, 0.5).forEach((p, i) => add(K.stroke(p, { w: 1.9 * s, seed: 4 + i, taperStart: 0.05 })));
  seg([130, 72], [178, 72], 6); seg([130, 72], [154, 40], 7); seg([178, 72], [154, 40], 8);
  add(K.stroke(K.handLine([196 * s, 64 * s], [230 * s, 63 * s], { seed: 9 }), { w: 1.9 * s, seed: 9 }));
  K.arrowHead([230 * s, 63 * s], 0, 8 * s, 0.5).forEach((p, i) => add(K.stroke(p, { w: 1.9 * s, seed: 10 + i, taperStart: 0.05 })));
  seg([250, 66], [300, 66], 12); seg([250, 66], [244, 38], 13); seg([300, 66], [312, 86], 14);
  const lab = (x, y, t, fs = 19, c = 'a') => `<div class="hand ic-${c}" style="position:absolute;left:${x * s}px;top:${y * s}px;font-size:${fs * s}px;font-weight:600;white-space:nowrap">${t}</div>`;
  const labels = lab(80, 26, 'Br₂') + lab(147, 10, 'Br⁺', 17) + lab(232, 8, 'Br') + lab(308, 82, 'Br');
  const names = [[10, 126, 'ethene', 52], [112, 126, 'bromonium ion', 100], [222, 126, '1,2-dibromoethane', 124]];
  const nameMk = names.map(([x, y, t]) => lab(x, y, t, 17, 'm')).join('');
  const covers = names.map(([x, y, t, cw], i) => {
    if (i === 1) return reveal ? `<div style="position:absolute;left:${(x - 6) * s}px;top:${(y - 3) * s}px;width:${(cw + 12) * s}px;height:${26 * s}px;border-radius:7px;box-shadow:inset 0 0 0 2px var(--good)"></div>` : `<div class="rd-cov t" style="left:${(x - 6) * s}px;top:${(y - 3) * s}px;width:${(cw + 12) * s}px;height:${26 * s}px">?</div>`;
    return `<div class="rd-cov" style="left:${(x - 6) * s}px;top:${(y - 3) * s}px;width:${(cw + 12) * s}px;height:${26 * s}px"></div>`;
  }).join('');
  return `<div style="position:relative;width:${w}px;height:${156 * s}px"><svg width="${w}" height="${156 * s}" style="position:absolute;inset:0;overflow:visible" aria-hidden="true">${o.join('')}</svg>${labels}${nameMk}${covers}</div>`;
}
// Handwritten answer for the handwriting card.
function handAnswer(w) {
  const o = []; const add = (d, c = 'a') => o.push(K.P(d, c));
  const seg = (a, b, sd) => add(K.stroke(K.handLine(a, b, { seed: sd, bow: 0.4, k: 4 }), { w: 2.2, seed: sd, nib: -0.6, nibMin: 0.55 }));
  seg([64, 60], [112, 60], 31); seg([150, 60], [198, 60], 32);
  o.push(K.underline(40, 104, 230, { seed: 33, color: 'r' }));
  return `<div style="position:relative;width:${w}px;height:120px;margin:0 auto"><svg width="${w}" height="120" style="position:absolute;inset:0;overflow:visible" aria-hidden="true">${o.join('')}</svg>
${K.line(20, 70, 26, 'Br')}${K.line(116, 70, 26, 'CH₂')}${K.line(202, 70, 26, 'CH₂')}${K.line(250, 70, 26, '— Br')}${K.line(70, 100, 19, '1,2-dibromoethane', { color: 'r', rot: -1 })}</div>`;
}
// Heat strip (12 weeks x 7 days).
const heat = (c, g) => `<div class="heat" style="--c:${c}px;--g:${g}px" aria-label="Reviews in the last 3 months">${D.heat.map((v) => `<i class="l${v}"></i>`).join('')}</div>`;
// Daily goal ring.
const ring = (r = 34, sw = 7) => `<svg width="${r * 2 + sw}" height="${r * 2 + sw}" viewBox="0 0 ${r * 2 + sw} ${r * 2 + sw}" aria-hidden="true" style="transform:rotate(-90deg)"><circle cx="${r + sw / 2}" cy="${r + sw / 2}" r="${r}" fill="none" stroke="var(--fill3)" stroke-width="${sw}"/><circle cx="${r + sw / 2}" cy="${r + sw / 2}" r="${r}" fill="none" stroke="var(--good)" stroke-width="${sw}" stroke-linecap="round" style="{{ goalStyle }};transition:stroke-dasharray 600ms cubic-bezier(.2,.8,.2,1)"/></svg>`;

// ---------- card faces ----------
function faces(d) {
  const ph = d === 'iphone';
  const pad = ph ? '20px 22px 22px' : '26px 34px 28px';
  const top = (lbl) => `<div class="rd-top"><span class="t-over sec">${ph ? '{{ cd.over }}' : 'Organic chemistry · ' + lbl}</span><span style="display:flex;gap:2px;margin-right:-10px">
<button class="gbtn" onClick="{{ speak }}" aria-label="Read aloud">${when('speakOn', '<span class="rd-wv tint"><i></i><i></i><i></i></span>')}${when('notSpeak', icon('speaker', 20), true)}</button>
<button class="gbtn {{ cd.starCls }}" onClick="{{ star }}" aria-label="Star this card">${icon('star', 20)}</button></span></div>`;
  const dw = ph ? 300 : 420;
  const front = `<div class="rd-face" style="{{ faceF }}"><div style="padding:${pad};display:flex;flex-direction:column;height:100%">
${top('{{ cd.kind }}')}
<div style="margin-top:${ph ? 10 : 18}px">
${when('cd.cloze', '<h2 dir="auto" class="rd-q">{{ cd.pre }}<span class="rd-gap" aria-label="blank"></span>{{ cd.post }}</h2>')}
${when('cd.typeCard', `<h2 dir="auto" class="rd-q">{{ cd.front }}</h2><label class="sec t-footnote" for="tyIn" style="display:block;margin-top:${ph ? 22 : 28}px">Your answer</label><div style="display:flex;gap:10px;margin-top:8px"><input id="tyIn" class="input" style="flex:1;height:52px;font-size:18px" placeholder="Type here" value="{{ cd.typed }}" onInput="{{ typeAns }}"><button class="btn btn-tinted" style="height:52px" onClick="{{ check }}">Check</button></div>`)}
${when('cd.occl', `<h2 dir="auto" class="rd-q" style="font-size:24px;line-height:30px">{{ cd.front }}</h2><div style="margin-top:${ph ? 30 : 44}px;display:flex;justify-content:center">${occlArt(dw, false)}</div>`)}
</div>
${when('cd.plain', `<div style="flex:1;display:flex;align-items:center;padding-bottom:${ph ? 60 : 30}px"><h2 dir="auto" class="rd-q" style="font-size:${ph ? 30 : 36}px;line-height:${ph ? 36 : 43}px;letter-spacing:-1px">{{ cd.front }}</h2></div>`, true)}
${when('cd.notPlain', '<div style="flex:1"></div>')}
${when('cd.hand', `<div class="well" style="border-radius:18px;background:var(--card2);padding:12px 14px;display:flex;gap:10px;align-items:center;margin-bottom:${ph ? 70 : 8}px">${icon('pencil', 20, { color: 'var(--label2)' })}<span class="sec t-footnote">Draw it in the scratch area or on paper, then show the answer.</span></div>`)}
</div></div>`;
  // Card text (rd-q, rd-a, note) is the user's content: dir=auto gives it the direction of its own text, as in notes.
  const back = `<div class="rd-face" style="{{ faceB }}"><div style="padding:${pad};display:flex;flex-direction:column;height:100%;overflow:hidden">
${top('{{ cd.kind }}')}
<div style="margin-top:${ph ? 10 : 18}px">
${when('cd.cloze', '<h2 dir="auto" class="rd-q" style="font-size:24px;line-height:31px">{{ cd.pre }}<span class="rd-mark">{{ cd.gap }}</span>{{ cd.post }}</h2>')}
${when('cd.plain', '<h2 dir="auto" class="rd-q">{{ cd.front }}</h2>', true)}${when('cd.typeCard', '<h2 dir="auto" class="rd-q">{{ cd.front }}</h2>')}${when('cd.occl', '<h2 dir="auto" class="rd-q" style="font-size:24px;line-height:30px">{{ cd.front }}</h2>')}
<div class="rd-div">ANSWER</div>
${when('cd.cloze', '<div dir="auto" class="rd-a" style="color:var(--tint-text)">{{ cd.gap }}</div>')}
${when('cd.plain', '<div dir="auto" class="rd-a">{{ cd.back }}</div>', true)}${when('cd.typeCard', '<div dir="auto" class="rd-a">{{ cd.back }}</div><div style="margin-top:8px;font:600 15px Inter;display:flex;gap:8px;align-items:center"><span class="sec">You wrote “{{ cd.typed }}”</span><span style="{{ cd.typedStyle }}">{{ cd.typedLine }}</span></div>')}${when('cd.occl', '<div dir="auto" class="rd-a">{{ cd.back }}</div>')}
${when('cd.hasNote', `<p dir="auto" class="sec" style="font:400 ${ph ? 16 : 17}px/${ph ? 23 : 25}px Inter;margin-top:10px;text-wrap:pretty">{{ cd.note }}</p>`)}
</div>
<div style="flex:1;display:flex;align-items:center;justify-content:center;min-height:0">
${when('cd.mark', `<div style="width:${ph ? 336 : 336}px;height:124px">${K.chemMarkovnikov(1)}</div>`)}
${when('cd.benz', K.chemBenzene())}
${when('cd.hand', handAnswer(ph ? 320 : 360))}
${when('cd.occl', occlArt(dw, true))}
</div>
<a href="${S.href(d, 'Notebook')}" class="sec" style="display:flex;align-items:center;gap:8px;height:44px;font:500 14px Inter;margin-bottom:${ph ? 64 : 0}px">${icon('note', 18)}<span>{{ cd.source }}</span>${icon('chevRight', 14, { sw: 2.2 })}</a>
</div></div>`;
  return front + back;
}
// The four (or two) rating buttons, as glass capsules (round 2).
function rateRow(style) {
  const b = (n, l, k, iv) => `<button class="glass rd-rate" onClick="{{ rate${n} }}" aria-label="${l}"><b style="color:var(--${k})">${l}</b>${when('showIv', `<span class="num">{{ iv.${iv} }}</span>`, true)}</button>`;
  return `<div style="${style};display:flex;gap:8px;z-index:30" class="anim-rise">
${when('four', b(1, 'Again', 'again', 'again') + b(2, 'Hard', 'hard', 'hard') + b(3, 'Good', 'good', 'good') + b(4, 'Easy', 'easy', 'easy'), true)}
${when('two', b(1, 'Wrong', 'again', 'again') + b(3, 'Right', 'good', 'good'))}</div>`;
}

// ---------- shared overlays (sheets) ----------
function sheets(d) {
  const ip = d === 'ipad';
  const sh = (o) => S.sheet(Object.assign({ device: d, detent: 'large', onDismiss: 'close' }, o));
  const seg = (items) => S.segmented(items);
  const pad = (h) => `<div class="page paper-lined" style="position:relative;height:${h}px;border-radius:18px;overflow:hidden;--gap:30px;--top:24px;box-shadow:inset 0 0 0 .5px var(--sep-strong)"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('pad')}>${K.INK_SVG(ip ? 512 : 370, h, 'pad')}</div>${when('pad.empty', `<div class="hand sec" style="position:absolute;left:18px;top:18px;font-size:24px;pointer-events:none">Write the answer here</div>`, true)}</div>`;
  const occEditor = (w, h) => `<div style="position:relative;width:${w}px;height:${h}px;border-radius:18px;background:var(--page);box-shadow:inset 0 0 0 .5px var(--sep-strong);overflow:hidden;touch-action:none" onPointerDown="{{ ocDown }}" onPointerMove="{{ ocMove }}" onPointerUp="{{ ocUp }}">
<div style="position:absolute;left:${(w - 360) / 2}px;top:26px;pointer-events:none">${K.chemBenzene()}</div>
<div class="hand ic-m" style="position:absolute;left:${w / 2 - 150}px;top:${h - 46}px;font-size:21px;pointer-events:none">ortho · meta · para positions</div>
${each('covers', 'c', '<div class="rd-occ anim-pop" style="{{ c.st }}">{{ c.n }}</div>', 0)}
${when('ocLiveOn', '<div class="rd-occ live" style="{{ ocLiveStyle }}"></div>')}</div>`;
  const cardBody = `<div style="padding:4px 4px 8px">${seg([{ label: 'Simple', onClick: 'setSimple', on: 'cmSimple' }, { label: 'Advanced', onClick: 'setAdv', on: 'cmAdv' }])}</div>
${when('adv', group('', [S.listRow({ title: 'Card type', value: '{{ ctLabel }}', chevron: true, onClick: 'openType' }), S.listRow({ title: 'Deck', value: '{{ deckName }}', chevron: true, onClick: 'goDeck' })]), true)}
${when('ctNotOccl', `<div class="list-label">Front</div><div class="list" style="padding:12px 14px"><div style="display:flex;justify-content:space-between;align-items:center"><span class="sec t-footnote">Question</span>${S.segmented([{ label: 'Text', onClick: 'setF', on: 'fTxtCls' }, { label: 'Handwriting', onClick: 'setFH', on: 'fHandCls' }], { small: true, style: 'width:220px' })}</div>
<textarea class="input" aria-label="Front" style="margin-top:10px;width:100%;height:76px;padding:12px 14px;resize:none;font:500 16px/22px Inter">Propene reacts with HBr. Which product forms?</textarea></div>
<div class="list-label">Back</div><div class="list" style="padding:12px 14px"><div style="display:flex;justify-content:space-between;align-items:center"><span class="sec t-footnote">Answer</span>${S.segmented([{ label: 'Text', onClick: 'setB', on: 'bTxtCls' }, { label: 'Handwriting', onClick: 'setBH', on: 'bHandCls' }], { small: true, style: 'width:220px' })}</div>
${when('bTxt', '<textarea class="input" aria-label="Back" style="margin-top:10px;width:100%;height:76px;padding:12px 14px;resize:none;font:500 16px/22px Inter">2-Bromopropane</textarea>', true)}${when('bHand', `<div style="margin-top:10px">${pad(ip ? 170 : 150)}</div>`)}</div>`, true)}
${when('ctOccl', `<div class="list-label">Picture with covers</div><div class="list" style="padding:12px">${occEditor(ip ? 488 : 346, ip ? 230 : 210)}<div class="sec t-footnote" style="margin-top:10px">{{ coverLine }}</div><div style="display:flex;gap:8px;margin-top:10px;align-items:center">${S.segmented([{ label: 'Hide all, guess one', onClick: 'setOccAll', on: 'occAll' }, { label: 'Hide one, guess one', onClick: 'setOccOne', on: 'occOne' }], { small: true, style: 'flex:1' })}<button class="btn btn-gray btn-s" onClick="{{ ocClear }}">Clear</button></div></div>`)}
<div style="margin-top:20px">${when('ctNotOccl', '<button class="btn btn-filled btn-wide btn-l" onClick="{{ addCard }}">Add card</button>', true)}${when('ctOccl', '<button class="btn btn-filled btn-wide btn-l" onClick="{{ addCovers }}">{{ coverBtn }}</button>')}</div>`;
  const typeRows = [['qa', 'Question and answer', 'Front, then back'], ['both', 'Both ways', 'Two cards: front to back and back to front'], ['type', 'Type the answer', 'Checked as right, almost or wrong'], ['cloze', 'Fill in the blank', '==gap== or curly braces in the text'], ['occl', 'Picture with covers', 'Hide parts of a drawing or picture'], ['hand', 'From handwriting', 'Lasso the question and the answer on a page']].map(([k, t, sub]) => S.listRow({ title: t, sub, onClick: 'setCt.' + k, right: `<sc-if value="{{ ct.${k} }}" hint-placeholder-val="{{ false }}"><span class="tint">${icon('check', 18, { sw: 2.4 })}</span></sc-if>` }));
  const presetBody = `<div style="display:flex;align-items:center;gap:12px;padding:2px 4px 14px"><span class="row-icon" style="background:{{ optDeck.c }};width:36px;height:36px;border-radius:10px">${icon('deck', 20, { color: '#fff', sw: 1.9 })}</span><div><div style="font:600 16px Inter;letter-spacing:-.2px">{{ optDeck.name }}</div><div class="sec t-footnote">{{ optDeck.sub }}</div></div></div>
<div class="list-label">Preset</div>${S.segmented([{ label: 'Default', onClick: 'setPreset.def', on: 'preset.def' }, { label: 'Exam cram', onClick: 'setPreset.cram', on: 'preset.cram' }, { label: 'Languages', onClick: 'setPreset.lang', on: 'preset.lang' }, { label: 'Gentle', onClick: 'setPreset.gentle', on: 'preset.gentle' }])}
<div class="list-foot sec">{{ preShared }}</div>
<div class="list-label">Desired retention</div><div class="list" style="padding:14px 16px 12px"><div style="display:flex;justify-content:space-between;align-items:baseline;font:600 15.5px Inter"><span>Remember</span><span class="num tint" style="font:700 20px 'Inter Tight',Inter,system-ui,sans-serif">{{ retTxt }}</span></div>
<input type="range" class="slider" min="70" max="97" value="{{ ret }}" onInput="{{ setRet }}" style="{{ retStyle }};margin-top:6px" aria-label="Desired retention"><div style="display:flex;justify-content:space-between" class="sec t-caption"><span>70 %</span><span>97 %</span></div>
<div class="sec t-footnote" style="margin-top:8px">{{ retNote }}</div><div style="font:600 13.5px Inter;margin-top:2px">{{ rpd }}</div></div>
<div class="list-label">Limits and steps</div>${S.list([rowCtl('New cards a day', stepper('newPd', 'newMinus', 'newPlus')), rowCtl('Reviews a day', stepper('maxRev', 'revMinus', 'revPlus')), S.listRow({ title: 'Learning steps', value: '{{ pre.learn }}', chevron: true }), S.listRow({ title: 'Relearning steps', value: '{{ pre.relearn }}', chevron: true }), S.listRow({ title: 'Maximum interval', value: '{{ pre.maxIv }}', chevron: true })])}
<div class="list-label">New cards</div>${S.segmented([{ label: 'In order added', onClick: 'setNewOrd.added', on: 'newOrd.added' }, { label: 'Random', onClick: 'setNewOrd.random', on: 'newOrd.random' }])}
<div class="list-label">Reviews</div>${S.segmented([{ label: 'Due date', onClick: 'setRevOrd.due', on: 'revOrd.due' }, { label: 'By deck', onClick: 'setRevOrd.deck', on: 'revOrd.deck' }, { label: 'Random', onClick: 'setRevOrd.random', on: 'revOrd.random' }])}
<div class="list-label">Answer buttons</div>${S.segmented([{ label: 'Again · Hard · Good · Easy', onClick: 'set4', on: 'b4' }, { label: 'Wrong · Right', onClick: 'set2', on: 'b2' }])}
<div class="list-foot sec">{{ btnNote }}</div>
${S.list([S.listRow({ title: 'Show next interval on buttons', sub: 'For example “Good · 10m”', toggle: 'showIv', onToggle: 'flipIv' }), S.listRow({ title: 'Bury related cards until tomorrow', sub: 'The other side of a card waits a day', toggle: 'bury', onToggle: 'flipBury' }), S.listRow({ title: 'Mark leeches', sub: 'Tag #leech and suspend a card that keeps failing', toggle: 'leechOn', onToggle: 'flipLeech' }), when('leechOn', rowCtl('After this many lapses', stepper('leechN', 'leechMinus', 'leechPlus')))], { style: 'margin-top:14px' })}
<div class="list-label">FSRS parameters</div><div class="list" style="padding:14px 16px">${when('trainIdle', '<div class="sec t-footnote">Fitted to your 2,140 reviews on 1 Dec. Inkstead can fit them again from your review history, on this device.</div>', true)}${when('trainRun', `<div class="t-footnote tint" style="display:flex;gap:8px;align-items:center"><span class="anim-spin" style="display:flex">${icon('sync', 16)}</span>Optimizing on this device…</div>`)}${when('trainDone', `<div class="t-footnote anim-fade" style="display:flex;gap:8px;align-items:center"><span class="ok" style="display:flex">${icon('checkCircleDone', 18)}</span><span>Optimized from 2,154 reviews just now. Error before 0.312, after <b class="ok">0.241</b>.</span></div>`)}
<button class="btn btn-tinted btn-wide" style="margin-top:12px" onClick="{{ train }}" disabled="{{ trainRun }}">{{ trainLbl }}</button></div>
${S.list([S.listRow({ title: 'Optimize once a month', sub: 'From your reviews, on this device', toggle: 'autoTrain', onToggle: 'flipAuto' })], { style: 'margin-top:14px' })}
${S.list([S.listRow({ title: 'Reset parameters…', danger: true, onClick: 'openReset' })], { style: 'margin-top:14px' })}
<div class="list-label">More</div>${S.list([S.listRow({ title: 'Spread backlog over days…', chevron: true, onClick: 'openBacklog' }), S.listRow({ title: 'Card syntax…', sub: 'Separators, cloze, deck by tag or folder', chevron: true, onClick: 'openSyntax' })])}
<div class="list-foot sec">Settings › Study holds the daily reminder (8:00) and these presets too.</div>`;
  const syntaxBody = `<div class="list-label">Separators</div>${S.list([rowCtl('Question and answer', `<input class="input" aria-label="Separator" style="width:90px;height:38px;text-align:center;font-family:'SF Mono',Menlo,monospace" value="{{ sxSep }}" onInput="{{ sxSepIn }}">`), S.listRow({ title: 'Both ways', value: ':::' }), S.listRow({ title: 'Multi-line', value: '? on its own line' })])}
<div class="list-label">Cloze</div>${S.list([S.listRow({ title: '==Highlighted text==', toggle: 'sx.eq', onToggle: 'sx.flipEq' }), S.listRow({ title: 'Curly braces around the gap', toggle: 'sx.br', onToggle: 'sx.flipBr' }), S.listRow({ title: '**Bold text**', toggle: 'sx.bold', onToggle: 'sx.flipBold' })])}
<div class="list-label">Deck from</div>${S.segmented([{ label: 'Tag #flashcards', onClick: 'setDbTag', on: 'dbTag' }, { label: 'Folder', onClick: 'setDbFolder', on: 'dbFolder' }])}
${S.list([S.listRow({ title: 'Read and write Obsidian review comments', sub: '<!--SR:…--> stays in your notes', toggle: 'sx.sr', onToggle: 'sx.flipSr' })], { style: 'margin-top:12px' })}
<div class="list-label">Preview · Lecture 9 — Alkenes</div><div class="list" style="padding:14px 16px;font:500 14px/22px 'SF Mono',Menlo,monospace"><div>Markovnikov adds H to::the carbon with more H</div><div>Peroxides give the ==anti-Markovnikov== product</div><div>Carbocation order::3° &gt; 2° &gt; 1°</div><div class="tint" style="font-family:Inter;font-weight:600;margin-top:8px">{{ sxFound }}</div></div>`;
  const backlogBody = `<div class="list" style="padding:18px"><div style="font:700 22px Inter;letter-spacing:-.4px">64 cards are overdue</div><div class="sec t-subhead" style="margin-top:4px">You were away for 5 days. Spreading them keeps each day short.</div>
<div style="display:flex;align-items:center;justify-content:space-between;margin-top:16px"><span style="font:500 15.5px Inter">Spread over</span>${stepper('blDays', 'blMinus', 'blPlus')}</div>
<div style="display:flex;align-items:flex-end;gap:6px;height:110px;margin-top:16px">${each('blBars', 'b', '<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:4px"><i style="{{ b.st }};width:100%;border-radius:6px;transition:height 300ms cubic-bezier(.2,.8,.2,1)"></i><span class="sec" style="font:500 11px Inter">{{ b.d }}</span></div>', 14)}</div>
<div class="sec t-footnote" style="margin-top:10px">{{ blLine }}</div></div><button class="btn btn-filled btn-wide btn-l" style="margin-top:18px" onClick="{{ spread }}">Spread backlog</button>`;
  const quizBody = `${SX.quizFrom()}
<div class="list-label">Question kinds</div><div style="display:flex;flex-wrap:wrap;gap:8px">${[['choice', 'Choice', 'fc'], ['tf', 'True or false', 'ft'], ['type', 'Type', 'fy'], ['match', 'Match', 'fm'], ['write', 'Write', 'fw']].map(([k, l, f]) => `<button class="chip {{ qk.${k} }}" onClick="{{ qk.${f} }}">${l}</button>`).join('')}</div>
${S.list([S.listRow({ title: 'Questions', value: '4' }), S.listRow({ title: 'Hard cards only', toggle: 'qHard', onToggle: 'flipHard' }), S.listRow({ title: 'Shuffle answers', toggle: 'qShuf', onToggle: 'flipShuf' }), S.listRow({ title: 'Counts as a review', toggle: 'qCount', onToggle: 'flipCount' })], { style: 'margin-top:14px' })}
<div class="list-label">Time limit</div>${S.segmented([{ label: 'None', onClick: 'setLim.none', on: 'qLim.none' }, { label: '5 min', onClick: 'setLim.five', on: 'qLim.five' }, { label: '10 min', onClick: 'setLim.ten', on: 'qLim.ten' }])}
<div class="list-label">Earlier quizzes</div><div class="list" style="padding:0 16px">${each('qhRows', 'h', `<button class="qh-row" onClick="{{ h.go }}" aria-label="Results {{ h.title }}"><span style="min-width:0"><b class="ellip">{{ h.title }}</b><small>{{ h.sub }}</small></span><span class="qh-score num">{{ h.score }}</span>${icon('chevRight', 16, { color: 'var(--label3)', sw: 2.2 })}</button>`, 3)}</div>
<button class="btn btn-filled btn-wide btn-l" style="margin-top:18px" onClick="{{ qStartGo }}">{{ qStartTxt }}</button>`;
  const timerBody = `${S.segmented([{ label: 'Focus', onClick: 'setTm.focus', on: 'tmMode.focus' }, { label: 'Short break', onClick: 'setTm.short', on: 'tmMode.short' }, { label: 'Long break', onClick: 'setTm.long', on: 'tmMode.long' }, { label: 'Stopwatch', onClick: 'setTm.watch', on: 'tmMode.watch' }])}
<div style="position:relative;width:240px;height:240px;margin:${ip ? 22 : 18}px auto 0"><svg width="240" height="240" viewBox="0 0 240 240" style="transform:rotate(-90deg)" aria-hidden="true"><circle cx="120" cy="120" r="110" fill="none" stroke="var(--fill3)" stroke-width="10"/><circle cx="120" cy="120" r="110" fill="none" stroke="var(--tint)" stroke-width="10" stroke-linecap="round" style="{{ tm.ring }};transition:stroke-dasharray 900ms linear"/></svg>
<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center"><span class="sec t-footnote">{{ tm.label }}</span><span class="num" style="font:600 54px/60px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1.5px">{{ tm.txt }}</span><span class="sec t-caption">{{ tm.block }}</span></div></div>
<div style="display:flex;gap:10px;justify-content:center;margin-top:16px"><button class="btn btn-gray" onClick="{{ tmStop }}">${icon('stopFill', 16)}Stop</button><button class="btn btn-filled" style="min-width:130px" onClick="{{ tmGo }}">${when('tm.idle', icon('playFill', 16) + 'Start', true)}${when('tm.run', icon('pauseFill', 16) + 'Pause')}</button><button class="btn btn-gray" onClick="{{ tmSkip }}">${icon('skipFwd', 16)}Skip</button></div>
${S.list([S.listRow({ title: 'Focus mode', sub: 'Do Not Disturb during focus, restored after', toggle: 'dnd', onToggle: 'flipDnd' }), rowCtl('Long break every', stepper('lbEvery', 'lbMinus', 'lbPlus'), 'focus blocks'), S.listRow({ title: 'Continue automatically', toggle: 'autoC', onToggle: 'flipAutoC' })], { style: 'margin-top:18px' })}
<div class="list-label">Today · 3 sessions · 1 h 15 min</div><div class="list" style="padding:14px 16px">${D.stats.subjects.map(([n, p, c]) => `<div style="display:flex;align-items:center;gap:10px;height:28px"><span style="width:140px;font:500 14px Inter" class="ellip">${n}</span><div style="flex:1;height:8px;border-radius:4px;background:var(--fill)"><i style="display:block;height:100%;width:${p}%;border-radius:4px;background:${c}"></i></div><span class="num sec" style="width:40px;text-align:right;font:500 13px 'Inter Tight',Inter,system-ui,sans-serif">${p} %</span></div>`).join('')}</div>`;
  const aiBody = `<div class="list" style="padding:14px 16px;display:flex;gap:12px;align-items:center">${icon('notebook', 22, { color: '#E8772E' })}<div class="grow"><div style="font:600 15.5px Inter">Lecture 14 — Thermodynamics</div><div class="sec t-footnote">12 pages · handwriting</div></div>${ai()}</div>
${when('aiReading', `<div class="list anim-fade" style="padding:22px 18px;margin-top:14px"><div style="display:flex;gap:10px;align-items:center"><span class="anim-spin" style="display:flex;color:var(--ai)">${icon('sync', 20)}</span><span style="font:600 15px Inter">Reading handwriting… 7 of 12 pages</span></div><div class="progress" style="--v:58%;margin-top:14px"><i style="background:var(--ai)"></i></div><div class="sec t-footnote" style="margin-top:10px">Runs on this device. Nothing leaves it.</div></div>`, true)}
${when('aiDrafts', `<div class="anim-rise"><div style="margin-top:14px">${S.segmented([{ label: 'Questions', onClick: 'setAiKind.q', on: 'aiKind.q' }, { label: 'Fill in the blank', onClick: 'setAiKind.cloze', on: 'aiKind.cloze' }, { label: 'Both', onClick: 'setAiKind.both', on: 'aiKind.both' }])}</div>
<div class="list-label">5 drafts · tick the ones to keep</div><div class="list">${each('draftRows', 'r', `<label class="row" for="{{ r.id }}"><input id="{{ r.id }}" type="checkbox" class="switch" style="display:none" checked="{{ r.on }}" onChange="{{ r.flip }}"><span style="width:26px;height:26px;display:flex;align-items:center;justify-content:center"><sc-if value="{{ r.on }}" hint-placeholder-val="{{ false }}"><span class="tint anim-pop" style="display:flex">${icon('checkCircleDone', 24)}</span></sc-if><sc-if value="{{ r.on }}" hint-placeholder-val="{{ true }}"></sc-if></span><span class="row-main"><span class="row-title" style="display:block">{{ r.q }}</span><span class="row-sub">{{ r.a }}</span></span></label>`, 5)}</div>
${S.list([S.listRow({ title: 'Deck', value: 'Thermodynamics', chevron: true })], { style: 'margin-top:12px' })}
<button class="btn btn-filled btn-wide btn-l" style="margin-top:16px" onClick="{{ keepAll }}">{{ keepLine }}</button></div>`)}`;
  const deckBody = `<div class="list" style="padding:14px 16px"><label class="sec t-footnote" for="dkName">Name</label><input id="dkName" class="input" style="width:100%;margin-top:8px" value="{{ deckNameIn }}" onInput="{{ typeDeck }}"></div>
<div class="list-label">Cards come from</div>${S.segmented([{ label: 'Notes with a tag', onClick: 'setDbTag', on: 'dbTag' }, { label: 'A folder', onClick: 'setDbFolder', on: 'dbFolder' }])}
${S.list([S.listRow({ title: 'Tag', value: '#reactions', chevron: true }), S.listRow({ title: 'Preset', value: 'Default', chevron: true, onClick: 'openPresets' })], { style: 'margin-top:12px' })}
<button class="btn btn-filled btn-wide btn-l" style="margin-top:18px" onClick="{{ createDeck }}">Create deck</button>`;
  return [
    when('ov.newCard', sh({ title: '{{ cardTitle }}', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'saveCard' }, body: cardBody, width: 600, height: 760 })),
    when('ov.cardType', sh({ title: 'Card type', leading: { label: 'Back', onClick: 'openNewCard' }, body: S.list(typeRows), detent: 'medium', width: 520 })),
    when('ov.newDeck', sh({ title: 'New deck', leading: { label: 'Cancel', onClick: 'close' }, body: deckBody, detent: 'medium', width: 520 })),
    when('ov.presets', sh({ title: 'Deck options', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: presetBody, width: 600, height: 780 })),
    when('ov.reset', S.alert({ title: 'Reset parameters?', message: '{{ resetMsg }}', actions: [{ label: 'Cancel', onClick: 'closeToPresets' }, { label: 'Reset', kind: 'danger', onClick: 'doReset' }] })),
    when('ov.syntax', sh({ title: 'Card syntax', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: syntaxBody, width: 600, height: 760 })),
    when('ov.backlog', sh({ title: 'Spread backlog', leading: { label: 'Cancel', onClick: 'close' }, body: backlogBody, detent: 'large', width: 540 })),
    when('ov.quizSetup', sh({ title: 'Quiz', leading: { label: 'Cancel', onClick: 'close' }, body: quizBody, width: 600, height: 780 })),
    when('quizHistOn', SX.histSheet(d)),
    when('ov.timer', sh({ title: 'Study timer', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: timerBody, width: 560, height: 780 })),
    when('ov.aiCards', sh({ title: 'Make cards from a note', leading: { label: 'Cancel', onClick: 'close' }, body: aiBody, width: 580, height: 720 })),
  ].join('\n');
}

// ---------- menus ----------
function menus(d) {
  const ip = d === 'ipad';
  const more = S.menu({ style: ip ? 'right:24px;top:88px;z-index:90' : 'right:16px;top:108px;z-index:90', items: [
    { label: 'Statistics', icon: 'stats', onClick: 'goStats' }, { label: 'Deck options', icon: 'sliders', onClick: 'openPresets' }, { label: 'Card syntax', icon: 'code', onClick: 'openSyntax' },
    { sep: true }, { label: 'Spread backlog…', icon: 'calendar', onClick: 'openBacklog' }, { label: 'Practice more', icon: 'repeat', onClick: 'practice' }, { label: 'Study timer', icon: 'timer', onClick: 'openTimer' },
    { sep: true }, { label: 'New deck', icon: 'deck', onClick: 'openNewDeck' }] });
  const rvMore = S.menu({ style: ip ? 'right:24px;top:88px;z-index:90' : 'right:16px;top:108px;z-index:90', items: [
    { label: 'Deck options', icon: 'sliders', onClick: 'openPresets' }, { sep: true },
    { label: 'Edit card', icon: 'edit', onClick: 'openEdit' }, { label: 'Bury until tomorrow', icon: 'clock', onClick: 'bury' }, { label: 'Suspend', icon: 'pause', onClick: 'suspend' },
    { sep: true }, { label: 'Open source', icon: 'note', href: S.href(d, 'Notebook') }, { label: 'Update from source', icon: 'sync', onClick: 'updSrc' },
    { sep: true }, { label: 'Show scratch area', icon: 'pencil', check: 'scratch', onClick: 'flipScratch' }, { label: 'Show next interval on buttons', check: 'ivOn', onClick: 'flipIv' }, { label: 'Focus', icon: 'focus', check: 'focus', onClick: 'flipFocus' }] });
  const deckMore = S.menu({ style: ip ? 'right:24px;top:88px;z-index:90' : 'right:16px;top:108px;z-index:90', items: [
    { label: 'Deck options', icon: 'sliders', onClick: 'openPresets' }, { label: 'Card syntax', icon: 'code', onClick: 'openSyntax' }, { label: 'Quiz this deck', icon: 'quiz', onClick: 'openQuiz' }, { label: 'Statistics', icon: 'stats', onClick: 'goStats' }] });
  const rowMenu = S.menu({ style: '{{ rowMenuStyle }};z-index:90', origin: ip ? 'bottom right' : 'bottom right', items: [
    { head: '{{ optDeck.name }}' }, { label: 'Study now', icon: 'playFill', onClick: 'rowStudy' }, { label: 'Deck options', icon: 'sliders', onClick: 'openPresets' },
    { sep: true }, { label: 'Quiz this deck', icon: 'quiz', onClick: 'openQuiz' }, { label: 'Statistics', icon: 'stats', onClick: 'goStats' }, { label: 'Open deck', icon: 'deck', onClick: 'rowOpen' }] });
  return [when('ov.rowMenu', catcher('close', 55) + rowMenu), when('ov.more', catcher('close', 55) + more), when('ov.rvMore', catcher('close', 55) + rvMore), when('ov.deckMore', catcher('close', 55) + deckMore)].join('');
}

// ---------- screens ----------
const toolTiles = (cols) => [
  ['openAi', 'sparkle', 'var(--ai)', 'Make cards from a note', 'Drafts you go through first', true],
  ['goHand', 'lasso', '#E8772E', 'From handwriting', 'Lasso a question and its answer'],
  ['openQuiz', 'quiz', '#2F6FDB', 'Quiz', 'Choice, true or false, typed, match'],
  ['openTimer', 'timer', '#7E9C7A', 'Study timer', 'Focus 25 min, then a break'],
].map(([h, ic, bg, t, s, isAi]) => `<button class="rd-tool" onClick="{{ ${h} }}" style="${cols}"><span class="ti" style="background:${bg}">${icon(ic, 18, { color: '#fff', sw: 1.9 })}</span><b>${t}${isAi ? ai() : ''}</b><span>${s}</span></button>`).join('');

// Each deck row opens the deck; its trailing button opens the deck row menu (Deck options first).
const deckRow = (k, bg, title, sub, val, open) => `<div class="rd-dkrow">${S.listRow({ icon: 'deck', iconBg: bg, title, sub, value: val, onClick: open })}<button class="gbtn" onClick="{{ rowMenu.${k} }}" aria-label="Options for ${title}">${icon('more', 20, { sw: 2.6 })}</button></div>`;
const deckRows = () => S.list([
  deckRow('org', '#E8772E', 'Organic chemistry', '5 new, 4 learning, 14 due · 128 cards', '91 %', 'openOrg'),
  deckRow('thermo', '#2F6FDB', 'Thermodynamics', 'Nothing due · next tomorrow · 64 cards', '88 %', 'openThermo'),
  deckRow('german', '#7E9C7A', 'German B1 verbs', 'Nothing due · next Thu · 210 cards', '93 %', 'openGerman'),
]);
const forecast7 = [['Tue', 23], ['Wed', 31], ['Thu', 18], ['Fri', 26], ['Sat', 12], ['Sun', 9], ['Mon', 20]];
const fc7 = (h) => `<div style="display:flex;align-items:flex-end;gap:8px;height:${h}px">${forecast7.map(([dd, n], i) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:4px;height:100%;justify-content:flex-end"><span class="num sec" style="font:600 11px 'Inter Tight',Inter,system-ui,sans-serif">${n}</span><i style="display:block;width:100%;height:${Math.round(n / 31 * (h - 36))}px;border-radius:6px;background:${i === 0 ? 'var(--tint)' : 'var(--fill3)'}"></i><span class="sec" data-ctx="wd1" style="font:500 11px Inter">${dd}</span></div>`).join('')}</div>`;

function hero(d) {
  const ip = d === 'ipad';
  return `<div class="card card-shadow rd-hero" style="position:relative;border-radius:28px;padding:${ip ? '22px 26px' : '20px'};${ip ? 'height:170px' : ''}">
${when('notDone', `<div style="${ip ? 'max-width:470px' : ''}"><div class="t-over sec">Today · Organic chemistry</div><div style="font:700 ${ip ? 26 : 24}px/${ip ? 32 : 29}px Inter;letter-spacing:-.6px;margin-top:8px;text-wrap:pretty">23 cards are waiting, about 9 minutes.</div><div class="sec t-footnote" style="margin-top:4px">5 new · 4 learning · 14 to review</div>
<div style="display:flex;gap:10px;margin-top:${ip ? 16 : 16}px"><button class="btn btn-filled ${ip ? 'btn-l' : 'btn-l'}" style="${ip ? '' : 'flex:1'}" onClick="{{ start }}">${icon('playFill', 16)}Start studying</button><button class="btn btn-gray btn-l" onClick="{{ practice }}">Practice</button></div></div>`, true)}
${when('allDone', `<div class="anim-rise" style="display:flex;gap:16px;align-items:center;${ip ? 'max-width:500px' : ''}">${S.emptyArt('check', ip ? 84 : 64)}<div><div style="font:700 ${ip ? 26 : 22}px/${ip ? 32 : 28}px Inter;letter-spacing:-.6px">All done for today</div><div class="sec t-subhead" style="margin-top:4px">The next card comes back tomorrow at 8:00.</div><button class="btn btn-tinted" style="margin-top:12px" onClick="{{ practice }}">${icon('repeat', 16)}Practice more</button></div></div>`)}
${ip ? `<div style="position:absolute;right:26px;top:22px;display:flex;gap:26px;align-items:center">
<div style="position:relative;width:96px;height:96px;display:flex;align-items:center;justify-content:center">${ring(42, 8)}<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center"><b class="num" style="font:700 24px 'Inter Tight',Inter,system-ui,sans-serif">{{ goalNow }}</b><span class="sec" style="font:500 11px Inter">of 40</span></div></div>
<div><div style="display:flex;align-items:center;gap:6px;color:#E8772E">${icon('streak', 22)}<b class="num" style="font:700 26px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label)">{{ streak }}</b><span style="font:600 15px Inter;color:var(--label)">days</span></div><div class="sec t-footnote" style="margin-top:2px">Streak · best 31</div><div class="sec t-footnote" style="margin-top:10px">Daily goal</div><div style="font:600 14px Inter">{{ goalNow }} of 40 cards</div></div></div>` : ''}
</div>`;
}

function ipadBody() {
  const CX = 304, CW = 852;
  const home = `<main style="position:absolute;left:${CX}px;top:0;width:${CW}px;height:820px" class="anim-fade">
<div style="position:absolute;left:0;top:86px"><h1 class="t-large">Study</h1><div class="sec t-subhead" style="margin-top:2px">3 decks · 402 cards · retention 91 %</div></div>
<div style="position:absolute;left:0;right:0;top:162px">${hero('ipad')}</div>
<div style="position:absolute;left:0;right:0;top:348px;display:flex;gap:12px">${toolTiles('flex:1;height:96px')}</div>
<div style="position:absolute;left:0;top:460px;width:520px;height:158px" class="rd-panel"><div style="display:flex;gap:24px"><div style="width:190px"><h3>Last 3 months</h3><div class="sec t-footnote" style="margin-top:4px">Streak of {{ streak }} days</div><div class="sec t-footnote">Best 31 · study days 74 of 90</div>
<button class="btn btn-plain btn-s" style="margin:14px 0 0 -8px" onClick="{{ goStats }}">Statistics ${icon('chevRight', 14, { sw: 2.2 })}</button></div>${heat(14, 4)}</div></div>
<div style="position:absolute;left:536px;top:460px;width:316px;height:158px" class="rd-panel"><h3>Next 7 days</h3>${fc7(106)}</div>
<div style="position:absolute;left:0;right:0;top:632px">${L.sectHead('Decks', '<button class="btn btn-plain btn-s" onClick="{{ openNewDeck }}">New deck</button>')}<div style="margin-top:8px">${deckRows()}</div></div>
</main>`;
  const deck = `<main style="position:absolute;left:${CX}px;top:0;width:${CW}px;height:820px" class="anim-page">
<div style="position:absolute;left:0;top:28px">${S.glassBtn({ icon: 'back', label: 'Study', onClick: 'back', size: 52 })}</div>
<div style="position:absolute;left:0;top:96px;right:0"><h1 class="t-large">{{ deckName }}</h1><div class="sec t-subhead" style="margin-top:2px">{{ dkSub }}</div></div>
${when('deckFull', `<div style="position:absolute;left:0;right:0;top:178px;display:flex;gap:8px;align-items:center">${[['all', 'All'], ['New', 'New'], ['Learning', 'Learning'], ['Young', 'Young'], ['Mature', 'Mature'], ['Suspended', 'Suspended']].map(([k, l]) => `<button class="chip {{ dfil.${k} }}" onClick="{{ setDfil.${k} }}">${l}</button>`).join('')}<span class="grow"></span><span class="sec t-footnote num">{{ listCount }}</span></div>
<div class="list" style="position:absolute;left:0;right:0;top:228px;bottom:24px;overflow:auto">${each('cardList', 'c', `<button class="row" onClick="{{ c.open }}" style="min-height:62px"><span class="num sec" style="width:26px;font:600 13px 'Inter Tight',Inter,system-ui,sans-serif">{{ c.n }}</span><span class="row-main"><span class="row-title ellip" style="display:block">{{ c.front }}</span><span class="row-sub ellip" style="display:block">{{ c.back }}</span></span><span class="{{ c.chip }}">{{ c.state }}</span><span class="sec num" style="width:84px;text-align:right;font:500 13px Inter">{{ c.due }}</span></button>`, 8)}</div>`, true)}
${when('deckEmpty', `<div style="position:absolute;left:0;right:0;top:190px">${S.emptyState({ art: S.emptyArt('cards', 120), title: 'No flashcards yet', body: 'Write cards in any note tagged #reactions, as Question::Answer, or lasso handwriting and choose Make flashcard.', actions: [{ label: 'New flashcard', icon: 'plus', kind: 'filled', onClick: 'openNewCard' }, { label: 'From handwriting', icon: 'lasso', onClick: 'goHand' }] })}</div>`)}
</main>
${S.ipadToolbar([`<div class="glass" style="height:52px;display:flex;align-items:center;padding:0 4px"><button class="gbtn rd-lbtn" onClick="{{ openPresets }}">${icon('sliders', 20)}<span>Deck options</span></button><span class="gsep"></span><button class="gbtn" onClick="{{ openDeckMore }}" aria-label="More">${icon('more', 22, { sw: 2.6 })}</button></div>`, `<button class="btn btn-filled" style="height:52px;padding:0 22px" onClick="{{ start }}">${icon('playFill', 16)}Study now</button>`, S.glassBtn({ icon: 'plus', label: 'New flashcard', tint: true, size: 52, onClick: 'openNewCard' })], { right: 24 })}`;
  // review
  const review = `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2)"></div>
<div style="position:absolute;left:24px;top:28px;z-index:20">${S.glassBtn({ icon: 'close', label: 'End session', onClick: 'endSession', size: 52 })}</div>
<div class="glass" style="position:absolute;left:50%;transform:translateX(-50%);top:28px;height:52px;width:300px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:5px;z-index:20"><span class="num" style="font:600 15px Inter">{{ head }}</span><div class="progress tint" style="{{ progStyle }};width:200px"><i></i></div></div>
<div style="position:absolute;right:24px;top:28px;z-index:20">${S.glassGroup([{ icon: 'undo', label: 'Undo last rating', onClick: 'undo' }, { icon: 'focus', label: 'Focus', onClick: 'flipFocus' }, { icon: 'more', label: 'More', onClick: 'openRvMore' }])}</div>
<div class="sec t-footnote" style="position:absolute;left:0;right:0;top:86px;text-align:center">{{ minLeft }}</div>
${when('focus', `<div style="position:absolute;left:0;right:0;top:108px;display:flex;justify-content:center;z-index:21"><div class="glass anim-pop" style="height:40px;padding:0 6px 0 16px;display:flex;align-items:center;gap:10px;font:500 13.5px Inter">${icon('focus', 16)}<span>Focus · Other tabs and notifications wait until you leave focus.</span><button class="btn btn-plain btn-s" onClick="{{ flipFocus }}">Leave</button></div></div>`)}
${when('flashOn', '<div style="position:absolute;left:0;right:0;top:116px;display:flex;justify-content:center;z-index:40;pointer-events:none"><div class="rd-flash anim-pop">{{ flash }}</div></div>')}
${when('cardIn', `<div class="{{ cardCls }}" style="position:absolute;left:270px;top:160px;width:640px;height:500px;{{ awayStyle }}"><div style="position:absolute;inset:0">${faces('ipad')}</div></div>`, true)}
${when('rv.hidden', `<div class="anim-fade" style="position:absolute;left:270px;top:680px;width:640px"><button class="btn btn-filled btn-wide" style="height:66px;border-radius:24px;font-size:17px" onClick="{{ showAns }}">Show answer</button></div>`, true)}
${when('rv.shown', rateRow('position:absolute;left:270px;top:680px;width:640px'))}
${when('scratch', `<div class="anim-rise" style="position:absolute;left:930px;top:160px;width:226px;height:500px"><div class="page paper-dotted" style="position:relative;width:226px;height:500px;border-radius:26px;overflow:hidden;--gap:22px;box-shadow:var(--sh-tile)"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('scr')}>${K.INK_SVG(226, 500, 'scr')}</div><div class="sec t-caption" style="position:absolute;left:14px;top:12px;pointer-events:none">Scratch area, not saved</div><button class="gbtn" style="position:absolute;right:6px;bottom:6px" onClick="{{ sbar.clear }}" aria-label="Clear scratch area">${icon('trash', 18)}</button></div></div>`)}`;
  const done = `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2)"></div>
<div class="card card-shadow anim-rise rd-hero" style="position:absolute;left:310px;top:84px;width:560px;border-radius:34px;padding:30px 34px">
<div style="display:flex;gap:18px;align-items:center">${S.emptyArt('check', 76)}<div><div style="font:700 30px/36px Inter;letter-spacing:-.8px">Session done</div><div class="sec t-subhead" style="margin-top:2px">{{ tally.line }}</div></div></div>
<div style="display:flex;gap:14px;align-items:flex-end;height:170px;margin-top:22px;padding:0 6px">${each('tallyBars', 'b', `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:6px"><b class="num anim-count" style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif">{{ b.n }}</b><i class="anim-rise" style="{{ b.st }};width:100%;border-radius:10px"></i><span style="{{ b.c }};font:600 13px Inter">{{ b.l }}</span></div>`, 4)}</div>
${S.list([S.listRow({ title: 'Streak', value: '<span class="anim-count" style="display:inline-block">{{ streak }} days</span>', lead: `<span style="color:#E8772E;display:flex">${icon('streak', 22)}</span>` }), S.listRow({ title: 'Retention today', value: '91 %', lead: `<span class="tint" style="display:flex">${icon('target', 22)}</span>` }), S.listRow({ title: 'Next', value: '31 cards tomorrow', lead: `<span class="sec" style="display:flex">${icon('calendar', 22)}</span>` }), S.listRow({ title: 'Coming back soon', value: '{{ tally.back }}', lead: `<span style="color:var(--again);display:flex">${icon('repeat', 22)}</span>` })], { style: 'margin-top:22px;background:var(--bg2)' })}
<div style="display:flex;gap:10px;margin-top:22px"><button class="btn btn-gray btn-l" style="flex:1" onClick="{{ practice }}">Practice more</button><button class="btn btn-filled btn-l" style="flex:1" onClick="{{ goHome }}">Back to Study</button></div></div>`;
  const stats = statsView('ipad');
  const quiz = quizView('ipad');
  const hand = handView('ipad');
  const sidebar = when('side', `${S.sidebarEcho()}${S.ipadSidebar({ active: 'study' })}`, true);
  const homeTb = when('is.home', S.ipadToolbar([[{ icon: 'quiz', label: 'Quiz', onClick: 'openQuiz' }, { icon: 'timer', label: 'Study timer', onClick: 'openTimer' }, { icon: 'stats', label: 'Statistics', onClick: 'goStats' }, { icon: 'more', label: 'More', onClick: 'openMore' }], S.glassBtn({ icon: 'plus', label: 'New flashcard', tint: true, size: 52, onClick: 'openNewCard' })], { right: 24 }), true);
  return `${S.statusBar('ipad')}${sidebar}
${when('is.home', home, true)}${homeTb}${when('is.deck', deck)}${when('is.stats', stats)}
${when('is.review', review)}${when('is.done', done)}${when('is.quiz', quiz)}${when('is.quizDone', quizDoneView('ipad'))}${when('is.hand', hand)}
${menus('ipad')}${sheets('ipad')}${L.toastSlot(40)}`;
}

function statsView(d) {
  const ip = d === 'ipad';
  const W = ip ? 852 : 370;
  const tiles = [['{{ streak }} days', 'Streak · best 31'], ['{{ rng.reviews }}', 'Reviews · {{ rng.perDay }}'], ['91 %', 'Retention · target 90 %'], ['14 min', 'Time a day'], ['{{ rng.days }}', 'Study days']];
  const tileMk = tiles.map(([b, s]) => `<div class="rd-stat" style="${ip ? 'flex:1' : 'width:calc(50% - 5px)'}"><b class="num">${b}</b><span>${s}</span></div>`).join('');
  const reviews = `<div class="rd-panel" style="${ip ? 'width:520px' : ''}"><div style="display:flex;justify-content:space-between"><h3>Reviews a day</h3><span class="sec t-footnote">{{ rng.label }}</span></div><div class="rd-bar" style="height:130px;margin-top:14px">${each('revBars', 'b', '<div><i style="{{ b.a }};transition:height 400ms cubic-bezier(.2,.8,.2,1)"></i><i style="{{ b.b }};transition:height 400ms cubic-bezier(.2,.8,.2,1)"></i></div>', 30)}</div><div style="display:flex;gap:14px;margin-top:10px" class="sec t-caption"><span style="display:flex;align-items:center;gap:6px"><i style="width:10px;height:10px;border-radius:3px;background:var(--good)"></i>Right</span><span style="display:flex;align-items:center;gap:6px"><i style="width:10px;height:10px;border-radius:3px;background:var(--again)"></i>Again</span></div></div>`;
  const total = D.stats.stateCounts.reduce((a, b) => a + b[1], 0);
  const statesP = `<div class="rd-panel" style="${ip ? 'flex:1' : ''}"><h3>Cards by state</h3><div style="display:flex;height:14px;border-radius:7px;overflow:hidden;margin-top:16px;gap:2px">${D.stats.stateCounts.map(([, n, c]) => `<i style="flex:${n};background:${c}"></i>`).join('')}</div>
<div style="margin-top:12px">${D.stats.stateCounts.map(([l, n, c]) => `<div style="display:flex;align-items:center;gap:8px;height:26px;font:500 14px Inter"><i style="width:10px;height:10px;border-radius:3px;background:${c}"></i><span class="grow">${l}</span><span class="num sec">${n}</span></div>`).join('')}<div style="display:flex;height:26px;align-items:center;font:600 14px Inter;border-top:.5px solid var(--sep);margin-top:4px"><span class="grow">Organic chemistry</span><span class="num">${total}</span></div></div></div>`;
  const forecast = `<div class="rd-panel" style="${ip ? 'width:520px' : ''}"><div style="display:flex;justify-content:space-between"><h3>Next 30 days · cards due</h3><span class="sec t-footnote">23 today</span></div><div class="rd-bar" style="height:100px;margin-top:14px">${each('fcBars', 'b', '<div><i style="{{ b.st }};background:var(--fill3)"></i></div>', 30)}</div></div>`;
  const hist = (title, data, sub) => `<div class="rd-panel" style="${ip ? 'flex:1' : ''}"><h3>${title}</h3><div class="sec t-caption" style="margin:2px 0 12px">${sub}</div><div class="rd-hist">${data.map(([l, n]) => `<div><i style="height:${Math.round(n / Math.max(...data.map((x) => x[1])) * 70)}px"></i>${l}</div>`).join('')}</div></div>`;
  const subj = `<div class="rd-panel" style="${ip ? 'flex:1' : ''}"><h3>Study time per subject</h3><div style="margin-top:12px">${D.stats.subjects.map(([n, p, c]) => `<div style="display:flex;align-items:center;gap:10px;height:30px"><span class="ellip" style="width:${ip ? 150 : 130}px;font:500 14px Inter">${n}</span><div style="flex:1;height:8px;border-radius:4px;background:var(--fill)"><i style="display:block;height:100%;width:${p}%;border-radius:4px;background:${c}"></i></div><span class="num sec" style="width:40px;text-align:right;font:500 13px 'Inter Tight',Inter,system-ui,sans-serif">${p} %</span></div>`).join('')}</div></div>`;
  const heatP = `<div class="rd-panel" style="${ip ? 'width:320px' : ''}"><h3>Heatmap</h3><div style="margin-top:12px">${heat(ip ? 16 : 18, 4)}</div></div>`;
  const rangeSeg = S.segmented([{ label: '30 days', onClick: 'setRg.m1', on: 'rg.m1' }, { label: '3 months', onClick: 'setRg.m3', on: 'rg.m3' }, { label: 'Year', onClick: 'setRg.y', on: 'rg.y' }], { small: true, style: ip ? 'width:300px' : '' });
  if (ip) return `<main class="anim-page" style="position:absolute;left:304px;top:0;width:852px;height:820px;overflow:auto">
<div style="position:absolute;left:0;top:28px">${S.glassBtn({ icon: 'back', label: 'Study', onClick: 'back', size: 52 })}</div>
<div style="position:absolute;left:0;top:96px"><h1 class="t-large">Statistics</h1><div class="sec t-subhead" style="margin-top:2px">All decks · FSRS-6</div></div>
<div style="position:absolute;right:0;top:110px">${rangeSeg}</div>
<div style="position:absolute;left:0;right:0;top:170px;padding-bottom:30px;display:flex;flex-direction:column;gap:14px">
<div style="display:flex;gap:10px">${tileMk}</div>
<div style="display:flex;gap:14px">${reviews}${statesP}</div>
<div style="display:flex;gap:14px">${forecast}${subj}</div>
<div style="display:flex;gap:14px">${hist('Stability', D.stats.stability, 'How long cards stay remembered')}${hist('Difficulty', D.stats.difficulty, '1 easy · 10 hard')}${heatP}</div>
<div style="display:flex;gap:14px">${SX.quizPanel('ipad')}</div></div></main>`;
  return `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div>
${S.iphoneNavBar({ title: 'Statistics', leading: [{ icon: 'back', label: 'Study', onClick: 'back' }] })}
<div class="anim-page" style="position:absolute;left:0;right:0;top:108px;bottom:0;overflow:auto;padding:0 16px 120px;display:flex;flex-direction:column;gap:12px">
${rangeSeg}<div style="display:flex;flex-wrap:wrap;gap:10px">${tileMk}</div>${reviews}${statesP}${forecast}${hist('Stability', D.stats.stability, 'How long cards stay remembered')}${hist('Difficulty', D.stats.difficulty, '1 easy · 10 hard')}${subj}${heatP}${SX.quizPanel('iphone')}</div>`;
}

function quizView(d) {
  const ip = d === 'ipad';
  const W = ip ? 680 : 370, X = ip ? 250 : 16;
  const head = ip ? `<div style="position:absolute;left:24px;top:28px;z-index:20">${S.glassBtn({ icon: 'close', label: 'End quiz', onClick: 'goHome', size: 52 })}</div>
<div class="glass" style="position:absolute;left:50%;transform:translateX(-50%);top:28px;height:52px;width:340px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:5px;z-index:20"><span style="font:600 14px Inter">Quiz · {{ qz.from }} · {{ qz.n }} of {{ qz.total }}</span><div class="progress tint" style="{{ qz.progStyle }};width:220px"><i></i></div></div>
<div class="glass" style="position:absolute;right:24px;top:28px;height:52px;padding:0 18px;display:flex;align-items:center;gap:8px;font:600 14px Inter">${icon('timer', 18)}<span class="num">4:32 left</span></div>`
    : `${S.iphoneNavBar({ title: 'Quiz · {{ qz.n }} of {{ qz.total }}', sub: '{{ qz.from }}', leading: [{ icon: 'close', label: 'End quiz', onClick: 'goHome' }], trailing: `<div class="glass" style="height:44px;padding:0 14px;display:flex;align-items:center;gap:6px;font:600 13px Inter">${icon('timer', 16)}<span class="num">4:32</span></div>` })}<div style="position:absolute;left:20px;right:20px;top:110px"><div class="progress tint" style="{{ qz.progStyle }}"><i></i></div></div>`;
  const body = `<div style="display:flex;align-items:center;gap:8px"><span class="chip chip-s tinted">{{ qz.label }}</span>${when('qz.ai', ai('AI draft'))}</div>
<h2 style="font:700 ${ip ? 26 : 23}px/${ip ? 32 : 29}px Inter;letter-spacing:-.6px;margin-top:14px;text-wrap:pretty">{{ qz.q }}</h2>
<div style="margin-top:22px;display:flex;flex-direction:column;gap:10px">
${when('qz.choice', each('qOpts', 'o', '<button class="{{ o.cls }}" onClick="{{ o.pick }}">{{ o.t }}</button>', 4), true)}
${when('qz.tf', `<div style="display:flex;gap:10px">${each('qTf', 'o', '<button class="{{ o.cls }}" style="justify-content:center" onClick="{{ o.pick }}">{{ o.t }}</button>', 2)}</div>`)}
${when('qz.type', `<div style="display:flex;gap:10px"><input class="input" aria-label="Your answer" style="flex:1;height:56px;font-size:18px" placeholder="Type the answer" value="{{ qz.typed }}" onInput="{{ qTyped }}"><button class="btn btn-tinted" style="height:56px" onClick="{{ qCheck }}">Check</button></div>${when('qz.res', '<div class="anim-fade sec t-subhead">Answer: <b style="color:var(--label)">{{ qz.show }}</b></div>')}`)}
${when('qz.match', `<div style="display:flex;gap:12px"><div style="flex:1;display:flex;flex-direction:column;gap:8px">${each('qL', 'm', '<button class="{{ m.cls }}" onClick="{{ m.tap }}">{{ m.t }}</button>', 4)}</div><div style="flex:1;display:flex;flex-direction:column;gap:8px">${each('qR', 'm', '<button class="{{ m.cls }}" onClick="{{ m.tap }}">{{ m.t }}</button>', 4)}</div></div><div class="sec t-footnote">Tap an item on the left, then its match.</div>`)}
</div>
${when('qz.res', `<div class="anim-rise" style="display:flex;align-items:center;justify-content:space-between;margin-top:22px"><span style="{{ qz.resStyle }};font:700 18px Inter">{{ qz.resLine }}</span><span style="display:flex;gap:8px">${when('qz.ai', '<button class="btn btn-gray" onClick="{{ saveDraft }}">Save draft</button>')}<button class="btn btn-filled" onClick="{{ qNext }}">${when('qz.notLast', 'Next', true)}${when('qz.last', 'See results')}</button></span></div>`)}`;
  return `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2)"></div>${head}
<sc-for list="{{ qKey }}" as="k" hint-placeholder-count="1"><div class="card card-shadow anim-card-up" style="position:absolute;left:${X}px;top:${ip ? 128 : 140}px;width:${W}px;border-radius:32px;padding:${ip ? '30px 34px' : '22px 20px'}">${body}</div></sc-for>`;
}
function quizDoneView(d) {
  const ip = d === 'ipad';
  return `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2)"></div>
<div class="card card-shadow anim-rise" style="position:absolute;left:${ip ? 330 : 16}px;top:${ip ? 90 : 80}px;width:${ip ? 520 : 370}px;border-radius:32px;padding:${ip ? '30px 32px' : '24px 20px'}">
<div class="t-over sec">Quiz · {{ qz.from }}</div><div class="num anim-count" style="font:700 40px/46px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1px;margin-top:8px">{{ qz.score }}</div><div class="sec t-subhead">Counts as a review for the cards it used.</div>
<div class="list" style="margin-top:18px;background:var(--bg2)">${each('qRows', 'r', '<div class="row"><span class="row-main"><span class="row-title" style="display:block;white-space:normal">{{ r.q }}</span><span class="row-sub">{{ r.k }}</span></span><span class="{{ r.cls }}" style="font:600 14px Inter;text-transform:capitalize">{{ r.r }}</span></div>', 4)}</div>
<div style="display:flex;flex-direction:column;gap:10px;margin-top:20px"><button class="btn btn-filled btn-l" onClick="{{ qRetry }}">${icon('repeat', 16)}Practice mistakes</button><div style="display:flex;gap:10px"><button class="btn btn-gray" style="flex:1" onClick="{{ exportHtml }}">${icon('export', 16)}Export as HTML</button><button class="btn btn-gray" style="flex:1" onClick="{{ goHome }}">Done</button></div></div></div>`;
}

function handView(d) {
  const ip = d === 'ipad';
  const PW = ip ? 700 : 370, PH = ip ? 560 : 330, PX = ip ? 24 : 16, PY = ip ? 100 : 160;
  const k = ip ? 1 : 0.56;
  const ln = (x, y, fs, t, o) => K.line(x * k, y * k, fs * k, t, o);
  const q = ln(48, 126, 30, 'Why can no engine beat Carnot?', { rot: -0.8 }) + ln(48, 170, 26, '(exam, Q4)', { color: 'm', rot: -0.6 });
  const a = ln(48, 278, 28, 'It would let heat flow from cold', { rot: -0.4 }) + ln(48, 316, 28, 'to hot with no work: breaks the', { rot: -0.3 }) + ln(48, 354, 28, 'second law. η ≤ 1 − Tc / Th', { rot: -0.5 });
  const extra = ln(48, 462, 26, 'see Lecture 14, p. 3', { color: 'm', rot: -0.6 });
  const page = `<div class="page paper-lined card-shadow" style="position:absolute;left:${PX}px;top:${PY}px;width:${PW}px;height:${PH}px;border-radius:${ip ? 24 : 18}px;overflow:hidden;--gap:${38 * k}px;--top:${102 * k}px">
${when('hTab.qa', `${q}${a}${extra}
<button class="rd-lasso {{ lqCls }}" onClick="{{ lassoQ }}" aria-label="Lasso the question" style="left:${30 * k}px;top:${84 * k}px;width:${470 * k}px;height:${104 * k}px"></button>
<button class="rd-lasso {{ laCls }}" onClick="{{ lassoA }}" aria-label="Lasso the answer" style="left:${30 * k}px;top:${238 * k}px;width:${500 * k}px;height:${132 * k}px"></button>`, true)}
${when('hTab.cov', `<div style="position:absolute;inset:0;touch-action:none" onPointerDown="{{ ocDown }}" onPointerMove="{{ ocMove }}" onPointerUp="{{ ocUp }}"><div style="position:absolute;left:${60 * k}px;top:${60 * k}px;transform:scale(${ip ? 1.6 : 0.95});transform-origin:0 0;pointer-events:none">${K.chemBenzene()}</div>${ln(60, 400, 26, 'ortho · meta · para', { color: 'm' })}${each('covers', 'c', '<div class="rd-occ anim-pop" style="{{ c.st }}">{{ c.n }}</div>', 0)}${when('ocLiveOn', '<div class="rd-occ live" style="{{ ocLiveStyle }}"></div>')}</div>`)}
</div>`;
  const step = (n, t, on) => `<div style="display:flex;gap:10px;align-items:center;height:30px;font:600 14.5px Inter"><span style="width:24px;height:24px;border-radius:12px;display:flex;align-items:center;justify-content:center;font:700 12px Inter;{{ ${on} }}">${n}</span>${t}</div>`;
  const panel = `<div style="display:flex;flex-direction:column;gap:12px">
${when('hTab.qa', `<div class="rd-panel">${step(1, 'Lasso the question on the page', 'stp1')}${step(2, 'Now lasso its answer', 'stp2')}${step(3, 'Check the card and add it', 'stp3')}</div>
${when('ha', `<div class="rd-panel anim-rise"><div class="t-over sec">Front</div><div class="hand" style="font-size:22px;line-height:26px;margin-top:4px">Why can no engine beat Carnot?</div><div class="rd-div" style="margin:10px 0">BACK</div><div class="hand" style="font-size:20px;line-height:24px">It would let heat flow from cold to hot with no work: breaks the second law.</div><div class="sec t-caption" style="margin-top:8px">Read as text for search; the card keeps your handwriting.</div></div>`)}
${S.list([rowCtl('Direction', S.segmented([{ label: 'Q → A', onClick: 'setDirQa', on: 'dirQa' }, { label: 'Both ways', onClick: 'setDirBoth', on: 'dirBoth' }], { small: true, style: 'width:190px' })), S.listRow({ title: 'Include the page background', toggle: 'bgOn', onToggle: 'flipBg' }), S.listRow({ title: 'Quick mode', sub: 'Question, answer, next: no checks', toggle: 'quick', onToggle: 'flipQuick' }), S.listRow({ title: 'Deck', value: 'Thermodynamics', chevron: true })])}
<div style="display:flex;gap:10px"><button class="btn btn-gray" style="flex:1" onClick="{{ hReset }}">Start over</button><button class="btn btn-filled" style="flex:1" onClick="{{ hAdd }}" disabled="{{ hNotReady }}">Add card</button></div>`, true)}
${when('hTab.cov', `<div class="rd-panel"><h3>Picture with covers</h3><div class="sec t-footnote" style="margin-top:4px">{{ coverLine }}</div><div style="margin-top:12px">${S.segmented([{ label: 'Hide all, guess one', onClick: 'setOccAll', on: 'occAll' }, { label: 'Hide one, guess one', onClick: 'setOccOne', on: 'occOne' }], { small: true })}</div></div>
<div style="display:flex;gap:10px"><button class="btn btn-gray" style="flex:1" onClick="{{ ocClear }}">Clear</button><button class="btn btn-filled" style="flex:1" onClick="{{ addCovers }}">{{ coverBtn }}</button></div>`)}</div>`;
  const tabs = S.segmented([{ label: 'Question and answer', onClick: 'setHqa', on: 'hTabQa' }, { label: 'Picture with covers', onClick: 'setHcov', on: 'hTabCov' }], { small: !ip });
  if (ip) return `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2)"></div>
${S.titlePill({ title: 'From handwriting', sub: 'Lecture 14 — Thermodynamics · page 3', onBack: 'back', left: 24 })}
<div style="position:absolute;left:24px;top:92px;width:${PW}px;z-index:5"></div>
${page}<div style="position:absolute;left:748px;right:24px;top:100px">${tabs}<div style="margin-top:14px">${panel}</div></div>`;
  return `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div>
${S.iphoneNavBar({ title: 'From handwriting', sub: 'Lecture 14 · page 3', leading: [{ icon: 'back', label: 'Study', onClick: 'back' }] })}
<div style="position:absolute;left:16px;right:16px;top:108px">${tabs}</div>
${page}<div style="position:absolute;left:16px;right:16px;top:${PY + PH + 14}px;bottom:0;overflow:auto;padding-bottom:40px">${panel}</div>`;
}

function iphoneBody() {
  const home = `<div style="position:absolute;inset:0;background:var(--bg2)"></div>
${S.iphoneNavBar({ large: true, over: C.now.date, title: 'Study', trailing: [{ icon: 'plus', label: 'New flashcard', onClick: 'openNewCard' }, { icon: 'more', label: 'More', onClick: 'openMore' }] })}
<div class="anim-fade" style="position:absolute;left:0;right:0;top:170px;bottom:0;overflow:auto;padding:0 16px 120px">
${hero('iphone')}
<div style="display:flex;gap:10px;margin-top:12px"><div class="rd-panel" style="flex:1;padding:14px 16px"><div style="display:flex;align-items:center;gap:6px;color:#E8772E">${icon('streak', 20)}<b class="num" style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label)">{{ streak }}</b><span style="font:600 14px Inter;color:var(--label)">days</span></div><div class="sec t-caption" style="margin-top:2px">Streak · best 31</div></div>
<div class="rd-panel" style="flex:1;padding:12px 14px;display:flex;align-items:center;gap:10px"><div style="position:relative;width:52px;height:52px">${ring(22, 6)}</div><div><b class="num" style="font:700 18px 'Inter Tight',Inter,system-ui,sans-serif">{{ goalNow }} of 40</b><div class="sec t-caption">Daily goal</div></div></div></div>
<div class="rd-panel" style="margin-top:12px"><div style="display:flex;justify-content:space-between;align-items:baseline"><h3>Last 3 months</h3><button class="btn btn-plain btn-s" style="margin-right:-8px" onClick="{{ goStats }}">Statistics</button></div><div style="margin-top:8px">${heat(20.5, 4.5).replace('grid-auto-flow:column', 'grid-auto-flow:column')}</div></div>
<div style="display:flex;flex-wrap:wrap;gap:10px;margin-top:12px">${toolTiles('width:calc(50% - 5px);min-height:112px')}</div>
<div style="margin-top:20px">${L.sectHead('Decks', '<button class="btn btn-plain btn-s" onClick="{{ openNewDeck }}">New deck</button>')}<div style="margin-top:8px">${deckRows()}</div></div>
</div><div class="tabbar-fade"></div>${S.iphoneTabBar({ active: 'study' })}`;
  const deck = `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div>
${S.iphoneNavBar({ large: true, title: '{{ deckName }}', leading: [{ icon: 'back', label: 'Study', onClick: 'back' }], trailing: [{ icon: 'plus', label: 'New flashcard', onClick: 'openNewCard' }, { icon: 'more', label: 'More', onClick: 'openDeckMore' }] })}
<div class="anim-page" style="position:absolute;left:0;right:0;top:152px;bottom:0;overflow:auto;padding:0 16px 120px">
<div class="sec t-footnote">{{ dkSub }}</div>
${when('deckFull', `<div style="display:flex;gap:10px;margin-top:14px"><button class="btn btn-filled btn-l" style="flex:1" onClick="{{ start }}">${icon('playFill', 16)}Study now</button><button class="btn btn-gray btn-l" onClick="{{ openPresets }}">${icon('sliders', 18)}Deck options</button></div>
<div style="display:flex;gap:8px;margin-top:14px;overflow-x:auto;padding-bottom:2px">${[['all', 'All'], ['New', 'New'], ['Learning', 'Learning'], ['Young', 'Young'], ['Mature', 'Mature'], ['Suspended', 'Suspended']].map(([kk, l]) => `<button class="chip chip-s {{ dfil.${kk} }}" style="flex-shrink:0" onClick="{{ setDfil.${kk} }}">${l}</button>`).join('')}</div>
<div class="list" style="margin-top:12px">${each('cardList', 'c', `<button class="row" onClick="{{ c.open }}" style="min-height:60px"><span class="row-main"><span class="row-title ellip" style="display:block">{{ c.front }}</span><span class="row-sub ellip" style="display:block">{{ c.back }} · {{ c.due }}</span></span><span class="{{ c.chip }}">{{ c.state }}</span></button>`, 8)}</div>`, true)}
${when('deckEmpty', S.emptyState({ art: S.emptyArt('cards', 110), title: 'No flashcards yet', body: 'Write cards in any note tagged #reactions, as Question::Answer, or lasso handwriting and choose Make flashcard.', actions: [{ label: 'New flashcard', icon: 'plus', kind: 'filled', onClick: 'openNewCard' }] }))}
</div>`;
  const review = `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2)"></div>
${S.iphoneNavBar({ leading: [{ icon: 'close', label: 'End session', onClick: 'endSession' }], trailing: [{ icon: 'undo', label: 'Undo last rating', onClick: 'undo' }, { icon: 'more', label: 'More', onClick: 'openRvMore' }] })}
<div style="position:absolute;left:100px;right:100px;top:58px;text-align:center;z-index:20"><div class="num" style="font:600 15px Inter">{{ head }}</div><div class="progress tint" style="{{ progStyle }};margin:7px auto 0;width:150px"><i></i></div>${when('flashOff', '<div class="sec" style="font:500 12px Inter;margin-top:6px;height:15px">{{ minLeft }}</div>', true)}${when('flashOn', '<div class="anim-fade" style="font:600 12px Inter;margin-top:6px;height:15px;color:var(--tint-text)">{{ flash }}</div>')}</div>
${when('focus', `<div class="glass anim-pop" style="position:absolute;left:16px;right:16px;top:118px;height:40px;padding:0 4px 0 14px;display:flex;align-items:center;gap:8px;z-index:41;font:500 12.5px Inter">${icon('focus', 16)}<span class="grow">Focus · notifications wait</span><button class="btn btn-plain btn-s" onClick="{{ flipFocus }}">Leave</button></div>`)}
${when('cardIn', `<div class="{{ cardCls }}" style="position:absolute;left:16px;right:16px;top:128px;bottom:68px;{{ awayStyle }}"><div style="position:absolute;inset:0">${faces('iphone')}</div></div>`, true)}
${when('rv.hidden', `<div class="anim-fade" style="position:absolute;left:16px;right:16px;bottom:46px;z-index:30"><button class="btn btn-filled btn-wide" style="height:66px;border-radius:24px;font-size:17px" onClick="{{ showAns }}">Show answer</button></div>`, true)}
${when('rv.shown', rateRow('position:absolute;left:16px;right:16px;bottom:46px'))}
${when('scratch', `<div class="anim-sheet" style="position:absolute;left:16px;right:16px;bottom:124px;height:250px;z-index:35"><div class="page paper-dotted" style="position:relative;height:250px;border-radius:26px;overflow:hidden;--gap:22px;box-shadow:var(--sh-pop)"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('scr')}>${K.INK_SVG(370, 250, 'scr')}</div><div class="sec t-caption" style="position:absolute;left:16px;top:12px;pointer-events:none">Scratch area, not saved</div><button class="gbtn" style="position:absolute;right:6px;top:4px" onClick="{{ flipScratch }}" aria-label="Hide scratch area">${icon('close', 18)}</button></div></div>`)}`;
  const done = `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2)"></div>
<div class="card card-shadow anim-rise rd-hero" style="position:absolute;left:16px;right:16px;top:70px;border-radius:32px;padding:24px 20px">
<div style="display:flex;gap:14px;align-items:center">${S.emptyArt('check', 64)}<div><div style="font:700 26px/32px Inter;letter-spacing:-.6px">Session done</div><div class="sec t-subhead">{{ tally.line }}</div></div></div>
<div style="display:flex;gap:10px;align-items:flex-end;height:160px;margin-top:16px">${each('tallyBars', 'b', `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:6px"><b class="num anim-count" style="font:700 20px 'Inter Tight',Inter,system-ui,sans-serif">{{ b.n }}</b><i class="anim-rise" style="{{ b.st }};width:100%;border-radius:10px"></i><span style="{{ b.c }};font:600 12.5px Inter">{{ b.l }}</span></div>`, 4)}</div>
${S.list([S.listRow({ title: 'Streak', value: '{{ streak }} days', lead: `<span style="color:#E8772E;display:flex">${icon('streak', 22)}</span>` }), S.listRow({ title: 'Retention today', value: '91 %', lead: `<span class="tint" style="display:flex">${icon('target', 22)}</span>` }), S.listRow({ title: 'Next', value: '31 tomorrow', lead: `<span class="sec" style="display:flex">${icon('calendar', 22)}</span>` }), S.listRow({ title: 'Back soon', value: '{{ tally.back }}', lead: `<span style="color:var(--again);display:flex">${icon('repeat', 22)}</span>` })], { style: 'margin-top:16px;background:var(--bg2)' })}
<div style="display:flex;gap:10px;margin-top:18px"><button class="btn btn-gray btn-l" style="flex:1" onClick="{{ practice }}">Practice more</button><button class="btn btn-filled btn-l" style="flex:1" onClick="{{ goHome }}">Done</button></div></div>`;
  return `${when('is.home', home, true)}${when('is.deck', deck)}${when('is.stats', statsView('iphone'))}${when('is.review', review)}${when('is.done', done)}
${when('is.quiz', quizView('iphone'))}${when('is.quizDone', quizDoneView('iphone'))}${when('is.hand', handView('iphone'))}
${S.statusBar('iphone')}${menus('iphone')}${sheets('iphone')}${L.toastSlot(110)}${S.homeIndicator()}`;
}

// Extra holes computed in the generator's own class (layout-specific).
class StudyExtra {
  vals2(v) {
    const st = this.state; const hs = st.hstep || 0;
    const on = 'background:var(--tint);color:#fff', off = 'background:var(--fill2);color:var(--label2)', done = 'background:var(--success);color:#fff';
    return Object.assign(v, {
      side: ['home', 'deck', 'stats'].indexOf(st.scr) >= 0,
      lqCls: hs === 0 ? 'pick' : 'got', laCls: hs === 1 ? 'pick' : hs >= 2 ? 'got' : '', hNotReady: hs < 2,
      stp1: hs > 0 ? done : on, stp2: hs > 1 ? done : hs === 1 ? on : off, stp3: hs === 2 ? on : off,
      qKey: [{ k: (st.qz || {}).q || 0 }], notSpeak: !st.speak, flashOff: !st.flash,
      pad: this.inkVals('pad'), scr: this.inkVals('scr'), sbar: this.inkBar('scr'),
    });
  }
}

function build(device) {
  const st = { dev: device, newOrd: 'added', revOrd: 'due', bury: true, leechOn: true, leechN: 8, scr: 'home', hist: [], ov: null, rv: { i: 0, shown: false, tally: { 1: 0, 2: 0, 3: 0, 4: 0 }, hist: [], star: {} }, cardIn: true, away: null, flash: null,
    buttons: 4, showIv: true, scratch: false, focus: false, allDone: false, cmode: 'adv', fMode: 'text', bMode: 'text', ctype: 'qa', covers: [], occMode: 'all',
    hstep: 0, htab: 'qa', dir: 'qa', quick: false, bg: true, dfil: 'all', newDeckOn: false, deckBy: 'tag', ret: 90, newPd: 20, maxRev: 200, order: 'rev', autoTrain: true, train: 0, preset: 'def',
    pdOrg: true, pdTh: true, pdGer: false, sxEq: true, sxBr: true, sxBold: false, sxSr: true, sxSep: '::', blDays: 5,
    qzSrc: 'deck', qLim: 'five', qkC: true, qkT: true, qkY: true, qkM: true, qkW: false, qHard: false, qShuf: true, qCount: true,
    tmr: { mode: 'focus', left: 1500, run: false }, dnd: true, autoC: false, lbEvery: 4, aiKind: 'q', aiPhase: 0, keep: { 0: true, 1: true, 2: true, 4: true }, range: 'm1' };
  const logic = L.logicFrom(StudyLogic, { cards: D.cards, list: D.list, quizzes: D.quizzes, stats: D.stats, drafts: D.drafts, otherDecks: D.otherDecks }) +
    StudyExtra.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '') +
    SX.logic() + `\n  vals(b) { return this.vals3(this.vals2(this.valsCore(b))); }`;
  const fixed = logic.replace(/\n  vals\(\) \{/, '\n  valsCore() {');
  const body = device === 'ipad' ? ipadBody() : iphoneBody();
  const html = L.page.artboard({ title: `Lumen · ${device === 'ipad' ? 'iPad' : 'iPhone'} · Study`, w: device === 'ipad' ? 1180 : 402, h: device === 'ipad' ? 820 : 874, ink: true, state: st, body, logic: fixed, extraCss: CSS + SX.SXCSS, rootStyle: device === 'ipad' ? '' : 'background:var(--bg2)' });
  return L.out(device, 'Study', html);
}
build('ipad');
build('iphone');
