// Study extras (round 2b): quiz history (results kept per quiz) in Statistics and the Quiz sheet, and the AI draft
// step for a quiz from a note (prepare_quiz, then save_quiz_draft or play). Merged by vals3() after vals2().
'use strict';
const L = require('./lib');
const { S, icon, when, each, ai } = L;

const SXCSS = `
.qh-row{display:flex;align-items:center;gap:12px;width:100%;border:0;background:none;padding:10px 0;text-align:left;cursor:pointer;color:var(--label)}
.qh-row+.qh-row{border-top:.5px solid var(--sep)}
.qh-row b{display:block;font:600 15px Inter}.qh-row small{display:block;font:500 12.5px Inter;color:var(--label2);margin-top:1px}
.qh-score{margin-left:auto;font:700 15px 'Inter Tight',Inter,system-ui,sans-serif;white-space:nowrap}
.qh-trend{display:flex;align-items:flex-end;gap:6px;height:64px;margin-top:12px}
.qh-trend div{flex:1;display:flex;flex-direction:column;align-items:center;gap:4px;font:500 11px Inter;color:var(--label2)}
.qh-trend i{display:block;width:100%;border-radius:6px;background:var(--tint)}
.qh-kind{display:flex;align-items:center;gap:10px;height:28px;font:500 14px Inter}
.qh-kind .bar{flex:1;height:8px;border-radius:4px;background:var(--fill);overflow:hidden}.qh-kind .bar i{display:block;height:100%;background:var(--good)}
.qd{display:flex;gap:12px;align-items:flex-start;padding:12px 14px;border-radius:16px;background:var(--card);margin-bottom:8px;cursor:pointer;border:0;width:100%;text-align:left;color:var(--label);box-shadow:var(--sh-tile)}
.qd .cb{width:24px;height:24px;flex:none;border-radius:8px;border:1.8px solid var(--label3);display:grid;place-items:center;color:transparent;margin-top:1px}
.qd.on .cb{background:var(--tint);border-color:var(--tint);color:#fff}
.qd b{display:block;font:600 15px/20px Inter}.qd small{display:block;font:500 12.5px Inter;color:var(--label2);margin-bottom:3px}
`;

// Earlier quizzes (results history). Each row is one finished quiz.
const HIST = [
  { id: 'h1', title: 'Organic chemistry', when: 'Mon 8 Dec · 6 min', from: 'Deck', n: 10, right: 8,
    kinds: [['Choice', 4, 4], ['True or false', 3, 2], ['Type the answer', 2, 1], ['Match', 1, 1]],
    qs: [['Propene reacts with HBr. Which product forms?', 'Choice', 'right'], ['A tertiary carbocation is more stable than a primary one.', 'True or false', 'right'], ['Name CH3–CH=CH2.', 'Type the answer', 'almost'], ['Peroxides change where Br adds.', 'True or false', 'wrong']] },
  { id: 'h2', title: 'Lecture 14 — Thermodynamics', when: 'Thu 4 Dec · 5 min', from: 'Note · AI draft', ai: true, n: 8, right: 6,
    kinds: [['Choice', 3, 3], ['True or false', 3, 2], ['Type the answer', 2, 1]],
    qs: [['A Carnot engine runs between 500 K and 300 K. What is its efficiency?', 'Choice', 'right'], ['In an isothermal expansion of an ideal gas, ΔU = 0.', 'True or false', 'right'], ['First law: ΔU = Q − ?', 'Type the answer', 'wrong'], ['Adiabatic means no work is done.', 'True or false', 'wrong']] },
  { id: 'h3', title: 'German B1 verbs', when: 'Sun 30 Nov · 4 min', from: 'Deck', n: 12, right: 11,
    kinds: [['Type the answer', 8, 7], ['Match', 4, 4]],
    qs: [['sich bewerben um', 'Type the answer', 'right'], ['verschieben', 'Type the answer', 'almost'], ['Match the verbs with their meaning.', 'Match', 'right']] },
];

function quizPanel(d) {
  const ip = d === 'ipad';
  return `<div class="rd-panel" style="${ip ? 'flex:1' : ''}"><div style="display:flex;justify-content:space-between;align-items:baseline"><h3>Quizzes</h3><span class="sec t-footnote">{{ qhCount }}</span></div>
<div class="qh-trend">${each('qhTrend', 't', '<div><i style="{{ t.st }}"></i>{{ t.d }}</div>', 5)}</div>
<div style="margin-top:8px">${each('qhRows', 'h', `<button class="qh-row" onClick="{{ h.go }}" aria-label="Quiz {{ h.title }}"><span style="min-width:0"><b class="ellip">{{ h.title }}</b><small>{{ h.sub }}</small></span><span class="qh-score num">{{ h.score }}</span>${icon('chevRight', 16, { color: 'var(--label3)', sw: 2.2 })}</button>`, 3)}</div></div>`;
}

