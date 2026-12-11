// SPDX-License-Identifier: GPL-3.0-or-later
// Scan on Android. The same desk, invoice and flow as the Apple board: explanation before the camera permission,
// the Android system dialog, a refusal with Open app settings and import from the photo picker or Files instead,
// the camera with live edge detection (done in the core on this device, not with a Google services scanner),
// auto capture, flash, multi-page review (crop corners, rotate, filters, retake, delete, reorder), the save sheet
// (PDF, note, notebook pages; name, folder, recognize text and languages), text recognition progress and the
// recognized text. Volume key works as the shutter. The paper is content and stays left to right in Arabic.
'use strict';
const R = require('../../kit-extra/read');
const { S, when, each } = R;
const A = R.apple('ink/scan');

function cam(dev) {
  const phone = dev === 'phone'; const pad = dev === 'tablet';
  const AW = pad ? 1180 : 402, AH = pad ? 820 : 874; const sc = A.scene(AW, AH, pad);
  const D = R.DEV[dev]; const scale = Math.max(D.w / AW, D.h / AH).toFixed(3);
  const view = `<div class="sc-vf"><div class="sc-stage no-mirror" style="width:${AW}px;height:${AH}px;transform:translate(-50%,-50%) scale(${scale})">${sc.html}</div>
<div class="sc-flash {{ flashCls }}"></div></div>`;
  const top = `<div class="sc-top">${S.ib('close', 'Close camera', { onClick: 'askDiscard', cls: 'sc-ib' })}<span style="flex:1"></span>${S.ib('{{ flashIcon }}', 'Flash', { onClick: 'flashNext', cls: 'sc-ib' })}<button class="sc-pill {{ autoC }}" onClick="{{ autoFlip }}">${S.ms('motion_photos_auto', 18)}<span>Auto capture</span></button></div>`;
  const status = `<div class="sc-status m-a-fade" role="status">${when('found', '<span>Hold still · capturing</span>')}${when('searching', '<span>Looking for a page</span>', true)}</div>`;
  const shutter = `<div class="sc-bottom"><button class="sc-thumb" aria-label="Review {{ nPages }} pages" onClick="{{ toReview }}">${when('hasPages', `<span class="sc-tpage">${A.invoice(1, 52)}</span><b class="no-tr" translate="no" data-roll>{{ nPages }}</b>`)}</button>
<button class="sc-shutter" aria-label="Take photo" onClick="{{ capture }}"><i></i></button>
<button class="sc-done" aria-label="Done" onClick="{{ toReview }}">${when('hasPages', S.ms('check', 28))}</button></div>
<div class="m-chips sc-modes">${[['doc', 'Document'], ['wb', 'Whiteboard'], ['book', 'Book']].map(([k, t]) => S.chip(t, { on: `modeC.${k}`, onClick: `setMode.${k}` })).join('')}</div>`;
  return `<div class="sc-cam">${view}${S.statusBar(phone, { style: 'position:absolute;inset-inline:0;top:0;z-index:6;color:#fff;background:linear-gradient(rgba(0,0,0,.45),transparent)' })}${top}${status}${shutter}</div>`;
}

