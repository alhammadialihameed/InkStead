// True-to-content previews for every document kind (round-2 drawings, now theme-aware).
// Each returns the INNER markup of a tile; wrap it with tile() / tileCell() for the frame and label.
'use strict';
const AR = require('./ar');
const K = require('./ink');
const T = require('./tokens');
const { icon } = require('./icons');

const SERIF = T.family.serif;
const LOREM = 'The pressure a gas exerts on the walls of its container arises from countless molecular collisions. Each molecule that strikes a wall reverses its momentum component normal to the wall, and the rate of these impacts, averaged over time, produces a steady force. If the molecules move randomly and the gas is dilute, the average kinetic energy per molecule is proportional to the absolute temperature.';

// Scaled copy of full-size page markup inside a tile.
function scaled(innerHTML, srcW, srcH, w, h, o = {}) {
  const k = w / srcW;
  return `<div class="page${o.paper ? ' paper-' + o.paper : ''}" style="position:absolute;inset:0;overflow:hidden"><div style="position:absolute;left:0;top:0;width:${srcW}px;height:${srcH}px;transform:scale(${k.toFixed(4)});transform-origin:0 0;isolation:isolate">${innerHTML}</div></div>`;
}

const PDF_V = [
  ['3.1 A model of a dilute gas', 1, 0], ['3.1 (continued)', 0, 1], ['Collisions with a wall', 1, 1], ['3.2 Pressure from molecular motion', 1, 1],
  ['3.3 Temperature and energy', 0, 0], ['Equipartition', 1, 1], ['3.4 Distribution of speeds', 1, 0], ['Mean free path', 0, 1],
];
// PDF page thumbnail. o.v = variant 0..7, o.hl = highlights, o.ink = margin ink.
function pdfPage(w, h, o = {}) {
  const k = w / 136; const v = PDF_V[o.v ?? 3]; const hlOn = o.hl ?? true;
  const body = (t) => `<p style="margin:0 0 ${2.2 * k}px;font:${4.1 * k}px/${5.6 * k}px ${SERIF};color:#2a2a2e;text-align:justify;hyphens:auto">${t}</p>`;
  const y1 = (t) => hlOn ? `<span style="background:rgba(255,226,77,.75)">${t}</span>` : t;
  const g1 = (t) => hlOn ? `<span style="background:rgba(104,211,145,.5)">${t}</span>` : t;
  const figure = `<div style="margin:${3 * k}px 0;height:${26 * k}px;border:${0.5 * k}px solid #d8d8dc;border-radius:${1.5 * k}px;position:relative;background:#fafafa"><svg viewBox="0 0 100 26" width="100%" height="100%" aria-hidden="true" style="position:absolute;inset:0"><rect x="30" y="4" width="40" height="18" fill="none" stroke="#555" stroke-width=".5"/>${[[38, 9, 6, 3], [52, 16, -5, 2], [61, 8, 4, -4], [44, 18, 5, -2], [57, 12, -3, 4]].map(([x, y, dx, dy]) => `<circle cx="${x}" cy="${y}" r="1.1" fill="#2457C5"/><path d="M${x} ${y}l${dx} ${dy}" stroke="#2457C5" stroke-width=".45"/>`).join('')}</svg></div>`;
  return `<div style="position:absolute;inset:0;background:var(--pdf-page);padding:${9 * k}px ${10 * k}px;overflow:hidden">
<div style="font:600 ${3.4 * k}px ${SERIF};color:#8a8a90;letter-spacing:.06em;text-transform:uppercase">Chapter 3 · Kinetic theory</div>
${v[1] ? `<div style="font:700 ${7.4 * k}px/${8.6 * k}px ${SERIF};color:#111;margin:${3 * k}px 0 ${4 * k}px">${v[0]}</div>` : `<div style="height:${4 * k}px"></div>`}
${body(y1('The pressure a gas exerts on the walls of its container arises from countless molecular collisions.') + ' ' + LOREM.slice(100, 330))}
${v[2] ? figure : body(LOREM.slice(40, 250))}
${body(LOREM.slice(0, 260) + ' ' + g1('so that pV = ⅓Nm⟨v²⟩.'))}
${body(LOREM.slice(60, 300))}
${o.ink ? `<svg viewBox="0 0 136 180" width="100%" height="100%" style="position:absolute;inset:0" aria-hidden="true"><path d="${K.stroke(K.handLoop(118, 52, 12, 7, { seed: 4 }), { w: 1.2, seed: 4 })}" fill="#C8372D"/><path d="${K.stroke(K.catmull([[104, 124], [116, 112], [126, 116]], 6), { w: 1.1, seed: 6, raw: true })}" fill="#1B2547"/></svg>` : ''}
</div>`;
}

