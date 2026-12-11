// Boards: Overview, Colors, Type, Icons.
'use strict';
const { T, S, board, card, grid, lab, ul, tl, tbl, frame, scaled, build } = require('./common');
const M = require('./minis');
const W = require('../kit/words');
const P = require('../kit/paths');
const B = require(P.LUMEN_KIT + '/brand');

// ---------- Overview ----------
const BOARDS = ['Overview', 'Colors', 'Type', 'Components', 'Icons', 'Ink and pen tray', 'Glow', 'Navigation by width class', 'Patterns', 'Motion', 'Languages and RTL'];
function overview() {
  const stays = [tl('Lumen blue.', 'Primary is #1F5EFF in light and #5B8CFF in dark; dynamic colour is an option the user turns on.'),
    tl('Content.', 'Pages, paper, ink colours, highlighters, folder colours, pen figures, reading type and handwriting are the same on every platform.'),
    tl('Glow.', 'Only in its six places: Today, Study, Study complete, First run, Sync and the AI hero cards.'),
    tl('Structure.', 'Screen order, hero cards, Recent, Folders and Everything else, and the drawer with the whole library at expanded width.'),
    tl('Pen tray.', 'Docks bottom, left, right or top, collapses to a mini pen, shows colours inline and holds Draw with finger.'),
    tl('Identity.', 'The Lumen Arch icon, Light, Dark and Automatic, Warm paper, and English, Dutch and Arabic with right to left.')];
  const becomes = [tl('Material 3 Expressive.', 'Round buttons that morph on press, connected button groups, segmented lists, the FAB menu, wavy progress and the loading indicator.'),
    tl('Interface type.', 'The system font of the phone, with Noto Sans Arabic for Arabic. Nothing is bundled.'),
    tl('Icons.', 'Material Symbols Rounded, our own Android set; no Apple drawings.'),
    tl('Navigation by width class.', 'Navigation bar under 600 dp with Today first, rail from 600 to 839 dp, permanent drawer from 840 dp.'),
    tl('System parts.', 'Top app bars, search bar, bottom and side sheets, dialogs, snackbars and predictive back replace glass capsules, popovers and alerts.'),
    tl('Words.', 'TalkBack, Ctrl, Share and Files. Google Play is only one of the stores; no Google Play Services anywhere.')];
  const decisions = [['Interface font', 'The system font (FontFamily.Default); nothing bundled. Arabic: Noto Sans Arabic. Reading: Source Serif 4 and Markazi Text; Arabic on e-ink: Noto Naskh Arabic.'],
    ['Navigation', 'Compact under 600 dp: navigation bar with five places, Today first. Medium 600 to 839 dp: rail, whose menu button opens the modal drawer. Expanded from 840 dp: permanent drawer of 296 dp. A phone in landscape uses the rail.'],
    ['Shapes', 'Expressive scale 4, 8, 12, 16, 20, 28, 32, 48 and full. Buttons, search and switches are round; cards 16; hero cards, sheets and dialogs 28; segmented lists 20 outside and 4 inside; page tiles keep 8.'],
    ['Dark primary', 'Lumen blue #5B8CFF with a dark label (#00133F, 6:1). Apple uses white on #2E66FF; Android follows the Material tone rule.'],
    ['Dynamic colour', 'Off by default. When the user turns it on, only interface roles change and the glow follows the new primary. Ink, highlighters, folders, pages and the AI label never change.'],
    ['E-ink', 'Greyscale roles, outlines instead of shadows and tints, no glow, no motion, 56 dp targets, Noto Naskh Arabic for Arabic reading text.'],
    ['Motion', 'Material 3 Expressive spring values, kept as Inkstead tokens. Every Lumen motion has its spring on the Motion board.']];
  const approved = [tl('Expanded width:', 'the permanent drawer of 296 dp, not the wide rail.'),
    tl('Glow and dynamic colour:', 'the glow follows dynamic colour only when the user turns dynamic colour on; Lumen blue is the default.'),
    tl('Interface font:', 'the system font, Noto Sans Arabic for Arabic; Google Sans Flex is not bundled.'),
    tl('Direction A:', 'the phone bar starts with Today, icons are Material Symbols Rounded, and there are no Google Play Services.')];
  const chips = BOARDS.map((b, i) => S.chip(b, { on: i === 0 }).replace('<span>', '<span data-ctx="ds">')).join('');
  const body = `${grid('1fr 1fr', card('Stays Lumen', 'Put the Android and the Apple app side by side and you say: same app, other system.', ul(stays)) + card('Becomes Android', 'Material 3 Expressive where the system has an answer; Lumen where the content lives.', ul(becomes)))}
${card('At a glance', 'Live kit parts. The controls above change theme, look, e-ink, contrast, motion, language and device.', `<div class="ds-stack" style="display:flex;gap:32px;align-items:flex-start">
<div class="ds-hide-exp ds-hide-med" style="flex:none;width:330px">${scaled(412, 915, 0.8, frame(412, 915, M.phoneToday()))}</div>
<div class="ds-hide-cmp" style="display:flex;flex-direction:column;gap:16px;flex:1;min-width:0">${scaled(1280, 800, 0.66, frame(1280, 800, M.tabletLibrary()))}
<p class="ds-note" style="max-width:840px">Phone, compact width: large top app bar, glow hero card, connected Write, Type and Photo group, segmented list, extended FAB, navigation bar with Today first.</p>
<p class="ds-note" style="max-width:840px">Tablet, expanded width: permanent drawer with the library, search bar, wavy index progress, filter chips, extended FAB.</p></div></div>`)}
${grid('1.3fr 1fr', card('Key decisions', '', tbl(['Topic', 'Decision'], decisions)) + card('Owner decisions', 'Approved for this kit.', ul(approved)))}
${card('Boards in this set', '', `<div class="m-chips">${chips}</div><p class="ds-note" style="margin-top:12px">Screen boards follow, ported from the Apple Lumen boards with this kit.</p>`)}`;
  return build('DS-Overview.dc.html', { title: 'Lumen Android · Overview', h: 2400, body: board({ title: 'Lumen on Android', intro: 'Direction A, Lumen first, with three details from B: segmented lists, the connected Write, Type and Photo group, and the wavy index progress. One design system for every Android device: it reuses the Lumen tokens and string tables and replaces Apple chrome with Material 3 Expressive.', body }) });
}

