// System boards part 1: Overview, Colors, Type.
'use strict';
// Tray pens = DS pen figures (gen/pen figureBar), never icon glyphs.
const PEN = require('../pen/pen');
const { page, S, icon, K, T, OUT, header, THEME_VALS, sect, cap, contrast, path } = require('./common');
const Th = require('../../kit/tiles');
const C = require('../../kit/content');

const W = 1440;
const themeLogic = (extra = '') => `${THEME_VALS}
  vals() { return Object.assign(this.themeVals(), ${extra || '{}'}); }`;

// ---------------- Overview ----------------
function overview() {
  const H = 1000;
  const backdrop = `<div aria-hidden="true" style="position:absolute;inset:0;overflow:hidden;pointer-events:none">
<div style="position:absolute;left:760px;top:180px;width:520px;height:420px;border-radius:50%;background:#F4D2B6;filter:blur(90px);opacity:.55"></div>
<div style="position:absolute;left:1040px;top:520px;width:420px;height:380px;border-radius:50%;background:#C9D8FF;filter:blur(90px);opacity:.6"></div>
<div style="position:absolute;left:640px;top:640px;width:360px;height:300px;border-radius:50%;background:#D6E4D2;filter:blur(90px);opacity:.5"></div></div>`;
  const play = `<div style="position:absolute;left:64px;top:300px;width:560px">
<div class="ds-wrap" style="display:flex;gap:12px"><a class="btn btn-filled btn-l" href="/ipad/FirstRun.dc.html" style="height:60px;padding:0 28px;font-size:18px">${icon('ipad', 22, { sw: 1.9 })}Play iPad</a><a class="btn btn-dark btn-l" href="/iphone/FirstRun.dc.html" style="height:60px;padding:0 28px;font-size:18px">${icon('iphone', 22, { sw: 1.9 })}Play iPhone</a></div>
<div class="ds-wrap" style="display:flex;gap:4px 22px;margin-top:18px"><a class="tint" href="/ipad/Library.dc.html" style="display:flex;align-items:center;gap:6px;font:600 15px Inter;height:44px">Open iPad Library ${icon('chevRight', 15, { sw: 2.2 })}</a><a class="tint" href="/iphone/Today.dc.html" style="display:flex;align-items:center;gap:6px;font:600 15px Inter;height:44px">Open iPhone Today ${icon('chevRight', 15, { sw: 2.2 })}</a></div>
<div style="margin-top:44px;display:flex;flex-direction:column;gap:22px">
${[['pen', 'Pages stay paper', 'Ink, PDFs and books are never under glass. Glass is only for the controls that float above them.'], ['sun', 'Light first, dark that feels made', 'A warm white day theme, a deep night theme with light ink, and a warm paper look (a Light variant, one switch in Appearance) for long reading.'], ['accessibility', 'Quiet by default', '44 point targets, 4.5 to 1 text, and solid fallbacks for Reduce Transparency, Increase Contrast and Reduce Motion.']].map(([ic, t, d]) => `<div style="display:flex;gap:16px"><span style="width:40px;height:40px;border-radius:12px;background:var(--tint-soft);color:var(--tint-text);display:flex;align-items:center;justify-content:center;flex-shrink:0">${icon(ic, 21)}</span><div><div style="font:600 16px/21px Inter;letter-spacing:-.2px">${t}</div><div class="sec" style="font:400 14.5px/21px Inter;margin-top:3px">${d}</div></div></div>`).join('')}
</div></div>`;
  // Palette + type strip (bottom left)
  const sw = (bg, label, dark) => `<div style="display:flex;flex-direction:column;align-items:flex-start;gap:6px"><span style="width:52px;height:52px;border-radius:16px;background:${bg};box-shadow:inset 0 0 0 .5px rgba(10,14,30,.12)"></span><span style="font:500 11px Inter;color:var(--label2)">${label}</span></div>`;
  const pal = `<div style="position:absolute;left:64px;top:770px;width:600px">
<div class="t-over sec" style="margin-bottom:12px">Palette</div>
<div class="ds-wrap" style="display:flex;gap:14px">${sw('#1F5EFF', 'Tint')}${sw('#0B0B0F', 'Label')}${sw('#F2F2F7', 'Grouped')}${sw('#FFFFFF', 'Page')}<span style="width:1px;background:var(--sep);margin:0 4px 20px"></span>${sw('#5B8CFF', 'Night tint')}${sw('#0B0C10', 'Night')}${sw('#17191F', 'Night card')}${sw('#1B2547', 'Ink')}</div>
<div class="t-over sec" style="margin:26px 0 8px">Type</div>
<div class="ds-wrap" style="display:flex;align-items:baseline;gap:8px 26px"><span style="font:700 30px Inter;letter-spacing:-.6px">Inter</span><span class="num" style="font:600 30px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.6px">9:41</span><span style="font:600 30px 'Source Serif 4'">Serif</span><span class="hand" data-tr style="font-size:36px;font-weight:600">by hand</span></div></div>`;
  // Hero: a real lecture page with a working pen, plus three signature controls.
  const PW = 660, PH = Math.round(PW * 820 / 1180);
  const hero = `<div style="position:absolute;left:716px;top:236px;width:${PW}px">
<div class="ds-scroll"><div class="page card-shadow ds-fitpage" style="position:relative;width:${PW}px;height:${PH}px;border-radius:22px;overflow:hidden">
${Th.scaled(K.lecturePage(3, 'ipad'), 1180, 820, PW, PH)}
<div style="position:absolute;inset:0;direction:ltr" ${K.INK_SURFACE_ATTRS('ink')}>${K.INK_SVG(PW, PH, 'ink')}${S.inkSelBar('ink', 'bar')}</div>
<div class="glass title-pill" style="position:absolute;left:12px;top:12px;height:44px;padding-right:14px"><a class="gbtn" href="/ipad/Library.dc.html" aria-label="Back to Library" style="width:38px;height:38px">${icon('back', 19, { sw: 2 })}</a><span class="tp-text" style="margin-left:2px"><span class="tp-title" style="font-size:13.5px">Lecture 14 — Thermodynamics</span><span class="tp-sub" data-tr style="font-size:11px">Physics 201 · Page 3 of 12</span></span></div>
${PEN.figureBar({ v: 'bar', dev: 'iphone', varsHole: 'figVars', tools: ['fountain', 'highlighter', 'eraser', 'lasso'], colors: ['a', 'r', 'b'], hls: ['y', 'gr', 'p'], style: 'position:absolute;left:50%;bottom:12px;transform:translateX(-50%)' })}
</div></div>
<div class="ds-stack" style="display:flex;gap:16px;margin-top:22px;align-items:stretch">
<div class="card card-shadow" style="flex:1;padding:16px 16px 14px"><div style="display:flex;justify-content:space-between;align-items:center;gap:10px"><span class="t-over sec" style="min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">Study · Organic chemistry</span><span class="badge" style="flex-shrink:0">23</span></div>
<div style="font:700 17px/22px Inter;letter-spacing:-.3px;margin:10px 0 12px">Propene + HBr: which product?</div>
<div style="display:flex;gap:6px">${[['Again', '1m', 'again'], ['Hard', '6m', 'hard'], ['Good', '10m', 'good'], ['Easy', '4d', 'easy']].map(([l, t, c]) => `<button style="flex:1;height:48px;border-radius:14px;background:color-mix(in srgb,var(--${c}) 12%,transparent);color:var(--${c});display:flex;flex-direction:column;align-items:center;justify-content:center;gap:1px"><span style="font:700 13.5px Inter">${l}</span><span class="num" style="font:600 11px 'Inter Tight',Inter,system-ui,sans-serif;opacity:.8">${t}</span></button>`).join('')}</div>
<div style="display:flex;align-items:center;gap:10px;margin-top:14px"><div class="progress tint" style="flex:1;--v:26%"><i></i></div><span class="sec num" style="font:600 11.5px 'Inter Tight',Inter,system-ui,sans-serif">8 of 31 today</span></div></div>
<div class="ds-fluid" style="width:220px;display:flex;flex-direction:column;gap:12px">
<div class="glass" style="height:52px;display:flex;align-items:center;gap:10px;padding:0 16px;border-radius:18px">${icon('cloud', 20)}<span style="display:flex;flex-direction:column;line-height:1.2"><b style="font:600 13.5px Inter">Synced</b><span class="sec" style="font:500 11.5px Inter">Up to date · 3 devices</span></span></div>
<div class="glass" style="height:52px;display:flex;align-items:center;gap:10px;padding:0 6px 0 16px">${icon('search', 18, { color: 'var(--label3)' })}<span class="sec" style="flex:1;font:500 14px Inter">Search handwriting</span><span class="badge-ai">AI</span></div>
<div style="display:flex;gap:8px">${S.glassBtn({ icon: 'undo', label: 'Undo', size: 52 })}${S.glassBtn({ icon: 'share', label: 'Share', size: 52 })}${S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 52 })}</div>
</div></div></div>`;
  const body = `${backdrop}${header('Overview', 'Bright glass controls float over your own pages, tinted by what is under them. The page stays paper: ink, PDFs and books are never behind glass.', { display: 'Lumen' })}<div class="ds-main ds-ov" style="position:absolute;inset:0;pointer-events:none"><div class="ds-contents" style="display:contents;pointer-events:auto">${play}${hero}${pal}</div></div>`;
  return page.artboard({ ds: true, title: 'Lumen · System · Overview', w: W, h: H, ink: true, body, extraCss: PEN.FIG_CSS, logic: `  ${PEN.FIGURE_VARS_JS}\n` + themeLogic(`{ ink: this.inkVals('hero'), bar: this.inkBar('hero'), figVars: this.figVars() }`) });
}

