// SPDX-License-Identifier: GPL-3.0-or-later
// System board: Languages and RTL. English, Dutch and Arabic in 1.0 (spec UI-08). The board itself switches with
// the language switch in its header, so every rule is shown live; specimens that must show one script whatever the language
// (Arabic type, digits, number agreement, bidi) are content and never translated. Written for both platforms:
// it names system settings, not one platform's controls.
'use strict';
const { page, S, icon, OUT, header, THEME_VALS, sect, path } = require('./common');
const AR = require('../../kit/ar');

const W = 1440, H = 3190;

const card = (title, note, inner, list, span) => `<section class="card ds-panel" style="padding:26px 28px;${span ? 'grid-column:1 / -1' : ''}">${sect(title, note)}${inner}${list ? `<ul style="margin:16px 0 0;padding-inline-start:18px;font:400 14px/21px Inter;color:var(--label2)">${list.map((t) => `<li style="margin-bottom:4px">${t}</li>`).join('')}</ul>` : ''}</section>`;
const label = (t) => `<div class="list-label" style="padding:0 0 8px">${t}</div>`;
const ok = (t) => `<div style="display:flex;align-items:center;gap:6px;margin-top:8px;font:600 12.5px Inter;color:var(--success)">${icon('check', 14, { sw: 2.6 })}<span>${t}</span></div>`;
const no = (t) => `<div style="display:flex;align-items:center;gap:6px;margin-top:8px;font:600 12.5px Inter;color:var(--danger)">${icon('close', 14, { sw: 2.6 })}<span>${t}</span></div>`;
const tile = (inner, style = '') => `<div style="background:var(--bg2);border-radius:18px;padding:16px 18px;${style}">${inner}</div>`;
// A content specimen in one script. It is never translated and keeps its own direction.
const spec = (lang, html, style = '') => `<div class="no-tr" lang="${lang}" dir="${lang === 'ar' ? 'rtl' : 'ltr'}" style="${style}">${html}</div>`;

// ---- 1. Live kit controls ----
// The kit's own controls, the same markup the screens use. The language switch in the header mirrors them; the
// pen tray keeps its physical dock. On a device the sidebar gives way to the tab bar where the width is compact.
const PEN = require('../pen/pen');
function live() {
  const fig = (k, on) => { const g = PEN.G.ipad; return `<span style="display:flex;width:${g.tool}px;justify-content:center;align-items:flex-start;height:${g.thick}px;overflow:hidden"><span style="display:block;width:${g.aw}px;height:${g.ah}px;transform:translateY(${on ? g.offOn : g.off}px)">${PEN.figure(k, 'ipad')}</span></span>`; };
  const sw = (c, on) => `<span class="swatch swatch-s${on ? ' on' : ''}" style="--sw:var(--ink-${c})"><i style="background:var(--ink-${c})"></i></span>`;
  const tray = `<div class="glass thick" style="display:inline-flex;align-items:stretch;height:68px;border-radius:30px;padding:0 10px;overflow:hidden"><span style="display:flex;align-items:center;width:20px;justify-content:center"><i style="width:4px;height:26px;border-radius:2px;background:var(--label4)"></i></span>${['fountain', 'ballpoint', 'highlighter', 'eraser'].map((k, i) => fig(k, i === 0)).join('')}<span style="align-self:center;width:1px;height:26px;margin:0 8px;background:var(--sep-strong)"></span><span style="display:flex;align-items:center;gap:6px">${sw('a', true)}${sw('r')}${sw('b')}</span></div>`;
  const col = (t, inner) => `<div style="display:flex;flex-direction:column;gap:12px;min-width:0">${label(t)}${inner}</div>`;
  const nav = `<div class="glass title-pill" style="position:relative;height:48px;align-self:flex-start"><button class="gbtn" aria-label="Back">${icon('back', 21, { sw: 2 })}</button><span class="tp-text"><span class="tp-title">Lecture 14</span><span class="tp-sub">Physics 201</span></span></div>
<label class="search" style="height:44px">${icon('search', 18)}<input placeholder="Search typed text and handwriting" aria-label="Search"></label>
${S.segmented([{ label: 'Day', on: true }, { label: 'Week' }, { label: 'Month' }])}
<div style="display:flex;gap:8px;flex-wrap:wrap"><span class="chip chip-s on">All</span><span class="chip chip-s">Notebooks</span><span class="chip chip-s">PDFs</span><span class="chip chip-s">Books</span></div>`;
  const lists = `<div class="list">${S.listRow({ icon: 'notebook', title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · Edited 9:41', chevron: true })}${S.listRow({ title: 'Paper', value: 'Lined · White', chevron: true })}<div class="row"><span class="row-main"><span class="row-title">Show tips</span></span><input type="checkbox" class="switch" checked tabindex="-1" aria-hidden="true"></div></div>
<div style="display:flex;align-items:center;gap:12px"><span style="color:var(--label2);display:flex">${icon('sun', 18)}</span><input type="range" class="slider" aria-label="Brightness" value="62" tabindex="-1" style="--v:62%;flex:1"><span style="color:var(--label2);display:flex">${icon('sun', 22)}</span></div>
<div style="display:flex;align-items:center;gap:12px"><div class="progress tint" style="flex:1;--v:62%"><i></i></div><span class="sec num t-footnote">62%</span></div>`;
  const places = `<div class="glass ds-reg" style="border-radius:22px;padding:6px"><div class="sb-row on" style="height:38px"><span class="sb-ic">${icon('notes', 22)}</span><span class="sb-label">All notes</span><span class="sb-count">48</span></div><div class="sb-row" style="height:38px"><span class="sb-ic">${icon('pin', 22)}</span><span class="sb-label">Pinned</span><span class="sb-count">6</span></div><div class="sb-row" style="height:38px"><span class="sb-ic">${icon('study', 22)}</span><span class="sb-label">Study</span><span class="badge">23</span></div></div>
<div class="ds-cmp" style="position:relative;height:84px"><nav class="glass tabbar" style="left:0;right:0;bottom:10px">${[['calendar', 'Today', 'on'], ['notes', 'Notes', ''], ['study', 'Study', ''], ['tasks', 'Tasks', ''], ['voice', 'Voice', '']].map(([ic, l, c]) => `<button class="tab ${c}" aria-label="${l}">${icon(ic, 24, { sw: c === 'on' ? 1.9 : 1.6 })}<span>${l}</span></button>`).join('')}</nav></div>
<div class="no-mirror" style="display:flex;justify-content:center">${tray}</div>`;
  return card('Live in every language', 'Switch the language in the header: these are the kit controls the screens use. In Arabic they mirror; the pen tray keeps its dock.', `<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(300px,100%),1fr));gap:24px;align-items:start">
${col('Bars, search and filters', nav)}${col('Lists, switches and sliders', lists)}${col('Places and the pen tray', places)}</div>`, null, true);
}

