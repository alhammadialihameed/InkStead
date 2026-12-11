// Read role: PDF reader artboards (iPad + iPhone). "Ch. 3 — Kinetic theory.pdf", Sam Rivera's library.
'use strict';
const L = require('./lib');
const { S, K, icon, when, each, ai, catcher, sw, toastSlot } = L;
const IL = require('../ink/lib');
const PEN = require('../pen/pen');

// One pen tray, the same one the notebook uses. The PDF adds excerpt, margin and page insert in More tools.
const TRAY = {
  ipad: { dev: 'ipad', tools: IL.IPAD_TOOLS, slot: true, btns: [{ icon: 'shapes', label: 'Shapes', onClick: 'tb.set_shape', on: 'tb.t_shape' }, { icon: 'more', label: 'More tools', onClick: 'openMore', on: 'moreToolsCls', sw: 2.6, badge: 'pn.fingerOn' }], recents: 4, wheel: true, fold: true },
  iphone: { dev: 'iphone', tools: ['fountain', 'ballpoint', 'highlighter', 'eraser', 'lasso'], replaceBySlot: 'ballpoint', slot: true, btns: [{ icon: 'more', label: 'All pens and tools', onClick: 'pn.openSheet', sw: 2.6, badge: 'pn.fingerOn' }], recents: 2 },
};
const CFG = {
  ipad: PEN.cfgFor('ipad', Object.assign({ inspector: true, leftKey: 'sb', leftW: 332, top: 92 }, TRAY.ipad)),
  iphone: PEN.cfgFor('iphone', Object.assign({ inspector: true, top: 112, bottom: 100, bottomV: 100 }, TRAY.iphone)),
};

const PW = 600, PH = 830; // page box; the iPhone scales it down
const SERIF = "'Source Serif 4',Georgia,serif";

// ---------- page drawings (always white paper: --pdf-page) ----------
const para = (t, o = '') => `<p class="pp" style="${o}">${t}</p>`;
function inkSvg(inner) { return `<svg width="${PW + 200}" height="${PH}" viewBox="0 0 ${PW + 200} ${PH}" style="position:absolute;left:0;top:0;overflow:visible;pointer-events:none" aria-hidden="true">${inner}</svg>`; }
const st = (pts, w, seed, c = 'r') => K.P(K.stroke(K.catmull(pts, 8), { w, seed, raw: true, nib: -0.6 }), c);
const hw = (x, y, t, c = 'r', fs = 21, rot = -2) => `<text x="${x}" y="${y}" class="ic-${c}" fill="currentColor" style="font:500 ${fs}px Caveat" transform="rotate(${rot} ${x} ${y})">${t}</text>`;

function page12() {
  return `<div class="ph"><span>Chapter 3 · Kinetic theory</span><span>12</span></div>
<h3 class="pt">3.2 The pressure of an ideal gas</h3>
${para('<span class="hly">The pressure a gas exerts on the walls of its container arises from countless molecular collisions.</span> Consider N molecules of mass m in a cubic box of side ℓ. A molecule moving with velocity component v<sub>x</sub> strikes the wall at x = ℓ, reverses that component, and transfers a momentum 2mv<sub>x</sub> to the wall.')}
${para('The time between successive collisions with the same wall is 2ℓ/v<sub>x</sub>, so the average force one molecule exerts is mv<sub>x</sub><sup>2</sup>/ℓ. Summing over all molecules and using the fact that no direction is preferred, ⟨v<sub>x</sub><sup>2</sup>⟩ = ⅓⟨v<sup>2</sup>⟩, we obtain')}
<div class="peq">pV = ⅓ N m ⟨v<sup>2</sup>⟩<span>(3.7)</span></div>
${para('Comparing with the ideal gas law pV = Nk<sub>B</sub>T shows that <span class="hlg">temperature is a measure of the average kinetic energy</span> of the molecules: ½m⟨v<sup>2</sup>⟩ = (3/2)k<sub>B</sub>T. <span class="sel-t {{ selCls.mfp }}" onClick="{{ selPick.mfp }}">The mean free path is the average distance a molecule travels between two collisions.</span> For air at room temperature it is about 68 nm, far larger than the size of a molecule.')}
<div class="pfig">${pfigBox()}<div class="pcap">Figure 3.2 Molecules in a box. Only collisions with the shaded wall are counted.</div></div>
${para('<span class="sel-t {{ selCls.rms }}" onClick="{{ selPick.rms }}">The root-mean-square speed v<sub>rms</sub> = √(3k<sub>B</sub>T/m) is close to the speed of sound in the gas.</span> For nitrogen at 300 K it is 517 m/s.')}`;
}
function pfigBox() {
  const dots = [[150, 30, 18, 8], [210, 62, -14, 10], [262, 26, 12, -9], [182, 78, 16, -6], [240, 50, -10, 12], [300, 72, 14, 6], [330, 36, -12, 8]];
  return `<svg viewBox="0 0 480 110" width="100%" height="110" aria-hidden="true"><rect x="120" y="10" width="240" height="90" fill="none" stroke="#555" stroke-width="1.2"/><rect x="354" y="10" width="6" height="90" fill="#cfd6e6"/>${dots.map(([x, y, dx, dy]) => `<circle cx="${x}" cy="${y}" r="4" fill="#2457C5"/><path d="M${x} ${y}l${dx} ${dy}" stroke="#2457C5" stroke-width="1.2"/>`).join('')}<text x="370" y="60" style="font:italic 13px ${SERIF}" fill="#333">x = ℓ</text></svg>`;
}
function page12ink() {
  return inkSvg(K.circle(300, 422, 112, 24, { seed: 11, color: 'r' }) + '<g class="mg">' + hw(628, 410, 'cf. Lecture 14,', 'r', 24) + hw(632, 438, 'page 2', 'r', 24) + st([[620, 420], [520, 422], [414, 422]], 1.6, 12, 'r') +
    hw(628, 532, '68 nm vs', 'a', 24) + hw(630, 560, '0.3 nm molecule', 'a', 24) + st([[620, 540], [548, 548]], 1.4, 13, 'a') + '</g>');
}
function page13() {
  const curve = Array.from({ length: 60 }, (_, i) => { const v = i / 59 * 4; const f = v * v * Math.exp(-v * v); return [40 + v * 100, 150 - f * 330]; });
  const curve2 = Array.from({ length: 60 }, (_, i) => { const v = i / 59 * 4; const f = 0.5 * v * v * Math.exp(-v * v / 2); return [40 + v * 100, 150 - f * 260]; });
  return `<div class="ph"><span>Chapter 3 · Kinetic theory</span><span>13</span></div>
<h3 class="pt">3.3 The distribution of speeds</h3>
${para('Not all molecules move at the same speed. Maxwell showed that in equilibrium the fraction of molecules with speeds between v and v + dv is')}
<div class="peq">f(v) dv = 4π (m/2πk<sub>B</sub>T)<sup>3/2</sup> v<sup>2</sup> e<sup>−mv²/2k<sub>B</sub>T</sup> dv<span>(3.9)</span></div>
<div class="pfig"><svg viewBox="0 0 480 170" width="100%" height="170" aria-hidden="true"><path d="M40 150H460M40 150V14" stroke="#444" stroke-width="1.2" fill="none"/><path d="M${curve.map((p) => p.join(' ')).join('L')}" stroke="#2457C5" stroke-width="2" fill="none"/><path d="M${curve2.map((p) => p.join(' ')).join('L')}" stroke="#C8372D" stroke-width="2" fill="none" stroke-dasharray="5 4"/><text x="150" y="40" style="font:13px ${SERIF}" fill="#2457C5">300 K</text><text x="300" y="98" style="font:13px ${SERIF}" fill="#C8372D">600 K</text><text x="440" y="166" style="font:italic 13px ${SERIF}" fill="#333">v</text><text x="18" y="22" style="font:italic 13px ${SERIF}" fill="#333">f</text></svg><div class="pcap">Figure 3.3 Maxwell speed distribution at two temperatures. The peak moves right and flattens.</div></div>
${para('The most probable speed is v<sub>p</sub> = √(2k<sub>B</sub>T/m). <span class="sel-t {{ selCls.equi }}" onClick="{{ selPick.equi }}">Each quadratic degree of freedom carries an average energy of ½k<sub>B</sub>T; this is the equipartition theorem.</span>')}
${para('For a diatomic gas at room temperature, rotations add two more degrees of freedom, so the molar heat capacity at constant volume is (5/2)R.')}`;
}
function page13ink() { return inkSvg(st([[330, 306], [400, 296], [470, 300]], 1.8, 21, 'b') + hw(476, 304, 'peak shifts', 'b', 23, -4)); }
function page14() {
  return `<div class="ph"><span>Chapter 3 · Kinetic theory</span><span>14</span></div>
<h3 class="pt">3.4 Heat engines and the second law</h3>
${para(`A heat engine takes heat Q<sub>H</sub> from a hot reservoir, does work W and rejects heat Q<sub>C</sub> to a cold one. Its efficiency is η = W/Q<sub>H</sub>. Carnot showed that <span class="hly notek">no engine operating between two reservoirs can be more efficient than a Carnot engine</span><span class="nmark" aria-label="Note">${icon('addNote', 13, { color: '#8a6d00' })}</span>, whose efficiency depends only on the two temperatures:`)}
<div class="peq">η<sub>C</sub> = 1 − T<sub>C</sub>/T<sub>H</sub><span>(3.12)</span></div>
${para('<span class="sel-t {{ selCls.rev }}" onClick="{{ selPick.rev }}">A Carnot engine is reversible: run backwards, it is a refrigerator with the highest possible coefficient of performance.</span> Real engines are irreversible and run in finite time.')}
${para('<span class="ul">The efficiency at maximum power</span>, 1 − √(T<sub>C</sub>/T<sub>H</sub>), is a better guide to real engines than the Carnot bound.', '')}
${para('<span class="strike">This result was first obtained in 1975.</span> It is usually attributed to Curzon and Ahlborn.')}`;
}
function page14ink() { return inkSvg('<g class="mg">' + hw(630, 190, 'thesis, chapter 2!', 'r', 26, -6) + st([[624, 196], [590, 214], [552, 226]], 1.8, 31, 'r') + '</g>'); }
function page12a() {
  return `<div class="{{ tplCls }}"></div><div class="ph"><span>Your page after 12</span><span>12a</span></div>${K.svg(PW, PH,
    hw(48, 112, 'Derive pV = ⅓Nm⟨v²⟩ myself', 'a', 26, -1) + hw(52, 176, 'one molecule: Δp = 2mvₓ', 'a', 24, -1) + hw(52, 208, 'time between hits: 2ℓ/vₓ', 'a', 24, -1) + hw(52, 240, 'F = mvₓ²/ℓ, sum over N', 'a', 24, -1) + hw(52, 304, '→ p = Nm⟨vₓ²⟩/ℓ³ = ⅓Nm⟨v²⟩/V', 'r', 24, -1))}`;
}
function psetPg() {
  const field = (id, w, label) => `<input class="ff {{ formCls }}" style="width:${w}px" value="{{ form.${id} }}" onInput="{{ formIn.${id} }}" aria-label="${label}">`;
  return `<div class="ph"><span>Physics 201</span><span>Due Fri 12 Dec</span></div><h3 class="pt" style="font-size:30px">Problem set 6</h3>
<div style="display:flex;gap:18px;margin:6px 0 16px;font:14px ${SERIF}">Name ${field('name', 180, 'Name')} Student no. ${field('no', 110, 'Student number')}</div>
${[['1', 'Two moles of an ideal gas expand isothermally at 300 K until the volume doubles. Find W and Q.', 'W = 3.46 kJ'], ['2', 'Show that for an adiabat pV<sup>γ</sup> is constant.', ''], ['3', 'A Carnot engine runs between 500 K and 300 K. What is its efficiency? Sketch the cycle.', ''], ['4', 'Explain why no engine can beat the Carnot bound.', '']].map(([n, q, a], i) => `<div style="display:flex;gap:10px;margin-top:14px;font:16px/24px ${SERIF};color:#2a2a2e"><b>${n}.</b><span>${q}<br><input class="ff {{ formCls }}" style="width:260px;margin-top:6px" value="{{ form.a${i} }}" onInput="{{ formIn.a${i} }}" aria-label="Answer ${n}"></span></div>`).join('')}
<div style="margin-top:22px;font:15px ${SERIF};display:flex;gap:18px;align-items:center"><button class="fbox {{ formCls }}" onClick="{{ formIn.c1 }}" role="checkbox" aria-checked="{{ form.c1 }}" aria-label="I worked with a partner">${when('form.c1', icon('check', 13, { sw: 2.6 }))}</button>I worked with a partner <button class="fbox {{ formCls }}" onClick="{{ formIn.c2 }}" role="checkbox" aria-checked="{{ form.c2 }}" aria-label="Late submission">${when('form.c2', icon('check', 13, { sw: 2.6 }))}</button>Late submission</div>`;
}

