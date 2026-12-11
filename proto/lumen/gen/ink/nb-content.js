// Notebook content for Lecture 14: the three drawn pages from the kit, nine lighter handwritten pages,
// find hits for "carnot", outline headings and page thumbnails.
'use strict';
const { K, Th } = require('./lib');

const PAGES = {
  4: ['Carnot cycle, step by step', [['1. A to B: isothermal expansion at Th, heat in'], ['2. B to C: adiabatic expansion, T falls to Tc'], ['3. C to D: isothermal compression at Tc, heat out'], ['4. D to A: adiabatic compression back to Th'], [''], ['net W = Qh − Qc  (the area inside the loop)'], ['all four steps are reversible!', 'r']]],
  5: ['Efficiency examples', [['η = W / Qh = 1 − Qc / Qh'], ['Carnot efficiency: η = 1 − Tc / Th'], ['Th = 500 K, Tc = 300 K, so η = 0.40'], ['car engine about 0.25, power plant about 0.40'], ['real engines lose heat to friction', 'r']]],
  6: ['Second law', [['Kelvin: no engine turns heat fully into work'], ['Clausius: heat does not flow cold to hot by itself'], ['the two statements are equivalent'], ['proof in the book, p. 112', 'm']]],
  7: ['Entropy', [['dS = δQrev / T'], ['S is a state function, like U'], ['isolated system: ΔS ≥ 0'], ['reversible process: ΔS total = 0'], ['ask: why δ and not d?', 'r']]],
  8: ['Clausius inequality', [['∮ δQ / T ≤ 0'], ['equal for a reversible cycle'], ['link to Carnot: Qh / Th = Qc / Tc']]],
  9: ['Worked example: melting ice', [['m = 0.5 kg, L = 334 kJ/kg, T = 273 K'], ['Q = mL = 167 kJ'], ['ΔS = Q / T = 612 J/K'], ['check the units: J/K', 'r']]],
  10: ['Engines and fridges', [['fridge: COP = Qc / W'], ['Carnot fridge: COP = Tc / (Th − Tc)'], ['heat pump: COP = Qh / W']]],
  11: ['Exam questions to practise', [['Q1  Carnot engine between 600 K and 300 K'], ['Q2  entropy change when mixing water'], ['Q3  sign of W around the cycle'], ['ask about Q3 on Thursday', 'r']]],
  12: ['Summary', [['1st law: ΔU = Q − W'], ['2nd law: ΔS universe ≥ 0'], ['Carnot sets the upper limit'], ['next: free energy, Ch. 4', 'm']]],
};
const OUTLINE = [[1, 'Lecture 14 — Thermodynamics'], [2, 'Work done by a gas'], [3, '1st law: energy is conserved'], [4, 'Carnot cycle, step by step'], [5, 'Efficiency examples'], [6, 'Second law'], [7, 'Entropy'], [9, 'Worked example: melting ice'], [11, 'Exam questions to practise'], [12, 'Summary']];

function strip(html, device) { return html.replace(K.rulesSVG(K.DEV[device]), ''); }
function genPage(n, device) {
  const dv = K.DEV[device]; const pad = device === 'ipad'; const base = (k) => dv.R0 + dv.RULE * k - 3;
  const [title, rows] = PAGES[n];
  let h = K.line(dv.X, pad ? 152 : 162, pad ? 44 : 30, title, { weight: 600, rot: -0.5, ls: 0 });
  const ul = K.svg(dv.W, dv.H, K.underline(dv.X + 2, pad ? 168 : 172, Math.min(title.length * (pad ? 19 : 13), pad ? 560 : 340), { w: pad ? 2.6 : 2, seed: 400 + n }));
  if (pad) h += K.line(1030, 150, 24, 'Tue 9 Dec', { color: 'm', rot: -1 });
  rows.forEach(([t, c], i) => { if (t) h += K.line(dv.X, base(i + 1), dv.F, t, { color: c || 'a', rot: [-0.4, 0.2, -0.3, 0.3, -0.2][i % 5] }); });
  return h + ul;
}
function pageMarkup(n, device) { return n <= 3 ? strip(K.lecturePage(n, device), device) : genPage(n, device); }

