// SPDX-License-Identifier: GPL-3.0-or-later

import { Peer } from 'libinkstead_ohos.so';
import { argbCss, onPeerColor, peersOn } from '../collab/CollabModel';

// Other people's cursors in a Markdown note on HarmonyOS (M8, SYN-26), as iPad and Android draw
// them: a 2 vp bar in the person's color with their name above it, and a light highlight for a
// selection. The rectangles come from the editor's text layout (LayoutManager.getRectsForRange,
// API 14). Kept apart from the editor so the mapping can be tested without a device.

/** The first API level whose text layout gives rectangles for a range of text. */
export const PEER_CARETS_API: number = 14;
/** Width of another person's caret, vp. */
export const PEER_CARET_WIDTH: number = 2;
/** Height of the name tag above it, vp. */
export const PEER_LABEL_HEIGHT: number = 16;
/** Opacity of a selection highlight, as on Android. */
export const PEER_SELECTION_ALPHA: number = 0.22;

/** A rectangle, either in the text layout (px) or on the overlay (vp). */
export class Box {
  left: number;
  top: number;
  right: number;
  bottom: number;

  constructor(left: number, top: number, right: number, bottom: number) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
  }

  get width(): number {
    return this.right - this.left;
  }

  get height(): number {
    return this.bottom - this.top;
  }
}

/** Where the text layout's (0, 0) is in the editor, px. */
export class LayoutOrigin {
  dx: number;
  dy: number;

  constructor(dx: number, dy: number) {
    this.dx = dx;
    this.dy = dy;
  }
}

/** Rectangles of the text from `start` to `end` (display offsets), in layout px. */
export type RangeRects = (start: number, end: number) => Box[];

/** Another person's cursor in the editor's display offsets. */
export class PeerCaret {
  personId: string;
  name: string;
  color: number;
  start: number;
  end: number;
  head: number;

  constructor(personId: string, name: string, color: number, start: number, end: number, head: number) {
    this.personId = personId;
    this.name = name;
    this.color = color;
    this.start = start;
    this.end = end;
    this.head = head;
  }
}

/** One person's marks on the overlay, vp. */
export class PeerMark {
  name: string;
  color: number;
  caret: Box;
  selection: Box[];

  constructor(name: string, color: number, caret: Box, selection: Box[]) {
    this.name = name;
    this.color = color;
    this.caret = caret;
    this.selection = selection;
  }
}

function clamp(v: number, low: number, high: number): number {
  return Math.min(Math.max(v, low), high);
}

/**
 * The cursors of the other people in note `item`, in the editor's offsets: `textLength` is the
 * note's length (the core sends UTF-16 offsets in its text) and `toDisplay` maps those to the
 * editor, which may show blocks as pictures. People without a cursor are left out.
 */
export function caretsOf(peers: Peer[], item: string, textLength: number,
  toDisplay: (offset: number) => number): PeerCaret[] {
  const out: PeerCaret[] = [];
  for (const p of peersOn(peers, item)) {
    const c = p.cursor;
    if (c === null || !isFinite(c.anchor) || !isFinite(c.head)) {
      continue;
    }
    const anchor = clamp(c.anchor, 0, textLength);
    const head = clamp(c.head, 0, textLength);
    out.push(new PeerCaret(p.personId, p.name, p.color, toDisplay(Math.min(anchor, head)),
      toDisplay(Math.max(anchor, head)), toDisplay(head)));
  }
  return out;
}

function first(boxes: Box[]): Box | undefined {
  return boxes.length > 0 ? boxes[0] : undefined;
}

function last(boxes: Box[]): Box | undefined {
  return boxes.length > 0 ? boxes[boxes.length - 1] : undefined;
}

/**
 * The caret at `head` in layout px, a zero-width box as tall as its line. The layout gives
 * rectangles of characters only, so the caret is the left edge of the character after it or,
 * at the end of a line, the right edge of the one before. `isBreak` says whether the character
 * at a display offset ends a line; `length` is the display length. Null for an empty text.
 */
export function caretBox(head: number, length: number, isBreak: (offset: number) => boolean,
  rects: RangeRects, isSurrogate: (offset: number) => boolean = () => false): Box | null {
  const h = clamp(head, 0, length);
  const nextEnd = h + (isSurrogate(h) ? 2 : 1);
  if (h < length && !isBreak(h)) {
    const r = first(rects(h, Math.min(nextEnd, length)));
    if (r !== undefined) {
      return new Box(r.left, r.top, r.left, r.bottom);
    }
  }
  if (h > 0 && !isBreak(h - 1)) {
    const prevStart = h >= 2 && isSurrogate(h - 2) ? h - 2 : h - 1;
    const r = last(rects(prevStart, h));
    if (r !== undefined) {
      return new Box(r.right, r.top, r.right, r.bottom);
    }
  }
  if (h < length) {
    // An empty line: its line break has a box at the start of the line.
    const r = first(rects(h, h + 1));
    if (r !== undefined) {
      return new Box(r.left, r.top, r.left, r.bottom);
    }
  }
  if (h > 0) {
    // After a final line break: the empty last line, below the line that break ends.
    const r = last(rects(h - 1, h));
    if (r !== undefined) {
      return new Box(0, r.bottom, 0, r.bottom + r.height);
    }
  }
  return null;
}

