// Tasks (iPad + iPhone): smart lists (Today, Upcoming, Flagged, All, Done), sources (notes, notebooks,
// todo.txt, calendar.txt), saved views, quick add with natural dates (en/nl/ar), groups Overdue..Later,
// completion animation, task inspector (date + reminder picker, repeat, priority, projects, contexts,
// source note), filters and sort menu, Save view, todo.txt List/Text, calendar.txt, reminders list with
// unreadable items and notifications-off state.
'use strict';
const L = require('./lib');
const { S, Th, K, C, icon, btn, chip, sec, card } = L;

const T = C.tasks;
const LISTS = [['today', 'Today', 'today', '#1F5EFF', 3], ['upcoming', 'Upcoming', 'calendar', '#E3AE2A', 4], ['flagged', 'Flagged', 'flag', '#E5484D', 1], ['all', 'All', 'tasks', '#5B6B8C', 7], ['done', 'Done', 'checkCircle', '#8B8D98', 2]];
const GROUPS = { today: [['Overdue', []], ['Today', ['t1', 't2', 't3']]], upcoming: [['Tomorrow', ['t4']], ['This week', ['t5', 't6']], ['Later', ['t7']]], flagged: [['Flagged', ['t1']]], all: [['Today', ['t1', 't2', 't3']], ['Tomorrow', ['t4']], ['This week', ['t5', 't6']], ['Later', ['t7']]], view_errands: [['Errands', ['t3', 't7']]] };

