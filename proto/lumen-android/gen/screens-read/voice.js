// SPDX-License-Identifier: GPL-3.0-or-later
// Voice on Android (a top-level place). Voice-note conversations with search across transcripts, the recordings
// list, the recorder (live waveform, pause, mark a moment, microphone route, cancel) behind the Android microphone
// permission (explanation first, system dialog, refusal with Open app settings), a foreground-service notification
// for recording with the screen off (notification permission), the player with a transcript synced to playback,
// speakers, search in the transcript, link to a note, export (Markdown, plain text, WebVTT, SRT) through the system
// picker, import audio (audio/*) through the system picker, speech models on this device (no cloud service, no
// Google services) and the transcription queue. Same conversations and recordings as the Apple board.
'use strict';
const R = require('../../kit-extra/read');
const { S, when, each } = R;
const A = R.apple('read/voice');
const D = A.D;

const wave = (n, seed, h = 26) => { let o = ''; for (let i = 0; i < n; i++) { const v = Math.abs(Math.sin(i * 1.7 + seed) * 0.6 + Math.sin(i * 0.37 + seed * 2) * 0.4); o += `<i style="height:${Math.max(3, Math.round(v * h))}px"></i>`; } return `<span class="vc-wave" aria-hidden="true">${o}</span>`; };
const fmt = (sec) => { const h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60; return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(s).padStart(2, '0'); };

function list(dev) {
  const conv = D.convs.map((c, i) => ({ icon: 'graphic_eq', iconBg: ['#2F6FDB', '#E8772E', '#6A4BD8', '#2E9D5B'][i], iconC: '#fff', title: c.name, sub: D.msgs[c.id][D.msgs[c.id].length - 1].text, value: c.when, onClick: 'goConv.' + c.id, on: 'convC.' + c.id }));
  const recs = D.recs.map((r) => ({ icon: 'mic', iconBg: 'var(--m-s3)', title: r.title, sub: `${r.when} · ${r.dur} · ${r.in}`, onClick: 'goRec.' + r.id, on: 'recC.' + r.id, trail: r.state === 'model' ? '<span class="vc-tag">Waiting for model</span>' : r.state === 'nospeech' ? '<span class="vc-tag">No speech</span>' : '' }));
  return `<div class="vc-list">${S.largeBar({ title: 'Voice notes', actions: [{ icon: 'download_for_offline', label: 'Speech models', onClick: 'openModels' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }] })}
<div style="padding:0 16px">${S.searchBar({ placeholder: 'Search voice notes', trailing: [] })}</div>
<div class="vc-sec"><span class="m-titleS">Conversations</span><span style="flex:1"></span>${S.btn('New', { kind: 'text', size: 's', icon: 'add', onClick: 'newConv' })}</div><div style="padding:0 16px">${S.list(conv)}</div>
<div class="vc-sec"><span class="m-titleS">Recordings</span></div><div style="padding:0 16px 120px">${S.list(recs)}</div></div>`;
}

function chat(dev) {
  const phone = dev === 'phone';
  const msgs = D.msgs.inbox.map((m) => m.k === 'photo'
    ? `<div class="vc-msg"><div class="vc-photo page">${VK.svg(240, 150, VK.P(VK.stroke(VK.handLoop(70, 70, 40, 28, { seed: 4 }), { w: 2.2, seed: 4 }), 'b') + '<text x="130" y="72" font-family="Caveat" font-size="22" class="ik-a">Carnot</text><text x="40" y="128" font-family="Caveat" font-size="20" class="ik-r">drift = thermal?</text>')}</div><p>${m.text}</p><small class="no-tr" translate="no">${m.time}</small></div>`
    : `<div class="vc-msg">${m.k === 'voice' ? `<div class="vc-play">${S.ib('play_arrow', 'Play', { f: 1, onClick: 'playMsg' })}${wave(28, m.sec)}<span class="no-tr" translate="no">${m.dur}</span></div>` : ''}<p>${m.text}</p><small class="no-tr" translate="no">${m.time}</small></div>`).join('');
  return `<div class="vc-chat">${S.topBar({ nav: phone ? { label: 'Back', onClick: 'goList' } : null, title: '<span data-roll="swap">{{ convName }}</span>', sub: 'Voice notes are transcribed on this device', actions: [{ icon: 'search', label: 'Search in conversation' }, { icon: 'ios_share', label: 'Export', onClick: 'openExport' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }] })}
<div class="vc-msgs">${msgs}</div>
<div class="vc-comp">${S.ib('add_photo_alternate', 'Add photo', { onClick: 'addPhoto' })}<span class="vc-input">Type a note, Enter to add</span><button class="m-fab vc-mic" aria-label="Hold to record" onClick="{{ recStart }}">${S.ms('mic', 24, { f: 1 })}</button></div></div>`;
}

