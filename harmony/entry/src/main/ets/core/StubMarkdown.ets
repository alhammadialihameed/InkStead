// SPDX-License-Identifier: GPL-3.0-or-later

import { CodeSpan, MdBlock, MdSpan, NoteProperty } from 'libinkstead_ohos.so';
import { stubMarkdownBlocks, topLevelBlocks } from '../markdown/BlockModel';
import { blockHtml, inlineMathHtml } from '../markdown/BlocksHtml';
import { BUILTIN_CALLOUTS } from '../markdown/Callouts';
import { stubHighlight } from '../markdown/CodeStyle';

// Simple stand-ins for the core's Markdown functions, used with the in-memory stub only. They
// cover the common syntax line by line and are good enough to try the editor; the core parses
// with comrak and is the reference.

const FENCE = /^\s{0,3}(```|~~~)/;
const HEADING = /^(#{1,6})[ \t]+/;
const QUOTE = /^\s{0,3}>[ \t]?/;
const LIST = /^([ \t]*)([-*+]|\d{1,9}[.)])[ \t]+/;
const TASK = /^\[([ xX])\][ \t]/;
const RULE = /^\s{0,3}(\*{3,}|-{3,}|_{3,})\s*$/;
// Characters that end a tag: whitespace and ASCII punctuation except _ - /.
const TAG_STOP = /[\s!"#$%&'()*+,.:;<=>?@\[\\\]^`{|}~]/;

class SpanList {
  spans: MdSpan[] = [];

  add(start: number, end: number, kind: string, level: number): void {
    if (end > start) {
      this.spans.push({ start: start, end: end, kind: kind, level: level });
    }
  }
}

class Line {
  start: number;
  text: string;

  constructor(start: number, text: string) {
    this.start = start;
    this.text = text;
  }
}

function splitLines(text: string): Line[] {
  const lines: Line[] = [];
  let start = 0;
  while (start <= text.length) {
    let end = text.indexOf('\n', start);
    if (end < 0) {
      end = text.length;
    }
    lines.push(new Line(start, text.substring(start, end)));
    start = end + 1;
  }
  return lines;
}

/** Index of the line that closes the front matter, or -1 when the text has none. */
function frontMatterEnd(lines: Line[]): number {
  if (lines.length < 2 || lines[0].text.trimEnd() !== '---') {
    return -1;
  }
  for (let i = 1; i < lines.length; i++) {
    const t = lines[i].text.trimEnd();
    if (t === '---' || t === '...') {
      return i;
    }
  }
  return -1;
}

/** Replaces a range with spaces so later passes skip it; keeps offsets. */
function mask(s: string, start: number, end: number): string {
  return s.substring(0, start) + ' '.repeat(end - start) + s.substring(end);
}

/** A pair of markers around text: the whole run gets `kind`, the markers also get 'syntax'. */
function pairs(out: SpanList, base: number, work: string, re: RegExp, marker: number, kind: string): string {
  re.lastIndex = 0;
  let m = re.exec(work);
  let masked = work;
  while (m !== null) {
    const s = m.index;
    const e = s + m[0].length;
    out.add(base + s, base + e, kind, 0);
    out.add(base + s, base + s + marker, 'syntax', 0);
    out.add(base + e - marker, base + e, 'syntax', 0);
    if (kind === 'inlinecode' || kind === 'math' || kind === 'comment') {
      masked = mask(masked, s, e);
    }
    m = re.exec(work);
  }
  return masked;
}

