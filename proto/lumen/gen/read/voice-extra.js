// Voice extras (round 2b): write along with an imported recording, labels on marked moments,
// recording clean-up (repair_recordings) and audio usage per notebook on this device.
'use strict';
const L = require('./lib');
const { S, K, icon, when, each, sw, group } = L;

const VXCSS = `
.us-bar{display:flex;height:12px;border-radius:6px;overflow:hidden;gap:2px;margin-top:14px}
.us-key{display:flex;align-items:center;gap:6px;font:500 12.5px Inter;color:var(--label2)}
.us-key i{width:9px;height:9px;border-radius:3px;display:block}
.mo-row{display:flex;align-items:center;gap:10px;padding:8px 12px}
.mo-row+.mo-row{border-top:.5px solid var(--sep)}
.wa-note{display:flex;gap:10px;align-items:flex-start;padding:12px 14px;border-radius:16px;background:var(--tint-soft);font:500 13.5px/19px Inter;margin:0 0 10px}
`;

// Usage on this device per notebook (sizes in MB).
const USAGE = [
  { id: 'lec', name: 'Lecture 14 — Thermodynamics', color: '#E8772E', recs: [['l1', 'Lecture 14 audio', 'Today 9:00 · 1:12:40', 41], ['l2', 'Lecture 13 audio', 'Thu 4 Dec · 1:08:02', 27]] },
  { id: 'thesis', name: 'Thesis', color: '#7C5CDB', recs: [['t1', 'Supervisor call 21 Nov', '1:49:10', 58], ['t2', 'Group meeting 14 Nov', '1:10:31', 37], ['t3', 'Seminar 5 Dec', 'Fri 5 Dec · 55:02', 32], ['t4', 'Lab meeting 3 Dec', 'Wed 3 Dec · 42:18', 24]] },
  { id: 'inbox', name: 'Inbox', color: '#3B82F6', recs: [['i1', 'Pocket 2 Dec', 'Tue 2 Dec · 0:47', 0.7]] },
];

