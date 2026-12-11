// SPDX-License-Identifier: GPL-3.0-or-later
// Markdown on Android. The same notes as the Apple board (Thesis outline, Sourdough ratios) rendered by the same
// document renderer, in Live, Source and Reading views. Android chrome: top app bar with the note switcher, open
// notes as tabs on tablets, a formatting bar docked above the keyboard, the slash menu for blocks, task lists, wiki
// links with a preview, a handwriting block with the pen tray, note info (properties, tags, linked and unlinked
// mentions), version history, find and replace, export through the system picker (Markdown, PDF, HTML), Share, a
// note changed by another app in the library folder (Keep both, Use this version, Compare), a locked note, ChromeOS
// Ctrl shortcuts and the right-click menu.
'use strict';
const R = require('../../kit-extra/read');
const { S, when } = R;
const A = R.apple('read/markdown');
const D = A.D;

const DOC = (id, dev) => {
  const ad = dev === 'phone' ? 'iphone' : 'ipad';
  return `${when('v.live', A.renderDoc(id, 'live', ad))}${when('v.source', `<div class="md-src">${A.renderDoc(id, 'source', ad)}</div>`)}${when('v.read', `<div class="md-read">${A.renderDoc(id, 'read', ad)}</div>`)}`;
};

function fmtBar(dev) {
  const b = (icon, label, k) => S.ib(icon, label, { onClick: k ? `fmtFlip.${k}` : 'noop', cls: k ? `{{ fmtC.${k} }}` : '' });
  return `<div class="mk-fbar m-a-rise {{ fbarCls }}" role="toolbar" aria-label="Formatting" style="{{ fbarStyle }}">${b('format_bold', 'Bold', 'b')}${b('format_italic', 'Italic', 'i')}${b('strikethrough_s', 'Strikethrough', 's')}${b('ink_highlighter', 'Highlight', 'hl')}${b('code', 'Code', 'c')}<span class="mk-sep"></span>${S.ib('format_list_bulleted', 'List', { onClick: 'noop' })}${S.ib('checklist', 'Task', { onClick: 'noop' })}${S.ib('add_link', 'Link to a note', { onClick: 'openLink' })}${S.ib('add_box', 'Insert block', { onClick: 'openSlash' })}${dev === 'phone' ? '' : `${S.ib('format_h1', 'Heading', { onClick: 'noop', cls: 'mk-x' })}${S.ib('format_quote', 'Quote', { onClick: 'noop', cls: 'mk-x' })}${S.ib('table', 'Table', { onClick: 'noop', cls: 'mk-x' })}`}<span style="flex:1"></span>${S.ib('keyboard_hide', 'Hide keyboard', { onClick: 'fmtOff' })}</div>`;
}

