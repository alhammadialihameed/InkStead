// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { DocSize, InkDocument } from 'libinkstead_ohos.so';
import { appLibrary, errorText, isNativeLibrary, libraryRootPath } from '../core/CoreBridge';
import { bytesOf, openInkDocument } from '../core/DocumentBridge';
import { docKindOfPath, toCorePage } from './DocModel';
import { parseOpf, rootfilePath } from './EpubBook';
import { Radius } from '../design/Tokens';
import { PdfKitEngine } from './PdfKitEngine';

// Library thumbnails for PDFs (first page) and EPUBs (cover). Rendered once per file version
// and kept in memory; a tile without a thumbnail keeps its icon.

const THUMB_WIDTH_PX = 360;
const CACHE_SIZE = 64;

class ThumbEntry {
  key: string;
  map: image.PixelMap | undefined;

  constructor(key: string, map: image.PixelMap | undefined) {
    this.key = key;
    this.map = map;
  }
}

const cache: ThumbEntry[] = [];
const pending: Map<string, Promise<image.PixelMap | undefined>> = new Map();

function cached(key: string): ThumbEntry | undefined {
  return cache.find((e: ThumbEntry) => e.key === key);
}

function remember(key: string, map: image.PixelMap | undefined): void {
  cache.push(new ThumbEntry(key, map));
  while (cache.length > CACHE_SIZE) {
    // Dropped, not released: a tile on screen may still show it.
    cache.shift();
  }
}

async function decode(buffer: ArrayBuffer): Promise<image.PixelMap | undefined> {
  if (buffer.byteLength === 0) {
    return undefined;
  }
  const source = image.createImageSource(buffer);
  try {
    const info = await source.getImageInfo();
    const width = info.size.width;
    const height = info.size.height;
    const options: image.DecodingOptions = {};
    if (width > THUMB_WIDTH_PX) {
      options.desiredSize = { width: THUMB_WIDTH_PX, height: Math.round(height * THUMB_WIDTH_PX / width) };
    }
    return await source.createPixelMap(options);
  } finally {
    source.release();
  }
}

function textOf(doc: InkDocument, href: string): string {
  const bytes = new Uint8Array(bytesOf(doc.epubResource(href)));
  return util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
}

async function pdfThumb(context: common.Context, path: string): Promise<image.PixelMap | undefined> {
  const lib = appLibrary(context);
  if (isNativeLibrary()) {
    try {
      const doc = openInkDocument(lib, path);
      const size: DocSize = doc.pageSize(toCorePage(0));
      const scale = THUMB_WIDTH_PX / Math.max(1, Number(size.width));
      const map = await decode(bytesOf(doc.renderPage(toCorePage(0), scale)));
      if (map !== undefined) {
        return map;
      }
    } catch (e) {
      // No PDFium in the core here: PDF Kit draws it.
    }
  }
  const root = libraryRootPath();
  if (root.length === 0) {
    return undefined;
  }
  const kit = PdfKitEngine.open(`${root}/${path}`);
  if (kit === undefined) {
    return undefined;
  }
  try {
    const size = kit.pageSize(0);
    const scale = size === undefined ? 0.5 : THUMB_WIDTH_PX / Math.max(1, Number(size.width));
    return kit.pixelMap(0, scale);
  } finally {
    kit.close();
  }
}

async function epubThumb(context: common.Context, path: string): Promise<image.PixelMap | undefined> {
  const doc = openInkDocument(appLibrary(context), path);
  const opfPath = rootfilePath(textOf(doc, 'META-INF/container.xml'));
  if (opfPath.length === 0) {
    return undefined;
  }
  const pkg = parseOpf(textOf(doc, opfPath), opfPath);
  if (pkg.coverHref.length === 0) {
    return undefined;
  }
  return decode(bytesOf(doc.epubResource(pkg.coverHref)));
}

/** The first page or cover of a PDF or EPUB, or undefined when there is none to show. */
export async function docThumbnail(context: common.Context, path: string, modifiedMs: number):
  Promise<image.PixelMap | undefined> {
  const key = `${path}@${modifiedMs}`;
  const hit = cached(key);
  if (hit !== undefined) {
    return hit.map;
  }
  const running = pending.get(key);
  if (running !== undefined) {
    return running;
  }
  const job = (async (): Promise<image.PixelMap | undefined> => {
    let map: image.PixelMap | undefined = undefined;
    try {
      map = docKindOfPath(path) === 'epub' ? await epubThumb(context, path) : await pdfThumb(context, path);
    } catch (e) {
      hilog.info(0x0000, 'Inkstead', 'thumbnail of %{public}s: %{public}s', path, errorText(e));
    }
    remember(key, map);
    pending.delete(key);
    return map;
  })();
  pending.set(key, job);
  return job;
}

/** A tile's picture for a PDF or EPUB; shows nothing (the icon behind it) until it is ready. */
@Component
export struct DocThumb {
  @Prop path: string = '';
  @Prop modifiedMs: number = 0;
  @State map: image.PixelMap | undefined = undefined;

  aboutToAppear(): void {
    docThumbnail(getContext(this), this.path, this.modifiedMs).then((m: image.PixelMap | undefined) => {
      this.map = m;
    });
  }

  build() {
    if (this.map !== undefined) {
      Image(this.map)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .borderRadius(Radius.m)
        .accessibilityLevel('no')
    }
  }
}