function histSheet(d) {
  const body = `<div style="padding:0 ${d === 'ipad' ? 22 : 16}px 22px">
<div class="card" style="border-radius:22px;padding:16px 18px"><div style="display:flex;align-items:center;gap:8px"><span class="t-over sec">{{ qh.from }}</span>${when('qh.ai', ai('AI draft'))}</div>
<div class="num" style="font:700 34px/40px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.8px;margin-top:4px">{{ qh.score }}</div><div class="sec t-subhead">{{ qh.when }} · {{ qh.pct }}</div></div>
<div class="list-label">By question kind</div><div class="list" style="padding:8px 16px">${each('qhKinds', 'k', '<div class="qh-kind"><span style="width:130px">{{ k.name }}</span><span class="bar"><i style="{{ k.st }}"></i></span><span class="num sec" style="width:48px;text-align:right">{{ k.txt }}</span></div>', 3)}</div>
<div class="list-label">Questions</div><div class="list">${each('qhQs', 'r', '<div class="row"><span class="row-main"><span class="row-title" style="display:block;white-space:normal">{{ r.q }}</span><span class="row-sub">{{ r.k }}</span></span><span class="{{ r.cls }}" style="font:600 14px Inter;text-transform:capitalize">{{ r.r }}</span></div>', 4)}</div>
<div class="list-foot sec">Results are kept on this device and count as reviews for the cards they used.</div>
<div style="display:flex;gap:10px;margin-top:14px;flex-direction:${d === 'ipad' ? 'row' : 'column'}"><button class="btn btn-filled" style="flex:1" onClick="{{ qhRetry }}">${icon('repeat', 16)}Practice mistakes</button><button class="btn btn-gray" style="flex:1" onClick="{{ exportHtml }}">${icon('export', 16)}Export as HTML</button></div></div>`;
  return S.sheet({ device: d, detent: 'large', onDismiss: 'close', title: '{{ qh.title }}', trailing: { label: 'Done', bold: true, onClick: 'close' }, body, width: 600, height: 760 });
}

// Replaces the "Questions from" part of the quiz sheet: AI choice only while the switch is on; the draft step for a note.
function quizFrom() {
  return `${when('aiQuizOn', `<div class="list-label">Questions from</div>${S.segmented([{ label: 'A deck', onClick: 'setQdeck', on: 'qSrc.deck' }, { label: 'A note (AI)', onClick: 'setQnote', on: 'qSrc.note' }])}`)}
${when('srcDeck', S.list([S.listRow({ icon: 'deck', iconBg: '#E8772E', title: 'Organic chemistry', sub: '128 cards', chevron: true })], { style: 'margin-top:12px' }), true)}
${when('srcNote', `${S.list([S.listRow({ icon: 'notebook', iconBg: '#E8772E', title: 'Lecture 14 — Thermodynamics', sub: 'Handwriting read on this device', right: ai(), chevron: true })], { style: 'margin-top:12px' })}
<div class="list-foot sec" style="display:flex;gap:8px;align-items:baseline"><span style="flex:1">AI writes a draft quiz from the note. Check it, then save it or play it.</span><button class="btn btn-plain btn-s" onClick="{{ aiQuizOffGo }}">Turn off</button></div>
${when('qnBusy', `<div class="list anim-fade" style="padding:18px"><div style="display:flex;gap:10px;align-items:center"><span class="anim-spin" style="display:flex;color:var(--ai)">${icon('sync', 20)}</span><span style="font:600 15px Inter">Writing questions from 12 pages…</span></div><div class="progress" style="--v:62%;margin-top:14px"><i style="background:var(--ai)"></i></div></div>`)}
${when('qnReady', `<div class="anim-rise"><div class="list-label">Draft · {{ qnKeptTxt }}</div>${each('qnDrafts', 'x', `<button class="qd {{ x.cls }}" onClick="{{ x.flip }}"><span class="cb">${icon('check', 13, { sw: 2.8 })}</span><span><small>{{ x.kind }}</small><b>{{ x.q }}</b></span></button>`, 4)}
<button class="btn btn-gray btn-wide" onClick="{{ qnSaveGo }}">${icon('download', 16)}{{ qnSaveTxt }}</button></div>`)}`)}`;
}

