// Lumen shell builders. Every function returns a markup string for the artboard template.
// Handler options take the NAME of a hole returned by renderVals (e.g. onClick: 'openNew'), never code.
// Links use canvas-root paths: /ipad/<Area>.dc.html, /iphone/<Area>.dc.html.
'use strict';
const { icon, folderDot } = require('./icons');
const K = require('./ink');
const C = require('./content');

const AREAS = ['FirstRun', 'Library', 'Today', 'Search', 'Tasks', 'Settings', 'Sync', 'Share', 'Import', 'AI', 'Extras', 'Notebook', 'Whiteboard', 'Scan', 'Math', 'Slides', 'Markdown', 'PDF', 'ePub', 'Study', 'Voice', 'Knowledge'];
const href = (device, area) => { if (!AREAS.includes(area)) throw new Error('unknown area ' + area); return `/${device}/${area}.dc.html`; };

// A control that is a link when `href` is given, a button with a hole handler when `onClick` is given.
function control(o, inner, cls, style = '') {
  const label = o.label ? ` aria-label="${o.label}"` : '';
  const st = style || o.style ? ` style="${[style, o.style].filter(Boolean).join(';')}"` : '';
  if (o.href) return `<a href="${o.href}" class="${cls}"${label}${st}>${inner}</a>`;
  const dis = o.disabled ? (typeof o.disabled === 'string' ? ` disabled="{{ ${o.disabled} }}"` : ' disabled') : '';
  return `<button class="${cls}"${o.onClick ? ` onClick="{{ ${o.onClick} }}"` : ''}${label}${dis}${st}>${inner}</button>`;
}

// ---------- status bars and home indicator (drawn as iOS draws them, subtle) ----------
const WIFI = '<path d="M8 11.2l2.1-2.4a3 3 0 0 0-4.2 0zM3.6 6.6a6.3 6.3 0 0 1 8.8 0l1.5-1.7a8.6 8.6 0 0 0-11.8 0zM.7 3.4a10.6 10.6 0 0 1 14.6 0L16.8 1.7a12.9 12.9 0 0 0-17.6 0z" fill="currentColor"/>';
const BATT = '<rect x=".5" y=".5" width="23" height="12" rx="3.6" fill="none" stroke="currentColor" stroke-opacity=".38"/><rect x="2" y="2" width="20" height="9" rx="2.2" fill="currentColor"/><path d="M25 4.5v4c.8-.3 1.3-1.1 1.3-2s-.5-1.7-1.3-2z" fill="currentColor" fill-opacity=".4"/>';
function statusBar(device = 'ipad', o = {}) {
  const color = o.color || 'var(--label)';
  if (device === 'ipad') return `<div aria-hidden="true" style="position:absolute;left:0;top:0;right:0;height:24px;z-index:50;font:600 13px/24px Inter;color:${color};letter-spacing:-.1px;pointer-events:none">
<span class="num" style="position:absolute;left:22px;top:1px;font-family:Inter">9:41</span><span style="position:absolute;left:58px;top:1px;font-weight:500">Tue 9 Dec</span>
<span style="position:absolute;right:22px;top:6px;display:flex;align-items:center;gap:6px"><svg width="16" height="12" viewBox="0 0 16 12">${WIFI}</svg><span style="font:600 12px Inter;line-height:12px">100%</span><svg width="27" height="13" viewBox="0 0 27 13">${BATT}</svg></span></div>`;
  return `<div aria-hidden="true" style="position:absolute;left:0;top:0;right:0;height:54px;z-index:50;pointer-events:none;color:${color}">
<span style="position:absolute;left:0;width:150px;text-align:center;top:18px;font:600 17px/22px Inter;letter-spacing:-.3px">9:41</span>
<div style="position:absolute;left:138px;top:11px;width:126px;height:37px;border-radius:20px;background:#000"></div>
<span style="position:absolute;right:30px;top:21px;display:flex;align-items:center;gap:6px">
<svg width="18" height="12" viewBox="0 0 18 12"><rect x="0" y="8" width="3.2" height="4" rx="1" fill="currentColor"/><rect x="5" y="5.5" width="3.2" height="6.5" rx="1" fill="currentColor"/><rect x="10" y="3" width="3.2" height="9" rx="1" fill="currentColor"/><rect x="15" y="0" width="3.2" height="12" rx="1" fill="currentColor"/></svg>
<svg width="17" height="12" viewBox="0 0 16 12">${WIFI}</svg><svg width="27" height="13" viewBox="0 0 27 13">${BATT}</svg></span></div>`;
}
const homeIndicator = (o = {}) => `<div aria-hidden="true" style="position:absolute;left:134px;bottom:8px;width:134px;height:5px;border-radius:3px;background:${o.color || 'var(--label)'};z-index:100;pointer-events:none"></div>`;

