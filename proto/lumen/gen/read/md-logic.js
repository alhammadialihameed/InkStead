// Read role: Markdown artboard logic (a real class so Node can check it; pasted into DCLogic).
'use strict';

class MdLogic {
  findVals(view, doc) {
    const st = this.state, FT = { carnot: 3, chapter: 3, trap: 2, drift: 2, cycle: 2, efficiency: 1 };
    const q = (st.fq || '').trim().toLowerCase();
    const term = q.length >= 2 ? Object.keys(FT).find((t) => t.indexOf(q) === 0 || (q.indexOf(t) === 0 && q.length <= t.length + 2)) : null;
    const can = doc === 'thesis' && view === 'live';
    const n = term && can ? FT[term] : 0; const i = n ? (st.fi || 0) % n : 0;
    // Bring the current match into view inside the note's own scroller (not the page around the artboard).
    const reveal = (root, k) => setTimeout(() => {
      const el = root && root.querySelector('.md-col mark.t-' + term + '.i' + k); const sc = el && el.closest('.md-scroll'); if (!sc) return;
      const r = el.getBoundingClientRect(), sr = sc.getBoundingClientRect(); const z = sc.offsetHeight / (sr.height || 1);
      const top = sc.scrollTop + (r.top - sr.top) * z - sc.clientHeight * 0.4; const reduced = !!root.closest('[data-motion=reduced]');
      sc.scrollTo({ top: Math.max(0, top), behavior: reduced ? 'auto' : 'smooth' });
    }, 40);
    const rootOf = (e) => e && e.currentTarget && e.currentTarget.closest ? e.currentTarget.closest('.lm') : null;
    const step = (d) => (e) => { if (!n) return; const k = ((st.fi || 0) + d + n) % n; this.setState({ fi: k }); reveal(rootOf(e), k); };
    return {
      findOn: !!st.find && view !== 'read', fq: st.fq || '', fqIn: (e) => { const root = rootOf(e); this.setState({ fq: e.target.value, fi: 0 }); const q2 = e.target.value.trim().toLowerCase(); const t2 = q2.length >= 2 ? Object.keys(FT).find((t) => t.indexOf(q2) === 0) : null; if (t2 && can) setTimeout(() => { const el = root && root.querySelector('.md-col mark.t-' + t2 + '.i0'); const sc = el && el.closest('.md-scroll'); if (!sc) return; const r = el.getBoundingClientRect(), sr = sc.getBoundingClientRect(); const z = sc.offsetHeight / (sr.height || 1); sc.scrollTo({ top: Math.max(0, sc.scrollTop + (r.top - sr.top) * z - sc.clientHeight * 0.4) }); }, 60); },
      findCls: st.find && term && can ? 'find-on f-' + term + ' fc-' + i : '',
      findTxt: !q ? '' : n ? (i + 1) + ' of ' + n : 'No matches', findNone: !!q && !n, fNext: step(1), fPrev: step(-1),
      openFind: () => this.setState({ find: true, ov: null, view: view === 'read' ? 'live' : view }), findClose: () => this.setState({ find: false, fq: '', fi: 0 }),
    };
  }
  componentWillUnmount() { clearInterval(this._lt); clearTimeout(this._st); }
  _t(k, v) { return () => this.setState({ [k]: v }); }
  _m(k, patch) { return () => this.setState({ [k]: Object.assign({}, this.state[k], patch) }); }
  pickDoc(doc) { return () => this.setState({ doc, ov: null, pv: null, typed: '', added: [], panel: this.state.panel === 'ask' ? null : this.state.panel, listen: false, lplay: false }); }
  flipTask(id) { return () => { const t = Object.assign({}, this.state.tasks); t[id] = !t[id]; this.setState({ tasks: t }); }; }
  insert(kind, text) {
    return (e) => {
      const added = (this.state.added || []).concat([{ kind, text: text || '', id: Date.now() }]);
      this.setState({ added, typed: '', ov: null });
      // New blocks land at the caret's end of the note; scroll there so the tap shows its result.
      const root = e && e.currentTarget && e.currentTarget.closest ? e.currentTarget.closest('.lm') : null;
      setTimeout(() => {
        const all = root ? root.querySelectorAll('.md-add') : []; const el = all[all.length - 1]; const sc = el && el.closest('.md-scroll'); if (!sc) return;
        const r = el.getBoundingClientRect(), sr = sc.getBoundingClientRect(); const z = sc.offsetHeight / (sr.height || 1);
        const top = sc.scrollTop + (r.top - sr.top) * z - sc.clientHeight * 0.35;
        sc.scrollTo({ top: Math.max(0, top), behavior: root.closest('[data-motion=reduced]') ? 'auto' : 'smooth' });
      }, 40);
    };
  }
  onType() { return (e) => this.setState({ typed: e.target.value }); }
  onKey() {
    return (e) => {
      if (e.key !== 'Enter') return;
      const t = (this.state.typed || '').trim();
      if (!t || t[0] === '/') return;
      this.setState({ added: (this.state.added || []).concat([{ kind: t.indexOf('[[') >= 0 ? 'p' : 'p', text: t, id: Date.now() }]), typed: '' });
    };
  }
  linkPick(title) {
    return () => {
      const t = this.state.typed || ''; const i = t.lastIndexOf('[[');
      this.setState({ typed: '', added: (this.state.added || []).concat([{ kind: 'p', text: t.slice(0, i), link: title, id: Date.now() }]) });
    };
  }
  listenToggle() {
    return () => {
      if (this.state.lplay) { clearInterval(this._lt); this.setState({ lplay: false }); return; }
      this.setState({ lplay: true });
      clearInterval(this._lt);
      this._lt = setInterval(() => { const p = (this.state.lpos || 0) + 1; if (p > 100) { clearInterval(this._lt); this.setState({ lplay: false, lpos: 0 }); } else this.setState({ lpos: p }); }, 180);
    };
  }
  sumRun(fmt) {
    return () => {
      clearTimeout(this._st);
      this.setState({ sum: Object.assign({}, this.state.sum, { fmt: fmt || this.state.sum.fmt, phase: 1 }) });
      this._st = setTimeout(() => this.setState({ sum: Object.assign({}, this.state.sum, { phase: 2 }) }), 1400);
    };
  }
  askSend(q) {
    return () => {
      const turns = (this.state.askT || []).concat([q || this.state.askQ || 'What is still blocking chapter 4?']);
      this.setState({ askT: turns, askQ: '', askBusy: true });
      clearTimeout(this._st); this._st = setTimeout(() => this.setState({ askBusy: false }), 1100);
    };
  }

