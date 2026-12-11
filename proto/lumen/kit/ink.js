// Lumen ink: pressure-like filled strokes, handwriting helpers, ready-made pages and INK_LOGIC
// (drawable surfaces for DCLogic classes). Colours are theme-aware CSS classes: ik-<id> for SVG fill,
// ic-<id> for handwriting text colour (see tokens.ink). Highlighter paths use hl-<id> + hlr.
'use strict';
const TK = require('./tokens');

// ---------- deterministic randomness and geometry ----------
function rng(seed) {
  let s = seed >>> 0 || 1;
  return () => { s ^= s << 13; s >>>= 0; s ^= s >> 17; s ^= s << 5; s >>>= 0; return (s % 100000) / 100000; };
}
const f1 = (n) => (Math.round(n * 10) / 10).toString();

function catmull(pts, seg = 10) {
  if (pts.length < 3) {
    const out = []; const [a, b] = pts;
    for (let i = 0; i <= seg; i++) out.push([a[0] + (b[0] - a[0]) * i / seg, a[1] + (b[1] - a[1]) * i / seg]);
    return out;
  }
  const out = []; const P = [pts[0], ...pts, pts[pts.length - 1]];
  for (let i = 1; i < P.length - 2; i++) {
    const [p0, p1, p2, p3] = [P[i - 1], P[i], P[i + 1], P[i + 2]];
    for (let j = 0; j < seg; j++) {
      const t = j / seg, t2 = t * t, t3 = t2 * t;
      out.push([
        0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3),
        0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3),
      ]);
    }
  }
  out.push(pts[pts.length - 1]);
  return out;
}
const smooth01 = (e0, e1, x) => { const t = Math.min(1, Math.max(0, (x - e0) / (e1 - e0))); return t * t * (3 - 2 * t); };

// Filled outline of a pressure-varying stroke (round-2 generator, unchanged).
// o: w, taperStart, taperEnd, nib (rad), nibMin, seed, raw (skip smoothing), seg.
function stroke(pts, o = {}) {
  const w = o.w ?? 2, ts = o.taperStart ?? 0.12, te = o.taperEnd ?? 0.22, nib = o.nib, nibMin = o.nibMin ?? 0.38;
  const r = rng(o.seed ?? 7), phase = r() * 6.28, freq = 1.5 + r() * 2;
  const P = o.raw ? pts : catmull(pts, o.seg ?? 10);
  const n = P.length; if (n < 2) return '';
  const len = [0];
  for (let i = 1; i < n; i++) len.push(len[i - 1] + Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]));
  const L = len[n - 1] || 1; const left = [], right = []; let lastW = w;
  for (let i = 0; i < n; i++) {
    const a = P[Math.max(0, i - 1)], b = P[Math.min(n - 1, i + 1)];
    let dx = b[0] - a[0], dy = b[1] - a[1]; const dl = Math.hypot(dx, dy) || 1; dx /= dl; dy /= dl;
    const t = len[i] / L;
    const taper = 0.28 + 0.72 * smooth01(0, ts, t) * (1 - smooth01(1 - te, 1, t));
    const press = 0.86 + 0.14 * Math.sin(t * Math.PI * freq + phase);
    let nibF = 1; if (nib !== undefined) nibF = nibMin + (1 - nibMin) * Math.abs(Math.sin(Math.atan2(dy, dx) - nib));
    let ww = w * taper * press * nibF; ww = lastW + (ww - lastW) * 0.55; lastW = ww;
    const hw = ww / 2;
    left.push([P[i][0] - dy * hw, P[i][1] + dx * hw]); right.push([P[i][0] + dy * hw, P[i][1] - dx * hw]);
  }
  const pt = (p) => f1(p[0]) + ' ' + f1(p[1]);
  let d = 'M' + pt(left[0]); for (let i = 1; i < n; i++) d += 'L' + pt(left[i]);
  const e = P[n - 1], er = Math.hypot(left[n - 1][0] - e[0], left[n - 1][1] - e[1]);
  d += 'A' + f1(er) + ' ' + f1(er) + ' 0 0 1 ' + pt(right[n - 1]);
  for (let i = n - 2; i >= 0; i--) d += 'L' + pt(right[i]);
  const s = P[0], sr = Math.hypot(right[0][0] - s[0], right[0][1] - s[1]);
  d += 'A' + f1(sr) + ' ' + f1(sr) + ' 0 0 1 ' + pt(left[0]) + 'Z';
  return d;
}
function handLine(a, b, o = {}) {
  const r = rng(o.seed ?? 3), bow = o.bow ?? 1.2, k = o.k ?? 6; const pts = [];
  const dx = b[0] - a[0], dy = b[1] - a[1], L = Math.hypot(dx, dy), nx = -dy / L, ny = dx / L;
  for (let i = 0; i <= k; i++) { const t = i / k, off = Math.sin(t * Math.PI) * bow + (r() - 0.5) * (o.wob ?? 0.5); pts.push([a[0] + dx * t + nx * off, a[1] + dy * t + ny * off]); }
  return pts;
}
function handLoop(cx, cy, rx, ry, o = {}) {
  const r = rng(o.seed ?? 11), start = o.start ?? -2.4, turn = o.turn ?? (Math.PI * 2 + 0.55), k = o.k ?? 16; const pts = [];
  for (let i = 0; i <= k; i++) { const t = i / k, a = start + turn * t, grow = 1 + (t - 0.5) * (o.spiral ?? 0.12) + (r() - 0.5) * 0.04; pts.push([cx + Math.cos(a) * rx * grow, cy + Math.sin(a) * ry * grow + (o.tilt ?? 0) * Math.cos(a) * rx]); }
  return pts;
}
function arrowHead(tip, ang, size = 9, spread = 0.5) {
  const a1 = ang + Math.PI - spread, a2 = ang + Math.PI + spread;
  return [
    [[tip[0] + Math.cos(a1) * size, tip[1] + Math.sin(a1) * size], [tip[0] + Math.cos(a1) * size * 0.45, tip[1] + Math.sin(a1) * size * 0.45 + 0.3], tip],
    [tip, [tip[0] + Math.cos(a2) * size * 0.5, tip[1] + Math.sin(a2) * size * 0.5 - 0.3], [tip[0] + Math.cos(a2) * size * 1.05, tip[1] + Math.sin(a2) * size * 1.05]],
  ];
}
function scribbleLine(x, y, width, h, o = {}) {
  const r = rng(o.seed ?? 5); const paths = []; let cx = x;
  while (cx < x + width - h) {
    const letters = 2 + Math.floor(r() * 6); const ww = Math.min(letters * h * 0.62, x + width - cx); const pts = [];
    const steps = Math.max(3, Math.round(ww / (h * 0.31)));
    for (let i = 0; i <= steps; i++) {
      const t = i / steps, px = cx + ww * t, up = i % 2 === 1;
      let py = up ? y - h * (0.55 + r() * 0.25) : y - r() * h * 0.08;
      if (up && r() < 0.16) py = y - h * (1.15 + r() * 0.25);
      if (!up && r() < 0.08) py = y + h * 0.45;
      pts.push([px + (r() - 0.5) * h * 0.15, py]);
    }
    paths.push(stroke(pts, { w: o.w ?? h * 0.16, seed: Math.floor(r() * 999), seg: 5, taperStart: 0.06, taperEnd: 0.12 }));
    cx += ww + h * (0.45 + r() * 0.35);
  }
  return paths;
}
function highlight(x, y, w, h, o = {}) {
  const r = rng(o.seed ?? 9); const top = [], bot = []; const k = Math.max(4, Math.round(w / 40));
  for (let i = 0; i <= k; i++) {
    const t = i / k;
    top.push([x + w * t, y + (r() - 0.5) * h * 0.12 + Math.sin(t * 3) * h * 0.05]);
    bot.push([x + w * t + h * 0.12, y + h + (r() - 0.5) * h * 0.12 + Math.sin(t * 3) * h * 0.05]);
  }
  const pt = (p) => f1(p[0]) + ' ' + f1(p[1]);
  let d = 'M' + pt(top[0]); for (let i = 1; i < top.length; i++) d += 'L' + pt(top[i]);
  const e1 = top[top.length - 1], e2 = bot[bot.length - 1];
  d += `Q${f1(e1[0] + h * 0.28)} ${f1((e1[1] + e2[1]) / 2 + h * 0.1)} ${pt(e2)}`;
  for (let i = bot.length - 2; i >= 0; i--) d += 'L' + pt(bot[i]);
  d += `Q${f1(top[0][0] - h * 0.22)} ${f1((top[0][1] + bot[0][1]) / 2 - h * 0.1)} ${pt(top[0])}Z`;
  return d;
}

// Hand-built ink glyphs for maths (Caveat lacks Greek).
const G = {
  d: [[[0.62, 0.55], [0.45, 0.44], [0.22, 0.52], [0.14, 0.78], [0.28, 0.98], [0.5, 0.9], [0.62, 0.62]], [[0.7, 0.0], [0.66, 0.4], [0.64, 0.8], [0.68, 1.0], [0.78, 0.95]]],
  U: [[[0.12, 0.08], [0.12, 0.6], [0.2, 0.92], [0.45, 1.0], [0.7, 0.9], [0.8, 0.55], [0.82, 0.05]]],
  eq: [[[0.1, 0.52], [0.85, 0.5]], [[0.12, 0.78], [0.88, 0.76]]],
  delta: [[[0.7, 0.08], [0.45, 0.02], [0.3, 0.12], [0.38, 0.3], [0.62, 0.45], [0.75, 0.7], [0.62, 0.96], [0.36, 0.98], [0.2, 0.78], [0.32, 0.52], [0.55, 0.42]]],
  Q: [[[0.5, 0.05], [0.2, 0.15], [0.08, 0.5], [0.2, 0.88], [0.5, 0.98], [0.8, 0.85], [0.9, 0.5], [0.78, 0.15], [0.48, 0.05]], [[0.55, 0.72], [0.75, 0.9], [0.98, 1.08]]],
  minus: [[[0.12, 0.62], [0.86, 0.6]]],
  W: [[[0.02, 0.06], [0.2, 0.98], [0.45, 0.35], [0.66, 0.98], [0.92, 0.04]]],
  Delta: [[[0.48, 0.04], [0.12, 0.96], [0.86, 0.97], [0.5, 0.06]]],
  eta: [[[0.08, 0.5], [0.18, 0.45], [0.22, 1.0]], [[0.22, 0.75], [0.3, 0.52], [0.5, 0.45], [0.66, 0.55], [0.66, 0.9], [0.64, 1.35]]],
  int: [[[0.72, 0.02], [0.58, -0.04], [0.46, 0.12], [0.42, 0.6], [0.36, 1.12], [0.22, 1.24], [0.08, 1.16]]],
  gamma: [[[0.04, 0.5], [0.2, 0.44], [0.36, 0.7], [0.5, 1.2], [0.44, 1.38], [0.4, 1.22], [0.56, 0.86], [0.8, 0.46]]],
  p: [[[0.2, 0.45], [0.18, 1.4]], [[0.2, 0.55], [0.4, 0.44], [0.62, 0.5], [0.7, 0.72], [0.56, 0.96], [0.3, 0.98], [0.2, 0.86]]],
  V: [[[0.04, 0.06], [0.42, 0.98], [0.86, 0.04]]],
};
const SHARP = { Delta: 1, W: 1, V: 1 };
const GW = { d: 0.78, U: 0.92, eq: 0.95, delta: 0.82, Q: 1.0, minus: 0.95, W: 1.05, Delta: 0.95, eta: 0.78, int: 0.62, gamma: 0.8, p: 0.74, V: 0.9 };
function inkGlyphs(seq, x, y, h, o = {}) {
  const r = rng(o.seed ?? 21); const out = []; let cx = x;
  for (const g of seq) {
    if (g === ' ') { cx += h * 0.32; continue; }
    const gw = GW[g] * h, rot = (r() - 0.5) * 0.06, dy = (r() - 0.5) * h * 0.05;
    for (const pl of G[g]) {
      const pts = pl.map(([px, py]) => { const X = px * gw, Y = (py - 1) * h; return [cx + X * Math.cos(rot) - Y * Math.sin(rot) + Y * -0.12, y + dy + X * Math.sin(rot) + Y * Math.cos(rot)]; });
      let P2 = pts;
      if (SHARP[g]) { P2 = []; for (let i = 0; i < pts.length - 1; i++) for (let j = 0; j < 6; j++) P2.push([pts[i][0] + (pts[i + 1][0] - pts[i][0]) * j / 6, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * j / 6]); P2.push(pts[pts.length - 1]); }
      out.push(stroke(P2, { w: o.w ?? h * 0.09, nib: o.nib ?? -0.6, nibMin: 0.45, seed: Math.floor(r() * 999), seg: 8, raw: !!SHARP[g] }));
    }
    cx += gw + h * 0.1;
  }
  return { paths: out, end: cx };
}