// ---------- glass buttons and groups ----------
// glassBtn({ icon, label, href | onClick, size: 44|48|52, iconSize, tint: true, on: 'holeName' })
function glassBtn(o) {
  const s = o.size || 44; const isz = o.iconSize || (s >= 52 ? 22 : 21);
  const inner = icon(o.icon, isz, { color: o.tint ? '#fff' : 'currentColor', sw: o.sw || (o.icon === 'plus' ? 2.3 : o.icon === 'more' ? 2.6 : 1.7) });
  const btnCls = 'gbtn' + (o.on ? ` {{ ${o.on} }}` : '');
  return `<div class="glass${o.tint ? ' tinted' : ''}" style="width:${s}px;height:${s}px;${o.style || ''}">${control(o, inner, btnCls, `width:${s}px;height:${s}px;${o.tint ? 'color:#fff' : ''}`)}</div>`;
}
// glassGroup([{ icon, label, onClick|href, disabled }], { height, style }) : a capsule of icon buttons.
function glassGroup(items, o = {}) {
  const h = o.height || 52;
  return `<div class="glass" style="height:${h}px;display:flex;align-items:center;padding:0 ${h >= 52 ? 4 : 2}px;${o.style || ''}">${items.map((it) => it.sep ? '<span class="gsep"></span>' : control(it, icon(it.icon, it.iconSize || (h >= 52 ? 22 : 21), { sw: it.icon === 'more' ? 2.6 : 1.7 }), 'gbtn' + (it.on ? ` {{ ${it.on} }}` : ''), it.disabled === true ? 'color:var(--label4)' : '')).join('')}</div>`;
}
// Title pill used by editors (iPad): back, optional panel button, title + subtitle.
function titlePill(o) {
  return `<div class="glass title-pill" style="position:absolute;left:${o.left ?? 16}px;top:${o.top ?? 28}px;max-width:${o.maxWidth ?? 520}px;z-index:20">
${control({ href: o.backHref, onClick: o.onBack, label: o.backLabel || 'Back' }, icon('back', 22, { sw: 2 }), 'gbtn')}
${o.panel ? control({ onClick: o.panel, label: o.panelLabel || 'Pages, bookmarks, outline and layers' }, icon('sidebar', 22), 'gbtn') : ''}
<div class="tp-text"><span class="tp-title">${o.title}</span><span class="tp-sub">${o.sub || ''}</span></div></div>`;
}
// Generic floating toolbar (iPad): groups of glass capsules on the right.
function ipadToolbar(groups, o = {}) {
  return `<div style="position:absolute;right:${o.right ?? 16}px;top:${o.top ?? 28}px;display:flex;gap:12px;align-items:center;z-index:20">${groups.map((g) => Array.isArray(g) ? glassGroup(g, o) : g).join('')}</div>`;
}