// ---------- data ----------
const D = {
  toc: [['3 Kinetic theory', 10, 0], ['3.1 Molecules and moles', 10, 1], ['3.2 The pressure of an ideal gas', 12, 1], ['3.3 The distribution of speeds', 13, 1], ['3.4 Heat engines and the second law', 14, 1], ['3.5 Entropy', 17, 1], ['Problems', 24, 1]],
  results: [['12', '…the pressure a gas exerts… a <b>Carnot</b> engine in 3.4…'], ['14', '…can be more efficient than a <b>Carnot</b> engine, whose…'], ['14', '<b>Carnot</b> engine is reversible: run backwards…'], ['17', '…the <b>Carnot</b> cycle as a loop in the T-S plane…'], ['22', 'Problem 3.8. A <b>Carnot</b> refrigerator…']],
};

const CSS = `
.pdf-stage{position:absolute;left:0;right:0;top:0;bottom:0;background:color-mix(in srgb,var(--bg2) 92%,#000 8%);overflow:hidden}
.pdf-scroll{position:absolute;inset:0;overflow:auto;scrollbar-width:none}
.pdf-wrap{position:absolute;transition:left 460ms cubic-bezier(.2,.8,.2,1),transform 460ms cubic-bezier(.2,.8,.2,1);transform-origin:0 0}
.pdf-pg{position:relative;width:${PW}px;height:${PH}px;background:var(--pdf-page);box-shadow:var(--sh-card);border-radius:4px;padding:56px 58px;color:#1d1d22;font:15.5px/24.5px ${SERIF};transition:width 420ms cubic-bezier(.2,.8,.2,1)}
/* Extra margin: the page's own paper, a shade cooler, so it reads as added paper in every theme (a fixed #F0F1F5 glared beside the cream page in Dark). */
.pdf-pg.margin{width:${PW + 200}px;background:linear-gradient(90deg,var(--pdf-page) ${PW}px,color-mix(in srgb,var(--pdf-page) 91%,#7F8AA8) ${PW}px);}
.pdf-pg:not(.margin) .mg{display:none}
.pdf-pg{overflow:hidden}
.pdf-pg.margin::after{content:'';position:absolute;left:${PW}px;top:0;bottom:0;border-left:1.5px dashed #C3C8D4}
.pdf-pg>.ph,.pdf-pg>.pt,.pdf-pg>.pp,.pdf-pg>.peq,.pdf-pg>.pfig{max-width:${PW - 116}px;position:relative}
.ph{display:flex;justify-content:space-between;font:600 11px Inter;letter-spacing:.08em;text-transform:uppercase;color:#8a8a90;margin-bottom:18px}
.pt{font:700 23px/30px ${SERIF};margin:0 0 14px;color:#111}
.pp{margin:0 0 12px;text-align:justify;hyphens:auto}
.peq{text-align:center;font:italic 19px ${SERIF};margin:12px 0 16px;position:relative}.peq span{position:absolute;right:0;font-style:normal;font-size:14px;color:#555}
.pfig{margin:6px 0 14px;border-radius:4px}.pcap{font:12.5px/17px ${SERIF};color:#555;margin-top:4px}
.hly{background:rgba(255,214,51,.55);border-radius:2px}.hlg{background:rgba(104,211,145,.5);border-radius:2px}
.ul{text-decoration:underline;text-decoration-color:#2F6FDB;text-decoration-thickness:2px;text-underline-offset:3px}.strike{text-decoration:line-through;text-decoration-color:#C8372D;text-decoration-thickness:2px}
.notek{box-shadow:inset 0 -2px 0 #E3AE2A}.nmark{display:inline-grid;place-items:center;width:20px;height:20px;border-radius:6px;background:#FFE9A6;vertical-align:-3px;margin-left:3px}
.sel-t{cursor:text;border-radius:2px;transition:background 160ms}
.sel-t.on{background:rgba(31,94,255,.22);box-shadow:-2px 0 0 #1F5EFF,2px 0 0 #1F5EFF}
.sel-t.hl-y{background:rgba(255,214,51,.55)}.sel-t.hl-gr{background:rgba(104,211,145,.5)}.sel-t.hl-p{background:rgba(231,140,200,.45)}.sel-t.hl-bl{background:rgba(110,170,255,.4)}
.sel-t.k-ul{text-decoration:underline;text-decoration-color:#2F6FDB;text-decoration-thickness:2px;text-underline-offset:3px}.sel-t.k-st{text-decoration:line-through;text-decoration-color:#C8372D;text-decoration-thickness:2px}.sel-t.k-note{box-shadow:inset 0 -2px 0 #E3AE2A}
.selmenu{position:absolute;z-index:62;display:flex;align-items:center;gap:0;height:46px;padding:0 6px;border-radius:23px;background:var(--g-thick);backdrop-filter:var(--g-blur);-webkit-backdrop-filter:var(--g-blur);box-shadow:var(--sh-pop);white-space:nowrap}
[data-rt=on] .selmenu{background:var(--g-solid)}
.selmenu button{height:36px;padding:0 9px;border:0;background:none;border-radius:18px;font:600 14px Inter;color:var(--label);display:flex;align-items:center;gap:6px;cursor:pointer}
.selmenu button:hover{background:var(--fill)}
.selmenu .sp{width:1px;height:20px;background:var(--sep-strong)}
.hlsw{width:22px;height:22px;border-radius:50%;border:2px solid var(--card);box-shadow:0 0 0 1px var(--sep-strong)}
.sidebar-pdf{position:absolute;left:16px;top:84px;bottom:16px;width:300px;border-radius:28px;background:var(--card);box-shadow:var(--sh-pop);z-index:24;display:flex;flex-direction:column;overflow:hidden;animation:pdfsb 420ms cubic-bezier(.2,.8,.2,1) both}
@keyframes pdfsb{from{opacity:0;transform:translateX(-30px)}to{opacity:1;transform:none}}
.sb-body{flex:1;overflow-y:auto;padding:4px 14px 18px;scrollbar-width:none}
.toc-i{display:flex;align-items:center;gap:8px;width:100%;border:0;background:none;padding:9px 10px;border-radius:12px;font:500 14.5px Inter;color:var(--label);text-align:left;cursor:pointer}
.toc-i.l1{padding-left:22px;font-weight:500}.toc-i.l2,.toc-i.lo2{padding-left:22px;color:var(--tint-text)}.toc-i.lo1{color:var(--tint-text);font-weight:600}.toc-i.l0{font-weight:700}
.toc-r{display:flex;align-items:center}.toc-r .toc-i{flex:1;min-width:0}.toc-ed{width:32px;height:32px;flex-shrink:0;color:var(--tint-text)}
.toc-i small{margin-left:auto;color:var(--label3);font:500 12.5px Inter}
.toc-i.on{background:var(--tint-soft)}
.thumbs{display:grid;grid-template-columns:1fr 1fr;gap:14px 12px}
.thumb{border:0;background:none;padding:0;display:flex;flex-direction:column;align-items:center;gap:5px;cursor:pointer;color:var(--label2);font:600 12px Inter}
.thumb .tp{width:112px;height:145px;border-radius:4px;background:var(--pdf-page);box-shadow:var(--sh-tile);position:relative;overflow:hidden}
.thumb.on .tp{box-shadow:0 0 0 2.5px var(--tint)}
.thumb .bm{position:absolute;right:6px;top:0;color:var(--danger)}
.tl{position:absolute;left:10px;right:10px;height:3px;border-radius:2px;background:#d9dbe1}
.nt{padding:10px 12px;border-radius:14px;background:var(--fill3);margin-bottom:8px;font:500 14px/20px ${SERIF};color:var(--label)}
.nt small{display:block;font:600 11.5px Inter;color:var(--label2);margin-bottom:4px;letter-spacing:.02em}
.nt i.y{background:rgba(255,214,51,.55);font-style:normal}.nt i.g{background:rgba(104,211,145,.5);font-style:normal}
.scrub{position:absolute;left:50%;bottom:20px;transform:translateX(-50%);height:52px;display:flex;align-items:center;gap:10px;padding:0 8px 0 16px;z-index:22}
.scrub .ticks{display:flex;gap:3px;align-items:center}
.scrub .ticks i{width:4px;height:14px;border-radius:2px;background:var(--label4)}.scrub .ticks i.on{background:var(--tint);height:22px}
.pgchip{font:600 13px Inter;color:var(--label);font-variant-numeric:tabular-nums;min-width:72px;text-align:center}
.srch{position:absolute;right:24px;top:84px;width:380px;z-index:62;border-radius:28px;background:var(--card);box-shadow:var(--sh-pop);padding:14px;animation:lm-pop 260ms cubic-bezier(.34,1.56,.64,1) both;transform-origin:top right}
.res{display:block;width:100%;text-align:left;border:0;background:none;padding:10px 10px;border-radius:12px;cursor:pointer;color:var(--label);font:500 14px/20px ${SERIF}}
.res:hover{background:var(--fill)}.res small{display:block;font:600 12px Inter;color:var(--label2)}
.res b{background:rgba(255,214,51,.55);font-weight:600}
.statewrap{position:absolute;left:0;right:0;top:220px;display:flex;flex-direction:column;align-items:center;gap:10px;text-align:center;z-index:5}
.state-ic{width:84px;height:84px;border-radius:26px;background:var(--fill);display:grid;place-items:center;color:var(--label2);margin-bottom:6px}
.formbar{position:absolute;left:0;right:0;margin:0 auto;width:max-content;top:88px;display:flex;align-items:center;gap:12px;height:48px;padding:0 8px 0 16px;border-radius:24px;z-index:21;font:600 14px Inter;white-space:nowrap}
.ff{display:inline-block;height:26px;border:0;border-bottom:1.2px solid #999;background:transparent;font:500 15px Inter;color:#1B2547;vertical-align:-6px;padding:0 4px;outline:none;border-radius:3px 3px 0 0}.ff:focus{background:rgba(110,170,255,.12);border-bottom-color:#2F6FDB}
.fbox{cursor:pointer;padding:0;background:transparent}
.ff.hi{background:rgba(110,170,255,.18);border-bottom-color:#2F6FDB}
.fbox{display:inline-grid;place-items:center;width:18px;height:18px;border:1.2px solid #777;border-radius:3px;margin:0 6px;font:700 13px Inter;color:#1B2547}.fbox.hi{background:rgba(110,170,255,.18);border-color:#2F6FDB}
.excard{border-radius:16px;background:var(--card);box-shadow:var(--sh-tile);overflow:hidden;margin-bottom:12px}
.excard .im{height:90px;background:var(--pdf-page);border-bottom:.5px solid var(--sep);position:relative;overflow:hidden}
.excard .tx{padding:10px 12px;font:500 13.5px/19px ${SERIF};color:var(--label)}
.excard .tx a{display:block;margin-top:4px;font:600 12px Inter;color:var(--tint-text)}
.split-note{position:absolute;right:16px;top:84px;bottom:16px;width:420px;border-radius:28px;background:var(--card);box-shadow:var(--sh-pop);z-index:23;overflow:auto;padding:20px 22px;animation:mdpan2 420ms cubic-bezier(.2,.8,.2,1) both}
@keyframes mdpan2{from{opacity:0;transform:translateX(40px)}to{opacity:1;transform:none}}
.lookup{position:absolute;z-index:64;width:340px;border-radius:24px;background:var(--card);box-shadow:var(--sh-pop);overflow:hidden;animation:lm-pop 260ms cubic-bezier(.34,1.56,.64,1) both}
.lk-h{padding:14px 16px 8px;font:700 17px ${SERIF}}.lk-b{padding:0 16px 12px;font:500 14px/20px Inter;color:var(--label2)}
.ocr{height:6px;border-radius:3px;background:var(--fill);overflow:hidden}.ocr i{display:block;height:100%;background:var(--tint);border-radius:3px;transition:width 300ms}
.pdf-tpl{position:absolute;left:40px;right:40px;top:89px;bottom:24px;pointer-events:none}
.tpl-lined{background:repeating-linear-gradient(180deg,transparent 0 31px,#E3E6EE 31px 32px)}
.tpl-dotted{background:radial-gradient(circle,#C3C9D5 1.2px,transparent 1.7px) 0 0/24px 24px}
.tpl-grid{background:linear-gradient(#E3E6EE 1px,transparent 1px) 0 0/24px 24px,linear-gradient(90deg,#E3E6EE 1px,transparent 1px) 0 0/24px 24px}
.pdf-bound{position:absolute;left:58px;top:20px;z-index:4;font:600 11.5px Inter;letter-spacing:.02em;color:var(--label2);display:flex;align-items:center;gap:6px}
.pdf-bound i{width:7px;height:7px;border-radius:50%;background:var(--tint)}
.pdf-wnote-at{position:absolute;left:0;right:0;top:92px;display:flex;justify-content:center;z-index:23;pointer-events:none}
.pdf-wnote{pointer-events:auto;display:flex;align-items:center;gap:10px;padding:0 6px 0 16px;height:44px;z-index:23;font:500 13.5px Inter;white-space:nowrap}
.pdf-mode .seg{width:150px}
.pdf-tplbtn{display:flex;flex-direction:column;align-items:center;gap:6px;font:600 12px Inter;color:var(--label2);flex:1}
.pdf-tplbtn .pg{width:100%;aspect-ratio:3/4;border-radius:8px;background:#fff;box-shadow:0 0 0 1px var(--sep-strong);position:relative;overflow:hidden}
.pdf-tplbtn .pg .pdf-tpl{left:7px;right:7px;top:12px;bottom:8px}
.pdf-tplbtn .tpl-lined{background:repeating-linear-gradient(180deg,transparent 0 7px,#C9CFDA 7px 8px)}
.pdf-tplbtn .tpl-dotted{background:radial-gradient(circle,#AEB5C2 .9px,transparent 1.2px) 0 0/7px 7px}
.pdf-tplbtn .tpl-grid{background:linear-gradient(#D3D8E1 1px,transparent 1px) 0 0/7px 7px,linear-gradient(90deg,#D3D8E1 1px,transparent 1px) 0 0/7px 7px}
.pdf-tplbtn.on{color:var(--tint-text)}.pdf-tplbtn.on .pg{box-shadow:0 0 0 2.5px var(--tint)}
.annotbar{position:absolute;left:0;right:0;bottom:20px;display:flex;justify-content:center;gap:10px;z-index:30;pointer-events:none}
.annotbar>*{pointer-events:auto}
.phbar{position:absolute;left:16px;right:16px;bottom:28px;height:60px;display:flex;align-items:center;justify-content:space-around;z-index:30;padding:0 6px}
`;

