// SPDX-License-Identifier: GPL-3.0-or-later
// Board: Languages and RTL. The same contract as the Apple DS-Languages board (proto/lumen/gen/foundation/
// languages.js): English, Dutch and Arabic in 1.0 (spec UI-08), what mirrors, Arabic type, digits, number agreement,
// long words and mixed direction. Android names: TalkBack, Ctrl, Files. The board switches with its own control row,
// so every rule shows live; specimens that must show one script whatever the language are content and never translate.
'use strict';
const { S, board, card, grid, ul, build, scaled, frame } = require('./common');
const P = require('../kit/paths');
const AR = require(P.LUMEN_KIT + '/ar');

const tile = (inner, style = '') => `<div style="background:var(--m-s1);border-radius:16px;padding:16px 18px;min-width:0;${style}">${inner}</div>`;
const label = (t) => `<div class="m-labelM m-v" style="margin-bottom:8px">${t}</div>`;
const verdict = (ok, t) => `<div style="display:flex;align-items:center;gap:6px;margin-top:8px;font-weight:600;font-size:12.5px;line-height:17px;color:var(--m-${ok ? 'ok' : 'err'})">${S.ms(ok ? 'check' : 'close', 16)}<span>${t}</span></div>`;
// A content specimen in one script: never translated, keeps its own direction.
const spec = (lang, html, style = '') => `<div class="no-tr" translate="no" lang="${lang}" dir="${lang === 'ar' ? 'rtl' : 'ltr'}" style="${style}">${html}</div>`;
const auto = (cols, min) => `display:grid;grid-template-columns:repeat(auto-fit,minmax(min(${min}px,100%),1fr));gap:${cols}px;align-items:start`;

// ---- 1. Live kit controls ----
function live() {
  const col = (t, inner) => `<div style="display:flex;flex-direction:column;gap:12px;min-width:0">${label(t)}${inner}</div>`;
  const bars = `${scaled(412, 64, 1, frame(412, 64, S.topBar({ nav: { label: 'Back' }, title: 'Lecture 14', sub: 'Physics 201', actions: [{ icon: 'undo', label: 'Undo' }, { icon: 'more_vert', label: 'More' }] }), { style: 'border-radius:16px;overflow:hidden' }))}
${S.searchBar({ style: 'max-width:100%' })}
<div class="m-cbg" role="group" aria-label="Range">${['Day', 'Week', 'Month'].map((l, i) => `<button class="m-btn tonal xs${i ? '' : ' on'}">${l}</button>`).join('')}</div>
<div class="m-chips">${S.chip('All', { on: true })}${S.chip('Notebooks')}${S.chip('PDFs')}${S.chip('Books')}</div>`;
  const lists = `${S.list([{ icon: 'stylus_note', iconBg: 'var(--m-s3)', title: 'Lecture 14 — Thermodynamics', sub: 'Physics 201 · Edited 9:41', chevron: true }, { title: 'Paper', value: 'Lined', chevron: true }, { title: 'Show tips', toggle: true }])}
<div style="display:flex;align-items:center;gap:12px">${S.ms('light_mode', 18, { c: 'var(--m-onv)' })}${S.slider(0.62, { label: 'Brightness', style: 'flex:1;min-width:0' })}${S.ms('light_mode', 24, { c: 'var(--m-onv)' })}</div>
<div style="display:flex;align-items:center;gap:12px"><div style="flex:1;min-width:0">${S.linear(0.62)}</div><span class="m-bodyS m-v num">62%</span></div>`;
  const places = `<div class="ds-hide-cmp">${S.drawer({ active: 'notes', short: true, style: 'width:100%;max-width:296px;height:auto;border-radius:20px' })}</div>
<div class="ds-hide-med ds-hide-exp">${scaled(412, 80, 1, frame(412, 80, S.navBar({ active: 'today' }), { style: 'border-radius:16px;overflow:hidden' }))}</div>
<div>${S.tray({ dock: 'bottom', active: 'fountain', color: 'a', kinds: ['fountain', 'ballpoint', 'highlighter', 'eraser'], colors: ['a', 'r', 'b'] })}</div>`;
  return card('Live in every language', 'Switch the language in the header: these are the kit controls the screens use. In Arabic they mirror. The pen tray does not: it follows the writing hand, so left stays left.', `<div style="${auto(24, 300)}">
${col('Bars, search and filters', bars)}${col('Lists, switches and sliders', lists)}${col('Places and the pen tray', places)}</div>`, 'grid-column:1 / -1');
}

