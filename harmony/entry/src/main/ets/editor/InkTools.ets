// SPDX-License-Identifier: GPL-3.0-or-later

// M10 ink tools on HarmonyOS: finger modifiers (PEN-31), fill within lines (PEN-32) and live math
// (AUD-21). The core decides which tool gets which second behavior, paints fills and works out the
// answers; without the M10 core the stub keeps straight lines and the eraser and lasso modifiers.

import inkstead, { FingerModifiers, FingerModifierTracker, InkPoint, LiveMathLine, LiveMathPage } from 'libinkstead_ohos.so';
import { isNativeCore } from '../core/CoreBridge';

export const NOTHING: string = 'nothing';
export const FILL: string = 'fill';
export const STRAIGHT_LINE: string = 'straightLine';
export const OTHER_ERASER: string = 'otherEraser';
export const ADD_TO_SELECTION: string = 'addToSelection';
export const REMOVE_FROM_SELECTION: string = 'removeFromSelection';

/** The settings rows, in order. */
export const FINGER_GROUPS: string[] = ['highlighter', 'pen', 'eraser', 'lasso', 'shapes'];

/** True when the packaged core has the M10 ink tools and live math. */
export function hasNativeInkTools(): boolean {
  return isNativeCore() && typeof inkstead.newFingerModifierTracker === 'function' &&
    typeof inkstead.fingerModifierFor === 'function';
}

export function defaultFingerModifiers(): FingerModifiers {
  const d: FingerModifiers = {
    enabled: true,
    highlighter: FILL,
    pen: STRAIGHT_LINE,
    eraser: OTHER_ERASER,
    lasso: ADD_TO_SELECTION,
    shapes: 'keepProportions'
  };
  return d;
}

/** What a row can do, the default first and Nothing last (the core's list). */
export function fingerChoices(group: string): string[] {
  switch (group) {
    case 'highlighter':
      return hasNativeInkTools() ? [FILL, STRAIGHT_LINE, NOTHING] : [STRAIGHT_LINE, NOTHING];
    case 'pen':
      return [STRAIGHT_LINE, NOTHING];
    case 'eraser':
      return [OTHER_ERASER, NOTHING];
    case 'lasso':
      return [ADD_TO_SELECTION, REMOVE_FROM_SELECTION, NOTHING];
    case 'shapes':
      return ['keepProportions', 'fromCenter', NOTHING];
    default:
      return [];
  }
}

export function fingerValue(s: FingerModifiers, group: string): string {
  switch (group) {
    case 'highlighter':
      return s.highlighter;
    case 'pen':
      return s.pen;
    case 'eraser':
      return s.eraser;
    case 'lasso':
      return s.lasso;
    case 'shapes':
      return s.shapes;
    default:
      return NOTHING;
  }
}

export function withFingerValue(s: FingerModifiers, group: string, value: string): FingerModifiers {
  const next: FingerModifiers = {
    enabled: s.enabled,
    highlighter: group === 'highlighter' ? value : s.highlighter,
    pen: group === 'pen' ? value : s.pen,
    eraser: group === 'eraser' ? value : s.eraser,
    lasso: group === 'lasso' ? value : s.lasso,
    shapes: group === 'shapes' ? value : s.shapes
  };
  return next;
}

function groupOf(tool: string): string {
  switch (tool) {
    case 'highlighter':
      return 'highlighter';
    case 'ballpoint':
    case 'fountain':
    case 'pencil':
    case 'calligraphy':
    case 'softpaint':
    case 'brush':
    case 'watercolor':
      return 'pen';
    case 'eraser':
    case 'lasso':
    case 'shapes':
      return tool;
    default:
      return '';
  }
}

/** The second behavior a held finger gives [tool] now: `nothing` when off, fingers draw or read mode. */
export function modifierFor(settings: FingerModifiers, tool: string, fingerDraws: boolean, readMode: boolean): string {
  if (hasNativeInkTools()) {
    try {
      return inkstead.fingerModifierFor(settings, tool, fingerDraws, readMode);
    } catch (e) {
      // The rules below.
    }
  }
  if (!settings.enabled || fingerDraws || readMode) {
    return NOTHING;
  }
  const group = groupOf(tool);
  if (group.length === 0) {
    return NOTHING;
  }
  const b = fingerValue(settings, group);
  // Fill needs the core; without it the highlighter draws a straight line instead.
  return b === FILL ? STRAIGHT_LINE : b;
}

