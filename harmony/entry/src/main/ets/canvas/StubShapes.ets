// SPDX-License-Identifier: GPL-3.0-or-later

import { InkPoint, Rect } from 'libinkstead_ohos.so';
import { PenStyle, ShapeFit } from './CanvasApi';
import { jArr, Json, jNum, jNums, jStr, parseJson } from './CanvasObjects';
import { isOpenShape, shapeOutline } from './ShapeCatalog';
import { MM_PT } from './ToolsMath';

// A small stand-in for the core's shape recognizer (PEN-18), used by the in-memory stub only:
// lines, circles, ellipses and rectangles. The real recognizer ($P point cloud plus least
// squares) is in the core and gives the same result on every platform.

/** PEN-18: only strokes larger than 8 mm are recognized. */
export const MIN_SHAPE_PT = 8 * MM_PT;

function bounds(points: InkPoint[]): Rect {
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  for (const p of points) {
    minX = Math.min(minX, p.x);
    minY = Math.min(minY, p.y);
    maxX = Math.max(maxX, p.x);
    maxY = Math.max(maxY, p.y);
  }
  return { x: minX, y: minY, width: maxX - minX, height: maxY - minY };
}

function pathLength(points: InkPoint[]): number {
  let len = 0;
  for (let i = 1; i < points.length; i++) {
    len += Math.hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y);
  }
  return len;
}

function distToLine(px: number, py: number, ax: number, ay: number, bx: number, by: number): number {
  const len = Math.hypot(bx - ax, by - ay);
  if (len < 1e-6) {
    return Math.hypot(px - ax, py - ay);
  }
  return Math.abs((bx - ax) * (ay - py) - (ax - px) * (by - ay)) / len;
}

function lineFit(x0: number, y0: number, x1: number, y1: number, kind: string, heads: string): ShapeFit {
  // PEN-18: snap to 0, 45 and 90 degrees within 5.
  let ex = x1;
  let ey = y1;
  const angle = Math.atan2(y1 - y0, x1 - x0) * 180 / Math.PI;
  const snapped = Math.round(angle / 45) * 45;
  if (Math.abs(angle - snapped) <= 5) {
    const len = Math.hypot(x1 - x0, y1 - y0);
    ex = x0 + Math.cos(snapped * Math.PI / 180) * len;
    ey = y0 + Math.sin(snapped * Math.PI / 180) * len;
  }
  const params = `{"type":"${kind}","points":[[${r(x0)},${r(y0)}],[${r(ex)},${r(ey)}]]` +
    (kind === 'arrow' ? `,"heads":"${heads}"}` : '}');
  return { kind: kind, params: params, outline: [x0, y0, ex, ey] };
}

function r(v: number): string {
  return `${Math.round(v * 100) / 100}`;
}

function ellipseFit(cx: number, cy: number, radiusX: number, radiusY: number): ShapeFit {
  // PEN-18: an ellipse becomes a circle when its axes differ by less than 10 %.
  let kind = 'ellipse';
  let rx = radiusX;
  let ry = radiusY;
  if (Math.abs(rx - ry) / Math.max(rx, ry) < 0.1) {
    const rr = (rx + ry) / 2;
    rx = rr;
    ry = rr;
    kind = 'circle';
  }
  const outline = shapeOutline('ellipse', { x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry });
  return {
    kind: kind,
    params: `{"type":"ellipse","cx":${r(cx)},"cy":${r(cy)},"rx":${r(rx)},"ry":${r(ry)},"rot":0}`,
    outline: outline
  };
}

function rectFit(b: Rect, kind: string): ShapeFit {
  return {
    kind: kind,
    params: `{"type":"${kind}","x":${r(b.x)},"y":${r(b.y)},"w":${r(b.width)},"h":${r(b.height)},"rot":0}`,
    outline: shapeOutline(kind === 'square' ? 'rectangle' : kind, b)
  };
}

/** Recognizes a line, circle, ellipse or rectangle, or undefined. */
export function stubRecognize(style: PenStyle, points: InkPoint[], always: boolean): ShapeFit | undefined {
  if (points.length < 2) {
    return undefined;
  }
  const b = bounds(points);
  const size = Math.max(b.width, b.height);
  if (size < MIN_SHAPE_PT && !always) {
    return undefined;
  }
  const first = points[0];
  const last = points[points.length - 1];
  const len = pathLength(points);
  let maxOff = 0;
  for (const p of points) {
    maxOff = Math.max(maxOff, distToLine(p.x, p.y, first.x, first.y, last.x, last.y));
  }
  const chord = Math.hypot(last.x - first.x, last.y - first.y);
  if (chord > 0.9 * len && maxOff < Math.max(3, 0.06 * chord)) {
    return lineFit(first.x, first.y, last.x, last.y, style.heads !== 'none' ? 'arrow' : 'line', style.heads);
  }
  // The highlighter only gets straight lines (PEN-18 edge case).
  if ((style.tool as string) === 'highlighter') {
    return undefined;
  }
  const closed = chord < 0.2 * len;
  if (!closed) {
    return undefined;
  }
  const cx = b.x + b.width / 2;
  const cy = b.y + b.height / 2;
  const rx = Math.max(1, b.width / 2);
  const ry = Math.max(1, b.height / 2);
  let ellipseErr = 0;
  let rectErr = 0;
  for (const p of points) {
    const nx = (p.x - cx) / rx;
    const ny = (p.y - cy) / ry;
    ellipseErr += Math.abs(Math.hypot(nx, ny) - 1);
    const edge = Math.min(Math.abs(p.x - b.x), Math.abs(p.x - b.x - b.width), Math.abs(p.y - b.y),
      Math.abs(p.y - b.y - b.height));
    rectErr += edge / Math.max(1, Math.min(b.width, b.height) / 2);
  }
  ellipseErr /= points.length;
  rectErr /= points.length;
  if (rectErr < ellipseErr && rectErr < 0.12) {
    const square = Math.abs(b.width - b.height) / Math.max(b.width, b.height) < 0.1;
    if (square) {
      const s = (b.width + b.height) / 2;
      return rectFit({ x: cx - s / 2, y: cy - s / 2, width: s, height: s }, 'square');
    }
    return rectFit(b, 'rectangle');
  }
  if (ellipseErr < 0.18) {
    return ellipseFit(cx, cy, rx, ry);
  }
  return undefined;
}