function psetPage(w, h) {
  const k = w / 136;
  const q = (n, t) => `<div style="display:flex;gap:${3 * k}px;margin-top:${4 * k}px;font:${4.3 * k}px/${5.8 * k}px ${SERIF};color:#2a2a2e"><b>${n}.</b><span>${t}</span></div>`;
  return `<div style="position:absolute;inset:0;background:var(--pdf-page);padding:${10 * k}px;overflow:hidden">
<div style="display:flex;justify-content:space-between;font:600 ${3.6 * k}px Inter;color:#8a8a90;letter-spacing:.05em;text-transform:uppercase"><span>Physics 201</span><span>Due Fri 12 Dec</span></div>
<div style="font:700 ${9 * k}px/${11 * k}px ${SERIF};margin:${4 * k}px 0 ${2 * k}px;color:#111">Problem set 6</div>
<div style="height:${0.6 * k}px;background:#111;margin-bottom:${2 * k}px"></div>
${q(1, 'Two moles of an ideal gas expand isothermally at 300 K until the volume doubles. Find W and Q.')}
${q(2, 'Show that for an adiabat pV<sup>γ</sup> is constant.')}
${q(3, 'A Carnot engine runs between 500 K and 300 K. What is its efficiency? Sketch the cycle.')}
${q(4, 'Explain why no engine can beat the Carnot bound.')}
</div>`;
}

// Markdown note preview. o = { title, lines: [[text, extraStyle], ...] }
function mdPage(w, h, o) {
  const k = w / 136;
  const ln = (t, st = '') => `<div style="font:400 ${4.6 * k}px/${6.6 * k}px Inter;color:var(--label3);${st}">${t}</div>`;
  return `<div${o.dir ? ` dir="${o.dir}" lang="${o.lang || ''}"` : ''} style="position:absolute;inset:0;background:var(--card);padding:${10 * k}px;overflow:hidden">
<div style="font:700 ${8.4 * k}px/${10 * k}px Inter;letter-spacing:-.02em;color:var(--label);margin-bottom:${4 * k}px">${o.title}</div>
${o.lines.map(([t, st]) => ln(t, (st || '').replace(/#0B0B0F/g, 'var(--label)').replace(/#1F5EFF/g, 'var(--tint-text)'))).join('')}</div>`;
}
const MD = {
  thesis: { title: 'Thesis outline', lines: [['1. Introduction', 'font-weight:600;color:#0B0B0F'], ['Why phase noise matters'], ['in small heat engines'], ['2. Background', 'font-weight:600;color:#0B0B0F;margin-top:3px'], ['Stochastic thermodynamics'], ['Carnot bound, finite time'], ['3. Methods', 'font-weight:600;color:#0B0B0F;margin-top:3px'], ['Optical trap setup'], ['Calibration, drift'], ['#thesis', 'color:#1F5EFF;margin-top:3px']] },
  sourdough: { title: 'Sourdough ratios', lines: [['Flour 500 g · 100%'], ['Water 375 g · 75%'], ['Levain 100 g · 20%'], ['Salt 10 g · 2%'], ['Bulk 4 h at 24 °C', 'margin-top:3px'], ['Fold every 30 min'], ['#recipes', 'color:#1F5EFF;margin-top:3px']] },
  // Sample in Arabic (right to left, with an English term inside), for the languages pass.
  arNote: { dir: 'rtl', lang: 'ar', title: 'ملاحظات المحاضرة 14', lines: [['الديناميكا الحرارية', 'font-weight:600;color:#0B0B0F'], ['لا يتجاوز أي محرك'], ['كفاءة Carnot بين خزانين'], ['η = 1 − Tc / Th', 'direction:ltr;text-align:right'], ['للمراجعة', 'font-weight:600;color:#0B0B0F;margin-top:3px'], ['حل Problem set 6'], ['#physics', 'color:#1F5EFF;margin-top:3px']] },
  reading: { title: 'Reading list', lines: [['Feynman, Vol. 1, ch. 39'], ['Callen, Thermodynamics'], ['Seifert 2012, review']] },
  labmeeting: { title: 'Lab meeting 3 Dec', lines: [['Transcript · 42:18', 'color:#6E6E73'], ['Okafor: drift is thermal,'], ['not the laser. Re-run'], ['with the new mount.'], ['Action: book the trap', 'font-weight:600;color:#0B0B0F;margin-top:3px'], ['for Thu and Fri'], ['#thesis', 'color:#1F5EFF;margin-top:3px']] },
};