/** The end of a straight line from (x0, y0) toward (x1, y1), snapped to 15 degree steps, length kept. */
export function snapStraight(x0: number, y0: number, x1: number, y1: number): number[] {
  if (hasNativeInkTools()) {
    try {
      return inkstead.snapStraightLine(x0, y0, x1, y1);
    } catch (e) {
      // The same math below.
    }
  }
  const len = Math.hypot(x1 - x0, y1 - y0);
  if (len === 0) {
    return [x1, y1];
  }
  const step = Math.PI / 12;
  const a = Math.round(Math.atan2(y1 - y0, x1 - x0) / step) * step;
  return [x0 + len * Math.cos(a), y0 + len * Math.sin(a)];
}

/**
 * A stroke once a held finger turned on the straight line at sample from; the finger may land
 * mid-stroke (PEN-31 T4). The samples up to from stay as drawn, then the straight tail runs to the
 * last sample: the core's straighten_from. Before the first or at the last sample nothing changes.
 */
export function straightenFrom(pts: InkPoint[], from: number, stepPt: number): InkPoint[] {
  if (from < 0 || from >= pts.length - 1) {
    return pts;
  }
  return pts.slice(0, from + 1).concat(straightTail(pts[from], pts[pts.length - 1], stepPt));
}

/**
 * The straight part of a stroke once a held finger turned on the straight line at sample start, with
 * the pen now at last (PEN-31): from the core, snapped to 15 degree steps, a sample every stepPt
 * (0: only the end), pressure and tilt from last, times from start to last.
 */
export function straightTail(start: InkPoint, last: InkPoint, stepPt: number): InkPoint[] {
  if (hasNativeInkTools()) {
    try {
      return inkstead.straightLineTail(start, last, stepPt);
    } catch (e) {
      // An older core: the same rule below.
    }
  }
  const end = snapStraight(start.x, start.y, last.x, last.y);
  const len = Math.hypot(end[0] - start.x, end[1] - start.y);
  const n = stepPt > 0 ? Math.max(2, Math.floor(len / stepPt)) : 1;
  const out: InkPoint[] = [];
  for (let k = 1; k <= n; k++) {
    const t = k / n;
    const p: InkPoint = {
      x: start.x + (end[0] - start.x) * t,
      y: start.y + (end[1] - start.y) * t,
      pressure: last.pressure >= 0 ? last.pressure : start.pressure,
      altitude: last.altitude >= 0 ? last.altitude : start.altitude,
      azimuth: isNaN(last.azimuth) ? start.azimuth : last.azimuth,
      tMs: Math.round(start.tMs + (last.tMs - start.tMs) * t)
    };
    out.push(p);
  }
  return out;
}

const MOVE_LIMIT_PT: number = 10;
const PALM_RADIUS_PT: number = 30;

/** The core's tracker rules in ArkTS: the first finger on the page is the modifier until it moves 10 pt. */
class StubTracker implements FingerModifierTracker {
  private heldId: number = -1;
  private heldX: number = 0;
  private heldY: number = 0;
  private gestures: Set<number> = new Set();

  fingerDown(id: number, x: number, y: number, radius: number | null, onPage: boolean): string {
    if (radius !== null && radius >= PALM_RADIUS_PT) {
      return 'ignore';
    }
    if (!onPage || this.heldId >= 0) {
      this.gestures.add(id);
      return 'gesture';
    }
    this.heldId = id;
    this.heldX = x;
    this.heldY = y;
    return 'modifier';
  }

  fingerMove(id: number, x: number, y: number): string {
    if (id === this.heldId) {
      if (Math.hypot(x - this.heldX, y - this.heldY) > MOVE_LIMIT_PT) {
        this.heldId = -1;
        this.gestures.add(id);
        return 'gesture';
      }
      return 'modifier';
    }
    return this.gestures.has(id) ? 'gesture' : 'ignore';
  }

  fingerUp(id: number): string {
    if (id === this.heldId) {
      this.heldId = -1;
      return 'released';
    }
    return this.gestures.delete(id) ? 'gesture' : 'ignore';
  }

