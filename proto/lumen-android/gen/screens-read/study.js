// SPDX-License-Identifier: GPL-3.0-or-later
// Study on Android (a top-level place: navigation bar on a phone, rail on a portrait tablet, permanent drawer on a
// landscape tablet). Home with the one glow card, streak and daily goal, heat strip and decks; a playable review
// with FSRS intervals (Again / Hard / Good / Easy, undo, star, bury, suspend); session complete; statistics with
// forecast and the FSRS stability and difficulty histograms; deck options (presets, retention, limits, 2 or 4
// buttons, optimize); card editor; quiz; study timer; cards from a note (AI) and from handwriting; and the daily
// reminder that asks for the Android notification permission. Same cards as the Apple board.
'use strict';
const R = require('../../kit-extra/read');
const { S, when } = R;
const A = R.apple('read/study');
const D = A.D;
const CARDS = D.cards.filter((c) => !c.type || c.type === 'basic' || c.type === 'rev').slice(0, 8).map((c) => ({ front: c.front, back: c.back, iv: c.iv }));

// Lumen hues as on Apple Study: tool tiles and deck rows carry their folder / tool colour; AI keeps the AI colour.
const TOOL_C = { fromHand: '#E8772E', openQuiz: '#2F6FDB', openTimer: '#7E9C7A' };
const DECK_C = ['#E8772E', '#2F6FDB', '#7E9C7A'];
function home(dev) {
  const phone = dev === 'phone';
  const st = D.study;
  const hero = `<div class="m-card hero glow sd-hero"><div class="m-over">Today · Organic chemistry</div><div class="m-headlineS sd-hh">23 cards are waiting, about 9 minutes.</div><div class="m-bodyM m-v">5 new · 4 learning · 14 to review</div>
<div class="sd-hb">${S.btn('Start studying', { icon: 'play_arrow', onClick: 'startReview' })}${S.btn('Practice', { kind: 'tonal', onClick: 'openQuiz' })}</div>${phone ? '' : `<span class="sd-ring">${S.wavyRing(0.15, 76)}<b class="no-tr" translate="no">6</b><small>of 40</small></span>`}</div>`;
  const facts = `<div class="sd-facts"><div class="m-card sd-fact">${S.ms('local_fire_department', 24, { c: '#E8772E', f: 1 })}<b><span class="no-tr" translate="no">${st.streak}</span> days</b><small>Streak · best ${st.best}</small></div><div class="m-card sd-fact">${S.circular(0.15, 40)}<b>6 of 40</b><small>Daily goal</small></div></div>`;
  const tools = `<div class="sd-tools">${[['auto_awesome', 'Make cards from a note', 'Drafts you go through first', 'aiCards', true], ['draw', 'From handwriting', 'Lasso a question and its answer', 'fromHand'], ['quiz', 'Quiz', 'Choice, true or false, typed, match', 'openQuiz'], ['timer', 'Study timer', 'Focus 25 min, then a break', 'openTimer']].map(([i, t, s, h, ai]) => `<button class="m-card sd-tool" onClick="{{ ${h} }}"><span class="sd-ti"${ai ? '' : ` style="background:${TOOL_C[h]};color:#fff"`}>${S.ms(i, 22)}</span><b>${t}${ai ? '<span class="m-ai">AI</span>' : ''}</b><small>${s}</small></button>`).join('')}</div>`;
  const heat = `<div class="m-card sd-heatc"><div class="sd-row"><b class="m-titleM">Last 3 months</b><span style="flex:1"></span>${S.btn('Statistics', { kind: 'text', size: 's', onClick: 'goStats' })}</div>${A.heat(phone ? 18 : 16, 5)}</div>`;
  const decks = `<div class="sd-row" style="margin-top:6px"><b class="m-titleM">Decks</b><span style="flex:1"></span>${S.btn('New deck', { kind: 'text', size: 's', icon: 'add', onClick: 'newDeck' })}</div>
${S.list(D.decks.map((d, i) => ({ icon: 'style', iconBg: DECK_C[i % 3], iconC: '#fff', title: d.name, sub: d.due ? `${d.fresh} new · ${d.learning} learning · ${d.review} to review · ${d.cards} cards` : `Nothing due · next ${d.next === 'Tomorrow' ? 'tomorrow' : d.next} · ${d.cards} cards`, value: d.retention + ' %', onClick: 'openDeck', chevron: true })))}`;
  // Phone order follows iPhone: the heat map sits right under the streak and goal tiles.
  const lay = phone ? `${hero}${facts}${heat}${tools}${decks}` : `<div class="sd-grid"><div class="sd-col">${hero}${tools}${decks}</div><div class="sd-col">${facts}${heat}<div class="m-card sd-heatc"><b class="m-titleM">Next 7 days</b>${forecast()}</div></div></div>`;
  return `<div class="sd-scroll">${S.largeBar({ over: 'Tuesday 9 December', title: 'Study', sub: phone ? '' : '3 decks · 402 cards · retention 91 %', actions: [{ icon: 'add', label: 'New card', onClick: 'newCard' }, { icon: 'bar_chart', label: 'Statistics', onClick: 'goStats' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }] })}<div class="sd-body">${lay}</div></div>
${when('st.none', `<div class="sd-over">${R.stateView({ icon: 'task_alt', title: 'Nothing due today', text: 'You are done for today. Next review: Organic chemistry, tomorrow at 8:00.', actions: [{ label: 'Practice anyway', kind: 'tonal', onClick: 'openQuiz' }, { label: 'Daily reminder', kind: 'text', icon: 'notifications', onClick: 'remindOn' }] })}</div>`)}
${when('st.empty', `<div class="sd-over">${R.stateView({ icon: 'style', title: 'No decks yet', text: 'Make cards from any note, lasso a question in your handwriting, or start an empty deck.', actions: [{ label: 'Make cards from a note', icon: 'auto_awesome', onClick: 'aiCards' }, { label: 'New deck', kind: 'tonal', onClick: 'newDeck' }] })}</div>`)}`;
}
function forecast() {
  const v = [23, 31, 18, 26, 12, 9, 20]; const d = ['Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun', 'Mon'];
  return `<div class="sd-fc">${v.map((n, i) => `<div><small class="no-tr" translate="no">${n}</small><i style="height:${n * 2.4}px"${i === 0 ? ' class="on"' : ''}></i><span>${d[i]}</span></div>`).join('')}</div>`;
}