function body(dev) {
  const phone = dev === 'phone';
  const inset = R.NAV_INSET[dev];
  const tabs = phone ? '' : `<div class="mk-tabs" role="tablist">${[['thesis', 'Thesis outline'], ['sour', 'Sourdough ratios']].map(([k, t]) => `<button class="mk-tab {{ dc.${k} }}" role="tab" onClick="{{ pick.${k} }}">${S.ms('description', 18)}<span>${t}</span>${S.ms('close', 16)}</button>`).join('')}${S.ib('add', 'New note', { onClick: 'newNote' })}</div>`;
  const bar = S.topBar({ nav: phone ? { label: 'Back', onClick: 'backLib' } : null, title: '{{ docTitle }}', sub: '{{ docSub }} · {{ viewLabel }}', onTitle: 'openSwitch',
    actions: [{ icon: 'chrome_reader_mode', label: 'View: Live, Source or Reading', onClick: 'openView' }, { icon: 'info', label: 'Note info', onClick: 'openInfo' }].concat(phone ? [] : [{ icon: 'share', label: 'Share', onClick: 'openShare' }]).concat([{ icon: 'more_vert', label: 'More', onClick: 'openMore' }]) });
  const conflict = when('st.outside', `<div class="mk-banner" role="status">${S.ms('sync_problem', 22)}<div><b>Changed in another app</b><small>Markor changed this file in the library folder 2 minutes ago. Your edits here are kept.</small></div><div class="mk-bb">${S.btn('Compare', { kind: 'text', size: 's', onClick: 'compare' })}${S.btn('Keep both', { kind: 'tonal', size: 's', onClick: 'keepBoth' })}</div></div>`);
  const col = `<div class="mk-scroll" style="{{ colStyle }}" onContextMenu="{{ openCtx }}"><div class="mk-col md-col ph {{ findCls }}">${conflict}${when('docIs.thesis', DOC('thesis', dev))}${when('docIs.sour', DOC('sour', dev))}</div></div>`;
  const main = `<div class="mk-main" style="{{ mainInset }}">${bar}${tabs}${col}
${when('fmtOn', fmtBar(dev))}${when('fmtOff2', `<button class="m-fab mk-edit" aria-label="Edit" onClick="{{ fmtOnH }}">${S.ms('edit', 24)}</button>`, true)}
${when('findOn', `<div class="mk-find m-a-rise" role="search">${S.searchBar({ query: 'drift', trailing: [{ icon: 'keyboard_arrow_up', label: 'Previous' }, { icon: 'keyboard_arrow_down', label: 'Next' }, { icon: 'find_replace', label: 'Replace', onClick: 'replace' }, { icon: 'close', label: 'Close find', onClick: 'findOff' }] })}<span class="m-labelM m-v mk-cnt">2 of 3</span></div>`)}
${when('infoPanel', `<div class="mk-side">${info(dev)}</div>`)}</div>`;
  return `${S.statusBar(phone)}${when('navShown', R.nav(dev, 'notes'), true)}${main}
${when('st.locked', `<div class="mk-over" style="${inset}">${R.stateView({ icon: 'lock', title: 'Letters to Lena is locked', text: 'Unlock with your fingerprint, face or screen lock. The key stays in Android Keystore on this device.', actions: [{ label: 'Unlock', icon: 'fingerprint', onClick: 'unlock' }, { label: 'Back to notes', kind: 'text', onClick: 'backLib' }] })}</div>`)}
${when('st.empty', `<div class="mk-over" style="${inset}">${R.stateView({ icon: 'edit_note', title: 'Untitled', text: 'Start typing. Type / for blocks: table, math, code, diagram, handwriting.', actions: [{ label: 'Start writing', icon: 'edit', onClick: 'stClear' }, { label: 'Use a template', kind: 'text', onClick: 'openSlash' }] })}</div>`)}
${when('st.bad', `<div class="mk-over" style="${inset}">${R.stateView({ icon: 'error', title: '“Recipes.md” can\'t be read', text: 'The file is not valid UTF-8 text. Open it as plain text to rescue what is there; the original file is not changed.', actions: [{ label: 'Open as plain text', onClick: 'stClear' }, { label: 'Back to notes', kind: 'text', onClick: 'backLib' }] })}</div>`)}
${phone ? '<div class="m-gh"></div>' : ''}`;
}

