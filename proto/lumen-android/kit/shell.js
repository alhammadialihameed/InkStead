// Lumen on Android: Material 3 Expressive components as markup strings for DC artboards.
// Same ground rules as the Apple kit: handlers are hole names (onClick: 'openMenu'), holes are
// dotted lookups, one hole per style attribute, no DOM building in logic.
'use strict';
const P = require('./paths');
const T = require('./tokens');
const K = require(P.LUMEN_KIT + '/ink');
const B = require(P.LUMEN_KIT + '/brand');

const h = (name) => `{{ ${name} }}`;
const attrClick = (o) => (o && o.onClick ? ` onClick="${h(o.onClick)}"` : '');
const cls = (...a) => a.filter(Boolean).join(' ');
const onCls = (on) => (on === true ? ' on' : typeof on === 'string' ? ` ${h(on)}` : '');

// Material Symbols Rounded glyph. flip: mirror in RTL (back arrows, chevrons, undo, list indents).
function ms(name, size = 24, o = {}) {
  return `<span class="m-ms no-tr${o.f ? ' f' : ''}${o.flip ? ' flip' : ''}${o.cls ? ' ' + o.cls : ''}" translate="no" aria-hidden="true" style="font-size:${size}px${o.c ? ';color:' + o.c : ''}">${name}</span>`;
}
const FLIP = new Set(['arrow_back', 'arrow_forward', 'chevron_left', 'chevron_right', 'undo', 'redo', 'format_indent_increase', 'format_indent_decrease', 'menu_open', 'send', 'logout', 'login', 'keyboard_arrow_left', 'keyboard_arrow_right', 'list', 'notes', 'reply', 'forward', 'last_page', 'first_page', 'open_in_new', 'view_sidebar']);
const ico = (name, size, o = {}) => ms(name, size, Object.assign({ flip: FLIP.has(name) }, o));

function ib(icon, label, o = {}) {
  return `<button class="m-ib${o.cls ? ' ' + o.cls : ''}${onCls(o.on)}" aria-label="${label}"${icon === 'arrow_back' ? ' data-back' : ''}${attrClick(o)}${o.disabled ? ' disabled' : ''}${o.style ? ` style="${o.style}"` : ''}>${ico(icon, o.size || 24, { f: o.f, c: o.c })}</button>`;
}
function btn(label, o = {}) {
  const k = o.kind || 'filled';
  return `<button class="m-btn ${k}${o.size ? ' ' + o.size : ''}${o.sq ? ' sq' : ''}${onCls(o.on)}${o.cls ? ' ' + o.cls : ''}"${attrClick(o)}${o.disabled ? ' disabled' : ''}${o.aria ? ` aria-label="${o.aria}"` : ''}${o.style ? ` style="${o.style}"` : ''}>${o.icon ? ico(o.icon, o.size === 'm' ? 24 : 18, { f: o.f }) : ''}${label ? `<span>${label}</span>` : ''}</button>`;
}
// Button groups. connected: true = the Expressive connected group (Write / Type / Photo).
function bgroup(items, o = {}) {
  return `<div class="${o.connected ? 'm-cbg' : 'm-bg'}" role="group"${o.label ? ` aria-label="${o.label}"` : ''}${o.style ? ` style="${o.style}"` : ''}>${items.map((it) => btn(it.label, Object.assign({ kind: o.connected ? 'tonal' : it.kind || 'tonal', size: o.size }, it))).join('')}</div>`;
}
function fab(o = {}) {
  const c = cls('m-fab', o.size === 'l' && 'l', o.label && 'ext', o.kind === 'primary' && 'primary', o.close && 'close', o.cls);
  return `<button class="${c}" aria-label="${o.aria || o.label || 'New'}"${attrClick(o)}${o.style ? ` style="${o.style}"` : ''}>${ico(o.icon || 'edit', o.size === 'l' ? 36 : 24)}${o.label ? `<span>${o.label}</span>` : ''}</button>`;
}
// FAB menu: up to six items above a round close button (M3 Expressive).
function fabMenu(o) {
  return `<div class="m-fabmenu"${o.style ? ` style="${o.style}"` : ''}>${o.items.map((it, i) => `<button class="m-fabitem m-a-pop" style="animation-delay:${(o.items.length - i) * 30}ms"${attrClick(it)}>${ico(it.icon, 24)}<span>${it.label}</span></button>`).join('')}
${fab({ icon: 'close', close: true, aria: 'Close', onClick: o.onClose, cls: 'm-a-pop', style: 'margin-top:4px' })}</div>`;
}