function overlays(dev) {
  const ip = dev === 'ipad';
  const pad = `padding:0 ${ip ? 22 : 16}px 22px`;
  const sh = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'close' }, o));
  const here = ip ? 'iPad' : 'iPhone';
  const backBtn = (label, h) => `<button class="btn btn-plain" style="padding-left:0" onClick="{{ ${h} }}">${icon('back', 18, { sw: 2 })}${label}</button>`;

  const impPick = group('Recent files', [S.listRow({ icon: 'waveform', iconBg: '#3B82F6', title: 'Interview.m4a', sub: 'Downloads · 24 MB · 24:10', chevron: true, onClick: 'impPick.a' }), S.listRow({ icon: 'waveform', iconBg: '#3B82F6', title: 'Seminar_part2.aac', sub: 'iCloud Drive · 11 MB · 18:02', chevron: true, onClick: 'impPick.b' })], 'M4A and ADTS AAC files.');
  const impWhat = `<div class="anim-page">${backBtn('Files', 'impBack')}
<div class="card" style="border-radius:18px;padding:12px 14px;display:flex;gap:12px;align-items:center;margin:4px 0 4px"><span class="row-icon" style="background:#3B82F6;color:#fff;width:34px;height:34px;border-radius:10px;display:grid;place-items:center">${icon('waveform', 18, { color: '#fff' })}</span><span style="flex:1"><b style="font:600 15.5px Inter;display:block">{{ impFile.name }}</b><span class="sec" style="font:500 13px Inter">{{ impFile.sub }}</span></span></div>
${group('What do you want to do?', [S.listRow({ icon: 'transcript', iconBg: '#7C5CDB', title: 'Add to Recordings', sub: 'Transcribed on this device, then searchable', onClick: 'importGo' }), S.listRow({ icon: 'pen', iconBg: '#E8772E', title: 'Write along in a notebook', sub: 'Play it and take notes. Your ink gets its times.', chevron: true, onClick: 'impAlongF' })])}
${when('impAlong', `<div class="anim-rise">${group('Write along in', [S.listRow({ icon: 'notebook', iconBg: '#E8772E', title: 'Lecture 14 — Thermodynamics', sub: 'New page after page 3', onClick: 'impGo.lec' }), S.listRow({ icon: 'notebook', iconBg: '#7C5CDB', title: 'Thesis', sub: 'New page at the end', onClick: 'impGo.thesis' })], 'The recording is added to that notebook. Tap any stroke later to play from the moment you wrote it.')}</div>`)}</div>`;
  const imp = sh({ title: 'Import audio', detent: 'large', leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="${pad}">${when('impFileOn', impWhat)}${when('impFileOff', impPick, true)}</div>` });

  const moments = sh({ title: 'Moments', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'momDone' }, body: `<div style="${pad}"><div class="sec" style="font:500 14px/20px Inter;margin:0 4px 10px">Moments you marked while recording. A label makes them easy to find in the recording and in search.</div>
<div class="list">${each('momRows', 'k', `<div class="mo-row"><button class="mchip" onClick="{{ k.go }}" aria-label="Play from {{ k.t }}">${icon('playFill', 12, { color: 'var(--tint)' })}<span class="num">{{ k.t }}</span></button><input class="input" style="flex:1;height:40px;min-width:0" aria-label="Label for {{ k.t }}" placeholder="Add a label" value="{{ k.label }}" onInput="{{ k.type }}"></div>`, 4)}</div>
<div class="list-foot sec">Labels are saved with the recording and sync to your other devices.</div></div>` });

  const usHome = `<div class="anim-fade"><div class="card" style="border-radius:20px;padding:16px 18px"><div class="sec t-footnote">Audio on this ${here}</div><div class="num" style="font:700 30px/36px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.6px">{{ usTotal }}</div>
<div class="us-bar">${each('usNbs', 'n', '<i style="{{ n.bar }}"></i>', 3)}<i style="flex:4;background:var(--fill3)"></i></div>
<div style="display:flex;gap:14px;flex-wrap:wrap;margin-top:10px">${each('usNbs', 'n', '<span class="us-key"><i style="{{ n.dot }}"></i>{{ n.short }}</span>', 3)}<span class="us-key"><i style="background:var(--fill3)"></i>Voice notes</span></div></div>
<div class="list-label">By notebook</div><div class="list">${each('usNbs', 'n', `<button class="row" style="width:100%;border:0;background:none;text-align:left;cursor:pointer;color:var(--label)" onClick="{{ n.go }}" aria-label="{{ n.name }}"><span class="row-main"><span class="row-title" style="display:block">{{ n.name }}</span><span class="row-sub">{{ n.sub }}</span></span><span class="row-value sec num">{{ n.size }}</span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></button>`, 3)}
<div class="row"><span class="row-main"><span class="row-title" style="display:block">Voice notes</span><span class="row-sub">23 voice notes in 4 conversations</span></span><span class="row-value sec num">4 MB</span></div></div>
<div class="list-foot sec">Recordings are AAC, 48 kHz mono.</div>
<div class="list-label">Clean up</div><div class="list"><div class="row"><span class="row-main"><span class="row-title" style="display:block">Check recordings</span><span class="row-sub">Repairs recordings cut off by a crash</span></span>${when('rpRun', `<span class="anim-spin tint" style="display:flex">${icon('sync', 20)}</span>`)}${when('rpIdle', `<button class="btn btn-tinted btn-s" onClick="{{ rpGo }}">Check</button>`, true)}</div></div>
${when('rpDone', `<div class="card anim-rise" style="border-radius:18px;padding:14px 16px;margin-top:10px;font:500 14px/20px Inter"><div style="display:flex;gap:8px;align-items:center;font:600 15px Inter;margin-bottom:6px"><span style="color:var(--success);display:flex">${icon('checkCircle', 18)}</span>Checked 8 recordings</div>
<div>Pocket 2 Dec was cut off by a crash. It is repaired and plays to 0:47.</div><div class="sec" style="margin-top:4px">2 leftover pieces removed · 3.1 MB freed.</div></div>`)}
<div class="list-foot sec">Inkstead also does this when it starts after a crash.</div></div>`;
  const usDetail = `<div class="anim-page">${backBtn('All notebooks', 'usBack')}
<div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif;margin:4px 0 2px">{{ usCur.name }}</div><div class="sec" style="font:500 14px Inter;margin-bottom:4px">{{ usCur.sub }} · {{ usCur.size }}</div>
<div class="list-label">Recordings</div><div class="list">${each('usRecs', 'x', `<div class="row"><span class="row-main"><span class="row-title" style="display:block">{{ x.title }}</span><span class="row-sub">{{ x.sub }}</span></span><span class="row-value sec num">{{ x.size }}</span><button class="btn btn-plain btn-icon" style="width:40px;height:40px;color:var(--danger)" onClick="{{ x.del }}" aria-label="Delete {{ x.title }}">${icon('trash', 18)}</button></div>`, 3)}${when('usNoRecs', '<div class="row"><span class="row-main sec">No recordings left in this notebook</span></div>')}</div>
<div class="list-label">Timestamps</div><div class="list">${when('usCur.cleared', `<div class="row"><span class="row-main"><span class="row-title" style="display:block">Timestamps cleared</span><span class="row-sub">Ink here no longer plays audio</span></span></div>`)}${when('usCur.notCleared', `<button class="row" style="width:100%;border:0;background:none;text-align:left;cursor:pointer;color:var(--danger)" onClick="{{ usClear }}"><span class="row-main"><span class="row-title" style="display:block;color:var(--danger)">Clear audio timestamps</span><span class="row-sub">Recordings and ink stay</span></span></button>`, true)}</div></div>`;
  const usage = sh({ title: 'Audio usage', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${when('usDetail', usDetail)}${when('usHomeOn', usHome, true)}</div>` });

  const delRec = S.alert({ title: 'Delete “{{ delTitle }}”?', message: 'Ink written during it can keep its time stamps, so you can import the audio again later.', actions: [{ label: 'Delete recording only', onClick: 'delRecOnly', kind: 'danger' }, { label: 'Delete recording and time stamps', onClick: 'delRecAll', kind: 'danger' }, { label: 'Cancel', onClick: 'delCancel', kind: 'gray' }] });
  const clearTs = S.alert({ title: 'Clear audio timestamps?', message: 'Ink in {{ tsNb }} stops linking to its recordings. The recordings and the ink stay.', actions: [{ label: 'Cancel', onClick: 'tsCancel', kind: 'gray' }, { label: 'Clear', onClick: 'clearTs', kind: 'danger' }] });
  return { imp, moments, usage, delRec, clearTs };
}

