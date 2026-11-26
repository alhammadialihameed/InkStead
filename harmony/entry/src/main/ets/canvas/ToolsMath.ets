// SPDX-License-Identifier: GPL-3.0-or-later

import { InkPoint, Rect, StrokeView } from 'libinkstead_ohos.so';
import { MirrorAxis, RulerPose } from './CanvasApi';
import { readingOrder } from '../common/A11yRules';

// Overlay tools of the canvas: ruler, set square and protractor (PEN-21), laser (PEN-23), tape
// open state (PEN-22), zoom window (PEN-26) and the mirror axis (PEN-29). The geometry that
// changes ink lives in the core; this is what the overlay needs to draw and move them. Pure
// code, tested in Node.

/** 1 mm in pt. */
export const MM_PT = 72 / 25.4;
/**
 * The tools as the core draws them (#168): the pose is where the measuring edge starts (the
 * protractor's centre), the edge runs at the pose angle and the body lies below it. The ruler is
 * 30 cm long and 4 cm wide, the set square's long edge 16 cm, the protractor's radius 8 cm.
 */
export const RULER_LENGTH_PT = 300 * MM_PT;
export const RULER_WIDTH_PT = 40 * MM_PT;
export const SET_SQUARE_PT = 160 * MM_PT;
export const PROTRACTOR_RADIUS_PT = 80 * MM_PT;
/** PEN-21: at least 2 cm of a tool stays on screen. */
export const KEEP_VISIBLE_PT = 20 * MM_PT;
/** PEN-21: angle snaps. */
export const RULER_SNAPS: number[] = [0, 15, 30, 45, 60, 90];
export const RULER_SNAP_WITHIN = 1.5;

/** A new tool with its middle in the middle of the view. */
export function defaultRuler(kind: string, view: Rect): RulerPose {
  const pose: RulerPose = { kind: kind, x: view.x + view.width / 2, y: view.y + view.height / 2, angleDeg: 0, scale: 1 };
  const m = middleOf(rulerCorners(pose));
  return { kind: kind, x: pose.x * 2 - m[0], y: pose.y * 2 - m[1], angleDeg: 0, scale: 1 };
}

function middleOf(body: number[]): number[] {
  let x = 0;
  let y = 0;
  const n = body.length / 2;
  for (let i = 0; i + 1 < body.length; i += 2) {
    x += body[i];
    y += body[i + 1];
  }
  return [x / n, y / n];
}

/**
 * The app-side snap when the core has no snapRulerAngle: the nearest of 0, 15, 30, 45, 60 and 90
 * (and their mirrors around the circle) within 1.5 degrees. Result in [0, 360).
 */
export function snapAngleLocal(deg: number): number {
  const d = ((deg % 360) + 360) % 360;
  for (let base = 0; base < 360; base += 90) {
    for (const s of RULER_SNAPS) {
      const target = (base + s) % 360;
      const diff = Math.abs(((d - target + 540) % 360) - 180);
      if (diff <= RULER_SNAP_WITHIN) {
        return target;
      }
    }
  }
  return d;
}

/** Moves the ruler by a drag, keeping its middle within the view grown by its half length. */
export function moveRuler(pose: RulerPose, dx: number, dy: number, view: Rect): RulerPose {
  const reach = RULER_LENGTH_PT / 2 - KEEP_VISIBLE_PT;
  const m = middleOf(rulerCorners(pose));
  const mx = Math.max(view.x - reach, Math.min(view.x + view.width + reach, m[0] + dx));
  const my = Math.max(view.y - reach, Math.min(view.y + view.height + reach, m[1] + dy));
  return { kind: pose.kind, x: pose.x + mx - m[0], y: pose.y + my - m[1], angleDeg: pose.angleDeg, scale: pose.scale };
}