/* eslint-disable no-unused-vars */
class StudyExtra2 {
  vals3(v) {
    const st = this.state; const H = (st.qzHist || this.HX);
    const sel = H.find((h) => h.id === st.qhSel) || H[0];
    const z = st.qz || { q: 0, checked: {} };
    const QS = this.quizSet();
    const qn = st.qnPhase || 0; const keep = st.qnKeep || {};
    const drafts = this.D.quizzes.note.qs.map((q, i) => ({ kind: q.label, q: q.q, on: keep[i] !== false, cls: keep[i] !== false ? 'on' : '', flip: () => this.setState({ qnKeep: Object.assign({}, keep, { [i]: keep[i] === false }), qnSaved: false }) }));
    const kept = drafts.filter((x) => x.on).length;
    const aiOn = st.aiQuiz !== false; const note = aiOn && st.qzSrc === 'note';
    const origNext = v.qNext; const origStart = v.qStart;
    return Object.assign(v, {
      // history
      qhCount: this._tf('{0} finished', H.length), qhRows: H.slice(0, 4).map((h) => ({ title: h.title, sub: h.when + ' · ' + h.from, score: this._tf('{0} of {1}', h.right, h.n), go: () => this.setState({ ov: 'quizHist', qhSel: h.id }) })),
      qhTrend: H.slice(0, 5).reverse().map((h) => ({ st: 'height:' + Math.max(6, Math.round(h.right / h.n * 46)) + 'px', d: Math.round(h.right / h.n * 100) + '%' })),
      qh: { title: sel.title, from: sel.from, ai: !!sel.ai, score: this._tf('{0} of {1} right', sel.right, sel.n), when: sel.when, pct: Math.round(sel.right / sel.n * 100) + ' %' },
      qhKinds: sel.kinds.map(([name, n, r]) => ({ name, txt: this._tf('{0} of {1}', r, n), st: 'width:' + Math.round(r / n * 100) + '%' })),
      qhQs: sel.qs.map(([q, k, r]) => ({ q, k, r, cls: 'qr-' + r })),
      qhRetry: () => { this.setState({ qzSrc: sel.ai ? 'note' : 'deck', qnPhase: 2 }); origStart(); this.toastShow('Practising the questions you missed'); },
      quizHistOn: st.ov === 'quizHist',
      // finishing a quiz adds it to the history
      qNext: () => {
        if (z.q >= QS.qs.length - 1) { const right = Object.values(z.checked || {}).filter((x) => x === 'right').length; const kinds = QS.qs.map((q, i) => [q.label, 1, (z.checked || {})[i] === 'right' ? 1 : 0]);
          this.setState({ qzHist: [{ id: 'n' + Date.now(), title: QS.title, when: 'Just now · 2 min', from: QS.ai ? 'Note · AI draft' : 'Deck', ai: QS.ai, n: QS.qs.length, right, kinds, qs: QS.qs.map((q, i) => [q.q, q.label, (z.checked || {})[i] || 'skipped']) }].concat(H) }); }
        origNext();
      },
      // AI quiz from a note
      aiQuizOn: aiOn, srcNote: note, srcDeck: !note,
      aiQuizOffGo: () => { clearTimeout(this._qnT); this.setState({ aiQuiz: false, qzSrc: 'deck', qnPhase: 0 }); this.toastShow('Quiz from a note is off'); },
      qnBusy: note && qn === 1, qnReady: note && qn === 2, qnDrafts: drafts, qnKeptTxt: this._tf('{0} of {1} questions kept', kept, drafts.length),
      qnSaveTxt: st.qnSaved ? 'Draft saved next to the note' : 'Save draft (' + kept + ')',
      qnSaveGo: () => { this.setState({ qnSaved: true }); this.toastShow('Quiz draft saved next to the note'); },
      qStartTxt: !note ? 'Start quiz' : qn === 0 ? 'Write a draft quiz' : qn === 1 ? 'Writing…' : 'Play the quiz',
      qStartGo: () => {
        if (note && qn === 2 && !kept) { this.toastShow('Tick at least one question to play'); return; }
        if (!note || qn === 2) { origStart(); return; }
        if (qn === 1) return;
        this.setState({ qnPhase: 1 }); clearTimeout(this._qnT); this._qnT = setTimeout(() => this.setState({ qnPhase: 2 }), 1500);
      },
      setQnote: () => this.setState({ qzSrc: 'note', qnPhase: 0, qnSaved: false }),
    });
  }
}

function logic() {
  const src = StudyExtra2.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '');
  return `\n  get HX() { return this._HX || (this._HX = ${JSON.stringify(HIST)}); }\n${src}`;
}

module.exports = { SXCSS, quizPanel, histSheet, quizFrom, logic };
