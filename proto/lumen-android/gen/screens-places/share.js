// SPDX-License-Identifier: GPL-3.0-or-later
// Share (Android): libraries (mine and shared), a shared library with people and roles (Owner, Admin, Editor,
// Reader), invite links (role, expiry, max uses), join requests with a check code, presence in a shared note,
// join with a pasted link, export a document through the Android sharesheet, and "Save to Inkstead" as an
// Android share target (ACTION_SEND from a browser or another app).
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;

const PEOPLE = [['SK', '#2F6FDB', 'Sam Kowalski', 'You · Owner', true], ['LV', '#12A594', 'Lena Visser', 'Admin', true], ['OA', '#E8772E', 'Dr. Okafor', 'Editor', false], ['MJ', '#8E4EC6', 'Mo Jansen', 'Reader', false]];

function build(dev) {
  const A = SC.area(dev, 'Share'); A.home = 'home';
  const go = (id) => SC.go(A, id);
  // Home, as on Apple Lumen: a pending join request on top, solid colour tiles for the libraries, then what I share and
  // what is shared with me.
  const home = `<sc-if value="{{ S.req }}" hint-placeholder-val="{{ true }}">${SC.banner('person_add', 'Noor Haddad asks to join. Check code 274 019.', { tone: 'info', action: 'Review', onAction: A.x({ dlg: 'req' }) })}</sc-if>${SC.sec('Libraries', '', 'margin-top:0')}${S.list([{ lead: `<span class="lead">${require(L.P.LUMEN_KIT + '/brand').appIcon('arch', 32)}</span>`, title: 'My library', sub: 'Only you · 48 items', value: 'Open', on: true }, { icon: 'group', iconBg: '#12A594', iconC: '#fff', title: 'Lab notes', sub: 'Shared with 4 people · you are Owner', chevron: true, onClick: go('lab') }, { icon: 'group', iconBg: '#8E4EC6', iconC: '#fff', title: 'Reading group', sub: 'Shared with you · Reader', chevron: true, onClick: A.toast('Opens Reading group') }])}
<div class="sc-chips" style="margin-top:14px">${S.btn('Share a folder', { icon: 'group_add', onClick: A.h('newShare', { sheet: 'people' }) })}${S.btn('Join with a link', { kind: 'tonal', icon: 'link', onClick: A.h('join', { sheet: 'join', joinStep: 'paste' }) })}</div>
${A.phone ? '' : `${SC.sec('Shared by me')}${S.list([{ icon: 'folder', iconBg: '#2F6FDB', iconC: '#fff', title: 'Thesis', sub: '3 people · 1 invite link', value: `<span class="sh-avs">${PEOPLE.slice(1, 4).map(([i, c]) => SC.avatar(i, c)).join('')}</span>`, chevron: true, onClick: A.toast('Opens Thesis sharing') }, { icon: 'folder', iconBg: '#E8772E', iconC: '#fff', title: 'Physics 201', sub: 'Read-only link · 12 views', chevron: true, onClick: A.toast('Opens Physics 201 sharing') }])}
${SC.sec('Shared with me')}${S.list([{ icon: 'menu_book', iconBg: '#8E4EC6', iconC: '#fff', title: 'Reading list', sub: 'From Priya Nair · Reader', chevron: true, onClick: A.toast('Opens Reading list') }])}`}
${SC.sec('Send a copy')}${S.list([{ icon: 'picture_as_pdf', title: 'Export Lecture 14 as PDF', sub: 'Then pick an app in the Android sharesheet', onClick: A.x({ sheet: 'android' }) }, { icon: 'download', title: 'Save to Inkstead from other apps', sub: 'Share a page or text from your browser to Inkstead', chevron: true, onClick: A.h('target', { sheet: 'target' }) }])}`;
  const lab = `<div class="sc-row" style="margin-bottom:12px">${PEOPLE.map(([i, c, , , on]) => SC.avatar(i, c, { online: on })).join('')}<span class="m-bodyM m-v">2 here now</span></div>
<sc-if value="{{ S.req }}" hint-placeholder-val="{{ true }}">${SC.banner('person_add', 'Noor Haddad asks to join. Check code 274 019.', { tone: 'info', action: 'Review', onAction: A.x({ dlg: 'req' }) })}</sc-if>
${SC.sec('People', S.btn('Invite', { kind: 'text', icon: 'person_add', onClick: 'H.newShare' }), 'margin-top:4px')}${S.list(PEOPLE.map(([i, c, n, role]) => ({ lead: `<span class="lead" style="background:none">${SC.avatar(i, c)}</span>`, title: n, sub: role, trail: role.startsWith('You') ? '' : S.ib('more_vert', 'Change role for ' + n, { onClick: A.x({ menu: 'role' }) }) })))}
${SC.sec('Invite links')}${S.list([{ icon: 'link', title: 'Editor link', sub: 'Expires in 7 days · 3 of 10 uses', trail: S.ib('content_copy', 'Copy link', { onClick: A.toast('Link copied') }) }, { icon: 'link', title: 'Reader link', sub: 'Never expires · unlimited', trail: S.ib('link_off', 'Stop link', { onClick: A.toast('Link stopped') }) }])}
<div style="margin-top:10px">${S.btn('New invite link', { kind: 'tonal', icon: 'add_link', onClick: A.h('lnk', { sheet: 'link' }) })}</div>
${SC.sec('You in Lab notes')}${S.list([{ title: 'Display name', value: 'Sam K.', chevron: true }, { title: 'Show who wrote what', toggle: 'SWa', onToggle: A.h('ta', { $toggle: 'authors' }) }, { title: 'Hide me from presence', toggle: 'SWh', onToggle: A.h('th', { $toggle: 'hideMe' }) }])}
${SC.sec('In a shared note')}<div class="m-card sh-pres"><div class="sc-row">${SC.avatar('LV', '#12A594', { online: true })}<span class="sc-grow"><b class="m-titleS" style="display:block">Lena is on page 3 of Lab protocol</b><span class="m-bodyS m-v">Writing now</span></span>${S.btn('Follow', { kind: 'tonal', onClick: A.toast('Following Lena') })}</div></div>`;
  const content = SC.stateSwitch(A, {
    normal: SC.screens(A, [{ id: 'home', first: true, title: 'Share', body: home }, { id: 'lab', back: 'home', title: 'Lab notes', sub: 'Shared library · 4 people', body: lab, actions: [{ icon: 'more_vert', label: 'More', onClick: A.x({ menu: 'labm' }) }] }]),
    empty: SC.emptyBlock({ icon: 'group', tone: 'mute', title: 'Nothing shared yet', body: 'Share a folder with people you trust. They need Inkstead; no account with us.', actions: [{ label: 'Share a folder', onClick: 'H.newShare' }, { label: 'Join with a link', onClick: 'H.join' }] }),
    loading: SC.loadingBlock('Checking who has access'),
    error: SC.emptyBlock({ icon: 'link_off', tone: 'err', title: 'This invite link no longer works', body: 'It expired or reached its uses. Ask Lena for a new one.', actions: [{ label: 'Paste another link', onClick: A.x({ st: 'normal', sheet: 'join', joinStep: 'paste' }) }] }),
    offline: SC.banner('cloud_off', 'Offline. Invites and role changes go out when you are back.', { tone: 'mute' }),
    denied: SC.emptyBlock({ icon: 'lock_person', tone: 'mute', title: 'Readers cannot invite people', body: 'You are a Reader in Reading group. Ask an Owner or Admin to invite someone.', actions: [{ label: 'Ask Lena', onClick: A.toast('Request sent to Lena') }] }),
  });
  const joinBody = `<sc-if value="{{ ${A.is('joinStep', 'paste')} }}" hint-placeholder-val="{{ true }}">${SC.field('Invite link', 'inkstead://join/lab-notes#Qm4x…')}<div style="margin-top:12px">${S.btn('Continue', { onClick: A.x({ joinStep: 'wait', $seq: [[2200, { sheet: null, joinStep: 'paste', $toast: 'You joined Lab notes as Editor' }]] }) })}</div></sc-if>
<sc-if value="{{ ${A.is('joinStep', 'wait')} }}" hint-placeholder-val="{{ false }}"><div class="sy2-add" style="display:flex;flex-direction:column;align-items:center;gap:12px;text-align:center">${S.loading(56)}<b class="m-titleL">Waiting to be let in</b><p class="m-bodyM m-v" style="margin:0">Tell Lena this check code:</p><div class="num no-tr" translate="no" dir="ltr" style="font-size:36px;font-weight:700;letter-spacing:4px">274 019</div></div></sc-if>`;
  const overlay = `${SC.sheet(A, { key: 'people', title: 'Share Lab notes', body: `${SC.field('Name or code', '', { ph: 'Add people by their Inkstead code' })}<div class="sc-lab" style="padding-inline:0">Role</div><div style="display:flex;flex-direction:column;gap:8px">${[['Admin', 'Invite people and change roles'], ['Editor', 'Add and change notes'], ['Reader', 'Read and search only']].map(([r, s]) => SC.radio(r, s, A.on('role', r), A.x({ role: r }))).join('')}</div>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Share', kind: 'filled', onClick: A.x({ sheet: null, $toast: 'Invite sent' }) }] })}
${SC.sheet(A, { key: 'link', title: 'New invite link', body: S.list([{ title: 'Role', value: 'Editor', chevron: true }, { title: 'Expires', value: '7 days', chevron: true }, { title: 'Max uses', value: '10', chevron: true }, { title: 'Ask me before someone joins', toggle: true }]), actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Create and share', kind: 'filled', onClick: A.x({ sheet: 'android' }) }] })}
${SC.sheet(A, { key: 'join', title: 'Join with a link', body: joinBody })}
${SC.sheet(A, { key: 'target', title: 'Save to Inkstead', body: `<div class="m-card" style="padding:12px 14px;margin-bottom:12px"><div class="m-bodyS m-v">Shared from your browser</div><b class="m-titleS">The Carnot cycle — Wikipedia</b><div class="m-bodyS m-v no-tr" translate="no" dir="ltr">en.wikipedia.org/wiki/Carnot_cycle</div></div>${S.list([{ icon: 'article', title: 'Save as a web page note', sub: 'Text and images, readable offline' }, { icon: 'note_add', title: 'Add to a note', sub: 'Lecture 14 — Thermodynamics' }, { icon: 'bolt', title: 'Quick note to Inbox' }].map((r) => Object.assign(r, { onClick: A.x({ sheet: null, $toast: 'Saved to Physics 201' }) })))}<p class="sc-foot" style="padding-inline:0">Inkstead appears in the Android sharesheet of every app. Offline, the link is kept and the page is fetched later.</p>` })}
${SC.SY.shareSheet(A, { key: 'android', title: 'Lecture 14 — Thermodynamics.pdf', sub: 'PDF · 4.2 MB', icon: 'picture_as_pdf' })}
${SC.dialog(A, { key: 'req', title: 'Let Noor Haddad in?', text: 'Their screen shows 274 019. Only let them in if it matches.', actions: [{ label: 'Decline', onClick: A.x({ dlg: null, req: false, $toast: 'Declined' }) }, { label: 'Let in as Editor', onClick: A.x({ dlg: null, req: false, $toast: 'Noor joined as Editor' }) }] })}
${SC.menu(A, { key: 'role', top: A.phone ? 380 : 360, end: 24, items: [{ label: 'Admin', onClick: A.x({ menu: null, $toast: 'Role changed' }) }, { label: 'Editor', on: true, onClick: A.x({ menu: null }) }, { label: 'Reader', onClick: A.x({ menu: null, $toast: 'Role changed' }) }, { gap: true }, { label: 'Remove from library', danger: true, onClick: A.x({ menu: null, $toast: 'Dr. Okafor removed' }) }] })}
${SC.menu(A, { key: 'labm', top: 96, end: 16, items: [{ label: 'Circles…', icon: 'groups', onClick: A.x({ menu: null, $toast: 'Opens Circles' }) }, { label: 'Leave library', icon: 'logout', danger: true, onClick: A.x({ menu: null, $toast: 'Left Lab notes' }) }] })}`;
  const body = A.phone ? SC.frame(A, { active: 'none', overlay, raw: `<div class="sc-main" style="inset:32px 0 100px 0">${content}</div>` }) : SC.frame(A, { active: 'none', overlay, body: content });
  const logic = `areaMore(s) { return { SWa: s.authors ? 'on' : '', SWh: s.hideMe ? 'on' : '' }; }`;
  return SC.build(A, { title: 'Share', body, logic, css: L.CSS + '.sh-pres{padding:14px 16px}.sh-avs{display:inline-flex;margin-inline-end:4px}.sh-avs>*+*{margin-inline-start:-8px}', state: { req: true, role: 'Editor', joinStep: 'paste', authors: true } });
}

const coverage = L.cov('Share', [
  ['Libraries: mine and shared, with my role', 'share (libraries)', 'Share › Libraries'],
  ['Share a folder with people and roles Owner, Admin, Editor, Reader', 'share.members', 'Share › Share a folder sheet; Lab notes › People › role menu'],
  ['Invite links with role, expiry, max uses; stop a link', 'share.invite', 'Share › Lab notes › Invite links; New invite link sheet'],
  ['Join requests with a check code', 'share.join', 'Share › Lab notes › request banner → dialog'],
  ['Join with a pasted link and waiting room', 'share.join', 'Share › Join with a link sheet'],
  ['Display name, show authors, hide from presence', 'share.members, presence', 'Share › Lab notes › You in Lab notes'],
  ['Presence and follow in a shared note', 'presence', 'Share › Lab notes › In a shared note'],
  ['Export and the Android sharesheet', 'export', 'Share › Export Lecture 14 as PDF → sharesheet'],
  ['Save to Inkstead from other apps (Android share target, ACTION_SEND)', 'import.web', 'Share › Save to Inkstead sheet'],
  ['Expired invite link', 'share.invite', 'Share › state Error', 'error'],
  ['Reader cannot invite', 'share.members', 'Share › state No permission', 'denied'],
]);
module.exports = { build, coverage, portrait: false };
