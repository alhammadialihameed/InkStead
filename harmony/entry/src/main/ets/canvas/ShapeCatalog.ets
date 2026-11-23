// SPDX-License-Identifier: GPL-3.0-or-later

import { Rect, ShapePanelGroup } from 'libinkstead_ohos.so';

// The 32 shapes of the shape panel (PEN-19, PEN-33), in the panel's groups and order, and a simple
// outline for each. The core computes the real geometry (panelShape, pointShape); these outlines
// draw the panel's icons and stand in for the core in the stub, so both look alike.

/**
 * The panel's three groups (PEN-33 T9), as the core's shapes::PANEL_GROUPS: "Basic", "Lines and
 * curves" and "Marks". The names are the core's shape kinds. The core's own list wins when it has one.
 */
export const SHAPE_GROUPS: ShapePanelGroup[] = [
  {
    id: 'basic',
    kinds: ['line', 'arrow', 'doubleArrow', 'curvedArrow', 'rectangle', 'roundedRectangle', 'square', 'circle',
      'ellipse', 'triangle', 'rightTriangle', 'diamond', 'parallelogram', 'trapezoid', 'pentagon', 'hexagon',
      'octagon', 'star', 'heart', 'cloud', 'cylinder', 'cube']
  },
  { id: 'lines', kinds: ['polyline', 'polygon', 'curve', 'arc', 'sine', 'axes'] },
  { id: 'marks', kinds: ['pie', 'brace', 'callout', 'speechBubble'] }
];

/** The shapes new in M12 (PEN-33), which the panel rings; the core's shapes::NEW_IN_M12. */
export const NEW_SHAPE_KINDS: string[] = ['polyline', 'polygon', 'curve', 'arc', 'sine', 'pie', 'brace', 'callout'];

/** Panel order: the groups one after the other. */
export const SHAPE_KINDS: string[] = SHAPE_GROUPS[0].kinds.concat(SHAPE_GROUPS[1].kinds, SHAPE_GROUPS[2].kinds);

/** Shapes drawn as open lines: no fill, and their outline is a polyline, not a closed path. */
export function isOpenShape(kind: string): boolean {
  return kind === 'line' || kind === 'arrow' || kind === 'doubleArrow' || kind === 'curvedArrow' ||
    kind === 'axes' || kind === 'polyline' || kind === 'curve' || kind === 'arc' || kind === 'sine' ||
    kind === 'brace';
}

/** Polyline, closed polyline and curve are made point by point (PEN-33 T10), not dragged. */
export function isPointKindLocal(kind: string): boolean {
  return kind === 'polyline' || kind === 'polygon' || kind === 'curve';
}

/** The string resource name of a panel group's header: shape_group_basic, _lines or _marks. */
export function shapeGroupLabelKey(id: string): string {
  return `shape_group_${id}`;
}

/** The string resource name for a shape's label (canvas strings). */
export function shapeLabelKey(kind: string): string {
  let key = '';
  for (let i = 0; i < kind.length; i++) {
    const ch = kind.charAt(i);
    key += ch >= 'A' && ch <= 'Z' ? `_${ch.toLowerCase()}` : ch;
  }
  return `shape_${key}`;
}

function polygon(cx: number, cy: number, rx: number, ry: number, n: number, start: number): number[] {
  const out: number[] = [];
  for (let i = 0; i < n; i++) {
    const a = start + i / n * Math.PI * 2;
    out.push(cx + Math.cos(a) * rx, cy + Math.sin(a) * ry);
  }
  return out;
}

function ellipse(cx: number, cy: number, rx: number, ry: number): number[] {
  return polygon(cx, cy, rx, ry, 48, 0);
}

function roundedRect(r: Rect, radius: number): number[] {
  const out: number[] = [];
  const rad = Math.min(radius, r.width / 2, r.height / 2);
  const corners: number[][] = [
    [r.x + r.width - rad, r.y + rad, -Math.PI / 2],
    [r.x + r.width - rad, r.y + r.height - rad, 0],
    [r.x + rad, r.y + r.height - rad, Math.PI / 2],
    [r.x + rad, r.y + rad, Math.PI]
  ];
  for (const c of corners) {
    for (let i = 0; i <= 6; i++) {
      const a = c[2] + i / 6 * Math.PI / 2;
      out.push(c[0] + Math.cos(a) * rad, c[1] + Math.sin(a) * rad);
    }
  }
  return out;
}

/**
 * A flat outline x0, y0, x1, y1, ... of `kind` inside `r`. Closed shapes are closed implicitly;
 * open ones (isOpenShape) are polylines. Several separate parts (the cube's edges, the axes) are
 * joined into one line, which is fine for icons and the stub.
 */
