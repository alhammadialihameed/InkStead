// SPDX-License-Identifier: GPL-3.0-or-later

import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Rect, SourceHit } from 'libinkstead_ohos.so';

// Pictures on notebook pages (a scan saved as notebook pages, a photo, a picture that came through
// sync) read for search. The core keeps what was read next to the picture
// (`Name.ink/assets/<file>.ocr.json`) and search finds it as a Scan hit; this decides which
// pictures still need reading, how many pages that is, and where a hit's words sit on the page.

export const OCR_SUFFIX = '.ocr.json';
const PICTURE_EXTENSIONS: string[] = ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'gif', 'bmp'];

/** A picture on a notebook page: `page` from 0, where it sits in pt, `turned` when rotated. */
export class PagePicture {
  pageId: string;
  page: number;
  src: string;
  x: number;
  y: number;
  w: number;
  h: number;
  turned: boolean;

  constructor(pageId: string, page: number, src: string, x: number, y: number, w: number, h: number, turned: boolean) {
    this.pageId = pageId;
    this.page = page;
    this.src = src;
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
    this.turned = turned;
  }
}

/** The pictures of one notebook still to read, in page order, each once. */
export class PicturesToRead {
  pictures: PagePicture[];

  constructor(pictures: PagePicture[]) {
    this.pictures = pictures;
  }

  /** The pages these pictures are on, for search's "N pages are still being recognized". */
  pages(): number {
    const ids = new Set<string>();
    this.pictures.forEach((p: PagePicture) => ids.add(p.pageId));
    return ids.size;
  }
}

