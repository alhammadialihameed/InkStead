// SPDX-License-Identifier: GPL-3.0-or-later

import { image } from '@kit.ImageKit';
import { pdfService } from '@kit.PDFKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DocSize, TextRun } from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import {
  PkOverlay,
  PkRun,
  pkFlattenExport,
  pkPagePixelMap,
  pkPageSize,
  pkPageText,
  pkRelease
} from './PdfKitDuck';

// HarmonyOS PDF Kit (Q-DOC-2): page bitmaps for display, and text and a flattened export when
// the core was built without PDFium for OHOS. The calls whose names could not be checked are in
// PdfKitDuck.ts; everything here fails soft and logs.

export class PdfKitEngine {
  private doc: pdfService.PdfDocument;
  private pages: number;

  private constructor(doc: pdfService.PdfDocument, pages: number) {
    this.doc = doc;
    this.pages = pages;
  }

  /** Loads the PDF at an absolute path, or undefined when PDF Kit cannot read it. */
  static open(absolutePath: string): PdfKitEngine | undefined {
    try {
      const doc = new pdfService.PdfDocument();
      const result = doc.loadDocument(absolutePath, '');
      if (result !== pdfService.ParseResult.PARSE_SUCCESS) {
        hilog.warn(0x0000, 'Inkstead', 'pdfkit: load failed with %{public}d', result);
        return undefined;
      }
      return new PdfKitEngine(doc, doc.getPageCount());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'pdfkit: %{public}s', errorText(e));
      return undefined;
    }
  }

  pageCount(): number {
    return this.pages;
  }

  pageSize(page: number): DocSize | undefined {
    try {
      const size = pkPageSize(this.doc.getPage(page));
      if (size[0] > 0 && size[1] > 0) {
        return { width: size[0], height: size[1] };
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'pdfkit: page size: %{public}s', errorText(e));
    }
    return undefined;
  }

  /** The page as a PixelMap at about `scale` pixels per point. */
  pixelMap(page: number, scale: number): image.PixelMap | undefined {
    try {
      const map = pkPagePixelMap(this.doc.getPage(page), scale);
      return map === undefined ? undefined : map as image.PixelMap;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'pdfkit: render: %{public}s', errorText(e));
      return undefined;
    }
  }

  pageText(page: number): TextRun[] {
    try {
      return pkPageText(this.doc.getPage(page)).map((r: PkRun): TextRun => {
        return { text: r.text, rects: r.rects };
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'pdfkit: text: %{public}s', errorText(e));
      return [];
    }
  }

  /**
   * Flattened export through PDF Kit: `overlays` are PNG files with the page's annotations. The
   * document is reloaded afterwards so the added images do not stay in the view's copy.
   */
  exportFlattened(sourcePath: string, overlays: PkOverlay[], dest: string): boolean {
    try {
      const copy = new pdfService.PdfDocument();
      if (copy.loadDocument(sourcePath, '') !== pdfService.ParseResult.PARSE_SUCCESS) {
        return false;
      }
      const ok = pkFlattenExport(copy, overlays, dest);
      pkRelease(copy);
      return ok;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'pdfkit: export: %{public}s', errorText(e));
      return false;
    }
  }

  close(): void {
    pkRelease(this.doc);
  }
}