function statusBar(phone, o = {}) {
  return `<div class="m-sbar${phone ? ' ph' : ''}"${o.style ? ` style="${o.style}"` : ''}><span class="no-tr" translate="no">9:41</span><span class="ic">${ms('signal_cellular_alt', 17, { f: 1 })}${ms('wifi', 17, { f: 1 })}${ms('battery_full', 17, { f: 1 })}</span></div>`;
}
function topBar(o = {}) {
  const nav = o.nav ? ib(o.nav.icon || 'arrow_back', o.nav.label || 'Back', o.nav) : '';
  const acts = (o.actions || []).map((a) => (a.sep ? '<span style="width:1px;height:24px;background:var(--m-olv);margin:0 4px"></span>' : ib(a.icon, a.label, a))).join('');
  return `<div class="m-tab${o.cls ? ' ' + o.cls : ''}"${o.style ? ` style="${o.style}"` : ''}>${nav}<div class="tt"${o.nav ? '' : ' style="padding-inline-start:12px"'}><b>${o.title || ''}</b>${o.sub ? `<span>${o.sub}</span>` : ''}</div>${acts}</div>`;
}
function largeBar(o = {}) {
  const nav = o.nav ? ib(o.nav.icon || 'arrow_back', o.nav.label || 'Back', o.nav) : '';
  return `<div class="m-tabL"${o.style ? ` style="${o.style}"` : ''}><div class="row">${nav}<span style="flex:1"></span>${(o.actions || []).map((a) => ib(a.icon, a.label, a)).join('')}</div>${o.over ? `<div class="m-over" style="padding:0 16px">${o.over}</div>` : ''}<h1>${o.title}</h1>${o.sub ? `<div class="sub">${o.sub}</div>` : ''}</div>`;
}
function searchBar(o = {}) {
  const lead = o.lead === 'brand' ? `<span style="margin-inline-start:-4px;display:flex">${B.appIcon('arch', 30)}</span>` : ms(o.lead || 'search', 24);
  return `<div class="m-search"${o.style ? ` style="${o.style}"` : ''}${attrClick(o)}>${lead}${o.query ? `<span class="q">${o.query}</span>` : `<span class="ph">${o.placeholder || 'Search notes and handwriting'}</span>`}${(o.trailing || [{ icon: 'mic', label: 'Search by voice' }]).map((a) => ib(a.icon, a.label, a)).join('')}</div>`;
}

// ---- navigation by width class ----
function navBar(o = {}) {
  const hd = o.handlers || {};
  return `<nav class="m-nb" aria-label="Main"${o.style ? ` style="${o.style}"` : ''}>${T.places.map((p) => {
    const on = o.active === p.id;
    const tag = hd[p.id] ? 'button' : 'div';
    return `<${tag} class="m-nbi${on ? ' on' : ''}"${hd[p.id] ? ` onClick="${h(hd[p.id])}"` : ''}><i>${ms(p.icon, 24, { f: on })}</i><span>${p.label}</span>${p.badge ? `<span class="m-badge">${p.badge}</span>` : ''}</${tag}>`;
  }).join('')}</nav>`;
}
function navRail(o = {}) {
  const hd = o.handlers || {};
  return `<nav class="m-rail" aria-label="Main"${o.style ? ` style="${o.style}"` : ''}>${ib('menu', 'Open folders and more', { onClick: o.onMenu })}${fab({ icon: 'edit', aria: 'New', onClick: o.onNew })}
${T.places.map((p) => { const on = o.active === p.id; return `<button class="m-ri${on ? ' on' : ''}"${hd[p.id] ? ` onClick="${h(hd[p.id])}"` : ''}><i>${ms(p.icon, 24, { f: on })}</i><span>${p.label}</span>${p.badge ? `<span class="m-badge">${p.badge}</span>` : ''}</button>`; }).join('')}
<span style="flex:1"></span>${ib('cloud_done', 'Synced, up to date', { c: 'var(--m-ok)' })}${ib('settings', 'Settings')}<span style="height:12px"></span></nav>`;
}
const FOLDERS = [['physics', 'Physics 201', 14], ['thesis', 'Thesis', 9], ['journal', 'Journal', 31], ['studio', 'Studio sketches', 7], ['recipes', 'Recipes', 12]];
const folderIcon = (k, s = 24) => ms('folder', s, { f: 1, c: T.folders[k].dot });
function drawer(o = {}) {
  const it = (ic, lab, n, key, badge) => `<button class="m-di${key && key === o.active ? ' on' : ''}">${ms(ic, 24, { f: key === o.active })}<span class="lab">${lab}</span>${badge ? `<span class="m-badge" style="height:20px;line-height:20px;min-width:24px;border-radius:10px;background:var(--m-p);color:var(--m-onp)">${badge}</span>` : n != null ? `<span class="n">${n}</span>` : ''}</button>`;
  return `<nav class="m-drw${o.modal ? ' modal' : ''}" aria-label="Library"${o.style ? ` style="${o.style}"` : ''}>
<div class="brand">${B.appIcon('arch', 36)}<span style="flex:1">My library</span>${ib(o.modal ? 'close' : 'menu_open', o.modal ? 'Close' : 'Collapse to rail', { onClick: o.onClose })}</div>
${it('today', 'Today', null, 'today')}${it('history', 'Recent', null, 'recent')}${it('push_pin', 'Pinned', 6, 'pinned')}${it('description', 'All notes', 48, 'notes')}
<div class="m-dh">Folders</div>${FOLDERS.slice(0, o.short ? 3 : 5).map(([k, n, c]) => `<button class="m-di">${folderIcon(k)}<span class="lab">${n}</span><span class="n">${c}</span></button>`).join('')}
<div class="m-dh">More</div>${it('style', 'Study', null, 'study', 23)}${it('checklist', 'Tasks', 7, 'tasks')}${o.short ? '' : it('graphic_eq', 'Voice notes', 4, 'voice')}
<div class="m-dsync">${ms('cloud_done', 24, { c: 'var(--m-ok)' })}<span style="flex:1"><b>Synced</b><span class="s">Up to date · 3 devices</span></span>${ib('settings', 'Settings')}</div></nav>`;
}

