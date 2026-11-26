// SPDX-License-Identifier: GPL-3.0-or-later

import { ItemReplay, Rect, WatercolorPaint } from 'libinkstead_ohos.so';
import { ThemeColors } from '../design/Tokens';
import { inkDisplayColor, PagePaint } from '../editor/DarkPages';
import { canvasColor, INK_BLACK_CORE } from '../editor/InkGeometry';
import { ArtText, CanvasObject, LayerInfo, StrokeViewM4, TemplateArt } from './CanvasApi';
import {
  checkboxOf,
  connectorOf,
  DrawItem,
  frameName,
  Json,
  jNum,
  jStr,
  layerOpacity,
  linkCardOf,
  objectRect,
  parseJson,
  pictureOf,
  tableOf,
  TableModel,
  textStyleOf
} from './CanvasObjects';
import { drawMathObject } from '../math/MathModel';
import { drawStickyNote } from './StickyNote';
import { CatalogFonts } from './CatalogFonts';
import { drawVideoFrame } from './PageVideo';
import { layoutMarkdown, TextLine, TextRun } from './TextLayout';
import { tapeBandColor, TapeState } from './ToolsMath';
import { GRAIN_CELL_PT, grainGrid, GrainGrid } from './PencilGrain';
import { applyTexture, paintMargin, TILE_CELL_PT } from './Watercolor';

// Draws strokes and objects on the page's canvas (PEN-15 step 8, PAG-15 to PAG-21) and the
// computed planner templates (PAG-22). The page canvas sets up the page-to-view transform; all
// coordinates here are page pt. Images come through a callback, since decoding is the
// platform's job.

/** Draws an image src into a rectangle; false when it is not decoded (yet). */
export type ImageDrawer = (ctx: CanvasRenderingContext2D, src: string, x: number, y: number, w: number, h: number,
  crop: number[]) => boolean;

export class RenderEnv {
  paint: PagePaint;
  colors: ThemeColors;
  /** View scale (vp per pt), for hairlines. */
  scale: number = 1;
  layers: LayerInfo[] = [];
  paths: Map<string, Path2D> = new Map();
  /** The pencil's grain per stroke and color (pencil T3), drawn under the outline as a clip. */
  grains: Map<string, GrainImage> = new Map();
  hidden: Set<string> = new Set();
  /** Watercolor strokes drawn in their layers (PEN-34), by watercolorKey. */
  watercolors: Map<string, WatercolorImage> = new Map();
  /** The core's paint of a watercolor stroke; undefined draws the plain body. */
  watercolorPaint: (s: StrokeViewM4) => WatercolorPaint | undefined = () => undefined;
  watercolorTile: number[] = [];
  watercolorCellPt: number = TILE_CELL_PT;
  /** Pixels per pt the watercolor images are made at (watercolorDensity). */
  watercolorDensity: number = 2;
  /** The page and screen the paint is for ('dark', 'eink'), part of the cache key. */
  watercolorSurface: string = '';
  tape: TapeState = new TapeState();
  /** Replay visibility, opacity and highlight per item while playing (AUD-03). */
  replay: Map<string, ItemReplay> = new Map();
  /** Timestamped strokes, shown with a faint dotted underline while the panel is open. */
  stamped: Set<string> = new Set();
  drawImage: ImageDrawer = () => false;
  /** Text box being edited: drawn by the editor overlay instead. */
  editing: string = '';
  /** Labels for objects the app cannot show (unknown type), in the person's language. */
  unknownLabel: string = 'Update the app to see this';
  /** Alt text shown in a box while an image is not there. */
  loadingLabel: string = '';
  fontFamily: string = 'sans-serif';

  constructor(paint: PagePaint, colors: ThemeColors) {
    this.paint = paint;
    this.colors = colors;
  }

  hair(): number {
    return 1 / Math.max(0.01, this.scale);
  }
}

/** A stroke's grain cells in its color: one pixel per cell, drawn at the cells' place on the page. */
export class GrainImage {
  image: ImageBitmap;
  x: number;
  y: number;
  w: number;
  h: number;

  constructor(image: ImageBitmap, x: number, y: number, w: number, h: number) {
    this.image = image;
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }
}

/**
 * The pencil's grain (pencil T3, `docs/spec/tools/pencil.md`): the core's grain cells for the stroke,
 * each cell its color at the grain's opacity, made once per stroke and color. Undefined for a stroke
 * too big for a grain image; it is then filled plainly.
 */
function pencilGrain(s: StrokeViewM4, color: string, env: RenderEnv): GrainImage | undefined {
  const key = `${s.id}|${color}`;
  const hit = env.grains.get(key);
  if (hit !== undefined) {
    return hit;
  }
  const b = s.bbox;
  const grid: GrainGrid | undefined = grainGrid(s.id, b.x, b.y, b.width, b.height);
  if (grid === undefined) {
    return undefined;
  }
  // Canvas sizes are in vp; one pixel per cell.
  const wv = px2vp(grid.w);
  const hv = px2vp(grid.h);
  const off = new OffscreenCanvas(wv, hv);
  const o = off.getContext('2d');
  const data = o.createImageData(wv, hv);
  for (let k = 0; k < grid.alphas.length; k++) {
    data.data[k * 4 + 3] = grid.alphas[k];
  }
  o.putImageData(data, 0, 0);
  // The cells keep their alpha and take the stroke's color (and its opacity).
  o.globalCompositeOperation = 'source-in';
  o.fillStyle = color;
  o.fillRect(0, 0, wv, hv);
  const image = new GrainImage(off.transferToImageBitmap(), grid.x0 * GRAIN_CELL_PT, grid.y0 * GRAIN_CELL_PT,
    grid.w * GRAIN_CELL_PT, grid.h * GRAIN_CELL_PT);
  env.grains.set(key, image);
  return image;
}