// "carnot" hits as boxes on each page: [pageId, x, y, w, h]
function hits(device) {
  const dv = K.DEV[device]; const pad = device === 'ipad'; const base = (k) => dv.R0 + dv.RULE * k - 3; const F = dv.F; const cw = F * 0.43;
  const box = (p, x, bl, chars, fs = F) => [p, Math.round(x - 4), Math.round(bl - fs * 0.92), Math.round(chars * fs * 0.43 + 10), Math.round(fs * 1.12)];
  const out = [];
  if (pad) { out.push(box(3, 86, base(9) + 1, 6)); out.push(box(3, 86 + 16 * cw * 0.8, base(10), 6)); } else { out.push(box(3, 22, base(16), 6)); out.push(box(3, 22 + 16 * cw * 1.02, base(17), 6)); }
  const titleF = pad ? 44 : 30;
  out.push(box(4, dv.X, pad ? 152 : 162, 6, titleF));
  out.push(box(5, dv.X, base(2), 6));
  out.push(box(8, dv.X + 13 * cw, base(3), 6));
  out.push(box(10, dv.X, base(2), 6));
  out.push(box(11, dv.X + 4 * cw, base(1), 6));
  out.push(box(12, dv.X, base(3), 6));
  return out;
}
// Small page thumbnail (cheap: drawn lines, not the full page).
function thumb(n, w, h, maxRows) {
  const gap = h / 11;
  if (n === 'blank') return `<div class="page paper-lined" style="position:absolute;inset:0;--gap:${gap.toFixed(1)}px;--top:${(gap * 1.6).toFixed(1)}px"></div>`;
  // cheap handwriting: one wavy polyline per written row, seeded per page
  let seed = n * 97 + 13; const r = () => ((seed = (seed * 9301 + 49297) % 233280) / 233280);
  const rows = n <= 3 ? [['a'], ['a'], ['a'], ['r'], ['a'], ['a'], ['b'], ['a']] : (PAGES[n] ? [['a']].concat(PAGES[n][1].map((x) => [x[1] || 'a'])) : []);
  if (maxRows) rows.length = Math.min(rows.length, maxRows);
  const col = { a: '#22324F', r: '#C8372D', b: '#2457C5', t: '#0E7C74', n: '#2E7D46', u: '#7D2440', k: '#1B1B1F', m: '#8A8F98', s: '#A0522D', g: '#5A5E66' };
  const x0 = w * 0.1; let d = '';
  const paths = rows.map(([c], i) => {
    const y = gap * (2.2 + i) - 1.5; const len = (i === 0 ? 0.55 : 0.35 + r() * 0.5) * w * 0.82; const sw = i === 0 ? 1.6 : 1.1;
    let pts = `M${x0.toFixed(1)} ${y.toFixed(1)}`; for (let x = x0 + 3; x < x0 + len; x += 3 + r() * 2) pts += `L${x.toFixed(1)} ${(y - (r() * gap * 0.38)).toFixed(1)}`;
    return `<path d="${pts}" stroke="${col[c] || col.a}" stroke-width="${sw}" fill="none" stroke-linejoin="round" opacity=".85"/>`;
  }).join('');
  const fig = n === 3 ? `<path d="M${w * .55} ${h * .5}c${w * .1} ${-h * .1} ${w * .25} ${-h * .05} ${w * .3} ${h * .08}c${-w * .05} ${h * .1} ${-w * .2} ${h * .12} ${-w * .3} ${-h * .08}z" stroke="#C8372D" stroke-width="1.2" fill="none"/>` : '';
  return `<div class="page paper-lined" style="position:absolute;inset:0;--gap:${gap.toFixed(1)}px;--top:${(gap * 1.6).toFixed(1)}px"><svg width="${w}" height="${h}" style="position:absolute;inset:0" aria-hidden="true">${paths}${fig}</svg></div>`;
}

module.exports = { PAGES, OUTLINE, pageMarkup, hits, thumb };