// ---- lists ----
function listRow(r) {
  const lead = r.lead || (r.icon ? `<span class="lead"${r.iconBg ? ` style="background:${r.iconBg}"` : ''}>${ms(r.icon, 22, { f: r.f, c: r.iconC })}</span>` : '');
  let trail = '';
  if (r.toggle !== undefined) trail = sw(r.toggle, r.onToggle, String(r.title).replace(/<[^>]+>/g, ''));
  else if (r.chevron) trail = ico('chevron_right', 22, { c: 'var(--m-onv)' });
  else if (r.trail) trail = r.trail;
  const tag = r.onClick || r.button ? 'button' : 'div';
  return `<${tag} class="m-li${r.sub ? ' two' : ''}${onCls(r.on)}"${attrClick(r)}>${lead}<span class="t">${r.title}${r.ai ? '<span class="m-ai">AI</span>' : ''}${r.sub ? `<small>${r.sub}</small>` : ''}</span>${r.value != null ? `<span class="v">${r.value}</span>` : ''}${trail}</${tag}>`;
}
// segmented: true = M3 Expressive segmented list (separate shapes, 20 outer / 4 inner corners).
function list(rows, o = {}) {
  return `<div class="${o.segmented === false ? 'm-grp' : 'm-sgl'}"${o.style ? ` style="${o.style}"` : ''}>${rows.map(listRow).join('')}</div>`;
}
function chip(label, o = {}) {
  const k = o.kind || 'filter';
  // A filter chip with a hole for its selected state keeps its icon while off and shows the check when on.
  const lead = o.on === true && k === 'filter' ? ms('check', 18) : typeof o.on === 'string' && k === 'filter' ? ms('check', 18, { cls: 'chk' }) + (o.icon ? ms(o.icon, 18, { c: o.iconC, cls: 'ico-off' }) : '') : o.icon ? ms(o.icon, 18, { c: o.iconC }) : '';
  return `<button class="m-chip${o.on === true ? ' on' : ''}${typeof o.on === 'string' ? ` ${h(o.on)}` : ''}${lead && (typeof o.on !== 'string' || o.icon) ? ' lead' : ''}${k === 'input' ? ' m-in' : ''}"${attrClick(o)}>${lead}<span>${label}</span>${k === 'input' ? ms('close', 18) : ''}</button>`;
}
function sw(on, onToggle, label) {
  const c = on === true ? ' on' : typeof on === 'string' ? ` ${h(on)}` : '';
  return `<button class="m-sw${c}" role="switch" aria-label="${label || 'Switch'}"${onToggle ? ` onClick="${h(onToggle)}"` : ''}><i>${ms('check', 16)}</i></button>`;
}
function slider(v, o = {}) {
  return `<div class="m-sl" role="slider" aria-label="${o.label || 'Value'}" aria-valuenow="${Math.round(v * 100)}"${o.style ? ` style="${o.style}"` : ''}><span class="a" style="width:${Math.round(v * 100)}%"></span><span class="h"></span><span class="b"></span></div>`;
}

