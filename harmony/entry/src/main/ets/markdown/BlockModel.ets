// SPDX-License-Identifier: GPL-3.0-or-later

import { InkBlockRef, MdBlock, MdBlockKind, MdColumn, MdSpan } from 'libinkstead_ohos.so';

// Rich blocks in a note (MD-13 to MD-19): a line-based stand-in for the core's markdown_blocks,
// and the bookkeeping the live view needs to show a block rendered in place of its source.
// Pure code (no ArkUI), unit tested.

class Line {
  start: number;
  end: number;
  text: string;

  constructor(start: number, end: number, text: string) {
    this.start = start;
    this.end = end;
    this.text = text;
  }
}

function lines(text: string): Line[] {
  const out: Line[] = [];
  let start = 0;
  while (start <= text.length) {
    let end = text.indexOf('\n', start);
    if (end < 0) {
      end = text.length;
    }
    out.push(new Line(start, end, text.substring(start, end)));
    start = end + 1;
  }
  return out;
}

function block(start: number, end: number, contentStart: number, contentEnd: number, kind: MdBlockKind,
  info: string): MdBlock {
  return {
    start: start,
    end: end,
    contentStart: contentStart,
    contentEnd: contentEnd,
    kind: kind,
    info: info,
    title: '',
    fold: 0,
    color: null,
    depth: 1,
    columns: []
  };
}