// ---- 2. What mirrors ----
const pair = (ic, name, flip = true) => `<div style="display:flex;align-items:center;gap:12px;padding:8px 0;border-bottom:1px solid color-mix(in srgb,var(--m-olv) 55%,transparent)"><span class="no-mirror" dir="ltr" style="display:flex;gap:6px;flex:none"><span style="width:34px;height:34px;border-radius:10px;background:var(--m-s2);display:flex;align-items:center;justify-content:center">${S.ms(ic, 20)}</span><span style="width:34px;height:34px;border-radius:10px;background:var(--m-s2);display:flex;align-items:center;justify-content:center;${flip ? 'transform:scaleX(-1)' : ''}">${S.ms(ic, 20)}</span></span><span class="m-bodyM" style="font-weight:500">${name}</span></div>`;
function mirrors() {
  const yes = card('What mirrors', 'Left to right in English and Dutch, right to left in Arabic. The pairs show English, then Arabic.', [
    pair('arrow_back', 'Back and forward, list chevrons'),
    pair('menu_open', 'Navigation rail, drawer and side sheet sides'),
    pair('undo', 'Undo and redo arrows'),
    pair('format_indent_increase', 'List and outline indents'),
    pair('chevron_right', 'Swipe actions, progress and slider fill'),
  ].join('') + ul(['Layout follows the reading direction: start and end, never left and right.', 'Text aligns to the start edge; numbers inside a sentence go with the sentence.']));
  const never = card('What never mirrors', 'These stay as they are in every language.', [
    pair('ink_pen', 'Handwriting, ink and drawings', false),
    pair('play_arrow', 'Media controls, waveforms and timelines', false),
    pair('schedule', 'Clocks, timers and charts with a time axis', false),
    pair('check', 'Checkmarks and the Lumen Arch logo', false),
    pair('picture_as_pdf', 'PDF pages, book pages and math', false),
  ].join('') + ul(['The pen tray keeps the dock the person chose as start, end, top, bottom or floating; start and end swap sides with the reading direction.', 'A book or PDF keeps the page direction of its own language.']));
  return yes + never;
}

// ---- 3. Arabic type ----
function type() {
  const latin = 'Heat flows from the warmer body to the colder one until both reach the same temperature.';
  const arabic = 'تنتقل الحرارة من الجسم الأدفأ إلى الأبرد حتى تتساوى درجة حرارتهما.';
  const head = (f, s, lh, t, dir, lang) => `<div class="no-tr" translate="no" lang="${lang}" dir="${dir}" style="font-family:${f};font-size:${s}px;line-height:${lh};font-weight:600">${t}</div>`;
  const ui = "'Noto Sans Arabic',system-ui,sans-serif";
  return card('Arabic type', 'Same optical size as the Latin face, never the same point size.', `<div style="${auto(16, 280)}">
${tile(`${label('Reading, Latin: Source Serif 4, 17 sp')}${head("'Source Serif 4',Georgia,serif", 26, 1.2, 'Second law', 'ltr', 'en')}<div class="no-tr" translate="no" lang="en" style="font:400 17px/1.5 'Source Serif 4',Georgia,serif;margin-top:6px">${latin}</div>`)}
${tile(`${label('Reading, Arabic: Markazi Text, 21 sp')}${head("'Markazi Text',serif", 30, 1.25, 'القانون الثاني', 'rtl', 'ar')}<div class="no-tr" translate="no" lang="ar" dir="rtl" style="font:400 21px/1.875 'Markazi Text',serif;margin-top:6px">${arabic}</div>`)}
${tile(`${label('E-ink: Noto Naskh Arabic')}<div class="no-tr" translate="no" lang="ar" dir="rtl" style="font:400 19px/1.8 'Noto Naskh Arabic',serif">${arabic}</div><div class="m-bodyS m-v" style="margin-top:8px">The default reading face on e-ink, and a download for everyone else.</div>`)}
${tile(`${label('Interface: the system font')}<div class="no-tr" translate="no" lang="ar" dir="rtl" style="display:flex;gap:8px;flex-wrap:wrap;font-family:${ui}">${S.btn('متابعة', { size: 'xs' })}${S.btn('ليس الآن', { kind: 'tonal', size: 'xs' })}${S.chip('الكل', { on: true })}${S.chip('دفاتر')}</div><div class="m-bodyS m-v" style="margin-top:10px">Noto Sans Arabic, the Android system face for Arabic, with 15% more line height. Nothing is bundled.</div>`)}
</div>
<div style="${auto(12, 200)};margin-top:16px">
${tile(`${spec('ar', '<span style="font-size:20px;letter-spacing:4px">الفيزياء</span>', `font-family:${ui}`)}${verdict(false, 'No letter spacing')}`)}
${tile(`${spec('ar', '<span style="font-size:20px;font-style:italic">الفيزياء</span>', `font-family:${ui}`)}${verdict(false, 'No italics: use colour or weight')}`)}
${tile(`${spec('ar', '<span style="font-size:20px;-webkit-text-stroke:.8px currentColor">الفيزياء</span>', `font-family:${ui}`)}${verdict(false, 'No faux bold')}`)}
${tile(`${spec('ar', '<span style="font-size:20px;font-weight:600">الفيزياء</span>', `font-family:${ui}`)}${verdict(true, 'A real weight, no caps (Arabic has none)')}`)}
</div>${ul(['Headings: 26 sp Latin pairs with 30 sp Markazi; body: 17 sp with 21 sp. Line height is 1.25 times the Latin line.', 'Upper case, small caps and tracking on labels apply to Latin only; Arabic labels keep their normal form.'])}`, 'grid-column:1 / -1');
}

