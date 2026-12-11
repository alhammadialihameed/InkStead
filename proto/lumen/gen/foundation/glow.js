// SPDX-License-Identifier: GPL-3.0-or-later
// System board: Glow (owner rounds 2 and 3, item G).
// The soft tint light started on the Study hero card. Round 3: the owner asked for creativity instead of
// pasting that one light everywhere, so each place gets its own gesture of the same light (the glow family
// in ../places/glows.js). It still lives only in a handful of hero places; most screens have none.
'use strict';
const { page, S, icon, OUT, header, THEME_VALS, sect, path } = require('./common');
const GL = require('../places/glows');

const W = 1440, H = 2490;

// A Study-style hero card. o.glow adds the light, o.w sets the width.
function hero(o = {}) {
  const m = !!o.mini;
  return `<div class="card card-shadow${o.motif ? ' gl-host' : o.glow === false ? '' : ' glow'}" style="${o.w ? `width:${o.w}px;max-width:100%;` : ''}padding:${m ? '14px 16px 16px' : '20px 22px 22px'};border-radius:${m ? 20 : 24}px">${o.motif || ''}
<div class="t-over sec" style="${m ? 'font-size:10px' : ''}">${o.over || 'Today · Organic chemistry'}</div>
<div style="font:700 ${m ? '15px/20px' : '21px/27px'} Inter;letter-spacing:${m ? -0.3 : -0.5}px;margin-top:${m ? 6 : 8}px">${o.title || '23 cards are waiting, about 9 minutes.'}</div>
<div class="sec" style="font:500 ${m ? '11.5px/15px' : '13px/18px'} Inter;margin-top:4px">${o.sub || '5 new · 4 learning · 14 to review'}</div>
<div style="display:flex;gap:8px;margin-top:${m ? 12 : 16}px"><span class="btn btn-filled${m ? ' btn-s' : ''}">${icon(o.icon || 'playFill', m ? 13 : 15)}${o.action || 'Start studying'}</span>${o.second ? `<span class="btn btn-gray${m ? ' btn-s' : ''}">${o.second}</span>` : ''}</div></div>`;
}

// A themed specimen panel. attrs go on the panel root (data-theme, data-contrast).
function panel(label, note, attrs, inner) {
  return `<div style="flex:1;min-width:0"><div ${attrs} style="background:var(--bg);color:var(--label);border-radius:28px;padding:32px 28px;box-shadow:0 0 0 .5px var(--sep-strong);display:flex;justify-content:center" class="ds-panel">${inner}</div>
<div style="margin-top:12px;font:600 14px Inter;letter-spacing:-.15px">${label}</div><div class="sec" style="font:500 12.5px/17px Inter;margin-top:2px">${note}</div></div>`;
}

// A small "do / don't" example frame with a verdict badge.
function example(ok, title, why, inner, attrs = '') {
  const badge = ok
    ? `<span style="display:inline-flex;align-items:center;gap:5px;height:24px;padding:0 9px;border-radius:999px;background:color-mix(in srgb,var(--success) 16%,transparent);color:var(--success);font:700 11.5px Inter">${icon('check', 13, { sw: 2.6 })}Do</span>`
    : `<span style="display:inline-flex;align-items:center;gap:5px;height:24px;padding:0 9px;border-radius:999px;background:color-mix(in srgb,var(--danger) 14%,transparent);color:var(--danger);font:700 11.5px Inter">${icon('close', 13, { sw: 2.6 })}Don't</span>`;
  return `<div style="min-width:0"><div ${attrs} style="position:relative;height:${ok ? 196 : 200}px;border-radius:22px;background:var(--bg2);overflow:hidden;box-shadow:0 0 0 .5px var(--sep)">${inner}</div>
<div style="display:flex;align-items:center;gap:8px;margin-top:12px">${badge}<span style="font:600 14px Inter;letter-spacing:-.15px">${title}</span></div><div class="sec" style="font:500 12.5px/17px Inter;margin-top:4px">${why}</div></div>`;
}

