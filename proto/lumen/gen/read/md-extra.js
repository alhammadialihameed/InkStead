// Markdown extras (round 2b): quiz from a note with AI (prepare_quiz, save_quiz_draft), Listen voices per language,
// custom callout types and KaTeX macros. Markup + a logic class whose xVals() is merged at the end of MdLogic.vals().
'use strict';
const L = require('./lib');
const { S, icon, when, each, ai, sw } = L;

const CALLOUT_COLORS = ['#7C5CDB', '#0EA5A5', '#E8772E', '#2E9E6A', '#C8372D', '#3B82F6', '#B8860B', '#8E8E93'];
const CALLOUT_ICONS = ['bookmark', 'checkCircle', 'lightbulb', 'flag', 'star', 'sigma', 'help', 'pin'];
const BUILTIN = [
  ['note', '', 'edit', '#3B82F6'], ['abstract', 'summary, tldr', 'summarize', '#0EA5A5'], ['info', '', 'info', '#3B82F6'], ['todo', '', 'checkCircle', '#3B82F6'],
  ['tip', 'hint, important', 'lightbulb', '#0EA5A5'], ['success', 'check, done', 'check', '#2E9E6A'], ['question', 'help, faq', 'help', '#E8772E'],
  ['warning', 'caution, attention', 'warning', '#E8772E'], ['failure', 'fail, missing', 'close', '#C8372D'], ['danger', 'error', 'bolt', '#C8372D'],
  ['bug', '', 'error', '#C8372D'], ['example', '', 'list', '#7C5CDB'], ['quote', 'cite', 'quote', '#8E8E93'],
];

const XCSS = `
.cx-ic{width:30px;height:30px;border-radius:9px;display:grid;place-items:center;color:#fff;flex:none}
.cx-sw{width:34px;height:34px;border-radius:17px;border:0;cursor:pointer;box-shadow:inset 0 0 0 1px rgba(0,0,0,.08)}
.cx-sw.on{box-shadow:0 0 0 2px var(--bg),0 0 0 4px var(--tint)}
.cx-icb{width:44px;height:44px;border-radius:12px;border:0;background:var(--fill);display:grid;place-items:center;color:var(--label);cursor:pointer}
.cx-icb.on{background:var(--tint-soft);color:var(--tint-text);box-shadow:inset 0 0 0 1.5px var(--tint)}
.cx-prev{border-radius:14px;padding:12px 16px 14px}
.cx-prev .h{display:flex;align-items:center;gap:8px;font:700 15px Inter;margin-bottom:4px}
.cx-mono{font:500 14px/20px 'SF Mono',Menlo,monospace}
.cx-math{font:italic 500 18px 'Source Serif 4',serif;min-width:54px;text-align:right}
.cx-err{color:var(--danger);font:500 13px Inter;margin-top:8px;display:flex;gap:6px;align-items:center}
.cx-q{display:flex;gap:12px;align-items:flex-start;padding:12px 14px;border-radius:16px;background:var(--card);margin-bottom:8px;cursor:pointer;border:0;width:100%;text-align:left;color:var(--label);box-shadow:var(--sh-tile)}
.cx-q .md-cb{margin-top:1px}.cx-q.on .md-cb{background:var(--tint);border-color:var(--tint);color:#fff}
.cx-q b{display:block;font:600 15px/20px Inter}.cx-q small{display:block;font:500 13px/18px Inter;color:var(--label2);margin-top:2px}
.cx-kind{display:inline-block;font:600 11.5px Inter;padding:2px 7px;border-radius:7px;background:var(--fill);color:var(--label2);margin-bottom:4px}
.cx-voice{display:flex;align-items:center;gap:10px;width:100%;border:0;background:none;padding:0;text-align:left;color:var(--label);cursor:pointer}
`;