function review(dev) {
  const phone = dev === 'phone';
  const PW = phone ? 300 : dev === 'tablet' ? 320 : 460;
  const bar = S.topBar({ nav: { icon: 'close', label: 'Discard scan', onClick: 'askDiscard' }, title: 'Review', sub: 'Page {{ pgN }} of {{ nPages }}', actions: [{ icon: 'add_a_photo', label: 'Add a page', onClick: 'backCam' }].concat(phone ? [] : [{ icon: 'delete', label: 'Delete this page', onClick: 'delPage' }]).concat([{ icon: 'more_vert', label: 'More', onClick: 'openMore' }]) });
  const page = `<div class="sc-rv"><div class="sc-pgwrap" style="width:${PW}px;height:${Math.round(PW * 1.38)}px;{{ rotStyle }}"><div class="sc-pg {{ filterCls }}">${when('pgIs.p1', A.invoice(1, PW), true)}${when('pgIs.p2', A.invoice(2, PW))}</div>
${when('cropOn', `<div class="sc-crop" style="{{ cropBox }}">${['tl', 'tr', 'br', 'bl'].map((k) => `<i class="sc-h ${k}"></i>`).join('')}</div>`)}</div></div>`;
  const tools = `<div class="sc-tools">${S.btn('Crop', { kind: 'tonal', size: 's', icon: 'crop', onClick: 'cropFlip' })}${S.btn('Rotate', { kind: 'tonal', size: 's', icon: 'rotate_90_degrees_ccw', onClick: 'rotate' })}${S.btn('Retake', { kind: 'tonal', size: 's', icon: 'replay', onClick: 'backCam' })}${phone ? S.ib('delete', 'Delete this page', { onClick: 'delPage' }) : ''}</div>
<div class="m-chips sc-filters">${[['orig', 'Original'], ['col', 'Colour'], ['grey', 'Greyscale'], ['bw', 'Black and white']].map(([k, t]) => S.chip(t, { on: `fC.${k}`, onClick: `setF.${k}` })).join('')}</div>`;
  const strip = `<div class="sc-strip">${[1, 2].map((n) => `<button class="sc-tn {{ tnC.p${n} }}" aria-label="Page ${n}" onClick="{{ goPg.p${n} }}"><span>${A.invoice(n, 56)}</span><b class="no-tr" translate="no">${n}</b></button>`).join('')}<button class="sc-tn add" aria-label="Add a page" onClick="{{ backCam }}">${S.ms('add', 24)}</button><span style="flex:1"></span>${S.btn('Save', { icon: 'check', onClick: 'openSave' })}</div>`;
  return `<div class="sc-review">${S.statusBar(phone)}${bar}${page}${tools}${strip}</div>`;
}

function done(dev) {
  const phone = dev === 'phone';
  const bar = S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'Invoice 2025-118', sub: 'PDF · 2 pages · Receipts', actions: [{ icon: 'content_copy', label: 'Copy text', onClick: 'copyText' }, { icon: 'share', label: 'Share', onClick: 'openShare' }] });
  return `<div class="sc-review">${S.statusBar(phone)}${bar}<div class="sc-ocr">
${when('ocrRun', `<div class="m-card sc-oc"><b class="m-titleM">Recognising text</b><p class="m-bodyM m-v">On this device · English, Dutch · page {{ ocrPg }} of 2</p>${S.wavy(0.5, phone ? 300 : 520, { id: 'ocr', label: 'Recognising text' })}</div>`)}
${when('ocrDone', `<div class="m-card sc-oc"><div class="sd-row">${S.ms('task_alt', 22, { c: 'var(--m-p)' })}<b class="m-titleM">Text recognised</b></div><p class="m-bodyM m-v">The PDF is searchable. Select text in it, or copy all of it.</p></div>
<div class="sc-text no-tr" translate="no" dir="ltr"><b>Opto Mechanics GmbH</b><br>Laserweg 12 · 07745 Jena<br><br><b>Invoice 2025-118</b><br>Date 4 Dec 2025 · Customer: Physics Dept., Lab 3<br><br>Kinematic trap mount KM100 · 1 · € 412.00<br>Post holder, 40 mm · 2 · € 38.00<br>Objective adapter M32 · 1 · € 64.50<br><b>Total € 514.50</b></div>`)}</div></div>`;
}

