// SPDX-License-Identifier: GPL-3.0-or-later

// PDF Kit calls whose exact names could not be checked against the SDK when this was written
// (no compiler or device was available). They live in this plain TypeScript file and reach the
// objects through `any`, so a name that differs in the SDK fails softly at run time (the caller
// gets an empty result and falls back) instead of breaking the ArkTS build. PdfKitEngine.ets
// passes the pdfService objects in as Object. Check these on the Mac (harmony/README.md, M3).

/* eslint-disable @typescript-eslint/no-explicit-any */

export interface PkRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface PkRun {
  text: string;
  rects: PkRect[];
}

function call(target: any, name: string, args: any[]): any {
  if (target === undefined || target === null || typeof target[name] !== 'function') {
    return undefined;
  }
  return target[name].apply(target, args);
}

function num(value: any): number {
  const n = Number(value);
  return Number.isFinite(n) ? n : 0;
}

/** [width, height] of a PdfPage in points, [0, 0] when unknown. */
export function pkPageSize(page: Object): number[] {
  const p = page as any;
  const w = num(call(p, 'getWidth', []));
  const h = num(call(p, 'getHeight', []));
  return [w, h];
}

/**
 * A PixelMap of the whole page, `scale` pixels per point when the SDK has a custom-size
 * render, else at the size getPagePixelMap() picks. undefined when neither exists.
 */
export function pkPagePixelMap(page: Object, scale: number): Object | undefined {
  const p = page as any;
  const size = pkPageSize(page);
  try {
    if (size[0] > 0 && typeof p.getCustomPagePixelMap === 'function') {
      const matrix: any = {
        x: 0,
        y: 0,
        width: Math.round(size[0] * scale),
        height: Math.round(size[1] * scale),
        rotate: 0
      };
      const map = p.getCustomPagePixelMap(matrix, false, false);
      if (map !== undefined && map !== null) {
        return map as Object;
      }
    }
  } catch (e) {
    // Fall through to the default size.
  }
  try {
    const map = call(p, 'getPagePixelMap', []);
    return map === undefined || map === null ? undefined : map as Object;
  } catch (e) {
    return undefined;
  }
}

/**
 * Text lines of a page from its text objects, top-left origin. PDF Kit reports positions in PDF
 * user space (origin bottom left), so y is flipped with the page height. Empty when the SDK has
 * no text objects API.
 */
export function pkPageText(page: Object): PkRun[] {
  const p = page as any;
  const out: PkRun[] = [];
  let objects: any = undefined;
  try {
    objects = call(p, 'getGraphicsObjects', []);
  } catch (e) {
    return out;
  }
  if (!Array.isArray(objects)) {
    return out;
  }
  const height = pkPageSize(page)[1];
  for (const o of objects) {
    const text = typeof o?.text === 'string' ? o.text : (typeof o?.getText === 'function' ? String(o.getText()) : '');
    if (text.length === 0) {
      continue;
    }
    // A TextObject has no width or height; its bounds come from charRects (left, top, right,
    // bottom in user space), else from x, y and the text size.
    let x = num(o.x);
    let yUp = num(o.y);
    const size = num(o.textSize);
    let w = size * text.length * 0.5;
    let h = size;
    const chars: any = o.charRects;
    if (Array.isArray(chars) && chars.length > 0) {
      let left = Infinity;
      let right = -Infinity;
      let low = Infinity;
      let high = -Infinity;
      for (const r of chars) {
        left = Math.min(left, num(r?.left), num(r?.right));
        right = Math.max(right, num(r?.left), num(r?.right));
        low = Math.min(low, num(r?.top), num(r?.bottom));
        high = Math.max(high, num(r?.top), num(r?.bottom));
      }
      x = left;
      yUp = low;
      w = right - left;
      h = high - low;
    }
    const y = height > 0 ? height - yUp - h : yUp;
    out.push({ text: text, rects: [{ x: x, y: y, width: w, height: h }] });
  }
  // Reading order: top to bottom, then left to right.
  out.sort((a: PkRun, b: PkRun) => {
    const ay = a.rects[0].y;
    const by = b.rects[0].y;
    return Math.abs(ay - by) > 2 ? ay - by : a.rects[0].x - b.rects[0].x;
  });
  return out;
}

export interface PkOverlay {
  page: number;
  /** PNG file with the annotations drawn at the page's size. */
  imagePath: string;
  width: number;
  height: number;
}

/**
 * DOC-06 fallback when the core cannot export (no PDFium on HarmonyOS): each page's
 * annotations, already drawn into a PNG at page size, are added as an image object over the
 * page, and the document is saved to `dest`. The loaded document is changed in memory only;
 * the original file stays untouched. Returns false when the SDK lacks one of the calls.
 */
export function pkFlattenExport(doc: Object, overlays: PkOverlay[], dest: string): boolean {
  const d = doc as any;
  if (typeof d.getPage !== 'function' || typeof d.saveDocument !== 'function') {
    return false;
  }
  for (const o of overlays) {
    const page = d.getPage(o.page);
    if (page === undefined || page === null || typeof page.addImageObject !== 'function') {
      return false;
    }
    page.addImageObject(o.imagePath, 0, 0, o.width, o.height);
  }
  const saved = d.saveDocument(dest);
  return saved !== false;
}

export function pkRelease(doc: Object): void {
  try {
    call(doc as any, 'releaseDocument', []);
  } catch (e) {
    // Released already.
  }
}
