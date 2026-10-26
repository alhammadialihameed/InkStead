// SPDX-License-Identifier: GPL-3.0-or-later

import { MdSpan, NoteProperty } from 'libinkstead_ohos.so';

// Turns the core's overlapping Markdown spans into flat runs with one merged style each, for the
// source and live views. Pure code (no ArkUI), so it is unit tested.

export type EditorMode = 'source' | 'live';

/** What a run looks like; the editor maps these onto token fonts and colors. */
export class RunStyle {
  /** 0 for body text, 1 to 6 for headings. */
  heading: number = 0;
  bold: boolean = false;
  italic: boolean = false;
  strike: boolean = false;
  code: boolean = false;
  /** 'accent' (links, tags, list markers), 'muted' (quotes, syntax), 'highlight' or ''. */
  tone: string = '';
  /** Syntax markers away from the cursor in live view. */
  hidden: boolean = false;
  /** 'wikilink', 'embed', 'link', 'url', 'tag', 'taskopen', 'taskdone' or ''. */
  action: string = '';
  /** Start of the span that carries the action, to find its text. */
  actionStart: number = -1;
  actionEnd: number = -1;

  equals(o: RunStyle): boolean {
    return this.heading === o.heading && this.bold === o.bold && this.italic === o.italic &&
      this.strike === o.strike && this.code === o.code && this.tone === o.tone && this.hidden === o.hidden &&
      this.action === o.action && this.actionStart === o.actionStart;
  }

  isPlain(): boolean {
    return this.heading === 0 && !this.bold && !this.italic && !this.strike && !this.code &&
      this.tone.length === 0 && !this.hidden && this.action.length === 0;
  }
}

export class StyleRun {
  start: number;
  end: number;
  style: RunStyle;

  constructor(start: number, end: number, style: RunStyle) {
    this.start = start;
    this.end = end;
    this.style = style;
  }
}

/** The text range the cursor is "on" in live view: its line, or the whole front matter. */
export class ActiveRange {
  start: number;
  end: number;

  constructor(start: number, end: number) {
    this.start = start;
    this.end = end;
  }
}

export function activeRangeAt(text: string, caret: number, spans: MdSpan[]): ActiveRange {
  const c = Math.max(0, Math.min(text.length, caret));
  for (const s of spans) {
    if ((s.kind === 'frontmatter' || s.kind === 'codeblock') && c >= s.start && c <= s.end) {
      return new ActiveRange(s.start, s.end);
    }
  }
  const start = text.lastIndexOf('\n', c - 1) + 1;
  let end = text.indexOf('\n', c);
  if (end < 0) {
    end = text.length;
  }
  return new ActiveRange(start, end);
}

const ACTIONS: string[] = ['wikilink', 'embed', 'link', 'url', 'tag', 'taskopen', 'taskdone'];

function applySpan(style: RunStyle, s: MdSpan, mode: EditorMode, active: ActiveRange): void {
  switch (s.kind) {
    case 'heading':
      style.heading = Math.max(1, Math.min(6, s.level));
      break;
    case 'bold':
      style.bold = true;
      break;
    case 'italic':
      style.italic = true;
      break;
    case 'strike':
      style.strike = true;
      break;
    case 'highlight':
      style.tone = 'highlight';
      break;
    case 'inlinecode':
    case 'codeblock':
    case 'table':
    case 'math':
      style.code = true;
      break;
    case 'frontmatter':
      style.code = true;
      style.tone = 'muted';
      if (mode === 'live' && !(active.start <= s.start && active.end >= s.end)) {
        // The properties block above the editor shows it instead.
        style.hidden = true;
      }
      break;
    case 'quote':
    case 'comment':
    case 'rule':
      style.tone = 'muted';
      break;
    case 'listmarker':
      style.tone = 'accent';
      break;
    case 'syntax':
      style.tone = 'muted';
      if (mode === 'live' && (s.end < active.start || s.start > active.end)) {
        style.hidden = true;
      }
      break;
    default:
      break;
  }
  if (ACTIONS.indexOf(s.kind) >= 0) {
    if (s.kind !== 'taskopen' && s.kind !== 'taskdone') {
      style.tone = 'accent';
    }
    if (mode === 'live') {
      style.action = s.kind;
      style.actionStart = s.start;
      style.actionEnd = s.end;
    }
  }
}

/**
 * Flat runs covering [0, text.length): every boundary of every span splits the text, each piece
 * takes the merged style of the spans over it, and equal neighbors are joined. Plain runs are
 * left out (the editor's base style covers them).
 */
export function styleRuns(text: string, spans: MdSpan[], mode: EditorMode, active: ActiveRange): StyleRun[] {
  const len = text.length;
  const valid = spans.filter((s: MdSpan) => s.end > s.start && s.start < len)
    .map((s: MdSpan): MdSpan => {
      return { start: Math.max(0, s.start), end: Math.min(len, s.end), kind: s.kind, level: s.level };
    });
  const cuts: number[] = [0, len];
  for (const s of valid) {
    cuts.push(s.start, s.end);
  }
  cuts.sort((a: number, b: number) => a - b);
  const bounds = cuts.filter((v: number, i: number) => i === 0 || v !== cuts[i - 1]);
  valid.sort((a: MdSpan, b: MdSpan) => a.start - b.start);

  const runs: StyleRun[] = [];
  let next = 0;
  let open: MdSpan[] = [];
  for (let i = 0; i + 1 < bounds.length; i++) {
    const a = bounds[i];
    const b = bounds[i + 1];
    while (next < valid.length && valid[next].start <= a) {
      open.push(valid[next]);
      next++;
    }
    open = open.filter((s: MdSpan) => s.end > a);
    const style = new RunStyle();
    for (const s of open) {
      if (s.start <= a && s.end >= b) {
        applySpan(style, s, mode, active);
      }
    }
    if (style.isPlain()) {
      continue;
    }
    const last = runs.length > 0 ? runs[runs.length - 1] : undefined;
    if (last !== undefined && last.end === a && last.style.equals(style)) {
      last.end = b;
    } else {
      runs.push(new StyleRun(a, b, style));
    }
  }
  return runs;
}

