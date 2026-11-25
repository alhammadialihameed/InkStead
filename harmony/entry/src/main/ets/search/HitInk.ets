// SPDX-License-Identifier: GPL-3.0-or-later

import { InkLibrary, RecognizedText, RecognizedWord, Rect, SourceHit, StrokeView } from 'libinkstead_ohos.so';
import { canvasColor } from '../editor/InkGeometry';
import { Ink } from '../design/Tokens';

/*
 * Ink in global search (flow 5, Search A1 and A4), as on Android: a handwriting hit shows the line
 * the found word is on, cut from its page, with the found words on the highlighter's yellow and
 * ringed in dark ink. Only where the core gave the words their own place on the page; a page
 * read as a whole has none, and the hit keeps its text.
 */

/** A word of a page's recognized text: where it sits, its line, and whether it has its own place. */
export class PlacedWord {
  rect: Rect = { x: 0, y: 0, width: 0, height: 0 };
  line: number = 0;
  placed: boolean = false;

  static of(w: RecognizedWord): PlacedWord {
    const p = new PlacedWord();
    p.rect = { x: Number(w.rect.x), y: Number(w.rect.y), width: Number(w.rect.width), height: Number(w.rect.height) };
    p.line = Number(w.line);
    p.placed = w.strokes.length > 0;
    return p;
  }
}

/** A piece of a page in pt: the area to draw and the found words in it. */
export class InkCrop {
  area: Rect = { x: 0, y: 0, width: 0, height: 0 };
  marks: Rect[] = [];
}

function same(a: Rect, b: Rect): boolean {
  return Math.abs(a.x - b.x) < 0.5 && Math.abs(a.y - b.y) < 0.5 && Math.abs(a.x + a.width - b.x - b.width) < 0.5 &&
    Math.abs(a.y + a.height - b.y - b.height) < 0.5;
}