// ---------- markup helpers (theme-aware) ----------
const P = (d, c = 'a') => `<path d="${d}" class="ik-${c}"/>`;
const paths = (arr, c = 'a') => arr.map((d) => P(d, c)).join('');
let seedC = 100; const nextSeed = () => (seedC += 37);

function glyphs(seq, fs, c = 'a', k = 0.56) {
  const h = fs * k; const H = Math.round(h * 1.55), base = h * 1.18;
  const g = inkGlyphs(seq, 2, base, h, { seed: nextSeed(), w: fs * 0.07 });
  const W = Math.ceil(g.end - h * 0.1 + 3);
  return `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" style="vertical-align:${-Math.round(H - base - fs * 0.02)}px;margin:0 ${f1(-fs * 0.05)}px 0 ${f1(fs * 0.04)}px;overflow:visible" aria-hidden="true">${paths(g.paths, c)}</svg>`;
}
function arrow(w, fs, c = 'a') {
  const H = Math.round(fs * 0.6), y = H * 0.55; const s = nextSeed();
  const body = stroke(handLine([3, y + 1], [w - 4, y - 1], { bow: -1, seed: s }), { w: fs * 0.07, seed: s });
  const heads = arrowHead([w - 3, y - 1], -0.03, fs * 0.26, 0.55).map((p) => stroke(p, { w: fs * 0.065, seed: s + 1, taperStart: 0.05 }));
  return `<svg width="${w}" height="${H}" viewBox="0 0 ${w} ${H}" style="vertical-align:${Math.round(fs * 0.02)}px;margin:0 ${f1(fs * 0.12)}px" aria-hidden="true">${paths([body, ...heads], c)}</svg>`;
}
// Highlighter behind a span (under the ink).
function hl(inner, c = 'y') {
  const d = highlight(2, 4, 196, 30, { seed: nextSeed() });
  return `<span style="position:relative;display:inline-block;isolation:isolate">` +
    `<svg viewBox="0 0 200 38" preserveAspectRatio="none" style="position:absolute;left:-8px;right:-10px;top:12%;width:calc(100% + 18px);height:84%;z-index:-1" aria-hidden="true"><path d="${d}" class="hl-${c} hlr"/></svg>${inner}</span>`;
}
function circled(inner, c = 'r') {
  const pts = handLoop(50, 20, 46, 17, { seed: nextSeed(), start: -2.7, turn: Math.PI * 2 + 0.7, spiral: 0.1, k: 18 });
  const d = stroke(pts, { w: 2.0, seed: nextSeed(), taperStart: 0.08, taperEnd: 0.18 });
  return `<span style="position:relative;display:inline-block">` +
    `<svg viewBox="0 0 100 40" preserveAspectRatio="none" style="position:absolute;left:-12px;top:-2px;width:calc(100% + 24px);height:calc(100% + 6px);overflow:visible" aria-hidden="true"><path d="${d}" class="ik-${c}"/></svg>${inner}</span>`;
}
// One handwritten line, absolutely positioned at a baseline, with a slight rotation.
function line(x, baseline, fs, html, o = {}) {
  const rot = o.rot ?? 0, c = o.color ?? 'a', w = o.weight ?? 500;
  return `<div class="hand ic-${c}" style="position:absolute;left:${f1(x)}px;top:${f1(baseline - fs * 0.92)}px;font-size:${fs}px;line-height:${f1(fs * 1.1)}px;font-weight:${w};white-space:nowrap;transform:rotate(${rot}deg);transform-origin:0 70%;letter-spacing:${o.ls ?? 0.1}px">${html}</div>`;
}
// Handwritten paragraph lines in a flow (for cards, Today, Markdown ink blocks).
function handLines(list, o = {}) {
  const fs = o.size ?? 22, lh = o.lineHeight ?? 30;
  return list.map((t, i) => { const item = typeof t === 'string' ? { t } : t; return `<div class="hand ic-${item.c || o.color || 'a'}" style="font-size:${fs}px;line-height:${lh}px;height:${lh}px;white-space:nowrap;transform:rotate(${item.rot ?? [-0.4, 0.2, -0.3, 0.3, -0.2][i % 5]}deg);transform-origin:0 70%">${item.t}</div>`; }).join('');
}
function svg(w, h, inner, o = {}) { return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" style="position:absolute;left:${o.x ?? 0}px;top:${o.y ?? 0}px;overflow:visible${o.style ? ';' + o.style : ''}" aria-hidden="true">${inner}</svg>`; }

// ---------- drawings ----------
// P-V diagram (Carnot-like cycle). ox,oy origin (bottom-left), W,H size, s stroke scale.
function pvDiagram(ox, oy, W, H, s = 1, o = {}) {
  const out = [];
  const ink = (pts, w, seed, extra = {}) => out.push([stroke(pts, { w: w * s, seed, ...extra }), 'a']);
  const red = (pts, w, seed, extra = {}) => out.push([stroke(pts, { w: w * s, seed, ...extra }), 'r']);
  const X = (v) => ox + v * W, Y = (p) => oy - p * H;
  ink(handLine([ox, oy + 4 * s], [ox + 1.5 * s, oy - H - 18 * s], { bow: 1.2 * s, seed: 41 }), 2.4, 41, { nib: -0.6 });
  ink(handLine([ox - 4 * s, oy], [ox + W + 22 * s, oy - 2 * s], { bow: -1.4 * s, seed: 42 }), 2.4, 42, { nib: -0.6 });
  arrowHead([ox + 1.5 * s, oy - H - 18 * s], -Math.PI / 2, 11 * s, 0.5).forEach((p, i) => ink(p, 2.2, 43 + i, { taperStart: 0.05 }));
  arrowHead([ox + W + 22 * s, oy - 2 * s], 0, 11 * s, 0.5).forEach((p, i) => ink(p, 2.2, 45 + i, { taperStart: 0.05 }));
  const g = 2.4; const A = [0.14, 0.9], B = [0.42, 0.9 * 0.14 / 0.42];
  const kBC = B[1] * Math.pow(B[0], g), C = [0.92, kBC / Math.pow(0.92, g)];
  const kCD = C[0] * C[1], kDA = A[1] * Math.pow(A[0], g);
  const VD = Math.pow(kDA / kCD, 1 / (g - 1)), D = [VD, kCD / VD];
  const curve = (v0, v1, f, n = 9) => { const r = []; for (let i = 0; i <= n; i++) { const v = v0 + (v1 - v0) * i / n; r.push([X(v), Y(f(v))]); } return r; };
  const AB = curve(A[0], B[0], (v) => A[0] * A[1] / v), BC = curve(B[0], C[0], (v) => kBC / Math.pow(v, g));
  const CD = curve(C[0], D[0], (v) => kCD / v), DA = curve(D[0], A[0], (v) => kDA / Math.pow(v, g));
  const poly = [...AB, ...BC, ...CD, ...DA].map((p) => p.map((n) => f1(n)).join(',')).join(' ');
  const hatch = [];
  for (let i = -6; i < 16; i++) { const x0 = X(0.1) + i * 15 * s; hatch.push(stroke(handLine([x0, Y(0.95)], [x0 + 150 * s, Y(0.05)], { bow: 0.6, seed: 70 + i }), { w: 1.0 * s, seed: 70 + i, taperStart: 0.2, taperEnd: 0.3 })); }
  ink(AB, 2.6, 51, { nib: -0.6 }); ink(BC, 2.4, 52, { nib: -0.6 }); ink(CD, 2.6, 53, { nib: -0.6 }); ink(DA, 2.4, 54, { nib: -0.6 });
  const mid = (arr, f = 0.5) => { const i = Math.max(1, Math.min(arr.length - 2, Math.round(arr.length * f))); const a = arr[i - 1], b = arr[i + 1]; return [arr[i], Math.atan2(b[1] - a[1], b[0] - a[0])]; };
  [[AB, 0.5], [BC, 0.25], [CD, 0.55], [DA, 0.5]].forEach(([arr, f], k) => { const [pt, ang] = mid(arr, f); arrowHead(pt, ang, 9 * s, 0.55).forEach((p, j) => red(p, 2.1, 60 + k * 2 + j, { taperStart: 0.05 })); });
  const dots = [A, B, C, D].map(([v, p]) => `<circle cx="${f1(X(v))}" cy="${f1(Y(p))}" r="${f1(3.2 * s)}" class="ik-a"/>`).join('');
  const lbl = (t, x, y, fs, c = 'a') => `<text x="${f1(x)}" y="${f1(y)}" font-family="Caveat" font-weight="600" font-size="${f1(fs * s)}" class="ik-${c}">${t}</text>`;
  const mAB = AB[4], mCD = CD[5];
  const labels = [
    lbl('P', ox - 26 * s, oy - H - 6 * s, 30), lbl('V', ox + W + 10 * s, oy + 30 * s, 30),
    lbl('A', X(A[0]) - 24 * s, Y(A[1]) + 4 * s, 26), lbl('B', X(B[0]) + 10 * s, Y(B[1]) - 6 * s, 26),
    lbl('C', X(C[0]) + 6 * s, Y(C[1]) - 10 * s, 26), lbl('D', X(D[0]) - 26 * s, Y(D[1]) + 16 * s, 26),
    lbl('T', mAB[0] + 10 * s, mAB[1] - 6 * s, 24, 'r'), lbl('h', mAB[0] + 22 * s, mAB[1], 17, 'r'),
    lbl('T', mCD[0] - 4 * s, mCD[1] + 28 * s, 24, 'r'), lbl('c', mCD[0] + 8 * s, mCD[1] + 34 * s, 17, 'r'),
    lbl('W', X(0.245), Y(0.27), 30),
  ].join('');
  const clipId = 'cyc' + (o.id || 'a');
  return `<defs><clipPath id="${clipId}"><polygon points="${poly}"/></clipPath></defs>` +
    `<g clip-path="url(#${clipId})" opacity=".55">${paths(hatch, 'a')}</g>${out.map(([d, c]) => P(d, c)).join('')}${dots}${labels}`;
}

// Piston and cylinder sketch (Lecture 14, page 1). x,y top-left, s scale.
function pistonSketch(x, y, s = 1) {
  const o = []; const A = (pts, w, seed, c = 'a', ex = {}) => o.push(P(stroke(pts, { w: w * s, seed, nib: -0.6, ...ex }), c));
  const X = (v) => x + v * s, Y = (v) => y + v * s;
  A(handLine([X(20), Y(40)], [X(22), Y(230)], { bow: 1, seed: 1 }), 2.6, 1);
  A(handLine([X(22), Y(230)], [X(200), Y(228)], { bow: -1, seed: 2 }), 2.6, 2);
  A(handLine([X(200), Y(228)], [X(198), Y(40)], { bow: 1, seed: 3 }), 2.6, 3);
  A(handLine([X(26), Y(104)], [X(194), Y(102)], { bow: 0.5, seed: 4 }), 6.5, 4, 'a', { nib: undefined, taperStart: 0.03, taperEnd: 0.03 });
  A(handLine([X(110), Y(102)], [X(111), Y(18)], { bow: 0.4, seed: 5 }), 2.4, 5);
  A(handLine([X(96), Y(18)], [X(126), Y(17)], { bow: 0, seed: 6 }), 2.6, 6);
  const r = rng(9); for (let i = 0; i < 16; i++) { const cx = X(40 + r() * 140), cy = Y(122 + r() * 92); o.push(`<circle cx="${f1(cx)}" cy="${f1(cy)}" r="${f1(2.6 * s)}" class="ik-a"/>`); if (i % 3 === 0) A(handLine([cx, cy], [cx + (r() - 0.5) * 22 * s, cy + (r() - 0.5) * 16 * s], { seed: 20 + i, bow: 0.2 }), 1.2, 20 + i); }
  // heat in: wavy red arrow from below
  A(catmull([[X(110), Y(300)], [X(100), Y(284)], [X(120), Y(268)], [X(104), Y(252)], [X(112), Y(238)]], 6), 2.1, 31, 'r', { raw: true, nib: undefined });
  arrowHead([X(112), Y(238)], -Math.PI / 2 + 0.3, 10 * s, 0.5).forEach((p, i) => A(p, 2, 33 + i, 'r', { taperStart: 0.05, nib: undefined }));
  // work out: arrow up from rod
  A(handLine([X(146), Y(30)], [X(146), Y(-24)], { seed: 35, bow: 0.6 }), 2.1, 35, 'r', { nib: undefined });
  arrowHead([X(146), Y(-24)], -Math.PI / 2, 10 * s, 0.5).forEach((p, i) => A(p, 2, 36 + i, 'r', { taperStart: 0.05, nib: undefined }));
  const t = (txt, tx, ty, fs, c = 'a') => `<text x="${f1(X(tx))}" y="${f1(Y(ty))}" font-family="Caveat" font-weight="600" font-size="${f1(fs * s)}" class="ik-${c}">${txt}</text>`;
  return o.join('') + t('piston', 214, 108, 24) + t('gas: p, V, T', 214, 176, 24) + t('Q in', 124, 300, 24, 'r') + t('W out', 156, -8, 24, 'r') + t('system', 60, 70, 20, 'm');
}

// Isobaric p-V graph with the work area shaded (Lecture 14, page 2).
function isobarGraph(ox, oy, W, H, s = 1) {
  const o = []; const A = (pts, w, seed, c = 'a', ex = {}) => o.push(P(stroke(pts, { w: w * s, seed, ...ex }), c));
  A(handLine([ox, oy + 4], [ox + 1, oy - H - 14 * s], { bow: 1, seed: 81 }), 2.4, 81, 'a', { nib: -0.6 });
  A(handLine([ox - 4, oy], [ox + W + 16 * s, oy - 1], { bow: -1, seed: 82 }), 2.4, 82, 'a', { nib: -0.6 });
  arrowHead([ox + 1, oy - H - 14 * s], -Math.PI / 2, 10 * s).forEach((p, i) => A(p, 2.1, 83 + i, 'a', { taperStart: 0.05 }));
  arrowHead([ox + W + 16 * s, oy - 1], 0, 10 * s).forEach((p, i) => A(p, 2.1, 85 + i, 'a', { taperStart: 0.05 }));
  const x1 = ox + W * 0.22, x2 = ox + W * 0.82, yp = oy - H * 0.62;
  const hatch = []; for (let i = 0; i < 14; i++) { const x0 = x1 + i * (x2 - x1) / 13; hatch.push(stroke(handLine([x0 - 6, oy - 2], [x0 + 10, yp + 4], { seed: 90 + i, bow: 0.3 }), { w: 1.1 * s, seed: 90 + i })); }
  o.push(`<g opacity=".55">${paths(hatch, 'a')}</g>`);
  A(handLine([x1, yp], [x2, yp + 1], { bow: 0.6, seed: 87 }), 2.8, 87, 'a', { nib: -0.6 });
  [[x1, yp], [x2, yp + 1]].forEach(([cx, cy]) => o.push(`<circle cx="${f1(cx)}" cy="${f1(cy)}" r="${f1(3 * s)}" class="ik-a"/>`));
  arrowHead([(x1 + x2) / 2 + 8, yp + 0.5], 0, 9 * s).forEach((p, i) => A(p, 2, 88 + i, 'r', { taperStart: 0.05 }));
  [[x1, 'V1'], [x2, 'V2']].forEach(([vx, t], i) => { A(handLine([vx, yp + 8], [vx, oy - 4], { seed: 95 + i, bow: 0.2 }), 1.1, 95 + i, 'm'); o.push(`<text x="${f1(vx - 10 * s)}" y="${f1(oy + 26 * s)}" font-family="Caveat" font-weight="600" font-size="${f1(22 * s)}" class="ik-a">${t}</text>`); });
  o.push(`<text x="${f1(ox - 24 * s)}" y="${f1(oy - H - 4 * s)}" font-family="Caveat" font-weight="600" font-size="${f1(28 * s)}" class="ik-a">p</text>`);
  o.push(`<text x="${f1(ox + W + 10 * s)}" y="${f1(oy + 28 * s)}" font-family="Caveat" font-weight="600" font-size="${f1(28 * s)}" class="ik-a">V</text>`);
  o.push(`<text x="${f1(ox - 30 * s)}" y="${f1(yp + 8 * s)}" font-family="Caveat" font-weight="600" font-size="${f1(22 * s)}" class="ik-a">p0</text>`);
  o.push(`<text x="${f1((x1 + x2) / 2 - 46 * s)}" y="${f1(oy - H * 0.26)}" font-family="Caveat" font-weight="700" font-size="${f1(26 * s)}" class="ik-r">W = p0 ΔV</text>`);
  return o.join('');
}

// Markovnikov card drawing (Study): propene + HBr -> 2-bromopropane. Returns a 336x124 block.
// Handwritten chemistry is ink: its labels keep their place next to the strokes in every language (no-mirror).
function chemMarkovnikov(scale = 1) {
  const o = []; const add = (d, c = 'a') => o.push(P(d, c));
  const seg = (a, b, s, w = 2.2) => add(stroke(handLine(a, b, { seed: s, bow: 0.5, wob: 0.4, k: 4 }), { w, seed: s, nib: -0.6, nibMin: 0.55, taperStart: 0.08, taperEnd: 0.12 }));
  seg([14, 92], [42, 74], 1); seg([42, 74], [70, 92], 2); seg([46, 81], [68, 95], 3, 1.9);
  add(stroke(handLine([138, 84], [184, 83], { seed: 7, bow: -0.6 }), { w: 2, seed: 7 }));
  arrowHead([184, 83], 0, 9, 0.5).forEach((p, i) => add(stroke(p, { w: 2, seed: 8 + i, taperStart: 0.05 })));
  seg([200, 96], [230, 78], 11); seg([230, 78], [260, 96], 12); seg([230, 78], [230, 46], 13);
  add(stroke(catmull([[288, 70], [268, 66], [242, 76]], 8), { w: 1.8, seed: 21, raw: true }), 'r');
  arrowHead([242, 76], Math.PI * 0.9, 8, 0.5).forEach((p, i) => add(stroke(p, { w: 1.8, seed: 22 + i, taperStart: 0.05 }), 'r'));
  return `<div class="no-mirror" style="position:relative;width:336px;height:124px;transform:scale(${scale});transform-origin:0 0">
<svg width="336" height="124" viewBox="0 0 336 124" style="position:absolute;inset:0" aria-hidden="true">${o.join('')}</svg>
<div class="hand ic-a" style="position:absolute;left:80px;top:66px;font-size:24px;font-weight:600">+ HBr</div>
<div class="hand ic-a" style="position:absolute;left:216px;top:10px;font-size:24px;font-weight:600">Br</div>
<div class="hand ic-r" style="position:absolute;left:292px;top:44px;font-size:20px;line-height:19px;transform:rotate(-4deg)">2°<br>C</div>
<div class="hand ic-m" style="position:absolute;left:192px;top:100px;font-size:19px;transform:rotate(-1deg)">H goes to the end C</div></div>`;
}
// Benzene ring card drawing (Study, card 8). 200x140.
function chemBenzene() {
  const o = []; const cx = 70, cy = 70, r = 46;
  const pts = Array.from({ length: 7 }, (_, i) => [cx + Math.cos(Math.PI / 6 + i * Math.PI / 3) * r, cy + Math.sin(Math.PI / 6 + i * Math.PI / 3) * r]);
  for (let i = 0; i < 6; i++) o.push(P(stroke(handLine(pts[i], pts[i + 1], { seed: 40 + i, bow: 0.5, k: 4 }), { w: 2.2, seed: 40 + i, nib: -0.6, nibMin: 0.55, taperStart: 0.06, taperEnd: 0.1 })));
  o.push(P(stroke(handLoop(cx, cy, 27, 27, { seed: 50, start: -1.2, turn: Math.PI * 2 + 0.3, k: 18 }), { w: 1.9, seed: 50 })));
  o.push(P(stroke(handLine([cx + r * 0.87 + 4, cy - r * 0.5 - 2], [cx + r * 0.87 + 30, cy - r * 0.5 - 16], { seed: 52 }), { w: 2, seed: 52, nib: -0.6 })));
  return `<div class="no-mirror" style="position:relative;width:220px;height:140px"><svg width="220" height="140" viewBox="0 0 220 140" style="position:absolute;inset:0" aria-hidden="true">${o.join('')}</svg>
<div class="hand ic-a" style="position:absolute;left:150px;top:4px;font-size:22px;font-weight:600">CH3</div>
<div class="hand ic-r" style="position:absolute;left:132px;top:84px;font-size:19px;line-height:20px;transform:rotate(-3deg)">toluene:<br>ring stays intact</div></div>`;
}

// Brand mark inside .sb-mark: the Lumen Arch app icon (kit/brand.js). size is kept for old call sites; the
// icon fills its .sb-mark tile. opts.current shows the icon picked in Settings > Appearance > App Icon.
function brandStroke(size = 18, opts = {}) {
  const B = require('./brand');
  return opts.current ? B.currentIcon() : B.iconArt('arch');
}

// ---------- Lecture 14 pages ----------
const DEV = {
  ipad: { W: 1180, H: 820, RULE: 36, R0: 206, F: 31, TF: 52, X: 86 },
  iphone: { W: 402, H: 874, RULE: 30, R0: 196, F: 21, TF: 34, X: 22 },
};
function rulesSVG(dv) {
  let r = ''; for (let y = dv.R0; y < dv.H; y += dv.RULE) r += `<path d="M0 ${y}.5H${dv.W}" class="rl"/>`;
  return `<svg width="${dv.W}" height="${dv.H}" style="position:absolute;left:0;top:0" aria-hidden="true">${r}</svg>`;
}

function lecturePage3(device) {
  const dv = DEV[device]; const base = (k) => dv.R0 + dv.RULE * k - 3;
  const ink = []; const add = (d, c = 'a') => ink.push(P(d, c));
  let lines, diagram;
  if (device === 'ipad') {
    add(stroke(catmull([[90, 170], [250, 166], [420, 168], [560, 163]], 6), { w: 3.2, nib: -0.6, seed: 5, raw: true, taperEnd: 0.4 }));
    const bx = 110, by = base(1) - 24, bw = 392, bh = 64;
    add(stroke([[bx - 3, by + bh * 0.7], [bx - 1, by + 4], [bx + 30, by - 1], [bx + bw * 0.55, by], [bx + bw + 2, by + 2], [bx + bw + 4, by + bh * 0.55]], { w: 2.3, seed: 8, nib: -0.6, nibMin: 0.5, seg: 8 }));
    add(stroke([[bx + bw + 6, by + bh * 0.3], [bx + bw + 3, by + bh + 1], [bx + bw * 0.5, by + bh + 3], [bx + 4, by + bh + 1], [bx - 2, by + bh * 0.45]], { w: 2.1, seed: 9, nib: -0.6, nibMin: 0.5, seg: 8 }));
    add(stroke(catmull([[578, base(1) - 6], [548, base(1) - 14], [514, base(1) + 2]], 8), { w: 2.0, seed: 12, raw: true }), 'r');
    arrowHead([514, base(1) + 2], Math.PI * 0.8, 10, 0.5).forEach((p, i) => add(stroke(p, { w: 2, seed: 13 + i, taperStart: 0.05 }), 'r'));
    add(stroke(catmull([[548, base(8) - 14], [650, base(8) - 34], [760, base(7) - 40], [826, base(6) - 30]], 8), { w: 2.1, seed: 22, raw: true }), 'r');
    arrowHead([826, base(6) - 30], -0.75, 11, 0.5).forEach((p, i) => add(stroke(p, { w: 2.1, seed: 23 + i, taperStart: 0.05 }), 'r'));
    add(stroke(handLine([918, base(12) + 6], [1032, base(12) + 3], { bow: 1, seed: 77 }), { w: 2, seed: 77, nib: -0.6 }));
    add(stroke(handLine([922, base(12) + 11], [1028, base(12) + 9], { bow: 1, seed: 78 }), { w: 1.8, seed: 78, nib: -0.6 }));
    const star = [[0, -10], [3, -2], [11, -2], [4, 3], [7, 11], [0, 6], [-7, 11], [-4, 3], [-11, -2], [-3, -2], [0, -10]].map(([x, y]) => [54 + x * 1.05, base(11) - 12 + y * 1.05]);
    add(stroke(star, { w: 1.9, seed: 31, seg: 3 }), 'r');
    diagram = pvDiagram(770, base(7) - 8, 340, 250, 1, { id: 'ipad3' });
    lines = [
      line(86, 152, 52, 'Lecture 14 — Thermodynamics', { weight: 600, rot: -0.6, ls: 0 }),
      line(1030, 150, 24, 'Tue 9 Dec', { color: 'm', rot: -1 }),
      line(86, base(0), 33, '1st law: energy is conserved', { weight: 600, rot: -0.3 }),
      `<div style="position:absolute;left:142px;top:${base(2) - 47}px">${glyphs(['d', 'U', ' ', 'eq', ' ', 'delta', 'Q', ' ', 'minus', ' ', 'delta', 'W'], 62)}</div>`,
      line(586, base(1) + 2, 25, 'W by the gas &gt; 0', { color: 'r', rot: -2.5 }),
      line(98, base(3), 31, 'U = internal energy (a state function)', { rot: -0.4 }),
      line(98, base(4), 31, 'Q = heat into the gas', { rot: 0.2 }),
      line(98, base(5), 31, 'W = work done by it', { rot: -0.2 }),
      line(86, base(6) + 2, 31, hl(`Isothermal: T const${arrow(40, 31)}${glyphs(['Delta'], 31, 'a', 0.64)}U = 0, so Q = W`), { rot: -0.3 }),
      line(86, base(7) + 1, 31, `${circled('Adiabatic')}: Q = 0${arrow(40, 31)}${glyphs(['Delta'], 31, 'a', 0.64)}U = −W`, { rot: 0.2 }),
      line(86, base(8), 31, `Cycle: ${glyphs(['Delta'], 31, 'a', 0.64)}U = 0, W = area inside`, { rot: -0.4 }),
      line(86, base(9) + 1, 31, `Carnot: ${glyphs(['eta'], 31, 'a', 0.66)}= 1 − Tc / Th`, { rot: 0.1 }),
      line(86, base(10), 31, 'no engine beats Carnot between the same two T', { rot: -0.3 }),
      line(84, base(11), 30, 'ask about exam Q3 (sign of W!)', { color: 'r', rot: -0.8 }),
      line(872, base(9), 28, 'e.g. 2 mol, 300 K, V doubles', { rot: -0.5 }),
      line(890, base(10), 28, 'W = nRT ln(V2/V1)', { rot: -0.2 }),
      line(890, base(11), 28, '= 2 · 8.31 · 300 · 0.693', { rot: 0.2 }),
      line(890, base(12), 28, '= 3.46 kJ', { rot: -0.3, weight: 600 }),
      line(86, base(12), 30, 'next week: entropy + 2nd law', { rot: -0.2 }),
      line(86, base(13), 30, 'read Ch. 3.4 before Thu', { rot: 0.3 }),
      line(772, base(8) + 4, 25, 'A-B, C-D isotherms; B-C, D-A adiabats', { color: 'm', rot: -0.6 }),
    ];
  } else {
    const F = dv.F;
    add(stroke(catmull([[22, 172], [120, 169], [250, 171], [352, 167]], 6), { w: 2.4, nib: -0.6, seed: 5, raw: true, taperEnd: 0.4 }));
    const bx = 26, by = base(1) - 14, bw = 266, bh = 46;
    add(stroke([[bx - 2, by + bh * 0.7], [bx - 1, by + 3], [bx + 22, by - 1], [bx + bw * 0.55, by], [bx + bw + 2, by + 2], [bx + bw + 3, by + bh * 0.55]], { w: 1.8, seed: 8, nib: -0.6, nibMin: 0.5, seg: 8 }));
    add(stroke([[bx + bw + 4, by + bh * 0.3], [bx + bw + 2, by + bh + 1], [bx + bw * 0.5, by + bh + 2], [bx + 3, by + bh + 1], [bx - 1, by + bh * 0.45]], { w: 1.6, seed: 9, nib: -0.6, nibMin: 0.5, seg: 8 }));
    const star = [[0, -10], [3, -2], [11, -2], [4, 3], [7, 11], [0, 6], [-7, 11], [-4, 3], [-11, -2], [-3, -2], [0, -10]].map(([x, y]) => [196 + x * 0.8, base(19) - 8 + y * 0.8]);
    add(stroke(star, { w: 1.5, seed: 31, seg: 3 }), 'r');
    add(stroke(catmull([[232, base(8) - 4], [262, base(9) + 2], [232, base(11) + 2], [158, base(12) - 2]], 8), { w: 1.7, seed: 22, raw: true }), 'r');
    arrowHead([158, base(12) - 2], Math.PI * 1.02, 8, 0.5).forEach((p, i) => add(stroke(p, { w: 1.7, seed: 23 + i, taperStart: 0.05 }), 'r'));
    diagram = pvDiagram(52, base(15) - 2, 262, 178, 0.78, { id: 'ph3' });
    const g = (seq, f = F, k = 0.64) => glyphs(seq, f, 'a', k);
    lines = [
      line(22, 162, 34, 'Lecture 14 — Thermodynamics', { weight: 600, rot: -0.6, ls: 0 }),
      line(22, base(0), F + 1, '1st law: energy is conserved', { weight: 600, rot: -0.3 }),
      `<div style="position:absolute;left:44px;top:${base(2) - 33}px">${glyphs(['d', 'U', ' ', 'eq', ' ', 'delta', 'Q', ' ', 'minus', ' ', 'delta', 'W'], 44)}</div>`,
      line(30, base(3), F, 'U = internal energy (a state function)', { rot: -0.4 }),
      line(30, base(4), F, 'Q = heat into the gas, W = work by it', { rot: 0.2 }),
      line(22, base(5) + 1, F, hl(`Isothermal: T const${arrow(28, F)}${g(['Delta'])}U = 0, Q = W`), { rot: -0.3 }),
      line(22, base(6) + 1, F, `${circled('Adiabatic')}: Q = 0${arrow(28, F)}${g(['Delta'])}U = −W`, { rot: 0.2 }),
      line(22, base(7), F, `Cycle: ${g(['Delta'])}U = 0`, { rot: -0.4 }),
      line(22, base(8), F, 'W = area inside the loop', { rot: 0.1 }),
      line(22, base(16), F, `Carnot: ${g(['eta'], F, 0.66)}= 1 − Tc / Th`, { rot: 0.1 }),
      line(22, base(17), F, 'no engine beats Carnot between', { rot: -0.3 }),
      line(22, base(18), F, 'the same two temperatures', { rot: 0.2 }),
      line(22, base(19), F, 'ask about exam Q3', { color: 'r', rot: -0.6 }),
      line(22, base(20), F, 'read Ch. 3.4 before Thu', { rot: 0.3 }),
    ];
  }
  return rulesSVG(dv) + lines.join('\n') + svg(dv.W, dv.H, ink.join('') + diagram);
}

function lecturePage1(device) {
  const dv = DEV[device]; const base = (k) => dv.R0 + dv.RULE * k - 3; const F = dv.F, X = dv.X;
  const ink = []; const add = (d, c = 'a') => ink.push(P(d, c));
  const pad = device === 'ipad';
  const L = [];
  L.push(line(X, pad ? 152 : 162, dv.TF, 'Lecture 14 — Thermodynamics', { weight: 600, rot: -0.6, ls: 0 }));
  if (pad) L.push(line(1030, 150, 24, 'Tue 9 Dec', { color: 'm', rot: -1 }));
  L.push(line(X, base(0) - (pad ? 0 : 0), pad ? 25 : 17, pad ? 'Prof. Adeyemi · room B12 · 9:00' : 'Prof. Adeyemi · B12 · Tue 9 Dec', { color: 'm', rot: -0.4 }));
  add(stroke(catmull(pad ? [[90, 170], [300, 166], [560, 163]] : [[22, 172], [200, 169], [352, 167]], 6), { w: pad ? 3.2 : 2.4, nib: -0.6, seed: 105, raw: true, taperEnd: 0.4 }));
  const txt = [
    [1, 'Today: 1st law, work, heat, cycles', { weight: 600 }],
    [2, 'System = the gas we look at'],
    [3, 'Surroundings = everything else'],
    [4, `${circled('State')} variables: p, V, T, n`],
    [5, 'State function: only the state counts,'],
    [6, '  not the path (U, S, H)'],
    [7, `Path functions: Q and W (write ${glyphs(['delta'], F, 'a', 0.62)})`],
    [8, 'Ideal gas: pV = nRT', { weight: 600 }],
    [9, 'R = 8.31 J / (mol K)'],
    [10, '1 atm = 101.3 kPa, 0 °C = 273 K'],
  ];
  const shift = pad ? 0 : 0;
  txt.forEach(([k, t, o = {}], i) => L.push(line(X + (k === 6 ? 0 : 0), base(k + shift), F, t, { rot: [-0.4, 0.2, -0.3, 0.3, -0.2][i % 5], ...o })));
  // box around ideal gas law
  const tw = pad ? 300 : 210, bx = X - 8, by = base(8) - F * 1.05, bh = F * 1.45;
  add(stroke([[bx - 2, by + bh * 0.7], [bx, by + 2], [bx + tw * 0.5, by - 1], [bx + tw + 4, by + 2], [bx + tw + 5, by + bh * 0.6]], { w: pad ? 2.2 : 1.7, seed: 108, nib: -0.6, nibMin: 0.5, seg: 8 }));
  add(stroke([[bx + tw + 6, by + bh * 0.3], [bx + tw + 3, by + bh + 1], [bx + tw * 0.5, by + bh + 2], [bx + 2, by + bh], [bx - 2, by + bh * 0.4]], { w: pad ? 2 : 1.5, seed: 109, nib: -0.6, nibMin: 0.5, seg: 8 }));
  if (pad) {
    L.push(line(X, base(11), F, 'Equilibrium: no net flows, p and T uniform', { rot: -0.3 }));
    L.push(line(X - 2, base(12), 30, 'quiz Thu: units!', { color: 'r', rot: -0.8 }));
    L.push(line(X, base(13), F, 'sign rule (Clausius): W by the gas > 0', { rot: 0.2 }));
    L.push(line(600, base(1) + 2, 25, 'careful: δQ, not dQ', { color: 'r', rot: -2 }));
    const sk = pistonSketch(760, base(3) + 6, 1.05);
    L.push(line(770, base(13) + 6, 26, 'closed system: no mass flows', { color: 'm', rot: -0.5 }));
    return rulesSVG(dv) + L.join('\n') + svg(dv.W, dv.H, ink.join('') + sk);
  }
  const sk = pistonSketch(70, base(11) + 30, 0.86);
  L.push(line(X, base(20), F, 'Equilibrium: p and T uniform', { rot: -0.3 }));
  L.push(line(X, base(21), F, 'quiz Thu: units!', { color: 'r', rot: -0.8 }));
  return rulesSVG(dv) + L.join('\n') + svg(dv.W, dv.H, ink.join('') + sk);
}

function lecturePage2(device) {
  const dv = DEV[device]; const base = (k) => dv.R0 + dv.RULE * k - 3; const F = dv.F, X = dv.X;
  const ink = []; const add = (d, c = 'a') => ink.push(P(d, c)); const pad = device === 'ipad';
  const g = (seq, k = 0.64) => glyphs(seq, F, 'a', k);
  const L = [];
  L.push(line(X, pad ? 152 : 162, pad ? 44 : 30, 'Work done by a gas', { weight: 600, rot: -0.5, ls: 0 }));
  add(stroke(catmull(pad ? [[90, 168], [260, 165], [420, 164]] : [[22, 172], [150, 169], [262, 168]], 6), { w: pad ? 2.8 : 2.2, nib: -0.6, seed: 205, raw: true, taperEnd: 0.4 }));
  const rows = [
    [0, `small step: ${g(['delta'])}W = p dV`, { weight: 600 }],
    [1, `W = ${g(['int'], 0.8)} p dV  (area under the curve)`],
    [2, `Isobaric: W = p ${g(['Delta'])}V`],
    [3, 'Isochoric: V const, so W = 0'],
    [4, 'Isothermal: W = nRT ln(V2/V1)'],
    [5, 'W > 0 when the gas expands', { color: 'r' }],
    [7, 'Heat capacity', { weight: 600 }],
    [8, 'Cv = dU/dT at constant V'],
    [9, 'Cp − Cv = R  (per mole)'],
    [10, 'monatomic gas: Cv = 3/2 R'],
    [11, `${g(['gamma'])} = Cp / Cv = 5/3`],
  ];
  rows.forEach(([k, t, o = {}], i) => L.push(line(X, base(pad ? k : (k < 6 ? k : k + 8)), F, t, { rot: [-0.3, 0.2, -0.4, 0.3, -0.2][i % 5], ...o })));
  // box around Cp - Cv = R
  const k9 = pad ? 9 : 17, tw = pad ? 240 : 170, bx = X - 8, by = base(k9) - F * 1.05, bh = F * 1.45;
  add(stroke([[bx - 2, by + bh * 0.7], [bx, by + 2], [bx + tw * 0.5, by - 1], [bx + tw + 4, by + 2], [bx + tw + 5, by + bh * 0.6]], { w: pad ? 2.2 : 1.7, seed: 208, nib: -0.6, nibMin: 0.5, seg: 8 }));
  add(stroke([[bx + tw + 6, by + bh * 0.3], [bx + tw + 3, by + bh + 1], [bx + tw * 0.5, by + bh + 2], [bx + 2, by + bh], [bx - 2, by + bh * 0.4]], { w: pad ? 2 : 1.5, seed: 209, nib: -0.6, nibMin: 0.5, seg: 8 }));
  if (pad) {
    L.push(line(X, base(12), 30, 'Thu: show Cp − Cv = R from the 1st law', { color: 'm', rot: -0.4 }));
    L.push(line(780, base(9), 26, 'same ΔV, higher p: more work', { color: 'm', rot: -0.6 }));
    return rulesSVG(dv) + L.join('\n') + svg(dv.W, dv.H, ink.join('') + isobarGraph(800, base(7), 300, 210, 1));
  }
  return rulesSVG(dv) + L.join('\n') + svg(dv.W, dv.H, ink.join('') + isobarGraph(60, base(13) + 10, 260, 170, 0.8));
}

function lecturePage(n, device = 'ipad') {
  if (n === 1) return lecturePage1(device);
  if (n === 2) return lecturePage2(device);
  return lecturePage3(device);
}

// Morning pages: a full journal page (W x H), lined, two inks.
function morningPage(W = 820, H = 1100, o = {}) {
  const k = o.scale ?? 1, RULE = 34 * k, R0 = 150 * k;
  let r = ''; for (let y = R0; y < H; y += RULE) r += `<path d="M0 ${f1(y)}H${W}" class="rl"/>`;
  const lines = [
    ['Tue 9 Dec · 7:12', 'm'], ['Slept late, but the lab results finally came in.'], ['The drift is gone after recalibrating the trap.'],
    ['Q3 still bugs me: the sign of W in the cycle.'], ['If W is work BY the gas, the loop runs clockwise'], ['and the net W is the area inside. Ask Thu.'],
    [''], ['Walk before the lecture. Rain until 11.'], ['Feed the sourdough starter tonight (100 g).'], ['Call Mum on Sunday', 'r'], [''], ['Three things:'],
    ['1. finish problem set 6, Q1 to Q4'], ['2. email Dr. Okafor about the lab slot'], ['3. read Ch. 3.4 before Thursday'],
  ];
  const fs = 27 * k;
  const html = lines.map(([t, c], i) => t ? line(56 * k, R0 + RULE * i - 5 * k, i ? fs : fs * 0.9, t, { color: c || 'a', rot: [-0.4, 0.2, -0.3, 0.3, -0.2][i % 5], weight: i ? 500 : 600 }) : '').join('');
  const title = line(56 * k, 100 * k, 44 * k, 'Morning pages', { weight: 600, rot: -0.6 });
  return `<svg width="${W}" height="${H}" style="position:absolute;left:0;top:0" aria-hidden="true">${r}</svg>${title}${html}`;
}

// Margin note: a few handwritten lines with an optional brace or arrow pointing left.
function marginNote(x, y, list, o = {}) {
  const fs = o.size ?? 20, lh = o.lineHeight ?? fs * 1.12;
  return list.map((t, i) => line(x, y + i * lh, fs, t, { color: o.color || 'm', rot: o.rot ?? -1.2, weight: 500 })).join('');
}
function brace(x, y1, y2, o = {}) {
  const w = o.w ?? 2; const m = (y1 + y2) / 2;
  return P(stroke(catmull([[x, y1], [x + 7, y1 + 4], [x + 8, y1 + 16], [x + 13, m], [x + 8, y2 - 14], [x + 7, y2 - 4], [x, y2]], 6), { w, nib: -0.6, seed: o.seed ?? 3, raw: true }), o.color || 'a');
}
function underline(x, y, w, o = {}) { return P(stroke(handLine([x, y], [x + w, y - 2], { bow: o.bow ?? 1, seed: o.seed ?? 77 }), { w: o.w ?? 2, seed: o.seed ?? 77, nib: -0.6 }), o.color || 'a'); }
function circle(cx, cy, rx, ry, o = {}) { return P(stroke(handLoop(cx, cy, rx, ry, { seed: o.seed ?? 5, start: -2.9, turn: Math.PI * 2 + 0.5 }), { w: o.w ?? 1.9, seed: o.seed ?? 5 }), o.color || 'r'); }
function inkArrow(pts, o = {}) {
  const d = stroke(catmull(pts, 8), { w: o.w ?? 2, seed: o.seed ?? 22, raw: true });
  const a = pts[pts.length - 2], b = pts[pts.length - 1];
  const heads = arrowHead(b, Math.atan2(b[1] - a[1], b[0] - a[0]), o.head ?? 10, 0.5).map((p, i) => stroke(p, { w: o.w ?? 2, seed: (o.seed ?? 22) + 1 + i, taperStart: 0.05 }));
  return [d, ...heads].map((dd) => P(dd, o.color || 'r')).join('');
}

// Whiteboard sketch for the Thesis plan (W x H canvas): boxes, connectors, a lens sketch, labels.
function whiteboardSketch(W = 1100, H = 700) {
  const o = []; const box = (x, y, w, h, seed, c = 'a') => {
    o.push(P(stroke([[x - 2, y + h * 0.7], [x, y + 2], [x + w * 0.5, y - 1], [x + w + 3, y + 1], [x + w + 4, y + h * 0.6]], { w: 2.2, seed, nib: -0.6, nibMin: 0.5, seg: 8 }), c));
    o.push(P(stroke([[x + w + 5, y + h * 0.3], [x + w + 2, y + h + 1], [x + w * 0.5, y + h + 2], [x + 2, y + h], [x - 2, y + h * 0.4]], { w: 2, seed: seed + 1, nib: -0.6, nibMin: 0.5, seg: 8 }), c));
  };
  box(80, 80, 260, 110, 301); box(460, 60, 280, 120, 303); box(820, 110, 220, 100, 305);
  box(300, 330, 300, 130, 307); box(720, 380, 280, 120, 309);
  o.push(inkArrow([[340, 140], [400, 120], [456, 118]], { seed: 311, color: 'a' }));
  o.push(inkArrow([[740, 130], [780, 150], [816, 160]], { seed: 314, color: 'a' }));
  o.push(inkArrow([[600, 182], [560, 260], [470, 326]], { seed: 317, color: 'a' }));
  o.push(inkArrow([[600, 400], [660, 420], [716, 430]], { seed: 320, color: 'r' }));
  // lens and bead sketch
  o.push(P(stroke(catmull([[140, 520], [170, 470], [200, 520], [170, 570], [140, 520]], 8), { w: 2.2, seed: 330, raw: true, nib: -0.6 })));
  o.push(P(stroke(handLine([60, 520], [138, 520], { seed: 331 }), { w: 1.6, seed: 331 }), 'r'));
  o.push(P(stroke(catmull([[202, 500], [250, 520], [202, 540]], 8), { w: 1.6, seed: 332, raw: true }), 'r'));
  o.push(`<circle cx="252" cy="520" r="9" class="ik-b"/>`);
  const t = (txt, x, y, fs, c = 'a', w = 600) => `<text x="${x}" y="${y}" font-family="Caveat" font-weight="${w}" font-size="${fs}" class="ik-${c}">${txt}</text>`;
  return `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" style="position:absolute;left:0;top:0" aria-hidden="true">${o.join('')}
${t('Question', 100, 120, 26, 'm')}${t('Is the Carnot bound', 100, 152, 30)}${t('tight for a tiny engine?', 100, 180, 30)}
${t('Setup', 480, 100, 26, 'm')}${t('optical trap, one bead', 480, 132, 30)}${t('heat bath = laser noise', 480, 164, 30)}
${t('Data', 840, 148, 26, 'm')}${t('10^5 cycles per run', 840, 180, 30)}
${t('Analysis', 320, 370, 26, 'm')}${t('fluctuating work W', 320, 402, 30)}${t('efficiency spread vs. cycle time', 320, 434, 28)}
${t('Chapter 4', 740, 420, 26, 'r')}${t('figures by Jan 20', 740, 452, 30, 'r')}
${t('trap', 230, 580, 24, 'm')}${t('laser', 60, 505, 22, 'r')}</svg>`;
}

// ---------- pen tray tool art (standing upright, cropped by the tray) ----------
let gid = 0;
function toolDefs(id) {
  return `<defs><linearGradient id="bd${id}" x1="0" x2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset=".55" stop-color="#F7F8FA"/><stop offset="1" stop-color="#DADDE4"/></linearGradient>
<linearGradient id="mt${id}" x1="0" x2="1"><stop offset="0" stop-color="#F4F5F8"/><stop offset=".45" stop-color="#C9CED8"/><stop offset="1" stop-color="#8E95A3"/></linearGradient>
<linearGradient id="dk${id}" x1="0" x2="1"><stop offset="0" stop-color="#4A4F5C"/><stop offset=".5" stop-color="#22252D"/><stop offset="1" stop-color="#121318"/></linearGradient>
<linearGradient id="wd${id}" x1="0" x2="1"><stop offset="0" stop-color="#F3D9B1"/><stop offset=".6" stop-color="#E2BE8A"/><stop offset="1" stop-color="#C79D63"/></linearGradient></defs>`;
}
const EDGE = 'stroke="rgba(10,14,30,.16)" stroke-width=".6"';
// kind: fountain, ballpoint, pencil, brush, marker, highlighter, calligraphy, watercolor, tape, eraser, lasso, ruler, shapes, text
function toolArt(kind, color = '#1B2547', w = 36, h = 84) {
  const id = ++gid; let s = '';
  switch (kind) {
    case 'fountain': s = `<path d="M8 90V41q0-7 5.5-10h9Q28 34 28 41v49z" fill="url(#bd${id})" ${EDGE}/><rect x="8" y="47" width="20" height="4.5" fill="${color}"/><path d="M12.5 31L14.2 19.5h7.6L23.5 31z" fill="url(#dk${id})"/><path d="M14.2 19.5L18 3.5l3.8 16z" fill="url(#mt${id})" ${EDGE}/><path d="M18 5.5v9.5" stroke="#3B404C" stroke-width=".8"/><circle cx="18" cy="15.4" r="1.1" fill="#3B404C"/><circle cx="18" cy="4.2" r="1.3" fill="${color}"/>`; break;
    case 'ballpoint': s = `<path d="M9 90V34h18v56z" fill="url(#bd${id})" ${EDGE}/><rect x="9" y="44" width="18" height="4" fill="${color}"/><path d="M9 34l7.3-19h3.4L27 34z" fill="url(#bd${id})" ${EDGE}/><path d="M16.3 15L18 9.5l1.7 5.5z" fill="${color}"/>`; break;
    case 'pencil': s = `<path d="M9 90V34h18v56z" fill="url(#bd${id})" ${EDGE}/><rect x="9" y="44" width="18" height="4" fill="${color}"/><path d="M9 34l9-24 9 24z" fill="url(#wd${id})" ${EDGE}/><path d="M15.2 17.5L18 10l2.8 7.5z" fill="${color}"/>`; break;
    case 'brush': s = `<path d="M10 90V40h16v50z" fill="url(#bd${id})" ${EDGE}/><rect x="10" y="48" width="16" height="4" fill="${color}"/><path d="M11 40V33h14v7z" fill="url(#mt${id})" ${EDGE}/><path d="M12 33q0-10 6-24 6 14 6 24z" fill="${color}"/>`; break;
    case 'marker': s = `<path d="M8 90V36h20v54z" fill="url(#bd${id})" ${EDGE}/><rect x="8" y="46" width="20" height="5" fill="${color}"/><path d="M11 36V27h14v9z" fill="url(#bd${id})" ${EDGE}/><path d="M13 27q0-9 5-12 5 3 5 12z" fill="${color}"/>`; break;
    case 'highlighter': s = `<path d="M7 90V37h22v53z" fill="url(#bd${id})" ${EDGE}/><rect x="7" y="47" width="22" height="4.5" fill="${color}"/><path d="M10.5 37V25h15v12z" fill="url(#bd${id})" ${EDGE}/><path d="M12.5 25V13l11 6.5V25z" fill="${color}" stroke="rgba(120,90,0,.25)" stroke-width=".6"/>`; break;
    case 'calligraphy': s = `<path d="M9 90V38h18v52z" fill="url(#dk${id})"/><rect x="9" y="46" width="18" height="3.5" fill="${color}"/><path d="M11 38l3-12h8l3 12z" fill="url(#mt${id})" ${EDGE}/><path d="M14 26l1-14h6l1 14z" fill="url(#mt${id})" ${EDGE}/><path d="M15 12h6v-2h-6z" fill="${color}"/>`; break;
    case 'watercolor': s = `<path d="M10 90V42h16v48z" fill="url(#wd${id})" ${EDGE}/><rect x="10" y="50" width="16" height="4" fill="${color}"/><path d="M11 42v-6h14v6z" fill="url(#mt${id})" ${EDGE}/><path d="M12 36q-1-12 6-27 7 15 6 27z" fill="${color}" opacity=".75"/>`; break;
    case 'tape': s = `<rect x="4" y="30" width="28" height="60" rx="5" fill="url(#bd${id})" ${EDGE}/><circle cx="18" cy="52" r="9" fill="none" stroke="#B7BCC7" stroke-width="2"/><path d="M8 30V14h20v16z" fill="${color}" opacity=".85"/><path d="M8 18h20M8 23h20" stroke="#fff" stroke-opacity=".6" stroke-width="1.6"/>`; break;
    case 'eraser': s = `<path d="M8 90V24q0-8 8-8h4q8 0 8 8v66z" fill="url(#bd${id})" ${EDGE}/><path d="M8 32V24q0-8 8-8h4q8 0 8 8v8z" fill="#EDE6E1" ${EDGE}/><rect x="8" y="32" width="20" height="3" fill="#C9CED8"/>`; break;
    case 'lasso': s = `<path d="M9 90V31l9-17 9 17v59z" fill="url(#bd${id})" ${EDGE}/><path d="M14.5 21L18 14l3.5 7z" fill="#5B6170"/><ellipse cx="18" cy="47" rx="6" ry="4.4" fill="none" stroke="#5B6170" stroke-width="1.3" stroke-dasharray="2.2 2"/><path d="M21.5 50.5q1.5 3-.5 5.5" fill="none" stroke="#5B6170" stroke-width="1.3" stroke-linecap="round"/>`; break;
    case 'ruler': s = `<g transform="rotate(-14 18 50)"><rect x="9" y="12" width="18" height="80" rx="2.5" fill="url(#bd${id})" ${EDGE}/>${[0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map((i) => `<path d="M9 ${18 + i * 6}h${i % 2 ? 4 : 7}" stroke="#7A8090" stroke-width=".9"/>`).join('')}</g>`; break;
    case 'shapes': s = `<path d="M8 90V30h20v60z" fill="url(#bd${id})" ${EDGE}/><circle cx="15" cy="20" r="7" fill="none" stroke="#5B6170" stroke-width="1.6"/><rect x="17" y="18" width="10" height="10" rx="1" fill="none" stroke="#5B6170" stroke-width="1.6"/>`; break;
    case 'text': s = `<path d="M8 90V30h20v60z" fill="url(#bd${id})" ${EDGE}/><path d="M12 14h12M18 14v14" stroke="#3B404C" stroke-width="2.2" stroke-linecap="round"/>`; break;
    default: s = '';
  }
  return `<svg width="${w}" height="${h}" viewBox="0 0 36 84" aria-hidden="true" style="display:block;overflow:visible">${toolDefs(id)}${s}</svg>`;
}

// A stroke sample for width buttons and pen previews.
function strokeSample(width, o = {}) {
  const w = o.w ?? 56, h = o.h ?? 36;
  const d = stroke(catmull([[8, 24], [20, 14], [34, 22], [48, 12]].map(([x, y]) => [x * w / 56, y * h / 36]), 8), { w: width, nib: o.nib ?? -0.6, nibMin: 0.5, seed: o.seed ?? 90, raw: true });
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" aria-hidden="true"><path d="${d}" class="ik-${o.color || 'a'}"/></svg>`;
}

// ---------- INK_LOGIC: methods pasted into a DCLogic class ----------
// Written as a real class so it can be tested in Node; INK_LOGIC is its method source.
class InkMethods {
  _inkPal() { return { colors: '__PAL__', hls: '__HLS__' }; }
  _ink() { return this.state && this.state.ink ? this.state.ink : { strokes: [], live: null, undo: [], redo: [], tool: 'fountain', color: 'a', hl: 'y', width: 2.4, sel: [], lasso: null, n: 1 }; }
  _inkSet(patch) { this.setState({ ink: Object.assign({}, this._ink(), patch) }); }
  _inkCommit(strokes, extra) {
    const k = this._ink();
    this._inkSet(Object.assign({ strokes, undo: k.undo.concat([k.strokes]).slice(-60), redo: [] }, extra || {}));
  }
  inkTool(tool) { this._inkSet({ tool, sel: [], lasso: null }); }
  inkColor(color) {
    const k = this._ink();
    if (k.sel.length) { const ids = k.sel; this._inkCommit(k.strokes.map((s) => (ids.indexOf(s.id) >= 0 && s.tool !== 'highlighter' ? Object.assign({}, s, { color }) : s)), { color }); return; }
    if (k.tool === 'highlighter') this._inkSet({ hl: color }); else this._inkSet({ color });
  }
  inkWidth(width) {
    const k = this._ink();
    if (k.sel.length) { const ids = k.sel; this._inkCommit(k.strokes.map((s) => (ids.indexOf(s.id) >= 0 ? Object.assign({}, s, { width }) : s)), { width }); return; }
    this._inkSet({ width });
  }
  inkUndo() { const k = this._ink(); if (!k.undo.length) return; this._inkSet({ strokes: k.undo[k.undo.length - 1], undo: k.undo.slice(0, -1), redo: k.redo.concat([k.strokes]), sel: [] }); }
  inkRedo() { const k = this._ink(); if (!k.redo.length) return; this._inkSet({ strokes: k.redo[k.redo.length - 1], redo: k.redo.slice(0, -1), undo: k.undo.concat([k.strokes]), sel: [] }); }
  inkClear(surface) { const k = this._ink(); this._inkCommit(k.strokes.filter((s) => surface && s.s !== surface), { sel: [] }); }
  inkDeleteSel() { const k = this._ink(); if (!k.sel.length) return; const ids = k.sel; this._inkCommit(k.strokes.filter((s) => ids.indexOf(s.id) < 0), { sel: [] }); }
  inkDuplicateSel() {
    const k = this._ink(); if (!k.sel.length) return; let n = k.n; const add = []; const ids = [];
    k.strokes.forEach((s) => { if (k.sel.indexOf(s.id) >= 0) { n += 1; ids.push(n); add.push(Object.assign({}, s, { id: n, pts: s.pts.map((p) => [p[0] + 24, p[1] + 24, p[2], p[3]]) })); } });
    this._inkCommit(k.strokes.concat(add), { sel: ids, n });
  }
  inkSelectNone() { this._inkSet({ sel: [], lasso: null }); }
  inkSelected() { return this._ink().sel.length; }
  inkLoad(strokes) { this._inkSet({ strokes, n: strokes.reduce((m, s) => Math.max(m, s.id), 1) + 1 }); }
  _inkPt(e) {
    const el = e.currentTarget; const r = el.getBoundingClientRect();
    const sx = (el.offsetWidth || r.width) / (r.width || 1), sy = (el.offsetHeight || r.height) / (r.height || 1);
    const pr = e.pointerType === 'pen' && e.pressure > 0 ? e.pressure : 0;
    return [Math.round((e.clientX - r.left) * sx * 10) / 10, Math.round((e.clientY - r.top) * sy * 10) / 10, e.timeStamp || Date.now(), pr];
  }
  inkHandlers(surface) {
    if (!this._inkH) this._inkH = {};
    if (!this._inkH[surface]) this._inkH[surface] = { down: (e) => this._inkDown(e, surface), move: (e) => this._inkMove(e, surface), up: (e) => this._inkUp(e, surface) };
    return this._inkH[surface];
  }
  _inkBox(ids, surface) {
    const k = this._ink(); let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
    k.strokes.forEach((s) => { if (ids.indexOf(s.id) >= 0 && s.s === surface) s.pts.forEach((p) => { const h = (s.width || 2) * 2; x0 = Math.min(x0, p[0] - h); y0 = Math.min(y0, p[1] - h); x1 = Math.max(x1, p[0] + h); y1 = Math.max(y1, p[1] + h); }); });
    return x1 < x0 ? null : { x: Math.round(x0 - 6), y: Math.round(y0 - 6), w: Math.round(x1 - x0 + 12), h: Math.round(y1 - y0 + 12) };
  }
  _inkDown(e, s) {
    if (e.button) return;
    try { e.currentTarget.setPointerCapture(e.pointerId); } catch (_) { /* capture is optional */ }
    const k = this._ink(); const p = this._inkPt(e);
    if (k.tool === 'eraser') { this._drag = { s, mode: 'erase', before: k.strokes }; this._inkErase(p, s); return; }
    if (k.tool === 'lasso') {
      const b = k.sel.length ? this._inkBox(k.sel, s) : null;
      if (b && p[0] > b.x && p[0] < b.x + b.w && p[1] > b.y && p[1] < b.y + b.h) { this._drag = { s, mode: 'move', last: p, before: k.strokes }; return; }
      this._drag = { s, mode: 'lasso', pts: [p] }; this._inkSet({ lasso: { s, pts: [p] }, sel: [] }); return;
    }
    this._drag = { s, mode: 'draw', pts: [p] };
    this._inkSet({ live: { s, pts: [p], tool: k.tool, color: k.tool === 'highlighter' ? k.hl : k.color, width: k.width, id: 0 }, sel: [] });
  }
  _inkMove(e, s) {
    const d = this._drag; if (!d || d.s !== s) return;
    const p = this._inkPt(e);
    if (d.mode === 'erase') { this._inkErase(p, s); return; }
    if (d.mode === 'move') {
      const dx = p[0] - d.last[0], dy = p[1] - d.last[1]; d.last = p; const k = this._ink(); const ids = k.sel;
      this._inkSet({ strokes: k.strokes.map((st) => (ids.indexOf(st.id) >= 0 ? Object.assign({}, st, { pts: st.pts.map((q) => [q[0] + dx, q[1] + dy, q[2], q[3]]) }) : st)) });
      return;
    }
    const last = d.pts[d.pts.length - 1];
    if (Math.hypot(p[0] - last[0], p[1] - last[1]) < 1.6) return;
    d.pts.push(p);
    if (d.mode === 'lasso') { this._inkSet({ lasso: { s, pts: d.pts.slice() } }); return; }
    this._inkSet({ live: Object.assign({}, this._ink().live, { pts: d.pts.slice() }) });
  }
  _inkUp(e, s) {
    const d = this._drag; this._drag = null; if (!d || d.s !== s) return;
    const k = this._ink();
    if (d.mode === 'erase') { if (k.strokes !== d.before) this._inkSet({ undo: k.undo.concat([d.before]).slice(-60), redo: [] }); return; }
    if (d.mode === 'move') { this._inkSet({ undo: k.undo.concat([d.before]).slice(-60), redo: [] }); return; }
    if (d.mode === 'lasso') {
      const poly = d.pts; const inside = (x, y) => { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) { const a = poly[i], b = poly[j]; if ((a[1] > y) !== (b[1] > y) && x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1] || 1e-6) + a[0]) c = !c; } return c; };
      const sel = poly.length > 3 ? k.strokes.filter((st) => st.s === s && st.pts.filter((q) => inside(q[0], q[1])).length >= st.pts.length * 0.6).map((st) => st.id) : [];
      this._inkSet({ lasso: null, sel });
      return;
    }
    let pts = d.pts.length === 1 ? [d.pts[0], [d.pts[0][0] + 0.6, d.pts[0][1] + 0.4, d.pts[0][2] + 16, d.pts[0][3]]] : d.pts;
    if (k.tool === 'shape') pts = this._inkShape(pts);
    const n = k.n + 1;
    const st = { id: n, s, pts, tool: k.tool, color: k.tool === 'highlighter' ? k.hl : k.color, width: k.width };
    this._inkCommit(k.strokes.concat([st]), { live: null, n });
  }
  _inkErase(p, s) {
    const k = this._ink(); const r = 12;
    const keep = k.strokes.filter((st) => st.s !== s || !st.pts.some((q) => Math.abs(q[0] - p[0]) < r + st.width && Math.abs(q[1] - p[1]) < r + st.width && Math.hypot(q[0] - p[0], q[1] - p[1]) < r + st.width));
    if (keep.length !== k.strokes.length) this._inkSet({ strokes: keep, sel: [] });
  }
  _inkShape(pts) {
    let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9, len = 0;
    pts.forEach((p, i) => { x0 = Math.min(x0, p[0]); y0 = Math.min(y0, p[1]); x1 = Math.max(x1, p[0]); y1 = Math.max(y1, p[1]); if (i) len += Math.hypot(p[0] - pts[i - 1][0], p[1] - pts[i - 1][1]); });
    const a = pts[0], b = pts[pts.length - 1], chord = Math.hypot(b[0] - a[0], b[1] - a[1]), diag = Math.hypot(x1 - x0, y1 - y0) || 1, t = a[2];
    const out = [];
    if (chord > 0.82 * len) { for (let i = 0; i <= 24; i++) out.push([a[0] + (b[0] - a[0]) * i / 24, a[1] + (b[1] - a[1]) * i / 24, t + i * 8, 0]); return out; }
    if (chord < 0.3 * diag) {
      let area = 0; for (let i = 0; i < pts.length; i++) { const p = pts[i], q = pts[(i + 1) % pts.length]; area += p[0] * q[1] - q[0] * p[1]; }
      area = Math.abs(area / 2); const fillRatio = area / ((x1 - x0) * (y1 - y0) || 1);
      if (fillRatio > 0.86) { const c = [[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]; for (let j = 0; j < 4; j++) for (let i = 0; i < 12; i++) out.push([c[j][0] + (c[j + 1][0] - c[j][0]) * i / 12, c[j][1] + (c[j + 1][1] - c[j][1]) * i / 12, t + (j * 12 + i) * 8, 0]); out.push([x0, y0 + 0.5, t + 400, 0]); return out; }
      const cx = (x0 + x1) / 2, cy = (y0 + y1) / 2, rx = (x1 - x0) / 2, ry = (y1 - y0) / 2;
      for (let i = 0; i <= 64; i++) { const g = -Math.PI / 2 + i / 64 * Math.PI * 2; out.push([cx + Math.cos(g) * rx, cy + Math.sin(g) * ry, t + i * 8, 0]); }
      return out;
    }
    return pts;
  }
  _inkOutline(st) {
    const tool = st.tool, P = st.pts, n = P.length; if (n < 2) return '';
    const cfg = { fountain: [1.15, 0.45, 0.6, -0.6, 0.38], ballpoint: [0.8, 0.12, 0.9, null, 0], pencil: [0.72, 0.18, 0.85, null, 0], brush: [1.7, 0.8, 0.4, null, 0], marker: [2.3, 0.05, 1, null, 0], calligraphy: [1.9, 0.2, 0.7, -0.8, 0.16], highlighter: [7, 0, 1, null, 0], watercolor: [3.2, 0.5, 0.6, null, 0], shape: [0.85, 0, 1, null, 0], tape: [9, 0, 1, null, 0] }[tool] || [1, 0.3, 0.7, null, 0];
    const base = (st.width || 2.4) * cfg[0], spd = cfg[1], nib = cfg[3], nibMin = cfg[4];
    const flat = tool === 'highlighter' || tool === 'tape';
    const left = [], right = []; let f = 1; let L = 0; const lens = [0];
    for (let i = 1; i < n; i++) { L += Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]); lens.push(L); }
    for (let i = 0; i < n; i++) {
      const a = P[Math.max(0, i - 1)], b = P[Math.min(n - 1, i + 1)];
      let dx = b[0] - a[0], dy = b[1] - a[1]; const dl = Math.hypot(dx, dy) || 1; dx /= dl; dy /= dl;
      const dt = Math.max(4, (b[2] - a[2]) || 16), v = dl / dt;
      let target = P[i][3] > 0 ? 0.45 + P[i][3] * 0.9 : Math.max(0.42, Math.min(1.22, 1.22 - v * spd));
      if (flat) target = 1;
      f = i === 0 ? target : f + (target - f) * 0.35;
      const t = L ? lens[i] / L : 0.5;
      const taper = flat ? 1 : Math.min(1, 0.35 + Math.min(lens[i], 14) / 14 * 0.65) * Math.min(1, 0.3 + Math.min(L - lens[i], 18) / 18 * 0.7);
      let nf = 1; if (nib !== null) nf = nibMin + (1 - nibMin) * Math.abs(Math.sin(Math.atan2(dy, dx) - nib));
      const hw = Math.max(0.35, base * f * taper * nf) / 2 + (t < 0 ? 0 : 0);
      left.push([P[i][0] - dy * hw, P[i][1] + dx * hw]); right.push([P[i][0] + dy * hw, P[i][1] - dx * hw]);
    }
    const r1 = (x) => Math.round(x * 10) / 10; const pt = (p) => r1(p[0]) + ' ' + r1(p[1]);
    let d = 'M' + pt(left[0]); for (let i = 1; i < n; i++) d += 'L' + pt(left[i]);
    if (flat) d += 'L' + pt(right[n - 1]);
    else { const e = P[n - 1], er = r1(Math.hypot(left[n - 1][0] - e[0], left[n - 1][1] - e[1])); d += 'A' + er + ' ' + er + ' 0 0 1 ' + pt(right[n - 1]); }
    for (let i = n - 2; i >= 0; i--) d += 'L' + pt(right[i]);
    if (!flat) { const s0 = P[0], sr = r1(Math.hypot(right[0][0] - s0[0], right[0][1] - s0[1])); d += 'A' + sr + ' ' + sr + ' 0 0 1 ' + pt(left[0]); }
    return d + 'Z';
  }
  _inkItem(st) {
    const pal = this._inkPal(); const hl = st.tool === 'highlighter';
    const known = hl ? pal.hls.indexOf(st.color) >= 0 : pal.colors.indexOf(st.color) >= 0;
    const cls = (known ? (hl ? 'hl-' : 'ik-') + st.color : '') + (hl ? ' hlr' : '');
    const op = st.tool === 'pencil' ? '.82' : st.tool === 'watercolor' ? '.38' : st.tool === 'marker' ? '.92' : st.tool === 'tape' ? '.8' : '1';
    return { id: st.id, d: this._inkOutline(st), cls, fill: known ? '' : st.color, op };
  }
  // Flat values for shell.inkBar(): t_<tool> / c_<color> / w_<i> class strings, set_/pick_/width_ handlers.
  inkBar(surface) {
    const k = this._ink(); const pal = this._inkPal(); const o = {};
    ['fountain', 'ballpoint', 'pencil', 'brush', 'highlighter', 'eraser', 'lasso', 'shape'].forEach((t) => { o['t_' + t] = k.tool === t ? 'on' : ''; o['set_' + t] = () => this.inkTool(t); });
    const cur = k.tool === 'highlighter' ? k.hl : k.color;
    pal.colors.concat(pal.hls).forEach((c) => { o['c_' + c] = cur === c ? 'on' : ''; o['pick_' + c] = () => this.inkColor(c); });
    [1.4, 2.4, 3.8].forEach((w, i) => { o['w_' + i] = Math.abs(k.width - w) < 0.01 ? 'on' : ''; o['width_' + i] = () => this.inkWidth(w); });
    o.isHl = k.tool === 'highlighter'; o.isPen = !o.isHl;
    o.undo = () => this.inkUndo(); o.redo = () => this.inkRedo(); o.clear = () => this.inkClear(surface);
    o.stop = (e) => { if (e && e.stopPropagation) e.stopPropagation(); }; o.del = () => this.inkDeleteSel(); o.dup = () => this.inkDuplicateSel(); o.none = () => this.inkSelectNone();
    o.undoCls = k.undo.length ? '' : 'is-disabled'; o.redoCls = k.redo.length ? '' : 'is-disabled';
    return o;
  }
  inkVals(surface) {
    const k = this._ink(); const h = this.inkHandlers(surface);
    const mine = k.strokes.filter((s) => s.s === surface);
    const live = k.live && k.live.s === surface ? [k.live] : [];
    const all = mine.concat(live);
    const under = all.filter((s) => s.tool === 'highlighter').map((s) => this._inkItem(s));
    const over = all.filter((s) => s.tool !== 'highlighter').map((s) => this._inkItem(s));
    const lp = k.lasso && k.lasso.s === surface ? k.lasso.pts : null;
    const box = k.sel.length ? this._inkBox(k.sel, surface) : null;
    return {
      under, over, down: h.down, move: h.move, up: h.up,
      lassoOn: !!lp, lassoD: lp ? 'M' + lp.map((p) => p[0] + ' ' + p[1]).join('L') + 'Z' : 'M0 0',
      selOn: !!box, selCount: k.sel.length, selStyle: box ? 'left:' + box.x + 'px;top:' + box.y + 'px;width:' + box.w + 'px;height:' + box.h + 'px' : 'display:none',
      selBarStyle: box ? 'left:' + Math.round(Math.max(8, box.x + box.w / 2)) + 'px;top:' + Math.round(box.y > 70 ? box.y - 58 : box.y + box.h + 12) + 'px' : 'display:none',
      empty: !all.length, count: mine.length,
      canUndo: k.undo.length > 0, canRedo: k.redo.length > 0,
      tool: k.tool, color: k.color, hl: k.hl, width: k.width,
      surfaceCls: 'ink-surface' + (k.tool === 'eraser' ? ' erasing' : ''),
    };
  }
}
const methodSrc = InkMethods.toString().replace(/^class InkMethods \{/, '').replace(/\}\s*$/, '');
const INK_LOGIC = methodSrc
  .replace("'__PAL__'", JSON.stringify(TK.ink.map((k) => k.id)))
  .replace("'__HLS__'", JSON.stringify(TK.highlighters.map((k) => k.id)));

