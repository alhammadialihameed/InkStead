// AI (always labelled AI, can be turned off): ask about your notes with source chips and "Not in your
// notes", new chat, save chat; summarize sheet (format, scope, language, progress, stop, insert); note
// views (12 built-ins, keep up to date); make cards; Listen with two voices; ask during a recording;
// external-engine consent sheet (exact text, passages with checkboxes, token estimate, consent modes);
// exclusions by tag and folder; AI log; AI off and organization-managed off states.
'use strict';
const L = require('./lib');
const GL = require('./glows');
const { S, C, icon, btn } = L;

const VIEWS = ['Summary', 'Key points', 'Outline', 'Questions to test yourself', 'Glossary', 'Timeline', 'Action items', 'Formulas', 'Explain simply', 'Pros and cons', 'Mind map', 'Study guide'];
const QS = [
  ['q1', 'What did Lecture 14 say about entropy?'],
  ['q2', 'When is the thermodynamics exam?'],
  ['q3', 'What is my favourite pizza?'],
];

function build(device) {
  const A = L.area(device); const P = A.ipad; const me = P ? 'iPad' : 'iPhone';
  A.home = 'home';
  A.h('closeAll', { menu: null, sheet: null, alert: null });
  const go = (id, extra) => P ? A.x(Object.assign({ view: id, menu: null }, extra || {})) : A.x(Object.assign({ $push: id, menu: null }, extra || {}));
  const ai = L.aiBadge();
  const tog = (key, title, sub) => { const h = A.h('t_' + key, { $toggle: key }); return `<label class="row" for="sw-${key}"><span class="row-main"><span class="row-title">${title}</span>${sub ? `<span class="row-sub" style="white-space:normal">${sub}</span>` : ''}</span><input id="sw-${key}" type="checkbox" class="switch" checked="{{ S.${key} }}" onChange="{{ ${h} }}"></label>`; };
  const src = (n, ref, k) => `<a class="pl-src" href="${A.href('Library')}"><b>${ref}</b>${icon(k, 13)}${n}</a>`;
  const engineChip = `<button class="chip chip-s" onClick="{{ ${A.x({ menu: 'engine' })} }}">${icon('sparkle', 14)}{{ engLabel }}${icon('chevDown', 12, { sw: 2.4 })}</button>`;

  // ---- home ----
  const TOOLS = [['ask', 'Ask about your notes', 'ask', 'Answers only from your notes, with sources'], ['sum', 'Summarize', 'summarize', 'A page, a note or a selection'], ['views', 'Note views', 'sparkle', '12 ways to see a note'], ['cards', 'Make cards', 'study', 'Questions for Study from a note'], ['listen', 'Listen', 'waveform', 'Two voices talk through a note'], ['rec', 'Ask during a recording', 'mic', 'While a lecture is recorded']];
  // The AI intro card is the screen's hero. Its light is the aurora from the glow family (owner round 3):
  // tint and violet drift past each other and three sparks twinkle. Violet is kept for AI only.
  const onHome = `<div class="pl-card card-shadow gl-host" style="padding:${P ? '20px 24px 22px' : '18px 18px 20px'}">${GL.M.aurora()}<div style="display:flex;align-items:center;justify-content:space-between;gap:12px"><span class="t-over sec" style="display:flex;align-items:center;gap:8px">AI in Inkstead ${ai}</span>${engineChip}</div><div style="font:700 ${P ? 23 : 20}px/${P ? 29 : 25}px Inter;letter-spacing:-.5px;margin-top:6px">Ask about your notes</div><div class="sec" style="font:500 13.5px/18px Inter;margin-top:4px">{{ engLine }}</div><div style="display:flex;gap:10px;margin-top:16px;flex-wrap:wrap">${btn('Ask', { kind: 'filled', l: P, icon: 'sparkle', onClick: go('ask') })}${btn('Summarize a note', { l: P, icon: 'summarize', onClick: A.x({ sheet: 'sum', sstep: 'opts' }) })}</div></div>
<div style="display:grid;grid-template-columns:repeat(${P ? 3 : 2},1fr);gap:10px;margin-top:14px">${TOOLS.map(([id, n, i, s]) => `<button class="pl-choice anim-stagger" onClick="{{ ${id === 'sum' ? A.x({ sheet: 'sum', sstep: 'opts' }) : go(id)} }}" style="flex-direction:column;align-items:flex-start;gap:8px;padding:14px;min-height:${P ? 128 : 120}px"><span class="pl-ic" style="width:40px;height:40px;background:var(--ai-soft);color:var(--ai)">${icon(i, 20)}</span><b style="font:600 15px Inter">${n}</b><span class="sec t-caption" style="line-height:15px">${s}</span></button>`).join('')}</div>
${L.label('Privacy', { pad: '24px 18px 7px' })}<div class="list">${S.listRow({ icon: 'eyeOff', iconBg: '#1B2547', title: 'Never sent to AI', sub: '#private, #health · Journal folder', chevron: true, onClick: go('excl') })}${S.listRow({ icon: 'history', iconBg: '#8B8D98', title: 'AI log', sub: '{{ logSub }}', chevron: true, onClick: go('log') })}${S.listRow({ icon: 'gear', iconBg: '#8B8D98', title: 'AI settings', chevron: true, href: A.href('Settings') })}</div>
${L.foot('AI answers can be wrong. Each answer shows the notes it used, so you can check.')}`;
  const offState = `<div class="pl-card" style="padding:34px 24px;text-align:center"><span class="pl-ic" style="width:60px;height:60px;border-radius:18px;margin:0 auto;background:var(--fill);color:var(--label3)">${icon('sparkle', 30)}</span><div style="font:700 21px Inter;margin-top:12px">AI is off</div><div class="sec t-subhead" style="margin:6px auto 16px;max-width:440px">No AI buttons appear anywhere. Search, study, tasks and handwriting recognition work the same without it.</div>${btn('Turn on AI', { kind: 'filled', onClick: A.x({ aiState: 'on', $toast: 'AI is on · runs on this ' + me }) })}</div>`;
  const managed = `<div class="pl-card" style="padding:34px 24px;text-align:center"><span class="pl-ic" style="width:60px;height:60px;border-radius:18px;margin:0 auto;background:var(--fill);color:var(--label3)">${icon('shield', 30)}</span><div style="font:700 21px Inter;margin-top:12px">AI is turned off by Riverside University</div><div class="sec t-subhead" style="margin:6px auto 0;max-width:460px">Your organization manages this ${me} and does not allow AI features. Ask your IT team if you need them. Everything else works as usual.</div></div>`;
  const preview = `<div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-top:16px"><span class="sec t-caption" style="text-transform:uppercase;letter-spacing:.06em">Prototype · show state</span>${[['on', 'On'], ['off', 'Off'], ['managed', 'Managed off']].map(([k, l]) => L.chip(l, { s: true, on: A.on('aiState', k), onClick: A.x({ aiState: k }) })).join('')}</div>`;
  const home = `<sc-if value="{{ ${A.is('aiState', 'on')} }}" hint-placeholder-val="{{ true }}"><div class="anim-fade">${onHome}</div></sc-if><sc-if value="{{ ${A.is('aiState', 'off')} }}" hint-placeholder-val="{{ false }}"><div class="anim-fade">${offState}</div></sc-if><sc-if value="{{ ${A.is('aiState', 'managed')} }}" hint-placeholder-val="{{ false }}"><div class="anim-fade">${managed}</div></sc-if>${preview}`;

  // ---- ask ----
  const bubbleQ = (t, id) => `<div class="anim-rise" style="order:{{ ORD.${id} }};align-self:flex-end;max-width:78%;background:var(--tint);color:#fff;border-radius:20px 20px 6px 20px;padding:10px 14px;font:400 16px/22px Inter">${t}</div>`;
  const aBox = (id, inner) => `<div class="anim-rise" style="order:{{ ORD.${id} }};align-self:flex-start;max-width:${P ? 84 : 92}%"><div class="pl-card pl-ai" style="padding:14px 16px;border-radius:20px 20px 20px 6px;font:400 16px/24px Inter">${inner}</div></div>`;
  const ans = {
    a1: `<div style="margin-bottom:6px">${ai}</div>Entropy was introduced as a measure of how many arrangements fit what you can observe. Two points from the lecture:<br>· In a reversible process, dS = δQ / T<span class="pl-ref">1</span>.<br>· For an isolated system entropy never goes down; the Carnot cycle is the limit case<span class="pl-ref">2</span>.<div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:10px">${src('Lecture 14, p. 3', '1', 'notebook')}${src('Ch. 3 — Kinetic theory, p. 41', '2', 'pdf')}</div>`,
    a2: `<div style="margin-bottom:6px">${ai}</div>The thermodynamics exam is on <b>Monday 15 December at 9:00</b><span class="pl-ref">1</span>. Your task list has “Revise Carnot cycle” due Friday<span class="pl-ref">2</span>.<div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:10px">${src('calendar.txt', '1', 'calendar')}${src('todo.txt', '2', 'todoTxt')}</div>`,
    a3: `<div style="margin-bottom:6px">${ai}</div><b>Not in your notes.</b> I only answer from your library, and nothing there mentions pizza.<div style="display:flex;gap:8px;margin-top:10px">${btn('Search for “pizza”', { s: true, href: A.href('Search') })}</div>`,
  };
  const chat = `<div class="pl-chat" style="display:flex;flex-direction:column;gap:12px">${QS.map(([id, t]) => `<sc-if value="{{ MS.${id} }}" hint-placeholder-val="{{ false }}">${bubbleQ(t, id)}</sc-if>`).join('')}${['a1', 'a2', 'a3'].map((id) => `<sc-if value="{{ MS.${id} }}" hint-placeholder-val="{{ false }}">${aBox(id, ans[id])}</sc-if>`).join('')}<sc-if value="{{ S.typing }}" hint-placeholder-val="{{ false }}"><div class="pl-card pl-ai anim-fade" style="order:99;align-self:flex-start;padding:12px 16px;border-radius:20px"><span class="pl-typing"><i></i><i></i><i></i></span><span class="sec t-footnote">Reading {{ readingN }} notes on this ${me}…</span></div></sc-if></div>`;
  const emptyChat = `<sc-if value="{{ chatEmpty }}" hint-placeholder-val="{{ true }}"><div class="anim-fade" style="text-align:center;padding:${P ? 30 : 10}px 0 16px"><span class="pl-ic" style="width:56px;height:56px;border-radius:18px;margin:0 auto;background:var(--ai-soft);color:var(--ai)">${icon('ask', 28)}</span><div style="font:700 20px Inter;margin-top:10px">Ask about your notes ${ai}</div><div class="sec t-subhead" style="max-width:420px;margin:4px auto 0">Answers come only from your library and show where they come from.</div></div></sc-if>`;
  const sugg = `<div style="display:flex;gap:8px;flex-wrap:wrap;margin:16px 0 6px">${QS.map(([id, t]) => `<sc-if value="{{ SG.${id} }}" hint-placeholder-val="{{ true }}">${L.chip(t, { s: true, onClick: A.h('ask_' + id, { $call: 'ask_' + id }) })}</sc-if>`).join('')}</div>`;
  const askBar = `<div class="glass" style="position:${P ? 'sticky' : 'sticky'};bottom:${P ? 0 : 96}px;margin-top:14px;border-radius:26px;display:flex;align-items:center;gap:8px;padding:6px 6px 6px 16px;z-index:5">${icon('sparkle', 18, { color: 'var(--ai)' })}<input class="grow" placeholder="Ask about your notes" value="{{ S.q }}" onInput="{{ H.qIn }}" aria-label="Question" style="font:400 16px Inter;height:40px;background:none;border:0;outline:none"><button class="btn btn-filled btn-s" style="width:40px;height:40px;padding:0;border-radius:20px" onClick="{{ H.sendQ }}" aria-label="Send">${icon('chevUp', 18, { sw: 2.4 })}</button></div>
<div style="display:flex;gap:8px;align-items:center;margin-top:10px;flex-wrap:wrap"><span class="sec t-footnote">Scope</span>${L.chip('{{ scopeLabel }}', { s: true, chev: true, onClick: A.x({ menu: 'scope' }) })}${engineChip}</div>`;
  const askR = `<div style="display:flex;gap:8px">${btn('Save chat', { s: true, icon: 'download', onClick: A.x({ $toast: 'Saved as note “Chat: entropy and the exam”' }) })}${btn('New chat', { s: true, icon: 'plus', onClick: A.x({ msgs: [], q: '' }) })}</div>`;
  const ask = `${emptyChat}${chat}${sugg}${askBar}`;

  // ---- note views ----
  const VIEWBODY = {
    0: '<p>The lecture builds entropy from counting microstates, links it to heat with dS = δQ/T, and uses the Carnot cycle to show why no engine beats 1 − Tc/Th.</p>',
    1: '<ul><li>Entropy counts arrangements: S = k ln Ω</li><li>Reversible heat flow: dS = δQ / T</li><li>Isolated systems: ΔS ≥ 0</li><li>Carnot efficiency 1 − Tc/Th is the upper limit</li></ul>',
    2: '<ol><li>Microstates and macrostates</li><li>Entropy and heat</li><li>Second law</li><li>Carnot cycle<ol><li>Four steps</li><li>Efficiency</li></ol></li></ol>',
    3: '<ol><li>Why can entropy of a system go down while the universe’s goes up?</li><li>Derive the Carnot efficiency from the four steps.</li><li>What is Ω for two coins?</li></ol>',
  };
  const views = `<div style="display:grid;grid-template-columns:${P ? '260px 1fr' : '1fr'};gap:14px"><div class="list" style="align-self:start">${VIEWS.map((v, i) => `<button class="row {{ ${A.on('vsel', i)} }}" onClick="{{ ${A.x({ vsel: i })} }}" style="min-height:44px"><span class="row-main"><span class="row-title" style="font-size:15px">${v}</span></span>${i < 2 ? `<span style="color:var(--success);display:flex" aria-label="Kept up to date">${icon('sync', 15)}</span>` : ''}</button>`).join('')}</div>
<div class="pl-card pl-ai" style="padding:18px 20px;align-self:start;order:${P ? 0 : -1}"><div style="display:flex;align-items:center;gap:8px;margin-bottom:6px">${ai}<span class="sec t-footnote grow">{{ vName }} · Lecture 14 — Thermodynamics</span></div><div class="md-body" style="font:400 16px/25px 'Source Serif 4',serif">${Object.entries(VIEWBODY).map(([i, b]) => `<sc-if value="{{ ${A.is('vsel', +i)} }}" hint-placeholder-val="{{ ${i === '0'} }}"><div class="anim-fade">${b}</div></sc-if>`).join('')}<sc-if value="{{ vOther }}" hint-placeholder-val="{{ false }}"><div class="anim-fade sec">Made on request. Tap Make to create it from the note.<div style="margin-top:10px">${btn('Make', { s: true, kind: 'tinted', icon: 'sparkle', onClick: A.x({ $toast: 'View made · saved next to the note' }) })}</div></div></sc-if></div>
<div class="list" style="margin-top:14px;box-shadow:none;background:var(--bg2)">${tog('keepFresh', 'Keep up to date', 'Remade after the note changes, on this ' + me + ', while charging.')}</div></div></div>`;

  // ---- cards ----
  const CARDS = [['What does entropy count?', 'The number of microstates Ω that fit the macrostate (S = k ln Ω).'], ['dS for a reversible process?', 'δQ / T'], ['Second law for an isolated system?', 'ΔS ≥ 0'], ['Carnot efficiency?', '1 − Tc / Th'], ['Steps of the Carnot cycle?', 'Isothermal expansion, adiabatic expansion, isothermal compression, adiabatic compression'], ['Unit of entropy?', 'J/K']];
  const cards = `<div class="sec t-subhead" style="margin:-8px 0 12px">From Lecture 14 — Thermodynamics · ${ai} · check each card before adding.</div><div class="list">${CARDS.map(([q, a], i) => `<label class="row" for="cd${i}" style="align-items:flex-start;padding-top:12px;padding-bottom:12px"><input id="cd${i}" type="checkbox" class="pl-cb" checked="{{ CK.c${i} }}" onChange="{{ CT.c${i} }}" aria-label="Keep card"><span class="row-main"><span class="row-title" style="white-space:normal">${q}</span><span class="row-sub" style="white-space:normal">${a}</span></span></label>`).join('')}</div>
<div style="display:flex;gap:10px;align-items:center;margin-top:14px;flex-wrap:wrap">${L.chip('Deck: Thermodynamics', { s: true, chev: true })}<span class="grow"></span>${btn('{{ addLabel }}', { kind: 'filled', onClick: A.x({ $toast: 'Cards added to Thermodynamics · first review tomorrow' }) })}</div>`;

  // ---- listen ----
  const DIALOG = [['Maya', 'So the lecture opens with a strange question: why does a hot cup of tea never get hotter by itself?'], ['Theo', 'And the answer is counting. There are just many more ways for the energy to be spread out.'], ['Maya', 'Which is what entropy measures. S equals k log omega.'], ['Theo', 'Then it gets practical with the Carnot cycle, the best any heat engine can do.']];
  const listen = `<div class="pl-card pl-ai" style="padding:20px"><div style="display:flex;align-items:center;gap:12px">${L.avatar('M', '#8E4EC6', { size: 40 })}${L.avatar('T', '#12A594', { size: 40, style: 'margin-left:-12px' })}<span class="grow"><b style="font:700 17px Inter;display:block">Lecture 14, talked through</b><span class="sec t-footnote">Two AI voices · made on this ${me} · 6 min</span></span>${ai}</div>
<div style="margin:16px 0 8px"><div style="position:relative">${L.waveBars(P ? 64 : 34, P ? 760 : 320, 36)}<div style="position:absolute;left:0;top:0;bottom:0;overflow:hidden;width:{{ lpPct }}%;transition:width 200ms">${L.waveBars(P ? 64 : 34, P ? 760 : 320, 36, { played: 1, on: 'var(--ai)' })}</div></div></div><div style="display:flex;justify-content:space-between" class="num sec t-footnote"><span>{{ lpTime }}</span><span>6:04</span></div>
<div style="display:flex;justify-content:center;align-items:center;gap:18px;margin-top:8px"><button class="gbtn" aria-label="Back 15 seconds">${icon('skipBack', 24)}</button><button class="btn btn-filled" style="width:60px;height:60px;border-radius:30px;padding:0" onClick="{{ ${A.h('lplay', { $call: 'lplay' })} }}" aria-label="Play or pause"><sc-if value="{{ S.playing }}" hint-placeholder-val="{{ false }}">${icon('pause', 26)}</sc-if><sc-if value="{{ notPlaying }}" hint-placeholder-val="{{ true }}">${icon('play', 26)}</sc-if></button><button class="gbtn" aria-label="Forward 15 seconds">${icon('skipFwd', 24)}</button>${L.chip('{{ spLabel }}', { s: true, onClick: A.h('lsp', { $call: 'lsp' }) })}</div></div>
${L.label('Transcript', { pad: '22px 18px 7px' })}<div class="list">${DIALOG.map(([w, t], i) => `<div class="row {{ LN.l${i} }}" style="align-items:flex-start;padding-top:10px;padding-bottom:10px">${L.avatar(w[0], w === 'Maya' ? '#8E4EC6' : '#12A594', { size: 30 })}<span class="row-main"><span class="row-title" style="display:block;font-size:13px;font-weight:600;color:var(--label2)">${w}</span><span style="display:block;font:400 16px/23px Inter">${t}</span></span></div>`).join('')}</div>${L.foot('Voices: Maya and Theo, both local. Change in Settings › Audio and speech.')}`;

  // ---- ask during a recording ----
  const rec = `<div class="pl-card" style="padding:14px 16px;display:flex;align-items:center;gap:12px"><span class="anim-pulse" style="width:12px;height:12px;border-radius:6px;background:var(--danger)"></span><b class="num" style="font:600 16px Inter">Recording {{ recTime }}</b><span class="grow">${L.waveBars(P ? 40 : 14, P ? 420 : 120, 26, { on: true, anim: true })}</span>${btn('Stop', { s: true, kind: 'danger' })}</div>
${L.label('Live transcript', { pad: '20px 18px 7px' })}<div class="pl-card" style="padding:14px 16px;font:400 15px/23px Inter">${C.transcript.map((l) => `<div style="margin-bottom:6px"><span class="num sec" style="font:600 12px Inter;margin-right:8px">${l.t}</span><b style="font-weight:600">${l.who}:</b> ${l.text}</div>`).join('')}<div class="sec">…</div></div>
<sc-if value="{{ S.recA }}" hint-placeholder-val="{{ false }}"><div class="pl-card pl-ai anim-rise" style="padding:14px 16px;margin-top:12px;font:400 16px/24px Inter"><div style="margin-bottom:6px">${ai}</div>Dr. Okafor thinks the drift is <b>thermal</b>: the mount warms up during the first hour, so it is not the laser<span class="pl-ref">00:18</span>.<div style="margin-top:10px">${src('Jump to 00:18', '▶', 'waveform')}</div></div></sc-if>
<div class="glass" style="margin-top:14px;border-radius:26px;display:flex;align-items:center;gap:8px;padding:6px 6px 6px 16px">${icon('sparkle', 18, { color: 'var(--ai)' })}<span class="grow sec" style="font:400 16px Inter">What did she just say about the drift?</span><button class="btn btn-filled btn-s" style="width:40px;height:40px;padding:0;border-radius:20px" onClick="{{ ${A.x({ recA: true })} }}" aria-label="Ask">${icon('chevUp', 18, { sw: 2.4 })}</button></div>${L.foot('Recording keeps going while you ask. Answers use only what was said so far and your notes.')}`;

  // ---- exclusions ----
  const excl = `<div class="sec t-subhead" style="margin:-8px 0 12px;max-width:600px">Notes here are never read by AI and never sent anywhere. They also stay out of Ask, summaries, views and cards.</div>
${L.label('Tags', { pad: '8px 18px 7px' })}<div class="list"><sc-for list="{{ exTags }}" as="t" hint-placeholder-count="2"><div class="row"><span class="row-icon" style="background:#1B2547">${icon('tag', 16, { color: '#fff' })}</span><span class="row-main"><span class="row-title">{{ t.n }}</span><span class="row-sub">{{ t.c }}</span></span><button class="btn btn-plain btn-s" onClick="{{ t.rm }}" aria-label="Remove">Remove</button></div></sc-for>${S.listRow({ title: 'Add a tag…', tint: true, onClick: A.x({ menu: 'addtag' }) })}</div>
${L.label('Folders', { pad: '22px 18px 7px' })}<div class="list">${S.listRow({ icon: 'folder', iconBg: '#8DA67A', title: 'Journal', sub: '31 notes' })}${S.listRow({ title: 'Add a folder…', tint: true, onClick: A.x({ $toast: 'Choose a folder in the list' }) })}</div>
<div class="list" style="margin-top:22px">${tog('localPrivate', 'Local model may read #private', 'Only the model on this ' + me + '. External engines never.')}</div>`;

  // ---- log ----
  const LOG = [['9:38', 'Ask', 'This ' + me, '0', 'Stayed on this ' + me], ['9:12', 'Summary', 'This ' + me, '0', 'Stayed on this ' + me], ['Mon 21:40', 'Ask', 'api.mistral.ai · your key', '1,240', 'Sent · consent: this time'], ['Mon 21:02', 'Cards', 'This ' + me, '0', 'Stayed on this ' + me], ['Sun 18:15', 'Note view', 'studio.local:8080', '3,880', 'Sent · consent: this note']];
  const log = `<div class="list">${LOG.map(([t, f, e, k, s], i) => `<button class="row" onClick="{{ ${A.x({ sheet: 'logd', logi: i })} }}"><span class="row-icon" style="background:${k === '0' ? '#30A46C' : '#E8772E'}">${icon(k === '0' ? (P ? 'ipad' : 'iphone') : 'cloud', 16, { color: '#fff' })}</span><span class="row-main"><span class="row-title">${f} · ${t}</span><span class="row-sub">${s}${k !== '0' ? ' · ' + k + ' tokens' : ''}</span></span><span class="row-chev">${icon('chevRight', 15, { sw: 2.2 })}</span></button>`).join('')}</div>
<div class="list" style="margin-top:18px">${S.listRow({ title: 'Keep the log', value: '30 days' })}${S.listRow({ title: 'Clear the log', danger: true, onClick: A.x({ $toast: 'Log cleared' }) })}</div>${L.foot('The log holds what was sent and where. It stays on this ' + me + '.')}`;

  const SCR = [
    { id: 'home', title: 'AI', first: true, grouped: true, body: home, leadingRoot: P ? undefined : [{ icon: 'back', label: 'Back', href: A.href('Today') }] },
    { id: 'ask', title: 'Ask', back: 'home', short: 'AI', grouped: true, body: ask, right: P ? askR : '', trailing: P ? undefined : [{ icon: 'plus', label: 'New chat', onClick: A.x({ msgs: [], q: '' }) }, { icon: 'download', label: 'Save chat', onClick: A.x({ $toast: 'Saved as note “Chat: entropy and the exam”' }) }] },
    { id: 'views', title: 'Note views', back: 'home', short: 'AI', grouped: true, body: views },
    { id: 'cards', title: 'Make cards', back: 'home', short: 'AI', grouped: true, body: cards },
    { id: 'listen', title: 'Listen', back: 'home', short: 'AI', grouped: true, body: listen },
    { id: 'rec', title: 'Lab meeting', over: 'Recording', back: 'home', short: 'AI', grouped: true, body: rec },
    { id: 'excl', title: 'Never sent to AI', back: 'home', short: 'AI', grouped: true, body: excl, large: P ? undefined : false },
    { id: 'log', title: 'AI log', back: 'home', short: 'AI', grouped: true, body: log },
  ];

  // ---- sheets ----
  const sh = (k, b) => `<sc-if value="{{ ${A.is('sheet', k)} }}" hint-placeholder-val="{{ false }}">${b}</sc-if>`;
  const seg = (key, opts) => S.segmented(opts.map(([v, l]) => ({ label: l, on: A.on(key, v), onClick: A.x({ [key]: v }) })), { small: true });
  const sumSheet = S.sheet({ device, title: 'Summarize', leading: { label: 'Cancel', onClick: A.h('sumCancel', { $call: 'sumStop', sheet: null }) }, onDismiss: 'H.closeAll', width: 600, detent: 'large', height: P ? 640 : undefined,
    body: `<div style="display:flex;align-items:center;gap:8px;padding:0 4px 10px">${ai}<span class="sec t-footnote">Lecture 14 — Thermodynamics · runs on this ${me}</span></div>
<sc-if value="{{ ${A.is('sstep', 'opts')} }}" hint-placeholder-val="{{ true }}"><div class="anim-fade"><div class="list"><div class="row" style="flex-wrap:wrap;gap:8px"><span class="row-title" style="width:90px">Format</span>${seg('sfmt', [['bul', 'Bullets'], ['par', 'Paragraph'], ['out', 'Outline']])}</div><div class="row" style="flex-wrap:wrap;gap:8px"><span class="row-title" style="width:90px">Scope</span>${seg('sscope', [['page', 'This page'], ['note', 'Whole note'], ['sel', 'Selection']])}</div><div class="row" style="flex-wrap:wrap;gap:8px"><span class="row-title" style="width:90px">Length</span>${seg('slen', [['s', 'Short'], ['m', 'Medium'], ['l', 'Long']])}</div>${S.listRow({ title: 'Language', value: '{{ langLabel }}', chevron: true, onClick: A.x({ menu: 'lang' }) })}</div>
<div style="margin-top:16px">${btn('Summarize', { kind: 'filled', wide: true, icon: 'sparkle', onClick: A.h('sumGo', { $call: 'sumGo' }) })}</div></div></sc-if>
<sc-if value="{{ sumShown }}" hint-placeholder-val="{{ false }}"><div class="pl-card pl-ai anim-fade" style="padding:16px 18px;font:400 16px/25px 'Source Serif 4',serif;min-height:160px">{{ sumText }}<sc-if value="{{ ${A.is('sstep', 'run')} }}" hint-placeholder-val="{{ false }}"><span class="anim-pulse" style="display:inline-block;width:8px;height:18px;background:var(--ai);vertical-align:-3px;margin-left:2px;border-radius:2px"></span></sc-if></div>
<sc-if value="{{ ${A.is('sstep', 'run')} }}" hint-placeholder-val="{{ false }}"><div style="display:flex;align-items:center;gap:10px;margin-top:12px"><span class="pl-bar grow"><i style="width:{{ sumPct }}%;transition:width 200ms"></i></span>${btn('Stop', { s: true, onClick: A.h('sumStop', { $call: 'sumStop' }) })}</div></sc-if>
<sc-if value="{{ ${A.is('sstep', 'done')} }}" hint-placeholder-val="{{ false }}"><div style="display:flex;gap:10px;margin-top:14px;flex-wrap:wrap">${btn('Insert at the top', { kind: 'filled', onClick: A.x({ sheet: null, $toast: 'Summary inserted · marked as AI' }) })}${btn('Copy', { onClick: A.x({ $toast: 'Copied' }) })}${btn('Save as note', { onClick: A.x({ sheet: null, $toast: 'Saved as “Lecture 14 — summary”' }) })}${btn('Again', { kind: 'plain', onClick: A.x({ sstep: 'opts' }) })}</div></sc-if></sc-if>` });
  const PASS = [['p1', 'Lecture 14, p. 3', 'Entropy S = k ln Ω counts the microstates that fit what we measure. For reversible heat flow dS = δQ/T.', 412], ['p2', 'Ch. 3 — Kinetic theory, p. 41', 'An isolated system never decreases its entropy; the Carnot cycle reaches the limit 1 − Tc/Th.', 538], ['p3', 'Problem set 6, question 2', 'Show that no engine between 500 K and 300 K can exceed 40% efficiency.', 290]];
  const consent = S.sheet({ device, title: 'Send to an external engine?', leading: { label: 'Cancel', onClick: A.h('cNo', { sheet: null, typing: false, $toast: 'Nothing was sent' }) }, onDismiss: A.x({ sheet: null, typing: false }), width: 640, detent: 'large', height: P ? 640 : undefined,
    body: `<div class="pl-ban warn" style="margin-bottom:12px">${icon('cloud', 18, { color: 'var(--warn)' })}<span>This leaves your ${me}: <b>api.mistral.ai</b>, with your own key. Only the text below is sent.</span></div>
<div class="sec t-footnote" style="padding:0 4px 6px">Question</div><div class="pl-card" style="padding:10px 14px;font:500 14px/20px 'SF Mono',Menlo,monospace;box-shadow:inset 0 0 0 1px var(--sep)">{{ pendingQ }}</div>
<div class="sec t-footnote" style="padding:14px 4px 6px">Passages from your notes</div><div class="list">${PASS.map(([k, n, t]) => `<label class="row" for="ps-${k}" style="align-items:flex-start;padding-top:12px;padding-bottom:12px"><input id="ps-${k}" type="checkbox" class="pl-cb" checked="{{ S.${k} }}" onChange="{{ ${A.h('tp_' + k, { $toggle: k })} }}" aria-label="Send this passage"><span class="row-main"><span class="row-title" style="display:block">${n}</span><span style="display:block;margin-top:2px;font:500 13px/19px 'SF Mono',Menlo,monospace;color:var(--label2);white-space:normal">${t}</span></span></label>`).join('')}</div>
<div class="pl-ban info" style="margin-top:10px">${icon('eyeOff', 18, { color: 'var(--tint)' })}<span>1 passage from a #private note was held back and is not shown or sent.</span></div>
<div class="sec t-footnote" style="padding:14px 4px 6px">Ask me again</div>${S.segmented([['each', 'Every time'], ['chat', 'For this chat'], ['note', 'For these notes']].map(([v, l]) => ({ label: l, on: A.on('cmode', v), onClick: A.x({ cmode: v }) })), { small: true })}
<div style="display:flex;align-items:center;gap:12px;margin-top:16px"><span class="grow sec t-footnote num">{{ tokLine }}</span>${btn('Send', { kind: 'filled', onClick: A.h('cYes', { $call: 'consentYes' }) })}</div>` });
  const logd = S.sheet({ device, title: 'Request', leading: { label: 'Done', onClick: 'H.closeAll' }, onDismiss: 'H.closeAll', width: 580, detent: 'large', height: P ? 560 : undefined,
    body: `<div class="list">${S.listRow({ title: 'When', value: '{{ logWhen }}' })}${S.listRow({ title: 'Engine', value: '{{ logEng }}' })}${S.listRow({ title: 'Tokens sent', value: '{{ logTok }}' })}</div><div class="sec t-footnote" style="padding:14px 4px 6px">Exactly what was sent</div><pre class="pl-card" style="margin:0;padding:14px;font:500 12.5px/19px 'SF Mono',Menlo,monospace;white-space:pre-wrap">{{ logText }}</pre>` });
  const menuAt = (k, items, style) => `<sc-if value="{{ ${A.is('menu', k)} }}" hint-placeholder-val="{{ false }}"><div style="position:absolute;inset:0;z-index:91" onClick="{{ ${A.x({ menu: null })} }}"></div>${S.menu({ items, style: style + ';z-index:92' })}</sc-if>`;
  const engItems = [{ head: 'Runs on' }, { label: 'This ' + me + ' · Qwen 3 4B', check: A.is('engine', 'local'), onClick: A.x({ engine: 'local', menu: null }) }, { label: 'System model', check: A.is('engine', 'system'), onClick: A.x({ engine: 'system', menu: null }) }, { label: 'Mistral · your key', check: A.is('engine', 'key'), onClick: A.x({ engine: 'key', menu: null }) }, { label: 'studio.local · your server', check: A.is('engine', 'server'), onClick: A.x({ engine: 'server', menu: null }) }];
  const engMenu = `<sc-if value="{{ engHome }}" hint-placeholder-val="{{ false }}">${menuAt('engine', engItems, P ? 'right:60px;top:170px' : 'right:16px;top:240px')}</sc-if><sc-if value="{{ engAsk }}" hint-placeholder-val="{{ false }}">${menuAt('engine', engItems, P ? 'left:420px;bottom:110px;--origin:bottom left' : 'left:16px;bottom:150px;--origin:bottom left')}</sc-if>`;
  const scopeMenu = menuAt('scope', [{ head: 'Answer from' }, { label: 'All notes', check: A.is('scope', 'all'), onClick: A.x({ scope: 'all', menu: null }) }, { label: 'Physics 201', check: A.is('scope', 'physics'), onClick: A.x({ scope: 'physics', menu: null }) }, { label: 'This note', check: A.is('scope', 'note'), onClick: A.x({ scope: 'note', menu: null }) }], P ? 'left:330px;bottom:60px' : 'left:16px;bottom:160px');
  const langMenu = menuAt('lang', [{ head: 'Language' }].concat([['same', 'Same as the note'], ['en', 'English'], ['nl', 'Dutch'], ['ar', 'Arabic']].map(([k, n]) => ({ label: n, check: A.is('slang', k), onClick: A.x({ slang: k, menu: null }) }))), P ? 'right:300px;top:330px' : 'right:16px;top:420px');
  const tagMenu = menuAt('addtag', [{ head: 'Add a tag' }].concat(['#finance', '#family', '#draft'].map((t) => ({ label: t, onClick: A.x({ menu: null, $toast: t + ' is never sent to AI' }) }))), P ? 'left:330px;top:300px' : 'left:16px;top:300px');
  const overlay = sh('sum', sumSheet) + sh('consent', consent) + sh('logd', logd) + engMenu + scopeMenu + langMenu + tagMenu;

  const body = P ? L.ipadFrame(A, { active: 'none', grouped: true, mainStyle: 'background:var(--bg2)', top: 70, body: L.screens(A, SCR, { grouped: true }), overlay })
    : L.phoneFrame(A, { body: L.screens(A, SCR, { grouped: true }), overlay });
  const css = GL.CSS + `.pl-chat{min-height:0}.pl-cb{appearance:none;-webkit-appearance:none;width:22px;height:22px;border-radius:7px;box-shadow:inset 0 0 0 1.6px var(--label4);flex-shrink:0;margin-top:1px;position:relative;transition:background-color 160ms}.pl-cb:checked{background:var(--tint);box-shadow:none}.pl-cb:checked::after{content:'';position:absolute;left:7px;top:3px;width:6px;height:11px;border:solid #fff;border-width:0 2.4px 2.4px 0;transform:rotate(45deg)}
.pl-lnow{background:var(--ai-soft)!important}`;
  const initial = { view: 'home', aiState: 'on', engine: 'local', scope: 'all', msgs: [], q: '', typing: false, pending: null, cmode: 'each', p1: true, p2: true, p3: false, sentOut: 0,
    sstep: 'opts', sfmt: 'bul', sscope: 'note', slen: 'm', slang: 'same', sumN: 0, vsel: 0, keepFresh: true, cards: [1, 1, 1, 1, 0, 1], lp: 0, playing: false, sp: 1,
    rsec: 760, recA: false, exTags: ['#private', '#health'], localPrivate: false, logi: 0, menu: null, sheet: null, alert: null };
  const SUM = { bul: '• Entropy counts the microstates that fit a macrostate: S = k ln Ω.\n• For reversible heat flow, dS = δQ / T.\n• An isolated system never loses entropy.\n• The Carnot cycle sets the limit 1 − Tc/Th for any heat engine.', par: 'The lecture defines entropy by counting microstates, ties it to heat through dS = δQ/T, states the second law for isolated systems and ends with the Carnot cycle, whose efficiency 1 − Tc/Th no engine can beat.', out: '1. Entropy as counting\n2. Entropy and heat\n3. The second law\n4. Carnot cycle and its limit' };
  return L.build('AI', A, { title: 'AI', state: initial, body, css,
    mount: `this._rt = setInterval(() => this.setState({ rsec: this.state.rsec + 1 }), 1000);`,
    logic: `
  componentWillUnmount() { clearInterval(this._rt); clearInterval(this._lt); clearInterval(this._st); }
  askId(id) { if (this.state.typing) return; const ext = this.state.engine === 'key' || this.state.engine === 'server'; this.setState({ msgs: this.state.msgs.filter((m) => m !== id).concat([id]), q: '', typing: true, pending: id }); if (ext && id !== 'q3') { setTimeout(() => this.setState({ sheet: 'consent' }), 400); return; } this.answer(id); }
  answer(id) { setTimeout(() => this.setState({ typing: false, msgs: this.state.msgs.concat(['a' + id.slice(1)]) }), 1300); }
  ask_q1() { this.askId('q1'); } ask_q2() { this.askId('q2'); } ask_q3() { this.askId('q3'); }
  consentYes() { const id = this.state.pending; this.setState({ sheet: null, sentOut: this.state.sentOut + 1 }); this.answer(id); }
  sumGo() { this.setState({ sstep: 'run', sumN: 0 }); clearInterval(this._st); this._st = setInterval(() => { const n = this.state.sumN + 9; if (n >= 400) { clearInterval(this._st); this.setState({ sumN: 400, sstep: 'done' }); } else this.setState({ sumN: n }); }, 40); }
  sumStop() { clearInterval(this._st); if (this.state.sstep === 'run') this.setState({ sstep: 'done' }); }
  lplay() { const p = !this.state.playing; this.setState({ playing: p }); clearInterval(this._lt); if (p) this._lt = setInterval(() => this.setState({ lp: Math.min(1, this.state.lp + 0.01 * this.state.sp) }), 200); }
  lsp() { const s = [1, 1.25, 1.5, 2]; this.setState({ sp: s[(s.indexOf(this.state.sp) + 1) % 4] }); }
  more(s, base) {
    base.H.qIn = (e) => this.setState({ q: e.target.value });
    base.H.sendQ = () => { const q = (s.q || '').toLowerCase(); if (!q.trim()) return; this.askId(/exam|when|date/.test(q) ? 'q2' : /entropy|lecture|carnot|heat/.test(q) ? 'q1' : 'q3'); };
    const MS = {}, ORD = {}, SG = {}; ['q1', 'q2', 'q3', 'a1', 'a2', 'a3'].forEach((k) => { const i = s.msgs.indexOf(k); MS[k] = i >= 0; ORD[k] = i; }); ['q1', 'q2', 'q3'].forEach((k) => { SG[k] = s.msgs.indexOf(k) < 0; });
    const EN = { local: ['Runs on this ${me} · Qwen 3 4B · nothing leaves it', 'This ${me}'], system: ['Runs on the system model · stays on this ${me}', 'System model'], key: ['Mistral with your key · asks before sending', 'Mistral'], server: ['Your server studio.local · asks before sending', 'Your server'] }[s.engine];
    const VN = ${JSON.stringify(VIEWS)};
    const CK = {}, CT = {}; s.cards.forEach((v, i) => { CK['c' + i] = !!v; CT['c' + i] = () => { const c = this.state.cards.slice(); c[i] = c[i] ? 0 : 1; this.setState({ cards: c }); }; });
    const nc = s.cards.filter(Boolean).length;
    const tok = 64 + (s.p1 ? 412 : 0) + (s.p2 ? 538 : 0) + (s.p3 ? 290 : 0);
    const lpS = Math.round(364 * s.lp); const li = Math.min(3, Math.floor(s.lp * 4));
    const LN = {}; for (let i = 0; i < 4; i++) LN['l' + i] = s.playing && i === li ? 'pl-lnow' : '';
    const SUM = ${JSON.stringify(SUM)}; const full = SUM[s.sfmt];
    const LOGT = ['Question: What did Lecture 14 say about entropy?\\n(stayed on this ${me})', 'Summary of Lecture 14 (stayed on this ${me})', 'Question: What did Lecture 14 say about entropy?\\n\\n[Lecture 14, p. 3]\\nEntropy S = k ln Ω counts the microstates that fit what we measure. For reversible heat flow dS = δQ/T.\\n\\n[Ch. 3, p. 41]\\nAn isolated system never decreases its entropy; the Carnot cycle reaches the limit 1 − Tc/Th.', 'Cards from Lecture 14 (stayed on this ${me})', 'View: Glossary for Studio sketches\\n\\n[Studio sketches, p. 1–4]\\n…'];
    const LOGM = [['Today 9:38', 'This ${me}', '0'], ['Today 9:12', 'This ${me}', '0'], ['Mon 21:40', 'api.mistral.ai · your key', '1,240'], ['Mon 21:02', 'This ${me}', '0'], ['Sun 18:15', 'studio.local:8080', '3,880']][s.logi];
    return { engHome: s.view !== 'ask', engAsk: s.view === 'ask', MS, ORD, SG, chatEmpty: s.msgs.length === 0 && !s.typing, readingN: s.scope === 'note' ? 1 : s.scope === 'physics' ? 14 : 48,
      engLine: EN[0], engLabel: EN[1], engIc: '', scopeLabel: { all: 'All notes', physics: 'Physics 201', note: 'This note' }[s.scope],
      logSub: this._tf('{0} requests · {1} sent outside · kept 30 days', 12 + s.sentOut, 2 + s.sentOut),
      vName: VN[s.vsel], vOther: s.vsel > 3,
      CK, CT, addLabel: nc === 1 ? this._tf('Add 1 card') : this._tf('Add {0} cards', nc),
      tokLine: this._tf('About {0} tokens · {1} of 3 passages', tok.toLocaleString('en'), [s.p1, s.p2, s.p3].filter(Boolean).length),
      lpPct: Math.round(s.lp * 100), lpTime: Math.floor(lpS / 60) + ':' + String(lpS % 60).padStart(2, '0'), notPlaying: !s.playing, spLabel: s.sp + '×', LN,
      recTime: Math.floor(s.rsec / 60) + ':' + String(s.rsec % 60).padStart(2, '0'),
      exTags: s.exTags.map((t) => ({ n: t, c: t === '#private' ? '9 notes' : '3 notes', rm: () => this.setState({ exTags: this.state.exTags.filter((x) => x !== t) }) })),
      langLabel: { same: 'Same as the note', en: 'English', nl: 'Dutch', ar: 'Arabic' }[s.slang],
      sumShown: s.sstep !== 'opts', sumText: full.slice(0, Math.round(full.length * s.sumN / 400)), sumPct: Math.round(s.sumN / 4),
      pendingQ: ({ q1: 'What did Lecture 14 say about entropy?', q2: 'When is the thermodynamics exam?', q3: 'What is my favourite pizza?' })[s.pending] || '', logWhen: LOGM[0], logEng: LOGM[1], logTok: LOGM[2], logText: LOGT[s.logi] };
  }` });
}