// Page used while writing along with an imported recording.
function alongPage(dev) {
  const ip = dev === 'ipad'; const W = ip ? 470 : 338, H = ip ? 330 : 300;
  return when('isImp', `<div class="list-label" style="margin:14px 4px 6px">{{ impPage }}</div>
${when('along', `<div class="wa-note anim-rise"><span class="tint" style="display:flex;margin-top:1px">${icon('pen', 18)}</span><span>Writing along with <b>{{ rTitle }}</b>. Ink you write while it plays gets its times, as if you had written it during the recording.</span></div>`)}
<div class="pageink paper-lined" style="height:${H}px;--gap:30px">${when('along', `<div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(W, H, 'ink')}${S.inkSelBar('ink', 'bar')}</div>`)}
${when('notAlong', `<div class="sec" style="position:absolute;left:0;right:0;bottom:12px;text-align:center;font:500 13px Inter;pointer-events:none">Turn on Write along to write on this page</div>`)}</div>
<div class="list" style="margin-top:10px">${sw('Write along with this recording', 'along', 'alongF', 'New ink gets this recording’s times')}</div>
${when('along', `<div style="display:flex;justify-content:center;margin-top:10px">${S.inkBar({ v: 'bar', tools: ['ballpoint', 'highlighter', 'eraser'], colors: ['a', 'r', 'b'], widths: false, size: 40 })}</div>`)}`);
}

