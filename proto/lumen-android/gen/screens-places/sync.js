// SPDX-License-Identifier: GPL-3.0-or-later
// Sync and devices (Android): status hero (synced, syncing, offline with changes waiting, problem), devices with
// last seen, device detail with fingerprint and revoke, add a device (show a QR, Same Wi-Fi discovery, compare
// the code, type a code), routes without Google services (Same Wi-Fi, a synced folder through the file picker,
// WebDAV / Nextcloud, Sync Plus), keys in Android Keystore and the recovery code, the missing-keys recovery after a
// phone restore (SecretsMissing), background sync and the battery optimisation exemption, diagnostics, sync off.
'use strict';
const L = require('./lib');
const { SC, S, ms } = L;

// The board's own device is "This …"; on a tablet board that is the tablet, and the phone is Sam's other device.
let DEVS;
const devsFor = (phone) => [['tab', 'tablet', phone ? 'Sam\'s tablet' : 'This tablet', 'Android 15 · this library', phone ? 'Now' : 'This device', true], ['phone', 'smartphone', phone ? 'This phone' : 'Sam\'s phone', 'Pixel 9 · Android 16', phone ? 'This device' : 'Now', true], ['boox', 'chrome_reader_mode', 'BOOX Note Air', 'E-ink · Android 13', '2 h ago', false], ['cb', 'laptop_chromebook', 'Chromebook', 'ChromeOS', '3 days ago', false]];

