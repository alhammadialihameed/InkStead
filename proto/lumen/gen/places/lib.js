// Places helpers: a small registry that turns static "patches" into handlers and flags, plus the
// iPad and iPhone frames every Places Area uses. Built only on the Lumen kit.
'use strict';
const path = require('path');
const KIT = path.join(__dirname, '../../kit');
const { artboard, write } = require(KIT + '/page');
const S = require(KIT + '/shell');
const Th = require(KIT + '/tiles');
const K = require(KIT + '/ink');
const C = require(KIT + '/content');
const T = require(KIT + '/tokens');
const { icon, folderDot } = require(KIT + '/icons');

const OUT = path.join(__dirname, '../../project');
const sane = (v) => String(v).replace(/[^A-Za-z0-9]/g, '_');

// Area registry. A.h(name, patch) registers a handler and returns its hole name ('H.name').
// Patch keys: plain state keys are set; $toggle: 'key' | [keys]; $toast: 'text'; $seq: [[ms, patch], ...];
// $back: true pops the iPhone stack (state.stack). $push: 'view' pushes the current view.
// A.is(key, val) -> 'F.key__val' (boolean). A.on(key, val, cls) -> 'O.key__val' ('on' or '').
function area(device) {
  const patches = {}, flags = new Map();
  let auto = 0;
  const A = {
    device, ipad: device === 'ipad', iphone: device === 'iphone',
    h(name, patch) {
      if (typeof name === 'object') { patch = name; name = 'a' + (auto++); }
      if (patches[name] && JSON.stringify(patches[name]) !== JSON.stringify(patch)) throw new Error('handler clash ' + name);
      patches[name] = patch; return 'H.' + name;
    },
    // anonymous handler shortcut
    x(patch) { const js = JSON.stringify(patch); let h = 5381; for (let i = 0; i < js.length; i++) h = ((h * 33) ^ js.charCodeAt(i)) >>> 0; return A.h('x' + h.toString(36), patch); },
    is(key, val) { flags.set(key + '__' + sane(val), [key, val]); return 'F.' + key + '__' + sane(val); },
    on(key, val, cls = 'on') { flags.set(key + '__' + sane(val), [key, val]); A._cls = A._cls || {}; A._cls[key + '__' + sane(val)] = cls; return 'O.' + key + '__' + sane(val); },
    href: (a) => S.href(device, a),
    patches, flags,
  };
  return A;
}

