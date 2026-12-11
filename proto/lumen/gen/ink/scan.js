// Scan (iPad + iPhone): camera permission pre-prompt and system prompt, drawn camera with live edge detection,
// capture with flash, multi-page review (crop by dragging corners, rotate, filters, retake, delete, use for all,
// drag to reorder), save sheet (PDF / note / notebook pages, name, folder, recognize text, languages),
// OCR progress and the recognized text, discard alert, camera-off state.
'use strict';
const L = require('./lib');
const { page, S, K, icon, OUT, path, ifv, group, segRow } = L;

// the two invoice pages, flat (as they look after the scan), drawn in HTML so text stays crisp
function invoice(n, w) {
  const k = w / 420; const fs = (x) => (x * k).toFixed(1) + 'px';
  const bar = (wd, mt = 6, c = '#C9CDD5') => `<i style="display:block;height:${fs(5)};width:${wd}%;background:${c};border-radius:2px;margin-top:${fs(mt)}"></i>`;
  if (n === 1) {
    return `<div class="sc-inv no-mirror no-tr" style="padding:${fs(30)} ${fs(30)};font-size:${fs(10)}"><div style="display:flex;justify-content:space-between;align-items:flex-start"><div><div style="font-weight:700;font-size:${fs(17)};letter-spacing:-.02em">Opto Mechanics GmbH</div><div style="color:#666;margin-top:${fs(3)}">Laserweg 12 · 07745 Jena</div></div><div style="width:${fs(34)};height:${fs(34)};border-radius:50%;background:#1C3F94"></div></div>
<div style="margin-top:${fs(26)};font-weight:700;font-size:${fs(14)}">Invoice 2025-118</div><div style="color:#666;margin-top:${fs(2)}">Date 4 Dec 2025 · Customer: Physics Dept., Lab 3</div>
<div style="margin-top:${fs(18)};border-top:1.5px solid #222;padding-top:${fs(6)};display:grid;grid-template-columns:1fr ${fs(40)} ${fs(64)};row-gap:${fs(7)}"><b>Item</b><b>Qty</b><b style="text-align:right">Amount</b>
<span>Kinematic trap mount KM100</span><span>1</span><span class="amt" style="text-align:right">€&nbsp;412.00</span><span>Post holder, 40 mm</span><span>2</span><span class="amt" style="text-align:right">€&nbsp;38.00</span><span>Objective adapter M32</span><span>1</span><span class="amt" style="text-align:right">€&nbsp;64.50</span></div>
<div style="margin-top:${fs(10)};border-top:1px solid #999;padding-top:${fs(6)};display:flex;justify-content:space-between;font-weight:700"><span>Total</span><span class="amt">€&nbsp;514.50</span></div>
<div style="margin-top:${fs(26)}">${bar(80)}${bar(64)}${bar(72)}</div><div style="margin-top:${fs(22)};color:#666">Pay within 30 days to DE12 3456 7890 1234 5678 90</div></div>`;
  }
  return `<div class="sc-inv no-mirror no-tr" style="padding:${fs(30)} ${fs(30)};font-size:${fs(10)}"><div style="font-weight:700;font-size:${fs(14)}">Terms and delivery</div>${bar(92, 14)}${bar(88)}${bar(95)}${bar(70)}${bar(90, 16)}${bar(84)}${bar(60)}
<div style="margin-top:${fs(20)};font-weight:700">Delivered to</div><div style="color:#444;margin-top:${fs(3)}">Physics Dept., Lab 3 · Room 2.114</div>${bar(76, 16)}${bar(82)}${bar(50)}
<div style="margin-top:${fs(40)};display:flex;justify-content:space-between;align-items:flex-end"><div><svg width="${(110 * k).toFixed(0)}" height="${(36 * k).toFixed(0)}" viewBox="0 0 110 36" aria-hidden="true"><path d="M4 26c10-20 16-22 14-6s8-12 14-10-2 16 6 12 10-14 16-10 4 12 10 8 12-8 18-6 8 6 18 2" fill="none" stroke="#1C3F94" stroke-width="2" stroke-linecap="round"/></svg><div style="border-top:1px solid #999;width:${fs(120)};padding-top:${fs(3)};color:#666">Received, signature</div></div><div style="color:#666">Page 2 of 2</div></div></div>`;
}

// the camera scene: a desk with one sheet of paper, plus the detected quad
function scene(W, H, pad) {
  // each sheet: centre, size and angle; the detected quad is computed from the same numbers so it fits exactly
  const P1 = pad ? [510, 420, 400, 552, -2.4] : [201, 420, 280, 386, 2.2];
  const P2 = pad ? [520, 414, 400, 552, 1.7] : [204, 410, 280, 386, -1.6];
  const corners = ([cx, cy, w, h, a]) => { const r = a * Math.PI / 180, c = Math.cos(r), sn = Math.sin(r); return [[-w / 2, -h / 2], [w / 2, -h / 2], [w / 2, h / 2], [-w / 2, h / 2]].map(([x, y]) => [Math.round(cx + x * c - y * sn), Math.round(cy + x * sn + y * c)]); };
  const q1 = corners(P1), q2 = corners(P2);
  const poly = (q) => q.map((p) => p.join(',')).join(' ');
  const paper = ([cx, cy, w, h, a], n) => `<div class="sc-paper" style="left:${cx - w / 2}px;top:${cy - h / 2}px;width:${w}px;height:${h}px;transform:rotate(${a}deg)">${invoice(n, w)}</div>`;
  return { q1, q2, poly,
    html: `<div class="sc-desk" style="position:absolute;inset:0"></div>
${ifv('paper1', `<div class="anim-fade">${paper(P1, 1)}</div>`, true)}${ifv('paper2', `<div class="anim-fade">${paper(P2, 2)}</div>`)}
<div class="sc-vignette" style="position:absolute;inset:0;pointer-events:none"></div>
<svg width="${W}" height="${H}" style="position:absolute;inset:0;pointer-events:none" aria-hidden="true">
${ifv('found', `<g class="anim-fade"><polygon sc-camel-points="{{ quadPts }}" class="sc-quad"/><sc-for list="{{ quadDots }}" as="d" hint-placeholder-count="4"><circle sc-camel-cx="{{ d.x }}" sc-camel-cy="{{ d.y }}" r="7" class="sc-qdot"/></sc-for></g>`)}
${ifv('searching', `<polygon sc-camel-points="{{ quadPts }}" class="sc-quad searching"/>`, true)}
</svg>` };
}