export function outlinePath(outline: number[]): Path2D {
  const path = new Path2D();
  if (outline.length >= 2) {
    path.moveTo(outline[0], outline[1]);
    for (let i = 2; i + 1 < outline.length; i += 2) {
      path.lineTo(outline[i], outline[i + 1]);
    }
    path.closePath();
  }
  return path;
}

function polyline(ctx: CanvasRenderingContext2D, pts: number[]): void {
  ctx.beginPath();
  if (pts.length >= 2) {
    ctx.moveTo(pts[0], pts[1]);
    for (let i = 2; i + 1 < pts.length; i += 2) {
      ctx.lineTo(pts[i], pts[i + 1]);
    }
  }
}

/** Draws the items in order, with layer opacity and the replay state (AUD-03). */
export function drawItems(ctx: CanvasRenderingContext2D, items: DrawItem[], env: RenderEnv): void {
  for (const item of items) {
    const opacity = layerOpacity(env.layers, item.layer);
    if (opacity <= 0) {
      continue;
    }
    const s = item.stroke;
    const o = item.object;
    if (s !== undefined && !env.hidden.has(s.id)) {
      const rp = env.replay.get(s.id);
      if (rp !== undefined && !rp.visible) {
        continue;
      }
      ctx.globalAlpha = opacity * (rp === undefined ? 1 : rp.opacity);
      drawStroke(ctx, s, env);
    } else if (o !== undefined && !env.hidden.has(o.id) && o.id !== env.editing) {
      const rp = env.replay.get(o.id);
      if (rp !== undefined && !rp.visible) {
        continue;
      }
      ctx.globalAlpha = opacity * (rp === undefined ? 1 : rp.opacity);
      drawObject(ctx, o, env);
    }
  }
  ctx.globalAlpha = 1;
}

export function drawStroke(ctx: CanvasRenderingContext2D, s: StrokeViewM4, env: RenderEnv): void {
  const tool = s.style.tool as string;
  if (tool === 'tape') {
    drawTape(ctx, s, env);
    return;
  }
  const rp = env.replay.get(s.id);
  const fillColor = s.fillColor;
  if (fillColor !== undefined && fillColor !== null && s.fillOutline !== undefined && s.fillOutline.length >= 6) {
    ctx.fillStyle = inkDisplayColor(fillColor, 1, 'fill', env.paint, env.colors);
    ctx.fill(outlinePath(s.fillOutline));
  }
  let path = env.paths.get(s.id);
  if (path === undefined) {
    path = outlinePath(s.outline);
    env.paths.set(s.id, path);
  }
  const outline = rp !== undefined && rp.outline;
  const color = inkDisplayColor(s.style.color, s.opacity, tool, env.paint, env.colors);
  if (outline) {
    // Highlighter under text during replay: an outline, not a fill, so the text stays readable.
    ctx.strokeStyle = color;
    ctx.lineWidth = Math.max(env.hair(), s.style.width * 0.6);
    ctx.stroke(path);
  } else if (tool === 'pencil' && drawGrain(ctx, s, path, color, env)) {
    // Drawn with its grain.
  } else if (tool === 'watercolor' && drawWatercolor(ctx, s, env)) {
    // Drawn in the core's layers (PEN-34).
  } else {
    ctx.fillStyle = color;
    ctx.fill(path);
  }
  if (rp !== undefined && rp.highlight > 0) {
    // Follow mode: ink written recently lights up in the accent color, then fades (AUD-03).
    ctx.save();
    ctx.globalAlpha *= rp.highlight;
    if (tool === 'highlighter' || rp.outline) {
      ctx.strokeStyle = env.colors.accent;
      ctx.lineWidth = Math.max(env.hair(), s.style.width * 0.6);
      ctx.stroke(path);
    } else {
      ctx.fillStyle = env.colors.accent;
      ctx.fill(path);
    }
    ctx.restore();
  }
  if (env.stamped.has(s.id)) {
    drawStampedUnderline(ctx, s, env);
  }
}

/** A watercolor stroke drawn once in its layers (PEN-34): the image and where it sits on the page (pt). */
export class WatercolorImage {
  image: ImageBitmap;
  x: number;
  y: number;
  w: number;
  h: number;

  constructor(image: ImageBitmap, x: number, y: number, w: number, h: number) {
    this.image = image;
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }
}

/** At most this many pixels in one stroke's watercolor image; a bigger stroke is drawn coarser. */
const MAX_WATERCOLOR_PX = 4000000;

/**
 * The pixels per pt a watercolor image is made at for a view scale (vp per pt): the screen's
 * pixels, rounded up to a power of two so a zoom doesn't remake every stroke, at most 8.
 */
export function watercolorDensity(scaleVp: number, pxPerVp: number): number {
  const want = Math.max(1, scaleVp * pxPerVp);
  return Math.min(8, Math.pow(2, Math.ceil(Math.log2(want) - 1e-9)));
}

/** The cache key of a stroke's watercolor image: it changes when the stroke, its place or the page does. */
export function watercolorKey(s: StrokeViewM4, density: number, surface: string): string {
  const b = s.bbox;
  return `${s.id}|${s.style.color}|${Math.round(b.x * 10)},${Math.round(b.y * 10)},${Math.round(b.width * 10)},` +
    `${Math.round(b.height * 10)}|${density}|${surface}`;
}

/**
 * Keeps `value` under `key` (a watercolorKey) and drops the stroke's other images: a moved, scaled or
 * recolored stroke gets a new key, and its old image would stay in the cache for good.
 */