/** A selection's rectangles in layout px, empty ones left out. */
export function selectionBoxes(start: number, end: number, rects: RangeRects): Box[] {
  if (end <= start) {
    return [];
  }
  return rects(start, end).filter((b: Box) => b.width > 0 && b.height > 0);
}

/**
 * Whether the editor reports its caret rectangle in vp rather than px: the caret is as tall as
 * the layout's caret at the same place, and `density` (px per vp) tells the two units apart.
 */
export function caretRectInVp(rectHeight: number, layoutHeightPx: number, density: number): boolean {
  if (density <= 1 || rectHeight <= 0 || layoutHeightPx <= 0) {
    return false;
  }
  return Math.abs(rectHeight * density - layoutHeightPx) < Math.abs(rectHeight - layoutHeightPx);
}

/**
 * Where the layout sits in the editor, from this device's own caret: `onScreen` is where the
 * editor draws it (px, scroll included) and `inLayout` where the layout has it. The editor
 * scrolls inside itself and tells nobody, so this is how the overlay follows the scroll.
 */
export function originFrom(onScreen: Box, inLayout: Box): LayoutOrigin {
  return new LayoutOrigin(onScreen.left - inLayout.left, onScreen.top - inLayout.top);
}

/**
 * Where the layout sits when the text cannot scroll: at the editor's padding (px). Null when the
 * text is taller than the room for it, so the scroll offset is unknown.
 */
export function originWithoutScroll(padLeft: number, padTop: number, textBottom: number,
  roomHeight: number): LayoutOrigin | null {
  return textBottom <= roomHeight + 0.5 ? new LayoutOrigin(padLeft, padTop) : null;
}

function toView(b: Box, origin: LayoutOrigin, density: number): Box {
  const k = density > 0 ? density : 1;
  return new Box((b.left + origin.dx) / k, (b.top + origin.dy) / k, (b.right + origin.dx) / k,
    (b.bottom + origin.dy) / k);
}

/**
 * The marks to draw on an overlay of `viewHeight` vp: layout boxes moved by `origin` and turned
 * into vp. A person whose caret and selection are all off screen gets no mark.
 */
export function marksOf(carets: PeerCaret[], caretAt: (head: number) => Box | null, rects: RangeRects,
  origin: LayoutOrigin, density: number, viewHeight: number): PeerMark[] {
  const out: PeerMark[] = [];
  for (const c of carets) {
    const at = caretAt(c.head);
    if (at === null) {
      continue;
    }
    const caret = toView(at, origin, density);
    const selection = selectionBoxes(c.start, c.end, rects).map((b: Box) => toView(b, origin, density))
      .filter((b: Box) => b.bottom > 0 && b.top < viewHeight);
    const caretShown = caret.bottom > 0 && caret.top < viewHeight;
    if (!caretShown && selection.length === 0) {
      continue;
    }
    out.push(new PeerMark(c.name, c.color, caret, selection));
  }
  return out;
}

/** The name tag's top-left for a caret: above it, kept inside a view `viewWidth` wide. */
export function labelAt(caret: Box, labelWidth: number, viewWidth: number): number[] {
  const x = clamp(caret.left - PEER_CARET_WIDTH / 2, 0, Math.max(viewWidth - labelWidth, 0));
  const y = Math.max(caret.top - PEER_LABEL_HEIGHT, 0);
  return [x, y];
}

/** A short key of what the overlay shows, to skip drawing the same again. */
export function marksKey(marks: PeerMark[]): string {
  const r = (v: number): string => `${Math.round(v * 2) / 2}`;
  return marks.map((m: PeerMark) => {
    const sel = m.selection.map((b: Box) => `${r(b.left)},${r(b.top)},${r(b.right)},${r(b.bottom)}`).join(';');
    return `${m.name}|${m.color}|${r(m.caret.left)},${r(m.caret.top)},${r(m.caret.bottom)}|${sel}`;
  }).join('/');
}

/** Draws the marks on a cleared overlay of `width` by `height` vp. */
export function paintMarks(ctx: CanvasRenderingContext2D, marks: PeerMark[], width: number, height: number): void {
  ctx.clearRect(0, 0, width, height);
  for (const m of marks) {
    ctx.fillStyle = argbCss(m.color, PEER_SELECTION_ALPHA);
    for (const b of m.selection) {
      ctx.fillRect(b.left, b.top, b.width, b.height);
    }
  }
  // Carets and names over every selection.
  for (const m of marks) {
    const c = m.caret;
    if (c.bottom <= 0 || c.top >= height) {
      continue;
    }
    ctx.fillStyle = argbCss(m.color);
    ctx.fillRect(c.left - PEER_CARET_WIDTH / 2, c.top, PEER_CARET_WIDTH, c.height);
    if (m.name.length === 0) {
      continue;
    }
    ctx.font = '10px sans-serif';
    const w = ctx.measureText(m.name).width + 8;
    const at = labelAt(c, w, width);
    ctx.fillRect(at[0], at[1], w, PEER_LABEL_HEIGHT);
    ctx.fillStyle = onPeerColor(m.color);
    ctx.textAlign = 'left';
    ctx.textBaseline = 'middle';
    ctx.fillText(m.name, at[0] + 4, at[1] + PEER_LABEL_HEIGHT / 2);
  }
}