function build(dev) {
  const pad = dev === 'ipad'; const dv = K.DEV[dev]; const W = dv.W, H = dv.H;
  const sc = scene(W, H, pad);
  // flat page preview sizes
  const PW = pad ? 360 : 262, PH = Math.round(PW * 1.38);
  const TW = pad ? 66 : 52, TH = Math.round(TW * 1.38);

  const logic = `
  componentDidMount() { this.boot(); }
  componentWillUnmount() { this.stop(); if (this._t) clearTimeout(this._t); if (this._toastT) clearTimeout(this._toastT); if (this._ocr) clearInterval(this._ocr); }
  boot() { const s = this.screen(); if (s === 'Camera') this.play([[900, { found: true }]]); }
  screen() { return this.props.screen || 'Camera'; }
  say(msg) { if (this._toastT) clearTimeout(this._toastT); this.setState({ toast: msg }); this._toastT = setTimeout(() => this.setState({ toast: null }), 2600); }
  step() { const st = this.state; if (st.step) return st.step; const s = this.screen(); return s === 'Permission' ? 'pre' : s === 'Camera off' ? 'denied' : s === 'Review' ? 'review' : s === 'Saving' ? 'done' : 'camera'; }
  pages() { const st = this.state; if (st.pages) return st.pages; const s = this.screen(); return s === 'Review' || s === 'Saving' ? [this.newPage(1, 1), this.newPage(2, 2)] : []; }
  newPage(id, kind) { return { id, kind, rot: 0, filter: 'orig', quad: [[0.03, 0.02], [0.97, 0.03], [0.98, 0.98], [0.02, 0.97]] }; }
  capture() {
    const st = this.state; const ps = this.pages(); if (!st.found) { this.say('Hold steady: looking for the page edges'); return; }
    const n = (st.pid || ps.length) + 1; const kind = ps.length % 2 + 1;
    const next = st.retake ? ps.map((p) => p.id === st.retake ? this.newPage(p.id, p.kind) : p) : ps.concat([this.newPage(n, kind)]);
    this.setState({ flash: true, pages: next, pid: n, found: false, paper: st.retake ? st.paper : (st.paper || 1) % 2 + 1, shot: (st.shot || 0) + 1 });
    if (st.retake) { this._t = setTimeout(() => this.setState({ flash: false, retake: null, step: 'review', cur: st.retake }), 450); return; }
    this._t = setTimeout(() => { this.setState({ flash: false }); this._t = setTimeout(() => this.setState({ found: true }), 900); }, 420);
  }
  cur() { const st = this.state; const ps = this.pages(); return ps.find((p) => p.id === st.cur) || ps[0]; }
  setPage(patch) { const c = this.cur(); if (!c) return; this.setState({ pages: this.pages().map((p) => p.id === c.id ? Object.assign({}, p, patch) : p) }); }
  hDown(e, i) { e.stopPropagation(); try { e.currentTarget.setPointerCapture(e.pointerId); } catch (er) {} this._h = i; }
  hMove(e, i) {
    if (this._h !== i) return; const box = e.currentTarget.closest('.sc-crop'); const r = box.getBoundingClientRect();
    const x = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)), y = Math.max(0, Math.min(1, (e.clientY - r.top) / r.height));
    const c = this.cur(); const q = c.quad.map((p, j) => j === i ? [Math.round(x * 1000) / 1000, Math.round(y * 1000) / 1000] : p); this.setPage({ quad: q });
  }
  hUp() { this._h = null; }
  tDown(e, id) { try { e.currentTarget.setPointerCapture(e.pointerId); } catch (er) {} this._td = { id, sx: e.clientX, moved: false }; }
  tMove(e, id) {
    const d = this._td; if (!d || d.id !== id) return; const r = e.currentTarget.getBoundingClientRect(); const step = r.width + 10;
    const dx = e.clientX - d.sx; if (Math.abs(dx) < step * 0.6) return; d.moved = true; d.sx = e.clientX;
    const ps = this.pages().slice(); const i = ps.findIndex((p) => p.id === id); const j = Math.max(0, Math.min(ps.length - 1, i + (dx > 0 ? 1 : -1))); if (i === j) return;
    const [m] = ps.splice(i, 1); ps.splice(j, 0, m); this.setState({ pages: ps, cur: id });
  }
  tUp(e, id) { const d = this._td; this._td = null; if (d && !d.moved) this.setState({ cur: id }); }
  save() {
    const st = this.state; this.setState({ sheet: null, step: 'done', ocrN: 0 });
    if (st.ocr === false) { this.setState({ ocrN: this.pages().length }); return; }
    if (this._ocr) clearInterval(this._ocr);
    this._ocr = setInterval(() => { const n = (this.state.ocrN || 0) + 1; this.setState({ ocrN: n }); if (n >= this.pages().length) { clearInterval(this._ocr); this._ocr = null; } }, 1100);
  }
  vals() {
    const st = this.state; const step = this.step(); const ps = this.pages(); const c = this.cur(); const pad = ${pad};
    const paper = st.paper || 1; const q = paper === 1 ? ${JSON.stringify(sc.q1)} : ${JSON.stringify(sc.q2)};
    const fil = (f) => f === 'grey' ? 'sc-grey' : f === 'bw' ? 'sc-bw' : '';
    const total = ps.length; const idx = c ? ps.indexOf(c) : 0;
    const quadD = c ? 'M0 0H${PW}V${PH}H0Z M' + c.quad.map((p) => (p[0] * ${PW}).toFixed(1) + ' ' + (p[1] * ${PH}).toFixed(1)).join('L') + 'Z' : '';
    const ocrN = Math.min(st.ocrN || 0, total); const ocrDone = ocrN >= total;
    const fmt = st.fmt || 'pdf';
    return {
      noop: () => {}, sbColor: step === 'camera' && !st.left ? '#fff' : 'var(--label)', pre: step === 'pre', sysAsk: step === 'sys', denied: step === 'denied', camera: step === 'camera', review: step === 'review', done: step === 'done',
      toSys: this.on({ step: 'sys' }), allow: () => { this.setState({ step: 'camera', found: false }); this.play([[900, { found: true }]]); }, deny: this.on({ step: 'denied' }),
      paper1: paper === 1, paper2: paper === 2, found: !!st.found, searching: !st.found, quadPts: q.map((p) => p.join(',')).join(' '), quadDots: q.map((p) => ({ x: p[0], y: p[1] })),
      status: st.flash ? this._tf('Saved page {0}', total) : st.found ? (st.retake ? this._tf('Retake page {0}', ps.findIndex((p) => p.id === st.retake) + 1) : 'Page found · tap to capture') : 'Looking for the page edges',
      statusCls: st.found ? 'ok' : '', flash: !!st.flash, capture: () => this.capture(),
      count: total, hasPages: total > 0, noPages: !total, saveLabel: this._tf('Save {0}', total), countLabel: total === 1 ? this._tf('1 page') : this._tf('{0} pages', total),
      lastKind1: total && ps[total - 1].kind === 1, lastKind2: total && ps[total - 1].kind === 2, shotKey: st.shot || 0,
      flashMode: st.flashMode || 'auto', flashLabel: ({ auto: 'Auto', on: 'On', off: 'Off' })[st.flashMode || 'auto'], cycleFlash: () => this.setState({ flashMode: ({ auto: 'on', on: 'off', off: 'auto' })[st.flashMode || 'auto'] }),
      autoOn: !!st.auto, autoLabel: st.auto ? 'Auto capture' : 'Manual', flipAuto: () => { this.setState({ auto: !st.auto }); this.say(st.auto ? 'Manual: tap the shutter' : 'Auto capture: holds still, then takes the page'); if (!st.auto && st.found) this._t = setTimeout(() => this.state.auto && this.capture(), 1400); },
      autoRing: !!st.auto && !!st.found && !st.flash,
      toReview: () => total ? this.setState({ step: 'review', cur: ps[total - 1].id }) : this.say('Capture a page first'),
      cancel: () => total ? this.setState({ alert: 'discard' }) : this.setState({ left: true }), left: !!st.left, closeAlert: this.on({ alert: null }), alertDiscard: st.alert === 'discard',
      discard: () => this.setState({ alert: null, pages: [], step: 'camera', left: true }), backHome: this.on({ left: false, step: 'camera' }),
      // review
      pageLabel: this._tf('Page {0} of {1}', idx + 1, total), curKind1: !!c && c.kind === 1, curKind2: !!c && c.kind === 2,
      pageStyle: c ? 'transform:rotate(' + c.rot + 'deg)' + (Math.abs(c.rot) % 180 === 90 ? ' scale(' + (${PW} / ${PH}).toFixed(3) + ')' : '') : '', pageCls: c ? fil(c.filter) : '', quadD, handles: c ? c.quad.map((p, i) => ({ style: 'left:' + (p[0] * 100) + '%;top:' + (p[1] * 100) + '%', down: (e) => this.hDown(e, i), move: (e) => this.hMove(e, i), up: () => this.hUp() })) : [],
      cropOn: st.tool !== 'none', rotL: () => this.setPage({ rot: (c.rot - 90) % 360 }), rotR: () => this.setPage({ rot: (c.rot + 90) % 360 }),
      fOrig: () => this.setPage({ filter: 'orig' }), fGrey: () => this.setPage({ filter: 'grey' }), fBw: () => this.setPage({ filter: 'bw' }),
      fOrigOn: c && c.filter === 'orig' ? 'on' : '', fGreyOn: c && c.filter === 'grey' ? 'on' : '', fBwOn: c && c.filter === 'bw' ? 'on' : '',
      useAll: () => { this.setState({ pages: ps.map((p) => Object.assign({}, p, { filter: c.filter, rot: c.rot })) }); this.say(this._tf('Applied to all {0} pages', total)); },
      resetCrop: () => this.setPage({ quad: [[0, 0], [1, 0], [1, 1], [0, 1]] }), autoCrop: () => this.setPage({ quad: [[0.03, 0.02], [0.97, 0.03], [0.98, 0.98], [0.02, 0.97]] }),
      retake: () => { this.setState({ step: 'camera', retake: c.id, found: false, paper: c.kind }); this.play([[800, { found: true }]]); },
      delPage: () => { const rest = ps.filter((p) => p.id !== c.id); this.setState({ pages: rest, cur: rest.length ? rest[Math.max(0, idx - 1)].id : null, step: rest.length ? 'review' : 'camera', found: !rest.length ? false : st.found }); this.say('Page deleted'); if (!rest.length) this.play([[800, { found: true }]]); },
      addMore: () => { this.setState({ step: 'camera', found: false }); this.play([[800, { found: true }]]); },
      thumbs: ps.map((p, i) => ({ n: i + 1, k1: p.kind === 1, k2: p.kind === 2, cls: c && p.id === c.id ? 'on' : '', fcls: fil(p.filter), rstyle: 'transform:rotate(' + p.rot + 'deg)' + (Math.abs(p.rot) % 180 === 90 ? ' scale(.72)' : ''), down: (e) => this.tDown(e, p.id), move: (e) => this.tMove(e, p.id), up: (e) => this.tUp(e, p.id), label: 'Page ' + (i + 1) })),
      prevPage: () => idx > 0 && this.setState({ cur: ps[idx - 1].id }), nextPage: () => idx < total - 1 && this.setState({ cur: ps[idx + 1].id }),
      prevCls: idx > 0 ? '' : 'is-disabled', nextCls: idx < total - 1 ? '' : 'is-disabled',
      // save sheet
      toSave: this.on({ sheet: 'save' }), closeSheet: this.on({ sheet: null }), shSave: st.sheet === 'save', shLang: st.sheet === 'lang', toLang: this.on({ sheet: 'lang' }), backSave: this.on({ sheet: 'save' }),
      fmtPdf: fmt === 'pdf' ? 'on' : '', fmtNote: fmt === 'note' ? 'on' : '', fmtPages: fmt === 'pages' ? 'on' : '', setPdf: this.on({ fmt: 'pdf' }), setNote: this.on({ fmt: 'note' }), setPages: this.on({ fmt: 'pages' }),
      fmtHint: fmt === 'pdf' ? 'One PDF with a text layer, in the folder you choose.' : fmt === 'note' ? 'A Markdown note with the pages as pictures and their text below.' : 'Adds the pages to the end of a notebook, as paper you can write on.',
      name: st.name ?? 'Trap mount invoice', onName: (e) => this.setState({ name: e.target.value }), folder: st.folder || 'Thesis', folderNb: fmt === 'pages', notFolderNb: fmt !== 'pages',
      openFolders: this.on({ menu: st.menu === 'folder' ? null : 'folder' }), menuFolder: st.menu === 'folder', closeMenu: this.on({ menu: null }),
      fThesis: this.on({ folder: 'Thesis', menu: null }), fPhysics: this.on({ folder: 'Physics 201', menu: null }), fInbox: this.on({ folder: 'Inbox', menu: null }), fReceipts: this.on({ folder: 'Receipts', menu: null }),
      fThesisOn: (st.folder || 'Thesis') === 'Thesis', fPhysicsOn: st.folder === 'Physics 201', fInboxOn: st.folder === 'Inbox', fReceiptsOn: st.folder === 'Receipts',
      ocr: st.ocr !== false, flipOcr: () => this.setState({ ocr: st.ocr === false }), langs: (st.langs || ['English', 'German']).join(', '),
      lgEn: (st.langs || ['English', 'German']).includes('English'), lgDe: (st.langs || ['English', 'German']).includes('German'), lgNl: (st.langs || ['English', 'German']).includes('Dutch'), lgFr: (st.langs || ['English', 'German']).includes('French'),
      ...Object.fromEntries([['English', 'En'], ['German', 'De'], ['Dutch', 'Nl'], ['French', 'Fr']].map(([l, k]) => ['flipLg' + k, () => { const cur = st.langs || ['English', 'German']; this.setState({ langs: cur.includes(l) ? cur.filter((x) => x !== l) : cur.concat([l]) }); }])),
      save: () => this.save(),
      // done
      ocrN, ocrDone, ocrBusy: !ocrDone, ocrLabel: this._tf('Recognizing text: {0} of {1} pages', Math.min(ocrN + 1, total), total), ocrBar: 'width:' + Math.round((ocrN + 0.35) / Math.max(1, total) * 100) + '%',
      savedLine: (fmt === 'pdf' ? 'PDF · ' : fmt === 'note' ? 'Note · ' : 'Notebook pages · ') + total + (total === 1 ? ' page' : ' pages') + ' · ' + (fmt === 'pages' ? 'Lecture 14' : st.folder || 'Thesis'),
      savedName: (st.name ?? 'Trap mount invoice') || 'Scan 9 Dec', copyText: () => this.say('Copied the recognized text'), noOcr: st.ocr === false,
      scanAgain: () => { this.setState({ step: 'camera', pages: [], found: false, ocrN: 0 }); this.play([[900, { found: true }]]); },
      toast: st.toast, toastOn: !!st.toast,
    };
  }`;

  const sheet = (o) => S.sheet(Object.assign({ device: dev, detent: 'large', onDismiss: 'closeSheet' }, o));

  // ---------- permission pre-prompt / system / denied ----------
  const camArt = `<svg width="120" height="120" viewBox="0 0 120 120" aria-hidden="true"><rect x="14" y="30" width="92" height="66" rx="16" fill="var(--tint-soft)"/><rect x="44" y="20" width="32" height="16" rx="6" fill="var(--tint-soft)"/><circle cx="60" cy="63" r="21" fill="none" stroke="var(--tint)" stroke-width="5"/><circle cx="60" cy="63" r="8" fill="var(--tint)"/><path d="M30 104h60" stroke="var(--label4)" stroke-width="3" stroke-linecap="round"/><rect x="74" y="74" width="32" height="40" rx="3" fill="#fff" stroke="var(--label3)" stroke-width="2" transform="rotate(-8 90 94)"/></svg>`;
  const pre = ifv('pre', `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2);display:flex;align-items:center;justify-content:center;z-index:60"><div style="width:${pad ? 420 : 340}px;text-align:center">${camArt}
<div class="t-title2" style="font-weight:700;margin-top:18px">Scan pages with the camera</div><div class="sec t-callout" style="margin-top:8px;line-height:1.45">Inkstead uses the camera only while you scan. Pages stay on this device until you save them.</div>
<button class="btn btn-filled btn-l btn-wide" style="margin-top:24px" onClick="{{ toSys }}">Continue</button><a class="btn btn-plain btn-wide" style="margin-top:6px" href="${S.href(dev, 'Library')}">Not now</a></div></div>`);
  const sys = ifv('sysAsk', `<div style="position:absolute;inset:0;background:var(--bg2);z-index:60"></div>${S.alert({ title: '“Inkstead” would like to access the camera', message: 'To scan paper pages into notes and PDFs.', actions: [{ label: 'Don’t Allow', onClick: 'deny' }, { label: 'Allow', kind: 'bold', onClick: 'allow' }] })}`);
  const denied = ifv('denied', `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2);display:flex;align-items:center;justify-content:center;z-index:60">${S.emptyState({ art: camArt, title: 'Camera access is off', body: 'Turn on Camera for Inkstead in Settings to scan pages. You can still import photos of pages.', actions: [{ label: 'Open Settings', kind: 'filled', onClick: 'allow' }, { label: 'Import photos instead', onClick: 'addMore' }, { label: 'Back to library', href: S.href(dev, 'Library') }] })}</div>`);

  // ---------- camera ----------
  const thumbStack = `<button class="sc-stack" onClick="{{ toReview }}" aria-label="Review {{ countLabel }}">${ifv('hasPages', `<span class="sc-th anim-pop" sc-key="{{ shotKey }}">${ifv('lastKind1', `<span class="sc-mini">${invoice(1, 56)}</span>`)}${ifv('lastKind2', `<span class="sc-mini">${invoice(2, 56)}</span>`)}</span><span class="sc-badge num">{{ count }}</span>`)}</button>`;
  // iPhone bar: three columns keep the shutter in the middle whatever the Save label's length (count, language).
  const shutter = `<button class="sc-shutter" onClick="{{ capture }}" aria-label="Capture page"><i></i>${ifv('autoRing', `<svg width="84" height="84" viewBox="0 0 84 84" class="sc-ring" aria-hidden="true"><circle cx="42" cy="42" r="39"/></svg>`)}</button>`;
  const camTop = `<div style="position:absolute;left:0;right:0;top:${pad ? 36 : 54}px;display:flex;align-items:center;gap:10px;padding:0 ${pad ? 24 : 14}px;z-index:5">
<button class="sc-pill" onClick="{{ cancel }}">Cancel</button><span style="flex:1"></span>
<button class="sc-pill" onClick="{{ cycleFlash }}" aria-label="Flash: {{ flashLabel }}">${icon('bolt', 16)}{{ flashLabel }}</button><button class="sc-pill {{ autoOn }}" onClick="{{ flipAuto }}">{{ autoLabel }}</button></div>
<div style="position:absolute;left:50%;transform:translateX(-50%);top:${pad ? 92 : 108}px;z-index:5"><span class="sc-status {{ statusCls }}">{{ status }}</span></div>`;
  const camBottom = pad
    ? `<div style="position:absolute;right:0;top:0;bottom:0;width:150px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:40px;background:rgba(0,0,0,.45);z-index:5">${thumbStack}${shutter}<button class="sc-pill" onClick="{{ toReview }}">{{ saveLabel }}</button></div>`
    : `<div style="position:absolute;left:0;right:0;bottom:0;height:170px;display:grid;grid-template-columns:1fr auto 1fr;align-items:center;justify-items:start;padding:0 28px 30px;background:rgba(0,0,0,.5);z-index:5">${thumbStack}${shutter}<button class="sc-pill" onClick="{{ toReview }}" style="min-width:76px;justify-self:end">{{ saveLabel }}</button></div>`;
  const camera = ifv('camera', `<div style="position:absolute;inset:0;background:#000;overflow:hidden" class="sc-cam">${sc.html}${camTop}${camBottom}${ifv('flash', '<div class="ink-flash" style="position:absolute;inset:0;z-index:8"></div>')}</div>`, true);

  // ---------- review ----------
  const cropBox = `<div class="sc-crop" style="position:relative;width:${PW}px;height:${PH}px">
<div class="sc-page {{ pageCls }}" style="position:absolute;inset:0;{{ pageStyle }}">${ifv('curKind1', invoice(1, PW))}${ifv('curKind2', invoice(2, PW))}</div>
<svg width="${PW}" height="${PH}" style="position:absolute;inset:0;overflow:visible;pointer-events:none" aria-hidden="true"><path sc-camel-d="{{ quadD }}" fill="rgba(10,14,30,.45)" fill-rule="evenodd"/></svg>
<sc-for list="{{ handles }}" as="h" hint-placeholder-count="4"><span class="sc-h" style="{{ h.style }}" onPointerDown="{{ h.down }}" onPointerMove="{{ h.move }}" onPointerUp="{{ h.up }}" onPointerCancel="{{ h.up }}" role="slider" aria-label="Crop corner"><i></i></span></sc-for></div>`;
  const strip = `<div class="sc-strip" role="list" aria-label="Pages, drag to reorder"><sc-for list="{{ thumbs }}" as="t" hint-placeholder-count="2"><button class="sc-thumb {{ t.cls }}" onPointerDown="{{ t.down }}" onPointerMove="{{ t.move }}" onPointerUp="{{ t.up }}" aria-label="{{ t.label }}"><span class="pg {{ t.fcls }}" style="width:${TW}px;height:${TH}px;{{ t.rstyle }}">${ifv('t.k1', invoice(1, TW))}${ifv('t.k2', invoice(2, TW))}</span><span class="num">{{ t.n }}</span></button></sc-for>
<button class="sc-thumb" onClick="{{ addMore }}" aria-label="Scan more pages"><span class="pg add" style="width:${TW}px;height:${TH}px">${icon('plus', 24, { sw: 2 })}</span><span>Add</span></button></div>`;
  const tools = `<div class="glass sc-tools" role="toolbar" aria-label="Page tools">
<button class="gbtn" onClick="{{ rotL }}" aria-label="Rotate left">${icon('restore', 20)}</button><button class="gbtn" onClick="{{ rotR }}" aria-label="Rotate right">${icon('redo', 20)}</button>
<button class="gbtn" onClick="{{ autoCrop }}" aria-label="Crop to the detected edges">${icon('fitContent', 20)}</button><button class="gbtn" onClick="{{ resetCrop }}" aria-label="No crop">${icon('fullscreen', 20)}</button><span class="gsep"></span>
${S.segmented([{ label: 'Original', onClick: 'fOrig', on: 'fOrigOn' }, { label: pad ? 'Greyscale' : 'Grey', onClick: 'fGrey', on: 'fGreyOn' }, { label: pad ? 'Black and white' : 'B&W', onClick: 'fBw', on: 'fBwOn' }], { small: true, style: `width:${pad ? 330 : 200}px` })}
${pad ? `<span class="gsep"></span><button class="btn btn-plain btn-s" onClick="{{ useAll }}">Use for all pages</button>` : ''}</div>
<div style="display:flex;justify-content:center;gap:10px;margin-top:12px">${pad ? '' : '<button class="btn btn-gray btn-s" onClick="{{ useAll }}">Use for all</button>'}<button class="btn btn-gray btn-s" onClick="{{ retake }}">${icon('camera', 16)}Retake</button><button class="btn btn-gray btn-s" onClick="{{ delPage }}" style="color:var(--danger)">${icon('trash', 16)}Delete</button></div>`;
  const review = ifv('review', `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2);z-index:10">
<div style="position:absolute;left:0;right:0;top:${pad ? 28 : 56}px;display:flex;align-items:center;padding:0 ${pad ? 24 : 12}px;z-index:3">
<button class="btn btn-plain" onClick="{{ addMore }}">${icon('back', 18, { sw: 2 })}Camera</button><span style="flex:1;text-align:center"><span style="font:600 16px Inter;display:block">Review scan</span><span class="sec num" style="font:500 12.5px Inter">{{ pageLabel }} · drag corners to crop</span></span><button class="btn btn-filled btn-s" onClick="{{ toSave }}">{{ saveLabel }}</button></div>
<div style="position:absolute;left:0;right:0;top:${pad ? 92 : 118}px;display:flex;justify-content:center;align-items:center;gap:${pad ? 40 : 8}px">${pad ? `<button class="glass gbtn {{ prevCls }}" onClick="{{ prevPage }}" aria-label="Previous page" style="width:52px;height:52px">${icon('chevLeft', 22)}</button>` : ''}${cropBox}${pad ? `<button class="glass gbtn {{ nextCls }}" onClick="{{ nextPage }}" aria-label="Next page" style="width:52px;height:52px">${icon('chevRight', 22)}</button>` : ''}</div>
<div style="position:absolute;left:0;right:0;top:${pad ? 92 + PH + 18 : 118 + PH + 14}px;display:flex;flex-direction:column;align-items:center">${tools}</div>
<div style="position:absolute;left:0;right:0;bottom:${pad ? 14 : 30}px;display:flex;justify-content:center">${strip}</div></div>`);

  // ---------- save sheet ----------
  const saveBody = `<div style="display:flex;gap:8px;padding:4px 4px 0">${[['PDF', 'fmtPdf', 'setPdf', 'pdf'], ['Note', 'fmtNote', 'setNote', 'note'], ['Notebook pages', 'fmtPages', 'setPages', 'notebook']].map(([l, on, h, ic]) => `<button class="ink-aid sc-fmt {{ ${on} }}" onClick="{{ ${h} }}" style="flex:1;height:72px">${icon(ic, 22)}<span>${l}</span></button>`).join('')}</div>
<div class="sec" style="font:500 12.5px Inter;margin:8px 6px 0">{{ fmtHint }}</div>
${group('', [`<div class="row"><span class="row-title" style="width:90px">Name</span><input class="input" style="flex:1;height:40px" value="{{ name }}" onInput="{{ onName }}" aria-label="Name"></div>`,
    ifv('notFolderNb', `<button class="row" onClick="{{ openFolders }}"><span class="row-main"><span class="row-title" style="display:block">Folder</span></span><span class="row-value">{{ folder }}</span><span class="row-chev">${icon('chevUpDown', 16)}</span></button>`, true),
    ifv('folderNb', `<div class="row"><span class="row-main"><span class="row-title" style="display:block">Notebook</span></span><span class="row-value">Lecture 14 · after page 12</span></div>`)])}
${group('Text', [`<label class="row" for="sc-ocr"><span class="row-main"><span class="row-title" style="display:block">Recognize text</span><span class="row-sub">Makes the scan searchable. Runs on this device.</span></span><input id="sc-ocr" type="checkbox" class="switch" checked="{{ ocr }}" onChange="{{ flipOcr }}"></label>`, `<button class="row" onClick="{{ toLang }}"><span class="row-main"><span class="row-title" style="display:block">Recognition languages</span></span><span class="row-value">{{ langs }}</span><span class="row-chev">${icon('chevRight', 16, { sw: 2.2 })}</span></button>`])}
<button class="btn btn-filled btn-wide" style="margin-top:18px" onClick="{{ save }}">Save {{ countLabel }}</button>
${ifv('menuFolder', `<div style="position:absolute;inset:0;z-index:5" onClick="{{ closeMenu }}"></div>${S.menu({ style: 'right:20px;top:250px;z-index:6;width:240px', items: [{ label: 'Thesis', icon: 'folder', onClick: 'fThesis', check: 'fThesisOn' }, { label: 'Physics 201', icon: 'folder', onClick: 'fPhysics', check: 'fPhysicsOn' }, { label: 'Receipts', icon: 'folder', onClick: 'fReceipts', check: 'fReceiptsOn' }, { label: 'Inbox', icon: 'inbox', onClick: 'fInbox', check: 'fInboxOn' }] })}`)}`;
  const langBody = group('', [['English', 'En'], ['German', 'De'], ['Dutch', 'Nl'], ['French', 'Fr']].map(([l, k]) => `<label class="row" for="lg-${k}"><span class="row-main"><span class="row-title" style="display:block">${l}</span></span><input id="lg-${k}" type="checkbox" class="switch" checked="{{ lg${k} }}" onChange="{{ flipLg${k} }}"></label>`), 'More languages read better but take longer. Handwriting uses the same languages.');
  const sheets = ifv('shSave', sheet({ title: 'Save scan', leading: { label: 'Cancel', onClick: 'closeSheet' }, width: 540, height: pad ? 620 : undefined, body: saveBody }))
    + ifv('shLang', sheet({ title: 'Recognition languages', leading: { label: 'Back', onClick: 'backSave' }, width: 480, detent: 'medium', body: langBody }));

  // ---------- done: OCR progress and the text ----------
  const ocrText = `<div class="sc-ocr"><b>Opto Mechanics GmbH</b><br>Laserweg 12 · 07745 Jena<br><br><b>Invoice 2025-118</b><br>Date 4 Dec 2025 · Customer: Physics Dept., Lab 3<br><br>Kinematic trap mount KM100 · 1 · € 412.00<br>Post holder, 40 mm · 2 · € 38.00<br>Objective adapter M32 · 1 · € 64.50<br><b>Total € 514.50</b><br><br>Pay within 30 days to DE12 3456 7890 1234 5678 90</div>`;
  const done = ifv('done', `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2);z-index:10;display:flex;${pad ? 'align-items:center;justify-content:center;gap:40px' : 'flex-direction:column;align-items:center;padding-top:110px;gap:18px'}">
<div style="position:relative;width:${pad ? 300 : 180}px;height:${pad ? 414 : 248}px"><div class="sc-page" style="position:absolute;inset:0;transform:rotate(-3deg) translate(-10px,6px);opacity:.6">${invoice(2, pad ? 300 : 180)}</div><div class="sc-page" style="position:absolute;inset:0">${invoice(1, pad ? 300 : 180)}${ifv('ocrBusy', '<div class="ink-scanline"></div>', true)}</div></div>
<div style="width:${pad ? 420 : 360}px">${ifv('ocrBusy', `<div style="font:700 ${pad ? 24 : 20}px Inter;letter-spacing:-.3px">Saving and reading the text</div><div class="sec num" style="font:500 14px Inter;margin-top:6px">{{ ocrLabel }}</div><div class="sc-prog"><b style="{{ ocrBar }}"></b></div><div class="sec" style="font:500 12.5px Inter;margin-top:10px">You can leave. Recognition goes on in the background.</div>`, true)}
${ifv('ocrDone', `<div class="anim-rise"><div style="display:flex;align-items:center;gap:8px">${icon('checkCircle', 22, { color: 'var(--success)' })}<span style="font:700 ${pad ? 24 : 20}px Inter;letter-spacing:-.3px">Saved “{{ savedName }}”</span></div><div class="sec" style="font:500 14px Inter;margin-top:4px">{{ savedLine }}</div>
${ifv('noOcr', '<div class="sec" style="font:500 13px Inter;margin-top:14px">Text recognition is off for this scan. Turn it on later from the file’s menu.</div>')}${ifv('ocr', `<div class="list-head" style="padding:16px 4px 6px;font:600 13px Inter;color:var(--label2)">Recognized text</div>${ocrText}`)}
<div style="display:flex;gap:8px;margin-top:16px;flex-wrap:wrap"><a class="btn btn-filled btn-s" href="${S.href(dev, 'Library')}">Show in library</a><button class="btn btn-gray btn-s" onClick="{{ copyText }}">${icon('copy', 15)}Copy text</button><button class="btn btn-gray btn-s" onClick="{{ scanAgain }}">${icon('scan', 15)}Scan more</button></div></div>`)}</div></div>`);

  const left = ifv('left', `<div class="anim-fade" style="position:absolute;inset:0;background:var(--bg2);display:flex;align-items:center;justify-content:center;z-index:70">${S.emptyState({ art: S.emptyArt('scan', 100), title: 'Scan closed', body: 'Nothing was saved.', actions: [{ label: 'Back to library', kind: 'filled', href: S.href(dev, 'Library') }, { label: 'Scan again', onClick: 'backHome' }] })}</div>`);
  const alerts = ifv('alertDiscard', S.alert({ title: 'Discard {{ countLabel }}?', message: 'They are not saved anywhere yet.', actions: [{ label: 'Keep scanning', onClick: 'closeAlert' }, { label: 'Discard', kind: 'danger', onClick: 'discard' }] }));
  const toast = ifv('toastOn', S.toast({ text: '{{ toast }}', bottom: pad ? 200 : 190 }));

  const body = `${camera}${review}${done}${pre}${sys}${denied}
${S.statusBar(dev, { color: '{{ sbColor }}' })}
${sheets}${alerts}${left}${toast}
${pad ? '' : S.homeIndicator()}`;

  const css = L.INK_CSS + `
.sc-cam{color:#fff}
.sc-desk{background:radial-gradient(120% 90% at 40% 35%,#6B5442 0%,#4A382B 55%,#2A1F18 100%)}
.sc-desk::after{content:"";position:absolute;inset:0;background:repeating-linear-gradient(97deg,rgba(255,255,255,.03) 0 3px,transparent 3px 11px)}
.sc-vignette{background:radial-gradient(90% 80% at 50% 45%,transparent 55%,rgba(0,0,0,.55))}
.sc-paper{position:absolute;transform-origin:50% 50%;background:#FBFAF6;box-shadow:0 18px 40px -10px rgba(0,0,0,.6),0 2px 4px rgba(0,0,0,.3);overflow:hidden;filter:brightness(.93) contrast(.95)}
.sc-inv{font-family:Inter,sans-serif;color:#1d1d1f;line-height:1.3;height:100%}
.sc-quad{fill:rgba(31,94,255,.14);stroke:#4F86FF;stroke-width:3;stroke-linejoin:round}
.sc-quad.searching{fill:none;stroke:rgba(255,255,255,.7);stroke-dasharray:10 10;animation:sc-march 900ms linear infinite}
.sc-qdot{fill:#fff;stroke:#4F86FF;stroke-width:3}
@keyframes sc-march{to{stroke-dashoffset:-40}}
.sc-pill{height:40px;padding:0 16px;border-radius:20px;background:rgba(40,40,44,.72);backdrop-filter:blur(12px);color:#fff;font:600 14px Inter;display:inline-flex;align-items:center;gap:6px}
.sc-pill.true{background:#FFD60A;color:#1d1d1f}
.sc-status{display:inline-block;padding:8px 14px;border-radius:999px;background:rgba(0,0,0,.55);color:#fff;font:600 13.5px Inter;white-space:nowrap}
.sc-status.ok{background:#1F5EFF}
.sc-shutter{width:84px;height:84px;border-radius:50%;border:4px solid #fff;display:flex;align-items:center;justify-content:center;position:relative}
.sc-shutter i{width:66px;height:66px;border-radius:50%;background:#fff;transition:transform 120ms}
.sc-shutter:active i{transform:scale(.9)}
.sc-ring{position:absolute;inset:-4px;transform:rotate(-90deg)}
.sc-ring circle{fill:none;stroke:#FFD60A;stroke-width:4;stroke-dasharray:246;stroke-dashoffset:246;animation:sc-ring 1400ms linear forwards}
@keyframes sc-ring{to{stroke-dashoffset:0}}
.sc-stack{width:62px;height:80px;position:relative;display:flex;align-items:center;justify-content:center}
.sc-th{width:56px;height:76px;background:#fff;border-radius:4px;overflow:hidden;box-shadow:0 0 0 2px #fff,0 6px 14px rgba(0,0,0,.5)}
.sc-mini{display:block;width:56px;height:76px}
.sc-badge{position:absolute;right:-6px;top:-6px;min-width:24px;height:24px;border-radius:12px;background:#1F5EFF;color:#fff;font:700 13px/24px Inter;text-align:center;padding:0 6px}
.sc-page{background:#FBFAF6;box-shadow:var(--sh-tile);border-radius:3px;overflow:hidden;transition:transform 300ms cubic-bezier(.2,.8,.2,1),filter 300ms}
.sc-grey{filter:grayscale(1) contrast(1.05)}
.sc-bw{filter:grayscale(1) contrast(2.4) brightness(1.12)}
.sc-h{position:absolute;width:44px;height:44px;margin:-22px 0 0 -22px;display:flex;align-items:center;justify-content:center;touch-action:none;cursor:grab}
.sc-h i{width:20px;height:20px;border-radius:50%;background:#fff;box-shadow:0 0 0 3px var(--tint),0 2px 8px rgba(0,0,0,.35)}
.sc-tools{height:52px;display:flex;align-items:center;gap:2px;padding:0 6px}
.sc-strip{display:flex;gap:10px;padding:10px 14px;border-radius:22px;background:var(--card);box-shadow:var(--sh-tile);max-width:96%;overflow-x:auto}
.sc-thumb{display:flex;flex-direction:column;align-items:center;gap:4px;font:600 11.5px Inter;color:var(--label2);touch-action:none}
.sc-thumb .pg{display:block;background:#FBFAF6;border-radius:3px;overflow:hidden;box-shadow:0 0 0 1px var(--sep-strong)}
.sc-thumb .pg.add{display:flex;align-items:center;justify-content:center;background:var(--fill);color:var(--tint-text);box-shadow:none}
.sc-thumb.on .pg{box-shadow:0 0 0 3px var(--tint)}
.sc-thumb.on{color:var(--tint-text)}
.sc-fmt.on{background:var(--tint-soft);color:var(--tint-text);box-shadow:inset 0 0 0 2px var(--tint)}
.sc-prog{height:6px;border-radius:3px;background:var(--fill);margin-top:16px;overflow:hidden}
.sc-prog b{display:block;height:100%;background:var(--tint);border-radius:3px;transition:width 900ms cubic-bezier(.2,.8,.2,1)}
.sc-ocr{background:var(--card);border-radius:14px;padding:14px 16px;font:400 13.5px/1.5 Inter;color:var(--label);max-height:${pad ? 250 : 220}px;overflow:auto;box-shadow:0 0 0 .5px var(--sep-strong)}
@media (prefers-reduced-motion:reduce){.sc-quad.searching,.sc-ring circle{animation:none}.sc-ring circle{stroke-dashoffset:0}}`;

  return page.artboard({ title: `Lumen · ${pad ? 'iPad' : 'iPhone'} · Scan`, w: W, h: H, body, logic, extraCss: css, rootClass: pad ? '' : 'lm-iphone', state: {},
    props: { screen: { editor: 'enum', options: ['Camera', 'Permission', 'Camera off', 'Review', 'Saving'], default: 'Camera' } } });
}

for (const dev of ['ipad', 'iphone']) page.write(path.join(OUT, dev, 'Scan.dc.html'), build(dev));