  vals(b) {
    const st = this.state; const D = this.D;
    const docs = ['thesis', 'sour', 'web', 'pdfnote', 'arn', 'locked', 'broken', 'ro'];
    const doc = st.doc; const meta = D.meta[doc];
    const view = st.view;
    const locked = doc === 'locked' && !st.unlocked;
    const typed = st.typed || '';
    const slashQ = typed[0] === '/' ? typed.slice(1).toLowerCase() : null;
    const li = typed.lastIndexOf('[[');
    const linkQ = li >= 0 && typed.indexOf(']]', li) < 0 ? typed.slice(li + 2).toLowerCase() : null;
    const sl = {}; let slAny = false;
    D.slash.forEach(([k, label]) => { sl[k] = slashQ !== null && label.toLowerCase().indexOf(slashQ) >= 0; slAny = slAny || sl[k]; });
    const lk = {}; let lkAny = false;
    D.links.forEach(([k, label]) => { lk[k] = linkQ !== null && label.toLowerCase().indexOf(linkQ) >= 0; lkAny = lkAny || lk[k]; });
    const tk = {}, tkx = {}, tkFlip = {};
    Object.keys(st.tasks).forEach((id) => { tk[id] = st.tasks[id] ? 'done' : ''; tkx[id] = st.tasks[id] ? 'x' : ' '; tkFlip[id] = this.flipTask(id); });
    const wl = {};
    D.wl.forEach(([k, target]) => { wl[k] = target.indexOf('doc:') === 0 ? this.pickDoc(target.slice(4)) : () => this.setState({ pv: target }); });
    const added = (st.added || []).map((a) => Object.assign({}, a, { isP: a.kind === 'p', isTable: a.kind === 'table', isCallout: a.kind === 'callout', isMath: a.kind === 'math', isCode: a.kind === 'code', isInk: a.kind === 'ink', isMm: a.kind === 'mermaid', isCols: a.kind === 'cols', isCols3: a.kind === 'cols3', isEmbed: a.kind === 'embed', isTpl: a.kind === 'tpl', isQuote: a.kind === 'quote', isTask: a.kind === 'task', isH: a.kind === 'h', isDate: a.kind === 'date', isImg: a.kind === 'img', hasLink: !!a.link, link: a.link || '' }));
    const ver = D.versions[st.ver];
    const depth = st.depth;
    const gf = st.gf;
    const nodeOn = (n) => n.d <= depth && (!n.f || gf[n.f]);
    const g = {}; D.graph.forEach((n) => { g[n.id] = nodeOn(n) ? 'opacity:1' : 'opacity:0;pointer-events:none'; });
    const gCount = D.graph.filter(nodeOn).length + 1;
    const panelOn = !!st.panel;
    // Arabic: the side panel opens on the other side, so the note's slot mirrors (the note itself stays in its own direction)
    const colLeftLtr = panelOn ? 96 : 250; const mdW = st.wide ? 760 : 680;
    const colLeft = this.langId() === 'AR' && panelOn ? 1180 - colLeftLtr - mdW : colLeftLtr;
    const lp = st.lpos || 0;
    const sum = st.sum; const cards = st.cards; const tpl = st.tpl; const web = st.web;
    const keepN = Object.keys(cards.keep).filter((k) => cards.keep[k]).length;
    const props = meta.props || [];
    return {
      doc: meta, d: this.flags(docs, doc), dc: this.cls(['thesis', 'sour', 'more'], doc === 'thesis' || doc === 'sour' ? doc : 'more', 'on'),
      v: this.flags(['live', 'source', 'read'], view), vc: this.cls(['live', 'source', 'read'], view),
      showDoc: !locked && doc !== 'broken', locked, isBroken: doc === 'broken', editable: view !== 'read' && !locked && doc !== 'broken',
      canType: view === 'live' && !locked && doc !== 'broken', liveDoc: view === 'live',
      adv: st.mode === 'adv', simple: st.mode === 'simple', modeC: this.cls(['adv', 'simple'], st.mode),
      fmtOn: view !== 'read' && !locked && doc !== 'broken' && !st.listen && !st.find,
      // Find in note: the thesis live view carries <mark> spans for a few words; the class on the column lights them.
      ...this.findVals(view, doc),
      typed, onType: this.onType(), onKey: this.onKey(), sl, slOn: slashQ !== null, slAny: slashQ !== null && slAny, slNone: slashQ !== null && !slAny, lk, linkOn: linkQ !== null, lkAny: linkQ !== null && lkAny, linkQ: linkQ || '',
      newLink: linkQ ? linkQ.replace(/^./, (c) => c.toUpperCase()) : '',
      // Handwriting block background (core inkblock: blank / lined / dotted / grid).
      ib: { blank: (st.inkBg || 'lined') === 'blank' ? 'on' : '', lined: (st.inkBg || 'lined') === 'lined' ? 'on' : '', dotted: st.inkBg === 'dotted' ? 'on' : '', grid: st.inkBg === 'grid' ? 'on' : '' },
      ibSet: { blank: this._t('inkBg', 'blank'), lined: this._t('inkBg', 'lined'), dotted: this._t('inkBg', 'dotted'), grid: this._t('inkBg', 'grid') },
      ibCls: (st.inkBg || 'lined') === 'blank' ? '' : 'paper-' + (st.inkBg || 'lined'),
      ins: { ink: this.insert('ink'), table: this.insert('table'), callout: this.insert('callout'), math: this.insert('math'), code: this.insert('code'), mermaid: this.insert('mermaid'), cols: this.insert('cols'), cols3: this.insert('cols3'), embed: this.insert('embed'), tpl: this.insert('tpl'), quote: this.insert('quote'), task: this.insert('task', 'New task'), h: this.insert('h', 'New section'), date: this.insert('date'), img: this.insert('img'), more: this.on({ ov: 'blocks', typed: '' }) },
      lp: { lab: this.linkPick('Lab meeting 3 Dec'), lec: this.linkPick('Lecture 14 — Thermodynamics'), read: this.linkPick('Reading list'), plan: this.linkPick('Thesis plan'), sour: this.linkPick('Sourdough ratios'), ch3: this.linkPick('Ch. 3 — Kinetic theory.pdf'), make: () => this.linkPick(linkQ ? linkQ.replace(/^./, (c) => c.toUpperCase()) : 'New note')() },
      added, hasAdded: added.length > 0,
      tk, tkx, tkFlip, wl, pv: this.flags(['lab', 'read', 'plan', 'ch3', 'lec'], st.pv), pvOn: !!st.pv, pvClose: this.on({ pv: null }),
      pick: { thesis: this.pickDoc('thesis'), sour: this.pickDoc('sour'), web: this.pickDoc('web'), pdfnote: this.pickDoc('pdfnote'), arn: this.pickDoc('arn'), locked: this.pickDoc('locked'), broken: this.pickDoc('broken'), ro: this.pickDoc('ro') },
      setView: { live: this.on({ view: 'live', ov: null }), source: this.on({ view: 'source', ov: null }), read: this.on({ view: 'read', ov: null }) },
      viewLabel: { live: 'Live', source: 'Source', read: 'Reading' }[view],
      unlock: this.on({ unlocked: true }), lockAgain: this.on({ unlocked: false }),
      saveFail: doc === 'ro' && !st.saved, retry: () => { this.setState({ saved: true }); this.toastShow('Saved'); },
      // overlays
      ov: this.flags(['more', 'view', 'share', 'new', 'history', 'move', 'tpl', 'font', 'cards', 'sum', 'webAdd', 'diff', 'daily', 'chooser', 'rename', 'renameLinks', 'del', 'yaml', 'switch', 'blocks', 'tags', 'newView'], st.ov),
      anyOv: !!st.ov, close: this.on({ ov: null }),
      open: { more: this.on({ ov: 'more' }), view: this.on({ ov: 'view' }), share: this.on({ ov: 'share' }), nw: this.on({ ov: 'new' }), history: this.on({ ov: 'history' }), move: this.on({ ov: 'move' }), tpl: this.on({ ov: 'tpl' }), font: this.on({ ov: 'font' }), cards: this.on({ ov: 'cards' }), sum: () => { this.setState({ ov: 'sum' }); this.sumRun()(); }, webAdd: this.on({ ov: 'webAdd' }), diff: this.on({ ov: 'diff' }), daily: this.on({ ov: 'daily' }), chooser: this.on({ ov: 'chooser' }), rename: this.on({ ov: 'rename', rnName: meta.title }), del: this.on({ ov: 'del' }), yaml: this.on({ ov: 'yaml' }), sw: this.on({ ov: 'switch' }), tags: this.on({ ov: 'tags' }), newView: this.on({ ov: 'newView' }) },
      // panels
      panelOn, pn: this.flags(['info', 'views', 'ask'], st.panel), pnc: this.cls(['info', 'views', 'ask'], st.panel),
      panel: { info: this.on({ panel: st.panel === 'info' ? null : 'info', ov: null }), views: this.on({ panel: 'views', ov: null }), ask: this.on({ panel: 'ask', ov: null }), close: this.on({ panel: null }) },
      colStyle: `left:${colLeft}px`, fbarStyle: panelOn ? 'inset-inline-end:412px' : 'inset-inline-end:0', pt: this.flags(['info', 'graph'], st.ptab), ptc: this.cls(['info', 'graph'], st.ptab), ptab: { info: this.on({ ptab: 'info' }), graph: this.on({ ptab: 'graph' }) },
      props, tags: meta.tags || [], linked: meta.linked || [], unlinked: (meta.unlinked || []).map((u, i) => Object.assign({}, u, { done: !!(st.linkedU || {})[doc + i], notDone: !(st.linkedU || {})[doc + i], link: () => { const o = Object.assign({}, st.linkedU); o[doc + i] = true; this.setState({ linkedU: o }); this.toastShow('Linked. “' + u.title + '” now links here'); } })),
      linkedN: (meta.linked || []).length, unlinkedN: (meta.unlinked || []).length, outline: meta.outline || [], details: meta.details || [],
      g, gCount, depthC: this.cls(['1', '2', '3'], String(depth)), setDepth: { 1: this.on({ depth: 1 }), 2: this.on({ depth: 2 }), 3: this.on({ depth: 3 }) },
      gf, gfFlip: { missing: this._m('gf', { missing: !gf.missing }), daily: this._m('gf', { daily: !gf.daily }), hand: this._m('gf', { hand: !gf.hand }), pdf: this._m('gf', { pdf: !gf.pdf }) },
      // modes
      setMode: { adv: this.on({ mode: 'adv', ov: null }), simple: this.on({ mode: 'simple', ov: null }) }, modeLabel: st.mode === 'adv' ? 'Advanced' : 'Simple',
      fmt: st.fmt || {}, fmtFlip: { b: () => this.setState({ fmt: Object.assign({}, st.fmt, { b: !(st.fmt || {}).b }) }), i: () => this.setState({ fmt: Object.assign({}, st.fmt, { i: !(st.fmt || {}).i }) }), s: () => this.setState({ fmt: Object.assign({}, st.fmt, { s: !(st.fmt || {}).s }) }), hl: () => this.setState({ fmt: Object.assign({}, st.fmt, { hl: !(st.fmt || {}).hl }) }), c: () => this.setState({ fmt: Object.assign({}, st.fmt, { c: !(st.fmt || {}).c }) }) },
      fmtC: { b: (st.fmt || {}).b ? 'on' : '', i: (st.fmt || {}).i ? 'on' : '', s: (st.fmt || {}).s ? 'on' : '', hl: (st.fmt || {}).hl ? 'on' : '', c: (st.fmt || {}).c ? 'on' : '' },
      startLink: () => this.setState({ typed: (this.state.typed || '') + '[[' }), startSlash: () => this.setState({ typed: '/' }),
      // history
      vers: D.versions.map((x, i) => Object.assign({}, x, { cls: i === st.ver ? 'on' : '', pick: this.on({ ver: i }), name: (st.vnames || {})[i] || x.name || '', hasName: !!((st.vnames || {})[i] || x.name) })),
      vsel: this.flags(['0', '1', '2', '3', '4'], String(st.ver)), ver,
      restoreAsk: this.on({ ov: 'restoreQ' }), restoreQ: st.ov === 'restoreQ', restore: () => { this.setState({ ov: null }); this.toastShow('Restored the version from ' + ver.when + '. It syncs as a normal edit'); },
      copyVer: () => { this.setState({ ov: null }); this.toastShow('Copied as “Thesis outline (' + ver.short + ')”'); },
      nameVer: this.on({ ov: 'nameQ', vnameIn: '' }), nameQ: st.ov === 'nameQ', vnameIn: st.vnameIn || '', vnameType: (e) => this.setState({ vnameIn: e.target.value }),
      nameSave: () => { const o = Object.assign({}, st.vnames); o[st.ver] = st.vnameIn || 'Sent to Dr. Okafor'; this.setState({ vnames: o, ov: 'history' }); }, nameCancel: this.on({ ov: 'history' }), histBack: this.on({ ov: 'history' }),
      // move / rename / delete
      moveTo: st.moveTo, mvC: this.cls(['physics', 'thesis', 'journal', 'studio', 'recipes'], st.moveTo), mv: { physics: this.on({ moveTo: 'physics' }), thesis: this.on({ moveTo: 'thesis' }), journal: this.on({ moveTo: 'journal' }), studio: this.on({ moveTo: 'studio' }), recipes: this.on({ moveTo: 'recipes' }) },
      moveDo: () => { this.setState({ ov: null }); this.toastShow('Moved to ' + D.folderNames[st.moveTo] + '. Links still work'); },
      rnName: st.rnName || '', rnType: (e) => this.setState({ rnName: e.target.value }), rnNext: this.on({ ov: 'renameLinks' }),
      rnUpdate: () => { this.setState({ ov: null }); this.toastShow('Renamed. Links in 3 notes updated'); }, rnKeep: () => { this.setState({ ov: null }); this.toastShow('Renamed. Old links now point nowhere'); },
      delDo: () => { this.setState({ ov: null, doc: 'sour' }); this.toastShow('“' + meta.title + '” moved to Trash'); },
      // templates
      tplC: this.cls(['all', 'mine', 'blank'], tpl.tab), tplTab: { all: this._m('tpl', { tab: 'all', pick: null }), mine: this._m('tpl', { tab: 'mine', pick: null }), blank: this._m('tpl', { tab: 'blank', pick: null }) },
      tplAll: tpl.tab === 'all', tplMine: tpl.tab === 'mine', tplBlank: tpl.tab === 'blank',
      tplPicked: !!tpl.pick, tplGrid: !tpl.pick, tplPick: { lec: this._m('tpl', { pick: 'Lecture notes' }), meet: this._m('tpl', { pick: 'Meeting' }), paper: this._m('tpl', { pick: 'Paper summary' }), week: this._m('tpl', { pick: 'Weekly review' }), recipe: this._m('tpl', { pick: 'Recipe' }), daily: this._m('tpl', { pick: 'Daily note' }) },
      tplName: tpl.pick || '', tplBack: this._m('tpl', { pick: null }), tplDef: tpl.def, tplDefFlip: this._m('tpl', { def: !tpl.def }),
      tplCourse: tpl.course, tplCourseC: this.cls(['a', 'b', 'c'], { 'Physics 201': 'a', Thesis: 'b', Journal: 'c' }[tpl.course]), tplSetC: { a: this._m('tpl', { course: 'Physics 201' }), b: this._m('tpl', { course: 'Thesis' }), c: this._m('tpl', { course: 'Journal' }) },
      tplTopic: tpl.topic, tplTopicType: (e) => this.setState({ tpl: Object.assign({}, this.state.tpl, { topic: e.target.value }) }),
      tplUse: () => { this.setState({ ov: null, added: (st.added || []).concat([{ kind: 'tpl', text: (tpl.pick || 'Template') + ' · ' + tpl.course + (tpl.topic ? ' · ' + tpl.topic : ''), id: Date.now() }]) }); this.toastShow('Inserted “' + (tpl.pick || 'Template') + '”' + (tpl.def ? '. Default for ' + meta.folder : '')); },
      // font
      fontC: this.cls(['inter', 'serif', 'mono'], st.font), setFont: { inter: this.on({ font: 'inter' }), serif: this.on({ font: 'serif' }), mono: this.on({ font: 'mono' }) },
      fsize: st.fsize, fsizeStyle: '--v:' + Math.round((st.fsize - 14) / 8 * 100) + '%', fsMinus: this.on({ fsize: Math.max(14, st.fsize - 1) }), fsPlus: this.on({ fsize: Math.min(22, st.fsize + 1) }),
      wideC: this.cls(['n', 'w'], st.wide ? 'w' : 'n'), setWide: { n: this.on({ wide: false }), w: this.on({ wide: true }) },
      rootDoc: `--md-fs:${st.fsize}px;--md-font:${st.font === 'serif' ? "'Source Serif 4',Georgia,serif" : st.font === 'mono' ? "'SF Mono',ui-monospace,Menlo,monospace" : 'Inter,system-ui,sans-serif'};--md-w:${st.wide ? 760 : 680}px`,
      // listen
      listen: !!st.listen, listenOpen: this.on({ listen: true, ov: null }), listenClose: () => { clearInterval(this._lt); this.setState({ listen: false, lplay: false }); },
      lplay: !!st.lplay, lpause: !st.lplay, listenToggle: this.listenToggle(), lprog: '--v:' + lp + '%', ltime: Math.floor(lp * 2.52 / 60) + ':' + String(Math.floor(lp * 2.52) % 60).padStart(2, '0') + ' / 4:12',
      lpCls: st.listen && (st.lplay || lp) ? 'lp-p' + Math.min(3, Math.floor(lp / 26)) : '', lpara: this.flags(['p0', 'p1', 'p2', 'p3'], st.lplay || lp ? 'p' + Math.min(3, Math.floor(lp / 26)) : ''),
      lconv: st.lconv, lconvFlip: this.toggle('lconv'), lspC: this.cls(['a', 'b', 'c'], st.lspeed), lsp: { a: this.on({ lspeed: 'a' }), b: this.on({ lspeed: 'b' }), c: this.on({ lspeed: 'c' }) },
      lvoice: (st.lspeed === 'c' ? '1.5× · ' : st.lspeed === 'b' ? '1.25× · ' : '') + (st.lconv ? 'Ava and Noah (English)' : 'Ava (English)'), lsave: () => this.toastShow('Saved as a recording in Thesis'),
      // cards (AI)
      cardsC: this.cls(['q', 'c', 'b'], cards.kind), cardsKind: { q: this._m('cards', { kind: 'q' }), c: this._m('cards', { kind: 'c' }), b: this._m('cards', { kind: 'b' }) },
      drafts: D.cardDrafts.filter((x) => cards.kind === 'b' || x.k === cards.kind).map((x) => Object.assign({}, x, { on: !!cards.keep[x.id], cls: cards.keep[x.id] ? 'on' : '', flip: () => { const k = Object.assign({}, this.state.cards.keep); k[x.id] = !k[x.id]; this.setState({ cards: Object.assign({}, this.state.cards, { keep: k }) }); } })),
      cardsAdd: () => { this.setState({ ov: null }); this.toastShow('Added ' + keepN + ' cards to Thesis. Review them in Study'); }, cardsBtn: 'Add ' + keepN + (keepN === 1 ? ' card' : ' cards'), lockWarn: doc === 'locked',
      // summary (AI)
      sumC: this.cls(['short', 'key', 'detail', 'act'], sum.fmt), sumSet: { short: this.sumRun('short'), key: this.sumRun('key'), detail: this.sumRun('detail'), act: this.sumRun('act') },
      sumBusy: sum.phase === 1, sumDone: sum.phase === 2, sumStop: () => { clearTimeout(this._st); this.setState({ sum: Object.assign({}, sum, { phase: 2, partial: true }) }); },
      sumF: this.flags(['short', 'key', 'detail', 'act'], sum.fmt), sumPartial: !!sum.partial,
      sumLangC: this.cls(['src', 'en', 'nl', 'ar'], sum.lang), sumLang: { src: this._m('sum', { lang: 'src' }), en: this._m('sum', { lang: 'en' }), nl: this._m('sum', { lang: 'nl' }), ar: this._m('sum', { lang: 'ar' }) },
      sumTop: () => { this.setState({ ov: null, sumIns: true }); this.toastShow('Summary inserted at the top'); }, sumNew: () => { this.setState({ ov: null }); this.toastShow('Saved as “Thesis outline, summary”'); },
      sumIns: !!st.sumIns && doc === 'thesis', sumRemove: this.on({ sumIns: false }),
      // views (AI)
      vw: this.flags(D.viewNames.map((x) => x[0]), st.vsel), vwC: this.cls(D.viewNames.map((x) => x[0]), st.vsel), vwSet: D.viewNames.reduce((o, x) => { o[x[0]] = this.on({ vsel: x[0], vStale: x[0] === 'overview' ? st.vStale : false }); return o; }, {}),
      keepUp: st.keepUp, keepUpFlip: this.toggle('keepUp'), defViews: st.defViews, defViewsFlip: this.toggle('defViews'), vStale: !!st.vStale && st.vsel === 'overview', vFresh: !(st.vStale && st.vsel === 'overview'),
      vUpdate: () => { this.setState({ vStale: false }); this.toastShow('Overview updated'); }, vCopy: () => this.toastShow('Copied to the note as a callout'), vTasks: () => this.toastShow('3 tasks added to todo.txt'),
      vWeb: () => this.toastShow('Web page added as a source'), vName: st.vNameIn || '', vNameType: (e) => this.setState({ vNameIn: e.target.value }), vMake: () => { this.setState({ ov: null }); this.toastShow('View “' + (st.vNameIn || 'Methods only') + '” saved next to the note'); },
      // ask (AI)
      askQ: st.askQ || '', askType: (e) => this.setState({ askQ: e.target.value }), askSend: this.askSend(), askKey: (e) => { if (e.key === 'Enter') this.askSend()(); },
      askT: (st.askT || []).map((q, i) => ({ q, a1: i === 0, a2: i === 1, a3: i > 1, busy: !!st.askBusy && i === (st.askT || []).length - 1, ready: !(st.askBusy && i === (st.askT || []).length - 1) })),
      askEmpty: !(st.askT || []).length, askNew: this.on({ askT: [] }), askSave: () => this.toastShow('Chat saved in “AI chats”'),
      askChip: { a: this.askSend('What is still blocking chapter 4?'), b: this.askSend('Who is the second reader?') },
      passC: this.cls(['4', '8', '16'], String(st.pass)), pass: { a: this.on({ pass: 4 }), b: this.on({ pass: 8 }), c: this.on({ pass: 16 }) },
      // web
      web, webMd: web.md, webMdFlip: this._m('web', { md: !web.md }), webPics: web.pics, webPicsFlip: this._m('web', { pics: !web.pics }), webOff: web.offline, webOffFlip: this._m('web', { offline: !web.offline }),
      webUrl: web.url, webType: (e) => this.setState({ web: Object.assign({}, this.state.web, { url: e.target.value }) }), webQueueN: web.queued, webHasQ: web.queued > 0,
      webSave: () => { if (this.state.web.offline) { this.setState({ ov: null, web: Object.assign({}, this.state.web, { queued: this.state.web.queued + 1 }) }); this.toastShow('Offline. Saved to the queue, it downloads when you are back online'); } else { this.setState({ ov: null, doc: 'web' }); this.toastShow('Saved “Carnot heat engine” as a note'); } },
      webBtn: web.offline ? 'Save later' : 'Save', webChanged: !st.webMerged, webMerged: !!st.webMerged,
      webKeep: () => { this.setState({ ov: null, webMerged: true }); this.toastShow('Kept your version. Checked again on the next refresh'); },
      webUpdate: () => { this.setState({ ov: null, webMerged: true }); this.toastShow('Note updated. Your 2 edits were kept'); },
      webRefresh: this.on({ ov: 'diff' }),
      // daily
      dailyC: this.cls(['today', 'tom', 'yest', 'pick'], st.daily), dailySet: { today: this.on({ daily: 'today' }), tom: this.on({ daily: 'tom' }), yest: this.on({ daily: 'yest' }), pick: this.on({ daily: 'pick' }) },
      dailyPickOn: st.daily === 'pick', dailyLabel: { today: 'Tue 9 December 2026', tom: 'Wed 10 December 2026', yest: 'Mon 8 December 2026', pick: 'Fri 12 December 2026' }[st.daily],
      dailyGo: () => { this.setState({ ov: null }); this.toastShow('Created “2026-12-' + { today: '09', tom: '10', yest: '08', pick: '12' }[st.daily] + '” in Journal'); },
      // misc
      chooserPick: { simple: () => { this.setState({ mode: 'simple', ov: null }); this.toastShow('Simple editor. Change it any time in More'); }, adv: () => { this.setState({ mode: 'adv', ov: null }); this.toastShow('Advanced editor'); } },
      shareDo: { md: () => { this.setState({ ov: null }); this.toastShow('Sent as Thesis outline.md'); }, pdf: () => { this.setState({ ov: null }); this.toastShow('Exported as PDF'); }, html: () => { this.setState({ ov: null }); this.toastShow('Exported as HTML'); }, link: () => { this.setState({ ov: null }); this.toastShow('Copied [[Thesis outline]]'); } },
      undoT: () => this.toastShow('Undone'), redoT: () => this.toastShow('Redone'),
      tagAdd: () => { this.setState({ ov: null }); this.toastShow('Added #chapter4'); }, propAdd: () => this.toastShow('Property “reader” added'), openProps: this.on({ panel: 'info', ptab: 'info' }),
      yamlSave: () => { this.setState({ ov: null }); this.toastShow('Properties saved'); },
      outlineGo: () => this.toastShow('Jumped to the section'),
      newNote: () => { this.setState({ ov: null, doc: 'thesis' }); this.toastShow('New note “Untitled” in Thesis'); },
      wordCount: meta.words,
      ...this.xVals(meta),
    };
  }
}

module.exports = { MdLogic };