// ---------- Colors ----------
function lum(hex) { const c = hex.replace('#', '').match(/../g).map((x) => parseInt(x, 16) / 255).map((v) => (v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4))); return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]; }
function ratio(a, b) { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); }
function colors() {
  const sw = (name, bg, fg) => `<div class="ds-sw" style="background:var(--m-${bg});color:var(--m-${fg})"><b class="no-tr" translate="no" lang="en" dir="ltr">${name}</b><span class="no-tr" translate="no" dir="ltr">--m-${bg}</span></div>`;
  const roles = `<div class="ds-g6" style="display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:10px">
${sw('Primary', 'p', 'onp')}${sw('On primary', 'onp', 'p')}${sw('Primary container', 'pc', 'onpc')}${sw('On primary container', 'onpc', 'pc')}${sw('Secondary container', 'sc', 'onsc')}${sw('On secondary container', 'onsc', 'sc')}
${sw('Surface', 's', 'on')}${sw('Container lowest', 's0', 'on')}${sw('Container low', 's1', 'on')}${sw('Container', 's2', 'on')}${sw('Container high', 's3', 'on')}${sw('Container highest', 's4', 'on')}
${sw('On surface', 'on', 's')}${sw('On surface variant', 'onv', 's')}${sw('Outline', 'ol', 's')}${sw('Outline variant', 'olv', 'on')}${sw('Inverse surface', 'inv', 'oninv')}${sw('Inverse primary', 'invp', 'inv')}
${sw('Tertiary', 'ter', 's')}${sw('Tertiary container', 'tc', 'ontc')}${sw('Error', 'err', 'onerr')}${sw('Error container', 'errc', 'onerrc')}${sw('Success', 'ok', 's')}${sw('Success container', 'okc', 'on')}</div>`;
  // Comparison strip: each mini frame pins its own scheme. Rows keep one line: the folder name and the switch label fit.
  const mini = () => `<div style="padding:12px;display:flex;flex-direction:column;gap:10px">
<div style="display:flex;align-items:center;justify-content:space-between"><b class="m-titleM">Notes</b>${S.ms('more_vert', 22, { c: 'var(--m-onv)' })}</div>
<div class="m-search" style="height:44px">${S.ms('search', 20)}<span class="ph" style="font-size:14px">Search</span></div>
<div style="display:flex;gap:6px;flex-wrap:wrap">${S.btn('New', { size: 'xs' })}${S.btn('Import', { kind: 'tonal', size: 'xs' })}</div>
<div class="m-chips">${S.chip('PDFs', { on: true })}${S.chip('Books')}</div>
${S.list([{ icon: 'folder', f: 1, iconC: T.folders.physics.dot, title: '<span class="ds-nowrap">Physics 201</span>', value: '14' }, { title: 'Sync', toggle: true }])}
<div class="m-card glow" style="height:54px;border-radius:20px;padding:10px 14px"><b class="m-titleS">Today</b><div class="m-bodyS m-v">Hero glow</div></div></div>`;
  const col = (name, attrs) => `<div>${frame(232, 386, mini(), { an: true, attrs })}${lab(name)}</div>`;
  const strip = `<div style="display:flex;gap:16px;flex-wrap:wrap">${col('Light', 'data-theme="light" data-look="lumen"')}${col('Dark', 'data-theme="dark" data-look="lumen"')}${col('Warm paper', 'data-theme="paper" data-look="lumen"')}${col('Dynamic colour, sample', 'data-theme="light" data-look="dynamic"')}${col('More contrast', 'data-theme="light" data-contrast="more" data-look="lumen"')}${col('E-ink', 'data-theme="light" data-eink="on" data-look="lumen"')}</div>`;
  const R = T.roles;
  const pairs = [['onPrimary / primary', 'onPrimary', 'primary'], ['onSurface / surface', 'onSurface', 'surface'], ['onSurfaceVariant / surface', 'onSurfaceVariant', 'surface'], ['primary text / surfaceContainerLow', 'tintText', 'sc1'], ['onSecondaryContainer / secondaryContainer', 'onSecondaryContainer', 'secondaryContainer'], ['outline / surface', 'outline', 'surface']];
  const cr = (sch, a, b) => { const s = Object.assign({}, R.light, sch); const v = ratio(s[a], s[b]); return `<span class="no-tr" translate="no" dir="ltr">${v.toFixed(1)}</span>${v < (a === 'outline' ? 3 : 4.5) ? ' <b>fails</b>' : ''}`; };
  const contrast = tbl(['Pair', 'Light', 'Dark', 'Warm paper', 'E-ink'], pairs.map(([n, a, b]) => [`<span class="no-tr" translate="no" dir="ltr">${n}</span>`, cr(R.light, a, b), cr(R.dark, a, b), cr(R.paper, a, b), cr(R.eink, a, b)]));
  const code = (t) => `<span class="no-tr" translate="no" dir="ltr">${t}</span>`;
  const map = tbl(['Lumen token', 'Android role', 'Note'], [['tint #1F5EFF', 'primary', 'Filled buttons; the FAB container uses primary container.'], ['tintSoft', 'secondaryContainer', 'Selected navigation item, chips, menu selection.'], ['bg / bg2', 'surface / surfaceContainerLow', 'Lists and cards sit on container low.'], ['label2', 'onSurfaceVariant', 'Secondary text, 7:1.'], ['sep', 'outlineVariant', 'Dividers; segmented lists use 2 dp gaps instead.'], ['danger', 'error', 'Destructive actions.'], ['ai', 'tertiary', 'The AI label only, never a gradient.'], ['glass', 'surfaceContainerHigh', 'Floating toolbars and the pen tray; no blur on Android.']].map(([a, b, c]) => [code(a), code(b), c]), { mono: [0, 1] });
  const inkRow = (list, night) => `<div style="display:flex;gap:10px;flex-wrap:wrap">${list.map((x) => `<div style="width:92px"><div style="height:44px;border-radius:12px;background:${night ? x.night : x.light};box-shadow:inset 0 0 0 1px rgba(0,0,0,.1)"></div><div class="ds-lab" style="text-align:start">${x.name}</div></div>`).join('')}</div>`;
  const folders = `<div style="display:flex;gap:16px;flex-wrap:wrap">${Object.values(T.folders).map((f) => `<div style="display:flex;align-items:center;gap:8px">${S.ms('folder', 28, { f: 1, c: f.dot })}<span class="m-bodyM">${f.name}</span></div>`).join('')}</div>`;
  const body = `${card('Colour roles', 'Material role names with Lumen values; the AI label is tertiary. Every swatch reads the live variables, so the controls above change them.', roles)}
${card('Schemes side by side', 'Each frame pins one scheme. Light and Dark follow the system (Automatic) or the choice in Settings, Appearance.', strip)}
${grid('1fr 1fr', card('Contrast', 'WCAG ratios computed from the tokens. Text pairs need 4.5:1; control outlines, the last row, need 3:1.', contrast) + card('From Lumen to Material roles', '', map))}
${grid('1fr 1fr', card('Ink colours', 'Stored in the file as the light value; dark pages show the night value. The same on every platform.', inkRow(T.ink) + '<div style="height:16px"></div>' + inkRow(T.ink, true)) + card('Highlighters and folders', 'They never follow dynamic colour.', inkRow(T.highlighters) + '<div style="height:16px"></div>' + inkRow(T.highlighters, true) + '<div style="height:20px"></div>' + folders))}
${grid('1fr 1fr', card('Dynamic colour', 'Settings, Appearance, Colour: Lumen blue (the default) or Dynamic colour, on Android 12 and later.', ul(['Only interface roles change: primary, containers, surfaces and outlines.', 'Ink, highlighters, folder colours, paper and pages never change.', 'The AI label keeps its tertiary purple so it stays recognisable.', 'The glow follows the new primary only while dynamic colour is on.', 'Older Huawei phones (EMUI) and BOOX have no dynamic colour, so the option is hidden.'])) + card('E-ink on BOOX', 'Turns on by itself on known e-ink devices; a switch in Settings, Display.', ul(['Greyscale roles: black primary, white surfaces, grey containers.', 'Black outlines of 1.5 dp replace shadows, tints and the glow.', 'Selected states are black with white text, not tinted.', 'Coloured ink shows as greys on screen and keeps its colour in the file.', 'No animation: state changes jump, and wavy progress becomes the flat bar.'])))}`;
  return build('DS-Colors.dc.html', { title: 'Lumen Android · Colors', h: 2600, body: board({ title: 'Colors', intro: 'Lumen blue as the source colour, mapped onto Material 3 colour roles. Light, Dark and Automatic; Warm paper; dynamic colour as an option; more contrast and e-ink.', body }) });
}