function info(dev) {
  const m = D.meta.thesis;
  return `<div class="mk-info"><div class="sd-row" style="padding:6px 4px 10px"><b class="m-titleM">Note info</b><span style="flex:1"></span>${S.ib('close', 'Close', { onClick: 'closeInfo' })}</div>
${S.tabs([{ label: 'Info', on: 'ptC.info', onClick: 'ptSet.info' }, { label: 'Links', on: 'ptC.links', onClick: 'ptSet.links' }, { label: 'Versions', on: 'ptC.ver', onClick: 'ptSet.ver' }], { kind: 'secondary' })}
${when('ptIs.info', `<div class="mk-props">${m.props.map((p) => `<div class="mk-prop"><small>${p.k}</small><span>${p.v}</span></div>`).join('')}<div class="mk-prop"><small>tags</small><span>${m.tags.map((t) => `<span class="mk-tg no-tr" translate="no">${t}</span>`).join(' ')}</span></div><div class="mk-prop"><small>words</small><span class="no-tr" translate="no">${m.words}</span></div><div class="mk-prop"><small>file</small><span class="no-tr" translate="no" dir="ltr">Thesis/Thesis outline.md</span></div></div>${S.btn('Add property', { kind: 'text', icon: 'add', size: 's', onClick: 'propAdd' })}`)}
${when('ptIs.links', `<div class="m-titleS mk-h">Linked mentions</div>${S.list(m.linked.map((l) => ({ icon: l.kind === 'Recording' ? 'graphic_eq' : l.kind === 'Whiteboard' ? 'dashboard' : 'stylus', title: l.title, sub: l.sub })))}<div class="m-titleS mk-h">Unlinked mentions</div>${S.list(m.unlinked.slice(0, 2).map((l) => ({ icon: 'link_off', title: l.title, sub: l.sub, trail: S.btn('Link', { kind: 'text', size: 's', onClick: 'linkIt' }) })))}`)}
${when('ptIs.ver', `${S.list(D.versions.map((v) => ({ icon: v.rc === 'out' ? 'sync_alt' : v.rc === 'big' ? 'bookmark' : 'history', title: v.name || v.day, sub: `${v.reason} · ${v.dev.replace('This iPad', 'This tablet').replace("Sam's iPhone", "Sam's phone")} · ${v.words}`, onClick: 'verPick' })))}${S.btn('Restore this version', { kind: 'tonal', icon: 'restore', onClick: 'restore' })}`)}</div>`;
}

