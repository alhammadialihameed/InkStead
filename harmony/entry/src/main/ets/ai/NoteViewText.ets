// SPDX-License-Identifier: GPL-3.0-or-later

// Note views (flow 14): a view's Markdown read into the lines the panel draws, and the pieces its
// sources need. Pure, so the unit tests read it.

/** One line of a view's Markdown as the panel shows it. */
export class ViewLine {
  kind: string;
  text: string;
  cue: string;
  /** Its line in the view's text after the properties (the core's `viewSources` counts the same way). */
  src: number = -1;
  /** The source numbers it cites. */
  refs: number[] = [];

  constructor(kind: string, text: string, cue: string) {
    this.kind = kind;
    this.text = text;
    this.cue = cue;
  }
}

/** The host of a web address, for "Pendulum · en.wikipedia.org". Pure. */
export function hostOf(url: string): string {
  const m = /^[a-z][a-z0-9+.-]*:\/\/([^/?#]+)/i.exec(url.trim());
  return m === null ? url : m[1].replace(/^www\./, '');
}

/** A view's text after its properties block (`---` … `---`), as the core numbers its lines. Pure. */
export function viewBody(md: string): string {
  const text = md.replace(/\r\n/g, '\n');
  if (!text.startsWith('---\n')) {
    return text;
  }
  const end = text.indexOf('\n---', 4);
  if (end < 0) {
    return text;
  }
  const after = text.indexOf('\n', end + 4);
  return after < 0 ? '' : text.substring(after + 1);
}


/**
 * A view's Markdown as key points, action items, Cornell rows (a two-column table), headings and
 * text. A mind map's indented list reads as its lines. Pure.
 */
export function viewLines(md: string): ViewLine[] {
  const out: ViewLine[] = [];
  const raws = md.split('\n');
  for (let index = 0; index < raws.length; index++) {
    const raw = raws[index];
    const line = raw.replace(/\r$/, '');
    const before = out.length;
    const t = line.trim();
    if (t.length === 0 || /^\|?\s*:?-{3,}/.test(t)) {
      continue;
    }
    const task = /^[-*+]\s+\[([ xX])\]\s+(.*)$/.exec(t);
    if (task !== null) {
      out.push(new ViewLine(task[1] === ' ' ? 'todo' : 'done', task[2], ''));
      out[before].src = index;
      continue;
    }
    const heading = /^#{1,6}\s+(.*)$/.exec(t);
    if (heading !== null) {
      out.push(new ViewLine('heading', heading[1], ''));
      out[before].src = index;
      continue;
    }
    if (t.startsWith('|') && t.endsWith('|')) {
      const cells = t.substring(1, t.length - 1).split('|').map((c: string) => c.trim());
      if (cells.length >= 2) {
        out.push(new ViewLine('cornell', cells.slice(1).join(' '), cells[0]));
        out[before].src = index;
        continue;
      }
    }
    const point = /^([-*+]|\d+\.)\s+(.*)$/.exec(t);
    if (point !== null) {
      const depth = Math.floor((line.length - line.replace(/^\s+/, '').length) / 2);
      out.push(new ViewLine(depth > 0 ? `point${Math.min(depth, 3)}` : 'point', point[2], ''));
      out[before].src = index;
      continue;
    }
    out.push(new ViewLine('text', t, ''));
    out[before].src = index;
  }
  return out;
}