function extensionOf(name: string): string {
  const dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/** True for `assets/<file>` with a picture's extension; SVG and `.inkj` assets are vector art. */
export function isPicture(src: string): boolean {
  if (!src.startsWith('assets/')) {
    return false;
  }
  const name = src.substring('assets/'.length);
  return name.length > 0 && name.indexOf('/') < 0 && PICTURE_EXTENSIONS.indexOf(extensionOf(name)) >= 0;
}

/** The pictures among the file names of `assets/` without a `.ocr.json` yet, as `assets/<file>`. */
export function unreadPictures(names: string[]): string[] {
  return names.filter((n: string) => isPicture(`assets/${n}`) && names.indexOf(n + OCR_SUFFIX) < 0)
    .map((n: string) => `assets/${n}`);
}

class BookPage {
  id: string = '';
  order: string = '';
  deletedAt?: number;
}

class Book {
  pages: BookPage[] = [];
}

/** The page ids of `book.json` in order, deleted pages left out. */
export function pageOrder(bookJson: string): string[] {
  try {
    const book = JSON.parse(bookJson) as Book;
    return (book.pages ?? []).filter((p: BookPage) => p.deletedAt === undefined || p.deletedAt === null)
      .sort((a: BookPage, b: BookPage) => a.order < b.order ? -1 : a.order > b.order ? 1 : (a.id < b.id ? -1 : a.id > b.id ? 1 : 0))
      .map((p: BookPage) => p.id);
  } catch (e) {
    return [];
  }
}

function attribute(tag: string, name: string): string | undefined {
  const m = new RegExp(`(?:^|\\s)${name}\\s*=\\s*"([^"]*)"`).exec(tag);
  return m === null ? undefined : m[1].replace(/&amp;/g, '&');
}

function num(tag: string, name: string): number {
  const v = Number(attribute(tag, name) ?? '0');
  return Number.isFinite(v) ? v : 0;
}

/** The pictures in a page's SVG preview (`<page-id>.svg`), which the core writes on every save. */
export function picturesInSvg(svg: string, pageId: string, page: number): PagePicture[] {
  const out: PagePicture[] = [];
  const groups = /<g\b([^>]*)>([\s\S]*?)<\/g>/g;
  let g: RegExpExecArray | null = groups.exec(svg);
  while (g !== null) {
    const turned = g[1].indexOf('rotate(') >= 0;
    const images = /<image\b([^>]*)\/?>/g;
    let m: RegExpExecArray | null = images.exec(g[2]);
    while (m !== null) {
      const src = attribute(m[1], 'href') ?? attribute(m[1], 'xlink:href') ?? '';
      if (isPicture(src)) {
        out.push(new PagePicture(pageId, page, src, num(m[1], 'x'), num(m[1], 'y'), num(m[1], 'width'), num(m[1], 'height'), turned));
      }
      m = images.exec(g[2]);
    }
    g = groups.exec(svg);
  }
  return out;
}

/** The `unread` pictures that are on a page, each once (the first page it is on), in page order. */
export function picturesToRead(pictures: PagePicture[], unread: string[]): PicturesToRead {
  const seen = new Set<string>();
  const out: PagePicture[] = [];
  pictures.filter((p: PagePicture) => unread.indexOf(p.src) >= 0)
    .sort((a: PagePicture, b: PagePicture) => a.page - b.page)
    .forEach((p: PagePicture) => {
      if (!seen.has(p.src)) {
        seen.add(p.src);
        out.push(p);
      }
    });
  return new PicturesToRead(out);
}

/**
 * A word's box on the picture (in the picture's pixels, as the core stores it) as a box on the
 * page in pt; undefined for a turned picture or one of unknown size.
 */
export function boxOnPage(box: Rect, p: PagePicture, imageWidth: number, imageHeight: number): Rect | undefined {
  if (p.turned || imageWidth <= 0 || imageHeight <= 0) {
    return undefined;
  }
  // The preview draws the picture "xMidYMid meet" in its box: scaled to fit, centred.
  const k = Math.min(p.w / imageWidth, p.h / imageHeight);
  if (k <= 0) {
    return undefined;
  }
  const ox = p.x + (p.w - imageWidth * k) / 2;
  const oy = p.y + (p.h - imageHeight * k) / 2;
  const r: Rect = { x: ox + box.x * k, y: oy + box.y * k, width: box.width * k, height: box.height * k };
  return r;
}

/** Where a notebook's pictures are: by source, and each picture's size in pixels when it was read. */
export class NotebookPlaces {
  pictures: Map<string, PagePicture>;
  sizes: (src: string) => number[] | undefined;

  constructor(pictures: Map<string, PagePicture>, sizes: (src: string) => number[] | undefined) {
    this.pictures = pictures;
    this.sizes = sizes;
  }
}

/**
 * Scan hits on notebook pictures (`assets/<file>`, without a page from the core) given the page
 * the picture is on and the words' boxes on that page, so they open there and are marked.
 */
export function placeHits(hits: SourceHit[], placesOf: (notebookPath: string) => NotebookPlaces | undefined): SourceHit[] {
  const cache = new Map<string, NotebookPlaces | undefined>();
  return hits.map((hit: SourceHit): SourceHit => {
    const target = hit.target ?? '';
    if (hit.source !== 'scan' || hit.kind !== 'notebook' || (hit.pageId ?? '').length > 0 || !target.startsWith('assets/')) {
      return hit;
    }
    if (!cache.has(hit.path)) {
      cache.set(hit.path, placesOf(hit.path));
    }
    const places = cache.get(hit.path);
    const picture = places?.pictures.get(target);
    if (places === undefined || picture === undefined) {
      return hit;
    }
    const size = places.sizes(target);
    const boxes: Rect[] = [];
    if (size !== undefined) {
      hit.boxes.forEach((b: Rect) => {
        const r = boxOnPage(b, picture, size[0], size[1]);
        if (r !== undefined) {
          boxes.push(r);
        }
      });
    }
    const placed: SourceHit = {
      path: hit.path,
      title: hit.title,
      kind: hit.kind,
      source: hit.source,
      snippet: hit.snippet,
      line: hit.line,
      page: picture.page,
      pageId: picture.pageId,
      target: hit.target,
      atMs: hit.atMs,
      endMs: hit.endMs,
      speaker: hit.speaker,
      boxes: boxes,
      likely: hit.likely
    };
    return placed;
  });
}

// The notebook's folder (`Name.ink/`) on disk.

function list(dir: string): string[] {
  try {
    return fs.accessSync(dir) ? fs.listFileSync(dir) : [];
  } catch (e) {
    return [];
  }
}

function readText(path: string): string | undefined {
  try {
    return fs.accessSync(path) ? fs.readTextSync(path) : undefined;
  } catch (e) {
    return undefined;
  }
}

/** The pictures of the notebook in `dir` without their text, as `assets/<file>`. */
export function notebookUnread(dir: string): string[] {
  return unreadPictures(list(`${dir}/assets`));
}

/** The pictures on the notebook's pages, from each page's SVG preview, in page order. */
export function notebookPictures(dir: string): PagePicture[] {
  const book = readText(`${dir}/book.json`);
  if (book === undefined) {
    return [];
  }
  const out: PagePicture[] = [];
  pageOrder(book).forEach((id: string, i: number) => {
    const svg = readText(`${dir}/${id}.svg`);
    if (svg !== undefined) {
      picturesInSvg(svg, id, i).forEach((p: PagePicture) => out.push(p));
    }
  });
  return out;
}

/** What is left to read in the notebook in `dir`; one listing when nothing is. */
export function notebookToRead(dir: string): PicturesToRead {
  const unread = notebookUnread(dir);
  return unread.length === 0 ? new PicturesToRead([]) : picturesToRead(notebookPictures(dir), unread);
}

class OcrFilePage {
  width: number = 0;
  height: number = 0;
}

class OcrFile {
  pages: OcrFilePage[] = [];
}

/** The size in pixels the picture `src` was read at, from its `.ocr.json`. */
export function readSize(dir: string, src: string): number[] | undefined {
  const text = readText(`${dir}/${src}${OCR_SUFFIX}`);
  if (text === undefined) {
    return undefined;
  }
  try {
    const page = (JSON.parse(text) as OcrFile).pages?.[0];
    return page === undefined || !(page.width > 0) || !(page.height > 0) ? undefined : [page.width, page.height];
  } catch (e) {
    return undefined;
  }
}

/** Each picture at the first page it is on, with its size read from its `.ocr.json`. */
export function notebookPlaces(dir: string): NotebookPlaces {
  const map = new Map<string, PagePicture>();
  notebookPictures(dir).forEach((p: PagePicture) => {
    if (!map.has(p.src)) {
      map.set(p.src, p);
    }
  });
  return new NotebookPlaces(map, (src: string) => readSize(dir, src));
}

/**
 * The SVG preview with each picture (`assets/<file>`) inlined as a data URI, so a page thumbnail
 * written elsewhere still shows its scan. [fileOf] gives a picture's file. Pictures that can't be
 * read are left as they are.
 */
export function inlinePictures(svg: string, fileOf: (src: string) => string): string {
  if (svg.indexOf('href="assets/') < 0) {
    return svg;
  }
  return svg.replace(/href="(assets\/[^"]+)"/g, (whole: string, src: string): string => {
    const ext = extensionOf(src);
    if (!isPicture(src)) {
      return whole;
    }
    try {
      const path = fileOf(src);
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try {
        const size = fs.statSync(path).size;
        const bytes = new Uint8Array(size);
        fs.readSync(file.fd, bytes.buffer);
        const mime = ext === 'jpg' ? 'jpeg' : ext;
        return `href="data:image/${mime};base64,${new util.Base64Helper().encodeToStringSync(bytes)}"`;
      } finally {
        fs.closeSync(file);
      }
    } catch (e) {
      return whole;
    }
  });
}