export function keepOnePerStroke<T>(cache: Map<string, T>, key: string, value: T): void {
  const prefix = key.substring(0, key.indexOf('|') + 1);
  const stale: string[] = [];
  cache.forEach((_: T, k: string) => {
    if (k !== key && k.startsWith(prefix)) {
      stale.push(k);
    }
  });
  for (const k of stale) {
    cache.delete(k);
  }
  cache.set(key, value);
}

/** 'rgba(r,g,b,a)' of a '#RRGGBBAA' color with its own alpha times `alpha`. */
function rgbaOf(hex: string, alpha: number): string {
  return canvasColor(hex, alpha);
}

/**
 * Draws one watercolor stroke from the core's paint (PEN-34 T2), in the core's order: the bleed,
 * outside the body only; the body, filled once; the rim, a band edgeWidthPt deep inside the outline,
 * blurred; the pigment pools; then the paper texture on the alpha of all of it. Made once per stroke
 * in its own image, so paint builds up between strokes but never within one.
 */
export function renderWatercolor(s: StrokeViewM4, p: WatercolorPaint, tile: number[], cellPt: number,
  density: number): WatercolorImage | undefined {
  if (s.outline.length < 6) {
    return undefined;
  }
  const m = paintMargin(p);
  const b = s.bbox;
  const x0 = b.x - m;
  const y0 = b.y - m;
  const wPt = b.width + 2 * m;
  const hPt = b.height + 2 * m;
  let k = density;
  while (k > 0.25 && wPt * k * hPt * k > MAX_WATERCOLOR_PX) {
    k /= 2;
  }
  const wPx = Math.max(1, Math.ceil(wPt * k));
  const hPx = Math.max(1, Math.ceil(hPt * k));
  // Canvas sizes and drawing are in vp; kv is vp per pt.
  const kv = px2vp(k);
  const off = new OffscreenCanvas(px2vp(wPx), px2vp(hPx));
  const o = off.getContext('2d');
  o.setTransform(kv, 0, 0, kv, -x0 * kv, -y0 * kv);
  const path = outlinePath(s.outline);
  const color = rgbaOf(p.color, 1);
  // 1. The bleed: the outline blurred, then cleared inside the body.
  if (p.bleedPt > 0 && p.bleedAlpha > 0) {
    o.save();
    o.filter = `blur(${referenceBlur(p.bleedPt * k)}px)`;
    o.globalAlpha = p.bleedAlpha;
    o.fillStyle = color;
    o.fill(path, 'nonzero');
    o.restore();
    o.save();
    o.globalCompositeOperation = 'destination-out';
    o.fillStyle = color;
    o.globalAlpha = 1;
    o.fill(path, 'nonzero');
    o.restore();
  }
  // 2. The body, once.
  o.save();
  o.globalAlpha = p.bodyAlpha;
  o.fillStyle = color;
  o.fill(path, 'nonzero');
  o.restore();
  // 3. The rim: the band edgeWidthPt deep inside the outline, blurred by half that, kept inside.
  if (p.edgeWidthPt > 0 && p.edgeAlpha > 0) {
    const band = new OffscreenCanvas(px2vp(wPx), px2vp(hPx));
    const bo = band.getContext('2d');
    bo.setTransform(kv, 0, 0, kv, -x0 * kv, -y0 * kv);
    bo.clip(path, 'nonzero');
    bo.strokeStyle = color;
    bo.lineWidth = p.edgeWidthPt * 2;
    bo.lineJoin = 'round';
    bo.stroke(path);
    const rim = band.transferToImageBitmap();
    o.save();
    o.clip(path, 'nonzero');
    o.filter = `blur(${referenceBlur(p.edgeWidthPt / 2 * k)}px)`;
    o.globalAlpha = p.edgeAlpha;
    o.drawImage(rim, x0, y0, wPx / k, hPx / k);
    o.restore();
  }
  // 4. Pools of pigment: soft discs, full in the middle and clear at the rim, inside the stroke.
  if (p.stamps.length >= 4) {
    o.save();
    o.clip(path, 'nonzero');
    for (let i = 0; i + 3 < p.stamps.length; i += 4) {
      const sx = p.stamps[i];
      const sy = p.stamps[i + 1];
      const r = p.stamps[i + 2];
      const a = p.stamps[i + 3];
      if (r <= 0 || a <= 0) {
        continue;
      }
      const g = o.createRadialGradient(sx, sy, 0, sx, sy, r);
      g.addColorStop(0, rgbaOf(p.color, a));
      g.addColorStop(1, rgbaOf(p.color, 0));
      o.fillStyle = g;
      o.beginPath();
      o.arc(sx, sy, r, 0, Math.PI * 2);
      o.fill();
    }
    o.restore();
  }
  // 5. The paper texture: the alpha of all of it times the tile, at the page point of each pixel.
  if (p.textureStrength > 0 && tile.length > 0) {
    o.setTransform(1, 0, 0, 1, 0, 0);
    const data = o.getImageData(0, 0, px2vp(wPx), px2vp(hPx));
    applyTexture(data.data, data.width, data.height, x0, y0, data.width / wPt, p.textureStrength, tile, cellPt);
    o.putImageData(data, 0, 0);
  }
  return new WatercolorImage(off.transferToImageBitmap(), x0, y0, wPx / k, hPx / k);
}

/**
 * The canvas blur (a Gaussian's standard deviation, px) that matches the core's reference blur of
 * `sigmaPx`: three box blurs of radius r = round(sigma * √3), whose spread is √(r (r + 1)).
 */
export function referenceBlur(sigmaPx: number): number {
  if (sigmaPx < 0.5) {
    return 0;
  }
  const r = Math.max(1, Math.round(sigmaPx * Math.sqrt(3)));
  return Math.sqrt(r * (r + 1));
}

