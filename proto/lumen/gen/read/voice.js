// Read role: Voice artboards (iPad + iPhone). Voice-note conversations, recording, the player with a synced transcript,
// speech models and the transcription queue.
'use strict';
const L = require('./lib');
const { S, K, C, icon, when, each, ai, catcher, sw, group, toastSlot, bars } = L;
const VX = require('./voice-extra');

const D = {
  convs: [
    { id: 'inbox', name: 'Inbox', when: '8:52' },
    { id: 'physics', name: 'Physics 201', when: 'Yesterday' },
    { id: 'thesis', name: 'Thesis', when: 'Mon' },
    { id: 'kitchen', name: 'Kitchen', when: 'Sun' },
  ],
  msgs: {
    inbox: [
      { id: 'm1', k: 'voice', time: '8:41', dur: '0:24', sec: 24, text: 'Ask Lena for the calibration file before the lab slot at one.' },
      { id: 'm2', k: 'voice', time: '8:47', dur: '0:38', sec: 38, text: 'Idea for the intro: start with a single bead as the smallest heat engine you can build, then ask whether Carnot still holds.' },
      { id: 'm3', k: 'photo', time: '8:50', text: 'Whiteboard after the group meeting' },
      { id: 'm4', k: 'voice', time: '8:52', dur: '0:12', sec: 12, text: 'Buy rye flour, 1 kilo.' },
    ],
    physics: [
      { id: 'p1', k: 'voice', time: 'Yesterday 16:20', dur: '0:41', sec: 41, text: 'Q3 sign of W: clockwise loop means net work by the gas. Check the textbook convention before the exam.' },
      { id: 'p2', k: 'text', time: 'Yesterday 16:24', text: 'Ask about the efficiency question in office hours, Thursday 14:00.' },
    ],
    thesis: [
      { id: 't1', k: 'voice', time: 'Mon 11:05', dur: '1:02', sec: 62, text: 'Chapter 4 needs the efficiency spread plot first. Then the drift section, then the cycle count.' },
      { id: 't2', k: 'voice', time: 'Mon 11:09', dur: '0:19', sec: 19, text: 'Keep the 10^5 cycle run as the main data set.' },
    ],
    kitchen: [
      { id: 'k1', k: 'voice', time: 'Sun 9:12', dur: '0:15', sec: 15, text: 'Starter doubled in 5 hours at 24 °C.' },
    ],
  },
  recs: [
    { id: 'lab', title: 'Lab meeting 3 Dec', when: 'Wed 3 Dec', dur: '42:18', total: 2538, in: 'Thesis', state: 'done' },
    { id: 'lec', title: 'Lecture 14 audio', when: 'Today 9:00', dur: '1:12:40', total: 4360, in: 'Lecture 14 — Thermodynamics', state: 'done', ink: true },
    { id: 'sem', title: 'Seminar 5 Dec', when: 'Fri 5 Dec', dur: '55:02', total: 3302, in: 'Thesis', state: 'model' },
    { id: 'pocket', title: 'Pocket 2 Dec', when: 'Tue 2 Dec', dur: '0:47', total: 47, in: 'Inbox', state: 'nospeech' },
  ],
  cues: {
    lab: [
      [0, 's1', 'Let us start with the drift. Sam, you saw it again on Friday?'],
      [9, 's2', 'Yes, about 40 nanometres over ten minutes, always in the same direction.'],
      [18, 's1', 'That sounds thermal, not the laser. The mount warms up during the first hour.'],
      [31, 's3', 'We could re-run with the new mount and log the room temperature next to it.'],
      [44, 's2', 'Then I book the trap for Thursday and Friday and take the full 10^5 cycles.'],
      [58, 's1', 'Good. Log the stage temperature every minute, not just at the start.'],
      [70, 's3', 'I will send the calibration file tonight.'],
      [81, 's2', 'And the efficiency spread plot goes first in chapter 4.'],
    ],
    lec: [
      [0, 's1', 'Today: the Carnot cycle, and why no engine between two temperatures beats it.'],
      [14, 's1', 'Two isotherms and two adiabats. Draw the loop clockwise in the P V plane.'],
      [29, 's1', 'The area inside the loop is the net work done by the gas in one cycle.'],
      [41, 's1', 'Efficiency is one minus T cold over T hot, so it depends on temperatures only.'],
      [55, 's1', 'A hotter source always helps. A colder sink helps just as much.'],
    ],
  },
  marks: { lab: [[9, 'Drift'], [44, 'Booking'], [62, ''], [81, 'Chapter 4']], lec: [[14, 'Carnot loop'], [41, 'Efficiency']] },
  liveWords: 'So the plan for Thursday is the new mount first then the full run and I log the room temperature every minute next to the trap'.split(' '),
  holdWords: 'Remember to back up the trap data tonight'.split(' '),
};
const fmt = (s) => { s = Math.max(0, Math.floor(s)); const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), x = s % 60; return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(x).padStart(2, '0'); };

const CSS = `
.vcol{position:absolute;top:0;bottom:0;overflow:auto;scrollbar-width:none}
.vrow{display:flex;align-items:center;gap:12px;width:100%;border:0;background:none;padding:10px 12px;border-radius:16px;text-align:left;cursor:pointer;color:var(--label)}
.vrow.on{background:var(--tint-soft)}
.vrow .av{width:40px;height:40px;border-radius:12px;display:grid;place-items:center;flex:none;color:#fff}
.vrow b{display:block;font:600 15.5px Inter;letter-spacing:-.2px}.vrow small{display:block;font:500 13px Inter;color:var(--label2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:200px}
.vrow time{margin-left:auto;font:500 12.5px Inter;color:var(--label3);flex:none;align-self:flex-start;margin-top:3px}
.chat{display:flex;flex-direction:column;gap:14px;padding:0 4px}
.bub{align-self:flex-end;max-width:82%;border-radius:22px 22px 6px 22px;background:var(--card);box-shadow:var(--sh-tile);padding:10px 12px 10px 12px;position:relative}
.bub.txt{background:var(--tint);color:#fff}
.bub .tx{font:500 15.5px/22px Inter;padding:6px 4px 2px;cursor:text}
.bub .meta{display:flex;gap:6px;align-items:center;justify-content:flex-end;font:500 11.5px Inter;color:var(--label3);margin-top:4px}
.bub.txt .meta{color:rgba(255,255,255,.75)}
.vplay{width:40px;height:40px;border-radius:20px;border:0;background:var(--tint);display:grid;place-items:center;cursor:pointer;flex:none}
.vwave{position:relative;color:var(--label3)}.vwave .fillw{position:absolute;inset:0;overflow:hidden;color:var(--tint);width:0}
.vwave .fillw.go{animation:vfill var(--d) linear forwards}
@keyframes vfill{to{width:100%}}
[data-motion=reduced] .vwave .fillw.go{animation:none;width:100%}
.bmore{position:absolute;left:-36px;top:50%;margin-top:-15px;width:30px;height:30px;border-radius:15px;border:0;background:var(--fill);display:grid;place-items:center;cursor:pointer;color:var(--label2)}
.photo{width:240px;height:150px;border-radius:14px;background:linear-gradient(135deg,#F7F4EC,#E8EEF7);position:relative;overflow:hidden}
.comp{position:absolute;display:flex;align-items:center;gap:8px;z-index:30}
.comp .input{flex:1;border-radius:23px;background:var(--fill)}
.micbtn{width:52px;height:52px;border-radius:26px;border:0;background:var(--tint);display:grid;place-items:center;cursor:pointer;flex:none;touch-action:none;position:relative}
.micbtn.hold{background:#E5484D;transform:scale(1.18);transition:transform 160ms}
.micbtn.hold::after{content:'';position:absolute;inset:-10px;border-radius:50%;border:2px solid rgba(229,72,77,.45);animation:lm-ring 1.6s infinite}
.holdcard{position:absolute;z-index:31;border-radius:24px;padding:14px 16px;display:flex;flex-direction:column;gap:8px}
.cue{display:flex;gap:12px;padding:10px 12px;border-radius:14px;cursor:pointer;border:0;background:none;text-align:left;width:100%;color:var(--label);transition:background 200ms,opacity 200ms}
.cue .tm{font:600 12px Inter;color:var(--tint);min-width:38px;padding-top:3px}
.cue .who{font:600 12.5px Inter;color:var(--label2);margin-bottom:2px;display:flex;gap:6px;align-items:center}
.cue .ct{font:500 15.5px/22px Inter}
.cue.on{background:var(--tint-soft)}.cue.past .ct{color:var(--label2)}
.cue.hit .ct{background:linear-gradient(transparent 55%,var(--hl-y) 55%)}
.tapname{font:600 11.5px Inter;color:var(--tint);border:0;background:var(--tint-soft);border-radius:8px;padding:2px 7px;cursor:pointer}
.scrub{position:relative;height:56px;color:var(--label3)}
.scrub .fillw{position:absolute;left:0;top:0;bottom:0;overflow:hidden;color:var(--tint)}
.scrub .seg{position:absolute;top:0;bottom:0;border:0;background:none;cursor:pointer;padding:0}
.scrub .mk{position:absolute;top:-6px;width:2px;height:68px;background:var(--hl-p, #E78CC8);border-radius:1px}
.mchip{display:inline-flex;align-items:center;gap:6px;height:30px;padding:0 11px;border-radius:15px;background:var(--fill);font:600 12.5px Inter;border:0;cursor:pointer;color:var(--label)}
.livewave{display:flex;align-items:center;gap:3px;height:90px}
.livewave i{flex:1;min-width:2px;border-radius:3px;transition:height 110ms linear}
.livewave.paused i{opacity:.35!important;background:var(--label)!important}
[data-motion=reduced] .livewave i{transition:none}
.lt-lines{display:flex;flex-direction:column;justify-content:flex-end;min-height:48px;max-height:196px;overflow:hidden}.lt-lines.fade{-webkit-mask-image:linear-gradient(transparent 0,#000 36px);mask-image:linear-gradient(transparent 0,#000 36px)}
.lt-line{display:flex;gap:12px;padding:8px 0;font:400 15.5px/22px Inter}.lt-line+.lt-line{border-top:.5px solid var(--sep)}
.lt-line .num{font:600 12px 'Inter Tight',Inter,system-ui,sans-serif;width:34px;flex-shrink:0;padding-top:3px}
.recdot{width:10px;height:10px;border-radius:5px;background:#E5484D}
.qst{font:600 12px Inter;padding:3px 8px;border-radius:8px;background:var(--fill);color:var(--label2);white-space:nowrap}
.qst.run{background:var(--tint-soft);color:var(--tint)}.qst.bad{background:color-mix(in srgb,var(--danger) 14%,transparent);color:var(--danger)}
.mdl{display:flex;align-items:center;gap:12px;padding:12px 14px}
.mdl+.mdl{border-top:.5px solid var(--sep)}
.mdl b{font:600 15px Inter}.mdl small{display:block;font:500 12.5px Inter;color:var(--label2);margin-top:2px}
.pageink{position:relative;background:var(--pdf-page,#fff);border-radius:18px;box-shadow:var(--sh-tile);overflow:hidden}
.pageink g{transition:opacity 300ms}
.lift{position:absolute;inset:0;z-index:70;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:12px;padding:0 24px}
`;

