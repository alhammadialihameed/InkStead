// Lumen artboard builder: produces the exact Claude Design skeleton, adds the shared stylesheet,
// the theme root, base logic (theme, set/toggle/replay helpers, optional INK_LOGIC) and a lint pass.
'use strict';
const fs = require('fs');
const path = require('path');
const T = require('./tokens');
const { css } = require('./css');
const K = require('./ink');
const { AREAS } = require('./shell');
const L = require('./i18n');
const DS = require('./ds');
const MO = require('./motion');

// Base methods every Lumen artboard gets. `vals()` (written by the caller) is merged over baseVals().
const BASE_LOGIC = `
  themeName() { return this.state.theme || (this.props.dark ? 'dark' : 'light'); }
  set(patch) { this.setState(patch); }
  on(patch) { return () => this.setState(typeof patch === 'function' ? patch(this.state) : patch); }
  toggle(key) { return () => this.setState({ [key]: !this.state[key] }); }
  // play([[ms, patch], ...]): timed state changes from now; cancels a running sequence first.
  play(steps) { this.stop(); this._seq = steps.map(([ms, patch]) => setTimeout(() => this.setState(typeof patch === 'function' ? patch(this.state) : patch), ms)); }
  stop() { (this._seq || []).forEach(clearTimeout); this._seq = []; if (this._tick) { clearInterval(this._tick); this._tick = null; } }
  componentWillUnmount() { this.stop(); }
  replay(key) { const k = key || 'run'; this.setState({ [k]: false }); setTimeout(() => this.setState({ [k]: true }), 40); }
  // AI switches (core AiSwitch): the aiFeatures tweak is the master switch; listenOff is AiSwitch Listen.
  _tell(m) { if (this.say) this.say(m); else if (this.toastShow) this.toastShow(m); }
  aiShown() { return this.props.aiFeatures !== false && !this.state.aiOff; }
  baseVals() {
    const t = this.themeName(); const ai = this.aiShown();
    return {
      aiShow: ai, aiHidden: !ai, listenShow: ai && !this.state.listenOff,
      listenTurnOff: () => { clearInterval(this._lt); this.setState({ listenOff: true, listen: false, lplay: false, ov: null, sheet: null, menu: null }); this._tell('Listen is off. Turn it on again in Settings, AI'); },
      themeName: t, isDark: t === 'dark', isLight: t !== 'dark',
      motionAttr: this.state.reduceMotion ? 'reduced' : 'full',
      rtAttr: this.state.reduceTransparency ? 'on' : 'off',
      contrastAttr: this.state.moreContrast ? 'more' : 'normal',
      pagesAttr: this.state.pagesLight ? 'light' : 'auto',
    };
  }`;

