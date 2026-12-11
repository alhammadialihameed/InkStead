// Lumen languages: English, Dutch, Arabic (right to left) and a pseudo language for long-text checks.
// The kit applies this to every artboard at build time, so generators keep writing plain English:
// 1. localize(): visible UI strings that are in the string table (kit/strings/*.tsv) become holes
//    ({{ tr.k12 }}); the board embeds only the rows it uses. Strings computed in logic (toasts, list
//    items) are translated at render time by exact match against the same rows.
// 2. logicalize(): physical CSS (left, margin-right, text-align:left, ...) becomes logical
//    (inset-inline-start, margin-inline-end, text-align:start), so dir=rtl mirrors by itself.
//    Never-mirror areas (pages, ink, PDF, media, clocks) set direction:ltr in css.js, which makes the
//    same logical rules resolve to physical left inside them.
// 3. arCss(): Arabic type rules derived from the stylesheet (+15% line height, no letter spacing, no caps).
'use strict';
const fs = require('fs');
const path = require('path');

// ---- string table --------------------------------------------------------------------------------------
// Rows in kit/strings/*.txt: English ¦ Dutch ¦ Arabic. Empty cells fall back to English. Lines starting with # are comments.
let TABLE = null; let GEN = null;
const AR = require('./ar');
// Rows in kit/strings/*.txt: English ¦ Dutch ¦ Arabic. Empty cells fall back to English. Lines starting with # are comments.
// Files named g*.txt hold generic rows (days, months, sync and status words): they never replace a row of the other
// files, and every board embeds them so lines built at run time can be composed from them (kit/ar.js).
// A key "ctx:English" is the same string in a narrow context (data-ctx="ctx" on the element), e.g. one-letter weekdays.
// A number never wraps away from its noun: "12 dagen", "pagina 12".
const glue = (t) => typeof t === 'string' ? t.replace(/(\d)[ ](?=\p{L})/gu, '$1\u00a0').replace(/(\p{L})[ ](?=\d{1,4}(?![\d.,]\d))/gu, '$1\u00a0') : t;
function table() {
  if (TABLE) return TABLE;
  TABLE = new Map(); GEN = [];
  const dir = path.join(__dirname, 'strings');
  if (!fs.existsSync(dir)) return TABLE;
  const files = fs.readdirSync(dir).filter(f => f.endsWith('.txt')).sort((a, b) => (a[0] === 'g') - (b[0] === 'g') || a.localeCompare(b));
  for (const f of files) {
    const generic = f[0] === 'g';
    for (const line of fs.readFileSync(path.join(dir, f), 'utf8').split('\n')) {
      if (!line.trim() || line.startsWith('#')) continue;
      const [en, nl, ar] = line.split(' ¦ ').map(s => (s || '').trim());
      if (!en) continue;
      // Arabic: numbers agree with their noun, and a line that starts with a Latin word (iOS 26 · ...) gets a
      // right-to-left mark, so isolated holes keep RTL order
      const arp = ar ? glue(AR.plural(ar)) : ar;
      const arx = arp && /^[^\p{L}]*[A-Za-z]/u.test(arp) ? '‏' + arp : arp;
      if (generic) { const have = TABLE.get(en); GEN.push(have ? [en, '', have[2] || arx || ''] : [en, '', arx || '']); if (have) continue; }
      TABLE.set(en, [en, glue(nl || ''), arx || '']);
    }
  }
  return TABLE;
}
function genRows() { table(); return GEN; }

