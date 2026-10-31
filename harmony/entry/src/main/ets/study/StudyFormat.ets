// SPDX-License-Identifier: GPL-3.0-or-later

// Text and numbers of the study screens without UI, so they run in the unit tests: the pieces of
// a card side (text runs and image embeds), the inline Markdown a card uses with cloze gaps, the
// time until a card comes back, and the colors of design flow 6.

/** The colors of the new, learning and due counts and of the ratings (design flow 6). */
export class StudyColors {
  static readonly NEW: string = '#3A62C9';
  static readonly LEARNING: string = '#B0611F';
  static readonly DUE: string = '#3F8A4F';
  static readonly AGAIN: string = '#C94A4A';
  static readonly HARD: string = '#D49A3A';
  static readonly GOOD: string = '#4E9A62';
  static readonly EASY: string = '#5578C9';
  static readonly TODAY: string = '#F2D46B';

  static rating(r: number): string {
    switch (r) {
      case 1:
        return StudyColors.AGAIN;
      case 2:
        return StudyColors.HARD;
      case 4:
        return StudyColors.EASY;
      default:
        return StudyColors.GOOD;
    }
  }

  /** The dot of a card in a list, by its phase. */
  static phase(phase: string): string {
    if (phase === 'new') {
      return StudyColors.NEW;
    }
    return phase === 'learning' || phase === 'relearning' ? StudyColors.LEARNING : StudyColors.DUE;
  }
}

/** A run of text on a card side, or an image embed. */
export class CardPiece {
  /** 'text' or 'image'. */
  kind: string;
  /** The text, or the embed's target. */
  value: string;

  constructor(kind: string, value: string) {
    this.kind = kind;
    this.value = value;
  }
}

/** The target of an image embed line (`![[x]]`, `![](x)`), or undefined. */
export function embedTarget(line: string): string | undefined {
  if (line.startsWith('![[') && line.endsWith(']]')) {
    const inner = line.substring(3, line.length - 2);
    const bar = inner.indexOf('|');
    return (bar >= 0 ? inner.substring(0, bar) : inner).trim();
  }
  if (line.startsWith('![') && line.endsWith(')')) {
    const open = line.indexOf('](');
    if (open <= 0) {
      return undefined;
    }
    let inner = line.substring(open + 2, line.length - 1);
    const space = inner.indexOf(' ');
    if (space >= 0) {
      inner = inner.substring(0, space);
    }
    try {
      return decodeURIComponent(inner);
    } catch (e) {
      return inner;
    }
  }
  return undefined;
}

/** Splits Markdown into text runs and image embeds, line by line. */
export function cardPieces(markdown: string): CardPiece[] {
  const out: CardPiece[] = [];
  let text: string[] = [];
  const flush = () => {
    const joined = text.join('\n').trim();
    if (joined.length > 0) {
      out.push(new CardPiece('text', joined));
    }
    text = [];
  };
  for (const raw of markdown.split('\n')) {
    const target = embedTarget(raw.trim());
    if (target !== undefined) {
      flush();
      out.push(new CardPiece('image', target));
    } else {
      text.push(raw);
    }
  }
  flush();
  return out;
}

/** The first line of text on a card, for lists; `handwriting` when there is none. */
export function firstLine(markdown: string, handwriting: string): string {
  for (const p of cardPieces(markdown)) {
    if (p.kind === 'text') {
      return p.value.split('\n')[0].replace(/\[\.\.\.\]/g, '…').replace(/==/g, '');
    }
  }
  return handwriting;
}

/** The text of a side for reading aloud: no embeds, gaps as a pause. */
export function speakable(markdown: string): string {
  return cardPieces(markdown).filter((p: CardPiece) => p.kind === 'text')
    .map((p: CardPiece) => p.value.replace(/\[\.\.\.\]/g, '…').replace(/==|\*\*|`/g, ''))
    .join(' ')
    .replace(/\s+/g, ' ')
    .trim();
}

/** A run of inline Markdown. */
export class InlineRun {
  text: string;
  bold: boolean = false;
  italic: boolean = false;
  code: boolean = false;
  /** A cloze gap: filled in (`==…==`) or empty (`[...]`). */
  gap: boolean = false;

  constructor(text: string) {
    this.text = text;
  }
}

function isSpace(c: string | undefined): boolean {
  return c === undefined || /\s/.test(c);
}

function isWordChar(c: string | undefined): boolean {
  return c !== undefined && /[\p{L}\p{N}]/u.test(c);
}

/** True when the `*` or `_` at i opens or closes italics (`_` only around words, not in snake_case). */
function italicMark(text: string, i: number, open: boolean): boolean {
  const c = text.charAt(i);
  const next = i + 1 < text.length ? text.charAt(i + 1) : undefined;
  const prev = i > 0 ? text.charAt(i - 1) : undefined;
  if (c === '*') {
    return open || !isSpace(next);
  }
  if (c === '_') {
    return open ? !isWordChar(next) : isSpace(prev) && !isSpace(next);
  }
  return false;
}

/**
 * The inline Markdown a card uses: `**bold**`, `*italic*`, `` `code` ``, and for cloze cards
 * `==gap==` (the filled-in answer) and `[...]` (the empty gap), both drawn in a tinted box.
 */
export function inlineRuns(text: string, cloze: boolean): InlineRun[] {
  const out: InlineRun[] = [];
  let bold = false;
  let italic = false;
  let highlight = false;
  const push = (s: string, code: boolean, gap: boolean) => {
    if (s.length === 0) {
      return;
    }
    const r = new InlineRun(s);
    r.bold = bold;
    r.italic = italic;
    r.code = code;
    r.gap = gap;
    out.push(r);
  };
  let i = 0;
  while (i < text.length) {
    if (text.startsWith('**', i)) {
      bold = !bold;
      i += 2;
    } else if (text.startsWith('==', i)) {
      highlight = !highlight;
      i += 2;
    } else if (cloze && text.startsWith('[...]', i)) {
      push(' … ', false, true);
      i += 5;
    } else if (text.charAt(i) === '`') {
      const end = text.indexOf('`', i + 1);
      if (end < 0) {
        push('`', false, highlight);
        i++;
      } else {
        push(text.substring(i + 1, end), true, highlight);
        i = end + 1;
      }
    } else if ((text.charAt(i) === '*' || text.charAt(i) === '_') && italicMark(text, i, italic)) {
      italic = !italic;
      i++;
    } else {
      const start = i;
      while (i < text.length && '*_=`['.indexOf(text.charAt(i)) < 0) {
        i++;
      }
      if (i === start) {
        i++;
      }
      push(text.substring(start, i), false, highlight);
    }
  }
  return out;
}