function player(dev) {
  const cues = D.cues.lab;
  const spk = { s1: 'Dr. Okafor', s2: 'Sam', s3: 'Lena' };
  return `<div class="vc-player">${S.topBar({ nav: { label: 'Back', onClick: 'goList' }, title: 'Lab meeting 3 Dec', sub: 'Wed 3 Dec · 42:18 · Thesis', actions: [{ icon: 'search', label: 'Search in transcript', onClick: 'findT' }, { icon: 'note_add', label: 'Move to note', onClick: 'toNote' }, { icon: 'ios_share', label: 'Export', onClick: 'openExport' }, { icon: 'more_vert', label: 'More', onClick: 'openRecMore' }] })}
<div class="vc-ai m-card"><div class="sd-row"><b class="m-titleS">Summary</b><span class="m-ai">AI</span></div><p class="m-bodyM">Drift is thermal, from the mount. Re-run on Thursday and Friday with the new mount, log the stage temperature every minute, then take the full 10^5 cycles. The efficiency spread plot goes first in chapter 4.</p></div>
<div class="vc-tr">${cues.map(([t, s, x], i) => `<button class="vc-cue {{ cueC.c${i} }}" onClick="{{ seek.c${i} }}"><span class="vc-who"><b>${spk[s]}</b><small class="no-tr" translate="no">${fmt(t)}</small></span><span class="vc-txt">${x}</span></button>`).join('')}</div>
<div class="vc-ctl m-card"><div class="vc-scrub"><span class="no-tr" translate="no">{{ posLabel }}</span><div class="vc-bar"><i style="{{ posStyle }}"></i>${D.marks.lab.map(([t]) => `<b style="left:${(t / 90 * 100).toFixed(1)}%"></b>`).join('')}</div><span class="no-tr" translate="no">42:18</span></div>
<div class="vc-btns">${S.btn('{{ speedLabel }}', { kind: 'text', size: 's', onClick: 'speedNext' })}${S.ib('replay_10', 'Back 10 seconds', { onClick: 'back10' })}<button class="m-fab vc-pp" aria-label="Play or pause" onClick="{{ playFlip }}">${S.ms('{{ ppIcon }}', 32, { f: 1 })}</button>${S.ib('forward_10', 'Forward 10 seconds', { onClick: 'fwd10' })}${S.ib('flag', 'Mark this moment', { onClick: 'markNow' })}</div></div></div>`;
}

function live(dev) {
  return `<div class="vc-live">${S.topBar({ nav: { icon: 'close', label: 'Cancel recording', onClick: 'recCancel' }, title: 'Recording', sub: 'Inbox · {{ routeName }}', actions: [{ icon: 'settings_voice', label: 'Microphone', onClick: 'routeNext' }] })}
<div class="vc-big no-tr" translate="no" dir="ltr" aria-label="{{ recTime }}"><span data-roll>{{ recT.m }}</span>:<span data-roll>{{ recT.t }}</span><span data-roll>{{ recT.u }}</span></div><div class="vc-live-wave">${wave(64, 3, 64)}</div>
<p class="vc-words">${D.liveWords.slice(0, 18).join(' ')}</p>
<div class="vc-live-btns">${S.btn('Mark', { kind: 'tonal', icon: 'flag', onClick: 'markNow' })}<button class="m-fab l vc-stop mo-orb {{ orbCls }}" aria-label="Stop and save" onClick="{{ recStop }}">${S.ms('stop', 36, { f: 1 })}</button>${S.btn('{{ pauseLabel }}', { kind: 'tonal', icon: 'pause', onClick: 'recPause' })}</div>
<p class="m-bodyS m-v vc-note">Keeps recording with the screen off. Pause or stop from the notification.</p></div>`;
}

