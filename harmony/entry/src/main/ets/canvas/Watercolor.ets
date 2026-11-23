// SPDX-License-Identifier: GPL-3.0-or-later

import { WatercolorPaint } from 'libinkstead_ohos.so';
import { grainSeed } from './PencilGrain';

// The watercolor brush (PEN-34, docs/spec/tools/watercolor.md): the core's ink::watercolor in
// ArkTS, for the in-memory stub and the renderer's own math. With the core, the app asks it for each
// stroke's paint and for the paper tile; the stub makes the same numbers here, with the same 32-bit
// integer steps, and Watercolor.test pins them to the core's reference values.

/** Wetness when a stroke has none: medium. */
export const DEFAULT_WETNESS: number = 0.5;
/** The paper tile's size in cells; it repeats across the page from its corner. */
export const TILE_SIZE: number = 64;
/** One tile cell on the paper, in pt (a tile is 48 pt). */
export const TILE_CELL_PT: number = 0.75;
/** At most this many pigment pools per stroke. */
export const MAX_STAMPS: number = 160;
/** The steps of Wetness in the pen's panel: Dry, Medium, Wet. */
export const WETNESS_STEPS: number[] = [0, 0.5, 1];
/** The see-through body of a watercolor stroke while the pen is down (the core's stroke opacity). */
export const WATERCOLOR_WET_OPACITY: number = 0.36;

/** lowbias32, as the pencil grain and the core. */
function mix(v: number): number {
  let x = v | 0;
  x ^= x >>> 16;
  x = Math.imul(x, 0x7feb352d);
  x ^= x >>> 15;
  x = Math.imul(x, 0x846ca68b | 0);
  x ^= x >>> 16;
  return x >>> 0;
}

function unit(h: number): number {
  return (h >>> 8) / 16777215;
}

/** The index of the wetness step nearest to `w`. */
export function wetnessStep(w: number, steps: number[]): number {
  let best = 0;
  for (let i = 1; i < steps.length; i++) {
    if (Math.abs(steps[i] - w) < Math.abs(steps[best] - w)) {
      best = i;
    }
  }
  return best;
}

/** A color lightened 45 % towards white for a dark page, as watercolor::paint_color. */
export function paintColor(color: string, darkPage: boolean): string {
  if (!darkPage) {
    return color;
  }
  const hex = color.startsWith('#') ? color.substring(1) : color;
  const byte = (i: number): number => {
    const v = parseInt(hex.substring(i, i + 2), 16);
    return Number.isNaN(v) ? 0 : v;
  };
  const mixed = (v: number): string => {
    const m = Math.round(v + (255 - v) * 0.45);
    return (m < 16 ? '0' : '') + m.toString(16).toUpperCase();
  };
  const a = hex.length >= 8 ? byte(6) : 255;
  const ah = (a < 16 ? '0' : '') + a.toString(16).toUpperCase();
  return `#${mixed(byte(0))}${mixed(byte(2))}${mixed(byte(4))}${ah}`;
}

function pointInPolygon(x: number, y: number, poly: number[]): boolean {
  let inside = false;
  const n = poly.length / 2;
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const xi = poly[i * 2];
    const yi = poly[i * 2 + 1];
    const xj = poly[j * 2];
    const yj = poly[j * 2 + 1];
    if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}

/**
 * Pigment pools inside the outline, as watercolor::stamps: about one per width² of area, at spots
 * picked by the stroke's id. x, y, radius, alpha per stamp.
 */
export function stamps(id: string, outline: number[], width: number, wet: number, extra: number): number[] {
  const poly: number[] = [];
  for (let i = 0; i + 1 < outline.length; i += 2) {
    if (Number.isFinite(outline[i]) && Number.isFinite(outline[i + 1])) {
      poly.push(outline[i], outline[i + 1]);
    }
  }
  const n = poly.length / 2;
  if (n < 3) {
    return [];
  }
  let minX = Number.MAX_VALUE;
  let minY = Number.MAX_VALUE;
  let maxX = -Number.MAX_VALUE;
  let maxY = -Number.MAX_VALUE;
  let area = 0;
  for (let i = 0; i < n; i++) {
    const x = poly[i * 2];
    const y = poly[i * 2 + 1];
    minX = Math.min(minX, x);
    minY = Math.min(minY, y);
    maxX = Math.max(maxX, x);
    maxY = Math.max(maxY, y);
    const k = (i + 1) % n;
    area += x * poly[k * 2 + 1] - poly[k * 2] * y;
  }
  area = Math.abs(area) / 2;
  const want = Math.max(1, Math.min(MAX_STAMPS, Math.round(area / (width * width))));
  const s = grainSeed(id);
  const out: number[] = [];
  let i = 0;
  // Up to four tries per stamp to land inside the outline.
  while (out.length < want * 4 && i < want * 4) {
    const hx = mix((s ^ mix(Math.imul(i, 0x9e3779b9 | 0))) >>> 0);
    const hy = mix((hx ^ 0x5bd1e995) >>> 0);
    const hr = mix((hy ^ 0x2545f491) >>> 0);
    const ha = mix((hr ^ 0x68e31da4) >>> 0);
    i++;
    const px = minX + unit(hx) * (maxX - minX);
    const py = minY + unit(hy) * (maxY - minY);
    if (!pointInPolygon(px, py, poly)) {
      continue;
    }
    const r = width * (0.15 + 0.25 * unit(hr));
    const a = (0.03 + 0.05 * unit(ha)) * (0.6 + 0.8 * wet) * extra;
    out.push(Math.fround(px), Math.fround(py), Math.fround(r), Math.fround(a));
  }
  return out;
}

