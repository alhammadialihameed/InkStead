// SPDX-License-Identifier: GPL-3.0-or-later

// Circle to lasso (PEN-35, docs/spec/tools/lasso.md T11 to T15): the core's edit::circle rules in
// ArkTS, for the in-memory stub. With the core, InkPage.circleToLasso decides.

/** A loop closes when it ends within 8 mm of where it started (circle::CLOSE_PT). */
export const CIRCLE_CLOSE_PT: number = 8 * 72 / 25.4;
/** A loop is at least 8 mm across (shapes::recognize::MIN_SIZE). */
export const CIRCLE_MIN_SIZE_PT: number = 8 * 72 / 25.4;
/** A loop turns at least this far round (degrees), so a hook or a wave is no loop. */
export const CIRCLE_MIN_TURN_DEG: number = 270;
/** How many times a hold that selects says how it works (T15), counted on this device. */
export const CIRCLE_TIPS: number = 3;

/** The tools circle to lasso works with: the pens and brushes, the highlighter unless it fills. */
export function circleAllowedLocal(tool: string, fillMode: boolean): boolean {
  if (tool === 'highlighter') {
    return !fillMode;
  }
  return ['ballpoint', 'fountain', 'pencil', 'calligraphy', 'softpaint', 'brush', 'watercolor'].indexOf(tool) >= 0;
}

/** Whether flat points x0, y0, ... make a closed loop, as circle::is_loop. */
export function isLoopLocal(points: number[]): boolean {
  const pts: number[] = [];
  for (let i = 0; i + 1 < points.length; i += 2) {
    const x = points[i];
    const y = points[i + 1];
    if (!Number.isFinite(x) || !Number.isFinite(y)) {
      continue;
    }
    const n = pts.length;
    if (n >= 2 && Math.hypot(pts[n - 2] - x, pts[n - 1] - y) < 0.5) {
      continue;
    }
    pts.push(x, y);
  }
  const n = pts.length / 2;
  if (n < 8) {
    return false;
  }
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  for (let i = 0; i < n; i++) {
    minX = Math.min(minX, pts[i * 2]);
    maxX = Math.max(maxX, pts[i * 2]);
    minY = Math.min(minY, pts[i * 2 + 1]);
    maxY = Math.max(maxY, pts[i * 2 + 1]);
  }
  const diag = Math.hypot(maxX - minX, maxY - minY);
  const gap = Math.hypot(pts[(n - 1) * 2] - pts[0], pts[(n - 1) * 2 + 1] - pts[1]);
  // 8 mm across both ways, as the core.
  if (Math.min(maxX - minX, maxY - minY) < CIRCLE_MIN_SIZE_PT || gap > CIRCLE_CLOSE_PT || gap > diag * 0.5) {
    return false;
  }
  // Turning over segments of at least 2 pt, so jitter at the pen's slow start and end doesn't count.
  const kept: number[] = [pts[0], pts[1]];
  for (let i = 1; i < n; i++) {
    const k = kept.length;
    if (Math.hypot(pts[i * 2] - kept[k - 2], pts[i * 2 + 1] - kept[k - 1]) >= 2) {
      kept.push(pts[i * 2], pts[i * 2 + 1]);
    }
  }
  let turn = 0;
  for (let i = 0; i + 5 < kept.length; i += 2) {
    const ax = kept[i + 2] - kept[i];
    const ay = kept[i + 3] - kept[i + 1];
    const cx = kept[i + 4] - kept[i + 2];
    const cy = kept[i + 5] - kept[i + 3];
    turn += Math.atan2(ax * cy - ay * cx, ax * cx + ay * cy);
  }
  return Math.abs(turn) * 180 / Math.PI >= CIRCLE_MIN_TURN_DEG;
}

/** Whether the circle-to-lasso tip shows (T15): only with Show tips on, the first CIRCLE_TIPS times. */
export function circleTipDue(tipsOn: boolean, shown: number): boolean {
  return tipsOn && shown < CIRCLE_TIPS;
}
