// Lumen on Android: artboard builder. Same DC skeleton and language machinery as the Apple kit
// (i18n.localize, logicalize, Arabic CSS), with the Material layer and Android tweaks:
// dark, language, look (Lumen blue | Warm paper | Dynamic colour), e-ink, more contrast, reduce motion.
'use strict';
const fs = require('fs');
const path = require('path');
const P = require('./paths');
const T = require('./tokens');
const LT = T.LT;
const { css: lumenCss } = require(P.LUMEN_KIT + '/css');
const K = require(P.LUMEN_KIT + '/ink');
const L = require(P.LUMEN_KIT + '/i18n');
const B = require(P.LUMEN_KIT + '/brand');
const { BASE_LOGIC, lint: lumenLint } = require(P.LUMEN_KIT + '/page');
const { css: androidCss } = require('./css');
const { TRAY_LOGIC } = require('./shell');
const MO = require('./motion');
const DS = require('./ds');

// Android rows join the shared table (English ¦ Dutch ¦ Arabic), in memory only.
function loadStrings() {
  const tab = L.table(); const dirs = [path.join(__dirname, 'strings'), path.join(__dirname, '../kit-extra/strings')].filter((d) => fs.existsSync(d));
  // kit-extra/strings: rows added by the Ink and Read screen boards (their own files; this kit only reads them).
  for (const f of dirs.flatMap((d) => fs.readdirSync(d).filter((x) => x.endsWith('.txt')).sort().map((x) => path.join(d, x)))) {
    for (const line of fs.readFileSync(f, 'utf8').split('\n')) {
      if (!line.trim() || line.startsWith('#')) continue;
      const [en, nl, ar] = line.split(' ¦ ').map((s) => (s || '').trim());
      if (!en) continue;
      const arx = ar && /^[^\p{L}]*[A-Za-z]/u.test(ar) ? '‏' + ar : ar;
      tab.set(en, [en, nl || '', arx || '']);
    }
  }
  return tab;
}
loadStrings();

const ANDROID_LOGIC = `
  // ---- Android tweaks (kit/page.js) ----
  einkOn() { return this.state.eink != null ? !!this.state.eink : !!this.props.eink; }
  lookId() { if (this.state.look) return this.state.look; const p = this.props.look; return p === 'Warm paper' ? 'warm' : p === 'Dynamic colour' ? 'dynamic' : 'lumen'; }
  autoDark() { try { return typeof window !== 'undefined' && window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches; } catch (e) { return false; } }
  themeName() {
    if (this.einkOn()) return 'light';
    let t = this.state.theme || (this.props.dark ? 'dark' : 'light');
    if (t === 'auto') t = this.autoDark() ? 'dark' : 'light';
    return t === 'light' && this.lookId() === 'warm' ? 'paper' : t;
  }
  langId() { const l = this.state.lang || this.props.language || 'EN'; return l === 'NL' || l === 'AR' || l === 'Pseudo' ? l : 'EN'; }
  androidVals() {
    const rm = this.state.reduceMotion != null ? this.state.reduceMotion : !!this.props.reduceMotion;
    const mc = this.state.moreContrast != null ? this.state.moreContrast : !!this.props.moreContrast;
    const e = this.einkOn(); const look = this.lookId(); const th = this.state.theme || (this.props.dark ? 'dark' : 'light');
    return { lookAttr: look === 'dynamic' ? 'dynamic' : 'lumen', einkAttr: e ? 'on' : 'off', einkOn: e, einkOff: !e,
      motionAttr: rm || e ? 'reduced' : 'full', contrastAttr: mc ? 'more' : 'normal', rmOn: rm, mcOn: mc,
      lookLumen: look === 'lumen' ? 'on' : '', lookWarm: look === 'warm' ? 'on' : '', lookDyn: look === 'dynamic' ? 'on' : '',
      thLight: th === 'light' ? 'on' : '', thDark: th === 'dark' ? 'on' : '', thAuto: th === 'auto' ? 'on' : '',
      setLumen: this.on({ look: 'lumen' }), setWarm: this.on({ look: 'warm' }), setDyn: this.on({ look: 'dynamic' }),
      setLight: this.on({ theme: 'light' }), setDark: this.on({ theme: 'dark' }), setAuto: this.on({ theme: 'auto' }),
      flipEink: () => this.setState({ eink: !e }), flipRm: () => this.setState({ reduceMotion: !rm }), flipMc: () => this.setState({ moreContrast: !mc }),
      einkCls: e ? 'on' : '', rmCls: rm ? 'on' : '', mcCls: mc ? 'on' : '',
      lgEN: this.langId() === 'EN' ? 'on' : '', lgNL: this.langId() === 'NL' ? 'on' : '', lgAR: this.langId() === 'AR' ? 'on' : '',
      setEN: this.on({ lang: 'EN' }), setNL: this.on({ lang: 'NL' }), setAR: this.on({ lang: 'AR' }) };
  }`;

