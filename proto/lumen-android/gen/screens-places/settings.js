// SPDX-License-Identifier: GPL-3.0-or-later
// Settings (Android): list-detail on tablets, pushed pages on phones. Live appearance (theme, Lumen blue /
// warm paper / dynamic colour, pages in dark, e-ink), library folder through the file picker, app language
// through Android per-app language, PDF default, pen and stylus (S Pen, USI, BOOX side button, palm rejection,
// pressure curve, finger drawing), AI (labelled, off switch), Study, audio models, privacy (screen lock,
// encryption, keys in Android Keystore, no cloud backup of keys), notifications, accessibility, Ctrl shortcuts.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;

const GROUPS = [
  ['general', 'tune', '#5B6170', 'General', 'Library folder, language, PDFs'],
  ['look', 'palette', '#1F5EFF', 'Appearance', 'Lumen blue · Automatic'],
  ['pen', 'stylus', '#E8772E', 'Pen and handwriting', 'S Pen, palm rejection, pressure'],
  ['ai', 'auto_awesome', '#6A4BD8', 'AI', 'On, on this device'],
  ['study', 'school', '#C89A12', 'Study', 'FSRS, 90% retention'],
  ['audio', 'graphic_eq', '#E5484D', 'Audio and speech', 'Speech model: Small'],
  ['sync', 'devices', '#2F6FDB', 'Sync and devices', 'Synced · 3 devices'],
  ['privacy', 'lock', '#12A594', 'Privacy and security', 'Screen lock, encryption'],
  ['notif', 'notifications', '#E07A98', 'Notifications', 'Tasks and reviews'],
  ['a11y', 'accessibility_new', '#5B6170', 'Accessibility', 'TalkBack, text size, motion'],
  ['keys', 'keyboard', '#5B6170', 'Keyboard and mouse', 'Ctrl shortcuts, right-click'],
  ['about', 'info', '#8B8D98', 'About Inkstead', 'Version 1.0 · GPL-3.0'],
];

