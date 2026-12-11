// SPDX-License-Identifier: GPL-3.0-or-later
// Lumen on Android: the one motion helper for every board (screens and design-system boards).
//
// Tokens: the catalog names (quick, standard, emphasized, fade, breathe) are aliases of the existing tokens, not a third
// set. quick = spatialFast, standard = spatialDefault, emphasized = spatialSlow, fade = effectsDefault (all from
// MotionScheme.standard(), so nothing overshoots on content); breathe is the one looping value (the single glow while
// something is live). CSS cannot spring, so each spec is drawn with the M3 emphasized-decelerate curve and the settle
// time of its spring.
//
// What this file gives:
//   CSS()      classes: mo-axis (shared axis X push), mo-pop (back to the parent), mo-sheet / mo-side (sheets),
//              mo-dialog, mo-menu, mo-reveal (blur-to-sharp entrance), mo-stagger (first 6 children, 35 ms apart),
//              mo-ff (first-frame placeholder: low-res first, sharp after), mo-strike (line drawn from the reading
//              start), mo-orb (recording glow: level and breathe), mo-ink (Inkstead mark drawn as one stroke),
//              mo-theming (theme crossfade), nav indicator expand, sliding selection pill (::before).
//   LOGIC      runtime methods pasted into every board (kit/page.js calls _moPre() in renderVals and _mo() after every
//              mount and update). It reads the DOM only and animates with the Web Animations API, so it never fights
//              the template: number roll ([data-roll]), content swap ([data-roll=swap]), sliding selection pill
//              (chip rows, tabs, [data-pill]), container transform or shared axis when a view replaces another,
//              card deck ([data-deck] with data-deck-dir), predictive back that follows the finger (.sc-edge),
//              theme crossfade. Remove animations / Reduce motion and e-ink: every path falls back to a short fade or
//              to no motion.
//   roll(), swap(), TOKENS, MAP (catalog token -> Android token -> Apple token).
'use strict';

const EASE = { std: 'cubic-bezier(.2,0,0,1)', dec: 'cubic-bezier(.05,.7,.1,1)', acc: 'cubic-bezier(.3,0,.8,.15)', io: 'cubic-bezier(.4,0,.2,1)' };
// ms: the settle time used to draw the spring in CSS.
const TOKENS = {
  quick: { ms: 200, ease: EASE.std, android: 'spatialFast', spring: [0.9, 1400], compose: 'spring(dampingRatio = 0.9f, stiffness = 1400f)', apple: 'quick · 180 ms · snappy', swiftui: '.snappy(duration: 0.18)' },
  standard: { ms: 350, ease: EASE.std, android: 'spatialDefault', spring: [0.9, 700], compose: 'spring(dampingRatio = 0.9f, stiffness = 700f)', apple: 'sheet · 420 ms · smooth', swiftui: '.spring(response: 0.38, dampingFraction: 0.92)' },
  emphasized: { ms: 500, ease: EASE.dec, android: 'spatialSlow', spring: [0.9, 300], compose: 'spring(dampingRatio = 0.9f, stiffness = 300f)', apple: 'page · 560 ms · smooth', swiftui: '.spring(response: 0.5, dampingFraction: 0.95)' },
  fade: { ms: 200, ease: EASE.std, android: 'effectsDefault', spring: [1, 1600], compose: 'spring(dampingRatio = 1f, stiffness = 1600f)', apple: 'quick · 180 ms · ease out', swiftui: '.easeOut(duration: 0.2)' },
  breathe: { ms: 3800, ease: 'cubic-bezier(.4,0,.2,1)', android: 'breathe', spring: null, compose: 'infiniteRepeatable(tween(3800, easing = FastOutSlowInEasing), RepeatMode.Reverse)', apple: 'breathe · 3.8 s loop', swiftui: '.easeInOut(duration: 3.8).repeatForever(autoreverses: true)' },
};
const MAP = Object.entries(TOKENS).map(([k, t]) => [k, t.android + (t.spring ? ` · ${t.spring[0]} · ${t.spring[1]}` : ` · ${t.ms} ms loop`), t.apple, `${t.ms} ms`]);