class VoiceLogic {
  conv() { return this.state.conv; }
  curMsgs() { return (this.state.msgs || {})[this.state.conv] || []; }
  pickConv(id) { return () => this.setState({ conv: id, scr: 'conv', ov: null, menuFor: null, q: '' }); }
  pickRec(id) { return () => { this.stopPlay(); this.setState({ rec: id, scr: 'player', pos: id === 'lec' ? 31 : 12, playing: false, ov: null, tq: '' }); }; }
  stopPlay() { if (this._pt) { clearInterval(this._pt); this._pt = null; } }
  playToggle() {
    return () => {
      if (this.state.playing) { this.stopPlay(); this.setState({ playing: false }); return; }
      this.setState({ playing: true });
      this._pt = setInterval(() => {
        const r = this.D.recs.concat(this.state.newRecs || [], this.state.impRec ? [this.state.impRec] : []).find((x) => x.id === this.state.rec);
        if (!r) { this.stopPlay(); return; }
        const step = 0.25 * this.state.speed * (this.state.skipSil ? 1.25 : 1);
        const n = Math.min(r.total, this.state.pos + step);
        this.setState({ pos: n });
        if (n >= r.total) { this.stopPlay(); this.setState({ playing: false }); }
      }, 250);
    };
  }
  seek(t) { return () => this.setState({ pos: t }); }
  // Hold to record in a conversation.
  holdStart() {
    return (e) => {
      if (this.props.micOff) { this.setState({ ov: 'micOff' }); return; }
      if (e && e.preventDefault) e.preventDefault();
      this._h0 = Date.now(); this.setState({ hold: true, holdT: 0, holdW: 0 });
      this._ht = setInterval(() => this.setState({ holdT: (Date.now() - this._h0) / 1000, holdW: Math.min(this.D.holdWords.length, this.state.holdW + 1) }), 300);
    };
  }
  holdEnd(cancel) {
    return () => {
      if (!this.state.hold) return;
      clearInterval(this._ht); const t = (Date.now() - this._h0) / 1000;
      if (cancel === true) { this.setState({ hold: false }); this.toastShow('Voice note discarded'); return; }
      if (t < 0.5) { this.setState({ hold: false }); this.toastShow('Hold the microphone to record. Under half a second is discarded.'); return; }
      const m = Object.assign({}, this.state.msgs); const id = 'n' + Date.now();
      m[this.state.conv] = (m[this.state.conv] || []).concat([{ id, k: 'voice', time: 'Now', dur: '0:0' + Math.max(1, Math.round(t)), sec: Math.round(t), text: '', pending: true }]);
      this.setState({ hold: false, msgs: m });
      setTimeout(() => { const mm = Object.assign({}, this.state.msgs); mm[this.state.conv] = mm[this.state.conv].map((x) => x.id === id ? Object.assign({}, x, { pending: false, text: this.D.holdWords.join(' ') + '.' }) : x); this.setState({ msgs: mm }); }, 1600);
    };
  }
  addText() {
    const t = (this.state.typed || '').trim(); if (!t) return;
    const m = Object.assign({}, this.state.msgs); m[this.state.conv] = (m[this.state.conv] || []).concat([{ id: 'x' + Date.now(), k: 'text', time: 'Now', text: t }]);
    this.setState({ msgs: m, typed: '' });
  }
  patchMsg(id, patch) { const m = Object.assign({}, this.state.msgs); m[this.state.conv] = m[this.state.conv].map((x) => x.id === id ? Object.assign({}, x, patch) : x); this.setState({ msgs: m }); }
  again(how) {
    return () => {
      const id = this.state.menuFor; this.setState({ ov: null, menuFor: null }); this.patchMsg(id, { pending: true });
      this.toastShow(how === 'model' ? 'Transcribing again with Accurate' : how === 'lang' ? 'Transcribing again in German' : 'Transcribing again');
      setTimeout(() => this.patchMsg(id, { pending: false, redone: how }), 1500);
    };
  }
  // Long recording
  liveStart() {
    return () => {
      if (this.props.micOff) { this.setState({ ov: 'micOff' }); return; }
      this.stopPlay(); clearInterval(this._lt);
      this.setState({ scr: 'live', ov: null, live: 'rec', liveT: 0, liveN: 0, liveW: 0, liveMarks: [], lowPow: false, liveHidden: false });
      // 110 ms ticks, the same as the Recording motion board: the waveform scrolls in from the right, the timer
      // shows tenths, and a word of the live transcript lands about every 0.45 s.
      this._lt = setInterval(() => {
        if (this.state.live !== 'rec') return;
        const n = (this.state.liveN || 0) + 1; const t = n * 0.11;
        this.setState({ liveN: n, liveT: t, liveW: this.state.lowPow || n % 4 ? this.state.liveW : Math.min(this.D.liveWords.length, this.state.liveW + 1), lowPow: this.state.lowPow || (t >= 14 && !this.state.lowSeen) });
      }, 110);
    };
  }
  liveStop() {
    return () => {
      clearInterval(this._lt);
      const t = this.state.liveT; const recs = (this.state.newRecs || []).concat([{ id: 'nr', title: 'Recording 10 Dec', when: 'Now', dur: '0:' + String(Math.max(3, Math.round(t))).padStart(2, '0'), total: Math.max(3, Math.round(t)), in: 'Thesis', state: 'run' }]);
      this.setState({ live: null, newRecs: recs, rec: 'nr', scr: 'player', pos: 0, playing: false, qpct: 0 });
      this.toastShow('Saved. Transcribing on this device.');
      this.play([[700, { qpct: 30 }], [1400, { qpct: 64 }], [2100, { qpct: 92 }], [2700, (s) => ({ qpct: 100, newRecs: s.newRecs.map((r) => Object.assign({}, r, { state: 'done' })) })]]);
    };
  }
  // Waveform history, newest bar on the right (same formula as the Recording motion board).
  liveWave(n, len) { const t = n * 0.45; return Array.from({ length: len }, (_, i) => { const k = i + n; return Math.max(0.08, Math.abs(Math.sin(k * 0.55) * 0.55 + Math.sin(k * 1.9 + t) * 0.3 + Math.sin(k * 0.17) * 0.2)); }); }
  vals() {
    const st = this.state, Dd = this.D, ph = st.dev === 'iphone';
    const f = (s) => { s = Math.max(0, Math.floor(s)); const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), x = s % 60; return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(x).padStart(2, '0'); };
    const convs = Dd.convs.concat(st.newConvs || []);
    const allRecs = Dd.recs.concat(st.newRecs || []).concat(st.impRec ? [st.impRec] : []);
    const q = (st.q || '').trim().toLowerCase();
    const convRows = convs.map((c, i) => {
      const ms = (st.msgs || {})[c.id] || [];
      const last = ms.length ? ms[ms.length - 1] : null;
      return { id: c.id, name: c.name, when: c.when, last: last ? (last.k === 'photo' ? 'Photo · ' + last.text : last.text || 'Voice note') : 'No voice notes yet', cls: !ph && st.scr === 'conv' && st.conv === c.id ? 'on' : '', go: this.pickConv(c.id), color: ['#3B82F6', '#E8772E', '#7C5CDB', '#2E9E6A', '#C8372D', '#0EA5A5'][i % 6], count: ms.length };
    });
    const hits = [];
    if (q) convs.forEach((c) => ((st.msgs || {})[c.id] || []).forEach((m) => { if ((m.text || '').toLowerCase().indexOf(q) >= 0) hits.push({ conv: c.name, text: m.text, time: m.time, go: this.pickConv(c.id) }); }));
    const cur = convs.find((c) => c.id === st.conv) || convs[0];
    const msgs = this.curMsgs().map((m) => ({
      id: m.id, bubCls: 'bub anim-rise' + (m.k === 'text' ? ' txt' : ''), text: m.text, time: m.time, dur: m.dur, isVoice: m.k === 'voice', isText: m.k === 'text', isPhoto: m.k === 'photo', pending: !!m.pending, ready: !m.pending,
      redone: m.redone === 'lang' ? 'Transcribed in German' : m.redone === 'model' ? 'Transcribed with Accurate' : '', hasRedone: !!m.redone,
      fillCls: st.vplay === m.id ? 'fillw go' : 'fillw', fillStyle: '--d:' + Math.max(2, Math.round((m.sec || 10) / 4)) + 's',
      playIcon: st.vplay === m.id, idleIcon: st.vplay !== m.id,
      play: () => { if (this.state.vplay === m.id) { this.stop(); this.setState({ vplay: null }); return; } this.setState({ vplay: m.id }); this.play([[Math.max(2, Math.round((m.sec || 10) / 4)) * 1000, { vplay: null }]]); },
      more: () => this.setState({ ov: 'msg', menuFor: m.id }),
      edit: () => this.setState({ ov: 'editMsg', menuFor: m.id, editTxt: m.text }),
    }));
    const menuMsg = this.curMsgs().find((m) => m.id === st.menuFor) || {};
    // player
    const r = allRecs.find((x) => x.id === st.rec) || allRecs[0];
    const cues = (Dd.cues[r.id] || []);
    const names = Object.assign({ s1: r.id === 'lec' ? 'Lecturer' : 'Dr. Okafor', s2: 'Sam', s3: '' }, st.names || {});
    let curI = -1; cues.forEach((c, i) => { if (c[0] <= st.pos) curI = i; });
    const tq = (st.tq || '').trim().toLowerCase();
    const cueRows = cues.map((c, i) => ({
      t: f(c[0]), text: c[2], who: names[c[1]] || 'Speaker 3', unnamed: !names[c[1]], named: !!names[c[1]],
      cls: (i === curI ? 'on' : i < curI ? 'past' : '') + (tq && c[2].toLowerCase().indexOf(tq) >= 0 ? ' hit' : ''),
      go: this.seek(c[0]), nameIt: () => this.setState({ ov: 'name' }),
    }));
    const tqHits = tq ? cues.filter((c) => c[2].toLowerCase().indexOf(tq) >= 0).length : 0;
    const pct = Math.min(100, st.pos / r.total * 100);
    const scrubW = ph ? 338 : 470;
    const marks = (Dd.marks[r.id] || []).map((m) => ({ t: f(m[0]), label: m[1], go: this.seek(m[0]), style: 'left:' + Math.round(m[0] / r.total * scrubW) + 'px' }));
    // Lecture ink replay: stroke groups k0..k3 written at 2, 16, 30, 42 s
    const inkT = [2, 16, 30, 42]; const mode = st.replay;
    const inkS = {}; inkT.forEach((t, i) => { const fut = t > st.pos; inkS['k' + i] = mode === 'dim' && fut ? 'opacity:.18' : mode === 'build' && fut ? 'opacity:0' : mode === 'follow' && !fut && i === inkT.filter((x) => x <= st.pos).length - 1 ? 'opacity:1;filter:drop-shadow(0 0 6px rgba(31,94,255,.55))' : 'opacity:1'; });
    const inkGo = {}; inkT.forEach((t, i) => { inkGo['k' + i] = () => { this.setState({ pos: Math.max(0, t - (this.state.leadIn ? 2 : 0)) }); this.toastShow('Playing from ' + f(Math.max(0, t - (this.state.leadIn ? 2 : 0)))); }; });
    const queue = [
      { title: 'Recording 10 Dec', st: (st.newRecs || []).length ? ((st.newRecs[0].state === 'done') ? 'Done' : 'Running ' + (st.qpct || 0) + ' %') : 'Done', cls: (st.newRecs || []).length && st.newRecs[0].state !== 'done' ? 'qst run' : 'qst', sub: 'Your recording goes first', show: (st.newRecs || []).length > 0 },
      { title: 'Interview.m4a', st: st.qPaused ? 'Paused' : 'Running 42 %', cls: 'qst run', sub: st.qPaused ? 'Paused while the iPad cools down' : 'English · Standard · 2 speakers', show: true },
      { title: 'Seminar 5 Dec', st: st.modelDone ? 'Queued' : 'Waiting for model', cls: 'qst', sub: st.modelDone ? 'Starts after Interview.m4a' : 'Needs a speech model for German', show: true },
      { title: 'Pocket 2 Dec', st: 'No speech', cls: 'qst', sub: 'Nothing to transcribe', show: true },
      { title: 'Voice memo 28 Nov', st: st.retried ? 'Queued' : 'Failed', cls: st.retried ? 'qst' : 'qst bad', sub: st.retried ? 'Queued again' : 'The audio file is damaged', show: true, retry: !st.retried },
      { title: 'Lecture 13 audio', st: 'Done', cls: 'qst', sub: 'Thu · 1 h 08 min', show: true },
    ].filter((x) => x.show).map((x) => Object.assign(x, { noRetry: !x.retry, retryGo: () => { this.setState({ retried: true }); this.toastShow('Queued again'); } }));
    const tiers = [
      ['vfast', 'Very fast', '75 MB', '0.4 GB memory', true, false], ['fast', 'Fast', '142 MB', '0.6 GB memory', true, true], ['std', 'Standard', '466 MB', '1.2 GB memory', true, true],
      ['acc', 'Accurate', '1.5 GB', '2.9 GB memory', true, true], ['vacc', 'Very accurate', '3.1 GB', '5.8 GB memory', false, false], ['en', 'English-only', '142 MB', '0.6 GB memory', true, false],
    ].map(([k, name, size, mem, fits, rec]) => {
      const inst = (st.installed || {})[k]; const dl = st.dl === k;
      return { k, name, size, mem, fits, nofit: !fits, rec, inst: !!inst, dl, idle: !inst && !dl, dlPct: st.dlPct || 0, dlStyle: '--v:' + (st.dlPct || 0) + '%', dlPaused: !!st.dlPaused, dlRun: !st.dlPaused,
        newer: k === 'std' && inst && !st.updated, old: k === 'vfast' && inst,
        get: () => { if (!fits) { this.setState({ ov: 'noMem' }); return; } this.startDl(k); },
        pause: () => this.setState({ dlPaused: !this.state.dlPaused }),
        del: () => { const i = Object.assign({}, this.state.installed); delete i[k]; this.setState({ installed: i }); this.toastShow(name + ' deleted. 75 MB freed.'); },
        upd: () => { this.setState({ updated: true }); this.toastShow('Standard updated'); } };
    });
    const live = st.live; const lw = Dd.liveWords.slice(0, st.liveW).join(' ');
    return {
      ph, ip: !ph,
      is: this.flags(['home', 'conv', 'player', 'live'], st.scr),
      convRows, recRows: allRecs.map((x) => ({ title: x.title, sub: x.when + ' · ' + x.dur + ' · ' + x.in, cls: !ph && st.scr === 'player' && st.rec === x.id ? 'on' : '', go: this.pickRec(x.id), ic: x.ink ? 'notebook' : 'waveform', wait: x.state === 'model', run: x.state === 'run', badge: x.state === 'model' ? 'Waiting for model' : x.state === 'nospeech' ? 'No speech' : x.state === 'run' ? 'Transcribing' : '' })),
      q: st.q || '', qType: (e) => this.setState({ q: e.target.value }), searching: !!q, notSearching: !q, hits, hitsAny: hits.length > 0, hitsNone: !!q && !hits.length, hitCount: hits.length + (hits.length === 1 ? ' voice note' : ' voice notes'),
      convName: cur.name, convEmpty: !msgs.length, convAny: msgs.length > 0, msgs,
      typed: st.typed || '', typeIn: (e) => this.setState({ typed: e.target.value }), typeKey: (e) => { if (e.key === 'Enter') { e.preventDefault(); this.addText(); } },
      hold: !!st.hold, micCls: st.hold ? 'micbtn hold' : 'micbtn', holdDown: this.holdStart(), holdUp: this.holdEnd(false), holdCancel: this.holdEnd(true),
      holdTime: f(st.holdT || 0), holdText: Dd.holdWords.slice(0, st.holdW || 0).join(' '), holdListening: !(st.holdW > 0),
      back: () => { this.stopPlay(); this.setState({ scr: 'home', ov: null, playing: false }); },
      // message menu
      menuText: menuMsg.text || (menuMsg.k === 'photo' ? 'Photo' : ''), menuVoice: menuMsg.k === 'voice',
      mCopy: () => { this.setState({ ov: null }); this.toastShow('Text copied'); },
      mTask: () => { this.setState({ ov: null }); this.toastShow('Task added to Tasks · from ' + cur.name); },
      mMove: this.on({ ov: 'moveTo' }), mAgain: this.on({ ov: 'again' }), mEdit: () => this.setState({ ov: 'editMsg', editTxt: menuMsg.text }),
      mDel: this.on({ ov: 'delMsg' }),
      delGo: () => { const m = Object.assign({}, this.state.msgs); m[this.state.conv] = m[this.state.conv].filter((x) => x.id !== this.state.menuFor); this.setState({ msgs: m, ov: null, menuFor: null }); this.toastShow('Voice note deleted. The audio is in Trash.'); },
      againSame: this.again('same'), againModel: this.again('model'), againLang: this.again('lang'),
      moveGo: { end: () => { this.setState({ ov: null }); this.toastShow('Added at the end of Thesis outline'); }, lec: () => { this.setState({ ov: null }); this.toastShow('Added at the end of Lecture 14 — Thermodynamics'); }, nw: () => { this.setState({ ov: null }); this.toastShow('New note “Voice note 10 Dec” created'); } },
      editTxt: st.editTxt || '', editIn: (e) => this.setState({ editTxt: e.target.value }), editSave: () => { this.patchMsg(this.state.menuFor, { text: this.state.editTxt }); this.setState({ ov: null }); this.toastShow('Transcript saved'); },
      // new conversation
      ncName: st.ncName || '', ncIn: (e) => this.setState({ ncName: e.target.value }),
      ncGo: () => { const n = (this.state.ncName || '').trim() || 'Seminar notes'; const id = 'c' + Date.now(); const m = Object.assign({}, this.state.msgs); m[id] = []; this.setState({ newConvs: (this.state.newConvs || []).concat([{ id, name: n, when: 'Now' }]), msgs: m, conv: id, scr: 'conv', ov: null, ncName: '' }); },
      // player
      rTitle: r.title, rSub: r.when + ' · ' + r.dur + ' · in ' + r.in, rDur: r.dur, posTxt: f(st.pos), playing: !!st.playing, paused: !st.playing, playT: this.playToggle(),
      back15: () => this.setState({ pos: Math.max(0, this.state.pos - 15) }), fwd15: () => this.setState({ pos: Math.min(r.total, this.state.pos + 15) }),
      scrubStyle: 'width:' + pct.toFixed(2) + '%', segs: Array.from({ length: 10 }, (_, i) => ({ style: 'left:' + i * 10 + '%;width:10%', go: this.seek(Math.round(r.total * i / 10)), label: 'Jump to ' + f(r.total * i / 10) })),
      marks, hasMarks: marks.length > 0,
      speedTxt: st.speed + '×', speedC: this.cls(['a', 'b', 'c', 'd'], { 1: 'a', 1.25: 'b', 1.5: 'c', 2: 'd' }[st.speed]), setSpeed: { a: this.on({ speed: 1, ov: null }), b: this.on({ speed: 1.25, ov: null }), c: this.on({ speed: 1.5, ov: null }), d: this.on({ speed: 2, ov: null }) },
      aiSum: st.aiSum !== false, aiAsk: st.aiAsk !== false, aiSumF: () => this.setState({ aiSum: st.aiSum === false }), aiAskF: () => this.setState({ aiAsk: st.aiAsk === false }),
      aiSumOff: () => { this.setState({ aiSum: false, ov: null }); this.toastShow('AI summaries are off. Turn them on again in Playback options.'); },
      skipSil: !!st.skipSil, skipF: this.toggle('skipSil'), keepPlay: !!st.keepPlay, keepF: this.toggle('keepPlay'), showInk: st.showInk, showInkF: this.toggle('showInk'), followPage: !!st.followPage, followF: this.toggle('followPage'), leadIn: !!st.leadIn, leadF: this.toggle('leadIn'),
      hasCues: r.state === 'done' && cues.length > 0, waitModel: r.state === 'model' && !st.modelDone, queued: r.state === 'model' && !!st.modelDone, noSpeech: r.state === 'nospeech', running: r.state === 'run', runPct: (st.qpct || 0) + ' %', runStyle: '--v:' + (st.qpct || 0) + '%', doneEmpty: r.state === 'done' && !cues.length,
      cueRows, tq: st.tq || '', tqIn: (e) => this.setState({ tq: e.target.value }), tqAny: !!tq, tqTxt: tqHits + (tqHits === 1 ? ' match' : ' matches'),
      isInk: !!r.ink, inkS, inkGo, rp: this.cls(['follow', 'dim', 'build', 'off'], mode), setRp: { follow: this.on({ replay: 'follow' }), dim: this.on({ replay: 'dim' }), build: this.on({ replay: 'build' }), off: this.on({ replay: 'off' }) },
      along: !!st.along, alongF: () => { this.setState({ along: !this.state.along }); this.toastShow(this.state.along ? 'Write along is off' : 'Write along: new ink gets this recording’s times'); },
      ink: this.inkVals('wa'), bar: this.inkBar('wa'),
      nameS3: (n) => () => { this.setState({ names: Object.assign({}, this.state.names, { s3: n }), ov: null }); this.toastShow('Speaker named ' + n + ' in the whole transcript'); },
      nameLena: () => { this.setState({ names: Object.assign({}, this.state.names, { s3: 'Lena' }), ov: null }); this.toastShow('Speaker named Lena in the whole transcript'); },
      nameIn: st.nameIn || '', nameType: (e) => this.setState({ nameIn: e.target.value }), nameSave: () => { const n = (this.state.nameIn || '').trim() || 'Lena'; this.setState({ names: Object.assign({}, this.state.names, { s3: n }), ov: null }); this.toastShow('Speaker named ' + n + ' in the whole transcript'); },
      expFmt: this.cls(['md', 'txt', 'vtt', 'srt'], st.expFmt || 'md'), setExp: ['md', 'txt', 'vtt', 'srt'].reduce((o, k) => { o[k] = this.on({ expFmt: k }); return o; }, {}),
      expTimes: st.expTimes !== false, expTimesF: () => this.setState({ expTimes: this.state.expTimes === false }), expSpk: st.expSpk !== false, expSpkF: () => this.setState({ expSpk: this.state.expSpk === false }),
      expGo: () => { this.setState({ ov: null }); this.toastShow('Exported “' + r.title + '.' + { md: 'md', txt: 'txt', vtt: 'vtt', srt: 'srt' }[this.state.expFmt || 'md'] + '”'); },
      spkC: this.cls(['auto', 'two', 'three', 'four'], st.spk || 'auto'), setSpk: ['auto', 'two', 'three', 'four'].reduce((o, k) => { o[k] = this.on({ spk: k }); return o; }, {}),
      spkGo: () => { this.setState({ ov: null }); this.toastShow('Identifying speakers. This runs on this device.'); },
      toNote: () => { this.setState({ ov: null }); this.toastShow('Transcript added to ' + r.in); },
      copyLink: () => { this.setState({ ov: null }); this.toastShow('Copied [[' + r.title + '#t=' + f(this.state.pos) + ']]'); },
      copyText: () => this.toastShow('Transcript copied'),
      renGo: () => { this.setState({ ov: null }); this.toastShow('Recording renamed'); }, renTxt: r.title,
      delRec: (how) => () => { this.setState({ ov: null, scr: ph ? 'home' : 'conv' }); this.toastShow(how === 'all' ? 'Recording and its time stamps deleted' : 'Recording deleted. The ink keeps its place.'); },
      clearTs: () => { this.setState({ ov: null }); this.toastShow('Audio time stamps cleared in ' + r.in); },
      cardGo: () => { this.setState({ ov: null }); this.toastShow('Flashcard with a ' + '0:13 clip added to Thermodynamics'); },
      importGo: () => { this.setState({ ov: null }); this.toastShow('Importing Interview.m4a. It joins the transcription queue.'); },
      sumRun: () => { this.setState({ ov: 'sum', sumOn: false }); this.play([[900, { sumOn: true }]]); }, sumOn: !!st.sumOn, sumWait: !st.sumOn,
      askQ: st.askQ || '', askIn: (e) => this.setState({ askQ: e.target.value }), askSend: () => this.setState({ asked: true }), asked: !!st.asked, notAsked: !st.asked,
      askJump: () => { this.setState({ pos: 18, ov: null }); this.toastShow('Playing from 0:18'); },
      // live recording
      waveCls: live === 'paused' ? 'livewave paused' : 'livewave',
      liveBars: this.liveWave(st.liveN || 0, this._wl || 44).map((v, i, a) => ({ st: 'height:' + Math.round(8 + v * 92) + 'px;opacity:' + (i > a.length - 4 ? 1 : (0.35 + 0.65 * i / a.length).toFixed(2)) + ';background:' + (i > a.length - 4 && live === 'rec' ? 'var(--record)' : 'var(--label)') })),
      ltCls: (st.liveW || 0) > 24 ? 'lt-lines fade' : 'lt-lines',
      liveTenth: '.' + Math.floor(((st.liveT || 0) * 10) % 10),
      // Live transcript as lines of about eight words; finished lines rise in, the last one grows word by word.
      ll: (() => { const w = Dd.liveWords.slice(0, st.liveW); const o = {}; for (let i = 0; i < 4; i++) { const part = w.slice(i * 8, i * 8 + 8); o['on' + i] = part.length > 0; o['t' + i] = part.join(' '); o['at' + i] = f(i * 8 * 0.44); } return o; })(), isRec: live === 'rec', isPaused: live === 'paused', orbCls: live === 'paused' ? 'paused' : '', liveTime: f(st.liveT || 0), liveText: lw, liveListening: !st.liveW, lowPow: !!st.lowPow,
      lowResume: () => this.setState({ lowPow: false, lowSeen: true }),
      livePause: () => this.setState({ live: this.state.live === 'rec' ? 'paused' : 'rec' }), liveStop: this.liveStop(), liveStart: this.liveStart(),
      liveCancel: this.on({ ov: 'cancelRec' }), cancelGo: () => { clearInterval(this._lt); this.setState({ live: null, scr: ph ? 'home' : 'conv', ov: null }); this.toastShow('Recording cancelled'); },
      markIt: () => { const t = f(this.state.liveT); this.setState({ liveMarks: (this.state.liveMarks || []).concat([{ t, label: 'Moment ' + ((this.state.liveMarks || []).length + 1) }]) }); this.toastShow('Moment marked at ' + t); },
      liveMarks: (st.liveMarks || []).map((m, i) => ({ t: m.t, label: m.label, name: this.on({ ov: 'markName', markI: i, markIn: m.named ? m.label : '' }) })), hasLiveMarks: (st.liveMarks || []).length > 0,
      markSave: () => { const ms = (this.state.liveMarks || []).slice(); const i = this.state.markI == null ? ms.length - 1 : this.state.markI; if (ms[i]) ms[i] = Object.assign({}, ms[i], { label: (this.state.markIn || '').trim() || ms[i].label, named: !!(this.state.markIn || '').trim() }); this.setState({ liveMarks: ms, ov: null }); this.toastShow('Moment labelled'); }, markIn: st.markIn || '', markType: (e) => this.setState({ markIn: e.target.value }),
      liveHide: () => this.setState({ liveHidden: true, scr: ph ? 'home' : 'conv' }), liveShow: () => this.setState({ liveHidden: false, scr: 'live' }), livePill: !!live && st.liveHidden,
      route: this.cls(['ipad', 'pods', 'usb'], st.route || 'ipad'), setRoute: { ipad: () => { this.setState({ route: 'ipad', ov: null }); this.toastShow('Using the built-in microphone'); }, pods: () => { this.setState({ route: 'pods', ov: null }); this.toastShow('Switched to AirPods Pro. Recording continues.'); }, usb: () => { this.setState({ route: 'usb', ov: null }); this.toastShow('Switched to USB microphone. Recording continues.'); } },
      // queue and models
      queue, qPauseF: this.toggle('qPaused'), qPaused: !!st.qPaused,
      tiers, wifiOnly: st.wifiOnly !== false, wifiF: () => this.setState({ wifiOnly: this.state.wifiOnly === false }),
      langC: this.cls(['auto', 'en', 'de'], st.lang || 'auto'), setLang: ['auto', 'en', 'de'].reduce((o, k) => { o[k] = this.on({ lang: k }); return o; }, {}),
      transEn: !!st.transEn, transEnF: this.toggle('transEn'), vocab: st.vocab !== false, vocabF: () => this.setState({ vocab: this.state.vocab === false }), liveTr: st.liveTr !== false, liveTrF: () => this.setState({ liveTr: this.state.liveTr === false }),
      spkModel: !!(st.installed || {}).spk, spkGet: () => this.startDl('spk'), spkDl: st.dl === 'spk', spkIdle: !(st.installed || {}).spk && st.dl !== 'spk',
      dlStyle: '--v:' + (st.dlPct || 0) + '%', dlPct: (st.dlPct || 0) + ' %', dlVerify: (st.dlPct || 0) >= 100,
      modelGo: () => { this.setState({ ov: 'models' }); },
      ov: this.flags(['msg', 'again', 'moveTo', 'editMsg', 'delMsg', 'newConv', 'speed', 'pmore', 'export', 'spk', 'name', 'ren', 'delRec', 'clearTs', 'usage', 'card', 'sum', 'ask', 'models', 'queue', 'noMem', 'cancelRec', 'markName', 'route', 'micOff', 'import', 'vmore', 'opts', 'moments'], st.ov),
      open: ['newConv', 'speed', 'pmore', 'export', 'spk', 'ren', 'delRec', 'clearTs', 'usage', 'card', 'ask', 'models', 'queue', 'route', 'import', 'vmore', 'opts', 'moments'].reduce((o, k) => { o[k] = this.on({ ov: k }); return o; }, {}),
      close: this.on({ ov: null }),
      ...this.vxVals(r, f, ph),
    };
  }
  startDl(k) {
    this.setState({ dl: k, dlPct: 0, dlPaused: false });
    clearInterval(this._dt);
    this._dt = setInterval(() => {
      if (this.state.dlPaused) return;
      const p = Math.min(100, (this.state.dlPct || 0) + 9);
      this.setState({ dlPct: p });
      if (p >= 100) { clearInterval(this._dt); setTimeout(() => { const i = Object.assign({}, this.state.installed); i[k] = true; this.setState({ installed: i, dl: null, modelDone: true }); this.toastShow('Model ready. Waiting recordings are queued.'); }, 700); }
    }, 260);
  }
}

