// Read role: ePub reader artboards (iPad + iPhone). Text is original sample prose, not the book's.
'use strict';
const L = require('./lib');
const { S, K, Th, icon, when, each, ai, catcher, sw, toastSlot } = L;
const IL = require('../ink/lib');
const PEN = require('../pen/pen');
// Ink notes beside the text (iPad): the shared pen tray with the ePub's own pens and colours, right-aligned
// above the progress line where the old bar sat.
const TRAY = { dev: 'ipad', label: 'Ink notes', tools: ['fountain', 'highlighter', 'eraser', 'lasso'], btns: [{ icon: 'undo', label: 'Undo', onClick: 'bar.undo' }, { icon: 'redo', label: 'Redo', onClick: 'bar.redo' }, { icon: 'fingerDraw', label: 'Draw with finger', onClick: 'pn.flipFinger', on: 'pn.fingerCls' }], recents: 2, wheel: false, fold: true, colors: ['a', 'r', 'b'], hls: ['y', 'gr'] };
const CFG = { ipad: PEN.cfgFor('ipad', Object.assign({ alignH: 'end', bottom: 80, bottomV: 80, top: 92 }, TRAY)), iphone: PEN.cfgFor('iphone', { tools: ['fountain'] }) };

const P = [
  'The first thing anyone noticed about the farm was the tree. It stood alone in the east field, wider than the barn door, and every spring it put out leaves a week before the woods did, as if it had heard the news first.',
  'Her grandfather photographed it on the first day of every month. He kept the prints in a shoe box, then in three shoe boxes, then in a drawer that would not close. Flip through them fast and the tree breathed.',
  '<span class="es {{ sc.s1 }}" onClick="{{ sp.s1 }}">A tree does nothing in a hurry, he told her once, and nothing by accident.</span> She was eight and thought he meant it as a joke. Later she understood it was the only rule he had ever trusted.',
  'Under the field the roots ran farther than the branches did above it. They met the roots of the hedge, and the roots of the hedge met the woods, and in the dark the whole valley was holding hands.',
  'In the dry summer the leaves turned early and the neighbours said the tree was finished. Her grandfather said nothing. He watered it from the rain barrel at dusk, a bucket at a time, and wrote the date on the barn wall.',
  '<span class="es {{ sc.s2 }}" onClick="{{ sp.s2 }}">By September it had dropped half its crown, and in April it leafed out anyway, a week before the woods.</span> He took the photograph, put it in the drawer, and went in for breakfast.',
  'She left for the city at eighteen and did not think about the tree for years. Then a box arrived from a lawyer, and inside the box were the photographs, all of them, in order, tied with garden twine.',
  '<span class="es {{ sc.s3 }}" onClick="{{ sp.s3 }}">She spread them across the floor of her flat until there was nowhere left to stand.</span> Eleven hundred months. A slow film of one life that had never once moved from where it began.',
  'The next morning she called in sick, rented a car and drove north until the roads narrowed to one lane, and then to gravel, and then to the field.',
  'The barn was gone. The fence was gone. The tree was there, and on its trunk, at the height of a man\'s shoulder, someone had nailed a small tin box with a lid that still opened.',
  'Every autumn the hedge birds came for the seeds and carried them off in every direction. Most landed on stone or road. A few landed in soft ground and waited, sometimes for years, for a gap in the light.',
  'He never wrote down what the tree meant to him. He wrote down rainfall, first frost, the day the swallows left. Read in a row, the dates said more than any sentence he might have tried.',
  'The town grew toward the farm one road at a time. Each new road brought a letter with an offer in it, and each letter went into the stove with the kindling.',
  'Inside the tin box was a key, a pencil stub and a card in his square handwriting. Keep taking the picture, it said. The first of the month. You will see.',
];
const SPREADS = [
  { ch: 'Roots', pages: [205, 206], left: [P[0], P[1], P[2], P[10]], right: [P[3], P[4], P[11]] },
  { ch: 'Roots', pages: [207, 208], left: [P[5], P[6], P[12]], right: [P[7], P[8], P[13]] },
  { ch: 'Trunk', pages: [209, 210], left: ['<span class="ech">Trunk</span>', P[9], P[0].replace('The first thing', 'Years later the first thing')], right: [P[13], P[1], P[11]] },
];