function body(dev) {
  const phone = dev === 'phone';
  const inset = R.NAV_INSET[dev];
  const panes = phone
    ? `${when('scrIs.list', list(dev), true)}${when('scrIs.conv', chat(dev))}${when('scrIs.player', player(dev))}`
    // Tablet: the detail pane fades through when a recording or a conversation replaces the other (kit/motion.js).
    : `<div class="vc-left">${list(dev)}</div><div class="vc-right">${when('scrIs.player', player(dev).replace('<div class="vc-player">', '<div class="vc-player" data-mo-view="swap">'))}${when('notPlayer', chat(dev).replace('<div class="vc-chat">', '<div class="vc-chat" data-mo-view="swap">'), true)}</div>`;
  return `${S.statusBar(phone)}<div class="vc-main" style="{{ mainInset }}">${panes}</div>${when('navShown', R.nav(dev, 'voice'), true)}
${when('recOn', `<div class="vc-livewrap m-a-rise">${live(dev)}</div>`)}
${when('st.nomodel', `<div class="vc-over" style="${inset}">${R.stateView({ icon: 'download_for_offline', title: 'Download a speech model', text: 'Voice notes are transcribed on this device. Pick a model once; it works offline after that. No audio leaves the device.', actions: [{ label: 'Choose a model', onClick: 'openModels' }, { label: 'Record without text', kind: 'text', onClick: 'stClear' }] })}</div>`)}
${when('st.empty', `<div class="vc-over" style="${inset}">${R.stateView({ icon: 'graphic_eq', title: 'No voice notes yet', text: 'Hold the microphone to talk to yourself. Notes are transcribed and kept in conversations.', actions: [{ label: 'Record', icon: 'mic', onClick: 'recStart' }, { label: 'Import audio', kind: 'text', icon: 'file_open', onClick: 'importAudio' }] })}</div>`)}
${when('st.micoff', `<div class="vc-over" style="${inset}">${R.permRationale({ icon: 'mic_off', title: 'Microphone is off for Inkstead', text: 'Turn it on in Android Settings to record. Playing and reading transcripts keeps working.', denied: true, onCancel: 'stClear' })}</div>`)}
${phone ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const models = R.sheet(dev, { title: 'Speech models', onDismiss: 'closeOv', w: 420, body: `<div style="padding:0 16px 18px"><p class="m-bodyM m-v" style="margin:0 0 10px">On this device, offline. This tablet can run every tier; Accurate needs 1.6 GB of memory.</p>
${S.list([{ icon: 'bolt', title: 'Very fast', sub: '75 MB · English and Dutch · installed', trail: S.btn('Delete', { kind: 'text', size: 's', onClick: 'mdlDel' }) }, { icon: 'speed', title: 'Standard', sub: '240 MB · 99 languages · installed', trail: S.btn('Delete', { kind: 'text', size: 's', onClick: 'mdlDel' }) }, { icon: 'verified', title: 'Accurate', sub: '{{ accSub }}', trail: '{{ accBtn }}' }])}
${when('dlOn', `<div style="margin:10px 4px">${S.wavy(0.4, 360, { id: 'dl', label: 'Downloading' })}</div>`)}
<div class="m-titleS" style="margin:16px 4px 8px">Transcription queue</div>${S.list([{ icon: 'hourglass_top', title: 'Seminar 5 Dec', sub: 'Waiting for the Accurate model' }, { icon: 'battery_saver', title: 'Pause on battery saver', toggle: 'lowPowC', onToggle: 'lowPowFlip' }])}</div>` });
  const exp = R.sheet(dev, { title: 'Export transcript', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 18px"><div class="m-chips" style="margin-bottom:12px">${['Markdown', 'Plain text', 'WebVTT', 'SRT'].map((t, i) => S.chip(t, { on: `exC.e${i}`, onClick: `exSet.e${i}` })).join('')}</div>${S.list([{ title: 'Speaker names', toggle: true }, { title: 'Time stamps', toggle: true }])}
<div class="sd-hb">${S.btn('Save to Files', { icon: 'folder_open', onClick: 'exportGo' })}${S.btn('Share', { kind: 'tonal', icon: 'share', onClick: 'openShare' })}</div></div>` });
  const more = S.menu([{ label: 'Import audio…', icon: 'file_open', onClick: 'importAudio' }, { label: 'Speech models', icon: 'download_for_offline', onClick: 'openModels' }, { label: 'Audio on this device', icon: 'storage', onClick: 'usage' }, { label: 'Clean up recordings', icon: 'cleaning_services', onClick: 'cleanup' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:270px' });
  const recMore = S.menu([{ label: 'Rename speakers', icon: 'record_voice_over', onClick: 'speakers' }, { label: 'Identify speakers', icon: 'groups', onClick: 'speakers' }, { label: 'Link to a note', icon: 'link', onClick: 'toNote' }, { label: 'Replay with ink', icon: 'stylus', onClick: 'replayInk' }, { gap: true }, { head: 'AI · turn off in Settings' }, { label: 'Ask about this recording', icon: 'auto_awesome', onClick: 'askAi' }, { gap: true }, { label: 'Clear time stamps', icon: 'timer_off', onClick: 'clearTs' }, { label: 'Delete recording', icon: 'delete', danger: true, onClick: 'delRec' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:280px' });
  const why = `<div class="m-scrim m-a-fade" onClick="{{ closeOv }}"></div><div class="rd-center"><div class="m-dlg center m-a-pop" style="max-width:340px"><div class="ic">${S.ms('mic', 24)}</div><h2>Talk to yourself</h2><p>Inkstead uses the microphone only while you record. Audio and text stay on this device.</p><div class="acts">${S.btn('Not now', { kind: 'text', onClick: 'closeOv' })}${S.btn('Continue', { kind: 'text', onClick: 'micAsk' })}</div></div></div>`;
  const denied = `<div class="m-scrim m-a-fade" onClick="{{ closeOv }}"></div><div class="rd-center"><div class="m-dlg center m-a-pop" style="max-width:340px"><div class="ic">${S.ms('mic_off', 24)}</div><h2>Microphone is off for Inkstead</h2><p>Turn it on in Android Settings to record. Playing and reading transcripts keeps working.</p><div class="acts">${S.btn('Close', { kind: 'text', onClick: 'closeOv' })}${S.btn('Open app settings', { kind: 'text', onClick: 'openAppSettings' })}</div></div></div>`;
  const notif = R.modal({ icon: 'notifications', title: 'Record with the screen off?', text: 'Android shows a notification while Inkstead records in the background, with Pause and Stop.', actions: [{ label: 'Not now', onClick: 'closeOv' }, { label: 'Continue', onClick: 'notifAsk' }] });
  const notifCard = when('notifShown', `<div class="vc-notif m-a-rise" role="status"><div class="sd-row">${S.ms('graphic_eq', 18)}<span class="m-labelM">Inkstead · Recording</span><span style="flex:1"></span><span class="m-labelM m-v no-tr" translate="no">{{ recTime }}</span></div><b class="m-titleS">Inbox · voice note</b><div class="sd-row" style="gap:16px">${S.btn('Pause', { kind: 'text', size: 's', onClick: 'recPause' })}${S.btn('Stop', { kind: 'text', size: 's', onClick: 'recStop' })}</div></div>`);
  return `${when('ovIs.models', models)}${when('ovIs.exp', exp)}${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.recmore', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${recMore}`)}${when('ovIs.why', why)}${when('ovIs.denied', denied)}${when('ovIs.notif', notif)}${notifCard}`;
}

const CSS = `
.vc-main{position:absolute;overflow:hidden}
.vc-list{position:absolute;inset:0;overflow:auto;scrollbar-width:none}
.vc-left{position:absolute;inset-block:0;inset-inline-start:0;width:360px;border-inline-end:1px solid var(--m-olv)}
.rd[data-dev=tabletP] .vc-left{width:344px}
.vc-right{position:absolute;inset-block:0;inset-inline-end:0;inset-inline-start:360px}
.rd[data-dev=tabletP] .vc-right{inset-inline-start:344px}
.vc-sec{display:flex;align-items:center;padding:16px 20px 8px}
.vc-tag{font-size:12px;padding:2px 8px;border-radius:8px;background:var(--m-s4);color:var(--m-onv);white-space:nowrap}
.vc-chat,.vc-player{position:absolute;inset:0;display:flex;flex-direction:column;background:var(--m-s)}
.vc-msgs{flex:1;overflow:auto;padding:12px 16px;display:flex;flex-direction:column;gap:12px;align-items:flex-end}
/* Lumen: each voice note is a white card on the grey canvas (Apple bubble), not a tinted chat bubble. */
.vc-msg{max-width:min(440px,86%);padding:10px 14px;border-radius:20px 20px 6px 20px;background:var(--m-cd,var(--m-s1));color:var(--m-on);box-shadow:var(--m-cardsh)}
.vc-msg p{margin:4px 0 2px;font-size:15px;line-height:21px}.vc-msg small{font-size:11px;opacity:.7}
.vc-play{display:flex;align-items:center;gap:6px}.vc-play .m-ib{background:var(--m-p);color:var(--m-onp);width:36px;height:36px;min-width:36px;min-height:36px}
.vc-wave{display:flex;align-items:center;gap:2px;flex:1}.vc-wave i{display:block;width:3px;border-radius:2px;background:currentColor;opacity:.7}
/* The photo is the real whiteboard sketch from the Apple board (same ink), on paper. */
.vc-photo{position:relative;width:240px;max-width:100%;height:150px;border-radius:14px;overflow:hidden;background:linear-gradient(135deg,#F7F4EC,#E8EEF7)}
.vc-photo svg{position:absolute;inset:0}
.vc-comp{display:flex;align-items:center;gap:8px;padding:8px 12px 28px}
.vc-input{flex:1;min-height:48px;display:flex;align-items:center;padding:0 18px;border-radius:24px;background:var(--m-s3);color:var(--m-onv);font-size:15px}
.vc-mic{width:56px;height:56px}
.vc-ai{margin:4px 16px 8px;padding:12px 16px}.vc-ai p{margin:6px 0 0}
.vc-tr{flex:1;overflow:auto;padding:4px 12px}
.vc-cue{display:flex;gap:12px;width:100%;text-align:start;border:0;background:none;padding:10px 8px;border-radius:16px;cursor:pointer;color:var(--m-on);font:inherit}
.vc-cue.on{background:var(--m-pc);color:var(--m-onpc)}
.vc-who{display:flex;flex-direction:column;min-width:92px}.vc-who b{font-size:13px}.vc-who small{font-size:12px;color:var(--m-onv)}
.vc-txt{font-size:15px;line-height:22px}
.vc-ctl{margin:8px 16px 24px;padding:10px 14px}
.vc-scrub{display:flex;align-items:center;gap:10px;font-size:12px;font-variant-numeric:tabular-nums}
.vc-bar{flex:1;height:6px;border-radius:3px;background:var(--m-sc);position:relative}.vc-bar i{position:absolute;inset-block:0;left:0;border-radius:3px;background:var(--m-p)}.vc-bar b{position:absolute;top:-4px;width:3px;height:14px;border-radius:2px;background:var(--m-tt)}
.vc-btns{display:flex;align-items:center;justify-content:center;gap:12px;margin-top:6px}.vc-pp{width:64px;height:64px;border-radius:22px}
.vc-livewrap{position:absolute;inset:0;z-index:35;background:var(--m-s)}
.vc-live{position:absolute;inset:32px 0 0 0;display:flex;flex-direction:column;align-items:center}.vc-live>.m-tab{align-self:stretch}
.vc-big{font-size:56px;line-height:64px;font-weight:300;margin-top:28px;font-variant-numeric:tabular-nums}
.vc-live-wave{height:90px;display:flex;align-items:center;color:var(--m-p);margin:16px 0}.vc-live-wave .vc-wave i{width:4px;opacity:1}
.vc-words{max-width:560px;padding:0 24px;font-size:18px;line-height:27px;text-align:center;color:var(--m-onv)}
.vc-live-btns{display:flex;align-items:center;gap:20px;margin-top:auto}.vc-stop{background:var(--m-err);color:var(--m-onerr)}
.vc-note{margin:14px 24px 40px;text-align:center}
.vc-over{position:absolute;z-index:6}
.vc-notif{position:absolute;inset-inline:12px;top:40px;z-index:60;padding:12px 16px;border-radius:24px;background:var(--m-s3);box-shadow:0 8px 24px rgba(10,14,30,.25);display:flex;flex-direction:column;gap:4px;max-width:420px}
.sd-row{display:flex;align-items:center;gap:8px}.sd-hb{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px}
.lm[data-eink=on] .vc-msg{background:#fff;color:#000;border:2px solid #000}.lm[data-eink=on] .vc-cue.on{background:#000;color:#fff}
`;

class VoiceAndroid {
  get OVS() { return ['models', 'exp', 'more', 'recmore', 'why', 'denied', 'notif']; }
  get SCRS() { return ['list', 'conv', 'player']; }
  get BACK_TO() { return 'Voice'; }
  onGrant(k) { if (k === 'mic') this.startRec(); if (k === 'notif') this.setState({ notifShown: true }); }
  startRec() { clearInterval(this._rec); this.setState({ rec: true, recS: 0, recPaused: false, ov: null }); this._rec = setInterval(() => { if (!this.state.recPaused) this.setState({ recS: (this.state.recS || 0) + 1 }); }, 1000); }
  vals(b) {
    const s = this.state; const dev = s.dev; const st = this.rdState; const scr = s.scr || (dev === 'phone' ? 'list' : 'conv');
    const conv = s.conv || 'inbox'; const rec = s.rec2 || 'lab'; const pos = s.pos || 12;
    const cues = [0, 9, 18, 31, 44, 58, 70, 81]; let ci = 0; cues.forEach((t, i) => { if (pos >= t) ci = i; });
    const cueC = {}, seek = {}; cues.forEach((t, i) => { cueC['c' + i] = i === ci ? 'on' : ''; seek['c' + i] = () => this.setState({ pos: t }); });
    const goConv = {}, convC = {}, goRec = {}, recC = {};
    ['inbox', 'physics', 'thesis', 'kitchen'].forEach((k) => { goConv[k] = () => this.setState({ scr: 'conv', conv: k }); convC[k] = scr === 'conv' && conv === k && dev !== 'phone' ? 'on' : ''; });
    ['lab', 'lec', 'sem', 'pocket'].forEach((k) => { goRec[k] = () => this.setState({ scr: 'player', rec2: k }); recC[k] = scr === 'player' && rec === k && dev !== 'phone' ? 'on' : ''; });
    const sec = s.recS || 0; const mic = (s.granted || {}).mic; const micNo = (s.denied || {}).mic;
    const ex = s.ex || 0; const acc = s.acc || 0;
    const insets = { phone: 'inset-block:32px 100px;inset-inline:0', tablet: 'inset-block:32px 0;inset-inline:296px 0', tabletP: 'inset-block:32px 0;inset-inline:96px 0' };
    const navShown = dev !== 'phone' || scr === 'list';
    return Object.assign(this.rdVals(), {
      scrIs: this.is(this.SCRS, scr), notPlayer: scr !== 'player', navShown, mainInset: navShown ? insets[dev] : 'inset:32px 0 0 0',
      goConv, convC, goRec, recC, goList: () => this.setState({ scr: 'list' }), convName: { inbox: 'Inbox', physics: 'Physics 201', thesis: 'Thesis', kitchen: 'Kitchen' }[conv],
      cueC, seek, posLabel: Math.floor(pos / 60) + ':' + String(pos % 60).padStart(2, '0'), posStyle: `width:${(pos / 90 * 100).toFixed(1)}%`,
      ppIcon: s.playing ? 'pause' : 'play_arrow', playFlip: () => { const p = !s.playing; this.setState({ playing: p }); clearInterval(this._pl); if (p) this._pl = setInterval(() => { const n = (this.state.pos || 0) + 1; if (n > 90) { clearInterval(this._pl); this.setState({ playing: false }); } else this.setState({ pos: n }); }, 400); },
      back10: () => this.setState({ pos: Math.max(0, pos - 10) }), fwd10: () => this.setState({ pos: Math.min(90, pos + 10) }),
      speedLabel: (s.speed || 1) + '×', speedNext: () => { const v = [1, 1.25, 1.5, 2, 0.75]; this.setState({ speed: v[(v.indexOf(s.speed || 1) + 1) % v.length] }); },
      markNow: this.toastH('Moment marked. Name it in the transcript.'), playMsg: this.toastH('Playing · 0:24'),
      recOn: !!s.rec, recTime: Math.floor(sec / 60) + ':' + String(sec % 60).padStart(2, '0'), recT: { m: String(Math.floor(sec / 60)), t: String(Math.floor((sec % 60) / 10)), u: String(sec % 10) }, orbCls: s.recPaused ? 'paused' : '', pauseLabel: s.recPaused ? 'Resume' : 'Pause', recPause: () => this.setState({ recPaused: !s.recPaused }),
      recStart: () => { if (mic) this.startRec(); else if (micNo) this.setState({ ov: 'denied' }); else this.setState({ ov: 'why' }); },
      micAsk: () => this.setState({ ov: null, perm: 'mic' }), notifAsk: () => this.setState({ ov: null, perm: 'notif' }),
      recStop: () => { clearInterval(this._rec); this.setState({ rec: false, notifShown: false }); this.toastShow('Saved in Inbox · transcribing on this device'); if (!(this.state.granted || {}).notif) setTimeout(() => this.setState({ ov: 'notif' }), 900); },
      recCancel: () => { clearInterval(this._rec); this.setState({ rec: false, notifShown: false }); this.toastShow('Recording discarded'); },
      routeName: ['Phone microphone', 'Headset', 'USB microphone'][s.route || 0], routeNext: () => this.setState({ route: ((s.route || 0) + 1) % 3 }),
      notifShown: !!s.notifShown && !!s.rec,
      openModels: this.open('models'), openExport: this.open('exp'), openMore: this.open('more'), openRecMore: this.open('recmore'),
      accSub: acc === 2 ? '1.5 GB · 99 languages · installed' : acc === 1 ? 'Downloading · 40 %' : '1.5 GB · 99 languages · best for meetings',
      accBtn: '', dlOn: acc === 1, mdlDel: this.toastH('Model deleted; transcripts stay'),
      lowPowC: s.lowPow ? 'on' : '', lowPowFlip: () => this.setState({ lowPow: !s.lowPow }),
      exC: this.cls(['e0', 'e1', 'e2', 'e3'], 'e' + ex), exSet: { e0: this.on({ ex: 0 }), e1: this.on({ ex: 1 }), e2: this.on({ ex: 2 }), e3: this.on({ ex: 3 }) },
      exportGo: () => this.setState({ ov: null, pick: 'create' }), importAudio: () => this.setState({ ov: null, pick: 'open', st: 'Voice' }),
      pickDone: () => { const k = this.state.pick; this.setState({ pick: null }); this.toastShow(k === 'open' ? 'Imported “Seminar 12 Dec.m4a” · transcribing' : 'Saved to Files › Inkstead'); },
      newConv: this.toastH('New conversation'), addPhoto: this.toastH('Photo added'), findT: this.toastH('Search in transcript'), toNote: this.toastH('Transcript added to “Thesis outline” with time links'),
      speakers: this.toastH('Speaker 2 renamed to Sam'), replayInk: this.toastH('Replaying with the ink in Lecture 14'), askAi: this.toastH('Ask about this recording · AI'),
      clearTs: this.toastH('Time stamps cleared; audio kept'), delRec: this.toastH('Recording deleted'), usage: this.toastH('Audio on this device: 1.8 GB in 14 notebooks'), cleanup: this.toastH('2 broken recordings repaired'),
      st: { nomodel: st === 'No speech model', empty: st === 'No voice notes', micoff: st === 'Microphone off' }, stClear: () => this.setState({ st: 'Voice' }), permCancel: () => this.setState({ st: 'Voice' }),
    });
  }
}

const VK = require(require('../../kit/paths').LUMEN_KIT + '/ink');
const KEYS = [['Recording', [['Record', 'Ctrl+Shift+R'], ['Pause or resume', 'Space'], ['Mark this moment', 'M']]], ['Player', [['Back 10 seconds', 'J'], ['Forward 10 seconds', 'L'], ['Faster', 'Shift+.'], ['Search in transcript', 'Ctrl+F']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  R.board({ dev, area: 'Voice', body: body(dev), overlays: overlays(dev), logic: R.classSrc(VoiceAndroid) + '\n  componentWillUnmount() { clearInterval(this._rec); clearInterval(this._pl); }',
    state: { dev, scr: dev === 'phone' ? 'list' : 'conv' }, states: ['Voice', 'No speech model', 'No voice notes', 'Microphone off'], extraCss: CSS, keys: KEYS,
    picker: { kind: 'audio', filter: 'Audio (M4A, AAC)' }, pickerCreate: { kind: 'audio', filter: 'Markdown', fileName: 'Lab meeting 3 Dec.md' },
    share: { title: 'Lab meeting 3 Dec.md', sub: 'Transcript · Markdown', icon: 'description' } });
}
R.cover('Voice', [
  { capability: 'Voice-note conversations, search across transcripts', core: 'speech', board: 'Voice', state: 'Voice', how: 'Voice place › Conversations; search bar' },
  { capability: 'Recordings list', core: 'audio, speech', board: 'Voice', state: 'Voice', how: 'Voice › Recordings' },
  { capability: 'Recorder: live waveform, pause / resume, mark moment with a name, microphone route, cancel, hide', core: 'audio', board: 'Voice', state: 'Recording', how: 'Microphone button › explanation › system dialog › recorder' },
  { capability: 'Microphone permission: explanation, system dialog, refusal with Open app settings', core: 'audio (Android shell)', board: 'Voice', state: 'Microphone off', how: 'First record; screen prop Microphone off' },
  { capability: 'Recording with the screen off: foreground notification (notification permission)', core: 'audio (Android shell)', board: 'Voice', state: 'Recording', how: 'After the first recording › Record with the screen off? › system dialog' },
  { capability: 'Transcript with speakers and time stamps, playback synced to text', core: 'speech', board: 'Voice', state: 'Player', how: 'Recordings › Lab meeting 3 Dec' },
  { capability: 'Rename or name a speaker, identify speakers', core: 'speech', board: 'Voice', state: 'Player', how: 'Player › More' },
  { capability: 'Search in a transcript', core: 'speech', board: 'Voice', state: 'Player', how: 'Player › Search' },
  { capability: 'Link a recording to a note: transcript to note, Move to note, time link', core: 'speech, audio', board: 'Voice', state: 'Player', how: 'Player › Move to note; More › Link to a note' },
  { capability: 'Export transcript as Markdown / Plain text / WebVTT / SRT', core: 'speech', board: 'Voice', state: 'Player', how: 'Export sheet › Save to Files (system picker) or Share' },
  { capability: 'Transcription queue and speech models (tiers, download, pause, delete, memory fit)', core: 'speech', board: 'Voice', state: 'No speech model', how: 'Speech models sheet' },
  { capability: 'Replay modes, show ink while playing, follow page', core: 'audio', board: 'Voice', state: 'Player', how: 'Player › More › Replay with ink' },
  { capability: 'AI summary of a recording, labelled AI, can be turned off', core: 'ai (Summaries)', board: 'Voice', state: 'Player', how: 'Summary card' },
  { capability: 'Ask during a recording, can be turned off', core: 'ai (Ask during)', board: 'Voice', state: 'Player', how: 'Player › More › Ask about this recording' },
  { capability: 'Import audio (M4A, ADTS)', core: 'audio', board: 'Voice', state: 'Voice', how: 'More › Import audio… (system picker, audio/*)' },
  { capability: 'Labels on marked moments', core: 'audio (mark moments)', board: 'Voice', state: 'Player', how: 'Marks on the scrubber; Mark this moment' },
  { capability: 'Recording clean-up (repair_recordings)', core: 'audio', board: 'Voice', state: 'Voice', how: 'More › Clean up recordings' },
  { capability: 'Audio usage per notebook on this device', core: 'audio', board: 'Voice', state: 'Voice', how: 'More › Audio on this device' },
  { capability: 'Clear audio timestamps; delete a recording only or with its timestamps', core: 'audio', board: 'Voice', state: 'Player', how: 'Player › More' },
]);