function build(device) {
  const A = L.area(device); const P = A.ipad;
  A.home = 'lists';
  A.h('closeAll', { menu: null, sheet: null, insp: null });
  const back = A.h('back', { $back: true, menu: null });
  const openList = (id) => P ? A.x({ list: id, view: 'list', menu: null }) : A.x({ list: id, $push: 'list', menu: null });
  const openView = (v) => P ? A.x({ view: v, menu: null }) : A.x({ $push: v, menu: null });

  // Under the Today heading a row shows only its time: the heading already says the day (as in Reminders), and it keeps
  // long task titles on their English line count when the day word is longer (Vandaag).
  const row = (t, g) => `<div class="pl-trow {{ TK.${t.id} }}"><button class="pl-check {{ CK.${t.id} }}${t.flag ? ' flag' : ''}" onClick="{{ DONE.${t.id} }}" aria-label="Complete ${t.title}">${icon('check', 15, { sw: 2.8, color: '#fff' })}</button>
<button class="grow" style="text-align:left;min-width:0" onClick="{{ INSP.${t.id} }}" aria-label="Show details for ${t.title}"><span style="display:flex;align-items:center;gap:6px">${t.priority ? `<span class="pl-pri">${t.priority}</span>` : ''}<span class="pl-strike" style="font:500 15.5px/20px Inter;letter-spacing:-.2px">${t.title}</span>${t.flag ? icon('flag', 14, { color: 'var(--danger)', sw: 2 }) : ''}</span>
<span class="row-sub"><span class="dot dot-s" style="background:${L.folderColor(t.folder)}"></span>${t.handwritten ? icon('handwriting', 13) + 'Handwritten in ' : ''}${t.source}${t.repeat ? ' · ' + t.repeat : ''}</span></button>
<span class="pl-due${t.due === 'Today' && t.time ? ' hot' : ''}">${t.due === 'Today' ? (t.time || (g === 'Today' ? '' : 'Today')) : t.due}</span></div>`;
  const listBody = (key) => GROUPS[key].map(([g, ids]) => `${L.label(g === 'Overdue' ? 'Overdue · none' : g, { pad: '18px 6px 7px' })}${ids.length ? `<div class="list pl-tlist">${ids.map((id) => row(T.find((t) => t.id === id), g)).join('')}</div>` : ''}`).join('');
  const doneBody = `${L.label('Done this week', { pad: '18px 6px 7px' })}<div class="list">${C.tasksDone.map((t) => `<div class="pl-trow"><button class="pl-check done" aria-label="Mark ${t.title} not done" onClick="{{ ${A.x({ $toast: 'Marked not done' })} }}">${icon('check', 15, { sw: 2.8, color: '#fff' })}</button><span class="grow"><span style="font:500 15.5px Inter;color:var(--label3);text-decoration:line-through">${t.title}</span><span class="row-sub">${L.folderName(t.folder)} · done ${t.done}</span></span></div>`).join('')}</div>
<div class="list-foot">Done tasks stay in their notes, ticked. In todo.txt they can move to done.txt.</div>`;

  const quickAdd = `<div class="pl-qadd">${icon('plusCircle', 22, { color: 'var(--tint-text)' })}<input placeholder="New task, e.g. “Call Lena tomorrow at 5pm +thesis”" value="{{ S.qa }}" onInput="{{ H.typed }}" aria-label="New task">
${btn('Add', { s: true, kind: 'filled', onClick: A.h('qaAdd', { $call: 'qaAdd' }) })}</div>
<sc-if value="{{ qaParsed }}" hint-placeholder-val="{{ false }}"><div class="pl-chips anim-rise" style="margin:8px 4px 0;align-items:center"><span class="sec t-footnote">Read as</span><span class="pl-tok">${icon('calendar', 13)}{{ qaDate }}</span><span class="pl-tok">${icon('clock', 13)}{{ qaTime }}</span><sc-if value="{{ qaProj }}" hint-placeholder-val="{{ false }}"><span class="pl-tok">+thesis</span></sc-if><span class="sec t-footnote">· goes to todo.txt</span></div></sc-if>`;
  A.h('typed', { $call: 'noop' });
  const added = `<sc-for list="{{ addedTasks }}" as="t" hint-placeholder-count="0"><div class="list anim-rise" style="margin-top:12px"><div class="pl-trow"><span class="pl-check"></span><span class="grow"><span style="font:500 15.5px Inter">{{ t.title }}</span><span class="row-sub">todo.txt · {{ t.when }}</span></span><span class="pl-due">{{ t.due }}</span></div></div></sc-for>`;

  const filterBar = `<div class="pl-chips pl-scroll" style="flex-wrap:nowrap;overflow-x:auto;margin-top:14px;${P ? '' : 'margin-left:-16px;margin-right:-16px;padding:0 16px'}">${chip('All folders', { s: true, chev: true, onClick: A.h('mF', { menu: 'filter' }) })}${chip('Priority', { s: true, chev: true, onClick: 'H.mF' })}${chip('Notebooks', { s: true, icon: 'notebook', on: A.on('srcNb', true), onClick: A.h('tNb', { $toggle: 'srcNb' }) })}${chip('Markdown', { s: true, icon: 'note', on: A.on('srcMd', true), onClick: A.h('tMd', { $toggle: 'srcMd' }) })}${chip('todo.txt', { s: true, icon: 'todoTxt', on: A.on('srcTxt', true), onClick: A.h('tTxt', { $toggle: 'srcTxt' }) })}${chip('Show done', { s: true, on: A.on('showDone', true), onClick: A.h('tSD', { $toggle: 'showDone' }) })}</div>`;

  const listScreen = `${quickAdd}${added}${filterBar}
${Object.keys(GROUPS).map((k) => `<sc-if value="{{ ${A.is('list', k)} }}" hint-placeholder-val="{{ ${k === 'today'} }}"><div class="anim-fade">${listBody(k)}</div></sc-if>`).join('')}
<sc-if value="{{ ${A.is('list', 'done')} }}" hint-placeholder-val="{{ false }}">${doneBody}</sc-if>
<sc-if value="{{ allDone }}" hint-placeholder-val="{{ false }}">${S.emptyState({ art: S.emptyArt('check', 90), title: 'Nothing left to do', body: 'Every task for today is done. Tomorrow has 1.', style: 'padding-top:24px' })}</sc-if>`;

  const navList = `<div class="pl-lgrid">${LISTS.map(([id, n, ic, col, c]) => `<button class="pl-lcard {{ ${A.on('list', id)} }}" onClick="{{ ${openList(id)} }}"><span class="pl-lic" style="background:${col}">${icon(ic, 18, { color: '#fff', sw: 2 })}</span><b class="num">{{ CNT.${id} }}</b><span>${n}</span></button>`).join('')}</div>
${L.label('Saved views', { pad: '20px 6px 7px' })}${S.list([S.listRow({ icon: 'filter', iconBg: '#12A594', title: 'Errands', sub: '@home @shop', value: '2', chevron: true, onClick: openList('view_errands') })])}
${L.label('Text files', { pad: '20px 6px 7px' })}${S.list([S.listRow({ icon: 'todoTxt', iconBg: '#5B6B8C', title: 'todo.txt', sub: 'Library root', value: '7', chevron: true, onClick: openView('todo') }), S.listRow({ icon: 'calendar', iconBg: '#E8772E', title: 'calendar.txt', sub: '3 this week', chevron: true, onClick: openView('caltxt') }), S.listRow({ icon: 'bell', iconBg: '#E5484D', title: 'Reminders', value: '4', chevron: true, onClick: openView('reminders') })])}
${L.label('By folder', { pad: '20px 6px 7px' })}${S.list(C.folders.slice(0, 4).map((f) => S.listRow({ lead: L.folderDot(f.color, 22), title: f.name, value: String(T.filter((t) => t.folder === f.id).length), chevron: true, onClick: openList('all') })))}`;

  const todoLines = ['(A) Problem set 6, questions 1–4 +physics due:2026-12-09', 'Email Dr. Okafor about the lab slot +thesis due:2026-12-09', 'Feed the sourdough starter @home due:2026-12-09 rec:1d', 'Book the optical trap for Thu and Fri +thesis due:2026-12-11', '(B) Draft figures for chapter 4 +thesis due:2026-12-12', 'x 2026-12-08 Hand in problem set 5 +physics'];
  const hl = (l) => l.replace(/(\+\w+)/g, '<span style="color:var(--tint-text)">$1</span>').replace(/(@\w+)/g, '<span style="color:#12A594">$1</span>').replace(/(due:\S+|rec:\S+)/g, '<span style="color:var(--warn)">$1</span>').replace(/^(\([A-C]\))/, '<b style="color:var(--danger)">$1</b>').replace(/^(x .*)$/, '<span style="color:var(--label3)">$1</span>');
  const todoScreen = `${S.segmented([{ label: 'List', on: A.on('txtMode', 'list'), onClick: A.x({ txtMode: 'list' }) }, { label: 'Text', on: A.on('txtMode', 'text'), onClick: A.x({ txtMode: 'text' }) }], { style: 'width:260px' })}
<sc-if value="{{ ${A.is('txtMode', 'list')} }}" hint-placeholder-val="{{ true }}"><div class="list pl-tlist anim-fade" style="margin-top:16px">${['t1', 't2', 't3', 't5', 't6'].map((id) => row(T.find((t) => t.id === id))).join('')}</div></sc-if>
<sc-if value="{{ ${A.is('txtMode', 'text')} }}" hint-placeholder-val="{{ false }}"><div class="pl-card anim-fade" style="margin-top:16px;padding:14px 16px;font:500 14px/26px 'SF Mono',Menlo,monospace;white-space:pre-wrap">${todoLines.map(hl).join('\n')}</div></sc-if>
<div class="list" style="margin-top:16px">${S.listRow({ title: 'Move done tasks to done.txt', tint: true, onClick: A.h('archive', { $toast: '1 done task moved to done.txt' }) })}${S.listRow({ title: 'Show done', toggle: 'S.showDone', onToggle: 'H.tSD' })}</div>
<div class="list-foot">Format: (A) priority, +project, @context, due:YYYY-MM-DD, rec:1d. Any app that reads todo.txt can use this file.</div>`;
  const calScreen = `${S.segmented([{ label: 'Week', on: true }, { label: 'Month' }], { style: 'width:220px' })}
${[['Tue 9 Dec', C.agenda], ['Thu 11 Dec', [{ time: '10:00', end: '11:00', title: 'Dentist', place: '@clinic', folder: 'journal' }]], ['Fri 12 Dec', [{ time: '13:00', end: '17:00', title: 'Optical trap, full run', place: 'Lab 2.14', folder: 'thesis' }]]].map(([d, ev]) => `${L.label(d, { pad: '18px 6px 7px' })}<div class="list">${ev.map((e) => `<div class="row"><span class="num" style="width:52px;font:600 14px 'Inter Tight',Inter,system-ui,sans-serif">${e.time}</span><span class="pl-agbar" style="width:4px;align-self:stretch;border-radius:2px;background:${L.folderColor(e.folder)}"></span><span class="row-main"><span class="row-title" style="display:block">${e.title}</span><span class="row-sub">${e.end ? e.time + '–' + e.end + ' · ' : ''}${e.place}</span></span></div>`).join('')}</div>`).join('')}
<div class="list" style="margin-top:16px">${S.listRow({ title: 'Add an entry', sub: '“10:00-11:00 Dentist @clinic”', tint: true, href: A.href('Today') })}${S.listRow({ title: 'Generate a year of dates…', tint: true, onClick: A.h('genYear', { $toast: 'calendar.txt now lists every day of 2027' }) })}</div>`;
  const remScreen = `<sc-if value="{{ S.notifOff }}" hint-placeholder-val="{{ true }}"><div class="pl-ban warn" style="margin-bottom:14px">${icon('bellOff', 18)}<span class="grow"><b>Notifications are off for Inkstead.</b> Reminders will not ring.</span>${btn('Turn on', { s: true, kind: 'filled', onClick: A.h('notifOn', { notifOff: false, $toast: 'Notifications on' }) })}</div></sc-if>
<div class="list">${[['Problem set 6, questions 1–4', 'Today 13:30 · 30 min before'], ['Feed the sourdough starter', 'Every day 19:00'], ['Book the optical trap', 'Thu 9:00']].map(([t, w]) => S.listRow({ icon: 'bell', iconBg: '#E5484D', title: t, sub: w })).join('')}</div>
${L.label('Could not be read', { pad: '20px 6px 7px' })}<div class="list">${S.listRow({ icon: 'warning', iconBg: '#E3AE2A', title: '“ask lena re calib ⏰ thrsday”', sub: 'Morning pages · the date is unclear', chevron: true, href: A.href('Notebook') })}</div>
<div class="pl-card" style="margin-top:16px;padding:14px 16px;display:flex;align-items:center;gap:12px"><span class="pl-ic" style="background:var(--danger-soft);color:var(--danger)">${icon('bell', 22)}</span><span class="grow"><b style="font:600 15px Inter;display:block">Problem set 6, questions 1–4</b><span class="sec t-footnote">Reminder · 13:30</span></span>${btn('Later', { s: true, onClick: A.h('later', { $toast: 'Later, in 1 hour' }) })}${btn('Done', { s: true, kind: 'filled', onClick: 'DONE.t1' })}</div>`;

  // inspector
  const insp = `<div class="pl-sec" style="margin:8px 0 10px"><h2 class="pl-h2" style="font-size:22px">{{ inspTitle }}</h2></div>
<a class="pl-ban info" href="${A.href('Markdown')}" style="margin-bottom:12px">${icon('link', 17, { color: 'var(--tint-text)' })}<span class="grow">From <b>{{ inspSource }}</b></span><span class="tint w6" style="font-size:14px">Show the task</span></a>
${L.label('Due', { pad: '10px 6px 7px' })}<div class="pl-chips">${[['today', 'Today'], ['tomorrow', 'Tomorrow'], ['next', 'Next week'], ['other', 'Other…']].map(([k, n]) => chip(n, { on: A.on('due', k), onClick: A.x({ due: k }) })).join('')}</div>
<div class="list" style="margin-top:12px">
<div class="row"><span class="row-main"><span class="row-title" style="display:block">Time</span><span class="row-sub">Steps of 15 minutes</span></span><span class="num" style="font:600 17px 'Inter Tight',Inter,system-ui,sans-serif;margin-right:10px">{{ timeLabel }}</span><span class="stepper"><button aria-label="15 minutes earlier" onClick="{{ ${A.h('tMinus', { $inc: { mins: -15 } })} }}">${icon('minus', 16)}</button><i></i><button aria-label="15 minutes later" onClick="{{ ${A.h('tPlus', { $inc: { mins: 15 } })} }}">${icon('plus', 16)}</button></span></div>
${S.listRow({ title: 'Reminder', sub: 'Rings on this device', toggle: 'S.remind', onToggle: A.h('tRem', { $toggle: 'remind' }) })}
${S.listRow({ title: 'Repeat', value: '{{ repeatLabel }}', chevron: true, onClick: A.h('mRep', { menu: 'repeat' }) })}
${S.listRow({ title: 'Start date', value: 'None', chevron: true })}${S.listRow({ title: 'Scheduled', value: 'Tue 9 Dec', chevron: true })}</div>
${L.label('Priority', { pad: '18px 6px 7px' })}${S.segmented([['A', 'A'], ['B', 'B'], ['C', 'C'], ['none', 'None']].map(([k, n]) => ({ label: n, on: A.on('pri', k), onClick: A.x({ pri: k }) })))}
${L.label('Projects, contexts and tags', { pad: '18px 6px 7px' })}<div class="pl-chips"><span class="token">+physics</span><span class="token">@desk</span><span class="token">#exam</span><button class="chip chip-s">${icon('plus', 13, { sw: 2.4 })}Add</button></div>
<div class="list" style="margin-top:18px">${S.listRow({ title: 'Move to today', tint: true, onClick: A.h('mtt', { insp: null, sheet: null, $toast: 'Moved to today' }) })}${S.listRow({ title: 'Later (snooze 1 hour)', tint: true, onClick: A.h('snz', { insp: null, sheet: null, $toast: 'Later, in 1 hour' }) })}${S.listRow({ title: 'Flag', toggle: 'S.flagged', onToggle: A.h('tFlag', { $toggle: 'flagged' }) })}</div>`;
  const inspector = P
    ? `<sc-if value="{{ inspOn }}" hint-placeholder-val="{{ false }}"><div class="scrim anim-scrim" style="background:transparent" onClick="{{ H.closeAll }}"></div><aside class="pl-insp anim-pop" aria-label="Task details"><div style="display:flex;justify-content:space-between;align-items:center"><span class="t-over">Task</span>${btn('Done', { kind: 'plain', onClick: 'H.closeAll', style: 'font-weight:700' })}</div>${insp}</aside></sc-if>`
    : `<sc-if value="{{ inspOn }}" hint-placeholder-val="{{ false }}">${S.sheet({ device, title: 'Details', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Done', bold: true, onClick: 'H.closeAll' }, detent: 'large', onDismiss: 'H.closeAll', body: insp })}</sc-if>`;
  const repMenu = S.menu({ items: [{ head: 'Repeat' }].concat(['Never', 'Every day', 'Every weekday', 'Every week', 'Every 2 weeks', 'Every month', 'Every year'].map((r) => ({ label: r, check: A.is('rep', r), onClick: A.x({ rep: r, menu: null }) }))), style: P ? 'right:40px;top:330px;z-index:92' : 'left:50%;transform:translateX(-50%);top:330px;z-index:92' });
  const filterMenu = S.menu({ items: [{ head: 'Sort' }, { label: 'By date', check: A.is('sortBy', 'date'), onClick: A.x({ sortBy: 'date', menu: null }) }, { label: 'By priority', check: A.is('sortBy', 'pri'), onClick: A.x({ sortBy: 'pri', menu: null }) }, { sep: true }, { head: 'Filter' }, { label: 'Folder…', icon: 'folder', onClick: 'H.closeAll' }, { label: 'Tag or project…', icon: 'tag', onClick: 'H.closeAll' }, { label: 'Priority A only', check: 'S.onlyA', onClick: A.h('tA', { $toggle: 'onlyA', menu: null }) }, { sep: true }, { label: 'Save view…', icon: 'smartFolder', onClick: A.h('saveV', { menu: null, $toast: 'Saved view “Exam week” in the sidebar' }) }], style: P ? 'left:490px;top:220px;z-index:60' : 'left:16px;top:250px;z-index:60', origin: 'top left' });
  const overlay = `${inspector}<sc-if value="{{ ${A.is('menu', 'repeat')} }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0;z-index:91" onClick="{{ ${A.x({ menu: null })} }}"></div>${repMenu}</sc-if>
<sc-if value="{{ ${A.is('menu', 'filter')} }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0;z-index:58" onClick="{{ H.closeAll }}"></div>${filterMenu}</sc-if>`;

  // the list name swaps in when another smart list is picked (kit/motion.js data-roll=swap)
  const listTitle = '<span data-roll="swap">{{ listTitle }}</span>';
  let body;
  if (P) {
    const screensP = `<div style="display:grid;grid-template-columns:270px minmax(0,1fr);gap:28px;align-items:start">
<div style="position:sticky;top:0">${navList}</div>
<div>
${L.tview(A, 'list', true, null)}<div style="display:flex;align-items:baseline;justify-content:space-between;margin-bottom:14px"><h2 style="font:700 28px Inter;letter-spacing:-.5px">${listTitle}</h2><button class="btn btn-s btn-gray" onClick="{{ H.mF }}">${icon('filter', 15)}Filter and sort</button></div>${listScreen}</div></sc-if>
${L.tview(A, 'todo', false, null)}<h2 style="font:700 28px Inter;letter-spacing:-.5px;margin-bottom:14px">todo.txt</h2>${todoScreen}</div></sc-if>
${L.tview(A, 'caltxt', false, null)}<h2 style="font:700 28px Inter;letter-spacing:-.5px;margin-bottom:14px">calendar.txt</h2>${calScreen}</div></sc-if>
${L.tview(A, 'reminders', false, null)}<h2 style="font:700 28px Inter;letter-spacing:-.5px;margin-bottom:14px">Reminders</h2>${remScreen}</div></sc-if>
</div></div>`;
    body = L.ipadFrame(A, { active: 'tasks', grouped: true, mainStyle: 'background:var(--bg2)', body: `<div style="display:flex;align-items:flex-end;justify-content:space-between;margin-bottom:22px"><div><h1 class="t-large">Tasks</h1><div class="sec t-subhead" style="margin-top:2px">{{ openN }} open, from 6 notes and files</div></div></div>${screensP}`, overlay });
  } else {
    body = L.phoneFrame(A, { tab: 'tasks', body: L.screens(A, [
      { id: 'lists', title: 'Tasks', over: '{{ openN }} open, from 6 notes and files', first: true, grouped: true, body: navList, trailing: [{ icon: 'search', label: 'Search', href: A.href('Search') }] },
      { id: 'list', title: listTitle, back: 'lists', grouped: true, body: listScreen, trailing: [{ icon: 'filter', label: 'Filter and sort', onClick: 'H.mF' }] },
      { id: 'todo', title: 'todo.txt', back: 'lists', grouped: true, body: todoScreen },
      { id: 'caltxt', title: 'calendar.txt', back: 'lists', grouped: true, body: calScreen },
      { id: 'reminders', title: 'Reminders', back: 'lists', grouped: true, body: remScreen },
    ], { grouped: true }), overlay });
  }
  const css = `
.pl-trow{position:relative;display:flex;align-items:center;gap:13px;min-height:62px;padding:8px 16px;max-height:90px}
.pl-tlist>.pl-trow+.pl-trow::before,.list>.pl-trow+.pl-trow::before{content:'';position:absolute;top:0;right:0;left:56px;height:.5px;background:var(--sep)}
.pl-trow .pl-check{color:transparent}
.pl-trow.pl-done .pl-check{background:var(--tint);border-color:var(--tint);color:#fff;animation:lm-pop-in 260ms cubic-bezier(.3,1.4,.5,1) both}
.pl-due{font:600 13px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label2);white-space:nowrap}.pl-due.hot{color:var(--danger)}
.pl-pri{font:700 10.5px 'Inter Tight',Inter,system-ui,sans-serif;color:#fff;background:var(--danger);border-radius:4px;padding:1px 4px}
.pl-lgrid{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.pl-lcard{display:grid;grid-template-columns:auto 1fr;align-items:center;gap:6px 10px;padding:12px 14px;border-radius:18px;background:var(--card);text-align:left;transition:box-shadow 160ms}
.pl-lcard b{font:700 24px 'Inter Tight',Inter,system-ui,sans-serif;text-align:right}.pl-lcard>span:last-child{grid-column:1/3;font:600 14px Inter;color:var(--label2)}
.pl-lcard.on{box-shadow:inset 0 0 0 2px var(--tint)}
.pl-lic{width:32px;height:32px;border-radius:50%;display:flex;align-items:center;justify-content:center}
.pl-qadd{display:flex;align-items:center;gap:10px;height:56px;padding:0 8px 0 14px;border-radius:18px;background:var(--card);box-shadow:0 0 0 1px var(--sep)}
.pl-qadd input{flex:1;min-width:0;border:0;background:none;outline:none;font:500 16px Inter;color:var(--label)}
.pl-insp{position:absolute;right:16px;top:34px;bottom:16px;width:380px;z-index:80;border-radius:30px;background:var(--bg2);box-shadow:var(--sh-pop);padding:16px 18px;overflow:auto;scrollbar-width:none}
`;
  const ids = T.map((t) => t.id);
  const state = { view: 'list', list: 'today', done: {}, gone: {}, insp: null, due: 'today', mins: 840, remind: true, rep: 'Never', pri: 'A', flagged: true, qa: '', added: [], txtMode: 'list', srcNb: true, srcMd: true, srcTxt: true, showDone: false, sortBy: 'date', onlyA: false, notifOff: true, menu: null, sheet: null };
  if (!P) state.view = 'lists';
  return L.build('Tasks', A, { title: 'Tasks', state, body, css,
    logic: `
  noop() {}
  qaAdd() { const q = (this.state.qa || '').trim() || 'Call Lena tomorrow at 5pm +thesis'; const p = this.parse(q); this.setState({ added: (this.state.added || []).concat([{ title: p.title, when: p.date + ' ' + p.time, due: p.short }]), qa: '', toast: 'Added to todo.txt' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  parse(q) { const l = q.toLowerCase(); let date = 'Today', short = 'Today'; if (/tomorrow|morgen|غدا/.test(l)) { date = 'Wed 10 Dec'; short = 'Tomorrow'; } else if (/friday|vrijdag|fri/.test(l)) { date = 'Fri 12 Dec'; short = 'Fri'; } else if (/next week|volgende week/.test(l)) { date = 'Mon 15 Dec'; short = 'Mon 15'; }
    const m = /(\\d{1,2})(?::(\\d\\d))?\\s*(am|pm|uur)?/.exec(l); let time = 'No time'; if (m) { let h = +m[1]; if (m[3] === 'pm' && h < 12) h += 12; time = h + ':' + (m[2] || '00'); short += ' ' + time; }
    const title = q.replace(/\\s*(tomorrow|morgen|today|next week|on friday|friday)\\b.*$/i, '').replace(/\\s*\\+\\w+/g, '') || q; return { date, time, short, title, proj: /\\+thesis/.test(l) }; }
  complete(id) { const d = Object.assign({}, this.state.done); if (d[id]) { delete d[id]; this.setState({ done: d }); return; } d[id] = true; this.setState({ done: d, insp: null });
    setTimeout(() => { if (!this.state.done[id]) return; const g = Object.assign({}, this.state.gone); g[id] = true; this.setState({ gone: g, toast: 'Done' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }, 900); }
  more(s, base) {
    base.H.typed = (e) => this.setState({ qa: e.target.value });
    if (!this._DONE) { this._DONE = {}; this._INSP = {}; ${JSON.stringify(ids)}.forEach((id) => { this._DONE[id] = () => this.complete(id); this._INSP[id] = () => this.setState({ insp: id, due: 'today', mins: 840 }); }); }
    const TK = {}, CK = {}; let open = 0; ${JSON.stringify(ids)}.forEach((id) => { TK[id] = s.gone[id] ? 'pl-done pl-gone' : s.done[id] ? 'pl-done' : ''; CK[id] = s.done[id] ? 'done' : ''; if (!s.gone[id]) open++; });
    const TT = ${JSON.stringify(Object.fromEntries(T.map((t) => [t.id, [t.title, t.source]])))};
    const todayLeft = ['t1', 't2', 't3'].filter((id) => !s.gone[id]).length;
    const p = s.qa ? this.parse(s.qa) : null;
    const hh = Math.floor(s.mins / 60), mm = s.mins % 60;
    const names = { today: 'Today', upcoming: 'Upcoming', flagged: 'Flagged', all: 'All', done: 'Done', view_errands: 'Errands' };
    return { DONE: this._DONE, INSP: this._INSP, TK, CK, openN: open, CNT: { today: todayLeft, upcoming: 4, flagged: s.gone.t1 ? 0 : 1, all: open, done: 2 + Object.keys(s.gone).length },
      allDone: s.list === 'today' && todayLeft === 0, listTitle: names[s.list],
      inspOn: !!s.insp, inspTitle: s.insp ? TT[s.insp][0] : '', inspSource: s.insp ? TT[s.insp][1] : '',
      timeLabel: hh + ':' + (mm < 10 ? '0' : '') + mm, repeatLabel: s.rep,
      qaParsed: !!p && s.qa.length > 3, qaDate: p ? p.date : '', qaTime: p ? p.time : '', qaProj: !!(p && p.proj), addedTasks: s.added };
  }` });
}