// ---------- iPad sidebar ----------
const PLACES = [
  { id: 'search', label: 'Search', icon: 'search', area: 'Search' },
  { id: 'today', label: 'Today', icon: 'today', area: 'Today' },
  { id: 'recent', label: 'Recent', icon: 'recent', area: 'Library' },
  { id: 'pinned', label: 'Pinned', icon: 'pin', area: 'Library', count: C.counts.pinned },
  { id: 'all', label: 'All notes', icon: 'notes', area: 'Library', count: C.counts.all },
];
const MORE = [
  { id: 'tags', label: 'Tags', icon: 'tag', area: 'Extras' },
  { id: 'voice', label: 'Voice notes', icon: 'voice', area: 'Voice', count: C.counts.voice },
  { id: 'study', label: 'Study', icon: 'study', area: 'Study', count: C.counts.studyDue, badge: true },
  { id: 'tasks', label: 'Tasks', icon: 'tasks', area: 'Tasks', count: C.counts.tasksOpen },
  { id: 'trash', label: 'Trash', icon: 'trash', area: 'Extras' },
];
function sbRow(r, active, handlers, device) {
  const on = r.id === active;
  const ic = r.color ? folderDot(r.color, 20) : icon(r.icon, 22, { sw: 1.7 });
  const count = r.count === undefined ? '' : r.badge ? `<span class="badge">${r.count}</span>` : `<span class="sb-count">${r.count}</span>`;
  const inner = `<span class="sb-ic">${ic}</span><span class="sb-label">${r.label}</span>${count}`;
  const label = `${r.label}${r.count !== undefined ? ', ' + r.count : ''}${on ? ', selected' : ''}`;
  const h = handlers[r.id];
  const cls = 'sb-row' + (on ? ' on' : '') + (h && handlers.activeHole ? '' : '');
  if (h) return `<button class="${cls}" onClick="{{ ${h} }}" aria-label="${label}" style="height:38px">${inner}</button>`;
  return `<a class="${cls}" href="${href(device, r.area)}" aria-label="${label}" style="height:38px">${inner}</a>`;
}
// ipadSidebar({ active: 'all'|'search'|...|'folder:physics', handlers: { all: 'goAll', 'folder:physics': 'openPhysics', settings: 'openSettings', sync: 'openSync', library: 'openLibs' }, sync: 'ok'|'offline'|'syncing', activeClassHole })
function ipadSidebar(o = {}) {
  const active = o.active || 'all', H = o.handlers || {}, dev = 'ipad';
  const folderRows = C.folders.map((f) => ({ id: 'folder:' + f.id, label: f.name, color: f.color, count: f.count, area: 'Library' }));
  const st = C.sync[o.sync || 'ok'];
  const syncIc = o.sync === 'offline' ? 'cloudOff' : o.sync === 'syncing' ? 'sync' : 'cloud';
  const syncInner = `${icon(syncIc, 20, { sw: 1.6, cls: o.sync === 'syncing' ? 'anim-spin' : '' })}<span><b>${st.title}</b><span>${st.line}</span></span>`;
  const syncCtl = H.sync ? `<button class="sb-sync" onClick="{{ ${H.sync} }}" aria-label="Sync status: ${st.long}">${syncInner}</button>` : `<a class="sb-sync" href="${href(dev, 'Sync')}" aria-label="Sync status: ${st.long}">${syncInner}</a>`;
  const gear = H.settings ? `<button class="gbtn" onClick="{{ ${H.settings} }}" aria-label="Settings">${icon('gear', 22, { sw: 1.6 })}</button>` : `<a class="gbtn" href="${href(dev, 'Settings')}" aria-label="Settings">${icon('gear', 22, { sw: 1.6 })}</a>`;
  const lib = `<${H.library ? `button onClick="{{ ${H.library} }}"` : `a href="${href(dev, 'Share')}"`} class="sb-libbtn" aria-label="My library, switch library"><span class="sb-mark">${K.brandStroke(18, { current: true })}</span><span>My library</span>${icon('chevDown', 16, { color: 'var(--label2)', sw: 2.2 })}</${H.library ? 'button' : 'a'}>`;
  const hide = H.hide ? `<button class="gbtn" onClick="{{ ${H.hide} }}" aria-label="Hide sidebar">${icon('sidebar', 22, { color: 'var(--label3)' })}</button>` : `<button class="gbtn" aria-label="Hide sidebar">${icon('sidebar', 22, { color: 'var(--label3)' })}</button>`;
  return `<nav class="glass sidebar" aria-label="Library" style="position:absolute;${o.style || ''}">
<div class="sb-top"></div>
<div class="sb-lib">${lib}${hide}</div>
<div style="margin-top:4px">${PLACES.map((r) => sbRow(r, active, H, dev)).join('')}</div>
<div class="sb-head" style="padding:12px 14px 4px">Folders</div>
${folderRows.map((r) => sbRow(r, active, H, dev)).join('')}
<div class="sb-head" style="padding:12px 14px 4px">More</div>
${MORE.map((r) => sbRow(r, active, H, dev)).join('')}
<div class="sb-foot">${syncCtl}${gear}</div>
</nav>`;
}
// The soft, blurred echo of the content colours behind the floating sidebar (round 2).
function sidebarEcho(colors = ['var(--shelf)', '#F4D2B6', '#DDE3EE']) {
  return `<div class="sb-echo" aria-hidden="true"><div>
<div style="position:absolute;left:60px;top:200px;width:300px;height:220px;background:${colors[0]}"></div>
<div style="position:absolute;left:150px;top:540px;width:150px;height:200px;background:${colors[1]}"></div>
<div style="position:absolute;left:40px;top:560px;width:110px;height:180px;background:${colors[2]}"></div></div></div>`;
}
// Floating search capsule at the bottom of iPad content (round 2).
function searchPill(o = {}) {
  const inner = `${icon('search', 20, { color: 'var(--label3)', sw: 1.9 })}<span style="flex:1;font:500 15.5px Inter;color:var(--label2);letter-spacing:-.15px;text-align:left">${o.placeholder || 'Search typed text and handwriting'}</span>`;
  const main = o.href ? `<a href="${o.href}" style="flex:1;display:flex;align-items:center;gap:10px;height:52px" aria-label="Search">${inner}</a>` : `<button ${o.onClick ? `onClick="{{ ${o.onClick} }}"` : ''} style="flex:1;display:flex;align-items:center;gap:10px;height:52px" aria-label="Search">${inner}</button>`;
  return `<div class="glass" role="search" style="position:absolute;left:${o.left ?? 530}px;bottom:${o.bottom ?? 26}px;width:${o.width ?? 400}px;height:52px;display:flex;align-items:center;padding:0 6px 0 18px;gap:10px;z-index:20">${main}<button class="gbtn" aria-label="Search by voice">${icon('mic', 20, { color: 'var(--label3)' })}</button></div>`;
}