// Base logic shared by every Places artboard. `more(s)` (optional, per Area) adds computed holes.
function logic(A, more = '') {
  const fl = [...A.flags.values()];
  const cls = A._cls || {};
  return `
  applyPatch(p) {
    const s = this.state, out = {};
    Object.keys(p).forEach((k) => {
      const v = p[k];
      if (k === '$toggle') [].concat(v).forEach((t) => { out[t] = !s[t]; });
      else if (k === '$toast') { out.toast = v; if (!('toastAct' in p)) out.toastAct = null; }
      else if (k === '$seq') { setTimeout(() => this.play(v.map(([ms, q]) => [ms, () => this.patchState(q)])), 0); }
      else if (k === '$back') { const st = (s.stack || []).slice(); out.view = st.pop() || '${A.home || 'home'}'; out.stack = st;${A.iphone ? " out.pprev = s.view; out.pdir = 'back';" : ''} }
      else if (k === '$push') { out.stack = (s.stack || []).concat([s.view]); out.view = v;${A.iphone ? " out.pprev = s.view; out.pdir = 'push';" : ''} }
      else if (k === '$inc') Object.keys(v).forEach((t) => { out[t] = (s[t] || 0) + v[t]; });
      else if (k === '$call') { setTimeout(() => this[v](), 0); }
      else out[k] = v;
    });
    if (out.toast) { clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
    // motion (kit/motion.js): the page being left stays mounted for the push or pop, and a replaced toast steps back
    // iPad content column: every change between screens() views keeps the old one for the move too (push to a child,
    // back to a parent, swap between siblings); kit/motion.js _moFlow pins it in place.
    ${A.ipad ? `if ('view' in out && !('pprev' in out) && out.view !== s.view && ${JSON.stringify(A._views || [])}.indexOf(s.view) >= 0) { const PA = ${JSON.stringify(A._parents || {})}; const up = (a, b) => { for (let x = PA[a]; x; x = PA[x]) if (x === b) return true; return false; }; out.pprev = s.view; out.pdir = up(s.view, out.view) ? 'back' : up(out.view, s.view) ? 'push' : 'swap'; }` : ''}
    if (out.pprev) { clearTimeout(this._ppT); this._ppT = setTimeout(() => this.setState({ pprev: null }), ${require('../../kit/tokens').motion.dur.page - 60}); }
    if ('toast' in out && s.toast && out.toast && out.toast !== s.toast) { out.toastPrev = s.toast; clearTimeout(this._tpT); this._tpT = setTimeout(() => this.setState({ toastPrev: null }), ${require('../../kit/tokens').motion.dur.toast + 40}); }
    return out;
  }
  patchState(p) { return this.applyPatch(p); }
  hmap() {
    if (!this._H) {
      const P = ${JSON.stringify(A.patches)};
      this._H = {};
      Object.keys(P).forEach((k) => { this._H[k] = (e) => { if (e && e.stopPropagation) e.stopPropagation(); this.setState(this.applyPatch(P[k])); }; });
    }
    return this._H;
  }
  vals(b) {
    const s = this.state, F = {}, O = {}, CL = ${JSON.stringify(cls)};
    ${JSON.stringify(fl)}.forEach(([k, v]) => { const id = k + '__' + String(v).replace(/[^A-Za-z0-9]/g, '_'); F[id] = s[k] === v; O[id] = s[k] === v ? (CL[id] || 'on') : ''; });
    const base = { H: this.hmap(), F, O, S: s, toastOn: !!s.toast, toastText: s.toast || '' };
    base.toastAct = s.toastAct != null && s.toastAct !== undefined && s.toastAct !== '' ? s.toastAct : (/^(Moved|Deleted|Restored|Removed|Trash emptied|Declined|Merged|Renamed|Tag removed|Task done|Done|Pinned|Unpinned|Duplicated|Archived|Kept|Version kept|Everything restored|Stopped|Link stopped|Summary inserted|Parameters reset|.* removed)/.test(s.toast || '') ? 'Undo' : '');
    base.toastHasAct = !!base.toastAct;
    base.toastPrevOn = !!(s.toastPrev && s.toast); base.toastPrevText = s.toastPrev || '';
    const VIS = {}, UND = {}; ${JSON.stringify(A._views || [])}.forEach((id) => { const k = id.replace(/[^A-Za-z0-9]/g, '_'); VIS[k] = s.view === id || (s.pprev === id && s.view !== id); UND[k] = s.pprev === id && s.view !== id ? 'mo-oldv' + (s.pdir === 'back' ? ' back' : s.pdir === 'swap' ? ' swap' : '') : ''; });
    base.VIS = VIS; base.UND = UND;
    return Object.assign(base, this.more ? this.more(s, base) : {});
  }
  ${more}`;
}

