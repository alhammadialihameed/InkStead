// SPDX-License-Identifier: GPL-3.0-or-later
// AI (Android; always labelled AI, can be turned off): hero with engine status (glow: aurora), ask about your
// notes with source chips and "Not in your notes", summarize with format and scope, note views, make cards,
// consent sheet for an outside engine (exact text, passages, token estimate), exclusions, AI log, AI off and
// organisation-managed off. On-device engine by default; no Google services.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;

function build(dev) {
  const A = SC.area(dev, 'AI'); A.home = 'home';
  const go = (id) => SC.go(A, id);
  const ai = SC.aiTag();
  const hero = `<div class="m-card hero glow ai-hero"><div class="m-over">AI · on this ${A.phone ? 'phone' : 'tablet'}</div><div class="m-headlineS" style="margin-top:6px">Ask about your notes ${ai}</div><div class="m-bodyM m-v">Answers come from your own notes, with the places they came from. Everything works without AI.</div>
<div class="sc-chips" style="margin-top:14px">${S.btn('Ask', { icon: 'auto_awesome', onClick: go('chat') })}${S.btn('Summarize a note', { kind: 'tonal', onClick: A.h('sum', { sheet: 'sum' }) })}</div></div>`;
  // As on iPhone and iPad: the six AI tools as a grid of cards (two columns on phone, three on tablet), privacy rows below.
  const tool = ([icon, title, sub, click]) => `<button class="m-card ai-tool" onClick="{{ ${click} }}"><span class="ai-tic">${S.ms(icon, 22)}</span><b class="m-titleM">${title}</b><span class="m-bodyS m-v">${sub}</span></button>`;
  const grid = `<div class="ai-grid">${[['question_answer', 'Ask about your notes', 'Answers only from your notes, with sources', go('chat')], ['summarize', 'Summarize', 'A page, a note or a selection', A.h('sum', { sheet: 'sum' })], ['view_agenda', 'Note views', '12 ways to see a note', go('views')], ['style', 'Make cards', 'Questions for Study from a note', A.x({ $toast: 'Made 6 cards. Review them in Study.' })], ['headphones', 'Listen', 'Two voices talk through a note', A.toast('Opens Listen')], ['mic', 'Ask during a recording', 'While a lecture is recorded', A.toast('Opens Voice')]].map(tool).join('')}</div>`;
  const phoneTools = `${grid}${SC.label('Privacy')}${S.list([['block', 'Leave out of AI', 'Tag #private, folder Journal', 'excl'], ['receipt_long', 'AI log', 'Every request, with its exact text', 'log']].map(([icon, title, sub, id]) => ({ icon, iconBg: id === 'excl' ? '#1B2547' : '#8B8D98', iconC: '#fff', title, sub, chevron: true, onClick: go(id) })))}`;
  const home = A.phone ? `${hero}<div style="height:12px"></div>${phoneTools}${SC.sec('Engine')}${S.list([{ icon: 'memory', title: 'On this device', sub: 'Small model, 1.1 GB · works offline', value: 'In use' }, { icon: 'cloud', title: 'Outside engine', sub: 'Only after you see the exact text and say yes', chevron: true, onClick: A.x({ sheet: 'consent' }) }])}` : `${hero}<div style="height:16px"></div>${phoneTools}${SC.sec('Engine')}${S.list([{ icon: 'memory', iconBg: '#30A46C', iconC: '#fff', title: 'On this device', sub: 'Small model, 1.1 GB · works offline', value: 'In use' }, { icon: 'cloud', iconBg: '#E8772E', iconC: '#fff', title: 'Outside engine', sub: 'Only after you see the exact text and say yes', chevron: true, onClick: A.x({ sheet: 'consent' }) }])}`;
  const chat = `<div class="ai-chat"><div class="ai-me">What did Okafor say about the trap calibration?</div>
<div class="ai-bot"><div class="m-bodyL">Calibrate the trap stiffness before each session, using the power spectrum of a bead at rest <span class="ai-ref">1</span>. Repeat when the laser warms up past 20 minutes <span class="ai-ref">2</span>.</div><div class="sc-chips" style="margin-top:10px">${S.chip('Lab meeting 3 Dec · 12:40', { kind: 'assist', icon: 'graphic_eq', onClick: A.toast('Opens Lab meeting at 12:40') })}${S.chip('Lab book · page 4', { kind: 'assist', icon: 'menu_book', onClick: A.toast('Opens Lab book page 4') })}</div><div class="m-bodyS m-v" style="margin-top:8px">${ai} On this device · 2 sources</div></div>
<div class="ai-me">And the budget for the new mount?</div>
<div class="ai-bot"><div class="m-bodyL"><b>Not in your notes.</b> I found nothing about a budget for the mount.</div><div class="sc-chips" style="margin-top:10px">${S.chip('Search everything for “mount”', { kind: 'assist', icon: 'search', onClick: A.toast('Opens Search') })}</div></div></div>
<div class="ai-input"><input class="sc-in" style="border-radius:28px;height:52px;flex:1" placeholder="Ask about your notes" aria-label="Ask about your notes">${S.ib('send', 'Send', { cls: 'filled', onClick: A.toast('Asking…') })}</div>`;
  const views = `<div class="sc-chips">${['Summary', 'Key terms', 'Questions', 'Outline', 'Timeline', 'Action items', 'Formulas', 'People', 'Decisions', 'Open questions', 'Glossary', 'Study guide'].map((v, i) => S.chip(v, { on: i === 0 ? true : undefined })).join('')}</div><div class="m-card" style="padding:16px 18px;margin-top:14px"><div class="sc-row"><b class="m-titleM sc-grow">Summary · Lecture 14</b>${ai}</div><ul class="m-bodyL" style="margin:8px 0 0;padding-inline-start:20px"><li>The Carnot cycle bounds every heat engine.</li><li>Efficiency depends only on the reservoir temperatures.</li><li>Real engines lose to friction and finite-time transfer.</li></ul><div class="sc-row" style="margin-top:10px">${S.sw(true, null, 'Keep up to date')}<span class="m-bodyM">Keep up to date</span></div></div>`;
  const excl = S.list([{ icon: 'sell', title: '#private', sub: 'Tag and its children', trail: S.ib('close', 'Remove') }, { icon: 'folder', title: 'Journal', sub: 'Folder', trail: S.ib('close', 'Remove') }, { icon: 'add', title: 'Add a tag or folder' }]);
  const log = S.list([{ icon: 'memory', title: 'Ask · 9:38', sub: 'On this device · 2 passages · 412 tokens', chevron: true }, { icon: 'memory', title: 'Summary · Lecture 14 · 9:20', sub: 'On this device · 1 note', chevron: true }, { icon: 'cloud', title: 'Ask · Mon 16:02', sub: 'Outside engine · you approved 3 passages', chevron: true }]);
  const screens = SC.screens(A, [{ id: 'home', first: true, lead: S.ib('arrow_back', 'Back', { onClick: A.toast('Opens Today') }), title: 'AI', body: home }, { id: 'chat', back: 'home', title: 'Ask about your notes', body: chat, actions: [{ icon: 'add_comment', label: 'New chat', onClick: A.toast('New chat') }, { icon: 'bookmark_add', label: 'Save chat as a note', onClick: A.toast('Saved as a note in Inbox') }] }, { id: 'views', back: 'home', title: 'Note views', body: views }, { id: 'excl', back: 'home', title: 'Leave out of AI', body: excl }, { id: 'log', back: 'home', title: 'AI log', body: log }]);
  const content = SC.stateSwitch(A, { normal: screens,
    empty: SC.emptyBlock({ icon: 'auto_awesome', title: 'AI is off', body: 'Inkstead works fully without it. Turn it on to ask about your notes and make summaries, on this device.', actions: [{ label: 'Turn on AI', onClick: A.x({ st: 'normal', $toast: 'AI on, on this device' }) }] }),
    loading: `${SC.loadingBlock('Downloading the on-device model')}<div style="display:flex;justify-content:center">${S.wavy(0.34, 240, { id: 'ai', label: 'Downloading' })}</div><p class="m-bodyS m-v" style="text-align:center">380 MB of 1.1 GB · over Wi-Fi</p>`,
    error: SC.emptyBlock({ icon: 'memory', tone: 'err', title: 'Not enough memory for the model', body: 'This phone has 4 GB of RAM; the on-device model needs 6 GB. You can use an outside engine with consent, or leave AI off.', actions: [{ label: 'Set up an outside engine', onClick: A.x({ st: 'normal', sheet: 'consent' }) }, { label: 'Leave AI off', onClick: A.x({ st: 'empty' }) }] }),
    offline: SC.banner('cloud_off', 'Offline. The on-device engine still works; outside engines wait.', { tone: 'mute' }),
    denied: SC.emptyBlock({ icon: 'admin_panel_settings', tone: 'mute', title: 'AI is turned off by your organisation', body: 'Your work profile does not allow AI features. Everything else works as usual.' }) });
  const overlay = `${SC.sheet(A, { key: 'sum', title: 'Summarize Lecture 14', body: `<div class="sc-lab" style="padding-inline:0">Format</div>${S.bgroup([{ label: 'Bullets', on: true }, { label: 'Paragraph' }, { label: 'Outline' }], { connected: true })}<div class="sc-lab" style="padding-inline:0">Scope</div>${S.list([{ title: 'Whole notebook', sub: '12 pages' }, { title: 'This page' }].map((r, i) => Object.assign(r, { on: i === 0 })))}<div class="sc-lab" style="padding-inline:0">Language</div>${S.list([{ title: 'Same as the note', value: 'English', chevron: true }])}`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Summarize', kind: 'filled', onClick: A.x({ sheet: null, $toast: 'Summary inserted' }) }] })}
${SC.sheet(A, { key: 'consent', title: 'Send to an outside engine?', full: true, body: `<p class="m-bodyM" style="margin-top:0">This exact text goes to <b>engine.example.org</b>. Untick any passage to leave it out.</p>${S.list([{ title: 'Lab meeting 3 Dec · 12:40', sub: '“Calibrate the trap stiffness before each session…”', toggle: true }, { title: 'Lab book · page 4', sub: '“Laser warm-up drift after 20 min…”', toggle: true }, { title: 'Journal · 8 Dec', sub: 'Left out: folder Journal is excluded', toggle: false }])}<p class="m-bodyS m-v">About 620 tokens. Saved in the AI log with the exact text.</p><div class="sc-lab" style="padding-inline:0">Ask me</div>${S.list([{ title: 'Every time', on: true }, { title: 'Once per chat' }])}`, actions: [{ label: 'Don\'t send', onClick: 'H.closeAll' }, { label: 'Send', kind: 'filled', onClick: A.x({ sheet: null, $toast: 'Sent 2 passages' }) }] })}`;
  const body = A.phone ? SC.frame(A, { active: 'none', overlay, raw: `<div class="sc-main" style="inset:32px 0 100px 0">${content}</div>` }) : SC.frame(A, { active: 'none', overlay, body: content });
  const css = L.CSS + `
.ai-hero{padding:20px 22px}
.ai-grid{display:grid;grid-template-columns:${A.phone ? '1fr 1fr' : 'repeat(3,1fr)'};gap:12px}
.ai-tool{display:flex;flex-direction:column;align-items:flex-start;gap:4px;padding:16px;border:0;text-align:start;font:inherit;color:var(--m-on);cursor:pointer;min-height:${A.phone ? 150 : 116}px}
.ai-tic{width:40px;height:40px;border-radius:12px;display:grid;place-items:center;background:var(--m-tc);color:var(--m-ontc);margin-bottom:10px}
.ai-tool .m-bodyS{display:block}
.ai-chat{display:flex;flex-direction:column;gap:12px;padding-bottom:84px}
.ai-me{align-self:flex-end;max-width:80%;background:var(--m-pc);color:var(--m-onpc);padding:10px 14px;border-radius:20px 20px 6px 20px;font-size:15px;line-height:21px}
.lm[dir=rtl] .ai-me{border-radius:20px 20px 20px 6px}
.ai-bot{max-width:92%;background:var(--m-cd);padding:12px 16px;border-radius:20px}
.ai-ref{display:inline-flex;align-items:center;justify-content:center;width:18px;height:18px;border-radius:50%;background:var(--m-sc);color:var(--m-onsc);font-size:11px;font-weight:700;vertical-align:2px}
.ai-input{position:sticky;bottom:0;display:flex;gap:8px;align-items:center;padding:8px 0;background:var(--m-cv)}`;
  return SC.build(A, { title: 'AI', body, css, state: {} });
}