function board() {
  const specimens = `<div class="ds-stack" style="display:flex;gap:28px">
${panel('Light', 'Two radial lights in the tint, 36 and 18 percent, clipped to the card.', 'data-theme="light"', hero({ w: 400 }))}
${panel('Dark', 'Slightly stronger, 40 and 20 percent, so it reads on the night card.', 'data-theme="dark"', hero({ w: 400 }))}
${panel('Increase Contrast', 'The light is removed. The card keeps its shadow and hierarchy.', 'data-theme="light" data-contrast="more"', hero({ w: 400 }))}</div>`;

  // Do: the five places that carry it, each with its own gesture (owner round 3).
  const mini = (o) => `<div style="position:absolute;left:14px;right:14px;top:16px">${hero(Object.assign({ mini: true }, o))}</div>`;
  const DO = [
    ['Study · the source', 'Two still lights. Where the glow comes from.', mini({})],
    ['Today · reading lamp', 'A cone of light falls on the continue card; an ember on its foot marks how far you read.', mini({ motif: GL.M.lamp(32), over: 'Continue · Sam\'s iPhone', title: 'Ch. 3 — Kinetic theory, page 12', sub: 'Physics 201 · PDF · 32% read', action: 'Continue reading', icon: 'readMode' })],
    ['First run · dawn', 'The one place the light fills the screen: it rises, breathes and sends out horizon rings.', `<div style="position:absolute;inset:0;overflow:hidden"><i style="position:absolute;left:50%;top:calc(100% - 210px);width:420px;height:420px;margin-left:-210px;border-radius:50%;background:radial-gradient(closest-side,color-mix(in srgb,var(--tint) 66%,transparent),color-mix(in srgb,var(--tint) 30%,transparent) 38%,color-mix(in srgb,var(--tint) 10%,transparent) 62%,transparent 78%)"></i><i style="position:absolute;left:50%;top:100%;width:300px;height:300px;margin:-150px 0 0 -150px;border-radius:50%;border:1px solid color-mix(in srgb,var(--tint) 30%,transparent)"></i><div style="position:relative;text-align:center;padding-top:34px"><div class="t-over" style="font-size:9px;color:var(--tint-text)">Welcome to Inkstead</div><div style="font:700 19px/21px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-.6px;margin-top:6px">Your notes, by pen,<br><span style="color:var(--tint-text)">in plain files.</span></div><div style="display:flex;gap:6px;justify-content:center;margin-top:14px"><span class="btn btn-filled btn-s">Start</span><span class="btn btn-gray btn-s">I use Inkstead</span></div></div></div>`],
    ['Sync · pulse', 'Rings ripple out from the synced check and three device dots orbit it. Only when synced.', mini({ motif: GL.M.pulse('96%', '96%'), over: 'Sync · 3 other devices', title: 'Synced, up to date', sub: 'Last sync 9:40 · end-to-end encrypted', action: 'Sync now', icon: 'sync' })],
    ['Inkstead AI · aurora', 'Tint and violet drift past each other and sparks twinkle. Violet means AI, nowhere else.', mini({ motif: GL.M.aurora(), over: 'AI · runs on this iPad', title: 'Ask about your notes', sub: 'Answers only from your notes, with sources', action: 'Ask', icon: 'sparkle' })],
  ];
  // Don't examples, drawn with the light on so the mistake is visible.
  const rows = (n) => Array.from({ length: n }, (_, i) => `<div style="display:flex;align-items:center;gap:10px;height:40px;padding:0 14px;${i ? 'border-top:.5px solid var(--sep)' : ''}"><span style="width:22px;height:22px;border-radius:7px;background:var(--fill2)"></span><span style="height:8px;width:${120 + (i * 37) % 70}px;border-radius:4px;background:var(--fill3)"></span></div>`).join('');
  const dontBg = `<div class="glow-bg" style="left:-160px;top:-170px"></div><div style="position:relative;padding:22px 22px"><div style="font:700 24px Inter;letter-spacing:-.5px">Sync and devices</div><div class="card" style="margin-top:14px">${rows(3)}</div></div>`;
  const dontEmpty = `<div style="position:relative;height:100%"><div class="glow-bg" style="left:50%;top:-140px;transform:translateX(-50%)"></div><div style="position:relative;height:100%;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:6px"><span style="color:var(--label3)">${icon('folder', 40, { sw: 1.4 })}</span><b style="font:600 15px Inter">This folder is empty.</b><span class="sec" style="font:500 12px Inter">Add a notebook or move things here.</span></div></div>`;
  const dontList = `<div style="padding:18px 18px"><div class="card glow">${rows(4)}</div></div>`;
  const dontSheet = `<div style="position:absolute;inset:0;background:var(--scrim);opacity:.5"></div><div class="card glow" style="position:absolute;left:28px;right:28px;top:30px;bottom:-10px;border-radius:22px;padding:16px 18px"><div style="display:flex;justify-content:space-between;font:600 14px Inter"><span class="tint">Cancel</span><span>Open this PDF as</span><span class="tint">Add</span></div><div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-top:14px"><span style="height:96px;border-radius:14px;background:var(--fill)"></span><span style="height:96px;border-radius:14px;background:var(--fill)"></span></div></div>`;
  const dontPage = `<div class="page paper-lined glow" style="position:absolute;left:18px;right:18px;top:18px;bottom:18px;border-radius:14px;--gap:24px;--top:18px;padding:16px 18px"><div class="hand" style="font-size:24px;line-height:24px;color:var(--ink-a)">Carnot: η = 1 − Tc / Th</div><div class="hand" style="font-size:24px;line-height:24px;margin-top:0;color:var(--ink-a)">no engine beats it</div></div>`;
  const dontText = `<div class="glow" style="position:absolute;inset:0;padding:22px 26px;font:400 14.5px/22px 'Source Serif 4'">The pressure a gas exerts on the walls of its container arises from countless molecular collisions. Each collision transfers momentum, and the sum over a second is the force.</div>`;

  const doGrid = `<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(min(220px,100%),1fr));gap:20px">${DO.map(([t, w, inner]) => example(true, t, w, inner)).join('')}</div>`;
  const dontGrid = `<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(min(360px,100%),1fr));gap:26px 24px">
${example(false, 'Page backgrounds', 'No free-floating light behind a screen title, Settings or a list page. Only the welcome has one.', dontBg)}
${example(false, 'Empty states', 'An empty folder or search stays calm and plain.', dontEmpty)}
${example(false, 'Lists and rows', 'Rows are content. A light behind them makes them harder to scan.', dontList)}
${example(false, 'Sheets and menus', 'Overlays keep their own surface. No light inside them.', dontSheet)}
${example(false, 'Pages and ink', 'Notebook pages, whiteboards and the ink on them stay paper.', dontPage)}
${example(false, 'Reading text', 'PDF, ePub and Markdown text never sits on a light.', dontText)}</div>`;

  const spec = (k, v) => `<div class="ds-narrow-stack" style="display:flex;gap:4px 16px;padding:11px 0;border-top:.5px solid var(--sep)"><span style="width:200px;flex-shrink:0;font:600 13.5px Inter">${k}</span><span class="sec" style="font:500 13.5px/19px Inter">${v}</span></div>`;
  const rules = `<div class="ds-grid2" style="display:grid;grid-template-columns:1fr 1fr;gap:48px">
<div><div style="font:600 17px/24px Inter;letter-spacing:-.3px;max-width:560px">One blue light, a different gesture per place. Each gesture says something about its screen: a lamp for reading on, a pulse for devices in touch, an aurora for AI, a dawn for the first start. It lives in five places only. Every other screen has none.</div>
<div style="margin-top:18px">${spec('Where it is used', 'Hero cards: Study (still), Today (lamp), Sync (pulse, synced state only), AI (aurora). Full page: the First run welcome (dawn). Nowhere else.')}${spec('How many', 'One per screen. Dismissing the Today card removes it.')}${spec('Inventing a new one', 'Allowed for a new hero place, if the gesture means something there. Same tint, soft edges, slow motion, clipped to its card.')}${spec('Never', 'Page backgrounds (except the welcome), empty states, lists, sheets, menus, ink, pages, PDF, ePub or Markdown text.')}${spec('Increase Contrast', 'Hidden. The card keeps its shadow.')}${spec('Reduce Transparency', 'Stays. It is a light in the card, not glass.')}${spec('Reduce Motion', 'Every gesture stops in a calm frame. The light stays.')}</div></div>
<div><div class="t-over sec" style="margin-bottom:10px">Markup</div>
<div class="well" style="padding:16px 18px;border-radius:18px;background:var(--fill);font:500 13px/21px ui-monospace,Menlo,monospace;white-space:pre;overflow-x:auto">&lt;!-- Study --&gt;
&lt;div class="card card-shadow glow"&gt;…&lt;/div&gt;

&lt;!-- Today, Sync, AI --&gt;
&lt;div class="card card-shadow gl-host"&gt;
  GL.M.lamp() | pulse(cx, cy) | aurora()
  headline, facts, primary button
&lt;/div&gt;</div>
<div style="margin-top:18px">${spec('Light one', 'Left, 92 by 230 percent of the card. Tint at 36 percent fading to 15, then clear. Dark: 40 and 16.')}${spec('Light two', 'Top right, 52 by 170 percent. Tint at 18 percent, clear at the edge. Dark: 20.')}${spec('Clipping', 'The card clips both lights (overflow hidden, its own stacking context), so nothing leaks onto the page.')}${spec('Lamp', 'A 34 percent radial plus a conic ray from the top left, swaying 9 s. A 3 px track at the foot with an ember at the read position.')}${spec('Pulse', 'A 32 percent orb, three rings every 1.5 s, a dashed orbit with one dot per other device, 48 s per turn.')}${spec('Aurora', 'Tint 34 and violet 30 percent lights trading places over 13 to 15 s, a blurred ribbon, three four-point sparks.')}${spec('Code', 'gen/places/glows.js: GL.M.lamp, GL.M.pulse, GL.M.aurora and GL.CSS. .glow-soft and .glow-bg stay unused.')}</div></div></div>`;

  const body = `<div class="ds-bg" style="position:absolute;inset:0;background:var(--bg)"></div>${header('Glow', 'One soft light in the tint colour, with a different gesture in each of five hero places. It is a reward for the main thing to do next, so it stays rare.')}
<div class="ds-main" style="position:absolute;left:64px;right:64px;top:250px;display:flex;flex-direction:column;gap:56px">
<section>${sect('One card, three settings', 'The same Study card in light, dark and with Increase Contrast.')}${specimens}</section>
<section>${sect('The family', 'Same light, five gestures. Each one only where it means something.')}${doGrid}</section>
<section>${sect('Where it never goes', 'Drawn with the light on to show the mistake.')}${dontGrid}</section>
<section>${sect('The rule')}${rules}</section></div>`;
  return page.artboard({ ds: true, title: 'Lumen · System · Glow', w: W, h: H, body, logic: `${THEME_VALS}\n  vals() { return this.themeVals(); }`, extraCss: GL.CSS });
}

page.write(path.join(OUT, 'system', 'Glow.dc.html'), board());