/** The pose turned to `angleDeg` around the middle of the tool, as the core's rulerTurned. */
export function rotateRuler(pose: RulerPose, angleDeg: number): RulerPose {
  const to = ((angleDeg % 360) + 360) % 360;
  const m = middleOf(rulerCorners(pose));
  const d = (to - pose.angleDeg) * Math.PI / 180;
  const vx = pose.x - m[0];
  const vy = pose.y - m[1];
  return { kind: pose.kind, x: m[0] + vx * Math.cos(d) - vy * Math.sin(d), y: m[1] + vx * Math.sin(d) + vy * Math.cos(d),
    angleDeg: to, scale: pose.scale };
}

/** Angle of the line through two fingers, in degrees. */
export function fingerAngle(ax: number, ay: number, bx: number, by: number): number {
  return Math.atan2(by - ay, bx - ax) * 180 / Math.PI;
}

/** The angle shown on the ruler, to 0.1 degree, between 0 and 180. */
export function shownAngle(deg: number): string {
  const d = ((deg % 180) + 180) % 180;
  return (Math.round(d * 10) / 10).toFixed(1);
}

/** Western digits to Eastern Arabic digits (PEN-21 setting, Q-PEN-15). */
export function easternDigits(s: string): string {
  let out = '';
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c >= 48 && c <= 57) {
      out += String.fromCharCode(0x0660 + c - 48);
    } else if (s.charAt(i) === '.') {
      out += '٫';
    } else {
      out += s.charAt(i);
    }
  }
  return out;
}

/** Labels for the ruler ticks: every cm (or inch), with the scale (1:100 shows 1 m per cm). */
export function tickLabel(cm: number, inches: boolean, scale: number, eastern: boolean): string {
  const value = cm * Math.max(1e-6, scale);
  let text: string;
  if (inches) {
    text = `${Math.round(value * 100) / 100}`;
  } else if (value >= 100 && value % 100 === 0) {
    text = `${value / 100} m`;
  } else {
    text = `${Math.round(value * 100) / 100}`;
  }
  return eastern ? easternDigits(text) : text;
}

/** Ruler ticks in pt along the edge: [position, size] with size 2 for cm, 1 for half, 0 for mm. */
export function rulerTicks(lengthPt: number, inches: boolean): number[] {
  const out: number[] = [];
  if (inches) {
    const step = 72 / 8;
    for (let i = 0; i * step <= lengthPt; i++) {
      out.push(i * step, i % 8 === 0 ? 2 : (i % 4 === 0 ? 1 : 0));
    }
    return out;
  }
  for (let i = 0; i * MM_PT <= lengthPt + 1e-6; i++) {
    out.push(i * MM_PT, i % 10 === 0 ? 2 : (i % 5 === 0 ? 1 : 0));
  }
  return out;
}

/**
 * The tool's body in page pt as x, y pairs, for drawing and hit testing: the core's
 * rulerOutline, which CanvasBridge asks first. The first two points are the measuring edge.
 */
export function rulerCorners(pose: RulerPose): number[] {
  const a = pose.angleDeg * Math.PI / 180;
  const cos = Math.cos(a);
  const sin = Math.sin(a);
  let pts: number[];
  if (pose.kind === 'setsquare') {
    pts = [0, 0, SET_SQUARE_PT, 0, SET_SQUARE_PT / 2, SET_SQUARE_PT / 2];
  } else if (pose.kind === 'protractor') {
    const r = PROTRACTOR_RADIUS_PT;
    pts = [-r, 0, r, 0];
    for (let i = 1; i < 36; i++) {
      pts.push(r * Math.cos(Math.PI * i / 36), r * Math.sin(Math.PI * i / 36));
    }
  } else {
    pts = [0, 0, RULER_LENGTH_PT, 0, RULER_LENGTH_PT, RULER_WIDTH_PT, 0, RULER_WIDTH_PT];
  }
  const out: number[] = [];
  for (let i = 0; i < pts.length; i += 2) {
    out.push(pose.x + pts[i] * cos - pts[i + 1] * sin, pose.y + pts[i] * sin + pts[i + 1] * cos);
  }
  return out;
}

