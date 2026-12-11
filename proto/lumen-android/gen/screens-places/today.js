// SPDX-License-Identifier: GPL-3.0-or-later
// Today (Android): week strip and Go to a date, hero card (continue from another device, the one glow),
// Today's note with the connected Write / Type / Photo group, cards due, tasks that complete with an animation,
// agenda from calendar.txt with a now line, continue, latest recording, opened today, other days.
// Android flows: notification permission for task reminders (POST_NOTIFICATIONS), Material date picker.
'use strict';
const L = require('./lib');
const { SC, S, C, Th, ms } = L;

const DAYS = [[8, 'Mon'], [9, 'Tue'], [10, 'Wed'], [11, 'Thu'], [12, 'Fri'], [13, 'Sat'], [14, 'Sun']];
const DNAME = { 8: 'Monday 8 December', 9: 'Tuesday 9 December', 10: 'Wednesday 10 December', 11: 'Thursday 11 December', 12: 'Friday 12 December', 13: 'Saturday 13 December', 14: 'Sunday 14 December' };

function build(dev) {
  const A = SC.area(dev, 'Today'); A.home = 'today';
  const W = A.wide;
  const week = `<div class="td-week" role="tablist" aria-label="Week" data-pill style="--pill:var(--m-p)">${DAYS.map(([n, w]) => `<button role="tab" class="td-day {{ ${A.on('day', n)} }}${n === 9 ? ' today' : ''}" onClick="{{ ${A.x({ day: n })} }}" aria-label="${DNAME[n]}"><span data-ctx="wd1">${w}</span><b class="num">${n}</b>${[9, 10, 11, 12].includes(n) ? '<i></i>' : ''}</button>`).join('')}</div>`;

  const hero = `<sc-if value="{{ S.handoff }}" hint-placeholder-val="{{ true }}"><div class="m-card hero glow td-hero m-a-rise">
<div style="flex:1;min-width:0"><div class="m-over" style="display:flex;align-items:center;gap:6px">${ms('smartphone', 16)}<span>${W ? 'Continue · from Sam\'s phone, 2 min ago' : 'From Sam\'s phone · 2 min ago'}</span></div>
<div class="m-headlineS" style="margin-top:6px">Ch. 3 — Kinetic theory, page 12</div><div class="m-bodyM m-v">Physics 201 · PDF · 3 highlights since yesterday</div>
<div style="display:flex;align-items:center;gap:12px;margin-top:14px;flex-wrap:wrap">${S.btn('Continue reading', { icon: 'menu_book', onClick: A.toast('Opens Ch. 3 at page 12') })}<span class="m-bodyM m-v num">32% read</span></div></div>
${W ? `<div class="td-pages"><div class="num m-displayS">12<span class="m-bodyM m-v"> / 38</span></div><div class="m-bodyS m-v">About 40 min left</div></div>` : ''}
${S.ib('close', 'Dismiss', { onClick: A.h('hoX', { handoff: false }), style: 'align-self:flex-start;margin:-10px -10px 0 0' })}</div></sc-if>`;

  const note = `<div class="m-card" style="padding:16px 18px 14px">
<div class="sc-row">${L.dot('#7E9C7A')}<b class="m-titleM">Today's note</b><span class="m-bodyM m-v sc-grow sc-ell">Journal · Morning pages</span><span class="m-bodyS m-v num">7:12</span></div>
<button class="page paper-lined td-page" onClick="{{ ${A.toast('Opens Morning pages')} }}" aria-label="Open Morning pages">${['Slept late, but the lab results finally came in.', 'Q3 still bugs me: sign of W in the cycle.', 'Walk first, then the lecture.', 'Call Mum on Sunday'].slice(0, A.phone ? 3 : 4).map((t, i) => `<div class="hand ic-${i === 3 ? 'r' : 'a'}" style="position:absolute;inset:${i * 30 + 2}px auto auto 6px;font-size:21px;line-height:28px;white-space:nowrap;transform:rotate(${[-0.4, 0.3, -0.2, 0.5][i]}deg)">${t}</div>`).join('')}</button>
<sc-for list="{{ captured }}" as="c" hint-placeholder-count="0"><div class="m-a-rise sc-row" style="margin-top:8px"><span class="m-bodyS m-v num">{{ c.time }}</span><span class="m-bodyL">{{ c.line }}</span></div></sc-for>
<sc-if value="{{ S.capture }}" hint-placeholder-val="{{ false }}"><div class="m-a-rise sc-row" style="margin-top:12px"><input class="sc-in" style="flex:1;height:48px" placeholder="Type a line for today" aria-label="Type a line for today's note">${S.btn('Add', { onClick: A.h('addLine', { $call: 'addLine' }) })}</div></sc-if>
<div style="margin-top:12px">${S.bgroup([{ label: 'Write', icon: 'stylus', onClick: A.toast('Opens Morning pages with the pen') }, { label: 'Type', icon: 'title', onClick: A.h('cap', { $toggle: 'capture' }) }, { label: 'Photo', icon: 'photo_camera', onClick: A.toast('Opens the camera to scan a page') }], { connected: true, label: 'New entry' })}</div></div>`;

  const due = `<div class="m-card td-row" role="button" onClick="{{ ${A.toast('Opens Study')} }}"><span class="sc-cic" style="background:var(--m-pc);color:var(--m-onpc)">${ms('style', 24)}</span><span class="sc-grow"><b class="m-titleM" style="display:block" data-ctx="n11"><span class="num">23</span> cards due</b><span class="m-bodyM m-v">About 9 min · 3 decks · streak 12 days</span>${A.phone ? `<span style="display:block;margin-top:10px">${S.btn('Start', { kind: 'tonal' })}</span>` : ''}</span>${A.phone ? '' : S.btn('Start', { kind: 'tonal' })}</div>`;
  // On phones Start sits under the text, at the start edge: the trailing edge is where the FAB rests.

  const today = C.tasks.filter((t) => t.group === 'Today');
  const trow = (t) => `<div class="td-trow {{ TK.${t.id} }}"><button class="td-check {{ CK.${t.id} }}${t.flag ? ' flag' : ''}" onClick="{{ DONE.${t.id} }}" aria-label="Complete ${t.title}">${ms('check', 18)}</button>
<span class="sc-grow"><span class="td-strike m-bodyL">${t.title}</span><span class="m-bodyM m-v sc-row" style="gap:6px">${L.dot(L.folderColor(t.folder), 8)}<span class="sc-ell">${L.folderName(t.folder)} · ${t.source}${t.time ? ` · <span class="num">${t.time}</span>` : ''}</span>${t.repeat ? ms('repeat', 14) : ''}</span></span></div>`;
  const tasks = `${SC.sec('Tasks for today', '<span class="m-titleM m-v num" data-roll>{{ openCount }}</span>')}
<sc-if value="{{ notifAsk }}" hint-placeholder-val="{{ true }}">${SC.banner('notifications', 'Get a reminder when a task is due. Inkstead asks Android once.', { tone: 'info', action: 'Allow', onAction: A.h('askNotif', { dlg: 'notif' }) })}</sc-if>
<sc-if value="{{ ${A.is('notif', 'denied')} }}" hint-placeholder-val="{{ false }}">${SC.banner('notifications_off', 'Reminders are off. Turn on notifications for Inkstead in Android settings.', { tone: 'warn', action: 'Open settings', onAction: A.toast('Opens Android app settings › Notifications') })}</sc-if>
<div class="m-sgl td-tl">${today.map(trow).join('')}</div>
<sc-if value="{{ allDone }}" hint-placeholder-val="{{ false }}">${SC.emptyBlock({ icon: 'task_alt', title: 'Nothing due today.', body: '4 more this week in Tasks.' })}</sc-if>`;

  const agendaItems = C.agenda.concat([{ time: '19:00', end: '', title: 'Feed the sourdough starter', place: 'Task · every day', folder: 'recipes', task: true }]);
  const agenda = (items, now) => `<div class="m-card" style="padding:6px 0">${items.map((a, i) => `<div class="td-ag${now && i === 0 ? ' past' : ''}"><span class="num td-agt">${a.time}${a.end ? `<small>${a.end}</small>` : ''}</span><span class="td-agbar" style="background:${L.folderColor(a.folder)}"></span><span class="sc-grow"><b class="sc-ell m-bodyL" style="display:block;font-weight:600">${a.title}</b><span class="m-bodyM m-v">${a.place}</span></span>${a.task ? ms('check_circle', 20, { c: 'var(--m-onv)' }) : ''}</div>${now && i === 0 ? '<div class="td-now"><span class="num">9:41</span><i></i></div>' : ''}`).join('')}
<button class="td-ag td-add" onClick="{{ ${A.h('addEv', { sheet: 'event' })} }}">${ms('add', 20)}<span>Add to calendar.txt</span></button></div>`;
  const agendaBlock = `${SC.sec('Agenda', S.ib('more_vert', 'Agenda options', { onClick: A.h('agMenu', { menu: 'agenda' }) }), W ? 'margin-top:0' : '')}${agenda(agendaItems, true)}
<sc-if value="{{ S.sysCal }}" hint-placeholder-val="{{ false }}"><div class="m-card m-a-rise" style="padding:6px 0;margin-top:10px"><div class="td-ag"><span class="num td-agt">18:30</span><span class="td-agbar" style="background:#8B8D98"></span><span class="sc-grow"><b class="m-bodyL" style="display:block;font-weight:600">Dinner with Lena</b><span class="m-bodyM m-v">From your calendar · read only</span></span></div></div></sc-if>`;

  const cont = `${SC.sec('Continue')}${S.list([
    { lead: `<span class="tile" style="width:40px;height:54px;border-radius:4px;display:block;position:relative;overflow:hidden;flex:none">${Th.epubCover(40, 54)}</span>`, title: 'The Overstory', sub: 'Part two, Trunk · 41%', chevron: true, onClick: A.toast('Opens The Overstory') },
    { icon: 'play_arrow', iconBg: 'var(--m-inv)', iconC: 'var(--m-oninv)', title: 'Lab meeting 3 Dec', sub: 'Recording · 42:18 · Transcript', trail: L.waveBars(16, 52, 22, { played: 0.4 }), onClick: A.toast('Opens Voice') },
    { icon: 'picture_as_pdf', iconBg: '#E8772E', iconC: '#fff', title: 'Ch. 3 — Kinetic theory', sub: 'Page 12 of 38 · on Sam\'s phone 8:20', chevron: true, onClick: A.toast('Opens Ch. 3 at page 12') }])}`;
  const rec = `${SC.sec('Latest recording')}<button class="m-card td-rec" onClick="{{ ${A.toast('Opens Voice')} }}"><div class="sc-row"><span class="td-rbadge">REC</span><b class="m-titleM sc-grow">Lecture 14 audio</b><span class="m-bodyS m-v num">9:00 · 1:12:40</span></div><div style="margin-top:12px">${L.waveBars(40, W ? 300 : 340, 30, { played: 0.62, on: 'var(--m-err)' })}</div><div class="m-bodyS m-v" style="margin-top:8px">Ink on 3 pages is linked to this audio. Tap ink to hear that moment.</div></button>`;
  const opened = `${SC.sec('Opened or edited today')}<div class="td-hscroll sc-scroll">${[['lec14', 'Lecture 14', '9:41'], ['ch3', 'Ch. 3', '9:20'], ['morning', 'Morning pages', '7:12'], ['orgchem', 'Organic chem', '8:05'], ['todo', 'todo.txt', '8:30']].map(([id, t, m]) => L.tile(id, 88, 110, t, m, { onClick: A.toast('Opens ' + t) })).join('')}</div>`;

  const body9 = W
    ? `${hero}<div class="td-cols"><div>${note}<div style="height:14px"></div>${due}${tasks}${cont}</div><div>${agendaBlock}${rec}</div></div>${opened}`
    : `${hero}${note}<div style="height:12px"></div>${due}${tasks}${agendaBlock}${cont}${rec}${opened}`;
  const other = (n) => {
    if (n === 8) return `${SC.card(`<div class="sc-row">${L.dot('#7E9C7A')}<b class="m-titleM sc-grow">Note for Monday</b>${S.btn('Open', { kind: 'tonal', onClick: A.toast('Opens the note for Monday') })}</div><div class="m-read" style="font-size:17px;line-height:26px;margin-top:8px">Problem set 5 handed in. Lab slot moved to Tuesday 13:00.</div>`)}
${SC.sec('Agenda')}${agenda([{ time: '9:00', end: '10:30', title: 'Lecture 13 · Thermodynamics', place: 'Room B12', folder: 'physics' }])}`;
    if (n === 10) return `${SC.card(`<div class="sc-row"><span class="sc-cic">${ms('note_add', 24)}</span><span class="sc-grow"><b class="m-titleM" style="display:block">No note for Wednesday yet</b><span class="m-bodyM m-v">Made from your Daily template in Journal</span></span>${S.btn('Create', { onClick: A.toast('Note for Wednesday created') })}</div>`)}
${SC.sec('Agenda')}${agenda([{ time: '9:00', end: '10:30', title: 'Lecture 15 · Entropy', place: 'Room B12', folder: 'physics' }, { time: '14:00', end: '16:00', title: 'Thesis writing block', place: 'Library, 3rd floor', folder: 'thesis' }])}`;
    return SC.emptyBlock({ icon: 'event_available', tone: 'mute', title: 'Nothing planned.', body: 'No tasks or calendar entries for this day.', actions: [{ label: 'Add to calendar.txt', icon: 'add', onClick: 'H.addEv' }, { label: 'Create a note', onClick: A.toast('Note created') }] });
  };
  const days = `<sc-if value="{{ ${A.is('day', 9)} }}" hint-placeholder-val="{{ true }}"><div class="m-a-fade">${body9}</div></sc-if>${[8, 10, 11, 12, 13, 14].map((n) => `<sc-if value="{{ ${A.is('day', n)} }}" hint-placeholder-val="{{ false }}"><div class="m-a-fade">${other(n >= 11 ? 0 : n)}</div></sc-if>`).join('')}`;

  const content = SC.stateSwitch(A, {
    normal: days,
    empty: SC.emptyBlock({ icon: 'wb_sunny', title: 'A quiet start', body: 'Today fills in as you write, add tasks and plan. Your daily note is one tap away.', actions: [{ label: 'Start today\'s note', icon: 'edit', onClick: A.toast('Note for today created') }, { label: 'Add to calendar.txt', onClick: 'H.addEv' }] }),
    loading: `<div class="td-skel">${[120, 64, 180, 140].map((h) => `<div class="td-sk" style="height:${h}px"></div>`).join('')}</div>${SC.loadingBlock('Reading calendar.txt and tasks')}`,
    error: SC.emptyBlock({ icon: 'event_busy', tone: 'err', title: 'calendar.txt could not be read', body: 'Line 14 has a date Inkstead does not understand. The rest of Today still works.', actions: [{ label: 'Open calendar.txt', onClick: A.toast('Opens calendar.txt at line 14') }, { label: 'Try again', onClick: A.x({ st: 'normal' }) }] }),
    offline: SC.banner('cloud_off', 'Offline. Today shows what is on this device; changes sync later.', { tone: 'mute' }),
    denied: `${SC.emptyBlock({ icon: 'notifications_off', tone: 'mute', title: 'Reminders need notifications', body: 'Android blocked notifications for Inkstead. Tasks still show here; you just will not get a reminder.', actions: [{ label: 'Open Android settings', onClick: A.toast('Opens Android app settings › Notifications') }, { label: 'Not now', onClick: A.x({ st: 'normal' }) }] })}`,
  });

  // overlays
  const cal = `<div class="m-dp" style="margin:0 auto">${S.datePicker ? '' : ''}</div><div class="td-cal">${['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d) => `<span>${d}</span>`).join('')}${Array.from({ length: 31 }, (_, i) => i + 1).map((n) => `<button class="${n === 9 ? 'today ' : ''}{{ ${A.on('day', n)} }}" onClick="{{ ${A.x({ day: n > 14 || n < 8 ? 13 : n, dlg: null })} }}" aria-label="${n} December">${n}${[1, 2, 3, 5, 8, 9, 10, 11, 12].includes(n) ? '<i></i>' : ''}</button>`).join('')}</div>`;
  const overlay = `${SC.dialog(A, { key: 'cal', title: 'Go to a date', body: `<div class="m-titleM" style="margin:4px 0 8px">December 2026</div>${cal}<p class="m-bodyS m-v" style="margin:8px 0 0">Days with a dot have a daily note.</p>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Today', onClick: A.x({ day: 9, dlg: null }) }] })}
${SC.sheet(A, { key: 'event', title: 'Add to calendar.txt', body: `${SC.field('Entry', 'Thu 10:00-11:00 Dentist @clinic')}<div class="m-card" style="padding:12px 14px;margin-top:12px"><div class="m-bodyS m-v" style="margin-bottom:8px">Read as</div><div class="sc-chips">${S.chip('Thu 11 Dec', { kind: 'assist', icon: 'event' })}${S.chip('10:00 – 11:00', { kind: 'assist', icon: 'schedule' })}${S.chip('Dentist', { kind: 'assist' })}${S.chip('@clinic', { kind: 'assist' })}</div></div><p class="m-bodyS m-v">Natural dates work in English, Dutch and Arabic: “tomorrow at 5pm”, “morgen om 9 uur”. The line is saved in calendar.txt in your library.</p>`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Add', kind: 'filled', onClick: A.x({ sheet: null, $toast: 'Added Dentist, Thu 11 Dec 10:00' }) }] })}
${SC.menu(A, { key: 'agenda', top: W ? 300 : 420, end: 16, items: [{ label: 'This week in the planner', icon: 'calendar_view_week', onClick: A.x({ menu: null, $toast: 'Opens Planner 2026 · Week 50' }) }, { label: 'Show events from your calendar', icon: 'event', onClick: A.h('sysCal', { $toggle: 'sysCal', menu: null }) }, { label: 'Open calendar.txt', icon: 'description', onClick: A.x({ menu: null, $toast: 'Opens calendar.txt' }) }, { gap: true }, { label: 'New planner notebook…', icon: 'menu_book', onClick: A.x({ menu: null, $toast: 'Opens New › Planner' }) }] })}
<sc-if value="{{ ${A.is('dlg', 'notif')} }}" hint-placeholder-val="{{ false }}"><div class="sc-ov"><div class="m-scrim m-a-fade" style="z-index:90"></div><div class="sc-dlgw"><div class="m-dlg center m-a-pop td-sys" role="alertdialog" aria-label="Allow Inkstead to send you notifications?"><div class="ic">${ms('notifications', 24)}</div><h2>Allow Inkstead to send you notifications?</h2><div class="td-sysb">${S.btn('Allow', { kind: 'text', onClick: A.x({ dlg: null, notif: 'on', $toast: 'Reminders on for 3 tasks' }) })}${S.btn('Don\'t allow', { kind: 'text', onClick: A.x({ dlg: null, notif: 'denied' }) })}</div><p class="m-bodyS m-v" style="margin:8px 0 0">Android system dialog (POST_NOTIFICATIONS, Android 13 and later)</p></div></div></div></sc-if>`;

  const fab = A.tabP ? '' : S.fab({ label: A.phone ? '' : 'New', icon: 'edit', aria: 'New', onClick: A.toast('Opens New: notebook, note, PDF, scan, recording'), style: `position:absolute;inset-inline-end:${A.phone ? 16 : 24}px;bottom:${A.phone ? 116 : 24}px;z-index:31` });
  let body;
  if (A.phone) {
    body = SC.frame(A, { active: 'today', noBar: true, fab, overlay,
      raw: `<div class="sc-main" style="inset:32px 0 100px 0">${SC.screens(A, [{ id: 'today', first: true, title: '<span data-roll="swap">{{ dayTitle }}</span>', over: '{{ dayOver }}', actions: [{ icon: 'search', label: 'Search', onClick: A.toast('Opens Search') }, { icon: 'calendar_month', label: 'Go to a date', onClick: A.h('cal', { dlg: 'cal' }) }, { icon: 'settings', label: 'Settings', onClick: A.toast('Opens Settings') }], body: `<div style="margin:0 -6px 16px">${week}</div>${content}` }])}</div>` });
  } else {
    body = SC.frame(A, { active: 'today', fab, overlay,
      body: `<div class="sc-tpage"><div class="sc-thead" style="flex-wrap:wrap"><div style="flex:1;min-width:240px"><div class="m-over">{{ dayOver }}</div><h1 class="m-headlineL"><span data-roll="swap">{{ dayTitle }}</span></h1></div><div class="sc-row">${week}${S.ib('calendar_month', 'Go to a date', { onClick: 'H.cal', cls: 'tonal' })}</div></div>${content}</div>` });
  }

  const ids = today.map((t) => t.id);
  const logic = `
  addLine() { const s = this.state; const line = 'Lab results are in, call Dr. Okafor'; this.setState({ captured: (s.captured || []).concat([{ time: '9:41', line }]), capture: false, toast: 'Added to Morning pages' }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  onUndo() { const id = this._lastDone; if (!id) return; const d = Object.assign({}, this.state.done || {}); d[id] = false; this._lastDone = null; this.setState({ done: d }); }
  areaMore(s) {
    const done = s.done || {}; const TK = {}, CK = {}, DONE = {};
    ${JSON.stringify(ids)}.forEach((id) => { TK[id] = done[id] ? 'td-done' : ''; CK[id] = done[id] ? 'on' : '';
      DONE[id] = () => { const d = Object.assign({}, this.state.done || {}); d[id] = !d[id]; this._lastDone = d[id] ? id : null; this.setState({ done: d, toast: d[id] ? 'Task done' : null }); clearTimeout(this._toastT); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }; });
    const open = ${ids.length} - Object.keys(done).filter((k) => done[k]).length;
    const d = s.day || 9; const names = ${JSON.stringify(DNAME)};
    return { TK, CK, DONE, openCount: String(open), allDone: open === 0, notifAsk: !s.notif,
      dayTitle: d === 9 ? 'Today' : d === 8 ? 'Yesterday' : d === 10 ? 'Tomorrow' : names[d] || 'Today', dayOver: names[d] || names[9], captured: s.captured || [] };
  }`;
  const css = L.CSS + `
.td-week{display:flex;gap:4px}
.td-day{width:${A.phone ? 52 : 46}px;height:58px;border-radius:16px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;position:relative;font-size:11px;font-weight:600;color:var(--m-onv)}
.td-day b{font-size:17px;line-height:22px;color:var(--m-on)}
.td-day.today b{color:var(--m-tt)}
.td-day i{position:absolute;bottom:6px;width:4px;height:4px;border-radius:50%;background:var(--m-ol)}
.td-day.on{background:var(--m-p);color:var(--m-onp)}
.td-day.on b{color:var(--m-onp)}.td-day.on i{background:var(--m-onp)}
.td-hero{padding:20px 22px;margin-bottom:16px;display:flex;align-items:center;gap:20px}
.td-pages{width:110px;text-align:center;flex:none}
.td-page{display:block;position:relative;width:100%;margin-top:10px;--gap:30px;--top:0;height:${A.phone ? 92 : 122}px;border-radius:6px;overflow:hidden}
.td-row{display:flex;align-items:center;gap:14px;padding:14px 16px;width:100%;text-align:start}
.td-cols{display:grid;grid-template-columns:minmax(0,1fr) ${A.tab ? 340 : 300}px;gap:24px;align-items:start}
${A.tabP ? '.td-cols{grid-template-columns:minmax(0,1fr)}' : ''}
.td-tl .td-trow{display:flex;align-items:center;gap:14px;padding:10px 16px;background:var(--m-s1);border-radius:4px;min-height:64px}
.td-tl .td-trow:first-child{border-start-start-radius:20px;border-start-end-radius:20px}
.td-tl .td-trow:last-child{border-end-start-radius:20px;border-end-end-radius:20px}
.td-check{width:28px;height:28px;border-radius:50%;box-shadow:inset 0 0 0 2px var(--m-onv);display:flex;align-items:center;justify-content:center;color:transparent;flex:none;transition:background-color 180ms}
.td-check.flag{box-shadow:inset 0 0 0 2px var(--m-err)}
.td-check.on{background:var(--m-p);box-shadow:none;color:var(--m-onp)}
.td-strike{display:block;position:relative;width:fit-content;max-width:100%}
.td-done .td-strike{color:var(--m-onv)}
.lm[dir=rtl] .td-done .td-strike::after{transform-origin:100% 50%}
.an[data-motion=reduced] .td-done .td-strike::after{animation:none}
.td-done .td-strike::after{content:'';position:absolute;inset:50% 0 auto 0;height:1.5px;background:var(--m-onv);transform-origin:0 50%;animation:td-strike 320ms cubic-bezier(.2,0,0,1) both}
@keyframes td-strike{from{transform:scaleX(0)}}
.lm[dir=rtl] .td-done .td-strike::after{transform-origin:100% 50%}
.td-ag{display:flex;align-items:center;gap:12px;padding:10px 16px;width:100%;text-align:start;box-sizing:border-box}
.td-ag.past{opacity:.55}
.td-agt{width:46px;font-weight:600;font-size:14px;line-height:18px;flex:none}
.td-agt small{display:block;font-weight:400;font-size:12px;color:var(--m-onv)}
.td-agbar{width:4px;align-self:stretch;border-radius:2px;flex:none}
.td-now{display:flex;align-items:center;gap:6px;padding:0 16px;color:var(--m-err);font-weight:600;font-size:11px}
.td-now i{flex:1;height:2px;background:var(--m-err);border-radius:1px}
.td-add{color:var(--m-tt);font-weight:600;font-size:14px}
.td-rec{display:block;width:100%;text-align:start;padding:14px 16px}
.td-rbadge{background:var(--m-err);color:var(--m-onerr);border-radius:6px;padding:2px 6px;font-weight:700;font-size:11px;line-height:14px}
.td-hscroll{display:flex;gap:14px;overflow-x:auto;${A.phone ? 'margin:0 -16px;padding:0 16px' : ''}}
.td-cal{display:grid;grid-template-columns:repeat(7,40px);gap:2px;justify-content:center}
.td-cal>span{font-size:12px;font-weight:600;color:var(--m-onv);text-align:center;height:24px}
.td-cal>button{width:40px;height:40px;border-radius:50%;position:relative;font-size:14px}
.td-cal>button.today{color:var(--m-tt);box-shadow:inset 0 0 0 1px var(--m-p)}
.td-cal>button.on{background:var(--m-p);color:var(--m-onp)}
.td-cal>button i{position:absolute;bottom:4px;inset-inline-start:18px;width:4px;height:4px;border-radius:50%;background:var(--m-ol)}
.td-sys{max-width:320px}
.td-sys h2 b{font-weight:700}
.td-sysb{display:flex;flex-direction:column;align-items:stretch;gap:4px;margin-top:12px}
.td-sysb .m-btn{justify-content:center}
.td-skel{display:flex;flex-direction:column;gap:12px;margin-bottom:8px}
.td-sk{border-radius:20px;background:linear-gradient(90deg,var(--m-s2),var(--m-s3),var(--m-s2));background-size:200% 100%;animation:td-sk 1.4s linear infinite}
@keyframes td-sk{to{background-position:-200% 0}}
.an[data-motion=reduced] .td-sk{animation:none}`;
  return SC.build(A, { title: 'Today', body, logic, css, state: { day: 9, handoff: true, done: {}, captured: [], notif: null } });
}

const coverage = L.cov('Today', [
  ['Daily note with Write / Type / Photo capture', 'journal (daily_note)', 'Today › Today\'s note: connected button group; Type adds a line'],
  ['Week strip and go to a date', 'journal (daily_note)', 'Today › week strip; Go to a date dialog'],
  ['Agenda from calendar.txt and dated tasks with a now line', 'planner (calendar_txt)', 'Today › Agenda'],
  ['Add a natural-language entry to calendar.txt (EN, NL, AR dates)', 'planner (parse_entry)', 'Today › Agenda › Add to calendar.txt sheet'],
  ['Read-only events from the device calendar', 'planner (calendar layer)', 'Today › Agenda menu › Show events from your calendar'],
  ['Tasks due today complete in place', 'tasks (complete)', 'Today › Tasks for today: check animates, snackbar Undo'],
  ['Task reminders through Android notifications (POST_NOTIFICATIONS ask, denied path)', 'tasks (reminders)', 'Today › reminder banner › Allow → system dialog; Don\'t allow → Open settings banner', 'denied'],
  ['Cards due and streak', 'study.fsrs', 'Today › cards due row'],
  ['Continue where you stopped on another device (glow: reading lamp)', 'sync (handoff)', 'Today hero card'],
  ['Latest recording with linked ink', 'audio', 'Today › Latest recording'],
  ['Opened or edited today', 'library (recent)', 'Today › tiles'],
  ['Other days: yesterday, tomorrow, empty day', 'journal', 'Today › week strip days 8, 10, 11'],
  ['calendar.txt parse error', 'planner (calendar_txt)', 'Today › state Error', 'error'],
]);

module.exports = { build, coverage, portrait: true };