// Arabic sample book (original placeholder text): page progression right to left, one English name inside.
const ARB = {
  left: ['<span class="ech">الفصل الأول</span>', 'كانت المنارة أول ما يراه القادمون من البحر. بيضاء وضيقة، تقف على صخرة سوداء عند طرف الميناء، وتدور فيها النار كل ليلة كأنها تعدّ السفن واحدة واحدة.', 'كان جدي حارسها ثلاثين عامًا. يصعد الدرج كل مساء ومعه دفتر صغير، ويكتب فيه اسم كل سفينة تمر، واتجاه الريح، ولون الماء عند الغروب.'],
  right: ['حين مات وجدنا الدفاتر في صندوق خشبي تحت سريره، مرتبة حسب السنوات. في الصفحة الأخيرة سطر واحد بالإنجليزية، بخطه المائل: <span dir="ltr">Keep the light, the ships will come.</span>', 'قرأته أمي بصوت عالٍ ثم أغلقت الدفتر ولم تقل شيئًا. في الصباح صعدت الدرج بنفسها.', 'ومنذ ذلك اليوم لم تنطفئ المنارة ليلة واحدة.'],
};
const ROV = {
  left: ['<span class="ech">Lesson one</span>', 'In his youth Albert Einstein spent a year loafing aimlessly, and that idle year let him think about one question long enough to change how we see space and time.', 'Gravity, he decided, is not a force reaching across empty space. Space itself bends around a mass, the way a mattress sags under a sleeper, and things roll along the curve.'],
  right: ['The idea is simple to say and hard to hold in mind. A planet is not pulled toward the sun so much as it follows the straightest path the bent space allows.', 'From this one picture fall out black holes, the slow expansion of the universe, and clocks that run a little faster on a mountain than at sea level.', 'It is worth reading the equation once, even without the mathematics, the way one looks at a painting without knowing how the colours were mixed.'],
};
const CSS = `
.erw{position:absolute;inset:0}.er{position:absolute;inset:0;background:var(--er-bg);color:var(--er-fg);transition:background 400ms,color 400ms}
[data-th=sepia]{--er-bg:#F4ECD8;--er-fg:#4A3B28;--er-sub:#8B7A60}
[data-th=light]{--er-bg:#FFFFFF;--er-fg:#1C1C1E;--er-sub:#8E8E93}
[data-th=dark]{--er-bg:#1C1C1E;--er-fg:#E5E5EA;--er-sub:#8E8E93}
[data-th=black]{--er-bg:#000000;--er-fg:#C7C7CC;--er-sub:#6E6E73}
[data-th=app]{--er-bg:var(--page);--er-fg:var(--label);--er-sub:var(--label3)}
.espread{pointer-events:none;z-index:5;position:absolute;top:84px;bottom:86px;display:grid;gap:var(--er-gap,72px);transition:left 400ms,right 400ms}
.epage{position:relative;font-family:var(--er-font);font-size:var(--er-fs);line-height:var(--er-lh);text-align:var(--er-al);hyphens:var(--er-hy);-webkit-hyphens:var(--er-hy);overflow:hidden}
.epage p{margin:0 0 .2em;text-indent:1.4em}
.epage p:first-of-type{text-indent:0}
.epno{position:absolute;bottom:-34px;left:0;right:0;text-align:center;font:500 12px Inter;color:var(--er-sub)}
.ech{display:block;font-size:1.6em;font-weight:600;text-align:center;margin:.6em 0 1em;letter-spacing:.04em}
.es{pointer-events:auto;cursor:text;border-radius:3px;transition:background 160ms}
.es.on{background:rgba(31,94,255,.24);box-shadow:-2px 0 0 #1F5EFF,2px 0 0 #1F5EFF}
.es.h-y{background:rgba(255,214,51,.5)}.es.h-gr{background:rgba(104,211,145,.45)}.es.h-p{background:rgba(231,140,200,.4)}.es.h-bl{background:rgba(110,170,255,.38)}
.ehl{background:rgba(255,214,51,.5);border-radius:3px}
.etap{position:absolute;top:84px;bottom:86px;z-index:4;cursor:pointer}
.eprog{position:absolute;left:0;right:0;bottom:0;padding:26px 0 22px;background:linear-gradient(transparent,var(--er-bg) 45%);pointer-events:none;display:flex;flex-direction:column;align-items:center;gap:8px;z-index:20}
.eprog .epbar{width:520px;height:4px;border-radius:2px;background:color-mix(in srgb,var(--er-fg) 14%,transparent);position:relative}
.eprog .epbar i{position:absolute;left:0;top:0;bottom:0;border-radius:2px;background:var(--er-fg);opacity:.55}
.eprog button{pointer-events:auto}.eprog span{font:500 12.5px Inter;color:var(--er-sub)}
.ehint{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);z-index:30}
.th-dot{width:44px;height:44px;border-radius:50%;border:0;cursor:pointer;display:grid;place-items:center;font:600 13px Inter;box-shadow:inset 0 0 0 1px var(--sep-strong)}
.th-dot.on{box-shadow:0 0 0 2.5px var(--tint)}
.ebar{position:absolute;display:flex;justify-content:center;left:0;right:0;z-index:62}
.esel{display:flex;align-items:center;height:46px;padding:0 6px;border-radius:23px;background:var(--g-thick);backdrop-filter:var(--g-blur);-webkit-backdrop-filter:var(--g-blur);box-shadow:var(--sh-pop);white-space:nowrap}
[data-rt=on] .esel{background:var(--g-solid)}
.esel button{height:36px;padding:0 10px;border:0;background:none;border-radius:18px;font:600 14px Inter;color:var(--label);display:flex;align-items:center;gap:6px;cursor:pointer}
.esel .sp{width:1px;height:20px;background:var(--sep-strong)}
.hlsw{width:22px;height:22px;border-radius:50%;border:2px solid var(--card);box-shadow:0 0 0 1px var(--sep-strong)}
.margin-ink{position:absolute;top:84px;bottom:86px;width:150px;border-left:1.5px dashed color-mix(in srgb,var(--er-fg) 20%,transparent);z-index:5}
.hn{padding:12px 14px;border-radius:16px;background:var(--fill3);margin-bottom:8px;font:500 15px/22px 'Source Serif 4',Georgia,serif}
.hn small{display:block;font:600 11.5px Inter;color:var(--label2);margin-bottom:4px;letter-spacing:.02em}
.ctoc{display:flex;align-items:center;width:100%;border:0;background:none;padding:12px 12px;border-radius:14px;font:500 16px 'Source Serif 4',Georgia,serif;color:var(--label);cursor:pointer;text-align:left}
.ctoc.on{background:var(--tint-soft)}.ctoc small{margin-left:auto;font:500 13px Inter;color:var(--label3)}
.ctoc.sub{padding-left:28px;font-size:15px;color:var(--label2)}
.estate{position:absolute;left:0;right:0;top:200px;display:flex;flex-direction:column;align-items:center;gap:10px;text-align:center;z-index:6;padding:0 30px}
.scrollbook{position:absolute;top:84px;bottom:0;z-index:5;overflow-y:auto;scrollbar-width:none}
`;

