// First run: Welcome -> where notes live -> writing hand with a practice strip you can draw on ->
// how to sync -> library with “Your library is ready”. Also the “I already use Inkstead” path
// (scan the code from another device, compare, receive the library).
'use strict';
const L = require('./lib');
const { S, K, icon, btn } = L;

function build(device) {
  const A = L.area(device); const P = A.ipad; const me = P ? 'iPad' : 'iPhone';
  A.home = 'welcome';
  const W = P ? 620 : 370;
  const step = (n) => `<div class="pl-steps" style="max-width:260px;margin:0 auto 26px">${[1, 2, 3].map((i) => `<i class="${i <= n ? 'on' : ''}"></i>`).join('')}</div>`;
  const head = (t, s) => `<h1 style="font:700 ${P ? 34 : 30}px/1.12 Inter;letter-spacing:-.8px;text-align:center">${t}</h1><div class="sec" style="font:400 17px/24px Inter;text-align:center;margin:10px auto 26px;max-width:480px">${s}</div>`;
  const choice = (key, v, ic, bg, t, s) => `<button class="pl-choice {{ ${A.on(key, v)} }}" onClick="{{ ${A.x({ [key]: v })} }}"><span class="pl-ic" style="background:${bg};color:#fff">${icon(ic, 22)}</span><span class="grow"><b style="font:600 17px Inter;display:block">${t}</b><span class="sec t-footnote">${s}</span></span><span class="pl-radio"></span></button>`;
  const page = (id, inner, first) => `<sc-if value="{{ ${A.is('view', id)} }}" hint-placeholder-val="{{ ${!!first} }}"><section class="${first ? 'anim-fade' : 'anim-page'} pl-scroll" style="position:absolute;inset:0;padding:${P ? 70 : 96}px 20px ${P ? 40 : 52}px;display:flex;flex-direction:column;align-items:center"><div style="width:100%;max-width:${W}px;flex:1;display:flex;flex-direction:column">${inner}</div></section></sc-if>`;
  const foot = (label, to, extra = '') => `<div style="margin-top:auto;padding-top:24px;display:flex;flex-direction:column;gap:10px;align-items:stretch">${btn(label, { kind: 'filled', l: true, wide: true, onClick: A.x({ view: to }) })}${extra}</div>`;

  // welcome
  const scribble = `<svg width="${P ? 320 : 260}" height="90" viewBox="0 0 320 90" aria-hidden="true"><path class="pl-draw" d="M10 62c18-30 34-42 46-34s-6 40 8 40 22-46 40-46 4 44 22 44 18-30 30-30 8 28 22 28 14-22 28-22 10 18 22 18 18-14 30-26 20-14 28-6" fill="none" stroke="var(--tint)" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
  // Welcome: the one screen where the Lumen light fills the page (owner round 2: "be creative with the
  // blue glow"). A rising aura in the tint with two drifting lights and thin horizon rings; it breathes
  // slowly, stands still with Reduce Motion and is removed with Increase Contrast.
  const promises = [['notebook', 'Every notebook is a file you can open without us'], ['wifi', 'Works offline, syncs when you want it to'], ['download', 'Bring your notes from the app you use now']];
  const welcome = `<div class="fr-aura" aria-hidden="true"><i class="fr-a1"></i><i class="fr-a2"></i><i class="fr-a3"></i><i class="fr-ring r1"></i><i class="fr-ring r2"></i><i class="fr-ring r3"></i><i class="fr-spark s1"></i><i class="fr-spark s2"></i><i class="fr-spark s3"></i><i class="fr-spark s4"></i></div>
<div style="position:relative;z-index:1;flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding-bottom:${P ? 40 : 30}px">
<span class="sb-mark anim-pop fr-mark" style="width:${P ? 76 : 66}px;height:${P ? 76 : 66}px;border-radius:21px">${K.brandStroke(P ? 42 : 36)}</span>
<div style="margin:${P ? 16 : 12}px 0 ${P ? 4 : 2}px">${scribble}</div>
<div class="t-over fr-eyebrow anim-rise d1">Welcome to Inkstead</div>
<h1 class="anim-rise d2 fr-h1" style="font:700 ${P ? 60 : 40}px/1.02 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:${P ? -2.4 : -1.4}px;margin-top:12px">Your notes, by pen,<br><span class="fr-grad">in plain files.</span></h1>
<div class="fr-promises anim-rise d3">${promises.map(([i, t]) => `<div>${icon(i, 18, { sw: 1.9 })}<span>${t}</span></div>`).join('')}</div>
<div class="anim-rise d4" style="display:flex;${P ? '' : 'flex-direction:column;align-self:stretch;'}gap:10px;margin-top:${P ? 34 : 28}px">${btn('Start', { kind: 'filled', l: true, wide: !P, onClick: A.x({ view: 'where' }), cls: 'fr-start', style: P ? 'min-width:220px' : '' })}${btn('I already use Inkstead', { l: true, wide: !P, cls: 'fr-second', onClick: A.x({ view: 'join', jstep: 'scan' }) })}</div>
<div style="display:flex;justify-content:center;gap:6px;align-items:center;margin-top:14px" class="fr-foot t-footnote anim-fade d5">No account. No tracking. ·<button class="tint" style="font:600 13px Inter;height:32px" onClick="{{ ${A.x({ langOpen: true })} }}">{{ langLabel }}</button></div></div>`;

  const where = `${step(1)}${head('Where should your notes live?', 'Inkstead keeps your library as a normal folder. You can move it later.')}<div style="display:flex;flex-direction:column;gap:10px">${choice('loc', 'device', P ? 'ipad' : 'iphone', '#1F5EFF', 'On this ' + me, 'Files › On My ' + me + ' › Inkstead')}${choice('loc', 'icloud', 'cloud', '#2F6FDB', 'A folder in iCloud Drive', 'Also visible in Files on your Mac')}${choice('loc', 'other', 'folderOpen', '#8B8D98', 'Another folder…', 'Dropbox, an Obsidian vault, a USB drive')}<button class="pl-choice" onClick="{{ ${A.x({ view: 'join', jstep: 'scan' })} }}"><span class="pl-ic" style="background:#12A594;color:#fff">${icon('devices', 22)}</span><span class="grow"><b style="font:600 17px Inter;display:block">From another device</b><span class="sec t-footnote">Pair with a device that has your library</span></span>${icon('chevRight', 16, { color: 'var(--label3)', sw: 2.2 })}</button></div><div class="sec t-footnote" style="text-align:center;margin-top:12px">You can move the library later in Settings › General › Library.</div>
<sc-if value="{{ ${A.is('loc', 'other')} }}" hint-placeholder-val="{{ false }}"><div class="pl-ban info anim-rise" style="margin-top:12px">${icon('folderOpen', 18, { color: 'var(--tint)' })}<span class="grow">Chosen: <b>Dropbox › Notes</b>. Existing .md files there stay as they are and show up in your library.</span></div></sc-if>
<sc-if value="{{ ${A.is('loc', 'icloud')} }}" hint-placeholder-val="{{ false }}"><div class="pl-ban info anim-rise" style="margin-top:12px">${icon('info', 18, { color: 'var(--tint)' })}<span class="grow">iCloud Drive keeps the files. For syncing between devices you choose a route next.</span></div></sc-if>
${foot('Continue', 'hand')}`;

  const hand = `${step(2)}${head('Which hand do you write with?', 'So your palm can rest on the screen and the toolbar stays out of the way.')}<div style="display:grid;grid-template-columns:1fr 1fr;gap:12px">${[['left', 'Left'], ['right', 'Right']].map(([v, l]) => `<button class="pl-choice {{ ${A.on('hand', v)} }}" onClick="{{ ${A.x({ hand: v })} }}" style="flex-direction:column;gap:10px;padding:18px"><span class="pl-hand" style="color:var(--tint);${v === 'left' ? 'transform:scaleX(-1)' : ''}">${icon('hand', 46, { sw: 1.4 })}</span><b style="font:600 17px Inter">${l} hand</b>${v === 'right' ? '<span class="badge" style="background:var(--tint-soft);color:var(--tint-text)">Suggested</span>' : ''}</button>`).join('')}</div>
${L.label('Practice strip · not saved', { pad: '22px 6px 8px' })}<div class="page paper-lined" style="position:relative;height:${P ? 190 : 170}px;border-radius:18px;overflow:hidden;--gap:32px;--top:22px;box-shadow:0 0 0 .5px var(--sep-strong)"><div style="position:absolute;inset:0" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(W, P ? 190 : 170, 'ink')}</div>
<sc-if value="{{ ink.empty }}" hint-placeholder-val="{{ true }}"><div class="hand sec" style="position:absolute;left:20px;top:28px;font-size:26px;pointer-events:none;user-select:none">Write your name</div></sc-if>
<button class="glass gbtn" style="position:absolute;right:8px;top:8px;width:40px;height:40px" onClick="{{ bar.clear }}" aria-label="Clear">${icon('trash', 18)}</button></div>
<div class="sec t-footnote" style="text-align:center;margin-top:10px">{{ penLine }}</div>
${foot('Continue', 'sync', btn('Skip', { kind: 'plain', onClick: A.x({ view: 'sync', hand: 'right' }) }))}`;

  const sync = `${step(3)}${head('How should your devices sync?', 'Pick one now or later. Every route is end-to-end encrypted. None needs an account with us.')}<div style="display:flex;flex-direction:column;gap:10px">${choice('route', 'wifi', 'wifi', '#12A594', 'Same Wi-Fi', 'Devices on your network sync directly')}${choice('route', 'cloud', 'cloud', '#2F6FDB', 'A folder in iCloud Drive or any cloud folder', 'Dropbox, OneDrive, Google Drive work too')}${choice('route', 'webdav', 'server', '#5B6B8C', 'Your own server', 'WebDAV or Nextcloud')}${choice('route', 'plus', 'sync', '#8E4EC6', 'Sync Plus', 'Inkstead sync service, optional subscription')}${choice('route', 'none', 'close', '#8B8D98', 'Not now', 'Only this ' + me + '. Change it in Settings.')}</div>
