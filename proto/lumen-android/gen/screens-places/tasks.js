// SPDX-License-Identifier: GPL-3.0-or-later
// Tasks (Android): smart lists, sources (todo.txt, calendar.txt, notes), quick add with natural dates,
// groups by date, completion animation, inspector, filters and sort, save a view, reminders with the
// notifications-off state. Two panes on tablets (list + inspector), pushed inspector on phones.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;

// Counts on the chips are the rows each list holds below.
const LISTS = [['today', 'Today', 'today', 4], ['upcoming', 'Upcoming', 'date_range', 5], ['flagged', 'Flagged', 'flag', 2], ['all', 'All', 'inbox', 9], ['done', 'Done', 'task_alt', 3]];
// id, title, due, source, group (today / tomorrow / week), flagged
const TASKS = [
  ['t0', 'Hand in lab report 6', 'Today 17:00', 'Physics 201', 'today', true],
  ['t1', 'Read chapter 9 before Thursday', 'Today', 'Lecture 14', 'today', false],
  ['t2', 'Email Okafor about the mount', 'Today', 'Lab meeting', 'today', false],
  ['t6', 'Pay the lab printing fee', 'Today', 'todo.txt', 'today', false],
  ['t3', 'Buy printer paper', 'Tomorrow', 'todo.txt', 'tomorrow', false],
  ['t7', 'Return the library books', 'Tomorrow', 'calendar.txt', 'tomorrow', false],
  ['t4', 'Thesis chapter 2 draft', 'Fri 13 Dec', 'Thesis', 'week', true],
  ['t5', 'Book a room for the study group', 'Mon 16 Dec', 'calendar.txt', 'week', false],
  ['t8', 'Send the poster to print', 'Tue 17 Dec', 'Thesis', 'week', false],
];
const DONE_TASKS = [
  ['x0', 'Order the sample vials', 'Yesterday', 'Physics 201'],
  ['x1', 'Reply to Dr. Okafor', 'Mon 8 Dec', 'Lab meeting'],
  ['x2', 'Hand in problem set 5', 'Fri 5 Dec', 'Problem set 5'],
];

