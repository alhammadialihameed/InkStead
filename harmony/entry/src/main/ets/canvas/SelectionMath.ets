// SPDX-License-Identifier: GPL-3.0-or-later

import { Affine, Rect } from 'libinkstead_ohos.so';
import { CanvasObject, Selection, StrokeViewM4 } from './CanvasApi';
import { objectCorners } from './CanvasObjects';

// Geometry of the lasso box (PEN-13, PAG-19): bounds, handles, rotation with 15 degree snapping
// and the affine transforms the core applies. Pure code, tested in Node.

/** PEN-13: the rotation handle snaps every 15 degrees. */
export const ROTATE_STEP_DEG = 15;
/** Within this many degrees of a step, the angle snaps. */
export const ROTATE_SNAP_DEG = 4;

export function identity(): Affine {
  return { a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0 };
}

/** n then m: the result applies n first. */
export function compose(m: Affine, n: Affine): Affine {
  return {
    a: m.a * n.a + m.c * n.b,
    b: m.b * n.a + m.d * n.b,
    c: m.a * n.c + m.c * n.d,
    d: m.b * n.c + m.d * n.d,
    tx: m.a * n.tx + m.c * n.ty + m.tx,
    ty: m.b * n.tx + m.d * n.ty + m.ty
  };
}

export function rotationAbout(deg: number, cx: number, cy: number): Affine {
  const a = deg * Math.PI / 180;
  const cos = Math.cos(a);
  const sin = Math.sin(a);
  return { a: cos, b: sin, c: -sin, d: cos, tx: cx - cos * cx + sin * cy, ty: cy - sin * cx - cos * cy };
}

/** Separate x and y scale about (ox, oy), for the side handles (free) and corners (kept). */
export function scaleXYAbout(kx: number, ky: number, ox: number, oy: number): Affine {
  return { a: kx, b: 0, c: 0, d: ky, tx: ox - kx * ox, ty: oy - ky * oy };
}

/** Mirror about the vertical line through cx (flip) or the horizontal line through cy. */
export function flipAbout(horizontal: boolean, cx: number, cy: number): Affine {
  return horizontal ? { a: -1, b: 0, c: 0, d: 1, tx: 2 * cx, ty: 0 } : { a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 2 * cy };
}

export function isIdentity(m: Affine): boolean {
  return Math.abs(m.a - 1) < 1e-4 && Math.abs(m.d - 1) < 1e-4 && Math.abs(m.b) < 1e-4 && Math.abs(m.c) < 1e-4 &&
    Math.abs(m.tx) < 0.01 && Math.abs(m.ty) < 0.01;
}

/** Angle in degrees, normalized to (-180, 180]. */
export function normalizeDeg(deg: number): number {
  let d = deg % 360;
  if (d <= -180) {
    d += 360;
  } else if (d > 180) {
    d -= 360;
  }
  return d;
}

/**
 * The rotation for a drag of the rotation handle: the angle between the start and the current
 * pointer around the center, snapped to 15 degree steps when close (free with `free`, the second
 * finger of PEN-13 step 4). Returns [degrees, snapped ? 1 : 0].
 */
export function rotationAngle(cx: number, cy: number, sx: number, sy: number, px: number, py: number,
  free: boolean): number[] {
  const a0 = Math.atan2(sy - cy, sx - cx);
  const a1 = Math.atan2(py - cy, px - cx);
  const deg = normalizeDeg((a1 - a0) * 180 / Math.PI);
  if (free) {
    return [deg, 0];
  }
  const step = Math.round(deg / ROTATE_STEP_DEG) * ROTATE_STEP_DEG;
  if (Math.abs(deg - step) <= ROTATE_SNAP_DEG) {
    return [normalizeDeg(step), 1];
  }
  return [deg, 0];
}

/** The rectangle lasso (PEN-13 step 6) as a polygon for the core's select. */
export function rectPolygon(ax: number, ay: number, bx: number, by: number): number[] {
  const x0 = Math.min(ax, bx);
  const y0 = Math.min(ay, by);
  const x1 = Math.max(ax, bx);
  const y1 = Math.max(ay, by);
  return [x0, y0, x1, y0, x1, y1, x0, y1];
}

export function rectOf(ax: number, ay: number, bx: number, by: number): Rect {
  return { x: Math.min(ax, bx), y: Math.min(ay, by), width: Math.abs(bx - ax), height: Math.abs(by - ay) };
}

/** The bounding box of the selected strokes and objects, or undefined when nothing is selected. */
export function selectionBounds(sel: Selection, strokes: StrokeViewM4[], objects: CanvasObject[]): Rect | undefined {
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  for (const s of strokes) {
    if (sel.strokes.indexOf(s.id) < 0) {
      continue;
    }
    const pad = s.style.width / 2;
    minX = Math.min(minX, s.bbox.x - pad);
    minY = Math.min(minY, s.bbox.y - pad);
    maxX = Math.max(maxX, s.bbox.x + s.bbox.width + pad);
    maxY = Math.max(maxY, s.bbox.y + s.bbox.height + pad);
  }
  for (const o of objects) {
    if (sel.objects.indexOf(o.id) < 0) {
      continue;
    }
    const c = objectCorners(o);
    for (let i = 0; i < c.length; i += 2) {
      minX = Math.min(minX, c[i]);
      minY = Math.min(minY, c[i + 1]);
      maxX = Math.max(maxX, c[i]);
      maxY = Math.max(maxY, c[i + 1]);
    }
  }
  if (!Number.isFinite(minX)) {
    return undefined;
  }
  return { x: minX, y: minY, width: maxX - minX, height: maxY - minY };
}