function build(dev) {
  const A = SC.area(dev, 'Settings'); A.home = A.phone ? 'root' : 'look';
  const W = A.wide;
  const open = (id) => (A.phone ? A.x({ $push: id }) : A.x({ view: id }));
  const sw = (key, on) => ({ toggle: `SW.${key}`, onToggle: A.h('t_' + key, { $toggle: key }) });
  const row = (o) => o;
  const lab = SC.label;
  const rootList = S.list(GROUPS.map(([id, icon, c, title, sub]) => ({ icon, iconBg: c, iconC: '#fff', title: id === 'ai' ? title : title, ai: id === 'ai', sub, chevron: A.phone, onClick: id === 'sync' ? A.toast('Opens Sync and devices') : open(id), on: A.phone ? undefined : A.on('view', id) })));
  const seg = (key, opts) => `<div class="m-cbg" role="group">${opts.map(([v, l, click]) => `<button class="m-btn tonal xs {{ ${typeof click === 'string' && click.startsWith('H.') ? A.on(key, v) : click ? click[0] : A.on(key, v)} }}" onClick="{{ ${typeof click === 'string' ? click : click ? click[1] : A.x({ [key]: v })} }}">${l}</button>`).join('')}</div>`;
  const ctl = (title, sub, inner) => `<div class="m-li two st-ctl"><span class="t">${title}${sub ? `<small>${sub}</small>` : ''}</span>${inner}</div>`;

  const P = {};
  // Theme as preview cards, as on Apple Lumen (a page of the app in light, dark and both); the selected card is ringed.
  // Compose: three selectable Cards in a Row (Modifier.selectable, Role.RadioButton), each a small drawn preview.
  const thPrev = (k) => `<span class="st-tp ${k}"><i></i><i></i><i></i></span>`;
  P.look = `${lab('Theme')}<div class="st-looks" role="radiogroup">${[['light', 'Light', 'thLight', 'setLight'], ['dark', 'Dark', 'thDark', 'setDark'], ['auto', 'Automatic', 'thAuto', 'setAuto']].map(([k, n, on, c]) => `<button class="st-look st-th {{ ${on} }}" role="radio" onClick="{{ ${c} }}">${thPrev(k)}<b>${n}</b></button>`).join('')}</div>
${lab('Colour')}<div class="st-looks">${[['Lumen blue', 'lookLumen', 'setLumen', '#1F5EFF', '#E8EEFF'], ['Warm paper', 'lookWarm', 'setWarm', '#9A5B2E', '#F6EEDD'], ['Dynamic colour', 'lookDyn', 'setDyn', '#4E6A3A', '#E4EBD8']].map(([n, on, c, a, b]) => `<button class="st-look {{ ${on} }}" onClick="{{ ${c} }}"><span class="st-sw" style="background:${b}"><i style="background:${a}"></i></span><b>${n}</b></button>`).join('')}</div>
<p class="sc-foot">Dynamic colour follows your wallpaper on Android 12 and later. Ink and highlighter colours never change.</p>
${lab('Pages')}${S.list([{ title: 'Pages in dark', sub: 'Dark paper with light ink at night; exports stay white', ...sw('darkPages') }, { title: 'E-ink mode', sub: 'For BOOX and other e-paper screens: no animation, no glow, larger targets', toggle: 'einkCls', onToggle: 'flipEink' }, { title: 'Eye comfort', sub: 'Warmer pages from 22:00 to 7:00', ...sw('eye') }])}
${lab('Fonts')}${S.list([{ icon: 'text_fields', title: 'Fonts in this library', sub: 'Markazi Text, Noto Naskh Arabic · used by 14 notes', chevron: true }, { icon: 'download', title: 'More fonts…', sub: 'A signed catalogue of open fonts, downloaded once into your library', chevron: true, onClick: A.toast('Opens More fonts') }, { icon: 'signal_cellular_alt', title: 'Download over mobile data', ...sw('fontsMobile') }])}
${lab('App icon')}<div class="st-icons">${['arch', 'paper', 'lighton', 'nib', 'stroke'].map((k, i) => `<button class="st-ic {{ ${A.on('icon', k)} }}" onClick="{{ ${A.x({ icon: k, $toast: 'App icon changed' })} }}" aria-label="App icon ${i + 1}">${require(L.P.LUMEN_KIT + '/brand').appIcon(k, 52)}</button>`).join('')}</div>`;
  P.general = `${lab('Library')}${S.list([{ icon: 'folder', title: 'Library folder', sub: 'Syncthing › Notes', chevron: true, onClick: A.h('tree', { sheet: 'tree' }) }, { icon: 'storage', title: 'Search index and cache', sub: 'In app storage, 84 MB. Never in your folder.', value: '' }])}
${lab('Language')}${S.list([{ icon: 'translate', title: 'App language', sub: '{{ langName }} · set in Android settings', trail: ms('open_in_new', 20, { flip: true }), onClick: A.toast('Opens Android settings › Apps › Inkstead › Language') }, { icon: 'spellcheck', title: 'Handwriting languages', sub: 'English, Dutch, Arabic', chevron: true }])}
${lab('PDF and ePub')}${S.list([{ title: 'Opening a new PDF', sub: 'Ask each time', trail: seg('pdf', [['ask', 'Ask'], ['read', 'Read'], ['write', 'Write']]) }].map((r) => ({ title: r.title, sub: r.sub, trail: r.trail })))}
${lab('Selection menu')}${S.list([{ title: 'Search the web with', value: 'DuckDuckGo', chevron: true }])}`;
  P.pen = `${lab('Stylus')}<div class="m-card st-pen">${ms('stylus', 28, { c: 'var(--m-p)' })}<span class="sc-grow"><b class="m-titleM" style="display:block">S Pen connected</b><span class="m-bodyM m-v">Pressure and tilt. Palm rejection on.</span></span></div>
${S.list([{ title: 'Stylus button', sub: 'Hold to erase (S Pen, USI, BOOX side button)', value: 'Erase', chevron: true }, { title: 'Palm rejection', sub: 'Ignore touches near the pen', ...sw('palm') }, { title: 'Draw with finger', sub: 'Off: one finger scrolls, the pen draws', ...sw('finger') }, { title: 'Writing hand', trail: seg('hand', [['left', 'Left'], ['right', 'Right']]) }])}
${lab('Pressure')}<div class="m-card st-curve"><svg viewBox="0 0 200 120" width="100%" height="120" aria-hidden="true"><path d="M10 110 L190 10" stroke="var(--m-olv)" stroke-dasharray="4 4" fill="none"/><path class="st-cv" sc-camel-d="{{ curveD }}" fill="none" stroke="var(--m-p)" stroke-width="3" stroke-linecap="round"/></svg>${seg('curve', [['soft', 'Soft'], ['even', 'Even'], ['firm', 'Firm']])}</div>
${lab('Tidy and aids')}${S.list([{ title: 'Hold to make a shape', ...sw('shape') }, { title: 'Circle to lasso', ...sw('lasso') }, { title: 'Scribble to erase', ...sw('scrib') }, { title: 'Four-finger tap fits everything', ...sw('four') }])}`;
  P.ai = `<div class="m-card hero glow st-aih"><div class="m-over">Settings · AI</div><div class="m-headlineS" style="margin-top:6px"><sc-if value="{{ aiOnB }}" hint-placeholder-val="{{ true }}">AI is on, on this ${A.phone ? 'phone' : 'tablet'}</sc-if><sc-if value="{{ aiOffB }}" hint-placeholder-val="{{ false }}">AI is off, on this ${A.phone ? 'phone' : 'tablet'}</sc-if> ${SC.aiTag()}</div><div class="m-bodyM m-v">Summaries and search help. Everything works without it.</div><div style="margin-top:14px">${S.btn('{{ aiBtn }}', { kind: 'tonal', onClick: A.h('aiT', { $toggle: 'aiOff' }) })}</div></div>
${lab('Per feature')}${S.list([{ title: 'Ask about your notes', ai: true, value: 'On device', chevron: true }, { title: 'Summaries and note views', ai: true, value: 'On device', chevron: true }, { title: 'Make cards from a note', ai: true, value: 'Ask each time', chevron: true }, { title: 'Keep the text of AI requests in the log', ...sw('ailog') }])}
<p class="sc-foot">An outside engine is only used after you see the exact text it would get and say yes.</p>`;
  P.study = `${lab('Reviews')}${S.list([{ title: 'Target retention', value: '90%', chevron: true }, { title: 'New cards per day', value: '20', chevron: true }, { title: 'Spread a backlog over', value: '5 days', chevron: true }, { title: 'Daily review reminder', ...sw('studyRem') }])}<p class="sc-foot">About 34 reviews a day at this setting.</p>`;
  P.audio = `${lab('Speech models')}${S.list([{ icon: 'download_done', title: 'Small · 75 MB', sub: 'Installed · fast, good for lectures', on: true }, { icon: 'download', title: 'Medium · 470 MB', sub: 'Better with accents. Download over Wi-Fi.', onClick: A.toast('Downloading Medium') }])}${lab('Recordings')}${S.list([{ title: 'Storage used', value: '1.2 GB' }, { title: 'Export subtitles as', value: 'WebVTT', chevron: true }])}`;
  P.privacy = `${lab('Lock')}${S.list([{ icon: 'fingerprint', title: 'Lock Inkstead with your screen lock', sub: 'Fingerprint, face or PIN', ...sw('applock') }, { icon: 'timer', title: 'Lock after', value: '5 min', chevron: true }, { icon: 'visibility_off', title: 'Hide content in recent apps', sub: 'FLAG_SECURE on locked notes', ...sw('secure') }])}
${lab('Android system')}${S.list([{ icon: 'manage_search', title: 'Titles in system search', sub: 'Note titles only, through AppSearch. Encrypted and locked items are never listed.', ...sw('sysSearch') }, { icon: 'assistant', title: 'Show notes to the assistant', sub: 'Find, open and add to notes through Android App Functions. Never encrypted or locked notes.', ...sw('assist') }])}
${lab('Encryption')}${S.list([{ icon: 'key', title: 'Library password', sub: 'Set · recovery code saved', chevron: true }, { icon: 'vpn_key', title: 'Device keys', sub: 'In Android Keystore on this device. Never in backups or files.' }])}
${lab('Data')}${S.list([{ title: 'Send crash reports', sub: 'Only after you read and approve each one', ...sw('crash') }, { title: 'Show notes in Android search and sharing', ...sw('index') }])}`;
  P.notif = `<sc-if value="{{ notifOff }}" hint-placeholder-val="{{ false }}">${SC.banner('notifications_off', 'Notifications are off for Inkstead in Android settings.', { tone: 'warn', action: 'Open', onAction: A.toast('Opens Android app settings › Notifications') })}</sc-if>${S.list([{ title: 'Task reminders', sub: 'Channel: Tasks', ...sw('nTask') }, { title: 'Daily review', sub: 'Channel: Study · 8:00', ...sw('nStudy') }, { title: 'Sync problems', sub: 'Channel: Sync', ...sw('nSync') }, { title: 'Recording in progress', sub: 'Shown while a recording runs (required by Android)' }])}<p class="sc-foot">Each kind is its own Android notification channel, so you can tune sound and priority there.</p>`;
  P.a11y = `${S.list([{ title: 'Text size', sub: 'Follows Android font size; Largest text is shown with the board settings', value: 'System' }, { title: 'Reduce motion', sub: 'Also follows Remove animations in Android', toggle: 'rmCls', onToggle: 'flipRm' }, { title: 'More contrast', sub: 'Stronger outlines, no glow', toggle: 'mcCls', onToggle: 'flipMc' }, { title: 'Read handwriting aloud with TalkBack', sub: 'Uses the recognised text', ...sw('tbInk') }])}`;
  P.keys = `<p class="m-bodyM m-v" style="margin:0 0 12px">ChromeOS and keyboards. Hold Ctrl to see these in any screen.</p>${S.list([['Ctrl N', 'New notebook'], ['Ctrl K', 'Quick switcher'], ['Ctrl F', 'Find in note'], ['Ctrl Z', 'Undo'], ['Ctrl Shift Z', 'Redo'], ['Ctrl ,', 'Settings'], ['Ctrl Shift N', 'Open in new window'], ['Right-click', 'Menu for a tile or selection']].map(([k, t]) => ({ title: t, trail: `<span class="sc-kbd no-tr" translate="no" dir="ltr">${k}</span>` })), { segmented: false })}`;
  P.about = `${S.list([{ title: 'Version', value: '1.0 (100)' }, { title: 'Licence', value: 'GPL-3.0-or-later' }, { title: 'No Google Play services', sub: 'One build for Play, F-Droid, BOOX and Huawei' }, { title: 'Source code', trail: ms('open_in_new', 20, { flip: true }) }, { title: 'Open source licences', chevron: true }])}`;
  P.sync = '';

  const pages = GROUPS.filter(([id]) => id !== 'sync').map(([id, , , title]) => ({ id, back: A.phone ? 'root' : undefined, title, body: P[id], first: !A.phone && id === 'look' }));
  const searchHit = `<sc-if value="{{ S.sq }}" hint-placeholder-val="{{ false }}">${S.list([{ icon: 'palette', title: 'Pages in dark', sub: 'Appearance', onClick: open('look') }, { icon: 'stylus', title: 'Palm rejection', sub: 'Pen and handwriting', onClick: open('pen') }])}</sc-if>`;
  let body;
  const states = (normal) => SC.stateSwitch(A, {
    normal,
    error: `${SC.banner('error', 'settings.json in your library could not be read. Defaults are in use; your file is untouched.', { tone: 'bad', action: 'Details', onAction: A.toast('Line 3: unexpected comma') })}${normal}`,
    offline: SC.banner('cloud_off', 'Offline. Settings that sync will update on your other devices later.', { tone: 'mute' }),
    denied: `${SC.banner('folder_off', 'Inkstead lost access to the library folder.', { tone: 'bad', action: 'Choose again', onAction: 'H.tree' })}${normal}`,
  });
  const overlay = `${SC.SY.picker(A, { key: 'tree', mode: 'tree', title: 'Choose a folder', path: ['Internal storage', 'Syncthing'], rootOn: 5, items: [{ name: 'Notes', sub: '214 items', on: 'pkOn' }, { name: 'Thesis backup', sub: '38 items' }], onUse: A.x({ dlg: 'grant' }) })}
${SC.SY.treeConfirm(A, { key: 'grant', folder: 'Notes', onAllow: A.x({ dlg: null, sheet: null, st: 'normal', $toast: 'Library folder: Syncthing › Notes' }) })}`;
  if (A.phone) {
    body = SC.frame(A, { active: 'none', overlay, raw: `<div class="sc-main" style="inset:32px 0 100px 0">${SC.screens(A, [{ id: 'root', first: true, title: 'Settings', actions: [{ icon: 'search', label: 'Search settings', onClick: A.h('sq', { $toggle: 'sq' }) }], body: states(`${searchHit}${rootList}`) }].concat(pages))}</div>` });
  } else {
    const listW = A.tab ? 360 : 300;
    body = SC.frame(A, { active: 'settings', overlay, raw: `<div class="sc-main" style="inset:32px 0 0 ${A.tab ? 296 : 96}px;display:flex"><div class="st-list sc-scroll" style="width:${listW}px"><h1 class="m-headlineM" style="margin:20px 8px 12px">Settings</h1>${S.searchBar({ placeholder: 'Search settings', trailing: [], onClick: 'H.sq' })}<div style="height:12px"></div>${searchHit}${rootList}</div><div class="st-detail sc-scroll"><div class="sc-zoom {{ bigCls }}">${states(SC.screens(A, pages))}</div></div></div>` });
  }
  const logic = `areaMore(s) { const SW = {}; ['darkPages','eye','palm','finger','shape','lasso','scrib','four','ailog','studyRem','applock','secure','crash','index','nTask','nStudy','nSync','tbInk','fontsMobile','sysSearch','assist'].forEach((k) => { SW[k] = s[k] ? 'on' : ''; });
    const c = s.curve || 'even'; const L = this.langId ? this.langId() : 'EN';
    return { SW, aiOnB: !s.aiOff, aiOffB: !!s.aiOff, aiBtn: s.aiOff ? 'Turn on' : 'Turn off', notifOff: !s.nTask && !s.nStudy, pkOn: 'on',
      langName: L === 'NL' ? 'Nederlands' : L === 'AR' ? 'العربية' : 'English',
      curveD: c === 'soft' ? 'M10 110 C 40 30, 100 14, 190 10' : c === 'firm' ? 'M10 110 C 110 106, 160 70, 190 10' : 'M10 110 C 60 80, 140 40, 190 10' }; }`;
  const css = L.CSS + `
.st-seg1{display:flex;padding:4px 0 8px}.st-seg1>*{flex:1}
.st-list{padding:0 12px 24px;border-inline-end:1px solid var(--m-olv);flex:none;box-sizing:border-box}
.st-detail{flex:1;min-width:0}
.st-detail .sc-tpage{max-width:720px}
.st-ctl{gap:12px}
.m-li .m-cbg{flex:none}
.st-looks{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}
.st-look{display:flex;flex-direction:column;align-items:center;gap:8px;padding:12px 8px;border-radius:20px;background:var(--m-s1);font-size:13px}
.st-look.on{background:var(--m-sc);box-shadow:inset 0 0 0 2px var(--m-p)}
.st-tp{position:relative;display:block;width:100%;max-width:150px;height:${A.phone ? 56 : 76}px;border-radius:12px;background:#fff;box-shadow:0 0 0 1px var(--m-olv);overflow:hidden}
.st-tp i{position:absolute;left:18%;height:4px;border-radius:2px;background:#1B1D24}.st-tp i:nth-child(1){top:30%;width:52%}.st-tp i:nth-child(2){top:46%;width:64%;opacity:.35}.st-tp i:nth-child(3){top:60%;width:40%;opacity:.35}
.st-tp.dark{background:#111216}.st-tp.dark i{background:#F2F3F7}
.st-tp.auto{background:linear-gradient(90deg,#fff 50%,#111216 50%)}.st-tp.auto i{background:linear-gradient(90deg,#1B1D24 50%,#F2F3F7 50%);background-size:${A.phone ? 'calc(100% * 1)' : '100%'} 100%}
.an[data-eink=on] .st-tp.dark,.an[data-eink=on] .st-tp.auto{background:#fff}.an[data-eink=on] .st-tp i{background:#000}
.st-sw{width:56px;height:56px;border-radius:50%;display:flex;align-items:center;justify-content:center}
.st-sw i{width:24px;height:24px;border-radius:50%}
.st-icons{display:flex;gap:12px;flex-wrap:wrap}
.st-ic{padding:6px;border-radius:20px}
.st-ic.on{background:var(--m-sc);box-shadow:inset 0 0 0 2px var(--m-p)}
.st-pen{display:flex;align-items:center;gap:14px;padding:14px 16px;margin-bottom:8px}
.st-curve{padding:12px 16px;display:flex;flex-direction:column;gap:10px;align-items:center}
.st-aih{padding:20px 22px;margin-bottom:4px}`;
  return SC.build(A, { title: 'Settings', body, logic, css, state: { view: A.home, sysSearch: true, palm: true, shape: true, lasso: true, scrib: true, four: true, secure: true, nTask: true, nStudy: true, nSync: true, applock: false, curve: 'even', hand: 'right', pdf: 'ask', icon: 'arch', aiOff: false, sq: false } });
}