/** A watercolor stroke from its cached image, made at pen-up from the core's paint (PEN-34). */
function drawWatercolor(ctx: CanvasRenderingContext2D, s: StrokeViewM4, env: RenderEnv): boolean {
  const key = watercolorKey(s, env.watercolorDensity, env.watercolorSurface);
  let img = env.watercolors.get(key);
  if (img === undefined) {
    const paint = env.watercolorPaint(s);
    if (paint === undefined) {
      return false;
    }
    img = renderWatercolor(s, paint, env.watercolorTile, env.watercolorCellPt, env.watercolorDensity);
    if (img === undefined) {
      return false;
    }
    keepOnePerStroke(env.watercolors, key, img);
  }
  ctx.drawImage(img.image, img.x, img.y, img.w, img.h);
  return true;
}

/** A pencil stroke: its grain cells, clipped to the outline (nonzero, as the outline is filled). */
function drawGrain(ctx: CanvasRenderingContext2D, s: StrokeViewM4, path: Path2D, color: string, env: RenderEnv): boolean {
  const grain = pencilGrain(s, color, env);
  if (grain === undefined) {
    return false;
  }
  ctx.save();
  ctx.clip(path, 'nonzero');
  // Sharp cells at every zoom, as on paper.
  ctx.imageSmoothingEnabled = false;
  ctx.drawImage(grain.image, grain.x, grain.y, grain.w, grain.h);
  ctx.restore();
  return true;
}

/** A faint dotted underline under a timestamped stroke, while the audio panel is open (AUD-02). */
function drawStampedUnderline(ctx: CanvasRenderingContext2D, s: StrokeViewM4, env: RenderEnv): void {
  const b = s.bbox;
  const y = b.y + b.height + 2;
  ctx.save();
  ctx.strokeStyle = env.colors.outlineStrong;
  ctx.lineWidth = env.hair();
  ctx.setLineDash([2 * env.hair(), 2 * env.hair()]);
  ctx.beginPath();
  ctx.moveTo(b.x, y);
  ctx.lineTo(b.x + b.width, y);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.restore();
}

/** Tape (PEN-22): the strip with its pattern; an open tape shows only a faint outline. */
export function drawTape(ctx: CanvasRenderingContext2D, s: StrokeViewM4, env: RenderEnv): void {
  let path = env.paths.get(s.id);
  if (path === undefined) {
    path = outlinePath(s.outline);
    env.paths.set(s.id, path);
  }
  const base = canvasColor(s.style.color, 1);
  if (env.tape.isOpen(s.id)) {
    ctx.save();
    ctx.globalAlpha = ctx.globalAlpha * 0.25;
    ctx.fillStyle = base;
    ctx.fill(path);
    ctx.restore();
    ctx.save();
    ctx.strokeStyle = base;
    ctx.lineWidth = env.hair();
    ctx.setLineDash([4 * env.hair(), 3 * env.hair()]);
    ctx.stroke(path);
    ctx.restore();
    return;
  }
  ctx.fillStyle = base;
  ctx.fill(path);
  const pattern = s.pattern === undefined || s.pattern === null ? 'solid' : s.pattern;
  if (pattern === 'solid') {
    return;
  }
  const b = s.bbox;
  const band = canvasColor(tapeBandColor(s.style.color), 1);
  const pad = s.style.width;
  ctx.save();
  ctx.clip(path);
  ctx.fillStyle = band;
  ctx.strokeStyle = band;
  const x0 = b.x - pad;
  const y0 = b.y - pad;
  const x1 = b.x + b.width + pad;
  const y1 = b.y + b.height + pad;
  if (pattern === 'stripes' || pattern === 'washi') {
    // 45 degree bands, 6 pt wide (flow 6 prototype).
    ctx.lineWidth = 6;
    ctx.beginPath();
    for (let d = -(y1 - y0); d < x1 - x0; d += 12) {
      ctx.moveTo(x0 + d, y1);
      ctx.lineTo(x0 + d + (y1 - y0), y0);
    }
    ctx.stroke();
  }
  if (pattern === 'dots' || pattern === 'washi') {
    for (let y = y0; y < y1; y += 8) {
      ctx.beginPath();
      for (let x = x0 + ((y - y0) / 8 % 2) * 4; x < x1; x += 8) {
        ctx.moveTo(x + 1.6, y);
        ctx.arc(x, y, 1.6, 0, Math.PI * 2);
      }
      ctx.fill();
    }
  }
  if (pattern === 'checks') {
    for (let y = y0; y < y1; y += 12) {
      for (let x = x0 + (((y - y0) / 12) % 2) * 6; x < x1; x += 12) {
        ctx.fillRect(x, y, 6, 6);
      }
    }
  }
  ctx.restore();
}

/** Rotates the context about the object's center for its `rot`. */
/** withRotation for a drawing that says whether it drew anything. */
function withRotationDone(ctx: CanvasRenderingContext2D, o: CanvasObject, r: Rect, draw: () => boolean): boolean {
  let done = false;
  withRotation(ctx, o, r, () => {
    done = draw();
  });
  return done;
}

function withRotation(ctx: CanvasRenderingContext2D, o: CanvasObject, r: Rect, draw: () => void): void {
  if (Math.abs(o.rot) < 0.01) {
    draw();
    return;
  }
  ctx.save();
  const cx = r.x + r.width / 2;
  const cy = r.y + r.height / 2;
  ctx.translate(cx, cy);
  ctx.rotate(o.rot * Math.PI / 180);
  ctx.translate(-cx, -cy);
  draw();
  ctx.restore();
}