// ---- 2. What mirrors ----
const pair = (ic, name, flip = true) => `<div style="display:flex;align-items:center;gap:12px;padding:8px 0;border-bottom:.5px solid var(--sep)"><span class="no-mirror" style="display:flex;gap:6px;flex-shrink:0;color:var(--label)"><span style="width:34px;height:34px;border-radius:10px;background:var(--fill);display:flex;align-items:center;justify-content:center">${icon(ic, 18, { sw: 2 })}</span><span style="width:34px;height:34px;border-radius:10px;background:var(--fill);display:flex;align-items:center;justify-content:center;${flip ? 'transform:scaleX(-1)' : ''}">${icon(ic, 18, { sw: 2 })}</span></span><span style="font:500 14px/19px Inter">${name}</span></div>`;
function mirrors() {
  const yes = card('What mirrors', 'Left to right in English and Dutch, right to left in Arabic. The pairs show English, then Arabic.', [
    pair('back', 'Back and forward, list chevrons'),
    pair('sidebar', 'Sidebar, inspector and split view sides'),
    pair('undo', 'Undo and redo arrows'),
    pair('list', 'List and outline indents'),
    pair('chevRight', 'Swipe actions, progress and slider fill'),
  ].join(''), ['Layout follows the reading direction: leading and trailing, never left and right.', 'Text aligns to the leading edge; numbers inside a sentence go with the sentence.']);
  const never = card('What never mirrors', 'These stay as they are in every language.', [
    pair('pen', 'Handwriting, ink and drawings', false),
    pair('play', 'Media controls, waveforms and timelines', false),
    pair('clock', 'Clocks, timers and charts with a time axis', false),
    pair('check', 'Checkmarks and the Lumen Arch logo', false),
    pair('pdf', 'PDF pages, book pages and math', false),
  ].join(''), ['The pen tray keeps the dock the person chose; it does not jump sides when the language changes.', 'A book or PDF keeps the page direction of its own language.']);
  return yes + never;
}

