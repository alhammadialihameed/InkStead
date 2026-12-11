// SPDX-License-Identifier: GPL-3.0-or-later
// First run (Android): welcome with the app language (per-app language), where notes live through the system
// folder picker (ACTION_OPEN_DOCUMENT_TREE + persisted access), writing hand with a practice strip and stylus
// detection (S Pen, USI, BOOX side button, palm rejection), sync route without Google services, then the
// library with "Your library is ready". "I already use Inkstead": camera permission, scan, compare, receive.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;
const B = require(L.P.LUMEN_KIT + '/brand');
const K = require(L.P.LUMEN_KIT + '/ink');

function build(dev) {
  const A = SC.area(dev, 'FirstRun'); A.home = 'welcome';
  const go = (v, extra = {}) => A.x(Object.assign({ fr: v }, extra));
  const steps = (n) => `<div class="fr-steps" aria-label="Step ${n} of 4">${[1, 2, 3, 4].map((i) => `<i class="${i <= n ? 'on' : ''}"></i>`).join('')}</div>`;
  const head = (n, back, title, sub) => `<div class="fr-top">${S.ib('arrow_back', 'Back', { onClick: go(back) })}${steps(n)}<span style="width:48px"></span></div><h1 class="m-headlineM fr-h">${title}</h1><p class="m-bodyL m-v fr-sub">${sub}</p>`;
  const page = (v, inner, first) => `<sc-if value="{{ ${A.is('fr', v)} }}" hint-placeholder-val="{{ ${!!first} }}"><section class="fr-page" data-mo-view>${inner}</section></sc-if>`;

  const promises = ['Every notebook is a file you can open without us', 'Works offline, syncs when you want it to', 'Bring your notes from the app you use now'];
  // Welcome, as on Apple Lumen: no card; the Lumen light fills the page (aura behind the column, see fr-aura below),
  // the signature scribble and the display headline with its gradient second line.
  const welcome = `<div class="fr-wel"><div class="fr-hero"><span class="fr-logo">${B.appIcon('arch', A.phone ? 72 : 88)}</span>
<svg class="fr-sig mo-ink" width="200" height="56" viewBox="0 0 200 56" aria-hidden="true"><path class="ink" style="--len:380" d="M6 40 C 22 10, 34 10, 40 34 S 58 52, 66 26 S 88 8, 96 34 S 118 50, 128 24 S 150 10, 160 32 S 182 44, 194 18" fill="none" stroke="var(--m-p)" stroke-width="4" stroke-linecap="round"/></svg>
<div class="m-over fr-eyebrow">Welcome to Inkstead</div><h1 class="fr-h1">Your notes, by pen,<br><span class="fr-grad">in plain files.</span></h1></div>
<ul class="fr-prom mo-stagger">${promises.map((p, i) => `<li>${ms(['description', 'cloud_off', 'move_to_inbox'][i], 22, { c: 'var(--m-p)' })}<span>${p}</span></li>`).join('')}</ul>
<div class="fr-lang">${ms('translate', 20)}<span class="m-bodyM m-v">App language</span><span class="no-tr" translate="no"><div class="m-cbg" role="group" aria-label="Language">${[['English', 'lgEN', 'setEN'], ['Nederlands', 'lgNL', 'setNL'], ['العربية', 'lgAR', 'setAR']].map(([l, on, c]) => `<button class="m-btn tonal xs {{ ${on} }}" onClick="{{ ${c} }}">${l}</button>`).join('')}</div></span></div>
<div class="fr-acts">${S.btn('Start', { size: 'm', onClick: go('where'), cls: 'fr-wide' })}${S.btn('I already use Inkstead', { kind: 'tonal', size: 'm', onClick: A.h('join', { dlg: 'cam' }), cls: 'fr-wide' })}</div>
<p class="m-bodyS m-v" style="text-align:center;margin:12px 0 0">No account. No tracking. No Google services needed.</p></div>`;

  const where = `${head(1, 'welcome', 'Where should your notes live?', 'Inkstead keeps your library as a normal folder. You can move it later.')}
<div class="fr-list">${SC.radio('On this device', 'Internal storage › Documents › Inkstead', A.on('loc', 'device'), A.x({ loc: 'device' }), { icon: 'smartphone' })}
${SC.radio('Choose a folder…', 'Any folder the Android file picker can open: SD card, Syncthing, Nextcloud, a USB drive', A.on('loc', 'folder'), A.x({ loc: 'folder', sheet: 'tree' }), { icon: 'folder_open' })}
<sc-if value="{{ S.picked }}" hint-placeholder-val="{{ false }}"><div class="sc-ban info m-a-rise">${ms('folder', 22)}<span class="t">Chosen: <b>Syncthing › Notes</b>. Existing .md files there stay as they are and show up in your library.</span></div></sc-if>
${SC.radio('From another device', 'Pair with a device that has your library', A.on('loc', 'pair'), A.h('join', { dlg: 'cam' }), { icon: 'devices' })}</div>
<p class="m-bodyS m-v">You can move the library later in Settings › General › Library. The search index stays in app storage, never in your folder.</p>
<div class="fr-foot">${S.btn('Continue', { size: 'm', onClick: go('hand'), cls: 'fr-wide' })}</div>`;

  const hand = `${head(2, 'where', 'Which hand do you write with?', 'So your palm can rest on the screen and the toolbar stays out of the way.')}
<div class="fr-hands">${['left', 'right'].map((h) => `<button class="fr-hand {{ ${A.on('hand', h)} }}" onClick="{{ ${A.x({ hand: h })} }}">${ms(h === 'left' ? 'front_hand' : 'back_hand', 36)}<b>${h === 'left' ? 'Left hand' : 'Right hand'}</b></button>`).join('')}</div>
<div class="m-bodyS m-v" style="margin:16px 0 6px">Practice strip · not saved</div>
<div class="page paper-lined fr-strip" aria-label="Practice strip"><span class="hand ic-a fr-name">Write your name</span>${S.ib('delete', 'Clear', { style: 'position:absolute;top:4px;inset-inline-end:4px' })}</div>
<div class="m-card fr-pen">${ms('stylus', 22, { c: 'var(--m-p)' })}<span class="sc-grow"><b class="m-titleS" style="display:block">Stylus found: S Pen</b><span class="m-bodyS m-v">Palm rejection is on. The side button erases while held; on BOOX the side button does the same. USI pens work the same way.</span></span></div>
<div class="fr-foot">${S.btn('Continue', { size: 'm', onClick: go('sync'), cls: 'fr-wide' })}</div>`;

  const routes = [['wifi', 'Same Wi-Fi', 'Devices on your network sync directly', '#12A594'], ['folder_shared', 'A folder you already sync', 'Syncthing, Nextcloud app or any folder in the file picker', '#2F6FDB'], ['dns', 'Your own server', 'WebDAV or Nextcloud', '#5B6170'], ['cloud_sync', 'Sync Plus', 'Inkstead sync service, optional subscription', '#6A4BD8'], ['block', 'Not now', 'Only this phone. Change it in Settings.', '#8B8D98']];
  const cta = { wifi: 'Use same Wi-Fi only', folder_shared: 'Choose the folder', dns: 'Connect a server', cloud_sync: 'Continue with Sync Plus', block: 'Continue' };
  const sync = `${head(3, 'hand', 'How should your devices sync?', 'Pick one now or later. Every route is end-to-end encrypted. None needs an account with us or Google.')}
<sc-if value="{{ ${A.is('st', 'offline')} }}" hint-placeholder-val="{{ false }}">${SC.banner('wifi_off', 'No network right now. Pick a route; Inkstead connects when you are back online.', { tone: 'mute' })}</sc-if>
<div class="fr-list">${routes.map(([ic, t, s, c]) => SC.radio(t, s, A.on('route', ic), A.x({ route: ic }), { icon: ic, bg: `color-mix(in srgb,${c} 18%,transparent)`, c })).join('')}</div>
<p class="m-bodyS m-v">Device keys stay in the Android Keystore on this phone. Nothing is sent to Google.</p>
<div class="fr-foot">${routes.map(([ic]) => `<sc-if value="{{ ${A.is('route', ic)} }}" hint-placeholder-val="{{ ${ic === 'dns'} }}">${S.btn(cta[ic], { size: 'm', onClick: A.x({ fr: 'prep', $seq: [[1600, { fr: 'ready', readyRoute: ic }]] }), cls: 'fr-wide' })}</sc-if>`).join('')}</div>`;

  const prep = `<div class="fr-center">${S.loading(64)}<h1 class="m-headlineS">Setting up your library</h1><p class="m-bodyM m-v">Making the folder, the welcome notebook and the search index.</p>${S.wavy(0.6, 260, { id: 'fr', label: 'Setting up' })}</div>`;

  const scan = `<div class="fr-top">${S.ib('arrow_back', 'Back', { onClick: go('welcome') })}<span style="flex:1"></span></div><h1 class="m-headlineM fr-h">Join your library</h1><p class="m-bodyL m-v fr-sub">On a device that already has Inkstead, open Settings › Sync and devices › Add a device.</p>
<div class="fr-cam"><div class="fr-vf"><i></i><i></i><i></i><i></i><div class="fr-scanline"></div></div><span>Point the camera at the code</span></div>
<div class="fr-foot">${S.btn('Type the code instead', { kind: 'tonal', size: 'm', onClick: go('compare'), cls: 'fr-wide' })}${S.btn('Code found', { size: 'm', onClick: go('compare'), cls: 'fr-wide' })}</div>`;
  const compare = `<div class="fr-top">${S.ib('arrow_back', 'Back', { onClick: go('scan') })}<span style="flex:1"></span></div><h1 class="m-headlineM fr-h">Does Sam's tablet show this code?</h1><p class="m-bodyL m-v fr-sub">Both screens show the same six digits when nobody is in between.</p>
<div class="fr-code num no-tr" translate="no" dir="ltr">482 917</div>
<div class="fr-foot">${S.btn('Yes, it matches', { size: 'm', onClick: A.x({ fr: 'recv', $seq: [[1800, { fr: 'ready', readyRoute: 'join' }]] }), cls: 'fr-wide' })}${S.btn('No, cancel', { kind: 'text', size: 'm', onClick: go('welcome'), cls: 'fr-wide' })}</div>`;
  const recv = `<div class="fr-center">${S.wavyRing ? S.wavyRing(0.45, 96) : ''}<h1 class="m-headlineS">Receiving your library</h1><p class="m-bodyM m-v">48 items · 212 MB · from Sam's tablet over Same Wi-Fi</p>${S.wavy(0.45, 260, { id: 'rv', label: 'Receiving' })}</div>`;

  const ready = `<div class="fr-ready"><div class="m-card fr-rcard m-a-rise">${ms('check_circle', 32, { c: 'var(--m-ok)', f: 1 })}<span class="sc-grow"><b class="m-titleL" style="display:block">Your library is ready</b><span class="m-bodyM m-v">{{ readyText }} A welcome notebook shows the basics.</span>
<div class="sc-chips" style="margin-top:12px">${S.btn('Open the library', { onClick: A.toast('Opens Notes') })}${S.btn('Bring your notes along', { kind: 'tonal', onClick: A.toast('Opens Import') })}${S.btn('Add a device', { kind: 'text', onClick: A.toast('Opens Sync › Add a device') })}</div></span></div>
<div class="fr-tiles">${L.tile('welcome', 132, 170, 'Welcome to Inkstead', 'Just now', { onClick: A.toast('Opens Welcome to Inkstead') })}${L.tile('blank', 132, 170, 'My first notebook', 'Just now', { onClick: A.toast('Opens My first notebook') })}</div>
${SC.banner('notifications', 'Want reminders for tasks and reviews? Android asks once.', { tone: 'info', action: 'Allow', onAction: A.x({ dlg: 'notif' }) })}</div>`;

  const errorB = SC.emptyBlock({ icon: 'folder_off', tone: 'err', title: 'Inkstead cannot write to that folder', body: 'Android gave read-only access to Syncthing › Notes. Choose the folder again and allow access, or keep the library on this device.', actions: [{ label: 'Choose again', onClick: A.x({ st: 'normal', fr: 'where', sheet: 'tree' }) }, { label: 'Use this device', onClick: A.x({ st: 'normal', fr: 'hand', loc: 'device' }) }] });
  const deniedB = SC.emptyBlock({ icon: 'no_photography', tone: 'mute', title: 'Camera is off for Inkstead', body: 'Scanning the pairing code needs the camera. You can type the six-digit code instead, or turn the camera on in Android settings.', actions: [{ label: 'Type the code', onClick: A.x({ st: 'normal', fr: 'compare' }) }, { label: 'Open Android settings', onClick: A.toast('Opens Android app settings › Permissions') }] });

  const flow = `${page('welcome', welcome, true)}${page('where', where)}${page('hand', hand)}${page('sync', sync)}${page('prep', prep)}${page('scan', scan)}${page('compare', compare)}${page('recv', recv)}`;
  const content = SC.stateSwitch(A, {
    normal: `<sc-if value="{{ notReady }}" hint-placeholder-val="{{ true }}"><sc-if value="{{ ${A.is('fr', 'welcome')} }}" hint-placeholder-val="{{ true }}"><div class="fr-aura" aria-hidden="true"><i class="fr-a1"></i><i class="fr-a2"></i><i class="fr-ring r1"></i><i class="fr-ring r2"></i><i class="fr-ring r3"></i><i class="fr-spark s1"></i><i class="fr-spark s2"></i><i class="fr-spark s3"></i></div></sc-if><div class="fr-col">${flow}</div></sc-if>`,
    loading: `<div class="fr-col">${prep}</div>`, error: `<div class="fr-col">${errorB}</div>`, denied: `<div class="fr-col">${deniedB}</div>`,
  });
  const overlay = `${SC.SY.picker(A, { key: 'tree', mode: 'tree', title: 'Choose a folder', path: ['Internal storage', 'Syncthing'], rootOn: 5,
    items: [{ name: 'Notes', sub: '214 items · .md and .inkj', icon: 'folder', on: A.on('pk', 'notes'), pick: A.x({ pk: 'notes' }) }, { name: 'Photos', sub: '1 204 items', on: A.on('pk', 'photos'), pick: A.x({ pk: 'photos' }) }, { name: 'Thesis backup', sub: '38 items', on: A.on('pk', 'th'), pick: A.x({ pk: 'th' }) }],
    onUse: A.x({ dlg: 'grant' }) })}
${SC.SY.treeConfirm(A, { key: 'grant', folder: 'Notes', onAllow: A.x({ dlg: null, sheet: null, picked: true, loc: 'folder' }) })}
${SC.SY.permission(A, { key: 'cam', icon: 'photo_camera', ask: 'Allow Inkstead to take pictures and record video?', api: 'Android system dialog · CAMERA', allow: { fr: 'scan' }, once: { fr: 'scan' }, deny: { st: 'denied' }, allowLabel: 'While using the app' })}
${SC.SY.permission(A, { key: 'notif', icon: 'notifications', ask: 'Allow Inkstead to send you notifications?', api: 'Android system dialog · POST_NOTIFICATIONS', allow: { $toast: 'Reminders on' }, deny: { $toast: 'Reminders stay off. Change it in Settings › Notifications.' } })}`;

  // Library behind "ready": the real shell with its navigation, shown once the flow ends.
  const lib = `<sc-if value="{{ isReady }}" hint-placeholder-val="{{ false }}">${SC.frame(A, { active: 'notes', overlay: '', body: `<div class="${A.phone ? 'sc-pbody' : 'sc-tpage'}"><h1 class="m-headlineL" style="margin:${A.phone ? 16 : 0}px 0 16px">All notes</h1>${ready}</div>` }).replace(/<button class="sc-bsb"[\s\S]*$/, '</div>')}</sc-if>`;
  const body = `${lib}<sc-if value="{{ notReady }}" hint-placeholder-val="{{ true }}">${SC.frame(A, { noNav: true, overlay, body: content, states: ['normal', 'loading', 'error', 'offline', 'denied'] })}</sc-if>`;

  const logic = `areaMore(s) { const r = s.readyRoute; return { isReady: s.fr === 'ready', notReady: s.fr !== 'ready',
    readyText: r === 'join' ? 'Received from Sam\\'s tablet. Syncing over Same Wi-Fi.' : r === 'block' ? 'Your notes stay on this phone.' : r === 'wifi' ? 'Syncing over Same Wi-Fi.' : r === 'cloud_sync' ? 'Syncing with Sync Plus.' : r === 'folder_shared' ? 'Syncing through your folder.' : 'Syncing with your own server.' }; }`;
  const css = L.CSS + `
.fr-col{max-width:${A.phone ? 412 : 560}px;margin:0 auto;padding:${A.phone ? '8px 16px 32px' : '40px 24px 48px'};box-sizing:border-box;min-height:100%;display:flex;flex-direction:column}
.fr-page{display:flex;flex-direction:column;flex:1}
.fr-top{display:flex;align-items:center;gap:8px;margin:0 -12px 8px}
.fr-steps{flex:1;display:flex;gap:6px}
.fr-steps i{height:4px;flex:1;border-radius:2px;background:var(--m-s4)}
.fr-steps i.on{background:var(--m-p)}
.an .fr-steps i{transition:background-color 200ms linear}
.fr-h{margin:8px 0 6px}
.fr-sub{margin:0 0 20px}
.fr-list{display:flex;flex-direction:column;gap:10px;margin-bottom:14px}
.fr-foot{margin-top:auto;padding-top:24px;display:flex;flex-direction:column;gap:8px}
.fr-wide{width:100%}
.fr-wel{display:flex;flex-direction:column;gap:16px;padding-top:${A.phone ? 24 : 40}px}
.fr-hero{padding:${A.phone ? '8px 8px 4px' : '12px 0 8px'};text-align:center;display:flex;flex-direction:column;align-items:center}
.fr-col{position:relative;z-index:1}
.fr-eyebrow{color:var(--m-p);margin-top:8px}
.fr-h1{margin:10px 0 0;font-weight:700;font-size:${A.phone ? 40 : 56}px;line-height:1.04;letter-spacing:${A.phone ? -1.2 : -2}px;color:var(--m-on)}
.fr-grad{background:linear-gradient(90deg,#1F5EFF,#5B3FD6);-webkit-background-clip:text;background-clip:text;color:transparent;padding-bottom:4px}
[lang=ar] .fr-grad{padding:.2em 0 .45em}
.an[data-theme=dark] .fr-grad{background-image:linear-gradient(90deg,#7DA3FF,#B9A8FF)}
.an[data-contrast=more] .fr-grad,.an[data-eink=on] .fr-grad{background:none;color:var(--m-p)}
/* Aura: Compose Box with Brush.radialGradient circles and thin ring outlines (drawBehind), a slow infinite transition; still with reduced motion, gone with more contrast and e-ink. */
.fr-aura{position:absolute;inset:0;overflow:hidden;pointer-events:none;z-index:0;direction:ltr}
.fr-aura>i{position:absolute;display:block;border-radius:50%}
.fr-a1{left:50%;top:calc(100% - ${A.phone ? 460 : A.tabP ? 700 : 600}px);width:${A.phone ? 920 : 1300}px;height:${A.phone ? 920 : 1300}px;margin-left:-${A.phone ? 460 : 650}px;background:radial-gradient(closest-side,color-mix(in srgb,var(--m-p) 56%,transparent),color-mix(in srgb,var(--m-p) 26%,transparent) 38%,color-mix(in srgb,var(--m-p) 8%,transparent) 62%,transparent 78%);animation:fr-breathe 9s ease-in-out infinite alternate}
.fr-a2{left:-160px;top:-140px;width:520px;height:520px;background:radial-gradient(closest-side,color-mix(in srgb,#8FB0FF 34%,transparent),transparent)}
.fr-ring{left:50%;top:100%;border:1px solid color-mix(in srgb,var(--m-p) 24%,transparent);transform:translateY(-50%)}
.fr-ring.r1{width:${A.phone ? 440 : 700}px;height:${A.phone ? 440 : 700}px;margin-left:-${A.phone ? 220 : 350}px}
.fr-ring.r2{width:${A.phone ? 640 : 1000}px;height:${A.phone ? 640 : 1000}px;margin-left:-${A.phone ? 320 : 500}px;opacity:.7}
.fr-ring.r3{width:${A.phone ? 860 : 1320}px;height:${A.phone ? 860 : 1320}px;margin-left:-${A.phone ? 430 : 660}px;opacity:.45}
.fr-spark{width:6px;height:6px;background:var(--m-p);box-shadow:0 0 14px 4px color-mix(in srgb,var(--m-p) 45%,transparent)}
.fr-spark.s1{left:16%;top:24%}.fr-spark.s2{left:83%;top:16%;width:4px;height:4px}.fr-spark.s3{left:88%;top:58%;width:4px;height:4px}
@keyframes fr-breathe{from{transform:scale(1)}to{transform:scale(1.06) translateY(-14px)}}
.an[data-motion=reduced] .fr-aura>i{animation:none!important}
.an[data-contrast=more] .fr-aura,.an[data-eink=on] .fr-aura{display:none}
.fr-logo{display:flex;margin-bottom:8px}
.fr-sig{margin:4px 0 6px}
.fr-prom{list-style:none;margin:0;padding:0 4px;display:flex;flex-direction:column;gap:12px}
.fr-prom li{display:flex;gap:12px;align-items:center;font-size:15px;line-height:20px}
${A.tab ? '.fr-wel .fr-prom{flex-direction:row;gap:20px;margin:0 -60px}.fr-wel .fr-prom li{flex:1;align-items:flex-start;font-size:14px}' : ''}
.fr-lang{display:flex;align-items:center;gap:10px;flex-wrap:wrap;padding:0 4px}
.fr-acts{display:flex;flex-direction:column;gap:8px;margin-top:8px}
.fr-hands{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.fr-hand{height:120px;border-radius:24px;background:var(--m-s1);box-shadow:inset 0 0 0 1px var(--m-olv);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;font-size:15px}
.fr-hand.on{background:var(--m-sc);box-shadow:inset 0 0 0 2px var(--m-p);color:var(--m-onsc)}
.fr-strip{position:relative;height:120px;border-radius:16px;--gap:36px;--top:0;overflow:hidden;box-shadow:inset 0 0 0 1px var(--m-olv)}
.fr-name{position:absolute;inset:34px auto auto 16px;font-size:28px;line-height:36px}
.fr-pen{display:flex;gap:12px;align-items:flex-start;padding:14px 16px;margin-top:14px}
.fr-center{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;gap:12px;min-height:${A.phone ? 700 : 600}px}
.fr-center p{margin:0}
.fr-cam{margin:8px 0;height:${A.phone ? 360 : 420}px;border-radius:28px;background:#111418;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:20px;color:#fff;font-size:14px}
.fr-vf{width:200px;height:200px;position:relative}
.fr-vf>i{position:absolute;width:36px;height:36px;border:4px solid #fff}
.fr-vf>i:nth-child(1){inset:0 auto auto 0;border-width:4px 0 0 4px;border-radius:14px 0 0 0}
.fr-vf>i:nth-child(2){inset:0 0 auto auto;border-width:4px 4px 0 0;border-radius:0 14px 0 0}
.fr-vf>i:nth-child(3){inset:auto auto 0 0;border-width:0 0 4px 4px;border-radius:0 0 0 14px}
.fr-vf>i:nth-child(4){inset:auto 0 0 auto;border-width:0 4px 4px 0;border-radius:0 0 14px 0}
.fr-scanline{position:absolute;inset:50% 12px auto 12px;height:2px;background:#8FB0FF;animation:fr-scan 2s ease-in-out infinite alternate}
@keyframes fr-scan{from{transform:translateY(-80px)}to{transform:translateY(80px)}}
.an[data-motion=reduced] .fr-scanline{animation:none}
.fr-code{font-size:48px;line-height:56px;font-weight:700;letter-spacing:6px;text-align:center;margin:40px 0}
.fr-ready{display:flex;flex-direction:column;gap:20px}
.fr-rcard{display:flex;gap:16px;padding:18px 20px;align-items:flex-start}
.fr-tiles{display:flex;gap:20px}`;
  return SC.build(A, { title: 'First run', body, logic, css, state: { fr: 'welcome', loc: 'folder', hand: 'right', route: 'dns', pk: 'notes', picked: false } });
}