/** A fill within lines (PEN-32): its rings from the core, nonzero, in its color and opacity, under the ink. */
function drawFill(ctx: CanvasRenderingContext2D, o: CanvasObject, json: Json): void {
  const path = new Path2D();
  let start = true;
  for (let i = 0; i + 1 < o.path.length; i += 2) {
    const x = o.path[i];
    const y = o.path[i + 1];
    if (isNaN(x) || isNaN(y)) {
      path.closePath();
      start = true;
    } else if (start) {
      path.moveTo(x, y);
      start = false;
    } else {
      path.lineTo(x, y);
    }
  }
  path.closePath();
  const color = jStr(json, 'color', '#FFD633').substring(0, 7); // ink-content: a sticky note's default yellow, part of the page
  ctx.save();
  ctx.globalAlpha = Math.max(0, Math.min(1, jNum(json, 'opacity', 0.6)));
  ctx.fillStyle = color;
  ctx.fill(path, 'nonzero');
  ctx.restore();
}

export function drawObject(ctx: CanvasRenderingContext2D, o: CanvasObject, env: RenderEnv): void {
  const json = parseJson(o.json);
  if (jStr(json, 'type', '') === 'fill') {
    drawFill(ctx, o, json);
    return;
  }
  const r = objectRect(o);
  switch (o.kind) {
    case 'text':
      withRotation(ctx, o, r, () => drawTextBox(ctx, o, json, env));
      break;
    case 'table':
      withRotation(ctx, o, r, () => drawTable(ctx, o, tableOf(json), env));
      break;
    case 'image':
    case 'sticker':
      withRotation(ctx, o, r, () => drawPicture(ctx, o, json, env));
      break;
    case 'link':
      drawLinkArea(ctx, r, env);
      break;
    case 'linkcard':
      withRotation(ctx, o, r, () => drawLinkCard(ctx, r, json, env));
      break;
    case 'frame':
      drawFrame(ctx, r, frameName(json), env);
      break;
    case 'connector':
      drawConnector(ctx, o, json, env);
      break;
    case 'checkbox':
      withRotation(ctx, o, r, () => drawCheckbox(ctx, r, checkboxOf(json).checked, env));
      break;
    default:
      // Formulas and graphs (M5) come from the canvas API as unknown kinds.
      if (!drawMathObject(ctx, json, r.x, r.y, r.width, r.height,
        inkDisplayColor(INK_BLACK_CORE, 1, 'text', env.paint, env.colors), env.hair()) &&
        !withRotationDone(ctx, o, r, () => drawStickyNote(ctx, o, env.hair(), env.editing, env.fontFamily)) &&
        !withRotationDone(ctx, o, r, () => drawVideoFrame(ctx, o, (src: string, x: number, y: number, w: number,
          h: number) => env.drawImage(ctx, src, x, y, w, h, [])))) {
        drawUnknown(ctx, r, env);
      }
      break;
  }
  if (o.link !== undefined && o.link !== null && o.link.length > 0 && o.kind !== 'link') {
    drawLinkBadge(ctx, r.x + r.width, r.y, env);
  }
  if (o.locked) {
    drawLockBadge(ctx, r.x + r.width, r.y + r.height, env);
  }
}

function fontOf(size: number, bold: boolean, italic: boolean, code: boolean, family: string): string {
  return `${italic ? 'italic ' : ''}${bold ? 'bold ' : ''}${size}px ${code ? 'monospace' : family}`;
}

/** The family name for a text box font id (PAG-15, Q-UI-7). Unknown fonts fall back to System. */
export function fontFamilyFor(font: string, fallback: string): string {
  switch (font) {
    case 'serif':
    case 'inkstead':
      return 'InksteadText';
    case 'mono':
    case 'monospace':
      return 'monospace';
    case 'caveat':
    case 'handwriting':
      return 'Caveat';
    case 'naskh':
      return 'NotoNaskhArabic';
    case 'arabic-sans':
    case 'sans-arabic':
      return 'NotoSansArabic';
    default:
      // A font the library keeps from the catalog (UI-27), registered under its family id.
      return CatalogFonts.isRegistered(font) ? font : fallback;
  }
}

/** Measures with the context's font. */
export function measurer(ctx: CanvasRenderingContext2D, family: string): (text: string, size: number, bold: boolean,
  code: boolean) => number {
  return (text: string, size: number, bold: boolean, code: boolean): number => {
    ctx.font = fontOf(size, bold, false, code, family);
    return ctx.measureText(text).width;
  };
}

/** Lays out and draws Markdown text in a box; returns the height used. */
export function drawMarkdown(ctx: CanvasRenderingContext2D, md: string, x: number, y: number, width: number,
  size: number, color: string, align: string, family: string, linkColor: string): number {
  const layout = layoutMarkdown(md, width, size, measurer(ctx, family));
  ctx.textBaseline = 'alphabetic';
  for (const line of layout.lines) {
    drawLine(ctx, line, x, y, width > 0 ? width : layout.width, color, align, family, linkColor);
  }
  return layout.height;
}

function drawLine(ctx: CanvasRenderingContext2D, line: TextLine, x: number, y: number, width: number, color: string,
  align: string, family: string, linkColor: string): void {
  const avail = width - line.indent;
  let start: number;
  if (align === 'center') {
    start = line.indent + (avail - line.width) / 2;
  } else if ((align === 'end') !== line.rtl) {
    start = width - line.width - (line.rtl ? line.indent : 0);
  } else {
    start = line.rtl ? width - line.indent - line.width : line.indent;
  }
  if (line.rtl && align !== 'center' && align !== 'end') {
    start = width - line.indent - line.width;
  }
  const by = y + line.y;
  if (line.marker.length > 0) {
    ctx.fillStyle = color;
    ctx.font = fontOf(line.size, false, false, false, family);
    const mx = line.rtl ? x + width - line.indent + line.size * 0.3 : x + line.indent - line.size * 1.3;
    ctx.fillText(line.marker, mx, by);
  }
  // Runs go left to right in visual order; for an RTL paragraph they are reversed.
  const runs: TextRun[] = line.rtl ? line.runs.slice().reverse() : line.runs;
  let cx = x + start;
  for (const run of runs) {
    ctx.font = fontOf(line.size, line.bold || run.bold, run.italic, run.code, family);
    ctx.fillStyle = run.link ? linkColor : color;
    ctx.fillText(run.text, cx, by);
    const w = ctx.measureText(run.text).width;
    if (run.strike || run.link) {
      ctx.strokeStyle = ctx.fillStyle;
      ctx.lineWidth = Math.max(0.6, line.size / 16);
      ctx.beginPath();
      const ly = run.strike ? by - line.size * 0.3 : by + line.size * 0.12;
      ctx.moveTo(cx, ly);
      ctx.lineTo(cx + w, ly);
      ctx.stroke();
    }
    cx += w;
  }
}