// ---- 3. Arabic type ----
function type() {
  const latin = 'Heat flows from the warmer body to the colder one until both reach the same temperature.';
  const arabic = 'تنتقل الحرارة من الجسم الأدفأ إلى الأبرد حتى تتساوى درجة حرارتهما.';
  const head = (f, s, lh, t, dir, lang) => `<div class="no-tr" lang="${lang}" dir="${dir}" style="font-family:${f};font-size:${s}px;line-height:${lh};font-weight:600">${t}</div>`;
  return card('Arabic type', 'Same optical size as the Latin face, never the same point size.', `<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(300px,100%),1fr));gap:16px">
${tile(`${label('Reading, Latin: Source Serif 4, 17 px')}${head("'Source Serif 4',Georgia,serif", 26, 1.2, 'Second law', 'ltr', 'en')}<div class="no-tr" lang="en" style="font:400 17px/1.5 'Source Serif 4',Georgia,serif;margin-top:6px">${latin}</div>`)}
${tile(`${label('Reading, Arabic: Markazi Text, 21 px')}${head("'Inkstead Arabic Read',serif", 30, 1.25, 'القانون الثاني', 'rtl', 'ar')}<div class="no-tr" lang="ar" dir="rtl" style="font:400 21px/1.875 'Inkstead Arabic Read',serif;margin-top:6px">${arabic}</div>`)}
${tile(`${label('E-ink: Noto Naskh Arabic')}<div class="no-tr" lang="ar" dir="rtl" style="font:400 19px/1.8 'Inkstead Naskh',serif">${arabic}</div><div class="sec" style="font:500 12.5px/17px Inter;margin-top:8px">The default reading face on e-ink, and a download for everyone else.</div>`)}
${tile(`${label('Interface: the system font')}<div class="no-tr" lang="ar" dir="rtl" style="display:flex;gap:8px;flex-wrap:wrap"><span class="btn btn-filled btn-s">متابعة</span><span class="btn btn-gray btn-s">ليس الآن</span><span class="chip chip-s on">الكل</span><span class="chip chip-s">دفاتر</span></div><div class="sec" style="font:500 12.5px/17px Inter;margin-top:10px">The system font with its own line metrics. The +15% size here is a web stand-in only.</div>`)}
</div>
<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(220px,100%),1fr));gap:12px;margin-top:16px">
${tile(`${spec('ar', '<span style="font:400 20px Inter;letter-spacing:4px">الفيزياء</span>')}${no('No letter spacing')}`)}
${tile(`${spec('ar', '<span style="font:italic 400 20px Inter">الفيزياء</span>')}${no('No italics: use colour or weight')}`)}
${tile(`${spec('ar', '<span style="font:400 20px Inter;-webkit-text-stroke:.8px currentColor">الفيزياء</span>')}${no('No faux bold')}`)}
${tile(`${spec('ar', '<span style="font:600 20px Inter">الفيزياء</span>')}${ok('A real weight, no caps (Arabic has none)')}`)}
</div>`, ['Headings: 26 px Latin pairs with 30 px Markazi; body: 17 px with 21 px. Line height is 1.25 times the Latin line.', 'Upper case, small caps and tracking on labels apply to Latin only; Arabic labels keep their normal form.'], true);
}

// ---- 4. Digits ----
function digits() {
  const row = (a, b) => `<div style="display:flex;justify-content:space-between;gap:12px;padding:8px 0;border-bottom:.5px solid var(--sep)">${spec('ar', a, 'font:500 16px Inter')}${spec('ar', b, 'font:500 16px Inter')}</div>`;
  return card('Digits', 'They follow the system setting. Inkstead has no digit setting of its own.', `<div style="display:flex;justify-content:space-between;font:600 12px Inter;color:var(--label3);padding-bottom:4px"><span>Western digits</span><span>Arabic-Indic digits</span></div>
${row('<span class="amt">23 بطاقة</span>', '<span class="amt">٢٣ بطاقة</span>')}${row('<span class="amt">9:41</span>', '<span class="amt">٩:٤١</span>')}${row('<bdi dir="ltr" class="amt">3 / 12</bdi>', '<bdi dir="ltr" class="amt">٣ / ١٢</bdi>')}${row('<bdi dir="ltr" class="amt">2.4 MB</bdi>', '<bdi dir="ltr" class="amt">٢٫٤ MB</bdi>')}`, ['Handwriting is never converted: what was written stays as written.', 'Math, code and file names keep Western digits in both settings.']);
}

// ---- 5. Number agreement ----
function agreement() {
  const ctx = new Function(AR.SRC + '; return { arNum: arNum };')();
  const rows = [[1, 'card'], [2, 'card'], [3, 'card'], [11, 'card'], [100, 'card'], [2, 'page'], [5, 'page'], [23, 'minute']];
  return card('Arabic number agreement', 'The noun changes with the number. The table in kit/ar.js does it for every count.', `<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(140px,1fr));gap:10px">${rows.map(([n, k]) => tile(`<div class="sec num" style="font:600 12px Inter">${n} ${k}${n === 1 ? '' : 's'}</div>${spec('ar', `<span class="amt">${ctx.arNum(n, k)}</span>`, 'font:600 18px/26px Inter;margin-top:4px')}`, 'padding:12px 14px')).join('')}</div>`, ['One and two have their own forms; 3 to 10 take the plural; 11 to 99 take the singular.', 'A number and its noun never wrap apart.']);
}