function build(dev) {
  const A = SC.area(dev, 'Tasks'); A.home = A.phone ? 'home' : 'list';
  const row = ([id, t, due, src, , flag]) => `<div class="tk-row {{ ${A.on('sel', id)} }} {{ DONE.${id} }}"><button class="tk-ck {{ CK.${id} }}" aria-label="Complete ${t}" onClick="{{ TK.${id} }}">${ms('check', 18)}</button><button class="tk-body" onClick="{{ ${A.x(A.tab ? { sel: id } : { sel: id, $push: 'insp' })} }}"><span class="m-bodyL tk-t mo-strike">${t}</span><span class="m-bodyS m-v tk-m">${ms('event', 14)}<span>${due}</span><span>·</span><span>${src}</span></span></button>${flag ? ms('flag', 18, { c: 'var(--m-err)' }) : ''}</div>`;
  // A group is shown while it still has an open task (finished rows fold away), a heading never stands over nothing.
  const group = (title, key) => `<sc-if value="{{ GV.${key} }}" hint-placeholder-val="{{ true }}">${SC.sec(title)}<div class="tk-g">${TASKS.filter((t) => (key === 'flagged' ? t[5] : t[4] === key)).map(row).join('')}</div></sc-if>`;
  const doneRow = ([id, t, due, src]) => `<div class="tk-row done"><span class="tk-ck on" aria-hidden="true">${ms('check', 18)}</span><span class="tk-body"><span class="m-bodyL tk-t">${t}</span><span class="m-bodyS m-v tk-m">${ms('event', 14)}<span>${due}</span><span>·</span><span>${src}</span></span></span></div>`;
  // One body per chip: Today, Upcoming (tomorrow and later), Flagged, All and Done filter the same rows. A list whose
  // rows are all finished shows its own empty state.
  const empty = (k, icon, title, body) => `<sc-if value="{{ EM.${k} }}" hint-placeholder-val="{{ false }}">${SC.emptyBlock({ icon, title, body })}</sc-if>`;
  // Tablet: picking another smart list fades the rows through (kit/motion.js [data-mo-view=swap]).
  const view = (k, inner) => `<sc-if value="{{ ${A.is('list', k)} }}" hint-placeholder-val="{{ ${k === 'today'} }}">${A.phone ? inner : `<div data-mo-view="swap">${inner}</div>`}</sc-if>`;
  const groups = `${view('today', group('Today', 'today') + empty('today', 'task_alt', 'Nothing due today', 'Everything for today is done. Finished tasks wait in Done.'))}
${view('upcoming', group('Tomorrow', 'tomorrow') + group('This week', 'week') + empty('upcoming', 'date_range', 'Nothing coming up', 'Tasks with a later date show up here.'))}
${view('flagged', group('Flagged', 'flagged') + empty('flagged', 'flag', 'No flagged tasks', 'Flag a task to keep it close.'))}
${view('all', group('Today', 'today') + group('Tomorrow', 'tomorrow') + group('This week', 'week') + empty('all', 'task_alt', 'Nothing to do', 'Write [ ] in any note, or add a task above. Tasks from todo.txt and calendar.txt show up here too.'))}
${view('done', `${SC.sec('Done')}<div class="tk-g">${DONE_TASKS.map(doneRow).join('')}</div>`)}`;
  // Smart-list colours, as on Apple Lumen (the phone root tiles use the same).
  const TILE_C = { today: '#1F5EFF', upcoming: '#E0A920', flagged: '#E5484D', all: '#5B6478', done: '#8E8E93' };
  // Tablet landscape: the smart lists as a row of coloured count tiles (the iPad column of tiles), selected one ringed.
  // Compose: Row of five Cards (onClick selects the list), CircleShape icon badge, selected = BorderStroke(2.dp, primary).
  const lists = A.tab ? `<div class="tk-srow" data-pill>${LISTS.map(([k, t, icon, n]) => `<button class="m-card tk-tile tk-st {{ ${A.on('list', k)} }}" onClick="{{ ${A.x({ list: k })} }}" aria-label="${t}, ${n}"><span class="tk-tic" style="background:${TILE_C[k]}">${ms(icon, 18, { f: 1 })}</span><b class="tk-tn">${n}</b><span class="tk-tl">${t}</span></button>`).join('')}</div>` : `<div class="sc-chips tk-lists">${LISTS.map(([k, t, icon, n]) => S.chip(`${t} ${n}`, { icon, onClick: A.x({ list: k }), on: A.on('list', k) })).join('')}</div>`;
  const quick = `<div class="tk-add">${ms('add', 22, { c: 'var(--m-p)' })}<input class="sc-in tk-in" aria-label="Add a task" value="Call the dentist tomorrow 9:00 !"><button class="m-btn tonal" onClick="{{ ${A.x({ added: true, $toast: 'Added for tomorrow at 9:00' })} }}">Add</button></div><div class="m-bodyS m-v tk-parse">${ms('event', 14)} <span>Tomorrow 9:00</span> · ${ms('flag', 14)} <span>Flagged</span> · <span>Saved to todo.txt</span></div>`;
  const filt = `<div class="sc-row" style="gap:8px;margin-top:6px">${S.chip('Sources', { kind: 'filter', trail: 'arrow_drop_down', onClick: A.x({ menu: 'src' }) })}${S.chip('Sort: due date', { kind: 'filter', trail: 'arrow_drop_down', onClick: A.x({ menu: 'sort' }) })}<span class="sc-grow"></span>${S.btn('Save view', { kind: 'text', icon: 'bookmark_add', onClick: A.x({ dlg: 'save' }) })}</div>`;
  const notifBanner = `<sc-if value="{{ S.noNotif }}" hint-placeholder-val="{{ false }}">${SC.banner('notifications_off', 'Notifications are off, so reminders cannot ring.', { tone: 'warn', action: 'Turn on', onAction: A.x({ dlg: 'perm' }) })}</sc-if>`;
  const list = `${lists}${notifBanner}${quick}${filt}${groups}`;
  const insp = `<div class="m-card" style="padding:16px 18px"><div class="m-titleL">Hand in lab report 6</div><div class="m-bodyM m-v" style="margin-top:4px">From Physics 201 › Lab report 6, line 3</div></div>
${S.list([{ icon: 'event', title: 'Due', value: 'Today 17:00', chevron: true }, { icon: 'notifications', title: 'Remind me', value: '16:00', chevron: true, onClick: A.x({ dlg: 'perm' }) }, { icon: 'repeat', title: 'Repeat', value: 'Never', chevron: true }, { icon: 'flag', title: 'Flagged', toggle: true }, { icon: 'description', title: 'Open the note', chevron: true, onClick: A.toast('Opens Lab report 6') }])}
<div class="sc-lab" style="padding-inline:0">Steps</div>${S.list([{ title: 'Plot the spectrum', on: true }, { title: 'Write the discussion' }])}`;
  const listPane = SC.stateSwitch(A, { normal: list,
    empty: SC.emptyBlock({ icon: 'task_alt', title: 'Nothing to do', body: 'Write [ ] in any note, or add a task above. Tasks from todo.txt and calendar.txt show up here too.', actions: [{ label: 'Add a task', onClick: A.x({ st: 'normal' }) }] }),
    loading: SC.loadingBlock('Reading todo.txt and your notes'),
    error: SC.emptyBlock({ icon: 'error', tone: 'err', title: 'todo.txt could not be read', body: 'Line 42 is not valid todo.txt. The file is untouched; other tasks still show.', actions: [{ label: 'Open todo.txt', onClick: A.toast('Opens todo.txt') }] }),
    offline: SC.banner('cloud_off', 'Offline. Tasks work on this device; changes sync later.', { tone: 'mute' }),
    denied: SC.emptyBlock({ icon: 'notifications_off', tone: 'mute', title: 'Reminders are blocked', body: 'Android notifications for Inkstead are off. Tasks still work; reminders will not ring.', actions: [{ label: 'Open Android settings', onClick: A.toast('Opens Android settings › Notifications') }] }) });
  let main;
  if (A.tab) {
    main = `<div class="tk-2"><div class="tk-l sc-scroll"><div class="m-headlineM" style="margin:8px 0 12px">Tasks</div>${listPane}</div><div class="tk-r sc-scroll"><div class="m-over">Inspector</div>${insp}</div></div>`;
  } else {
    // Phone root, as on iPhone: smart lists as tiles with their counts, then saved views, text files and folders.
    // A tile opens the list screen on that list; the chips there still switch lists.
    const tiles = `<div class="tk-tiles">${LISTS.map(([k, t, icon, n]) => `<button class="m-card tk-tile" onClick="{{ ${A.x({ list: k, $push: 'list' })} }}"><span class="tk-tic" style="background:${TILE_C[k]}">${ms(icon, 20, { f: 1 })}</span><b class="tk-tn">${n}</b><span class="tk-tl">${t}</span></button>`).join('')}</div>`;
    const fileRows = [{ icon: 'checklist', title: 'todo.txt', sub: 'Library root', value: 7, chevron: true, onClick: A.toast('Opens todo.txt') }, { icon: 'event', title: 'calendar.txt', sub: '3 this week', chevron: true, onClick: A.toast('Opens calendar.txt') }, { icon: 'notifications', title: 'Reminders', value: 4, chevron: true, onClick: A.x({ list: 'upcoming', $push: 'list' }) }];
    const home = `${tiles}${SC.label('Saved views')}${S.list([{ icon: 'filter_list', title: 'Errands', sub: '@home @shop', value: 2, chevron: true, onClick: A.x({ list: 'all', $push: 'list' }) }])}${SC.label('Text files')}${S.list(fileRows)}${SC.label('By folder')}${S.list([['physics', 'Physics 201', 3], ['thesis', 'Thesis', 2]].map(([id, t, n]) => ({ lead: `<span class="lead tk-fl">${ms('folder', 22, { f: 1, c: L.folderColor(id) })}</span>`, title: t, value: n, chevron: true, onClick: A.x({ list: 'all', $push: 'list' }) })))}`;
    main = SC.screens(A, [{ id: 'home', first: true, over: '9 open, from 6 notes and files', title: 'Tasks', body: home, actions: [{ icon: 'search', label: 'Search', onClick: A.toast('Opens Search') }] }, { id: 'list', back: 'home', title: 'Tasks', body: listPane, actions: [{ icon: 'search', label: 'Search', onClick: A.toast('Opens Search') }] }, { id: 'insp', back: 'list', title: 'Task', body: insp }]);
  }
  const overlay = `${SC.SY.permission(A, { key: 'perm', icon: 'notifications', ask: 'Allow Inkstead to send you notifications?', api: 'POST_NOTIFICATIONS', allow: A.x({ dlg: null, noNotif: false, $toast: 'Reminders on' }), deny: A.x({ dlg: null, noNotif: true }) })}
${SC.dialog(A, { key: 'save', title: 'Save view', body: SC.field('Name', 'Physics this week'), actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Save', onClick: A.x({ dlg: null, $toast: 'View saved' }) }] })}
${SC.menu(A, { key: 'src', top: A.phone ? 320 : 250, start: 24, items: [{ label: 'Notes', icon: 'description', on: true }, { label: 'todo.txt', icon: 'checklist', on: true }, { label: 'calendar.txt', icon: 'event', on: true }] })}
${SC.menu(A, { key: 'sort', top: A.phone ? 320 : 250, start: 140, items: [{ label: 'Due date', icon: 'event', on: true }, { label: 'Flagged first', icon: 'flag' }, { label: 'Note', icon: 'description' }, { label: 'Added', icon: 'schedule' }] })}`;
  const body = SC.frame(A, { active: 'tasks', overlay, body: main, raw: A.tab ? undefined : undefined, onNew: A.x({ $toast: 'Add a task' }) });
  const logic = `onUndo() { const id = this._lastDone; if (id) { this._lastDone = null; this.setState({ ['d_' + id]: 0 }); } }
  areaMore(s) {
    const ids = ${JSON.stringify(TASKS.map((t) => t[0]))};
    const TK = {}, CK = {}, DONE = {};
    for (const id of ids) {
      // Strike-through and Undo (catalog pattern 6): the line draws, the row fades to half, folds away after 600 ms
      // while the snackbar offers Undo.
      TK[id] = () => { this._lastDone = id; this.setState(Object.assign({ ['d_' + id]: 1 }, this.applyPatch({ $toast: 'Task done' })), () => { clearTimeout(this._tkT); this._tkT = setTimeout(() => { if (this.state['d_' + id] === 1) this.setState({ ['d_' + id]: 2 }); }, 600); }); };
      CK[id] = s['d_' + id] ? 'on' : '';
      DONE[id] = s['d_' + id] === 2 ? 'done mo-done gone' : s['d_' + id] ? 'done mo-done' : '';
    }
    // Open rows left per group and per list: a finished row folds away (state 2), so a group or a whole list can empty out.
    const G = ${JSON.stringify(Object.fromEntries(['today', 'tomorrow', 'week'].map((g) => [g, TASKS.filter((t) => t[4] === g).map((t) => t[0])])))};
    const FL = ${JSON.stringify(TASKS.filter((t) => t[5]).map((t) => t[0]))};
    const n = (a) => a.filter((id) => s['d_' + id] !== 2).length;
    const GV = { today: n(G.today) > 0, tomorrow: n(G.tomorrow) > 0, week: n(G.week) > 0, flagged: n(FL) > 0 };
    const EM = { today: !GV.today, upcoming: !GV.tomorrow && !GV.week, flagged: !GV.flagged, all: !GV.today && !GV.tomorrow && !GV.week };
    return { TK, CK, DONE, GV, EM };
  }`;
  const css = L.CSS + `
.tk-lists{flex-wrap:nowrap;overflow-x:auto;margin-bottom:12px}
.tk-tiles{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.tk-tile{display:grid;grid-template-columns:1fr auto;align-items:center;row-gap:10px;padding:14px 16px;border:0;text-align:start;font:inherit;color:var(--m-on);cursor:pointer}
.tk-tic{width:32px;height:32px;border-radius:50%;display:grid;place-items:center;color:#fff}
.tk-tn{font-size:28px;line-height:32px;font-weight:600;text-align:end}.tk-tl{grid-column:1/-1;font-size:15px;line-height:20px;font-weight:500;color:var(--m-onv)}
.tk-fl{background:transparent!important}
.tk-srow{display:grid;grid-template-columns:repeat(5,1fr);gap:10px;margin-bottom:14px}
.tk-st{padding:10px 12px;row-gap:6px;box-shadow:var(--m-cardsh)}.tk-st .tk-tic{width:28px;height:28px}.tk-st .tk-tn{font-size:22px;line-height:28px}.tk-st .tk-tl{font-size:13px;line-height:18px}
.tk-st.on{box-shadow:inset 0 0 0 2px var(--m-p),var(--m-cardsh)}
/* tablet: the selection ring slides from the old tile to the new one (kit/motion.js data-pill, drawn as a ring here) */
.an .tk-srow[data-pill]>.tk-st.on{background:var(--m-cd);box-shadow:var(--m-cardsh);z-index:2}
.tk-srow[data-pill]>.tk-st::before{background:transparent;box-shadow:inset 0 0 0 2px var(--m-p);z-index:1}
.an[data-eink=on] .tk-srow[data-pill]>.tk-st::before{background:transparent;box-shadow:inset 0 0 0 3px #000}
.tk-row{transition:opacity .4s,max-height .4s,background-color 200ms}
.an[data-eink=on] .tk-st .tk-tic{background:#000!important}
.tk-add{display:flex;align-items:center;gap:10px;background:var(--m-cd);border-radius:28px;padding:4px 6px 4px 16px}
.tk-in{flex:1;min-width:0;background:none;border:0;height:48px;padding:0}
.tk-parse{display:flex;align-items:center;gap:6px;flex-wrap:wrap;padding:6px 16px 0}
.tk-g{display:flex;flex-direction:column;background:var(--m-cd);border-radius:20px;overflow:hidden}
.tk-row{display:flex;align-items:center;gap:12px;padding:10px 16px;min-height:64px;transition:opacity .4s,max-height .4s;max-height:120px}
.tk-row+.tk-row{border-top:1px solid var(--m-olv)}
.tk-row.on{background:var(--m-sc)}
.tk-row.done .tk-t{text-decoration:line-through;opacity:.6}
.tk-row.done .tk-t.mo-strike{text-decoration:none}
.tk-row.gone{opacity:0;max-height:0;min-height:0;padding-block:0;overflow:hidden}
.tk-ck{flex:none;width:28px;height:28px;border-radius:50%;box-shadow:inset 0 0 0 2px var(--m-ol);display:grid;place-items:center;color:transparent}
.tk-ck.on{background:var(--m-p);color:var(--m-onp);box-shadow:none}
.tk-body{flex:1;min-width:0;display:flex;flex-direction:column;align-items:flex-start;text-align:start}
.tk-m{display:flex;align-items:center;gap:4px}
.tk-2{display:flex;height:100%;gap:0}
.tk-l{flex:1.3;min-width:0;padding:16px 24px;overflow:auto}
.tk-r{flex:1;min-width:0;padding:24px;overflow:auto;background:var(--m-s1);border-start-start-radius:28px}`;
  return SC.build(A, { title: 'Tasks', body, logic, css, state: { list: 'today', sel: 't0', noNotif: true } });
}

const coverage = L.cov('Tasks', [
  ['Smart lists: Today, Upcoming, Flagged, All, Done', 'tasks', 'Tasks › list chips'],
  ['Tasks from notes, todo.txt and calendar.txt', 'tasks (sources), interop.todotxt', 'Tasks › Sources menu'],
  ['Quick add with natural dates and flags', 'tasks (parse)', 'Tasks › quick add'],
  ['Groups by date and completion animation', 'tasks', 'Tasks › tick a task'],
  ['Inspector: due, reminder, repeat, flag, steps, open note', 'tasks', 'Tasks › inspector (two panes on tablet)'],
  ['Filters, sort and saved views', 'tasks (views)', 'Tasks › Sort, Save view'],
  ['Reminders need POST_NOTIFICATIONS; banner when off', 'reminders, platform', 'Tasks › banner → system dialog'],
  ['Nothing to do', 'tasks', 'Tasks › state Empty', 'empty'],
  ['Broken todo.txt line', 'interop.todotxt', 'Tasks › state Error', 'error'],
  ['Notifications blocked', 'reminders', 'Tasks › state No permission', 'denied'],
]);
module.exports = { build, coverage, portrait: true };