/** Height of a growing text box once laid out (h < 0). */
export function textBoxHeight(ctx: CanvasRenderingContext2D, o: CanvasObject, family: string): number {
  const json = parseJson(o.json);
  const style = textStyleOf(json);
  const layout = layoutMarkdown(jStr(json, 'md', ''), o.w, style.size, measurer(ctx, fontFamilyFor(style.font,
    family)));
  return Math.max(style.size * 1.6, layout.height + 8);
}

function drawTextBox(ctx: CanvasRenderingContext2D, o: CanvasObject, json: Json, env: RenderEnv): void {
  const style = textStyleOf(json);
  const family = fontFamilyFor(style.font, env.fontFamily);
  const md = jStr(json, 'md', '');
  const h = o.h < 0 ? textBoxHeight(ctx, o, env.fontFamily) : o.h;
  if (style.bg.length > 0) {
    ctx.fillStyle = canvasColor(style.bg, 1);
    ctx.fillRect(o.x, o.y, o.w, h);
  }
  if (style.border.length > 0) {
    ctx.strokeStyle = canvasColor(style.border, 1);
    ctx.lineWidth = Math.max(env.hair(), 0.8);
    ctx.strokeRect(o.x, o.y, o.w, h);
  }
  const color = inkDisplayColor(style.color, 1, 'text', env.paint, env.colors);
  if (md.trim().length === 0) {
    // An empty box shows a faint frame so it can be found.
    ctx.strokeStyle = env.colors.outline;
    ctx.lineWidth = env.hair();
    ctx.setLineDash([3 * env.hair(), 3 * env.hair()]);
    ctx.strokeRect(o.x, o.y, Math.max(o.w, 40), h);
    ctx.setLineDash([]);
    return;
  }
  drawMarkdown(ctx, md, o.x + 4, o.y + 2, Math.max(8, o.w - 8), style.size, color, style.align, family,
    env.colors.accent);
}

export function drawTable(ctx: CanvasRenderingContext2D, o: CanvasObject, t: TableModel, env: RenderEnv): void {
  const line = env.colors.outlineStrong;
  const hair = Math.max(env.hair(), 0.6);
  let y = o.y;
  for (let r = 0; r < t.rows.length; r++) {
    const row = t.rows[r];
    for (let c = 0; c < t.cols.length; c++) {
      const x = o.x + t.colX(c);
      const key = t.cellKey(r, c);
      const bg = t.cellBg.get(key);
      if (bg !== undefined) {
        ctx.fillStyle = canvasColor(bg, 1);
        ctx.fillRect(x, y, t.cols[c].w, row.h);
      } else if (row.header) {
        ctx.fillStyle = env.colors.surfaceSunken;
        ctx.fillRect(x, y, t.cols[c].w, row.h);
      } else if (t.alternate && r % 2 === 0) {
        ctx.fillStyle = env.colors.surface;
        ctx.fillRect(x, y, t.cols[c].w, row.h);
      }
      const md = t.cells.get(key) ?? '';
      if (md.length > 0) {
        ctx.save();
        ctx.beginPath();
        ctx.rect(x, y, t.cols[c].w, row.h);
        ctx.clip();
        drawMarkdown(ctx, row.header ? `**${md}**` : md, x + 4, y + 2, t.cols[c].w - 8, 12,
          inkDisplayColor(INK_BLACK_CORE, 1, 'text', env.paint, env.colors), t.rtl ? 'end' : 'start', env.fontFamily,
          env.colors.accent);
        ctx.restore();
      }
    }
    y += row.h;
  }
  ctx.strokeStyle = line;
  ctx.lineWidth = hair;
  const w = t.width();
  const h = t.height();
  if (t.borders !== 'none') {
    ctx.beginPath();
    let ry = o.y;
    for (let r = 0; r <= t.rows.length; r++) {
      ctx.moveTo(o.x, ry);
      ctx.lineTo(o.x + w, ry);
      ry += r < t.rows.length ? t.rows[r].h : 0;
    }
    if (t.borders === 'all') {
      for (const e of t.colEdges()) {
        const x = t.rtl ? o.x + w - e : o.x + e;
        ctx.moveTo(x, o.y);
        ctx.lineTo(x, o.y + h);
      }
    }
    ctx.stroke();
  }
}