// ---- overlays (wrap each in <sc-if>) ----
function bottomSheet(o) {
  return `<div class="m-scrim m-a-fade"${o.onDismiss ? ` onClick="${h(o.onDismiss)}"` : ''}></div><div class="m-bs m-a-rise" role="dialog" aria-label="${o.title}"${o.style ? ` style="${o.style}"` : ''}><div class="handle"></div>${o.title ? `<div class="hd"><b>${o.title}</b>${o.trailing || ''}</div>` : ''}${o.body}</div>`;
}
function sideSheet(o) {
  return `<div class="m-scrim m-a-fade"${o.onDismiss ? ` onClick="${h(o.onDismiss)}"` : ''}></div><div class="m-ss m-a-fade" role="dialog" aria-label="${o.title}"${o.style ? ` style="${o.style}"` : ''}><div class="hd"><b>${o.title}</b>${ib('close', 'Close', { onClick: o.onDismiss })}</div>${o.body}</div>`;
}
function dialog(o) {
  return `<div class="m-dlg${o.icon ? ' center' : ''}${o.cls ? ' ' + o.cls : ''}" role="alertdialog" aria-label="${o.title}"${o.style ? ` style="${o.style}"` : ''}>${o.icon ? `<div class="ic">${ms(o.icon, 24)}</div>` : ''}<h2>${o.title}</h2>${o.text ? `<p>${o.text}</p>` : ''}${o.body || ''}<div class="acts">${o.actions.map((a) => btn(a.label, Object.assign({ kind: 'text' }, a))).join('')}</div></div>`;
}
function menu(items, o = {}) {
  return `<div class="m-menu${o.cls ? ' ' + o.cls : ''}" role="menu"${o.style ? ` style="${o.style}"` : ''}>${items.map((it) => it.gap ? '<div class="m-mgap"></div>' : it.head ? `<div class="m-dh" style="min-height:32px;padding:4px 12px">${it.head}</div>` :
    `<button class="m-mi${onCls(it.on)}${it.danger ? ' danger' : ''}" role="menuitem"${attrClick(it)}>${it.icon ? ico(it.icon, 22, { f: it.on === true }) : ''}<span style="flex:1">${it.label}</span>${it.key ? `<span class="k no-tr" translate="no">${it.key}</span>` : ''}${it.on === true ? ms('check', 20) : ''}</button>`).join('')}</div>`;
}
function snackbar(o) {
  return `<div class="m-snack${o.cls ? ' ' + o.cls : ''}" role="status"${o.style ? ` style="${o.style}"` : ''}><span class="t">${o.text}</span>${o.action ? btn(o.action, { kind: 'text', onClick: o.onAction }) : ''}${o.close ? ib('close', 'Dismiss', { c: 'var(--m-oninv)', onClick: o.onClose }) : ''}</div>`;
}
const tooltip = (text, style) => `<span class="m-tip" role="tooltip"${style ? ` style="${style}"` : ''}>${text}</span>`;
function richTooltip(o) {
  return `<div class="m-rtip" role="tooltip"${o.style ? ` style="${o.style}"` : ''}>${o.title ? `<b>${o.title}</b>` : ''}<p>${o.text}</p>${o.body || ''}<div class="acts">${(o.actions || []).map((a) => btn(a.label, Object.assign({ kind: 'text' }, a))).join('')}</div></div>`;
}
function tabs(items, o = {}) {
  return `<div class="m-tabs" role="tablist"${o.style ? ` style="${o.style}"` : ''}>${items.map((it) => `<button role="tab" class="${it.on === true ? 'on' : typeof it.on === 'string' ? h(it.on) : ''}"${attrClick(it)}>${it.icon ? ms(it.icon, 24) : ''}<span>${it.label}</span></button>`).join('')}</div>`;
}