const coverage = L.cov('AI', [
  ['AI engine and entry at a glance, labelled AI (glow: aurora)', 'ai', 'AI hero'],
  ['Ask about your notes with source chips and “Not in your notes”', 'ai (ask, rag)', 'AI › Ask'],
  ['New chat, save chat as a note', 'ai (chat)', 'AI › Ask top bar'],
  ['Summarize with format, scope and language; insert', 'ai (summarize)', 'AI › Summarize sheet'],
  ['Note views (12 built-ins, keep up to date)', 'ai (views)', 'AI › Note views'],
  ['Make cards from a note', 'ai.quiz, study', 'AI › Make cards'],
  ['Outside engine consent: exact text, passages, token estimate, ask mode', 'ai (consent)', 'AI › Outside engine sheet'],
  ['Exclusions by tag and folder', 'ai (exclusions)', 'AI › Leave out of AI'],
  ['AI log with exact text', 'ai.log', 'AI › AI log'],
  ['AI off; works without AI', 'ai.config', 'AI › state Empty', 'empty'],
  ['On-device model download progress', 'ai.models', 'AI › state Loading', 'loading'],
  ['Not enough memory for the on-device model', 'ai.models', 'AI › state Error', 'error'],
  ['Organisation-managed off (work profile)', 'ai.config', 'AI › state No permission', 'denied'],
]);
module.exports = { build, coverage, portrait: false };
