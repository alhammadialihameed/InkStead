// SPDX-License-Identifier: GPL-3.0-or-later
// Android system surfaces drawn on screen boards (shared): the runtime permission dialog, the system file
// picker (Storage Access Framework: ACTION_OPEN_DOCUMENT and ACTION_OPEN_DOCUMENT_TREE) and the Android
// share sheet. They are the platform's own UI, so they stay plain Material and carry a small caption that
// names the system API, so nobody mistakes them for Inkstead screens.
'use strict';
const S = require('./shell');

// permission(A, { key, icon, app:'Inkstead', ask, api, allow:{label, patch}, deny:{label, patch}, once })
function permission(A, o) {
  const btns = [[o.allowLabel || 'Allow', o.allow], o.once ? ['Only this time', o.once] : null, [o.denyLabel || 'Don\'t allow', o.deny]].filter(Boolean);
  return `<sc-if value="{{ ${A.is('dlg', o.key)} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov sy-top"><div class="m-scrim m-a-fade" style="z-index:90"></div><div class="sc-dlgw"><div class="m-dlg center m-a-pop sy-perm" role="alertdialog" aria-label="${o.ask}"><div class="ic">${S.ms(o.icon, 24)}</div><h2>${o.ask}</h2><div class="sy-permb">${btns.map(([l, p]) => S.btn(l, { kind: 'text', onClick: A.x(Object.assign({ dlg: null }, p)) })).join('')}</div><p class="sy-cap">${o.api}</p></div></div></div></sc-if>`;
}

// picker(A, { key, mode: 'tree' | 'doc', title, roots, path, items:[{name, icon, sub, pick}], useLabel, onUse, multi })
// tree: choose a folder ("Use this folder" + the Android access confirmation); doc: pick files.
function picker(A, o) {
  const roots = o.roots || [['schedule', 'Recent'], ['phone_android', 'Internal storage'], ['download', 'Downloads'], ['sd_card', 'SD card'], ['folder_shared', 'Nextcloud'], ['sync', 'Syncthing']];
  const tree = o.mode === 'tree';
  const close = A.x({ sheet: null });
  const rows = o.items.map((it) => `<button class="sy-row${it.on ? ` {{ ${it.on} }}` : ''}" onClick="{{ ${it.pick || close} }}">${S.ms(it.icon || (tree ? 'folder' : 'description'), 24, { c: it.c || (tree ? '#5F6368' : undefined) })}<span class="sy-rt"><b>${it.name}</b>${it.sub ? `<small>${it.sub}</small>` : ''}</span>${o.multi && !tree ? `<span class="sy-ck${it.on ? ` {{ ${it.on} }}` : ''}">${S.ms('check', 16)}</span>` : ''}</button>`).join('');
  return `<sc-if value="{{ ${A.is('sheet', o.key)} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov sy-pick m-a-rise${A.wide ? ' wide' : ''}" role="dialog" aria-label="${o.title}">
<div class="sy-ph">${S.ib('close', 'Cancel', { onClick: close })}<b>${o.title}</b><span style="flex:1"></span>${S.ib('search', 'Search')}${S.ib('more_vert', 'More options')}</div>
<div class="sy-pb"><div class="sy-roots">${roots.map(([ic, n], i) => `<span class="sy-root${i === (o.rootOn ?? 1) ? ' on' : ''}">${S.ms(ic, 20)}<span>${n}</span></span>`).join('')}</div>
<div class="sy-main"><div class="sy-path">${(o.path || ['Internal storage', 'Documents']).map((p) => `<span>${p}</span>`).join(S.ms('chevron_right', 18, { flip: true }))}</div>
<div class="sy-list">${rows}</div></div></div>
${tree || o.multi ? `<div class="sy-pf">${tree ? '' : '<span class="m-bodyM m-v" style="flex:1">{{ pickCount }}</span>'}${S.btn(o.useLabel || (tree ? 'Use this folder' : 'Select'), { onClick: o.onUse })}</div>` : ''}
<p class="sy-cap sy-capb">${o.api || (tree ? 'Android file picker · ACTION_OPEN_DOCUMENT_TREE' : 'Android file picker · ACTION_OPEN_DOCUMENT')}</p></div></sc-if>`;
}
// The access confirmation Android shows after "Use this folder".
function treeConfirm(A, o) {
  return `<sc-if value="{{ ${A.is('dlg', o.key)} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov sy-top"><div class="m-scrim m-a-fade" style="z-index:90"></div><div class="sc-dlgw"><div class="m-dlg m-a-pop" role="alertdialog" aria-label="Allow Inkstead to access files in ${o.folder}?" style="max-width:340px"><h2>Allow Inkstead to access files in ${o.folder}?</h2><p>This will let Inkstead access current and future content stored in ${o.folder}.</p><div class="acts">${S.btn('Cancel', { kind: 'text', onClick: A.x({ dlg: null }) })}${S.btn('Allow', { kind: 'text', onClick: o.onAllow })}</div><p class="sy-cap">Android system dialog · persistable URI permission</p></div></div></div></sc-if>`;
}

