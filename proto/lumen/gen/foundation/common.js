// Shared pieces for the system and motion boards.
'use strict';
const path = require('path');
const KIT = path.join(__dirname, '../../kit');
const page = require(KIT + '/page');
const S = require(KIT + '/shell');
const { icon } = require(KIT + '/icons');
const K = require(KIT + '/ink');
const T = require(KIT + '/tokens');

const OUT = path.join(__dirname, '../../project');
const SYSTEM = ['Overview', 'Colors', 'Type', 'Components', 'Icons', 'Ink', 'Patterns', 'Glow', 'Languages', 'Coverage'];

// Board header: eyebrow, title, one-line intro, system nav, and one control row that the whole board follows
// (theme, Warm paper look, Increase Contrast, Reduce Motion, Reduce Transparency, language and device; the
// Android DS has the same row). In Arabic the header mirrors with the rest of the board.
function controls() {
  const seg = (items, o) => S.segmented(items, Object.assign({ small: true, fit: false }, o));
  const chip = (label, on, click, ic) => `<button class="chip chip-s ds-tg {{ ctl.${on} }}" onClick="{{ ctl.${click} }}" aria-pressed="{{ ctl.${on}P }}">${ic ? icon(ic, 15, { sw: 1.9 }) : ''}<span>${label}</span></button>`;
  return `<div class="ds-ctl" role="group" aria-label="Board settings">
${seg([{ label: 'Light', onClick: 'ctl.setLight', on: 'ctl.thLight' }, { label: 'Dark', onClick: 'ctl.setDark', on: 'ctl.thDark' }, { label: 'Automatic', onClick: 'ctl.setAuto', on: 'ctl.thAuto' }])}
${chip('Warm paper look', 'warm', 'flipWarm', 'paperLined')}${chip('Increase Contrast', 'mc', 'flipMc', 'contrast')}${chip('Reduce Motion', 'rm', 'flipRm', 'speed')}${chip('Reduce Transparency', 'rt', 'flipRt', 'layers')}
<div class="no-tr ds-lang">${seg([{ label: 'EN', onClick: 'ctl.setEN', on: 'ctl.lgEN' }, { label: 'NL', onClick: 'ctl.setNL', on: 'ctl.lgNL' }, { label: 'AR', onClick: 'ctl.setAR', on: 'ctl.lgAR' }])}</div></div>`;
}
// Device: the same board reflowed for that size class. A segmented control that folds into a pull-down (kit).
function deviceSwitch() {
  const DS = require(KIT + '/ds');
  const devs = DS.OPTIONS.map((n, i) => ({ label: n, onClick: `ctl.dev${i}`, on: `ctl.devOn${i}` }));
  return `<div class="ds-dev">${icon('devices', 17, { sw: 1.8 })}${S.segmented(devs, { small: true, style: 'flex:1;min-width:0' })}</div>`;
}
function header(title, intro, o = {}) {
  // Board names read as design-system words (Type = typography), hence the ds: context rows.
  const nav = SYSTEM.map((n) => n === title ? `<span class="chip chip-s on" aria-current="page" data-ctx="ds">${n}</span>` : `<a class="chip chip-s" href="/system/${n}.dc.html" data-ctx="ds">${n}</a>`).join('');
  return `<header style="position:absolute;left:64px;right:64px;top:48px;display:flex;flex-wrap:wrap;align-items:flex-start;justify-content:space-between;gap:20px 40px">
<div style="max-width:760px"><div style="display:flex;align-items:center;gap:10px"><span class="sb-mark">${K.brandStroke(17)}</span><span class="t-over sec">Lumen design system</span></div>
<h1 style="margin-top:18px;font:700 52px/58px 'Inter Tight',Inter,system-ui,sans-serif;letter-spacing:-1.6px" data-ctx="ds">${o.display || title}</h1>
<p class="sec" style="margin-top:10px;font:400 17px/25px Inter;letter-spacing:-.2px;max-width:680px">${intro}</p></div>
<div style="display:flex;flex-direction:column;align-items:flex-end;gap:14px;padding-top:2px;max-width:520px"><nav aria-label="System boards" style="display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end">${nav}</nav>${o.themes === false ? '' : deviceSwitch()}</div>
${o.themes === false ? '' : controls()}
</header>`;
}
// Logic shared by boards with the theme switch.
const THEME_VALS = `
  themeVals() {
    const t = this.themeName();
    return { toLight: this.on({ theme: 'light' }), toDark: this.on({ theme: 'dark' }), toPaper: this.on({ theme: 'paper' }),
      segLight: t === 'light' ? 'on' : '', segDark: t === 'dark' ? 'on' : '', segPaper: t === 'paper' ? 'on' : '' };
  }`;
// Section title inside a board.
const sect = (title, note) => `<div style="display:flex;flex-wrap:wrap;align-items:baseline;gap:4px 14px;margin-bottom:16px"><h2 class="t-title3" style="font-weight:700">${title}</h2>${note ? `<span class="sec t-footnote">${note}</span>` : ''}</div>`;
// Small caption under a specimen.
const cap = (t, sub) => `<div style="margin-top:8px;font:600 12px/15px Inter;letter-spacing:-.05px">${t}</div>${sub ? `<div class="sec num" style="font:500 11.5px/15px Inter">${sub}</div>` : ''}`;

// WCAG contrast ratio of two #RRGGBB colours.
function lum(hex) {
  const c = hex.replace('#', ''); const v = [0, 2, 4].map((i) => parseInt(c.slice(i, i + 2), 16) / 255).map((x) => (x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4)));
  return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}
function contrast(a, b) { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); }

// Motion board frame: a device-sized artboard with a title capsule and a Replay button.
function motionChrome(title, sub, o = {}) {
  const phone = o.device === 'iphone';
  return `<div class="glass" style="position:absolute;left:${o.left ?? (phone ? 16 : 24)}px;${phone ? 'bottom:28px' : 'bottom:24px'};height:52px;display:flex;align-items:center;gap:12px;padding:0 6px 0 18px;z-index:200">
<span style="display:flex;flex-direction:column;line-height:1.15"><span style="font:600 14px Inter;letter-spacing:-.2px">${title}</span><span class="sec" style="font:500 11.5px Inter">${sub}</span></span>
<button class="btn btn-filled btn-s" onClick="{{ replayAll }}" aria-label="Replay ${title}">${icon('repeat', 16, { sw: 2 })}Replay</button></div>`;
}

module.exports = { KIT, page, S, icon, K, T, OUT, SYSTEM, header, THEME_VALS, sect, cap, contrast, motionChrome, path };