function review(dev) {
  const phone = dev === 'phone';
  const btn4 = [['again', 'Again', 0], ['hard', 'Hard', 1], ['good', 'Good', 2], ['easy', 'Easy', 3]];
  return `<div class="sd-rv">${S.topBar({ nav: { icon: 'close', label: 'End session', onClick: 'endReview' }, title: 'Organic chemistry', sub: 'Card {{ cardN }} of 23 · {{ leftMin }} min left', actions: [{ icon: 'undo', label: 'Undo', onClick: 'undoRate' }, { icon: 'star', label: 'Star', onClick: 'starCard', on: 'starC' }, { icon: 'edit', label: 'Edit card', onClick: 'openEdit' }, { icon: 'more_vert', label: 'More', onClick: 'openRvMore' }] })}
<div class="sd-prog">${S.wavy(0.3, phone ? 380 : 640, { id: 'rv', label: 'Session progress' })}</div>
<div class="m-card sd-card {{ leaveCls }}" data-deck="{{ cardN }}"><div class="m-labelM m-v">{{ srcLine }}</div><div class="sd-q">{{ q }}</div>${when('shown', `<div class="sd-sep"></div><div class="sd-a">{{ a }}</div>`)}</div>
${when('notShown', `<div class="sd-act">${S.btn('Show answer', { size: 'm', onClick: 'showAns', style: 'min-width:240px' })}<small class="m-bodyS m-v">Space</small></div>`, true)}
${when('shown', `<div class="sd-rate">${btn4.map(([k, t, i]) => `<button class="sd-rb ${k}" onClick="{{ rate.${k} }}"><b>${t}</b><small class="no-tr" translate="no" dir="ltr">{{ iv.i${i} }}</small></button>`).join('')}</div>`)}</div>`;
}