<div style="margin-top:auto;padding-top:24px">${btn('{{ syncCta }}', { kind: 'filled', l: true, wide: true, onClick: A.h('syncGo', { $call: 'syncGo' }) })}</div>`;

  // join path
  const join = `${head('Join your library', 'On a device that already has Inkstead, open Settings › Sync and devices › Add a device.')}
<sc-if value="{{ ${A.is('jstep', 'scan')} }}" hint-placeholder-val="{{ true }}"><div class="anim-fade" style="display:flex;flex-direction:column;align-items:center;gap:14px"><div style="position:relative;width:${P ? 300 : 260}px;height:${P ? 300 : 260}px;border-radius:28px;overflow:hidden;background:#111"><div style="position:absolute;inset:40px;opacity:.85">${L.qr(11, P ? 220 : 180)}</div><i class="pl-scanline"></i>${['left:14px;top:14px;border-width:4px 0 0 4px', 'right:14px;top:14px;border-width:4px 4px 0 0', 'left:14px;bottom:14px;border-width:0 0 4px 4px', 'right:14px;bottom:14px;border-width:0 4px 4px 0'].map((s) => `<i style="position:absolute;width:40px;height:40px;border:solid #fff;border-radius:6px;${s}"></i>`).join('')}</div><span class="sec">Point the camera at the code</span>${btn('Code found', { kind: 'tinted', onClick: A.x({ jstep: 'compare' }) })}</div></sc-if>
<sc-if value="{{ ${A.is('jstep', 'compare')} }}" hint-placeholder-val="{{ false }}"><div class="pl-card anim-pop" style="padding:26px;text-align:center"><b style="font:700 19px Inter">Does Sam's iPad Air show this code?</b><div class="num" style="font:700 44px Inter;letter-spacing:.14em;margin:12px 0">482 913</div><div style="display:flex;gap:10px;justify-content:center">${btn('No', { onClick: A.x({ view: 'welcome' }) })}${btn('Yes, it matches', { kind: 'filled', onClick: A.h('jYes', { $call: 'joinGo' }) })}</div></div></sc-if>
<sc-if value="{{ ${A.is('jstep', 'recv')} }}" hint-placeholder-val="{{ false }}"><div class="pl-card anim-fade" style="padding:26px;text-align:center"><span class="anim-spin" style="color:var(--tint);display:inline-flex">${icon('sync', 32)}</span><b style="font:700 19px Inter;display:block;margin-top:10px">Receiving your library</b><span class="sec">{{ recvLine }}</span><div class="pl-bar" style="margin-top:14px"><i style="width:{{ S.jprog }}%;transition:width 300ms"></i></div></div></sc-if>`;

  // ready: library behind with welcome card
  const libTiles = [['welcome', 'Welcome to Inkstead'], ['blank', 'My first notebook']];
  const ready = `<div style="position:absolute;inset:0;background:var(--bg)">${P ? `${S.sidebarEcho()}${S.ipadSidebar({ active: 'all' })}` : ''}