// ---- markup walker --------------------------------------------------------------------------------------
// Content never translates or mirrors: pages, ink, readers, PDF, tiles' inner drawings, Markdown bodies.
const SKIP_CLASS = /(^|\s)(page|pageink|epage|espread|epno|pdf-pg|pdf-page|pdf-stage|sl|t-read|hand|scrollbook|md-[a-z0-9-]+|mdl|tile-inner|no-tr)(\s|$)/;
const VOID = new Set(['area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'source', 'track', 'wbr']);
const decode = s => s.replace(/&nbsp;/g, ' ').replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
const norm = s => decode(s).replace(/\s+/g, ' ').trim();

// walk(markup, { text(raw, skip) -> replacement|undefined, attr(name, raw, skip) -> replacement|undefined })
function walk(markup, cb) {
  const out = []; const stack = []; // entries: { tag, skip, attrs }
  const re = /<!--[\s\S]*?-->|<(\/?)([a-zA-Z][\w-]*)((?:[^>"']|"[^"]*"|'[^']*')*?)(\/?)>|([^<]+)/g;
  let m;
  const skipping = () => stack.length && stack[stack.length - 1].skip;
  while ((m = re.exec(markup))) {
    if (m[0].startsWith('<!--')) { out.push(m[0]); continue; }
    if (m[5] !== undefined) { const top = stack.length ? stack[stack.length - 1] : null; const r = cb.text ? cb.text(m[5], skipping(), top ? top.tag : '', top ? top.attrs : '') : undefined; out.push(r === undefined ? m[5] : r); continue; }
    const close = m[1] === '/', tag = m[2].toLowerCase(); let attrs = m[3]; const selfClose = m[4] === '/';
    if (close) { for (let i = stack.length - 1; i >= 0; i--) if (stack[i].tag === tag) { stack.length = i; break; } out.push(m[0]); continue; }
    const parentSkip = skipping();
    const cls = /\bclass="([^"]*)"/.exec(attrs);
    // data-tr marks a UI control inside note content (Add property) that is translated anyway
    // data-tr also lets a UI label that wears a content class (a caption in the hand face, a pen colour name on a
    // paper swatch) translate; its children still follow their own classes
    const tr = /\sdata-tr[\s>=]/.test(attrs + '>');
    const skip = (parentSkip && !tr) || tag === 'svg' || tag === 'style' || tag === 'script' || /\btranslate="no"/.test(attrs) || (!tr && cls && SKIP_CLASS.test(cls[1].replace(/\{\{[^}]*\}\}/g, '')));
    if (cb.attr) attrs = attrs.replace(/(\s)(aria-label|placeholder|title)="([^"]*)"/g, (all, sp, name, raw) => { const r = cb.attr(name, raw, skip); return r === undefined ? all : `${sp}${name}="${r}"`; });
    out.push(`<${m[2]}${attrs}${selfClose ? '/' : ''}>`);
    if (!selfClose && !VOID.has(tag)) stack.push({ tag, skip, attrs });
  }
  return out.join('');
}

// Candidate UI strings in a markup fragment (tooling: kit/strings coverage).
function candidates(markup) {
  const found = new Set();
  const keep = s => { const t = norm(s); if (t && /\p{L}/u.test(t) && !t.includes('{{')) found.add(t); };
  walk(markup, { text(raw, skip) { if (!skip) keep(raw); }, attr(n, raw, skip) { if (!skip) keep(raw); } });
  return found;
}

// Replace table strings in markup by holes. Returns { markup, rows } where rows[i] = [en, nl, ar].
function localize(markup, extraStrings = []) {
  const T = table(); const index = new Map(); const rows = [];
  const keyFor = (en, paths) => { const id = en + (paths ? '|' + paths.join(',') : ''); if (!index.has(id)) { index.set(id, 'k' + rows.length); rows.push(paths ? [...T.get(en), paths] : T.get(en)); } return index.get(id); };
  // loop variables of sc-for: holes on them change per item, so their text cannot become one template value
  const loopVars = new Set(); markup.replace(/<sc-for\b[^>]*\bas="(\w+)"/g, (a, v) => loopVars.add(v));
  const out = walk(markup, {
    text(raw, skip, parent, attrs) {
      if (skip) return undefined;
      const ctx = attrs && /\bdata-ctx="(\w+)"/.exec(attrs);
      if (ctx && !raw.includes('{{')) { const ck = ctx[1] + ':' + norm(raw); if (T.has(ck)) { const r = T.get(ck); const id = ck; if (!index.has(id)) { index.set(id, 'k' + rows.length); rows.push([norm(raw), r[1], r[2]]); } return `${/^\s*/.exec(raw)[0]}{{ _tr.${index.get(id)} }}${/\s*$/.exec(raw)[0]}`; } }
      const lead = /^\s*/.exec(raw)[0], trail = /\s*$/.exec(raw)[0];
      if (raw.includes('{{')) {
        // text with holes ("Streak of {{ streak }} days") is a template row "Streak of {0} days"
        const paths = []; const key = norm(raw.replace(/\{\{\s*([\w.]+)\s*\}\}/g, (a, p) => `{${paths.push(p) - 1}}`));
        if (key.includes('{{') || !T.has(key) || paths.some(p => loopVars.has(p.split('.')[0]))) return undefined;
        return `${lead}{{ _tr.${keyFor(key, paths)} }}${trail}`;
      }
      const t = norm(raw); if (!t) return undefined;
      if (!T.has(t) && /^\d+(?:[.,]\d+)? %$/.test(t)) { const id = '%|' + t; if (!index.has(id)) { index.set(id, 'k' + rows.length); rows.push([t, '', t.replace(' %', '%')]); } return `${lead}{{ _tr.${index.get(id)} }}${trail}`; }
      if (!T.has(t) && !/^(textarea|option|title|bdi|code|pre)$/.test(parent)) {
        // a line the table does not hold as a whole ("Thesis · Yesterday"): Arabic gets one hole per translated part,
        // names stay as written and isolated; English and Dutch show the same text as before
        const sg = AR.segments(t, (x) => { const r = T.get(x); return r && r[2] ? r[2] : null; });
        if (sg) return lead + sg.map(g => { if (g.lit !== undefined) return g.lit; if (g.lat !== undefined) return `<bdi>${g.lat.trim()}</bdi>`.replace(/^/, /^\s/.test(g.lat) ? ' ' : '') + (/\s$/.test(g.lat) ? ' ' : '');
          const id = 'seg|' + g.en; if (!index.has(id)) { index.set(id, 'k' + rows.length); rows.push([g.en, '', g.ar]); } return `${g.lead}{{ _tr.${index.get(id)} }}${g.trail}`; }).join(' · ') + trail;
      }
      if (!T.has(t)) return (/[A-Za-z]{2}/.test(t) || /^#[0-9A-Fa-f]{3,8}\b/.test(t)) && !/^(textarea|option|title|bdi|code|pre)$/.test(parent) ? `${lead}<bdi>${raw.trim()}</bdi>${trail}` : undefined; // content keeps its own direction in RTL; colour values read #RRGGBB
      if (false) return /[A-Za-z]{2}/.test(t) && !/^(textarea|option|title|bdi|code|pre)$/.test(parent) ? `${lead}<bdi>${raw.trim()}</bdi>${trail}` : undefined; // content keeps its own direction in RTL
      return `${lead}{{ _tr.${keyFor(t)} }}${trail}`;
    },
    attr(name, raw, skip) {
      if (raw.includes('{{')) return undefined;
      const t = norm(raw); if (!t || !T.has(t)) return undefined;
      return `{{ _tr.${keyFor(t)} }}`;
    },
  });
  // strings the logic computes (toasts, menu items built in vals): same rows, matched at render time
  const logicRows = [];
  for (const s of extraStrings) if (T.has(s) && !index.has(s)) { index.set(s, null); logicRows.push(T.get(s)); }
  return { markup: out, rows, logicRows };
}

// Text nodes that mix words and holes, as template keys (tooling).
function templates(markup) {
  const found = new Set();
  walk(markup, { text(raw, skip) { if (skip || !raw.includes('{{')) return; let i = 0; const k = norm(raw.replace(/\{\{\s*([\w.]+)\s*\}\}/g, () => `{${i++}}`)); if (/\p{L}{2}/u.test(k.replace(/\{\d+\}/g, '')) && !k.includes('{{')) found.add(k); } });
  return found;
}

// String literals in logic that are table rows.
function logicStrings(script) {
  const T = table(); const found = new Set(); let m;
  const re = /'((?:[^'\\\n]|\\.){1,200})'|"((?:[^"\\\n]|\\.){1,200})"|`([^`$\\\n]{1,200})`/g;
  while ((m = re.exec(script))) { const s = (m[1] || m[2] || m[3] || '').replace(/\\'/g, "'").replace(/\\"/g, '"'); if (T.has(s)) found.add(s); }
  return found;
}