const EXTRA_CSS = `
.pl-scroll{overflow-y:auto;overflow-x:hidden;scrollbar-width:none}
.pl-scroll::-webkit-scrollbar{display:none}
.pl-edge{position:absolute;left:0;right:0;top:0;height:112px;pointer-events:none;z-index:15;background:linear-gradient(180deg,var(--pl-edge,var(--bg)) 0,var(--pl-edge,var(--bg)) 44%,transparent)}
.pl-grouped{--pl-edge:var(--bg2)}
.pl-h2{font:700 20px/25px Inter;letter-spacing:-.35px}
.pl-h3{font:600 15px/20px Inter;letter-spacing:-.2px}
.pl-sec{display:flex;align-items:baseline;justify-content:space-between;margin:28px 0 12px}
.pl-card{background:var(--card);border-radius:24px}
.pl-pad{padding:16px 18px}
.pl-grid{display:grid;gap:18px}
.pl-tag{display:inline-flex;align-items:center;gap:5px;font:500 12.5px Inter;color:var(--label2)}
.pl-kbd{display:inline-flex;align-items:center;justify-content:center;min-width:22px;height:22px;padding:0 6px;border-radius:6px;background:var(--fill);font:600 12px Inter;color:var(--label2)}
.pl-chips{display:flex;gap:8px;flex-wrap:wrap}
.pl-hit{background:color-mix(in srgb,var(--hl-y) 70%,transparent);border-radius:3px;padding:0 1px}
.pl-check{width:26px;height:26px;border-radius:50%;border:1.6px solid var(--label4);display:flex;align-items:center;justify-content:center;flex-shrink:0;transition:background-color 180ms,border-color 180ms}
.pl-check.done{background:var(--tint);border-color:var(--tint);color:#fff}
.pl-check.flag{border-color:var(--danger)}
.pl-strike{position:relative}
.pl-done .pl-strike{color:var(--label3)}
.pl-done .pl-strike::after{content:'';position:absolute;left:0;right:0;top:50%;height:1.5px;background:var(--label3);transform-origin:0 50%;animation:lm-strike 320ms cubic-bezier(.2,.8,.2,1) both}
.lm[dir=rtl] .pl-done .pl-strike::after{transform-origin:100% 50%}
.pl-gone{animation:pl-collapse 520ms 380ms cubic-bezier(.4,0,.2,1) both;overflow:hidden}
@keyframes pl-collapse{from{max-height:80px;opacity:1}to{max-height:0;opacity:0;padding-top:0;padding-bottom:0}}
.pl-qr{display:grid;grid-template-columns:repeat(25,1fr);gap:0;background:#fff;padding:12px;border-radius:18px}
.pl-qr>i{aspect-ratio:1/1;display:block}
.pl-steps{display:flex;gap:6px}
.pl-steps>i{height:4px;flex:1;border-radius:2px;background:var(--fill3);transition:background-color 260ms}
.pl-steps>i.on{background:var(--tint)}
.pl-choice{display:flex;align-items:center;gap:14px;width:100%;text-align:left;padding:16px 18px;border-radius:22px;background:var(--card);box-shadow:inset 0 0 0 1px var(--sep);transition:box-shadow 180ms,background-color 180ms,transform 120ms}
.pl-choice:active{transform:scale(.985)}
.pl-choice.on{box-shadow:inset 0 0 0 2px var(--tint);background:color-mix(in srgb,var(--tint-soft) 55%,var(--card))}
.pl-radio{width:22px;height:22px;border-radius:50%;box-shadow:inset 0 0 0 1.6px var(--label4);flex-shrink:0;position:relative}
.pl-choice.on .pl-radio{box-shadow:inset 0 0 0 7px var(--tint)}
.pl-ic{width:44px;height:44px;border-radius:13px;display:flex;align-items:center;justify-content:center;flex-shrink:0;background:var(--fill);color:var(--label)}
.pl-avatar{width:32px;height:32px;border-radius:50%;display:flex;align-items:center;justify-content:center;font:700 12.5px Inter;color:#fff;flex-shrink:0;box-shadow:0 0 0 2px var(--card)}
.pl-online{position:absolute;right:-1px;bottom:-1px;width:10px;height:10px;border-radius:50%;background:var(--success);box-shadow:0 0 0 2px var(--card)}
.pl-ai{background:linear-gradient(135deg,color-mix(in srgb,var(--ai-soft) 85%,var(--card)),var(--card) 70%)}
.pl-src{display:inline-flex;align-items:center;gap:5px;height:26px;padding:0 9px;border-radius:999px;background:var(--fill);font:600 12px Inter;color:var(--label);white-space:nowrap}
.pl-src b{font:700 10.5px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--ai);background:var(--ai-soft);border-radius:5px;padding:1px 5px}
.pl-ref{font:700 10px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--ai);vertical-align:super;margin-left:1px}
.pl-typing>i{display:inline-block;width:6px;height:6px;border-radius:50%;background:var(--label3);margin-right:4px;animation:lm-pulse 1s infinite}
.pl-typing>i:nth-child(2){animation-delay:.15s}.pl-typing>i:nth-child(3){animation-delay:.3s}
.pl-bar{height:6px;border-radius:3px;background:var(--fill3);overflow:hidden}
.pl-bar>i{display:block;height:100%;border-radius:3px;background:var(--tint);transition:width 600ms cubic-bezier(.2,.8,.2,1)}
.pl-grow{animation:pl-grow 2.4s cubic-bezier(.4,0,.2,1) both}
@keyframes pl-grow{from{width:0}}
.pl-lockdot{width:14px;height:14px;border-radius:50%;box-shadow:inset 0 0 0 1.5px var(--on-dark,#fff);transition:background-color 120ms}
.pl-lockdot.on{background:var(--on-dark,#fff)}
.pl-key{width:78px;height:78px;border-radius:50%;display:flex;flex-direction:column;align-items:center;justify-content:center;background:rgba(255,255,255,.14);color:#fff;font:400 32px/1 Inter;transition:background-color 120ms}
.pl-key:active{background:rgba(255,255,255,.34)}
.pl-key small{font:600 9.5px Inter;letter-spacing:.16em;margin-top:2px;opacity:.8}
.pl-shake{animation:pl-shake 420ms both}
@keyframes pl-shake{20%,60%{transform:translateX(-10px)}40%,80%{transform:translateX(10px)}}
.pl-sel-wrap .tile{transition:transform 260ms cubic-bezier(.2,.8,.2,1),box-shadow 260ms}
.pl-wig .tile{animation:pl-wig .28s ease-in-out infinite alternate}
@keyframes pl-wig{from{transform:rotate(-.6deg)}to{transform:rotate(.6deg)}}
.pl-drag{position:absolute;z-index:40;pointer-events:none;transform:rotate(-4deg) scale(.9);filter:drop-shadow(0 18px 26px rgba(10,14,30,.3));animation:pl-drag 1.6s cubic-bezier(.4,0,.2,1) both}
@keyframes pl-drag{0%{transform:translate(0,0) rotate(0) scale(1)}35%{transform:translate(-10px,-12px) rotate(-4deg) scale(.92)}100%{transform:translate(var(--dx),var(--dy)) rotate(-4deg) scale(.5);opacity:.0}}
.pl-orbit{animation:lm-spin 2.6s linear infinite}
.pl-sweep{position:absolute;inset:0;border-radius:50%;background:conic-gradient(from 0deg,transparent 0 70%,color-mix(in srgb,var(--tint) 40%,transparent));animation:lm-spin 2.4s linear infinite}
.pl-sweep-wrap{position:relative;width:150px;height:150px;border-radius:50%}
.pl-sweep-wrap>.pl-ringline{position:absolute;border-radius:50%;box-shadow:inset 0 0 0 1px var(--sep-strong)}
.pl-ban{display:flex;align-items:center;gap:10px;padding:10px 14px;border-radius:16px;font:500 13.5px/18px Inter}
.pl-ban.warn{background:color-mix(in srgb,var(--warn) 16%,var(--card));}
.pl-ban.bad{background:var(--danger-soft);color:var(--label)}
.pl-ban.info{background:var(--tint-soft)}
.pl-ban.ok{background:var(--success-soft)}
.pl-op{font:600 13px 'SF Mono',Menlo,monospace;color:var(--tint-text)}
.pl-tok{display:inline-flex;align-items:center;gap:4px;height:28px;padding:0 6px 0 10px;border-radius:8px;background:var(--tint-soft);color:var(--tint-text);font:600 13px Inter;white-space:nowrap}
.pl-mark{display:inline-block;width:3px;border-radius:2px;background:var(--tint);margin-right:8px;align-self:stretch}
.pl-twopane{position:absolute;display:flex;gap:0}
.pl-cal{display:grid;grid-template-columns:repeat(7,1fr);gap:2px;text-align:center}
.pl-cal>button,.pl-cal>span{height:36px;width:36px;margin:0 auto;display:flex;align-items:center;justify-content:center;border-radius:50%;font:500 14px 'Inter Tight',Inter,system-ui,sans-serif}
.pl-cal>button.on{background:var(--tint-fill);color:#fff;font-weight:700}
.pl-cal>button.today{color:var(--tint-text);font-weight:700}
.pl-cal>span{font:600 11px Inter;color:var(--label3);height:22px;width:auto}
.pl-curve{fill:none;stroke:var(--tint);stroke-width:2.5;stroke-linecap:round;transition:d 300ms}
.pl-hand{font-family:Caveat;font-weight:600}
`;