// ---------- markup ----------
function overlays(dev) {
  const ip = dev === 'ipad';
  const pad = `padding:0 ${ip ? 22 : 16}px 22px`;
  const sh = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'close' }, o));
  const backBtn = (label, h) => `<button class="btn btn-plain" style="padding-left:0" onClick="{{ ${h} }}">${icon('back', 18, { sw: 2 })}${label}</button>`;

  // Quiz from this note (AI)
  const quiz = sh({ title: 'Quiz from this note', width: ip ? 640 : undefined, leading: { label: 'Cancel', onClick: 'close' }, body: `<div style="${pad}">
<div style="display:flex;align-items:center;gap:8px;margin-bottom:12px">${ai('AI draft')}<span class="sec" style="font:500 13px Inter;flex:1">From “{{ doc.title }}”. Check the questions before you keep them.</span><button class="btn btn-plain btn-s" onClick="{{ qnOff }}">Turn off</button></div>
<div style="display:flex;gap:8px;flex-wrap:wrap">${[['choice', 'Choice'], ['tf', 'True or false'], ['type', 'Type'], ['match', 'Match']].map(([k, l]) => `<button class="chip {{ qnK.${k} }}" onClick="{{ qnKF.${k} }}">${l}</button>`).join('')}</div>
${when('qnBusy', `<div class="card" style="margin-top:14px;padding:16px 18px;border-radius:20px"><div style="display:flex;align-items:center;gap:10px;color:var(--label2);font:500 14px Inter"><span class="anim-spin" style="display:inline-flex;color:var(--ai)">${icon('sync', 18)}</span>Writing questions from 1,284 words…</div><div class="skel" style="height:14px;margin-top:16px;width:88%"></div><div class="skel" style="height:14px;margin-top:10px;width:70%"></div><div class="skel" style="height:14px;margin-top:10px;width:80%"></div></div>`, true)}
${when('qnReady', `<div class="anim-rise"><div class="list-label" style="margin-top:14px">{{ qnCount }}</div>
${each('qnRows', 'x', `<button class="cx-q {{ x.cls }}" onClick="{{ x.flip }}"><span class="md-cb">${icon('check', 13, { sw: 2.8 })}</span><span><span class="cx-kind">{{ x.kind }}</span><b>{{ x.q }}</b><small>{{ x.a }}</small></span></button>`, 5)}
${S.list([S.listRow({ title: 'Time limit', value: '{{ qnLimit }}', onClick: 'qnLimitF' }), S.listRow({ title: 'Shuffle answers', toggle: 'qnShuf', onToggle: 'qnShufF' })], { style: 'margin-top:6px' })}
<div class="list-foot sec">The draft is saved as “{{ doc.title }} quiz.md” next to the note. Study lists it under Quiz.</div>
${when('qnSaved', `<div class="banner anim-rise">${icon('checkCircle', 20, { color: 'var(--success)' })}<span class="bt"><b>Quiz draft saved</b>{{ qnKept }} questions · Study › Quiz › From a note</span></div>`)}
<div style="display:flex;gap:8px;margin-top:14px"><button class="btn btn-filled" style="flex:1" onClick="{{ qnSave }}">{{ qnSaveTxt }}</button><a class="btn btn-gray" style="flex:1" href="${S.href(dev, 'Study')}">${icon('quiz', 16)}Open Study</a></div></div>`)}
<div class="sec" style="font:500 12.5px Inter;margin-top:12px">Local model on this ${ip ? 'iPad' : 'iPhone'} · nothing leaves it.</div></div>` });

  // Listen voices per language (AI · Listen)
  const langList = `<div class="anim-fade"><div style="display:flex;align-items:center;gap:8px;margin-bottom:12px">${ai()}<span class="sec" style="font:500 13px Inter">Listen reads notes, notebooks and PDFs aloud with voices on this ${ip ? 'iPad' : 'iPhone'}.</span></div>
<div class="list-label">Voice and speed per language</div><div class="list">${each('lsLangs', 'l', `<button class="row" style="width:100%;border:0;background:none;text-align:left;cursor:pointer;color:var(--label)" onClick="{{ l.go }}" aria-label="{{ l.name }}"><span class="row-main"><span class="row-title" style="display:block">{{ l.name }}</span><span class="row-sub">{{ l.sub }}</span></span><span class="row-value sec">{{ l.sp }}</span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></button>`, 4)}</div>
<div class="list-foot sec">Inkstead picks the language of each paragraph, so a Dutch quote in an English note gets the Dutch voice.</div>
<div class="list" style="margin-top:6px">${sw('As a conversation', 'lconv', 'lconvFlip', 'Two voices take turns, paragraph by paragraph')}</div>
${group2('Save as recording', S.listRow({ icon: 'waveform', iconBg: '#3B82F6', title: 'Save “{{ doc.title }}” as a recording', sub: 'M4A in Voice › Recordings, with the voices above', onClick: 'lsave' }))}</div>`;
  const langPage = `<div class="anim-page">${backBtn('All languages', 'lsBack')}
<div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif;margin:4px 0 2px">{{ lsCur.name }}</div><div class="sec" style="font:500 14px Inter;margin-bottom:6px">Used whenever Listen reads {{ lsCur.name }} text.</div>
<div class="list-label">Voice</div><div class="list">${each('lsVoices', 'v', `<div class="row"><button class="cx-voice" onClick="{{ v.pick }}" aria-label="Voice {{ v.name }}"><span style="width:22px;color:var(--tint);display:flex">${when('v.on', icon('check', 18, { sw: 2.4 }))}</span><span class="row-main"><span class="row-title" style="display:block">{{ v.name }}</span><span class="row-sub">{{ v.sub }}</span></span></button><button class="btn btn-gray btn-s" onClick="{{ v.sample }}" aria-label="Play a sample of {{ v.name }}">${icon('playFill', 13)}Sample</button></div>`, 3)}</div>
<div class="list-label">Second voice, for conversations</div><div class="list">${each('lsVoices2', 'v', `<button class="row" style="width:100%;border:0;background:none;text-align:left;cursor:pointer;color:var(--label)" onClick="{{ v.pick }}" aria-label="Second voice {{ v.name }}"><span style="width:22px;color:var(--tint);display:flex">${when('v.on', icon('check', 18, { sw: 2.4 }))}</span><span class="row-main"><span class="row-title" style="display:block">{{ v.name }}</span><span class="row-sub">{{ v.sub }}</span></span></button>`, 3)}</div>
<div class="list-label">Speed</div>${S.segmented([{ label: '0.8×', onClick: 'lsSp.z', on: 'lsSpC.z' }, { label: '1×', onClick: 'lsSp.a', on: 'lsSpC.a' }, { label: '1.25×', onClick: 'lsSp.b', on: 'lsSpC.b' }, { label: '1.5×', onClick: 'lsSp.c', on: 'lsSpC.c' }])}
<div class="list-foot sec">More voices: Settings › Accessibility › Spoken Content › Voices.</div></div>`;
  const listenSet = sh({ title: 'Listen', width: ip ? 600 : undefined, trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${when('lsHome', langList + `<button class="btn btn-plain btn-wide danger" style="margin-top:14px" onClick="{{ listenTurnOff }}">Turn off Listen</button>`, true)}${when('lsDetail', langPage)}</div>` });

  // Callout types and math macros
  const calloutTab = `<div class="anim-fade"><div class="list-label">Your callout types</div><div class="list">${each('cxMine', 'c', `<button class="row" style="width:100%;border:0;background:none;text-align:left;cursor:pointer;color:var(--label)" onClick="{{ c.edit }}" aria-label="Edit {{ c.name }}"><span class="cx-ic" style="{{ c.bg }}">${CALLOUT_ICONS.map((ic, i) => when('c.icf.i' + i, icon(ic, 17, { color: '#fff', sw: 2 }))).join('')}</span><span class="row-main"><span class="row-title" style="display:block">{{ c.name }}</span><span class="row-sub cx-mono" style="font-size:12.5px">{{ c.syntax }}</span></span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></button>`, 2)}
${S.listRow({ icon: 'plus', iconBg: 'var(--tint)', title: 'New callout type', onClick: 'cxNew' })}</div>
<div class="list-foot sec">Write it in a note as &gt; [!name]. Custom types sync with your library.</div>
<div class="list-label">Built in · 13 types</div><div class="list">${BUILTIN.map(([n, al, ic, c]) => `<div class="row"><span class="cx-ic" style="background:${c}">${icon(ic, 17, { color: '#fff', sw: 2 })}</span><span class="row-main"><span class="row-title" style="display:block;text-transform:capitalize">${n}</span>${al ? `<span class="row-sub">Also ${al}</span>` : ''}</span></div>`).join('')}</div></div>`;
  const calloutForm = `<div class="anim-page">${backBtn('Callout types', 'cxBack')}
<div class="list-label">Preview</div><div class="cx-prev" style="{{ cxF.prevStyle }}"><div class="h" style="{{ cxF.headStyle }}">${CALLOUT_ICONS.map((ic, i) => when('cxF.icf.i' + i, icon(ic, 17, { sw: 2 }))).join('')}<span>{{ cxF.title }}</span></div><div style="font:500 15px/22px Inter">A heat engine is a device that turns heat into work.</div></div>
<div class="list-label">Name</div><input class="input" style="width:100%" aria-label="Callout name" placeholder="definition" value="{{ cxF.name }}" onInput="{{ cxNameIn }}">
<div class="list-label">Also known as</div><input class="input" style="width:100%" aria-label="Aliases" placeholder="def, defn" value="{{ cxF.alias }}" onInput="{{ cxAliasIn }}">
<div class="list-label">Icon</div><div style="display:flex;gap:8px;flex-wrap:wrap">${CALLOUT_ICONS.map((ic, i) => `<button class="cx-icb {{ cxIcC.i${i} }}" onClick="{{ cxIc.i${i} }}" aria-label="Icon ${ic}">${icon(ic, 20)}</button>`).join('')}</div>
<div class="list-label">Color</div><div style="display:flex;gap:12px;flex-wrap:wrap;padding:2px">${CALLOUT_COLORS.map((c, i) => `<button class="cx-sw {{ cxColC.c${i} }}" style="background:${c}" onClick="{{ cxCol.c${i} }}" aria-label="Color ${i + 1}"></button>`).join('')}</div>
<div class="list-foot sec">In a note: <span class="cx-mono">&gt; [!{{ cxF.key }}]</span></div>
<div style="display:flex;gap:8px;margin-top:14px">${when('cxF.existing', `<button class="btn btn-gray" style="color:var(--danger)" onClick="{{ cxDel }}">${icon('trash', 16)}Delete</button>`)}<button class="btn btn-filled" style="flex:1" onClick="{{ cxSave }}">Save callout type</button></div></div>`;
  const macroTab = `<div class="anim-fade"><div class="list-label">Macros</div><div class="list">${each('mxRows', 'm', `<button class="row" style="width:100%;border:0;background:none;text-align:left;cursor:pointer;color:var(--label)" onClick="{{ m.edit }}" aria-label="Edit {{ m.name }}"><span class="row-main"><span class="row-title cx-mono" style="display:block">{{ m.name }}</span><span class="row-sub cx-mono" style="font-size:12.5px">{{ m.body }}</span></span><span class="cx-math">{{ m.out }}</span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></button>`, 4)}
${S.listRow({ icon: 'plus', iconBg: 'var(--tint)', title: 'New macro', onClick: 'mxNew' })}</div>
<div class="list-foot sec">Macros work in every math block and inline formula in this library. They use KaTeX syntax: #1 and #2 stand for arguments.</div></div>`;
  const macroForm = `<div class="anim-page">${backBtn('Math macros', 'mxBack')}
<div class="list-label">Name</div><input class="input cx-mono" style="width:100%" aria-label="Macro name" placeholder="\\R" value="{{ mxF.name }}" onInput="{{ mxNameIn }}">
<div class="list-label">Expands to</div><input class="input cx-mono" style="width:100%" aria-label="Expansion" placeholder="\\mathbb{R}" value="{{ mxF.body }}" onInput="{{ mxBodyIn }}">
${when('mxF.bad', `<div class="cx-err" role="alert">${icon('warning', 15)}{{ mxF.err }}</div>`)}
<div class="list-label">Arguments</div>${S.segmented([{ label: 'None', onClick: 'mxArg.a0', on: 'mxArgC.a0' }, { label: '1', onClick: 'mxArg.a1', on: 'mxArgC.a1' }, { label: '2', onClick: 'mxArg.a2', on: 'mxArgC.a2' }])}
<div class="list-label">Try it</div><div class="card" style="padding:14px 16px;border-radius:18px;display:flex;align-items:center;gap:12px"><span class="cx-mono sec" style="flex:1">{{ mxF.test }}</span>${icon('chevRight', 16, { color: 'var(--label3)' })}<span class="cx-math" style="font-size:20px">{{ mxF.out }}</span></div>
<div style="display:flex;gap:8px;margin-top:16px">${when('mxF.existing', `<button class="btn btn-gray" style="color:var(--danger)" onClick="{{ mxDel }}">${icon('trash', 16)}Delete</button>`)}<button class="btn btn-filled {{ mxF.dis }}" style="flex:1" onClick="{{ mxSave }}">Save macro</button></div></div>`;
  const mdSet = sh({ title: 'Callouts and math', width: ip ? 620 : undefined, trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">
${when('msTabs', `<div style="margin-bottom:4px">${S.segmented([{ label: 'Callout types', onClick: 'msTab.c', on: 'msTabC.c' }, { label: 'Math macros', onClick: 'msTab.m', on: 'msTabC.m' }])}</div>`, true)}
${when('msP.callouts', calloutTab, true)}${when('msP.cform', calloutForm)}${when('msP.macros', macroTab)}${when('msP.mform', macroForm)}</div>` });

  return [when('quizNoteOn', quiz), when('listenSetOn', listenSet), when('mdSetOn', mdSet)].join('\n');
}
const group2 = (label, row) => `<div class="list-label">${label}</div>${S.list([row])}`;

// The single More-menu item for "Quiz from this note", shown only while the AI switch is on.
function quizMenuItem() {
  const m = S.menu({ items: [{ label: 'Quiz from this note', icon: 'quiz', onClick: 'openQuizNote', aria: 'Quiz from this note' }] });
  return m.replace(/^<div class="menu[^>]*>/, '').replace(/<\/div>$/, '');
}

// ---------- logic ----------
/* eslint-disable no-unused-vars */
class MdExtra {
  _icf(n) { const o = {}; for (let i = 0; i < 8; i++) o['i' + i] = i === n; return o; }
  _x(k, patch) { this.setState({ [k]: Object.assign({}, this.state[k] || {}, patch) }); }
  qnStart() {
    clearTimeout(this._qt);
    this.setState({ ov: 'quizNote', qn: Object.assign({}, this.state.qn, { phase: 1, saved: false }) });
    this._qt = setTimeout(() => this._x('qn', { phase: 2 }), 1400);
  }
  xVals(meta) {
    const st = this.state; const X = this.XD; const ph = this.state.dev === 'iphone';
    // quiz from a note
    const qn = Object.assign({ phase: 0, keep: {}, kinds: {} }, st.qn);
    const kinds = Object.assign({ choice: true, tf: true, type: true, match: false }, qn.kinds);
    const rows = X.quiz.filter((q) => kinds[q.k]).map((q) => {
      const on = qn.keep[q.id] !== false;
      return { kind: X.kindName[q.k], q: q.q, a: q.a, cls: on ? 'on' : '', on, flip: () => { const k = Object.assign({}, qn.keep); k[q.id] = !on; this._x('qn', { keep: k, saved: false }); } };
    });
    const kept = rows.filter((r) => r.on).length;
    const kindF = {}; const kindC = {};
    ['choice', 'tf', 'type', 'match'].forEach((k) => { kindC[k] = kinds[k] ? 'on' : ''; kindF[k] = () => { const ks = Object.assign({}, kinds); ks[k] = !ks[k]; if (!Object.values(ks).some(Boolean)) return; this._x('qn', { kinds: ks, saved: false }); }; });
    // listen voices
    const lv = st.lv || X.voicesDefault; const lsLang = st.lsLang || null;
    const spTxt = { z: '0.8×', a: '1×', b: '1.25×', c: '1.5×' };
    const spOf = (l) => (l === 'en' ? st.lspeed || 'a' : lv[l].sp);
    const lsLangs = X.langs.map((l) => ({ name: l.name, sub: lv[l.id].v + (st.lconv ? ' and ' + lv[l.id].v2 : ''), sp: spTxt[spOf(l.id)], go: () => this.setState({ lsLang: l.id }) }));
    const cur = X.langs.find((l) => l.id === lsLang) || X.langs[0];
    const setLv = (patch) => { const n = Object.assign({}, lv); n[cur.id] = Object.assign({}, lv[cur.id], patch); this.setState({ lv: n }); };
    const lsVoices = X.voices[cur.id].map(([name, sub]) => ({ name, sub, on: lv[cur.id].v === name, pick: () => setLv({ v: name }), sample: () => this.toastShow('Playing a sample of ' + name) }));
    const lsVoices2 = X.voices[cur.id].map(([name, sub]) => ({ name, sub, on: lv[cur.id].v2 === name, pick: () => setLv({ v2: name }) }));
    const spSet = (k) => () => { if (cur.id === 'en') this.setState({ lspeed: k }); else setLv({ sp: k }); };
    const en = lv.en;
    // callouts
    const ms = st.ms || { tab: 'c', page: null };
    const mine = st.cxMine || X.callouts;
    const cxF = st.cxF || { name: '', alias: '', ic: 0, col: 0, idx: -1 };
    const fKey = (cxF.name || 'definition').trim().toLowerCase().replace(/\s+/g, '-');
    const fCol = X.colors[cxF.col];
    const pickIc = {}; const pickIcC = {}; X.iconNames.forEach((n, i) => { pickIc['i' + i] = () => this._x('cxF', { ic: i }); pickIcC['i' + i] = cxF.ic === i ? 'on' : ''; });
    const pickCol = {}; const pickColC = {}; X.colors.forEach((c, i) => { pickCol['c' + i] = () => this._x('cxF', { col: i }); pickColC['c' + i] = cxF.col === i ? 'on' : ''; });
    // macros
    const macros = st.mx || X.macros;
    const mxF = st.mxF || { name: '', body: '', args: 0, idx: -1 };
    const bal = (s) => { let d = 0; for (const ch of s) { if (ch === '{') d++; if (ch === '}') d--; if (d < 0) return false; } return d === 0; };
    const mxBad = !!mxF.body && !bal(mxF.body);
    const mxNameBad = !!mxF.name && !/^\\[A-Za-z]+$/.test(mxF.name.trim());
    const mxPreview = (m) => X.macroOut[m.name] || (m.body.indexOf('mathbb') >= 0 ? (m.body.match(/\{(\w)\}/) || [, '?'])[1].replace(/[A-Z]/, (c) => ({ R: 'ℝ', N: 'ℕ', Z: 'ℤ', Q: 'ℚ', C: 'ℂ' })[c] || c) : m.body.replace(/\\[a-z]+\{?|[{}#\d]/gi, '').slice(0, 4) || '…');
    return {
      aiQuiz: st.aiQuiz !== false,
      qnBusy: qn.phase !== 2, qnReady: qn.phase === 2, qnRows: rows, qnCount: this._tf('{0} questions · tick the ones to keep', rows.length), qnKept: kept,
      qnK: kindC, qnKF: kindF, qnShuf: qn.shuf !== false, qnShufF: () => this._x('qn', { shuf: qn.shuf === false }),
      qnLimit: ['None', '5 min', '10 min'][qn.lim || 0], qnLimitF: () => this._x('qn', { lim: ((qn.lim || 0) + 1) % 3 }),
      qnSaved: !!qn.saved, qnSaveTxt: qn.saved ? 'Saved' : 'Save quiz draft (' + kept + ')',
      qnSave: () => { if (!kept) { this.toastShow('Tick at least one question'); return; } this._x('qn', { saved: true }); this.toastShow('Quiz draft saved next to the note'); },
      qnOff: () => { clearTimeout(this._qt); this.setState({ aiQuiz: false, ov: null }); this.toastShow('Quiz from a note is off'); },
      openQuizNote: () => this.qnStart(), openListenSet: () => this.setState({ ov: 'listenSet', lsLang: null }), openMdSet: () => this.setState({ ov: 'mdSet', ms: { tab: 'c', page: null } }),
      quizNoteOn: st.ov === 'quizNote', listenSetOn: st.ov === 'listenSet', mdSetOn: st.ov === 'mdSet',
      // listen
      lsHome: !lsLang, lsDetail: !!lsLang, lsLangs, lsCur: cur, lsVoices, lsVoices2, lsBack: () => this.setState({ lsLang: null }),
      lsSpC: this.cls(['z', 'a', 'b', 'c'], spOf(cur.id)), lsSp: { z: spSet('z'), a: spSet('a'), b: spSet('b'), c: spSet('c') },
      lvoice: spTxt[st.lspeed || 'a'] + ' · ' + (st.lconv ? en.v + ' and ' + en.v2 : en.v) + ' (English) · Voices',
      lsave: () => { this.setState({ ov: null }); this.toastShow('Saved as a recording in Voice › Recordings'); },
      // callouts and macros
      msTabs: !ms.page, msTabC: this.cls(['c', 'm'], ms.tab), msTab: { c: () => this.setState({ ms: { tab: 'c', page: null } }), m: () => this.setState({ ms: { tab: 'm', page: null } }) },
      msP: { callouts: !ms.page && ms.tab === 'c', macros: !ms.page && ms.tab === 'm', cform: ms.page === 'cform', mform: ms.page === 'mform' },
      cxMine: mine.map((c, i) => ({ name: c.name, syntax: '> [!' + c.key + ']' + (c.alias ? ' · ' + c.alias : ''), bg: 'background:' + X.colors[c.col], icf: this._icf(c.ic), edit: () => this.setState({ ms: { tab: 'c', page: 'cform' }, cxF: { name: c.name, alias: c.alias, ic: c.ic, col: c.col, idx: i } }) })),
      cxNew: () => this.setState({ ms: { tab: 'c', page: 'cform' }, cxF: { name: '', alias: '', ic: 2, col: 2, idx: -1 } }),
      cxBack: () => this.setState({ ms: { tab: 'c', page: null } }),
      cxF: { name: cxF.name, alias: cxF.alias, key: fKey, existing: cxF.idx >= 0, title: (cxF.name || 'Definition').replace(/^./, (c) => c.toUpperCase()), icf: this._icf(cxF.ic),
        prevStyle: 'background:color-mix(in srgb,' + fCol + ' 13%,transparent);box-shadow:inset 3px 0 0 ' + fCol, headStyle: 'color:color-mix(in srgb,' + fCol + ' 82%,var(--label))' },
      cxIc: pickIc, cxIcC: pickIcC, cxCol: pickCol, cxColC: pickColC,
      cxNameIn: (e) => this._x('cxF', { name: e.target.value }), cxAliasIn: (e) => this._x('cxF', { alias: e.target.value }),
      cxSave: () => { const f = this.state.cxF || cxF; const n = (f.name || 'Definition').trim(); const item = { name: n.replace(/^./, (c) => c.toUpperCase()), key: n.toLowerCase().replace(/\s+/g, '-'), alias: (f.alias || '').trim(), ic: f.ic, col: f.col }; const list = mine.slice(); if (f.idx >= 0) list[f.idx] = item; else list.push(item); this.setState({ cxMine: list, ms: { tab: 'c', page: null } }); this.toastShow(f.idx >= 0 ? 'Callout type saved' : 'Callout type “' + item.name + '” added'); },
      cxDel: () => { const list = mine.slice(); list.splice(cxF.idx, 1); this.setState({ cxMine: list, ms: { tab: 'c', page: null } }); this.toastShow('Callout type deleted'); },
      mxRows: macros.map((m, i) => ({ name: m.name, body: m.body + (m.args ? ' · ' + m.args + (m.args === 1 ? ' argument' : ' arguments') : ''), out: mxPreview(m), edit: () => this.setState({ ms: { tab: 'm', page: 'mform' }, mxF: Object.assign({ idx: i }, m) }) })),
      mxNew: () => this.setState({ ms: { tab: 'm', page: 'mform' }, mxF: { name: '\\half', body: '\\frac{1}{2', args: 0, idx: -1 } }),
      mxBack: () => this.setState({ ms: { tab: 'm', page: null } }),
      mxF: { name: mxF.name, body: mxF.body, existing: mxF.idx >= 0, bad: mxBad || mxNameBad, dis: mxBad || mxNameBad ? 'is-disabled' : '', err: mxNameBad ? 'A name starts with \\ and has letters only' : 'Missing } in the expansion',
        test: '$' + (mxF.name || '\\R') + (mxF.args ? '{v}' : '') + '$', out: mxBad || mxNameBad ? '—' : mxPreview(mxF) },
      mxNameIn: (e) => this._x('mxF', { name: e.target.value }), mxBodyIn: (e) => this._x('mxF', { body: e.target.value }),
      mxArgC: this.cls(['a0', 'a1', 'a2'], 'a' + (mxF.args || 0)), mxArg: { a0: () => this._x('mxF', { args: 0 }), a1: () => this._x('mxF', { args: 1 }), a2: () => this._x('mxF', { args: 2 }) },
      mxSave: () => { if (mxBad || mxNameBad) return; const f = this.state.mxF; const list = macros.slice(); const item = { name: f.name.trim(), body: f.body.trim(), args: f.args || 0 }; if (f.idx >= 0) list[f.idx] = item; else list.push(item); this.setState({ mx: list, ms: { tab: 'm', page: null } }); this.toastShow('Macro ' + item.name + ' saved'); },
      mxDel: () => { const list = macros.slice(); list.splice(mxF.idx, 1); this.setState({ mx: list, ms: { tab: 'm', page: null } }); this.toastShow('Macro deleted'); },
    };
  }
}

// Data handed to the logic as this.XD.
const XD = {
  kindName: { choice: 'Choice', tf: 'True or false', type: 'Type the answer', match: 'Match' },
  quiz: [
    { id: 'q1', k: 'choice', q: 'What does the thesis ask about the Carnot bound?', a: 'Whether it still holds when the cycle runs in seconds' },
    { id: 'q2', k: 'tf', q: 'The 40 nm drift comes from the laser.', a: 'False: the mount warms up, so it is thermal' },
    { id: 'q3', k: 'type', q: 'Efficiency at maximum power is 1 − √x. What is x?', a: 'Tc / Th' },
    { id: 'q4', k: 'choice', q: 'Which chapter waits for new drift data?', a: 'Chapter 4, Results' },
    { id: 'q5', k: 'match', q: 'Match each chapter with its topic.', a: '2 Theory · 3 Setup · 4 Results' },
  ],
  langs: [{ id: 'en', name: 'English' }, { id: 'nl', name: 'Dutch' }, { id: 'ar', name: 'Arabic' }, { id: 'de', name: 'German' }],
  voices: {
    en: [['Ava', 'Enhanced · on this device'], ['Noah', 'Enhanced · on this device'], ['Daniel', 'British English']],
    nl: [['Fenna', 'Enhanced · on this device'], ['Xander', 'On this device'], ['Ellen', 'Belgian Dutch']],
    ar: [['Laila', 'On this device'], ['Majed', 'On this device'], ['Tarik', 'On this device']],
    de: [['Anna', 'Enhanced · on this device'], ['Markus', 'On this device'], ['Petra', 'On this device']],
  },
  voicesDefault: { en: { v: 'Ava', v2: 'Noah' }, nl: { v: 'Fenna', v2: 'Xander', sp: 'a' }, ar: { v: 'Laila', v2: 'Majed', sp: 'z' }, de: { v: 'Anna', v2: 'Markus', sp: 'a' } },
  colors: CALLOUT_COLORS, iconNames: CALLOUT_ICONS,
  callouts: [{ name: 'Definition', key: 'definition', alias: 'def', ic: 0, col: 0 }, { name: 'Proof', key: 'proof', alias: '', ic: 1, col: 1 }],
  macros: [{ name: '\\R', body: '\\mathbb{R}', args: 0 }, { name: '\\dd', body: '\\mathrm{d}', args: 0 }, { name: '\\vb', body: '\\mathbf{#1}', args: 1 }, { name: '\\eff', body: '\\eta_\\mathrm{C}', args: 0 }],
  macroOut: { '\\R': 'ℝ', '\\dd': 'd', '\\vb': '𝐯', '\\eff': 'η꜀', '\\half': '½' },
};

function logic() {
  const src = MdExtra.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '');
  return `\n  get XD() { return this._XD || (this._XD = ${JSON.stringify(XD)}); }\n${src}`;
}

module.exports = { overlays, logic, quizMenuItem, XCSS };