/**
 * The ruled line of a stroke drawn along a straight edge of the tool: within 4 mm of that edge it
 * becomes a straight line on it, otherwise empty. The stub commits this; with the core the canvas
 * previews the core's rulerStroke instead.
 */
export function alongRuler(pts: InkPoint[], pose: RulerPose): InkPoint[] {
  if (pts.length < 2) {
    return [];
  }
  const body = rulerCorners(pose);
  const n = body.length / 2;
  const sides = pose.kind === 'protractor' ? 1 : n;
  const reach = 4 * MM_PT;
  for (let k = 0; k < sides; k++) {
    const ax = body[k * 2];
    const ay = body[k * 2 + 1];
    const bx = body[((k + 1) % n) * 2];
    const by = body[((k + 1) % n) * 2 + 1];
    const len = Math.hypot(bx - ax, by - ay);
    if (len < 50 * MM_PT) {
      continue;
    }
    const ux = (bx - ax) / len;
    const uy = (by - ay) / len;
    const along = (p: InkPoint): number => Math.max(0, Math.min(len, (p.x - ax) * ux + (p.y - ay) * uy));
    let near = 0;
    for (const p of pts) {
      const t = along(p);
      if (Math.hypot(p.x - (ax + ux * t), p.y - (ay + uy * t)) <= reach) {
        near++;
      }
    }
    if (near < pts.length * 0.8) {
      continue;
    }
    const t0 = along(pts[0]);
    const t1 = along(pts[pts.length - 1]);
    const out: InkPoint[] = [];
    for (let i = 0; i <= 8; i++) {
      const t = t0 + (t1 - t0) * i / 8;
      const src = pts[Math.round(i / 8 * (pts.length - 1))];
      out.push({ x: ax + ux * t, y: ay + uy * t, pressure: src.pressure, altitude: src.altitude,
        azimuth: src.azimuth, tMs: src.tMs });
    }
    return out;
  }
  return [];
}

// Laser (PEN-23): points fade out after the fade time; a dot shows only the last point.

export class LaserPoint {
  x: number;
  y: number;
  atMs: number;
  /** A new touch starts here: no line joins it to the point before. */
  start: boolean;

  constructor(x: number, y: number, atMs: number, start: boolean = false) {
    this.x = x;
    this.y = y;
    this.atMs = atMs;
    this.start = start;
  }
}

export class LaserTrail {
  points: LaserPoint[] = [];
  fadeMs: number = 1500;
  trail: boolean = true;
  private lifted: boolean = true;

  add(x: number, y: number, nowMs: number): void {
    if (!this.trail) {
      this.points = [];
    }
    this.points.push(new LaserPoint(x, y, nowMs, this.lifted));
    this.lifted = false;
    this.prune(nowMs);
  }

  /** The pen lifted: the next touch starts a trail of its own (#170). */
  lift(): void {
    this.lifted = true;
  }

  /** Drops faded points; true while something is left to draw. */
  prune(nowMs: number): boolean {
    this.points = this.points.filter((p: LaserPoint) => nowMs - p.atMs < this.fadeMs);
    return this.points.length > 0;
  }

  /** 1 for a fresh point, 0 when it is about to vanish. */
  alpha(p: LaserPoint, nowMs: number): number {
    return Math.max(0, Math.min(1, 1 - (nowMs - p.atMs) / this.fadeMs));
  }

  /**
   * The trail as line pieces, each [from, to] (Laser T2, #170): a thin line along the pen, never a
   * filled shape, so a loop stays open inside; no piece joins two touches. Empty in dot mode.
   */
  segments(): LaserPoint[][] {
    const out: LaserPoint[][] = [];
    if (!this.trail) {
      return out;
    }
    for (let i = 1; i < this.points.length; i++) {
      const b = this.points[i];
      if (!b.start) {
        out.push([this.points[i - 1], b]);
      }
    }
    return out;
  }
}