const coverage = L.cov([
  ['Tasks from Markdown notes, todo.txt and notebook checkboxes (read only)', 'tasks', 'Source chips Notebooks / Markdown / todo.txt; handwritten task "Handwritten in…"'],
  ['Smart lists Today, Upcoming, Flagged, All, Done with counts', 'tasks (filter)', 'List cards at the top of Tasks'],
  ['Groups Overdue / Today / Tomorrow / This week / Later', 'tasks', 'Upcoming and All lists'],
  ['Complete a task (recurring creates next), completion animation, not done', 'tasks (set done)', 'Tick the circle; Done list > tap to mark not done'],
  ['Quick add with natural dates in English, Dutch, Arabic; goes to todo.txt', 'tasks (natural dates)', 'New task field shows "Read as" tokens live'],
  ['Due, time (15 min steps), reminder, repeat rule, start and scheduled dates', 'tasks (fields)', 'Tap a task > details (inspector / sheet)'],
  ['Priority A/B/C (1 to 5 in core), projects, contexts, tags', 'tasks', 'Details > Priority, Projects contexts and tags'],
  ['Show the task in its source note, Move to today, Later (snooze)', 'tasks', 'Details > banner and actions'],
  ['Filters: folder, tag/project, priority, show done; sort by date or priority', 'tasks', 'Filter and sort menu, chips'],
  ['Saved task views (in sidebar)', 'tasks', 'Saved views > Errands; Filter menu > Save view…'],
  ['todo.txt List / Text views, syntax highlight, move done to done.txt', 'tasks (todo.txt)', 'Text files > todo.txt'],
  ['calendar.txt week view, add entry, generate a year', 'tasks (calendar.txt)', 'Text files > calendar.txt'],
  ['Reminders list with items that could not be read, reminder card Done / Later', 'tasks (reminders)', 'Text files > Reminders'],
  ['Notifications off state', 'tasks', 'Reminders > banner "Notifications are off for Inkstead"'],
  ['Nothing left to do empty state', 'tasks', 'Complete all three Today tasks'],
], 'Tasks');
module.exports = { build, coverage };
if (require.main === module) { build('ipad'); build('iphone'); }
