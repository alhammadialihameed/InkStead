// SPDX-License-Identifier: GPL-3.0-or-later
// Lumen on Apple: the one motion helper for every board (Places, Read and the Motion boards).
//
// Tokens: the catalog names (quick, standard, emphasized, fade, breathe) are aliases of kit/tokens.js motion, never a
// third set: quick = quick 180 ms snappy (controls only), standard = sheet 420 ms smooth, emphasized = page 560 ms
// smooth, fade = quick 180 ms ease out, breathe = breathe 3.8 s loop (the single glow while something is live).
// Content never takes the snappy or bouncy curve, so nothing that holds text overshoots.
//
// What this file gives:
//   CSS()   classes: mo-view (a pushed iPhone page; the runtime moves it), mo-reveal and mo-stagger (blur-to-sharp
//           entrance, first 6 items 35 ms apart), mo-ff (first-frame placeholder), mo-strike (line drawn from the
//           reading start), mo-orb (recording glow: level, breathe when paused, settle when saved), mo-ink (Inkstead
//           mark drawn as one stroke), mo-theming (appearance crossfade), toast stack (.toast.mo-prev), sliding
//           selection pill for segmented controls, the tab bar and [data-pill] rows (drawn in ::before).
//   LOGIC   runtime methods pasted into every board (kit/page.js calls _moPre() in renderVals and _mo() after every
//           mount and update). It reads the DOM and animates with the Web Animations API only: number roll
//           ([data-roll]), content swap ([data-roll=swap]), sliding pill, card deck ([data-deck]), push and pop
//           (the old page stays mounted for the move, class mo-oldv, see gen/places/lib.js), zoom transition from a
//           tile or card ([data-ct], .tile-cell), appearance crossfade. Reduce Motion (the tweak or the system
//           setting): every path becomes a 160 ms crossfade.
//   roll(), swap(), TOKENS.
'use strict';
const T = require('./tokens');

const D = T.motion.dur, E = T.motion.ease;
const TOKENS = {
  quick: { ms: D.quick, ease: E.snappy, apple: 'quick', swiftui: '.snappy(duration: 0.18)', android: 'spatialFast 0.9 · 1400' },
  standard: { ms: D.sheet, ease: E.smooth, apple: 'sheet', swiftui: '.smooth(duration: 0.42)', android: 'spatialDefault 0.9 · 700' },
  emphasized: { ms: D.page, ease: E.smooth, apple: 'page', swiftui: '.smooth(duration: 0.56)', android: 'spatialSlow 0.9 · 300' },
  fade: { ms: D.quick, ease: E.out, apple: 'quick ease out', swiftui: '.easeOut(duration: 0.18)', android: 'effectsDefault 1 · 1600' },
  breathe: { ms: D.breathe, ease: E.inOut, apple: 'breathe', swiftui: '.easeInOut(duration: 3.8).repeatForever(autoreverses: true)', android: 'breathe 3800 ms loop' },
};
const RED = 160; // Reduce Motion crossfade, as the kit's [data-motion=reduced] rule

const roll = (inner, o = {}) => `<span class="mo-num${o.cls ? ' ' + o.cls : ''}" data-roll${o.dir ? ` dir="${o.dir}"` : ''}>${inner}</span>`;
const swap = (inner, o = {}) => `<span class="mo-swap${o.cls ? ' ' + o.cls : ''}" data-roll="swap">${inner}</span>`;