// ---- 6. Long words ----
function longWords() {
  const ex = (inner, verdict) => tile(`${inner}${verdict}`, 'padding:14px 16px');
  return card('Long words', 'Shorter words first, wrapping second, an ellipsis last.', `<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(260px,100%),1fr));gap:12px">
${ex(spec('nl', '<span class="btn btn-gray btn-s">Synchroniseren</span>'), ok('A natural word that fits'))}
${ex(spec('nl', '<span class="btn btn-gray btn-s" style="max-width:120px;overflow:hidden;white-space:nowrap;text-overflow:ellipsis;display:inline-block">Synchronisatie-instellingen</span>'), no('Never an ellipsis on a button'))}
${ex(spec('nl', '<div style="width:150px;font:600 15px/20px Inter;hyphens:auto">Handschriftherkenning</div>'), ok('Long Dutch words may hyphenate'))}
${ex(spec('ar', '<div style="width:150px;font:600 15px/22px Inter">مزامنة المكتبة</div>'), ok('Arabic wraps at spaces, never mid-word'))}
${ex(spec('en', '<div class="row" style="padding:0;min-height:0;background:none"><span class="row-main"><span class="row-title" style="display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:200px">Lecture 14 — Thermodynamics and heat engines</span></span></div>'), ok('Your own titles may end in an ellipsis'))}
${ex(spec('en', '<div style="font:500 14px Inter;white-space:nowrap">Problem set 7 – fin….pdf</div>'), ok('File names shorten in the middle'))}
</div>`, ['Screen titles, tab labels and buttons never truncate: choose a shorter translation.', 'Room for growth: Dutch runs up to about 35% longer than English, Arabic about 25% wider at the same size.']);
}

// ---- 7. Bidi isolation ----
function bidi() {
  const bad = spec('ar', 'نُقل Lecture 14 (draft). إلى Physics 201', 'font:500 15px/24px Inter');
  const good = spec('ar', 'نُقل <bdi>Lecture 14 (draft).</bdi> إلى <bdi>Physics 201</bdi>', 'font:500 15px/24px Inter');
  const iso = (t, v) => `<div style="display:flex;justify-content:space-between;gap:10px;padding:8px 0;border-bottom:.5px solid var(--sep)"><span class="sec" style="font:500 13px Inter">${t}</span>${v}</div>`;
  return card('Mixed direction', 'Names, dates, sizes and shortcuts are isolated, so their punctuation stays with them.', `<div style="display:grid;grid-template-columns:1fr 1fr;gap:12px" class="ds-narrow-stack">${tile(`${bad}${no('Not isolated: the full stop and bracket jump')}`)}${tile(`${good}${ok('Isolated: the name reads as one piece')}`)}</div>
<div style="margin-top:12px">${iso('Name', spec('ar', 'افتح <bdi>Lab book · v2</bdi>', 'font:500 14px Inter'))}${iso('Date', spec('ar', 'عُدّل <bdi>Tue 9 Dec</bdi>', 'font:500 14px Inter'))}${iso('Size', spec('ar', 'الحجم <bdi dir="ltr" class="amt">2.4 MB</bdi>', 'font:500 14px Inter'))}${iso('Shortcut', spec('ar', 'بحث <bdi class="pl-kbd" style="font:600 12px Inter">⌘K</bdi> · <bdi style="font:600 12px Inter">Ctrl+K</bdi>', 'font:500 14px Inter'))}</div>`, ['Every name a person typed is isolated as one unit (UI-08).', 'Shortcuts read left to right in every language and use the platform key names.']);
}

function board() {
  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg)"></div>${header('Languages', 'English, Dutch and Arabic in 1.0. What turns around in Arabic, what never does, and how type, digits, numbers and names behave in each language.', { display: 'Languages and RTL' })}
<div class="ds-main ds-grid2" style="position:absolute;left:64px;right:64px;top:250px;display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:24px;align-items:start">
${live()}${mirrors()}${type()}${digits()}${agreement()}${longWords().replace('<section class="card ds-panel" style="padding:26px 28px;', '<section class="card ds-panel" style="padding:26px 28px;grid-column:1 / -1;')}${bidi().replace('<section class="card ds-panel" style="padding:26px 28px;', '<section class="card ds-panel" style="padding:26px 28px;grid-column:1 / -1;')}</div>`;
  return page.artboard({ ds: true, title: 'Lumen · System · Languages', w: W, h: H, body, logic: `${THEME_VALS}\n  vals() { return this.themeVals(); }`, extraCss: '' });
}

page.write(path.join(OUT, 'system', 'Languages.dc.html'), board());