// ---------- iPhone ----------
const TABS = [
  { id: 'today', label: 'Today', icon: 'calendar', area: 'Today' },
  { id: 'notes', label: 'Notes', icon: 'notes', area: 'Library' },
  { id: 'study', label: 'Study', icon: 'study', area: 'Study' },
  { id: 'tasks', label: 'Tasks', icon: 'tasks', area: 'Tasks' },
  { id: 'voice', label: 'Voice', icon: 'voice', area: 'Voice' },
];
// iphoneTabBar({ active: 'today'|'notes'|'study'|'tasks'|'voice', handlers: { notes: 'goNotes' } })
function iphoneTabBar(o = {}) {
  const H = o.handlers || {};
  return `<nav class="glass tabbar" aria-label="Tabs" style="position:absolute">${TABS.map((t) => {
    const on = t.id === o.active;
    const inner = `${icon(t.icon, 24, { sw: on ? 1.9 : 1.6 })}<span>${t.label}</span>`;
    const label = `${t.label}${on ? ', selected' : ''}`;
    return H[t.id] ? `<button class="tab${on ? ' on' : ''}" onClick="{{ ${H[t.id]} }}" aria-label="${label}">${inner}</button>` : `<a class="tab${on ? ' on' : ''}" href="${href('iphone', t.area)}" aria-label="${label}">${inner}</a>`;
  }).join('')}</nav>`;
}
// iphoneNavBar({ title, large, over, leading: [btn opts] , trailing: [btn opts] | markup, top })
// Large: over-line + large title below the buttons. Compact: centred title between buttons.
function iphoneNavBar(o = {}) {
  const top = o.top ?? 56;
  const lead = (o.leading || []).map((b) => typeof b === 'string' ? b : glassBtn(Object.assign({ size: 44 }, b))).join('');
  const trailArr = o.trailing || [];
  const trail = typeof trailArr === 'string' ? trailArr : trailArr.length > 1 && !o.separate ? glassGroup(trailArr, { height: 44 }) : trailArr.map((b) => glassBtn(Object.assign({ size: 44 }, b))).join('');
  let out = `<div style="position:absolute;left:16px;top:${top}px;display:flex;gap:8px;z-index:20">${lead}</div><div style="position:absolute;right:16px;top:${top}px;display:flex;gap:8px;z-index:20">${trail}</div>`;
  if (o.large) out += `${o.over ? `<div class="nav-over" style="position:absolute;left:20px;top:${top + 6}px">${o.over}</div>` : ''}<h1 class="nav-large" style="position:absolute;left:20px;top:${top + (o.over ? 24 : 52)}px;margin:0">${o.title}</h1>`;
  else if (o.title) out += `<div style="position:absolute;left:84px;right:${o.titleRight ?? 120}px;top:${top + 4}px;text-align:center;line-height:1.2;z-index:20"><div style="font:600 15px Inter;letter-spacing:-.2px" class="ellip">${o.title}</div>${o.sub ? `<div class="sec" style="font:500 12px Inter">${o.sub}</div>` : ''}</div>`;
  return out;
}