function build(dev) {
  DEVS = devsFor(dev === 'phone');
  const A = SC.area(dev, 'Sync'); A.home = 'home';
  const W = A.wide;
  const go = (id) => SC.go(A, id);
  // Device and route colours as on the Apple Sync list (filled tile, white glyph).
  const DEV_C = { tab: '#1F5EFF', phone: '#46A758', boox: '#5B6B8C', cb: '#8B8D98' };
  // Tablet: the Lumen sync orb at the inline end of the hero (Compose: Canvas drawCircle rings + Brush.radialGradient glow, check icon on top).
  const orb = A.phone ? '' : `<sc-if value="{{ ${A.is('sync', 'ok')} }}" hint-placeholder-val="{{ true }}"><span class="sy2-orb" aria-hidden="true"><i class="r1"></i><i class="r2"></i><i class="d1"></i><i class="d2"></i><i class="d3"></i><b>${ms('check', 34, { c: '#fff' })}</b></span></sc-if>`;
  const statusCard = `<div class="m-card hero glow sy2-hero {{ syncLive }}">${orb}
<sc-if value="{{ ${A.is('sync', 'ok')} }}" hint-placeholder-val="{{ true }}"><div class="sc-row mo-reveal">${ms('cloud_done', 40, { c: 'var(--m-ok)' })}<span class="sc-grow"><div class="m-over">Sync</div><div class="m-headlineS">Synced · 3 devices</div><div class="m-bodyM m-v">End-to-end encrypted · last change 9:41 · Your own server</div></span></div></sc-if>
<sc-if value="{{ ${A.is('sync', 'run')} }}" hint-placeholder-val="{{ false }}"><div class="sc-row mo-reveal">${S.loading(44)}<span class="sc-grow"><div class="m-over">Sync</div><div class="m-headlineS">Syncing 12 changes</div><div class="m-bodyM m-v">Lecture 14 and 11 more</div>${S.wavy(0.4, W ? 360 : 240, { id: 'sr', label: 'Syncing' })}</span></div></sc-if>
<sc-if value="{{ ${A.is('sync', 'off')} }}" hint-placeholder-val="{{ false }}"><div class="sc-row mo-reveal">${ms('cloud_off', 40, { c: 'var(--m-onv)' })}<span class="sc-grow"><div class="m-over">Sync</div><div class="m-headlineS">Offline · 4 changes waiting</div><div class="m-bodyM m-v">They are safe on this device and go out when you are back online.</div></span></div></sc-if>
<sc-if value="{{ ${A.is('sync', 'err')} }}" hint-placeholder-val="{{ false }}"><div class="sc-row mo-reveal">${ms('sync_problem', 40, { c: 'var(--m-err)' })}<span class="sc-grow"><div class="m-over">Sync</div><div class="m-headlineS">Sync paused</div><div class="m-bodyM m-v">The server said 507: storage full. Nothing was lost.</div></span></div></sc-if>
<div class="sc-chips" style="margin-top:16px">${S.btn('Sync now', { icon: 'sync', onClick: A.x({ sync: 'run', $seq: [[1800, { sync: 'ok', $toast: 'Synced' }]] }) })}${S.btn('Add a device', { kind: 'tonal', icon: 'add', onClick: A.h('add', { sheet: 'add', addStep: 'show' }) })}</div>
<div class="sy2-sim" data-pill>${[['ok', 'Synced'], ['run', 'Syncing'], ['off', 'Offline'], ['err', 'Problem']].map(([k, l]) => S.chip(l, { on: A.on('sync', k), onClick: A.x({ sync: k }) })).join('')}</div></div>`;
  const devList = S.list(DEVS.map(([id, ic, n, sub, seen, on]) => ({ icon: ic, iconBg: DEV_C[id], iconC: '#fff', title: n, sub: `${sub} · ${seen}`, chevron: true, onClick: A.x(Object.assign({ devSel: id }, A.phone ? { $push: 'device' } : { view: 'device' })) })));
  const home = `${statusCard}
<sc-if value="{{ S.battery }}" hint-placeholder-val="{{ true }}">${SC.banner('battery_alert', 'Android may pause sync in the background to save battery. Let Inkstead sync while the screen is off?', { tone: 'warn', action: 'Allow', onAction: A.h('bat', { dlg: 'battery' }) })}</sc-if>
${SC.sec('Devices', '<span class="m-bodyM m-v num">4</span>')}${devList}
${SC.sec('How it syncs')}${S.list([{ icon: 'dns', iconBg: '#5B6B8C', iconC: '#fff', title: 'Your own server', sub: 'nextcloud.example.org · WebDAV', chevron: true, onClick: go('route') }, { icon: 'key', iconBg: '#1B2547', iconC: '#fff', title: 'Keys and recovery code', sub: 'In Android Keystore on this phone', chevron: true, onClick: go('keys') }, { icon: 'history', iconBg: '#A07553', iconC: '#fff', title: 'Versions to keep', value: '30 days', chevron: true }, { icon: 'monitor_heart', iconBg: '#8B8D98', iconC: '#fff', title: 'Diagnostics', chevron: true, onClick: go('diag') }])}
<div style="margin-top:16px">${S.btn('Turn off sync on this device…', { kind: 'text', onClick: A.x({ dlg: 'off' }) })}</div>`;
  const routes = [['wifi', 'Same Wi-Fi', 'Devices find each other on your network (no internet needed)'], ['folder_shared', 'A folder you already sync', 'Syncthing, the Nextcloud app or any folder from the file picker'], ['dns', 'Your own server', 'WebDAV or Nextcloud'], ['cloud_sync', 'Sync Plus', 'Inkstead sync service, optional subscription']];
  const route = `${SC.radio}`.length ? `<div class="fr-list" style="display:flex;flex-direction:column;gap:10px">${routes.map(([ic, t, s]) => SC.radio(t, s, A.on('route', ic), ic === 'folder_shared' ? A.x({ route: ic, sheet: 'tree' }) : A.x({ route: ic }), { icon: ic })).join('')}</div>
<p class="sc-foot" style="padding-inline:0">Every route is end-to-end encrypted. None needs Google Play services or an account with Google.</p>
<sc-if value="{{ ${A.is('route', 'dns')} }}" hint-placeholder-val="{{ true }}"><div class="m-card" style="padding:16px;margin-top:12px;display:flex;flex-direction:column;gap:12px">${SC.field('Server address', 'https://nextcloud.example.org/remote.php/dav')}${SC.field('User name', 'sam')}${SC.field('App password', '••••••••••••')}<div class="sc-row">${S.btn('Check and save', { onClick: A.toast('Connected. Server keeps 30 days of versions.') })}${S.btn('Move to another server…', { kind: 'text' })}</div></div></sc-if>` : '';
  const devDetail = `<div class="m-card" style="padding:16px 18px;display:flex;gap:14px;align-items:center">${ms('{{ devIcon }}', 36)}<span class="sc-grow"><b class="m-titleL" style="display:block">{{ devName }}</b><span class="m-bodyM m-v">{{ devSub }}</span></span></div>
${S.list([{ title: 'Last seen', value: '{{ devSeen }}' }, { title: 'Fingerprint', sub: '<span class="no-tr num" translate="no" dir="ltr" style="font-family:monospace">7F3A 91C2 0B6E D4A8</span>' }, { title: 'Added', value: '12 Sep 2026' }, { title: 'Rename', chevron: true }])}
<div style="margin-top:16px">${S.btn('Remove this device…', { kind: 'tonal', icon: 'block', onClick: A.x({ dlg: 'revoke' }) })}</div><p class="sc-foot" style="padding-inline:0">Removing stops it from receiving new changes and rotates the library key.</p>`;
  const keys = `${S.list([{ icon: 'vpn_key', title: 'Device key', sub: `Android Keystore · hardware-backed · this ${A.phone ? 'phone' : 'tablet'} only` }, { icon: 'password', title: 'Recovery code', sub: 'Created 12 Sep. Shown once; keep it on paper.', chevron: true, onClick: A.x({ dlg: 'rcode' }) }, { icon: 'cloud_off', title: 'Not in Android backups', sub: 'Keys stay in noBackupFilesDir and the Keystore, so a restored phone asks for the recovery code' }])}
<div style="margin-top:16px">${S.btn('Simulate: phone restored from a backup', { kind: 'text', icon: 'restore', onClick: A.x({ st: 'error' }) })}</div>`;
  const diag = `${S.list([{ title: 'Route', value: 'WebDAV' }, { title: 'Last sync', value: '9:41' }, { title: 'Pending changes', value: '0' }, { title: 'Conflicts kept as copies', value: '1', chevron: true }, { title: 'Background sync', value: 'WorkManager · every 15 min' }, { title: 'Battery optimisation', value: '{{ batWord }}' }])}<div style="margin-top:16px">${S.btn('Copy report', { kind: 'tonal', icon: 'content_copy', onClick: A.toast('Report copied. It has no note text and no keys.') })}</div>`;
  const offCard = SC.emptyBlock({ icon: 'sync_disabled', tone: 'mute', title: 'Sync is off on this device', body: `Your library stays on this ${A.phone ? 'phone' : 'tablet'}. Turn sync on as the first device, or join a library you already have.`, actions: [{ label: 'Set up sync', onClick: A.x({ st: 'normal', view: A.phone ? 'home' : 'route', sheet: null }) }, { label: 'Pair with a code', onClick: A.x({ st: 'normal', sheet: 'add', addStep: 'type' }) }] });
  const missing = SC.emptyBlock({ icon: 'key_off', tone: 'err', title: `This ${A.phone ? 'phone' : 'tablet'} has no sync keys`, body: 'Android restored your library but not the keys: they never leave the Keystore. Enter your recovery code, or pair with another device. Inkstead will not make new keys on its own.', actions: [{ label: 'Enter recovery code', onClick: A.x({ dlg: 'recover' }) }, { label: 'Pair with another device', onClick: A.x({ st: 'normal', sheet: 'add', addStep: 'type' }) }] });

  const screens = [{ id: 'home', first: true, title: 'Sync and devices', body: home }, { id: 'device', back: 'home', title: '{{ devName }}', body: devDetail }, { id: 'route', back: 'home', title: 'How it syncs', body: route }, { id: 'keys', back: 'home', title: 'Keys and recovery code', body: keys }, { id: 'diag', back: 'home', title: 'Diagnostics', body: diag }];
  const main = (inner) => SC.stateSwitch(A, { normal: inner, empty: offCard, error: missing, loading: `${SC.loadingBlock('Checking the server')}`, offline: SC.banner('cloud_off', 'Offline. 4 changes wait on this device.', { tone: 'mute' }), denied: SC.emptyBlock({ icon: 'location_off', tone: 'mute', title: 'Nearby devices permission is off', body: 'Same Wi-Fi needs Android\'s Nearby devices permission to find your other devices. Other routes still work.', actions: [{ label: 'Open Android settings', onClick: A.toast('Opens Android app settings › Permissions') }, { label: 'Type a code instead', onClick: A.x({ st: 'normal', sheet: 'add', addStep: 'type' }) }] }) });

  const addBody = `<sc-if value="{{ ${A.is('addStep', 'show')} }}" hint-placeholder-val="{{ true }}"><div class="sy2-add"><p class="m-bodyM m-v" style="margin:0">On the new device: Inkstead › I already use Inkstead, then scan this code.</p>${SC.qr(11, 200)}<div class="num no-tr" translate="no" dir="ltr" style="font-size:22px;font-weight:700;letter-spacing:3px">ZK4M-82QD</div>
<div class="sc-ban info">${ms('wifi', 20)}<span class="t">Looking on Same Wi-Fi… found <b>Pixel 8</b></span>${S.btn('Use', { kind: 'text', onClick: A.x({ addStep: 'cmp' }) })}</div>${S.btn('Show a new code', { kind: 'text', onClick: A.toast('New code shown; the old one stops working') })}${S.btn('Type a code instead', { kind: 'text', onClick: A.x({ addStep: 'type' }) })}</div></sc-if>
<sc-if value="{{ ${A.is('addStep', 'type')} }}" hint-placeholder-val="{{ false }}"><div class="sy2-add">${SC.field('Code from the other device', 'ZK4M-82QD')}${S.btn('Continue', { onClick: A.x({ addStep: 'cmp' }) })}</div></sc-if>
<sc-if value="{{ ${A.is('addStep', 'cmp')} }}" hint-placeholder-val="{{ false }}"><div class="sy2-add"><p class="m-bodyM" style="margin:0">Does Pixel 8 show the same code?</p><div class="num no-tr" translate="no" dir="ltr" style="font-size:44px;font-weight:700;letter-spacing:5px">482 917</div>${S.btn('Yes, it matches', { onClick: A.x({ sheet: null, $toast: 'Pixel 8 added. Sending the library over Same Wi-Fi.' }) })}${S.btn('No, cancel', { kind: 'text', onClick: A.x({ sheet: null }) })}</div></sc-if>`;
  const overlay = `${SC.sheet(A, { key: 'add', title: 'Add a device', body: addBody })}
${SC.dialog(A, { key: 'battery', icon: 'battery_full', title: 'Let Inkstead run in the background?', text: 'Android asks this once. Sync then keeps going while the screen is off. It uses little battery: one short check every 15 minutes.', actions: [{ label: 'Deny', onClick: A.x({ dlg: null, battery: false }) }, { label: 'Allow', onClick: A.x({ dlg: null, battery: false, bat: true, $toast: 'Background sync on' }) }] })}
${SC.dialog(A, { key: 'revoke', title: 'Remove {{ devName }}?', text: 'It keeps what it has but gets nothing new. The library key changes on your other devices.', actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Remove', onClick: A.x({ dlg: null, $back: true, view: 'home', $toast: 'Device removed' }) }] })}
${SC.dialog(A, { key: 'off', title: 'Turn off sync on this device?', text: `Notes stay on this ${A.phone ? 'phone' : 'tablet'}. Other devices keep syncing with each other.`, actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Turn off', onClick: A.x({ dlg: null, st: 'empty' }) }] })}
${SC.dialog(A, { key: 'rcode', icon: 'password', title: 'Recovery code', body: '<div class="num no-tr" translate="no" dir="ltr" style="font:700 18px/28px monospace;text-align:center;margin:8px 0">K7QM 2XPA 9DFE R4T8 WN3C 6HJV</div><p class="m-bodyS m-v">Anyone with this code can read your library. Keep it on paper, not in a photo.</p>', actions: [{ label: 'Close', onClick: 'H.closeAll' }, { label: 'Make a new code', onClick: A.x({ dlg: null, $toast: 'New recovery code made; the old one no longer works' }) }] })}
${SC.dialog(A, { key: 'recover', title: 'Enter recovery code', body: SC.field('Recovery code', 'K7QM 2XPA 9DFE R4T8 WN3C 6HJV'), actions: [{ label: 'Cancel', onClick: 'H.closeAll' }, { label: 'Unlock', onClick: A.x({ dlg: null, st: 'normal', $toast: 'Keys restored into Android Keystore' }) }] })}
${SC.SY.picker(A, { key: 'tree', mode: 'tree', title: 'Choose a folder', path: ['Internal storage', 'Syncthing'], rootOn: 5, items: [{ name: 'Inkstead sync', sub: 'Empty folder', on: 'pkOn' }], onUse: A.x({ dlg: 'grant' }) })}
${SC.SY.treeConfirm(A, { key: 'grant', folder: 'Inkstead sync', onAllow: A.x({ dlg: null, sheet: null, $toast: 'Syncing through Syncthing › Inkstead sync' }) })}`;

  let body;
  if (A.phone) body = SC.frame(A, { active: 'none', overlay, raw: `<div class="sc-main" style="inset:32px 0 100px 0">${main(SC.screens(A, screens))}</div>` });
  else body = SC.frame(A, { active: 'sync', sync: 'ok', overlay, body: main(SC.screens(A, screens)) });
  const logic = `areaMore(s) { const D = ${JSON.stringify(Object.fromEntries(DEVS.map(([id, ic, n, sub, seen]) => [id, { ic, n, sub, seen }])))}; const d = D[s.devSel || 'tab'];
    return { syncLive: s.sync === 'run' ? 'mo-live' : '', devName: d.n, devIcon: d.ic, devSub: d.sub, devSeen: d.seen, batWord: s.bat ? 'Not optimised (allowed)' : 'Optimised', pkOn: 'on' }; }`;
  const css = L.CSS + `
.sy2-hero{padding:20px 22px;position:relative}
.sy2-orb{position:absolute;inset-inline-end:40px;top:50%;width:190px;height:190px;margin-top:-95px;pointer-events:none}
.sy2-orb i{position:absolute;border-radius:50%;display:block}
.sy2-orb .r1{inset:0;background:radial-gradient(closest-side,color-mix(in srgb,var(--m-p) 22%,transparent),transparent);border:1px solid color-mix(in srgb,var(--m-p) 22%,transparent)}
.sy2-orb .r2{inset:38px;border:1px dashed color-mix(in srgb,var(--m-p) 30%,transparent)}
.sy2-orb .d1,.sy2-orb .d2,.sy2-orb .d3{width:8px;height:8px;background:var(--m-p);box-shadow:0 0 10px 2px color-mix(in srgb,var(--m-p) 45%,transparent)}
.sy2-orb .d1{left:91px;top:-4px}.sy2-orb .d2{left:22px;top:128px}.sy2-orb .d3{left:178px;top:112px}
.sy2-orb b{position:absolute;left:63px;top:63px;width:64px;height:64px;border-radius:50%;display:grid;place-items:center;background:#2E9D5B;box-shadow:0 0 0 6px color-mix(in srgb,#2E9D5B 18%,transparent),0 8px 24px -6px color-mix(in srgb,#2E9D5B 60%,transparent)}
.an[data-eink=on] .sy2-orb,.an[data-contrast=more] .sy2-orb{display:none}
.sy2-sim{display:flex;gap:6px;flex-wrap:wrap;margin-top:14px;padding-top:12px;border-top:1px dashed var(--m-olv)}
.sy2-add{display:flex;flex-direction:column;align-items:center;gap:14px;text-align:center;padding:8px 0}
.sy2-add .sc-field{width:100%;text-align:start}`;
  return SC.build(A, { title: 'Sync', body, logic, css, state: { sync: 'ok', battery: true, route: 'dns', devSel: 'tab', addStep: 'show' } });
}