const roll = (inner, o = {}) => `<span class="mo-num${o.cls ? ' ' + o.cls : ''}" data-roll${o.dir ? ` dir="${o.dir}"` : ''}>${inner}</span>`;
const swap = (inner, o = {}) => `<span class="mo-swap${o.cls ? ' ' + o.cls : ''}" data-roll="swap">${inner}</span>`;

const Q = TOKENS.quick, ST = TOKENS.standard, EM = TOKENS.emphasized, FD = TOKENS.fade;
function CSS() {
  return `
/* ---- Lumen motion (kit/motion.js) ---- */
:where(span,b,small,strong,em)[data-roll]{display:inline-block}[data-roll]{font-variant-numeric:tabular-nums}
/* the view being replaced stays under (push) or over (back) the new one until the move ends */
.mo-oldv{pointer-events:none}.mo-oldv.back{z-index:3}
/* sliding selection pill: in a chip row (and any [data-pill] row, colour from --pill) the selected item's pill is its
   ::before, so the runtime can move it from the previously selected item */
.m-chips,.sc-chips,[data-pill]{position:relative}
.m-chips>.m-chip,.sc-chips>.m-chip,[data-pill]>*{position:relative;isolation:isolate}
.an .m-chips>.m-chip.on,.an .sc-chips>.m-chip.on,.an [data-pill]>.on{background:transparent}
.m-chips>.m-chip::before,.sc-chips>.m-chip::before,[data-pill]:not([data-pill=line])>*::before{content:"";position:absolute;top:0;left:0;right:0;bottom:0;border-radius:inherit;background:var(--pill,var(--m-sc));opacity:0;z-index:-1;pointer-events:none;transition:opacity 120ms linear}
.m-chips>.m-chip.on::before,.sc-chips>.m-chip.on::before,[data-pill]>.on::before{opacity:1}
.an[data-eink=on] .m-chips>.m-chip.on::before,.an[data-eink=on] .sc-chips>.m-chip.on::before,.an[data-eink=on] [data-pill]>.on::before{background:#000}
.an .m-chip{transition:background-color ${Q.ms}ms ${EASE.std},color ${Q.ms}ms ${EASE.std},box-shadow ${Q.ms}ms ${EASE.std}}
.an .m-cbg>.m-btn{transition:border-radius ${Q.ms}ms ${EASE.std},background-color ${Q.ms}ms ${EASE.std},color ${Q.ms}ms ${EASE.std}}
/* push: shared axis X, the new screen comes from the end 30 dp and fades in */
.mo-axis{animation:mo-axis ${ST.ms}ms ${EASE.std} backwards}
@keyframes mo-axis{from{transform:translateX(30px);opacity:0}}
.lm[dir=rtl] .mo-axis{animation-name:mo-axisr}
@keyframes mo-axisr{from{transform:translateX(-30px);opacity:0}}
/* sheets and dialogs: the sheet rises from the bottom edge, a side sheet slides in from the end, a dialog grows a little */
.an .m-bs.m-a-rise,.mo-sheet{animation:mo-sheet ${ST.ms}ms ${EASE.dec} backwards}
@keyframes mo-sheet{from{transform:translateY(100%)}}
.an .m-ss.m-a-fade,.mo-side{animation:mo-side ${ST.ms}ms ${EASE.dec} backwards}
@keyframes mo-side{from{transform:translateX(100%)}}
.lm[dir=rtl] .m-ss.m-a-fade,.lm[dir=rtl] .mo-side{animation-name:mo-sider}
@keyframes mo-sider{from{transform:translateX(-100%)}}
.an .m-dlg.m-a-pop,.an .rd-center>.m-dlg,.mo-dialog{animation:mo-dialog ${Q.ms + 50}ms ${EASE.dec} backwards}
@keyframes mo-dialog{from{transform:scale(.92);opacity:0}}
.an .m-menu.m-a-pop,.mo-menu{animation:mo-menu ${Q.ms}ms ${EASE.dec} backwards;transform-origin:100% 0}
.lm[dir=rtl] .m-menu.m-a-pop,.lm[dir=rtl] .mo-menu{transform-origin:0 0}
@keyframes mo-menu{from{transform:scale(.9);opacity:0}}
.an .m-scrim.m-a-fade{animation:m-fade ${FD.ms}ms linear backwards}
/* navigation bar and rail: the active indicator expands from its centre when the place opens */
.an .m-nbi.on i,.an .m-ri.on i{animation:mo-ind ${ST.ms}ms ${EASE.std} backwards}
@keyframes mo-ind{from{transform:scaleX(.4);opacity:0}}
/* blur-to-sharp entrance; stagger caps at 6 items, the rest arrive with the 6th */
.mo-reveal{animation:mo-reveal 320ms ${EASE.std} backwards}
@keyframes mo-reveal{from{filter:blur(6px);transform:translateY(6px);opacity:0}}
.mo-stagger>*{animation:mo-reveal 320ms ${EASE.std} backwards}
${[1, 2, 3, 4, 5].map((i) => `.mo-stagger>:nth-child(${i + 1})`).map((s, i) => `${s}{animation-delay:${(i + 1) * 35}ms}`).join('')}
.mo-stagger>:nth-child(n+7){animation-delay:210ms}
/* first-frame placeholder: the cached low-res page shows at once, then the sharp render fades in (no shimmer) */
.mo-ff,.an .sc-tile .tile>*:first-child{animation:mo-ff ${FD.ms}ms ${EASE.std} 260ms backwards}
@keyframes mo-ff{from{filter:blur(3px) saturate(.85)}}
/* strike-through: the line draws from the reading start, the row fades to half */
.mo-strike{position:relative}
.mo-strike::after{content:"";position:absolute;inset-inline:0;top:52%;height:1.5px;background:currentColor;transform:scaleX(0);transform-origin:0 50%;pointer-events:none}
.lm[dir=rtl] .mo-strike::after{transform-origin:100% 50%}
.mo-done .mo-strike::after,.mo-strike.mo-done::after{transform:none;transition:transform 250ms ${EASE.std}}
.mo-done .mo-strike,.mo-strike.mo-done{opacity:.5;transition:opacity 250ms linear}
/* recording orb: one soft blue disc behind the record or stop button; it follows the input level and breathes when paused */
.mo-orb{--orb:color-mix(in srgb,var(--m-p) 45%,transparent);animation:mo-level 2.6s linear infinite}
.mo-orb.paused{animation:mo-breathe ${TOKENS.breathe.ms}ms ${TOKENS.breathe.ease} infinite alternate}
.mo-orb.saved{animation:mo-settle 420ms ${EASE.std} forwards}
@keyframes mo-level{0%{box-shadow:0 0 22px 4px var(--orb)}9%{box-shadow:0 0 30px 9px var(--orb)}17%{box-shadow:0 0 24px 5px var(--orb)}29%{box-shadow:0 0 40px 15px var(--orb)}38%{box-shadow:0 0 27px 7px var(--orb)}52%{box-shadow:0 0 34px 11px var(--orb)}61%{box-shadow:0 0 23px 5px var(--orb)}74%{box-shadow:0 0 42px 16px var(--orb)}86%{box-shadow:0 0 26px 6px var(--orb)}100%{box-shadow:0 0 22px 4px var(--orb)}}
@keyframes mo-breathe{from{box-shadow:0 0 18px 2px var(--orb)}to{box-shadow:0 0 36px 12px var(--orb)}}
@keyframes mo-settle{to{box-shadow:0 0 0 0 transparent}}
/* Inkstead mark drawn as one pen stroke over a faint ghost; the glow blooms once */
.mo-ink path.ink{stroke-dasharray:var(--len,600);stroke-dashoffset:var(--len,600);animation:mo-ink 1.2s ${EASE.io} forwards}
.mo-ink.loop path.ink{animation:mo-inkl 1.8s ${EASE.io} infinite}
@keyframes mo-ink{to{stroke-dashoffset:0}}
@keyframes mo-inkl{0%{stroke-dashoffset:var(--len,600)}66%,100%{stroke-dashoffset:0}}
.mo-bloom{animation:mo-bloom 1.6s ${EASE.std} forwards}
@keyframes mo-bloom{0%{opacity:0}45%{opacity:.6}100%{opacity:.35}}
/* the one glow while something is live (syncing, AI working): it breathes; still under reduced motion, gone in e-ink */
.glow.mo-live::before{animation:mo-glow ${TOKENS.breathe.ms / 2}ms ${TOKENS.breathe.ease} infinite alternate}
@keyframes mo-glow{from{opacity:.45;transform:scale(.96)}to{opacity:1;transform:none}}
.an[data-motion=reduced] .glow.mo-live::before{animation:none}
/* snackbar stack: the message being replaced steps back and fades while the new one swaps in */
.mo-prev{pointer-events:none;animation:mo-prev 400ms ${EASE.std} forwards}
@keyframes mo-prev{to{transform:translateY(-8px) scale(.95);opacity:0}}
.an[data-motion=reduced] .mo-prev,.an[data-eink=on] .mo-prev{display:none}
/* card flip: the card turns in from edge-on with its other side up (half turn, no overshoot); mirrored in RTL */
.mo-flip{animation:mo-flip ${ST.ms}ms ${EASE.dec} backwards}
@keyframes mo-flip{from{transform:perspective(1200px) rotateY(-90deg)}}
.lm[dir=rtl] .mo-flip{animation-name:mo-flipr}
@keyframes mo-flipr{from{transform:perspective(1200px) rotateY(90deg)}}
/* fade through (switching places from the navigation bar): the new place fades in and grows from 92 % after a beat */
.mo-through{animation:mo-through 300ms ${EASE.dec} 90ms backwards}
@keyframes mo-through{from{opacity:0;transform:scale(.92)}}
.an[data-motion=reduced] .mo-flip,.an[data-motion=reduced] .mo-through{animation:m-fade 150ms linear backwards}
.an[data-eink=on] .mo-flip,.an[data-eink=on] .mo-through{animation:none}
/* theme switch: the whole window crossfades its colours once (fade token, 350 ms as Crossfade(tween(350))) */
.mo-theming,.mo-theming *{transition:background-color 350ms linear,color 350ms linear,border-color 350ms linear,fill 350ms linear,stroke 350ms linear,box-shadow 350ms linear!important}
/* the screen behind a container transform or push, and the parent shown during predictive back */
.mo-old{pointer-events:none!important}
.sc-pbprev{position:absolute;inset:0;background:var(--m-cv);opacity:0;transition:opacity ${FD.ms}ms linear;pointer-events:none}
.sc-pbprev:has(+ .sc-view[data-peek]),.sc-pbprev:has(+ .sc-view.sc-pback){opacity:1}
.sc-pbprev .g{display:flex;align-items:center;gap:12px;padding:76px 20px 0;font-weight:500;font-size:28px;line-height:36px;color:var(--m-on)}
/* reduced motion and e-ink: crossfades only (the runtime does the same for its own paths) */
.an[data-motion=reduced] .mo-axis,.an[data-motion=reduced] .mo-sheet,.an[data-motion=reduced] .mo-side,.an[data-motion=reduced] .mo-dialog,.an[data-motion=reduced] .mo-menu,.an[data-motion=reduced] .mo-reveal,.an[data-motion=reduced] .mo-stagger>*,.an[data-motion=reduced] .m-bs.m-a-rise,.an[data-motion=reduced] .m-ss.m-a-fade,.an[data-motion=reduced] .m-dlg.m-a-pop,.an[data-motion=reduced] .m-menu.m-a-pop,.an[data-motion=reduced] .m-nbi.on i{animation:m-fade 150ms linear backwards!important}
.an[data-motion=reduced] .mo-ff,.an[data-motion=reduced] .sc-tile .tile>*:first-child{animation:none}
.an[data-motion=reduced] .mo-orb{animation:none;box-shadow:0 0 28px 8px var(--orb)}
.an[data-motion=reduced] .mo-ink path.ink{animation:none;stroke-dashoffset:0}
.an[data-motion=reduced] .mo-bloom{animation:none;opacity:.35}
.an[data-eink=on] .mo-orb,.an[data-contrast=more] .mo-orb{animation:none;box-shadow:none}
.an[data-eink=on] .mo-bloom{display:none}
.an[data-eink=on] .mo-ink path.ink{animation:none;stroke-dashoffset:0}
`;
}