function done() {
  return `<div class="sd-done"><div class="m-card hero glow sd-hero" style="max-width:560px;margin:0 auto"><div class="m-over">Session complete</div><div class="m-headlineS sd-hh">23 cards reviewed</div><div class="m-bodyM m-v">Next review tomorrow · streak 13 days · 9 min</div>
<div class="sd-hb">${S.btn('Done', { onClick: 'goHome' })}${S.btn('Review mistakes', { kind: 'tonal', onClick: 'startReview' })}</div></div>
${S.list([{ icon: 'check_circle', title: 'Good or Easy', value: '19' }, { icon: 'replay', title: 'Again', value: '4' }, { icon: 'trending_up', title: 'Retention this session', value: '83 %' }], { style: 'max-width:560px;margin:16px auto 0' })}</div>`;
}

function stats(dev) {
  const bars = (vals, max, cls) => `<div class="sd-bars ${cls || ''}">${vals.map((v) => `<i style="height:${Math.round(v / max * 100)}%"></i>`).join('')}</div>`;
  const rev = [12, 18, 9, 22, 30, 14, 0, 26, 19, 23, 31, 17, 8, 21, 25, 18, 27, 33, 12, 20, 24, 16, 29, 23];
  return `<div class="sd-scroll">${S.topBar({ nav: { label: 'Back', onClick: 'goHome' }, title: 'Statistics', sub: 'All decks · last 30 days', actions: [{ icon: 'filter_list', label: 'Choose decks' }] })}<div class="sd-body sd-stats">
<div class="m-card sd-sc"><b class="m-titleM">Reviews a day</b><span class="m-bodyS m-v">Average 21 · 9 min</span>${bars(rev, 33)}</div>
<div class="m-card sd-sc"><b class="m-titleM">Retention</b><div class="sd-big no-tr" translate="no">91 %</div><span class="m-bodyS m-v">Desired 90 % · true retention, last month</span></div>
<div class="m-card sd-sc"><b class="m-titleM">Forecast</b>${forecast()}</div>
<div class="m-card sd-sc"><b class="m-titleM">Card states</b>${S.list([{ title: 'New', value: '41' }, { title: 'Learning', value: '12' }, { title: 'Review', value: '331' }, { title: 'Suspended', value: '18' }])}</div>
<div class="m-card sd-sc"><b class="m-titleM">Stability</b><span class="m-bodyS m-v">Days until recall falls to 90 % (FSRS)</span>${bars([4, 9, 16, 22, 30, 26, 18, 11, 7, 4, 2], 30, 'alt')}</div>
<div class="m-card sd-sc"><b class="m-titleM">Difficulty</b><span class="m-bodyS m-v">1 easy to 10 hard (FSRS)</span>${bars([3, 8, 14, 21, 27, 19, 12, 7, 4, 2], 27, 'alt')}</div>
<div class="m-card sd-sc"><b class="m-titleM">Quiz results</b>${S.list([{ title: 'Alkenes quiz', sub: 'Mon', value: '8 / 10' }, { title: 'Carnot quiz', sub: 'From Lecture 14 · AI', value: '6 / 8' }])}</div></div></div>`;
}

function quiz(dev) {
  return `<div class="sd-scroll">${S.topBar({ nav: { icon: 'close', label: 'Close quiz', onClick: 'goHome' }, title: 'Quiz · Organic chemistry', sub: 'Question 2 of 10' })}<div class="sd-body" style="max-width:640px;margin:0 auto">
<div class="m-card sd-card" style="margin:8px 0 16px"><div class="m-labelM m-v">Choice</div><div class="sd-q">Which reagent turns an alkene into an epoxide?</div></div>
${S.list(['Sodium borohydride', 'A peroxyacid such as mCPBA', 'Bromine in water', 'Hydrogen with platinum'].map((t, i) => ({ title: t, onClick: i === 1 ? 'quizRight' : 'quizWrong', lead: `<span class="sd-qn no-tr" translate="no">${'ABCD'[i]}</span>` })))}
<div class="m-chips" style="margin-top:16px">${S.chip('Choice', { on: true })}${S.chip('True or false')}${S.chip('Typed')}${S.chip('Match')}</div></div></div>`;
}