function epubCover(w, h) {
  const rings = Array.from({ length: 11 }, (_, i) => { const r = 6 + i * 6.2 + (i % 3) * 1.4; return `<ellipse cx="${(50 + Math.sin(i) * 1.2).toFixed(2)}" cy="${(96 + Math.cos(i * 1.7) * 1.5).toFixed(2)}" rx="${(r * 1.05).toFixed(2)}" ry="${(r * 0.92).toFixed(2)}" fill="none" stroke="#D8C38E" stroke-opacity="${(0.55 - i * 0.03).toFixed(2)}" stroke-width="${0.5 + (i % 2) * 0.35}"/>`; }).join('');
  return `<div style="position:absolute;inset:0;background:linear-gradient(160deg,#2C4A36 0%,#1C3326 60%,#142619 100%);overflow:hidden">
<svg viewBox="0 0 100 150" width="100%" height="100%" preserveAspectRatio="xMidYMid slice" style="position:absolute;inset:0" aria-hidden="true">${rings}<path d="M50 96v54" stroke="#D8C38E" stroke-opacity=".5" stroke-width=".6"/></svg>
<div style="position:absolute;left:0;right:0;top:${(h * 0.1).toFixed(1)}px;text-align:center;font:600 ${(w * 0.115).toFixed(1)}px/${(w * 0.13).toFixed(1)}px ${SERIF};letter-spacing:.14em;color:#F3EBD3">THE<br>OVERSTORY</div>
<div style="position:absolute;left:0;right:0;bottom:${(h * 0.07).toFixed(1)}px;text-align:center;font:500 ${(w * 0.062).toFixed(1)}px ${SERIF};letter-spacing:.22em;color:#D8C38E;white-space:nowrap">RICHARD POWERS</div>
<div style="position:absolute;left:0;top:0;bottom:0;width:${(w * 0.05).toFixed(1)}px;background:linear-gradient(90deg,rgba(0,0,0,.25),rgba(255,255,255,.08) 60%,rgba(0,0,0,0))"></div></div>`;
}
// Second ePub cover (Seven Brief Lessons on Physics) for variety.
// Arabic ePub sample (original placeholder book): title and author set right to left.
function epubCoverAr(w, h) {
  return `<div dir="rtl" lang="ar" style="position:absolute;inset:0;background:#1F3A4A;overflow:hidden">
<svg viewBox="0 0 100 150" width="100%" height="100%" preserveAspectRatio="xMidYMid slice" style="position:absolute;inset:0" aria-hidden="true"><path d="M0 104c14-6 24-6 34 0s22 6 34 0 22-6 32 0v46H0z" fill="#2E5568"/><path d="M0 116c14-6 24-6 34 0s22 6 34 0 22-6 32 0" fill="none" stroke="#E9D8A6" stroke-width=".8"/><circle cx="70" cy="62" r="9" fill="#E9D8A6"/><path d="M24 104V70h6v34M22 70h10l-5-7z" fill="#E9D8A6"/></svg>
<div style="position:absolute;left:0;right:0;top:${(h * 0.1).toFixed(1)}px;text-align:center;font:700 ${(w * 0.13).toFixed(1)}px/${(w * 0.2).toFixed(1)}px ${SERIF};color:#F3EBD6">رسائل من<br>البحر</div>
<div style="position:absolute;left:0;right:0;bottom:${(h * 0.07).toFixed(1)}px;text-align:center;font:500 ${(w * 0.08).toFixed(1)}px ${SERIF};color:#E9D8A6">ليلى حداد</div></div>`;
}
function epubCover2(w, h) {
  return `<div style="position:absolute;inset:0;background:#E9E2D3;overflow:hidden">
<svg viewBox="0 0 100 150" width="100%" height="100%" preserveAspectRatio="xMidYMid slice" style="position:absolute;inset:0" aria-hidden="true"><circle cx="50" cy="86" r="30" fill="none" stroke="#B23A2A" stroke-width="1.2"/><circle cx="50" cy="86" r="20" fill="none" stroke="#B23A2A" stroke-width=".6"/><circle cx="72" cy="68" r="3" fill="#1D2A44"/></svg>
<div style="position:absolute;left:0;right:0;top:${(h * 0.09).toFixed(1)}px;text-align:center;font:600 ${(w * 0.1).toFixed(1)}px/${(w * 0.12).toFixed(1)}px ${SERIF};color:#1D2A44">Seven Brief<br>Lessons on Physics</div>
<div style="position:absolute;left:0;right:0;bottom:${(h * 0.07).toFixed(1)}px;text-align:center;font:500 ${(w * 0.06).toFixed(1)}px ${SERIF};letter-spacing:.2em;color:#B23A2A">CARLO ROVELLI</div></div>`;
}

