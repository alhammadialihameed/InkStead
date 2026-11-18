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

/** The grain cells under a box, one byte (0 to 255) per cell, row by row, from cell (x0, y0). */
export class GrainGrid {
  x0: number = 0;
  y0: number = 0;
  w: number = 0;
  h: number = 0;
  alphas: Uint8Array = new Uint8Array(0);
}

/** At most this many cells in one stroke's grain (a 500 x 500 pt scribble); bigger ones fill plainly. */
export const MAX_GRAIN_CELLS: number = 1000000;

/** The grain of the stroke `strokeId` over the box (pt), or undefined when it has too many cells. */
export function grainGrid(strokeId: string, x: number, y: number, width: number, height: number): GrainGrid | undefined {
  const x0 = Math.floor(x / GRAIN_CELL_PT);
  const y0 = Math.floor(y / GRAIN_CELL_PT);
  const w = Math.floor((x + width) / GRAIN_CELL_PT) - x0 + 1;
  const h = Math.floor((y + height) / GRAIN_CELL_PT) - y0 + 1;
  if (w <= 0 || h <= 0 || w * h > MAX_GRAIN_CELLS) {
    return undefined;
  }
  const seed = grainSeed(strokeId);
  const alphas = new Uint8Array(w * h);
  for (let j = 0; j < h; j++) {
    for (let i = 0; i < w; i++) {
      alphas[j * w + i] = Math.round(grainAt(seed, (x0 + i + 0.5) * GRAIN_CELL_PT, (y0 + j + 0.5) * GRAIN_CELL_PT) * 255);
    }
  }
  const grid = new GrainGrid();
  grid.x0 = x0;
  grid.y0 = y0;
  grid.w = w;
  grid.h = h;
  grid.alphas = alphas;
  return grid;
}