// ---- progress ----
const linear = (v, o = {}) => `<div class="m-lp" role="progressbar" aria-valuenow="${Math.round(v * 100)}"${o.style ? ` style="${o.style}"` : ''}><span class="a" style="width:${(v * 100).toFixed(1)}%"></span><span class="b"></span></div>`;
function wavePath(len, amp = 3, wl = 24, y = 6) { let d = `M0 ${y}`; for (let t = 2; t <= len + wl; t += 2) d += `L${t} ${(y + amp * Math.sin((t / wl) * Math.PI * 2)).toFixed(2)}`; return d; }
// Wavy linear progress (M3 Expressive). The wave moves; reduced motion and e-ink show the flat bar.
function wavy(v, w, o = {}) {
  const a = Math.round(v * w), y = 6;
  return `<div class="m-wave-wrap" style="width:${w}px${o.style ? ';' + o.style : ''}" role="progressbar" aria-valuenow="${Math.round(v * 100)}" aria-label="${o.label || 'Progress'}">
<svg class="m-wave" width="${w}" height="12" viewBox="0 0 ${w} 12" aria-hidden="true"><defs><clipPath id="wc${o.id || 'w'}"><rect x="0" y="0" width="${a}" height="12"/></clipPath></defs><g clip-path="url(#wc${o.id || 'w'})"><path class="w" d="${wavePath(a + 24)}" fill="none" stroke="var(--m-p)" stroke-width="4" stroke-linecap="round"/></g><path d="M${a + 8} ${y}H${w - 2}" stroke="${o.track || 'var(--m-sc)'}" stroke-width="4" stroke-linecap="round"/><circle cx="${w - 2}" cy="${y}" r="2" fill="var(--m-p)"/></svg>
<div class="m-flat">${linear(v, { style: `width:${w}px` })}</div></div>`;
}
function circular(v, size = 48, o = {}) {
  const r = size / 2 - 4, c = 2 * Math.PI * r, a = c * v;
  return `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" aria-hidden="true"${o.cls ? ` class="${o.cls}"` : ''}><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="var(--m-sc)" stroke-width="4" stroke-dasharray="${(c - a - 8).toFixed(1)} ${c}" stroke-dashoffset="${(-a - 4).toFixed(1)}" transform="rotate(-90 ${size / 2} ${size / 2})" stroke-linecap="round"/><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="var(--m-p)" stroke-width="4" stroke-dasharray="${a.toFixed(1)} ${c}" transform="rotate(-90 ${size / 2} ${size / 2})" stroke-linecap="round"/></svg>`;
}
function wavyRing(v, size = 52) {
  const cx = size / 2, r = size / 2 - 5; let d = ''; const N = 160;
  for (let i = 0; i <= N * v; i++) { const a = -Math.PI / 2 + (i / N) * Math.PI * 2; const rr = r + 1.6 * Math.sin((i / N) * Math.PI * 2 * 10); d += (i ? 'L' : 'M') + (cx + rr * Math.cos(a)).toFixed(1) + ' ' + (cx + rr * Math.sin(a)).toFixed(1); }
  return `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" aria-hidden="true"><circle cx="${cx}" cy="${cx}" r="${r}" fill="none" stroke="var(--m-sc)" stroke-width="4"/><path d="${d}" fill="none" stroke="var(--m-p)" stroke-width="4" stroke-linecap="round"/></svg>`;
}
// Loading indicator (Expressive): a morphing rounded shape in primary, used for waits under 5 s.
function cookie(cx, cy, r, amp, n) { let d = ''; for (let i = 0; i <= 180; i++) { const a = (i / 180) * Math.PI * 2; const rr = r - amp + amp * Math.cos(n * a); d += (i ? 'L' : 'M') + (cx + rr * Math.cos(a)).toFixed(1) + ' ' + (cy + rr * Math.sin(a)).toFixed(1); } return d + 'Z'; }
function loading(size = 48, o = {}) {
  return `<span style="display:inline-flex;width:${size}px;height:${size}px;border-radius:50%;${o.contained ? 'background:var(--m-pc);' : ''}align-items:center;justify-content:center"><svg class="m-morph" width="${size * 0.7}" height="${size * 0.7}" viewBox="0 0 48 48" aria-hidden="true"><path d="${cookie(24, 24, 22, 2.6, 7)}" fill="${o.contained ? 'var(--m-onpc)' : 'var(--m-p)'}"/></svg></span>`;
}

// ---- pickers ----
function datePicker(o = {}) {
  const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  const first = o.first ?? 0, n = o.days || 31, sel = o.sel || 9, today = o.today || 9;
  let cells = days.map((d) => `<span class="wd">${d}</span>`).join('');
  for (let i = 0; i < first; i++) cells += '<span></span>';
  for (let d = 1; d <= n; d++) cells += `<span class="${d === sel ? 'on' : d === today ? 'today' : ''}"><span>${d}</span></span>`;
  return `<div class="m-dp"${o.style ? ` style="${o.style}"` : ''}><div class="m-labelL m-v" style="padding:8px 12px 12px">Select date</div><div class="m-headlineL" style="padding:0 12px 12px;font-weight:400">Tue, 9 Dec</div>
<div style="display:flex;align-items:center;padding:4px 0 4px 12px;border-top:1px solid var(--m-olv)"><span class="m-labelL" style="flex:1">${o.month || 'December 2026'} ${ms('arrow_drop_down', 20)}</span>${ib('chevron_left', 'Previous month')}${ib('chevron_right', 'Next month')}</div>
<div class="grid">${cells}</div><div style="display:flex;justify-content:flex-end;gap:8px;padding:8px 4px 4px">${btn('Cancel', { kind: 'text' })}${btn('OK', { kind: 'text' })}</div></div>`;
}
function timePicker(o = {}) {
  const R = 116, cx = 128; let nums = '';
  for (let i = 1; i <= 12; i++) { const a = (i / 12) * Math.PI * 2 - Math.PI / 2; nums += `<text x="${(cx + 96 * Math.cos(a)).toFixed(1)}" y="${(cx + 96 * Math.sin(a) + 5).toFixed(1)}" text-anchor="middle" font-size="16" fill="${i === 4 ? 'var(--m-onp)' : 'var(--m-on)'}">${i}</text>`; }
  const ah = (4 / 12) * Math.PI * 2 - Math.PI / 2;
  return `<div class="m-tp"${o.style ? ` style="${o.style}"` : ''}><div class="m-labelL m-v" style="margin-bottom:20px">Select time</div>
<div class="hm" dir="ltr"><span class="box on">04</span><span style="font-size:52px;line-height:64px">:</span><span class="box">30</span><span class="ampm"><span>AM</span><span class="on">PM</span></span></div>
<svg width="256" height="256" viewBox="0 0 256 256" style="display:block;margin:28px auto 8px" aria-hidden="true"><circle cx="${cx}" cy="${cx}" r="${R + 12}" fill="var(--m-s4)"/><line x1="${cx}" y1="${cx}" x2="${(cx + 96 * Math.cos(ah)).toFixed(1)}" y2="${(cx + 96 * Math.sin(ah)).toFixed(1)}" stroke="var(--m-p)" stroke-width="2"/><circle cx="${cx}" cy="${cx}" r="4" fill="var(--m-p)"/><circle cx="${(cx + 96 * Math.cos(ah)).toFixed(1)}" cy="${(cx + 96 * Math.sin(ah)).toFixed(1)}" r="22" fill="var(--m-p)"/>${nums}</svg>
<div style="display:flex;align-items:center;gap:8px">${ib('keyboard', 'Type the time')}<span style="flex:1"></span>${btn('Cancel', { kind: 'text' })}${btn('OK', { kind: 'text' })}</div></div>`;
}