// ---------- markup ----------
const avatar = (c) => `<span class="av" style="background:{{ ${c}.color }}">${icon('voice', 20, { color: '#fff' })}</span>`;

function listCol(dev) {
  const ip = dev === 'ipad';
  return `<div style="display:flex;gap:8px;align-items:center;margin:${ip ? '0 0 12px' : '0 0 10px'}"><div style="position:relative;flex:1">${icon('search', 18, { color: 'var(--label3)', style: 'position:absolute;left:12px;top:14px' })}<input class="input" style="width:100%;padding-left:38px" aria-label="Search voice notes" placeholder="Search voice notes" value="{{ q }}" onInput="{{ qType }}"></div></div>
${when('searching', `${when('hitsAny', `<div class="list-label" style="margin-top:4px">{{ hitCount }}</div>${each('hits', 'h', `<button class="vrow" onClick="{{ h.go }}"><span style="min-width:0"><b>{{ h.conv }}</b><small style="white-space:normal;max-width:none">{{ h.text }}</small></span><time>{{ h.time }}</time></button>`, 2)}`)}
${when('hitsNone', `<div class="empty" style="padding:40px 10px">${S.emptyArt('search', 90)}<div class="empty-title" style="font-size:18px">No voice notes found</div><div class="empty-body">Try other words. Search looks at every transcript.</div></div>`)}`)}
${when('notSearching', `<div style="display:flex;align-items:baseline;justify-content:space-between;margin:2px 4px 4px"><span class="list-label" style="margin:0">Conversations</span><button class="btn btn-plain btn-s" onClick="{{ open.newConv }}" aria-label="New conversation">${icon('plus', 15, { sw: 2.2 })}New</button></div>
${each('convRows', 'c', `<button class="vrow {{ c.cls }}" onClick="{{ c.go }}" aria-label="{{ c.name }}">${avatar('c')}<span style="min-width:0"><b>{{ c.name }}</b><small>{{ c.last }}</small></span><time>{{ c.when }}</time></button>`, 4)}
<div class="list-label" style="margin:16px 4px 4px">Recordings</div>
${each('recRows', 'r', `<button class="vrow {{ r.cls }}" onClick="{{ r.go }}" aria-label="{{ r.title }}"><span class="av" style="background:var(--fill);color:var(--label)"><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"><path d="M4 10v4M8 7v10M12 4v16M16 8v8M20 11v2"/></svg></span><span style="min-width:0"><b>{{ r.title }}</b><small>{{ r.sub }}</small><sc-if value="{{ r.badge }}" hint-placeholder-val="{{ false }}"><span class="qst" style="display:inline-block;margin-top:4px">{{ r.badge }}</span></sc-if></span></button>`, 4)}
<div class="list" style="margin-top:14px">${S.listRow({ icon: 'transcript', iconBg: '#7C5CDB', title: 'Transcription queue', value: '2 running', chevron: true, onClick: 'open.queue' })}${S.listRow({ icon: 'download', iconBg: '#2E9E6A', title: 'Speech models', value: 'On this device', chevron: true, onClick: 'open.models' })}${S.listRow({ icon: 'upload', iconBg: '#3B82F6', title: 'Import audio', sub: 'M4A or AAC · or write along with it', onClick: 'open.import' })}${S.listRow({ icon: 'stats', iconBg: '#8E8E93', title: 'Audio on this ' + (ip ? 'iPad' : 'iPhone'), value: '{{ usTotal }}', chevron: true, onClick: 'openUsage' })}</div>`, true)}`;
}

