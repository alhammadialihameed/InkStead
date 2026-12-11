// Study logic (DCLogic methods). Node checks the syntax; logicFrom() turns it into the artboard script.
'use strict';
/* eslint-disable no-unused-vars */
class StudyLogic {
  componentWillUnmount() { this.stop(); clearInterval(this._tm); clearTimeout(this._rt); clearTimeout(this._ft); }
  _rv(patch) { this.setState({ rv: Object.assign({}, this.state.rv, patch) }); }
  startReview(practice) {
    return () => this.setState({ scr: 'review', ov: null, hist: (this.state.hist || []).concat([this.state.scr]), cardIn: true, away: null, flash: null,
      rv: { i: 0, shown: false, tally: { 1: 0, 2: 0, 3: 0, 4: 0 }, hist: [], typed: '', checked: '', occ: false, practice: !!practice, star: {} } });
  }
  showAnswer() { return () => this._rv({ shown: true }); }
  // Rate the current card: the card flies off, the next one rises in.
  rate(n) {
    return () => {
      const rv = this.state.rv; if (!rv.shown || this.state.away) return;
      this.setState({ away: ['', 'again', 'hard', 'good', 'easy'][n] });
      clearTimeout(this._rt);
      this._rt = setTimeout(() => this._advance(n), 330);
    };
  }
  _advance(n, msg) {
    const r = this.state.rv; const D = this.D; const c = D.cards[r.i];
    const tally = Object.assign({}, r.tally); if (n) tally[n] = (tally[n] || 0) + 1;
    const hist = r.hist.concat([{ i: r.i, n }]);
    const flash = msg || (r.practice ? 'Practice · not rated' : ['', 'Again · back in ', 'Hard · next in ', 'Good · next in ', 'Easy · next in '][n] + c.iv[n - 1]);
    if (r.i + 1 >= D.cards.length) { this.setState({ away: null, rv: Object.assign({}, r, { tally, hist }), scr: 'done', allDone: !r.practice }); return; }
    this.setState({ away: null, cardIn: false, flash, rv: Object.assign({}, r, { i: r.i + 1, shown: false, tally, hist, typed: '', checked: '', occ: false }) });
    setTimeout(() => this.setState({ cardIn: true }), 40);
    clearTimeout(this._ft); this._ft = setTimeout(() => this.setState({ flash: null }), 1500);
  }
  undoRate() {
    return () => {
      const r = this.state.rv; if (!r.hist.length) return;
      const last = r.hist[r.hist.length - 1]; const tally = Object.assign({}, r.tally); if (last.n) tally[last.n] -= 1;
      this.setState({ cardIn: false, flash: 'Undone', rv: Object.assign({}, r, { i: last.i, shown: true, tally, hist: r.hist.slice(0, -1) }) });
      setTimeout(() => this.setState({ cardIn: true }), 40);
      clearTimeout(this._ft); this._ft = setTimeout(() => this.setState({ flash: null }), 1200);
    };
  }
  skipWith(msg) { return () => { this.setState({ ov: null }); this._advance(0, msg); }; }
  checkTyped() {
    return () => {
      const r = this.state.rv; const c = this.D.cards[r.i]; const t = (r.typed || '').trim().toLowerCase();
      const res = t === c.answer ? 'right' : (t.length > 2 && (c.answer.indexOf(t.slice(0, 4)) === 0 || t.indexOf(c.answer.slice(0, 4)) === 0)) ? 'almost' : 'wrong';
      this._rv({ checked: res, shown: true });
    };
  }
  quizStart() {
    return () => this.setState({ scr: 'quiz', ov: null, hist: (this.state.hist || []).concat([this.state.scr]), qz: { q: 0, pick: {}, typed: '', checked: {}, msel: null, mdone: [], mwrong: null } });
  }
  _qz(patch) { this.setState({ qz: Object.assign({}, this.state.qz, patch) }); }
  // A quiz from a note plays only the questions still ticked in the AI draft.
  quizSet() { const st = this.state; if (st.qzSrc !== 'note') return this.D.quizzes.deck; const s = this.D.quizzes.note; const keep = st.qnKeep || {}; const qs = s.qs.filter((q, i) => keep[i] !== false); return Object.assign({}, s, { qs: qs.length ? qs : s.qs }); }
  matchTap(side, i) {
    return () => {
      const z = this.state.qz; const q = this.quizSet().qs[z.q]; if (z.mdone.indexOf(i) >= 0 && side === 'l') return;
      if (side === 'l') { this._qz({ msel: i, mwrong: null }); return; }
      if (z.msel === null || z.msel === undefined) return;
      if (z.msel === i) { const mdone = z.mdone.concat([i]); const checked = Object.assign({}, z.checked); if (mdone.length === q.left.length) checked[z.q] = z.mwrongCount ? 'almost' : 'right'; this._qz({ mdone, msel: null, checked }); }
      else this._qz({ mwrong: i, msel: null, mwrongCount: (z.mwrongCount || 0) + 1 });
    };
  }
  timerTick() {
    clearInterval(this._tm);
    this._tm = setInterval(() => {
      const t = this.state.tmr; if (!t.run) return;
      if (t.mode === 'watch') { this.setState({ tmr: Object.assign({}, t, { left: t.left + 1 }) }); return; }
      if (t.left <= 1) { this.setState({ tmr: Object.assign({}, t, { run: false, left: 0 }) }); this.toastShow('Focus block done. Time for a break.'); return; }
      this.setState({ tmr: Object.assign({}, t, { left: t.left - 1 }) });
    }, 1000);
  }
  timerMode(mode) { const L = { focus: 1500, short: 300, long: 900, watch: 0 }; return () => this.setState({ tmr: Object.assign({}, this.state.tmr, { mode, left: L[mode], run: false }) }); }
  ocDown() { return (e) => { const r = e.currentTarget.getBoundingClientRect(); const k = (e.currentTarget.offsetWidth || r.width) / r.width; this._oc = { x: (e.clientX - r.left) * k, y: (e.clientY - r.top) * k, k, r }; try { e.currentTarget.setPointerCapture(e.pointerId); } catch (_) { /* optional */ } this.setState({ ocLive: { x: this._oc.x, y: this._oc.y, w: 0, h: 0 } }); }; }
  ocMove() { return (e) => { const o = this._oc; if (!o) return; const x = (e.clientX - o.r.left) * o.k, y = (e.clientY - o.r.top) * o.k; this.setState({ ocLive: { x: Math.min(x, o.x), y: Math.min(y, o.y), w: Math.abs(x - o.x), h: Math.abs(y - o.y) } }); }; }
  ocUp() { return () => { const l = this.state.ocLive; this._oc = null; if (l && l.w > 12 && l.h > 8) this.setState({ covers: (this.state.covers || []).concat([l]), ocLive: null }); else this.setState({ ocLive: null }); }; }