const coverage = L.cov([
  ['AI hub clearly labelled AI, engine shown with switcher', 'ai', 'AI'],
  ['Ask about your notes: answers with numbered source chips', 'ai (rag), search', 'Ask > suggestions or type'],
  ['“Not in your notes” answer', 'ai (rag)', 'Ask > “favourite pizza”'],
  ['Ask scope (all notes, folder, this note); new chat; save chat as note', 'ai', 'Ask'],
  ['Summarize sheet: format, scope, length, language, streaming progress, stop, insert / copy / save', 'ai (summarize)', 'AI > Summarize'],
  ['Note views: 12 built-ins with preview, keep up to date', 'ai (views)', 'Note views'],
  ['Make cards from a note: review each, choose deck, add', 'ai, study', 'Make cards'],
  ['Listen: two voices, play/pause, speed, transcript follows', 'ai (tts)', 'Listen'],
  ['Ask during a recording with timestamp source', 'ai, audio, speech', 'Ask during a recording'],
  ['External-engine consent: exact question, passages with checkboxes, held-back private passage, token estimate, consent modes', 'ai (consent)', 'Engine Mistral > ask > consent sheet'],
  ['Exclusions by tag and folder; local model may read #private', 'ai (exclusions)', 'Never sent to AI'],
  ['AI log with exact text sent, engine and tokens; clear; retention', 'ai (log)', 'AI log'],
  ['AI off state (no AI buttons) and turn on', 'ai', 'AI > prototype state Off'],
  ['AI turned off by organization (managed)', 'ai, platform (MDM)', 'AI > prototype state Managed off'],
], 'AI');
module.exports = { build, coverage };
if (require.main === module) { build('ipad'); build('iphone'); }