// CSS(src): src is the board's markup and logic; a block whose hook never appears there is left out, so the heaviest
// boards stay under the 900 KB budget. Without src every block is returned.
function CSS(src) {
  const B = [[null, `
/* ---- Lumen motion (kit/motion.js) ---- */
:where(span,b,small,strong,em)[data-roll]{display:inline-block}[data-roll]{font-variant-numeric:tabular-nums}
.mo-oldv{pointer-events:none;z-index:1}.mo-oldv.back{z-index:3}
`], [/(?:class="[^"]*\b(?:seg|tabbar|pl-chips)\b|data-pill)/, `
/* sliding selection pill: the selected item's fill is its ::before, so the runtime can move it from the old item */
.seg>*,.tabbar>.tab,.pl-chips>.chip,[data-pill]>*{position:relative;isolation:isolate}
.lm .seg>.on,.lm[data-theme] .seg>.on{background:transparent;box-shadow:none}
.seg>*::before{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--card);box-shadow:0 0 0 .5px rgba(10,14,30,.06),0 3px 8px rgba(10,14,30,.12);opacity:0;z-index:-1;pointer-events:none}
[data-theme=dark] .seg>*::before{background:#3A3D46;box-shadow:none}
.lm .tabbar>.tab.on{background:transparent}
.tabbar>.tab::before{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--fill2);opacity:0;z-index:-1;pointer-events:none}
.lm .pl-chips>.chip.on,.lm [data-pill]>.on{background:transparent}
[data-pill]>*::before{content:"";position:absolute;inset:0;border-radius:inherit;background:var(--pill,var(--fill2));opacity:0;z-index:-1;pointer-events:none}
.pl-chips>.chip::before{content:"";position:absolute;inset:0;border-radius:inherit;opacity:0;z-index:-1;pointer-events:none}
.pl-chips>.chip::before,[data-pill]>.chip::before{background:var(--pill,var(--label))}
.pl-chips>.chip,[data-pill]>.chip{transition:color 240ms linear}
.seg>.on::before,.tabbar>.tab.on::before,.pl-chips>.chip.on::before,[data-pill]>.on::before{opacity:1}
`], [/mo-reveal|mo-stagger/, `
/* blur-to-sharp entrance; stagger caps at 6 items, the rest arrive with the 6th */
.mo-reveal{animation:mo-reveal 320ms ${E.out} backwards}
@keyframes mo-reveal{from{filter:blur(6px);transform:translateY(6px);opacity:0}}
.mo-stagger>*{animation:mo-reveal 320ms ${E.out} backwards}
${[1, 2, 3, 4, 5].map((i) => `.mo-stagger>:nth-child(${i + 1}){animation-delay:${i * 35}ms}`).join('')}
.mo-stagger>:nth-child(n+7){animation-delay:210ms}
`], [/mo-ff/, `
/* first-frame placeholder: the cached low-res page shows at once, the sharp render fades in after (no shimmer) */
.mo-ff{animation:mo-ff ${D.quick}ms ${E.out} 260ms backwards}
@keyframes mo-ff{from{filter:blur(3px) saturate(.85)}}
`], [/mo-strike/, `
/* strike-through: the line draws from the reading start (right in Arabic), the row fades to half */
.mo-strike{position:relative}
.mo-strike::after{content:"";position:absolute;inset-inline:0;top:52%;height:1.5px;background:currentColor;transform:scaleX(0);transform-origin:0 50%;pointer-events:none}
.lm[dir=rtl] .mo-strike::after{transform-origin:100% 50%}
.mo-done .mo-strike::after,.mo-strike.mo-done::after{transform:none;transition:transform 250ms ${E.out}}
.mo-done .mo-strike,.mo-strike.mo-done{opacity:.5;transition:opacity 250ms linear}
`], [/toast/, `
/* toast stack: the toast being replaced steps back and fades while the new one comes up */
.toast.mo-prev{animation:mo-toastb ${D.toast}ms ${E.out} forwards;pointer-events:none}
@keyframes mo-toastb{from{opacity:1;transform:translateX(-50%)}to{opacity:0;transform:translate(-50%,-10px) scale(.94)}}
`], [/mo-orb/, `
/* recording orb: one soft blue light behind the record control; it follows the input level, breathes when paused */
.mo-orb{--orb:color-mix(in srgb,var(--tint) 45%,transparent);animation:mo-level 2.6s linear infinite}
.mo-orb.paused{animation:mo-breathe ${D.breathe}ms ${E.inOut} infinite alternate}
.mo-orb.saved{animation:mo-settle 420ms ${E.out} forwards}
@keyframes mo-level{0%{box-shadow:0 0 22px 4px var(--orb)}9%{box-shadow:0 0 30px 9px var(--orb)}17%{box-shadow:0 0 24px 5px var(--orb)}29%{box-shadow:0 0 40px 15px var(--orb)}38%{box-shadow:0 0 27px 7px var(--orb)}52%{box-shadow:0 0 34px 11px var(--orb)}61%{box-shadow:0 0 23px 5px var(--orb)}74%{box-shadow:0 0 42px 16px var(--orb)}86%{box-shadow:0 0 26px 6px var(--orb)}100%{box-shadow:0 0 22px 4px var(--orb)}}
@keyframes mo-breathe{from{box-shadow:0 0 18px 2px var(--orb)}to{box-shadow:0 0 36px 12px var(--orb)}}
@keyframes mo-settle{to{box-shadow:0 0 0 0 transparent}}
`], [/mo-ink|mo-bloom/, `
/* Inkstead mark drawn as one pen stroke over a faint ghost; the glow blooms once */
.mo-ink path.ink{stroke-dasharray:var(--len,600);stroke-dashoffset:var(--len,600);animation:mo-ink 1.2s ${E.inOut} forwards}
.mo-ink.loop path.ink{animation:mo-inkl 1.8s ${E.inOut} infinite}
@keyframes mo-ink{to{stroke-dashoffset:0}}
@keyframes mo-inkl{0%{stroke-dashoffset:var(--len,600)}66%,100%{stroke-dashoffset:0}}
.mo-bloom{animation:mo-bloom 1.6s ${E.out} forwards}
@keyframes mo-bloom{0%{opacity:0}45%{opacity:.6}100%{opacity:.35}}
`], [/mo-flip|mo-through/, `
/* card flip: the card turns in from edge-on with its other side up (half turn, no overshoot); mirrored in RTL */
.mo-flip{animation:mo-flip ${D.flip / 2 + 100}ms ${E.smooth} backwards}
@keyframes mo-flip{from{transform:perspective(1200px) rotateY(-90deg)}}
.lm[dir=rtl] .mo-flip{animation-name:mo-flipr}
@keyframes mo-flipr{from{transform:perspective(1200px) rotateY(90deg)}}
/* fade through (switching places from the navigation bar): the new place fades in and grows from 92 % after a beat */
.mo-through{animation:mo-through 300ms ${E.smooth} 90ms backwards}
@keyframes mo-through{from{opacity:0;transform:scale(.92)}}
[data-motion=reduced] .mo-flip,[data-motion=reduced] .mo-through{animation:lm-fade-in 160ms linear backwards}
@media (prefers-reduced-motion:reduce){.mo-flip,.mo-through{animation:lm-fade-in 160ms linear backwards}}
`], [null, `
/* appearance switch: the window crossfades its colours once (fade token stretched to 350 ms, as Crossfade on Android) */
.mo-theming,.mo-theming *{transition:background-color 350ms linear,color 350ms linear,border-color 350ms linear,fill 350ms linear,stroke 350ms linear,box-shadow 350ms linear!important}
/* Reduce Motion (tweak or system) and Increase Contrast */
`], [/mo-reveal|mo-stagger/, `[data-motion=reduced] .mo-reveal,[data-motion=reduced] .mo-stagger>*{animation:lm-fade-in ${RED}ms linear backwards!important}
`], [/toast/, `[data-motion=reduced] .toast.mo-prev{display:none}
@media (prefers-reduced-motion:reduce){.toast.mo-prev{display:none}}
`], [/mo-ff/, `[data-motion=reduced] .mo-ff{animation:none}
`], [/mo-orb/, `[data-motion=reduced] .mo-orb{animation:none;box-shadow:0 0 28px 8px var(--orb)}
@media (prefers-reduced-motion:reduce){.mo-orb{animation:none!important;box-shadow:0 0 28px 8px var(--orb)}}
[data-contrast=more] .mo-orb{animation:none;box-shadow:none}
`], [/mo-ink|mo-bloom/, `[data-motion=reduced] .mo-ink path.ink{animation:none;stroke-dashoffset:0}
[data-motion=reduced] .mo-bloom{animation:none;opacity:.35}
@media (prefers-reduced-motion:reduce){.mo-ink path.ink{animation:none!important;stroke-dashoffset:0}}
[data-contrast=more] .mo-bloom{display:none}
`]];
  return B.filter(([k]) => !k || src == null || k.test(src)).map((b) => b[1]).join('').replace(/\/\*[^*]*\*\//g, '').replace(/\n+/g, '\n');
}