// ---- physical to logical CSS -------------------------------------------------------------------------
const PROPS = [
  [/(^|[;{\s"'])left(\s*:\s*)(?!50%)/g, '$1inset-inline-start$2'],
  [/(^|[;{\s"'])right(\s*:)/g, '$1inset-inline-end$2'],
  [/(^|[;{\s"'])(margin|padding|border)-left(?=[\s:-])/g, '$1$2-inline-start'],
  [/(^|[;{\s"'])(margin|padding|border)-right(?=[\s:-])/g, '$1$2-inline-end'],
  [/(^|[;{\s"'])border-top-left-radius(?=\s*:)/g, '$1border-start-start-radius'],
  [/(^|[;{\s"'])border-top-right-radius(?=\s*:)/g, '$1border-start-end-radius'],
  [/(^|[;{\s"'])border-bottom-left-radius(?=\s*:)/g, '$1border-end-start-radius'],
  [/(^|[;{\s"'])border-bottom-right-radius(?=\s*:)/g, '$1border-end-end-radius'],
  [/(text-align\s*:\s*)left\b/g, '$1start'],
  [/(text-align\s*:\s*)right\b/g, '$1end'],
  [/(float\s*:\s*)left\b/g, '$1inline-start'],
  [/(float\s*:\s*)right\b/g, '$1inline-end'],
];
// Four-value shorthands (top right bottom left) with different left and right values mirror too.
const topTokens = v => { const t = []; let d = 0, cur = ''; for (const ch of v.trim()) { if (ch === '(') d++; if (ch === ')') d--; if (/\s/.test(ch) && !d) { if (cur) t.push(cur); cur = ''; } else cur += ch; } if (cur) t.push(cur); return t; };
const SHORT = /(^|[;{\s"'])(margin|padding|inset|border-radius)(\s*:\s*)([^;{}"'!]+?)(\s*!important)?(?=\s*(?:;|}|"|'|$))/g;
const shorthands = css => css.replace(SHORT, (m, pre, prop, colon, val, imp = '') => {
  if (val.includes('/') || val.includes('{{')) return m;
  const t = topTokens(val); if (t.length !== 4 || t[1] === t[3]) return m;
  if (prop === 'border-radius') return `${pre}border-start-start-radius:${t[0]}${imp};border-start-end-radius:${t[1]}${imp};border-end-end-radius:${t[2]}${imp};border-end-start-radius:${t[3]}${imp}`;
  return `${pre}${prop}-block:${t[0]} ${t[2]}${imp};${prop}-inline:${t[3]} ${t[1]}${imp}`;
});
// A block that keeps left:50% physical (centred on the box) keeps its margins physical too, or the
// centring offset would point the other way in right to left.
const toLogicalBlock = css => /(^|[;{\s"'])left\s*:\s*50%/.test(css) ? PROPS.filter(([re]) => !/margin\|padding\|border\)-(left|right)/.test(re.source)).reduce((s, [re, rep]) => s.replace(re, rep), css)
  : PROPS.reduce((s, [re, rep]) => s.replace(re, rep), shorthands(css));
const toLogical = css => css.replace(/[^{}]+/g, toLogicalBlock);

// Convert the stylesheet and every static style attribute. Holes stay as they are (runtime styles are
// physical on purpose: ink, drag positions and the pen tray's dock follow the hand, not the language).
function logicalize(html) {
  return html
    .replace(/(<style>)([\s\S]*?)(<\/style>)/g, (a, o, css, c) => o + toLogical(css) + c)
    .replace(/(\sstyle=")([^"]*)(")/g, (a, o, st, c) => st.includes('{{') ? a : o + toLogical(st) + c);
}

// ---- Arabic type -----------------------------------------------------------------------------------------
// For every rule whose font shorthand or line-height sets a line height, add [lang=ar] <selector> with 1.15x.
// Content roots: their insides never take Arabic interface type (the direction rule in css.js, less .md-col).
const CONTENT = '.page,.pageink,.ink-surface,.pdf-pg,.pdf-page,.pdf-stage,.sc-page,.sl,.epage,.espread,.no-mirror,.ltr,pre,code,.md-math,.md-mm,.md-code'; // not .md-col: its banners are interface (md- rules are skipped above anyway)
function arCss(css) {
  const out = [];
  const re = /([^{}@]+)\{([^{}]*)\}/g; let m;
  while ((m = re.exec(css))) {
    const sel = m[1].trim(); const decl = m[2];
    if (!sel || /^(from|to|\d+%)/.test(sel) || sel.includes('[lang')) continue;
    if (/\.(md-|epage|espread|t-read|scrollbook|ar-|pdf-pg|pdf-page|pdf-stage|pageink|sc-page|no-mirror|page(?![\w-])|sl(?![\w-])|hand(?![\w-]))/.test(sel)) continue; // content keeps its English leading // reading text: own Arabic rule (1.25x, css.js), English content unchanged
    let lh = null; let f = /(?:^|;)\s*font\s*:[^;]*?\d(?:\.\d+)?px\s*\/\s*([\d.]+)(px)?/.exec(decl);
    if (f) lh = f; else { f = /(?:^|;)\s*line-height\s*:\s*([\d.]+)(px)?\s*(?:;|$)/.exec(decl); if (f) lh = f; }
    if (!lh) continue;
    const v = parseFloat(lh[1]); if (!v) continue;
    const nv = lh[2] ? (Math.round(v * 1.15 * 2) / 2) + 'px' : String(Math.round(v * 1.15 * 100) / 100);
    const sels = sel.split(',').map(s => s.trim()).filter(s => s && !/^(\.lm|\[data-|:root|html|body)/.test(s)).map(s => `:scope ${s}`);
    if (sels.length) out.push(`${sels.join(',')}{line-height:${nv}}`);
  }
  // One scope for all rules: :scope weighs the same as the old [lang=ar] prefix, and the lower bound keeps the
  // insides of content (PDF pages, ink, slides, code) at their English leading.
  return out.length ? `@scope ([lang=ar]) to (${CONTENT}) {\n${out.join('\n')}\n}` : '';
}

// ---- runtime ---------------------------------------------------------------------------------------------
// Pseudo language: accented letters, brackets to show clipping, padded to about 140% of the English length.
const PSEUDO_MAP = { a: 'á', b: 'ƀ', c: 'ç', d: 'ð', e: 'é', f: 'ƒ', g: 'ĝ', h: 'ĥ', i: 'î', j: 'ĵ', k: 'ķ', l: 'ļ', m: 'ɱ', n: 'ñ', o: 'ö', p: 'þ', q: 'ǫ', r: 'ŕ', s: 'š', t: 'ţ', u: 'û', v: 'ṽ', w: 'ŵ', x: 'ẋ', y: 'ý', z: 'ž', A: 'Å', B: 'Ɓ', C: 'Ç', D: 'Ð', E: 'É', F: 'Ƒ', G: 'Ĝ', H: 'Ĥ', I: 'Î', J: 'Ĵ', K: 'Ķ', L: 'Ļ', M: 'Ṁ', N: 'Ñ', O: 'Ö', P: 'Þ', Q: 'Ǫ', R: 'Ŕ', S: 'Š', T: 'Ţ', U: 'Û', V: 'Ṽ', W: 'Ŵ', X: 'Ẋ', Y: 'Ý', Z: 'Ž' };

const I18N_LOGIC = `
  // ---- languages (kit/i18n.js) ----
  langId() { const l = this.props.language || 'EN'; return l === 'NL' || l === 'AR' || l === 'Pseudo' ? l : 'EN'; }
  _pseudo(s) { const M = ${JSON.stringify(PSEUDO_MAP)}; const a = s.replace(/[A-Za-z]/g, c => M[c] || c); const pad = Math.max(1, Math.round(s.length * 0.4)); const letters = a.replace(/[^\\p{L}]/gu, '') || 'x'; let p = ''; while (p.length < pad) p += letters; return '[' + a + ' ' + p.slice(0, pad) + ']'; }
  // Text built in logic with values: _tf('{0} of {1} pages', a, b) looks the template row up like markup templates do.
  _tf(s, ...a) { const l = this.langId(); let t = this._trFor(l).map.get(s); if (t === undefined && l === 'AR') { const g = (this._GROWS || []).find(r => r[0] === s); if (g && g[2]) t = g[2]; } const x = t === undefined ? (l === 'Pseudo' ? this._pseudo(s) : s) : t;
    if (l === 'AR' && t !== undefined) return this._arFill(x, n => a[n]);
    const out = x.replace(/\\{(\\d+)\\}/g, (m, n) => a[+n] == null ? '' : String(a[+n])); if (l === 'AR' && t === undefined) { const c = this._arCompose(out, this._trFor(l).map); if (c) return c; } return out; }
  _lx(row, l) { return l === 'NL' ? (row[1] || row[0]) : l === 'AR' ? (row[2] || row[0]) : l === 'Pseudo' ? this._pseudo(row[0]) : row[0]; }
  // Arabic: values put into a translated line are isolated, numbers agree with their noun, and the line stays right to left
  _arFill(t, vals) { const A = this._arLib(); return A.rtl(A.plural(t.replace(/\\{(\\d+)\\}/g, (m, n) => { const x = vals(+n); return x == null ? '' : A.iso(String(x)); }))); }
  _arCompose(s, map) { const g = this._gmap || (this._gmap = new Map((this._GROWS || []).map(r => [r[0], r[2]]))); this._cmp = this._cmp || new Map(); if (this._cmp.has(s)) return this._cmp.get(s);
    const r = this._arLib().compose(s, x => { const a = map.get(x); if (a !== undefined && a !== x) return a; const b = g.get(x); return b ? b : null; }); this._cmp.set(s, r); return r; }
  _trFor(l) {
    this._trc = this._trc || {}; if (this._trc[l]) return this._trc[l];
    const R = this._ROWS || [], L = this._LROWS || []; const tr = {}; const map = new Map();
    const tp = [];
    R.forEach((r, i) => { const t = this._lx(r, l); tr['k' + i] = t; if (r[3]) tp.push(['k' + i, t, r[3]]); else map.set(r[0], t); });
    L.forEach(r => map.set(r[0], this._lx(r, l)));
    return (this._trc[l] = { tr, map, tp });
  }
  _deepTr(v, map, d) {
    if (typeof v === 'string') { const t = map.get(v); if (t !== undefined) return t; if (this._isAr) { const c = this._arCompose(v, map); if (c) return c; if (/[\u0600-\u06FF]/.test(v) && this._arLib().firstStrong(v) === 'L') return '\u200F' + v; } return v; }
    if (d > 5 || !v || typeof v !== 'object') return v;
    if (Array.isArray(v)) { let ch = false; const o = v.map(x => { const y = this._deepTr(x, map, d + 1); if (y !== x) ch = true; return y; }); return ch ? o : v; }
    if (v._noTr) return v; // user content in logic data (canvas text, connector labels): never translated
    const pr = Object.getPrototypeOf(v); if (pr !== Object.prototype && pr !== null) return v;
    let ch = false; const o = {}; for (const k in v) { const y = this._deepTr(v[k], map, d + 1); if (y !== v[k]) ch = true; o[k] = y; } return ch ? o : v;
  }
  _i18n(v) {
    const l = this.langId(); const c = this._trFor(l);
    this._isAr = l === 'AR';
    const out = l === 'EN' ? v : this._deepTr(v, c.map, 0);
    out._tr = c.tr;
    if (c.tp.length) { const tr = Object.assign({}, c.tr); const get = p => p.split('.').reduce((o, k) => (o == null ? o : o[k]), out);
      c.tp.forEach(([k, t, ps]) => { tr[k] = l === 'AR' && t !== this._ROWS[+k.slice(1)][0] ? this._arFill(t, n => { const x = get(ps[n]); return x == null ? x : this._deepTr(x, c.map, 6); }) : t.replace(/\\{(\\d+)\\}/g, (a, n) => { const x = get(ps[+n]); return x == null ? '' : String(x); }); }); out._tr = tr; }
    out.langAttr = l === 'AR' ? 'ar' : l === 'NL' ? 'nl' : l === 'Pseudo' ? 'en-XA' : 'en'; out.dirAttr = l === 'AR' ? 'rtl' : 'ltr';
    // English content (PDF pages) keeps English hyphenation inside the Arabic interface; other languages keep the board's own
    out.contentLang = l === 'AR' ? 'en' : out.langAttr;
    out.isRtl = l === 'AR'; out.isLtr = l !== 'AR'; if (!out.appIconId) out.appIconId = 'arch';
    return out;
  }
  // Right to left: a truncating line or snippet whose text is a Latin name or quote is laid out left to right
  // (so it is cut at its end, not its start) and stays on the right edge; keyboard shortcuts read ⌘K.
  _bidiSoon() { if (this.langId() !== 'AR' || typeof document === 'undefined') return; clearTimeout(this._bdT); this._bdT = setTimeout(() => this._bidiCheck(), 30); }
  _bidiCheck() {
    const root = this._bdRoot || (this._bdRoot = document.querySelector('.lm')); if (!root || root.getAttribute('dir') !== 'rtl') return;
    const A = this._arLib(); const NO = '.page,.pageink,.epage,.espread,.pdf-pg,.pdf-page,.pdf-stage,.sl,.sc-page,.ink-surface,.no-mirror,svg,[class*="md-"],textarea,input';
    root.querySelectorAll('*').forEach(el => {
      if (el.children.length > 8 || el.namespaceURI !== 'http://www.w3.org/1999/xhtml') return;
      const t = el.textContent; const ell = !!t && t.length < 700 && getComputedStyle(el).textOverflow === 'ellipsis'; const want = !!t && t.length < 700 && /[A-Za-z]/.test(t) && (ell || el.matches('.pl-snip,.pl-kbd,.us-key,kbd,.bidi-auto'));
      const ltr = want && !el.closest(NO) && A.firstStrong(t.trim()) === 'L' && !/[\u0600-\u06FF]/.test(t);
      if (ltr) { if (el.getAttribute('data-bidi') !== 'ltr') el.setAttribute('data-bidi', 'ltr'); } else if (el.hasAttribute('data-bidi')) el.removeAttribute('data-bidi');
      // one-line boxes in Arabic clip sideways only, so dots below the line (ي ج ب) and marks above are never cut
      if (ell) { const cs = getComputedStyle(el); const one = cs.whiteSpace === 'nowrap'; if (one && !el.hasAttribute('data-tx')) el.setAttribute('data-tx', ''); if (one && /[؀-ۿ]/.test(t)) this._arCut(el); }
    });
  }
  // An Arabic line that ends in a Latin name would lose the start of that name to the CSS ellipsis (the
  // browser cuts visually, at the left edge). Cut it at its logical end instead, as UILabel does.
  _arCut(el) {
    const ends = (s) => { for (let i = s.length - 1; i >= 0; i--) { if (/[A-Za-z]/.test(s[i])) return 'L'; if (/[؀-ۿ]/.test(s[i])) return 'R'; } return ''; };
    const tw = document.createTreeWalker(el, NodeFilter.SHOW_TEXT); let n, last = null; while ((n = tw.nextNode())) if (/\\S/.test(n.data)) last = n;
    if (!last) return; if (last._cut && last.data !== last._cut) last._full = null; const full = last._full || last.data;
    if (last._full) last.data = full;
    if (ends(el.textContent) !== 'L' || el.scrollWidth <= el.clientWidth + 1) return;
    const pdi = full.endsWith('⁩') ? '⁩' : ''; let core = pdi ? full.slice(0, -1) : full;
    while (core.length > 1 && el.scrollWidth > el.clientWidth + 1) { core = core.slice(0, -1).replace(/[\\s·,—-]+$/, ''); last.data = core + '…' + pdi; }
    last._full = full; last._cut = last.data;
  }
  // Long text: segmented controls that no longer fit fold into a pull-down; checked after each render.
  _fitCheck() {
    if (typeof document === 'undefined') return;
    const root = this._fitRoot || (this._fitRoot = document.querySelector('.lm')); if (!root) return;
    const next = {};
    root.querySelectorAll('[data-fit]').forEach(w => { const id = w.getAttribute('data-fit'); const s = w.querySelector('.seg'); if (!s) return;
      const need = [...s.children].reduce((t, b) => t + (b.scrollWidth || 0), 0) + 6; next[id] = need > w.clientWidth + 1; });
    const cur = this.state.segFold || {}; const ch = Object.keys(next).some(k => !!cur[k] !== next[k]);
    if (ch) this.setState({ segFold: Object.assign({}, cur, next) });
  }
  _fitVals() {
    const f = this.state.segFold || {}; const o = this.state.segOpen || null; const vals = {};
    const ids = this._FITS || [];
    ids.forEach(id => { vals[id] = { fold: !!f[id], flat: !f[id], cls: f[id] ? 'seg-fold' : '', open: o === id,
      toggle: () => this.setState({ segOpen: this.state.segOpen === id ? null : id }), close: () => this.setState({ segOpen: null }) }; });
    return vals;
  }
`;

const I18N_ALL = I18N_LOGIC + '\n  _arLib() { return this.__arl || (this.__arl = (function () {' + AR.SRC + '\n; return { plural: plural, compose: compose, rtl: rtl, iso: iso, firstStrong: firstStrong }; })()); }\n';
module.exports = { table, genRows, walk, candidates, templates, localize, logicStrings, logicalize, toLogical, arCss, I18N_LOGIC: I18N_ALL, norm };