export function shapeOutline(kind: string, r: Rect): number[] {
  const x0 = r.x;
  const y0 = r.y;
  const x1 = r.x + r.width;
  const y1 = r.y + r.height;
  const cx = r.x + r.width / 2;
  const cy = r.y + r.height / 2;
  const w = r.width;
  const h = r.height;
  switch (kind) {
    case 'line':
      return [x0, y1, x1, y0];
    case 'arrow':
      return [x0, y1, x1, y0, x1 - w * 0.3, y0 + h * 0.05, x1, y0, x1 - w * 0.05, y0 + h * 0.3];
    case 'doubleArrow':
      return [x0 + w * 0.05, y1 - h * 0.3, x0, y1, x0 + w * 0.3, y1 - h * 0.05, x0, y1, x1, y0,
        x1 - w * 0.3, y0 + h * 0.05, x1, y0, x1 - w * 0.05, y0 + h * 0.3];
    case 'curvedArrow': {
      const out: number[] = [];
      for (let i = 0; i <= 16; i++) {
        const t = i / 16;
        const a = Math.PI - t * Math.PI * 0.85;
        out.push(cx + Math.cos(a) * w / 2, y1 - Math.sin(a) * h * 0.8);
      }
      const ex = out[out.length - 2];
      const ey = out[out.length - 1];
      out.push(ex - w * 0.2, ey - h * 0.02, ex, ey, ex + w * 0.02, ey - h * 0.25);
      return out;
    }
    case 'rectangle':
      return [x0, y0, x1, y0, x1, y1, x0, y1];
    case 'roundedRectangle':
      return roundedRect(r, Math.min(w, h) * 0.2);
    case 'square': {
      const s = Math.min(w, h);
      return [cx - s / 2, cy - s / 2, cx + s / 2, cy - s / 2, cx + s / 2, cy + s / 2, cx - s / 2, cy + s / 2];
    }
    case 'circle': {
      const s = Math.min(w, h) / 2;
      return ellipse(cx, cy, s, s);
    }
    case 'ellipse':
      return ellipse(cx, cy, w / 2, h / 2);
    case 'triangle':
      return [cx, y0, x1, y1, x0, y1];
    case 'rightTriangle':
      return [x0, y0, x1, y1, x0, y1];
    case 'diamond':
      return [cx, y0, x1, cy, cx, y1, x0, cy];
    case 'parallelogram':
      return [x0 + w * 0.25, y0, x1, y0, x1 - w * 0.25, y1, x0, y1];
    case 'trapezoid':
      return [x0 + w * 0.25, y0, x1 - w * 0.25, y0, x1, y1, x0, y1];
    case 'pentagon':
      return polygon(cx, cy, w / 2, h / 2, 5, -Math.PI / 2);
    case 'hexagon':
      return polygon(cx, cy, w / 2, h / 2, 6, 0);
    case 'octagon':
      return polygon(cx, cy, w / 2, h / 2, 8, Math.PI / 8);
    case 'star': {
      const out: number[] = [];
      for (let i = 0; i < 10; i++) {
        const a = -Math.PI / 2 + i * Math.PI / 5;
        const k = i % 2 === 0 ? 1 : 0.4;
        out.push(cx + Math.cos(a) * w / 2 * k, cy + Math.sin(a) * h / 2 * k);
      }
      return out;
    }
    case 'heart': {
      const out: number[] = [];
      for (let i = 0; i < 48; i++) {
        const t = i / 48 * Math.PI * 2;
        const hx = 16 * Math.pow(Math.sin(t), 3);
        const hy = 13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t);
        out.push(cx + hx / 34 * w, cy - hy / 30 * h + h * 0.05);
      }
      return out;
    }
    case 'cloud': {
      const out: number[] = [];
      for (let i = 0; i < 60; i++) {
        const t = i / 60 * Math.PI * 2;
        const bump = 1 + 0.12 * Math.abs(Math.sin(t * 4));
        out.push(cx + Math.cos(t) * w / 2 * bump * 0.89, cy + Math.sin(t) * h / 2 * bump * 0.89);
      }
      return out;
    }
    case 'speechBubble': {
      const body = y0 + h * 0.75;
      return [x0, y0, x1, y0, x1, body, x0 + w * 0.45, body, x0 + w * 0.2, y1, x0 + w * 0.25, body, x0, body];
    }
    case 'cylinder': {
      const ry = h * 0.12;
      const out: number[] = [];
      // The back of the top ellipse, down the right side, the bottom curve, up the left side.
      for (let i = 0; i <= 24; i++) {
        const a = Math.PI + i / 24 * Math.PI;
        out.push(cx + Math.cos(a) * w / 2, y0 + ry + Math.sin(a) * ry);
      }
      for (let i = 0; i <= 24; i++) {
        const a = i / 24 * Math.PI;
        out.push(cx + Math.cos(a) * w / 2, y1 - ry + Math.sin(a) * ry);
      }
      return out;
    }
    case 'cube': {
      const d = Math.min(w, h) * 0.25;
      return [x0, y0 + d, x0 + d, y0, x1, y0, x1, y1 - d, x1 - d, y1, x0, y1, x0, y0 + d, x1 - d, y0 + d,
        x1 - d, y1, x1 - d, y0 + d, x1, y0];
    }
    case 'polyline':
      return [x0, y1, x0 + w * 0.33, y0 + h * 0.2, x0 + w * 0.66, y1 - h * 0.2, x1, y0];
    case 'polygon':
      return [x0 + w * 0.1, y0 + h * 0.35, x0 + w * 0.6, y0, x1, y0 + h * 0.6, x0 + w * 0.35, y1];
    case 'curve': {
      const out: number[] = [];
      for (let i = 0; i <= 24; i++) {
        const t = i / 24;
        out.push(x0 + w * t, cy + Math.sin(t * Math.PI * 1.5 + Math.PI / 2) * h * 0.4 * (1 - t * 0.3));
      }
      return out;
    }
    case 'arc': {
      const out: number[] = [];
      for (let i = 0; i <= 24; i++) {
        const a = Math.PI + i / 24 * Math.PI;
        out.push(cx + Math.cos(a) * w / 2, y1 + Math.sin(a) * h);
      }
      return out;
    }
    case 'sine': {
      const out: number[] = [];
      for (let i = 0; i <= 36; i++) {
        const t = i / 36;
        out.push(x0 + w * t, cy - Math.sin(t * Math.PI * 3) * h * 0.4);
      }
      return out;
    }
    case 'pie': {
      const s = Math.min(w, h) / 2;
      const out: number[] = [cx, cy];
      // The slice of 75 %, from twelve o'clock clockwise.
      for (let i = 0; i <= 27; i++) {
        const a = -Math.PI / 2 + i / 27 * Math.PI * 1.5;
        out.push(cx + Math.cos(a) * s, cy + Math.sin(a) * s);
      }
      return out;
    }
    case 'brace': {
      const out: number[] = [];
      const bx = cx + w * 0.15;
      for (let i = 0; i <= 32; i++) {
        const t = i / 32;
        // A left brace: two bows meeting at the middle point on the left.
        const bow = Math.sin(t * Math.PI * 2) * w * 0.12;
        const tip = Math.max(0, 1 - Math.abs(t - 0.5) * 8) * w * 0.25;
        out.push(bx + Math.abs(bow) - tip, y0 + h * t);
      }
      return out;
    }
    case 'callout': {
      const body = y0 + h * 0.7;
      return [x0, y0, x1, y0, x1, body, x1 - w * 0.3, body, x1 - w * 0.05, y1, x1 - w * 0.45, body, x0, body];
    }
    case 'axes':
      return [x0, cy, x1, cy, x1 - w * 0.06, cy - h * 0.04, x1, cy, x1 - w * 0.06, cy + h * 0.04, x1, cy, cx, cy,
        cx, y1, cx, y0, cx - w * 0.04, y0 + h * 0.06, cx, y0, cx + w * 0.04, y0 + h * 0.06];
    default:
      return [x0, y0, x1, y0, x1, y1, x0, y1];
  }
}