// ---------------- frames ----------------
// iPad: sidebar + scrolling content area (x 304..1156) + optional toolbar + toast.
function ipadFrame(A, o) {
  const grouped = o.grouped ? ' pl-grouped' : '';
  return `${S.sidebarEcho()}
${S.statusBar('ipad')}
${S.ipadSidebar({ active: o.active, handlers: o.handlers || {}, sync: o.sync || 'ok' })}
${o.raw || `<main class="pl-scroll${grouped}" id="main" style="position:absolute;left:290px;top:0;width:890px;bottom:0;padding:${o.top ?? 86}px 24px ${o.bottom ?? 110}px 14px;${o.mainStyle || ''}">${o.body}</main>`}
<div class="pl-edge${grouped}" style="left:290px;height:96px;z-index:15"></div>
${o.toolbar ? o.toolbar : ''}
${o.overlay || ''}
${toastHole(A, 40)}`;
}
// iPhone page: status bar, scroll area with large title, fixed glass buttons, optional tab bar.
function phonePage(A, o) {
  const top = o.large === false ? 112 : 104;
  const title = o.large === false ? '' : `${o.over ? `<div class="nav-over">${o.over}</div>` : '<div style="height:16px"></div>'}<h1 class="nav-large" style="margin:${o.over ? 6 : 0}px 0 ${o.titleGap ?? 18}px">${o.title}</h1>`;
  const nav = S.iphoneNavBar({ title: o.large === false ? o.title : '', sub: o.sub, leading: o.leading, trailing: o.trailing, titleRight: o.titleRight });
  return `<section class="${o.cls ?? ''}" style="position:absolute;inset:0;${o.grouped ? 'background:var(--bg2);' : ''}${o.style || ''}">
<div class="pl-scroll${o.grouped ? ' pl-grouped' : ''}" style="position:absolute;inset:0;padding:${top}px 16px ${o.tab === false ? 50 : 120}px">${title}${o.body}</div>
<div class="pl-edge${o.grouped ? ' pl-grouped' : ''}" style="height:${o.edge ?? 110}px"></div>
${nav}
${o.extra || ''}
</section>`;
}
function phoneFrame(A, o) {
  return `${S.statusBar('iphone')}
${o.body}
${o.tab ? S.iphoneTabBar({ active: o.tab, handlers: o.tabHandlers || {} }) : ''}
${o.overlay || ''}
${toastHole(A, o.tab ? 104 : 40)}
${S.homeIndicator()}`;
}
function toastHole(A, bottom) {
  A.h('toastOff', { toast: null });
  // the toast being replaced steps back behind the new one (kit/motion.js .toast.mo-prev); the text swaps in place
  return `<sc-if value="{{ toastPrevOn }}" hint-placeholder-val="{{ false }}"><div class="toast mo-prev" aria-hidden="true" style="bottom:${bottom}px">${icon('check', 18, { sw: 2.4 })}<span>{{ toastPrevText }}</span></div></sc-if><sc-if value="{{ toastOn }}" hint-placeholder-val="{{ false }}"><div class="toast anim-toast" role="status" style="bottom:${bottom}px">${icon('check', 18, { sw: 2.4 })}<span data-roll="swap">{{ toastText }}</span><sc-if value="{{ toastHasAct }}" hint-placeholder-val="{{ true }}"><button class="btn btn-plain" style="height:36px" onClick="{{ H.toastOff }}">{{ toastAct }}</button></sc-if></div></sc-if>`;
}