// Notebook cover: colour, spine shade, cream label with handwritten title.
function cover(w, h, color, dark, label, sub) {
  return `<div style="position:absolute;inset:0;background:${color};overflow:hidden">
<div style="position:absolute;inset:0;background:radial-gradient(120% 80% at 20% 0%,rgba(255,255,255,.22),rgba(255,255,255,0) 60%),repeating-linear-gradient(90deg,rgba(0,0,0,.018) 0 1px,rgba(255,255,255,.018) 1px 3px)"></div>
<div style="position:absolute;left:0;top:0;bottom:0;width:${(w * 0.075).toFixed(1)}px;background:linear-gradient(90deg,${dark},rgba(0,0,0,0))"></div>
<div style="position:absolute;right:${(w * 0.13).toFixed(1)}px;top:0;bottom:0;width:${Math.max(3, w * 0.035).toFixed(1)}px;background:${dark};opacity:.55"></div>
<div style="position:absolute;left:${(w * 0.17).toFixed(1)}px;right:${(w * 0.26).toFixed(1)}px;top:${(h * 0.2).toFixed(1)}px;padding:${(w * 0.045).toFixed(1)}px ${(w * 0.06).toFixed(1)}px;background:#FBF8F1;border-radius:${(w * 0.02).toFixed(1)}px;box-shadow:0 .5px 1px rgba(0,0,0,.2)">
<div class="hand" style="font-size:${(w * 0.13).toFixed(1)}px;line-height:1;color:#1B2547;font-weight:600;white-space:nowrap">${label}</div>
<div class="hand" style="font-size:${(w * 0.095).toFixed(1)}px;line-height:1.1;color:#59607A;white-space:nowrap">${sub}</div></div></div>`;
}
const coverFor = (w, h, folderKey, label, sub) => { const f = T.folders[folderKey]; return cover(w, h, f.cover, f.spine, label, sub); };

