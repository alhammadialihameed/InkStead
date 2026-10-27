// SPDX-License-Identifier: GPL-3.0-or-later

// Lays out the Markdown subset of a text box or table cell (PAG-15, Q-PAG-5) for drawing on the
// canvas: headings, bullets, numbered lists, tasks and inline bold, italic, code, strikethrough
// and links, wrapped to the box width. Each paragraph takes its direction from its first strong
// character. Pure code; the measure function comes from the canvas (or a fake in tests).

export class TextRun {
  text: string;
  bold: boolean;
  italic: boolean;
  code: boolean;
  strike: boolean;
  link: boolean;

  constructor(text: string, bold: boolean, italic: boolean, code: boolean, strike: boolean, link: boolean) {
    this.text = text;
    this.bold = bold;
    this.italic = italic;
    this.code = code;
    this.strike = strike;
    this.link = link;
  }
}

export class TextLine {
  runs: TextRun[] = [];
  /** Baseline from the top of the box. */
  y: number = 0;
  size: number = 14;
  bold: boolean = false;
  /** Bullet, number or task box drawn on the start side, or ''. */
  marker: string = '';
  indent: number = 0;
  rtl: boolean = false;
  width: number = 0;
}

export class TextLayoutResult {
  lines: TextLine[] = [];
  height: number = 0;
  width: number = 0;
}

/** Width of a text in a font size, bold and monospace flags. */
export type MeasureFn = (text: string, size: number, bold: boolean, code: boolean) => number;

/** True when the first strong character is right-to-left (Arabic, Hebrew and their blocks). */
export function firstStrongRtl(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFF)) {
      return true;
    }
    if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 0x00C0 && c <= 0x024F) ||
      (c >= 0x0370 && c <= 0x03FF) || (c >= 0x0400 && c <= 0x04FF)) {
      return false;
    }
  }
  return false;
}

/** Inline Markdown to runs: **bold**, *italic* or _italic_, `code`, ~~strike~~ and [text](url). */
export function inlineRuns(src: string): TextRun[] {
  const runs: TextRun[] = [];
  let bold = false;
  let italic = false;
  let strike = false;
  let buf = '';
  const flush = (code: boolean, link: boolean): void => {
    if (buf.length > 0) {
      runs.push(new TextRun(buf, bold, italic, code, strike, link));
      buf = '';
    }
  };
  let i = 0;
  while (i < src.length) {
    const two = src.substring(i, i + 2);
    const ch = src.charAt(i);
    if (two === '**' || two === '__') {
      flush(false, false);
      bold = !bold;
      i += 2;
    } else if (two === '~~') {
      flush(false, false);
      strike = !strike;
      i += 2;
    } else if (ch === '`') {
      const end = src.indexOf('`', i + 1);
      if (end > i) {
        flush(false, false);
        buf = src.substring(i + 1, end);
        flush(true, false);
        i = end + 1;
      } else {
        buf += ch;
        i++;
      }
    } else if (ch === '*' || (ch === '_' && (i === 0 || /\W/.test(src.charAt(i - 1))))) {
      flush(false, false);
      italic = !italic;
      i++;
    } else if (ch === '[') {
      const m = /^\[([^\]]*)\]\(([^)]*)\)/.exec(src.substring(i));
      if (m !== null) {
        flush(false, false);
        buf = m[1];
        flush(false, true);
        i += m[0].length;
      } else {
        buf += ch;
        i++;
      }
    } else if (ch === '\\' && i + 1 < src.length) {
      buf += src.charAt(i + 1);
      i += 2;
    } else {
      buf += ch;
      i++;
    }
  }
  flush(false, false);
  return runs;
}

class Block {
  text: string = '';
  heading: number = 0;
  marker: string = '';
  indent: number = 0;
}

function blockOf(line: string, number: number): Block {
  const b = new Block();
  const lead = /^(\s*)/.exec(line);
  const spaces = lead === null ? 0 : lead[1].replace(/\t/g, '    ').length;
  const body = line.trim();
  b.indent = Math.floor(spaces / 2);
  let m = /^(#{1,3})\s+(.*)$/.exec(body);
  if (m !== null) {
    b.heading = m[1].length;
    b.text = m[2];
    return b;
  }
  m = /^[-*+]\s+\[([ xX])\]\s+(.*)$/.exec(body);
  if (m !== null) {
    b.marker = m[1] === ' ' ? '☐' : '☑';
    b.text = m[2];
    return b;
  }
  m = /^[-*+]\s+(.*)$/.exec(body);
  if (m !== null) {
    b.marker = '•';
    b.text = m[1];
    return b;
  }
  m = /^(\d+)[.)]\s+(.*)$/.exec(body);
  if (m !== null) {
    b.marker = `${m[1]}.`;
    b.text = m[2];
    return b;
  }
  b.text = body;
  return b;
}

/** Font size of a heading level for a base size. */
export function headingSize(base: number, level: number): number {
  if (level === 1) {
    return base * 1.6;
  }
  if (level === 2) {
    return base * 1.35;
  }
  return level === 3 ? base * 1.15 : base;
}

/**
 * Lays out `md` in a box `width` wide (0 or less: no wrapping, the box grows) at `size` pt.
 * Line height is 1.4 times the size; paragraphs are separated by blank lines in the source.
 */
export function layoutMarkdown(md: string, width: number, size: number, measure: MeasureFn): TextLayoutResult {
  const result = new TextLayoutResult();
  let y = 0;
  let number = 0;
  for (const raw of md.split('\n')) {
    if (raw.trim().length === 0) {
      y += size * 0.6;
      number = 0;
      continue;
    }
    const block = blockOf(raw, number);
    const lineSize = headingSize(size, block.heading);
    const bold = block.heading > 0;
    const rtl = firstStrongRtl(block.text);
    const markerW = block.marker.length > 0 ? size * 1.4 : 0;
    const indent = block.indent * size * 1.2 + markerW;
    const avail = width > 0 ? Math.max(size * 2, width - indent) : Infinity;
    const runs = inlineRuns(block.text);
    // Split runs into words and fill lines greedily.
    let line = new TextLine();
    const startLine = (first: boolean): void => {
      line = new TextLine();
      line.size = lineSize;
      line.bold = bold;
      line.marker = first ? block.marker : '';
      line.indent = indent;
      line.rtl = rtl;
    };
    startLine(true);
    const pushLine = (): void => {
      y += lineSize * 1.4;
      line.y = y - lineSize * 0.35;
      result.lines.push(line);
      result.width = Math.max(result.width, line.width + indent);
    };
    for (const run of runs) {
      const words = run.text.split(/(\s+)/).filter((w: string) => w.length > 0);
      for (const word of words) {
        const w = measure(word, lineSize, bold || run.bold, run.code);
        if (line.width + w > avail && line.runs.length > 0 && word.trim().length > 0) {
          pushLine();
          startLine(false);
        }
        if (line.runs.length === 0 && word.trim().length === 0) {
          continue;
        }
        const last = line.runs.length > 0 ? line.runs[line.runs.length - 1] : undefined;
        if (last !== undefined && last.bold === run.bold && last.italic === run.italic && last.code === run.code &&
          last.strike === run.strike && last.link === run.link) {
          last.text += word;
        } else {
          line.runs.push(new TextRun(word, run.bold, run.italic, run.code, run.strike, run.link));
        }
        line.width += w;
      }
    }
    pushLine();
    number++;
  }
  result.height = y + size * 0.4;
  return result;
}