function drawPicture(ctx: CanvasRenderingContext2D, o: CanvasObject, json: Json, env: RenderEnv): void {
  const p = pictureOf(json);
  const r = objectRect(o);
  ctx.save();
  ctx.globalAlpha = ctx.globalAlpha * p.opacity;
  if (p.radius > 0) {
    roundRect(ctx, r.x, r.y, r.width, r.height, p.radius);
    ctx.clip();
  }
  if (p.flip || p.flipV) {
    ctx.translate(p.flip ? 2 * r.x + r.width : 0, p.flipV ? 2 * r.y + r.height : 0);
    ctx.scale(p.flip ? -1 : 1, p.flipV ? -1 : 1);
  }
  const drawn = p.src.length > 0 && env.drawImage(ctx, p.src, r.x, r.y, r.width, r.height, p.crop);
  ctx.restore();
  if (!drawn) {
    // PAG-17: a gray box while the image is not here (yet).
    ctx.fillStyle = env.colors.surfaceSunken;
    ctx.fillRect(r.x, r.y, r.width, r.height);
    ctx.strokeStyle = env.colors.outline;
    ctx.lineWidth = env.hair();
    ctx.strokeRect(r.x, r.y, r.width, r.height);
    const label = p.alt.length > 0 ? p.alt : env.loadingLabel;
    if (label.length > 0 && r.width > 40) {
      ctx.fillStyle = env.colors.onSurfaceMuted;
      ctx.font = `${Math.min(12, r.height / 3)}px ${env.fontFamily}`;
      ctx.textAlign = 'center';
      ctx.fillText(label, r.x + r.width / 2, r.y + r.height / 2 + 4, r.width - 8);
      ctx.textAlign = 'left';
    }
  }
  if (p.border.length > 0) {
    ctx.strokeStyle = canvasColor(p.border, 1);
    ctx.lineWidth = Math.max(env.hair(), 1);
    if (p.radius > 0) {
      roundRect(ctx, r.x, r.y, r.width, r.height, p.radius);
      ctx.stroke();
    } else {
      ctx.strokeRect(r.x, r.y, r.width, r.height);
    }
  }
}

function roundRect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, radius: number): void {
  const rad = Math.min(radius, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + rad, y);
  ctx.arcTo(x + w, y, x + w, y + h, rad);
  ctx.arcTo(x + w, y + h, x, y + h, rad);
  ctx.arcTo(x, y + h, x, y, rad);
  ctx.arcTo(x, y, x + w, y, rad);
  ctx.closePath();
}

/** PAG-12: linked content gets a light blue background and a small link icon. */
function drawLinkArea(ctx: CanvasRenderingContext2D, r: Rect, env: RenderEnv): void {
  ctx.fillStyle = 'rgba(63,167,224,0.12)';
  roundRect(ctx, r.x, r.y, r.width, r.height, 4);
  ctx.fill();
  drawLinkBadge(ctx, r.x + r.width, r.y, env);
}

function drawLinkBadge(ctx: CanvasRenderingContext2D, x: number, y: number, env: RenderEnv): void {
  const s = 10 * env.hair();
  ctx.save();
  ctx.fillStyle = env.colors.accent;
  ctx.beginPath();
  ctx.arc(x, y, s, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = env.colors.onAccent;
  ctx.lineWidth = 1.6 * env.hair();
  ctx.beginPath();
  ctx.arc(x - s * 0.25, y + s * 0.25, s * 0.32, Math.PI * 0.25, Math.PI * 1.25);
  ctx.moveTo(x - s * 0.1, y + s * 0.1);
  ctx.lineTo(x + s * 0.1, y - s * 0.1);
  ctx.arc(x + s * 0.25, y - s * 0.25, s * 0.32, Math.PI * 1.25, Math.PI * 2.25);
  ctx.stroke();
  ctx.restore();
}

/** PAG-20: a small lock on locked objects. */
export function drawLockBadge(ctx: CanvasRenderingContext2D, x: number, y: number, env: RenderEnv): void {
  const s = 8 * env.hair();
  ctx.save();
  ctx.fillStyle = env.colors.surfaceRaised;
  ctx.strokeStyle = env.colors.outlineStrong;
  ctx.lineWidth = 1.2 * env.hair();
  ctx.beginPath();
  ctx.arc(x, y, s * 1.4, 0, Math.PI * 2);
  ctx.fill();
  ctx.stroke();
  ctx.fillStyle = env.colors.onSurfaceMuted;
  ctx.fillRect(x - s * 0.6, y - s * 0.1, s * 1.2, s * 0.8);
  ctx.beginPath();
  ctx.arc(x, y - s * 0.1, s * 0.4, Math.PI, 0);
  ctx.stroke();
  ctx.restore();
}

function drawLinkCard(ctx: CanvasRenderingContext2D, r: Rect, json: Json, env: RenderEnv): void {
  const card = linkCardOf(json);
  ctx.fillStyle = env.colors.surfaceRaised;
  roundRect(ctx, r.x, r.y, r.width, r.height, 8);
  ctx.fill();
  ctx.strokeStyle = env.colors.outline;
  ctx.lineWidth = Math.max(env.hair(), 0.6);
  ctx.stroke();
  ctx.fillStyle = env.colors.onSurface;
  ctx.font = `bold 12px ${env.fontFamily}`;
  ctx.fillText(card.title.length > 0 ? card.title : card.url, r.x + 10, r.y + 20, r.width - 20);
  ctx.fillStyle = env.colors.accent;
  ctx.font = `11px ${env.fontFamily}`;
  ctx.fillText(card.url, r.x + 10, r.y + 38, r.width - 20);
}

function drawFrame(ctx: CanvasRenderingContext2D, r: Rect, name: string, env: RenderEnv): void {
  ctx.strokeStyle = env.colors.outlineStrong;
  ctx.lineWidth = 1.2 * env.hair();
  ctx.setLineDash([6 * env.hair(), 4 * env.hair()]);
  ctx.strokeRect(r.x, r.y, r.width, r.height);
  ctx.setLineDash([]);
  if (name.length > 0) {
    ctx.fillStyle = env.colors.onSurfaceMuted;
    ctx.font = `${13 * env.hair()}px ${env.fontFamily}`;
    ctx.fillText(name, r.x, r.y - 6 * env.hair());
  }
}

function arrowHead(ctx: CanvasRenderingContext2D, x: number, y: number, fromX: number, fromY: number, size: number): void {
  const a = Math.atan2(y - fromY, x - fromX);
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(x - size * Math.cos(a - 0.45), y - size * Math.sin(a - 0.45));
  ctx.lineTo(x - size * Math.cos(a + 0.45), y - size * Math.sin(a + 0.45));
  ctx.closePath();
  ctx.fill();
}

export function drawConnector(ctx: CanvasRenderingContext2D, o: CanvasObject, json: Json, env: RenderEnv): void {
  const c = connectorOf(json);
  const p = o.path;
  if (p.length < 4) {
    return;
  }
  const color = inkDisplayColor(c.color, 1, 'ballpoint', env.paint, env.colors);
  ctx.strokeStyle = color;
  ctx.fillStyle = color;
  ctx.lineWidth = c.width;
  ctx.lineJoin = 'round';
  ctx.lineCap = 'round';
  polyline(ctx, p);
  ctx.stroke();
  const n = p.length;
  const head = Math.max(6, c.width * 4);
  if (c.heads === 'end' || c.heads === 'both') {
    arrowHead(ctx, p[n - 2], p[n - 1], p[n - 4], p[n - 3], head);
  }
  if (c.heads === 'start' || c.heads === 'both') {
    arrowHead(ctx, p[0], p[1], p[2], p[3], head);
  }
  if (c.label.length > 0) {
    // The label sits at the middle of the line (PAG-21 step 4).
    const mid = midpointOf(p);
    ctx.font = `12px ${env.fontFamily}`;
    const w = ctx.measureText(c.label).width + 8;
    ctx.fillStyle = env.paint.page;
    ctx.fillRect(mid[0] - w / 2, mid[1] - 9, w, 18);
    ctx.fillStyle = color;
    ctx.textAlign = 'center';
    ctx.fillText(c.label, mid[0], mid[1] + 4);
    ctx.textAlign = 'left';
  }
}

/** The point halfway along a polyline. */
export function midpointOf(p: number[]): number[] {
  let total = 0;
  for (let i = 2; i + 1 < p.length; i += 2) {
    total += Math.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1]);
  }
  let left = total / 2;
  for (let i = 2; i + 1 < p.length; i += 2) {
    const seg = Math.hypot(p[i] - p[i - 2], p[i + 1] - p[i - 1]);
    if (seg >= left && seg > 0) {
      const t = left / seg;
      return [p[i - 2] + (p[i] - p[i - 2]) * t, p[i - 1] + (p[i + 1] - p[i - 1]) * t];
    }
    left -= seg;
  }
  return [p[0], p[1]];
}