// ---------------- Colors ----------------
function colors() {
  const H = 1500;
  const L = T.themes.light, D = T.themes.dark;
  const big = (name, l, d, note) => `<div class="card card-shadow" style="width:200px"><div style="display:flex;height:104px"><span style="flex:1;background:${l}"></span><span style="flex:1;background:${d}"></span></div><div style="padding:12px 14px 14px"><div style="font:600 14px Inter;letter-spacing:-.15px">${name}</div><div class="sec num" style="font:500 12px/17px Inter;margin-top:2px">${l} · ${d}</div>${note ? `<div class="sec" style="font:500 11.5px/15px Inter;margin-top:4px">${note}</div>` : ''}</div></div>`;
  const accents = `<div style="display:flex;gap:16px;flex-wrap:wrap">${big('Selection blue', L.tint, D.tint, 'Selection, focus, primary')}${big('Tint text', L.tintText, D.tintText, `${contrast(L.tintText, '#FFFFFF').toFixed(1)}:1 on white`)}${big('AI', L.ai, D.ai, 'Always labelled AI')}${big('Record', L.record, D.record, 'Recording only')}${big('Danger', L.danger, D.danger, 'Destructive actions')}${big('Success', L.success, D.success, 'Synced, done')}</div>`;
  const panel = (theme, name) => {
    const t = T.themes[theme];
    const row = (label, v, against, text) => {
      const ratio = against && /^#/.test(v) ? contrast(v, against) : null;
      return `<div style="display:flex;align-items:center;gap:14px;height:46px;border-top:.5px solid var(--sep)"><span style="width:30px;height:30px;border-radius:9px;background:${v};box-shadow:inset 0 0 0 .5px var(--sep-strong)"></span><span style="flex:1;font:500 14px Inter">${label}</span><span class="sec num" style="font:500 12.5px Inter">${v}</span><span class="num" style="width:64px;text-align:right;font:600 12.5px 'Inter Tight',Inter,system-ui,sans-serif;color:${ratio === null ? 'var(--label4)' : ratio >= 4.5 ? 'var(--success)' : 'var(--warn)'}">${ratio === null ? '' : ratio.toFixed(1) + ':1'}</span></div>`;
    };
    return `<div class="lm card card-shadow" data-theme="${theme}" style="flex:1;padding:18px 22px 8px;background:var(--card)"><div style="display:flex;justify-content:space-between;align-items:baseline;margin-bottom:10px"><span style="font:700 17px Inter;letter-spacing:-.3px">${name}</span><span class="sec t-footnote">Contrast against the page</span></div>
${row('Label', t.label, t.bg)}${row('Secondary label', t.label2, t.bg)}${row('Tertiary label', t.label3, t.bg)}${row('Tint text', t.tintText, t.bg)}${row('Background', t.bg)}${row('Grouped background', t.bg2)}${row('Card', t.card)}${row('Raised card', t.card2)}</div>`;
  };
  const surfaces = `<div class="ds-stack" style="display:flex;gap:16px">${panel('light', 'Light')}${panel('dark', 'Dark')}${panel('paper', 'Warm paper look')}</div>`;
  const folders = `<div class="ds-wrap" style="display:flex;gap:14px">${C.folders.map((f) => { const k = Object.keys(T.folders).find((x) => T.folders[x].name === f.name) || f.id; return `<div style="width:112px">${Th.tile(96, 128, Th.coverFor(96, 128, f.id, f.name.split(' ')[0], f.name.split(' ')[1] || ''), { r: 7 })}${cap(f.name, f.color)}</div>`; }).join('')}</div>`;
  const inkRow = (theme) => `<div class="lm page" data-theme="${theme}" style="flex:1;border-radius:20px;padding:18px 20px;box-shadow:var(--sh-card);display:grid;grid-template-columns:repeat(auto-fill,minmax(96px,1fr));gap:14px 10px">${T.ink.map((k) => `<div>${K.strokeSample(3.2, { color: k.id, w: 92, h: 36, seed: k.id.charCodeAt(0) })}<div data-tr style="font:600 12px Inter;margin-top:4px">${k.name}</div><div class="sec num" style="font:500 11px Inter">${theme === 'dark' ? k.night : k.light}</div></div>`).join('')}</div>`;
  const hls = `<div class="ds-wrap" style="display:flex;gap:14px">${T.highlighters.map((h) => `<div style="width:140px"><div class="page" style="height:56px;border-radius:14px;box-shadow:var(--sh-tile);display:flex;align-items:center;padding:0 14px"><span style="position:relative;font:400 17px 'Source Serif 4'"><span aria-hidden="true" style="position:absolute;left:-4px;right:-4px;top:2px;bottom:1px;background:var(--hl-${h.id});mix-blend-mode:var(--hl-blend);opacity:var(--hl-op);border-radius:3px"></span><span style="position:relative">pV = nRT</span></span></div>${cap(h.name, h.light + ' · ' + h.night)}</div>`).join('')}</div>`;
  const ratings = `<div class="ds-wrap" style="display:flex;gap:10px">${[['Again', 'again', L.again], ['Hard', 'hard', L.hard], ['Good', 'good', L.good], ['Easy', 'easy', L.easy]].map(([l, v, hex]) => `<div style="width:118px"><div style="height:56px;border-radius:16px;background:color-mix(in srgb,var(--${v}) 12%,transparent);color:var(--${v});display:flex;align-items:center;justify-content:center;font:700 15px Inter">${l}</div>${cap(l, hex)}</div>`).join('')}</div>`;
  const selection = `<div class="ds-wrap" style="display:flex;gap:14px;align-items:flex-start">
<div class="card card-shadow" style="width:200px;padding:6px"><div class="sb-row on" style="height:38px"><span class="sb-ic">${icon('notes', 22)}</span><span class="sb-label">All notes</span><span class="sb-count">48</span></div><div class="sb-row" style="height:38px"><span class="sb-ic">${icon('pin', 22)}</span><span class="sb-label">Pinned</span><span class="sb-count">6</span></div></div>
<div class="tile-cell sel" style="width:86px">${Th.tile(86, 110, Th.coverFor(86, 110, 'physics', 'Lecture 13', ''), { sel: true })}</div>
<div style="display:flex;flex-direction:column;gap:12px"><input class="input is-focus" aria-label="Focused field" value="Carnot" style="width:180px" readonly><span class="chip tinted">#physics</span></div>
<div class="page" style="position:relative;width:150px;height:110px;border-radius:14px;box-shadow:var(--sh-tile)"><div class="sel-box" style="left:16px;top:22px;width:118px;height:64px"><i style="left:-5px;top:-5px"></i><i style="right:-5px;top:-5px"></i><i style="left:-5px;bottom:-5px"></i><i style="right:-5px;bottom:-5px"></i></div><svg width="150" height="110" aria-hidden="true" style="position:absolute;inset:0">${K.P(K.stroke(K.catmull([[26, 64], [50, 40], [74, 62], [98, 38], [122, 56]], 8), { w: 2.6, seed: 31, raw: true, nib: -0.6 }), 'a')}</svg></div></div>`;
  const glassDemo = (theme) => `<div class="lm" data-theme="${theme}" style="flex:1;position:relative;min-height:170px;border-radius:22px;overflow:hidden;background:var(--page)">
<div aria-hidden="true" style="position:absolute;inset:0">${Th.scaled(K.lecturePage(1, 'ipad'), 1180, 820, 560, 389)}</div>
<div style="position:absolute;left:20px;top:22px;display:flex;gap:10px;align-items:center">${S.glassGroup([{ icon: 'undo', label: 'Undo' }, { icon: 'redo', label: 'Redo' }, { sep: true }, { icon: 'share', label: 'Share' }, { icon: 'more', label: 'More' }])}${S.glassBtn({ icon: 'plus', label: 'New', tint: true, size: 52 })}</div>
<div style="position:absolute;left:20px;right:20px;bottom:20px;display:flex;flex-wrap:wrap;gap:10px;align-items:center"><span class="glass thick" style="height:44px;display:flex;align-items:center;padding:0 16px;font:600 13px Inter">Thick glass · menus</span><span class="glass" data-rt="on" style="height:44px;display:flex;align-items:center;padding:0 16px;font:600 13px Inter;background:var(--g-solid);backdrop-filter:none">Reduce Transparency</span></div></div>`;
  const glass = `<div class="ds-stack" style="display:flex;gap:16px">${glassDemo('light')}${glassDemo('dark')}</div>`;
  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg2)"></div>${header('Colors', 'One selection blue, quiet greys, and content colours that come from your folders and pens. Every text colour passes 4.5 to 1 on its page, in light, dark and paper.')}
