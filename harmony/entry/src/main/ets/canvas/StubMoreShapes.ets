// SPDX-License-Identifier: GPL-3.0-or-later

import { PointShape, ShapeHandle, ShapeHandleDrag } from 'libinkstead_ohos.so';
import { ShapeFit } from './CanvasApi';
import { jArr, jBool, Json, jStr, parseJson } from './CanvasObjects';
import { isPointKindLocal } from './ShapeCatalog';

// The in-memory stub's stand-in for the core's point-by-point shapes and handles (PEN-33,
// shapes::point_shape, point_tap and handles). Only what the stub needs: the taps, polylines and
// curves through their points, and a handle on each of their points. The core does the rest (arc,
// pie, wave and corner handles); with the stub those shapes simply show no handles of their own.

/** How near (pt) a tap must be to the first or last point to hit it: shapes::POINT_HIT_PT. */
export const POINT_HIT_PT = 22;
/** The most points a point-by-point shape keeps: shapes::MAX_SHAPE_POINTS. */
export const MAX_SHAPE_POINTS = 500;

/** The core's name for a kind, as shapes::canonical_kind: kebab case and the panel's names too. */
export function canonicalKindLocal(kind: string): string {
  let camel = '';
  let up = false;
  for (let i = 0; i < kind.length; i++) {
    const ch = kind.charAt(i);
    if (ch === '-' || ch === '_' || ch === ' ') {
      up = true;
    } else if (up) {
      camel += ch.toUpperCase();
      up = false;
    } else {
      camel += ch;
    }
  }
  switch (camel) {
    case 'closedPolyline':
    case 'polygonFree':
    case 'freeformPolygon':
      return 'polygon';
    case 'wave':
    case 'sineWave':
      return 'sine';
    case 'braces':
    case 'curlyBrace':
      return 'brace';
    default:
      return camel;
  }
}

/** What a tap does while a point-by-point shape is made, as shapes::point_tap. */
export function stubPointTap(points: number[], x: number, y: number, doubleTap: boolean): string {
  if (doubleTap) {
    return 'finish';
  }
  const n = Math.floor(points.length / 2);
  const near = (i: number): boolean => Math.hypot(points[i * 2] - x, points[i * 2 + 1] - y) <= POINT_HIT_PT;
  if (n >= 3 && near(0)) {
    return 'close';
  }
  if (n >= 2 && near(n - 1)) {
    return 'finish';
  }
  return 'add';
}

function r2(v: number): number {
  return Math.round(v * 100) / 100;
}

/** A Catmull-Rom line through the points, 8 samples per span, so a curve keeps every point. */
function smooth(pts: number[], closed: boolean): number[] {
  const n = pts.length / 2;
  if (n < 3) {
    return pts.slice();
  }
  const at = (i: number): number[] => {
    const k = closed ? ((i % n) + n) % n : Math.max(0, Math.min(n - 1, i));
    return [pts[k * 2], pts[k * 2 + 1]];
  };
  const out: number[] = [];
  const spans = closed ? n : n - 1;
  for (let i = 0; i < spans; i++) {
    const p0 = at(i - 1);
    const p1 = at(i);
    const p2 = at(i + 1);
    const p3 = at(i + 2);
    for (let s = 0; s < 8; s++) {
      const t = s / 8;
      const t2 = t * t;
      const t3 = t2 * t;
      const f = (a: number, b: number, c: number, d: number): number =>
        0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3);
      out.push(f(p0[0], p1[0], p2[0], p3[0]), f(p0[1], p1[1], p2[1], p3[1]));
    }
  }
  const last = closed ? at(0) : at(n - 1);
  out.push(last[0], last[1]);
  return out;
}

/** The shape's params with its points; the outline is the centerline the stub strokes. */
function pointFit(kind: string, pts: number[], closed: boolean): ShapeFit {
  const list: string[] = [];
  for (let i = 0; i + 1 < pts.length; i += 2) {
    list.push(`[${r2(pts[i])},${r2(pts[i + 1])}]`);
  }
  const points = `[${list.join(',')}]`;
  if (kind === 'curve') {
    return { kind: 'curve', params: `{"type":"curve","points":${points},"closed":${closed}}`,
      outline: smooth(pts, closed) };
  }
  if (closed) {
    return { kind: 'polygon', params: `{"type":"polygon","points":${points},"closed":true}`, outline: pts.slice() };
  }
  return { kind: 'polyline', params: `{"type":"polyline","points":${points}}`, outline: pts.slice() };
}