function escAttr(s) { return String(s).replace(/&/g, '&amp;').replace(/'/g, '&#39;'); }

// artboard({
//   title: 'Lumen · iPad · Library', w: 1180, h: 820,
//   body: '<markup inside the root>',
//   state: { sheet: null },            // initial state (JSON-serialisable)
//   logic: 'vals() { return {...}; }', // extra class methods; define vals() or your own renderVals()
//   ink: true,                          // paste INK_LOGIC (drawable surfaces)
//   aiTweak: true,                      // adds the aiFeatures tweak (AI master switch): hides aiShow / listenShow entries
//   dark: false,                        // default of the dark tweak (Studio: true)
//   props: { extra tweaks },            // merged into data-props
//   extraCss: '.my{...}',
//   rootStyle: 'background:var(--grouped)', rootClass: 'extra',
// })
// Motion runtime as embedded in a board: indentation and comment lines dropped (the source keeps them), and the iPad
// content-column moves only on boards wider than a phone, so the heaviest iPhone boards stay under 900 KB.
// Each board takes only the motion CSS and runtime parts its markup uses (kit/motion.js CSS(src), logic(src, wide)).
const moLogic = (w, src) => MO.logic(src, w > 700);

function artboard(o) {
  const w = o.w || 1180, h = (o.h || 820) + (o.ds ? 56 : 0); // DS boards: room for the control row
  const props = Object.assign({ dark: { editor: 'boolean', default: !!o.dark }, language: { editor: 'enum', options: ['EN', 'NL', 'AR', 'Pseudo'], default: o.language || 'EN' } }, o.aiTweak ? { aiFeatures: { editor: 'boolean', default: true } } : {}, o.props || {}, o.ds ? DS.PROPS : {}, { $preview: { width: w, height: h } });
  const state = Object.assign({ theme: null, run: true }, o.state || {});
  const logic = o.logic || '';
  // Languages: visible table strings become {{ tr.kN }} holes; logic strings are matched at render time.
  let body = o.ds ? DS.wrap(o.body) : o.body;
  const fitIds = [...new Set([...body.matchAll(/data-fit="(f\d+)"/g)].map((m) => m[1]))];
  const tag = 'b' + (Buffer.from(o.title || '').reduce((h, c) => (h * 31 + c) >>> 0, 7) % 46656).toString(36);
  const fits = fitIds.map((id) => tag + id);
  for (const id of fitIds) body = body.split(`data-fit="${id}"`).join(`data-fit="${tag}${id}"`).split(`_fit.${id}.`).join(`_fit.${tag}${id}.`);
  // Markdown blocks take their own direction from their first strong character (UI-08).
  body = body.replace(/<(p|div|li|h1|h2|h3|blockquote)(\s[^>]*?\bclass="[^"]*\bmd-(?:p|h1|h2|h3|q|li|cb|task|tasks|tbl|props)\b[^"]*")/g, (m, t, rest) => /\sdir=/.test(rest) ? m : `<${t} dir="auto"${rest}`);
  const lstr = L.logicStrings(BASE_LOGIC + (o.ink ? K.INK_LOGIC : '') + (o.ds ? DS.LOGIC : '') + logic);
  const loc = L.localize(body, lstr);
  body = loc.markup;
  // A truncating line that holds only a Latin name (a note title in an Arabic layout) is marked here, at build time, so
  // the ellipsis lands at the end of the name from the first frame: the rule on [data-bidi=ltr] in css.js lays it out
  // left to right. kit/i18n.js _bidiCheck sets the same attribute after mount; it stays the fallback for text that
  // arrives later. Same idea as the Android kit (data-lt in lumen-android/kit/page.js). Centred titles are left alone.
  const TRUNC = /(^|\s)(ellip|row-title|row-sub|row-value|tile-title|tile-meta|sb-label|menu-head|sd-name)(\s|$)/;
  body = body.replace(/<(\w+)((?:\s[^>]*)?)>(<bdi>[^<]*<\/bdi>)<\/\1>/g, (m, t, at, b) => (TRUNC.test((/\sclass="([^"]*)"/.exec(at) || [])[1] || '') && !/\sdata-bidi\b/.test(at) ? `<${t}${at} data-bidi="ltr">${b}</${t}>` : m));
  const hasRender = /\brenderVals\s*\(/.test(logic);
  const render = hasRender ? '' : `
  renderVals() { const b = ${o.ds ? 'Object.assign(this.baseVals(), this.dsVals())' : 'this.baseVals()'}; return Object.assign(b, this.vals ? this.vals(b) : {}); }`;
  const moSrc = body + BASE_LOGIC + logic + (o.extraCss || '') + (o.ink ? K.INK_LOGIC : '') + (o.ds ? DS.LOGIC : '');
  const script = `class Component extends DCLogic {
  constructor(p) { super(p); this.state = ${JSON.stringify(state)};
    this._ROWS = ${JSON.stringify(loc.rows)}; this._LROWS = ${JSON.stringify(loc.logicRows)}; this._GROWS = ${JSON.stringify(L.genRows().map((r) => [r[0], '', r[2]]))}; this._FITS = ${JSON.stringify(fits)};
    const rv = this.renderVals, dm = this.componentDidMount, du = this.componentDidUpdate;
    this.renderVals = () => { this._moPre(); const v = this._i18n(rv.call(this)); v._fit = this._fitVals(); return v; };
    this.componentDidMount = (...a) => { if (dm) dm.apply(this, a); this._fitSoon(); this._bidiSoon(); this._mo(); };
    this.componentDidUpdate = (...a) => { if (du) du.apply(this, a); this._fitSoon(); this._bidiSoon(); this._mo(); }; }
${BASE_LOGIC}
${L.I18N_LOGIC}
${moLogic(w, moSrc)}
  _fitSoon() { if (!this._FITS.length) return; clearTimeout(this._fitT); this._fitT = setTimeout(() => this._fitCheck(), 40); }
${o.ink ? K.INK_LOGIC : ''}
${o.ds ? DS.LOGIC : ''}
${logic}
${render}
}`;
  if (/<\/script/i.test(script)) throw new Error('logic must not contain </script>');
  const cssText = css() + '\n' + require('./brand').CSS + '\n' + MO.CSS(moSrc) + '\n' + (o.ds ? DS.CSS + '\n' : '') + (o.extraCss || '');
  return L.logicalize(`<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>${o.title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
${T.FONTS_LINK}
<style>
body{margin:0}
${cssText}
${L.arCss(cssText)}
</style>
</helmet>
<div class="lm ${o.rootClass || ''}" dir="{{ dirAttr }}" lang="{{ langAttr }}" data-appicon="{{ appIconId }}" data-theme="{{ themeName }}" data-motion="{{ motionAttr }}" data-rt="{{ rtAttr }}" data-contrast="{{ contrastAttr }}" data-pages="{{ pagesAttr }}"${o.ds ? ' data-dev="{{ devAttr }}" data-sc="{{ scAttr }}"' : ''} style="width:${w}px;height:${h}px;position:relative;overflow:hidden;${o.rootStyle || ''}">
<div class="lm-screen">
${body}
</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='${escAttr(JSON.stringify(props))}'>
${script}
</script>
</body>
</html>
`);
}

// Static checks for the shared rules. Returns { errors: [], warnings: [], kb }.
function lint(html, file = '') {
  const errors = [], warnings = [];
  const kb = Buffer.byteLength(html) / 1024;
  if (kb > 900) errors.push(`size ${kb.toFixed(0)} KB > 900 KB`); else if (kb > 400) warnings.push(`size ${kb.toFixed(0)} KB > 400 KB`);
  if (/\p{Extended_Pictographic}/u.test(html.replace(/[©®™←-⇿⌀-⏿■-◿☀-⛿✀-➿]/g, ''))) errors.push('emoji found');
  const xdc = html.slice(html.indexOf('<x-dc>'), html.indexOf('</x-dc>'));
  if (/<iframe|<img\b/i.test(xdc)) errors.push('iframe or img in markup');
  const scr = html.slice(html.indexOf('data-dc-script'));
  if (/innerHTML|appendChild|createElement|insertAdjacentHTML|addEventListener\(\s*['"]key/.test(scr)) errors.push('DOM building or global key handler in logic');
  const holeRe = /\{\{\s*([^}]*?)\s*\}\}/g; let m;
  const bad = new Set();
  while ((m = holeRe.exec(xdc))) { const v = m[1]; if (!/^([A-Za-z_$][\w$]*(\.[\w$]+)*|true|false|null|-?\d+(\.\d+)?)$/.test(v)) bad.add(v); }
  if (bad.size) errors.push('non-dotted holes: ' + [...bad].slice(0, 6).join(' | '));
  const hrefRe = /href="([^"]+)"/g; const badHref = new Set();
  while ((m = hrefRe.exec(xdc))) {
    const h = m[1];
    if (h.startsWith('https://fonts.googleapis.com')) continue;
    const a = /^\/(ipad|iphone|system|motion)\/([A-Za-z_]+)\.dc\.html$/.exec(h);
    if (!a) { badHref.add(h); continue; }
    if ((a[1] === 'ipad' || a[1] === 'iphone') && !AREAS.includes(a[2]) && !a[2].startsWith('_')) badHref.add(h);
  }
  if (badHref.size) errors.push('bad links: ' + [...badHref].slice(0, 6).join(' '));
  const btnRe = /<button\b([^>]*)>([\s\S]*?)<\/button>/g;
  let unlabeled = 0;
  while ((m = btnRe.exec(xdc))) { const text = m[2].replace(/<svg[\s\S]*?<\/svg>/g, '').replace(/<[^>]+>/g, '').trim(); if (!text && !/aria-label=/.test(m[1])) unlabeled += 1; }
  if (unlabeled) warnings.push(`${unlabeled} icon-only button(s) without aria-label`);
  if (!/"dark":\{"editor":"boolean"/.test(html)) errors.push('missing dark tweak');
  return { file, errors, warnings, kb: Math.round(kb) };
}

// Write an artboard under the project folder, lint it and print a one-line report.
// write('/abs/.../project/ipad/Library.dc.html', html) -> lint result. Throws on lint errors unless o.force.
// A font stack that ends in a web font falls back to the browser's default face (often a serif) while the font
// loads or when it is blocked. Give every such declaration its generic family; @font-face names stay single.
const STACK_END = { Inter: ',system-ui,sans-serif', "'Inter Tight'": ',Inter,system-ui,sans-serif', "'Source Serif 4'": ',Georgia,serif', Caveat: ',cursive' };
function fontStacks(html) {
  return html.replace(/(\bfont(?:-family)?\s*:\s*)([^;"{}<>`\\]*?)(Inter|'Inter Tight'|'Source Serif 4'|Caveat)(?=\s*(?:;|"|\}|`|<|!important))/g, (m, a, b, f, i, s) => {
    if (s.slice(Math.max(0, i - 11), i) === '@font-face{') return m;
    return a + b + f + STACK_END[f];
  }).replace(/font-family="(Inter|Inter Tight|Caveat)"/g, (m, f) => `font-family="${f === 'Inter Tight' ? "'Inter Tight'" : f}${STACK_END[f === 'Inter Tight' ? "'Inter Tight'" : f]}"`);
}

function write(file, html, o = {}) {
  html = fontStacks(html);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const r = lint(html, file);
  fs.writeFileSync(file, html);
  const tag = r.errors.length ? 'ERROR' : r.warnings.length ? 'warn' : 'ok';
  console.log(`${tag} ${path.basename(file)} ${r.kb} KB${r.errors.length ? ' | ' + r.errors.join('; ') : ''}${r.warnings.length ? ' | ' + r.warnings.join('; ') : ''}`);
  if (r.errors.length && !o.force) throw new Error('lint failed for ' + file);
  return r;
}

module.exports = { artboard, lint, write, fontStacks, BASE_LOGIC };