// ---------- logic ----------
class PdfLogic {
  componentWillUnmount() { clearInterval(this._ocr); clearTimeout(this._op); }
  _m(k, patch) { return () => this.setState({ [k]: Object.assign({}, this.state[k], patch) }); }
  goPage(p) { return () => this.setState({ pg: p, sel: null, ov: this.state.ov === 'search' ? 'search' : null, turn: (this.state.turn || 0) + 1 }); }
  step(d) { return () => { const order = this.order(); const i = order.indexOf(this.state.pg); const n = order[Math.max(0, Math.min(order.length - 1, i + d))]; if (n !== this.state.pg) this.setState({ pg: n, sel: null, turn: (this.state.turn || 0) + 1 }); }; }
  order() { return this.state.inserted ? ['12', '12a', '13', '14'] : ['12', '13', '14']; }
  openDoc(doc) {
    return () => {
      clearTimeout(this._op);
      if (doc === 'ch2') { this.setState({ doc: 'opening', ov: null, sel: null }); this._op = setTimeout(() => this.setState({ doc: 'ch3', pg: '13' }), 1400); this.toastShow('Opened. Ch. 2 continues as Ch. 3 in this sample'); return; }
      this.setState({ doc, ov: null, sel: null, pw: '', pwBad: false, sbTab: doc === 'old' ? 'toc' : this.state.sbTab });
    };
  }
  formCount() { const f = this.state.form || {}; return ['name', 'no', 'a0', 'a1', 'a2', 'a3'].filter((k) => String(f[k] || '').trim()).length; }
  formHandlers() { if (!this._fh) { this._fh = {}; ['name', 'no', 'a0', 'a1', 'a2', 'a3'].forEach((k) => { this._fh[k] = (e) => this.setState({ form: Object.assign({}, this.state.form, { [k]: e.target.value }) }); }); ['c1', 'c2'].forEach((k) => { this._fh[k] = () => this.setState({ form: Object.assign({}, this.state.form, { [k]: !this.state.form[k] }) }); }); } return this._fh; }
  ownOpen(id) { const o = (this.state.own || []).find((x) => x.id === id); this._ownT = null; this.setState({ ov: 'own', ownId: id || null, ownT: o ? o.t : '', ownP: o ? o.p : null, ownL: o ? o.l : 2, sel: null }); }
  ocrRun() {
    return () => {
      clearInterval(this._ocr); this.setState({ ov: 'ocr', ocr: 0 });
      this._ocr = setInterval(() => { const n = (this.state.ocr || 0) + 3; if (n >= 38) { clearInterval(this._ocr); this.setState({ ocr: 38 }); } else this.setState({ ocr: n }); }, 160);
    };
  }
  mark(kind, color) {
    return () => {
      const s = this.state.sel; if (!s) return;
      const marks = Object.assign({}, this.state.marks); marks[s] = { kind, color: color || 'y' };
      this.setState({ marks, sel: null, ov: null });
      this.toastShow({ hl: 'Highlighted', ul: 'Underlined', st: 'Struck through', note: 'Note added' }[kind] + ' · page ' + this.state.pg);
    };
  }
  vals() {
    const st = this.state; const pg = st.pg; const doc = st.doc;
    const ready = doc === 'ch3' || doc === 'pset' || (doc === 'lab' && st.unlocked);
    const sels = ['mfp', 'rms', 'equi', 'rev'];
    const selCls = {}, selPick = {};
    sels.forEach((k) => {
      const m = (st.marks || {})[k];
      selCls[k] = st.sel === k ? 'on' : m ? (m.kind === 'hl' ? 'hl-' + m.color : m.kind === 'ul' ? 'k-ul' : m.kind === 'st' ? 'k-st' : 'k-note hl-y') : '';
      selPick[k] = () => this.setState({ sel: this.state.sel === k ? null : k, ov: null, lk: null });
    });
    const pgW = st.margin && doc === 'ch3' ? 800 : 600; const wrapLeftLtr = st.split ? 40 : st.insp ? Math.max(16, Math.round((808 - pgW) / 2)) : Math.round((1180 - pgW) / 2 + (st.sb && ready ? 150 : 0));
    // Arabic: sidebar, inspector and split note sit on the other side, so the page's slot mirrors (the page itself does not)
    const wrapLeft = this.langId() === 'AR' && st.dev !== 'iphone' ? 1180 - wrapLeftLtr - pgW : wrapLeftLtr;
    const selTop = (st.dev === 'iphone' ? { mfp: 374, rms: 524, equi: 366, rev: 258 } : { mfp: 541, rms: 772, equi: 525, rev: 351 })[st.sel] || 0;
    const selPos = [0, st.dev === 'iphone' ? 'left:8px;right:8px;top:' + selTop + 'px' : 'left:' + wrapLeft + 'px;width:600px;top:' + selTop + 'px'];
    const order = this.order(); const idx = order.indexOf(pg);
    const label = { 12: '12', '12a': '12a', 13: '13', 14: '14' }[pg];
    const marginOn = !!st.margin && doc === 'ch3';
    const write = st.mode === 'write' && ready;
    const ann = (!!st.annot || write) && ready;
    const surf = 'p' + (doc === 'pset' ? 'set' : pg.replace('a', 'a'));
    const filt = st.pfilt;
    // the Pages tab follows the open document (Problem set 6 has two pages, the old handout four)
    const pageSet = doc === 'pset' ? [['1', '1'], ['2', '2']] : doc === 'old' ? [['1', '1'], ['2', '2'], ['3', '3'], ['4', '4']] : doc === 'ch3' ? [['10', 'iii'], ['11', '11'], ['12', '12'], ['12a', '12a'], ['13', '13'], ['14', '14'], ['15', '15'], ['16', '16']] : [];
    const thumbs = doc !== 'ch3' ? pageSet.map(([p, lab]) => ({ p, lab, cls: p === '1' ? 'on' : '', go: p === '1' ? () => {} : () => this.toastShow('Page ' + lab + ' is outside this sample'), bm: false, ann: doc === 'pset' && p === '1' })).filter((t) => filt === 'all' || (filt === 'ann' && t.ann) || (filt === 'bm' && t.bm)) : pageSet.filter(([p]) => p !== '12a' || st.inserted)
      .map(([p, lab]) => ({ p, lab, cls: p === pg ? 'on' : '', go: ['12', '12a', '13', '14'].indexOf(p) >= 0 ? this.goPage(p) : () => this.toastShow('Page ' + lab + ' is outside this sample'), bm: (st.bms || {})[p] || false, ann: ['12', '13', '14', '12a'].indexOf(p) >= 0 }))
      .filter((t) => filt === 'all' || (filt === 'ann' && t.ann) || (filt === 'bm' && t.bm));
    const q = (st.q || '').toLowerCase();
    const hits = q && 'carnot'.indexOf(q) === 0 ? this.D.results.length : 0;
    const ex = st.excerpts || [];
    const wide = st.mwidth;
    const tb = this.trayVals(surf); const pn = this.penVals(tb); if (!ann) pn.shiftStyle = 'transform:none';
    // one side panel at a time on iPad: the inspector closes the page sidebar
    ['openInsp', 'openInspPen', 'openInspPage', 'openInspInfo'].forEach((k) => { const f = pn[k]; pn[k] = () => { f(); if (st.dev === 'ipad') this.setState({ sb: false }); }; });
    const ins = st.insKind || 'lined';
    return {
      ...this.toolOptVals(surf),
      tb, pn, cp: this.colorVals(), noop: () => {},
      openColor: this.on({ colorPop: !st.colorPop, moreTools: false }), closeColor: this.on({ colorPop: false }), colorPop: !!st.colorPop,
      openMore: this.on({ moreTools: !st.moreTools, trayOpen: false, colorPop: false }), moreTools: !!st.moreTools, closeMoreTools: this.on({ moreTools: false }), moreToolsCls: st.moreTools ? 'on' : '',
      openPenBox: pn.openInspPen, askClear: () => { this.inkClear(surf); this.setState({ trayOpen: false }); this.toastShow('Cleared your ink on this page. Undo brings it back'); },
      // Read or Write like a notebook: one PDF, two ways to work on it
      isWrite: write, notWrite: !write, modeRead: write ? '' : 'on', modeWrite: write ? 'on' : '',
      toRead: () => { if (this.state.mode !== 'write') return; this.setState({ mode: 'read', annot: false, insp: false, ov: null, trayOpen: false, colorPop: false, moreTools: false }); this.toastShow('Reading. Your writing stays on the pages'); },
      toWrite: () => { if (this.state.mode === 'write') return; this.setState({ mode: 'write', wnote: true, ov: null, sel: null, strip: this.state.strip }); },
      modeFlip: () => { if (this.state.mode === 'write') { this.setState({ mode: 'read', annot: false, insp: false, ov: null, trayOpen: false }); this.toastShow('Reading. Your writing stays on the pages'); } else this.setState({ mode: 'write', wnote: true, ov: null, sel: null }); },
      modeLabel: write ? 'Back to reading' : 'Write like a notebook',
      inspFromMenu: () => { this.setState({ ov: null }); pn.openInsp(); },
      wnote: write && st.wnote !== false, wnoteOff: this.on({ wnote: false }), wnotePos: st.insp && st.dev === 'ipad' ? 'right:372px' : '',
      tplCls: 'pdf-tpl tpl-' + ins, ik: this.cls(['blank', 'lined', 'dotted', 'grid'], ins),
      setIns: ['blank', 'lined', 'dotted', 'grid'].reduce((o, k) => { o[k] = () => { this.setState({ insKind: k }); this.toastShow(({ blank: 'Blank', lined: 'Lined', dotted: 'Dotted', grid: 'Grid' })[k] + (this.state.inserted ? ' paper for page 12a' : ' paper for new pages')); }; return o; }, {}),
      insLabel: ({ blank: 'Blank', lined: 'Lined', dotted: 'Dotted', grid: 'Grid' })[ins],
      boundLabel: pg === '12a' ? 'Your page · between PDF pages 12 and 13' : 'PDF page ' + label + ' · your ink is bound to it',
      onYours: pg === '12a', onPdf: pg !== '12a', addedN: st.inserted ? '1' : '0',
      sbCls: st.sb ? 'on' : '', labelsOn: st.labelsOn !== false, labelsFlip: () => this.setState({ labelsOn: this.state.labelsOn === false }),
      ready, isOpening: doc === 'opening', isLocked: doc === 'lab' && !st.unlocked, isBroken: doc === 'scan', isOld: doc === 'old', isPset: doc === 'pset', isCh3: doc === 'ch3', isLab: doc === 'lab' && st.unlocked,
      docTitle: { ch3: 'Ch. 3 — Kinetic theory.pdf', pset: 'Problem set 6.pdf', lab: 'Lab safety.pdf', scan: 'Scan 0412.pdf', old: 'Old handout.pdf', opening: 'Ch. 2 — Ideal gases.pdf' }[doc],
      docSub: doc === 'ch3' ? (write ? 'Writing · Page ' : 'Physics 201 · Page ') + label + ' of 38' : doc === 'pset' ? 'Physics 201 · Page 1 of 2' : doc === 'old' ? 'Journal · Page 1 of 4' : 'Physics 201',
      pageLabel: doc === 'ch3' ? label + ' / 38' : doc === 'pset' ? '1 / 2' : '1 / 4',
      pg: this.flags(['p12', 'p12a', 'p13', 'p14'], 'p' + pg), turn: st.turnOn !== false, pageKey: 'k' + (st.turn || 0),
      sel: !!st.sel && doc === 'ch3', selStyle: selPos[1], selCls, selPick, clearSel: this.on({ sel: null, lk: null, ov: null }),
      mk: { hlY: this.mark('hl', 'y'), hlG: this.mark('hl', 'gr'), hlP: this.mark('hl', 'p'), hlB: this.mark('hl', 'bl'), ul: this.mark('ul'), st: this.mark('st'), note: this.mark('note') },
      copySel: () => { this.setState({ sel: null }); this.toastShow('Copied with a link to page ' + label); },
      cardSel: this.on({ ov: 'card' }), cardAdd: () => { this.setState({ ov: null, sel: null }); this.toastShow('Flashcard added to Physics 201'); },
      lk: this.flags(['def', 'book', 'mine', 'web'], st.lk), lkOn: !!st.lk, lkSet: { def: this.on({ lk: 'def' }), book: this.on({ lk: 'book' }), mine: this.on({ lk: 'mine' }), web: this.on({ lk: 'web' }) }, lkClose: this.on({ lk: null }),
      lookUp: this.on({ ov: 'lookMenu' }), sendTo: this.on({ ov: 'sendMenu' }), askAi: this.on({ ov: 'askSel' }),
      sendDo: { coll: () => { this.setState({ ov: null, sel: null, excerpts: ex.concat([{ t: 'The mean free path is the average distance a molecule travels between two collisions.', p: '12' }]) }); this.toastShow('Added to the excerpt collection'); }, note: () => { this.setState({ ov: null, sel: null }); this.toastShow('New note “Mean free path” with a link to page 12'); }, side: this.on({ ov: null, sel: null, split: true }) },
      // chrome
      annot: ann, notAnnot: !ann, annotC: ann ? 'on' : '', annotFlip: () => { if (this.state.mode === 'write') { this.toastShow('Pens stay out while you write. Switch to Read to put them away'); return; } this.setState({ annot: !this.state.annot, sel: null, ov: null, trayOpen: false, colorPop: false, moreTools: false }); },
      sb: !!st.sb && ready, sbFlip: () => this.setState({ sb: !this.state.sb, insp: this.state.dev === 'ipad' ? false : this.state.insp }), sbt: this.flags(['toc', 'pages', 'notes'], st.sbTab), sbtC: this.cls(['toc', 'pages', 'notes'], st.sbTab), sbSet: { toc: this.on({ sbTab: 'toc' }), pages: this.on({ sbTab: 'pages' }), notes: this.on({ sbTab: 'notes' }) },
      toc: (() => { const key = (p) => (p === '12a' ? 12.5 : +p); const own = (st.own || []).map((o) => [o.t, o.p, o.l === 1 ? 'o1' : 'o2', o.id]); return this.D.toc.map((x) => x.concat([null])).concat(own).map((x, i) => [x, i]).sort((a, b) => key(a[0][1]) - key(b[0][1]) || (a[0][3] ? 1 : 0) - (b[0][3] ? 1 : 0) || a[1] - b[1]).map((x) => x[0]); })().map(([t, p, l, id]) => ({ t, p, own: !!id, edit: () => this.ownOpen(id), cls: 'l' + l + (String(p) === pg ? ' on' : ''), go: ['12', '12a', '13', '14'].indexOf(String(p)) >= 0 ? this.goPage(String(p)) : () => this.toastShow('Page ' + p + ' is outside this sample') })),
      tocOk: doc === 'ch3', tocNone: doc !== 'ch3',
      pfC: this.cls(['all', 'ann', 'bm'], filt), pf: { all: this.on({ pfilt: 'all' }), ann: this.on({ pfilt: 'ann' }), bm: this.on({ pfilt: 'bm' }) }, thumbs, thumbsNone: !thumbs.length,
      notesOk: doc === 'ch3', notesNone: doc !== 'ch3',
      exportMd: () => this.toastShow('Annotations saved as “Ch. 3 — Kinetic theory.pdf.md”'),
      bm: !!(st.bms || {})[pg], bmC: (st.bms || {})[pg] ? 'on' : '', bmFlip: () => { const b = Object.assign({}, this.state.bms); b[pg] = !b[pg]; this.setState({ bms: b }); this.toastShow(b[pg] ? 'Page ' + label + ' bookmarked' : 'Bookmark removed'); },
      prev: this.step(-1), next: this.step(1), canPrev: idx > 0, canNext: idx < order.length - 1,
      ticks: Array.from({ length: 19 }, (_, i) => ({ cls: i === Math.round((parseInt(pg, 10) + (pg === '12a' ? 0.5 : 0)) / 2) ? 'on' : '' })),
      strip: st.strip !== false && ready, stripFlip: () => this.setState({ strip: this.state.strip === false, ov: null }), stripLabel: st.strip === false ? 'Show page strip' : 'Hide page strip',
      // search
      q: st.q || '', qType: (e) => this.setState({ q: e.target.value }), sc: this.cls(['book', 'sect', 'mine'], st.scope), scope: { book: this.on({ scope: 'book' }), sect: this.on({ scope: 'sect' }), mine: this.on({ scope: 'mine' }) },
      hits: hits > 0, hitN: hits + ' results', noHits: !!q && !hits, didMean: q && !hits && q.length > 3 ? 'carnot' : '', fixQ: this.on({ q: 'carnot' }),
      resGo: this.D.results.reduce((o, [p], i) => { o['r' + i] = ['12', '13', '14'].indexOf(p) >= 0 ? this.goPage(p) : () => this.toastShow('Page ' + p + ' is outside this sample'); return o; }, {}),
      // overlays
      ov: this.flags(['more', 'search', 'goto', 'margin', 'export', 'ocr', 'excerpts', 'history', 'labels', 'info', 'listen', 'cards', 'docs', 'card', 'lookMenu', 'sendMenu', 'askSel', 'share', 'own'], st.ov), close: this.on({ ov: null }),
      open: { more: this.on({ ov: 'more' }), search: this.on({ ov: st.ov === 'search' ? null : 'search', sel: null }), goto: this.on({ ov: 'goto' }), margin: this.on({ ov: 'margin', margin: true }), export: this.on({ ov: 'export' }), excerpts: this.on({ ov: 'excerpts' }), history: this.on({ ov: 'history' }), labels: this.on({ ov: 'labels' }), info: this.on({ ov: 'info' }), cards: this.on({ ov: 'cards' }), docs: this.on({ ov: 'docs' }), share: this.on({ ov: 'share' }) },
      ocrRun: this.ocrRun(), ocrDone: st.ocr >= 38, ocrBusy: st.ocr < 38, ocrStyle: 'width:' + Math.round((st.ocr || 0) / 38 * 100) + '%', ocrText: 'Recognizing page ' + Math.max(1, st.ocr || 0) + ' of 38',
      gotoVal: st.gotoVal || '', gotoType: (e) => this.setState({ gotoVal: e.target.value }), gotoGo: () => { const v = (this.state.gotoVal || '').trim(); const p = ['12', '12a', '13', '14'].indexOf(v) >= 0 ? v : '14'; this.setState({ ov: null, pg: p, turn: (st.turn || 0) + 1 }); this.toastShow(v === 'iv' ? 'Page iv is page 4 of the file' : 'Page ' + p); },
      margin: marginOn, mC: this.cls(['this', 'all'], st.mScope), mScope: { this: this.on({ mScope: 'this' }), all: this.on({ mScope: 'all' }) }, marginOff: this.on({ margin: false, ov: null }),
      mwStyle: '--v:' + wide + '%', mwMinus: this.on({ mwidth: Math.max(10, wide - 15) }), mwPlus: this.on({ mwidth: Math.min(100, wide + 15) }), mwLabel: Math.round(60 + wide * 2.4) + ' pt',
      pageCls: 'pdf-pg' + (marginOn ? ' margin' : ''),
      // a pen tray docked on the left pushes the page over so it never sits on the text
      wrapStyle: `left:${ann && !st.split && this.penDock() === 'left' && !st.trayMin && !(st.sb && ready) ? Math.max(wrapLeft, 96) : wrapLeft}px;top:84px`,
      split: !!st.split, splitOff: this.on({ split: false }),
      exR: this.cls(['all', 'cur', 'cus'], st.exRange), exRange: { all: this.on({ exRange: 'all' }), cur: this.on({ exRange: 'cur' }), cus: this.on({ exRange: 'cus' }) }, exCus: st.exRange === 'cus',
      exSum: st.exSum, exSumF: this.toggle('exSum'), exText: st.exText, exTextF: this.toggle('exText'), exFlat: st.exFlat, exFlatF: this.toggle('exFlat'), exPw: st.exPw, exPwF: this.toggle('exPw'),
      exDo: () => { this.setState({ ov: null }); this.toastShow('Exported “Ch. 3 — Kinetic theory (annotated).pdf”' + (this.state.exPw ? ' with a password' : '')); },
      exc: ex.concat([{ t: 'Figure 3.2 Molecules in a box.', p: '12', fig: true }, { t: 'pV = ⅓ N m ⟨v²⟩ (3.7)', p: '12' }]).map((e, i) => Object.assign({ fig: false }, e, { notFig: !e.fig, link: '[[Ch. 3 — Kinetic theory.pdf#page=' + e.p + ']]' })),
      exGrid: st.exView === 'grid', exList: st.exView === 'list', exV: this.cls(['grid', 'list'], st.exView), exSet: { grid: this.on({ exView: 'grid' }), list: this.on({ exView: 'list' }) },
      exNote: () => { this.setState({ ov: null }); this.toastShow('Note “Excerpts, Ch. 3” made with ' + (ex.length + 2) + ' excerpts'); },
      excerptPen: () => { this.setState({ excerpts: ex.concat([{ t: 'Each quadratic degree of freedom carries ½k_BT.', p: '13' }]) }); this.toastShow('Excerpt added to the collection'); },
      insertAfter: () => { this.setState({ inserted: true, pg: '12a', ov: null, turn: (st.turn || 0) + 1 }); this.toastShow('Your page added after page 12'); },
      vers: [['Today 9:12', '3 highlights, 1 note, ink on 2 pages', 'Edited'], ['Yesterday 21:40', '2 highlights, ink on 1 page', 'Edited'], ['Mon 8 Dec', 'Page 12a added', 'Another device'], ['Fri 5 Dec', 'First annotations', 'First']].map(([d, s, r], i) => ({ d, s, r, cls: i === (st.ver || 0) ? 'on' : '', pick: this.on({ ver: i }) })),
      verRestore: () => { this.setState({ ov: null }); this.toastShow('Annotations restored. The PDF itself is not changed'); },
      verName: () => this.toastShow('Version named “Before the exam”'),
      // ai
      listen: !!st.listen, listenOn: this.on({ listen: true, ov: null }), listenOff: this.on({ listen: false }), lplay: !!st.lplay, lpause: !st.lplay, lToggle: this.toggle('lplay'),
      cardsAdd: () => { this.setState({ ov: null }); this.toastShow('3 cards added to Physics 201'); },
      fingerC: pn.fingerCls, finger: pn.fingerOn, fingerFlip: () => { this.setState({ ov: null }); pn.flipFinger(); },
      // pset form
      formHi: !!st.formHi, formCls: st.formHi ? 'hi' : '', formFlip: this.toggle('formHi'), form: st.form, formIn: this.formHandlers(),
      formLine: 'This PDF has a form · ' + this.formCount() + ' of 6 filled', formLineS: this.formCount() + ' of 6 filled',
      ownAdd: () => this.ownOpen(null), ownIn: (e) => this.setState({ ownT: e.target.value }), ownTVal: st.ownT, ownIsEdit: !!st.ownId, ownPageLine: 'Page ' + (st.ownP || pg) + (st.ownId ? '' : ' · where you are now'),
      ownL1: st.ownL === 1 ? 'on' : '', ownL2: st.ownL !== 1 ? 'on' : '', ownSetL1: this.on({ ownL: 1 }), ownSetL2: this.on({ ownL: 2 }),
      ownSave: () => { const t = (st.ownT || '').trim(); if (!t) { this.toastShow('Type a heading first'); return; } const list = (st.own || []).slice(); if (st.ownId) { const i = list.findIndex((o) => o.id === st.ownId); list[i] = Object.assign({}, list[i], { t, l: st.ownL }); } else list.push({ id: 'o' + Date.now(), t, p: pg, l: st.ownL }); this.setState({ own: list, ov: null, sb: true, sbTab: 'toc' }); this.toastShow(st.ownId ? 'Heading changed' : 'Added to your outline · page ' + pg); },
      ownDel: () => { this.setState({ own: (st.own || []).filter((o) => o.id !== st.ownId), ov: null }); this.toastShow('Removed from your outline. The PDF is not changed'); },
      // states
      pw: st.pw || '', pwType: (e) => this.setState({ pw: e.target.value, pwBad: false }), pwBad: !!st.pwBad,
      pwGo: () => { if ((this.state.pw || '').length >= 4) { this.setState({ unlocked: true }); this.toastShow('Unlocked for this session'); } else this.setState({ pwBad: true }); },
      od: { ch3: this.openDoc('ch3'), pset: this.openDoc('pset'), lab: this.openDoc('lab'), scan: this.openDoc('scan'), old: this.openDoc('old'), ch2: this.openDoc('ch2') },
      shareDo: () => { this.setState({ ov: null }); this.toastShow('Shared a copy with annotations'); },
      undoT: () => this.toastShow('Undone'), redoT: () => this.toastShow('Redone'),
      ink12: this.inkVals('p12'), ink12a: this.inkVals('p12a'), ink13: this.inkVals('p13'), ink14: this.inkVals('p14'), inkSet: this.inkVals('pset'), bar: this.inkBar(surf),
      phScale: 'transform:scale(' + (370 / 600).toFixed(4) + ');left:16px;top:110px',
    };
  }
}