const coverage = L.cov('FirstRun', [
  ['Welcome with promises, Start and "I already use Inkstead"', 'onboarding', 'FirstRun › Welcome (glow: welcome hero)'],
  ['App language on first run (Android per-app language)', 'i18n', 'FirstRun › Welcome › App language EN / NL / AR'],
  ['Choose the library folder through the Android file picker with persisted access', 'library (root, SAF)', 'FirstRun › Where › Choose a folder… → picker → Allow access dialog'],
  ['Library on this device', 'library (root)', 'FirstRun › Where › On this device'],
  ['Folder not writable', 'library (root)', 'FirstRun › state Error', 'error'],
  ['Writing hand with a practice strip', 'ink (handedness)', 'FirstRun › Which hand'],
  ['Stylus detection and palm rejection (S Pen, USI, BOOX side button)', 'touch.arbiter', 'FirstRun › Which hand › Stylus found'],
  ['Sync route without Google services: Same Wi-Fi, synced folder, WebDAV / Nextcloud, Sync Plus, Not now', 'sync (routes)', 'FirstRun › How should your devices sync'],
  ['Device keys in Android Keystore', 'secrets (SecretStore)', 'FirstRun › sync step footnote'],
  ['Join an existing library: camera permission, scan, compare code, receive', 'sync.pair', 'FirstRun › I already use Inkstead → camera dialog → scan → compare → receive'],
  ['Camera denied while pairing: type the code instead', 'sync.pair', 'FirstRun › state No permission', 'denied'],
  ['Library ready with welcome notebook and next steps', 'onboarding', 'FirstRun › ready'],
  ['Notification permission asked in context, once', 'platform (notifications)', 'FirstRun › ready › Allow'],
]);
module.exports = { build, coverage, portrait: false };