// ---------------- small builders ----------------
const ctl = (o, inner, cls, style) => S.control(o, inner, cls, style);
function btn(label, o = {}) { return ctl(o, (o.icon ? icon(o.icon, o.isz || 17, { sw: 2 }) : '') + label, `btn ${o.kind ? 'btn-' + o.kind : 'btn-gray'}${o.s ? ' btn-s' : ''}${o.l ? ' btn-l' : ''}${o.wide ? ' btn-wide' : ''}${o.cls ? ' ' + o.cls : ''}`, o.style); }
function chip(label, o = {}) { return ctl(o, (o.icon ? icon(o.icon, 15, { sw: 2 }) : '') + (o.dot ? `<span class="dot" style="background:${o.dot}"></span>` : '') + label + (o.chev ? icon('chevDown', 13, { sw: 2.4 }) : ''), `chip${o.s ? ' chip-s' : ''}${o.on ? ` {{ ${o.on} }}` : ''}${o.tinted ? ' tinted' : ''}`, o.style); }
function sec(title, right = '', o = {}) { return `<div class="pl-sec" style="${o.style || ''}"><h2 class="pl-h2">${title}</h2>${right}</div>`; }
function card(inner, o = {}) { return `<div class="pl-card${o.shadow ? ' card-shadow' : ''} ${o.cls || ''}" style="${o.pad === false ? '' : 'padding:16px 18px;'}${o.style || ''}">${inner}</div>`; }
function label(t, o = {}) { return `<div class="list-label" style="padding:${o.pad ?? '22px 20px 7px'}">${t}</div>`; }
function foot(t) { return `<div class="list-foot">${t}</div>`; }
function aiBadge() { return '<span class="badge-ai">' + icon('sparkle', 11, { sw: 2.2 }) + 'AI</span>'; }
function avatar(initials, color, o = {}) { return `<span class="pl-avatar" style="background:${color};${o.size ? `width:${o.size}px;height:${o.size}px;` : ''}position:relative;${o.style || ''}">${initials}${o.online ? '<i class="pl-online"></i>' : ''}</span>`; }
function check(cls = '', inner = '') { return `<span class="pl-check ${cls}">${inner}</span>`; }