// ---------- markup ----------
// Pen card, drop zones, colours, More tools and the inspector: the same pieces the notebook uses.
function penOver(dev) {
  const ip = dev === 'ipad';
  const tools = [['textBox', 'Text box', 'tb.set_text'], ['lassoRect', 'Excerpt', 'excerptPen'], ['addPage', 'Add page', 'insertAfter']].concat(ip ? [['sidebarRight', 'Extra margin', 'open.margin']] : [['find', 'Go to page', 'open.goto']]);
  const pens = IL.SLOT_TOOLS.map((t) => `<button class="ink-aid {{ tb.t_${t} }}" onClick="{{ tb.set_${t} }}">${icon(IL.PENS[t].icon, 22)}<span>${IL.PENS[t].name.replace(' pen', '')}</span></button>`).join('');
  const more = when('moreTools', `<div style="position:absolute;inset:0;z-index:35" onClick="{{ closeMoreTools }}"></div>${S.popover({ width: 360, style: '{{ pn.popStyle }}', title: 'More tools', body: `<div style="padding:4px 16px 16px">${PEN.fingerRow('margin:2px 0 6px')}<div class="sec" style="font:600 12.5px Inter;margin:6px 0 8px">Pens</div><div style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px">${pens}</div>
<div class="sec" style="font:600 12.5px Inter;margin:14px 0 8px">For this PDF</div><div style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:8px">${tools.map(([ic, l, on]) => `<button class="ink-aid" onClick="{{ ${on} }}">${icon(ic, 22)}<span>${l}</span></button>`).join('')}</div></div>` })}`);
  const color = when('colorPop', `<div style="position:absolute;inset:0;z-index:35" onClick="{{ closeColor }}"></div>${IL.colorPicker({ style: '{{ pn.popStyle }}' })}`);
  return when('annot', PEN.zones(CFG[dev]) + PEN.card({ dev, inspector: true, grid: ['ballpoint', 'pencil'].concat(IL.SLOT_TOOLS, ['shape']), extrasTitle: 'For this PDF', extras: tools.map(([ic, l, on]) => [ic, l, on]) }) + color + (ip ? more : ''));
}

// Inspector: Pen (same as the notebook), Page (binding, templates, inserted pages), Info.
function pdfInspector(dev) {
  const tpl = (k, l) => `<button class="pdf-tplbtn {{ ik.${k} }}" onClick="{{ setIns.${k} }}" aria-label="${l} paper"><span class="pg"><span class="pdf-tpl tpl-${k}"></span></span>${l}</button>`;
  const page = `<div class="pen-sec" style="border:0;padding-top:4px"><div class="pen-row"><span class="pen-lbl">${icon('pages', 16)}This page</span></div><div class="sec" style="font:500 13px/18px Inter;margin-top:4px">{{ boundLabel }}</div></div>
<div class="pen-sec"><div class="pen-row"><span class="pen-lbl">${icon('addPage', 16)}Pages you add</span><span class="pen-val">{{ insLabel }}</span></div><div style="display:flex;gap:10px;margin-top:10px">${tpl('blank', 'Blank')}${tpl('lined', 'Lined')}${tpl('dotted', 'Dotted')}${tpl('grid', 'Grid')}</div>
<button class="btn btn-tinted btn-wide btn-s" style="margin-top:12px" onClick="{{ insertAfter }}">${icon('plus', 14, { sw: 2.4 })}Add a page after this one</button></div>
${dev === 'ipad' ? `<div class="pen-sec"><button class="row" style="padding:0" onClick="{{ open.margin }}"><span class="row-main"><span class="row-title" style="display:block">Extra margin for ink</span><span class="row-sub">Widen the page on the right</span></span>${icon('chevRight', 16)}</button></div>` : ''}
<div class="pen-sec"><div class="pen-row"><span class="pen-lbl">${icon('info', 16)}It stays a PDF</span></div><div class="sec" style="font:500 13px/19px Inter;margin-top:6px">The text stays selectable and searchable. Your writing and added pages are kept beside the file in Ch. 3 — Kinetic theory.pdf.ink/, so the PDF itself never changes.</div>
${when('notWrite', `<button class="btn btn-gray btn-wide btn-s" style="margin-top:12px" onClick="{{ toWrite }}">${icon('notebook', 15)}Write like a notebook</button>`, true)}</div>`;
  const info = PEN.facts([['Title', 'Kinetic theory'], ['Pages', '38, plus {{ addedN }} of yours'], ['Size', '4.2 MB'], ['Text layer', 'Yes'], ['Copying text', 'Allowed']]) + PEN.lh('Your work on it') + PEN.facts([['Highlights', '3'], ['Ink pages', '2'], ['Bookmarks', '1'], ['Saved in', 'Ch. 3 — Kinetic theory.pdf.ink/']]);
  return PEN.inspector({ dev, title: 'Ch. 3 — Kinetic theory', top: 92, tabs: [['pen', 'Pen'], ['page', 'Page'], ['info', 'Info']], bodies: { pen: PEN.penTab({}), page, info } });
}

function pageView(dev) {
  const ip = dev === 'ipad';
  const surf = (name, v, inner, ink) => `<div lang="{{ contentLang }}" class="{{ pageCls }}">${when('isWrite', '<div class="pdf-bound"><i></i>{{ boundLabel }}</div>')}${inner}${ink}
${when('annot', `<div style="position:absolute;inset:0;z-index:3" ${K.INK_SURFACE_ATTRS(v)}>${K.INK_SVG(PW + 200, PH, v)}${S.inkSelBar(v, 'bar')}</div>`)}
${when('notAnnot', `<div style="position:absolute;inset:0;z-index:1;pointer-events:none">${K.INK_SVG(PW + 200, PH, v)}</div>`, true)}</div>`;
  return `<div class="pdf-wrap" style="{{ ${ip ? 'wrapStyle' : 'phScale'} }}">
${when('isCh3', `${when('pg.p12', `<div class="anim-page">${surf('p12', 'ink12', page12(), page12ink())}</div>`, true)}${when('pg.p12a', `<div class="anim-page">${surf('p12a', 'ink12a', page12a(), '')}</div>`)}${when('pg.p13', `<div class="anim-page">${surf('p13', 'ink13', page13(), page13ink())}</div>`)}${when('pg.p14', `<div class="anim-page">${surf('p14', 'ink14', page14(), page14ink())}</div>`)}`, true)}
${when('isPset', `<div class="anim-page">${surf('pset', 'inkSet', psetPg(), '')}</div>`)}
${when('isLab', `<div class="anim-page"><div lang="{{ contentLang }}" class="pdf-pg"><div class="ph"><span>Lab safety</span><span>1</span></div><h3 class="pt">Laser safety in room B214</h3>${para('Class 4 lasers are in use. Wear the goggles marked OD 7 at 1064 nm. Never look along the beam path. Remove watches and rings before aligning the trap.')}${para('The interlock on the door stops the laser when the door opens. Do not bypass it.')}</div></div>`)}
${when('isOld', `<div class="anim-page"><div lang="{{ contentLang }}" class="pdf-pg"><div class="ph"><span>Handout</span><span>1</span></div><h3 class="pt">Week 1 reading</h3>${para('Read sections 1.1 to 1.4 before the first lecture. Bring a calculator.')}</div></div>`)}
</div>`;
}

function selMenu(dev) {
  const ip = dev === 'ipad';
  const swatch = (c, h) => `<button aria-label="Highlight ${c}" onClick="{{ mk.${h} }}" style="padding:0 5px"><span class="hlsw" style="background:var(--hl-${c})"></span></button>`;
  return when('sel', `<div style="position:absolute;display:flex;justify-content:center;z-index:62;{{ selStyle }}" class="selrow"><div class="selmenu anim-pop" role="menu" aria-label="Selection" style="position:relative">
${swatch('y', 'hlY')}${ip ? swatch('gr', 'hlG') + swatch('p', 'hlP') + swatch('bl', 'hlB') : ''}<span class="sp"></span>
<button onClick="{{ mk.ul }}" aria-label="Underline">${icon('underline', 17)}</button>${ip ? `<button onClick="{{ mk.st }}" aria-label="Strike">${icon('strike', 17)}</button>` : ''}<button onClick="{{ mk.note }}" aria-label="Note">${icon('addNote', 17)}${ip ? 'Note' : ''}</button><span class="sp"></span>
<button onClick="{{ copySel }}" aria-label="Copy">${ip ? 'Copy' : icon('copy', 17)}</button><button onClick="{{ cardSel }}" aria-label="Flashcard">${icon('flashcard', 16)}${ip ? 'Flashcard' : ''}</button><button onClick="{{ lookUp }}" aria-label="Look up">${ip ? 'Look up' : icon('lookUp', 17)}</button><button onClick="{{ askAi }}" aria-label="Ask AI" style="color:var(--ai)">${icon('sparkle', 15)}${ip ? 'Ask' : ''}</button><button onClick="{{ sendTo }}" aria-label="Send to">${icon('share', 16)}</button></div></div>`);
}

function sidebarInner(dev) {
  return `<div style="padding:4px 0 10px">${S.segmented([{ label: 'Contents', onClick: 'sbSet.toc', on: 'sbtC.toc' }, { label: 'Pages', onClick: 'sbSet.pages', on: 'sbtC.pages' }, { label: 'Notes', onClick: 'sbSet.notes', on: 'sbtC.notes' }])}</div>
${when('sbt.toc', `${when('tocOk', each('toc', 't', `<div class="toc-r"><button class="toc-i {{ t.cls }}" onClick="{{ t.go }}">{{ t.t }}<small>{{ t.p }}</small></button>${when('t.own', `<button class="gbtn toc-ed" onClick="{{ t.edit }}" aria-label="Edit {{ t.t }}">${icon('edit', 15)}</button>`)}</div>`, 8), true)}<button class="btn btn-plain btn-s" style="margin:6px 0 0 4px" onClick="{{ ownAdd }}">${icon('plus', 15, { sw: 2.4 })}Add a heading on this page</button>
${when('tocNone', `<div class="empty" style="padding:40px 10px"><div class="empty-title" style="font-size:17px">This PDF has no contents</div><div class="empty-body">Add your own headings with Add a heading on this page.</div></div>`)}
<div class="list-foot sec" style="margin-top:8px">Blue entries are your own outline. They are kept with your annotations; the PDF is not changed.</div>`, true)}
${when('sbt.pages', `<div style="margin-bottom:12px">${S.segmented([{ label: 'All', onClick: 'pf.all', on: 'pfC.all' }, { label: 'Annotated', onClick: 'pf.ann', on: 'pfC.ann' }, { label: 'Bookmarked', onClick: 'pf.bm', on: 'pfC.bm' }], { small: true })}</div>
<div class="thumbs">${each('thumbs', 't', `<button class="thumb {{ t.cls }}" onClick="{{ t.go }}"><span class="tp">${[18, 26, 34, 42, 50, 70, 78, 86, 94, 102, 110, 118].map((y, i) => `<span class="tl" style="top:${y}px;${i === 0 ? 'right:40px;height:5px;background:#9aa0ad' : ''}${i === 5 ? 'height:16px;background:#eef0f4' : ''}"></span>`).join('')}<sc-if value="{{ t.bm }}" hint-placeholder-val="{{ false }}"><span class="bm">${icon('bookmark', 16, { color: 'var(--danger)' })}</span></sc-if></span>{{ t.lab }}</button>`, 4)}</div>
${when('thumbsNone', '<div class="empty" style="padding:30px 10px"><div class="empty-title" style="font-size:16px">No bookmarked pages</div><div class="empty-body">Tap the bookmark at the top to keep a page here.</div></div>')}`)}
${when('sbt.notes', `${when('notesOk', `<div class="nt"><small>PAGE 12 · HIGHLIGHT</small><i class="y">The pressure a gas exerts on the walls of its container arises from countless molecular collisions.</i></div>
<div class="nt"><small>PAGE 12 · HIGHLIGHT</small><i class="g">temperature is a measure of the average kinetic energy</i></div>
<div class="nt"><small>PAGE 12 · INK</small><span style="font:500 19px Caveat" class="ic-r">cf. Lecture 14, page 2</span></div>
<div class="nt"><small>PAGE 14 · NOTE</small><i class="y">no engine operating between two reservoirs can be more efficient than a Carnot engine</i><div style="font:500 13.5px Inter;color:var(--label2);margin-top:6px">${icon('addNote', 13)} Thesis chapter 2 starts from this.</div></div>
<button class="btn btn-tinted btn-wide" style="margin-top:6px" onClick="{{ exportMd }}">${icon('note', 16)}Export annotations as Markdown</button><a class="btn btn-plain btn-wide" href="${S.href(dev, 'Markdown')}">Open “Ch. 3 — Kinetic theory.pdf.md”</a>`, true)}
${when('notesNone', `<div class="empty" style="padding:40px 10px">${S.emptyArt('notebook', 90)}<div class="empty-title" style="font-size:17px">No notes on this PDF yet</div><div class="empty-body">Select text to highlight it, or tap Annotate to write on a page.</div></div>`)}`)}`;
}

function states() {
  return `${when('isOpening', `<div class="statewrap anim-fade"><span class="anim-spin" style="display:inline-flex;color:var(--label2)">${icon('sync', 34)}</span><div style="font:600 17px Inter">Opening “Ch. 2 — Ideal gases.pdf”</div><div class="sec" style="font:500 14px Inter">48 pages · 6.1 MB</div></div>`)}
${when('isLocked', `<div class="statewrap anim-rise"><div class="state-ic">${icon('lock', 40)}</div><div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif">“Lab safety.pdf” is locked</div><div class="sec" style="font:500 15px Inter">Enter the password to open it. Any four characters work here.</div><input class="input" type="password" style="width:300px;margin-top:6px" aria-label="Password" placeholder="Password" value="{{ pw }}" onInput="{{ pwType }}">${when('pwBad', '<div class="danger" style="font:600 13px Inter">That password is not right.</div>')}<button class="btn btn-filled btn-l" style="width:300px" onClick="{{ pwGo }}">Open</button></div>`)}
${when('isBroken', `<div class="statewrap anim-rise"><div class="state-ic" style="color:var(--danger)">${icon('warning', 40)}</div><div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif">“Scan 0412.pdf” can't be opened</div><div class="sec" style="font:500 15px/21px Inter;max-width:380px">The file is damaged or not a PDF. The copy on your other devices may still be fine.</div><div style="display:flex;gap:8px;margin-top:6px"><button class="btn btn-gray" onClick="{{ od.ch3 }}">Close</button><a class="btn btn-tinted" href="${S.href('ipad', 'Library')}">Show in library</a></div></div>`)}`;
}

function overlays(dev) {
  const ip = dev === 'ipad';
  const sh = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'close' }, o));
  const pad = `padding:0 ${ip ? 22 : 16}px 22px`;
  const R = ip ? 'right:24px;top:88px' : 'right:16px;bottom:100px;--origin:bottom right';
  const moreItems = [{ label: '{{ modeLabel }}', icon: 'notebook', onClick: 'modeFlip' }, { label: 'Pen, page and info', icon: 'sidebarRight', onClick: 'inspFromMenu' }, { sep: true }, { label: 'Go to page…', icon: 'find', onClick: 'open.goto' }, { label: '{{ stripLabel }}', icon: 'pages', onClick: 'stripFlip' }]
    .concat(ip ? [{ label: 'Extra margin…', icon: 'sidebarRight', onClick: 'open.margin' }, { label: 'Excerpt collection', icon: 'layers', onClick: 'open.excerpts' }] : [])
    .concat([{ label: 'Open annotations', icon: 'note', href: S.href(dev, 'Markdown') }, { label: 'Recognize text…', icon: 'scan', onClick: 'ocrRun' }, { label: 'Export as PDF…', icon: 'export', onClick: 'open.export' }, { label: 'Insert page after', icon: 'addPage', onClick: 'insertAfter' }, { label: 'Page labels…', icon: 'tag', onClick: 'open.labels' }, { label: 'Version history', icon: 'history', onClick: 'open.history' },
      { sep: true, if: 'aiShow' }, { head: 'AI · turn off in Settings', if: 'aiShow' }, { label: 'Listen', icon: 'headphones', onClick: 'listenOn', if: 'listenShow' }, { label: 'Make cards', icon: 'flashcard', onClick: 'open.cards', if: 'aiShow' },
      { sep: true }, { label: 'Document info', icon: 'info', onClick: 'open.info' }, { label: 'Draw with finger', icon: 'finger', check: 'finger', onClick: 'fingerFlip' }])
    .concat(ip ? [{ label: 'Note side by side', icon: 'split', onClick: 'sendDo.side' }] : [{ sep: true }, { head: 'Side by side, extra margins and the excerpt collection are on iPad.' }]);
  const more = S.menu({ style: R + ';z-index:90;width:280px', items: moreItems });
  const docsMenu = S.menu({ style: (ip ? 'left:16px;top:88px;--origin:top left' : 'left:16px;top:104px;--origin:top left') + ';z-index:90;width:300px', items: [{ head: 'Recent documents' },
    { label: 'Ch. 3 — Kinetic theory.pdf', icon: 'pdf', check: 'isCh3', onClick: 'od.ch3' }, { label: 'Problem set 6.pdf', icon: 'pdf', check: 'isPset', onClick: 'od.pset', aria: 'Open Problem set 6' }, { label: 'Ch. 2 — Ideal gases.pdf', icon: 'pdf', onClick: 'od.ch2', aria: 'Open Ch. 2' },
    { label: 'Lab safety.pdf', icon: 'lock', check: 'isLab', onClick: 'od.lab', aria: 'Open Lab safety' }, { label: 'Scan 0412.pdf', icon: 'warning', onClick: 'od.scan', aria: 'Open Scan 0412' }, { label: 'Old handout.pdf', icon: 'pdf', check: 'isOld', onClick: 'od.old', aria: 'Open Old handout' }] });
  const share = S.menu({ style: (ip ? 'right:120px;top:88px' : R) + ';z-index:90', items: [{ label: 'Share with annotations', icon: 'share', onClick: 'shareDo' }, { label: 'Export as PDF…', icon: 'export', onClick: 'open.export' }, { label: 'Annotations as Markdown', icon: 'note', onClick: 'exportMd' }, { label: 'Copy page link', icon: 'link', onClick: 'copySel' }] });
  const lookMenu = S.menu({ style: (ip ? 'left:50%;margin-left:-120px;top:300px;--origin:top center' : 'left:60px;top:330px') + ';z-index:90;width:240px', items: [{ head: 'Look up “mean free path”' }, { label: 'Define', icon: 'book', onClick: 'lkSet.def' }, { label: 'Search this book', icon: 'search', onClick: 'lkSet.book' }, { label: 'My notes', icon: 'notes', onClick: 'lkSet.mine' }, { label: 'Search the web', icon: 'globe', onClick: 'lkSet.web' }] });
  const sendMenu = S.menu({ style: (ip ? 'left:50%;margin-left:-120px;top:300px;--origin:top center' : 'left:60px;top:330px') + ';z-index:90;width:250px', items: [{ head: 'Send to' }, { label: 'Add to collection', icon: 'layers', onClick: 'sendDo.coll' }, { label: 'New note…', icon: 'note', onClick: 'sendDo.note' }].concat(ip ? [{ label: 'Open side by side', icon: 'split', onClick: 'sendDo.side' }] : []) });
  const lookCard = `<div class="lookup" style="${ip ? 'left:50%;margin-left:-170px;top:290px' : 'left:31px;top:300px'}">
${when('lk.def', `<div class="lk-h">mean free path</div><div class="lk-b"><i>noun, physics.</i> The average distance a moving particle travels between successive collisions. From the system dictionary.</div>`)}
${when('lk.book', `<div class="lk-h">In this book · 4 places</div><div class="lk-b">Page 12 (here), 15, 19 and Problem 3.4 on page 24.</div>`)}
${when('lk.mine', `<div class="lk-h">In your notes · 2</div><div class="lk-b"><b>Lecture 14</b>, handwriting page 2: “mean free path ~ 1/(nσ)”.<br><b>Lab book</b>: “gas damping, mean free path vs bead size”.</div>`)}
${when('lk.web', `<div class="lk-h">Search the web</div><div class="lk-b">Opens your browser with “mean free path”. Nothing is sent until you tap Search.</div>`)}
<div style="display:flex;gap:8px;padding:0 14px 14px"><button class="btn btn-gray" style="flex:1" onClick="{{ lkClose }}">Close</button></div></div>`;
  const askSel = `<div class="lookup" style="${ip ? 'left:50%;margin-left:-170px;top:290px' : 'left:31px;top:300px'}"><div class="lk-h" style="font-family:Inter;font-size:15px;display:flex;gap:8px;align-items:center">Ask about the selection ${ai()}</div><div class="lk-b" style="color:var(--label)">It is the typical distance between collisions. At room pressure it is about 68 nm, so molecules hit each other far more often than the walls of a large box.<span style="display:inline-grid;place-items:center;min-width:16px;height:16px;border-radius:5px;background:var(--ai-soft);color:var(--ai);font:700 10px Inter;margin-left:3px">p12</span></div><div style="display:flex;gap:8px;padding:0 14px 14px"><button class="btn btn-gray" style="flex:1" onClick="{{ close }}">Close</button></div></div>`;
  const search = `<div class="${ip ? 'srch' : 'srch'}" style="${ip ? '' : 'left:12px;right:12px;width:auto;top:104px'}" role="dialog" aria-label="Search">
<input class="input" aria-label="Search in this PDF" placeholder="Search in this PDF" value="{{ q }}" onInput="{{ qType }}" style="border-radius:23px">
<div style="margin:10px 0 6px">${S.segmented([{ label: 'Whole book', onClick: 'scope.book', on: 'sc.book' }, { label: 'This section', onClick: 'scope.sect', on: 'sc.sect' }, { label: 'My notes', onClick: 'scope.mine', on: 'sc.mine' }], { small: true })}</div>
${when('hits', `<div class="sec" style="font:600 12.5px Inter;margin:8px 4px">{{ hitN }}</div>${D.results.map(([p, t], i) => `<button class="res" onClick="{{ resGo.r${i} }}"><small>Page ${p}</small>${t}</button>`).join('')}`)}
${when('noHits', `<div class="empty" style="padding:22px 8px">${S.emptyArt('search', 70)}<div class="empty-title" style="font-size:16px">No results for “{{ q }}”</div><sc-if value="{{ didMean }}" hint-placeholder-val="{{ false }}"><button class="btn btn-tinted btn-s" style="margin-top:8px" onClick="{{ fixQ }}">Did you mean “{{ didMean }}”?</button></sc-if></div>`)}</div>`;
  const goto = sh({ title: 'Go to page', detent: 'small', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Go', bold: true, onClick: 'gotoGo' }, body: `<div style="${pad}"><input class="input" aria-label="Page" placeholder="Page number or label, like 14 or iv" value="{{ gotoVal }}" onInput="{{ gotoType }}"><div class="list-foot sec">This PDF numbers its first pages i to xii. Type a label or the page number.</div></div>` });
  const marginPop = ip ? `<div class="popover anim-pop" style="right:24px;top:88px;width:320px;--origin:top right;z-index:90"><div style="padding:16px 18px"><div style="font:600 16px Inter;margin-bottom:12px">Extra margin</div>
<div style="display:flex;align-items:center;gap:10px"><button class="btn btn-gray btn-icon btn-s" aria-label="Narrower" onClick="{{ mwMinus }}">${icon('minus', 16)}</button><div class="progress" style="flex:1;{{ mwStyle }}"><i></i></div><button class="btn btn-gray btn-icon btn-s" aria-label="Wider" onClick="{{ mwPlus }}">${icon('plus', 16)}</button></div><div class="sec" style="font:500 12.5px Inter;text-align:center;margin:6px 0 12px">{{ mwLabel }} on the right, for ink</div>
${S.segmented([{ label: 'This page', onClick: 'mScope.this', on: 'mC.this' }, { label: 'All pages', onClick: 'mScope.all', on: 'mC.all' }])}<button class="btn btn-plain btn-wide" style="margin-top:8px" onClick="{{ marginOff }}">Remove the margin</button></div></div>` : '';
  const exportS = sh({ title: 'Export as PDF', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Export', bold: true, onClick: 'exDo' }, body: `<div style="${pad}"><div class="list-label">Pages</div>${S.segmented([{ label: 'All 38', onClick: 'exRange.all', on: 'exR.all' }, { label: 'This page', onClick: 'exRange.cur', on: 'exR.cur' }, { label: 'Range', onClick: 'exRange.cus', on: 'exR.cus' }])}
${when('exCus', '<input class="input anim-rise" style="margin-top:10px" aria-label="Page range" value="12-14, 12a">')}
<div class="list" style="margin-top:14px">${sw('Include summary pages', 'exSum', 'exSumF', 'Your notes and highlights at the end')}${sw('Searchable text', 'exText', 'exTextF', 'Keeps the text layer, adds it for ink')}${sw('Flatten annotations', 'exFlat', 'exFlatF', 'Ink, highlights and form values become part of the page')}${sw('Password', 'exPw', 'exPwF')}</div>
${when('exPw', '<input class="input anim-rise" type="password" style="margin-top:10px" aria-label="Export password" value="secret">')}<div class="list-foot sec">Your inserted page 12a and the extra margin are included.</div></div>` });
  const ocr = sh({ title: 'Recognize text', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><div class="sec" style="font:500 14px/20px Inter;margin-bottom:14px">Adds a text layer to scanned pages so you can search, select and listen. It runs on this device.</div>
<div class="card" style="padding:16px;border-radius:20px">${when('ocrBusy', `<div style="display:flex;justify-content:space-between;font:600 14px Inter;margin-bottom:10px"><span>{{ ocrText }}</span><span class="anim-spin" style="display:inline-flex">${icon('sync', 16)}</span></div>`)}${when('ocrDone', `<div style="display:flex;gap:8px;align-items:center;font:600 14px Inter;margin-bottom:10px" class="ok">${icon('checkCircle', 18)}All 38 pages are searchable</div>`)}<div class="ocr"><i style="{{ ocrStyle }}"></i></div></div></div>` });
  const exPanel = (ip ? (b) => `<div class="split-note" style="width:380px">${b}</div>` : (b) => sh({ title: 'Excerpt collection', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${b}</div>` }))(`${ip ? `<div style="display:flex;align-items:center;margin-bottom:12px"><div style="font:700 19px 'Inter Tight',Inter,system-ui,sans-serif">Excerpt collection</div><span style="flex:1"></span><button class="gbtn" aria-label="Close" onClick="{{ close }}">${icon('close', 18)}</button></div>` : ''}
${S.segmented([{ label: 'Grid', onClick: 'exSet.grid', on: 'exV.grid' }, { label: 'List', onClick: 'exSet.list', on: 'exV.list' }], { style: 'margin-bottom:12px' })}
<div>${when('exGrid', `<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px">${each('exc', 'e', `<div class="excard anim-rise" style="margin:0"><div class="im"><sc-if value="{{ e.fig }}" hint-placeholder-val="{{ false }}">${pfigBox()}</sc-if><sc-if value="{{ e.notFig }}" hint-placeholder-val="{{ true }}"><div style="padding:10px;font:500 11px/15px ${SERIF};color:#333">{{ e.t }}</div></sc-if></div><div class="tx" style="font-size:12px"><a>Page {{ e.p }}</a></div></div>`, 2)}</div>`, true)}
${when('exList', each('exc', 'e', `<div class="excard"><div class="tx">{{ e.t }}<a>{{ e.link }}</a></div></div>`, 2))}</div>
<button class="btn btn-filled btn-wide" style="margin-top:12px" onClick="{{ exNote }}">Make a note</button>`);
  const hist = sh({ title: 'Annotation history', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><div class="sec" style="font:500 13.5px Inter;margin-bottom:10px">Versions of your highlights, notes and each ink page. The PDF file itself never changes.</div><div class="list" style="padding:4px">${each('vers', 'v', '<button class="ver {{ v.cls }}" onClick="{{ v.pick }}" style="display:flex;flex-direction:column;gap:2px;width:100%;text-align:left;border:0;background:none;padding:10px 12px;border-radius:14px;color:var(--label)"><b style="font:600 14.5px Inter">{{ v.d }}</b><span style="font:500 12.5px Inter;color:var(--label2)">{{ v.s }} · {{ v.r }}</span></button>', 4)}</div>
<div class="card" style="margin-top:12px;padding:12px 14px;border-radius:16px;font:500 13.5px/20px Inter"><b>Changes</b><br><span style="background:color-mix(in srgb,var(--success) 22%,transparent)">+ Highlight, page 14: “no engine operating…”</span><br><span style="background:color-mix(in srgb,var(--success) 22%,transparent)">+ Ink, page 12: 2 strokes</span></div>
<div style="display:flex;gap:8px;margin-top:12px"><button class="btn btn-filled" style="flex:1" onClick="{{ verRestore }}">Restore</button><button class="btn btn-gray" style="flex:1" onClick="{{ verName }}">Name</button></div></div>` });
  const ownSheet = sh({ title: 'Your outline', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'ownSave' }, body: `<div style="${pad}"><input class="input" value="{{ ownTVal }}" onInput="{{ ownIn }}" placeholder="Heading" aria-label="Heading" style="width:100%;height:46px"><div class="sec" style="font:500 13px Inter;padding:8px 6px 12px">{{ ownPageLine }}</div>${S.segmented([{ label: 'Heading', onClick: 'ownSetL1', on: 'ownL1' }, { label: 'Subheading', onClick: 'ownSetL2', on: 'ownL2' }])}${when('ownIsEdit', S.list([S.listRow({ title: 'Remove from your outline', danger: true, onClick: 'ownDel' })], { style: 'margin-top:16px' }))}<div class="list-foot sec">Your outline sits next to the PDF's own contents. It is saved with your annotations and syncs with them.</div></div>` });
  const labels = sh({ title: 'Page labels', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${S.list([S.listRow({ title: 'Pages 1 to 12', value: 'i – xii' }), S.listRow({ title: 'Pages 13 to 38', value: '1 – 26' }), S.listRow({ title: 'Your page after 12', value: '12a' })])}<div class="list-foot sec">Labels come from the PDF. The page counter and Go to page use them.</div>${S.list([S.listRow({ title: 'Show labels instead of numbers', toggle: 'labelsOn', onToggle: 'labelsFlip' })], { style: 'margin-top:12px' })}</div>` });
  const info = sh({ title: 'Document info', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${S.list([['Title', 'Kinetic theory'], ['Author', 'Physics 201 reader'], ['Pages', '38'], ['Size', '4.2 MB'], ['Created', '2 Sep 2026'], ['PDF version', '1.7'], ['Text layer', 'Yes'], ['Copying text', 'Allowed'], ['Form fields', 'None'], ['Annotations', 'Ch. 3 — Kinetic theory.pdf.ink/']].map(([k, v]) => S.listRow({ title: k, value: v })))}</div>` });
  const cards = sh({ title: 'Make cards', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="${pad}"><div style="display:flex;gap:8px;align-items:center;margin-bottom:12px">${ai('AI drafts')}<span class="sec" style="font:500 13px Inter">From your 3 highlights</span></div>
${[['Where does gas pressure come from?', 'Countless molecular collisions with the walls.'], ['Temperature is a measure of …', 'the average kinetic energy of the molecules.'], ['Which engine is the most efficient between two reservoirs?', 'A Carnot engine: η = 1 − T_C/T_H.']].map(([q, a]) => `<div class="card" style="padding:12px 14px;border-radius:16px;margin-bottom:8px;display:flex;gap:12px"><span style="width:24px;height:24px;border-radius:8px;background:var(--tint);color:#fff;display:grid;place-items:center;flex:none">${icon('check', 13, { sw: 2.8 })}</span><span><b style="font:600 15px Inter;display:block">${q}</b><span class="sec" style="font:500 13.5px Inter">${a}</span></span></div>`).join('')}
<button class="btn btn-filled btn-wide btn-l" style="margin-top:8px" onClick="{{ cardsAdd }}">Add 3 cards</button></div>` });
  const card = sh({ title: 'New flashcard', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Add', bold: true, onClick: 'cardAdd' }, body: `<div style="${pad}"><div class="list-label">Front</div><textarea class="input" rows="2" aria-label="Front">What is the mean free path?</textarea><div class="list-label" style="margin-top:12px">Back</div><textarea class="input" rows="2" aria-label="Back">The average distance a molecule travels between two collisions.</textarea><div class="list-foot sec">Linked to page 12. Deck: Physics 201.</div></div>` });
  return [when('ov.more', catcher('close', 55) + more), when('ov.docs', catcher('close', 55) + docsMenu), when('ov.share', catcher('close', 55) + share), when('ov.lookMenu', catcher('close', 55) + lookMenu), when('ov.sendMenu', catcher('close', 55) + sendMenu),
    when('lkOn', catcher('lkClose', 63) + lookCard), when('ov.askSel', catcher('close', 63) + askSel), when('ov.search', search), when('ov.goto', goto), when('ov.margin', catcher('close', 55) + marginPop), when('ov.export', exportS), when('ov.ocr', ocr),
    when('ov.excerpts', exPanel), when('ov.history', hist), when('ov.labels', labels), when('ov.own', ownSheet), when('ov.info', info), when('ov.cards', cards), when('ov.card', card)].join('\n');
}

function listenBar(dev) {
  const ip = dev === 'ipad';
  return when('listen', `<div class="glass thick anim-rise" style="position:absolute;${ip ? 'left:50%;width:520px;margin-left:-260px;bottom:84px' : 'left:12px;right:12px;bottom:100px'};border-radius:28px;padding:10px 12px;z-index:32;display:flex;align-items:center;gap:10px"><button class="btn btn-filled btn-icon" style="width:44px;height:44px;border-radius:22px;flex:none" aria-label="Play or pause" onClick="{{ lToggle }}">${when('lpause', icon('playFill', 18, { color: '#fff' }), true)}${when('lplay', icon('pauseFill', 18, { color: '#fff' }))}</button><div style="flex:1"><div style="font:600 14px Inter;display:flex;gap:6px;align-items:center">Listen to page 12 ${ai()}</div><div class="sec" style="font:500 12px Inter">Ava (English) · 1× · skips figure captions</div></div><button class="gbtn" aria-label="Close Listen" onClick="{{ listenOff }}">${icon('close', 18)}</button></div>`);
}

function splitNote() {
  return when('split', `<div class="split-note"><div style="display:flex;align-items:center;gap:8px;margin-bottom:6px"><span class="sec" style="font:600 12px Inter;letter-spacing:.04em">NOTE SIDE BY SIDE</span><span style="flex:1"></span><button class="gbtn" aria-label="Close side by side" onClick="{{ splitOff }}">${icon('close', 18)}</button></div>
<div style="font:700 26px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.5px;margin-bottom:10px">Notes on Ch. 3 — Kinetic theory</div><div style="font:500 16px/25px Inter"><p>Pressure comes from collisions; temperature is average kinetic energy.</p><p style="border-left:3px solid var(--sep-strong);padding-left:12px;color:var(--label2)">The mean free path is the average distance a molecule travels between two collisions. <a style="color:var(--tint-text)">p. 12</a></p><p>For the thesis: the bead sits in water, so the mean free path picture does not hold. Use Stokes drag.</p><input class="md-in" style="font:500 16px Inter" aria-label="Write" placeholder="Write here, drag text from the PDF"></div></div>`);
}

function ipadBody() {
  const pill = `<div class="glass title-pill" style="position:absolute;left:16px;top:28px;max-width:420px;z-index:20"><a class="gbtn" aria-label="Library" href="${S.href('ipad', 'Library')}">${icon('back', 22, { sw: 2 })}</a><button class="gbtn {{ sbCls }}" aria-label="Contents and pages" onClick="{{ sbFlip }}">${icon('sidebar', 22)}</button><button class="tp-text" style="border:0;background:none;text-align:left;cursor:pointer;color:inherit;padding:0" aria-label="Recent documents" onClick="{{ open.docs }}"><span class="tp-title" style="display:flex;align-items:center;gap:4px">{{ docTitle }}${icon('chevDown', 13, { sw: 2.4 })}</span><span class="tp-sub">{{ docSub }}</span></button></div>`;
  const tb = S.ipadToolbar([
    `<div class="glass pdf-mode" style="display:flex;align-items:center;height:52px;padding:0 6px" role="group" aria-label="Read or write">${S.segmented([{ label: 'Read', onClick: 'toRead', on: 'modeRead' }, { label: 'Write', onClick: 'toWrite', on: 'modeWrite' }], { small: true })}</div>`,
    `<div class="glass" style="display:flex;align-items:center;height:52px;padding:0 4px">${when('notWrite', `<button class="gbtn {{ annotC }}" aria-label="Annotate" onClick="{{ annotFlip }}" style="width:auto;padding:0 14px;gap:6px;font:600 14px Inter">${icon('pen', 19)}Annotate</button>`, true)}${when('isWrite', `<button class="gbtn" aria-label="Add a page after this one" onClick="{{ insertAfter }}">${icon('addPage', 21)}</button>`)}<button class="gbtn {{ pn.inspBtn }}" aria-label="Pen, page and info" onClick="{{ pn.openInsp }}">${icon('sidebarRight', 20)}</button><span class="gsep"></span><button class="gbtn" aria-label="Undo" onClick="{{ undoT }}">${icon('undo', 20)}</button><button class="gbtn" aria-label="Redo" onClick="{{ redoT }}">${icon('redo', 20)}</button></div>`,
    [{ icon: 'search', label: 'Search', onClick: 'open.search' }, { icon: 'share', label: 'Share', onClick: 'open.share' }, { icon: 'bookmark', label: 'Bookmark', onClick: 'bmFlip', on: 'bmC' }, { icon: 'more', label: 'More', onClick: 'open.more' }],
  ], { right: 24 });
  return `${S.statusBar('ipad')}<div class="pdf-stage"><div class="pdf-scroll"><div class="pen-shift" style="{{ pn.shiftStyle }}">${pageView('ipad')}</div><div style="height:900px;width:1px"></div></div></div>
${states()}
${when('ready', selMenu('ipad'))}
${pill}${tb}
${when('isPset', `<div class="glass formbar anim-rise">${icon('edit', 18)}{{ formLine }}<button class="btn btn-tinted btn-s" onClick="{{ formFlip }}">Highlight fields</button></div>`)}
${when('sb', `<div class="sidebar-pdf"><div style="display:flex;align-items:center;padding:14px 14px 6px 20px;font:700 18px 'Inter Tight',Inter,system-ui,sans-serif">{{ docTitle }}</div><div class="sb-body">${sidebarInner('ipad')}</div></div>`)}
${when('strip', when('notAnnot', `<div class="glass scrub anim-rise"><button class="gbtn" aria-label="Previous page" onClick="{{ prev }}">${icon('chevLeft', 20)}</button><div class="ticks">${each('ticks', 't', '<i class="{{ t.cls }}"></i>', 19)}</div><button class="pgchip" style="border:0;background:none;cursor:pointer" onClick="{{ open.goto }}"><span data-roll>{{ pageLabel }}</span></button><button class="gbtn" aria-label="Next page" onClick="{{ next }}">${icon('chevRight', 20)}</button></div>`, true))}
${when('annot', PEN.tray(TRAY.ipad))}${penOver('ipad')}
${when('wnote', `<div class="pdf-wnote-at" style="{{ wnotePos }}"><div class="glass pdf-wnote anim-rise" role="status">${icon('info', 17)}Still a PDF: the text stays selectable and searchable.<button class="btn btn-plain btn-s" onClick="{{ wnoteOff }}" style="height:32px">OK</button></div></div>`)}
${pdfInspector('ipad')}${splitNote()}${listenBar('ipad')}${overlays('ipad')}${toastSlot(96)}`;
}

function iphoneBody() {
  const nav = S.iphoneNavBar({ title: '', leading: [{ icon: 'back', label: 'Library', href: S.href('iphone', 'Library') }], trailing: [{ icon: 'search', label: 'Search', onClick: 'open.search' }, { icon: 'more', label: 'More', onClick: 'open.more' }] });
  const titleBtn = `<button style="position:absolute;left:68px;right:120px;top:56px;height:44px;border:0;background:none;display:flex;flex-direction:column;align-items:center;justify-content:center;color:var(--label);cursor:pointer;z-index:21" aria-label="Recent documents" onClick="{{ open.docs }}"><span style="font:600 14.5px Inter;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:100%">{{ docTitle }}</span><span style="font:500 11.5px Inter;color:var(--label2)">{{ pageLabel }}</span></button>`;
  const bar = `<div class="glass phbar">${[['sidebar', 'Contents and pages', 'sbFlip'], ['pen', 'Annotate', 'annotFlip', 'annotC'], ['chevLeft', 'Previous page', 'prev'], ['chevRight', 'Next page', 'next'], ['bookmark', 'Bookmark', 'bmFlip', 'bmC'], ['share', 'Share', 'open.share']].map(([ic, l, h, on]) => `<button class="gbtn${on ? ` {{ ${on} }}` : ''}" aria-label="${l}" onClick="{{ ${h} }}">${icon(ic, 21)}</button>`).join('')}</div>`;
  return `${S.statusBar('iphone')}<div class="pdf-stage"><div class="pdf-scroll"><div class="pen-shift" style="{{ pn.shiftStyle }}">${pageView('iphone')}</div><div style="height:1000px;width:1px"></div></div></div>
${states()}
${when('ready', selMenu('iphone'))}${nav}${titleBtn}
${when('isPset', `<div class="glass formbar anim-rise" style="top:108px;font-size:13px">{{ formLineS }}<button class="btn btn-tinted btn-s" onClick="{{ formFlip }}">Highlight fields</button></div>`)}
${when('annot', PEN.tray(TRAY.iphone))}${penOver('iphone')}
${bar}
${when('sb', S.sheet({ device: 'iphone', title: '{{ docTitle }}', detent: 'large', onDismiss: 'sbFlip', trailing: { label: 'Done', bold: true, onClick: 'sbFlip' }, body: `<div style="padding:0 16px 24px">${sidebarInner('iphone')}</div>` }))}
${when('wnote', `<div class="pdf-wnote-at" style="top:112px;left:16px;right:16px"><div class="glass pdf-wnote anim-rise" role="status" style="font-size:12.5px;white-space:normal;height:auto;padding:8px 6px 8px 14px">${icon('info', 17)}<span>Still a PDF: the text stays selectable and searchable.</span><button class="btn btn-plain btn-s" onClick="{{ wnoteOff }}" style="height:32px">OK</button></div></div>`)}
${pdfInspector('iphone')}${listenBar('iphone')}${overlays('iphone')}${toastSlot(104)}${S.homeIndicator()}`;
}

function build(device) {
  const st = { dev: device, doc: 'ch3', pg: '12', turn: 0, sel: device === 'ipad' ? 'mfp' : null, marks: {}, annot: false, sb: device === 'ipad', sbTab: 'pages', pfilt: 'all', bms: { 12: true }, strip: true, q: 'carnot', scope: 'book', ov: null,
    margin: device === 'ipad', mScope: 'this', mwidth: 55, split: false, exRange: 'all', exSum: true, exText: true, exFlat: false, exPw: false, ocr: 0, excerpts: [], exView: 'grid', inserted: false, mode: 'read', insKind: 'lined', ver: 0, listen: false, lplay: false, finger: false, formHi: false, form: { name: 'Sam Rivera', no: '2214907', a0: 'W = Q = 3.46 kJ', a1: '', a2: '', a3: '', c1: true, c2: false }, own: [{ id: 'o1', t: 'Derivation, done by hand', p: '12a', l: 2 }, { id: 'o2', t: 'Thesis link', p: '14', l: 2 }], ownId: null, ownT: '', ownP: null, ownL: 2, pw: '', pwBad: false, unlocked: false, lk: null };
  const logic = L.logicFrom(PdfLogic, D).replace('vals() {', 'vals() {').replace(/\n {2}vals\(\) \{/, '\n  vals() {');
  const extra = IL.INK_PLUS + IL.TRAY_LOGIC + IL.COLOR_LOGIC + IL.TOOLOPT_LOGIC + PEN.penLogic(CFG[device]);
  const html = L.page.artboard({ aiTweak: true, title: `Lumen · ${device === 'ipad' ? 'iPad' : 'iPhone'} · PDF`, w: device === 'ipad' ? 1180 : 402, h: device === 'ipad' ? 820 : 874, ink: false, state: st, body: device === 'ipad' ? ipadBody() : iphoneBody(), logic: extra + logic, extraCss: CSS + IL.INK_CSS + PEN.PEN_CSS(device) });
  return L.out(device, 'PDF', html);
}
build('ipad');
build('iphone');