function body(dev) {
  const inset = 'inset:0';
  return `${when('stepIs.camera', cam(dev), true)}${when('stepIs.review', review(dev))}${when('stepIs.done', done(dev))}
${when('stepIs.pre', `<div class="sc-pre" style="${inset}">${S.statusBar(dev === 'phone')}${R.permRationale({ icon: 'document_scanner', title: 'Scan with the camera', text: 'Inkstead uses the camera only while this screen is open. Pages are found and cropped on this device; nothing is sent anywhere.', onCancel: 'peekBack' })}</div>`)}
${when('stepIs.denied', `<div class="sc-pre" style="${inset}">${S.statusBar(dev === 'phone')}${R.stateView({ icon: 'no_photography', title: 'Camera is off for Inkstead', text: 'Turn it on in Android Settings to scan. You can also make a PDF from photos you already have.', actions: [{ label: 'Open app settings', icon: 'settings', onClick: 'openAppSettings' }, { label: 'Choose photos', kind: 'tonal', icon: 'photo_library', onClick: 'openPhotos' }, { label: 'Import from Files', kind: 'text', icon: 'folder_open', onClick: 'importFiles' }] })}</div>`)}
${dev === 'phone' ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const save = R.sheet(dev, { title: 'Save scan', onDismiss: 'closeOv', w: 440, body: `<div style="padding:0 16px 18px"><div class="m-titleS" style="margin:0 4px 8px">Save as</div>${S.bgroup([{ label: 'PDF', cls: '{{ asC.pdf }}', onClick: 'asSet.pdf' }, { label: 'Note', cls: '{{ asC.note }}', onClick: 'asSet.note' }, { label: 'Notebook pages', cls: '{{ asC.nb }}', onClick: 'asSet.nb' }], { connected: true, size: 's' })}
<label class="m-tf"><span>Name</span><input aria-label="Name" value="Invoice 2025-118"></label>${S.list([{ icon: 'folder', title: 'Folder', value: 'Receipts', chevron: true }, { icon: 'document_scanner', title: 'Recognise text', sub: 'Makes the PDF searchable. On this device.', toggle: 'ocrC', onToggle: 'ocrFlip' }])}
<div class="m-titleS" style="margin:12px 4px 8px">Languages in the document</div><div class="m-chips">${[['en', 'English'], ['nl', 'Dutch'], ['ar', 'Arabic']].map(([k, t]) => S.chip(t, { on: `lnC.${k}`, onClick: `lnFlip.${k}` })).join('')}</div>
<div class="sd-hb">${S.btn('Save', { icon: 'check', onClick: 'doSave' })}${S.btn('Save a copy to Files', { kind: 'text', icon: 'folder_open', onClick: 'saveFiles' })}</div></div>` });
  const discard = R.modal({ icon: 'delete', title: 'Discard this scan?', text: 'The {{ nPages }} pages you took are not saved.', actions: [{ label: 'Keep scanning', onClick: 'closeOv' }, { label: 'Discard', onClick: 'doDiscard' }] });
  const more = S.menu([{ label: 'Use this filter for all pages', icon: 'auto_fix_high', onClick: 'allFilter' }, { label: 'Crop to the detected edges', icon: 'crop_free', onClick: 'autoCrop' }, { label: 'Reorder pages', icon: 'swap_vert', onClick: 'reorder' }, { label: 'Import photos', icon: 'photo_library', onClick: 'openPhotos' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:290px' });
  const photos = R.sheet(dev, { title: 'Select photos', onDismiss: 'closeOv', w: 440, body: `<div style="padding:0 16px 18px"><p class="m-bodyS m-v" style="margin:0 4px 10px">Android photo picker · Inkstead only sees the photos you pick</p><div class="sc-pp">${[1, 2, 1, 2, 1, 2].map((n, i) => `<button class="sc-ppi" aria-label="Photo ${i + 1}" onClick="{{ photosPick }}"><span>${A.invoice(n, 96)}</span></button>`).join('')}</div></div>` });
  return `${when('ovIs.save', save)}${when('ovIs.discard', discard)}${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.photos', photos)}`;
}

const CSS = `
.sc-cam{position:absolute;inset:0;background:#0B0D12;color:#fff}
.sc-vf{position:absolute;inset:0;overflow:hidden}
.sc-stage{position:absolute;left:50%;top:50%;transform-origin:50% 50%}
.sc-desk{background:radial-gradient(120% 90% at 40% 30%,#6B5A48,#3A2F25 70%,#241C15)}
.sc-paper{position:absolute;background:#FBFAF6;box-shadow:0 18px 40px rgba(0,0,0,.45);border-radius:2px;color:#111;overflow:hidden}
.sc-vignette{background:radial-gradient(ellipse at center,transparent 55%,rgba(0,0,0,.45))}
.sc-quad{fill:rgba(90,140,255,.18);stroke:#7FA6FF;stroke-width:3;stroke-linejoin:round}.sc-quad.searching{fill:none;stroke:rgba(255,255,255,.5);stroke-dasharray:8 8}
.sc-qdot{fill:#fff;stroke:#2F6FDB;stroke-width:3}
.sc-inv{font-family:system-ui,sans-serif;line-height:1.3}
.sc-flash{position:absolute;inset:0;background:#fff;opacity:0;pointer-events:none;transition:opacity .25s}.sc-flash.on{opacity:.85;transition:none}
.sc-top{position:absolute;inset-inline:8px;top:40px;display:flex;align-items:center;gap:6px;z-index:5}
.sc-ib{background:rgba(0,0,0,.4);color:#fff}
.sc-pill{display:flex;align-items:center;gap:6px;height:40px;padding:0 14px;border:0;border-radius:20px;background:rgba(0,0,0,.4);color:#fff;font:500 14px/20px system-ui,sans-serif;cursor:pointer}.sc-pill.on{background:#FFD24A;color:#1A1400}
.sc-status{position:absolute;left:50%;top:104px;transform:translateX(-50%);padding:8px 16px;border-radius:18px;background:rgba(0,0,0,.55);font-size:14px;white-space:nowrap;z-index:5}
.sc-bottom{position:absolute;inset-inline:0;bottom:60px;display:flex;align-items:center;justify-content:space-around;z-index:5}
.rd[data-dev=tablet] .sc-bottom{inset-inline:auto 0;inset-block:0;width:150px;flex-direction:column;justify-content:center;gap:40px;bottom:0}
.sc-shutter{width:80px;height:80px;border-radius:50%;border:4px solid #fff;background:none;display:grid;place-items:center;cursor:pointer}.sc-shutter i{width:62px;height:62px;border-radius:50%;background:#fff;transition:transform .12s}.sc-shutter:active i{transform:scale(.9)}
.sc-thumb,.sc-done{width:56px;height:56px;border:0;border-radius:16px;background:rgba(255,255,255,.12);position:relative;cursor:pointer;color:#fff;display:grid;place-items:center;overflow:hidden}
.sc-tpage{position:absolute;inset:4px;background:#fff;border-radius:8px;overflow:hidden;color:#111}.sc-thumb>b{position:absolute;inset-inline-end:-2px;top:-2px;min-width:22px;height:22px;border-radius:11px;background:#2F6FDB;font-size:12px;line-height:22px}
.sc-modes{position:absolute;left:50%;bottom:150px;transform:translateX(-50%);z-index:5;flex-wrap:nowrap}
.rd[data-dev=tablet] .sc-modes{bottom:28px;left:calc(50% - 75px)}
.sc-modes .m-chip{background:rgba(0,0,0,.45);color:#fff;border-color:rgba(255,255,255,.3)}.sc-modes .m-chip.on{background:#fff;color:#111}
.sc-review{position:absolute;inset:0;display:flex;flex-direction:column;background:var(--m-s)}
.sc-rv{flex:1;display:grid;place-items:center;overflow:hidden;background:var(--m-s2);margin:0 16px;border-radius:28px}
.sc-pgwrap{position:relative;transition:transform .3s}
.sc-pg{position:absolute;inset:0;background:#FBFAF6;color:#111;box-shadow:0 8px 24px rgba(10,14,30,.2);overflow:hidden}
.sc-pg.f-grey{filter:grayscale(1)}.sc-pg.f-bw{filter:grayscale(1) contrast(1.8) brightness(1.08)}.sc-pg.f-col{filter:saturate(1.3) contrast(1.08)}
.sc-crop{position:absolute;border:2px solid var(--m-p);box-shadow:0 0 0 9999px rgba(0,0,0,.35)}.sc-h{position:absolute;width:22px;height:22px;border-radius:50%;background:#fff;border:3px solid var(--m-p)}.sc-h.tl{left:-12px;top:-12px}.sc-h.tr{right:-12px;top:-12px}.sc-h.br{right:-12px;bottom:-12px}.sc-h.bl{left:-12px;bottom:-12px}
.sc-tools{display:flex;gap:8px;justify-content:center;padding:12px 16px 4px;flex-wrap:wrap}
.sc-filters{justify-content:center;padding:4px 16px;flex-wrap:wrap}
.sc-strip{display:flex;align-items:center;gap:10px;padding:10px 16px 28px}
.sc-tn{position:relative;width:56px;height:76px;border:2px solid transparent;border-radius:10px;background:#fff;overflow:hidden;cursor:pointer;padding:0;color:#111}.sc-tn.on{border-color:var(--m-p)}.sc-tn>b{position:absolute;inset-inline-start:3px;bottom:3px;font-size:11px;background:var(--m-p);color:var(--m-onp);border-radius:6px;padding:0 5px}
.sc-tn.add{background:var(--m-s3);color:var(--m-onv);display:grid;place-items:center}
.sc-pre{position:absolute;background:var(--m-s);z-index:8}
.sc-ocr{flex:1;overflow:auto;padding:8px 16px 40px;display:flex;flex-direction:column;gap:12px;max-width:760px;width:100%;margin:0 auto;box-sizing:border-box}
.sc-oc{padding:16px 18px}.sc-oc p{margin:6px 0 10px}
.sc-text{padding:16px 18px;border-radius:20px;background:var(--m-s1);font:400 15px/23px system-ui,sans-serif}
.sc-pp{display:grid;grid-template-columns:repeat(3,1fr);gap:6px}.sc-ppi{aspect-ratio:.72;border:0;border-radius:10px;background:#fff;overflow:hidden;cursor:pointer;padding:0;color:#111}
.m-tf{display:flex;flex-direction:column;gap:4px;margin:12px 0 8px;padding:8px 14px;border:1px solid var(--m-ol);border-radius:8px}.m-tf span{font-size:12px;color:var(--m-p)}.m-tf input{border:0;background:none;font:inherit;font-size:16px;color:var(--m-on);outline:0}
.m-bg .m-btn.on,.m-cbg .m-btn.on{background:var(--m-p);color:var(--m-onp)}
.sd-row{display:flex;align-items:center;gap:8px}.sd-hb{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px}
.lm[data-eink=on] .sc-rv{background:#fff;border:2px solid #000}
`;

class ScanAndroid {
  get OVS() { return ['save', 'discard', 'more', 'photos']; }
  get BACK_TO() { return 'Library'; }
  get Q() { return __Q__; }
  onGrant(k) { if (k === 'cam') { this.setState({ step: 'camera' }); this.look(); } }
  componentDidMount() { if (this.stepNow() === 'camera') this.look(); }
  componentWillUnmount() { clearTimeout(this._t); clearInterval(this._ocr); }
  look() { clearTimeout(this._t); this.setState({ found: false }); this._t = setTimeout(() => { this.setState({ found: true }); if (this.state.auto !== false) this._t = setTimeout(() => this.snap(), 1400); }, 900); }
  snap() { const n = (this.state.n == null ? this.initPages() : this.state.n) + 1; this.setState({ flash: true, n, paper: n % 2 ? 2 : 1, found: false }); setTimeout(() => this.setState({ flash: false }), 160); this.toastShow('Page ' + n + ' captured'); if (n < 2) this._t = setTimeout(() => this.look(), 600); }
  initPages() { const sc = this.rdState; return sc === 'Review' || sc === 'Saving' ? 2 : 0; }
  stepNow() { const s = this.state; if (s.step) return s.step; const sc = this.rdState; const g = (s.granted || {}).cam; return sc === 'Permission' && !g ? 'pre' : sc === 'Camera off' ? 'denied' : sc === 'Review' ? 'review' : sc === 'Saving' ? 'done' : 'camera'; }
  runOcr() { clearInterval(this._ocr); this.setState({ step: 'done', ocrPg: 1, ocrOk: false, ov: null }); let p = 1; this._ocr = setInterval(() => { p += 1; if (p > 2) { clearInterval(this._ocr); this.setState({ ocrOk: true }); this.toastShow('Saved in Receipts · text recognised'); } else this.setState({ ocrPg: p }); }, 1200); }
  vals(b) {
    const s = this.state; const step = this.stepNow(); const n = s.n == null ? this.initPages() : s.n; const pg = s.pg || 1; const paper = s.paper || 1;
    const q = paper === 1 ? this.Q[0] : this.Q[1]; const rot = s.rot || 0; const f = s.f || 'col'; const as = s.as || 'pdf'; const ln = s.ln || { en: true, nl: true };
    const flashes = ['flash_auto', 'flash_on', 'flash_off'];
    return Object.assign(this.rdVals(), {
      stepIs: { camera: step === 'camera', review: step === 'review', done: step === 'done', pre: step === 'pre', denied: step === 'denied' },
      paper1: paper === 1, paper2: paper === 2, found: !!s.found, searching: !s.found, quadPts: q.map((p) => p.join(',')).join(' '), quadDots: q.map((p) => ({ x: p[0], y: p[1] })),
      flashCls: s.flash ? 'on' : '', flashIcon: flashes[s.fl || 0], flashNext: () => this.setState({ fl: ((s.fl || 0) + 1) % 3 }),
      autoC: s.auto === false ? '' : 'on', autoFlip: () => this.setState({ auto: s.auto === false }), capture: () => { clearTimeout(this._t); this.snap(); },
      modeC: this.cls(['doc', 'wb', 'book'], s.mode || 'doc'), setMode: { doc: this.on({ mode: 'doc' }), wb: this.on({ mode: 'wb' }), book: this.on({ mode: 'book' }) },
      hasPages: n > 0, nPages: String(n), toReview: () => { if (n > 0) { clearTimeout(this._t); this.setState({ step: 'review', pg: 1 }); } },
      backCam: () => { this.setState({ step: 'camera' }); this.look(); },
      pgN: String(pg), pgIs: { p1: pg === 1, p2: pg === 2 }, tnC: { p1: pg === 1 ? 'on' : '', p2: pg === 2 ? 'on' : '' }, goPg: { p1: this.on({ pg: 1 }), p2: this.on({ pg: 2 }) },
      rotStyle: `transform:rotate(${rot}deg)`, rotate: () => this.setState({ rot: rot - 90 }), cropOn: !!s.crop, cropFlip: () => this.setState({ crop: !s.crop }), cropBox: 'left:4%;top:3%;right:4%;bottom:5%',
      filterCls: 'f-' + f, fC: this.cls(['orig', 'col', 'grey', 'bw'], f), setF: { orig: this.on({ f: 'orig' }), col: this.on({ f: 'col' }), grey: this.on({ f: 'grey' }), bw: this.on({ f: 'bw' }) },
      delPage: () => { const m = Math.max(0, n - 1); this.setState({ n: m, pg: 1, step: m ? 'review' : 'camera' }); this.toastShow('Page deleted'); if (!m) this.look(); },
      openSave: this.open('save'), openMore: this.open('more'), askDiscard: () => { if (n > 0 && step !== 'done') this.setState({ ov: 'discard' }); else this.toastShow('Back to Library'); },
      doDiscard: () => this.setState({ ov: null, n: 0, step: 'camera' }), asC: this.cls(['pdf', 'note', 'nb'], as), asSet: { pdf: this.on({ as: 'pdf' }), note: this.on({ as: 'note' }), nb: this.on({ as: 'nb' }) },
      ocrC: s.noOcr ? '' : 'on', ocrFlip: () => this.setState({ noOcr: !s.noOcr }), lnC: { en: ln.en ? 'on' : '', nl: ln.nl ? 'on' : '', ar: ln.ar ? 'on' : '' },
      lnFlip: ['en', 'nl', 'ar'].reduce((o, k) => { o[k] = () => this.setState({ ln: Object.assign({}, ln, { [k]: !ln[k] }) }); return o; }, {}),
      doSave: () => { if (s.noOcr) { this.setState({ ov: null, step: 'done', ocrOk: true }); this.toastShow('Saved in Receipts'); } else this.runOcr(); }, saveFiles: () => this.setState({ ov: null, pick: 'create' }),
      ocrRun: step === 'done' && !s.ocrOk && !(this.rdState === 'Saving' && s.ocrPg == null), ocrDone: step === 'done' && (!!s.ocrOk || (this.rdState === 'Saving' && s.ocrPg == null)), ocrPg: String(s.ocrPg || 1),
      permAsk: () => this.setState({ perm: 'cam' }), permDeny: () => this.setState({ perm: null, step: 'denied', denied: Object.assign({}, s.denied, { cam: true }) }),
      copyText: this.toastH('Copied the recognised text'), allFilter: this.toastH('Filter used for all pages'), autoCrop: this.toastH('Cropped to the detected edges'), reorder: this.toastH('Drag pages in the strip to reorder'),
      openPhotos: this.open('photos'), photosPick: () => this.setState({ ov: null, n: 2, step: 'review', pg: 1 }), importFiles: () => this.setState({ pick: 'open' }),
      pickDone: () => { const k = this.state.pick; this.setState({ pick: null }); if (k === 'open') this.setState({ n: 2, step: 'review', pg: 1 }); else this.toastShow('Saved a copy to Files › Documents'); },
      permCancel: () => this.toastShow('Back to Library'),
    });
  }
}

const KEYS = [['Camera', [['Take photo', 'Space'], ['Take photo (volume key)', 'Volume']]], ['Review', [['Next page', '→'], ['Rotate', 'Ctrl+R'], ['Save', 'Ctrl+S']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  const pad = dev === 'tablet'; const sc = A.scene(pad ? 1180 : 402, pad ? 820 : 874, pad);
  const logic = R.classSrc(ScanAndroid).replace('__Q__', JSON.stringify([sc.q1, sc.q2]));
  R.board({ dev, area: 'Scan', body: body(dev), overlays: overlays(dev), logic, state: { dev }, states: ['Camera', 'Permission', 'Camera off', 'Review', 'Saving'], extraCss: CSS, keys: KEYS, back: 'Library', snackBottom: 220, snackBottomT: 200,
    picker: { kind: 'img', filter: 'Images and PDF' }, pickerCreate: { kind: 'pdf', filter: 'PDF', fileName: 'Invoice 2025-118.pdf' },
    share: { title: 'Invoice 2025-118.pdf', sub: 'PDF · 2 pages', icon: 'picture_as_pdf' } });
}
R.cover('Scan', [
  { capability: 'Camera permission: explanation, system dialog, refusal with Open app settings', core: 'scan (Android shell)', board: 'Scan', state: 'Permission / Camera off', how: 'Screen props Permission and Camera off' },
  { capability: 'Live edge detection and auto capture, on this device (no Google services scanner)', core: 'scan (edge detection)', board: 'Scan', state: 'Camera', how: 'Camera › quad found › auto capture' },
  { capability: 'Manual shutter, flash, modes (document, whiteboard, book)', core: 'scan', board: 'Scan', state: 'Camera', how: 'Shutter; flash; mode chips' },
  { capability: 'Multi-page review: crop corners, rotate, filters, retake, delete, reorder', core: 'scan (perspective, filters)', board: 'Scan', state: 'Review', how: 'Review screen; More menu' },
  { capability: 'Save as PDF / note / notebook pages, name, folder', core: 'scan, library', board: 'Scan', state: 'Review', how: 'Save sheet' },
  { capability: 'Text recognition (OCR) with languages, searchable PDF', core: 'ocr', board: 'Scan', state: 'Saving', how: 'Save › Recognise text › progress › recognised text' },
  { capability: 'Make a PDF from existing photos or files', core: 'scan, files', board: 'Scan', state: 'Camera off', how: 'Choose photos (photo picker) or Import from Files (system picker)' },
]);