// QR code drawn from a seeded pattern with three finder squares.
function qr(seed = 7, size = 180) {
  const r = K.rng(seed); const n = 25; let cells = '';
  const finder = (x, y) => (x < 7 && y < 7) || (x >= n - 7 && y < 7) || (x < 7 && y >= n - 7);
  const fcol = (x, y) => { const fx = x >= n - 7 ? x - (n - 7) : x, fy = y >= n - 7 ? y - (n - 7) : y; const ring = Math.max(Math.abs(fx - 3), Math.abs(fy - 3)); return ring === 3 || ring <= 1; };
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) { const on = finder(x, y) ? fcol(x, y) : (x === 7 || y === 7 || (x === n - 8 && y < 8) || (y === n - 8 && x < 8)) ? false : r() > 0.52; cells += `<i style="background:${on ? '#0B0B0F' : 'transparent'}"></i>`; }
  return `<div class="pl-qr" style="width:${size}px;height:${size}px" aria-label="Pairing code as a QR code" role="img">${cells}</div>`;
}

// Tile drawing for a doc at a given size.
function docArt(d, w, h) {
  switch (d.id) {
    case 'lec14': return Th.scaled(K.lecturePage(3, 'ipad'), 1180, 820, w, h, { paper: 'lined' });
    case 'ch3': return Th.pdfPage(w, h, { ink: true });
    case 'overstory': return Th.epubCover(w, h);
    case 'rovelli': return Th.epubCover2(w, h);
    case 'arBook': return Th.epubCoverAr(w, h);
    case 'arNote': return Th.mdPage(w, h, Th.MD.arNote);
    case 'morning': case 'morningNov': return Th.journalPage(w, h);
    case 'thesisOutline': return Th.mdPage(w, h, Th.MD.thesis);
    case 'sourdough': return Th.mdPage(w, h, Th.MD.sourdough);
    case 'reading': return Th.mdPage(w, h, Th.MD.reading);
    case 'labmeeting': return recordingTile(w, h);
    case 'orgchem': return Th.deckTile(w, h);
    case 'pset6': return Th.psetPage(w, h);
    case 'ch2': return Th.pdfPage(w, h, { v: 3 });
    case 'thesisPlan': return Th.whiteboardTile(w, h);
    case 'invoice': return Th.scanTile(w, h);
    case 'slides': return Th.slidesTile(w, h);
    case 'readingLog': return baseTile(w, h);
    case 'todo': return todoTile(w, h);
    case 'lec13': return Th.coverFor(w, h, 'physics', 'Lecture 13', 'Physics 201');
    case 'studio': return Th.coverFor(w, h, 'studio', 'Studio', 'sketches');
    case 'dinners': return Th.coverFor(w, h, 'recipes', 'Weeknight', 'dinners');
    case 'labbook': return Th.coverFor(w, h, 'thesis', 'Lab book', 'Thesis');
    case 'fieldnotes': return Th.coverFor(w, h, 'journal', 'Field notes', 'Journal');
    case 'welcome': return welcomeTile(w, h);
    default: return Th.scribblePage(w, h, { seed: 5 });
  }
}
// Own copies of waveBars / recordingTile: the kit's waveBars builds into a string with .push (throws).
function waveBars(n, w, h, o = {}) {
  const r = K.rng(o.seed ?? 42); const bw = w / n; const bars = [];
  for (let i = 0; i < n; i++) {
    const a = 0.18 + Math.abs(Math.sin(i * 0.7) * 0.5 + Math.sin(i * 0.23) * 0.3) * 0.9 + r() * 0.25;
    const bh = Math.max(2, Math.min(1, a) * h);
    const played = i / n < (o.played ?? 0);
    bars.push(`<rect x="${(i * bw).toFixed(1)}" y="${((h - bh) / 2).toFixed(1)}" width="${(bw * (o.fill ?? 0.55)).toFixed(1)}" height="${bh.toFixed(1)}" rx="${(bw * 0.27).toFixed(1)}" style="fill:${played ? (o.on || 'var(--label)') : 'var(--label4)'}${o.anim ? `;animation-delay:${(i * 53) % 900}ms` : ''}"${o.anim ? ' class="anim-wave"' : ''}/>`);
  }
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" aria-hidden="true" style="display:block">${bars.join('')}</svg>`;
}
function recordingTile(w, h, o = {}) {
  return `<div style="position:absolute;inset:0;background:var(--card2)">
<div style="position:absolute;left:14px;right:14px;top:${(h * 0.29).toFixed(1)}px">${waveBars(30, w - 28, h * 0.34, { played: o.played ?? 0.38 })}</div>
<div style="position:absolute;left:12px;bottom:11px;display:flex;align-items:center;gap:7px"><span style="width:26px;height:26px;border-radius:50%;background:var(--label);color:var(--bg);display:flex;align-items:center;justify-content:center">${icon('playFill', 12, { color: 'currentColor' })}</span><span class="num" style="font:600 13px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label)">${o.time ?? '42:18'}</span></div>
<div style="position:absolute;left:12px;top:10px;font:600 9px Inter;letter-spacing:.08em;color:var(--label2);text-transform:uppercase">${o.label ?? 'Transcript'}</div></div>`;
}
function baseTile(w, h) {
  const rows = ['The Overstory', 'Seven Brief Lessons', 'Entangled Life', 'Braiding Sweetgrass', 'The Dispossessed', 'Piranesi'];
  return `<div style="position:absolute;inset:0;background:var(--card);padding:10px 9px;font:500 7.5px/1 Inter;color:var(--label2)"><div style="font:700 9px Inter;color:var(--label);margin-bottom:7px">Reading log</div>${rows.map((r, i) => `<div style="display:flex;gap:4px;border-top:.5px solid var(--sep);padding:4px 0"><span style="flex:1;color:var(--label)" class="ellip">${r}</span><span style="width:20px;height:8px;border-radius:3px;background:${['#CFE8D4', '#FBE3B0', '#DCE6FB'][i % 3]}"></span></div>`).join('')}</div>`;
}
function todoTile(w, h) {
  const rows = ['(A) Problem set 6 +physics due:2026-12-09', 'Email Dr. Okafor +thesis', 'Feed starter @home rec:1d', 'Read Ch. 3.4 due:2026-12-10', 'Book optical trap +thesis'];
  return `<div style="position:absolute;inset:0;background:var(--card);padding:10px 9px;font:500 7.5px/11px 'SF Mono',Menlo,monospace;color:var(--label)"><div style="font:700 9px Inter;margin-bottom:6px">todo.txt</div>${rows.map((r) => `<div class="ellip">${r.replace(/(\+\w+|@\w+)/g, '<span style="color:var(--tint-text)">$1</span>')}</div>`).join('')}</div>`;
}
function welcomeTile(w, h) {
  return `<div class="page" style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px"><span class="sb-mark" style="width:${(w * 0.26).toFixed(0)}px;height:${(w * 0.26).toFixed(0)}px;border-radius:${(w * 0.07).toFixed(0)}px">${K.brandStroke(w * 0.15)}</span><span class="pl-hand" style="font-size:${(w * 0.11).toFixed(1)}px;color:var(--ink-a)">Welcome</span></div>`;
}
const kindIcon = { notebook: 'notebook', note: 'note', pdf: 'pdf', epub: 'epub', recording: 'recording', deck: 'deck', whiteboard: 'whiteboard', scan: 'scan', slides: 'slides', base: 'base', todo: 'todoTxt', folder: 'folder' };
const kindName = { notebook: 'Notebook', note: 'Note', pdf: 'PDF', epub: 'ePub', recording: 'Recording', deck: 'Deck', whiteboard: 'Whiteboard', scan: 'Scan', slides: 'Slides', base: 'Database view', todo: 'todo.txt' };
const folderColor = (id) => (C.folder(id) || { color: '#8E8E93' }).color;
const folderName = (id) => (C.folder(id) || { name: 'Library' }).name;