<div class="ds-main" style="position:absolute;left:64px;right:64px;top:250px;display:flex;flex-direction:column;gap:40px">
<section>${sect('Tint and accents', 'Left: light. Right: dark.')}${accents}</section>
<section>${sect('Labels and surfaces')}${surfaces}</section>
<section class="ds-stack" style="display:flex;flex-wrap:wrap;gap:40px 56px"><div>${sect('Folders')}${folders}</div><div>${sect('Highlighters', 'Multiply by day, screen by night.')}${hls}</div></section>
<section>${sect('Pen colours', 'Each ink has a day and a night value so strokes stay readable in dark.')}<div class="ds-stack" style="display:flex;gap:16px">${inkRow('light')}${inkRow('dark')}</div></section>
<section class="ds-stack" style="display:flex;flex-wrap:wrap;gap:40px 56px"><div>${sect('Study ratings')}${ratings}</div><div style="flex:1;min-width:min(100%,560px)">${sect('Selection', 'One blue for every kind of selected.')}${selection}</div></section>
<section>${sect('Glass', 'Content-tinted backdrops, glass on controls only.')}${glass}</section>
</div>`;
  return page.artboard({ ds: true, title: 'Lumen · System · Colors', w: W, h: H + 760, body, logic: themeLogic() });
}

// ---------------- Type ----------------
function type() {
  const H = 1150;
  const RAMP = [['largeTitle', 'Large title', 'All notes'], ['title1', 'Title 1', 'Thermodynamics'], ['title2', 'Title 2', 'This week'], ['title3', 'Title 3', 'Recent'], ['headline', 'Headline', 'Lecture 14 — Thermodynamics'], ['body', 'Body', 'Heat flows from the hotter body to the colder one.'], ['callout', 'Callout', 'Three devices are up to date.'], ['subhead', 'Subhead', '48 notebooks, notes, PDFs and books'], ['footnote', 'Footnote', 'Edited 9:41 · Physics 201'], ['caption1', 'Caption 1', 'Page 12 of 38'], ['caption2', 'Caption 2', '4.2 MB'], ['overline', 'Overline', 'TUESDAY 9 DECEMBER']];
  const rows = RAMP.map(([k, name, sample]) => { const [s, lh, w, ls] = T.type[k]; return `<div class="ds-narrow-stack" style="display:flex;align-items:center;gap:6px 24px;padding:11px 0;border-top:.5px solid var(--sep)"><div style="width:150px;flex-shrink:0"><div style="font:600 13px Inter">${name}</div><div class="sec num" style="font:500 11.5px Inter;margin-top:2px">${s}/${lh} · ${w} · ${ls}</div></div><div style="font:${w} ${s}px/${lh}px Inter;letter-spacing:${ls}px;${k === 'overline' ? 'text-transform:uppercase;color:var(--label2)' : ''};min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${sample}</div></div>`; }).join('');
  const fam = (name, role, spec, extra = '') => `<div class="card card-shadow" style="padding:22px 24px"><div style="display:flex;justify-content:space-between;align-items:baseline"><span style="font:600 15px Inter">${name}</span><span class="sec t-footnote">${role}</span></div>${spec}${extra}</div>`;
  const families = `<div style="display:flex;flex-direction:column;gap:16px">
${fam('Inter', 'Interface', `<div style="font:700 64px/72px Inter;letter-spacing:-2px;margin-top:8px">Aa Gg 123</div><div class="sec" style="font:400 15px/22px Inter">Every control, label and list. Optical size on, tabular numbers where values change.</div>`)}
${fam('Inter Tight', 'Numbers and display', `<div class="num ds-wrap" style="display:flex;gap:0 28px;align-items:baseline;margin-top:10px"><span style="font:600 56px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1.6px">9:41</span><span style="font:600 56px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1.6px">23</span><span style="font:600 56px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1.6px">42:18</span></div><div class="sec" style="font:400 15px/22px Inter">Clock, timers, counts and streaks.</div>`)}
${fam('Source Serif 4', 'Reading', `<p style="font:400 19px/30px 'Source Serif 4';margin-top:10px;text-wrap:pretty">The pressure a gas exerts on the walls of its container arises from countless molecular collisions, averaged into a steady force.</p><div class="sec" style="font:400 15px/22px Inter;margin-top:6px">PDF reflow, ePub, Markdown reading view. 19/30 with 64 to 72 characters a line.</div>`)}
${fam('Caveat', 'Handwriting only', `<div class="hand" style="font-size:44px;font-weight:600;line-height:52px;margin-top:6px;color:var(--ink-a)">Morning pages <span style="color:var(--ink-r)">· Tue 9 Dec</span></div><div class="sec" style="font:400 15px/22px Inter">Only where a person wrote it: cover labels and sample ink. Never for interface text.</div>`)}
</div>`;
  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg2)"></div>${header('Type', 'Inter for the interface, Inter Tight for numbers, Source Serif 4 for long reading and Caveat only where something was written by hand. Sizes follow the Apple text styles.')}
<div class="ds-main ds-split" style="position:absolute;left:64px;right:64px;top:252px;display:flex;gap:32px;align-items:flex-start"><div style="width:640px;flex-shrink:0" class="card card-shadow"><div style="padding:18px 24px 6px">${sect('Text styles', 'size/line · weight · tracking')}${rows}</div></div>
<div style="flex:1;min-width:0">${families}</div></div>`;
  return page.artboard({ ds: true, title: 'Lumen · System · Type', w: W, h: H, body, logic: themeLogic() });
}

const out = (n, html) => page.write(path.join(OUT, 'system', n + '.dc.html'), html);
out('Overview', overview());
out('Colors', colors());
out('Type', type());
