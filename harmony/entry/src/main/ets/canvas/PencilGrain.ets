// SPDX-License-Identifier: GPL-3.0-or-later

// The pencil's grain (PEN-07, pencil T3): the core's ink::grain in ArkTS, so a renderer can fill a
// mask cell by cell without a call into the core per cell. The same 32-bit integer steps as the
// core; InkTools.test checks them against the core's reference values.

/** One grain cell on the paper, in pt. */
export const GRAIN_CELL_PT: number = 0.5;

/** FNV-1a over the stroke id's bytes (ids are ASCII): the same on every device. */
export function grainSeed(strokeId: string): number {
  let h = 0x811c9dc5;
  for (let i = 0; i < strokeId.length; i++) {
    h ^= strokeId.charCodeAt(i) & 0xff;
    h = Math.imul(h, 0x01000193);
  }
  return h >>> 0;
}

function mix(v: number): number {
  let x = v | 0;
  x ^= x >>> 16;
  x = Math.imul(x, 0x7feb352d);
  x ^= x >>> 15;
  x = Math.imul(x, 0x846ca68b | 0);
  x ^= x >>> 16;
  return x >>> 0;
}

/** How much graphite the paper takes in the cell at (x, y) pt: 0 (paper shows) to 1. */
export function grainAt(seed: number, x: number, y: number): number {
  const cx = Math.floor(x / GRAIN_CELL_PT) | 0;
  const cy = Math.floor(y / GRAIN_CELL_PT) | 0;
  const h = mix((seed ^ mix(Math.imul(cx, 0x27d4eb2d) ^ mix((cy + 0x165667b1) | 0))) >>> 0);
  return (h >>> 8) / 16777215;
}