// Screen stack. screens: [{ id, title, over, sub, body, back: parentId, right (iPad header markup), trailing (iPhone nav btns), grouped, first }]
// iPad: each screen is a branch of the content column with a header (and a back link when it has a parent).
// iPhone: each screen is a pushed page. go(A, id) returns a handler that opens a screen.
function go(A, id) { return A.ipad ? A.x({ view: id, menu: null }) : A.x({ $push: id, menu: null }); }
function screens(A, list, o = {}) {
  const back = A.h('back', { $back: true, menu: null });
  return list.map((sc) => {
    const first = sc.first || false;
    if (A.ipad) {
      const parent = list.find((x) => x.id === sc.back);
      const crumb = parent ? `<button class="tint" style="font:600 14px Inter;height:30px;display:flex;align-items:center;gap:2px;margin-bottom:2px" onClick="{{ ${A.ipad ? A.x({ view: parent.id, menu: null }) : back} }}">${icon('chevLeft', 16, { sw: 2.4 })}${parent.short || parent.title}</button>` : '';
      // iPad: the content column keeps the view being left for the move (VIS / UND); kit/motion.js moves both.
      A.is('view', sc.id); (A._views = A._views || []).includes(sc.id) || A._views.push(sc.id); (A._parents = A._parents || {})[sc.id] = parent ? parent.id : null;
      return `<sc-if value="{{ VIS.${sane(sc.id)} }}" hint-placeholder-val="{{ ${first} }}"><div class="mo-view {{ UND.${sane(sc.id)} }}">${sc.noHead ? '' : `<div style="display:flex;align-items:flex-end;justify-content:space-between;gap:16px;margin-bottom:${sc.gap ?? 20}px"><div style="min-width:0">${crumb}${sc.over ? `<div class="nav-over" style="margin-bottom:4px">${sc.over}</div>` : ''}<h1 class="t-large">${sc.title}</h1>${sc.sub ? `<div class="sec t-subhead" style="margin-top:2px">${sc.sub}</div>` : ''}</div>${sc.right || ''}</div>`}${sc.body}</div></sc-if>`;
    }
    const lead = sc.back || sc.leading ? (sc.leading || [{ icon: 'back', label: 'Back', onClick: back }]) : (sc.leadingRoot || []);
    // iPhone stack: kit/motion.js moves .mo-view pages (push, pop, zoom from a tile); the page being left stays
    // mounted for the move (VIS / UND from state pprev, see logic()).
    A.is('view', sc.id); (A._views = A._views || []).includes(sc.id) || A._views.push(sc.id);
    const k = sane(sc.id);
    return `<sc-if value="{{ VIS.${k} }}" hint-placeholder-val="{{ ${first} }}">${phonePage(A, { title: sc.phoneTitle || sc.title, over: sc.over, large: sc.large, sub: sc.sub, grouped: sc.grouped ?? o.grouped, cls: `mo-view {{ UND.${k} }}`, leading: lead, trailing: sc.trailing, body: (sc.phoneTop || '') + sc.body, tab: sc.tab, titleGap: sc.titleGap })}</sc-if>`;
  }).join('\n');
}