class EpubLogic {
  _t() { return (this.state.th || 'app'); }
  turn(d) {
    return () => {
      const n = Math.max(0, Math.min(this.state.book === 'over' ? 2 : 0, this.state.sp + d));
      if (n === this.state.sp) { if (d > 0) this.toastShow('End of this sample'); return; }
      this.setState({ sp: n, sel: null, dir: d, hint: false });
    };
  }
  pickSel(k) { return () => this.setState({ sel: this.state.sel === k ? null : k, ov: null, chrome: true, hint: false }); }
  mark(kind, c) {
    return () => {
      const h = Object.assign({}, this.state.hl); h[this.state.sel] = c || this.state.hl[this.state.sel] || 'y';
      this.setState({ hl: h, sel: null, ov: kind === 'note' ? 'noteEdit' : null });
      if (kind !== 'note') this.toastShow('Highlighted');
    };
  }
  vals() {
    const st = this.state; const ph = st.dev === 'iphone';
    const fonts = { pub: "'Source Serif 4',Georgia,serif", serif: "Georgia,'Times New Roman',serif", sans: 'Inter,system-ui,sans-serif', dys: "'OpenDyslexic','Lexend','Atkinson Hyperlegible',Inter,sans-serif", ar: "'Inkstead Naskh','Noto Naskh Arabic',serif" };
    const lh = { s: 1.4, m: 1.6, l: 1.85 }[st.lh];
    const mg = { s: ph ? 18 : 64, m: ph ? 26 : 110, l: ph ? 38 : 170 }[st.mg];
    const twoCol = !ph && st.cols;
    const inkM = !ph && st.inkM && st.book === 'over' && !st.scroll;
    const right = mg + (inkM ? 150 : 0);
    const spreadStyle = `left:${mg}px;right:${right}px;grid-template-columns:${twoCol ? '1fr 1fr' : '1fr'};--er-gap:${twoCol ? 72 : 0}px`;
    const rootStyle = `--er-font:${fonts[st.font]};${st.font === 'ar' ? "--ar-read:'Inkstead Naskh';" : ''}--er-fs:${st.fs}px;--er-lh:${lh};--er-al:${st.just ? 'justify' : 'start'};--er-hy:${st.hyph ? 'auto' : 'manual'}`;
    const sc = {}, sp = {};
    ['s1', 's2', 's3'].forEach((k) => { sc[k] = st.sel === k ? 'on' : st.hl[k] ? 'h-' + st.hl[k] : ''; sp[k] = this.pickSel(k); });
    const page = st.book === 'rov' ? 11 : st.book === 'arb' ? 9 : [205, 207, 209][st.sp];
    const total = st.book === 'rov' ? 86 : st.book === 'arb' ? 74 : 502; const pct = Math.round(page / total * 100);
    const left = Math.max(0, Math.round((total - page) * 1.06));
    const ready = st.book === 'over' || st.book === 'rov' || st.book === 'arb';
    const hlist = [{ k: 's1', p: 205, t: 'A tree does nothing in a hurry, he told her once, and nothing by accident.' }, { k: 's2', p: 207, t: 'By September it had dropped half its crown, and in April it leafed out anyway, a week before the woods.' }, { k: 's3', p: 208, t: 'She spread them across the floor of her flat until there was nowhere left to stand.' }]
      .filter((h) => st.hl[h.k]).map((h) => Object.assign({}, h, { cls: 'h-' + st.hl[h.k], note: (st.notes || {})[h.k] || '', hasNote: !!(st.notes || {})[h.k], go: () => this.setState({ sp: h.p >= 209 ? 2 : h.p >= 207 ? 1 : 0, ov: null }) }));
    return {
      ready, isDrm: st.book === 'drm', isBad: st.book === 'bad', isRov: st.book === 'rov', isArb: st.book === 'arb',
      bookTitle: { over: 'The Overstory', rov: 'Seven Brief Lessons on Physics', arb: 'رسائل من البحر', drm: 'Bought book.epub', bad: 'Field guide.epub' }[st.book],
      erTh: this._t() === 'app' ? (this.themeName() === 'dark' ? 'dark' : 'app') : this._t(), rootStyle, spreadStyle, erTheme: { dark: 'dark', black: 'dark', sepia: 'paper', light: 'light' }[this._t()] || this.themeName(), twoCol, oneCol: !twoCol,
      s: this.flags(['a', 'b', 'c'], ['a', 'b', 'c'][st.sp]), sOver: this.flags(['a', 'b', 'c'], st.book === 'over' ? ['a', 'b', 'c'][st.sp] : null), sc, sp,
      chrome: st.chrome, chromeFlip: () => this.setState({ chrome: !this.state.chrome, sel: null, hint: false }), hint: st.hint && (st.book === 'over' || st.book === 'rov'),
      hintOff: this.on({ hint: false }), prev: this.turn(-1), next: this.turn(1),
      pg: { page, total, pct, lh: Math.floor(left / 60), lm: left % 60 }, progStyle: 'width:' + pct + '%',
      chapter: st.book === 'over' ? SPREADS_CH[st.sp] : st.book === 'rov' ? 'Lesson one · Carlo Rovelli' : st.book === 'arb' ? 'الفصل الأول · ليلى حداد' : 'Not opened', author: st.book === 'over' ? ' · Richard Powers' : '', pageL: page, pageR: page + 1,
      scrollMode: !!st.scroll, pageMode: !st.scroll,
      // display
      fontC: this.cls(['pub', 'serif', 'sans', 'dys', 'ar'], st.font), setFont: ['pub', 'serif', 'sans', 'dys', 'ar'].reduce((o, k) => { o[k] = this.on({ font: k }); return o; }, {}),
      fs: st.fs, fsMinus: this.on({ fs: Math.max(14, st.fs - 1) }), fsPlus: this.on({ fs: Math.min(28, st.fs + 1) }), fsStyle: '--v:' + Math.round((st.fs - 14) / 14 * 100) + '%',
      lhC: this.cls(['s', 'm', 'l'], st.lh), setLh: { s: this.on({ lh: 's' }), m: this.on({ lh: 'm' }), l: this.on({ lh: 'l' }) },
      mgC: this.cls(['s', 'm', 'l'], st.mg), setMg: { s: this.on({ mg: 's' }), m: this.on({ mg: 'm' }), l: this.on({ mg: 'l' }) },
      thC: this.cls(['app', 'light', 'sepia', 'dark', 'black'], this._t()), setTh: ['app', 'light', 'sepia', 'dark', 'black'].reduce((o, k) => { o[k] = this.on({ th: k }); return o; }, {}),
      just: st.just, justF: this.toggle('just'), hyph: st.hyph, hyphF: this.toggle('hyph'), cols: st.cols, colsF: this.toggle('cols'), scroll: st.scroll, scrollF: this.toggle('scroll'),
      // overlays
      ov: this.flags(['aa', 'toc', 'search', 'hl', 'more', 'books', 'noteEdit', 'card', 'look', 'ask', 'info', 'goto'], st.ov), close: this.on({ ov: null }),
      open: ['aa', 'toc', 'search', 'hl', 'more', 'books', 'info', 'goto'].reduce((o, k) => { o[k] = this.on({ ov: st.ov === k ? null : k, sel: null }); return o; }, {}),
      tocGo: { a: this.on({ sp: 0, ov: null }), b: this.on({ sp: 1, ov: null }), c: this.on({ sp: 2, ov: null }), x: () => { this.setState({ ov: null }); this.toastShow('That chapter is outside this sample'); } },
      tocC: this.cls(['a', 'b', 'c'], ['a', 'b', 'c'][st.sp]),
      q: st.q, qType: (e) => this.setState({ q: e.target.value }), qHits: (st.q || '').toLowerCase().indexOf('photo') === 0, qNone: !!st.q && (st.q || '').toLowerCase().indexOf('photo') !== 0,
      qGo: { a: this.on({ sp: 0, ov: null }), b: this.on({ sp: 1, ov: null }), c: () => { this.setState({ ov: null }); this.toastShow('Page 344 is outside this sample'); } },
      bm: !!(st.bms || {})[st.sp], bmC: (st.bms || {})[st.sp] ? 'on' : '', bmFlip: () => { const b = Object.assign({}, this.state.bms); b[this.state.sp] = !b[this.state.sp]; this.setState({ bms: b }); this.toastShow(b[this.state.sp] ? 'Bookmark added on page ' + page : 'Bookmark removed'); },
      sel: !!st.sel, selTop: st.dev === 'iphone' ? 'top:' + ({ s1: 330, s2: 150, s3: 300 }[st.sel] || 300) + 'px' : 'top:' + ({ s1: 352, s2: 182, s3: 150 }[st.sel] || 200) + 'px',
      mk: { y: this.mark('hl', 'y'), gr: this.mark('hl', 'gr'), p: this.mark('hl', 'p'), bl: this.mark('hl', 'bl'), note: this.mark('note') },
      selCopy: () => { this.setState({ sel: null }); this.toastShow('Copied with the book and page'); }, selCard: this.on({ ov: 'card' }), selLook: this.on({ ov: 'look' }), selAsk: this.on({ ov: 'ask' }),
      cardAdd: () => { this.setState({ ov: null, sel: null }); this.toastShow('Flashcard added to Reading'); },
      noteText: st.noteIn || '', noteType: (e) => this.setState({ noteIn: e.target.value }), noteSave: () => { const n = Object.assign({}, this.state.notes); const k = Object.keys(this.state.hl).pop(); n[k] = this.state.noteIn || 'Grandfather\'s rule'; this.setState({ notes: n, ov: null, noteIn: '' }); this.toastShow('Note added'); },
      hlist, hlAny: hlist.length > 0, hlNone: !hlist.length, hlExport: () => this.toastShow('Highlights saved as “The Overstory, highlights.md”'),
      nextStyle: inkM ? 'right:' + (150 + mg) + 'px;width:16%' : 'right:0;width:22%', inkM: inkM, inkMOn: st.inkM, inkMF: () => { this.setState({ inkM: !this.state.inkM, ov: null }); this.toastShow(this.state.inkM ? 'Ink notes hidden' : 'Write in the margin with Apple Pencil'); },
      ink: this.inkVals('em'), bar: this.inkBar('em'), inkStyle: `right:${mg}px`,
      ...(() => { const tb = this.trayVals('em'); return Object.assign(this.toolOptVals('em'), { tb, pn: Object.assign(this.penVals(tb), this.state.inkM ? {} : { shiftStyle: 'transform:none' }), spreadShift: spreadStyle + (ph ? ';top:110px;bottom:120px' : '') + ';' + (this.state.inkM ? this.penVals(tb).shiftStyle : 'transform:none'), cp: this.colorVals(), noop: () => {},
        openColor: this.on({ colorPop: !st.colorPop }), closeColor: this.on({ colorPop: false }), colorPop: !!st.colorPop, openPenBox: () => this.toastShow('Pen box is in your notebooks'),
        askClear: () => { this.inkClear('em'); this.setState({ trayOpen: false }); this.toastShow('Cleared the ink notes on this page. Undo brings them back'); } }); })(),
      listen: !!st.listen, listenOn: this.on({ listen: true, ov: null }), listenOff: this.on({ listen: false }), lplay: !!st.lplay, lpause: !st.lplay, lT: this.toggle('lplay'),
      book: { over: this.on({ book: 'over', ov: null, sp: 1, sel: null }), rov: this.on({ book: 'rov', ov: null, sp: 0, sel: null, hint: false }), arb: this.on({ book: 'arb', ov: null, sp: 0, sel: null, hint: false }), drm: this.on({ book: 'drm', ov: null, sel: null, hint: false }), bad: this.on({ book: 'bad', ov: null, sel: null, hint: false }) },
      bookC: this.cls(['over', 'rov', 'arb', 'drm', 'bad'], st.book), syncNote: () => this.toastShow('Reading position synced from iPhone'),
      gotoGo: () => { this.setState({ ov: null, sp: 2 }); this.toastShow('Page 209'); },
    };
  }
}
const SPREADS_CH = SPREADS.map((s) => s.ch);