/** Live adjust while the pen stays down (PEN-18 step 3). */
export function stubAdjust(fit: ShapeFit, x: number, y: number): ShapeFit {
  const p: Json = parseJson(fit.params);
  const type = jStr(p, 'type', fit.kind);
  if (type === 'line' || type === 'arrow') {
    const pts = p['points'];
    let x0 = fit.outline.length >= 2 ? fit.outline[0] : x;
    let y0 = fit.outline.length >= 2 ? fit.outline[1] : y;
    if (Array.isArray(pts) && (pts as Object[]).length > 0) {
      const a = (pts as Object[])[0];
      if (Array.isArray(a)) {
        x0 = (a as number[])[0];
        y0 = (a as number[])[1];
      }
    }
    return lineFit(x0, y0, x, y, type, jStr(p, 'heads', 'end'));
  }
  if (type === 'ellipse') {
    const cx = jNum(p, 'cx', x);
    const cy = jNum(p, 'cy', y);
    const k = Math.max(1, Math.hypot(x - cx, y - cy)) / Math.max(1, jNum(p, 'rx', 1));
    return ellipseFit(cx, cy, jNum(p, 'rx', 1) * k, jNum(p, 'ry', 1) * k);
  }
  const bx = jNum(p, 'x', x);
  const by = jNum(p, 'y', y);
  const w = Math.max(1, x - bx);
  const h = Math.max(1, y - by);
  return rectFit({ x: bx, y: by, width: type === 'square' ? Math.max(w, h) : w,
    height: type === 'square' ? Math.max(w, h) : h }, type.length > 0 ? type : 'rectangle');
}

/** A panel shape in a rectangle (PEN-19). */
export function stubPanelShape(kind: string, rect: Rect): ShapeFit {
  const params = `{"type":"${kind}","x":${r(rect.x)},"y":${r(rect.y)},"w":${r(rect.width)},` +
    `"h":${r(rect.height)},"rot":0}`;
  return { kind: kind, params: params, outline: shapeOutline(kind, rect) };
}

/** True when a shape's outline should be closed when drawn. */
export function fitClosed(fit: ShapeFit): boolean {
  return !isOpenShape(fit.kind);
}

/** A point of a shape's line for the stroke's `pts` approximation. */
export function outlinePoints(outline: number[], closed: boolean): InkPoint[] {
  const pts: InkPoint[] = [];
  for (let i = 0; i + 1 < outline.length; i += 2) {
    pts.push({ x: outline[i], y: outline[i + 1], pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: i * 4 });
  }
  if (closed && pts.length > 2) {
    const p = pts[0];
    pts.push({ x: p.x, y: p.y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: pts.length * 4 });
  }
  return pts;
}

/** The two end points of a straight shape, or empty. */
export function lineEnds(params: string): number[] {
  const p = parseJson(params);
  const pts = p['points'];
  if (!Array.isArray(pts)) {
    return jNums(p, 'line');
  }
  const out: number[] = [];
  for (const q of pts as Object[]) {
    if (Array.isArray(q)) {
      out.push((q as number[])[0], (q as number[])[1]);
    }
  }
  return out;
}

/** The `type` in a shape's params. */
export function shapeType(fit: ShapeFit): string {
  return jStr(parseJson(fit.params), 'type', fit.kind);
}

/** The copy-as-SVG of a fragment when the core has none: plain polylines. */
export function stubFragmentSvg(fragment: string): string {
  const frag = parseJson(fragment);
  const paths: string[] = [];
  for (const so of jArr(frag, 'strokes')) {
    const j = so as Json;
    const d = jArr(j, 'pts').map((p: Object, i: number) => {
      const q = p as number[];
      return `${i === 0 ? 'M' : 'L'}${q[0].toFixed(1)} ${q[1].toFixed(1)}`;
    }).join(' ');
    paths.push(`<path d="${d}" fill="none" stroke="${jStr(j, 'color', '#1A1A1A').substring(0, 7)}" ` + // ink-content: stub core sample ink (the real core gives the stroke color)
      `stroke-width="${jNum(j, 'width', 2)}" stroke-linecap="round"/>`);
  }
  return `<svg xmlns="http://www.w3.org/2000/svg">${paths.join('')}</svg>`;
}
