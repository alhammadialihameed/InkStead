// SPDX-License-Identifier: GPL-3.0-or-later

// A pinch on the page (#181, #203): the zoom follows the fingers, around the point between them,
// within the core's limits.

/** The view after a pinch step: its scale and where the page's origin is on the screen (vp). */
export class PinchView {
  scale: number = 1;
  ox: number = 0;
  oy: number = 0;
}

/**
 * The view for a pinch that began at scale `scale0`, page origin (`ox0`, `oy0`) and fingers' midpoint
 * (`midX0`, `midY0`), now at midpoint (`midX`, `midY`) with the fingers `k` times as far apart. The
 * page point that was under the first midpoint stays under the current one, also at a limit.
 */
export function pinchView(scale0: number, ox0: number, oy0: number, midX0: number, midY0: number,
  midX: number, midY: number, k: number, minScale: number, maxScale: number): PinchView {
  const v = new PinchView();
  v.scale = Math.max(minScale, Math.min(maxScale, scale0 * k));
  const real = v.scale / scale0;
  v.ox = midX - (midX0 - ox0) * real;
  v.oy = midY - (midY0 - oy0) * real;
  return v;
}