// ---------- menus, popovers, sheets, alerts, toasts ----------
// menu({ items: [{ label, icon, onClick, href, danger, check: true|'holeName', disabled, sep, head, gap }], style, origin, cls })
function menu(o) {
  const hasCheck = o.items.some((it) => it.check !== undefined);
  // { if: 'hole' } on any item shows it only while that value is true (e.g. AI entries that an AI switch hides).
  const one = (it) => {
    if (it.sep) return '<div class="menu-sep"></div>';
    if (it.gap) return '<div class="menu-gap"></div>';
    if (it.head) return `<div class="menu-head">${it.head}</div>`;
    if (it.row) return `<div class="menu-row">${it.row.map((b) => control(b, `${icon(b.icon, 22)}<span>${b.label}</span>`, '')).join('')}</div>`;
    const check = it.check === undefined ? (hasCheck ? '<span class="mi-check"></span>' : '') : `<span class="mi-check">${it.check === true ? icon('check', 16, { sw: 2.2 }) : it.check ? `<sc-if value="{{ ${it.check} }}" hint-placeholder-val="{{ false }}">${icon('check', 16, { sw: 2.2 })}</sc-if>` : ''}</span>`;
    const inner = `${check}<span class="grow">${it.label}</span>${it.value ? `<span class="sec" style="font-size:14px">${it.value}</span>` : ''}${it.icon ? `<span class="mi-ic">${icon(it.icon, 20)}</span>` : ''}`;
    return control(Object.assign({}, it, { label: it.aria }), inner, 'menu-item' + (it.danger ? ' danger' : ''));
  };
  const items = o.items.map((it) => it.if ? `<sc-if value="{{ ${it.if} }}" hint-placeholder-val="{{ true }}">${one(it)}</sc-if>` : one(it)).join('');
  return `<div class="menu ${o.cls ?? 'anim-pop'}" role="menu" style="--origin:${o.origin || 'top right'};${o.style || ''}">${items}</div>`;
}
// popover({ body, style, width, origin, cls, title })
function popover(o) {
  return `<div class="popover ${o.cls ?? 'anim-pop'}" style="--origin:${o.origin || 'top center'};${o.width ? `width:${o.width}px;` : ''}${o.style || ''}">${o.title ? `<div style="padding:18px 20px 4px;font:600 16px Inter;letter-spacing:-.2px">${o.title}</div>` : ''}${o.body}</div>`;
}
// sheet({ device, title, plain (card background instead of grouped), leading: {label,onClick}, trailing: {label,onClick,bold}, body, detent: 'medium'|'large'|'small', onDismiss, height, width, grabber })
// iPad renders a centred form sheet; iPhone a bottom sheet with grabber. Includes its own scrim.
function sheet(o) {
  const btn = (b, side) => b ? control(b, b.icon ? icon(b.icon, 20) : b.label, b.icon ? 'gbtn' : 'btn btn-plain', `${b.bold ? 'font-weight:700;' : 'font-weight:500;'}height:44px;font-size:16px;${side === 'r' ? '' : ''}`) : '<span style="width:44px"></span>';
  const head = `<div class="sheet-head" style="position:relative">${btn(o.leading, 'l')}<div class="sh-title">${o.title || ''}</div>${btn(o.trailing, 'r')}</div>`;
  const scrim = `<div class="scrim anim-scrim"${o.onDismiss ? ` onClick="{{ ${o.onDismiss} }}"` : ''}></div>`;
  if (o.device === 'ipad') {
    return `${scrim}<div class="sheet-form anim-sheet-form${o.plain ? '' : ' grouped'}" role="dialog" aria-label="${o.title || 'Sheet'}" style="${o.width ? `width:${o.width}px;` : ''}${o.height ? `height:${o.height}px;` : ''}">${head}<div class="sheet-body">${o.body}</div></div>`;
  }
  const det = o.detent || 'medium';
  return `${scrim}<div class="sheet ${det} anim-sheet${o.plain ? '' : ' grouped'}" role="dialog" aria-label="${o.title || 'Sheet'}" style="${o.height ? `height:${o.height}px;` : ''}">${o.grabber === false ? '' : '<div class="grabber"></div>'}${head}<div class="sheet-body">${o.body}</div></div>`;
}
// alert({ title, message, actions: [{ label, onClick, kind: 'filled'|'gray'|'danger' }] })
function alert(o) {
  return `<div class="scrim anim-scrim"></div><div class="alert anim-alert" role="alertdialog" aria-label="${o.title}"><div class="alert-title">${o.title}</div>${o.message ? `<div class="alert-msg">${o.message}</div>` : ''}
<div class="alert-actions"${o.actions.length > 2 ? ' style="flex-direction:column"' : ''}>${o.actions.map((a) => control(a, a.label, 'btn btn-' + (a.kind === 'danger' ? 'danger-filled' : a.kind || 'gray'))).join('')}</div></div>`;
}
// toast({ text, icon, action: { label, onClick }, bottom })
function toast(o) {
  return `<div class="toast anim-toast" role="status" style="bottom:${o.bottom ?? 110}px;${o.action ? '' : 'padding-right:18px'}">${o.icon ? icon(o.icon, 18) : ''}<span>${o.text}</span>${o.action ? control(o.action, o.action.label, 'btn btn-plain', 'height:36px') : ''}</div>`;
}

