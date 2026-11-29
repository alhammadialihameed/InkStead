// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { DocRect, FormField, Highlight, StrokeView } from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { exportName, highlightFill, joinPath, parentOf, stemOf } from './DocModel';
import { PkOverlay } from './PdfKitDuck';
import { PdfSession } from './PdfSession';

// DOC-06 export. The core builds the file with PDFium (flattened, or with /Ink, /Highlight and
// form values as annotations). When the core has no PDFium on HarmonyOS, a flattened export is
// made with PDF Kit instead: each page with annotations is drawn into a PNG at page size here and
// laid over the page. "With annotation layers" needs the core.

/** Pixels per point for the overlay images (2x keeps ink smooth when printed). */
const OVERLAY_SCALE = 2;

/** A free name next to the original: "File (annotated).pdf", then "File (annotated) (2).pdf". */
export function freeExportPath(api: LibraryApi, docPath: string, flatten: boolean): string {
  const parent = parentOf(docPath);
  const first = joinPath(parent, exportName(docPath, flatten));
  if (api.find(first) === undefined) {
    return first;
  }
  const stem = stemOf(first);
  for (let i = 2; i < 100; i++) {
    const candidate = joinPath(parent, `${stem} (${i}).pdf`);
    if (api.find(candidate) === undefined) {
      return candidate;
    }
  }
  return joinPath(parent, `${stem} ${Date.now()}.pdf`);
}

/** Exports and returns the library path of the new file. Throws with a message for the user. */
export async function exportDocument(context: common.Context, session: PdfSession, flatten: boolean): Promise<string> {
  const api = LibraryApi.of(context);
  const dest = freeExportPath(api, session.path, flatten);
  try {
    session.exportWithCore(dest, flatten);
    return dest;
  } catch (e) {
    const coreMessage = errorText(e);
    if (!flatten || session.absolutePath().length === 0) {
      throw new Error(coreMessage);
    }
    const overlays = await drawOverlays(context, session);
    if (!session.exportWithKit(dest, overlays)) {
      throw new Error(coreMessage);
    }
    for (const o of overlays) {
      try {
        fs.unlinkSync(o.imagePath);
      } catch (err) {
        // Cache files; the system clears them too.
      }
    }
    return dest;
  }
}

/**
 * Flow 4 P3 (Ali, 26 Nov 2026): Share hands a flattened copy to the share sheet in one tap. The copy is made in the
 * app's cache (not the library) and its absolute path returned. Throws with a message for the user.
 */
export async function shareCopy(context: common.Context, session: PdfSession): Promise<string> {
  const dir = `${context.cacheDir}/share`;
  if (!fs.accessSync(dir)) {
    fs.mkdirSync(dir, true);
  }
  const name = exportName(session.path, true);
  const dest = `${dir}/${name.substring(name.lastIndexOf('/') + 1)}`;
  if (fs.accessSync(dest)) {
    fs.unlinkSync(dest);
  }
  try {
    session.exportFileWithCore(dest);
    return dest;
  } catch (e) {
    const coreMessage = errorText(e);
    if (session.absolutePath().length === 0) {
      throw new Error(coreMessage);
    }
    const overlays = await drawOverlays(context, session);
    if (!session.exportFileWithKit(dest, overlays)) {
      throw new Error(coreMessage);
    }
    for (const o of overlays) {
      try {
        fs.unlinkSync(o.imagePath);
      } catch (err) {
        // Cache files; the system clears them too.
      }
    }
    return dest;
  }
}

function pageHasAnnotations(session: PdfSession, page: number): boolean {
  return session.highlightsOn(page).length > 0 || session.strokes(page).length > 0 ||
    session.formFields(page).some((f: FormField) => f.value.length > 0 && f.value !== 'false');
}

async function drawOverlays(context: common.Context, session: PdfSession): Promise<PkOverlay[]> {
  const dir = `${context.cacheDir}/export`;
  if (!fs.accessSync(dir)) {
    fs.mkdirSync(dir, true);
  }
  const out: PkOverlay[] = [];
  for (let page = 0; page < session.pageCount; page++) {
    if (!pageHasAnnotations(session, page)) {
      continue;
    }
    const size = session.sizes[page];
    const w = Math.max(1, Math.round(size.width * OVERLAY_SCALE));
    const h = Math.max(1, Math.round(size.height * OVERLAY_SCALE));
    const canvas = new OffscreenCanvas(px2vp(w), px2vp(h));
    const ctx = canvas.getContext('2d');
    const k = px2vp(OVERLAY_SCALE);
    ctx.setTransform(k, 0, 0, k, 0, 0);
    drawHighlights(ctx, session.highlightsOn(page));
    drawStrokes(ctx, session.strokes(page));
    drawFormValues(ctx, session.formFields(page));
    const map: image.PixelMap = ctx.getPixelMap(0, 0, px2vp(w), px2vp(h));
    const packer = image.createImagePacker();
    const data = await packer.packing(map, { format: 'image/png', quality: 100 });
    packer.release();
    map.release();
    const path = `${dir}/p${page}-${Date.now().toString(36)}.png`;
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    fs.writeSync(file.fd, data);
    fs.closeSync(file);
    out.push({ page: page, imagePath: path, width: size.width, height: size.height });
  }
  return out;
}

function drawHighlights(ctx: OffscreenCanvasRenderingContext2D, list: Highlight[]): void {
  for (const h of list) {
    ctx.fillStyle = highlightFill(h.color, 0.38);
    h.rects.forEach((r: DocRect) => ctx.fillRect(r.x, r.y, r.width, r.height));
  }
}

function drawStrokes(ctx: OffscreenCanvasRenderingContext2D, strokes: StrokeView[]): void {
  const ordered = strokes.filter((s: StrokeView) => s.style.tool === 'highlighter')
    .concat(strokes.filter((s: StrokeView) => s.style.tool !== 'highlighter'));
  for (const s of ordered) {
    if (s.outline.length < 4) {
      continue;
    }
    const path = new Path2D();
    path.moveTo(s.outline[0], s.outline[1]);
    for (let i = 2; i + 1 < s.outline.length; i += 2) {
      path.lineTo(s.outline[i], s.outline[i + 1]);
    }
    path.closePath();
    ctx.fillStyle = highlightFill(s.style.color, s.opacity);
    ctx.fill(path);
  }
}

function drawFormValues(ctx: OffscreenCanvasRenderingContext2D, fields: FormField[]): void {
  ctx.fillStyle = '#000000'; // ink-content: black ink in the exported PDF, as on paper
  ctx.textBaseline = 'middle';
  for (const f of fields) {
    const r = f.rect;
    if (f.kind === 'text' && f.value.length > 0) {
      ctx.font = `${Math.max(6, Math.min(14, r.height * 0.7)).toFixed(1)}px sans-serif`;
      ctx.fillText(f.value, r.x + 2, r.y + r.height / 2, r.width - 4);
    } else if ((f.kind === 'checkbox' && f.value === 'true') ||
      (f.kind === 'radio' && f.value.length > 0 && f.options.length > 0 && f.value === f.options[0])) {
      ctx.lineWidth = Math.max(1, r.height / 8);
      ctx.strokeStyle = '#000000'; // ink-content: black ink in the exported PDF, as on paper
      ctx.beginPath();
      ctx.moveTo(r.x + r.width * 0.2, r.y + r.height * 0.55);
      ctx.lineTo(r.x + r.width * 0.42, r.y + r.height * 0.78);
      ctx.lineTo(r.x + r.width * 0.82, r.y + r.height * 0.22);
      ctx.stroke();
    }
  }
}