// ---- pen tray (Lumen pen figures inside an M3 floating toolbar) ----
// tray({ v: 'pt', dock, kinds, colors, dev }) with v = hole prefix from this.trayVals() (TRAY_LOGIC).
// Static use: tray({ dock: 'bottom', active: 'fountain', color: 'a' }).
const PEN_COLOR = { fountain: 'a', ballpoint: 'b', pencil: 'g', brush: 'u', highlighter: 'y' };
const TRAY_TOOL = { fountain: 'fountain', ballpoint: 'ballpoint', pencil: 'pencil', highlighter: 'highlighter', eraser: 'eraser', lasso: 'lasso', shapes: 'shape', brush: 'brush' };
const inkHex = (id) => (T.ink.find((x) => x.id === id) || T.highlighters.find((x) => x.id === id) || { light: '#1B2547' }).light;
function tray(o = {}) {
  const kinds = o.kinds || ['fountain', 'ballpoint', 'pencil', 'highlighter', 'eraser', 'lasso', 'shapes'];
  const colors = o.colors || ['a', 'r', 'b', 'n'];
  const vert = o.dock === 'left' || o.dock === 'right';
  const [aw, ah] = o.dev === 'phone' ? [24, 56] : [26, 62];
  const v = o.v;
  const figCls = (k) => (v ? `fig {{ ${v}.f_${k} }}` : `fig${k === o.active ? ' on' : ''}`);
  const swCls = (c) => (v ? `sw {{ ${v}.s_${c} }}` : `sw${c === o.color ? ' on' : ''}`);
  const click = (name) => (v ? ` onClick="{{ ${v}.${name} }}"` : '');
  const figs = kinds.map((k) => `<button class="${figCls(k)}" aria-label="${k === 'shapes' ? 'Shapes' : k[0].toUpperCase() + k.slice(1)}"${click('set_' + k)}><span>${K.toolArt(k, inkHex(PEN_COLOR[k] || 'a'), aw, ah)}</span></button>`).join('');
  const sws = colors.map((c) => `<button class="${swCls(c)}" aria-label="${(T.ink.find((x) => x.id === c) || {}).name || c}"${click('pick_' + c)}><i style="background:${inkHex(c)}"></i></button>`).join('');
  const finger = `<button class="tb${v ? ` {{ ${v}.fingerCls }}` : ''}" aria-label="Draw with finger"${click('finger')}>${ms('touch_app', 22)}</button>`;
  const fold = `<button class="tb" aria-label="Collapse pen tray"${click('collapse')}>${ms(vert ? (o.dock === 'left' ? 'chevron_left' : 'chevron_right') : o.dock === 'top' ? 'expand_less' : 'expand_more', 22)}</button>`;
  const c = cls('m-tray', o.dev === 'phone' && 'ph', vert && 'v', o.dock === 'right' && 'end', o.dock === 'top' && 'top', o.cls);
  return `<div class="${c}" role="toolbar" aria-label="Pen tray"${o.style ? ` style="${o.style}"` : ''}><span class="grip"${o.drag && v ? ` role="button" aria-label="Move pen tray" onPointerDown="{{ ${v}.gDown }}" onPointerMove="{{ ${v}.gMove }}" onPointerUp="{{ ${v}.gUp }}" onPointerCancel="{{ ${v}.gUp }}"` : ''}><i></i></span>${o.lead || ''}${figs}${o.bare ? '' : `<span class="sep"></span>${sws}<button class="sw wheel" aria-label="More colours"${click('wheel')}><i></i></button><span class="sep"></span>${finger}`}${o.more === false ? '' : `<button class="tb" aria-label="Pen settings"${click('more')}>${ms('more_horiz', 22)}</button>`}${fold}</div>`;
}
// Collapsed tray: a mini pen with the current colour; tap to open, drag to dock.
function trayMini(o = {}) {
  const v = o.v;
  return `<button class="m-mini" aria-label="Open pen tray"${v ? ` onClick="{{ ${v}.expand }}"` : ''}${o.style ? ` style="${o.style}"` : ''}><span style="transform:rotate(35deg) translateY(6px);display:block">${K.toolArt(o.kind || 'fountain', inkHex(o.color || 'a'), 22, 52)}</span><span class="dot" style="background:${inkHex(o.color || 'a')}"></span></button>`;
}
// Logic for an interactive tray. Pass the drawable surface name to recolour ink live.
// trayVals(surface, { top, bottom, side }): top / bottom = clear space the tray keeps from the app bar and the
// bottom edge. One dock per device class (spec UI-06), synced, the same in every notebook, so the tray never jumps
// when you switch notebooks. Docks: bottom, top, left, right (physical: the tray follows the writing hand, so it
// does not mirror in Arabic) and float { x, y }. Core model: top | bottom | left | right | floating { x, y } (0..1).
const TRAY_LOGIC = `
  trayVals(surface, opt) {
    const st = this.state; const tool = (this.state.ink && this.state.ink.tool) || 'fountain'; const color = (this.state.ink && this.state.ink.color) || 'a';
    const op = Object.assign({ top: 104, bottom: 20, side: 12, thick: 68, key: surface || 'tray' }, opt || {});
    const saved = (st.trayDocks && st.trayDocks.device) || null;
    const dock = (saved && saved.dock) || st.dock || 'bottom';
    const phys = dock === 'float' ? 'bottom' : dock;
    const o = { dock, phys, collapsed: !!st.trayMini, open: !st.trayMini };
    const MAP = ${JSON.stringify(TRAY_TOOL)};
    Object.keys(MAP).forEach((k) => { o['f_' + k] = tool === MAP[k] ? 'on' : ''; o['set_' + k] = () => this.inkTool(MAP[k]); });
    ['a', 'k', 'r', 'b', 'n', 't', 'u', 's'].forEach((c) => { o['s_' + c] = color === c ? 'on' : ''; o['pick_' + c] = () => this.inkColor(c); });
    o.fingerCls = st.finger ? 'on' : ''; o.finger = () => this.setState({ finger: !this.state.finger });
    o.fingerOn = !!st.finger; o.fingerOff = !st.finger;
    o.collapse = () => this.setState({ trayMini: true, trayRot: false }); o.expand = () => this.setState({ trayMini: false, trayRot: false });
    o.wheel = () => this.setState({ wheel: !this.state.wheel }); o.more = () => this.setState({ trayMenu: !this.state.trayMenu });
    const put = (d, extra) => { const all = Object.assign({}, this.state.trayDocks); all.device = Object.assign({ dock: d }, extra || {}); return { trayDocks: all, dock: d, trayMini: false }; };
    ['bottom', 'left', 'right', 'top'].forEach((d) => { o['is_' + d] = phys === d && o.open; o['dock_' + d] = () => this.setState(Object.assign(put(d), { trayRot: false })); o['d_' + d] = phys === d && dock !== 'float' ? 'on' : ''; });
    ['float'].forEach((d) => { o['dock_' + d] = () => this.setState(Object.assign(put(d), { trayRot: false })); o['d_' + d] = dock === d ? 'on' : ''; });
    // Drag by the grip: the tray follows the finger or pen, then snaps to an edge when let go within 48 dp of it
    // (quick token), or floats where it was let go. The wrapper is placed by its centre, so horizontal and vertical
    // trays share one anchor (Compose: Modifier.offset from an Animatable driven by pointerInput, spring on release).
    const T2 = op.thick / 2, drag = st.trayDrag, midY = 'calc(50% + ' + Math.round((op.top - op.bottom) / 2) + 'px)';
    const at = (d) => (d === 'bottom' ? 'left:50%;top:calc(100% - ' + (op.bottom + T2) + 'px)' : d === 'top' ? 'left:50%;top:' + (op.top + T2) + 'px'
      : d === 'left' ? 'left:' + (op.side + T2) + 'px;top:' + midY : 'left:calc(100% - ' + (op.side + T2) + 'px);top:' + midY);
    o.dStyle = drag ? 'left:' + drag.x + 'px;top:' + drag.y + 'px' : dock === 'float' && saved && saved.x != null ? 'left:' + saved.x + 'px;top:' + saved.y + 'px' : at(phys);
    o.dCls = 'd-' + phys + (dock === 'float' ? ' float' : '') + (drag ? ' drag' : '') + (st.trayRot ? ' turned' : '');
    o.dragging = !!drag; o.near = drag ? 'near-' + drag.near : '';
    o.gStyle = '--gt:' + op.top + 'px;--gb:' + op.bottom + 'px';
    o.gDown = (e) => {
      if (e.button) return; if (e.stopPropagation) e.stopPropagation();
      const w = e.currentTarget.closest('.m-trayd'); const box = w && w.offsetParent; if (!box) return;
      try { e.currentTarget.setPointerCapture(e.pointerId); } catch (_) { /* capture is optional */ }
      const r = box.getBoundingClientRect(); const k = r.width / box.offsetWidth || 1; const wr = w.getBoundingClientRect();
      this._td = { k, r, cw: box.offsetWidth, ch: box.offsetHeight, sx: e.clientX, sy: e.clientY, dx: (e.clientX - (wr.left + wr.width / 2)) / k, dy: (e.clientY - (wr.top + wr.height / 2)) / k, moved: false, from: phys, hw: Math.min(Math.max(wr.width, wr.height), r.width) / 2 / k, hh: Math.min(wr.width, wr.height) / 2 / k };
    };
    o.gMove = (e) => {
      const t = this._td; if (!t) return;
      if (!t.moved && Math.abs(e.clientX - t.sx) + Math.abs(e.clientY - t.sy) < 4) return;
      t.moved = true;
      // The tray follows the grip; the finger, not the tray centre, picks the edge it will spring to.
      const fx = (e.clientX - t.r.left) / t.k, fy = (e.clientY - t.r.top) / t.k, x = fx - t.dx, y = fy - t.dy;
      this.setState({ trayDrag: { x: Math.round(x), y: Math.round(y), fx: Math.round(fx), fy: Math.round(fy), near: this._trayNear(fx, fy, t.cw, t.ch, op) } });
    };
    o.gUp = () => {
      const t = this._td; this._td = null; const g = this.state.trayDrag;
      if (!t || !g) { if (g) this.setState({ trayDrag: null }); return; }
      const n = g.near;
      const side = (p) => p === 'left' || p === 'right';
      const turned = n !== 'float' && side(n) !== side(t.from);
      // A floating tray is horizontal and stays whole on screen: clamp its centre by its long and short half sizes.
      const x = Math.round(Math.max(t.hw + 8, Math.min(t.cw - t.hw - 8, g.x))), y = Math.round(Math.max(op.top + t.hh, Math.min(t.ch - op.bottom - t.hh, g.y)));
      this.setState(Object.assign(put(n, n === 'float' ? { x, y } : null), { trayDrag: null, trayRot: turned }));
    };
    return o;
  }
  _trayNear(x, y, cw, ch, op) {
    const d = { left: x, right: cw - x, top: y - op.top, bottom: ch - op.bottom - y };
    let best = 'bottom'; Object.keys(d).forEach((k) => { if (d[k] < d[best]) best = k; });
    return d[best] > 48 + op.thick / 2 ? 'float' : best;
  }`;