// ---------- list helpers ----------
// listRow({ icon, iconBg, dot, title, sub, value, chevron, toggle: 'holeName' (checked hole), onToggle, href, onClick, danger, label, right })
function listRow(o) {
  const lead = o.icon ? `<span class="row-icon" style="background:${o.iconBg || 'var(--tint-fill)'}">${icon(o.icon, 18, { color: '#fff', sw: 1.9 })}</span>` : o.dot ? `<span class="dot" style="background:${o.dot}"></span>` : o.lead || '';
  const main = `<span class="row-main"><span class="row-title" style="display:block">${o.title}</span>${o.sub ? `<span class="row-sub">${o.sub}</span>` : ''}</span>`;
  const value = o.value ? `<span class="row-value">${o.value}</span>` : '';
  const chev = o.chevron ? `<span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span>` : '';
  if (o.toggle) {
    const id = 'sw-' + o.toggle.replace(/[^a-z0-9]/gi, '');
    return `<label class="row" for="${id}">${lead}${main}<input id="${id}" type="checkbox" class="switch" checked="{{ ${o.toggle} }}"${o.onToggle ? ` onChange="{{ ${o.onToggle} }}"` : ''}></label>`;
  }
  const inner = `${lead}${main}${value}${o.right || ''}${chev}`;
  if (o.href || o.onClick) return control(Object.assign({ label: o.label }, o), inner, 'row' + (o.danger ? ' danger' : '') + (o.tint ? ' tintrow' : ''));
  return `<div class="row">${inner}</div>`;
}
function list(rows, o = {}) { return `<div class="list" style="${o.style || ''}">${rows.join('')}</div>`; }

// Segmented control. items: [{ label, onClick, on: 'holeName' (boolean) | true }]
// Segmented control. When its labels no longer fit (a longer language, a narrow column) it folds into a
// pull-down showing the current choice; the check runs after each render (kit/i18n.js _fitCheck).
// { fit: false } keeps the plain control (icon-only segments that always fit).
let FIT_N = 0;
function segmented(items, o = {}) {
  const segHtml = (style) => `<div class="seg${o.small ? ' seg-s' : ''}" role="tablist"${style ? ` style="${style}"` : ''}>${items.map((it) => {
    const cls = it.on === true ? 'on' : it.on ? `{{ ${it.on} }}` : '';
    return `<button role="tab" class="${cls}"${it.onClick ? ` onClick="{{ ${it.onClick} }}"` : ''}${it.aria ? ` aria-label="${it.aria}"` : ''}>${it.icon ? icon(it.icon, 16) : ''}${it.label || ''}</button>`;
  }).join('')}</div>`;
  const textual = items.some((it) => it.label);
  if (o.fit === false || !textual) return segHtml(o.style || '');
  const id = 'f' + (++FIT_N);
  const when = (it, inner) => it.on === true ? inner : it.on ? `<sc-if value="{{ ${it.on} }}" hint-placeholder-val="{{ false }}">${inner}</sc-if>` : '';
  const current = items.map((it) => when(it, it.label || it.aria || '')).join('');
  const rows = items.map((it) => `<button class="menu-item"${it.onClick ? ` onClick="{{ ${it.onClick} }}"` : ''}><span class="mi-check">${when(it, icon('check', 16, { sw: 2.2 }))}</span><span class="grow">${it.label || it.aria || ''}</span></button>`).join('');
  return `<div class="seg-fit {{ _fit.${id}.cls }}" data-fit="${id}" style="${o.style || ''}">${segHtml('')}<button class="seg-pull" onClick="{{ _fit.${id}.toggle }}" aria-haspopup="menu"><span class="grow">${current}</span>${icon('chevUpDown', 16, { sw: 2 })}</button><sc-if value="{{ _fit.${id}.open }}" hint-placeholder-val="{{ false }}"><div class="menu seg-menu anim-pop" role="menu" onClick="{{ _fit.${id}.close }}">${rows}</div></sc-if></div>`;
}