/** A polyline, closed polyline or curve through flat points, as shapes::point_shape. */
export function stubPointShape(kind: string, points: number[], closed: boolean): PointShape | undefined {
  const k = canonicalKindLocal(kind);
  let pts: number[] = [];
  for (let i = 0; i + 1 < points.length; i += 2) {
    const x = points[i];
    const y = points[i + 1];
    const n = pts.length;
    if (!Number.isFinite(x) || !Number.isFinite(y)) {
      continue;
    }
    if (n >= 2 && Math.hypot(pts[n - 2] - x, pts[n - 1] - y) < 0.01) {
      continue;
    }
    pts.push(x, y);
  }
  if (pts.length < 4) {
    return undefined;
  }
  const thinned = pts.length / 2 > MAX_SHAPE_POINTS;
  if (thinned) {
    // Every k-th point and the last; the core keeps the ones that matter most.
    const step = Math.ceil(pts.length / 2 / MAX_SHAPE_POINTS);
    const kept: number[] = [];
    for (let i = 0; i < pts.length / 2; i += step) {
      kept.push(pts[i * 2], pts[i * 2 + 1]);
    }
    if (kept[kept.length - 2] !== pts[pts.length - 2] || kept[kept.length - 1] !== pts[pts.length - 1]) {
      kept.push(pts[pts.length - 2], pts[pts.length - 1]);
    }
    pts = kept;
  }
  const isClosed = (closed || k === 'polygon') && pts.length >= 6;
  const shape: PointShape = { fit: pointFit(k, pts, isClosed), thinned: thinned };
  return shape;
}

/** The points of a point-by-point shape's params, flat; empty for any other shape. */
function paramPoints(params: Json): number[] {
  const out: number[] = [];
  for (const q of jArr(params, 'points')) {
    if (Array.isArray(q)) {
      const p = q as number[];
      out.push(p[0], p[1]);
    }
  }
  return out;
}

/** A handle on each point of a polyline, closed polyline or curve ("p0", "p1", ...). */
export function stubShapeHandles(paramsJson: string): ShapeHandle[] {
  const params = parseJson(paramsJson);
  if (!isPointKindLocal(jStr(params, 'type', ''))) {
    return [];
  }
  const pts = paramPoints(params);
  const out: ShapeHandle[] = [];
  for (let i = 0; i + 1 < pts.length; i += 2) {
    const h: ShapeHandle = { id: `p${i / 2}`, x: pts[i], y: pts[i + 1] };
    out.push(h);
  }
  return out;
}

/** The handle within `radius` pt of a point, nearest first. */
export function stubShapeHandleAt(paramsJson: string, x: number, y: number, radius: number): string | undefined {
  let best: string | undefined = undefined;
  let bestD = radius;
  for (const h of stubShapeHandles(paramsJson)) {
    const d = Math.hypot(h.x - x, h.y - y);
    if (d <= bestD) {
      best = h.id;
      bestD = d;
    }
  }
  return best;
}

/** A point handle moved to (x, y); undefined for any other handle. */
export function stubDragShapeHandle(paramsJson: string, id: string, x: number, y: number): ShapeHandleDrag | undefined {
  const params = parseJson(paramsJson);
  const kind = jStr(params, 'type', '');
  if (!isPointKindLocal(kind) || !id.startsWith('p')) {
    return undefined;
  }
  const i = Number(id.substring(1));
  const pts = paramPoints(params);
  if (!Number.isInteger(i) || i < 0 || i * 2 + 1 >= pts.length) {
    return undefined;
  }
  pts[i * 2] = x;
  pts[i * 2 + 1] = y;
  const closed = kind === 'polygon' || jBool(params, 'closed', false);
  const drag: ShapeHandleDrag = { fit: pointFit(kind, pts, closed), valueKind: 'none', value: 0 };
  return drag;
}
