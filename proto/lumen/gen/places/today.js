// Today (iPad + iPhone): date switcher (week strip + Go to a date), Today's note with Write / Type / Photo
// quick capture, agenda (planner: calendar.txt + dated tasks) with a now line, tasks for today that
// complete with an animation, cards due, continue where you left off, latest recording, opened today,
// handoff banner, and other days (yesterday, tomorrow, an empty day).
'use strict';
const L = require('./lib');
const GL = require('./glows');
const { S, Th, K, C, icon, btn, chip, sec, card } = L;

const DAYS = [[8, 'Mon'], [9, 'Tue'], [10, 'Wed'], [11, 'Thu'], [12, 'Fri'], [13, 'Sat'], [14, 'Sun']];
const DNAME = { 8: 'Monday 8 December', 9: 'Tuesday 9 December', 10: 'Wednesday 10 December', 11: 'Thursday 11 December', 12: 'Friday 12 December', 13: 'Saturday 13 December', 14: 'Sunday 14 December' };

function build(device) {
  const A = L.area(device); const P = A.ipad;
  A.home = 'today';
  const closeAll = A.h('closeAll', { menu: null, sheet: null, capture: false });

  // ---- pieces ----
  const weekStrip = `<div class="pl-week" role="tablist" aria-label="Week">${DAYS.map(([n, w]) => `<button role="tab" class="pl-day {{ ${A.on('day', n)} }}${n === 9 ? ' today' : ''}" onClick="{{ ${A.x({ day: n })} }}" aria-label="${DNAME[n]}"><span data-ctx="wd1">${w}</span><b class="num">${n}</b>${[9, 10, 11, 12].includes(n) ? '<i></i>' : ''}</button>`).join('')}</div>`;
  const dateNav = `<div style="display:flex;align-items:center;gap:6px">${weekStrip}<button class="gbtn" style="background:var(--fill)" onClick="{{ ${A.h('cal', { sheet: 'cal' })} }}" aria-label="Go to a date">${icon('calendar', 20)}</button></div>`;

  const dailyNote = `<div class="pl-card card-shadow" style="padding:16px 18px 14px">
<div style="display:flex;align-items:center;gap:8px"><span class="dot" style="background:#7E9C7A"></span><b style="font:600 15px Inter">Today's note</b><span class="sec" style="font:500 14px Inter">Journal · Morning pages</span><span class="grow"></span><span class="sec num" style="font:500 13px Inter">7:12</span></div>
<a href="${A.href('Notebook')}" class="page paper-lined" style="display:block;position:relative;margin-top:10px;--gap:30px;--top:0;height:${P ? 120 : 92}px;border-radius:4px;overflow:hidden" aria-label="Open Morning pages">
${['Slept late, but the lab results finally came in.', 'Q3 still bugs me: sign of W in the cycle.', 'Walk first, then the lecture.', 'Call Mum on Sunday'].slice(0, P ? 4 : 3).map((t, i) => `<div class="hand ic-${i === 3 ? 'r' : 'a'}" style="position:absolute;left:6px;top:${i * 30 + 2}px;font-size:${P ? 23 : 21}px;line-height:28px;transform:rotate(${[-0.4, 0.3, -0.2, 0.5][i]}deg);white-space:nowrap">${t}</div>`).join('')}</a>
<sc-for list="{{ captured }}" as="c" hint-placeholder-count="0"><div class="anim-rise" style="display:flex;gap:8px;align-items:baseline;margin-top:8px;font:500 15px/21px Inter"><span class="sec num" style="font-size:12.5px">{{ c.time }}</span><span>{{ c.line }}</span></div></sc-for>
<sc-if value="{{ S.capture }}" hint-placeholder-val="{{ false }}"><div class="anim-rise" style="display:flex;gap:8px;margin-top:12px"><input class="input" style="height:42px" placeholder="Type a line for today" onInput="{{ H.typed }}" aria-label="Type a line for today's note">${btn('Add', { kind: 'filled', onClick: 'H.addLine' })}</div></sc-if>
<div style="display:flex;gap:8px;margin-top:12px"><a class="btn btn-dark" href="${A.href('Notebook')}">${icon('pencil', 17, { sw: 2 })}Write</a>${btn('Type', { icon: 'textFormat', onClick: A.h('cap', { $toggle: 'capture' }) })}<a class="btn btn-gray" href="${A.href('Scan')}">${icon('camera', 17, { sw: 2 })}Photo</a>${P ? `<span class="grow"></span><a class="btn btn-plain" href="${A.href('Markdown')}" style="font-size:14px">Open</a>` : ''}</div></div>`;
  A.h('typed', { $call: 'noop' }); A.h('addLine', { $call: 'addLine' });

  const cardsDue = `<a class="pl-card card-shadow" href="${A.href('Study')}" style="display:flex;align-items:center;gap:14px;padding:16px 18px"><span class="pl-ic" style="width:48px;height:48px">${icon('deck', 24)}</span><span class="grow"><b data-ctx="n11" style="display:block;font:700 18px Inter;letter-spacing:-.3px"><span class="num">23</span> cards due</b><span class="sec" style="font:500 13.5px Inter">About 9 min · 3 decks · streak 12 days</span></span><span class="btn btn-filled">Start</span></a>`;

  const taskRow = (t) => `<div class="pl-trow {{ TK.${t.id} }}"><button class="pl-check {{ CK.${t.id} }}${t.flag ? ' flag' : ''}" onClick="{{ DONE.${t.id} }}" aria-label="Complete ${t.title}">${icon('check', 15, { sw: 2.8, color: '#fff' })}</button>
<a class="grow" href="${A.href('Tasks')}" style="min-width:0"><span class="pl-strike" style="display:inline;font:500 15.5px/20px Inter;letter-spacing:-.2px">${t.title}</span><span class="row-sub"><span class="dot dot-s" style="background:${L.folderColor(t.folder)}"></span>${L.folderName(t.folder)} · ${t.source}${t.time ? ` · <span style="color:${t.flag ? 'var(--danger)' : 'inherit'}" class="num">${t.time}</span>` : ''}${t.repeat ? ' · ' + icon('repeat', 12) : ''}</span></a></div>`;
  const todayTasks = C.tasks.filter((t) => t.group === 'Today');
  const tasksBlock = `${sec('Tasks for today', `<span class="sec num" data-roll style="font:600 15px Inter">{{ openCount }}</span>`, { style: 'margin-top:26px' })}
<div class="list pl-tlist">${todayTasks.map(taskRow).join('')}
<sc-if value="{{ allDone }}" hint-placeholder-val="{{ false }}"><div class="anim-rise" style="padding:22px;text-align:center"><div style="display:flex;justify-content:center">${S.emptyArt('check', 64)}</div><b style="font:600 15px Inter">Nothing due today.</b><div class="sec t-footnote">4 more this week in Tasks.</div></div></sc-if></div>`;

  const agendaItems = C.agenda.concat([{ time: '19:00', end: '', title: 'Feed the sourdough starter', place: 'Task · every day', folder: 'recipes', task: true }]);
  const agenda = (items, now) => `<div class="pl-card" style="padding:6px 0">${items.map((a, i) => `<div class="pl-ag${a.past ? ' past' : ''}"><span class="num pl-agt">${a.time}${a.end ? `<small>${a.end}</small>` : ''}</span><span class="pl-agbar" style="background:${L.folderColor(a.folder)}"></span><span class="grow" style="min-width:0"><b class="ellip" style="display:block">${a.title}</b><span class="sec">${a.place}</span></span>${a.task ? icon('checkCircle', 18, { color: 'var(--label3)' }) : ''}</div>${now && i === 0 ? `<div class="pl-now"><span class="num">9:41</span><i></i></div>` : ''}`).join('')}
<button class="pl-ag pl-agadd" onClick="{{ ${A.h('addEv', { sheet: 'event' })} }}">${icon('plus', 18, { sw: 2.2 })}<span>Add to calendar.txt</span></button></div>`;
  const agendaBlock = `${sec('Agenda', `<button class="btn btn-plain btn-s" aria-label="Agenda options" onClick="{{ ${A.h('menuAg', { menu: 'agenda' })} }}">${icon('more', 18, { sw: 2.4 })}</button>`, { style: `margin-top:${P ? 0 : 26}px` })}${agenda(agendaItems.map((a, i) => Object.assign({}, a, { past: i === 0 })), true)}
<sc-if value="{{ S.sysCal }}" hint-placeholder-val="{{ false }}"><div class="pl-card anim-rise" style="padding:6px 0;margin-top:10px"><div class="pl-ag"><span class="num pl-agt">18:30</span><span class="pl-agbar" style="background:#8B8D98"></span><span class="grow"><b style="display:block">Dinner with Lena</b><span class="sec">From Calendar · read only</span></span></div></div></sc-if>`;

  const cont = `${sec('Continue', '', { style: 'margin-top:26px' })}<div class="list">
<a class="row" href="${A.href('ePub')}" style="min-height:76px"><span class="tile" style="width:40px;height:54px;border-radius:4px;display:block;flex-shrink:0">${Th.epubCover(40, 54)}</span><span class="row-main"><span class="row-title" style="display:block">The Overstory</span><span class="row-sub">Part two, Trunk · 41%</span><span class="progress" style="--v:41%;margin-top:6px;width:150px;display:block"><i></i></span></span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></a>
<a class="row" href="${A.href('Voice')}" style="min-height:68px"><span style="width:40px;height:40px;border-radius:50%;background:var(--label);color:var(--bg);display:flex;align-items:center;justify-content:center;flex-shrink:0">${icon('playFill', 16, { color: 'currentColor' })}</span><span class="row-main"><span class="row-title" style="display:block">Lab meeting 3 Dec</span><span class="row-sub">Recording · 42:18 · Transcript</span></span>${L.waveBars(18, 56, 22, { played: 0.4 })}</a>
<a class="row" href="${A.href('PDF')}" style="min-height:68px"><span class="row-icon" style="background:#E8772E">${icon('pdf', 18, { color: '#fff' })}</span><span class="row-main"><span class="row-title" style="display:block">Ch. 3 — Kinetic theory</span><span class="row-sub">Page 12 of 38 · on Sam's iPhone 8:20</span></span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></a></div>`;

  const rec = `${sec('Latest recording', '', { style: 'margin-top:26px' })}<a class="pl-card" href="${A.href('Voice')}" style="display:block;padding:14px 16px"><div style="display:flex;align-items:center;gap:10px"><span class="badge-red badge">REC</span><b style="font:600 15px Inter" class="grow">Lecture 14 audio</b><span class="sec num" style="font:500 13px Inter">9:00 · 1:12:40</span></div><div style="margin-top:12px">${L.waveBars(46, P ? 290 : 336, 30, { played: 0.62, on: 'var(--record)' })}</div><div class="sec" style="font:500 12.5px Inter;margin-top:8px">Ink on 3 pages is linked to this audio. Tap ink to hear that moment.</div></a>`;

  const openedIds = ['lec14', 'ch3', 'morning', 'orgchem', 'todo'];
  const opened = `${sec('Opened or edited today', '', { style: 'margin-top:26px' })}<div class="pl-scroll" style="display:flex;gap:14px;overflow-x:auto;${P ? '' : 'margin:0 -16px;padding:0 16px'}">${openedIds.map((id) => { const d = C.doc(id); const art = id === 'lec14' ? Th.coverFor(88, 110, 'physics', 'Lecture 14', 'Thermo') : L.docArt(d, 88, 110); return `<a class="tile-cell" href="${A.href(d.area)}" style="width:88px;flex-shrink:0" aria-label="${d.short || d.title}">${Th.tile(88, 110, art)}<div class="tile-label"><div class="tile-title" style="font-size:12.5px">${d.short || d.title}</div><div class="tile-meta">${['9:41', '9:20', '7:12', '8:05', '8:30'][openedIds.indexOf(id)]}</div></div></a>`; }).join('')}</div>`;

  // The one hero card of Today. Its light is the reading lamp from the glow family (owner round 3): a cone
  // falls on the card and an ember on the hairline at its foot marks how far you read.
  const handoff = `<sc-if value="{{ S.handoff }}" hint-placeholder-val="{{ true }}"><div class="pl-card card-shadow gl-host anim-rise" style="padding:${P ? '20px 22px 22px 26px' : '18px 18px 20px 20px'};margin-bottom:${P ? 18 : 14}px;display:flex;align-items:center;gap:${P ? 24 : 12}px">${GL.M.lamp(32)}
<div class="grow" style="min-width:0"><div class="t-over sec" style="display:flex;align-items:center;gap:6px">${icon('iphone', 14, { sw: 2 })}${P ? 'Continue · from Sam\'s iPhone, 2 min ago' : 'From Sam\'s iPhone · 2 min ago'}</div>
<div style="font:700 ${P ? 23 : 19}px/${P ? 29 : 24}px Inter;letter-spacing:-.5px;margin-top:8px">Ch. 3 — Kinetic theory, page 12</div>
<div class="sec" style="font:500 13.5px/18px Inter;margin-top:4px">Physics 201 · PDF · 3 highlights since yesterday</div>
<div style="display:flex;align-items:center;gap:12px;margin-top:${P ? 16 : 14}px"><a class="btn btn-filled${P ? ' btn-l' : ''}" href="${A.href('PDF')}">${icon('readMode', 18, { sw: 2 })}Continue reading</a>${P ? '<span class="sec num" style="font:600 12.5px Inter">32% read</span>' : ''}</div></div>
${P ? `<div style="width:112px;flex-shrink:0;text-align:center"><div class="num" style="font:700 34px/38px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1px">12<span class="sec" style="font:600 15px Inter"> / 38</span></div><div class="sec" style="font:500 12px Inter;margin-top:6px">About 40 min left</div></div>` : ''}
<button class="gbtn" style="width:36px;height:36px;align-self:flex-start;margin:-6px -8px 0 0" onClick="{{ ${A.h('hoX', { handoff: false })} }}" aria-label="Dismiss">${icon('close', 16, { sw: 2.2 })}</button></div></sc-if>`;

  // other days
  const otherDay = (n) => {
    if (n === 8) return `${card(`<div style="display:flex;align-items:center;gap:8px"><span class="dot" style="background:#7E9C7A"></span><b style="font:600 15px Inter">Note for Monday</b><span class="grow"></span><a class="btn btn-s btn-gray" href="${A.href('Markdown')}">Open</a></div><div class="t-read" style="font-size:17px;line-height:26px;margin-top:8px">Problem set 5 handed in. Lab slot moved to Tuesday 13:00.</div>`, { shadow: true })}
${sec('Done that day', '', { style: 'margin-top:26px' })}<div class="list">${C.tasksDone.slice(0, 1).map((t) => `<div class="row"><span class="pl-check done">${icon('check', 15, { sw: 2.8, color: '#fff' })}</span><span class="row-main"><span class="row-title" style="display:block;color:var(--label3);text-decoration:line-through">${t.title}</span><span class="row-sub">${L.folderName(t.folder)}</span></span></div>`).join('')}</div>
${sec('Agenda', '', { style: 'margin-top:26px' })}${agenda([{ time: '9:00', end: '10:30', title: 'Lecture 13 · Thermodynamics', place: 'Room B12', folder: 'physics' }])}`;
    if (n === 10) return `${card(`<div style="display:flex;align-items:center;gap:12px"><span class="pl-ic">${icon('note', 22)}</span><span class="grow"><b style="display:block;font:600 15px Inter">No note for Wednesday yet</b><span class="sec t-footnote">Made from your Daily template in Journal</span></span>${btn('Create', { s: true, kind: 'filled', href: A.href('Markdown') })}</div>`, { shadow: true })}
${sec('Tasks', '<span class="sec num" style="font:600 15px Inter">1</span>', { style: 'margin-top:26px' })}<div class="list"><div class="row"><span class="pl-check"></span><span class="row-main"><span class="row-title" style="display:block">Read Ch. 3.4 before Thursday</span><span class="row-sub">Handwritten in Lecture 14 · read as “Read Ch. 3.4 before Thursday”</span></span></div></div>
${sec('Agenda', '', { style: 'margin-top:26px' })}${agenda([{ time: '9:00', end: '10:30', title: 'Lecture 15 · Entropy', place: 'Room B12', folder: 'physics' }, { time: '14:00', end: '16:00', title: 'Thesis writing block', place: 'Library, 3rd floor', folder: 'thesis' }])}`;
    return S.emptyState({ art: S.emptyArt('notebook', 96), title: 'Nothing planned.', body: 'No tasks or calendar entries for this day.', actions: [{ label: 'Add to calendar.txt', icon: 'plus', onClick: 'H.addEv' }, { label: 'Create a note', href: A.href('Markdown') }] });
  };

  const todayBody = P
    ? `${handoff}<div style="display:grid;grid-template-columns:minmax(0,1fr) 330px;gap:24px;align-items:start"><div>${dailyNote}<div style="height:14px"></div>${cardsDue}${tasksBlock}${cont}</div><div>${agendaBlock}${rec}</div></div>${opened}`
    : `${handoff}${dailyNote}<div style="height:12px"></div>${cardsDue}${tasksBlock}${agendaBlock}${cont}${rec}${opened}`;
  const dayBlocks = `<sc-if value="{{ ${A.is('day', 9)} }}" hint-placeholder-val="{{ true }}"><div class="anim-fade">${todayBody}</div></sc-if>${[8, 10].concat([11, 12, 13, 14]).map((n) => `<sc-if value="{{ ${A.is('day', n)} }}" hint-placeholder-val="{{ false }}"><div class="anim-fade">${otherDay(n >= 11 ? 0 : n)}</div></sc-if>`).join('')}`;

  // sheets & menus
  const calSheet = S.sheet({ device, title: 'Go to a date', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Today', bold: true, onClick: A.x({ day: 9, sheet: null }) }, onDismiss: 'H.closeAll', width: 440, detent: 'medium',
    body: `<div style="display:flex;align-items:center;justify-content:space-between;padding:6px 6px 10px"><b style="font:700 17px Inter">December 2026</b><span style="display:flex;gap:4px"><button class="gbtn" aria-label="Previous month">${icon('chevLeft', 18, { sw: 2.2 })}</button><button class="gbtn" aria-label="Next month">${icon('chevRight', 18, { sw: 2.2 })}</button></span></div>
<div class="pl-cal">${['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d) => `<span>${d}</span>`).join('')}${Array.from({ length: 31 }, (_, i) => i + 1).map((n) => { const dot = [1, 2, 3, 5, 8, 9, 10, 11, 12].includes(n); return `<button class="${n === 9 ? 'today ' : ''}{{ ${A.on('day', n)} }}" onClick="{{ ${A.x({ day: n > 14 || n < 8 ? 13 : n, sheet: null })} }}" aria-label="${n} December" style="position:relative">${n}${dot ? '<i style="position:absolute;bottom:3px;width:4px;height:4px;border-radius:50%;background:var(--label4)"></i>' : ''}</button>`; }).join('')}</div>
<div class="list-foot">Days with a dot have a daily note. Dates also open from links like [[2026-12-09]].</div>` });
  const evSheet = S.sheet({ device, title: 'Add to calendar.txt', leading: { label: 'Cancel', onClick: 'H.closeAll' }, trailing: { label: 'Add', bold: true, onClick: A.h('evAdd', { sheet: null, $toast: 'Added Dentist, Thu 11 Dec 10:00' }) }, onDismiss: 'H.closeAll', width: 520, detent: 'medium',
    body: `<input class="input" value="Thu 10:00-11:00 Dentist @clinic" aria-label="Entry" style="margin-top:6px">
<div class="pl-card" style="padding:12px 14px;margin-top:12px;display:flex;flex-wrap:wrap;gap:8px;align-items:center"><span class="sec t-footnote" style="width:100%">Read as</span><span class="pl-tok">${icon('calendar', 13)}Thu 11 Dec</span><span class="pl-tok">${icon('clock', 13)}10:00 – 11:00</span><span class="pl-tok">Dentist</span><span class="pl-tok">@clinic</span></div>
<div class="list-foot">Natural dates work in English, Dutch and Arabic: “tomorrow at 5pm”, “morgen om 9 uur”. The line is saved in calendar.txt in your library.</div>` });
  // Planner week page with the calendar layer (spec Q-PAG-13: read-only events, plus "Put on page").
  const EVS = [['lec', 1, '10:00', 'Lecture 14 · Physics 201', 'Calendar · School', '#2F6FDB'], ['lab', 1, '14:00', 'Lab meeting', 'Calendar · Work', '#12A594'], ['den', 3, '10:00', 'Dentist', 'calendar.txt', '#E8772E'], ['ps6', 4, 'Due', 'Problem set 6', 'Task · Physics 201', '#E5484D']];
  const PDAYS = ['Mon 8', 'Tue 9', 'Wed 10', 'Thu 11', 'Fri 12', 'Sat 13', 'Sun 14'];
  const evChip = ([id, , t, n, src, c]) => `<sc-if value="{{ EVL.${id} }}" hint-placeholder-val="{{ true }}"><button class="pl-ev" style="--c:${c}" onClick="{{ ${A.x({ evPick: id })} }}" aria-label="${n}, ${t}, from ${src}. Tap for options">${icon('calendar', 12)}<b>${t}</b> ${n}</button></sc-if><sc-if value="{{ EVP.${id} }}" hint-placeholder-val="{{ false }}"><span class="pl-evbox hand ic-a">${t} ${n}</span></sc-if>`;
  const weekPage = `<div class="page paper-dotted pl-plan" style="--gap:18px;--top:12px"><div class="pl-plan-h"><span>Week 50</span><b>8 – 14 December 2026</b></div><div class="pl-plan-g">${PDAYS.map((d, i) => `<div class="pl-plan-d${i === 1 ? ' today' : ''}"><span class="pl-plan-dn">${d}</span>${EVS.filter((e) => e[1] === i).map(evChip).join('')}${i === 1 ? '<span class="hand ic-a pl-plan-ink">Ask Lena re: mount</span>' : ''}${i === 4 ? '<span class="hand ic-a pl-plan-ink">gym 18:00</span>' : ''}</div>`).join('')}<div class="pl-plan-d pl-plan-notes"><span class="pl-plan-dn">Notes</span></div></div></div>`;
  const planSheet = S.sheet({ device, title: 'Planner 2026 · Week 50', leading: { label: 'Close', onClick: 'H.closeAll' }, onDismiss: 'H.closeAll', width: 900, detent: 'large', height: P ? 720 : undefined,
    body: `${weekPage}<div class="list-foot">Light chips are your calendar, shown on top of the page and refreshed when it opens. They are not stored or printed. Tap one and choose Put on page to keep it as a text box in the notebook.</div>` });
  const evInfo = { lec: 'Tue 9 Dec, 10:00 – 11:30 · Calendar “School”', lab: 'Tue 9 Dec, 14:00 – 15:00 · Calendar “Work”', den: 'Thu 11 Dec, 10:00 – 11:00 · calendar.txt in your library', ps6: 'Due Fri 12 Dec · a task in Physics 201' };
  const evAlert = (id) => S.alert({ title: EVS.find((e) => e[0] === id)[3], message: evInfo[id] + '. Shown from the source, not stored in the planner.', actions: [{ label: 'Close', onClick: A.x({ evPick: null }) }, { label: id === 'den' ? 'Open calendar.txt' : id === 'ps6' ? 'Open task' : 'Open in Calendar', onClick: A.x({ evPick: null, $toast: id === 'den' ? 'Opens calendar.txt' : id === 'ps6' ? 'Opens the task' : 'Opens the Calendar app' }) }, { label: 'Put on page', kind: 'filled', onClick: A.h('evPut_' + id, { $call: 'evPut_' + id }) }] });
  const agMenu = S.menu({ items: [{ label: 'This week in the planner', icon: 'planner', onClick: A.x({ sheet: 'planWeek', menu: null, evPick: null }) }, { label: 'Show events from Calendar', check: 'S.sysCal', onClick: A.h('sysCal', { $toggle: 'sysCal', menu: null }) }, { label: 'Open calendar.txt', icon: 'todoTxt', href: A.href('Tasks') }, { label: 'Week view', icon: 'calendar', href: A.href('Tasks') }, { sep: true }, { label: 'New planner notebook…', icon: 'planner', href: A.href('Library') }], style: P ? 'right:24px;top:150px;z-index:60' : 'right:16px;top:380px;z-index:60' });

  const overlay = `<sc-if value="{{ anyMenu }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0;z-index:58" onClick="{{ H.closeAll }}"></div>${agMenu}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'cal')} }}" hint-placeholder-val="{{ false }}">${calSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'event')} }}" hint-placeholder-val="{{ false }}">${evSheet}</sc-if>
<sc-if value="{{ ${A.is('sheet', 'planWeek')} }}" hint-placeholder-val="{{ false }}">${planSheet}</sc-if>${EVS.map((e) => `<sc-if value="{{ ${A.is('evPick', e[0])} }}" hint-placeholder-val="{{ false }}">${evAlert(e[0])}</sc-if>`).join('')}`;

  const headRight = `<div style="display:flex;gap:10px">${dateNav}</div>`;
  let body;
  if (P) {
    body = L.ipadFrame(A, { active: 'today', grouped: true, mainStyle: 'background:var(--bg2)',
      body: `<div style="display:flex;align-items:flex-end;justify-content:space-between;margin-bottom:22px"><div><div class="nav-over">{{ dayOver }}</div><h1 class="t-large" style="margin-top:4px">{{ dayTitle }}</h1></div>${headRight}</div>${dayBlocks}`,
      toolbar: '', overlay });
    body = `<div style="position:absolute;inset:0;background:var(--bg2)"></div>` + body;
  } else {
    body = L.phoneFrame(A, { tab: 'today', body: L.phonePage(A, { title: '<span data-roll="swap">{{ dayTitle }}</span>', over: '{{ dayOver }}', grouped: true, trailing: [{ icon: 'search', label: 'Search', href: A.href('Search') }, { icon: 'calendar', label: 'Go to a date', onClick: 'H.cal' }, { icon: 'gear', label: 'Settings', href: A.href('Settings') }], titleGap: 12,
      body: `<div style="margin:0 -6px 16px">${weekStrip}</div>${dayBlocks}` }), overlay });
  }
  const css = GL.CSS + `
.pl-week{display:flex;gap:4px}
.pl-day{width:${P ? 46 : 50}px;height:58px;border-radius:16px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;position:relative;font:600 11px Inter;color:var(--label2);transition:background-color 180ms,color 180ms}
.pl-day b{font:600 18px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label)}
.pl-day i{position:absolute;bottom:6px;width:4px;height:4px;border-radius:50%;background:var(--label4)}
.pl-day.today b{color:var(--tint-text)}
.pl-day.on{background:var(--label);color:var(--bg)}.pl-day.on b{color:var(--bg)}.pl-day.on i{background:var(--bg)}
.pl-trow{position:relative;display:flex;align-items:center;gap:13px;min-height:60px;padding:8px 16px;max-height:80px;transition:opacity 200ms}
.pl-tlist>.pl-trow+.pl-trow::before{content:'';position:absolute;top:0;right:0;left:56px;height:.5px;background:var(--sep)}
.pl-trow .pl-check{color:transparent}
.pl-trow.pl-done .pl-check{background:var(--tint);border-color:var(--tint);color:#fff;animation:lm-pop-in 260ms cubic-bezier(.3,1.4,.5,1) both}
.pl-ag{display:flex;align-items:center;gap:12px;min-height:60px;padding:8px 16px;width:100%;text-align:left;font:500 13px Inter}
.pl-ag b{font:600 15px Inter;letter-spacing:-.2px}
.pl-ag.past{opacity:.55}
.pl-agt{width:46px;font:600 14px 'Inter Tight',Inter,system-ui,sans-serif;display:flex;flex-direction:column;flex-shrink:0}.pl-agt small{font:500 12px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label3)}
.pl-agbar{width:4px;align-self:stretch;border-radius:2px;margin:4px 0}
.pl-now{display:flex;align-items:center;gap:8px;padding:0 16px;height:14px;color:var(--record);font:700 11px 'Inter Tight',Inter,system-ui,sans-serif}
.pl-now i{flex:1;height:1.5px;background:var(--record);position:relative}.pl-now i::before{content:'';position:absolute;left:-4px;top:-3.5px;width:8px;height:8px;border-radius:50%;background:var(--record)}
.pl-plan{position:relative;border-radius:14px;box-shadow:0 0 0 .5px var(--sep-strong);padding:14px 16px 16px;color:var(--label)}
.pl-plan-h{display:flex;align-items:baseline;gap:12px;font:600 12px Inter;color:var(--label2);margin-bottom:10px}.pl-plan-h b{font:700 ${P ? 22 : 18}px 'Inter Tight',Inter,system-ui,sans-serif;color:var(--label)}
.pl-plan-g{display:grid;grid-template-columns:repeat(${P ? 4 : 2},minmax(0,1fr));gap:8px}
.pl-plan-d{min-height:${P ? 128 : 104}px;border:1px solid var(--sep-strong);border-radius:8px;padding:6px 7px;display:flex;flex-direction:column;align-items:flex-start;gap:5px}
.pl-plan-d.today{border-color:#2F6FDB}.pl-plan-dn{font:700 11.5px Inter;color:var(--label2)}.pl-plan-d.today .pl-plan-dn{color:#2F6FDB}
.pl-plan-ink{font-size:19px;line-height:1.1}
.pl-ev{display:flex;align-items:center;gap:4px;max-width:100%;padding:3px 7px;border-radius:7px;border:1px dashed var(--c);background:color-mix(in srgb,var(--c) 12%,transparent);color:var(--label);font:500 12px Inter;text-align:left;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.pl-ev svg{color:var(--c);flex-shrink:0}.pl-ev b{font-weight:700}
.pl-evbox{display:block;font-size:19px;line-height:1.1;padding:2px 4px;border-radius:4px;box-shadow:0 0 0 1px var(--sep-strong);animation:lm-pop-in 260ms cubic-bezier(.3,1.4,.5,1) both}
.pl-agadd{color:var(--tint-text);font:600 14px Inter;border-top:.5px solid var(--sep);min-height:48px}
`;
  const state = { evPick: null, onPage: {}, view: 'today', day: 9, capture: false, draft: '', captured: [], done: {}, gone: {}, sysCal: false, handoff: true, menu: null, sheet: null };
  return L.build('Today', A, { title: 'Today', state, body, css,
    logic: `
  noop() {}
  ${['lec', 'lab', 'den', 'ps6'].map((id) => `evPut_${id}() { this.setState(this.applyPatch({ evPick: null, onPage: Object.assign({}, this.state.onPage, { ${id}: true }), $toast: 'Put on page as a text box' })); }`).join('\n  ')}
  addLine() { const t = (this._draft || '').trim() || 'Ask Lena for the calibration file'; this.setState({ captured: (this.state.captured || []).concat([{ time: '9:41', line: t }]), capture: false, toast: 'Added to today\\'s note' }); this._draft = ''; clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  complete(id) { const d = Object.assign({}, this.state.done); if (d[id]) { delete d[id]; this.setState({ done: d }); return; } d[id] = true; this.setState({ done: d });
    setTimeout(() => { const g = Object.assign({}, this.state.gone); if (this.state.done[id]) { g[id] = true; this.setState({ gone: g, toast: 'Task done' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); } }, 900); }
  more(s, base) {
    if (!this._DONE) { this._DONE = {}; ${JSON.stringify(todayTasks.map((t) => t.id))}.forEach((id) => { this._DONE[id] = () => this.complete(id); }); base.H.typed = (e) => { this._draft = e.target.value; }; }
    else base.H.typed = (e) => { this._draft = e.target.value; };
    const TK = {}, CK = {}; let open = 0;
    ${JSON.stringify(todayTasks.map((t) => t.id))}.forEach((id) => { TK[id] = s.gone[id] ? 'pl-done pl-gone' : s.done[id] ? 'pl-done' : ''; CK[id] = s.done[id] ? 'done' : ''; if (!s.done[id]) open++; });
    const names = ${JSON.stringify(DNAME)};
    const dn = names[s.day] || (s.day + ' December');
    const rel = { 8: 'Yesterday', 9: 'Today', 10: 'Tomorrow' }[s.day];
    const EVL = {}, EVP = {}; ['lec', 'lab', 'den', 'ps6'].forEach((k) => { EVP[k] = !!(s.onPage || {})[k]; EVL[k] = !EVP[k]; });
    return { EVL, EVP, DONE: this._DONE, TK, CK, openCount: open, allDone: Object.keys(s.gone).length === ${todayTasks.length}, anyMenu: !!s.menu, captured: s.captured,
      dayTitle: rel || dn.split(' ')[0], dayOver: rel ? dn : dn.split(' ').slice(1).join(' ') + ' 2026' };
  }` });
}