  vals() {
    const st = this.state, D = this.D, rv = st.rv;
    const scrs = ['home', 'deck', 'review', 'done', 'stats', 'quiz', 'quizDone', 'hand'];
    const ovs = ['more', 'newCard', 'cardType', 'newDeck', 'presets', 'reset', 'syntax', 'backlog', 'quizSetup', 'timer', 'aiCards', 'rvMore', 'deckMore', 'quizMore', 'rowMenu'];
    const is = this.flags(scrs, st.scr); const ov = this.flags(ovs, st.ov);
    const c = D.cards[Math.min(rv.i, D.cards.length - 1)];
    const two = st.buttons === 2;
    const ty = c.type;
    const cd = {
      n: rv.i + 1, total: D.cards.length, over: ty === 'basic' ? 'Organic chemistry' : ({ cloze: 'Fill in the blank', type: 'Type the answer', occl: 'Picture with covers', hand: 'Handwriting', rev: 'Both ways · reverse' })[ty], front: c.front, back: c.back, note: c.note || '', hasNote: !!c.note, source: c.source,
      plain: ty === 'basic' || ty === 'rev' || ty === 'hand', notPlain: !(ty === 'basic' || ty === 'rev' || ty === 'hand'), mark: c.drawing === 'markovnikov', benz: c.drawing === 'benzene',
      cloze: ty === 'cloze', pre: c.pre || '', gap: c.gap || '', post: c.post || '', typeCard: ty === 'type', occl: ty === 'occl', hand: ty === 'hand', rev: ty === 'rev',
      kind: { basic: 'Question and answer', cloze: 'Fill in the blank', type: 'Type the answer', occl: 'Picture with covers', hand: 'Handwriting', rev: 'Both ways · reverse' }[ty],
      starred: !!(rv.star || {})[rv.i], starCls: (rv.star || {})[rv.i] ? 'on' : '',
      typed: rv.typed || '', checked: !!rv.checked, right: rv.checked === 'right', almost: rv.checked === 'almost', wrong: rv.checked === 'wrong',
      typedLine: rv.checked === 'right' ? 'Right' : rv.checked === 'almost' ? 'Almost: check the spelling' : 'Not quite',
      typedStyle: 'color:var(--' + (rv.checked === 'right' ? 'good' : rv.checked === 'almost' ? 'hard' : 'again') + ')',
    };
    const left = D.cards.length - rv.i;
    const done = Object.values(rv.tally).reduce((a, b) => a + b, 0);
    const iv = { again: c.iv[0], hard: c.iv[1], good: c.iv[2], easy: c.iv[3] };
    const away = st.away;
    const awayStyle = away ? '--dx:' + ({ again: '-130%', hard: '-70%', good: '130%', easy: '90%' })[away] + ';--rot:' + ({ again: '-9deg', hard: '-5deg', good: '9deg', easy: '6deg' })[away] : '';
    const flipT = 'transition:transform 520ms cubic-bezier(.2,.8,.2,1),opacity 520ms;';
    const t = st.tmr; const mm = Math.floor(t.left / 60), ss = t.left % 60;
    const tTotal = { focus: 1500, short: 300, long: 900, watch: 3600 }[t.mode];
    const tFrac = t.mode === 'watch' ? (t.left % 60) / 60 : 1 - t.left / tTotal;
    const z = st.qz || { q: 0, pick: {}, checked: {}, mdone: [] }; const QS = this.quizSet(); const LASTQ = QS.qs.length - 1; const q = QS.qs[Math.min(z.q, LASTQ)];
    const qRes = z.checked[z.q];
    const ret = st.ret;
    const rpd = Math.round(4.6 / (1 - ret / 100));
    const rng = D.stats.ranges[st.range];
    const rmax = Math.max.apply(null, rng.right.map((v, i) => v + rng.again[i]));
    const fmax = Math.max.apply(null, D.stats.forecast);
    const qzScore = Object.values(z.checked || {}).filter((v) => v === 'right').length;
    const keep = st.keep || {};
    const keepN = Object.keys(keep).filter((k) => keep[k]).length;
    const dsel = st.deckSel || 'org'; const od = D.otherDecks[dsel];
    const deckName = st.newDeckOn ? st.deckName || 'Reaction mechanisms' : od ? od.name : 'Organic chemistry';
    const dkList = st.newDeckOn ? [] : od ? od.list : D.list;
    const dkSub = st.newDeckOn ? 'New deck · ' + (st.deckBy === 'folder' ? 'cards from one folder' : 'cards from notes tagged #reactions') : od ? od.sub : '128 cards · 5 new, 4 learning, 14 due · tag #flashcards';
    const cov = (st.covers || []);
    // Deck options: presets, the deck the sheet is about, and the deck row menu.
    const PRE = {
      def: { ret: 90, newPd: 20, maxRev: 200, learn: '1m 10m', relearn: '10m', maxIv: '10 years', shared: 'Shared by 2 decks, Organic chemistry and Thermodynamics. Changes apply to both.' },
      cram: { ret: 95, newPd: 40, maxRev: 400, learn: '1m 10m 1h', relearn: '10m 1h', maxIv: '30 days', shared: 'Not shared yet. Choosing it moves only this deck to Exam cram.' },
      lang: { ret: 88, newPd: 15, maxRev: 150, learn: '10m 1d', relearn: '10m', maxIv: '5 years', shared: 'Shared by 1 deck, German B1 verbs. Choosing it adds this deck.' },
      gentle: { ret: 85, newPd: 10, maxRev: 100, learn: '10m', relearn: '10m', maxIv: '10 years', shared: 'Not shared yet. Choosing it moves only this deck to Gentle.' },
    };
    const pre = PRE[st.preset] || PRE.def;
    const DK = { org: ['Organic chemistry', '#E8772E', '128 cards · 14 due today'], thermo: ['Thermodynamics', '#2F6FDB', '64 cards · nothing due until tomorrow'], german: ['German B1 verbs', '#7E9C7A', '210 cards · nothing due until Thu'] };
    const optK = st.scr === 'review' ? 'org' : (st.deckSel || 'org');
    const optDeck = st.newDeckOn && st.scr === 'deck' ? { name: deckName, c: '#E8772E', sub: 'New deck · no cards yet' } : { name: DK[optK][0], c: DK[optK][1], sub: DK[optK][2] };
    const rowY = { org: 0, thermo: 1, german: 2 };
    const rowMenuStyle = st.dev === 'iphone' ? 'right:16px;bottom:104px' : 'right:30px;bottom:' + (820 - 668 - (rowY[st.deckSel || 'org'] || 0) * 61 + 6) + 'px';
    const setPre = (k) => this.on(Object.assign({ preset: k }, { ret: PRE[k].ret, newPd: PRE[k].newPd, maxRev: PRE[k].maxRev }));
    const goalNow = st.allDone ? 29 : 6;
    return {
      is, ov, cd, iv, two, four: !two, rv: { shown: rv.shown, hidden: !rv.shown, canUndo: rv.hist.length > 0, undoCls: rv.hist.length ? '' : 'is-disabled', practice: rv.practice },
      head: (rv.practice ? 'Practice · ' : '') + cd.n + ' of ' + cd.total, minLeft: 'About ' + Math.max(1, Math.round(left * 0.42)) + ' min left', progStyle: '--v:' + Math.round(rv.i / D.cards.length * 100) + '%',
      cardIn: st.cardIn, cardCls: away ? 'anim-card-away' : 'anim-card-up', awayStyle,
      faceF: flipT + (rv.shown ? 'transform:perspective(1600px) rotateY(180deg);pointer-events:none' : 'transform:perspective(1600px) rotateY(0)'),
      faceB: flipT + (rv.shown ? 'transform:perspective(1600px) rotateY(0)' : 'transform:perspective(1600px) rotateY(-180deg);pointer-events:none'),
      flashOn: !!st.flash, flash: st.flash || '',
      showAns: this.showAnswer(), rate1: this.rate(1), rate2: this.rate(2), rate3: this.rate(3), rate4: this.rate(4), undo: this.undoRate(),
      typeAns: (e) => this._rv({ typed: e.target.value }), check: this.checkTyped(),
      star: () => this._rv({ star: Object.assign({}, rv.star, { [rv.i]: !(rv.star || {})[rv.i] }) }),
      speakOn: !!st.speak, speak: () => { this.setState({ speak: true }); clearTimeout(this._sp); this._sp = setTimeout(() => this.setState({ speak: false }), 2600); },
      showIv: st.showIv, flipIv: this.toggle('showIv'), ivOn: st.showIv,
      scratch: st.scratch, flipScratch: this.on({ scratch: !st.scratch, ov: null }), focus: st.focus, flipFocus: this.on({ focus: !st.focus, ov: null }),
      bury: this.skipWith('Buried until tomorrow'), suspend: this.skipWith('Suspended. Find it in the deck under Suspended.'),
      updSrc: this.toastH('Card updated from Lecture 9 — Alkenes', { ov: null }),
      // session end
      tally: { a: rv.tally[1], h: rv.tally[2], g: rv.tally[3], e: rv.tally[4], done, line: done ? done + (done === 1 ? ' card' : ' cards') + ' · ' + Math.max(1, Math.round(done * 0.45)) + ' min' : 'Ended before the first card. 23 cards still wait.', back: rv.tally[1] ? rv.tally[1] + (rv.tally[1] === 1 ? ' card' : ' cards') + ' in 1 min' : 'None' },
      tallyBars: [['Again', rv.tally[1], 'again'], ['Hard', rv.tally[2], 'hard'], ['Good', rv.tally[3], 'good'], ['Easy', rv.tally[4], 'easy']].map(([l, n, k]) => ({ l, n, st: 'height:' + Math.max(4, Math.round(n / Math.max(1, done) * 120)) + 'px;background:var(--' + k + ')', c: 'color:var(--' + k + ')' })),
      allDone: !!st.allDone, notDone: !st.allDone, streak: st.allDone ? 13 : 12, goalNow, goalStyle: 'stroke-dasharray:' + Math.round(goalNow / 40 * 214) + ' 214',
      dueLine: st.allDone ? 'All done for today' : '23 cards are waiting, about 9 minutes.',
      // navigation
      goHome: this.swap('home', { hist: [] }), goDeck: this.go('deck'), goStats: this.go('stats'), goHand: this.go('hand'), back: this.back(),
      start: this.startReview(false), practice: this.startReview(true), endSession: this.on({ scr: 'done', ov: null }),
      openMore: this.open('more'), openNewCard: this.open('newCard', { cardTitle: 'New flashcard' }), openEdit: this.open('newCard', { cardTitle: 'Edit card' }), openType: this.open('cardType'),
      openNewDeck: this.open('newDeck'), openPresets: this.open('presets'), openReset: this.open('reset'), openSyntax: this.open('syntax'), openBacklog: this.open('backlog'),
      openQuiz: this.open('quizSetup'), openTimer: () => { this.setState({ ov: 'timer' }); this.timerTick(); }, openAi: () => { this.setState({ ov: 'aiCards', aiPhase: 0 }); setTimeout(() => this.setState({ aiPhase: 1 }), 1800); },
      openRvMore: this.open('rvMore'), openDeckMore: this.open('deckMore'), close: this.close(), closeToPresets: this.open('presets'),
      cardTitle: st.cardTitle || 'New flashcard',
      // new card sheet
      simple: st.cmode === 'simple', adv: st.cmode !== 'simple', cmSimple: st.cmode === 'simple' ? 'on' : '', cmAdv: st.cmode !== 'simple' ? 'on' : '',
      setSimple: this.on({ cmode: 'simple' }), setAdv: this.on({ cmode: 'adv' }),
      fTxt: st.fMode !== 'hand', fHand: st.fMode === 'hand', bTxt: st.bMode !== 'hand', bHand: st.bMode === 'hand',
      fTxtCls: st.fMode !== 'hand' ? 'on' : '', fHandCls: st.fMode === 'hand' ? 'on' : '', bTxtCls: st.bMode !== 'hand' ? 'on' : '', bHandCls: st.bMode === 'hand' ? 'on' : '',
      setF: this.on({ fMode: 'text' }), setFH: this.on({ fMode: 'hand' }), setB: this.on({ bMode: 'text' }), setBH: this.on({ bMode: 'hand' }),
      ctype: st.ctype, ct: this.flags(['qa', 'both', 'type', 'cloze', 'occl', 'hand'], st.ctype), ctNotOccl: st.ctype !== 'occl', ctOccl: st.ctype === 'occl',
      ctLabel: { qa: 'Question and answer', both: 'Both ways', type: 'Type the answer', cloze: 'Fill in the blank', occl: 'Picture with covers', hand: 'From handwriting' }[st.ctype],
      setCt: { qa: this.open('newCard', { ctype: 'qa' }), both: this.open('newCard', { ctype: 'both' }), type: this.open('newCard', { ctype: 'type' }), cloze: this.open('newCard', { ctype: 'cloze' }), occl: this.open('newCard', { ctype: 'occl' }), hand: this.open('newCard', { ctype: 'hand' }) },
      addCard: this.toastH('Card added to ' + deckName, { ov: null }), saveCard: this.toastH('Card saved', { ov: null }),
      // covers (occlusion editor)
      covers: cov.map((r, i) => ({ st: 'left:' + Math.round(r.x) + 'px;top:' + Math.round(r.y) + 'px;width:' + Math.round(r.w) + 'px;height:' + Math.round(r.h) + 'px', n: i + 1 })),
      coverN: cov.length, coverBtn: 'Add ' + cov.length + (cov.length === 1 ? ' card' : ' cards'), coverLine: cov.length ? cov.length + (cov.length === 1 ? ' cover · 1 card' : ' covers · ' + cov.length + ' cards') : 'Drag over the parts to hide. Each shape is a card.',
      ocLiveOn: !!st.ocLive, ocLiveStyle: st.ocLive ? 'left:' + Math.round(st.ocLive.x) + 'px;top:' + Math.round(st.ocLive.y) + 'px;width:' + Math.round(st.ocLive.w) + 'px;height:' + Math.round(st.ocLive.h) + 'px' : '',
      ocDown: this.ocDown(), ocMove: this.ocMove(), ocUp: this.ocUp(), ocClear: this.on({ covers: [] }),
      occAll: st.occMode !== 'one' ? 'on' : '', occOne: st.occMode === 'one' ? 'on' : '', setOccAll: this.on({ occMode: 'all' }), setOccOne: this.on({ occMode: 'one' }),
      addCovers: this.toastH(cov.length + ' cards added to ' + deckName, { covers: [], ov: null }),
      // from handwriting
      hs: this.flags(['q', 'a', 'ready'], ['q', 'a', 'ready'][st.hstep || 0]), hStep: st.hstep || 0, hq: (st.hstep || 0) >= 1, ha: (st.hstep || 0) >= 2,
      lassoQ: this.on({ hstep: 1 }), lassoA: this.on({ hstep: 2 }), hReset: this.on({ hstep: 0 }), hAdd: this.toastH('Card added to Thermodynamics', { hstep: 0 }),
      hTab: this.flags(['qa', 'cov'], st.htab || 'qa'), hTabQa: (st.htab || 'qa') === 'qa' ? 'on' : '', hTabCov: st.htab === 'cov' ? 'on' : '', setHqa: this.on({ htab: 'qa' }), setHcov: this.on({ htab: 'cov' }),
      dirQa: st.dir !== 'both' ? 'on' : '', dirBoth: st.dir === 'both' ? 'on' : '', setDirQa: this.on({ dir: 'qa' }), setDirBoth: this.on({ dir: 'both' }),
      quick: st.quick, flipQuick: this.toggle('quick'), bgOn: st.bg, flipBg: this.toggle('bg'),
      // deck
      deckName, deckEmpty: !!st.newDeckOn, deckFull: !st.newDeckOn,
      dfil: this.cls(['all', 'New', 'Learning', 'Young', 'Mature', 'Suspended'], st.dfil),
      setDfil: { all: this.on({ dfil: 'all' }), New: this.on({ dfil: 'New' }), Learning: this.on({ dfil: 'Learning' }), Young: this.on({ dfil: 'Young' }), Mature: this.on({ dfil: 'Mature' }), Suspended: this.on({ dfil: 'Suspended' }) },
      cardList: dkList.filter((x) => st.dfil === 'all' || x.state === st.dfil).map((x) => Object.assign({}, x, { chip: 'chip chip-s st-' + x.state.toLowerCase(), open: this.open('newCard', { cardTitle: 'Edit card' }) })),
      listCount: dkList.filter((x) => st.dfil === 'all' || x.state === st.dfil).length + ' cards', dkSub, dkOrg: !st.newDeckOn && (st.deckSel || 'org') === 'org',
      openThermo: this.go('deck', { newDeckOn: false, deckSel: 'thermo', dfil: 'all' }), openGerman: this.go('deck', { newDeckOn: false, deckSel: 'german', dfil: 'all' }),
      deckNameIn: st.deckName || 'Reaction mechanisms', typeDeck: (e) => this.setState({ deckName: e.target.value }),
      createDeck: this.on({ ov: null, scr: 'deck', newDeckOn: true, hist: (st.hist || []).concat([st.scr]) }), openOrg: this.go('deck', { newDeckOn: false, deckSel: 'org', dfil: 'all' }),
      dbTag: st.deckBy !== 'folder' ? 'on' : '', dbFolder: st.deckBy === 'folder' ? 'on' : '', setDbTag: this.on({ deckBy: 'tag' }), setDbFolder: this.on({ deckBy: 'folder' }),
      // presets
      ret, retTxt: ret + ' %', retStyle: '--v:' + Math.round((ret - 70) / 27 * 100) + '%', setRet: (e) => this.setState({ ret: +e.target.value }), rpd: 'About ' + rpd + ' reviews a day',
      retNote: ret >= 93 ? 'More reviews, and you remember more. Good before an exam.' : ret >= 88 ? 'A good balance of reviews and memory.' : 'Fewer reviews, and you forget a little more.',
      newPd: st.newPd, newMinus: this.on({ newPd: Math.max(0, st.newPd - 5) }), newPlus: this.on({ newPd: st.newPd + 5 }),
      maxRev: st.maxRev, revMinus: this.on({ maxRev: Math.max(50, st.maxRev - 50) }), revPlus: this.on({ maxRev: st.maxRev + 50 }),
      ord: this.cls(['rev', 'mix', 'new'], st.order), setOrd: { rev: this.on({ order: 'rev' }), mix: this.on({ order: 'mix' }), new: this.on({ order: 'new' }) },
      b4: !two ? 'on' : '', b2: two ? 'on' : '', set4: this.on({ buttons: 4 }), set2: this.on({ buttons: 2 }),
      autoTrain: st.autoTrain, flipAuto: this.toggle('autoTrain'),
      trainIdle: st.train === 0, trainRun: st.train === 1, trainDone: st.train === 2,
      train: () => { if (st.train === 1) return; this.setState({ train: 1 }); setTimeout(() => this.setState({ train: 2 }), 1700); },
      trainLbl: st.train === 1 ? 'Optimizing…' : st.train === 2 ? 'Optimize again' : 'Optimize now',
      preset: this.cls(['def', 'cram', 'lang', 'gentle'], st.preset), setPreset: { def: setPre('def'), cram: setPre('cram'), lang: setPre('lang'), gentle: setPre('gentle') },
      pre, preShared: pre.shared, optDeck, rowMenuStyle,
      newOrd: this.cls(['added', 'random'], st.newOrd || 'added'), setNewOrd: { added: this.on({ newOrd: 'added' }), random: this.on({ newOrd: 'random' }) },
      revOrd: this.cls(['due', 'deck', 'random'], st.revOrd || 'due'), setRevOrd: { due: this.on({ revOrd: 'due' }), deck: this.on({ revOrd: 'deck' }), random: this.on({ revOrd: 'random' }) },
      btnNote: two ? 'Two buttons map to Again and Good. FSRS still schedules each card.' : 'Hard and Easy fine-tune the next interval. Most people use Good most of the time.',
      bury: st.bury !== false, flipBury: this.on({ bury: st.bury === false }),
      leechOn: st.leechOn !== false, flipLeech: this.on({ leechOn: st.leechOn === false }), leechN: st.leechN || 8,
      leechMinus: this.on({ leechN: Math.max(3, (st.leechN || 8) - 1) }), leechPlus: this.on({ leechN: Math.min(20, (st.leechN || 8) + 1) }),
      resetMsg: 'FSRS goes back to its default parameters for the ' + ({ def: 'Default', cram: 'Exam cram', lang: 'Languages', gentle: 'Gentle' })[st.preset] + ' preset. Your review history stays, and you can optimize again later.',
      rowMenu: { org: this.open('rowMenu', { deckSel: 'org', newDeckOn: false }), thermo: this.open('rowMenu', { deckSel: 'thermo', newDeckOn: false }), german: this.open('rowMenu', { deckSel: 'german', newDeckOn: false }) },
      rowOpen: this.go('deck', { newDeckOn: false, dfil: 'all' }),
      rowStudy: (st.deckSel || 'org') === 'org' ? this.startReview(false) : this.toastH('Nothing due in ' + DK[st.deckSel][0] + ' today. Practice it from the deck.', { ov: null }),
      doReset: this.toastH('Parameters reset to the FSRS-6 defaults', { ov: 'presets', train: 0 }),
      pd: { org: st.pdOrg, flipOrg: this.toggle('pdOrg'), thermo: st.pdTh, flipTh: this.toggle('pdTh'), ger: st.pdGer, flipGer: this.toggle('pdGer') },
      // syntax
      sx: { eq: st.sxEq, flipEq: this.toggle('sxEq'), br: st.sxBr, flipBr: this.toggle('sxBr'), bold: st.sxBold, flipBold: this.toggle('sxBold'), sr: st.sxSr, flipSr: this.toggle('sxSr') },
      sxFound: (3 + (st.sxEq ? 1 : 0) + (st.sxBr ? 1 : 0) + (st.sxBold ? 1 : 0)) + ' cards found in this note',
      sxSep: st.sxSep, sxSepIn: (e) => this.setState({ sxSep: e.target.value }),
      // backlog
      blDays: st.blDays, blMinus: this.on({ blDays: Math.max(2, st.blDays - 1) }), blPlus: this.on({ blDays: Math.min(14, st.blDays + 1) }),
      blLine: 'About ' + Math.ceil(64 / st.blDays) + ' extra cards a day for ' + st.blDays + ' days',
      blBars: Array.from({ length: 14 }, (_, i) => ({ st: 'height:' + (i < st.blDays ? Math.round(18 + 64 / st.blDays * 1.6) : 18) + 'px;background:' + (i < st.blDays ? 'var(--tint)' : 'var(--fill3)'), d: ['T', 'W', 'T', 'F', 'S', 'S', 'M'][i % 7] })),
      spread: this.toastH('64 overdue cards spread over ' + st.blDays + ' days', { ov: null }),
      // quiz
      qz: { from: QS.title, ai: QS.ai, notAi: !QS.ai, n: Math.min(z.q, LASTQ) + 1, label: q.label, q: q.q, choice: q.kind === 'choice', tf: q.kind === 'tf', type: q.kind === 'type', match: q.kind === 'match', res: !!qRes, noRes: !qRes, progStyle: '--v:' + Math.round((Math.min(z.q, LASTQ) + (qRes ? 1 : 0)) / QS.qs.length * 100) + '%', total: QS.qs.length,
        resLine: qRes === 'right' ? 'Right' : qRes === 'almost' ? 'Almost' : 'Wrong', resStyle: 'color:var(--' + (qRes === 'right' ? 'good' : qRes === 'almost' ? 'hard' : 'again') + ')', typed: z.typed || '', show: q.show || '', last: z.q >= LASTQ, notLast: z.q < 3,
        score: qzScore + ' of ' + QS.qs.length + ' right', scoreN: qzScore },
      qOpts: (q.opts || []).map((o, i) => ({ t: o, cls: 'qopt ' + (z.checked[z.q] ? (i === q.right ? 'ok' : z.pick[z.q] === i ? 'bad' : 'dim') : ''), pick: () => { if (z.checked[z.q]) return; this._qz({ pick: Object.assign({}, z.pick, { [z.q]: i }), checked: Object.assign({}, z.checked, { [z.q]: i === q.right ? 'right' : 'wrong' }) }); } })),
      qTf: ['True', 'False'].map((o, i) => ({ t: o, cls: 'qopt ' + (z.checked[z.q] ? (i === q.right ? 'ok' : z.pick[z.q] === i ? 'bad' : 'dim') : ''), pick: () => { if (z.checked[z.q]) return; this._qz({ pick: Object.assign({}, z.pick, { [z.q]: i }), checked: Object.assign({}, z.checked, { [z.q]: i === q.right ? 'right' : 'wrong' }) }); } })),
      qTyped: (e) => this._qz({ typed: e.target.value }),
      qCheck: () => { const tv = (z.typed || '').trim().toLowerCase(); this._qz({ checked: Object.assign({}, z.checked, { [z.q]: tv === q.answer ? 'right' : tv && q.answer.indexOf(tv.slice(0, 3)) === 0 ? 'almost' : 'wrong' }) }); },
      qL: (q.kind === 'match' ? q.left : []).map((t, i) => ({ t, cls: 'mt ' + ((z.mdone || []).indexOf(i) >= 0 ? 'done' : z.msel === i ? 'sel' : ''), tap: this.matchTap('l', i) })),
      qR: q.kind === 'match' ? [1, 3, 0, 2].map((k) => ({ t: q.right[k], cls: 'mt ' + ((z.mdone || []).indexOf(k) >= 0 ? 'done' : z.mwrong === k ? 'bad' : ''), tap: this.matchTap('r', k) })) : [],
      qNext: () => { if (z.q >= LASTQ) this.setState({ scr: 'quizDone' }); else this._qz({ q: z.q + 1, typed: '', msel: null, mdone: [], mwrong: null }); },
      qRows: QS.qs.map((qq, i) => ({ q: qq.q, k: qq.label, r: (z.checked || {})[i] || 'skipped', cls: 'qr-' + ((z.checked || {})[i] || 'wrong') })),
      qSrc: this.cls(['deck', 'note'], st.qzSrc), setQdeck: this.on({ qzSrc: 'deck' }), setQnote: this.on({ qzSrc: 'note' }), srcNote: st.qzSrc === 'note', srcDeck: st.qzSrc !== 'note',
      qStart: this.quizStart(), qRetry: this.quizStart(), exportHtml: this.toastH('Quiz exported as one offline HTML file'), saveDraft: this.toastH('Quiz draft saved next to Lecture 14'),
      qLim: this.cls(['none', 'five', 'ten'], st.qLim), setLim: { none: this.on({ qLim: 'none' }), five: this.on({ qLim: 'five' }), ten: this.on({ qLim: 'ten' }) },
      qk: { choice: st.qkC ? 'on' : '', tf: st.qkT ? 'on' : '', type: st.qkY ? 'on' : '', match: st.qkM ? 'on' : '', write: st.qkW ? 'on' : '', fc: this.toggle('qkC'), ft: this.toggle('qkT'), fy: this.toggle('qkY'), fm: this.toggle('qkM'), fw: this.toggle('qkW') },
      qHard: st.qHard, flipHard: this.toggle('qHard'), qShuf: st.qShuf, flipShuf: this.toggle('qShuf'), qCount: st.qCount, flipCount: this.toggle('qCount'),
      // timer
      tm: { txt: (t.mode === 'watch' ? (mm < 10 ? '0' : '') : '') + mm + ':' + (ss < 10 ? '0' : '') + ss, run: t.run, idle: !t.run, ring: 'stroke-dasharray:' + Math.round(tFrac * 691) + ' 691', label: { focus: 'Focus', short: 'Short break', long: 'Long break', watch: 'Stopwatch' }[t.mode], block: t.mode === 'watch' ? 'Counting up' : 'Block 2 of 4 · long break after 4' },
      tmMode: this.cls(['focus', 'short', 'long', 'watch'], t.mode), setTm: { focus: this.timerMode('focus'), short: this.timerMode('short'), long: this.timerMode('long'), watch: this.timerMode('watch') },
      tmGo: () => { this.setState({ tmr: Object.assign({}, t, { run: !t.run }) }); this.timerTick(); },
      tmSkip: () => this.setState({ tmr: Object.assign({}, t, { mode: t.mode === 'focus' ? 'short' : 'focus', left: t.mode === 'focus' ? 300 : 1500, run: false }) }),
      tmStop: this.on({ tmr: Object.assign({}, t, { run: false, left: { focus: 1500, short: 300, long: 900, watch: 0 }[t.mode] }) }),
      dnd: st.dnd, flipDnd: this.toggle('dnd'), autoC: st.autoC, flipAutoC: this.toggle('autoC'), lbEvery: st.lbEvery, lbMinus: this.on({ lbEvery: Math.max(2, st.lbEvery - 1) }), lbPlus: this.on({ lbEvery: Math.min(8, st.lbEvery + 1) }),
      // AI cards from a note
      aiReading: st.aiPhase === 0, aiDrafts: st.aiPhase === 1,
      aiKind: this.cls(['q', 'cloze', 'both'], st.aiKind), setAiKind: { q: this.on({ aiKind: 'q' }), cloze: this.on({ aiKind: 'cloze' }), both: this.on({ aiKind: 'both' }) },
      draftRows: D.drafts.map((d, i) => ({ q: st.aiKind === 'cloze' ? d.a.replace(/^(.{0,12})/, '$1') : d.q, a: st.aiKind === 'cloze' ? '[…] ' + d.q.toLowerCase() : d.a, on: !!keep[i], flip: () => this.setState({ keep: Object.assign({}, keep, { [i]: !keep[i] }) }), id: 'dr' + i })),
      keepLine: 'Keep ' + keepN + ' in Thermodynamics', keepAll: this.toastH(keepN + ' cards added to Thermodynamics', { ov: null }),
      // stats
      rg: this.cls(['m1', 'm3', 'y'], st.range), setRg: { m1: this.on({ range: 'm1' }), m3: this.on({ range: 'm3' }), y: this.on({ range: 'y' }) },
      rng: { label: rng.label, reviews: rng.reviews, perDay: rng.perDay + ' a day', days: rng.days },
      revBars: rng.right.map((v, i) => ({ a: 'height:' + Math.round(v / rmax * 120) + 'px', b: 'height:' + Math.round(rng.again[i] / rmax * 120) + 'px' })),
      fcBars: D.stats.forecast.map((v, i) => ({ st: 'height:' + Math.round(v / fmax * 96) + 'px' + (i === 0 ? ';background:var(--tint)' : ''), })),
    };
  }
}
module.exports = { StudyLogic };