// iPad content column view that keeps the one being left for the move (kit/motion.js _moFlow): opens
// `<sc-if><div class="mo-view">`; the caller closes with `</div></sc-if>`. parent: the view the crumb goes back to (push /
// back), or null for a sibling (crossfade).
function tview(A, name, first, parent) {
  A.is('view', name); (A._views = A._views || []).includes(name) || A._views.push(name); (A._parents = A._parents || {})[name] = parent || null;
  const k = sane(name); return `<sc-if value="{{ VIS.${k} }}" hint-placeholder-val="{{ ${!!first} }}"><div class="mo-view {{ UND.${k} }}">`;
}

// Coverage rows collected by each Area.
function cov(rows, area, device = 'both') { return rows.map(([capability, core, how]) => ({ capability, core, device, artboard: area ? (device === 'both' ? `ipad|iphone/${area}` : `${device}/${area}`) : null, how })); }

function build(name, A, o) {
  const html = artboard({
    title: `Lumen · ${A.ipad ? 'iPad' : 'iPhone'} · ${o.title || name}`,
    w: A.ipad ? 1180 : 402, h: A.ipad ? 820 : 874,
    ink: !!o.ink,
    state: Object.assign({ toast: null, stack: [] }, o.state || {}),
    body: o.body,
    logic: logic(A, o.logic || '') + (o.mount ? `\n  componentDidMount() { ${o.mount} }` : ''),
    extraCss: EXTRA_CSS + (o.css || ''),
    rootStyle: o.rootStyle || '',
  });
  return write(path.join(OUT, A.device, name + '.dc.html'), html);
}

module.exports = { go, screens, tview, waveBars, recordingTile, area, logic, ipadFrame, phonePage, phoneFrame, btn, chip, sec, card, label, foot, aiBadge, avatar, check, qr, docArt, kindIcon, kindName, folderColor, folderName, cov, build, ctl, S, Th, K, C, T, icon, folderDot, EXTRA_CSS };