const coverage = L.cov([
  ["Today's note (daily note) with Write / Type / Photo quick capture", 'knowledge (daily notes), library (quick capture)', 'Today > Today\'s note card; Type adds a line live'],
  ['Daily notes per date, previous/next day, calendar of days with a note', 'knowledge (daily notes)', 'Week strip and Go to a date calendar (dots mark days with a note)'],
  ['Agenda = calendar.txt + dated tasks, now line', 'tasks (agenda), planner', 'Today > Agenda'],
  ['Add calendar.txt entry with natural dates (en/nl/ar)', 'tasks (calendar.txt, natural dates)', 'Agenda > Add to calendar.txt sheet'],
  ['Show events from system Calendar', 'tasks', 'Agenda more menu > Show events from Calendar'],
  ['Calendar events "Put on page" on a planner week page (calendar layer, read-only)', 'planner', 'Agenda more menu > This week in the planner > tap an event > Put on page'],
  ['Tasks for today, complete with animation, empty state', 'tasks', 'Today > Tasks for today; tick a task'],
  ['Cards due with streak', 'study', 'Today > cards due card (links Study)'],
  ['Continue where you left off (reading position on every device)', 'document, sync (handoff)', 'Today > Continue; handoff banner'],
  ['Latest recording with ink linked to audio', 'audio', 'Today > Latest recording'],
  ['Opened or edited today', 'library', 'Today > Opened or edited today shelf'],
  ['Handoff banner from another device', 'sync (handoff)', 'Banner at top of Today'],
  ['Other days: yesterday done tasks, tomorrow, empty day', 'tasks, knowledge', 'Tap Mon, Wed or later days in the week strip'],
], 'Today');
module.exports = { build, coverage };
if (require.main === module) { build('ipad'); build('iphone'); }