// shareSheet(A, { key, title, sub, icon, targets }) : the Android sharesheet (Intent.createChooser).
function shareSheet(A, o) {
  const close = A.x({ sheet: null });
  const apps = o.targets || [['Messages', 'sms', '#1A73E8'], ['Email', 'mail', '#D93025'], ['Signal', 'chat', '#3A76F0'], ['Nextcloud', 'cloud', '#0082C9'], ['Files', 'folder', '#5F6368'], ['Nearby Share', 'share', '#1E8E3E'], ['Print', 'print', '#5F6368'], ['Copy', 'content_copy', '#5F6368']];
  return `<sc-if value="{{ ${A.is('sheet', o.key)} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov"><div class="m-scrim m-a-fade" style="z-index:80" onClick="{{ ${close} }}"></div><div class="sy-share m-a-rise" role="dialog" aria-label="Share">
<div class="handle"></div><div class="sy-sh">${S.ms(o.icon || 'description', 28)}<span style="flex:1;min-width:0"><b class="sc-ell" style="display:block">${o.title}</b><small>${o.sub || ''}</small></span>${S.btn('Copy', { kind: 'tonal', size: 'xs', icon: 'content_copy', onClick: A.x({ sheet: null, $toast: 'Copied' }) })}</div>
<div class="sy-apps">${apps.map(([n, ic, c]) => `<button class="sy-app" onClick="{{ ${A.x({ sheet: null, $toast: 'Sent to ' + n })} }}"><span style="background:${c}">${S.ms(ic, 24)}</span><small>${n}</small></button>`).join('')}</div>
<p class="sy-cap" style="text-align:center">Android sharesheet · Intent.ACTION_SEND</p></div></div></sc-if>`;
}

const CSS = `
.sy-top{z-index:100}
.sy-cap{font-size:11px;line-height:14px;color:var(--m-onv);opacity:.8;margin:8px 0 0;font-family:monospace;direction:ltr}
.sy-perm{max-width:320px}
.sy-perm h2 b,.m-dlg h2 b{font-weight:700}
.sy-permb{display:flex;flex-direction:column;align-items:stretch;gap:4px;margin-top:12px}
.sy-permb .m-btn{justify-content:center;background:var(--m-s4);border-radius:999px}
.sy-pick{background:var(--m-s);display:flex;flex-direction:column;z-index:96}
.sy-ph{display:flex;align-items:center;gap:4px;height:64px;padding:28px 4px 0;box-sizing:content-box}
.sy-ph b{font-size:20px;line-height:28px;font-weight:500}
.sy-pb{flex:1;min-height:0;display:flex}
.sy-roots{display:none;width:240px;flex:none;padding:8px 12px;flex-direction:column;gap:2px;background:var(--m-s1)}
.sy-pick.wide .sy-roots{display:flex}
.sy-root{display:flex;align-items:center;gap:12px;height:48px;padding:0 16px;border-radius:999px;font-size:14px;font-weight:500}
.sy-root.on{background:var(--m-sc)}
.sy-main{flex:1;min-width:0;overflow-y:auto;padding:0 8px}
.sy-path{display:flex;align-items:center;gap:2px;padding:8px 12px 12px;font-size:14px;color:var(--m-onv);flex-wrap:wrap}
.sy-path span:last-child{color:var(--m-on);font-weight:600}
.sy-list{display:flex;flex-direction:column}
.sy-row{display:flex;align-items:center;gap:16px;padding:10px 12px;border-radius:12px;width:100%;text-align:start;min-height:56px;box-sizing:border-box}
.sy-row.on{background:var(--m-sc)}
.sy-rt{flex:1;min-width:0}
.sy-rt b{display:block;font-weight:500;font-size:16px;line-height:22px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.sy-rt small{display:block;font-size:12px;line-height:16px;color:var(--m-onv)}
.sy-ck{width:22px;height:22px;border-radius:6px;box-shadow:inset 0 0 0 2px var(--m-onv);display:flex;align-items:center;justify-content:center;color:transparent}
.sy-ck.on{background:var(--m-p);box-shadow:none;color:var(--m-onp)}
.sy-pf{display:flex;align-items:center;justify-content:flex-end;gap:12px;padding:12px 16px;border-top:1px solid var(--m-olv)}
.sy-capb{padding:0 16px 28px;margin:0}
.sy-share{position:absolute;inset-inline:0;bottom:0;z-index:81;background:var(--m-s1);border-radius:28px 28px 0 0;padding:0 16px 28px;max-width:640px;margin-inline:auto}
.sy-share .handle{width:32px;height:4px;border-radius:2px;background:var(--m-onv);opacity:.4;margin:12px auto 8px}
.sy-sh{display:flex;align-items:center;gap:12px;padding:8px 4px 16px;border-bottom:1px solid var(--m-olv)}
.sy-sh small{font-size:12px;color:var(--m-onv)}
.sy-apps{display:grid;grid-template-columns:repeat(4,1fr);gap:16px 8px;padding:16px 0 4px}
.sy-app{display:flex;flex-direction:column;align-items:center;gap:6px;min-width:0}
.sy-app span{width:52px;height:52px;border-radius:50%;display:flex;align-items:center;justify-content:center;color:#fff}
.sy-app small{font-size:12px;line-height:16px;text-align:center;max-width:100%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.an[data-eink=on] .sy-app span{background:#000 !important}
`;
module.exports = { permission, picker, treeConfirm, shareSheet, CSS };