  isHeld(): boolean {
    return this.heldId >= 0;
  }

  heldAt(): number[] {
    return this.heldId >= 0 ? [this.heldX, this.heldY] : [];
  }

  reset(): void {
    this.heldId = -1;
    this.gestures.clear();
  }
}

export function newModifierTracker(): FingerModifierTracker {
  if (hasNativeInkTools()) {
    try {
      return inkstead.newFingerModifierTracker();
    } catch (e) {
      // The stub below.
    }
  }
  return new StubTracker();
}

/** The chip's and the settings row's name of a behavior. */
export function behaviorLabel(b: string): Resource {
  switch (b) {
    case FILL:
      return $r('app.string.finger_fill');
    case STRAIGHT_LINE:
      return $r('app.string.finger_straight_line');
    case OTHER_ERASER:
      return $r('app.string.finger_other_eraser');
    case ADD_TO_SELECTION:
      return $r('app.string.finger_add_selection');
    case REMOVE_FROM_SELECTION:
      return $r('app.string.finger_remove_selection');
    case 'keepProportions':
      return $r('app.string.finger_keep_proportions');
    case 'fromCenter':
      return $r('app.string.finger_from_center');
    default:
      return $r('app.string.finger_nothing');
  }
}

/** The chip's icon (24 by 24 path data, stroked). */
export function behaviorIcon(b: string): string {
  switch (b) {
    case FILL:
      return 'M9 15l-4 4h5l1.5-1.5M9 15l6-9 4 3-6 9zM15 6l1.5-2 4 3L19 9M3 21h18';
    case OTHER_ERASER:
      return 'M8 20h12M5 15l9-9 5 5-9 9H8zM9.5 10.5l5 5';
    case ADD_TO_SELECTION:
    case REMOVE_FROM_SELECTION:
      return 'M12 5c5 0 8 2.2 8 5s-3 5-8 5-8-2.2-8-5 3-5 8-5zM8 14.5c-1 2-1 4 1 5.5M18 16v6M15 19h6';
    case 'keepProportions':
      return 'M5 5h14v14h-14zM5 19L19 5';
    case 'fromCenter':
      return 'M12 3a9 9 0 1 0 0.01 0zM12 10.5a1.5 1.5 0 1 0 0.01 0z';
    default:
      return 'M4 20L20 4M4 20h6M4 20a6 6 0 0 1 1.8-4.2';
  }
}

/** Splits a flat outline (`NaN, NaN` between rings) into one Path2D, filled with the nonzero rule. */
export function ringsPath(flat: number[]): Path2D {
  const path = new Path2D();
  let start = true;
  for (let i = 0; i + 1 < flat.length; i += 2) {
    const x = flat[i];
    const y = flat[i + 1];
    if (isNaN(x) || isNaN(y)) {
      path.closePath();
      start = true;
    } else if (start) {
      path.moveTo(x, y);
      start = false;
    } else {
      path.lineTo(x, y);
    }
  }
  path.closePath();
  return path;
}

/** An empty live math reading. */
export function noLiveMath(): LiveMathPage {
  const p: LiveMathPage = { on: false, lines: [], variables: [], changed: [], updated: [] };
  return p;
}

/** A key for an answer that survives lines added above it: its strokes, or its text. */
export function answerKey(l: LiveMathLine): string {
  return l.strokes.length > 0 ? l.strokes.join(',') : `text:${l.text}`;
}

/** An answer the page shows and the box (page pt) a tap on it reaches. */
export interface AnswerBox {
  line: LiveMathLine;
  x: number;
  y: number;
  width: number;
  height: number;
}

/** The answers the page shows, each with the box a tap reaches (AUD-21): also the screen reader's elements. */
export function answerBoxes(page: LiveMathPage, hidden: string[]): AnswerBox[] {
  if (!page.on) {
    return [];
  }
  const out: AnswerBox[] = [];
  for (const l of page.lines) {
    if (l.answer.length === 0 || hidden.indexOf(answerKey(l)) >= 0 || l.bbox.length !== 4 || l.answerAt.length !== 2) {
      continue;
    }
    const h = Math.max(12, l.bbox[3] - l.bbox[1]);
    const w = Math.max(h, l.answer.length * h * 0.55);
    out.push({ line: l, x: l.answerAt[0] - 4, y: l.answerAt[1] - 4, width: w + 8, height: h + 8 });
  }
  return out;
}