function chatView(dev) {
  const ip = dev === 'ipad';
  const voice = `<div style="display:flex;align-items:center;gap:10px"><button class="vplay" aria-label="Play voice note" onClick="{{ m.play }}"><sc-if value="{{ m.idleIcon }}" hint-placeholder-val="{{ true }}">${icon('playFill', 16, { color: '#fff' })}</sc-if><sc-if value="{{ m.playIcon }}" hint-placeholder-val="{{ false }}">${icon('pauseFill', 16, { color: '#fff' })}</sc-if></button><div class="vwave">${bars(30, ip ? 190 : 150, 30, { seed: 3 })}<div class="{{ m.fillCls }}" style="{{ m.fillStyle }}">${bars(30, ip ? 190 : 150, 30, { seed: 3 })}</div></div><span class="num" style="font:600 12.5px Inter;color:var(--label2)">{{ m.dur }}</span></div>
<sc-if value="{{ m.ready }}" hint-placeholder-val="{{ true }}"><div class="tx" onClick="{{ m.edit }}">{{ m.text }}</div></sc-if><sc-if value="{{ m.pending }}" hint-placeholder-val="{{ false }}"><div class="tx sec" style="display:flex;gap:8px;align-items:center">${icon('sync', 15, { cls: 'anim-spin' })}Transcribing on this device…</div></sc-if><sc-if value="{{ m.hasRedone }}" hint-placeholder-val="{{ false }}"><div style="font:500 11.5px Inter;color:var(--label3);padding:0 4px">{{ m.redone }}</div></sc-if>`;
  const bubble = `<div class="bub anim-rise" style="margin-left:40px"><button class="bmore" aria-label="Message options" onClick="{{ m.more }}">${icon('more', 16)}</button>
<sc-if value="{{ m.isVoice }}" hint-placeholder-val="{{ true }}">${voice}</sc-if>
<sc-if value="{{ m.isPhoto }}" hint-placeholder-val="{{ false }}"><div class="photo">${K.svg(240, 150, K.P(K.stroke(K.handLoop(70, 70, 40, 28, { seed: 4 }), { w: 2.2, seed: 4 }), 'b') + `<text x="130" y="72" font-family="Caveat" font-size="22" class="ik-a">Carnot</text><text x="40" y="128" font-family="Caveat" font-size="20" class="ik-r">drift = thermal?</text>`)}</div><div class="tx">{{ m.text }}</div></sc-if>
<sc-if value="{{ m.isText }}" hint-placeholder-val="{{ false }}"><div class="tx" style="color:inherit">{{ m.text }}</div></sc-if>
<div class="meta">{{ m.time }}</div></div>`;
  return `${when('convEmpty', `<div class="empty anim-fade" style="padding:${ip ? '120px 40px' : '80px 20px'}">${S.emptyArt('voice', 110)}<div class="empty-title">Say it, and it is written down</div><div class="empty-body">Hold the microphone to record a voice note. It is transcribed on this device; nothing leaves it.</div></div>`)}
${when('convAny', `<div class="chat">${each('msgs', 'm', `<div style="display:flex;flex-direction:column" class="{{ m.id }}">${bubble.replace('class="bub anim-rise"', 'class="{{ m.bubCls }}"')}</div>`, 4)}</div>`, true)}`;
}

