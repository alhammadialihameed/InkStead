// SPDX-License-Identifier: GPL-3.0-or-later
// ePub on Android: "The Overstory" sample spreads from the Apple board (original placeholder prose), two pages on a
// landscape tablet, one on a phone and a portrait tablet. Tap zones turn pages, the middle shows and hides the
// controls; text and display sheet (font, size, spacing, theme, page or scroll, volume keys and BOOX page keys turn
// pages, e-ink refresh), contents, highlights and notes, bookmarks, search, selection toolbar, ink notes in the
// margin on a tablet, listen (AI), open an ePub through the system picker, share, predictive back, Ctrl shortcuts.
'use strict';
const R = require('../../kit-extra/read');
const { S, when } = R;
const P = require('../../kit/paths');
const K = require(P.LUMEN_KIT + '/ink');
const A = R.apple('read/epub');

const GEO = { phone: { top: 100, bottom: 96, side: 28, two: false }, tablet: { top: 108, bottom: 96, side: 96, two: true }, tabletP: { top: 120, bottom: 110, side: 88, two: false } };

function body(dev) {
  const g = GEO[dev]; const phone = dev === 'phone';
  const src = phone || dev === 'tabletP' ? 'iphone' : 'ipad';
  const spreads = [0, 1, 2].map((i) => when(`spr.${'abc'[i]}`, `<div class="espread anim-page" style="{{ spreadStyle }}">${A.spreadMarkup(src, i)}</div>`, i === 0)).join('');
  const bar = S.topBar({ nav: { label: 'Back', onClick: 'peekBack' }, title: 'The Overstory', sub: '{{ chName }} · Richard Powers',
    actions: phone ? [{ icon: 'search', label: 'Search in book', onClick: 'openFind' }, { icon: 'format_size', label: 'Text and display', onClick: 'openAa' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }]
      : [{ icon: 'toc', label: 'Contents', onClick: 'openToc' }, { icon: 'search', label: 'Search in book', onClick: 'openFind' }, { icon: 'format_size', label: 'Text and display', onClick: 'openAa' }, { icon: 'bookmark', label: 'Bookmark', onClick: 'bmFlip', on: 'bmC' }, { icon: 'ink_highlighter', label: 'Highlights and notes', onClick: 'openHl' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }] });
  // The bar follows the book's direction (this one is English), not the interface: no-mirror keeps it left to right.
  const prog = `<div class="ea-prog"><div class="ea-bar no-mirror"><i style="{{ progStyle }}"></i></div><span class="m-labelM">Page {{ pgNo }} of 502 · {{ pct }} % · 5 h 15 min left in book</span>${phone ? `<div class="ea-ptools">${S.ib('toc', 'Contents', { onClick: 'openToc' })}${S.ib('bookmark', 'Bookmark', { onClick: 'bmFlip', on: 'bmC' })}${S.ib('ink_highlighter', 'Highlights and notes', { onClick: 'openHl' })}</div>` : ''}</div>`;
  // The margin note already written beside "a bucket at a time", as on the iPad board (Caveat, red, with a lead line
  // into the text column). Compose: drawn by the shared ink renderer like any stroke; the text is the recognised label.
  const MARGIN_NOTE = `<div class="ea-note">${K.svg(150, 560, `<text x="14" y="268" class="ic-r" fill="currentColor" style="font:500 22px Caveat" transform="rotate(-4 14 268)">a bucket at a time</text>` + K.P(K.stroke(K.catmull([[10, 276], [-20, 280], [-58, 284]], 6), { w: 1.6, seed: 9, raw: true }), 'r'))}</div>`;
  const margin = phone || dev === 'tabletP' ? '' : when('inkM', `<div class="ea-margin"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${MARGIN_NOTE}${K.INK_SVG(150, 560, 'ink')}</div></div>`);
  const tray = phone || dev === 'tabletP' ? '' : when('inkM', S.trayDock({ v: 'pt', dev, kinds: ['fountain', 'highlighter', 'eraser', 'lasso'], colors: ['a', 'r', 'b'], more: false }));
  const sel = when('selOn', `<div class="rp-sel m-a-pop" role="toolbar" aria-label="Selection" style="top:40%">${['y', 'gr', 'p', 'bl'].slice(0, phone ? 2 : 4).map((c) => `<button aria-label="Highlight" onClick="{{ mk.${c} }}"><span class="ea-sw" style="background:var(--hl-${c})"></span></button>`).join('')}<button onClick="{{ noteSel }}">Note</button>${phone ? '' : '<button onClick="{{ cardSel }}">Flashcard</button>'}<button onClick="{{ copySel }}">Copy</button><button class="ai" onClick="{{ askSel }}">${S.ms('auto_awesome', 16)}Ask AI</button>${S.ib('more_vert', 'More', { onClick: 'selMore' })}</div>`);
  const states = `${when('st.drm', R.stateView({ icon: 'lock', title: '“Bought book.epub” is protected', text: 'It uses copy protection (DRM) that Inkstead can\'t open. Open it in the app you bought it from.', actions: [{ label: 'Open another book', icon: 'folder_open', onClick: 'pickBook' }, { label: 'Close', kind: 'text', onClick: 'stClear' }] }))}
${when('st.bad', R.stateView({ icon: 'error', title: '“Field guide.epub” can\'t be opened', text: 'The file is damaged. The copy on your other devices may still be fine.', actions: [{ label: 'Open another book', icon: 'folder_open', onClick: 'pickBook' }, { label: 'Close', kind: 'text', onClick: 'stClear' }] }))}
${when('st.opening', R.stateView({ loading: true, title: 'Opening “Middlemarch.epub”', text: 'Preparing 86 chapters for this screen' }))}`;
  return `<div class="erw" data-th="{{ thAttr }}"><div class="er ea-er" style="{{ erVars }}">${S.statusBar(phone)}
${spreads}<div class="etap ea-l" onClick="{{ prev }}" aria-label="Previous page"></div><div class="etap ea-m" onClick="{{ chromeFlip }}" aria-label="Show or hide controls"></div><div class="etap ea-r" onClick="{{ next }}" aria-label="Next page"></div>
${margin}${when('chrome', `<div class="ea-top m-a-fade">${bar}</div>${prog}`, true)}${tray}${sel}</div></div>${states}${phone ? '<div class="m-gh"></div>' : ''}`;
}