// A pen tray you can drag by its grip and dock on any edge, or leave floating. Hosts call trayVals(surface, opt)
// for the hole prefix (default pt) and place trayDock() inside a positioned box that covers the page.
function trayDock(o = {}) {
  const v = o.v || 'pt';
  const base = { v, dev: o.dev, kinds: o.kinds, colors: o.colors, more: o.more, lead: o.lead, bare: o.bare, drag: true };
  const variants = ['bottom', 'top', 'left', 'right'].map((d) => `<sc-if value="{{ ${v}.is_${d} }}" hint-placeholder-val="{{ ${d === 'bottom'} }}">${tray(Object.assign({}, base, { dock: d }))}</sc-if>`).join('');
  const guide = `<sc-if value="{{ ${v}.dragging }}" hint-placeholder-val="{{ false }}"><div class="m-trayg {{ ${v}.near }}" style="{{ ${v}.gStyle }}" aria-hidden="true"><i class="g-bottom"></i><i class="g-top"></i><i class="g-left"></i><i class="g-right"></i></div></sc-if>`;
  return `${guide}<div class="m-trayd {{ ${v}.dCls }}" style="{{ ${v}.dStyle }}">${variants}<sc-if value="{{ ${v}.collapsed }}" hint-placeholder-val="{{ false }}">${trayMini({ v })}</sc-if></div>`;
}

module.exports = { ms, ico, ib, btn, bgroup, fab, fabMenu, statusBar, topBar, largeBar, searchBar, navBar, navRail, drawer, FOLDERS, folderIcon,
  listRow, list, chip, sw, slider, bottomSheet, sideSheet, dialog, menu, snackbar, tooltip, richTooltip, tabs,
  linear, wavy, circular, wavyRing, loading, cookie, datePicker, timePicker, tray, trayMini, trayDock, TRAY_LOGIC, inkHex, FLIP };