<main class="pl-scroll" style="position:absolute;${P ? 'left:290px;width:890px' : 'left:0;right:0'};top:0;bottom:0;padding:${P ? 78 : 104}px ${P ? 30 : 16}px 40px ${P ? 14 : 16}px"><h1 class="t-large" style="margin-bottom:${P ? 22 : 16}px">All notes</h1>
<sc-if value="{{ readyShow }}" hint-placeholder-val="{{ true }}"><div class="pl-card card-shadow pl-ai anim-card-up" style="padding:20px 22px;display:flex;gap:16px;align-items:flex-start;flex-wrap:wrap;background:linear-gradient(135deg,var(--tint-soft),var(--card) 70%)"><span class="pl-ic" style="background:var(--tint);color:#fff">${icon('check', 24, { sw: 2.6 })}</span><span class="grow" style="min-width:200px"><b style="font:700 20px Inter;display:block">Your library is ready</b><span class="sec t-subhead">{{ readyLine }}</span><div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:12px">${btn('Open the library', { s: true, kind: 'filled', href: A.href('Library') })}${btn('Bring your notes along', { s: true, href: A.href('Import') })}${btn('Add a device', { s: true, href: A.href('Sync') })}</div></span>${btn('Got it', { s: true, kind: 'plain', onClick: A.x({ readyHide: true }) })}</div></sc-if>
<div style="display:grid;grid-template-columns:repeat(${P ? 4 : 2},1fr);gap:${P ? 22 : 14}px;margin-top:24px">${libTiles.map(([k, n]) => `<a href="${A.href(k === 'welcome' ? 'Library' : 'Library')}" style="display:flex;flex-direction:column;gap:8px" class="anim-stagger"><span style="display:block;aspect-ratio:3/4;border-radius:12px;overflow:hidden;position:relative;box-shadow:0 0 0 .5px var(--sep-strong),0 6px 16px -8px rgba(0,0,0,.3)">${k === 'welcome' ? L.docArt({ id: 'welcome' }, P ? 190 : 170, P ? 253 : 226) : `<span class="page paper-lined" style="position:absolute;inset:0;--gap:14px;--top:14px"></span>`}</span><b style="font:600 14px Inter">${n}</b><span class="sec t-caption">Just now</span></a>`).join('')}</div></main>
${P ? S.statusBar('ipad') : ''}</div>`;

  const body = `${P ? '' : S.statusBar('iphone')}