/** Target of a wikilink or embed: "[[Note#Heading|alias]]" gives "Note#Heading". */
export function wikiTarget(raw: string): string {
  let t = raw.replace(/^!?\[\[/, '').replace(/\]\]$/, '');
  const pipe = t.indexOf('|');
  if (pipe >= 0) {
    t = t.substring(0, pipe);
  }
  return t.trim();
}

/** URL of a Markdown link "[text](url)". */
export function linkUrl(raw: string): string {
  const open = raw.lastIndexOf('](');
  if (open < 0) {
    return raw.trim();
  }
  return raw.substring(open + 2).replace(/\)$/, '').trim().replace(/^<|>$/g, '');
}

/** The open "[[query" before the caret on the same line, or undefined when there is none. */
export class LinkQuery {
  /** Offset just after "[[". */
  start: number;
  query: string;

  constructor(start: number, query: string) {
    this.start = start;
    this.query = query;
  }
}

export function openLinkQuery(text: string, caret: number): LinkQuery | undefined {
  const lineStart = text.lastIndexOf('\n', caret - 1) + 1;
  const before = text.substring(lineStart, caret);
  const open = before.lastIndexOf('[[');
  if (open < 0) {
    return undefined;
  }
  const query = before.substring(open + 2);
  if (query.indexOf(']]') >= 0 || query.indexOf('|') >= 0 || query.indexOf('#') >= 0 || query.length > 80) {
    return undefined;
  }
  return new LinkQuery(lineStart + open + 2, query);
}

/** Headings for the outline: level, text and offset. */
export class OutlineEntry {
  level: number;
  text: string;
  offset: number;

  constructor(level: number, text: string, offset: number) {
    this.level = level;
    this.text = text;
    this.offset = offset;
  }
}

export function outlineOf(text: string, spans: MdSpan[]): OutlineEntry[] {
  return spans.filter((s: MdSpan) => s.kind === 'heading')
    .map((s: MdSpan) => new OutlineEntry(Math.max(1, s.level),
      text.substring(s.start, s.end).replace(/^#{1,6}[ \t]+/, '').replace(/[ \t]+#+[ \t]*$/, ''), s.start));
}

/** A whole-line edit for the formatting bar. */
export class LineEdit {
  start: number;
  len: number;
  insert: string;
  caret: number;

  constructor(start: number, len: number, insert: string, caret: number) {
    this.start = start;
    this.len = len;
    this.insert = insert;
    this.caret = caret;
  }
}

/**
 * Sets or toggles a line prefix such as "# ", "- ", "- [ ] ", "1. " or "> " on the line with
 * the caret. Headings replace an existing heading marker; the same prefix again removes it.
 */
export function togglePrefix(text: string, caret: number, prefix: string): LineEdit {
  const start = text.lastIndexOf('\n', caret - 1) + 1;
  let end = text.indexOf('\n', caret);
  if (end < 0) {
    end = text.length;
  }
  const line = text.substring(start, end);
  const existing = /^(#{1,6} |- \[[ xX]\] |[-*+] |\d+[.)] |> )/.exec(line);
  let body = line;
  let had = '';
  if (existing !== null) {
    had = existing[0];
    body = line.substring(had.length);
  }
  const insert = had === prefix ? body : prefix + body;
  const shift = insert.length - line.length;
  return new LineEdit(start, line.length, insert, Math.max(start, caret + shift));
}

/** Wraps the selection in markers ("**", "_", "`", "==", "~~", "[[" + "]]"). */
export function wrapSelection(text: string, start: number, end: number, open: string, close: string): LineEdit {
  const s = Math.min(start, end);
  const e = Math.max(start, end);
  const inner = text.substring(s, e);
  if (s === e) {
    return new LineEdit(s, 0, open + close, s + open.length);
  }
  return new LineEdit(s, e - s, open + inner + close, e + open.length + close.length);
}

/** A property value for display: JSON lists joined with commas. */
export function propertyText(p: NoteProperty): string {
  const v = p.value.trim();
  if (v.startsWith('[') && v.endsWith(']')) {
    try {
      const list = JSON.parse(v) as string[];
      return list.map((x: string) => p.key === 'tags' ? `#${x.replace(/^#/, '')}` : `${x}`).join(', ');
    } catch (e) {
      return v;
    }
  }
  return v;
}

/**
 * Replaces the first unlinked mention of `title` on line `line` of `text` with a wikilink:
 * `[[Title]]`, or `[[Title|text]]` when the text differs (casing). Returns the new text, or ''
 * when the mention is no longer there.
 */
export function linkMentionIn(text: string, line: number, title: string): string {
  const lines = text.split('\n');
  if (line < 0 || line >= lines.length) {
    return '';
  }
  const src = lines[line];
  const lower = src.toLowerCase();
  const needle = title.toLowerCase();
  let at = lower.indexOf(needle);
  while (at >= 0) {
    const before = src.substring(0, at);
    const insideLink = before.lastIndexOf('[[') > before.lastIndexOf(']]');
    if (!insideLink) {
      const found = src.substring(at, at + title.length);
      const link = found === title ? `[[${title}]]` : `[[${title}|${found}]]`;
      lines[line] = src.substring(0, at) + link + src.substring(at + title.length);
      return lines.join('\n');
    }
    at = lower.indexOf(needle, at + needle.length);
  }
  return '';
}