function spreadMarkup(dev, i) {
  const s = SPREADS[i]; const ph = dev === 'iphone';
  const pg = (list, n) => `<div class="epage">${list.map((t) => t.indexOf('<span class="ech">') === 0 ? t : `<p>${t}</p>`).join('')}<div class="epno">${n}</div></div>`;
  if (ph) return pg(s.left.concat(s.right.slice(0, 1)), s.pages[0]);
  return `${pg(s.left, s.pages[0])}${when('twoCol', pg(s.right, s.pages[1]), true)}`;
}

function readerBody(dev) {
  const ph = dev === 'iphone';
  const rovPg = (l, n) => `<div class="epage">${l.map((t) => t.indexOf('<span') === 0 ? t : `<p>${t}</p>`).join('')}<div class="epno">${n}</div></div>`;
  const arbPg = (l, n) => `<div class="epage">${l.map((t) => t.indexOf('<span class="ech">') === 0 ? t : `<p>${t}</p>`).join('')}<div class="epno">${n}</div></div>`;
  const arb = when('isArb', `<div class="espread anim-page ar-book" dir="rtl" lang="ar" style="{{ spreadShift }}">${ph ? arbPg(ARB.left.concat(ARB.right.slice(0, 1)), 9) : arbPg(ARB.left, 9) + when('twoCol', arbPg(ARB.right, 10), true)}</div>`);
  const rov = when('isRov', `<div class="espread anim-page" style="{{ spreadShift }}">${ph ? rovPg(ROV.left.concat(ROV.right.slice(0, 1)), 11) : rovPg(ROV.left, 11) + when('twoCol', rovPg(ROV.right, 12), true)}</div>`);
  const spreads = arb + rov + [0, 1, 2].map((i) => when(`s.${'abc'[i]}`, `<div class="espread anim-page" style="{{ spreadShift }}">${spreadMarkup(dev, i)}</div>`, i === 1)).join('').replace(/<sc-if value="\{\{ s\.(a|b|c) \}\}"/g, '<sc-if value="{{ sOver.$1 }}"');
  const scrollBook = `<div class="scrollbook" style="{{ spreadStyle }}${ph ? ';top:110px' : ''}"><div class="pen-shift" style="{{ pn.shiftStyle }}"><div class="epage" style="overflow:visible">${SPREADS.map((s) => s.left.concat(s.right).map((t) => t.indexOf('<span class="ech">') === 0 ? t : `<p>${t}</p>`).join('')).join('')}<div style="height:200px"></div></div></div></div>`;
  return `<div class="er">
${when('ready', `${when('pageMode', `${spreads}<div class="etap" style="left:0;width:22%" onClick="{{ prev }}" aria-label="Previous page"></div><div class="etap" style="left:38%;width:24%" onClick="{{ chromeFlip }}" aria-label="Show or hide controls"></div><div class="etap" style="{{ nextStyle }}" onClick="{{ next }}" aria-label="Next page"></div>`, true)}${when('scrollMode', scrollBook)}`, true)}
${ph ? '' : when('inkM', `<div class="margin-ink" style="{{ inkStyle }}"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${when('s.a', K.svg(150, 650, `<text x="14" y="282" class="ic-r" fill="currentColor" style="font:500 22px Caveat" transform="rotate(-4 14 282)">a bucket at a time</text>` + K.P(K.stroke(K.catmull([[10, 292], [-10, 296], [-40, 300]], 6), { w: 1.6, seed: 9, raw: true }), 'r')))}${K.INK_SVG(150, 650, 'ink')}${S.inkSelBar('ink', 'bar')}</div></div>`)}
</div>`;
}