function composer(dev) {
  const ip = dev === 'ipad';
  const pos = ip ? 'left:636px;right:24px;bottom:22px' : 'left:14px;right:14px;bottom:30px';
  return `${when('hold', `<div class="holdcard glass thick anim-pop" style="${ip ? 'left:660px;right:100px;bottom:92px' : 'left:14px;right:14px;bottom:100px'}"><div style="display:flex;align-items:center;gap:10px"><span class="recdot anim-pulse"></span><b class="num" style="font:600 16px Inter">{{ holdTime }}</b><span class="sec" style="font:500 13px Inter;margin-left:auto">Release to add · move away to cancel</span></div>
<div style="font:500 15px/21px Inter;min-height:21px">${when('holdListening', '<span class="sec">Listening…</span>', true)}{{ holdText }}</div></div>`)}
<div class="comp" style="${pos}"><button class="btn btn-gray btn-icon" aria-label="Add photo" style="width:46px;height:46px;border-radius:23px;flex:none" onClick="{{ open.vmore }}">${icon('camera', 20)}</button><input class="input" aria-label="Type a note" placeholder="Type a note, Enter to add" value="{{ typed }}" onInput="{{ typeIn }}" onKeyDown="{{ typeKey }}">
<button class="{{ micCls }}" aria-label="Hold to record" onPointerDown="{{ holdDown }}" onPointerUp="{{ holdUp }}" onPointerLeave="{{ holdCancel }}">${icon('mic', 24, { color: '#fff' })}</button></div>`;
}

function playerView(dev) {
  const ip = dev === 'ipad';
  const W = ip ? 470 : 338;
  const scrub = `<div class="scrub" style="width:${W}px">${bars(64, W, 56, { seed: 11 })}<div class="fillw" style="{{ scrubStyle }}">${bars(64, W, 56, { seed: 11 })}</div>${each('marks', 'k', `<i class="mk" style="{{ k.style }}"></i>`, 2)}${each('segs', 's', `<button class="seg" style="{{ s.style }}" aria-label="{{ s.label }}" onClick="{{ s.go }}"></button>`, 10)}</div>`;
  const transport = `<div style="display:flex;align-items:center;justify-content:center;gap:${ip ? 26 : 18}px;margin:10px 0 4px">
<button class="btn btn-plain" onClick="{{ open.speed }}" aria-label="Playback speed" style="min-width:56px;font:700 15px Inter">{{ speedTxt }}</button>
<button class="gbtn" style="width:48px;height:48px" aria-label="Back 15 seconds" onClick="{{ back15 }}">${icon('skipBack', 26)}</button>
<button class="vplay" style="width:64px;height:64px;border-radius:32px" aria-label="Play or pause" onClick="{{ playT }}">${when('paused', icon('playFill', 26, { color: '#fff' }), true)}${when('playing', icon('pauseFill', 26, { color: '#fff' }))}</button>
<button class="gbtn" style="width:48px;height:48px" aria-label="Forward 15 seconds" onClick="{{ fwd15 }}">${icon('skipFwd', 26)}</button>
<button class="btn btn-plain" onClick="{{ open.opts }}" aria-label="Playback options" style="min-width:56px">${icon('sliders', 20)}</button></div>`;
  const inkPage = when('isInk', `<div class="list-label" style="margin:14px 4px 6px">Lecture 14 — Thermodynamics, page 3</div>
<div class="pageink paper-lined" style="height:${ip ? 300 : 260}px;--gap:30px">
${K.svg(ip ? 470 : 338, ip ? 300 : 260, `<g style="{{ inkS.k0 }}" onClick="{{ inkGo.k0 }}" class="ink-tap"><text x="24" y="46" font-family="Caveat" font-size="30" font-weight="600" class="ik-a">Carnot cycle</text>${K.underline(24, 54, 150, { seed: 5 })}</g>
<g style="{{ inkS.k1 }}" onClick="{{ inkGo.k1 }}">${K.pvDiagram(40, ip ? 250 : 220, ip ? 200 : 150, ip ? 150 : 130, ip ? 0.8 : 0.66, { id: 'vc' })}</g>
<g style="{{ inkS.k2 }}" onClick="{{ inkGo.k2 }}"><text x="${ip ? 290 : 210}" y="${ip ? 150 : 130}" font-family="Caveat" font-size="26" class="ik-b">W = area</text></g>
<g style="{{ inkS.k3 }}" onClick="{{ inkGo.k3 }}"><text x="${ip ? 290 : 200}" y="${ip ? 200 : 180}" font-family="Caveat" font-size="26" class="ik-r">η = 1 − Tc/Th</text></g>`)}
${when('along', `<div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(ip ? 470 : 338, ip ? 300 : 260, 'ink')}${S.inkSelBar('ink', 'bar')}</div>`)}
</div>
<div style="margin-top:10px">${S.segmented([{ label: 'Follow', onClick: 'setRp.follow', on: 'rp.follow' }, { label: 'Dim the future', onClick: 'setRp.dim', on: 'rp.dim' }, { label: 'Build up', onClick: 'setRp.build', on: 'rp.build' }, { label: 'Off', onClick: 'setRp.off', on: 'rp.off' }], { small: true })}</div>
<div class="list-foot sec">Tap a stroke to play from the moment it was written. Replay mode is kept per notebook.</div>
<div class="list" style="margin-top:6px">${sw('Write along with this recording', 'along', 'alongF', 'New ink gets this recording’s times')}${sw('Follow page', 'followPage', 'followF', 'Turns pages with the audio')}</div>
${when('along', `<div style="display:flex;justify-content:center;margin-top:10px">${S.inkBar({ v: 'bar', tools: ['ballpoint', 'highlighter', 'eraser'], colors: ['a', 'r', 'b'], widths: false, size: 40 })}</div>`)}`);
  const transcript = `<div style="display:flex;align-items:center;gap:8px;margin:18px 0 8px"><div style="position:relative;flex:1">${icon('search', 16, { color: 'var(--label3)', style: 'position:absolute;left:12px;top:15px' })}<input class="input" style="width:100%;padding-left:34px;height:44px" aria-label="Search the transcript" placeholder="Search the transcript" value="{{ tq }}" onInput="{{ tqIn }}"></div>
<button class="btn btn-gray btn-icon" style="width:44px;height:44px" aria-label="Copy text" onClick="{{ copyText }}">${icon('copy', 18)}</button><button class="btn btn-gray btn-icon" style="width:44px;height:44px" aria-label="Export transcript" onClick="{{ open.export }}">${icon('export', 18)}</button></div>
${when('tqAny', `<div class="sec" style="font:500 12.5px Inter;margin:0 4px 6px">{{ tqTxt }}</div>`)}
<div style="display:flex;gap:6px;flex-wrap:wrap;margin-bottom:8px">${when('aiSum', `<button class="chip" onClick="{{ sumRun }}" aria-label="Summary">${icon('summarize', 15)}Summary ${ai()}</button>`, true)}${when('aiAsk', `<button class="chip" onClick="{{ open.ask }}" aria-label="Ask about this recording">${icon('ask', 15)}Ask ${ai()}</button>`, true)}<button class="chip" onClick="{{ open.spk }}">${icon('people', 15)}Identify speakers</button><button class="chip" onClick="{{ toNote }}">${icon('note', 15)}To note</button></div>
${each('cueRows', 'c', `<button class="cue {{ c.cls }}" onClick="{{ c.go }}"><span class="tm num">{{ c.t }}</span><span style="flex:1"><span class="who">{{ c.who }}<sc-if value="{{ c.unnamed }}" hint-placeholder-val="{{ false }}"><span class="tapname" onClick="{{ c.nameIt }}">Tap to name</span></sc-if></span><span class="ct">{{ c.text }}</span></span></button>`, 5)}`;
  const states = `${when('waitModel', `<div class="empty" style="padding:30px 10px">${S.emptyArt('voice', 90)}<div class="empty-title" style="font-size:18px">Transcription is waiting for a speech model</div><div class="empty-body">This recording is in German. Download a model that knows it, and it is transcribed on this device.</div><button class="btn btn-filled" style="margin-top:12px" onClick="{{ modelGo }}">Download a model</button></div>`)}
${when('queued', `<div class="empty" style="padding:30px 10px"><div class="empty-title" style="font-size:18px">In the transcription queue</div><div class="empty-body">Starts after Interview.m4a.</div><button class="btn btn-gray" style="margin-top:12px" onClick="{{ open.queue }}">Show the queue</button></div>`)}
${when('noSpeech', `<div class="empty" style="padding:30px 10px">${S.emptyArt('voice', 90)}<div class="empty-title" style="font-size:18px">No speech found in this recording</div><div class="empty-body">It may be noise from a pocket or a bag. You can keep the audio or delete it.</div><button class="btn btn-gray" style="margin-top:12px" onClick="{{ open.delRec }}">Delete recording</button></div>`)}
${when('running', `<div style="padding:24px 6px"><div style="font:600 16px Inter;margin-bottom:8px">Transcribing on this device · {{ runPct }}</div><div class="progress" style="{{ runStyle }}"><i></i></div><div class="sec" style="font:500 13px Inter;margin-top:8px">Your recording goes first in the queue.</div></div>`)}
${when('doneEmpty', `<div style="padding:24px 6px"><div style="font:600 16px Inter">Transcript ready</div><div class="sec" style="font:500 14px/20px Inter;margin-top:6px">Remember to back up the trap data tonight. The new mount goes in first on Thursday.</div></div>`)}`;
  return `<div style="font:700 ${ip ? 26 : 24}px/31px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.5px">{{ rTitle }}</div><div class="sec" style="font:500 14px Inter;margin:2px 0 14px">{{ rSub }}</div>
${scrub}<div style="display:flex;justify-content:space-between;font:600 12.5px Inter;color:var(--label2);margin-top:6px" class="num"><span>{{ posTxt }}</span><span>{{ rDur }}</span></div>
${transport}
${when('hasMarks', `<div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:6px">${each('marks', 'k', `<button class="mchip" onClick="{{ k.go }}">${icon('moment', 14, { color: 'var(--tint)' })}{{ k.label }} · {{ k.t }}</button>`, 3)}<button class="mchip" style="background:none;color:var(--tint-text)" onClick="{{ open.moments }}" aria-label="Label moments">${icon('edit', 14)}Labels</button></div>`)}
${inkPage}${VX.alongPage(dev)}${when('hasCues', transcript, true)}${states}${VX.impQueued}<div style="height:${ip ? 60 : 120}px"></div>`;
}

function liveView(dev) {
  const ip = dev === 'ipad';
  // The Recording motion board is the spec: history scrolls left and fades, the newest three bars are red.
  const wave = `<div class="{{ waveCls }}" style="gap:3px;height:110px"><sc-for list="{{ liveBars }}" as="b" hint-placeholder-count="44"><i style="{{ b.st }}"></i></sc-for></div>