// ---------- Type ----------
function type() {
  const AR = { 'Display small': '١٢', 'Headline large · emphasized': 'اليوم', 'Headline medium · emphasized': 'كل الملاحظات', 'Headline small': 'الفصل ٣ — النظرية الحركية', 'Title large · emphasized': 'الأحدث', 'Title medium': 'المحاضرة ١٤', 'Title small': 'المجلدات', 'Body large': 'ابحث في الملاحظات وخط اليد', 'Body medium': 'تم التعديل ٩:٤١ · فيزياء ٢٠١', 'Body small': 'منذ دقيقتين', 'Label large': 'متابعة القراءة', 'Label medium': 'اليوم', 'Label small': 'الثلاثاء ٩ ديسمبر', 'Display large': 'Inkstead' };
  const EN = { 'Display small': '12', 'Headline large · emphasized': 'Today', 'Headline medium · emphasized': 'All notes', 'Headline small': 'Ch. 3 — Kinetic theory', 'Title large · emphasized': 'Recent', 'Title medium': 'Lecture 14', 'Title small': 'Folders', 'Body large': 'Search notes and handwriting', 'Body medium': 'Edited 9:41 · Physics 201', 'Body small': '2 min ago', 'Label large': 'Continue reading', 'Label medium': 'Today', 'Label small': 'TUESDAY 9 DECEMBER', 'Display large': 'Inkstead' };
  const rows = T.type.map(([id, s, lh, w, name, use]) => `<div class="ds-typerow" style="display:grid;grid-template-columns:230px minmax(0,1fr) minmax(0,1fr);gap:12px 24px;align-items:center;padding:12px 0;border-bottom:1px solid color-mix(in srgb,var(--m-olv) 55%,transparent)">
<div><div class="m-titleS no-tr" translate="no" lang="en">${name}</div><div class="ds-mono no-tr" translate="no" dir="ltr">${s}/${lh} · ${w}</div><div class="m-bodyS m-v">${use}</div></div>
<div class="m-${id} no-tr ds-ts" translate="no" lang="en" dir="ltr" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${EN[name] || name}</div>
<div class="m-${id} no-tr ds-ts" translate="no" dir="rtl" lang="ar" style="font-family:'Noto Sans Arabic',sans-serif;line-height:1.15em;line-height:${Math.round(lh * 1.15)}px;letter-spacing:0;white-space:nowrap;overflow:hidden">${AR[name] || ''}</div></div>`).join('');
  const para = 'Heat flows from the hot reservoir to the cold one; the engine turns part of it into work. No engine between two temperatures beats the Carnot efficiency.';
  const paraAr = 'تنتقل الحرارة من المستودع الساخن إلى البارد، ويحوّل المحرّك جزءًا منها إلى شغل. لا يتفوّق أي محرّك يعمل بين درجتي حرارة على كفاءة كارنو.';
  const reading = `<div class="ds-g3 ds-g3-1" style="display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:24px">
<div><div class="m-labelM m-v">Source Serif 4, Latin reading</div><p class="no-tr" translate="no" style="font:400 19px/30px 'Source Serif 4',serif;margin:8px 0 0">${para}</p></div>
<div><div class="m-labelM m-v">Markazi Text, Arabic reading at optical parity, 12% larger</div><p class="no-tr" translate="no" dir="rtl" lang="ar" style="font:400 21.5px/38px 'Markazi Text',serif;margin:8px 0 0">${paraAr}</p></div>
<div><div class="m-labelM m-v">Noto Naskh Arabic, the e-ink default</div><p class="no-tr" translate="no" dir="rtl" lang="ar" style="font:400 19px/36px 'Noto Naskh Arabic',serif;margin:8px 0 0">${paraAr}</p></div></div>`;
  const hand = `<div class="hand ic-a" style="font-size:30px;line-height:40px">Q3 still bugs me: sign of W in the cycle.</div><div class="m-bodyS m-v">Caveat stands in for handwriting on boards; in the app it is ink.</div>`;
  const rules = ul([tl('Interface.', 'The system font of the phone (FontFamily.Default), so the app matches the phone. Nothing is bundled; boards draw it with Roboto Flex.'),
    tl('Arabic interface.', 'Noto Sans Arabic from the system, 15% more line height, no letter spacing, no capitals, no italics. Western digits in data; Arabic-Indic digits only when the system asks for them.'),
    tl('Emphasized roles.', 'The bold headline and title roles carry the Lumen rhythm: big bold titles and 22 sp section heads.'),
    tl('Font size.', 'All roles are in sp, and layouts are tested at 200%. Long Dutch words may hyphenate before they wrap.'),
    tl('Reading text.', 'Never the interface font: Source Serif 4 for Latin, Markazi Text for Arabic at optical parity, Noto Naskh Arabic in e-ink mode.')]);
  const body = `${card('Type roles', 'The Material 3 type scale with Lumen emphasis. Left: Latin; right: Arabic in Noto Sans Arabic at the same role.', rows)}
${card('Reading and handwriting', 'Content type is the same as on Apple.', reading + '<div style="height:20px"></div>' + hand)}
${card('Rules', '', rules)}`;
  return build('DS-Type.dc.html', { title: 'Lumen Android · Type', h: 2200, body: board({ title: 'Type', intro: 'The interface uses the system font with Material 3 type roles; reading and handwriting stay Lumen. Arabic: Noto Sans Arabic for the interface, Markazi Text for reading, Noto Naskh Arabic on e-ink.', body }) });
}