function chrome(dev) {
  const ph = dev === 'iphone';
  const top = ph
    ? `${S.iphoneNavBar({ title: '', leading: [{ icon: 'back', label: 'Library', href: S.href('iphone', 'Library') }], trailing: [{ icon: 'search', label: 'Search', onClick: 'open.search' }, { icon: 'textSize', label: 'Text and display', onClick: 'open.aa' }, { icon: 'more', label: 'More', onClick: 'open.more' }] })}<button style="position:absolute;left:68px;right:160px;top:56px;height:44px;border:0;background:none;display:flex;flex-direction:column;align-items:center;justify-content:center;color:var(--er-fg);z-index:21;cursor:pointer" aria-label="Books" onClick="{{ open.books }}"><span style="font:600 14.5px Inter">{{ bookTitle }}</span><span style="font:500 11.5px Inter;color:var(--er-sub)">{{ chapter }}</span></button>`
    : `<div class="glass title-pill" style="position:absolute;left:16px;top:28px;z-index:20"><a class="gbtn" aria-label="Library" href="${S.href('ipad', 'Library')}">${icon('back', 22, { sw: 2 })}</a><button class="gbtn" aria-label="Contents" onClick="{{ open.toc }}">${icon('listBullet', 21)}</button><button class="tp-text" style="border:0;background:none;text-align:left;cursor:pointer;color:inherit;padding:0" aria-label="Books" onClick="{{ open.books }}"><span class="tp-title" style="display:flex;gap:4px;align-items:center">{{ bookTitle }}${icon('chevDown', 13, { sw: 2.4 })}</span><span class="tp-sub">{{ chapter }}{{ author }}</span></button></div>
${S.ipadToolbar([[{ icon: 'search', label: 'Search', onClick: 'open.search' }, { icon: 'textSize', label: 'Text and display', onClick: 'open.aa' }, { icon: 'bookmark', label: 'Bookmark', onClick: 'bmFlip', on: 'bmC' }, { icon: 'highlight', label: 'Highlights and notes', onClick: 'open.hl' }, { icon: 'more', label: 'More', onClick: 'open.more' }]], { right: 24 })}`;
  const bottom = `<sc-if value="{{ ready }}" hint-placeholder-val="{{ true }}"><div class="eprog anim-fade"${ph ? ' style="padding-bottom:30px"' : ''}><div class="epbar" style="${ph ? 'width:330px' : ''}"><i style="{{ progStyle }}"></i></div><span>Page {{ pg.page }} of {{ pg.total }} · {{ pg.pct }} % · {{ pg.lh }} h {{ pg.lm }} min left in book</span>${ph ? `<div class="glass" style="display:flex;gap:4px;padding:0 6px;height:50px;align-items:center;margin-top:4px">${[['listBullet', 'Contents', 'open.toc'], ['bookmark', 'Bookmark', 'bmFlip', 'bmC'], ['highlight', 'Highlights and notes', 'open.hl']].map(([ic, l, h, on]) => `<button class="gbtn${on ? ` {{ ${on} }}` : ''}" aria-label="${l}" onClick="{{ ${h} }}">${icon(ic, 21)}</button>`).join('')}</div>` : ''}</div></sc-if>`;
  return when('chrome', `<div class="anim-fade">${top}</div>${bottom}`, true);
}