/** Handles of the selection box: the 8 scale handles and the rotation handle above. */
export type HandleId = 'none' | 'move' | 'rotate' | 'n' | 's' | 'e' | 'w' | 'ne' | 'nw' | 'se' | 'sw' | 'reflowE' |
  'reflowW';

export class Handle {
  id: HandleId;
  x: number;
  y: number;

  constructor(id: HandleId, x: number, y: number) {
    this.id = id;
    this.x = x;
    this.y = y;
  }
}

/** Handle positions for a box; `rotateGap` is the distance of the rotation handle above the box. */
export function handlesOf(box: Rect, rotateGap: number): Handle[] {
  const x0 = box.x;
  const y0 = box.y;
  const x1 = box.x + box.width;
  const y1 = box.y + box.height;
  const mx = box.x + box.width / 2;
  const my = box.y + box.height / 2;
  return [
    new Handle('nw', x0, y0), new Handle('n', mx, y0), new Handle('ne', x1, y0), new Handle('e', x1, my),
    new Handle('se', x1, y1), new Handle('s', mx, y1), new Handle('sw', x0, y1), new Handle('w', x0, my),
    new Handle('rotate', mx, y0 - rotateGap)
  ];
}

/** Which handle a point (page pt) hits; `reach` is the hit radius in pt. */
export function hitHandle(box: Rect, rotateGap: number, x: number, y: number, reach: number): HandleId {
  let best: HandleId = 'none';
  let bestD = reach;
  for (const h of handlesOf(box, rotateGap)) {
    const d = Math.hypot(h.x - x, h.y - y);
    if (d <= bestD) {
      best = h.id;
      bestD = d;
    }
  }
  if (best !== 'none') {
    return best;
  }
  if (x >= box.x && x <= box.x + box.width && y >= box.y && y <= box.y + box.height) {
    return 'move';
  }
  return 'none';
}

/** How far (pt) the nearest box handle within `reach` is from (x, y); undefined when none is in reach. */
export function boxHandleDistance(box: Rect, rotateGap: number, x: number, y: number, reach: number): number | undefined {
  let best: number | undefined = undefined;
  for (const h of handlesOf(box, rotateGap)) {
    const d = Math.hypot(h.x - x, h.y - y);
    if (d <= reach && (best === undefined || d < best)) {
      best = d;
    }
  }
  return best;
}

/**
 * The transform for dragging scale handle `id` from (sx, sy) to (px, py). Corner handles keep
 * the proportions, side handles scale one axis (PEN-13 step 3). The opposite edge stays put.
 */
export function scaleForHandle(box: Rect, id: HandleId, sx: number, sy: number, px: number, py: number): Affine {
  const x0 = box.x;
  const y0 = box.y;
  const x1 = box.x + box.width;
  const y1 = box.y + box.height;
  const w = Math.max(1e-3, box.width);
  const h = Math.max(1e-3, box.height);
  const dx = px - sx;
  const dy = py - sy;
  let kx = 1;
  let ky = 1;
  let ox = x0;
  let oy = y0;
  const west = id === 'w' || id === 'nw' || id === 'sw';
  const north = id === 'n' || id === 'nw' || id === 'ne';
  const east = id === 'e' || id === 'ne' || id === 'se';
  const south = id === 's' || id === 'sw' || id === 'se';
  if (east) {
    kx = (w + dx) / w;
    ox = x0;
  } else if (west) {
    kx = (w - dx) / w;
    ox = x1;
  }
  if (south) {
    ky = (h + dy) / h;
    oy = y0;
  } else if (north) {
    ky = (h - dy) / h;
    oy = y1;
  }
  const corner = (east || west) && (north || south);
  if (corner) {
    const k = Math.max(kx, ky);
    kx = k;
    ky = k;
  }
  kx = Math.max(0.05, Math.min(20, kx));
  ky = Math.max(0.05, Math.min(20, ky));
  return scaleXYAbout(kx, ky, ox, oy);
}

/** The box after a transform: the bounds of its moved corners. */
export function transformRect(m: Affine, r: Rect): Rect {
  const xs: number[] = [];
  const ys: number[] = [];
  const pts: number[] = [r.x, r.y, r.x + r.width, r.y, r.x + r.width, r.y + r.height, r.x, r.y + r.height];
  for (let i = 0; i < pts.length; i += 2) {
    xs.push(m.a * pts[i] + m.c * pts[i + 1] + m.tx);
    ys.push(m.b * pts[i] + m.d * pts[i + 1] + m.ty);
  }
  const minX = Math.min(...xs);
  const minY = Math.min(...ys);
  return { x: minX, y: minY, width: Math.max(...xs) - minX, height: Math.max(...ys) - minY };
}

/**
 * Where a selection dragged past the page edge goes (PEN-13 step 2): -1 to the previous page,
 * 1 to the next, 0 when it stays. More than half of the box has to be outside.
 */
export function pageDropDirection(box: Rect, pageH: number): number {
  const mid = box.y + box.height / 2;
  if (mid < 0) {
    return -1;
  }
  return mid > pageH ? 1 : 0;
}

/** The shift that puts a selection dropped past the edge on the neighboring page, keeping x. */
export function crossPageShift(direction: number, pageH: number): Affine {
  return { a: 1, b: 0, c: 0, d: 1, tx: 0, ty: direction > 0 ? -pageH : pageH };
}