// The SVG markup to put inside a drawable surface. `v` is the hole prefix (default "ink").
// Usage: <div class="{{ ink.surfaceCls }}" onPointerDown="{{ ink.down }}" ...> + INK_SVG(w,h)
function INK_SVG(w, h, v = 'ink') {
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" style="position:absolute;left:0;top:0;overflow:visible;pointer-events:none" aria-hidden="true">
<sc-for list="{{ ${v}.under }}" as="s" hint-placeholder-count="0"><path sc-camel-d="{{ s.d }}" class="{{ s.cls }}" fill="{{ s.fill }}"/></sc-for>
<sc-for list="{{ ${v}.over }}" as="s" hint-placeholder-count="0"><path sc-camel-d="{{ s.d }}" class="{{ s.cls }}" fill="{{ s.fill }}" opacity="{{ s.op }}"/></sc-for>
<sc-if value="{{ ${v}.lassoOn }}" hint-placeholder-val="{{ false }}"><path sc-camel-d="{{ ${v}.lassoD }}" class="lasso-path"/></sc-if>
</svg>
<sc-if value="{{ ${v}.selOn }}" hint-placeholder-val="{{ false }}"><div class="sel-box" style="{{ ${v}.selStyle }}"><i style="left:-5px;top:-5px"></i><i style="right:-5px;top:-5px"></i><i style="left:-5px;bottom:-5px"></i><i style="right:-5px;bottom:-5px"></i></div></sc-if>`;
}
function INK_SURFACE_ATTRS(v = 'ink') {
  return `class="{{ ${v}.surfaceCls }}" onPointerDown="{{ ${v}.down }}" onPointerMove="{{ ${v}.move }}" onPointerUp="{{ ${v}.up }}" onPointerCancel="{{ ${v}.up }}"`;
}

module.exports = {
  rng, f1, catmull, stroke, handLine, handLoop, arrowHead, scribbleLine, highlight, inkGlyphs,
  P, paths, glyphs, arrow, hl, circled, line, handLines, svg, nextSeed,
  pvDiagram, pistonSketch, isobarGraph, chemMarkovnikov, chemBenzene, brandStroke,
  DEV, rulesSVG, lecturePage, morningPage, marginNote, brace, underline, circle, inkArrow, whiteboardSketch,
  toolArt, strokeSample, INK_LOGIC, INK_SVG, INK_SURFACE_ATTRS, InkMethods,
};