/** The answer at page point (x, y), for a tap; undefined when there is none. */
export function answerAt(page: LiveMathPage, hidden: string[], x: number, y: number): LiveMathLine | undefined {
  const hit = answerBoxes(page, hidden).find((b: AnswerBox) =>
    x >= b.x && x <= b.x + b.width && y >= b.y && y <= b.y + b.height);
  return hit === undefined ? undefined : hit.line;
}

/** "a", "a and b", "a, b and c" with the app's word for "and". */
export function joinNames(names: string[], and: string): string {
  if (names.length <= 1) {
    return names.join('');
  }
  return `${names.slice(0, names.length - 1).join(', ')} ${and} ${names[names.length - 1]}`;
}

/**
 * A simple single-stroke hand for answers kept as ink: digits, the separators and a minus sign, each
 * glyph a few polylines in a box one unit wide and two high (the same as Android and the iPad).
 */
function glyphTable(): Map<string, number[][]> {
  const m: Map<string, number[][]> = new Map();
  m.set('0', [[0.5, 0, 0.1, 0.3, 0, 1, 0.1, 1.7, 0.5, 2, 0.9, 1.7, 1, 1, 0.9, 0.3, 0.5, 0]]);
  m.set('1', [[0.2, 0.4, 0.6, 0, 0.6, 2]]);
  m.set('2', [[0.05, 0.45, 0.4, 0, 0.9, 0.3, 0.85, 0.8, 0, 2, 1, 2]]);
  m.set('3', [[0.05, 0.2, 0.5, 0, 0.9, 0.4, 0.4, 0.95, 0.95, 1.4, 0.55, 2, 0.05, 1.8]]);
  m.set('4', [[0.75, 2, 0.75, 0, 0, 1.4, 1, 1.4]]);
  m.set('5', [[0.95, 0, 0.15, 0, 0.1, 0.9, 0.6, 0.8, 0.95, 1.35, 0.55, 2, 0.05, 1.8]]);
  m.set('6', [[0.85, 0.1, 0.35, 0.3, 0.05, 1.3, 0.4, 2, 0.9, 1.6, 0.6, 1, 0.1, 1.2]]);
  m.set('7', [[0, 0, 1, 0, 0.35, 2]]);
  m.set('8', [[0.5, 1, 0.1, 0.5, 0.5, 0, 0.9, 0.5, 0.5, 1, 0.05, 1.5, 0.5, 2, 0.95, 1.5, 0.5, 1]]);
  m.set('9', [[0.9, 0.8, 0.4, 1, 0.1, 0.5, 0.5, 0, 0.9, 0.5, 0.75, 2]]);
  m.set('-', [[0.1, 1.1, 0.9, 1.1]]);
  m.set('.', [[0.4, 1.9, 0.45, 2]]);
  m.set(',', [[0.5, 1.85, 0.3, 2.3]]);
  m.set('\u066B', [[0.55, 1.6, 0.35, 2.1]]);
  m.set('e', [[0.1, 1.4, 0.9, 1.4, 0.6, 1, 0.1, 1.3, 0.3, 2, 0.9, 1.85]]);
  return m;
}

const GLYPHS: Map<string, number[][]> = glyphTable();

/** The strokes of [text] as flat point lists `x0, y0, x1, y1, ...`, starting at (x, top), glyphs [height] high. */
export function answerStrokes(text: string, x: number, top: number, height: number): number[][] {
  const unit = height / 2;
  let cx = x;
  const out: number[][] = [];
  for (let i = 0; i < text.length; i++) {
    const ch = text.charAt(i);
    const glyph = GLYPHS.get(ch);
    if (glyph !== undefined) {
      for (const line of glyph) {
        const pts: number[] = [];
        for (let k = 0; k + 1 < line.length; k += 2) {
          pts.push(cx + line[k] * unit, top + line[k + 1] * unit);
        }
        out.push(pts);
      }
    }
    cx += unit * (ch === '.' || ch === ',' || ch === '٫' ? 0.7 : 1.35);
  }
  return out;
}