function inlineSpans(out: SpanList, base: number, line: string): void {
  let work = line;
  work = pairs(out, base, work, /`[^`\n]+`/g, 1, 'inlinecode');
  work = pairs(out, base, work, /%%[^%\n]+%%/g, 2, 'comment');
  work = pairs(out, base, work, /\$[^$\s][^$\n]*\$/g, 1, 'math');

  // Embeds and wikilinks: the brackets and the target before "|" are syntax.
  const wiki = /(!?)\[\[([^\]\n]+)\]\]/g;
  let m = wiki.exec(work);
  while (m !== null) {
    const s = m.index;
    const e = s + m[0].length;
    const embed = m[1].length > 0;
    out.add(base + s, base + e, embed ? 'embed' : 'wikilink', 0);
    const open = embed ? 3 : 2;
    const pipe = m[2].indexOf('|');
    out.add(base + s, base + s + open + (pipe >= 0 ? pipe + 1 : 0), 'syntax', 0);
    out.add(base + e - 2, base + e, 'syntax', 0);
    work = mask(work, s, e);
    m = wiki.exec(work);
  }

  const link = /!?\[([^\]\n]*)\]\(([^)\n]*)\)/g;
  m = link.exec(work);
  while (m !== null) {
    const s = m.index;
    const e = s + m[0].length;
    const textEnd = s + m[0].indexOf('](');
    out.add(base + s, base + e, 'link', 0);
    out.add(base + s, base + s + (m[0].startsWith('!') ? 2 : 1), 'syntax', 0);
    out.add(base + textEnd, base + e, 'syntax', 0);
    work = mask(work, s, e);
    m = link.exec(work);
  }

  const url = /https?:\/\/[^\s<>()\]]+/g;
  m = url.exec(work);
  while (m !== null) {
    out.add(base + m.index, base + m.index + m[0].length, 'url', 0);
    work = mask(work, m.index, m.index + m[0].length);
    m = url.exec(work);
  }

  const bold = /(\*\*|__)(?=\S)(.*?\S)\1/g;
  m = bold.exec(work);
  const boldRuns: number[] = [];
  while (m !== null) {
    const s = m.index;
    const e = s + m[0].length;
    out.add(base + s, base + e, 'bold', 0);
    out.add(base + s, base + s + 2, 'syntax', 0);
    out.add(base + e - 2, base + e, 'syntax', 0);
    boldRuns.push(s, e);
    m = bold.exec(work);
  }
  let italicWork = work;
  for (let i = 0; i < boldRuns.length; i += 2) {
    italicWork = mask(italicWork, boldRuns[i], boldRuns[i] + 2);
    italicWork = mask(italicWork, boldRuns[i + 1] - 2, boldRuns[i + 1]);
  }
  pairs(out, base, italicWork, /(?:\*|\b_)(?=\S)[^*_\n]*?\S(?:\*|_\b)/g, 1, 'italic');
  pairs(out, base, work, /~~(?=\S)[^~\n]*?~~/g, 2, 'strike');
  pairs(out, base, work, /==(?=\S)[^=\n]*?==/g, 2, 'highlight');

  // Tags: # at the start or after whitespace, then at least one character that is not a digit.
  for (let i = 0; i < work.length; i++) {
    if (work.charAt(i) !== '#' || (i > 0 && !/\s/.test(work.charAt(i - 1)))) {
      continue;
    }
    let j = i + 1;
    while (j < work.length && !TAG_STOP.test(work.charAt(j))) {
      j++;
    }
    const body = work.substring(i + 1, j);
    if (body.length > 0 && !/^[0-9]+$/.test(body.replace(/[\/_-]/g, ''))) {
      out.add(base + i, base + j, 'tag', 0);
    }
    i = j;
  }
}

/** Spans for source and live styling; see MdSpan. */
export function stubMarkdownSpans(text: string): MdSpan[] {
  const out = new SpanList();
  const lines = splitLines(text);
  let first = 0;
  const fm = frontMatterEnd(lines);
  if (fm > 0) {
    const end = lines[fm].start + lines[fm].text.length;
    out.add(0, end, 'frontmatter', 0);
    first = fm + 1;
  }
  let fenceStart = -1;
  let fenceMarker = '';
  for (let i = first; i < lines.length; i++) {
    const ln = lines[i];
    const t = ln.text;
    const fence = FENCE.exec(t);
    if (fenceStart >= 0) {
      if (fence !== null && fence[1] === fenceMarker) {
        out.add(lines[fenceStart].start, ln.start + t.length, 'codeblock', 0);
        out.add(ln.start, ln.start + t.length, 'syntax', 0);
        fenceStart = -1;
      }
      continue;
    }
    if (fence !== null) {
      fenceStart = i;
      fenceMarker = fence[1];
      out.add(ln.start, ln.start + t.length, 'syntax', 0);
      continue;
    }
    const heading = HEADING.exec(t);
    if (heading !== null) {
      out.add(ln.start, ln.start + t.length, 'heading', heading[1].length);
      out.add(ln.start, ln.start + heading[0].length, 'syntax', 0);
      inlineSpans(out, ln.start, t);
      continue;
    }
    if (RULE.test(t)) {
      out.add(ln.start, ln.start + t.length, 'rule', 0);
      out.add(ln.start, ln.start + t.length, 'syntax', 0);
      continue;
    }
    let offset = 0;
    const quote = QUOTE.exec(t);
    if (quote !== null) {
      out.add(ln.start, ln.start + t.length, 'quote', 0);
      out.add(ln.start, ln.start + quote[0].length, 'syntax', 0);
      offset = quote[0].length;
    }
    const rest = t.substring(offset);
    const list = LIST.exec(rest);
    if (list !== null) {
      const depth = Math.floor(list[1].replace(/\t/g, '    ').length / 2) + 1;
      const markerStart = ln.start + offset + list[1].length;
      out.add(markerStart, ln.start + offset + list[0].length, 'listmarker', depth);
      const after = rest.substring(list[0].length);
      const task = TASK.exec(after);
      if (task !== null) {
        const boxStart = ln.start + offset + list[0].length;
        out.add(boxStart, boxStart + 3, task[1] === ' ' ? 'taskopen' : 'taskdone', 0);
      }
    }
    if (t.trimStart().startsWith('|')) {
      out.add(ln.start, ln.start + t.length, 'table', 0);
    }
    inlineSpans(out, ln.start, t);
  }
  if (fenceStart >= 0) {
    out.add(lines[fenceStart].start, text.length, 'codeblock', 0);
  }
  out.spans.sort((a: MdSpan, b: MdSpan) => a.start - b.start || b.end - a.end);
  return out.spans;
}

function escapeHtml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

const IMAGE_EXT = /\.(avif|bmp|gif|jpe?g|png|svg|webp|heic)$/i;

function inlineHtml(raw: string): string {
  let s = escapeHtml(raw);
  const codes: string[] = [];
  s = s.replace(/`([^`]+)`/g, (whole: string, code: string) => {
    codes.push(`<code>${code}</code>`);
    return `\u0001${codes.length - 1}\u0001`;
  });
  s = s.replace(/!\[\[([^\]]+)\]\]/g, (whole: string, inner: string) => {
    const target = inner.split('|')[0];
    if (IMAGE_EXT.test(target)) {
      return `<img src="${target}" alt="">`;
    }
    return `<a href="inkstead://open?path=${encodeURIComponent(target)}" class="embed">${target}</a>`;
  });
  s = s.replace(/\[\[([^\]]+)\]\]/g, (whole: string, inner: string) => {
    const pipe = inner.indexOf('|');
    const target = pipe >= 0 ? inner.substring(0, pipe) : inner;
    const label = pipe >= 0 ? inner.substring(pipe + 1) : inner;
    return `<a href="inkstead://open?path=${encodeURIComponent(target)}">${label}</a>`;
  });
  s = s.replace(/!\[([^\]]*)\]\(([^)]*)\)/g, '<img src="$2" alt="$1">');
  s = s.replace(/\[([^\]]+)\]\(([^)]*)\)/g, '<a href="$2">$1</a>');
  s = s.replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>');
  s = s.replace(/\*([^*]+)\*/g, '<em>$1</em>');
  s = s.replace(/~~(.+?)~~/g, '<del>$1</del>');
  s = s.replace(/==(.+?)==/g, '<mark>$1</mark>');
  s = s.replace(/(^|\s)#([^\s#.,;:!?()\[\]{}"']*[^\s#.,;:!?()\[\]{}"'0-9][^\s#.,;:!?()\[\]{}"']*)/g,
    (whole: string, lead: string, tag: string) => `${lead}<a href="inkstead://tag/${tag}" class="tag">#${tag}</a>`);
  s = inlineMathHtml(s);
  s = s.replace(/\u0001(\d+)\u0001/g, (whole: string, n: string) => codes[Number(n)]);
  return s;
}