// Runtime. Pasted into the board class; kit/page.js wires it. No timers in componentDidUpdate (the runtime checks):
// the Web Animations API does the timing, and clean-up happens in onfinish.
const LOGIC = `
  // ---- Lumen motion runtime (kit/motion.js) ----
  get MO_PILLS() { return '.m-chips,.sc-chips,.m-tabs,[data-pill]'; }
  get MO_VIEWS() { return '.sc-view,.sc-tpage,[data-mo-view]'; }
  get MO_SRC() { return '[data-ct],.sc-tile,.lb-cell,.m-card,.m-li,.sc-choice,.tk-body,.lb-row'; }
  _moRoot() { return typeof document === 'undefined' ? null : document.querySelector('.lm'); }
  _moOff(r) { return r.getAttribute('data-motion') === 'reduced' || r.getAttribute('data-eink') === 'on'; }
  _moDir(r) { return r.getAttribute('dir') === 'rtl' ? -1 : 1; }
  _moNum(v) { const t = String(v).replace(/[\\u0660-\\u0669]/g, (d) => String(d.charCodeAt(0) - 0x660)); const m = t.match(/-?\\d+(\\.\\d+)?/); return m ? parseFloat(m[0]) : 0; }
  _moBox(el, c) { const a = el.getBoundingClientRect(), b = c.getBoundingClientRect(); const k = c.offsetWidth ? b.width / c.offsetWidth : 1; return { x: (a.left - b.left) / k, y: (a.top - b.top) / k, w: a.width / k, h: a.height / k }; }
  // Replay buttons on the motion boards: make the next view open from this element, as if it had been tapped.
  _moFrom(sel) { const el = typeof document === 'undefined' ? null : document.querySelector(sel); if (el) this._moTap = { t: Date.now(), back: false, edge: false, src: el.getBoundingClientRect(), rad: getComputedStyle(el).borderRadius }; }
  _moPre() {
    const r = this._moRoot(); if (!r) return;
    if (!this._moBound) { this._moBound = true; r.addEventListener('pointerdown', (e) => this._moDown(e), true); r.addEventListener('click', (e) => { if (this._moEatT && Date.now() - this._moEatT < 80) { this._moEatT = 0; e.stopPropagation(); e.preventDefault(); } }, true); }
    const key = (this.themeName ? this.themeName() : '') + '/' + (this.lookId ? this.lookId() : '');
    if (this._moTheme && key !== this._moTheme && !this._moOff(r)) { r.classList.add('mo-theming'); clearTimeout(this._moThT); this._moThT = setTimeout(() => r.classList.remove('mo-theming'), 460); }
    this._moTheme = key;
  }
  _moDown(e) {
    const t = e.target; if (!t || !t.closest) return;
    const view = t.closest(this.MO_VIEWS) || t.closest('.sc-main,.rd-scr,.lm-screen'); const back = !!t.closest('[data-back],.sc-edge');
    const src = back ? null : t.closest(this.MO_SRC);
    this._moTap = { t: Date.now(), back, edge: !!t.closest('.sc-edge'), src: src && view && view.contains(src) ? src.getBoundingClientRect() : null, rad: src ? getComputedStyle(src).borderRadius : '0px' };
    const edge = t.closest('.sc-edge'); if (edge && e.isPrimary !== false) this._moEdge(e, edge);
  }
  // Predictive back: the page follows the finger (90 % at full progress, 24 dp toward the far edge, corners round);
  // the parent shows behind. Release past 30 % goes back from where the finger left it; less springs back.
  _moEdge(e, edge) {
    const view = edge.closest('.sc-view,[data-mo-view]'); if (!view) return; const r = this._moRoot(); const d = this._moDir(r); const off = this._moOff(r);
    const x0 = e.clientX; const W = view.getBoundingClientRect().width || 400; let p = 0, moved = false;
    view.setAttribute('data-peek', '');
    const mv = (ev) => { const dx = (ev.clientX - x0) * d; if (Math.abs(dx) > 6) moved = true; p = Math.max(0, Math.min(1, dx / (W * 0.6)));
      if (!off) { view.style.transform = 'translateX(' + (d * p * 24) + 'px) scale(' + (1 - p * 0.1) + ')'; view.style.borderRadius = Math.round(p * 28) + 'px'; } };
    const up = () => { window.removeEventListener('pointermove', mv); window.removeEventListener('pointerup', up);
      if (!moved) { view.style.transform = ''; view.style.borderRadius = ''; return; }
      this._moEatT = Date.now();
      if (p < 0.3) { const from = view.style.transform; view.style.transform = ''; view.style.borderRadius = ''; view.removeAttribute('data-peek'); if (from && !off) view.animate([{ transform: from }, { transform: 'none' }], { duration: ${ST.ms}, easing: '${EASE.std}' }); return; }
      // the page keeps its place; the back animation starts from it (sc-pback reads --pb-x and --pb-s)
      view.style.setProperty('--pb-x', (d * p * 24) + 'px'); view.style.setProperty('--pb-s', String(1 - p * 0.1));
      setTimeout(() => { this._moEatT = 0; edge.click(); }, 0); };
    window.addEventListener('pointermove', mv); window.addEventListener('pointerup', up);
  }
  // Sliding pill: the selected item draws its pill in ::before (tabs: the underline in span::after); the runtime moves
  // that pseudo-element from the old item's box to its own, so no element is added.
  _moGhost(c, cur, a, b) {
    const D = ${ST.ms - 50}, ez = '${EASE.std}';
    if (c.matches('.m-tabs,[data-pill=line]')) { const el = c.matches('.m-tabs') ? (cur.querySelector('span') || cur) : cur; el.animate([{ transform: 'translateX(' + ((a.x + a.w / 2) - (b.x + b.w / 2)) + 'px)' }, { transform: 'none' }], { duration: D, easing: ez, pseudoElement: '::after' }); return; }
    if (!cur.classList.contains('m-chip') && !c.hasAttribute('data-pill')) return;
    cur.animate([{ top: (a.y - b.y) + 'px', left: (a.x - b.x) + 'px', right: ((b.x + b.w) - (a.x + a.w)) + 'px', bottom: ((b.y + b.h) - (a.y + a.h)) + 'px' }, { top: '0px', left: '0px', right: '0px', bottom: '0px' }], { duration: D, easing: ez, pseudoElement: '::before' });
  }
  // Tablet panes. The old view leaves the flow and is pinned on the new view's box; neither view has a background of its
  // own, so the move is sequenced: the old one is gone in the first 30 % (fade token), the new one arrives with the
  // standard spatial spec. push / back = shared axis X (30 dp, mirrored in RTL), swap = fade through (a sibling picked in
  // a list-detail list), ct = container transform from the tapped card or row inside the old view.
  _moPin(o, v) { if (o.hasAttribute('data-mo-pin')) return; const w = o.offsetWidth; o.setAttribute('data-mo-pin', ''); Object.assign(o.style, { position: 'absolute', boxSizing: 'border-box', width: w + 'px', margin: '0px' }); o.style.top = v.offsetTop + 'px'; o.style.left = v.offsetLeft + 'px'; }
  _moUnpin(el) { el.removeAttribute('data-mo-pin'); el.getAnimations().forEach((a) => a.cancel()); ['position', 'boxSizing', 'width', 'margin', 'top', 'left'].forEach((k) => { el.style[k] = ''; }); }
  _moFlow(v, o, mode, d, off, tp) {
    this._moPin(o, v); const out = Math.round(${ST.ms} * 0.3);
    if (off) { o.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 150, fill: 'forwards' }); v.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 150 }); return; }
    const x = mode === 'back' ? -d * 30 : d * 30;
    o.animate([{ transform: 'none', opacity: 1 }, { transform: mode === 'push' || mode === 'back' ? 'translateX(' + (-x) + 'px)' : 'none', opacity: 0 }], { duration: out, easing: '${EASE.std}', fill: 'forwards' });
    if (mode === 'swap') { v.animate([{ opacity: 0, transform: 'scale(.96)' }, { opacity: 0, transform: 'scale(.96)', offset: 0.3, easing: '${EASE.dec}' }, { opacity: 1, transform: 'none' }], { duration: ${ST.ms} }); return; }
    if (mode === 'ct' && tp && tp.src) { const vr = v.getBoundingClientRect(); const k = v.offsetWidth ? vr.width / v.offsetWidth : 1; const s = tp.src;
      const ins = [s.top - vr.top, vr.right - s.right, vr.bottom - s.bottom, s.left - vr.left].map((n) => Math.max(0, n / k).toFixed(1) + 'px').join(' ');
      v.animate([{ clipPath: 'inset(' + ins + ' round ' + tp.rad + ')', opacity: 0 }, { opacity: 1, offset: 0.35 }, { clipPath: 'inset(0px 0px 0px 0px round 0px)', opacity: 1 }], { duration: ${EM.ms}, easing: '${EASE.dec}' }); return; }
    v.animate([{ transform: 'translateX(' + x + 'px)', opacity: 0 }, { transform: 'translateX(' + (x * 0.6) + 'px)', opacity: 0, offset: 0.3, easing: '${EASE.dec}' }, { transform: 'none', opacity: 1 }], { duration: ${ST.ms} });
  }
  _mo() {
    const r = this._moRoot(); if (!r) return; const off = this._moOff(r); const d = this._moDir(r);
    const seen = this._moSeen || (this._moSeen = new WeakMap()); const first = !this._moReady; this._moReady = true;
    // number roll and content swap: only what changed moves; counting up rises from below, down drops from above
    r.querySelectorAll('[data-roll]').forEach((el) => { const v = el.textContent; const p = seen.get(el); seen.set(el, v); if (first || p == null || p === v) return;
      if (el.getAttribute('data-roll') === 'swap') { el.animate(off ? [{ opacity: 0 }, { opacity: 1 }] : [{ transform: 'translateY(12px)', filter: 'blur(4px)', opacity: 0 }, { transform: 'none', filter: 'none', opacity: 1 }], { duration: off ? 150 : ${ST.ms}, easing: '${EASE.std}' }); return; }
      const up = this._moNum(v) >= this._moNum(p) ? 1 : -1;
      el.animate(off ? [{ opacity: 0.3 }, { opacity: 1 }] : [{ transform: 'translateY(' + (up * 42) + '%)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: off ? 150 : 300, easing: '${EASE.std}' }); });
    // sliding selection pill: one selected item before and after
    r.querySelectorAll(this.MO_PILLS).forEach((c) => { const on = Array.prototype.filter.call(c.children, (x) => x.classList.contains('on') || x.getAttribute('aria-selected') === 'true');
      const cur = on.length === 1 ? on[0] : null; const prev = seen.get(c); const box = cur ? this._moBox(cur, c) : null; seen.set(c, cur ? { el: cur, box } : null);
      if (first || off || !cur || !prev || prev.el === cur || !prev.el.isConnected) return; this._moGhost(c, cur, prev.box, box); });
    // card deck: the template shows the rated card leaving (.mo-leave); the next card rises from behind
    r.querySelectorAll('[data-deck]').forEach((el) => { const k = el.getAttribute('data-deck'); const p = seen.get(el); seen.set(el, k); if (first || p == null || p === k) return;
      el.animate(off ? [{ opacity: 0 }, { opacity: 1 }] : [{ transform: 'translateY(6px) scale(.97)', opacity: 0.6 }, { transform: 'none', opacity: 1 }], { duration: off ? 150 : ${ST.ms}, easing: '${EASE.std}' }); });
    // views: a new view gets a container transform when it opened from a card, tile or row, the shared axis for other
    // pushes and the reverse axis for back. The view it replaces stays mounted for the length of the move (state
    // pprev in kit/screen.js) and carries .mo-oldv; boards without it only get the entrance.
    const tp = this._moTap; let used = false;
    r.querySelectorAll('[data-mo-pin]').forEach((el) => { if (!el.classList.contains('mo-oldv')) this._moUnpin(el); });
    r.querySelectorAll(this.MO_VIEWS).forEach((v) => { if (seen.has(v)) return; seen.set(v, 1); if (first || v.classList.contains('mo-oldv')) return;
      const o = r.querySelector('.mo-oldv'); const recent = tp && Date.now() - tp.t < 1500; used = used || !!recent;
      const back = (recent && tp.back) || (o && o.classList.contains('back'));
      // tablet panes (tablet screens() in kit/screen.js): the views sit in the page flow, so the old one is pinned over
      // the new one's box for the move (_moFlow); [data-mo-view=swap] without an old view: fade through on entrance
      if (o && (o.hasAttribute('data-mo-pin') || getComputedStyle(o).position === 'static')) { this._moFlow(v, o, back ? 'back' : o.classList.contains('swap') ? 'swap' : recent && tp.src ? 'ct' : 'push', d, off, recent ? tp : null); return; }
      if (!o && v.getAttribute('data-mo-view') === 'swap') { v.animate(off ? [{ opacity: 0 }, { opacity: 1 }] : [{ opacity: 0, transform: 'scale(.96)' }, { opacity: 0, transform: 'scale(.96)', offset: 0.3, easing: '${EASE.dec}' }, { opacity: 1, transform: 'none' }], { duration: off ? 150 : ${ST.ms} }); return; }
      if (off) { v.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 150 }); if (o) o.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 150, fill: 'forwards' }); return; }
      if (back || (recent && tp.edge)) { if (o && !(recent && tp.edge)) o.animate([{ transform: 'none', opacity: 1 }, { transform: 'translateX(' + (d * 30) + 'px)', opacity: 0 }], { duration: ${Q.ms + 50}, easing: '${EASE.std}', fill: 'forwards' });
        v.animate([{ transform: 'translateX(' + (-d * 30) + 'px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: ${ST.ms}, easing: '${EASE.std}' }); return; }
      if (recent && tp.src && (o || v.hasAttribute('data-mo-view'))) { const vr = v.getBoundingClientRect(); const k = v.offsetWidth ? vr.width / v.offsetWidth : 1; const s = tp.src;
        const ins = [s.top - vr.top, vr.right - s.right, vr.bottom - s.bottom, s.left - vr.left].map((n) => Math.max(0, n / k).toFixed(1) + 'px').join(' ');
        v.animate([{ clipPath: 'inset(' + ins + ' round ' + tp.rad + ')', opacity: 0 }, { opacity: 1, offset: 0.35 }, { clipPath: 'inset(0px 0px 0px 0px round 0px)', opacity: 1 }], { duration: ${EM.ms}, easing: '${EASE.dec}' });
        if (o) o.animate([{ opacity: 1 }, { opacity: 0.92 }], { duration: ${EM.ms}, fill: 'forwards' }); return; }
      if (o) o.animate([{ transform: 'none', opacity: 1 }, { transform: 'translateX(' + (-d * 30) + 'px)', opacity: 0 }], { duration: ${Q.ms + 50}, easing: '${EASE.std}', fill: 'forwards' });
      v.animate([{ transform: 'translateX(' + (d * 30) + 'px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: ${ST.ms}, easing: '${EASE.std}' }); });
    if (used) this._moTap = null;
  }`;

module.exports = { EASE, TOKENS, MAP, CSS, LOGIC, roll, swap };