function selBar(dev) {
  const ph = dev === 'iphone';
  const swc = (c) => `<button aria-label="Highlight ${c}" onClick="{{ mk.${c} }}" style="padding:0 5px"><span class="hlsw" style="background:var(--hl-${c})"></span></button>`;
  return when('sel', `<div class="ebar" style="{{ selTop }}"><div class="esel anim-pop">${swc('y')}${ph ? '' : swc('gr') + swc('p') + swc('bl')}<span class="sp"></span><button onClick="{{ mk.note }}" aria-label="Note">${icon('addNote', 17)}${ph ? '' : 'Note'}</button><button onClick="{{ selCard }}" aria-label="Flashcard">${icon('flashcard', 16)}${ph ? '' : 'Flashcard'}</button><button onClick="{{ selLook }}" aria-label="Look up">${ph ? icon('lookUp', 17) : 'Look up'}</button><button onClick="{{ selCopy }}" aria-label="Copy">${ph ? icon('copy', 17) : 'Copy'}</button><button onClick="{{ selAsk }}" aria-label="Ask AI" style="color:var(--ai)">${icon('sparkle', 15)}${ph ? '' : 'Ask'}</button></div></div>`);
}

function overlays(dev) {
  const ip = dev === 'ipad';
  const sh = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'close' }, o));
  const pad = `padding:0 ${ip ? 22 : 16}px 22px`;
  const aaBody = `<div style="padding:${ip ? '16px 18px' : '0 16px 24px'}">
<div style="display:flex;gap:6px;overflow-x:auto;scrollbar-width:none;margin-bottom:14px">${[['pub', 'Publisher'], ['serif', 'Serif'], ['sans', 'Sans'], ['dys', 'Dyslexia'], ['ar', 'Naskh']].map(([k, n]) => `<button class="chip {{ fontC.${k} }}" onClick="{{ setFont.${k} }}">${n}</button>`).join('')}</div>
<div style="display:flex;align-items:center;gap:12px"><button class="btn btn-gray btn-icon btn-s" aria-label="Smaller text" onClick="{{ fsMinus }}">${icon('textSize', 14)}</button><div class="progress" style="flex:1;{{ fsStyle }}"><i></i></div><button class="btn btn-gray btn-icon btn-s" aria-label="Larger text" onClick="{{ fsPlus }}">${icon('textSize', 21)}</button></div><div class="sec" style="font:500 12px Inter;text-align:center;margin:4px 0 12px">Text size {{ fs }}</div>
<div class="list-label" style="margin-top:0">Line spacing</div>${S.segmented([{ label: 'Tight', onClick: 'setLh.s', on: 'lhC.s' }, { label: 'Normal', onClick: 'setLh.m', on: 'lhC.m' }, { label: 'Loose', onClick: 'setLh.l', on: 'lhC.l' }], { small: true })}
<div class="list-label">Margins</div>${S.segmented([{ label: 'Narrow', onClick: 'setMg.s', on: 'mgC.s' }, { label: 'Medium', onClick: 'setMg.m', on: 'mgC.m' }, { label: 'Wide', onClick: 'setMg.l', on: 'mgC.l' }], { small: true })}
<div class="list-label">Theme</div><div style="display:flex;justify-content:space-between">${[['app', 'Like the app', 'var(--page)', 'var(--label)'], ['light', 'Light', '#fff', '#1c1c1e'], ['sepia', 'Sepia', '#F4ECD8', '#4A3B28'], ['dark', 'Dark', '#1C1C1E', '#E5E5EA'], ['black', 'Black', '#000', '#C7C7CC']].map(([k, n, bg, fg]) => `<div style="display:flex;flex-direction:column;align-items:center;gap:5px;font:500 11px Inter;color:var(--label2)"><button class="th-dot {{ thC.${k} }}" style="background:${bg};color:${fg}" aria-label="${n}" onClick="{{ setTh.${k} }}">Aa</button>${n}</div>`).join('')}</div>
<div class="list" style="margin-top:14px">${sw('Justify', 'just', 'justF')}${sw('Hyphenation', 'hyph', 'hyphF')}${ip ? sw('Two columns in landscape', 'cols', 'colsF') : ''}${sw('Scroll instead of turning pages', 'scroll', 'scrollF')}</div></div>`;
  const aa = ip ? `<div class="popover anim-pop" style="right:84px;top:88px;width:380px;--origin:top right;z-index:90;max-height:700px;overflow:auto">${aaBody}</div>` : sh({ title: 'Text and display', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: aaBody });
  const toc = sh({ title: 'Contents', width: ip ? 520 : undefined, trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><div class="list" style="padding:6px">
<button class="ctoc" onClick="{{ tocGo.x }}">Prologue<small>1</small></button><button class="ctoc" onClick="{{ tocGo.x }}">Roots<small>9</small></button><button class="ctoc sub {{ tocC.a }}" onClick="{{ tocGo.a }}">The east field<small>205</small></button><button class="ctoc sub {{ tocC.b }}" onClick="{{ tocGo.b }}">The shoe boxes<small>207</small></button>
<button class="ctoc {{ tocC.c }}" onClick="{{ tocGo.c }}">Trunk<small>209</small></button><button class="ctoc" onClick="{{ tocGo.x }}">Crown<small>331</small></button><button class="ctoc" onClick="{{ tocGo.x }}">Seeds<small>471</small></button></div>
<div class="list-label">Bookmarks</div>${S.list([S.listRow({ icon: 'bookmark', iconBg: '#C8372D', title: 'Page 206', sub: 'Roots · Sat', onClick: 'tocGo.a' }), S.listRow({ icon: 'bookmark', iconBg: '#C8372D', title: 'Page 120', sub: 'Roots · Nov', onClick: 'tocGo.x' })])}</div>` });
  const search = sh({ title: 'Search in this book', detent: 'large', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}"><input class="input" aria-label="Search in this book" placeholder="Search in this book" value="{{ q }}" onInput="{{ qType }}">
${when('qHits', `<div class="list-label">3 results</div>${S.list([S.listRow({ title: 'Page 205', sub: 'Her grandfather photographed it on the first day of every month.', onClick: 'qGo.a' }), S.listRow({ title: 'Page 207', sub: '…and inside the box were the photographs, all of them…', onClick: 'qGo.b' }), S.listRow({ title: 'Page 344', sub: 'The last photograph was not in the drawer.', onClick: 'qGo.c' })])}`)}
${when('qNone', `<div class="empty" style="padding:30px 0">${S.emptyArt('search', 80)}<div class="empty-title" style="font-size:17px">No results for “{{ q }}”</div><div class="empty-body">Search looks at the whole book, not your notes.</div></div>`)}</div>` });
  const hl = sh({ title: 'Highlights and notes', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">
${when('hlAny', `${each('hlist', 'h', `<button class="hn" style="display:block;width:100%;text-align:left;border:0;cursor:pointer;color:var(--label)" onClick="{{ h.go }}"><small>PAGE {{ h.p }}</small><span class="es {{ h.cls }}">{{ h.t }}</span><sc-if value="{{ h.hasNote }}" hint-placeholder-val="{{ false }}"><div style="font:500 13.5px Inter;color:var(--label2);margin-top:6px">${icon('addNote', 13)} {{ h.note }}</div></sc-if></button>`, 1)}`)}
${when('hlNone', `<div class="empty" style="padding:24px 0"><div class="empty-title" style="font-size:17px">No highlights yet</div><div class="empty-body">Select a sentence to highlight it.</div></div>`)}
${ip ? `<div class="hn"><small>PAGE 205 · INK IN THE MARGIN</small><span class="ic-r" style="font:500 22px Caveat">a bucket at a time</span></div>` : ''}
<button class="btn btn-tinted btn-wide" style="margin-top:8px" onClick="{{ hlExport }}">${icon('note', 16)}Save as a Markdown note</button></div>` });
  const more = S.menu({ style: (ip ? 'right:24px;top:88px' : 'right:16px;top:104px') + ';z-index:90;width:280px', items: [{ label: 'Go to page…', icon: 'find', onClick: 'open.goto' }].concat(ip ? [{ label: 'Ink notes beside the text', icon: 'pencil', check: 'inkMOn', onClick: 'inkMF' }] : []).concat([{ label: 'Book info', icon: 'info', onClick: 'open.info' }, { label: 'Sync reading position', icon: 'sync', onClick: 'syncNote' }, { sep: true, if: 'listenShow' }, { head: 'AI · turn off in Settings', if: 'listenShow' }, { label: 'Listen', icon: 'headphones', onClick: 'listenOn', if: 'listenShow' }]).concat(ip ? [] : [{ sep: true }, { head: 'Ink notes beside the text are on iPad.' }]) });
  const books = S.menu({ style: (ip ? 'left:16px;top:88px;--origin:top left' : 'left:16px;top:104px;--origin:top left') + ';z-index:90;width:340px', items: [{ head: 'Books' }, { label: 'The Overstory', icon: 'epub', check: 'bookC.over', onClick: 'book.over', aria: 'Open The Overstory' }, { label: 'Seven Brief Lessons on Physics', icon: 'epub', check: 'bookC.rov', onClick: 'book.rov', aria: 'Open Seven Brief Lessons' }, { label: 'رسائل من البحر', icon: 'epub', check: 'bookC.arb', onClick: 'book.arb', aria: 'Open رسائل من البحر' }, { label: 'Bought book.epub', icon: 'lock', onClick: 'book.drm', aria: 'Open Bought book' }, { label: 'Field guide.epub', icon: 'warning', onClick: 'book.bad', aria: 'Open Field guide' }] });
  const card = sh({ title: 'New flashcard', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Add', bold: true, onClick: 'cardAdd' }, body: `<div style="${pad}"><div class="list-label">Front</div><textarea class="input" rows="2" aria-label="Front">What was the grandfather's one rule about trees?</textarea><div class="list-label" style="margin-top:12px">Back</div><textarea class="input" rows="2" aria-label="Back">A tree does nothing in a hurry, and nothing by accident.</textarea><div class="list-foot sec">Linked to page 205. Deck: Reading.</div></div>` });
  const note = sh({ title: 'Note', detent: 'medium', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Save', bold: true, onClick: 'noteSave' }, body: `<div style="${pad}"><textarea class="input" rows="4" aria-label="Note" placeholder="Write a note" value="{{ noteText }}" onInput="{{ noteType }}"></textarea></div>` });
  const look = `<div class="popover anim-pop" style="${ip ? 'left:50%;margin-left:-170px;top:220px' : 'left:31px;top:260px'};width:340px;z-index:90"><div style="padding:16px 18px 6px;font:700 18px 'Source Serif 4',Georgia,serif">hurry</div><div style="padding:0 18px 12px;font:500 14px/20px Inter;color:var(--label2)"><i>noun.</i> Great haste. <i>verb.</i> Move or act quickly. From the system dictionary.</div><div style="display:flex;gap:8px;padding:0 14px 14px"><button class="btn btn-gray btn-s" style="flex:1" onClick="{{ close }}">Search this book</button><button class="btn btn-gray btn-s" style="flex:1" onClick="{{ close }}">Search the web</button></div></div>`;
  const ask = `<div class="popover anim-pop" style="${ip ? 'left:50%;margin-left:-170px;top:220px' : 'left:31px;top:260px'};width:340px;z-index:90"><div style="padding:16px 18px 6px;font:600 15px Inter;display:flex;gap:8px;align-items:center">Ask about the selection ${ai()}</div><div style="padding:0 18px 12px;font:500 14.5px/21px Inter">The line sets up the book's idea of slow time: the tree's changes only show across years, which the monthly photographs make visible on pages 205 and 208.</div><div style="padding:0 14px 14px"><button class="btn btn-gray btn-wide btn-s" onClick="{{ close }}">Close</button></div></div>`;
  const info = sh({ title: 'Book info', detent: 'medium', trailing: { label: 'Done', bold: true, onClick: 'close' }, body: `<div style="${pad}">${S.list([['Title', '{{ bookTitle }}'], ['Author', 'Richard Powers'], ['Pages', '502 (estimated for this text size)'], ['Language', 'English'], ['Size', '2.8 MB'], ['Read', '41 %, last on iPhone today 7:50']].map(([k, v]) => S.listRow({ title: k, value: v })))}</div>` });
  const goto = sh({ title: 'Go to page', detent: 'small', leading: { label: 'Cancel', onClick: 'close' }, trailing: { label: 'Go', bold: true, onClick: 'gotoGo' }, body: `<div style="${pad}"><input class="input" aria-label="Page" value="209"><div class="list-foot sec">Pages follow the text size. Chapter starts stay fixed.</div></div>` });
  return [when('ov.aa', (ip ? catcher('close', 55) : '') + aa), when('ov.toc', toc), when('ov.search', search), when('ov.hl', hl), when('ov.more', catcher('close', 55) + more), when('ov.books', catcher('close', 55) + books),
    when('ov.card', card), when('ov.noteEdit', note), when('ov.look', catcher('close', 55) + look), when('ov.ask', catcher('close', 55) + ask), when('ov.info', info), when('ov.goto', goto)].join('\n');
}

function states(dev) {
  return `${when('isDrm', `<div class="estate anim-rise"><div style="width:84px;height:84px;border-radius:26px;background:var(--fill);display:grid;place-items:center;color:var(--label2)">${icon('lock', 40)}</div><div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif">“Bought book.epub” can't be opened</div><div class="sec" style="font:500 15px/21px Inter;max-width:400px">It is protected with DRM by the store it came from. Open it in that store's app, or download a DRM-free copy if the store offers one.</div><button class="btn btn-gray" onClick="{{ book.over }}">Back to The Overstory</button></div>`)}
${when('isBad', `<div class="estate anim-rise"><div style="width:84px;height:84px;border-radius:26px;background:var(--fill);display:grid;place-items:center;color:var(--danger)">${icon('warning', 40)}</div><div style="font:700 22px 'Inter Tight',Inter,system-ui,sans-serif">“Field guide.epub” can't be opened</div><div class="sec" style="font:500 15px/21px Inter;max-width:400px">The file is damaged. The copy on your other devices may still be fine.</div><button class="btn btn-gray" onClick="{{ book.over }}">Back to The Overstory</button></div>`)}`;
}

function listenBar(dev) {
  const ip = dev === 'ipad';
  return when('listen', `<div class="glass thick anim-rise" style="position:absolute;${ip ? 'left:24px;width:420px;bottom:80px' : 'left:12px;right:12px;bottom:150px'};border-radius:28px;padding:10px 12px;z-index:32;display:flex;align-items:center;gap:10px"><button class="btn btn-filled btn-icon" style="width:44px;height:44px;border-radius:22px;flex:none" aria-label="Play or pause" onClick="{{ lT }}">${when('lpause', icon('playFill', 18, { color: '#fff' }), true)}${when('lplay', icon('pauseFill', 18, { color: '#fff' }))}</button><div style="flex:1"><div style="font:600 14px Inter;display:flex;gap:6px;align-items:center">Listen ${ai()}</div><div class="sec" style="font:500 12px Inter">From page {{ pageL }} · Ava (English) · 1×</div></div><button class="gbtn" aria-label="Close Listen" onClick="{{ listenOff }}">${icon('close', 18)}</button></div>`);
}

function body(dev) {
  const ip = dev === 'ipad';
  return `<div class="erw" data-th="{{ erTh }}" data-theme="{{ erTheme }}" style="{{ rootStyle }}">${readerBody(dev)}${states(dev)}${S.statusBar(dev)}${chrome(dev)}</div>
${when('hint', `<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;pointer-events:none;z-index:30"><div class="glass thick anim-pop" style="pointer-events:auto;border-radius:22px;padding:14px 18px;display:flex;gap:12px;align-items:center;max-width:${ip ? 360 : 320}px"><span style="font:500 14px/19px Inter">Tap the middle of the page for controls, the sides to turn pages.</span><button class="btn btn-filled btn-s" onClick="{{ hintOff }}">OK</button></div></div>`)}
${ip ? when('inkM', PEN.tray(TRAY) + PEN.zones(CFG.ipad) + PEN.card({ dev: 'ipad' }) + when('colorPop', `<div style="position:absolute;inset:0;z-index:35" onClick="{{ closeColor }}"></div>${IL.colorPicker({ style: '{{ pn.popStyle }}' })}`)) : ''}
${selBar(dev)}${listenBar(dev)}${overlays(dev)}${toastSlot(ip ? 90 : 160)}${ip ? '' : S.homeIndicator()}`;
}

function build(device) {
  const st = { dev: device, book: 'over', sp: 0, sel: null, hl: { s2: 'y' }, notes: { s2: 'He never said whether it was stubbornness or faith.' }, chrome: true, hint: true, th: 'app', font: 'pub', fs: device === 'ipad' ? 19 : 18, lh: 'm', mg: 'm',
    just: true, hyph: true, cols: true, scroll: false, ov: null, q: 'photo', bms: {}, inkM: device === 'ipad', listen: false, lplay: false, noteIn: '' };
  const logic = L.logicFrom(EpubLogic, {}).replace(/SPREADS_CH\[st\.sp\]/, `${JSON.stringify(SPREADS_CH)}[st.sp]`);
  const html = L.page.artboard({ aiTweak: true, title: `Lumen · ${device === 'ipad' ? 'iPad' : 'iPhone'} · ePub`, w: device === 'ipad' ? 1180 : 402, h: device === 'ipad' ? 820 : 874, ink: false, state: st, body: body(device), logic: IL.INK_PLUS + IL.TRAY_LOGIC + IL.COLOR_LOGIC + IL.TOOLOPT_LOGIC + PEN.penLogic(CFG[device]) + logic, extraCss: CSS + (device === 'ipad' ? IL.INK_CSS + PEN.PEN_CSS(device) : '') });
  return L.out(device, 'ePub', html);
}
build('ipad');
build('iphone');