${page('welcome', welcome, true)}${page('where', where)}${page('hand', hand)}${page('sync', sync)}${page('join', join)}
<sc-if value="{{ ${A.is('view', 'ready')} }}" hint-placeholder-val="{{ false }}"><div class="anim-fade" style="position:absolute;inset:0">${ready}</div></sc-if>
<sc-if value="{{ backOn }}" hint-placeholder-val="{{ false }}"><button class="glass gbtn" style="position:absolute;left:${P ? 24 : 16}px;top:${P ? 28 : 56}px;z-index:5" onClick="{{ H.goBack }}" aria-label="Back">${icon('back', 22)}</button></sc-if>
${P ? `<sc-if value="{{ notReady }}" hint-placeholder-val="{{ true }}">${S.statusBar('ipad')}</sc-if>` : S.homeIndicator()}
<sc-if value="{{ S.langOpen }}" hint-placeholder-val="{{ false }}">${S.sheet({ device, title: 'Language', leading: { label: 'Cancel', onClick: A.x({ langOpen: false }) }, onDismiss: A.x({ langOpen: false }), width: 460, detent: 'small', body: `<div class="list">${[['en', 'English'], ['nl', 'Nederlands'], ['ar', 'العربية']].map(([k, n]) => `<button class="row" onClick="{{ ${A.x({ lang: k, langSet: true, langOpen: false })} }}"><span class="row-main"><span class="row-title">${n}</span></span><sc-if value="{{ ${A.is('lang', k)} }}" hint-placeholder-val="{{ ${k === 'en'} }}">${icon('check', 18, { color: 'var(--tint-text)', sw: 2.4 })}</sc-if></button>`).join('')}</div>` })}</sc-if>
<sc-if value="{{ toastOn }}" hint-placeholder-val="{{ false }}"><div class="toast anim-toast" role="status" style="bottom:${P ? 40 : 60}px;z-index:99;white-space:normal;width:max-content;max-width:calc(100% - 32px);height:auto;min-height:48px;padding:10px 18px;border-radius:18px;line-height:20px">${icon('info', 18)}<span>{{ toastText }}</span></div></sc-if>`;
  const css = `