/** How long until a card comes back, as a unit and a number: 'min', 'h', 'd', 'mo' or 'y'. */
export class IntervalLabel {
  unit: string;
  value: number;

  constructor(unit: string, value: number) {
    this.unit = unit;
    this.value = value;
  }
}

export function intervalLabel(ms: number): IntervalLabel {
  const minutes = Math.max(0, ms) / 60000;
  if (minutes < 60) {
    return new IntervalLabel('min', Math.max(1, Math.round(minutes)));
  }
  const hours = minutes / 60;
  if (hours < 24) {
    return new IntervalLabel('h', Math.round(hours));
  }
  const days = hours / 24;
  if (days < 31) {
    return new IntervalLabel('d', Math.round(days));
  }
  if (days < 365) {
    return new IntervalLabel('mo', Math.round(days / 30));
  }
  return new IntervalLabel('y', Math.round(days / 36.5) / 10);
}

/** Whole numbers, with one decimal under 10 ("0.4", "3.5", "12"); '' for a trace under 0.1. */
export function amount(v: number): string {
  if (v > 0 && v < 0.1) {
    return '';
  }
  if (v >= 10 || v === 0) {
    return `${Math.round(v)}`;
  }
  return (Math.round(v * 10) / 10).toFixed(1);
}

/** A deck path as a title: `biology/cell` becomes `biology / cell`. */
export function deckTitle(deck: string): string {
  return deck.split('/').join(' / ');
}

/** The last part of a deck path. */
export function deckName(deck: string): string {
  return deck.substring(deck.lastIndexOf('/') + 1);
}

/** The text of a new deck note: the deck tag and a first card. */
export function newDeckText(name: string): string {
  const tag = name.trim().split(/\s+/).filter((w: string) => w.length > 0).join('-');
  return `#flashcards/${tag}\n\nQuestion::Answer\n`;
}

/** The folder new decks go to. */
export const DECK_FOLDER: string = 'Flashcards';

/** Shades of the heat map: 0 for none, then 1 to 4. */
export function heatLevel(count: number, max: number): number {
  if (count <= 0 || max <= 0) {
    return 0;
  }
  return Math.min(4, Math.max(1, Math.ceil(4 * count / max)));
}

/** About how long the waiting cards take, in minutes (9 s a card before there is a history). */
export function minutesFor(cards: number, msPerCard: number): number {
  const per = msPerCard > 0 ? msPerCard : 9000;
  return Math.max(1, Math.round(cards * per / 60000));
}

/** Parses an SVG-style path ('M x y L x y … Z') in relative coordinates into points. */
export function pathPoints(d: string): number[][] {
  const tokens = d.replace(/([MLZ])/g, ' $1 ').replace(/,/g, ' ').split(' ').filter((t: string) => t.length > 0);
  const out: number[][] = [];
  let i = 0;
  while (i < tokens.length) {
    const t = tokens[i];
    if (t === 'M' || t === 'L' || t === 'Z') {
      i++;
      continue;
    }
    const x = parseFloat(t);
    const y = i + 1 < tokens.length ? parseFloat(tokens[i + 1]) : NaN;
    if (isNaN(x) || isNaN(y)) {
      i++;
      continue;
    }
    out.push([x, y]);
    i += 2;
  }
  return out;
}

/** A relative path scaled to a box of w by h, for the Path component. */
export function scaledPath(d: string, w: number, h: number): string {
  const pts = pathPoints(d);
  if (pts.length === 0) {
    return '';
  }
  const parts: string[] = pts.map((p: number[], i: number) => `${i === 0 ? 'M' : 'L'}${(p[0] * w).toFixed(1)} ${(p[1] * h)
    .toFixed(1)}`);
  return `${parts.join(' ')} Z`;
}

/** A '#RRGGBB' (or '#AARRGGBB') color with the alpha set, for ArkUI's '#AARRGGBB'. */
export function withAlpha(hex: string, alpha: number): string {
  const rgb = hex.length === 9 ? hex.substring(3) : hex.substring(1);
  const a = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).toUpperCase().padStart(2, '0');
  return `#${a}${rgb}`;
}

/** The last `n` values, padded with zeros at the start. */
export function lastN(values: number[], n: number): number[] {
  const out: number[] = [];
  for (let i = values.length - n; i < values.length; i++) {
    out.push(i >= 0 ? values[i] : 0);
  }
  return out;
}