// ---- 4. Digits ----
function digits() {
  const row = (a, b) => `<div style="display:flex;justify-content:space-between;gap:12px;padding:8px 0;border-bottom:1px solid color-mix(in srgb,var(--m-olv) 55%,transparent)">${spec('ar', a, "font:500 16px 'Noto Sans Arabic',system-ui,sans-serif")}${spec('ar', b, "font:500 16px 'Noto Sans Arabic',system-ui,sans-serif")}</div>`;
  return card('Digits', 'They follow the system setting. Inkstead has no digit setting of its own.', `<div class="m-labelM m-v" style="display:flex;justify-content:space-between;padding-bottom:4px"><span>Western digits</span><span>Arabic-Indic digits</span></div>
${row('23 بطاقة', '٢٣ بطاقة')}${row('9:41', '٩:٤١')}${row('<bdi dir="ltr">3 / 12</bdi>', '<bdi dir="ltr">٣ / ١٢</bdi>')}${row('<bdi dir="ltr">2.4 MB</bdi>', '<bdi dir="ltr">٢٫٤ MB</bdi>')}`
    + ul(['Handwriting is never converted: what was written stays as written.', 'Math, code and file names keep Western digits in both settings.']));
}

// ---- 5. Number agreement ----
function agreement() {
  const ctx = new Function(AR.SRC + '; return { arNum: arNum };')();
  const rows = [[1, 'card'], [2, 'card'], [3, 'card'], [11, 'card'], [100, 'card'], [2, 'page'], [5, 'page'], [23, 'minute']];
  return card('Arabic number agreement', 'The noun changes with the number. The table in the kit does it for every count.', `<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(130px,1fr));gap:10px">${rows.map(([n, k]) => tile(`<div class="m-labelM m-v no-tr" translate="no" lang="en" dir="ltr">${n} ${k}${n === 1 ? '' : 's'}</div>${spec('ar', ctx.arNum(n, k), "font:600 18px/26px 'Noto Sans Arabic',system-ui,sans-serif;margin-top:4px")}`, 'padding:12px 14px')).join('')}</div>`
    + ul(['One and two have their own forms; 3 to 10 take the plural; 11 to 99 take the singular.', 'A number and its noun never wrap apart.']));
}