const coverage = L.cov('Settings', [
  ['Theme light, dark, automatic, live', 'settings (theme)', 'Settings › Appearance'],
  ['Lumen blue, warm paper and Android dynamic colour', 'settings (look)', 'Settings › Appearance › Colour'],
  ['Pages in dark, eye comfort, e-ink mode', 'settings (paper), display', 'Settings › Appearance › Pages'],
  ['Fonts in the library, more fonts catalogue, download over mobile data', 'fonts', 'Settings › Appearance › Fonts'],
  ['Titles in Android system search (AppSearch), never encrypted or locked items', 'system_search', 'Settings › Privacy › Android system'],
  ['Show notes to the assistant (Android App Functions)', 'assistant', 'Settings › Privacy › Android system'],
  ['Alternate app icons', 'settings (icon)', 'Settings › Appearance › App icon'],
  ['Library folder through the Android file picker', 'library (root, SAF)', 'Settings › General › Library folder'],
  ['Per-app language in Android settings', 'i18n', 'Settings › General › App language'],
  ['Default for opening a new PDF: ask, read or write', 'pdf (companion notebook)', 'Settings › General › PDF and ePub'],
  ['Search the web engine for the selection menu', 'selection', 'Settings › General › Selection menu'],
  ['Stylus button (S Pen, USI, BOOX side button), palm rejection, finger drawing, hand', 'touch.arbiter', 'Settings › Pen and handwriting'],
  ['Pressure curve with live preview', 'ink (pressure), display', 'Settings › Pen › Pressure'],
  ['Hold to shape, circle to lasso, scribble to erase, four-finger tap', 'ink.aids, touch.arbiter, circle', 'Settings › Pen › Tidy and aids'],
  ['AI on or off, per feature, AI log (labelled AI)', 'ai.config, ai.log', 'Settings › AI (glow: aurora)'],
  ['FSRS retention, new cards, backlog, reminder', 'study.fsrs', 'Settings › Study'],
  ['Speech models and recordings storage, subtitle export', 'audio.models, audio.store', 'Settings › Audio and speech'],
  ['App lock with the screen lock, hide content in recents', 'platform (BiometricPrompt, FLAG_SECURE)', 'Settings › Privacy and security'],
  ['Library password and device keys in Android Keystore', 'crypto (vault), secrets', 'Settings › Privacy › Encryption'],
  ['Notification channels per kind; notifications off in Android', 'platform (notifications)', 'Settings › Notifications'],
  ['Accessibility: system font size, reduce motion, more contrast, TalkBack reads handwriting', 'a11y', 'Settings › Accessibility'],
  ['Keyboard shortcuts with Ctrl and right-click (ChromeOS)', 'platform (keyboard)', 'Settings › Keyboard and mouse'],
  ['No Google Play services; one build for every store', 'platform', 'Settings › About'],
  ['settings.json unreadable: defaults, file untouched', 'settings (store)', 'Settings › state Error', 'error'],
]);
module.exports = { build, coverage, portrait: true };