// Empty state with a small ink illustration.
function emptyState(o) {
  return `<div class="empty ${o.cls || 'anim-rise'}" style="${o.style || ''}">${o.art ? `<div class="empty-art">${o.art}</div>` : ''}<div class="empty-title">${o.title}</div>${o.body ? `<div class="empty-body">${o.body}</div>` : ''}${o.actions ? `<div class="empty-actions">${o.actions.map((a) => control(a, (a.icon ? icon(a.icon, 17, { sw: 2 }) : '') + a.label, 'btn ' + (a.kind ? 'btn-' + a.kind : 'btn-gray'))).join('')}</div>` : ''}</div>`;
}
// A small handwritten-looking empty illustration: an open notebook with one stroke.
function emptyArt(kind = 'notebook', size = 120) {
  const s = size / 120;
  const st = (pts, w, seed, c = 'a') => K.P(K.stroke(K.catmull(pts, 8), { w: w * s, seed, raw: true, nib: -0.6 }), c);
  const sc = (pts) => pts.map(([x, y]) => [x * s, y * s]);
  let inner = '';
  if (kind === 'notebook') inner = `<rect x="${18 * s}" y="${22 * s}" width="${84 * s}" height="${80 * s}" rx="${8 * s}" style="fill:var(--card);stroke:var(--sep-strong)"/>` + st(sc([[34, 52], [52, 46], [70, 54], [88, 44]]), 3, 3) + st(sc([[34, 70], [60, 66], [80, 70]]), 2.4, 5, 'm');
  if (kind === 'search') inner = st(sc([[44, 30], [24, 44], [26, 70], [48, 82], [70, 72], [74, 46], [56, 30], [44, 30]]), 3.2, 7) + st(sc([[70, 76], [94, 98]]), 4, 8);
  if (kind === 'check') inner = st(sc([[30, 62], [50, 82], [92, 36]]), 4.2, 9, 'n');
  if (kind === 'cards') inner = `<rect x="${30 * s}" y="${26 * s}" width="${66 * s}" height="${50 * s}" rx="${8 * s}" transform="rotate(8 ${60 * s} ${50 * s})" style="fill:var(--card2)"/><rect x="${24 * s}" y="${36 * s}" width="${66 * s}" height="${50 * s}" rx="${8 * s}" style="fill:var(--card);stroke:var(--sep-strong)"/>` + st(sc([[36, 58], [52, 54], [72, 58]]), 2.6, 11);
  if (kind === 'mic') inner = st(sc([[60, 24], [60, 64]]), 12, 12) + st(sc([[38, 56], [44, 80], [60, 86], [76, 80], [82, 56]]), 3, 13) + st(sc([[60, 88], [60, 100]]), 3, 14);
  if (kind === 'trash') inner = st(sc([[30, 36], [90, 36]]), 3, 15) + st(sc([[38, 40], [44, 96], [76, 96], [82, 40]]), 3, 16) + st(sc([[52, 30], [68, 30]]), 3, 17);
  return `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" aria-hidden="true">${inner}</svg>`;
}