/** An Obsidian block id: ` ^id` at the end of a line, or a line that is only `^id`. */
const BLOCK_ID = /(^|\s)\^[A-Za-z0-9-]+\s*$/;

/** The line without its block id; the reading view hides block ids, like the core. */
export function withoutBlockId(line: string): string {
  return line.replace(BLOCK_ID, '');
}

let stubCodeDark = false;

/** The stub writes code colors into its HTML; the reading view says which palette first. */
export function setStubCodeTheme(dark: boolean): void {
  stubCodeDark = dark;
}

function stubCodeSpans(lang: string, code: string, dark: boolean): CodeSpan[] {
  return stubHighlight(lang, code, dark, 0, -1);
}

/** Reading view body for the stub: headings, paragraphs, lists, tasks, quotes, code and rich blocks. */
export function stubMarkdownHtml(text: string): string {
  const lines = splitLines(text);
  const html: string[] = [];
  let i = frontMatterEnd(lines) + 1;
  const blockAt = new Map<number, MdBlock>();
  for (const b of topLevelBlocks(stubMarkdownBlocks(text))) {
    if (b.kind !== 'inkblock') {
      blockAt.set(b.start, b);
    }
  }
  let para: string[] = [];
  let listOpen = '';
  const flush = () => {
    if (para.length > 0) {
      html.push(`<p>${para.join('<br>')}</p>`);
      para = [];
    }
  };
  const closeList = () => {
    if (listOpen.length > 0) {
      html.push(`</${listOpen}>`);
      listOpen = '';
    }
  };
  while (i < lines.length) {
    const raw = lines[i].text;
    const rich = blockAt.get(lines[i].start);
    if (rich !== undefined) {
      flush();
      closeList();
      html.push(blockHtml(text, rich, BUILTIN_CALLOUTS, stubCodeDark, true, stubCodeSpans,
        (md: string) => stubMarkdownHtml(md)));
      while (i < lines.length && lines[i].start <= rich.end) {
        i++;
      }
      continue;
    }
    const fence = FENCE.exec(raw);
    if (fence !== null) {
      flush();
      closeList();
      const code: string[] = [];
      i++;
      while (i < lines.length && !lines[i].text.trimStart().startsWith(fence[1])) {
        code.push(escapeHtml(lines[i].text));
        i++;
      }
      html.push(`<pre><code>${code.join('\n')}</code></pre>`);
      i++;
      continue;
    }
    const t = withoutBlockId(raw);
    if (t.trim().length === 0 && raw.trim().length > 0) {
      // A line that is only a block id belongs to the block above it.
      i++;
      continue;
    }
    const heading = HEADING.exec(t);
    const list = LIST.exec(t);
    if (t.trim().length === 0) {
      flush();
      closeList();
    } else if (heading !== null) {
      flush();
      closeList();
      const n = heading[1].length;
      html.push(`<h${n}>${inlineHtml(t.substring(heading[0].length))}</h${n}>`);
    } else if (RULE.test(t)) {
      flush();
      closeList();
      html.push('<hr>');
    } else if (QUOTE.test(t)) {
      flush();
      closeList();
      html.push(`<blockquote><p>${inlineHtml(t.replace(QUOTE, ''))}</p></blockquote>`);
    } else if (list !== null) {
      flush();
      const tag = /\d/.test(list[2]) ? 'ol' : 'ul';
      if (listOpen !== tag) {
        closeList();
        html.push(`<${tag}>`);
        listOpen = tag;
      }
      let body = t.substring(list[0].length);
      const task = TASK.exec(body);
      if (task !== null) {
        const checked = task[1] === ' ' ? '' : ' checked';
        body = `<input type="checkbox" disabled${checked}> ${inlineHtml(body.substring(task[0].length))}`;
        html.push(`<li class="task">${body}</li>`);
      } else {
        html.push(`<li>${inlineHtml(body)}</li>`);
      }
    } else {
      closeList();
      para.push(inlineHtml(t));
    }
    i++;
  }
  flush();
  closeList();
  return html.join('\n');
}