function journalPage(w, h) {
  const k = w / 150;
  const lines = ['Tue 9 Dec', 'Slept late, but the lab', 'results finally came in.', 'Q3 still bugs me: sign', 'of W in the cycle.', 'Walk before the lecture.', 'Call Mum on Sunday'];
  let rules = ''; for (let i = 0; i < 12; i++) rules += `<div style="position:absolute;left:0;right:0;top:${((30 + i * 14) * k).toFixed(1)}px;height:1px;background:var(--rule-soft)"></div>`;
  return `<div class="page" style="position:absolute;inset:0;overflow:hidden">${rules}
${lines.map((t, i) => `<div class="hand ic-${i === 6 ? 'r' : 'a'}" style="position:absolute;left:${(10 * k).toFixed(1)}px;top:${((16 + i * 14 + (i ? 0 : -2)) * k).toFixed(1)}px;font-size:${((i ? 11.5 : 13) * k).toFixed(1)}px;line-height:${(13 * k).toFixed(1)}px;font-weight:${i ? 500 : 700};transform:rotate(${((i * 37) % 5 - 2) * 0.25}deg);white-space:nowrap">${t}</div>`).join('')}
</div>`;
}

// Light handwritten notebook page preview (scribbles) for small tiles and page thumbnails.
function scribblePage(w, h, o = {}) {
  const seed = o.seed ?? 3; const lh = h / 11; const r = K.rng(seed); const ps = [];
  ps.push(...K.scribbleLine(w * 0.1, lh * 1.6, w * 0.6, lh * 0.55, { seed: seed + 1, w: lh * 0.09 }));
  for (let i = 0; i < (o.lines ?? 7); i++) ps.push(...K.scribbleLine(w * 0.1, lh * (2.8 + i), w * (0.5 + r() * 0.35), lh * 0.42, { seed: seed + 10 + i, w: lh * 0.06 }));
  let rules = ''; for (let i = 2; i < 11; i++) rules += `<path d="M0 ${(lh * i + lh * 0.25).toFixed(1)}H${w}" class="rl"/>`;
  const extra = o.diagram ? `<g transform="translate(${(w * 0.55).toFixed(1)} ${(h * 0.45).toFixed(1)}) scale(${(w / 900).toFixed(3)})">${K.pvDiagram(0, 260, 300, 220, 1.4, { id: 'sp' + seed })}</g>` : '';
  return `<div class="page" style="position:absolute;inset:0"><svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" style="position:absolute;inset:0" aria-hidden="true">${o.ruled === false ? '' : rules}${K.paths(ps, 'a')}${extra}</svg></div>`;
}

function deckTile(w, h, o = {}) {
  const zig = K.stroke([[18, 52], [30, 44], [42, 52], [54, 44]].flatMap((p, i, a) => i < a.length - 1 ? [p, [(p[0] + a[i + 1][0]) / 2, (p[1] + a[i + 1][1]) / 2]] : [p]), { w: 1.5, seed: 3, raw: true, nib: -0.6 });
  const br = K.stroke(K.handLine([30, 44], [30, 32], { seed: 5 }), { w: 1.4, seed: 5 });
  const title = o.title ?? 'Organic chemistry', q = o.q ?? 'Propene + HBr: which product?', due = o.due ?? '23 due';
  return `<div style="position:absolute;inset:0">
<div style="position:absolute;left:12%;right:4%;top:2%;bottom:10%;border-radius:10px;background:var(--card2);transform:rotate(5deg);box-shadow:0 0 0 .5px var(--sep)"></div>
<div style="position:absolute;left:7%;right:8%;top:5%;bottom:8%;border-radius:10px;background:var(--bg2);transform:rotate(-3deg);box-shadow:0 0 0 .5px var(--sep)"></div>
<div style="position:absolute;left:4%;right:10%;top:8%;bottom:4%;border-radius:10px;background:var(--card);box-shadow:0 0 0 .5px var(--sep-strong),0 6px 16px -8px rgba(10,14,30,.3);padding:10px">
<div style="font:600 8px Inter;letter-spacing:.08em;color:var(--label2);text-transform:uppercase">${title}</div>
<div style="font:600 12px/14.5px Inter;letter-spacing:-.2px;margin-top:5px;color:var(--label)">${q}</div>
${o.drawing === false ? '' : `<svg viewBox="0 0 72 60" width="72" height="60" style="position:absolute;right:6px;bottom:0" aria-hidden="true"><path d="${zig}" class="ik-a"/><path d="${br}" class="ik-a"/><text x="25" y="29" font-family="Caveat" font-weight="600" font-size="12" class="ik-a">Br</text></svg>`}
</div>
${due ? `<div class="num" style="position:absolute;right:4px;top:0;height:22px;padding:0 8px;border-radius:11px;background:var(--label);color:var(--bg);font:600 11.5px/22px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:.1px">${due}</div>` : ''}</div>`;
}