/**
 * Laser colors (PEN-23); red is the default. On a dark page (`darkPage`: the page's own color is
 * dark, whatever the app's theme) it is a lighter tint for contrast (Laser T7).
 */
export function laserColor(name: string, darkPage: boolean): string {
  switch (name) {
    case 'green':
      return darkPage ? '#7CE0A0' : '#1E9E50'; // ink-content: the laser and tape colors a person picks, drawn on the page
    case 'blue':
      return darkPage ? '#8CC4FF' : '#1F6FE0'; // ink-content: the laser and tape colors a person picks, drawn on the page
    case 'yellow':
      return '#FFD400'; // ink-content: the laser and tape colors a person picks, drawn on the page
    case 'white':
      return '#FFFFFF'; // ink-content: the laser and tape colors a person picks, drawn on the page
    default:
      return darkPage ? '#FF7A7A' : '#E5252A'; // ink-content: the laser and tape colors a person picks, drawn on the page
  }
}

// Tape (PEN-22): open state lives in memory only, per open notebook, and starts closed.

export class TapeState {
  private open: Set<string> = new Set();
  private allOpen: boolean = false;
  /** A strip opened or closed: the screen reader's elements say so. */
  onChange: () => void = () => {
  };

  isOpen(id: string): boolean {
    return this.allOpen ? !this.open.has(id) : this.open.has(id);
  }

  toggle(id: string): void {
    if (this.open.has(id)) {
      this.open.delete(id);
    } else {
      this.open.add(id);
    }
    this.onChange();
  }

  /** "Show or hide all tape". */
  setAll(open: boolean): void {
    this.allOpen = open;
    this.open.clear();
    this.onChange();
  }

  reset(): void {
    this.setAll(false);
  }
}

/** A tape strip on the page: its stroke and outline box (page pt). */
export interface TapeStrip {
  id: string;
  x: number;
  y: number;
  width: number;
  height: number;
}

/** The tape strips among `strokes`, from the top and then from the leading side: the screen reader's elements. */
export function tapeStrips(strokes: StrokeView[], rightToLeft: boolean): TapeStrip[] {
  const found: TapeStrip[] = strokes.filter((st: StrokeView) => (st.style.tool as string) === 'tape')
    .map((st: StrokeView) => {
      const t: TapeStrip = { id: st.id, x: st.bbox.x, y: st.bbox.y, width: st.bbox.width, height: st.bbox.height };
      return t;
    });
  return readingOrder(found, rightToLeft).map((i: number) => found[i]);
}

/** Tape colors: 12 presets, soft yellow first (PEN-22). Pairs of band colors for the stripes. */
export const TAPE_COLORS: string[] = [
  '#F2D46BFF', '#9FC9D0FF', '#C9CCD0FF', '#F4B6C2FF', '#B9DFA4FF', '#C7B8E8FF', // ink-content: the laser and tape colors a person picks, drawn on the page
  '#F7C08AFF', '#A8C6F0FF', '#E8E0C8FF', '#D9A27EFF', '#8FD3C1FF', '#4B5B5DFF' // ink-content: the laser and tape colors a person picks, drawn on the page
];
export const TAPE_PATTERNS: string[] = ['solid', 'stripes', 'dots', 'checks', 'washi'];
/** 3 to 30 mm in 12 steps, 8 mm by default. */
export const TAPE_WIDTHS_MM: number[] = [3, 4, 5, 6, 8, 10, 12, 15, 18, 21, 25, 30];
export const TAPE_DEFAULT_WIDTH_MM = 8;

/** A lighter band color for stripes and checks: the color mixed with 30 % white. */
export function tapeBandColor(color: string): string {
  const h = color.startsWith('#') ? color.substring(1) : color;
  const mix = (i: number): string => {
    const v = parseInt(h.substring(i, i + 2), 16);
    const m = Math.round(v + (255 - v) * 0.3);
    return m.toString(16).padStart(2, '0').toUpperCase();
  };
  return `#${mix(0)}${mix(2)}${mix(4)}`;
}