.fr-aura{direction:ltr;position:absolute;inset:0;overflow:hidden;pointer-events:none;z-index:0;animation:fr-in 1400ms cubic-bezier(.2,.8,.2,1) both}
.fr-aura>i{position:absolute;display:block;border-radius:50%}
.fr-a1{left:50%;top:calc(${P ? 100 : 98}% - ${P ? 750 : 490}px);width:${P ? 1500 : 980}px;height:${P ? 1500 : 980}px;margin-left:-${P ? 750 : 490}px;background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 62%,transparent),color-mix(in srgb,var(--tint) 30%,transparent) 38%,color-mix(in srgb,var(--tint) 10%,transparent) 62%,transparent 78%);animation:fr-breathe 9s ease-in-out infinite alternate}
.fr-a2{left:-${P ? 160 : 180}px;top:-${P ? 200 : 140}px;width:${P ? 720 : 460}px;height:${P ? 620 : 420}px;background:radial-gradient(closest-side,color-mix(in srgb,#5B8CFF 30%,transparent),transparent);animation:fr-drift 14s ease-in-out infinite alternate}
.fr-a3{right:-${P ? 180 : 200}px;top:${P ? 120 : 220}px;width:${P ? 620 : 420}px;height:${P ? 620 : 420}px;background:radial-gradient(closest-side,color-mix(in srgb,#8FB0FF 34%,transparent),transparent);animation:fr-drift 17s -6s ease-in-out infinite alternate-reverse}
.fr-ring{left:50%;top:${P ? 100 : 98}%;border:1px solid color-mix(in srgb,var(--tint) 26%,transparent);animation:fr-ring 7s ease-out infinite}
.fr-ring.r1{width:${P ? 700 : 440}px;height:${P ? 700 : 440}px;margin-left:-${P ? 350 : 220}px}
.fr-ring.r2{width:${P ? 1000 : 640}px;height:${P ? 1000 : 640}px;margin-left:-${P ? 500 : 320}px;animation-delay:-2.3s;opacity:.7}
.fr-ring.r3{width:${P ? 1320 : 860}px;height:${P ? 1320 : 860}px;margin-left:-${P ? 660 : 430}px;animation-delay:-4.6s;opacity:.45}
.fr-spark{width:6px;height:6px;background:var(--tint);box-shadow:0 0 14px 4px color-mix(in srgb,var(--tint) 45%,transparent);animation:fr-twinkle 4s ease-in-out infinite}
.fr-spark.s1{left:18%;top:30%}.fr-spark.s2{left:81%;top:22%;animation-delay:-1.2s;width:4px;height:4px}.fr-spark.s3{left:12%;top:72%;animation-delay:-2.4s;width:4px;height:4px}.fr-spark.s4{left:86%;top:64%;animation-delay:-3.1s}
[data-theme=dark] .fr-a1{background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 70%,transparent),color-mix(in srgb,var(--tint) 34%,transparent) 36%,color-mix(in srgb,var(--tint) 12%,transparent) 60%,transparent 78%)}
[data-theme=dark] .fr-ring{border-color:color-mix(in srgb,var(--tint) 34%,transparent)}
@keyframes fr-in{from{opacity:0;transform:translateY(60px)}to{opacity:1;transform:none}}
@keyframes fr-breathe{from{transform:scale(1)}to{transform:scale(1.06) translateY(-14px)}}
@keyframes fr-drift{from{transform:translate(0,0)}to{transform:translate(60px,40px)}}
@keyframes fr-ring{0%{transform:translateY(-50%) scale(.92);opacity:0}25%{opacity:1}100%{transform:translateY(-50%) scale(1.08);opacity:0}}
@keyframes fr-twinkle{0%,100%{opacity:.25;transform:scale(.7)}50%{opacity:1;transform:scale(1)}}
.fr-ring{transform:translateY(-50%)}
[data-motion=reduced] .fr-aura>i{animation:none!important}
@media (prefers-reduced-motion:reduce){.fr-aura>i{animation:none!important}}
[data-contrast=more] .fr-aura{display:none}
.fr-mark{box-shadow:0 18px 40px -12px color-mix(in srgb,var(--tint) 60%,transparent)}
.fr-eyebrow{color:var(--tint-text);margin-top:${P ? 10 : 8}px}
.fr-promises{display:flex;${P ? 'gap:26px;justify-content:center' : 'flex-direction:column;gap:9px;align-items:flex-start;text-align:left'};margin-top:${P ? 22 : 18}px}
.fr-promises>div{display:flex;align-items:center;gap:8px;font:500 ${P ? 14.5 : 14}px/19px Inter;color:var(--label)}
.fr-promises svg{color:var(--tint-text);flex-shrink:0}
${P ? '.fr-promises>div{max-width:220px;text-align:left}' : ''}
.fr-start{box-shadow:0 14px 30px -10px color-mix(in srgb,var(--tint) 75%,transparent)}
.fr-second{background:color-mix(in srgb,var(--card) 78%,transparent);box-shadow:inset 0 0 0 .5px var(--sep-strong)}
.fr-foot{color:var(--label2)}
.fr-grad{background:linear-gradient(90deg,#1F5EFF,#5B3FD6);-webkit-background-clip:text;background-clip:text;color:transparent;padding-bottom:4px}
[lang=ar] .fr-grad{padding-bottom:.45em;padding-top:.2em}
/* Arabic headline: enough leading for the dots between the two lines, and the hero block keeps the English height,
   so it sits at the same place on screen (owner, RTL parity) */
[lang=ar] .fr-h1{line-height:1.12!important;margin-top:${P ? 6 : 8}px!important}
[lang=ar] .fr-promises>div{line-height:${P ? 20 : 19}px!important}
[data-theme=dark] .fr-grad{background-image:linear-gradient(90deg,#7DA3FF,#B9A8FF)}
[data-contrast=more] .fr-grad{background:none;color:var(--tint-text)}
.pl-draw{stroke-dasharray:900;stroke-dashoffset:900;animation:pl-draw 1.6s 300ms cubic-bezier(.4,0,.2,1) forwards}@keyframes pl-draw{to{stroke-dashoffset:0}}
[data-motion=reduced] .pl-draw{animation:none;stroke-dashoffset:0}
.pl-scanline{position:absolute;left:20px;right:20px;height:2px;background:#30D158;box-shadow:0 0 12px #30D158;animation:pl-scan 2s ease-in-out infinite alternate}@keyframes pl-scan{from{top:30px}to{top:calc(100% - 30px)}}`;
  const initial = { lang: 'en', langOpen: false, view: 'welcome', loc: 'device', hand: 'right', route: 'wifi', jstep: 'scan', jprog: 0, readyHide: false };
  return L.build('FirstRun', A, { title: 'First run', state: initial, body, css, ink: true,
    logic: `
  syncGo() { this.setState({ view: 'ready' }); if (this.state.route === 'none') { clearTimeout(this._toastT); this.setState({ toast: 'Sync stays off. Settings › Sync and devices turns it on later.' }); this._toastT = setTimeout(() => this.setState({ toast: null }), 3200); } }
  joinGo() { this.setState({ jstep: 'recv', jprog: 4 }); clearInterval(this._ji); this._ji = setInterval(() => { const p = Math.min(100, this.state.jprog + 7); this.setState({ jprog: p }); if (p >= 100) { clearInterval(this._ji); setTimeout(() => this.setState({ view: 'ready', route: 'wifi', joined: true }), 400); } }, 140); }
  componentWillUnmount() { clearInterval(this._ji); }
  more(s, base) {
    const prev = { where: 'welcome', hand: 'where', sync: 'hand', join: 'welcome' }[s.view];
    base.H.goBack = () => this.setState({ view: prev || 'welcome', jstep: 'scan' });
    // the language line names the interface language until someone picks another one
    const uiLang = s.langSet ? s.lang : ({ AR: 'ar', NL: 'nl' }[this.langId()] || 'en'); if (base.F) ['en', 'nl', 'ar'].forEach((k) => { if (('lang__' + k) in base.F) base.F['lang__' + k] = uiLang === k; });
    const iv = this.inkVals('practice'); const n = iv.count;
    const R = { wifi: 'Same Wi-Fi', cloud: 'a cloud folder', webdav: 'your own server', plus: 'Sync Plus', none: '' }[s.route];
    return { notReady: s.view !== 'ready', ink: iv, bar: this.inkBar('practice'), backOn: !!prev, backTo: prev || 'welcome',
      penLine: n ? n + (n === 1 ? ' stroke' : ' strokes') + ' · pressure and tilt work · palm rejection set for the ' + s.hand + ' hand' : 'Apple Pencil connected',
      syncCta: { wifi: 'Use same Wi-Fi only', cloud: 'Continue with iCloud Drive', webdav: 'Connect a server', plus: 'Continue with Sync Plus', none: 'Not now' }[s.route], readyShow: !s.readyHide, langLabel: { en: 'English', nl: 'Nederlands', ar: 'العربية' }[uiLang],
      readyLine: s.joined ? '48 notes arrived from Sam\\'s iPad Air. Same Wi-Fi keeps them in step.' : (s.route === 'none' ? 'Your notes stay on this ${me}. ' : 'Syncing with ' + R + '. ') + 'A welcome notebook shows the basics.',
      recvLine: Math.round(48 * s.jprog / 100) + ' of 48 notes' };
  }` });
}

const coverage = L.cov([
  ['Welcome screen with Start and “I already use Inkstead”', 'lib', 'FirstRun > Welcome'],
  ['Choose library location: on device, iCloud Drive folder, another folder (existing files kept)', 'library (location)', 'FirstRun > Where should your notes live'],
  ['Writing hand choice with a practice strip you can draw on', 'display (hand), ink, touch', 'FirstRun > Which hand'],
  ['Choose sync route: Same Wi-Fi, cloud folder, own server (WebDAV / Nextcloud), Sync Plus, Not now', 'sync', 'FirstRun > How should your devices sync'],
  ['Join an existing library: scan code, compare, receive', 'sync (pairing)', 'FirstRun > I already use Inkstead'],
  ['“Your library is ready” card linking to Library, Import, Sync', 'library', 'FirstRun > ready'],
], 'FirstRun');
module.exports = { build, coverage };
if (require.main === module) { build('ipad'); build('iphone'); }