function waveBars(n, w, h, o = {}) {
  const r = K.rng(o.seed ?? 42); const bw = w / n; let bars = '';
  for (let i = 0; i < n; i++) {
    const a = 0.18 + Math.abs(Math.sin(i * 0.7) * 0.5 + Math.sin(i * 0.23) * 0.3) * 0.9 + r() * 0.25;
    const bh = Math.max(2, Math.min(1, a) * h);
    const played = i / n < (o.played ?? 0);
    bars.push(`<rect x="${(i * bw).toFixed(1)}" y="${((h - bh) / 2).toFixed(1)}" width="${(bw * (o.fill ?? 0.55)).toFixed(1)}" height="${bh.toFixed(1)}" rx="${(bw * 0.27).toFixed(1)}" style="fill:${played ? 'var(--label)' : 'var(--label4)'}"/>`);
  }
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" aria-hidden="true" style="display:block">${bars.join('')}</svg>`;
}
function recordingTile(w, h, o = {}) {
  return `<div style="position:absolute;inset:0;background:var(--card2)">
<div style="position:absolute;left:14px;right:14px;top:${(h * 0.29).toFixed(1)}px">${waveBars(30, w - 28, h * 0.34, { played: o.played ?? 0.38 })}</div>
<div style="position:absolute;left:12px;bottom:11px;display:flex;align-items:center;gap:7px"><span style="width:26px;height:26px;border-radius:50%;background:var(--label);color:var(--bg);display:flex;align-items:center;justify-content:center">${icon('playFill', 12, { color: 'currentColor' })}</span><span class="num" style="font:600 13px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label)">${o.time ?? '42:18'}</span></div>
<div style="position:absolute;left:12px;top:10px;font:600 9px Inter;letter-spacing:.08em;color:var(--label2);text-transform:uppercase">${o.label ?? 'Transcript'}</div></div>`;
}
function whiteboardTile(w, h) {
  const k = w / 1100;
  return `<div style="position:absolute;inset:0;background:var(--page);background-image:radial-gradient(circle,var(--rule) 1px,transparent 1.3px);background-size:10px 10px"><div style="position:absolute;left:0;top:0;width:1100px;height:700px;transform:scale(${k.toFixed(4)});transform-origin:0 0">${K.whiteboardSketch(1100, 700)}</div>
<div style="position:absolute;right:8%;top:58%;width:28%;height:22%;background:#FFE58A;transform:rotate(3deg);box-shadow:0 2px 4px rgba(0,0,0,.15)"></div></div>`;
}
function scanTile(w, h) {
  return `<div style="position:absolute;inset:0;background:#E6E3DC">
<div style="position:absolute;left:9%;top:7%;right:7%;bottom:6%;background:#FAF8F2;transform:rotate(-2deg);box-shadow:0 2px 6px rgba(0,0,0,.18);padding:10% 9%">
${[70, 90, 82, 94, 60, 88, 76, 40].map((p, i) => `<div style="height:${(h * 0.018).toFixed(1)}px;width:${p}%;background:#3B3F4A;opacity:.55;border-radius:1px;margin-bottom:${(h * 0.035).toFixed(1)}px"></div>`).join('')}
</div><div class="tile-badge" style="left:auto;right:6px;top:auto;bottom:6px">Scan</div></div>`;
}
function slidesTile(w, h) {
  return `<div style="position:absolute;inset:0;background:#0F1730;color:#fff;padding:9% 10%">
<div style="font:700 ${(w * 0.075).toFixed(1)}px/1.15 Inter;letter-spacing:-.02em">Finite-time<br>Carnot engines</div>
<div style="font:500 ${(w * 0.045).toFixed(1)}px Inter;opacity:.7;margin-top:6%">Group meeting · Sam Rivera</div>
<svg viewBox="0 0 100 40" width="60%" style="position:absolute;right:8%;bottom:10%" aria-hidden="true"><path d="M2 36C20 34 26 6 50 6s30 28 48 30" fill="none" stroke="#7DA3FF" stroke-width="2"/></svg></div>`;
}
function folderTile(w, h, colorKey, count) {
  const f = T.folders[colorKey];
  return `<div style="position:absolute;inset:0;display:flex;align-items:flex-end;justify-content:center">
<div style="position:absolute;left:10%;right:10%;top:14%;bottom:18%;background:var(--card);border-radius:6px;transform:rotate(-4deg);box-shadow:0 0 0 .5px var(--sep)"></div>
<div style="position:absolute;left:14%;right:8%;top:10%;bottom:20%;background:var(--card);border-radius:6px;transform:rotate(3deg);box-shadow:0 0 0 .5px var(--sep)"></div>
<svg viewBox="0 0 120 90" width="${w}" height="${(w * 0.75).toFixed(1)}" style="position:relative" aria-hidden="true"><path d="M4 14a6 6 0 0 1 6-6h30l9 9h61a6 6 0 0 1 6 6v57a6 6 0 0 1-6 6H10a6 6 0 0 1-6-6z" fill="${f.dot}"/><path d="M4 30a6 6 0 0 1 6-6h100a6 6 0 0 1 6 6v50a6 6 0 0 1-6 6H10a6 6 0 0 1-6-6z" fill="${f.dot}" style="filter:brightness(1.08)"/><text class="lat-only" x="12" y="76" direction="ltr" font-family="Inter Tight" font-weight="600" font-size="11" fill="rgba(255,255,255,.92)">${count} items</text><text class="ar-only" x="108" y="76" direction="rtl" font-family="Inter Tight" font-weight="600" font-size="11.5" fill="rgba(255,255,255,.92)">${AR.plural(count + ' عناصر')}</text></svg></div>`;
}

