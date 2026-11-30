// SPDX-License-Identifier: GPL-3.0-or-later

// Present on a note without `---` lines (flow 3 `3:md-present-split`, owner-kept row; MD-20, LRN-12): a slide for each
// level 1 heading, a slide for each level 1 or 2 heading, or the whole note as one slide that scrolls. The breaks go
// into the text the presentation gets; the note itself is not changed. Pure code, for the tests.

export type SlideSplitChoice = 'h1' | 'h2' | 'whole';

/** A line, and whether it is the note's body: not in the properties at the top, and not in code. */
class SplitLine {
  text: string;
  body: boolean;

  constructor(text: string, body: boolean) {
    this.text = text;
    this.body = body;
  }

  /** A slide break, by the core's rule (slides::split): `---` at the start of a line, with nothing after it. */
  isBreak(): boolean {
    return this.body && /^---\s*$/.test(this.text);
  }

  /** A heading of this level or above it ("# A" is level 1). */
  isHeading(level: number): boolean {
    const m = this.body ? /^ {0,3}(#{1,6})([ \t]|\r?$)/.exec(this.text) : null;
    return m !== null && m[1].length <= level;
  }
}

/** How many lines the properties at the top take, 0 for none (an unclosed `---` is none). */
function propertyLines(lines: string[]): number {
  if (!/^---\s*$/.test(lines[0])) {
    return 0;
  }
  for (let i = 1; i < lines.length; i++) {
    if (/^(---|\.\.\.)\s*$/.test(lines[i])) {
      return i + 1;
    }
  }
  return 0;
}

function splitLines(text: string): SplitLine[] {
  const lines = text.split('\n');
  const start = propertyLines(lines);
  let fence = '';
  return lines.map((line: string, i: number): SplitLine => {
    if (i < start) {
      return new SplitLine(line, false);
    }
    const mark = /^\s{0,3}(`{3,}|~{3,})(.*)$/.exec(line);
    if (mark !== null) {
      if (fence.length === 0) {
        fence = mark[1];
        return new SplitLine(line, false);
      }
      if (mark[1].charAt(0) === fence.charAt(0) && mark[1].length >= fence.length && mark[2].trim().length === 0) {
        fence = '';
        return new SplitLine(line, false);
      }
    }
    return new SplitLine(line, fence.length === 0);
  });
}

/** The note says where its slides end. */
export function hasSlideBreaks(text: string): boolean {
  return splitLines(text).some((l: SplitLine) => l.isBreak());
}

/** The text with a break before each heading the choice names; the first slide is never an empty one. */
export function splitSlides(text: string, choice: SlideSplitChoice): string {
  if (choice === 'whole') {
    return text;
  }
  const level = choice === 'h1' ? 1 : 2;
  const out: string[] = [];
  let content = false;
  for (const line of splitLines(text)) {
    if (content && line.isHeading(level)) {
      out.push('', '---', '');
    }
    content = content || (line.body && line.text.trim().length > 0);
    out.push(line.text);
  }
  return out.join('\n');
}

/** How many slides the choice makes. */
export function slideSplitCount(text: string, choice: SlideSplitChoice): number {
  return splitLines(splitSlides(text, choice)).filter((l: SplitLine) => l.isBreak()).length + 1;
}

/** Present asks how to split: no breaks of its own, and headings that would make more than one slide. */
export function asksSlideSplit(text: string): boolean {
  return !hasSlideBreaks(text) && slideSplitCount(text, 'h2') > 1;
}
