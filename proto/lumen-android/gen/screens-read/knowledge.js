// SPDX-License-Identifier: GPL-3.0-or-later
// Knowledge on Android: the local graph around a note (depth, filters, focus), linked and unlinked mentions, tags
// (nested, rename, merge, remove), daily notes (calendar, today's note, settings) and database views (table, board,
// cards, list; filter, sort, columns, group, new view, edit a cell). The data and the behaviour are the Apple
// board's (same graph, tags, days and Reading log); the graph canvas, calendar grid and database layouts are the
// shared Lumen drawings. Everything around them is Material 3: tabs, chips, lists, sheets, menus, dialogs.
'use strict';
const R = require('../../kit-extra/read');
const { S, when, each } = R;
const A = R.apple('read/knowledge');

// Apple logic reused as-is, with its vals() renamed and the phone checks pointed at the Android device names.
const APPLE_LOGIC = (() => {
  const src = A.KnowledgeLogic.toString().replace(/^class\s+\w+\s*\{/, '').replace(/\}\s*$/, '')
    .replace(/st\.dev === 'iphone'/g, "st.dev === 'phone'").replace(/this\.state\.dev === 'iphone'/g, "this.state.dev === 'phone'")
    .replace(/\n {2}vals\(\) \{/, '\n  kVals() {\n    this.D;').replace(/\n {2}componentWillUnmount\(\) \{/, '\n  kUnmount() {');
  return `\n  get D() { return this._D || (this._D = ${JSON.stringify(A.D)}); }\n  flags(list, cur) { const o = {}; list.forEach((k) => { o[k] = k === cur; }); return o; }\n${src}`;
})();

const swRow = (title, on, tg, sub) => ({ title, sub, toggle: `swC.${on}`, onToggle: tg });
const ONC = (k) => `{{ ${k} }}`;

function graphPane(dev, W, H) {
  return `<div class="kn-tools">${S.chip('{{ focusTitle }}', { kind: 'assist', icon: 'filter_center_focus', onClick: 'open.focus' })}${S.chip('{{ depthTxt }}', { kind: 'assist', icon: 'tune', onClick: 'open.gFilter' })}<span style="flex:1"></span><span class="m-labelM m-v">{{ gCount }}</span></div>
<div class="kn-graph m-card">${A.graphCanvas(W, H)}</div><div class="kn-leg m-labelM m-v">${[['note', 'Note'], ['notebook', 'Notebook'], ['file', 'File'], ['daily', 'Daily note'], ['missing', 'Missing']].map(([k, t]) => `<span><span class="kd k-${k}"></span>${t}</span>`).join('')}</div>`;
}
function focusPane() {
  return `<div class="m-card kn-focus"><span class="m-labelM m-v">Centre of the graph</span><b class="m-titleL">{{ focusTitle }}</b><span class="m-bodyM m-v">{{ focusWhere }}</span>
<div class="sd-hb">${S.btn('Open note', { kind: 'tonal', size: 's', icon: 'open_in_new', onClick: 'openNote' })}${S.btn('Search', { kind: 'text', size: 's', icon: 'search', onClick: 'openNote' })}</div></div>
<div class="m-titleS kn-h">Linked mentions · {{ linkedN }}</div>
${when('linkedNone', '<p class="m-bodyM m-v kn-none">No other note links here yet.</p>')}
<div class="kn-mens">${each('linked', 'l', `<div class="m-li kn-men"><span class="m-li-t" dir="auto"><b><span class="{{ l.cls }}"></span>{{ l.title }}</b><small>{{ l.sub }}</small><span class="kn-ctx" dir="auto">{{ l.pre }}<mark>{{ l.lk }}</mark>{{ l.post }}</span></span></div>`, 3)}</div>
<div class="sd-row kn-h"><span class="m-titleS">Unlinked mentions · {{ unlN }}</span><span style="flex:1"></span>${when('unlAny', S.btn('Link all', { kind: 'text', size: 's', onClick: 'linkAll' }))}</div>
<div class="kn-mens">${each('unl', 'u', `<div class="m-li kn-men"><span class="m-li-t" dir="auto"><b>{{ u.title }}</b><small>{{ u.sub }}</small><span class="kn-ctx" dir="auto">{{ u.pre }}<mark>{{ u.lk }}</mark>{{ u.post }}</span></span><button class="m-btn text s" onClick="{{ u.link }}"><span>Link</span></button></div>`, 2)}</div>`;
}
function tagsPane(dev) {
  return `<div class="m-list kn-tags">${each('tags', 't', `<div class="m-li kn-tag {{ t.cls }}" onClick="{{ t.pick }}"><span class="m-li-l">${S.ms('sell', 22)}</span><span class="m-li-t"><b>{{ t.short }}</b></span><span class="m-labelM m-v">{{ t.count }}</span>${dev === 'phone' ? '' : '<button class="m-ib" aria-label="Tag actions" onClick="{{ t.more }}"><span class="ms">more_vert</span></button>'}</div>`, 6)}</div>`;
}
function tagDetail() {
  return `<div class="sd-row" style="flex-wrap:wrap;gap:8px;margin:4px 0 12px">${S.chip('Show in graph', { kind: 'assist', icon: 'hub', onClick: 'tagInGraph' })}${S.chip('Rename', { kind: 'assist', icon: 'edit', onClick: 'renOpen' })}${S.chip('Merge', { kind: 'assist', icon: 'merge', onClick: 'mergeOpen' })}</div>
<div class="m-list">${each('tagItems', 'it', `<div class="m-li"><span class="m-li-l">${S.ms('description', 22)}</span><span class="m-li-t"><b>{{ it.title }}</b><small>{{ it.sub }}</small></span></div>`, 5)}</div>
${S.btn('Remove from all notes', { kind: 'text', icon: 'delete', onClick: 'rmOpen', cls: 'kn-danger' })}`;
}
function dayPane() {
  return `<div class="m-card kn-day"><div class="sd-row">${S.ib('chevron_left', 'Previous day', { onClick: 'prevDay', cls: 'flip' })}<b class="m-titleM" style="flex:1;text-align:center">{{ dayLabel }}</b>${S.ib('chevron_right', 'Next day', { onClick: 'nextDay', cls: 'flip' })}</div>
${when('dayHas', `${each('dnLines', 'l', `${when('l.isT', '<p class="kd-txt">{{ l.a }}<sc-if value="{{ l.hasLink }}" hint-placeholder-val="{{ false }}"><span class="kn-wl">{{ l.link }}</span></sc-if>{{ l.b }}</p>')}${when('l.isX', `<p class="kd-line">${S.ms('check_box', 20)}<s>{{ l.a }}</s></p>`)}${when('l.isO', `<p class="kd-line">${S.ms('check_box_outline_blank', 20)}{{ l.a }}</p>`)}`, 3)}${S.btn('Open note', { kind: 'tonal', size: 's', onClick: 'openNote' })}`)}
${when('dayEmpty', `<p class="m-bodyM m-v" style="text-align:center;margin:14px 0 8px">No daily note for this day.</p>${when('dayIsToday', `<div style="text-align:center">${S.btn('Create today’s note', { kind: 'tonal', size: 's', onClick: 'makeToday' })}</div>`)}${when('canMakeDay', `<div style="text-align:center">${S.btn('Create a note for this day', { kind: 'text', size: 's', onClick: 'makeDay' })}</div>`)}`)}</div>`;
}
function hero() {
  return `<div class="kn-hero"><span class="m-labelM">Today’s note</span><b class="m-headS">Tuesday 9 December</b>
${when('todayMissing', `<p class="m-bodyM">No note for today yet. It uses the Daily template and is saved in Journal › Daily.</p><div class="sd-hb">${S.btn('Create today’s note', { icon: 'add', onClick: 'makeToday' })}${S.btn('Calendar', { kind: 'tonal', icon: 'calendar_month', onClick: 'go.daily' })}</div>`, true)}
${when('todayMade', `<p class="m-bodyM">Today’s note is ready in Journal › Daily.</p><div class="sd-hb">${S.btn('Open', { icon: 'open_in_new', onClick: 'openNote' })}${S.btn('Calendar', { kind: 'tonal', icon: 'calendar_month', onClick: 'go.daily' })}</div>`)}</div>`;
}
function basePane(dev) {
  return `<div class="sd-row kn-bhead">${S.chip('{{ baseTitle }}', { kind: 'assist', icon: 'table_view', onClick: 'open.basePick' })}<span class="m-labelM m-v">{{ baseWhere }}</span></div>
<div class="kn-views">${each('views', 'v', '<button class="m-chip {{ v.cls }}" onClick="{{ v.pick }}"><span>{{ v.name }}</span></button>', 3)}${S.chip('New view', { kind: 'assist', icon: 'add', onClick: 'open.newView' })}</div>
<div class="sd-row kn-btools">${S.btn('Filter', { kind: 'tonal', size: 's', icon: 'filter_list', onClick: 'open.bFilter' })}${S.btn('{{ sortTxt }}', { kind: 'tonal', size: 's', icon: 'sort', onClick: 'open.bSort' })}${S.btn('Columns', { kind: 'tonal', size: 's', icon: 'view_column', onClick: 'open.bCols' })}<span style="flex:1"></span>${S.ib('more_vert', 'More', { onClick: 'open.bMore' })}</div>
<div class="kn-base">${A.baseLayouts(dev === 'phone' ? 'iphone' : 'ipad')}</div>`;
}

function body(dev) {
  const phone = dev === 'phone';
  if (phone) {
    const sub = (title, sub, inner, actions) => `<div class="kn-scr">${S.topBar({ nav: { label: 'Back', onClick: 'back' }, title, sub, actions: actions || [] })}<div class="kn-pad">${inner}</div></div>`;
    const hub = `<div class="kn-scr">${S.largeBar({ title: 'Knowledge', nav: { label: 'Back', onClick: 'backLib' }, actions: [{ icon: 'search', label: 'Search', onClick: 'openNote' }] })}<div class="kn-pad">${hero()}
<div class="m-titleS kn-h">Explore</div>${S.list([{ icon: 'hub', iconBg: '#1F5EFF', iconC: '#fff', title: 'Graph', sub: 'Around {{ focusTitle }}', onClick: 'go.graph', chevron: true }, { icon: 'link', iconBg: '#5E5CE6', iconC: '#fff', title: 'Linked and unlinked mentions', sub: '{{ linkedN }} linked · {{ unlN }} unlinked', onClick: 'go.mentions', chevron: true }, { icon: 'calendar_month', iconBg: '#5F7F5B', iconC: '#fff', title: 'Daily notes', sub: 'Calendar', onClick: 'go.daily', chevron: true }, { icon: 'sell', iconBg: '#C8642A', iconC: '#fff', title: 'Tags', sub: '#physics, #thesis and more', onClick: 'go.tags', chevron: true }])}
<div class="m-titleS kn-h">Database views</div>${S.list([{ icon: 'table_view', iconBg: '#2F6FDB', iconC: '#fff', title: 'Reading log', sub: 'Journal · 23 notes', onClick: 'go.reading', chevron: true }, { icon: 'table_view', iconBg: '#2F6FDB', iconC: '#fff', title: 'Thesis chapters', sub: 'Thesis › Chapters · 4 notes', onClick: 'go.chapters', chevron: true }])}<p class="m-bodyS m-v" style="margin:8px 4px 40px">Create one from New › New database view in any folder.</p></div></div>`;
    return `${S.statusBar(true)}<div class="kn-main" style="inset-block:32px 0;inset-inline:0">${when('is.hub', hub, true)}
${when('is.graph', sub('Graph', '{{ gCount }}', `${graphPane(dev, 372, 400)}<div style="height:12px"></div>${focusPane()}`))}
${when('is.mentions', sub('Mentions', '{{ focusTitle }}', focusPane()))}
${when('is.tags', sub('Tags', '', tagsPane(dev)))}
${when('is.tag', sub('{{ tagName }}', '{{ tagCount }}', tagDetail(), [{ icon: 'more_vert', label: 'Tag actions', onClick: 'tagMoreCur' }]))}
${when('is.daily', sub('Daily notes', '', `<div class="m-card kn-cal">${A.calendar()}</div>${dayPane()}`, [{ icon: 'settings', label: 'Daily note settings', onClick: 'open.dailySet' }]))}
${when('is.base', sub('{{ baseTitle }}', '{{ baseWhere }}', basePane(dev)))}</div><div class="m-gh"></div>`;
  }
  const tp = dev === 'tabletP';
  const W = tp ? 660 : 560, H = tp ? 560 : 600;
  const tabs = S.tabs([{ label: 'Graph', on: 'tabC.graph', onClick: 'setTab.graph' }, { label: 'Tags', on: 'tabC.tags', onClick: 'setTab.tags' }, { label: 'Daily notes', on: 'tabC.daily', onClick: 'setTab.daily' }, { label: 'Database views', on: 'tabC.base', onClick: 'setTab.base' }]);
  const graph = tp ? `<div class="kn-pad kn-scroll">${graphPane(dev, W, H)}<div style="height:14px"></div>${focusPane()}</div>`
    : `<div class="kn-split"><div class="kn-l">${graphPane(dev, W, H)}</div><div class="kn-r">${focusPane()}</div></div>`;
  const tags = `<div class="kn-split"><div class="kn-l kn-narrow">${tagsPane(dev)}</div><div class="kn-r kn-wide"><div class="kn-th"><b class="m-headS"><span data-roll="swap">{{ tagName }}</span></b><span class="m-bodyM m-v">{{ tagCount }}</span></div>${tagDetail()}</div></div>`;
  const daily = `<div class="kn-split"><div class="kn-l kn-half">${hero()}<div class="m-card kn-cal">${A.calendar()}</div></div><div class="kn-r kn-half">${dayPane()}<div class="sd-row" style="margin-top:12px">${S.btn('Daily note settings', { kind: 'text', icon: 'settings', onClick: 'open.dailySet' })}</div></div></div>`;
  const base = `<div class="kn-pad kn-scroll">${basePane(dev)}</div>`;
  // Tablet: the tab indicator slides (kit/motion.js .m-tabs) and the tab body fades through; a picked tag's name swaps in.
  const sw = (html) => html.replace(/^<div class="/, '<div data-mo-view="swap" class="');
  return `${S.statusBar(false)}${R.nav(dev, 'notes')}<div class="kn-main" style="${R.NAV_INSET[dev]}">${S.topBar({ title: 'Knowledge', sub: 'Links, tags, days and database views', actions: [{ icon: 'search', label: 'Search', onClick: 'openNote' }, { icon: 'more_vert', label: 'More', onClick: 'openMore' }] })}${tabs}
<div class="kn-body">${when('tabIs.graph', sw(graph), true)}${when('tabIs.tags', sw(tags))}${when('tabIs.daily', sw(daily))}${when('tabIs.base', sw(base))}</div></div>`;
}

function overlays(dev) {
  const sh = (title, inner, w) => R.sheet(dev, { title, onDismiss: 'close', w: w || 400, body: `<div style="padding:0 16px 18px">${inner}</div>` });
  const seg = (items) => S.bgroup(items.map(([label, on, click]) => ({ label, cls: ONC(on), onClick: click })), { connected: true });
  const gFilter = sh('Graph filters', `<div class="m-titleS kn-h">Depth</div>${seg([['1 step', 'depthC.1', 'setDepth.1'], ['2 steps', 'depthC.2', 'setDepth.2'], ['3 steps', 'depthC.3', 'setDepth.3']])}
<div class="m-titleS kn-h">Show</div>${S.list([swRow('Missing notes', 'fMissing', 'tgMissing', 'Links to notes that do not exist yet'), swRow('Daily notes', 'fDaily', 'tgDaily'), swRow('Notebooks and handwriting pages', 'fInk', 'tgInk'), swRow('PDFs and files', 'fFiles', 'tgFiles', 'Also recordings and scans')])}
<div class="m-titleS kn-h">Folder</div><div class="m-chips">${[['All folders', 'all'], ['Thesis', 'thesis'], ['Physics 201', 'physics'], ['Journal', 'journal']].map(([t, k]) => S.chip(t, { on: `fFolderC.${k}`, onClick: `setFolder.${k}` })).join('')}</div>
<div class="m-titleS kn-h">Tag</div><div class="m-chips">${[['Any tag', 'all'], ['#thesis', 'thesis'], ['#physics', 'physics']].map(([t, k]) => S.chip(t, { on: `fTagC.${k}`, onClick: `setFTag.${k}` })).join('')}</div>
<p class="m-bodyS m-v">Shows up to 300 notes. The graph is laid out on this device.</p><div class="sd-hb">${S.btn('Reset', { kind: 'text', onClick: 'gReset' })}${S.btn('Done', { onClick: 'close' })}</div>`, 420);
  const focus = `<div class="rd-ctx-scrim" onClick="{{ close }}"></div><div class="m-menu m-a-pop kn-pop" role="menu"><div class="m-menu-h">Show the graph of</div>${each('focusPick', 'p', `<button class="m-mi" onClick="{{ p.pick }}"><span class="m-mi-i"><sc-if value="{{ p.on }}" hint-placeholder-val="{{ false }}">${S.ms('check', 20)}</sc-if></span><span class="m-mi-t">{{ p.label }}</span></button>`, 4)}</div>`;
  const tagMenu = `<div class="rd-ctx-scrim" onClick="{{ close }}"></div>${S.menu([{ label: 'Rename…', icon: 'edit', onClick: 'renOpen' }, { label: 'Merge into…', icon: 'merge', onClick: 'mergeOpen' }, { label: 'Show in graph', icon: 'hub', onClick: 'tagInGraph' }, { gap: true }, { label: 'Remove from all notes', icon: 'delete', danger: true, onClick: 'rmOpen' }], { cls: 'm-a-pop kn-pop' })}`;
  const tagRen = `<div class="m-scrim m-a-fade" onClick="{{ close }}"></div><div class="rd-center"><div class="m-dlg m-a-pop" style="width:min(360px,88%)"><h2>Rename tag</h2><label class="m-tf"><span>Tag name</span><input aria-label="Tag name" value="{{ renIn }}" onInput="{{ renType }}"></label><p class="m-bodyS m-v">Every note with this tag is updated. Nested tags keep their place under it.</p><div class="acts">${S.btn('Cancel', { kind: 'text', onClick: 'close' })}${S.btn('Rename', { kind: 'text', onClick: 'renSave' })}</div></div></div>`;
  const tagMerge = sh('Merge into', `<p class="m-bodyM m-v" style="margin:0 4px 8px">{{ tagName }} is replaced by the tag you pick, in every note.</p><div class="m-list">${each('mergeTargets', 't', `<button class="m-li" onClick="{{ t.go }}"><span class="m-li-l">${S.ms('sell', 22)}</span><span class="m-li-t"><b>{{ t.name }}</b></span><span class="m-labelM m-v">{{ t.count }}</span></button>`, 4)}</div>`);
  const tagRm = `<div class="m-scrim m-a-fade" onClick="{{ close }}"></div><div class="rd-center"><div class="m-dlg m-a-pop" style="width:min(340px,88%)"><h2>{{ rmTitle }}</h2><p>{{ rmMsg }}</p><div class="acts">${S.btn('Cancel', { kind: 'text', onClick: 'close' })}${S.btn('Remove', { kind: 'text', onClick: 'rmGo', cls: 'kn-danger' })}</div></div></div>`;
  const dailySet = sh('Daily notes', `${S.list([{ title: 'Folder', value: 'Journal › Daily', chevron: true }, { title: 'Template', value: 'Daily', chevron: true }])}<div class="m-titleS kn-h">File name</div>${seg([['YYYY-MM-DD', 'fmtC.iso', 'setFmt.iso'], ['Long date', 'fmtC.long', 'setFmt.long'], ['DD-MM-YYYY', 'fmtC.dmy', 'setFmt.dmy']])}<p class="m-bodyS m-v">Today’s note is named “{{ fmtPrev }}”.</p>${S.list([swRow('Open today’s note at launch', 'launchOpen', 'tgLaunch', 'Daily notes sync like every other note')])}`);
  const bFilter = sh('Filters', `${S.list([swRow('Status is not Done', 'fNotDone', 'tgNotDone'), swRow('Tags has #thesis', 'fThesisTag', 'tgThesisTag'), swRow('Year is 2010 or later', 'fAfter', 'tgAfter')])}<p class="m-bodyS m-v">Filters are saved with this view.</p>`);
  const mn = (items, w) => `<div class="rd-ctx-scrim" onClick="{{ close }}"></div>${S.menu(items, { cls: 'm-a-pop kn-pop', style: `width:${w || 250}px` })}`;
  const bSort = mn([{ head: 'Sort by' }, { label: 'As in the file', on: 'sortC.none', onClick: 'setSort.none' }, { label: 'Title A to Z', on: 'sortC.title', onClick: 'setSort.title' }, { label: 'Newest first', on: 'sortC.year', onClick: 'setSort.year' }, { label: 'Best rated', on: 'sortC.rating', onClick: 'setSort.rating' }]);
  const bCols = mn([{ head: 'Columns' }, { label: 'Author', on: 'swC.showAuthor', onClick: 'tgAuthor' }, { label: 'Year', on: 'swC.showYear', onClick: 'tgYear' }, { label: 'Rating', on: 'swC.showRating', onClick: 'tgRating' }, { gap: true }, { head: 'Group by' }, { label: 'No grouping', on: 'swC.ungrouped', onClick: 'groupOff' }, { label: 'Status', on: 'swC.grouped', onClick: 'groupOn' }]);
  const bMore = mn([{ label: 'New view…', icon: 'add', onClick: 'open.newView' }, { label: 'Rename view', icon: 'edit', onClick: 'viewRen' }, { label: 'Share', icon: 'share', onClick: 'openShare' }, { label: 'Export as CSV', icon: 'file_save', onClick: 'csv' }, { gap: true }, { label: 'Delete view', icon: 'delete', danger: true, onClick: 'viewDel' }]);
  const cell = sh('Status', `<p class="m-bodyM m-v" style="margin:0 4px 8px">{{ cellTitle }}</p><div class="m-list">${each('statusOpts', 'o', `<button class="m-li" onClick="{{ o.pick }}"><span class="m-li-t"><b>{{ o.label }}</b></span><sc-if value="{{ o.on }}" hint-placeholder-val="{{ false }}">${S.ms('check', 22, { c: 'var(--m-p)' })}</sc-if></button>`, 3)}</div><p class="m-bodyS m-v">Saved as the note’s status property.</p>`, 360);
  const newView = sh('New view', `<label class="m-tf"><span>View name</span><input aria-label="View name" placeholder="Shelf for the bus" value="{{ nvName }}" onInput="{{ nvType }}"></label><div class="m-titleS kn-h">Layout</div>${seg([['Table', 'nvLayC.table', 'nvLay.table'], ['Board', 'nvLayC.kanban', 'nvLay.kanban'], ['List', 'nvLayC.list', 'nvLay.list'], ['Cards', 'nvLayC.cards', 'nvLay.cards']])}<p class="m-bodyS m-v">The view keeps its own filters, sort and columns. It is saved in the .base file next to the notes.</p><div class="sd-hb">${S.btn('Cancel', { kind: 'text', onClick: 'close' })}${S.btn('Save', { onClick: 'nvSave' })}</div>`);
  const basePick = mn([{ head: 'Database views' }, { label: 'Reading log', value: '23', on: 'swC.isReading', onClick: 'setBase.reading' }, { label: 'Thesis chapters', value: '4', on: 'swC.isChapters', onClick: 'setBase.chapters' }], 270);
  const more = mn([{ label: 'Rebuild links and tags', icon: 'refresh', onClick: 'rebuild' }, { label: 'Open the library folder', icon: 'folder_open', onClick: 'openTree' }], 280);
  return [when('ov.gFilter', gFilter), when('ov.focus', focus), when('ov.tagMenu', tagMenu), when('ov.tagRen', tagRen), when('ov.tagMerge', tagMerge), when('ov.tagRm', tagRm),
    when('ov.dailySet', dailySet), when('ov.bFilter', bFilter), when('ov.bSort', bSort), when('ov.bCols', bCols), when('ov.bMore', bMore), when('ov.cell', cell), when('ov.newView', newView), when('ov.basePick', basePick), when('moreOn', more)].join('\n');
}

const CSS = A.CSS + `
.rd .kd-day,.rd .kd-wd{font-family:inherit}.rd .kd-day.on{background:var(--m-p);color:var(--m-onp);border-radius:22px}.rd .kd-day.on.has::after{background:var(--m-onp)}
.kn-main{position:absolute;display:flex;flex-direction:column;overflow:hidden;background:var(--m-s)}
.kn-scr{position:absolute;inset:0;display:flex;flex-direction:column;background:var(--m-s)}
.kn-pad{flex:1;overflow:auto;scrollbar-width:none;padding:4px 16px 40px}
.kn-body{position:relative;flex:1;overflow:hidden}
.kn-scroll{position:absolute;inset:0}
.kn-split{position:absolute;inset:0;display:flex;gap:16px;padding:12px 16px 16px}
.kn-l{flex:0 0 auto;overflow:auto;scrollbar-width:none}.kn-r{flex:1;min-width:0;overflow:auto;scrollbar-width:none}
.kn-narrow{width:300px}.kn-half{flex:1 1 0;min-width:0}
.kn-tools{display:flex;align-items:center;gap:8px;margin-bottom:10px;flex-wrap:wrap}
.kn-tools .m-chip span{max-width:220px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.kn-graph{padding:0;overflow:hidden;border-radius:28px;background:var(--m-s1)}
.kn-graph svg{display:block}
.kn-focus{display:flex;flex-direction:column;gap:2px;padding:16px 18px}
.kn-h{margin:16px 4px 8px}
.kn-none{margin:0 4px}
.kn-men{align-items:flex-start}.kn-men .m-li-t{display:flex;flex-direction:column;gap:2px}.kn-men small{color:var(--m-onv);font-size:13px}
/* Mentions as on Apple Lumen: one card each, the kind mark from the graph legend before the title, the quoted line in
   the reading serif (it is note content) with the link in primary. Compose: Card per mention, Canvas 10.dp mark. */
.kn-leg{display:flex;gap:14px;flex-wrap:wrap;padding:10px 6px 0}.kn-leg>span{display:inline-flex;align-items:center;gap:6px}
.kn-mens{display:flex;flex-direction:column;gap:8px}
.kn-mens .kn-men{background:var(--m-cd,var(--m-s1));border-radius:20px;box-shadow:var(--m-cardsh);padding:12px 16px;min-height:0}
.kn-men b{display:flex;align-items:center;gap:8px}
.kd{width:10px;height:10px;border-radius:50%;background:var(--m-p);flex:none}.kd.k-notebook{border-radius:3px;background:#E8772E}.kd.k-file{border-radius:2px;background:var(--m-onv)}.kd.k-daily{background:#7E9C7A}.kd.k-missing{background:none;border:1.4px dashed var(--m-onv)}
.kn-ctx{font:400 14px/20px 'Source Serif 4','Markazi Text',Georgia,serif;color:var(--m-on);margin-top:4px}.kn-ctx:lang(ar){font-family:'Markazi Text','Source Serif 4',serif;font-size:16px}.kn-ctx mark{background:none;color:var(--m-p);border-radius:0;padding:0}
.an[data-eink=on] .kd{background:#000}.an[data-eink=on] .kn-ctx mark{color:#000;text-decoration:underline}
.kn-tag{cursor:pointer}.kn-tag.on{background:var(--m-sc)}.kn-tag.d1{padding-inline-start:40px}.kn-tag.d2{padding-inline-start:64px}
.kn-th{display:flex;flex-direction:column;margin:4px 4px 8px}
.kn-danger,.kn-danger span{color:var(--m-err)!important}
.kn-hero{display:flex;flex-direction:column;gap:6px;padding:20px;border-radius:28px;margin-bottom:14px;background:radial-gradient(120% 140% at 85% 0%,color-mix(in srgb,var(--m-p) 26%,transparent),transparent 60%),var(--m-pc);color:var(--m-onpc)}
.kn-hero p{margin:2px 0 4px}
.kn-cal{padding:14px;margin-bottom:14px}
.kn-day{padding:14px 16px}
.kd-txt{margin:8px 0;font-size:15px;line-height:22px}.kd-line{display:flex;align-items:center;gap:8px;margin:6px 0;font-size:15px}
.kn-wl{color:var(--m-p);border-bottom:1.5px solid color-mix(in srgb,var(--m-p) 35%,transparent)}
.kn-bhead{gap:10px;margin:4px 0 8px}.kn-views{display:flex;gap:8px;flex-wrap:wrap;margin-bottom:10px}.kn-views .m-chip.on{background:var(--m-sc);border-color:transparent}
.kn-btools{gap:8px;margin-bottom:12px;flex-wrap:wrap}
.kn-base{position:relative}
.kn-pop{position:absolute;inset-inline-end:24px;top:150px;z-index:45;width:260px}
.rd[data-dev=phone] .kn-pop{top:120px;inset-inline-end:16px}
.m-tf{display:flex;flex-direction:column;gap:4px;margin:12px 0 8px;padding:8px 14px;border:1px solid var(--m-ol);border-radius:8px}.m-tf span{font-size:12px;color:var(--m-p)}.m-tf input{border:0;background:none;font:inherit;font-size:16px;color:var(--m-on);outline:0}
.sd-row{display:flex;align-items:center;gap:8px}.sd-hb{display:flex;gap:10px;flex-wrap:wrap;margin-top:12px}
.m-bg .m-btn.on,.m-cbg .m-btn.on{background:var(--m-p);color:var(--m-onp)}
.lm[data-eink=on] .kn-hero{background:#fff;color:#000;border:2px solid #000}
`;

class KnowledgeAndroid {
  get OVS() { return ['gFilter', 'focus', 'tagMenu', 'tagRen', 'tagMerge', 'tagRm', 'dailySet', 'bFilter', 'bSort', 'bCols', 'bMore', 'cell', 'newView', 'basePick', 'more']; }
  get BACK_TO() { return 'Library'; }
  componentWillUnmount() { if (this.kUnmount) this.kUnmount(); }
  vals(b) {
    const s = this.state; const k = this.kVals();
    const sw = {}; ['fMissing', 'fDaily', 'fInk', 'fFiles', 'launchOpen', 'fNotDone', 'fThesisTag', 'fAfter'].forEach((n) => { sw[n] = s[n] ? 'on' : ''; });
    ['showAuthor', 'showYear', 'showRating', 'grouped', 'ungrouped', 'isReading', 'isChapters'].forEach((n) => { sw[n] = k[n] ? 'on' : ''; });
    const tab = s.tab || 'graph';
    return Object.assign(this.rdVals(), k, {
      swC: sw, tabIs: this.flags(['graph', 'tags', 'daily', 'base'], tab),
      openNote: this.toastH('Opening Thesis outline'), backLib: this.toastH('Back to Library'), openMore: () => this.setState({ ov: 'more' }), moreOn: s.ov === 'more',
      rebuild: this.toastH('Links and tags rebuilt from 412 notes'), openTree: () => this.setState({ ov: null, pick: 'tree' }), csv: () => this.setState({ ov: null, pick: 'create' }),
      pickDone: () => { const p = this.state.pick; this.setState({ pick: null }); this.toastShow(p === 'tree' ? 'Library folder: Documents › Notes' : 'Saved “Reading log.csv” to Files'); },
      tagMoreCur: () => this.setState({ ov: 'tagMenu' }), toast: s.toast || '',
    });
  }
}

const KEYS = [['Knowledge', [['Graph', 'Ctrl+G'], ['Tags', 'Ctrl+T'], ['Today’s note', 'Ctrl+D'], ['Search', 'Ctrl+K']]], ['Database views', [['Filter', 'Ctrl+Shift+F'], ['Next view', 'Ctrl+Tab']]], ['App', [['Keyboard shortcuts', 'Ctrl+/']]]];
const VIEWS = { reading: [{ id: 'all', name: 'All', layout: 'table' }, { id: 'board', name: 'By status', layout: 'kanban' }, { id: 'shelf', name: 'Shelf', layout: 'cards' }, { id: 'quick', name: 'Quick list', layout: 'list' }], chapters: [{ id: 'ctable', name: 'Table', layout: 'table' }, { id: 'cboard', name: 'Board', layout: 'kanban' }] };
for (const dev of ['phone', 'tablet', 'tabletP']) {
  const ph = dev === 'phone';
  R.board({ dev, area: 'Knowledge', body: body(dev), overlays: overlays(dev), logic: APPLE_LOGIC + '\n' + R.classSrc(KnowledgeAndroid),
    state: { dev, scr: ph ? 'hub' : 'graph', home: ph ? 'hub' : 'graph', tab: 'graph', focus: 'thesis', depth: ph ? 1 : 2, gRun: true, fMissing: true, fDaily: true, fInk: true, fFiles: true, fFolder: null, fTag: null,
      tag: 'physics', month: '2026-12', day: '2026-12-08', todayMade: false, fmt: 'iso', launchOpen: false, base: 'reading', view: 'all', views: VIEWS, sort: null, groupBy: false, drag: null, dropCol: null, cellFor: null },
    states: ['Knowledge'], extraCss: CSS, keys: KEYS, back: ph ? null : null,
    picker: { kind: 'folder', filter: 'Folders' }, pickerCreate: { kind: 'csv', filter: 'CSV', fileName: 'Reading log.csv' },
    share: { title: 'Reading log', sub: 'Database view · 23 notes', icon: 'table_view' } });
}
R.cover('Knowledge', [
  { capability: 'Local graph around a note, depth 1 to 3, focus picker', core: 'links (graph)', board: 'Knowledge', state: 'Graph', how: 'Graph tab (tablet) or Knowledge › Graph (phone); focus chip' },
  { capability: 'Graph filters: missing notes, daily notes, handwriting, files, folder, tag', core: 'links (graph)', board: 'Knowledge', state: 'Graph', how: 'Depth chip › Graph filters sheet' },
  { capability: 'Linked and unlinked mentions, link one or all', core: 'links', board: 'Knowledge', state: 'Graph', how: 'Side panel (tablet); Knowledge › Mentions (phone)' },
  { capability: 'Tags: nested list, counts, notes per tag', core: 'tags', board: 'Knowledge', state: 'Tags', how: 'Tags tab' },
  { capability: 'Rename, merge and remove a tag across notes', core: 'tags', board: 'Knowledge', state: 'Tags', how: 'Tag actions menu › dialogs and sheet' },
  { capability: 'Daily notes: calendar, today’s note from template, settings (folder, file name, open at launch)', core: 'daily notes, templates', board: 'Knowledge', state: 'Daily notes', how: 'Daily notes tab; settings sheet' },
  { capability: 'Database views (.base): table, board, cards, list', core: 'bases', board: 'Knowledge', state: 'Database views', how: 'Database views tab; view chips' },
  { capability: 'Database filter, sort, columns, group by status, edit a cell, new / rename / delete view', core: 'bases', board: 'Knowledge', state: 'Database views', how: 'Filter / Sort / Columns / More; tap a status' },
  { capability: 'Export a database view as CSV', core: 'bases, export', board: 'Knowledge', state: 'Database views', how: 'More › Export as CSV (system picker)' },
  { capability: 'Rebuild the link and tag index', core: 'index', board: 'Knowledge', state: 'Knowledge', how: 'More › Rebuild links and tags' },
]);