<div class="sec num t-caption2" style="display:flex;justify-content:space-between;margin:6px 2px 0"><span>-0:05</span><span>Now</span></div>`;
  return `<div style="display:flex;align-items:center;gap:10px;justify-content:center;margin-top:${ip ? 30 : 10}px">${when('isRec', '<span class="recdot anim-pulse"></span><b style="font:600 14px Inter;color:#E5484D">Recording</b>', true)}${when('isPaused', '<b style="font:600 14px Inter;color:var(--label2)">Paused</b>')}</div>
<div class="num" style="text-align:center;font:700 ${ip ? 64 : 54}px/1.1 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1.5px;margin:6px 0 10px">{{ liveTime }}<span class="sec">{{ liveTenth }}</span></div>
${wave}
<div style="display:flex;justify-content:center;gap:${ip ? 18 : 10}px;margin:18px 0 6px;flex-wrap:wrap">
<button class="btn btn-gray" onClick="{{ markIt }}" aria-label="Mark moment">${icon('moment', 18)}Mark moment</button>
<button class="btn btn-gray" onClick="{{ livePause }}" aria-label="Pause or resume">${when('isRec', icon('pauseFill', 16) + 'Pause', true)}${when('isPaused', icon('recordFill', 16, { color: '#E5484D' }) + 'Resume')}</button>
<button class="btn btn-danger mo-orb {{ orbCls }}" onClick="{{ liveStop }}" aria-label="Stop">${icon('stopFill', 16)}Stop</button></div>
<div style="display:flex;justify-content:center;gap:6px;margin-bottom:10px;flex-wrap:wrap">${when('aiAsk', `<button class="chip" onClick="{{ open.ask }}">${icon('ask', 15)}Ask ${ai()}</button>`, true)}<button class="chip" onClick="{{ open.route }}">${icon('mic', 15)}Microphone</button><button class="chip" onClick="{{ liveHide }}">${icon('collapse', 15)}Hide</button><button class="chip" onClick="{{ liveCancel }}">Cancel</button></div>
${when('hasLiveMarks', `<div style="display:flex;gap:6px;flex-wrap:wrap;justify-content:center;margin-bottom:8px">${each('liveMarks', 'k', `<button class="mchip" onClick="{{ k.name }}">${icon('moment', 14, { color: 'var(--tint)' })}{{ k.label }} · {{ k.t }}</button>`, 1)}</div>`)}
<div class="card" style="border-radius:22px;padding:16px 18px;margin-top:6px"><div style="display:flex;align-items:center;gap:8px;font:600 13px Inter;color:var(--label2);margin-bottom:6px">${icon('transcript', 16)}Live transcript</div>
${when('lowPow', `<div style="display:flex;align-items:center;gap:10px;background:var(--fill);border-radius:14px;padding:10px 12px;margin-bottom:8px">${icon('battery', 18)}<span style="font:500 13.5px Inter;flex:1">Live transcript paused to save battery. The recording goes on.</span><button class="btn btn-plain btn-s" onClick="{{ lowResume }}">Resume</button></div>`)}
<div class="{{ ltCls }}">${when('liveListening', '<span class="sec" style="font:500 16px/24px Inter">Listening…</span>', true)}${[0, 1, 2, 3].map((i) => when('ll.on' + i, `<div class="lt-line anim-rise"><span class="num sec">{{ ll.at${i} }}</span><span>{{ ll.t${i} }}</span></div>`)).join('')}</div></div>`;
}

function overlays(dev) {
  const ip = dev === 'ipad';
  const X = VX.overlays(dev);
  const pad = `padding:0 ${ip ? 22 : 16}px 22px`;
  const sh = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'close' }, o));
  const msgMenu = `<div class="lift anim-fade" style="background:color-mix(in srgb,var(--bg) 60%,transparent);backdrop-filter:blur(14px);-webkit-backdrop-filter:blur(14px)" onClick="{{ close }}"></div>