function union(rects: Rect[]): Rect {
  let x0 = Number.MAX_VALUE;
  let y0 = Number.MAX_VALUE;
  let x1 = -Number.MAX_VALUE;
  let y1 = -Number.MAX_VALUE;
  for (const r of rects) {
    x0 = Math.min(x0, r.x);
    y0 = Math.min(y0, r.y);
    x1 = Math.max(x1, r.x + r.width);
    y1 = Math.max(y1, r.y + r.height);
  }
  const u: Rect = { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
  return u;
}

/**
 * The strip a handwriting hit shows: the line the first placed hit word is on, a little wider,
 * with every hit word on that line to box. Undefined when no hit word has a place. Pure.
 */
export function inkCropOf(words: PlacedWord[], boxes: Rect[], pad: number = 10): InkCrop | undefined {
  const hitWords: PlacedWord[] = [];
  for (const b of boxes) {
    const w = words.find((x: PlacedWord) => x.placed && same(x.rect, b));
    if (w !== undefined) {
      hitWords.push(w);
    }
  }
  if (hitWords.length === 0) {
    return undefined;
  }
  const first = hitWords.slice().sort((a: PlacedWord, b: PlacedWord) => (a.line - b.line) || (a.rect.x - b.rect.x))[0];
  const line = words.filter((w: PlacedWord) => w.placed && w.line === first.line).map((w: PlacedWord) => w.rect);
  const area = line.length > 0 ? union(line) : first.rect;
  const crop = new InkCrop();
  crop.area = { x: area.x - pad, y: area.y - pad, width: area.width + 2 * pad, height: area.height + 2 * pad };
  const marks: Rect[] = [];
  for (const w of hitWords) {
    if (w.line === first.line && !marks.some((m: Rect) => same(m, w.rect))) {
      marks.push(w.rect);
    }
  }
  crop.marks = marks.sort((a: Rect, b: Rect) => a.x - b.x);
  return crop;
}

/** What a handwriting hit draws: the crop and the outlines and colors of the ink in it. */
export class HitInkShape {
  crop: InkCrop = new InkCrop();
  outlines: number[][] = [];
  colors: string[] = [];
}

function overlaps(a: Rect, b: Rect): boolean {
  return a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;
}

const cache: Map<string, HitInkShape | null> = new Map<string, HitInkShape | null>();

/** Forgets the cuts, after the library changed. */
export function clearHitInk(): void {
  cache.clear();
}

/** The ink of a handwriting hit, or undefined where the core gave the words no place. */
export function hitInkOf(library: InkLibrary, hit: SourceHit): HitInkShape | undefined {
  const pageId = hit.pageId;
  if (hit.source !== 'handwriting' || pageId === undefined || pageId === null || hit.boxes.length === 0) {
    return undefined;
  }
  const key = `${hit.path}/${pageId}/${hit.boxes.map((b: Rect) => `${b.x},${b.y}`).join(';')}`;
  if (cache.has(key)) {
    return cache.get(key) ?? undefined;
  }
  let made: HitInkShape | null = null;
  try {
    const item = library.item(hit.path);
    const id = item.notebookId;
    if (id !== undefined && id !== null && item.encrypted !== true && item.locked !== true) {
      const page = library.openNotebook(id).openPage(pageId);
      const read: RecognizedText | null = page.recognizedText(true);
      const words = read === null ? [] : read.words.map((w: RecognizedWord) => PlacedWord.of(w));
      const crop = inkCropOf(words, hit.boxes);
      if (crop !== undefined) {
        const shape = new HitInkShape();
        shape.crop = crop;
        for (const s of page.strokes()) {
          if ((s.style.tool as string) === 'highlighter' || !overlaps(s.bbox, crop.area)) {
            continue;
          }
          shape.outlines.push(s.outline);
          shape.colors.push(canvasColor(s.style.color, 1));
        }
        made = shape;
      }
    }
  } catch (e) {
    made = null;
  }
  cache.set(key, made);
  return made ?? undefined;
}

/** The strip of ink with the found words on the highlighter's yellow, ringed in dark ink (A1). */
@Component
export struct HitInkView {
  shape: HitInkShape = new HitInkShape();
  label: string = '';
  ring: string = Ink.inkBlack;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  private ratio(): number {
    const a = this.shape.crop.area;
    return Math.max(1, Math.min(12, a.width / Math.max(1, a.height)));
  }

  build() {
    Canvas(this.ctx)
      .height(40)
      .width(Math.min(320, 40 * this.ratio()))
      .borderRadius(6)
      .backgroundColor('#FFFFFF') // ink-content: the handwriting is shown on white paper, as written
      .clip(true)
      .accessibilityText(this.label)
      .onReady(() => this.draw())
      .id('hitInk')
  }

  private draw(): void {
    const ctx = this.ctx;
    const a = this.shape.crop.area;
    const k = Math.min(ctx.width / Math.max(1, a.width), ctx.height / Math.max(1, a.height));
    const ox = (ctx.width - a.width * k) / 2;
    const oy = (ctx.height - a.height * k) / 2;
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    // The words first, so the ink stays on top of the yellow.
    ctx.fillStyle = 'rgba(255, 216, 77, 0.7)';
    for (const b of this.shape.crop.marks) {
      ctx.fillRect(ox + (b.x - 3 - a.x) * k, oy + (b.y - 3 - a.y) * k, (b.width + 6) * k, (b.height + 6) * k);
    }
    ctx.save();
    ctx.setTransform(k, 0, 0, k, ox - a.x * k, oy - a.y * k);
    for (let i = 0; i < this.shape.outlines.length; i++) {
      const o = this.shape.outlines[i];
      if (o.length < 6) {
        continue;
      }
      ctx.beginPath();
      ctx.moveTo(o[0], o[1]);
      for (let j = 2; j + 1 < o.length; j += 2) {
        ctx.lineTo(o[j], o[j + 1]);
      }
      ctx.closePath();
      ctx.fillStyle = this.shape.colors[i];
      ctx.fill();
    }
    ctx.restore();
    ctx.strokeStyle = this.ring;
    ctx.lineWidth = 1.5;
    for (const b of this.shape.crop.marks) {
      ctx.strokeRect(ox + (b.x - 3 - a.x) * k, oy + (b.y - 3 - a.y) * k, (b.width + 6) * k, (b.height + 6) * k);
    }
  }
}