// Runtime. No timers in componentDidUpdate (the runtime checks): the Web Animations API does the timing.
const Q = TOKENS.quick, ST = TOKENS.standard, EM = TOKENS.emphasized;
const LOGIC = `
  // ---- Lumen motion runtime (kit/motion.js) ----
  get MO_PILLS() { return '.seg,.tabbar,.pl-chips,[data-pill]'; }
  get MO_VIEWS() { return '.mo-view,[data-mo-view]'; }
  get MO_SRC() { return '[data-ct],.tile-cell'; }
  _moRoot() { return typeof document === 'undefined' ? null : document.querySelector('.lm'); }
  _moOff(r) { return r.getAttribute('data-motion') === 'reduced' || (typeof matchMedia !== 'undefined' && matchMedia('(prefers-reduced-motion: reduce)').matches); }
  _moDir(r) { return r.getAttribute('dir') === 'rtl' ? -1 : 1; }
  _moNum(v) { const t = String(v).replace(/[\\u0660-\\u0669]/g, (d) => String(d.charCodeAt(0) - 0x660)); const m = t.match(/-?\\d+(\\.\\d+)?/); return m ? parseFloat(m[0]) : 0; }
  _moBox(el, c) { const a = el.getBoundingClientRect(), b = c.getBoundingClientRect(); const k = c.offsetWidth ? b.width / c.offsetWidth : 1; return { x: (a.left - b.left) / k, y: (a.top - b.top) / k, w: a.width / k, h: a.height / k }; }
  // Replay buttons on the motion boards: make the next view open from this element, as if it had been tapped.
  _moFrom(sel) { const el = typeof document === 'undefined' ? null : document.querySelector(sel); if (el) this._moTap = { t: Date.now(), back: false, edge: false, src: el.getBoundingClientRect(), rad: getComputedStyle(el).borderRadius }; }
  _moPre() {
    const r = this._moRoot(); if (!r) return;
    if (!this._moBound) { this._moBound = true; r.addEventListener('pointerdown', (e) => this._moDown(e), true); }
    const key = this.themeName ? this.themeName() : '';
    if (this._moTheme && key !== this._moTheme && !this._moOff(r)) { r.classList.add('mo-theming'); clearTimeout(this._moThT); this._moThT = setTimeout(() => r.classList.remove('mo-theming'), 460); }
    this._moTheme = key;
  }
  _moDown(e) {
    const t = e.target; if (!t || !t.closest) return;
    const view = t.closest(this.MO_VIEWS) || t.closest('.lm-screen'); const src = t.closest(this.MO_SRC);
    this._moTap = { t: Date.now(), src: src && view && view.contains(src) ? src.getBoundingClientRect() : null, rad: src ? getComputedStyle(src).borderRadius : '0px' };
  }
  _moGhost(c, cur, a, b) {
    cur.animate([{ top: (a.y - b.y) + 'px', left: (a.x - b.x) + 'px', right: ((b.x + b.w) - (a.x + a.w)) + 'px', bottom: ((b.y + b.h) - (a.y + a.h)) + 'px' }, { top: '0px', left: '0px', right: '0px', bottom: '0px' }], { duration: ${Q.ms + 60}, easing: '${E.smooth}', pseudoElement: '::before' });
  }
  _mo() {
    const r = this._moRoot(); if (!r) return; const off = this._moOff(r); const d = this._moDir(r);
    const seen = this._moSeen || (this._moSeen = new WeakMap()); const first = !this._moReady; this._moReady = true;
    const fade = (el, out) => el.animate(out ? [{ opacity: 1 }, { opacity: 0 }] : [{ opacity: 0 }, { opacity: 1 }], { duration: ${RED}, fill: out ? 'forwards' : 'none' });
    // number roll and content swap: only what changed moves; counting up rises from below, down drops from above
    r.querySelectorAll('[data-roll]').forEach((el) => { const v = el.textContent; const p = seen.get(el); seen.set(el, v); if (first || p == null || p === v) return;
      if (off) { fade(el); return; }
      if (el.getAttribute('data-roll') === 'swap') { el.animate([{ transform: 'translateY(10px)', filter: 'blur(4px)', opacity: 0 }, { transform: 'none', filter: 'none', opacity: 1 }], { duration: ${D.base + 60}, easing: '${E.smooth}' }); return; }
      const up = this._moNum(v) >= this._moNum(p) ? 1 : -1;
      el.animate([{ transform: 'translateY(' + (up * 42) + '%)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: ${D.base + 40}, easing: '${E.smooth}' }); });
    // sliding selection pill: exactly one selected item before and after
    r.querySelectorAll(this.MO_PILLS).forEach((c) => { const on = Array.prototype.filter.call(c.children, (x) => x.classList.contains('on'));
      const cur = on.length === 1 ? on[0] : null; const prev = seen.get(c); const box = cur ? this._moBox(cur, c) : null; seen.set(c, cur ? { el: cur, box } : null);
      if (first || off || !cur || !prev || prev.el === cur || !prev.el.isConnected) return; this._moGhost(c, cur, prev.box, box); });
    // @if deck
    // card deck: the template keeps the rated card for the move (.mo-leave); the next card comes up from behind
    r.querySelectorAll('[data-deck]').forEach((el) => { const k = el.getAttribute('data-deck'); const p = seen.get(el); seen.set(el, k); if (first || p == null || p === k) return;
      if (off) { fade(el); return; }
      el.animate([{ transform: 'translateY(6px) scale(.97)', opacity: 0.6 }, { transform: 'none', opacity: 1 }], { duration: ${ST.ms}, easing: '${E.smooth}' }); });
    // @fi
    // @if views
    // pages: push slides the new page in from the trailing edge over the old one (which moves a third and dims), pop
    // slides the top page out; a tile or card opens with the zoom transition. The old page stays mounted (mo-oldv).
    const tp = this._moTap; let used = false;
    if (this._moFlow) r.querySelectorAll('[data-mo-pin]').forEach((el) => { if (!el.classList.contains('mo-oldv')) this._moUnpin(el); });
    r.querySelectorAll(this.MO_VIEWS).forEach((v) => { if (seen.has(v)) return; seen.set(v, 1); if (first || v.classList.contains('mo-oldv')) return;
      const o = r.querySelector('.mo-oldv'); const recent = tp && Date.now() - tp.t < 1500; used = used || !!recent; const back = o && o.classList.contains('back');
      // iPad content column (the iPad branch of screens() in gen/places/lib.js): views sit in the page flow, so the old
      // one is pinned over the new one's box for the move (_moFlow)
      if (o && this._moFlow && (o.hasAttribute('data-mo-pin') || getComputedStyle(o).position === 'static')) { this._moFlow(v, o, back ? 'back' : o.classList.contains('swap') ? 'swap' : recent && tp.src ? 'ct' : 'push', d, off, recent ? tp : null); return; }
      if (off) { fade(v); if (o) fade(o, true); return; }
      const z = (el, n) => { el.style.zIndex = n; };
      if (back) { o.animate([{ transform: 'none' }, { transform: 'translateX(' + (d * 100) + '%)' }], { duration: ${EM.ms - 140}, easing: '${E.smooth}', fill: 'forwards' });
        v.animate([{ transform: 'translateX(' + (-d * 30) + '%)', filter: 'brightness(.94)' }, { transform: 'none', filter: 'none' }], { duration: ${EM.ms - 140}, easing: '${E.smooth}' }); return; }
      if (recent && tp.src && (o || v.hasAttribute('data-mo-view'))) { const vr = v.getBoundingClientRect(); const k = v.offsetWidth ? vr.width / v.offsetWidth : 1; const s = tp.src;
        const ins = [s.top - vr.top, vr.right - s.right, vr.bottom - s.bottom, s.left - vr.left].map((n) => Math.max(0, n / k).toFixed(1) + 'px').join(' ');
        z(v, 2); const a = v.animate([{ clipPath: 'inset(' + ins + ' round ' + tp.rad + ')', opacity: 0 }, { opacity: 1, offset: 0.3 }, { clipPath: 'inset(0px 0px 0px 0px round 0px)', opacity: 1 }], { duration: ${EM.ms}, easing: '${E.smooth}' }); a.onfinish = () => z(v, '');
        if (o) o.animate([{ filter: 'none' }, { filter: 'brightness(.9)' }], { duration: ${EM.ms}, fill: 'forwards' }); return; }
      if (!o) { v.animate([{ opacity: 0 }, { opacity: 1 }], { duration: ${D.base}, easing: '${E.out}' }); return; }
      o.animate([{ transform: 'none', filter: 'none' }, { transform: 'translateX(' + (-d * 30) + '%)', filter: 'brightness(.94)' }], { duration: ${EM.ms - 140}, easing: '${E.smooth}', fill: 'forwards' });
      z(v, 2); const a = v.animate([{ transform: 'translateX(' + (d * 100) + '%)', boxShadow: '0 0 0 rgba(0,0,0,0)' }, { transform: 'none', boxShadow: '-8px 0 24px rgba(0,0,0,.08)', offset: 0.9 }, { transform: 'none', boxShadow: '0 0 0 rgba(0,0,0,0)' }], { duration: ${EM.ms - 140}, easing: '${E.smooth}' }); a.onfinish = () => z(v, ''); });
    if (used) this._moTap = null;
    // @fi
  }`;