// ---- 6. Long words ----
function longWords() {
  const nb = (labels, cut) => `<nav class="m-nb" style="height:80px;border-radius:16px;width:100%">${labels.map((l, k) => `<div class="m-nbi${k ? '' : ' on'}"><i>${S.ms(['today', 'description', 'style', 'checklist', 'graphic_eq'][k], 24, { f: !k })}</i><span${cut ? ' style="max-width:62px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap"' : ''}>${l}</span></div>`).join('')}</nav>`;
  const ex = (inner, v) => tile(`${inner}${v}`, 'padding:14px 16px');
  return card('Long words', 'Shorter words first, wrapping second, an ellipsis last.', `<div style="${auto(12, 260)}">
${ex(spec('nl', S.btn('Synchroniseren', { kind: 'tonal', size: 'xs' })), verdict(true, 'A natural word that fits'))}
${ex(spec('nl', S.btn('Synchronisatie-instellingen', { kind: 'tonal', size: 'xs', style: 'max-width:150px;overflow:hidden' }).replace('<span>', '<span style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0">')), verdict(false, 'Never an ellipsis on a button'))}
${ex(spec('nl', '<div style="width:150px;font:600 15px/20px \'Roboto Flex\',Roboto,system-ui,sans-serif;hyphens:auto">Handschriftherkenning</div>'), verdict(true, 'Long Dutch words may hyphenate'))}
${ex(spec('ar', '<div style="width:150px;font:600 15px/22px \'Noto Sans Arabic\',system-ui,sans-serif">مزامنة المكتبة</div>'), verdict(true, 'Arabic wraps at spaces, never mid-word'))}
${ex(spec('en', '<div class="m-bodyL" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:min(220px,100%)">Lecture 14 — Thermodynamics and heat engines</div>'), verdict(true, 'Your own titles may end in an ellipsis'))}
${ex(spec('en', '<div class="m-bodyM" style="white-space:nowrap">Problem set 7 – fin….pdf</div>'), verdict(true, 'File names shorten in the middle'))}
</div>
<div class="ds-g2" style="display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:12px;margin-top:12px">
${ex(spec('nl', scaled(400, 80, 1, nb(['Vandaag', 'Notities', 'Leren', 'Taken', 'Spraak']))), verdict(true, 'Navigation labels: a short word that fits'))}
${ex(spec('nl', scaled(400, 80, 1, nb(['Vandaag', 'Notities', 'Studeren', 'Taken', 'Spraakmemo\'s'], true))), verdict(false, 'Never an ellipsis on a navigation label'))}
</div>` + ul(['Screen titles, navigation labels and buttons never truncate: choose a shorter translation.', 'Room for growth: Dutch runs up to about 35% longer than English, Arabic about 25% wider at the same size.', 'Test every screen in Dutch, in Arabic and at font size 200%.']), 'grid-column:1 / -1');
}

// ---- 7. Mixed direction ----
function bidi() {
  const f = "font:500 15px/24px 'Noto Sans Arabic',system-ui,sans-serif";
  const bad = spec('ar', 'نُقل Lecture 14 (draft). إلى Physics 201', f);
  const good = spec('ar', 'نُقل <bdi>Lecture 14 (draft).</bdi> إلى <bdi>Physics 201</bdi>', f);
  const iso = (t, v) => `<div style="display:flex;justify-content:space-between;align-items:center;gap:10px;padding:8px 0;border-bottom:1px solid color-mix(in srgb,var(--m-olv) 55%,transparent)"><span class="m-bodyM m-v">${t}</span>${v}</div>`;
  const f2 = "font:500 14px 'Noto Sans Arabic',system-ui,sans-serif";
  return card('Mixed direction', 'Names, dates, sizes and shortcuts are isolated, so their punctuation stays with them.', `<div class="ds-g2" style="display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:12px">${tile(`${bad}${verdict(false, 'Not isolated: the full stop and bracket jump')}`)}${tile(`${good}${verdict(true, 'Isolated: the name reads as one piece')}`)}</div>
<div style="margin-top:12px">${iso('Name', spec('ar', 'افتح <bdi>Lab book · v2</bdi>', f2))}${iso('Date', spec('ar', 'عُدّل <bdi>Tue 9 Dec</bdi>', f2))}${iso('Size', spec('ar', 'الحجم <bdi dir="ltr">2.4 MB</bdi>', f2))}${iso('Shortcut', spec('ar', 'بحث <bdi dir="ltr" style="font-weight:600">Ctrl+K</bdi>', f2))}</div>`
    + ul(['Every name a person typed is isolated as one unit (UI-08).', 'Shortcuts read left to right in every language and use the Android key names: Ctrl, Alt, Shift.']));
}

// ---- 8. On Android ----
function android() {
  return card('On Android', 'Where the system does the work, and the names to use.', ul([
    'Inkstead follows the system language, and the per-app language in Android Settings (Android 13 and later). locales_config lists English, Dutch and Arabic.',
    'Compose takes the layout direction from the locale. Use start and end, never left and right, and the AutoMirrored icons for directional glyphs.',
    'Text isolation: BidiFormatter for strings built in code; in Compose, the text direction of each paragraph follows its first strong character.',
    'TalkBack reads the Arabic labels; every icon-only button names its action in each language.',
    'Files, the system file picker, keeps file and folder names as they are; only the interface around them mirrors.',
    'Digits follow the locale: Arabic with Western digits unless the system asks for Arabic-Indic ones.']));
}

function languages() {
  const body = `<div class="ds-g2" style="display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:24px;align-items:start">
${live()}${mirrors()}${type()}${digits()}${agreement()}${longWords()}${bidi()}${android()}</div>`;
  return build('DS-Languages.dc.html', { title: 'Lumen Android · Languages and RTL', h: 3400, body: board({ title: 'Languages and RTL', intro: 'English, Dutch and Arabic in 1.0. What turns around in Arabic, what never does, and how type, digits, numbers and names behave in each language.', body }) });
}

module.exports = { languages };