// artboard({ title, w, h, body, state, logic, ink, tray, props, extraCss, rootStyle, dark, eink })
function artboard(o) {
  const w = o.w || 1440, h = o.h || 1200;
  const props = Object.assign({
    dark: { editor: 'boolean', default: !!o.dark },
    language: { editor: 'enum', options: ['EN', 'NL', 'AR', 'Pseudo'], default: o.language || 'EN' },
    look: { editor: 'enum', options: ['Lumen blue', 'Warm paper', 'Dynamic colour'], default: 'Lumen blue' },
    eink: { editor: 'boolean', default: !!o.eink },
    moreContrast: { editor: 'boolean', default: false },
    reduceMotion: { editor: 'boolean', default: false },
  }, DS.PROPS, o.props || {}, { $preview: { width: w, height: h } });
  const state = Object.assign({ theme: null, run: true }, o.state || {});
  const logic = o.logic || '';
  const extra = ANDROID_LOGIC + DS.LOGIC + MO.LOGIC + (o.tray ? TRAY_LOGIC : '');
  const lstr = L.logicStrings(BASE_LOGIC + extra + (o.ink ? K.INK_LOGIC : '') + logic);
  const loc = L.localize(o.body, lstr);
  // A separator that ends a Latin run belongs between runs, not inside the isolate: in Arabic it would land on the
  // far side of the run ("Problem set 6.pdf ·" then the time) instead of between the run and what follows.
  loc.markup = loc.markup.replace(/\s*([·—–])<\/bdi>/g, '</bdi> $1');
  // Mark elements whose whole text is one Latin isolate (a note title in an Arabic layout): css.js lays the cut ones
  // out left to right, so the ellipsis lands at the end of the title, not in front of it.
  loc.markup = loc.markup.replace(/<(\w+)((?:\s[^>]*)?)>(<bdi>[^<]*<\/bdi>)<\/\1>/g, (m, t, at, b) => (/\sdata-lt\b/.test(at) ? m : `<${t}${at} data-lt>${b}</${t}>`));
  const render = /\brenderVals\s*\(/.test(logic) ? '' : `
  renderVals() { const b = Object.assign(this.baseVals(), this.androidVals(), this.dsVals()); return Object.assign(b, this.vals ? this.vals(b) : {}); }`;
  const script = `class Component extends DCLogic {
  constructor(p) { super(p); this.state = ${JSON.stringify(state)};
    this._ROWS = ${JSON.stringify(loc.rows)}; this._LROWS = ${JSON.stringify(loc.logicRows)}; this._FITS = [];
    const rv = this.renderVals; this.renderVals = () => { this._moPre(); const v = this._i18n(rv.call(this)); v._fit = {}; return v; };
    // Motion runtime (kit/motion.js) after every mount and update; the board's own hooks run first.
    const dm = this.componentDidMount, du = this.componentDidUpdate;
    this.componentDidMount = (...a) => { if (dm) dm.apply(this, a); this._mo(); };
    this.componentDidUpdate = (...a) => { if (du) du.apply(this, a); this._mo(); }; }
${BASE_LOGIC}
${L.I18N_LOGIC}
${extra}
${o.ink ? K.INK_LOGIC : ''}
${logic}
${render}
}`;
  if (/<\/script/i.test(script)) throw new Error('logic must not contain </script>');
  const cssText = lumenCss() + '\n' + B.CSS + '\n' + androidCss() + '\n' + MO.CSS() + '\n' + DS.CSS() + '\n' + DS.fitCss() + '\n' + (o.extraCss || '');
  DS.FITS.clear();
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
${LT.FONTS_LINK}
${T.FONTS_LINK}
<style>
body{margin:0}
${cssText}
${L.arCss(cssText)}
</style>
</helmet>
<div class="lm an" dir="{{ dirAttr }}" lang="{{ langAttr }}" data-appicon="{{ appIconId }}" data-theme="{{ themeName }}" data-look="{{ lookAttr }}" data-eink="{{ einkAttr }}" data-motion="{{ motionAttr }}" data-contrast="{{ contrastAttr }}" data-pages="{{ pagesAttr }}" data-dev="{{ devAttr }}" data-wc="{{ wcAttr }}" data-hc="{{ hcAttr }}" style="width:${w}px;height:${h}px;position:relative;overflow:hidden;${o.rootStyle || ''}">
<div class="lm-screen">
${loc.markup}
</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='${JSON.stringify(props).replace(/&/g, '&amp;').replace(/'/g, '&#39;')}'>
${script}
</script>
</body>
</html>
`);
}

// Lint with the Apple kit rules, plus: one hole per style attribute, no Google Play Services names,
// no Apple-only words in visible text.
function lint(html) {
  const r = lumenLint(html);
  r.errors = r.errors.filter((e) => !/^bad links: (\/android\/\S+\s*)+$/.test(e));
  const xdc = html.slice(html.indexOf('<x-dc>'), html.indexOf('</x-dc>'));
  const two = [...xdc.matchAll(/\sstyle="([^"]*)"/g)].filter((m) => (m[1].match(/\{\{/g) || []).length > 1);
  if (two.length) r.errors.push(`${two.length} style attribute(s) with two holes`);
  if (/com\.google\.android\.gms|firebase|play-services/i.test(html)) r.errors.push('Google Play Services reference');
  const visible = xdc.replace(/<style>[\s\S]*?<\/style>/g, '').replace(/<[^>]+>/g, ' ');
  const apple = visible.match(/\b(VoiceOver|iCloud|App Store|Liquid Glass|SF Symbols|Face ID)\b/g);
  if (apple && !/data-words-ok/.test(xdc)) r.warnings.push('Apple words in text: ' + [...new Set(apple)].join(', '));
  return r;
}
// Ink strokes from the shared kit are long absolute M/L polylines with one decimal. Relative coordinates from the
// same rounded points draw the identical stroke in about half the bytes (Notebook boards were near 470 KB).
const num1 = (v) => { const t = (Math.round(v * 10) / 10).toFixed(1).replace(/\.0$/, ''); return t.replace(/^(-?)0\./, '$1.'); };
function minPath(d) {
  if (!/^[MLAZ\d.\s,-]+$/.test(d) || !/L/.test(d)) return d;
  const toks = d.match(/[MLAZ]|-?\d*\.?\d+/g); if (!toks) return d;
  let out = '', px = 0, py = 0, sx = 0, sy = 0, i = 0, last = '';
  const put = (v) => { out += (v[0] === '-' || /[A-Za-z]$/.test(out) || (v[0] === '.' && /\.\d*$/.test(out))) ? v : ' ' + v; };
  while (i < toks.length) {
    let c = toks[i];
    if (/[MLAZ]/.test(c)) i++; else if (last === 'M' || last === 'l') c = 'L'; else return d;
    if (c === 'Z') { out += 'Z'; px = sx; py = sy; last = 'Z'; continue; }
    if (c === 'A') {
      const a = toks.slice(i, i + 7); if (a.length < 7 || a.some((t) => /[A-Z]/.test(t))) return d; i += 7;
      out += 'A'; a.slice(0, 5).forEach((t) => put(String(+t))); px = Math.round(+a[5] * 10) / 10; py = Math.round(+a[6] * 10) / 10; put(num1(px)); put(num1(py)); last = 'A'; continue;
    }
    const x = Math.round(+toks[i] * 10) / 10, y = Math.round(+toks[i + 1] * 10) / 10; if (isNaN(x) || isNaN(y)) return d; i += 2;
    if (c === 'M') { out += 'M'; put(num1(x)); put(num1(y)); sx = x; sy = y; last = 'M'; }
    else { if (last !== 'l') out += 'l'; put(num1(x - px)); put(num1(y - py)); last = 'l'; }
    px = x; py = y;
    if (last === 'l') last = 'l';
  }
  return out.length < d.length ? out : d;
}
function write(file, html, o = {}) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  html = html.replace(/ d="([^"{}]{200,})"/g, (m, d) => ` d="${minPath(d)}"`);
  const r = lint(html);
  fs.writeFileSync(file, html);
  const tag = r.errors.length ? 'ERROR' : r.warnings.length ? 'warn' : 'ok';
  console.log(`${tag} ${path.basename(file)} ${r.kb} KB${r.errors.length ? ' | ' + r.errors.join('; ') : ''}${r.warnings.length ? ' | ' + r.warnings.join('; ') : ''}`);
  if (r.errors.length && !o.force) throw new Error('lint failed for ' + file);
  return r;
}

module.exports = { artboard, lint, write, ANDROID_LOGIC, loadStrings };