/**
 * The paint of a watercolor stroke, as watercolor::paint: `color` '#RRGGBBAA', `width` pt, `wetness`
 * 0 to 1, the paper texture on or off, the filled `outline`, on a dark page or an e-ink screen.
 */
export function paintOf(color: string, width: number, wetness: number, texture: boolean, opacity: number,
  id: string, outline: number[], darkPage: boolean, eInk: boolean): WatercolorPaint {
  const w = Number.isFinite(wetness) ? Math.max(0, Math.min(1, wetness)) : DEFAULT_WETNESS;
  const wd = Math.max(0.5, width);
  const extra = Math.max(0, Math.min(1, opacity));
  const c = paintColor(color, darkPage);
  if (eInk) {
    // A flat tint: no edge, bleed, pools or texture.
    const flat: WatercolorPaint = { color: c, bodyAlpha: 0.45 * extra, edgeAlpha: 0, edgeWidthPt: 0, bleedPt: 0,
      bleedAlpha: 0, textureStrength: 0, stamps: [] };
    return flat;
  }
  // Wetter paint is paler, runs further and dries with a darker rim.
  const paint: WatercolorPaint = {
    color: c,
    bodyAlpha: (0.42 - 0.12 * w) * extra,
    edgeAlpha: (0.16 + 0.20 * w) * extra,
    edgeWidthPt: wd * (0.10 + 0.08 * w),
    bleedPt: wd * (0.04 + 0.16 * w),
    bleedAlpha: (0.10 + 0.10 * w) * extra,
    textureStrength: texture ? 0.35 : 0,
    stamps: stamps(id, outline, wd, w, extra)
  };
  return paint;
}

/**
 * The paper tile, as watercolor::tile: TILE_SIZE² values 0 to 255, row by row. Soft value noise on
 * an 8 × 8 lattice plus a fine grain, both wrapping at the tile's edge.
 */
export function tileLocal(): number[] {
  const lattice = 8;
  const step = TILE_SIZE / lattice;
  const at = (i: number, j: number): number => {
    const ii = i % lattice;
    const jj = j % lattice;
    return unit(mix((0x1f3a5c7e ^ mix((Math.imul(ii, 0x27d4eb2d) ^ mix((jj + 0x165667b1) >>> 0)) >>> 0)) >>> 0));
  };
  const smooth = (t: number): number => t * t * (3 - 2 * t);
  const out: number[] = [];
  for (let y = 0; y < TILE_SIZE; y++) {
    for (let x = 0; x < TILE_SIZE; x++) {
      const ci = Math.floor(x / step);
      const cj = Math.floor(y / step);
      const fx = smooth((x % step) / step);
      const fy = smooth((y % step) / step);
      const top = at(ci, cj) * (1 - fx) + at(ci + 1, cj) * fx;
      const bottom = at(ci, cj + 1) * (1 - fx) + at(ci + 1, cj + 1) * fx;
      const soft = top * (1 - fy) + bottom * fy;
      const fine = unit(mix((0x7a1ce3b5 ^ mix((x ^ mix((y ^ 0x3c6ef372) >>> 0)) >>> 0)) >>> 0));
      const v = 0.65 * soft + 0.35 * fine;
      out.push(Math.max(0, Math.min(255, Math.round(v * 255))));
    }
  }
  return out;
}

/** The tile's value (0 to 1) under the page point (x, y) pt. */
export function tileAt(tile: number[], xPt: number, yPt: number, cellPt: number): number {
  const n = TILE_SIZE;
  const cx = ((Math.floor(xPt / cellPt) % n) + n) % n;
  const cy = ((Math.floor(yPt / cellPt) % n) + n) % n;
  const v = tile[cy * n + cx];
  return (v === undefined ? 128 : v) / 255;
}

/** How the texture changes the paint's alpha at a tile value t (0 to 1). */
export function textureFactor(strength: number, t: number): number {
  return Math.max(0, 1 + strength * (t - 0.5) * 2);
}

/**
 * The paper texture over a rendered stroke (step 5): each pixel's alpha times textureFactor at the
 * page point under the pixel's center. `rgba` is the image, `w` × `h` pixels, `scale` pixels per pt,
 * its top left corner at page point (x0, y0).
 */
export function applyTexture(rgba: Uint8ClampedArray, w: number, h: number, x0: number, y0: number, scale: number,
  strength: number, tile: number[], cellPt: number): void {
  if (strength <= 0 || tile.length < TILE_SIZE * TILE_SIZE) {
    return;
  }
  const n = TILE_SIZE;
  // The factor per tile cell, once.
  const factors = new Float32Array(n * n);
  for (let k = 0; k < n * n; k++) {
    factors[k] = textureFactor(strength, tile[k] / 255);
  }
  for (let y = 0; y < h; y++) {
    const py = y0 + (y + 0.5) / scale;
    const cy = ((Math.floor(py / cellPt) % n) + n) % n;
    for (let x = 0; x < w; x++) {
      const i = (y * w + x) * 4 + 3;
      const a = rgba[i];
      if (a === 0) {
        continue;
      }
      const px = x0 + (x + 0.5) / scale;
      const cx = ((Math.floor(px / cellPt) % n) + n) % n;
      rgba[i] = Math.min(255, Math.round(a * factors[cy * n + cx]));
    }
  }
}

/** How far a stroke's paint reaches past its box: the bleed's blur, three times its radius. */
export function paintMargin(p: WatercolorPaint): number {
  return Math.max(p.bleedPt * 3, p.edgeWidthPt) + 1;
}