// ---------- Icons ----------
function icons() {
  const groups = W.ICONS.map(([g, list]) => card(g, '', `<div class="ds-g6" style="display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:8px">${list.map(([ln, mn]) => `<div style="display:flex;flex-direction:column;align-items:center;gap:6px;padding:12px 4px;border-radius:16px;background:var(--m-s1)">${S.ico(mn, 28)}<div class="ds-mono no-tr" translate="no" style="font-size:11px;text-align:center;line-height:14px">${mn}</div><div class="m-bodyS m-v no-tr" translate="no" style="font-size:11px">${ln}</div></div>`).join('')}</div>`)).join('');
  const states = `<div style="display:flex;gap:20px 28px;align-items:flex-end;flex-wrap:wrap">
<div style="text-align:center">${S.ms('today', 24)}${lab('Default, outlined')}</div><div style="text-align:center">${S.ms('today', 24, { f: 1 })}${lab('Selected, filled')}</div>
<div style="text-align:center"><span class="m-nbi on" style="display:inline-flex"><i>${S.ms('today', 24, { f: 1 })}</i></span>${lab('In the nav indicator')}</div>
<div style="text-align:center">${S.ms('today', 20)}${lab('20 dp in chips and menus')}</div><div style="text-align:center">${S.ms('today', 36)}${lab('36 dp in the large FAB')}</div>
<div style="text-align:center">${S.ico('arrow_back', 24)} ${S.ico('chevron_right', 24)} ${S.ico('undo', 24)}${lab('Mirror in right to left')}</div>
<div style="text-align:center">${S.ms('search', 24)} ${S.ms('mic', 24)} ${S.ms('schedule', 24)}${lab('Never mirror')}</div>
<div style="text-align:center">${B.appIcon('arch', 48)}${lab('Lumen Arch, adaptive icon')}</div></div>`;
  const body = `${card('States and sizes', 'Material Symbols Rounded, weight 400, grade 0 (100 with More contrast), optical size 24. Outlined by default; filled only for the selected place and status marks.', states)}
${grid('1fr 1fr', groups, 24)}
${card('Rules', '', ul(['Icons come from Material Symbols Rounded (Apache 2.0), bundled as a subset font or vector drawables. No Apple drawings and no lookalikes of them.', 'The small label under each glyph is the Lumen icon name the Apple kit uses, so screens port one to one.', 'Directional icons mirror in right to left: back, forward, chevrons, undo and redo, indent, send. Media, clocks, search and checkmarks never mirror.', 'Pen figures in the tray are Lumen drawings, the same on every platform; they are content, not icons.', 'Every icon-only button has a TalkBack label that names the action, such as Search by voice, not the glyph.']))}`;
  return build('DS-Icons.dc.html', { title: 'Lumen Android · Icons', h: 2400, body: board({ wordsOk: true, title: 'Icons', intro: 'Material Symbols Rounded, mapped from the Lumen icon names, so every Apple board ports without guessing.', body }) });
}

module.exports = { overview, colors, type, icons };