// Zoom window (PEN-26): a frame on the page; ink written in the writing area lands in it scaled.

export class ZoomFrame {
  x: number;
  y: number;
  w: number;
  h: number;

  constructor(x: number, y: number, w: number, h: number) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }
}

/** The frame for a writing area of areaW x areaH vp at `magnify` times. */
export function zoomFrameFor(x: number, y: number, areaW: number, areaH: number, magnify: number): ZoomFrame {
  const k = Math.max(2, Math.min(6, magnify));
  return new ZoomFrame(x, y, areaW / k, areaH / k);
}

/** A point in the writing area (vp) to the page (pt) inside the frame. */
export function zoomToPage(f: ZoomFrame, areaW: number, ax: number, ay: number): number[] {
  const k = f.w / Math.max(1, areaW);
  return [f.x + ax * k, f.y + ay * k];
}

/**
 * Advance the frame when the pen nears the end of the area (PEN-26 step 3): by 70 % of the frame
 * width, to the right, or to the left for right-to-left writing. Stops at the page edge.
 */
export function advanceFrame(f: ZoomFrame, pageW: number, rtl: boolean): ZoomFrame {
  const step = f.w * 0.7;
  const x = rtl ? Math.max(0, f.x - step) : Math.min(Math.max(0, pageW - f.w), f.x + step);
  return new ZoomFrame(x, f.y, f.w, f.h);
}

/** "New line": back to the start margin, one line lower (the template's line height). */
export function newLineFrame(f: ZoomFrame, pageW: number, pageH: number, lineH: number, margin: number,
  rtl: boolean): ZoomFrame {
  const x = rtl ? Math.max(0, pageW - margin - f.w) : margin;
  const y = Math.min(Math.max(0, pageH - f.h), f.y + Math.max(lineH, f.h * 0.8));
  return new ZoomFrame(x, y, f.w, f.h);
}

/** True when the pen is in the last 15 % of the writing area in writing direction. */
export function nearAreaEnd(ax: number, areaW: number, rtl: boolean): boolean {
  return rtl ? ax < areaW * 0.15 : ax > areaW * 0.85;
}

// Mirror (PEN-29).

export function defaultMirror(kind: string, pageW: number, pageH: number): MirrorAxis {
  return { kind: kind, x: pageW / 2, y: pageH / 2, angleDeg: 0 };
}

/** Mirrors a point the way the core does, for the live (wet) preview. */
export function mirrorPoints(axis: MirrorAxis, x: number, y: number): number[] {
  const out: number[] = [];
  const a = axis.angleDeg * Math.PI / 180;
  const reflect = (px: number, py: number, vertical: boolean): number[] => {
    // A vertical axis at angle 0 is the line x = axis.x; rotate the frame, flip, rotate back.
    const dx = px - axis.x;
    const dy = py - axis.y;
    const cos = Math.cos(-a);
    const sin = Math.sin(-a);
    let rx = dx * cos - dy * sin;
    let ry = dx * sin + dy * cos;
    if (vertical) {
      rx = -rx;
    } else {
      ry = -ry;
    }
    const cos2 = Math.cos(a);
    const sin2 = Math.sin(a);
    return [axis.x + rx * cos2 - ry * sin2, axis.y + rx * sin2 + ry * cos2];
  };
  if (axis.kind === 'vertical' || axis.kind === 'both') {
    const p = reflect(x, y, true);
    out.push(p[0], p[1]);
  }
  if (axis.kind === 'horizontal' || axis.kind === 'both') {
    const p = reflect(x, y, false);
    out.push(p[0], p[1]);
  }
  if (axis.kind === 'both') {
    const p = reflect(out[0], out[1], false);
    out.push(p[0], p[1]);
  }
  return out;
}

// Insert space (PEN-25 step 3).

/** The space to insert for a drag from y0 to y1; negative removes space, never above the line. */
export function spaceDelta(y0: number, y1: number): number {
  return Math.round((y1 - y0) * 10) / 10;
}