const impQueued = `${when('impQueued', `<div style="padding:20px 6px"><div style="font:600 16px Inter">Transcript comes later</div><div class="sec" style="font:500 14px/20px Inter;margin-top:6px">{{ rTitle }} is in the transcription queue. Writing along works now.</div><button class="btn btn-gray btn-s" style="margin-top:10px" onClick="{{ open.queue }}">Show the queue</button></div>`)}`;

/* eslint-disable no-unused-vars */
class VoiceExtra {
  vxVals(r, f, ph) {
    const st = this.state;
    // import
    const files = { a: { name: 'Interview.m4a', title: 'Interview', sub: 'Downloads · 24 MB · 24:10', total: 1450, dur: '24:10' }, b: { name: 'Seminar_part2.aac', title: 'Seminar part 2', sub: 'iCloud Drive · 11 MB · 18:02', total: 1082, dur: '18:02' } };
    const file = files[st.impFile] || files.a;
    const impGo = (nb, page) => () => {
      this.stopPlay();
      this.setState({ impRec: { id: 'imp', title: file.title, when: 'Imported now', dur: file.dur, total: file.total, in: nb, state: 'impq', imp: true, page }, rec: 'imp', scr: 'player', pos: 0, playing: false, along: true, ov: null, impFile: null, impAlong: false, tq: '' });
      this.toastShow('Press play and write along');
    };
    // moments
    const markSrc = (st.marksX || {})[r.id] || (this.D.marks[r.id] || []);
    const setLabel = (i) => (e) => { const all = Object.assign({}, this.state.marksX); const list = (all[r.id] || markSrc).map((m) => m.slice()); list[i][1] = e.target.value; all[r.id] = list; this.setState({ marksX: all }); };
    // usage
    const del = st.usDel || {}; const cleared = st.usCleared || {};
    const U = this.UX;
    const nbs = U.map((n) => { const recs = n.recs.filter((x) => !del[x[0]]); const mb = recs.reduce((a, x) => a + x[3], 0); return { id: n.id, name: n.name, short: n.name.split(' — ')[0], mb, recs, color: n.color, cleared: !!cleared[n.id] }; });
    const totalMb = nbs.reduce((a, n) => a + n.mb, 0) + 4;
    const mbTxt = (x) => (x < 1 ? x.toFixed(1) : Math.round(x)) + ' MB';
    const cur = nbs.find((n) => n.id === st.usNb);
    const rp = st.rp || 0;
    const delTarget = st.delFrom === 'usage' ? (U.flatMap((n) => n.recs).find((x) => x[0] === st.delId) || [, r.title])[1] : r.title;
    return {
      // import
      impFileOn: !!st.impFile, impFileOff: !st.impFile, impFile: { name: file.name, sub: file.sub }, impPick: { a: this.on({ impFile: 'a', impAlong: false }), b: this.on({ impFile: 'b', impAlong: false }) },
      impBack: this.on({ impFile: null, impAlong: false }), impAlong: !!st.impAlong, impAlongF: this.on({ impAlong: true }),
      impGo: { lec: impGo('Lecture 14 — Thermodynamics', 'Lecture 14 — Thermodynamics, page 4 · new'), thesis: impGo('Thesis', 'Thesis, page 12 · new') },
      importGo: () => { this.setState({ ov: null, impFile: null }); this.toastShow('Importing ' + file.name + '. It joins the transcription queue.'); },
      isImp: !!r.imp, impPage: r.page || '', impQueued: r.state === 'impq',
      // moments
      hasMarks: markSrc.length > 0,
      marks: markSrc.map((m) => ({ t: f(m[0]), label: m[1] || 'Moment', go: this.seek(m[0]), style: 'left:' + Math.round(m[0] / r.total * (ph ? 338 : 470)) + 'px' })),
      momRows: markSrc.map((m, i) => ({ t: f(m[0]), label: m[1], type: setLabel(i), go: () => { this.setState({ pos: m[0] }); } })),
      momDone: () => { this.setState({ ov: null }); this.toastShow('Moment labels saved'); },
      // usage
      usTotal: mbTxt(totalMb), usDetail: !!cur, usHomeOn: !cur, notAlong: !st.along,
      usNbs: nbs.map((n) => ({ name: n.name, short: n.short, size: mbTxt(n.mb), sub: n.recs.length + (n.recs.length === 1 ? ' recording' : ' recordings') + (n.cleared ? ' · timestamps cleared' : ''), bar: 'flex:' + Math.max(1, n.mb) + ';background:' + n.color, dot: 'background:' + n.color, go: () => this.setState({ usNb: n.id }) })),
      usCur: cur ? { name: cur.name, size: mbTxt(cur.mb), sub: cur.recs.length + (cur.recs.length === 1 ? ' recording' : ' recordings'), cleared: cur.cleared, notCleared: !cur.cleared } : { name: '', size: '', sub: '', cleared: false, notCleared: true },
      usRecs: cur ? cur.recs.map((x) => ({ title: x[1], sub: x[2], size: mbTxt(x[3]), del: () => this.setState({ ov: 'delRec', delFrom: 'usage', delId: x[0] }) })) : [],
      usNoRecs: !!cur && !cur.recs.length,
      usBack: this.on({ usNb: null }), usClear: () => this.setState({ ov: 'clearTs', tsFrom: 'usage' }),
      rpRun: rp === 1, rpIdle: rp !== 1, rpDone: rp === 2, rpGo: () => { this.setState({ rp: 1 }); this.play([[1300, { rp: 2 }]]); },
      openUsage: this.on({ ov: 'usage', usNb: null }),
      // delete and clear, from the player or from Audio usage
      delTitle: delTarget,
      delRecOnly: () => { if (this.state.delFrom === 'usage') { this.setState({ ov: 'usage', delFrom: null, usDel: Object.assign({}, del, { [this.state.delId]: true }) }); this.toastShow('Recording deleted. The ink keeps its place.'); return; } this.setState({ ov: null, scr: ph ? 'home' : 'conv' }); this.toastShow('Recording deleted. The ink keeps its place.'); },
      delRecAll: () => { if (this.state.delFrom === 'usage') { this.setState({ ov: 'usage', delFrom: null, usDel: Object.assign({}, del, { [this.state.delId]: true }) }); this.toastShow('Recording and its time stamps deleted'); return; } this.setState({ ov: null, scr: ph ? 'home' : 'conv' }); this.toastShow('Recording and its time stamps deleted'); },
      delCancel: () => this.setState({ ov: this.state.delFrom === 'usage' ? 'usage' : null, delFrom: null }),
      tsNb: st.tsFrom === 'usage' && cur ? cur.name : r.in,
      clearTs: () => { if (this.state.tsFrom === 'usage' && cur) { this.setState({ ov: 'usage', tsFrom: null, usCleared: Object.assign({}, cleared, { [cur.id]: true }) }); this.toastShow('Audio timestamps cleared'); return; } this.setState({ ov: null }); this.toastShow('Audio timestamps cleared in ' + r.in); },
      tsCancel: () => this.setState({ ov: this.state.tsFrom === 'usage' ? 'usage' : null, tsFrom: null }),
    };
  }
}

function logic() {
  const src = VoiceExtra.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '');
  return `\n  get UX() { return this._UX || (this._UX = ${JSON.stringify(USAGE)}); }\n${src}`;
}

module.exports = { overlays, alongPage, impQueued, logic, VXCSS };
