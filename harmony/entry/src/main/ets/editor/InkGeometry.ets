// SPDX-License-Identifier: GPL-3.0-or-later

import { Affine, InkPoint, Rect } from 'libinkstead_ohos.so';
import { Ink } from '../design/Tokens';

// Small helpers for the editor. Stroke geometry itself comes from the core; these only map
// between screen and page, test hits for the selection box and convert colors and tilt.

export function applyAffine(m: Affine, x: number, y: number): number[] {
  return [m.a * x + m.c * y + m.tx, m.b * x + m.d * y + m.ty];
}

export function translation(dx: number, dy: number): Affine {
  return { a: 1, b: 0, c: 0, d: 1, tx: dx, ty: dy };
}

/** Uniform scale by k around (ox, oy). */
export function scaleAbout(k: number, ox: number, oy: number): Affine {
  return { a: k, b: 0, c: 0, d: k, tx: ox - k * ox, ty: oy - k * oy };
}

export function distanceToSegment(px: number, py: number, ax: number, ay: number, bx: number, by: number): number {
  const dx = bx - ax;
  const dy = by - ay;
  const len2 = dx * dx + dy * dy;
  let t = len2 > 0 ? ((px - ax) * dx + (py - ay) * dy) / len2 : 0;
  t = Math.max(0, Math.min(1, t));
  return Math.hypot(px - (ax + t * dx), py - (ay + t * dy));
}

/** Even-odd test against a flat polygon x0, y0, x1, y1, ... */
export function pointInPolygon(x: number, y: number, poly: number[]): boolean {
  let inside = false;
  const n = poly.length / 2;
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const xi = poly[2 * i];
    const yi = poly[2 * i + 1];
    const xj = poly[2 * j];
    const yj = poly[2 * j + 1];
    if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}

export function unionRect(a: Rect | undefined, b: Rect): Rect {
  if (a === undefined) {
    return { x: b.x, y: b.y, width: b.width, height: b.height };
  }
  const x = Math.min(a.x, b.x);
  const y = Math.min(a.y, b.y);
  const right = Math.max(a.x + a.width, b.x + b.width);
  const bottom = Math.max(a.y + a.height, b.y + b.height);
  return { x: x, y: y, width: right - x, height: bottom - y };
}

export function insetRect(r: Rect, by: number): Rect {
  return { x: r.x - by, y: r.y - by, width: r.width + 2 * by, height: r.height + 2 * by };
}

export function rectContains(r: Rect, x: number, y: number): boolean {
  return x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height;
}

/** "#RRGGBB" or "#RRGGBBAA" (the core's order) to a canvas color, with an extra alpha factor. */
export function canvasColor(hex: string, alpha: number): string {
  const h = hex.startsWith('#') ? hex.substring(1) : hex;
  const r = parseInt(h.substring(0, 2), 16);
  const g = parseInt(h.substring(2, 4), 16);
  const b = parseInt(h.substring(4, 6), 16);
  const a = h.length >= 8 ? parseInt(h.substring(6, 8), 16) / 255 : 1;
  return `rgba(${r},${g},${b},${(a * alpha).toFixed(3)})`;
}

/** "#RRGGBB" from the tokens to the core's "#RRGGBBAA". */
export function coreColor(rgb: string): string {
  const h = rgb.startsWith('#') ? rgb.substring(1) : rgb;
  return `#${h.substring(0, 6).toUpperCase()}FF`;
}

/** The default ink, the palette's black in the core's '#RRGGBBAA' (pens, text, shapes until chosen). */
export const INK_BLACK_CORE: string = coreColor(Ink.inkBlack);

/** The "#RRGGBB" part of a core color, for comparing swatches. */
export function rgbPart(color: string): string {
  return color.substring(0, 7).toUpperCase();
}

/**
 * ArkUI reports tilt as two angles from the vertical, in degrees, along x and y. The core wants
 * altitude (angle above the screen, pi/2 is upright) and azimuth (direction of the tilt in the
 * screen plane), in radians.
 */
export function tiltToAngles(tiltXDeg: number, tiltYDeg: number): number[] {
  const tx = Math.tan(tiltXDeg * Math.PI / 180);
  const ty = Math.tan(tiltYDeg * Math.PI / 180);
  const lean = Math.hypot(tx, ty);
  if (lean < 1e-6) {
    return [Math.PI / 2, 0];
  }
  return [Math.PI / 2 - Math.atan(lean), Math.atan2(ty, tx)];
}

/**
 * A short predicted tail (PEN-02): linear extrapolation of the last movement, at most 20 ms and
 * 8.5 pt (3 mm) ahead, halved after a sharp turn. Display only, never stored.
 */
export function predictTail(points: InkPoint[]): InkPoint | undefined {
  const n = points.length;
  if (n < 3) {
    return undefined;
  }
  const a = points[n - 3];
  const b = points[n - 2];
  const c = points[n - 1];
  const dt = c.tMs - b.tMs;
  if (dt <= 0 || dt > 50) {
    return undefined;
  }
  let dx = (c.x - b.x) / dt * 20;
  let dy = (c.y - b.y) / dt * 20;
  const len = Math.hypot(dx, dy);
  const maxLen = 8.5;
  if (len > maxLen) {
    dx = dx / len * maxLen;
    dy = dy / len * maxLen;
  }
  const ux = b.x - a.x;
  const uy = b.y - a.y;
  if (ux * (c.x - b.x) + uy * (c.y - b.y) < 0) {
    dx /= 2;
    dy /= 2;
  }
  return {
    x: c.x + dx,
    y: c.y + dy,
    pressure: c.pressure,
    altitude: c.altitude,
    azimuth: c.azimuth,
    tMs: c.tMs + 20
  };
}