const coverage = L.cov('Sync', [
  ['Sync status: synced, syncing, offline with changes waiting, problem (glow: pulse)', 'sync.state', 'Sync › status hero with Synced / Syncing / Offline / Problem'],
  ['Devices with last seen; device detail, fingerprint, remove', 'sync.devices, sync.keys', 'Sync › Devices › device page'],
  ['Add a device: QR code, Same Wi-Fi discovery, compare code, type a code, new code', 'sync.pair', 'Sync › Add a device sheet'],
  ['Routes without Google services: Same Wi-Fi, synced folder (file picker), WebDAV / Nextcloud, Sync Plus', 'sync (routes), cloudfolder', 'Sync › How it syncs'],
  ['Move to another server', 'sync (routes)', 'Sync › How it syncs › Move to another server…'],
  ['Device keys in Android Keystore, recovery code, not in Android backups', 'secrets (SecretStore)', 'Sync › Keys and recovery code'],
  ['Missing keys after a restore: recovery code or pair, never silent new keys (SecretsMissing)', 'secrets (SecretsMissing)', 'Sync › state Error', 'error'],
  ['Background sync with WorkManager and the battery optimisation exemption', 'sync (scheduler)', 'Sync › battery banner → dialog; Diagnostics'],
  ['Diagnostics report without note text or keys', 'sync (diagnostics)', 'Sync › Diagnostics'],
  ['Turn off sync on this device; sync off with first-device and pair paths', 'sync.state', 'Sync › Turn off sync… → state Empty', 'empty'],
  ['Nearby devices permission denied for Same Wi-Fi', 'sync (discovery)', 'Sync › state No permission', 'denied'],
]);
module.exports = { build, coverage, portrait: false };