/** The rectangle spanned by a drag from (ax, ay) to (bx, by); `square` keeps it square (PEN-19). */
export function dragRect(ax: number, ay: number, bx: number, by: number, square: boolean): Rect {
  let w = bx - ax;
  let h = by - ay;
  if (square) {
    const s = Math.max(Math.abs(w), Math.abs(h));
    w = w < 0 ? -s : s;
    h = h < 0 ? -s : s;
  }
  return { x: Math.min(ax, ax + w), y: Math.min(ay, ay + h), width: Math.abs(w), height: Math.abs(h) };
}

/** Panel shapes drawn from pen-down to the pen; a held finger leaves them alone (PEN-31). */
export function isLineShape(kind: string): boolean {
  return kind === 'line' || kind === 'arrow' || kind === 'doubleArrow' || kind === 'curvedArrow';
}

/**
 * The box a panel shape is drawn in, from pen-down (ax, ay) to the pen (bx, by), with the held
 * finger's behavior (PEN-31): `keepProportions` makes it square on the longer side, towards the pen
 * (circle, square); `fromCenter` grows it around the pen-down point. Lines keep their own box.
 */
export function shapeDragRect(kind: string, ax: number, ay: number, bx: number, by: number, behavior: string): Rect {
  if (isLineShape(kind)) {
    return dragRect(ax, ay, bx, by, false);
  }
  if (behavior === 'keepProportions') {
    return dragRect(ax, ay, bx, by, true);
  }
  if (behavior === 'fromCenter') {
    const dx = Math.abs(bx - ax);
    const dy = Math.abs(by - ay);
    return { x: ax - dx, y: ay - dy, width: 2 * dx, height: 2 * dy };
  }
  return dragRect(ax, ay, bx, by, false);
}

/** A shape's panel icon as an InkIcon path on the 24-unit grid (M, L and Z, one space between tokens). */
export function shapeIconPath(kind: string): string {
  const pts = shapeOutline(kind, { x: 3.5, y: 4.5, width: 17, height: 15 });
  if (pts.length < 4) {
    return '';
  }
  const f = (v: number): string => (Math.round(v * 100) / 100).toString();
  const parts: string[] = [`M ${f(pts[0])} ${f(pts[1])}`];
  for (let i = 2; i + 1 < pts.length; i += 2) {
    parts.push(`L ${f(pts[i])} ${f(pts[i + 1])}`);
  }
  if (!isOpenShape(kind)) {
    parts.push('Z');
  }
  return parts.join(' ');
}