// Only boards wider than a phone carry the iPad content-column moves (kit/page.js), which keeps the heaviest iPhone
// boards under the 900 KB budget.
const LOGIC_PAD = `
  // iPad content column. The old view leaves the flow and is pinned on the new view's box; both take the column's
  // background for the move so a sliding page covers the one under it, as a navigation stack does. push: the new page
  // slides in from the trailing edge over the old one (which moves a third and dims), back: the top page slides out,
  // swap (a sibling picked in a sidebar or list): crossfade with the fade token, ct: zoom from the tapped tile or card.
  _moPin(o, v) { if (o.hasAttribute('data-mo-pin')) return; const w = o.offsetWidth; o.setAttribute('data-mo-pin', ''); Object.assign(o.style, { position: 'absolute', boxSizing: 'border-box', width: w + 'px', margin: '0px' }); o.style.top = v.offsetTop + 'px'; o.style.left = v.offsetLeft + 'px'; }
  _moUnpin(el) { el.removeAttribute('data-mo-pin'); el.getAnimations().forEach((a) => a.cancel()); ['position', 'boxSizing', 'width', 'margin', 'top', 'left', 'background', 'zIndex'].forEach((k) => { el.style[k] = ''; }); }
  _moBg(el) { for (let p = el.parentElement; p; p = p.parentElement) { const c = getComputedStyle(p).backgroundColor; if (c && c !== 'transparent' && !c.endsWith(', 0)')) return c; } return ''; }
  _moFlow(v, o, mode, d, off, tp) {
    this._moPin(o, v);
    if (off) { o.animate([{ opacity: 1 }, { opacity: 0 }], { duration: ${RED}, fill: 'forwards' }); v.animate([{ opacity: 0 }, { opacity: 1 }], { duration: ${RED} }); return; }
    if (mode === 'swap') { o.animate([{ opacity: 1 }, { opacity: 0 }], { duration: ${D.quick - 60}, easing: '${E.out}', fill: 'forwards' }); v.animate([{ opacity: 0 }, { opacity: 0, offset: 0.3 }, { opacity: 1 }], { duration: ${D.quick + 60}, easing: '${E.out}' }); return; }
    const bg = this._moBg(v); const keep = (el, z) => { el.style.background = bg; el.style.zIndex = z; if (getComputedStyle(el).position === 'static') el.style.position = 'relative'; };
    const done = (a, el) => { a.onfinish = () => { el.style.background = ''; el.style.zIndex = ''; if (!el.hasAttribute('data-mo-pin')) el.style.position = ''; }; };
    const T = ${EM.ms - 140};
    if (mode === 'back') { keep(o, 3); keep(v, 1); o.animate([{ transform: 'none' }, { transform: 'translateX(' + (d * 100) + '%)' }], { duration: T, easing: '${E.smooth}', fill: 'forwards' });
      done(v.animate([{ transform: 'translateX(' + (-d * 30) + '%)', filter: 'brightness(.94)' }, { transform: 'none', filter: 'none' }], { duration: T, easing: '${E.smooth}' }), v); return; }
    keep(o, 0); keep(v, 2);
    if (mode === 'ct' && tp && tp.src) { const vr = v.getBoundingClientRect(); const k = v.offsetWidth ? vr.width / v.offsetWidth : 1; const s = tp.src;
      const ins = [s.top - vr.top, vr.right - s.right, vr.bottom - s.bottom, s.left - vr.left].map((n) => Math.max(0, n / k).toFixed(1) + 'px').join(' ');
      done(v.animate([{ clipPath: 'inset(' + ins + ' round ' + tp.rad + ')', opacity: 0 }, { opacity: 1, offset: 0.3 }, { clipPath: 'inset(0px 0px 0px 0px round 0px)', opacity: 1 }], { duration: ${EM.ms}, easing: '${E.smooth}' }), v);
      o.animate([{ opacity: 1 }, { opacity: 0 }], { duration: ${EM.ms}, fill: 'forwards' }); return; }
    o.animate([{ transform: 'none', filter: 'none', opacity: 1 }, { transform: 'translateX(' + (-d * 30) + '%)', filter: 'brightness(.94)', opacity: 0 }], { duration: T, easing: '${E.smooth}', fill: 'forwards' });
    done(v.animate([{ transform: 'translateX(' + (d * 100) + '%)' }, { transform: 'none' }], { duration: T, easing: '${E.smooth}' }), v);
  }
`;

// The runtime a board embeds: the card-deck and page-move parts only where the markup has their hooks (src: the
// board's markup and logic), the iPad column moves only when wide; indentation and comment lines are dropped.
const HOOKS = { deck: /data-deck/, views: /mo-view|data-mo-view/ };
function logic(src, wide) {
  const keep = (k) => src == null || wide || HOOKS[k].test(src);
  const out = (LOGIC + (wide ? LOGIC_PAD : '')).replace(/\/\/ @if (\w+)\n([\s\S]*?)\/\/ @fi\n/g, (m, k, body) => (keep(k) ? body : ''));
  return out.replace(/^[ \t]+/gm, '').replace(/^\/\/.*\n/gm, '');
}

module.exports = { TOKENS, CSS, LOGIC, LOGIC_PAD, logic, roll, swap, RED };