function unquote(v: string): string {
  const t = v.trim();
  if (t.length >= 2 && ((t.startsWith('"') && t.endsWith('"')) || (t.startsWith('\'') && t.endsWith('\'')))) {
    return t.substring(1, t.length - 1);
  }
  return t;
}

/** Front matter as key and value; lists come back joined as JSON, like the core does. */
export function stubNoteProperties(text: string): NoteProperty[] {
  const lines = splitLines(text);
  const end = frontMatterEnd(lines);
  const props: NoteProperty[] = [];
  let i = 1;
  while (i < end) {
    const t = lines[i].text;
    const colon = t.indexOf(':');
    if (colon <= 0 || /^\s/.test(t)) {
      i++;
      continue;
    }
    const key = t.substring(0, colon).trim();
    const raw = t.substring(colon + 1).trim();
    if (raw.startsWith('[') && raw.endsWith(']')) {
      const items = raw.substring(1, raw.length - 1).split(',')
        .map((s: string) => unquote(s))
        .filter((s: string) => s.length > 0);
      props.push({ key: key, value: JSON.stringify(items) });
      i++;
    } else if (raw.length === 0) {
      const items: string[] = [];
      i++;
      while (i < end && /^\s*-\s+/.test(lines[i].text)) {
        items.push(unquote(lines[i].text.replace(/^\s*-\s+/, '')));
        i++;
      }
      props.push({ key: key, value: items.length > 0 ? JSON.stringify(items) : '' });
    } else {
      props.push({ key: key, value: unquote(raw) });
      i++;
    }
  }
  return props;
}

/** Tags in the text and in the `tags` property, without '#', lowercase, no duplicates. */
export function stubTagsOf(text: string): string[] {
  const found: string[] = [];
  const spans = stubMarkdownSpans(text);
  for (const s of spans) {
    if (s.kind === 'tag') {
      found.push(text.substring(s.start + 1, s.end).toLowerCase());
    }
  }
  for (const p of stubNoteProperties(text)) {
    if (p.key !== 'tags' && p.key !== 'tag') {
      continue;
    }
    if (p.value.startsWith('[')) {
      const list = JSON.parse(p.value) as string[];
      list.forEach((t: string) => found.push(t.replace(/^#/, '').toLowerCase()));
    } else {
      p.value.split(/[\s,]+/).filter((t: string) => t.length > 0)
        .forEach((t: string) => found.push(t.replace(/^#/, '').toLowerCase()));
    }
  }
  return found.filter((t: string, i: number) => found.indexOf(t) === i);
}