function overlays(dev) {
  const views = S.menu([{ label: 'Live', icon: 'edit_note', onClick: 'vSet.live', on: 'vC.live' }, { label: 'Source', icon: 'code', onClick: 'vSet.source', on: 'vC.source' }, { label: 'Reading', icon: 'chrome_reader_mode', onClick: 'vSet.read', on: 'vC.read' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:110px;top:92px;z-index:45;width:220px' });
  const more = S.menu([{ label: 'Find and replace', icon: 'find_replace', key: 'Ctrl+F', onClick: 'findOnH' }, { label: 'Export…', icon: 'file_save', onClick: 'openExp' }, { label: 'Share', icon: 'share', onClick: 'openShare' }, { label: 'Open the folder in Files', icon: 'folder_open', onClick: 'openTree' }, { label: 'Move to…', icon: 'drive_file_move', onClick: 'moveTo' }, { label: 'Pin', icon: 'push_pin', onClick: 'pin' }, { gap: true }, { head: 'AI · turn off in Settings' }, { label: 'Summarise', icon: 'auto_awesome', onClick: 'aiSum' }, { label: 'Make flashcards', icon: 'style', onClick: 'aiCards' }, { gap: true }, { label: 'Lock note', icon: 'lock', onClick: 'lockIt' }, { label: 'Delete', icon: 'delete', danger: true, onClick: 'delNote' }], { cls: 'm-a-pop', style: 'position:absolute;inset-inline-end:12px;top:92px;z-index:45;width:280px' });
  const slash = R.sheet(dev, { title: 'Insert a block', onDismiss: 'closeOv', w: 360, body: `<div style="padding:0 12px 16px">${S.list(D.slash.map(([k, t]) => ({ icon: { ink: 'stylus', table: 'table', callout: 'info', math: 'function', code: 'code', mermaid: 'account_tree', cols: 'view_column_2', cols3: 'view_week', embed: 'note_stack', tpl: 'file_copy', more: 'more_horiz' }[k] || 'add', title: t, onClick: 'slashPick' })))}</div>` });
  const link = R.sheet(dev, { title: 'Link to a note', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.searchBar({ query: 'lab', trailing: [] })}<div style="height:8px"></div>${S.list(D.links.slice(0, 5).map(([k, t]) => ({ icon: k === 'lab' ? 'graphic_eq' : k === 'ch3' ? 'picture_as_pdf' : k === 'plan' ? 'dashboard' : 'description', title: t, onClick: 'linkPick' })))}</div>` });
  const exp = R.sheet(dev, { title: 'Export', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 18px"><div class="m-chips" style="margin-bottom:12px">${['Markdown', 'PDF', 'HTML'].map((t, i) => S.chip(t, { on: `exC.e${i}`, onClick: `exSet.e${i}` })).join('')}</div>${S.list([{ title: 'Include handwriting as images', toggle: true }, { title: 'Keep wiki links', toggle: true }])}<div class="sd-hb">${S.btn('Save to Files', { icon: 'folder_open', onClick: 'exportGo' })}${S.btn('Share', { kind: 'tonal', icon: 'share', onClick: 'openShare' })}</div></div>` });
  const sw = R.sheet(dev, { title: 'Switch note', onDismiss: 'closeOv', w: 380, body: `<div style="padding:0 16px 16px">${S.searchBar({ placeholder: 'Search notes', trailing: [] })}<div style="height:8px"></div>${S.list([{ icon: 'description', title: 'Thesis outline', sub: 'Thesis', onClick: 'pick.thesis', on: 'dc.thesis' }, { icon: 'description', title: 'Sourdough ratios', sub: 'Recipes', onClick: 'pick.sour', on: 'dc.sour' }])}</div>` });
  const pv = `<div class="m-scrim m-a-fade" onClick="{{ closeOv }}"></div><div class="rd-center"><div class="m-dlg m-a-pop mk-pv"><div class="sd-row">${S.ms('graphic_eq', 22)}<b class="m-titleM">Lab meeting 3 Dec</b></div><p class="m-bodyM">Recording · 42:18 · Thesis. “Drift is thermal, from the mount. Put the efficiency spread in the Thesis outline as chapter 4.”</p><div class="acts">${S.btn('Close', { kind: 'text', onClick: 'closeOv' })}${S.btn('Open', { kind: 'text', onClick: 'pvOpen' })}</div></div></div>`;
  const cmp = `<div class="m-scrim m-a-fade" onClick="{{ closeOv }}"></div><div class="rd-center"><div class="m-dlg m-a-pop mk-cmp"><h2>Compare versions</h2><div class="mk-diff"><div><small>This tablet</small><p>Re-run the drift test with the <ins>new mount</ins> on Thursday.</p></div><div><small>Markor · library folder</small><p>Re-run the drift test <del>with the new mount</del> on Thursday and Friday.</p></div></div><div class="acts">${S.btn('Keep both', { kind: 'text', onClick: 'keepBoth' })}${S.btn('Use this version', { kind: 'text', onClick: 'useMine' })}</div></div></div>`;
  const inPhoneInfo = dev === 'phone' ? when('ovIs.info', R.sheet(dev, { title: 'Note info', onDismiss: 'closeOv', body: `<div style="padding:0 12px 16px">${info(dev).replace(/<div class="sd-row" style="padding:6px 4px 10px">.*?<\/div>\n/, '')}</div>` })) : '';
  return `${when('ovIs.views', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${views}`)}${when('ovIs.more', `<div class="rd-ctx-scrim" onClick="{{ closeOv }}"></div>${more}`)}${when('ovIs.slash', slash)}${when('ovIs.link', link)}${when('ovIs.exp', exp)}${when('ovIs.sw', sw)}${when('ovIs.pv', pv)}${when('ovIs.cmp', cmp)}${inPhoneInfo}
${R.ctxMenu([{ label: 'Cut', icon: 'content_cut', key: 'Ctrl+X', onClick: 'ctxDone' }, { label: 'Copy', icon: 'content_copy', key: 'Ctrl+C', onClick: 'ctxDone' }, { label: 'Paste', icon: 'content_paste', key: 'Ctrl+V', onClick: 'ctxDone' }, { gap: true }, { label: 'Link to a note', icon: 'add_link', key: 'Ctrl+K', onClick: 'openLink' }, { label: 'Insert a block', icon: 'add_box', key: '/', onClick: 'openSlash' }], 'inset-inline-start:42%;top:34%')}`;
}

const CSS = A.CSS + `
/* checklist strike (motion pass): the line grows from the reading start, so from the right in Arabic */
.md-tasks li span:dir(rtl){background-position:100% 55%}
.an[data-motion=reduced] .md-tasks li span{transition:color 150ms,background-size 0ms}
.mk-main{position:absolute;display:flex;flex-direction:column;overflow:hidden;--md-font:system-ui,sans-serif;--md-fs:16px}
.rd[data-dev=tablet] .mk-main,.rd[data-dev=tabletP] .mk-main{--md-fs:17px}
.rd[data-fs="130"] .mk-main{--md-fs:21px}.rd[data-fs="200"] .mk-main{--md-fs:32px}
.rd .md-h1,.rd .md-h2,.rd .md-gut{font-family:inherit}
.mk-tabs{display:flex;align-items:center;gap:6px;padding:0 16px 6px;border-bottom:1px solid var(--m-olv)}
.mk-tab{display:flex;align-items:center;gap:6px;height:36px;padding:0 10px 0 12px;border:0;border-radius:18px;background:none;color:var(--m-onv);font:500 14px/20px system-ui,sans-serif;cursor:pointer}
.mk-tab.on{background:var(--m-sc);color:var(--m-on)}
.mk-scroll{position:relative;flex:1;overflow:auto;scrollbar-width:none}
/* The H1/H2 gutter sits to the left of the (left to right) note column; in Arabic the info panel is on that side too,
   so the column keeps 36 dp more room from it. */
.lm[dir=rtl] .mk-scroll[style*="340px"]{padding-inline-end:376px !important}
.mk-col{position:relative;max-width:720px;margin:0 auto;padding:8px 20px 160px}
.rd[data-dev=phone] .mk-col{padding:4px 18px 160px}
.mk-fbar{position:absolute;inset-inline:0;bottom:0;z-index:20;display:flex;align-items:center;gap:2px;padding:6px 8px 26px;background:var(--m-s2);border-top:1px solid var(--m-olv);overflow:hidden}
.rd[data-dev=tablet] .mk-fbar,.rd[data-dev=tabletP] .mk-fbar{inset-inline:24px;bottom:20px;padding:6px 8px;border-radius:28px;border:0;box-shadow:0 6px 20px rgba(10,14,30,.18)}
.mk-fbar.narrow .mk-x{display:none}
.mk-info .m-li small{unicode-bidi:plaintext}
.mk-fbar .m-ib.on{background:var(--m-sc);color:var(--m-p)}
.mk-sep{width:1px;height:24px;background:var(--m-olv);margin:0 4px}
.mk-edit{position:absolute;inset-inline-end:16px;bottom:24px;z-index:12}
.rd[data-dev=phone] .mk-edit{bottom:24px}
.mk-find{position:absolute;inset-inline:12px;top:76px;z-index:22;display:flex;align-items:center;gap:8px;background:var(--m-s);padding:4px;border-radius:32px}
.mk-find>:first-child{flex:1}.mk-cnt{white-space:nowrap;padding-inline-end:8px}
.mk-side{position:absolute;inset-block:64px 0;inset-inline-end:0;width:340px;background:var(--m-s1);border-inline-start:1px solid var(--m-olv);overflow:auto;z-index:16}
/* tablet motion: the pane slides in from its end edge with the standard token (mirrored in RTL); remove animations: fade */
.an .mk-side{animation:mk-sidein 350ms cubic-bezier(.05,.7,.1,1) backwards}
@keyframes mk-sidein{from{transform:translateX(100%)}}
.lm[dir=rtl] .mk-side{animation-name:mk-sideinr}
@keyframes mk-sideinr{from{transform:translateX(-100%)}}
.an[data-motion=reduced] .mk-side{animation:m-fade 150ms linear backwards}
.an[data-eink=on] .mk-side{animation:none}
.mk-info{padding:8px 16px 24px}
.mk-props{display:flex;flex-direction:column;gap:2px;margin:12px 0 6px}
.mk-prop{display:flex;gap:12px;padding:8px 4px;border-bottom:1px solid var(--m-olv);font-size:14px}.mk-prop small{min-width:86px;color:var(--m-onv);font-size:13px}
.mk-tg{display:inline-block;padding:1px 8px;border-radius:8px;background:var(--m-sc);font-size:13px}
.mk-h{margin:16px 4px 6px}
.mk-banner{display:flex;align-items:flex-start;gap:12px;margin:6px 0 14px;padding:12px 14px;border-radius:20px;background:var(--m-tc);color:var(--m-ontc);font-size:14px;line-height:20px;flex-wrap:wrap}
.mk-banner b{display:block}.mk-banner small{display:block;font-size:13px;line-height:18px}.mk-banner>div:nth-child(2){flex:1;min-width:200px}
.mk-bb{display:flex;gap:8px;margin-inline-start:auto}
.mk-over{position:absolute;z-index:6}
.mk-pv{max-width:380px}.mk-pv p{margin:10px 0 0}
.mk-cmp{max-width:560px}.mk-diff{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin-top:10px}.mk-diff>div{padding:10px 12px;border-radius:14px;background:var(--m-s2);font-size:14px;line-height:20px}.mk-diff small{color:var(--m-onv)}.mk-diff ins{background:color-mix(in srgb,var(--m-p) 22%,transparent);text-decoration:none}.mk-diff del{color:var(--m-err)}
.rd[data-dev=phone] .mk-diff{grid-template-columns:1fr}
.sd-row{display:flex;align-items:center;gap:8px}.sd-hb{display:flex;gap:10px;flex-wrap:wrap;margin-top:14px}
.lm[data-eink=on] .mk-fbar,.lm[data-eink=on] .mk-banner{background:#fff;color:#000;border:2px solid #000;box-shadow:none}
`;

class MarkdownAndroid {
  get OVS() { return ['views', 'more', 'slash', 'link', 'exp', 'sw', 'pv', 'cmp', 'info']; }
  get BACK_TO() { return 'Thesis'; }
  vals(b) {
    const s = this.state; const dev = s.dev; const st = this.rdState; const doc = s.doc || 'thesis'; const v = s.view || 'live';
    const tasks = s.tasks || { t0: true, t1: false, t2: false, t3: false, s0: true, s1: true, s2: false, s3: false, s4: false };
    const tk = {}, tkx = {}, tkFlip = {};
    Object.keys(tasks).forEach((id) => { tk[id] = tasks[id] ? 'done' : ''; tkx[id] = tasks[id] ? 'x' : ' '; tkFlip[id] = () => this.setState({ tasks: Object.assign({}, tasks, { [id]: !tasks[id] }) }); });
    const wl = {}; [['lab_meeting_3_dec', 'lab'], ['reading_list', 'read'], ['thesis_plan', 'plan'], ['carnot_heat_engine', 'doc:web'], ['thesis_outline', 'doc:thesis'], ['ch_3_kinetic_theory_pdf', 'ch3']].forEach(([k, t]) => { wl[k] = t.indexOf('doc:') === 0 ? () => this.setState({ doc: t.slice(4) === 'thesis' ? 'thesis' : doc }) : () => this.setState({ ov: 'pv' }); });
    const fmt = s.fmt || {}; const fmtFlip = {}, fmtC = {};
    ['b', 'i', 's', 'hl', 'c'].forEach((k) => { fmtFlip[k] = () => this.setState({ fmt: Object.assign({}, fmt, { [k]: !fmt[k] }) }); fmtC[k] = fmt[k] ? 'on' : ''; });
    const pt = s.pt || 'info'; const side = !!s.info && dev !== 'phone';
    const insets = { phone: 'inset-block:32px 0;inset-inline:0', tablet: 'inset-block:32px 0;inset-inline:296px 0', tabletP: 'inset-block:32px 0;inset-inline:96px 0' };
    const ex = s.ex || 0;
    return Object.assign(this.rdVals(), {
      blk: this.inkVals('blk'), blk2: this.inkVals('blk2'), tk, tkx, tkFlip, wl, openProps: () => this.setState(dev === 'phone' ? { ov: 'info', pt: 'info' } : { info: true, pt: 'info' }),
      docIs: { thesis: doc === 'thesis', sour: doc === 'sour' }, dc: { thesis: doc === 'thesis' ? 'on' : '', sour: doc === 'sour' ? 'on' : '' },
      pick: { thesis: () => this.setState({ doc: 'thesis', ov: null }), sour: () => this.setState({ doc: 'sour', ov: null }) },
      docTitle: doc === 'thesis' ? 'Thesis outline' : 'Sourdough ratios', docSub: doc === 'thesis' ? 'Thesis' : 'Recipes',
      v: { live: v === 'live', source: v === 'source', read: v === 'read' }, vC: this.cls(['live', 'source', 'read'], v),
      vSet: { live: this.on({ view: 'live', ov: null }), source: this.on({ view: 'source', ov: null }), read: this.on({ view: 'read', ov: null, fmtOn: false }) },
      viewLabel: { live: 'Live', source: 'Source', read: 'Reading' }[v],
      navShown: dev !== 'phone', mainInset: insets[dev], colStyle: side ? 'padding-inline-end:340px' : '', fbarStyle: side ? 'inset-inline-end:364px' : '', fbarCls: side ? 'narrow' : '',
      fmtOn: !!s.fmtOn && v !== 'read', fmtOff2: !s.fmtOn && v !== 'read', fmtOnH: this.on({ fmtOn: true }), fmtOff: this.on({ fmtOn: false }), fmt, fmtFlip, fmtC, noop: () => {},
      findOn: !!s.find, findOnH: this.on({ find: true, ov: null }), findOff: this.on({ find: false }), findCls: s.find ? 'finding' : '', replace: this.toastH('Replaced 1 of 3'),
      infoPanel: side, closeInfo: this.on({ info: false }), ptIs: { info: pt === 'info', links: pt === 'links', ver: pt === 'ver' }, ptC: this.cls(['info', 'links', 'ver'], pt),
      ptSet: { info: this.on({ pt: 'info' }), links: this.on({ pt: 'links' }), ver: this.on({ pt: 'ver' }) },
      openInfo: () => this.setState(dev === 'phone' ? { ov: 'info' } : { info: !s.info }), openView: this.open('views'), openMore: this.open('more'), openSlash: this.open('slash'), openLink: this.open('link'), openExp: this.open('exp'), openSwitch: this.open('sw'),
      exC: this.cls(['e0', 'e1', 'e2'], 'e' + ex), exSet: { e0: this.on({ ex: 0 }), e1: this.on({ ex: 1 }), e2: this.on({ ex: 2 }) },
      exportGo: () => this.setState({ ov: null, pick: 'create' }), openTree: () => this.setState({ ov: null, pick: 'tree' }),
      pickDone: () => { const k = this.state.pick; this.setState({ pick: null }); this.toastShow(k === 'tree' ? 'Library folder: Documents › Notes' : 'Saved to Files › Documents'); },
      slashPick: this.toastH('Table inserted'), linkPick: this.toastH('Linked [[Lab meeting 3 Dec]]'), pvOpen: this.toastH('Opening Lab meeting 3 Dec'),
      propAdd: this.toastH('Property “reader” added'), linkIt: this.toastH('Linked “Reading list”'), verPick: () => {}, restore: this.toastH('Restored; the current text is kept as a version'),
      moveTo: this.toastH('Moved to Thesis'), pin: this.toastH('Pinned'), aiSum: this.toastH('Summary drafted · AI'), aiCards: this.toastH('6 card drafts · AI'), lockIt: this.toastH('Note locked'), delNote: this.toastH('Moved to Recently deleted'),
      newNote: this.toastH('New note'), backLib: this.toastH('Back to Thesis'), ctxDone: () => this.setState({ ctx: false }),
      compare: this.open('cmp'), keepBoth: this.toastH('Kept both: “Thesis outline (Markor).md” added', { st: 'Note' }), useMine: this.toastH('Using this version; the other is in Versions', { st: 'Note' }),
      unlock: () => this.setState({ st: 'Note' }), stClear: () => this.setState({ st: 'Note' }),
      st: { outside: st === 'Changed in another app', locked: st === 'Locked note', empty: st === 'Empty note', bad: st === 'Cannot open' },
    });
  }
}

const KEYS = [['Writing', [['Bold', 'Ctrl+B'], ['Italic', 'Ctrl+I'], ['Link to a note', 'Ctrl+K'], ['Insert a block', '/'], ['Task', 'Ctrl+Enter']]], ['Note', [['Find and replace', 'Ctrl+F'], ['Switch view', 'Ctrl+E'], ['Switch note', 'Ctrl+O'], ['New note', 'Ctrl+N']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
for (const dev of ['phone', 'tablet', 'tabletP']) {
  R.board({ dev, area: 'Markdown', body: body(dev), overlays: overlays(dev), logic: R.classSrc(MarkdownAndroid),
    state: { dev, doc: 'thesis', view: 'live', fmtOn: dev !== 'phone', info: dev === 'tablet', pt: 'links' }, states: ['Note', 'Changed in another app', 'Empty note', 'Locked note', 'Cannot open'],
    extraCss: CSS, ink: true, back: 'Thesis', keys: KEYS,
    picker: { kind: 'md', filter: 'Text (Markdown)' }, pickerCreate: { kind: 'md', filter: 'Markdown', fileName: 'Thesis outline.md' },
    share: { title: 'Thesis outline.md', sub: 'Note · Markdown', icon: 'description' } });
}
R.cover('Markdown', [
  { capability: 'Markdown editing: Live, Source and Reading views (comrak)', core: 'markdown', board: 'Markdown', state: 'Note', how: 'View menu in the top bar' },
  { capability: 'Formatting, headings, lists, quotes, code, tables', core: 'markdown', board: 'Markdown', state: 'Note', how: 'Formatting bar above the keyboard; Ctrl+B/I/K' },
  { capability: 'Task lists that toggle in the file', core: 'markdown', board: 'Markdown', state: 'Note', how: 'Tap a checkbox; Source shows [x]' },
  { capability: 'Blocks: handwriting, math, code, Mermaid diagram, callout, columns, embed, template', core: 'markdown, ink, math', board: 'Markdown', state: 'Note', how: 'Insert a block sheet (/)' },
  { capability: 'Handwriting block inside a note: draw in place, background, height', core: 'inkblock, ink', board: 'Markdown', state: 'Note', how: 'Cycle sketch block; draw with stylus' },
  { capability: 'Wiki links, link picker, link preview', core: 'links', board: 'Markdown', state: 'Note', how: 'Tap [[Lab meeting 3 Dec]]; Link to a note sheet' },
  { capability: 'Properties (front matter) and tags', core: 'markdown (frontmatter)', board: 'Markdown', state: 'Note', how: 'Note info › Info' },
  { capability: 'Linked and unlinked mentions (backlinks)', core: 'links', board: 'Markdown', state: 'Note', how: 'Note info › Links' },
  { capability: 'Version history, named versions, restore', core: 'versions', board: 'Markdown', state: 'Note', how: 'Note info › Versions' },
  { capability: 'File changed outside the app: keep both, compare, use this version', core: 'library (watcher), versions', board: 'Markdown', state: 'Changed in another app', how: 'Banner › Compare / Keep both' },
  { capability: 'Find and replace in a note', core: 'search', board: 'Markdown', state: 'Note', how: 'More › Find and replace; Ctrl+F' },
  { capability: 'Export Markdown / PDF / HTML', core: 'export', board: 'Markdown', state: 'Note', how: 'More › Export › Save to Files (system picker)' },
  { capability: 'Library folder chosen through the system folder picker', core: 'library', board: 'Markdown', state: 'Note', how: 'More › Open the folder in Files (OPEN_DOCUMENT_TREE)' },
  { capability: 'Locked note (key in Android Keystore)', core: 'crypto, SecretStore', board: 'Markdown', state: 'Locked note', how: 'Screen prop Locked note › Unlock' },
  { capability: 'Not readable file, open as plain text', core: 'markdown', board: 'Markdown', state: 'Cannot open', how: 'Screen prop Cannot open' },
  { capability: 'AI summary and flashcard drafts from a note, labelled AI, can be turned off', core: 'ai', board: 'Markdown', state: 'Note', how: 'More › AI section' },
  { capability: 'Open notes as tabs (tablet), note switcher', core: 'library', board: 'Markdown', state: 'Note', how: 'Tabs under the top bar; tap the title' },
]);