function drawCheckbox(ctx: CanvasRenderingContext2D, r: Rect, checked: boolean, env: RenderEnv): void {
  const s = Math.min(r.width, r.height);
  const ink = inkDisplayColor(INK_BLACK_CORE, 1, 'ballpoint', env.paint, env.colors);
  ctx.strokeStyle = ink;
  ctx.lineWidth = Math.max(1, s / 12);
  roundRect(ctx, r.x, r.y, s, s, s * 0.18);
  ctx.stroke();
  if (checked) {
    ctx.lineWidth = Math.max(1.4, s / 8);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.beginPath();
    ctx.moveTo(r.x + s * 0.22, r.y + s * 0.52);
    ctx.lineTo(r.x + s * 0.42, r.y + s * 0.72);
    ctx.lineTo(r.x + s * 0.8, r.y + s * 0.28);
    ctx.stroke();
  }
}

/** PAG-19: an unknown object is a gray box with "Update the app to see this". */
function drawUnknown(ctx: CanvasRenderingContext2D, r: Rect, env: RenderEnv): void {
  ctx.fillStyle = env.colors.surfaceSunken;
  ctx.fillRect(r.x, r.y, Math.max(r.width, 40), Math.max(r.height, 24));
  ctx.fillStyle = env.colors.onSurfaceMuted;
  ctx.font = `11px ${env.fontFamily}`;
  ctx.fillText(env.unknownLabel, r.x + 6, r.y + 16, Math.max(r.width, 40) - 12);
}

/** A computed planner template (PAG-22): paths, then texts. */
export function drawTemplateArt(ctx: CanvasRenderingContext2D, art: TemplateArt, env: RenderEnv,
  family: string): void {
  for (const p of art.paths) {
    const color = inkDisplayColor(p.color, 1, p.fill ? 'fill' : 'template', env.paint, env.colors);
    if (p.fill) {
      ctx.fillStyle = color;
      ctx.fill(outlinePath(p.outline));
    } else {
      ctx.strokeStyle = color;
      ctx.lineWidth = Math.max(env.hair(), 0.6);
      ctx.stroke(outlinePath(p.outline));
    }
  }
  for (const t of art.texts) {
    drawArtText(ctx, t, env, family);
  }
}

function drawArtText(ctx: CanvasRenderingContext2D, t: ArtText, env: RenderEnv, family: string): void {
  ctx.font = `${t.weight >= 600 ? 'bold ' : ''}${t.size}px ${family}`;
  ctx.fillStyle = inkDisplayColor(INK_BLACK_CORE, 1, 'text', env.paint, env.colors);
  const align = t.align === 'center' ? 'center' : ((t.align === 'end') !== t.rtl ? 'right' : 'left');
  ctx.textAlign = align;
  ctx.fillText(t.text, t.x, t.y);
  ctx.textAlign = 'left';
}

/** A light box per calendar event in a day slot (PAG-22 step 3); never stored. */
export function drawEventChip(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, title: string,
  env: RenderEnv): void {
  ctx.fillStyle = 'rgba(0,104,122,0.12)';
  roundRect(ctx, x, y, w, 16, 4);
  ctx.fill();
  ctx.fillStyle = env.colors.accent;
  ctx.font = `10px ${env.fontFamily}`;
  ctx.fillText(title, x + 4, y + 11.5, w - 8);
}