const FENCE = /^(\s{0,3})(`{3,}|~{3,})\s*([^`\s]*)(.*)$/;
const CALLOUT = /^((?:\s{0,3}>\s?)+)\[!([^\]\s]+)\]([+-]?)\s*(.*)$/;
const DIV_OPEN = /^\s{0,3}(:{3,})\s*(\{[^}]*\}|[A-Za-z][\w-]*)\s*$/;
const DIV_CLOSE = /^\s{0,3}(:{3,})\s*$/;
const SVG_EMBED = /^\s*(?:!\[\[([^\]|#]+\.svg)(?:\|[^\]]*)?\]\]|!\[[^\]]*\]\(([^)\s]+\.svg)\))\s*$/i;

function fenceKind(lang: string): MdBlockKind {
  const l = lang.toLowerCase();
  if (l === 'math') {
    return 'math';
  }
  if (l === 'mermaid') {
    return 'mermaid';
  }
  if (l === 'base') {
    return 'base';
  }
  if (l === 'dataview' || l === 'dataviewjs') {
    return 'dataview';
  }
  return 'code';
}

function quoteDepth(prefix: string): number {
  let n = 0;
  for (let i = 0; i < prefix.length; i++) {
    if (prefix.charAt(i) === '>') {
      n++;
    }
  }
  return n;
}

/** Number of leading '>' on a line (0 when it is not a quote). */
function lineQuoteDepth(text: string): number {
  const m = /^((?:\s{0,3}>\s?)+)/.exec(text);
  return m === null ? 0 : quoteDepth(m[1]);
}

/** Classes of a div attribute block: "{.column width="40%"}" -> "column", "columns" -> "columns". */
export function divClasses(attr: string): string {
  if (!attr.startsWith('{')) {
    return attr.trim();
  }
  const out: string[] = [];
  const re = /\.([\w-]+)/g;
  let m = re.exec(attr);
  while (m !== null) {
    out.push(m[1]);
    m = re.exec(attr);
  }
  return out.join(' ');
}

/** width="40%" or width=40% from a div attribute block, as a share 0..1; NaN when absent. */
export function divWidth(attr: string): number {
  const m = /width\s*=\s*"?\s*([\d.]+)\s*%?\s*"?/.exec(attr);
  return m === null ? NaN : Number(m[1]) / 100;
}

/** Shares for columns: missing widths split what is left; a total over 100 % is scaled down. */
export function normalizeWidths(widths: number[]): number[] {
  let given = 0;
  let missing = 0;
  for (const w of widths) {
    if (Number.isNaN(w) || w <= 0) {
      missing++;
    } else {
      given += w;
    }
  }
  const rest = missing > 0 ? Math.max(0, 1 - given) / missing : 0;
  const filled = widths.map((w: number) => Number.isNaN(w) || w <= 0 ? (rest > 0 ? rest : 1 / widths.length) : w);
  const total = filled.reduce((a: number, b: number) => a + b, 0);
  if (total > 1.0001) {
    return filled.map((w: number) => w / total);
  }
  return filled;
}

class OpenDiv {
  colons: number;
  classes: string;
  attr: string;
  start: number;
  contentStart: number;
  columns: MdColumn[] = [];
  widths: number[] = [];
  parent: OpenDiv | undefined;

  constructor(colons: number, classes: string, attr: string, start: number, contentStart: number,
    parent: OpenDiv | undefined) {
    this.colons = colons;
    this.classes = classes;
    this.attr = attr;
    this.start = start;
    this.contentStart = contentStart;
    this.parent = parent;
  }
}

function hasClass(classes: string, name: string): boolean {
  return classes.split(' ').indexOf(name) >= 0;
}

/**
 * Stand-in for the core's markdown_blocks: fenced code (math, mermaid, base, dataview, code),
 * `$$` blocks, callouts with fold state, Pandoc fenced divs with columns, and lines that embed an
 * .svg (handwriting block candidates; the app confirms them with inkBlockRefs). Sorted by start.
 */
export function stubMarkdownBlocks(text: string): MdBlock[] {
  const out: MdBlock[] = [];
  const ls = lines(text);
  let i = 0;
  let div: OpenDiv | undefined = undefined;
  // Front matter is never a block.
  if (ls.length > 1 && ls[0].text.trimEnd() === '---') {
    for (let k = 1; k < ls.length; k++) {
      const tk = ls[k].text.trimEnd();
      if (tk === '---' || tk === '...') {
        i = k + 1;
        break;
      }
    }
  }
  while (i < ls.length) {
    const line = ls[i];
    const fence = FENCE.exec(line.text);
    if (fence !== null) {
      const marker = fence[2];
      const lang = fence[3];
      let j = i + 1;
      while (j < ls.length) {
        const close = ls[j].text.trim();
        if (close.length >= marker.length && close.charAt(0) === marker.charAt(0) &&
          close.split('').every((c: string) => c === marker.charAt(0))) {
          break;
        }
        j++;
      }
      const closed = j < ls.length;
      const last = closed ? ls[j] : ls[ls.length - 1];
      const contentStart = Math.min(line.end + 1, text.length);
      const contentEnd = Math.max(contentStart, closed ? ls[j].start - 1 : text.length);
      const b = block(line.start, last.end, contentStart, contentEnd, fenceKind(lang), lang);
      out.push(b);
      i = closed ? j + 1 : ls.length;
      continue;
    }
    const trimmed = line.text.trim();
    if (trimmed.startsWith('$$')) {
      const rest = trimmed.substring(2);
      if (rest.trim().endsWith('$$') && rest.trim().length >= 2) {
        const s = line.start + line.text.indexOf('$$') + 2;
        const e = line.start + line.text.lastIndexOf('$$');
        out.push(block(line.start, line.end, s, Math.max(s, e), 'math', ''));
        i++;
        continue;
      }
      let j = i + 1;
      while (j < ls.length && ls[j].text.trim().indexOf('$$') < 0) {
        j++;
      }
      if (j < ls.length) {
        const closeAt = ls[j].start + ls[j].text.indexOf('$$');
        out.push(block(line.start, ls[j].end, line.start + line.text.indexOf('$$') + 2, closeAt, 'math', ''));
        i = j + 1;
        continue;
      }
    }
    const callout = CALLOUT.exec(line.text);
    if (callout !== null) {
      const depth = quoteDepth(callout[1]);
      let j = i + 1;
      while (j < ls.length && lineQuoteDepth(ls[j].text) >= depth) {
        j++;
      }
      const last = ls[j - 1];
      const b = block(line.start, last.end, Math.min(line.end + 1, last.end), last.end, 'callout', callout[2]);
      b.title = callout[4].trim();
      b.fold = callout[3] === '-' ? -1 : callout[3] === '+' ? 1 : 0;
      b.depth = Math.max(1, depth);
      const bar = callout[2].indexOf('|');
      b.color = bar >= 0 ? callout[2].substring(bar + 1) : null;
      out.push(b);
      // Nested callouts inside are found on their own lines.
      i++;
      continue;
    }
    const open = DIV_OPEN.exec(line.text);
    if (open !== null) {
      const classes = divClasses(open[2]);
      const d: OpenDiv = new OpenDiv(open[1].length, classes, open[2], line.start, Math.min(line.end + 1, text.length),
        div);
      if (div !== undefined && hasClass(div.classes, 'columns') && hasClass(classes, 'column')) {
        div.widths.push(divWidth(open[2]));
      }
      div = d;
      i++;
      continue;
    }
    const close = DIV_CLOSE.exec(line.text);
    if (close !== null && div !== undefined) {
      const d: OpenDiv = div;
      const parent = d.parent;
      if (parent !== undefined && hasClass(parent.classes, 'columns') && hasClass(d.classes, 'column')) {
        parent.columns.push({ start: d.contentStart, end: line.start, width: NaN });
      } else {
        const b = block(d.start, line.end, d.contentStart, Math.max(d.contentStart, line.start),
          hasClass(d.classes, 'columns') ? 'columns' : 'div', d.classes);
        if (b.kind === 'columns') {
          const widths = normalizeWidths(d.widths.length === d.columns.length ? d.widths :
            d.columns.map((): number => NaN));
          b.columns = d.columns.map((c: MdColumn, k: number): MdColumn => {
            return { start: c.start, end: c.end, width: widths[k] };
          });
        }
        b.depth = depthOf(d);
        out.push(b);
      }
      div = parent;
      i++;
      continue;
    }
    if (SVG_EMBED.test(line.text)) {
      out.push(block(line.start, line.end, line.start, line.end, 'inkblock', ''));
    }
    i++;
  }
  // An unclosed div runs to the end of the note (MD-17 edge case).
  while (div !== undefined) {
    const d: OpenDiv = div;
    if (d.parent === undefined || !hasClass(d.parent.classes, 'columns')) {
      const b = block(d.start, text.length, d.contentStart, text.length,
        hasClass(d.classes, 'columns') ? 'columns' : 'div', d.classes);
      if (b.kind === 'columns') {
        const widths = normalizeWidths(d.columns.map((): number => NaN));
        b.columns = d.columns.map((c: MdColumn, k: number): MdColumn => {
          return { start: c.start, end: c.end, width: widths[k] };
        });
      }
      b.depth = depthOf(d);
      out.push(b);
    }
    div = d.parent;
  }
  out.sort((a: MdBlock, b: MdBlock) => a.start !== b.start ? a.start - b.start : b.end - a.end);
  return out;
}

/** Nesting depth from 1, as the core counts it. */
function depthOf(d: OpenDiv): number {
  let n = 1;
  let p = d.parent;
  while (p !== undefined) {
    n++;
    p = p.parent;
  }
  return n;
}

/** The target of an .svg embed line: "_ink/x.svg" from ![[_ink/x.svg]] or ![a](_ink/x.svg). */
export function svgEmbedTarget(line: string): string {
  const m = SVG_EMBED.exec(line);
  if (m === null) {
    return '';
  }
  return decodeURIComponent((m[1] !== undefined && m[1] !== null && m[1].length > 0 ? m[1] : m[2]).trim());
}

/** Joins a note's folder and a relative path, resolving "./" and "../". */
export function resolveRelative(notePath: string, target: string): string {
  if (target.startsWith('/')) {
    return target.substring(1);
  }
  const slash = notePath.lastIndexOf('/');
  const parts = (slash < 0 ? [] : notePath.substring(0, slash).split('/'));
  for (const p of target.split('/')) {
    if (p === '..') {
      parts.pop();
    } else if (p !== '.' && p.length > 0) {
      parts.push(p);
    }
  }
  return parts.join('/');
}

/**
 * Stand-in for inkBlockRefs (MD-18): an embed of x.svg is a handwriting block when x.inkj exists
 * next to it. `exists` answers for a library path; `readable` for whether the .inkj opens.
 */
export function stubInkBlockRefs(notePath: string, text: string, exists: (path: string) => boolean,
  readable: (path: string) => boolean): InkBlockRef[] {
  const out: InkBlockRef[] = [];
  for (const line of lines(text)) {
    const target = svgEmbedTarget(line.text);
    if (target.length === 0) {
      continue;
    }
    // Wikilink targets may be relative to the library; try next to the note first.
    const candidates = [resolveRelative(notePath, target), target];
    for (const svg of candidates) {
      const inkj = svg.replace(/\.svg$/i, '.inkj');
      if (exists(inkj)) {
        out.push({ start: line.start, end: line.end, svgPath: svg, inkjPath: inkj, editable: readable(inkj) });
        break;
      }
    }
  }
  return out;
}

/** The blocks the live view draws in place: not nested in another one, and of a drawn kind. */
export function topLevelBlocks(blocks: MdBlock[]): MdBlock[] {
  const out: MdBlock[] = [];
  let coveredTo = -1;
  for (const b of blocks) {
    if (b.start < coveredTo) {
      continue;
    }
    out.push(b);
    coveredTo = b.end;
  }
  return out;
}

/** A stretch of text shown as `len` other characters (an image) in the live view. */
export class Fold {
  start: number;
  end: number;
  len: number;
  /** Which block or span it stands for, to find its picture. */
  key: string;

  constructor(start: number, end: number, len: number, key: string) {
    this.start = start;
    this.end = end;
    this.len = len;
    this.key = key;
  }
}

/**
 * Maps offsets between the note's text and what the editor shows, when some stretches of text
 * are shown as images (a fold replaces start..end with `len` characters; an insertion has
 * start == end). Folds are sorted and never overlap.
 */
export class OffsetMap {
  folds: Fold[];

  constructor(folds: Fold[]) {
    this.folds = folds.slice().sort((a: Fold, b: Fold) => a.start - b.start);
  }

  isEmpty(): boolean {
    return this.folds.length === 0;
  }

  /** Display offset of a text offset; inside a fold it snaps to the fold's start. */
  toDisplay(t: number): number {
    let shift = 0;
    for (const f of this.folds) {
      if (t <= f.start) {
        break;
      }
      if (t < f.end) {
        return f.start + shift;
      }
      shift += f.len - (f.end - f.start);
    }
    return t + shift;
  }

  /** Text offset of a display offset; inside a fold's characters it goes to the fold's end. */
  toText(d: number): number {
    let shift = 0;
    for (const f of this.folds) {
      const ds = f.start + shift;
      if (d <= ds) {
        break;
      }
      if (d < ds + f.len) {
        return f.end;
      }
      shift += f.len - (f.end - f.start);
    }
    return d - shift;
  }

  /** Display start of a fold. */
  displayStart(fold: Fold): number {
    let shift = 0;
    for (const f of this.folds) {
      if (f === fold) {
        return f.start + shift;
      }
      shift += f.len - (f.end - f.start);
    }
    return fold.start + shift;
  }

  displayLength(textLength: number): number {
    let n = textLength;
    for (const f of this.folds) {
      n += f.len - (f.end - f.start);
    }
    return n;
  }

  /** The fold whose displayed characters include `d`, if any. */
  foldAtDisplay(d: number): Fold | undefined {
    for (const f of this.folds) {
      const ds = this.displayStart(f);
      if (d >= ds && d < ds + f.len) {
        return f;
      }
    }
    return undefined;
  }

  /**
   * Rebuilds the note's text from the editor's string: everything outside the images comes from
   * `shown`, every folded stretch from `text`. Undefined when the lengths do not fit.
   */
  textFrom(shown: string, text: string): string | undefined {
    if (shown.length !== this.displayLength(text.length)) {
      return undefined;
    }
    let out = '';
    let t = 0;
    let d = 0;
    for (const f of this.folds) {
      out += shown.substring(d, d + (f.start - t));
      d += f.start - t;
      out += text.substring(f.start, f.end);
      d += f.len;
      t = f.end;
    }
    out += shown.substring(d);
    return out;
  }
}

/** The kinds the live view can show rendered. */
export const RENDERED_KINDS: string[] = ['math', 'mermaid', 'callout', 'columns', 'div', 'base', 'dataview',
  'inkblock'];

/** Stable key for a block's picture: kind, source and the drawing width. */
export function blockKey(kind: string, source: string, width: number, dark: boolean): string {
  return `${kind}:${Math.round(width)}:${dark ? 'd' : 'l'}:${hashText(source)}`;
}

/** 53-bit FNV-1a style hash as base 36, for cache keys (not for security). */
export function hashText(s: string): string {
  let h1 = 0x811c9dc5;
  let h2 = 0x01000193;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    h1 = Math.imul(h1 ^ c, 16777619) >>> 0;
    h2 = Math.imul(h2 ^ c, 2246822519) >>> 0;
  }
  return (h1 >>> 0).toString(36) + (h2 & 0x1fffff).toString(36);
}

/**
 * Which blocks and inline formulas the live view shows as pictures for a caret position: a block
 * folds unless the caret is in it; a block being edited gets its preview just below it (math and
 * Mermaid, MD-13/14 step 2). Inline math folds unless the caret is on its line.
 */
export function planFolds(text: string, blocks: MdBlock[], spans: MdSpan[], caret: number,
  ready: (key: string) => boolean, keyOf: (b: MdBlock) => string, inlineKeyOf: (s: MdSpan) => string): Fold[] {
  const out: Fold[] = [];
  const top = topLevelBlocks(blocks).filter((b: MdBlock) => RENDERED_KINDS.indexOf(b.kind) >= 0);
  for (const b of top) {
    const key = keyOf(b);
    if (!ready(key)) {
      continue;
    }
    const inside = caret >= b.start && caret <= b.end;
    if (!inside) {
      out.push(new Fold(b.start, b.end, 1, key));
    } else if ((b.kind === 'math' || b.kind === 'mermaid') && b.end < text.length) {
      // The preview goes at the start of the next line, out of the way of typing.
      out.push(new Fold(b.end + 1, b.end + 1, 1, key));
    }
  }
  for (const s of spans) {
    if (s.kind !== 'math') {
      continue;
    }
    if (top.some((b: MdBlock) => s.start >= b.start && s.end <= b.end)) {
      continue;
    }
    const lineStart = text.lastIndexOf('\n', s.start - 1) + 1;
    let lineEnd = text.indexOf('\n', s.end);
    if (lineEnd < 0) {
      lineEnd = text.length;
    }
    if (caret >= lineStart && caret <= lineEnd) {
      continue;
    }
    const key = inlineKeyOf(s);
    if (ready(key)) {
      out.push(new Fold(s.start, s.end, 1, key));
    }
  }
  out.sort((a: Fold, b: Fold) => a.start - b.start);
  // Drop anything that overlaps an earlier fold.
  const clean: Fold[] = [];
  let at = -1;
  for (const f of out) {
    if (f.start < at) {
      continue;
    }
    const prev = clean.length > 0 ? clean[clean.length - 1] : undefined;
    if (prev !== undefined && f.start === f.end && prev.start === f.start && prev.end === f.start) {
      continue;
    }
    clean.push(f);
    at = Math.max(at, f.end);
  }
  return clean;
}

/** Inline math source without its dollar signs. */
export function inlineMathSource(raw: string): string {
  let s = raw;
  if (s.startsWith('$$') && s.endsWith('$$') && s.length >= 4) {
    return s.substring(2, s.length - 2).trim();
  }
  if (s.startsWith('$') && s.endsWith('$') && s.length >= 2) {
    s = s.substring(1, s.length - 1);
  }
  return s.trim();
}

/** A block's inner source (the formula, the diagram, the code), without fences. */
export function blockSource(text: string, b: MdBlock): string {
  return text.substring(Math.max(0, b.contentStart), Math.max(b.contentStart, b.contentEnd)).replace(/\n$/, '');
}

/** The source of a callout's body without the quote markers of its own depth. */
export function calloutBody(text: string, b: MdBlock): string {
  const body = text.substring(b.contentStart, b.end);
  const depth = Math.max(1, b.depth);
  return body.split('\n').map((l: string) => {
    let rest = l;
    for (let k = 0; k < depth; k++) {
      rest = rest.replace(/^\s{0,3}>\s?/, '');
    }
    return rest;
  }).join('\n');
}

/** Line numbers 1..n for a code block's text, as strings. */
export function lineNumbers(code: string): string[] {
  const n = code.length === 0 ? 1 : code.split('\n').length;
  const out: string[] = [];
  for (let i = 1; i <= n; i++) {
    out.push(`${i}`);
  }
  return out;
}

/** Blocks with kind 'inkblock' that the refs confirm, and the other blocks unchanged. */
export function confirmInkBlocks(blocks: MdBlock[], refs: InkBlockRef[]): MdBlock[] {
  return blocks.filter((b: MdBlock) => b.kind !== 'inkblock' ||
    refs.some((r: InkBlockRef) => r.start <= b.start && r.end >= b.start));
}