// ---------- ink controls (values come from this.inkBar(surface) in INK_LOGIC) ----------
const TOOL_LABEL = { fountain: 'Fountain pen', ballpoint: 'Ballpoint', pencil: 'Pencil', brush: 'Brush', highlighter: 'Highlighter', eraser: 'Eraser', lasso: 'Lasso', shape: 'Shapes' };
const TOOL_ICON = { fountain: 'fountain', ballpoint: 'ballpoint', pencil: 'pencil', brush: 'brush', highlighter: 'highlighter', eraser: 'eraser', lasso: 'lasso', shape: 'shapes' };
// inkBar({ v: 'bar', tools: [...], colors: ['a','r','b','n'], hls: ['y','gr'], widths: true, undo: true, clear: false, size: 44, style })
// Put `bar: this.inkBar('strip')` in vals(). A compact glass capsule: tools | colours | widths | undo redo.
function inkBar(o = {}) {
  const v = o.v || 'bar', s = o.size || 44;
  const tools = (o.tools || ['fountain', 'highlighter', 'eraser', 'lasso', 'shape']).map((t) => `<button class="gbtn {{ ${v}.t_${t} }}" onClick="{{ ${v}.set_${t} }}" aria-label="${TOOL_LABEL[t]}" style="width:${s}px;height:${s}px">${icon(TOOL_ICON[t], 22)}</button>`).join('');
  const T = require('./tokens');
  const name = (id) => (T.ink.find((k) => k.id === id) || T.highlighters.find((k) => k.id === id) || { name: id }).name;
  const sw = (id, hl) => `<button class="swatch swatch-s {{ ${v}.c_${id} }}" style="--sw:var(--${hl ? 'hl' : 'ink'}-${id})" onClick="{{ ${v}.pick_${id} }}" aria-label="${name(id)}${hl ? ' highlighter' : ''}"><i style="background:var(--${hl ? 'hl' : 'ink'}-${id})"></i></button>`;
  const colors = `<sc-if value="{{ ${v}.isPen }}" hint-placeholder-val="{{ true }}">${(o.colors || ['a', 'k', 'r', 'b', 'n']).map((c) => sw(c)).join('')}</sc-if><sc-if value="{{ ${v}.isHl }}" hint-placeholder-val="{{ false }}">${(o.hls || ['y', 'gr', 'p', 'bl']).map((c) => sw(c, true)).join('')}</sc-if>`;
  const dots = [3, 5, 8];
  const widths = o.widths === false ? '' : '<span class="gsep"></span>' + dots.map((d, i) => `<button class="gbtn {{ ${v}.w_${i} }}" onClick="{{ ${v}.width_${i} }}" aria-label="${['Fine', 'Medium', 'Bold'][i]} width" style="width:${s - 8}px;height:${s}px"><span style="width:${d}px;height:${d}px;border-radius:50%;background:currentColor"></span></button>`).join('');
  const undo = o.undo === false ? '' : `<span class="gsep"></span><button class="gbtn {{ ${v}.undoCls }}" onClick="{{ ${v}.undo }}" aria-label="Undo" style="width:${s}px;height:${s}px">${icon('undo', 21)}</button><button class="gbtn {{ ${v}.redoCls }}" onClick="{{ ${v}.redo }}" aria-label="Redo" style="width:${s}px;height:${s}px">${icon('redo', 21)}</button>`;
  const clear = o.clear ? `<button class="gbtn" onClick="{{ ${v}.clear }}" aria-label="Clear strokes" style="width:${s}px;height:${s}px">${icon('trash', 20)}</button>` : '';
  return `<div class="glass" role="toolbar" aria-label="Pens" style="display:flex;align-items:center;gap:2px;height:${s + 8}px;padding:0 4px;${o.style || ''}">${tools}<span class="gsep"></span>${colors}${widths}${undo}${clear}</div>`;
}
// Selection bar that floats above a lasso selection. Place it INSIDE the drawable surface element.
// v: the inkVals hole (default 'ink'); b: the inkBar hole (default 'bar').
function inkSelBar(v = 'ink', b = 'bar', extra = '') {
  return `<sc-if value="{{ ${v}.selOn }}" hint-placeholder-val="{{ false }}"><div class="sel-bar" role="toolbar" aria-label="Selection" style="{{ ${v}.selBarStyle }}" onPointerDown="{{ ${b}.stop }}">
<button onClick="{{ ${b}.dup }}">${icon('duplicate', 17)}Duplicate</button><span class="sb-sep"></span><button onClick="{{ ${b}.del }}">${icon('trash', 17)}Delete</button>${extra}<span class="sb-sep"></span><button onClick="{{ ${b}.none }}" aria-label="Deselect">${icon('close', 17)}</button></div></sc-if>`;
}

// Root frames (page.artboard adds the root element; these give the device sizes).
const FRAME = { ipad: { w: 1180, h: 820 }, iphone: { w: 402, h: 874 } };

module.exports = { AREAS, href, control, statusBar, homeIndicator, glassBtn, glassGroup, titlePill, ipadToolbar, PLACES, MORE, ipadSidebar, sidebarEcho, searchPill, TABS, iphoneTabBar, iphoneNavBar, menu, popover, sheet, alert, toast, listRow, list, segmented, emptyState, emptyArt, inkBar, inkSelBar, TOOL_LABEL, FRAME };