function overlays(dev) {
  const phone = dev === 'phone';
  const th = [['light', 'White'], ['sepia', 'Sepia'], ['app', 'Lumen'], ['dark', 'Dark'], ['black', 'Black']];
  const aa = R.sheet(dev, { title: 'Text and display', onDismiss: 'closeOv', w: 400, body: `<div style="padding:0 16px 18px">
<div class="ea-th" role="radiogroup" aria-label="Page colour">${th.map(([k, t]) => `<button class="ea-thd {{ thC.${k} }}" data-th="${k}" onClick="{{ thSet.${k} }}" aria-label="${t}"><span>Aa</span><small>${t}</small></button>`).join('')}</div>
<div class="ea-row"><span class="m-titleS">Text size</span><span style="flex:1"></span>${S.ib('text_decrease', 'Smaller text', { onClick: 'fsDown' })}<span class="m-labelL no-tr" translate="no" dir="ltr">{{ fsLabel }}</span>${S.ib('text_increase', 'Larger text', { onClick: 'fsUp' })}</div>
<div class="m-chips" style="margin:6px 0 12px">${S.chip('Source Serif', { on: 'fC.serif', onClick: 'fSet.serif' })}${S.chip('Literata', { on: 'fC.lit', onClick: 'fSet.lit' })}${S.chip('System sans', { on: 'fC.sans', onClick: 'fSet.sans' })}</div>
${S.list([{ title: 'Line spacing', value: '{{ lhName }}', onClick: 'lhNext', chevron: true }, { title: 'Justify text', toggle: 'justC', onToggle: 'justFlip' }, { title: 'Scroll instead of pages', toggle: 'scrollC', onToggle: 'scrollFlip' },
    { title: 'Volume keys turn pages', sub: 'Also the page keys on BOOX and other e-readers', toggle: 'volC', onToggle: 'volFlip' }, { title: 'Full refresh every', sub: 'E-ink: clears ghosting', value: '{{ refreshName }}', onClick: 'refreshNext', chevron: true }])}</div>` });
  const toc = R.sheet(dev, { title: 'Contents', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 12px 16px">${[['Roots', 'a', '1'], ['Trunk', 'c', '209'], ['Crown', 'c', '311'], ['Seeds', 'c', '420']].map(([t, s, p]) => `<button class="rp-toc" onClick="{{ goSp.${s} }}"><span>${t}</span><small>${p}</small></button>`).join('')}</div>` });
  const hl = R.sheet(dev, { title: 'Highlights and notes', onDismiss: 'closeOv', w: 400, body: `<div style="padding:0 16px 16px"><div class="nt"><small>ROOTS · PAGE 205</small><i class="y">A tree does nothing in a hurry, he told her once, and nothing by accident.</i></div><div class="nt"><small>ROOTS · INK NOTE</small><span class="ic-r" style="font:500 19px Caveat">a bucket at a time</span></div>
${S.btn('Export as Markdown', { kind: 'tonal', icon: 'description', onClick: 'exportMd', style: 'width:100%' })}</div>` });
  const find = R.sheet(dev, { title: 'Search in book', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.searchBar({ query: 'photograph', trailing: [{ icon: 'close', label: 'Clear' }] })}<p class="m-labelM m-v" style="margin:14px 4px 6px">4 results</p>${[['a', 'Roots · 205', 'Her grandfather <b>photographed</b> it on the first day of every month.'], ['b', 'Roots · 207', 'He took the <b>photograph</b>, put it in the drawer'], ['b', 'Roots · 208', 'and inside the box were the <b>photographs</b>, all of them']].map(([s, t, x]) => `<button class="rp-res" onClick="{{ goSp.${s} }}"><small>${t}</small><span class="no-tr">${x}</span></button>`).join('')}</div>` });
  const more = S.menu([{ label: 'Open another book…', icon: 'folder_open', onClick: 'pickBook' }, { label: 'Share', icon: 'share', onClick: 'openShare' }, phone ? { label: 'Contents', icon: 'toc', onClick: 'openToc' } : { label: 'Ink notes in the margin', icon: 'stylus', on: 'inkC', onClick: 'inkFlip' }, { gap: true }, { head: 'AI · turn off in Settings' },
    { label: 'Listen', icon: 'headphones', onClick: 'listenOn' }, { label: 'Make cards from highlights', icon: 'style', onClick: 'makeCards' }, { gap: true }, { label: 'Book info', icon: 'info', onClick: 'bookInfo' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:290px' });
  const listen = when('listen', `<div class="ea-listen m-a-rise">${S.ib('pause', 'Pause', { onClick: 'listenOff', f: 1 })}<span style="flex:1"><b class="m-titleS">Listening · Roots</b><span class="m-bodyS m-v" style="display:block">AI voice · 1.0×</span></span>${S.ib('close', 'Stop', { onClick: 'listenOff' })}</div>`);
  return `${when('ovIs.aa', aa)}${when('ovIs.toc', toc)}${when('ovIs.hl', hl)}${when('ovIs.find', find)}${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${listen}
${R.ctxMenu([{ label: 'Copy', icon: 'content_copy', key: 'Ctrl+C', onClick: 'copySel' }, { label: 'Highlight', icon: 'ink_highlighter', onClick: 'mk.y' }, { label: 'Add note', icon: 'sticky_note_2', onClick: 'noteSel' }, { label: 'Bookmark', icon: 'bookmark', key: 'Ctrl+D', onClick: 'bmFlip' }], 'inset-inline-start:40%;top:36%')}`;
}

const CSS = A.CSS + `
.rd .ea-er{position:absolute;inset:0}
.ea-top{position:absolute;inset-inline:0;top:32px;z-index:22}.ea-top .m-tab{background:transparent}
.ea-l{left:0;width:24%}.ea-m{left:36%;width:28%}.ea-r{right:0;width:24%}
.ea-prog{position:absolute;inset-inline:0;bottom:0;padding:16px 16px 24px;display:flex;flex-direction:column;align-items:center;gap:8px;z-index:20;background:linear-gradient(transparent,var(--er-bg) 40%)}
.rd[data-dev=phone] .ea-prog{padding-bottom:22px}
.ea-bar{width:min(520px,80%);height:4px;border-radius:2px;background:color-mix(in srgb,var(--er-fg) 14%,transparent);position:relative}
.ea-bar i{position:absolute;left:0;top:0;bottom:0;border-radius:2px;background:var(--m-p)}
.ea-prog .m-labelM{color:var(--er-sub)}
.ea-ptools{display:flex;gap:8px;padding:2px 8px;border-radius:28px;background:var(--m-s3)}
.ea-note{position:absolute;inset:0;pointer-events:none;color:var(--ink-r,#C2412D)}.ea-note svg{overflow:visible}
/* The margin belongs to the book page, which stays LTR in an Arabic interface: physical right, like the spread. */
.ea-margin{position:absolute;right:24px;top:108px;bottom:96px;width:150px;direction:ltr;border-left:1.5px dashed color-mix(in srgb,var(--er-fg) 22%,transparent);z-index:6}
.ea-sw{display:block;width:22px;height:22px;border-radius:50%;box-shadow:0 0 0 1px var(--m-olv)}
.ea-th{display:flex;gap:10px;margin:2px 0 14px;flex-wrap:wrap}
.ea-thd{display:flex;flex-direction:column;align-items:center;gap:4px;border:0;background:none;cursor:pointer;color:var(--m-on);font:inherit;font-size:12px}
.ea-thd>span{display:grid;place-items:center;width:52px;height:52px;border-radius:16px;background:var(--er-bg);color:var(--er-fg);font:600 17px 'Source Serif 4',Georgia,serif;box-shadow:inset 0 0 0 1px var(--m-olv)}
.ea-thd.on>span{box-shadow:0 0 0 3px var(--m-p)}
.ea-row{display:flex;align-items:center;gap:4px;margin-bottom:4px}
.ea-listen{position:absolute;inset-inline:16px;bottom:120px;z-index:32;display:flex;align-items:center;gap:8px;padding:8px 10px;border-radius:28px;background:var(--m-s3);box-shadow:0 6px 18px rgba(10,14,30,.2);max-width:440px}
.rp-sel{position:absolute;left:50%;transform:translateX(-50%);z-index:24;display:flex;align-items:center;padding:4px;border-radius:12px;background:var(--m-s3);box-shadow:0 4px 14px rgba(0,0,0,.2);white-space:nowrap}
.rp-sel button:not(.m-ib){border:0;background:none;color:var(--m-on);font:inherit;font-size:14px;font-weight:500;min-height:40px;padding:0 10px;border-radius:8px;display:flex;align-items:center;gap:6px;cursor:pointer}
.rp-sel button.ai{color:var(--m-tt)}
.rp-toc{display:flex;align-items:center;gap:8px;width:100%;border:0;background:none;min-height:48px;padding:0 14px;border-radius:24px;color:var(--m-on);font:500 16px 'Source Serif 4',Georgia,serif;text-align:start;cursor:pointer}
.rp-toc:hover{background:color-mix(in srgb,var(--m-on) 6%,transparent)}.rp-toc small{margin-inline-start:auto;color:var(--m-onv);font:500 13px var(--m-ff,inherit)}
.rp-res{display:flex;flex-direction:column;gap:2px;width:100%;border:0;background:none;text-align:start;padding:10px 12px;border-radius:16px;color:var(--m-on);cursor:pointer;font:inherit;font-size:14px}
.rp-res small{color:var(--m-onv);font-size:12px}.rp-res b{background:rgba(255,214,51,.55);font-weight:600}
.lm[data-eink=on] .erw .er{--er-bg:#fff;--er-fg:#000;transition:none}.lm[data-eink=on] .ea-prog{background:#fff}
`;

class EpubAndroid {
  get OVS() { return ['aa', 'toc', 'hl', 'find', 'more']; }
  get BACK_TO() { return 'Library'; }
  vals(b) {
    const s = this.state; const dev = this.props.__dev || s.dev; const sp = s.sp || 0; const pg = 205 + sp * 2;
    const st = this.rdState; const stId = st === 'Protected book' ? 'drm' : st === 'Cannot open' ? 'bad' : st === 'Opening' ? 'opening' : '';
    const fs = s.fs || (dev === 'phone' ? 17 : 19); const font = s.font || 'serif'; const lh = s.lh || 1;
    const fam = { serif: "'Source Serif 4',Georgia,serif", lit: "'Literata','Source Serif 4',Georgia,serif", sans: "'Roboto Flex',Roboto,system-ui,sans-serif" }[font];
    const G = { phone: [100, 96, 28, 0], tablet: [108, 96, 96, 1], tabletP: [128, 110, 88, 0] }[dev] || [100, 96, 28, 0];
    const two = G[3]; const sideEnd = G[3] && s.inkM ? 230 : G[2];
    const sel = s.sel; const mk = s.mk || {};
    const scs = {}; const sps = {}; ['s1', 's2', 's3'].forEach((k) => { scs[k] = (sel === k ? 'on ' : '') + (mk[k] ? 'h-' + mk[k] : ''); sps[k] = () => this.setState({ sel: sel === k ? null : k, ov: null }); });
    const mark = (c) => () => { if (sel) this.setState({ mk: Object.assign({}, mk, { [sel]: c }), sel: null, ctx: false }); this.toastShow('Highlighted'); };
    const th = s.th || 'light'; const goSp = { a: () => this.setState({ sp: 0, ov: null }), b: () => this.setState({ sp: 1, ov: null }), c: () => this.setState({ sp: 2, ov: null }) };
    return Object.assign(this.rdVals(), { pt: this.trayVals('epub', { top: 104, bottom: 84, key: 'overstory' }), ink: this.inkVals('epub'),
      spr: { a: sp === 0, b: sp === 1, c: sp === 2 }, sp: sps, twoCol: !!two, sc: scs, chName: ['Roots', 'Roots', 'Trunk'][sp],
      spreadStyle: `inset-inline:${G[2]}px ${sideEnd}px;top:${G[0]}px;bottom:${G[1]}px;grid-template-columns:${two ? '1fr 1fr' : '1fr'}`,
      erVars: `--er-font:${fam};--er-fs:${fs}px;--er-lh:${[1.45, 1.6, 1.8][lh]};--er-al:${s.just === false ? 'start' : 'justify'};--er-hy:auto;--er-gap:72px`,
      prev: () => sp > 0 ? this.setState({ sp: sp - 1, sel: null }) : this.toastShow('Start of the chapter'), next: () => sp < 2 ? this.setState({ sp: sp + 1, sel: null }) : this.toastShow('End of the sample'),
      chrome: s.chrome !== false, chromeFlip: () => this.setState({ chrome: s.chrome === false, sel: null }),
      pgNo: String(pg), pct: String(41 + sp), progStyle: `width:${41 + sp}%`,
      bmC: (s.bm || {})[sp] ? 'on' : '', bmFlip: () => { const bm = Object.assign({}, s.bm); bm[sp] = !bm[sp]; this.setState({ bm, ctx: false }); this.toastShow(bm[sp] ? 'Bookmark added' : 'Bookmark removed'); },
      openAa: this.open('aa'), openToc: this.open('toc'), openHl: this.open('hl'), openFind: this.open('find'), openMore: this.open('more'), goSp,
      thAttr: this.einkOn() ? 'light' : th, thC: this.cls(['light', 'sepia', 'app', 'dark', 'black'], th), thSet: { light: this.on({ th: 'light' }), sepia: this.on({ th: 'sepia' }), app: this.on({ th: 'app' }), dark: this.on({ th: 'dark' }), black: this.on({ th: 'black' }) },
      fsLabel: fs + ' pt', fsDown: () => this.setState({ fs: Math.max(13, fs - 1) }), fsUp: () => this.setState({ fs: Math.min(28, fs + 1) }),
      fC: this.cls(['serif', 'lit', 'sans'], font), fSet: { serif: this.on({ font: 'serif' }), lit: this.on({ font: 'lit' }), sans: this.on({ font: 'sans' }) },
      lhName: ['Compact', 'Normal', 'Airy'][lh], lhNext: () => this.setState({ lh: (lh + 1) % 3 }),
      justC: s.just === false ? '' : 'on', justFlip: () => this.setState({ just: s.just === false }),
      scrollC: s.scroll ? 'on' : '', scrollFlip: () => { this.setState({ scroll: !s.scroll }); this.toastShow(s.scroll ? 'Pages' : 'Scrolling'); },
      volC: s.vol === false ? '' : 'on', volFlip: () => this.setState({ vol: s.vol === false }),
      refreshName: ['Every page', 'Every 5 pages', 'Never'][s.rf || 1], refreshNext: () => this.setState({ rf: ((s.rf || 1) + 1) % 3 }),
      selOn: !!sel, mk: { y: mark('y'), gr: mark('gr'), p: mark('p'), bl: mark('bl') },
      noteSel: this.toastH('Note added', { sel: null }), cardSel: this.toastH('Card added to Reading', { sel: null }), copySel: this.toastH('Copied', { sel: null }),
      askSel: this.toastH('Ask AI opens with the selection', { sel: null }), selMore: this.toastH('Look up, Translate, Search the web, Share', { sel: null }),
      inkM: !!s.inkM, inkC: s.inkM ? 'on' : '', inkFlip: () => this.setState({ inkM: !s.inkM, ov: null }),
      listen: !!s.listen, listenOn: () => this.setState({ listen: true, ov: null }), listenOff: () => this.setState({ listen: false }),
      makeCards: this.toastH('4 cards drafted from your highlights · AI'), bookInfo: this.toastH('The Overstory · 502 pages · ePub 3'),
      exportMd: () => this.setState({ ov: null, pick: 'create' }), pickBook: () => this.setState({ ov: null, pick: 'open', st: null }),
      pickDone: () => { const k = this.state.pick; this.setState({ pick: null, st: k === 'open' ? 'Reading' : this.state.st }); this.toastShow(k === 'open' ? 'Opened “Walden.epub”' : 'Saved to Files › Inkstead'); },
      st: { drm: stId === 'drm', bad: stId === 'bad', opening: stId === 'opening' }, stClear: () => this.setState({ st: 'Reading' }),
    });
  }
}

const KEYS = [['Reading', [['Next page', 'Space'], ['Previous page', 'Shift+Space'], ['Next page', 'Volume down'], ['Search in book', 'Ctrl+F'], ['Bookmark', 'Ctrl+D']]], ['Display', [['Larger text', 'Ctrl+='], ['Smaller text', 'Ctrl+-'], ['Show or hide controls', 'Esc']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  R.board({ dev, area: 'ePub', body: body(dev), overlays: overlays(dev), logic: R.classSrc(EpubAndroid), state: { dev, sp: 0, th: 'light', dock: 'bottom', inkM: dev === 'tablet' },
    states: ['Reading', 'Opening', 'Protected book', 'Cannot open'], extraCss: CSS, ink: true, tray: true, back: 'Library', keys: KEYS,
    picker: { kind: 'epub', filter: 'Books (ePub)' }, pickerCreate: { kind: 'epub', filter: 'Markdown', fileName: 'The Overstory — highlights.md' },
    share: { title: 'The Overstory', sub: 'Highlight · page 205', icon: 'menu_book' } });
}
R.cover('ePub', [
  { capability: 'ePub ink notes with the same tray (fountain, highlighter, eraser, lasso; ePub colours)', core: 'ink, epub', board: 'ePub', state: 'Reading', how: 'Tablet: More › Ink notes in the margin › tray beside the text' },
  { capability: 'ePub reading: tap zones, chrome on tap, progress and time left', core: 'epub', board: 'ePub', state: 'Reading', how: 'Tap edges to turn, middle to hide controls' },
  { capability: 'Text and display: theme, size, font, spacing, justify, scroll', core: 'epub', board: 'ePub', state: 'Reading', how: 'Top bar › Text and display' },
  { capability: 'Hardware page keys: volume keys, BOOX page keys, e-ink refresh interval', core: 'epub (Android shell)', board: 'ePub', state: 'Reading', how: 'Text and display › Volume keys turn pages; Full refresh every' },
  { capability: 'Contents, search in book, bookmarks, highlights and notes, export as Markdown', core: 'epub', board: 'ePub', state: 'Reading', how: 'Top bar; phone progress tools' },
  { capability: 'Selection: highlight colours, note, flashcard, copy, Ask AI', core: 'epub', board: 'ePub', state: 'Reading', how: 'Tap a sentence' },
  { capability: 'Listen (AI voice) and cards from highlights', core: 'ai, speech', board: 'ePub', state: 'Reading', how: 'More › AI' },
  { capability: 'Protected (DRM), damaged and opening states', core: 'epub', board: 'ePub', state: 'Protected book / Cannot open / Opening', how: 'screen prop' },
  { capability: 'Open an ePub through the system picker', core: 'library (import)', board: 'ePub', state: 'Reading', how: 'More › Open another book…' },
]);