function body(dev) {
  const phone = dev === 'phone';
  return `${S.statusBar(phone)}<div class="sd-main" style="{{ mainInset }}">${when('scrIs.home', home(dev), true)}${when('scrIs.review', review(dev))}${when('scrIs.done', done())}${when('scrIs.stats', stats(dev))}${when('scrIs.quiz', quiz(dev))}</div>
${when('navShown', R.nav(dev, 'study'), true)}${phone ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const more = S.menu([{ label: 'Deck options', icon: 'tune', onClick: 'openOpts' }, { label: 'Browse cards', icon: 'view_list', onClick: 'browse' }, { label: 'Import deck…', icon: 'file_open', onClick: 'importDeck' }, { label: 'Daily reminder', icon: 'notifications', onClick: 'remindOn' }, { gap: true }, { label: 'Card syntax in notes', icon: 'code', onClick: 'openSyntax' }, { label: 'Backlog', icon: 'inventory_2', onClick: 'backlog' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:260px' });
  const rvMore = S.menu([{ label: 'Bury until tomorrow', icon: 'schedule', onClick: 'bury' }, { label: 'Suspend card', icon: 'pause_circle', onClick: 'suspend' }, { label: 'Show the source page', icon: 'description', onClick: 'source' }, { label: 'Listen', icon: 'headphones', onClick: 'listen' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:260px' });
  const opts = R.sheet(dev, { title: 'Organic chemistry · options', onDismiss: 'closeOv', w: 420, body: `<div style="padding:0 16px 18px"><div class="m-labelL m-v" style="margin:0 4px 8px">Preset</div><div class="m-cbg" role="group" aria-label="Preset">${['Relaxed', 'Default', 'Exam'].map((t, i) => `<button class="m-btn tonal xs {{ psC.p${i} }}" onClick="{{ psSet.p${i} }}">${t}</button>`).join('')}</div>
<div class="sd-row" style="margin:16px 4px 6px"><span class="m-titleS">Desired retention</span><span style="flex:1"></span><b class="no-tr" translate="no">{{ retName }}</b></div>${S.slider(0.6, { label: 'Desired retention' })}
${S.list([{ title: 'New cards a day', value: '20' }, { title: 'Reviews a day', value: '200' }, { title: 'Learning steps', value: '1m 10m' }, { title: 'New card order', value: 'In order added' }, { title: 'Four answer buttons', sub: 'Off: Again and Good only', toggle: 'fourC', onToggle: 'fourFlip' }], { style: 'margin-top:16px' })}
<div class="sd-hb">${S.btn('Optimize from my reviews', { kind: 'tonal', icon: 'tune', onClick: 'optimize' })}${S.btn('Reset deck', { kind: 'text', onClick: 'resetDeck' })}</div></div>` });
  const edit = R.sheet(dev, { title: 'Edit card', onDismiss: 'closeOv', w: 440, body: `<div style="padding:0 16px 18px"><div class="m-chips" style="margin-bottom:12px">${S.chip('Basic', { on: true })}${S.chip('Both ways')}${S.chip('Cloze')}${S.chip('Type the answer')}${S.chip('Image occlusion')}</div>
<label class="rp-field" style="margin-bottom:12px"><span>Question</span><input value="{{ q }}" aria-label="Question"></label><label class="rp-field"><span>Answer</span><input value="{{ a }}" aria-label="Answer"></label>
${S.list([{ icon: 'draw', title: 'Answer in handwriting', toggle: false }, { title: 'Deck', value: 'Organic chemistry', chevron: true }], { style: 'margin-top:12px' })}<div class="sd-hb">${S.btn('Save', { onClick: 'saveCard' })}</div></div>` });
  const ai = R.sheet(dev, { title: 'Cards from “Lecture 9 — Alkenes”', onDismiss: 'closeOv', w: 440, body: `<div style="padding:0 16px 18px"><p class="m-bodyM m-v" style="margin:0 0 10px">6 drafts. Nothing is added until you keep it. <span class="m-ai">AI</span></p>${S.list(CARDS.slice(0, 4).map((c) => ({ title: c.front, sub: c.back, toggle: true })))}<div class="sd-hb">${S.btn('Keep 4 cards', { onClick: 'keepDrafts' })}${S.btn('Discard', { kind: 'text', onClick: 'closeOv' })}</div></div>` });
  const timer = R.modal({ icon: 'timer', title: 'Study timer', text: 'Focus for 25 minutes, then a 5 minute break. Android shows the time left in a notification.', body: '<div class="sd-big no-tr" translate="no" style="text-align:center">25:00</div>', actions: [{ label: 'Cancel', onClick: 'closeOv' }, { label: 'Start', onClick: 'timerGo' }] });
  const syntax = R.sheet(dev, { title: 'Card syntax in notes', onDismiss: 'closeOv', w: 420, body: `<div style="padding:0 16px 18px"><pre class="sd-code no-tr" translate="no" dir="ltr">What adds to an alkene? :: H⁺ first
Electron-pair donor ::: Nucleophile
A carbocation is more stable with more &#123;&#123;c1::alkyl groups&#125;&#125;.</pre><p class="m-bodyS m-v">Cards stay in your note as plain text; Study finds them.</p></div>` });
  const remind = R.modal({ icon: 'notifications', title: 'Daily reminder', text: 'A reminder at 8:00 when cards are due. Android asks once whether Inkstead may send notifications.', actions: [{ label: 'Not now', onClick: 'closeOv' }, { label: 'Continue', onClick: 'askNotif' }] });
  return `${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.rvmore', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${rvMore}`)}${when('ovIs.opts', opts)}${when('ovIs.edit', edit)}${when('ovIs.ai', ai)}${when('ovIs.timer', timer)}${when('ovIs.syntax', syntax)}${when('ovIs.remind', remind)}`;
}

const CSS = `
.sd-main{position:absolute;overflow:hidden}
.sd-scroll{position:absolute;inset:0;overflow:auto;scrollbar-width:none}
.sd-body{padding:4px 16px 120px;display:flex;flex-direction:column;gap:14px}
.rd[data-dev=tablet] .sd-body,.rd[data-dev=tabletP] .sd-body{padding:4px 28px 40px}
.sd-grid{display:grid;grid-template-columns:1.35fr 1fr;gap:18px;align-items:start}.sd-col{display:flex;flex-direction:column;gap:14px}
.sd-hero{padding:20px 22px;position:relative}.sd-hh{margin:6px 0 4px;max-width:calc(100% - 96px)}.rd[data-dev=phone] .sd-hh{max-width:none}
.sd-hb{display:flex;gap:10px;flex-wrap:wrap;margin-top:16px}
.sd-ring{position:absolute;inset-inline-end:22px;top:22px;width:76px;height:76px;display:flex;flex-direction:column;align-items:center;justify-content:center}.sd-ring svg{position:absolute;inset:0}.sd-ring b{font-size:20px;line-height:22px;position:relative}.sd-ring small{position:relative;margin-top:2px;font-size:10px;line-height:13px;color:var(--m-onv)}
.sd-facts{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.sd-fact{padding:14px 16px;display:flex;flex-direction:column;gap:2px}.sd-fact b{font-size:20px;line-height:26px;font-weight:600}.sd-fact small{font-size:13px;color:var(--m-onv)}
.sd-tools{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.rd[data-dev=tablet] .sd-tools{grid-template-columns:repeat(4,1fr)}
.sd-tool{display:flex;flex-direction:column;align-items:flex-start;gap:4px;padding:14px;border:0;text-align:start;cursor:pointer;color:var(--m-on);font:inherit}
.sd-tool b{font-size:14px;line-height:19px;font-weight:600;display:flex;gap:6px;align-items:center;flex-wrap:wrap}.sd-tool small{font-size:12px;line-height:16px;color:var(--m-onv)}
.sd-ti{display:grid;place-items:center;width:36px;height:36px;border-radius:12px;background:var(--m-ter);color:#fff;margin-bottom:4px}
.an[data-eink=on] .sd-ti{background:var(--m-s3)!important;color:var(--m-on)!important}
.sd-heatc{padding:14px 16px;display:flex;flex-direction:column;gap:10px;overflow:hidden}
.sd-heatc .heat i{background:var(--m-s4)}
.sd-heatc .heat .l1{background:color-mix(in srgb,var(--m-p) 28%,transparent)}.sd-heatc .heat .l2{background:color-mix(in srgb,var(--m-p) 50%,transparent)}.sd-heatc .heat .l3{background:color-mix(in srgb,var(--m-p) 74%,transparent)}.sd-heatc .heat .l4{background:var(--m-p)}
.sd-row{display:flex;align-items:center;gap:8px}
.sd-fc{display:flex;align-items:flex-end;gap:10px;height:120px;padding-top:6px}.sd-fc>div{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:flex-end;gap:4px;height:100%;font-size:12px;color:var(--m-onv)}
.sd-fc i{display:block;width:100%;max-width:34px;border-radius:8px 8px 4px 4px;background:var(--m-sc)}.sd-fc i.on{background:var(--m-p)}
.sd-over{position:absolute;inset:0;z-index:5}
.sd-rv{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;background:var(--m-s)}
.sd-rv>.m-tab{align-self:stretch}
.sd-prog{padding:4px 0 12px}
.sd-card.mo-leave{animation:sd-leave 220ms cubic-bezier(.3,0,.8,.15) forwards}
.sd-card.mo-leave.back{animation-name:sd-leaveb}
@keyframes sd-leave{to{transform:translateX(40%) rotate(4deg);opacity:0}}
@keyframes sd-leaveb{to{transform:translateY(24px) scale(.94);opacity:0}}
.lm[dir=rtl] .sd-card.mo-leave:not(.back){animation-name:sd-leaver}
@keyframes sd-leaver{to{transform:translateX(-40%) rotate(-4deg);opacity:0}}
.an[data-motion=reduced] .sd-card.mo-leave{animation:m-fade 150ms linear reverse forwards}
.an[data-eink=on] .sd-card.mo-leave{animation:none}
.sd-card{width:min(640px,calc(100% - 32px));min-height:280px;padding:22px 24px;display:flex;flex-direction:column;gap:10px}
.sd-q{font-size:24px;line-height:32px;font-weight:500}
/* Tablet: the card question is the hero, display size as on iPad */
.rd:not([data-dev=phone]) .sd-card{min-height:360px;padding:28px 28px 32px;border-radius:28px}.rd:not([data-dev=phone]) .sd-q{font-size:34px;line-height:42px;font-weight:700;letter-spacing:-.4px;margin-top:auto}.rd:not([data-dev=phone]) .sd-card>.sd-q:last-child{margin-bottom:auto}.sd-a{font-size:20px;line-height:28px;color:var(--m-on)}.sd-sep{height:1px;background:var(--m-olv);margin:6px 0}
.sd-act{display:flex;flex-direction:column;align-items:center;gap:6px;margin-top:auto;padding-bottom:110px}
.rd[data-dev=tablet] .sd-act,.rd[data-dev=tabletP] .sd-act{padding-bottom:40px}
.sd-rate{display:grid;grid-template-columns:repeat(4,1fr);gap:8px;width:min(640px,calc(100% - 32px));margin-top:auto;padding-bottom:110px}
.rd[data-dev=tablet] .sd-rate,.rd[data-dev=tabletP] .sd-rate{padding-bottom:40px}
.sd-rb{display:flex;flex-direction:column;align-items:center;gap:2px;min-height:64px;border:0;border-radius:20px;cursor:pointer;font:inherit;color:var(--m-on);background:var(--m-s3)}
.sd-rb b{font-size:15px;font-weight:600}.sd-rb small{font-size:12px;color:var(--m-onv)}
.sd-rb.again{background:color-mix(in srgb,var(--m-err) 16%,var(--m-s1))}.sd-rb.good{background:var(--m-pc);color:var(--m-onpc)}.sd-rb.easy{background:color-mix(in srgb,#2E9D5B 18%,var(--m-s1))}
.sd-done{position:absolute;inset:0;overflow:auto;padding:48px 16px}
.sd-stats{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:14px}
.sd-sc{padding:14px 16px;display:flex;flex-direction:column;gap:6px}
.sd-bars{display:flex;align-items:flex-end;gap:3px;height:110px;margin-top:8px}.sd-bars i{flex:1;border-radius:4px 4px 2px 2px;background:var(--m-p);min-height:2px}.sd-bars.alt i{background:var(--m-tt)}
.sd-big{font-size:44px;line-height:52px;font-weight:500;color:var(--m-p)}
.sd-qn{display:grid;place-items:center;width:32px;height:32px;border-radius:50%;background:var(--m-s4);font-weight:600}
.sd-code{white-space:pre-wrap;font:13px/20px ui-monospace,monospace;background:var(--m-s3);padding:12px 14px;border-radius:12px;margin:0 0 10px}
.rp-field{display:flex;flex-direction:column;align-items:stretch;gap:2px;border:1px solid var(--m-ol);border-radius:8px;padding:6px 14px 8px;text-align:start}
.rp-field span{font-size:12px;color:var(--m-p)}.rp-field input{border:0;outline:0;background:none;color:var(--m-on);font:inherit;font-size:16px}
.lm[data-eink=on] .sd-rb{border:2px solid #000;background:#fff}
`;

class StudyAndroid {
  get OVS() { return ['more', 'rvmore', 'opts', 'edit', 'ai', 'timer', 'syntax', 'remind']; }
  get SCRS() { return ['home', 'review', 'done', 'stats', 'quiz']; }
  get CARDS() { return __CARDS__; }
  onGrant(k) { if (k === 'notif') this.toastShow('Reminder set for 8:00 when cards are due'); }
  vals(b) {
    const s = this.state; const st = this.rdState; const scr = s.scr || 'home';
    const i = s.ci || 0; const c = this.CARDS[i % this.CARDS.length];
    // Card deck (kit/motion.js): the rated card leaves first (Again back under the deck toward the start, the others
    // toward the end), then the next card comes up from behind ([data-deck]). One thing moves at a time.
    const rate = (k) => () => { if (s.leaving) return; const n = i + 1; const next = () => { if (n >= 6) this.setState({ scr: 'done', ci: 0, shown: false, last: k, leaving: null }); else this.setState({ ci: n, shown: false, last: k, prev: i, leaving: null }); };
      this.setState({ leaving: k }); clearTimeout(this._lvT); this._lvT = setTimeout(next, 220); };
    const four = s.four !== false;
    return Object.assign(this.rdVals(), {
      scrIs: this.is(this.SCRS, scr), navShown: scr === 'home' || scr === 'stats', mainInset: (scr === 'home' || scr === 'stats') ? { phone: 'inset-block:32px 100px;inset-inline:0', tablet: 'inset-block:32px 0;inset-inline:296px 0', tabletP: 'inset-block:32px 0;inset-inline:96px 0' }[s.dev] : 'inset:32px 0 0 0',
      st: { none: st === 'Nothing due', empty: st === 'No decks yet' },
      startReview: () => this.setState({ scr: 'review', ci: 0, shown: false, st: 'Study', ov: null }), endReview: () => this.setState({ scr: 'home' }),
      goHome: () => this.setState({ scr: 'home', ov: null }), goStats: () => this.setState({ scr: 'stats', ov: null }), openQuiz: () => this.setState({ scr: 'quiz', ov: null, st: 'Study' }),
      cardN: String(i + 1), leaveCls: s.leaving ? (s.leaving === 'again' ? 'mo-leave back' : 'mo-leave') : (s.shown ? 'mo-flip' : ''), leftMin: String(Math.max(1, 9 - i)), srcLine: 'From Lecture 9 — Alkenes, page 2', q: c.front, a: c.back,
      shown: !!s.shown, notShown: !s.shown, showAns: () => this.setState({ shown: true }),
      iv: { i0: c.iv[0], i1: c.iv[1], i2: c.iv[2], i3: c.iv[3] }, rate: { again: rate('again'), hard: rate('hard'), good: rate('good'), easy: rate('easy') },
      undoRate: () => { if (s.prev != null) this.setState({ ci: s.prev, shown: true, prev: null }); this.toastShow('Answer undone'); },
      starC: (s.star || {})[i] ? 'on' : '', starCard: () => { const sm = Object.assign({}, s.star); sm[i] = !sm[i]; this.setState({ star: sm }); },
      openMore: this.open('more'), openRvMore: this.open('rvmore'), openOpts: this.open('opts'), openEdit: this.open('edit'), aiCards: this.open('ai'), openTimer: this.open('timer'), openSyntax: this.open('syntax'), remindOn: this.open('remind'),
      openDeck: this.open('opts'), newDeck: this.toastH('New deck: name it, then add cards'), newCard: this.open('edit'), fromHand: this.toastH('Lasso a question in a notebook, then Make card'),
      bury: this.toastH('Buried until tomorrow'), suspend: this.toastH('Card suspended'), source: this.toastH('Opens Lecture 9 — Alkenes, page 2'), listen: this.toastH('Reading the card aloud'),
      browse: this.toastH('128 cards'), importDeck: () => this.setState({ ov: null, pick: 'open' }), pickDone: () => { this.setState({ pick: null }); this.toastShow('Deck imported'); }, backlog: this.toastH('Backlog: 0 overdue cards'),
      psC: this.cls(['p0', 'p1', 'p2'], 'p' + (s.ps == null ? 1 : s.ps)), psSet: { p0: this.on({ ps: 0 }), p1: this.on({ ps: 1 }), p2: this.on({ ps: 2 }) }, retName: ['85 %', '90 %', '95 %'][s.ps == null ? 1 : s.ps],
      fourC: four ? 'on' : '', fourFlip: () => this.setState({ four: !four }), optimize: this.toastH('Parameters optimized from 4,210 reviews'), resetDeck: this.toastH('Reset needs a second tap to confirm'),
      saveCard: this.toastH('Card saved'), keepDrafts: this.toastH('4 cards added to Organic chemistry'), timerGo: this.toastH('Timer started · 25:00'),
      askNotif: () => this.setState({ ov: null, perm: 'notif' }), quizRight: this.toastH('Right. A peroxyacid such as mCPBA.'), quizWrong: this.toastH('Not quite. Try again.'),
    });
  }
}

const KEYS = [['Review', [['Show answer', 'Space'], ['Again', '1'], ['Hard', '2'], ['Good', '3'], ['Easy', '4'], ['Undo', 'Ctrl+Z'], ['Edit card', 'E']]], ['Study', [['Start studying', 'Ctrl+Enter'], ['Statistics', 'Ctrl+Shift+S'], ['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  R.board({ dev, area: 'Study', body: body(dev), overlays: overlays(dev), logic: R.classSrc(StudyAndroid).replace('__CARDS__', JSON.stringify(CARDS)), state: { scr: 'home', dev },
    states: ['Study', 'Nothing due', 'No decks yet'], extraCss: A.CSS.split('\n').filter((l) => /^\.heat/.test(l)).join('\n') + CSS, keys: KEYS, picker: { kind: 'pdf', filter: 'Decks (.apkg, .csv)' } });
}
R.cover('Study', [
  { capability: 'Study home: cards waiting, streak, daily goal, heat strip, decks', core: 'study', board: 'Study', state: 'Study', how: 'Study place (nav bar / rail / drawer)' },
  { capability: 'Deck list and deck view with card states', core: 'study', board: 'Study', state: 'Study', how: 'Decks list › deck options; Statistics › Card states' },
  { capability: 'Review session: Show answer, Again / Hard / Good / Easy with FSRS intervals, undo, star, bury, suspend', core: 'study', board: 'Study', state: 'Review', how: 'Start studying' },
  { capability: 'Session complete summary', core: 'study', board: 'Study', state: 'Done', how: 'After six answers' },
  { capability: 'Card editor: question and answer as text or handwriting, card types, deck', core: 'study', board: 'Study', state: 'Review', how: 'Review › Edit card; Study › New card' },
  { capability: 'Deck options: FSRS presets, retention, limits, steps, order, 2 or 4 buttons, optimize, reset', core: 'study', board: 'Study', state: 'Study', how: 'Tap a deck; More › Deck options' },
  { capability: 'Statistics: reviews a day, retention, forecast, card states, streak', core: 'study', board: 'Study', state: 'Stats', how: 'Statistics' },
  { capability: 'Stability and difficulty histograms (FSRS)', core: 'study (stats)', board: 'Study', state: 'Stats', how: 'Statistics' },
  { capability: 'Quiz results history', core: 'study (quiz history)', board: 'Study', state: 'Stats', how: 'Statistics › Quiz results' },
  { capability: 'Quiz, cards from handwriting, study timer, make cards with AI', core: 'study, ai', board: 'Study', state: 'Study', how: 'Tool cards on Study home' },
  { capability: 'Quiz from a note with AI: prepare a draft, save the draft (prepare_quiz, save_quiz_draft)', core: 'ai, study', board: 'Study', state: 'Study', how: 'Make cards from a note sheet (drafts, Keep)' },
  { capability: 'Daily reminder with the Android notification permission', core: 'study (Android shell)', board: 'Study', state: 'Nothing due', how: 'More › Daily reminder › system dialog' },
  { capability: 'Card syntax in notes and backlog', core: 'study', board: 'Study', state: 'Study', how: 'More › Card syntax in notes; Backlog' },
]);