<div class="lift" style="pointer-events:none"><div class="bub anim-pop" style="align-self:center;max-width:${ip ? 460 : 340}px;pointer-events:auto"><div class="tx">{{ menuText }}</div></div>
<div style="pointer-events:auto">${S.menu({ style: 'position:relative;width:260px', items: [{ label: 'Copy text', icon: 'copy', onClick: 'mCopy', aria: 'Copy text' }, { label: 'Edit text', icon: 'edit', onClick: 'mEdit', aria: 'Edit text' }, { label: 'Make task', icon: 'tasks', onClick: 'mTask', aria: 'Make task' }, { label: 'Move to note', icon: 'note', onClick: 'mMove', aria: 'Move to note' }, { label: 'Transcribe again', icon: 'transcript', onClick: 'mAgain', aria: 'Transcribe again' }, { sep: true }, { label: 'Delete', icon: 'trash', danger: true, onClick: 'mDel', aria: 'Delete' }] })}</div></div>`;
  const againMenu = `${catcher('close', 69)}<div class="lift" style="pointer-events:none"><div style="pointer-events:auto">${S.menu({ style: 'position:relative;width:280px', items: [{ head: 'Transcribe again' }, { label: 'Same settings', onClick: 'againSame', aria: 'Same settings' }, { label: 'Another model', value: 'Accurate', onClick: 'againModel', aria: 'Another model' }, { label: 'Another language', value: 'German', onClick: 'againLang', aria: 'Another language' }, { sep: true }, { head: 'The new transcript replaces this one.' }] })}</div></div>`;
  const moveTo = sh({ title: 'Move to note', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="${pad}">${group('At the end of a note', [S.listRow({ icon: 'note', iconBg: '#7C5CDB', title: 'Thesis outline', sub: 'Edited Mon', onClick: 'moveGo.end' }), S.listRow({ icon: 'notebook', iconBg: '#3B82F6', title: 'Lecture 14 — Thermodynamics', sub: 'Text block on page 3', onClick: 'moveGo.lec' })])}${group('', [S.listRow({ icon: 'plus', iconBg: '#2E9E6A', title: 'New note', sub: 'In the same folder as this conversation', onClick: 'moveGo.nw' })], 'The audio moves with the text. The voice note leaves this conversation.')}</div>` });
  const editMsg = sh({ title: 'Edit transcript', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'editSave' }, body: `<div style="${pad}"><textarea class="input" rows="5" aria-label="Transcript" value="{{ editTxt }}" onInput="{{ editIn }}"></textarea><div class="list-foot sec">The audio stays as it was.</div></div>` });
  const delMsg = S.alert({ title: 'Delete this voice note?', message: 'The audio goes to Trash for 30 days.', actions: [{ label: 'Cancel', onClick: 'close', kind: 'gray' }, { label: 'Delete', onClick: 'delGo', kind: 'danger' }] });
  const newConv = sh({ title: 'New conversation', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Create', bold: true, onClick: 'ncGo' }, body: `<div style="${pad}"><input class="input" style="width:100%" aria-label="Name" placeholder="Name" value="{{ ncName }}" onInput="{{ ncIn }}"><div class="list-foot sec">For example per course or project.</div></div>` });
  const speed = S.menu({ style: (ip ? 'left:640px;top:250px' : 'left:20px;top:330px') + ';z-index:90;width:200px', items: [{ head: 'Playback speed' }, { label: '1×', check: 'speedC.a', onClick: 'setSpeed.a', aria: 'Speed 1' }, { label: '1.25×', check: 'speedC.b', onClick: 'setSpeed.b', aria: 'Speed 1.25' }, { label: '1.5×', check: 'speedC.c', onClick: 'setSpeed.c', aria: 'Speed 1.5' }, { label: '2×', check: 'speedC.d', onClick: 'setSpeed.d', aria: 'Speed 2' }] });
  const opts = sh({ title: 'Playback', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${S.list([sw('Skip silence', 'skipSil', 'skipF'), sw('Show ink while playing', 'showInk', 'showInkF'), sw('Follow page', 'followPage', 'followF'), sw('Lead-in when you tap a stroke', 'leadIn', 'leadF', 'Starts 2 seconds early'), sw('Keep playing after leaving the notebook', 'keepPlay', 'keepF')])}<div class="list-foot sec">The playback position is remembered on every device.</div>
<div class="list-label" style="display:flex;align-items:center;gap:8px">AI ${ai()}</div>${S.list([sw('Summaries', 'aiSum', 'aiSumF', 'Summary of a transcript, with times'), sw('Ask during a recording', 'aiAsk', 'aiAskF', 'Questions answered from the transcript')])}<div class="list-foot sec">Recording, transcripts, search and speakers work without AI. All AI switches are in Settings › AI.</div></div>` });
  const pmore = S.menu({ style: (ip ? 'right:24px;top:88px' : 'right:16px;top:104px') + ';z-index:90;width:290px', items: [{ label: 'Rename', icon: 'rename', onClick: 'open.ren', aria: 'Rename recording' }, { label: 'Export audio', icon: 'export', onClick: 'open.export', aria: 'Export audio' }, { label: 'Copy time link', icon: 'link', onClick: 'copyLink', aria: 'Copy time link' }, { label: 'Make flashcard', icon: 'flashcard', onClick: 'open.card', aria: 'Make flashcard' }, { label: 'Audio usage', icon: 'stats', onClick: 'open.usage', aria: 'Audio usage' }, { sep: true }, { label: 'Clear audio timestamps', icon: 'eraser', onClick: 'open.clearTs', aria: 'Clear audio timestamps' }, { label: 'Delete', icon: 'trash', danger: true, onClick: 'open.delRec', aria: 'Delete recording' }] });
  const exp = sh({ title: 'Export', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Export', bold: true, onClick: 'expGo' }, body: `<div style="${pad}"><div class="list-label">Transcript as</div>${S.segmented([{ label: 'Markdown', onClick: 'setExp.md', on: 'expFmt.md' }, { label: 'Plain text', onClick: 'setExp.txt', on: 'expFmt.txt' }, { label: 'WebVTT', onClick: 'setExp.vtt', on: 'expFmt.vtt' }, { label: 'SRT', onClick: 'setExp.srt', on: 'expFmt.srt' }], { small: true })}<div class="list" style="margin-top:14px">${sw('Times', 'expTimes', 'expTimesF')}${sw('Speaker names', 'expSpk', 'expSpkF')}</div>${group('Audio', [S.listRow({ title: 'Export audio only', sub: 'M4A · 38 MB', onClick: 'expGo' }), S.listRow({ title: 'Export with transcript', sub: 'M4A and the transcript in one folder', onClick: 'expGo' })])}</div>` });
  const spk = sh({ title: 'Identify speakers', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Start', bold: true, onClick: 'spkGo' }, body: `<div style="${pad}"><div class="list-label">How many people speak</div>${S.segmented([{ label: 'Automatic', onClick: 'setSpk.auto', on: 'spkC.auto' }, { label: '2', onClick: 'setSpk.two', on: 'spkC.two' }, { label: '3', onClick: 'setSpk.three', on: 'spkC.three' }, { label: '4', onClick: 'setSpk.four', on: 'spkC.four' }], { small: true })}<div class="list-foot sec">Uses the speaker model on this device. Names you give are kept.</div></div>` });
  const name = sh({ title: 'Name this speaker', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'nameSave' }, body: `<div style="${pad}"><input class="input" style="width:100%" aria-label="Speaker name" placeholder="Name" value="{{ nameIn }}" onInput="{{ nameType }}"><div class="list-label">People in this recording</div><div style="display:flex;gap:6px"><button class="chip" onClick="{{ nameLena }}" aria-label="Name Lena">Lena</button></div><div class="list-foot sec">The name is used for every line this person says. You can move a single line to another speaker from its menu.</div></div>` });
  const ren = sh({ title: 'Rename recording', detent: 'small', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'renGo' }, body: `<div style="${pad}"><input class="input" style="width:100%" aria-label="Recording name" value="{{ renTxt }}"></div>` });
  const delRec = S.alert({ title: 'Delete this recording?', message: 'Ink written during it can keep its time stamps, so you can import the audio again later.', actions: [{ label: 'Delete recording only', onClick: 'delRecOnly', kind: 'danger' }, { label: 'Delete recording and time stamps', onClick: 'delRecAll', kind: 'danger' }, { label: 'Cancel', onClick: 'close', kind: 'gray' }] });
  const clearTs = S.alert({ title: 'Clear audio timestamps?', message: 'Ink in this notebook stops linking to its recordings. The recordings stay.', actions: [{ label: 'Cancel', onClick: 'close', kind: 'gray' }, { label: 'Clear', onClick: 'clearTs', kind: 'danger' }] });
  const usage = sh({ title: 'Audio usage', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${group('On this iPad', [S.listRow({ title: 'Lecture 14 — Thermodynamics', value: '68 MB' }), S.listRow({ title: 'Thesis', value: '151 MB' }), S.listRow({ title: 'Voice notes', value: '4 MB' }), S.listRow({ title: 'Inbox', value: '0.7 MB' })], 'Audio is AAC, 48 kHz mono. Removing audio from this device keeps it on your other devices.')}</div>` });
  const card = sh({ title: 'New flashcard', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Add', bold: true, onClick: 'cardGo' }, body: `<div style="${pad}"><div class="list-label">Front</div><div class="card" style="border-radius:16px;padding:12px;display:flex;gap:10px;align-items:center">${icon('playFill', 16, { color: 'var(--tint)' })}<span style="font:500 15px Inter">Clip {{ posTxt }} – 0:13 later</span></div><div class="list-label" style="margin-top:12px">Back</div><textarea class="input" rows="2" aria-label="Back">The mount warms up during the first hour, so the drift is thermal.</textarea></div>` });
  const sum = sh({ title: 'Summary', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><div style="display:flex;gap:8px;align-items:center;margin-bottom:10px">${ai()}<span class="sec" style="font:500 13px Inter;flex:1">From the transcript</span><button class="btn btn-plain btn-s" onClick="{{ aiSumOff }}">Turn off</button></div>
${when('sumWait', `<div style="display:flex;gap:8px;align-items:center;font:500 15px Inter" class="sec">${icon('sync', 16, { cls: 'anim-spin' })}Summarizing…</div>`, true)}
${when('sumOn', `<div class="anim-rise" style="font:500 15.5px/23px Inter"><p style="margin:0 0 10px">The drift of about 40 nm in ten minutes is most likely thermal: the mount warms up in the first hour <button class="mchip" onClick="{{ askJump }}">0:18</button></p><p style="margin:0 0 10px">Next run uses the new mount, logs the stage temperature every minute, and takes the full 10^5 cycles on Thursday and Friday.</p><p style="margin:0">Tasks: book the trap; Lena sends the calibration file tonight.</p></div><button class="btn btn-tinted btn-wide" style="margin-top:14px" onClick="{{ toNote }}">${icon('note', 16)}Add to the note</button>`)}</div>` });
  const ask = sh({ title: 'Ask about this recording', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><div style="display:flex;gap:8px;align-items:center;margin-bottom:10px">${ai()}<span class="sec" style="font:500 13px Inter">Answers come from the transcript, also while you record.</span></div>
<input class="input" style="width:100%" aria-label="Question" placeholder="Ask a question" value="{{ askQ }}" onInput="{{ askIn }}">
<div style="display:flex;gap:6px;margin-top:8px;flex-wrap:wrap"><button class="chip" onClick="{{ askSend }}" aria-label="Why is the drift thermal">Why is the drift thermal?</button></div>
${when('asked', `<div class="card anim-rise" style="border-radius:18px;padding:14px 16px;margin-top:12px;font:500 15px/22px Inter">Dr. Okafor says the mount warms up during the first hour, and the drift always goes one way, which points to heat, not the laser. <button class="mchip" onClick="{{ askJump }}" aria-label="Play from 0:18">${icon('playFill', 12, { color: 'var(--tint)' })}0:18</button><div class="sec" style="font:500 12.5px Inter;margin-top:8px">The question is kept in the transcript file.</div></div>`)}</div>` });
  const models = sh({ title: 'Speech models', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><div class="sec" style="font:500 14px/20px Inter;margin:0 4px 10px">Speech is turned into text on this device. Three models are suggested for this iPad.</div>
<div class="list">${each('tiers', 'm', `<div class="mdl"><span style="flex:1;min-width:0"><b>{{ m.name }}</b><sc-if value="{{ m.rec }}" hint-placeholder-val="{{ false }}"> <span class="qst run">Recommended</span></sc-if><small>{{ m.size }} · {{ m.mem }}<sc-if value="{{ m.nofit }}" hint-placeholder-val="{{ false }}"> · <span style="color:var(--danger)">Needs more memory than this device has</span></sc-if><sc-if value="{{ m.old }}" hint-placeholder-val="{{ false }}"> · Not used for 90 days</sc-if></small>
<sc-if value="{{ m.dl }}" hint-placeholder-val="{{ false }}"><div style="display:flex;align-items:center;gap:8px;margin-top:6px"><div class="progress" style="flex:1;{{ m.dlStyle }}"><i></i></div><span class="num sec" style="font:600 12px Inter">{{ m.dlPct }} %</span></div></sc-if></span>
<sc-if value="{{ m.idle }}" hint-placeholder-val="{{ true }}"><button class="btn btn-tinted btn-s" onClick="{{ m.get }}" aria-label="Download {{ m.name }}">${icon('download', 14)}Get</button></sc-if>
<sc-if value="{{ m.dl }}" hint-placeholder-val="{{ false }}"><button class="btn btn-gray btn-s" onClick="{{ m.pause }}"><sc-if value="{{ m.dlRun }}" hint-placeholder-val="{{ true }}">Pause</sc-if><sc-if value="{{ m.dlPaused }}" hint-placeholder-val="{{ false }}">Resume</sc-if></button></sc-if>
<sc-if value="{{ m.newer }}" hint-placeholder-val="{{ false }}"><button class="btn btn-tinted btn-s" onClick="{{ m.upd }}">Update</button></sc-if>
<sc-if value="{{ m.inst }}" hint-placeholder-val="{{ false }}"><span style="color:var(--ok, #2E9E6A);display:flex;align-items:center;gap:6px">${icon('checkCircle', 18)}<button class="btn btn-plain btn-s" style="color:var(--danger)" onClick="{{ m.del }}" aria-label="Delete {{ m.name }}">Delete</button></span></sc-if></div>`, 6)}</div>
${group('Speaker model', [`<div class="mdl"><span style="flex:1"><b>Speaker model</b><small>Tells voices apart · 38 MB</small>${when('spkDl', `<div style="display:flex;align-items:center;gap:8px;margin-top:6px"><div class="progress" style="flex:1;{{ dlStyle }}"><i></i></div></div>`)}</span>${when('spkIdle', `<button class="btn btn-tinted btn-s" onClick="{{ spkGet }}">${icon('download', 14)}Get</button>`, true)}${when('spkModel', `<span style="color:#2E9E6A">${icon('checkCircle', 18)}</span>`)}</div>`])}
${group('', [sw('Download on Wi-Fi only', 'wifiOnly', 'wifiF')], 'The Apple on-device recognizer is used while no model is downloaded.')}</div>` });
  const queue = sh({ title: 'Transcription queue', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><div class="list">${each('queue', 'j', `<div class="mdl"><span style="flex:1;min-width:0"><b>{{ j.title }}</b><small>{{ j.sub }}</small></span><span class="{{ j.cls }}">{{ j.st }}</span><sc-if value="{{ j.retry }}" hint-placeholder-val="{{ false }}"><button class="btn btn-plain btn-s" onClick="{{ j.retryGo }}">Retry</button></sc-if></div>`, 5)}</div>
<div class="list" style="margin-top:14px">${sw('Pause when the device is hot or low on battery', 'qPaused', 'qPauseF')}</div>
<div class="list-label">Options for new transcripts</div>${S.segmented([{ label: 'Detect language', onClick: 'setLang.auto', on: 'langC.auto' }, { label: 'English', onClick: 'setLang.en', on: 'langC.en' }, { label: 'German', onClick: 'setLang.de', on: 'langC.de' }], { small: true })}
<div class="list" style="margin-top:10px">${sw('Translate to English', 'transEn', 'transEnF')}${sw('Use words from the note', 'vocab', 'vocabF', 'Names and terms from the notebook help the model')}${sw('Live transcript while recording', 'liveTr', 'liveTrF')}${S.listRow({ title: 'Model', value: 'Standard', chevron: true, onClick: 'open.models' })}${S.listRow({ title: 'Threads', value: '4' })}</div></div>` });
  const noMem = S.alert({ title: 'Not enough memory', message: 'Very accurate needs 5.8 GB of memory. Accurate fits this iPad and is almost as good.', actions: [{ label: 'OK', onClick: 'close', kind: 'filled' }] });
  const cancelRec = S.alert({ title: 'Cancel this recording?', message: 'The audio recorded so far is discarded.', actions: [{ label: 'Keep recording', onClick: 'close', kind: 'gray' }, { label: 'Discard', onClick: 'cancelGo', kind: 'danger' }] });
  const markName = sh({ title: 'Name this moment', detent: 'small', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'markSave' }, body: `<div style="${pad}"><input class="input" style="width:100%" aria-label="Moment name" placeholder="Booking" value="{{ markIn }}" onInput="{{ markType }}"></div>` });
  const route = S.menu({ style: (ip ? 'left:760px;top:400px' : 'left:60px;top:430px') + ';z-index:90;width:260px', items: [{ head: 'Microphone' }, { label: ip ? 'iPad Microphone' : 'iPhone Microphone', check: 'route.ipad', onClick: 'setRoute.ipad', aria: 'Built-in microphone' }, { label: 'AirPods Pro', check: 'route.pods', onClick: 'setRoute.pods', aria: 'AirPods Pro' }, { label: 'USB microphone', check: 'route.usb', onClick: 'setRoute.usb', aria: 'USB microphone' }] });
  const micOff = S.alert({ title: 'Microphone access is off', message: 'Inkstead needs the microphone to record. Turn it on in Settings › Privacy › Microphone.', actions: [{ label: 'Not now', onClick: 'close', kind: 'gray' }, { label: 'Open Settings', onClick: 'close', kind: 'filled' }] });
  const imp = sh({ title: 'Import audio', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="${pad}">${group('Recent files', [S.listRow({ icon: 'waveform', iconBg: '#3B82F6', title: 'Interview.m4a', sub: 'Downloads · 24 MB', onClick: 'importGo' }), S.listRow({ icon: 'waveform', iconBg: '#3B82F6', title: 'Seminar_part2.aac', sub: 'iCloud Drive · 11 MB', onClick: 'importGo' })], 'M4A and ADTS AAC files. They join the transcription queue.')}</div>` });
  const vmore = S.menu({ style: (ip ? 'left:636px;bottom:84px;--origin:bottom left' : 'left:14px;bottom:96px;--origin:bottom left') + ';z-index:90;width:240px', items: [{ label: 'Take photo', icon: 'camera', onClick: 'close' }, { label: 'Choose photo', icon: 'image', onClick: 'close' }] });
  return [
    when('ov.msg', msgMenu), when('ov.again', againMenu), when('ov.moveTo', moveTo), when('ov.editMsg', editMsg), when('ov.delMsg', delMsg), when('ov.newConv', newConv),
    when('ov.speed', catcher('close', 85) + speed), when('ov.opts', opts), when('ov.pmore', catcher('close', 85) + pmore), when('ov.export', exp), when('ov.spk', spk), when('ov.name', name), when('ov.ren', ren),
    when('ov.delRec', X.delRec), when('ov.clearTs', X.clearTs), when('ov.usage', X.usage), when('ov.moments', X.moments), when('ov.card', card), when('ov.sum', sum), when('ov.ask', ask), when('ov.models', models), when('ov.queue', queue),
    when('ov.noMem', noMem), when('ov.cancelRec', cancelRec), when('ov.markName', markName), when('ov.route', catcher('close', 85) + route), when('ov.micOff', micOff), when('ov.import', X.imp), when('ov.vmore', catcher('close', 85) + vmore),
  ].join('\n');
}

const livePill = (dev) => when('livePill', `<button class="glass thick anim-rise" onClick="{{ liveShow }}" aria-label="Show recording" style="position:absolute;${dev === 'ipad' ? 'left:50%;margin-left:-110px;top:28px' : 'left:50%;margin-left:-100px;top:112px'};width:${dev === 'ipad' ? 220 : 200}px;height:44px;border-radius:22px;border:0;display:flex;align-items:center;justify-content:center;gap:8px;z-index:40;cursor:pointer;color:var(--label)"><span class="recdot anim-pulse"></span><b class="num" style="font:600 14px Inter">Recording {{ liveTime }}</b></button>`);

// iPad: the detail column is a sibling of the list, so a pick crossfades it (fade token) instead of sliding a page in;
// the conversation name swaps in (kit/motion.js).
function ipadBody() {
  return `${S.statusBar('ipad')}${S.sidebarEcho()}${S.ipadSidebar({ active: 'voice' })}
<div class="vcol" style="left:288px;width:330px;padding:70px 6px 30px 8px"><div style="font:700 30px/36px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.6px;margin:0 4px 14px">Voice notes</div>${listCol('ipad')}</div>
<div style="position:absolute;left:626px;top:16px;bottom:16px;width:1px;background:var(--sep)"></div>
${when('is.conv', `<div class="anim-fade" style="position:absolute;left:640px;right:24px;top:30px;font:700 22px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.4px"><span data-roll="swap">{{ convName }}</span></div>
<div class="vcol anim-fade" style="left:640px;right:24px;padding:86px 4px 110px">${chatView('ipad')}</div>${composer('ipad')}
${S.ipadToolbar([[{ icon: 'record', label: 'New recording', onClick: 'liveStart' }, { icon: 'transcript', label: 'Transcription queue', onClick: 'open.queue' }, { icon: 'download', label: 'Speech models', onClick: 'open.models' }]], { right: 24 })}`, true)}
${when('is.player', `<div class="vcol anim-fade" style="left:640px;right:24px;padding:92px 18px 30px 22px">${playerView('ipad')}</div>${S.ipadToolbar([[{ icon: 'share', label: 'Export', onClick: 'open.export' }, { icon: 'more', label: 'More', onClick: 'open.pmore' }]], { right: 24 })}`)}
${when('is.live', `<div class="vcol anim-fade" style="left:640px;right:24px;padding:70px 22px 30px">${liveView('ipad')}</div>`)}
${livePill('ipad')}${overlays('ipad')}${toastSlot(100)}`;
}

function iphoneBody() {
  const home = `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div>${S.iphoneNavBar({ large: true, title: 'Voice', trailing: [{ icon: 'gear', label: 'Settings', href: S.href('iphone', 'Settings') }, { icon: 'record', label: 'New recording', onClick: 'liveStart' }] })}
<div class="vcol anim-page" style="left:0;right:0;top:160px;padding:0 12px 140px">${listCol('iphone')}</div><div class="tabbar-fade"></div>${S.iphoneTabBar({ active: 'voice' })}`;
  const conv = `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div>${S.iphoneNavBar({ title: '{{ convName }}', leading: [{ icon: 'back', label: 'Voice', onClick: 'back' }], trailing: [{ icon: 'record', label: 'New recording', onClick: 'liveStart' }] })}
<div class="vcol anim-page" style="left:0;right:0;top:110px;padding:6px 14px 120px 10px">${chatView('iphone')}</div>${composer('iphone')}`;
  const player = `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div>${S.iphoneNavBar({ title: '', leading: [{ icon: 'back', label: 'Voice', onClick: 'back' }], trailing: [{ icon: 'share', label: 'Export', onClick: 'open.export' }, { icon: 'more', label: 'More', onClick: 'open.pmore' }] })}
<div class="vcol anim-page" style="left:0;right:0;top:110px;padding:4px 32px 40px">${playerView('iphone')}</div>`;
  const live = `<div class="anim-page" style="position:absolute;inset:0;background:var(--bg2)"></div><div class="vcol anim-page" style="left:0;right:0;top:56px;padding:4px 16px 40px">${liveView('iphone')}</div>`;
  return `${when('is.home', home, true)}${when('is.conv', conv)}${when('is.player', player)}${when('is.live', live)}${S.statusBar('iphone')}${livePill('iphone')}${overlays('iphone')}${toastSlot(120)}${S.homeIndicator()}`;
}

function build(device) {
  const ip = device === 'ipad';
  const st = { dev: device, scr: ip ? 'conv' : 'home', conv: 'inbox', msgs: D.msgs, rec: 'lab', pos: 12, playing: false, speed: 1, replay: 'dim', showInk: true, ov: null, q: '', installed: { vfast: true, std: true, acc: false }, lowPow: false, names: {} };
  const logic = L.logicFrom(VoiceLogic, D).replace('vals() {', 'vals() {\n    this.D;') + VX.logic();
  const html = L.page.artboard({ title: `Lumen · ${ip ? 'iPad' : 'iPhone'} · Voice`, w: ip ? 1180 : 402, h: ip ? 820 : 874, ink: true, state: st, body: ip ? ipadBody() : iphoneBody(), logic, extraCss: CSS + VX.VXCSS, props: { micOff: { editor: 'boolean', default: false } }, rootStyle: ip ? 'background:var(--bg2)' : '' });
  return L.out(device, 'Voice', html);
}
build('ipad');
build('iphone');