// Frame + label around tile content. o: { cell, boxH, r, bare, badge, sel, href, aria, onClick (hole name) }
function tile(w, h, inner, o = {}) {
  return `<div class="tile" style="width:${w}px;height:${h}px;border-radius:${o.r ?? 7}px;${o.bare ? 'box-shadow:none;background:transparent;overflow:visible' : ''}">${inner}${o.badge ? `<span class="tile-badge">${o.badge}</span>` : ''}${o.sel ? `<span class="tile-check">${icon('check', 14, { sw: 2.6 })}</span>` : ''}</div>`;
}
function tileCell(w, h, inner, title, meta, o = {}) {
  const tag = o.href ? 'a' : (o.onClick ? 'button' : 'div');
  const attrs = (o.href ? ` href="${o.href}"` : '') + (o.onClick ? ` onClick="{{ ${o.onClick} }}"` : '') + (tag !== 'div' ? ` aria-label="${o.aria || title + ', ' + meta}"` : '') + (o.onContext ? ` onContextMenu="{{ ${o.onContext} }}"` : '');
  return `<${tag} class="tile-cell${o.sel ? ' sel' : ''}${o.cls ? ' ' + o.cls : ''}"${attrs} style="width:${o.cell ?? w}px">
<div class="tile-box" style="height:${o.boxH ?? h}px;justify-content:${o.center ? 'center' : 'flex-start'}">${tile(w, h, inner, o)}</div>
<div class="tile-label"><div class="tile-title">${title}</div><div class="tile-meta">${meta}</div></div></${tag}>`;
}

module.exports = { epubCoverAr, scaled, pdfPage, psetPage, mdPage, MD, epubCover, epubCover2, cover, coverFor, journalPage, scribblePage, deckTile, waveBars, recordingTile, whiteboardTile, scanTile, slidesTile, folderTile, tile, tileCell, SERIF };
