// SPDX-License-Identifier: GPL-3.0-or-later

// Scanning paper (flow 10, DOC-01): the pages of one scan, their crop, turn and filter, the plan
// for saving them and the PDF they become. No kit imports, so all of it is tested with hypium.

/** The look of a scanned page (Review A1). */
export type ScanFilter = 'original' | 'grey' | 'bw';

export const SCAN_FILTERS: ScanFilter[] = ['original', 'grey', 'bw'];

/** A corner in the photo, as a fraction of its width and height (0 to 1). */
export class ScanPoint {
  x: number;
  y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

/** The whole photo: top left, top right, bottom right, bottom left. */
export function wholeQuad(): ScanPoint[] {
  return [new ScanPoint(0, 0), new ScanPoint(1, 0), new ScanPoint(1, 1), new ScanPoint(0, 1)];
}

export function isWhole(quad: ScanPoint[]): boolean {
  const w = wholeQuad();
  return quad.length === 4 && quad.every((p: ScanPoint, i: number) => p.x === w[i].x && p.y === w[i].y);
}

/** Moves corner [index] to (x, y), kept inside the photo. */
export function moveCorner(quad: ScanPoint[], index: number, x: number, y: number): ScanPoint[] {
  return quad.map((p: ScanPoint, i: number) => i === index ? new ScanPoint(clamp01(x), clamp01(y)) : new ScanPoint(p.x, p.y));
}

function clamp01(v: number): number {
  return Math.min(1, Math.max(0, v));
}

/**
 * One scanned page: the picture the system scanner handed back (already found and cropped), its
 * size, an extra crop, a turn in quarter turns clockwise and a filter. [id] stays with the page.
 */
export class ScanPage {
  id: number;
  uri: string;
  width: number;
  height: number;
  quad: ScanPoint[];
  rotation: number;
  filter: ScanFilter;

  constructor(id: number, uri: string, width: number, height: number) {
    this.id = id;
    this.uri = uri;
    this.width = width;
    this.height = height;
    this.quad = wholeQuad();
    this.rotation = 0;
    this.filter = 'original';
  }

  copy(): ScanPage {
    const p = new ScanPage(this.id, this.uri, this.width, this.height);
    p.quad = this.quad.map((q: ScanPoint) => new ScanPoint(q.x, q.y));
    p.rotation = this.rotation;
    p.filter = this.filter;
    return p;
  }
}

/** Moves the page at [from] to [to]; out of range leaves the list as it is. */
export function movePage(pages: ScanPage[], from: number, to: number): ScanPage[] {
  if (from < 0 || to < 0 || from >= pages.length || to >= pages.length || from === to) {
    return pages;
  }
  const out = pages.slice();
  const moved = out.splice(from, 1)[0];
  out.splice(to, 0, moved);
  return out;
}

export function deletePage(pages: ScanPage[], index: number): ScanPage[] {
  return pages.filter((_p: ScanPage, i: number) => i !== index);
}

/** The page shown after deleting [index] from [count] pages. */
export function selectionAfterDelete(index: number, count: number): number {
  return Math.max(0, Math.min(index, count - 2));
}

/** Rotate: a quarter turn to the left (Main: 270° clockwise). */
export function rotatedLeft(rotation: number): number {
  return (rotation + 270) % 360;
}

/** The straightened size of a crop in pixels: the longer edge each way; a quarter turn swaps them. */
export function cropSize(quad: ScanPoint[], width: number, height: number, rotation: number): number[] {
  const p = quad.map((q: ScanPoint) => [q.x * width, q.y * height]);
  const len = (a: number[], b: number[]): number => Math.hypot(a[0] - b[0], a[1] - b[1]);
  const w = Math.max(1, Math.round(Math.max(len(p[0], p[1]), len(p[3], p[2]))));
  const h = Math.max(1, Math.round(Math.max(len(p[0], p[3]), len(p[1], p[2]))));
  return rotation % 180 === 0 ? [w, h] : [h, w];
}

/** Fits a size into [maxSide] on the long side. */
export function fitSize(width: number, height: number, maxSide: number): number[] {
  const long = Math.max(width, height);
  if (long <= maxSide) {
    return [width, height];
  }
  const k = maxSide / long;
  return [Math.max(1, Math.round(width * k)), Math.max(1, Math.round(height * k))];
}

/** True when the corners make a convex shape larger than a slip of the finger. */
export function usableQuad(quad: ScanPoint[]): boolean {
  let sign = 0;
  for (let i = 0; i < 4; i++) {
    const a = quad[i];
    const b = quad[(i + 1) % 4];
    const d = quad[(i + 2) % 4];
    const cross = (b.x - a.x) * (d.y - b.y) - (b.y - a.y) * (d.x - b.x);
    if (cross === 0) {
      return false;
    }
    const s = cross > 0 ? 1 : -1;
    if (sign === 0) {
      sign = s;
    } else if (s !== sign) {
      return false;
    }
  }
  let area = 0;
  for (let i = 0; i < 4; i++) {
    area += quad[i].x * quad[(i + 1) % 4].y - quad[(i + 1) % 4].x * quad[i].y;
  }
  return Math.abs(area) / 2 >= 0.02;
}

/**
 * The perspective transform that takes a point of the straightened page (0..w, 0..h) to the photo
 * (pixels): eight coefficients a..h with x' = (a x + b y + c) / (g x + h y + 1), y' likewise.
 */
export function homography(w: number, h: number, quadPx: number[][]): number[] {
  const src: number[][] = [[0, 0], [w, 0], [w, h], [0, h]];
  const a: number[][] = [];
  const b: number[] = [];
  for (let i = 0; i < 4; i++) {
    const x = src[i][0];
    const y = src[i][1];
    const X = quadPx[i][0];
    const Y = quadPx[i][1];
    a.push([x, y, 1, 0, 0, 0, -X * x, -X * y]);
    b.push(X);
    a.push([0, 0, 0, x, y, 1, -Y * x, -Y * y]);
    b.push(Y);
  }
  return solve(a, b);
}

/** Gaussian elimination with partial pivoting. */
function solve(a: number[][], b: number[]): number[] {
  const n = b.length;
  const m: number[][] = a.map((row: number[], i: number) => row.concat([b[i]]));
  for (let c = 0; c < n; c++) {
    let pivot = c;
    for (let r = c + 1; r < n; r++) {
      if (Math.abs(m[r][c]) > Math.abs(m[pivot][c])) {
        pivot = r;
      }
    }
    const t = m[c];
    m[c] = m[pivot];
    m[pivot] = t;
    const d = m[c][c] === 0 ? 1e-12 : m[c][c];
    for (let r = 0; r < n; r++) {
      if (r !== c) {
        const f = m[r][c] / d;
        for (let k = c; k <= n; k++) {
          m[r][k] -= f * m[c][k];
        }
      }
    }
  }
  return m.map((row: number[], i: number) => row[n] / (row[i] === 0 ? 1e-12 : row[i]));
}

/** Where a point of the straightened page falls in the photo. */
export function mapPoint(hm: number[], x: number, y: number): number[] {
  const z = hm[6] * x + hm[7] * y + 1;
  return [(hm[0] * x + hm[1] * y + hm[2]) / z, (hm[3] * x + hm[4] * y + hm[5]) / z];
}

/** Black where a pixel is clearly darker than the paper around it (a window a 32nd of the page). */
export function adaptiveThreshold(gray: Uint8Array, w: number, h: number): Uint8Array {
  const iw = w + 1;
  const integral = new Float64Array(iw * (h + 1));
  for (let y = 0; y < h; y++) {
    let row = 0;
    for (let x = 0; x < w; x++) {
      row += gray[y * w + x];
      integral[(y + 1) * iw + x + 1] = integral[y * iw + x + 1] + row;
    }
  }
  const r = Math.max(4, Math.floor(Math.max(w, h) / 32));
  const out = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) {
    const y0 = Math.max(0, y - r);
    const y1 = Math.min(h, y + r + 1);
    for (let x = 0; x < w; x++) {
      const x0 = Math.max(0, x - r);
      const x1 = Math.min(w, x + r + 1);
      const sum = integral[y1 * iw + x1] - integral[y0 * iw + x1] - integral[y1 * iw + x0] + integral[y0 * iw + x0];
      const mean = sum / ((x1 - x0) * (y1 - y0));
      out[y * w + x] = gray[y * w + x] < mean * 0.88 ? 0 : 255;
    }
  }
  return out;
}

/** Where the scan goes (Save A1). */
export type ScanDestination = 'pdf' | 'notebook' | 'note';

/** The path line under the folder ("School/Lab 4 worksheet.pdf"). */
export function scanPathLine(folder: string, name: string): string {
  const stem = cleanScanName(name);
  return (folder.length > 0 ? folder + '/' : '') + stem + '.pdf';
}

/** The name as one path segment; '' when nothing is left. */
export function cleanScanName(name: string): string {
  return name.normalize('NFC').replace(/[\/\\:\u0000-\u001f]/g, ' ').replace(/\s+/g, ' ').trim().replace(/^\.+/, '').trim();
}

/** Main: about 5 seconds a page. */
export function ocrSeconds(pages: number): number {
  return 5 * pages;
}

/** The Markdown that embeds the PDF on a line of its own at the end of a note. */
export function embedAtEnd(text: string, fileName: string): string {
  const embed = '![[' + fileName + ']]';
  const base = text.replace(/\n+$/, '');
  return base.length === 0 ? embed + '\n' : base + '\n\n' + embed + '\n';
}

/** "Recognizing text · page 2 of 4": the page under way, counted from 1. */
export function ocrCurrent(done: number, total: number): number {
  return Math.min(done + 1, total);
}

/** A4 width in pt; a landscape page is as tall as A4 is wide. */
export function pdfPageSize(pxW: number, pxH: number): number[] {
  const ratio = pxH / Math.max(1, pxW);
  const r1 = (v: number): number => Math.round(v * 10) / 10;
  return ratio >= 1 ? [595, r1(595 * ratio)] : [r1(595 / ratio), 595];
}

/** One page of the PDF: the JPEG bytes and their size, shown at widthPt by heightPt. */
export class PdfScanPage {
  jpeg: Uint8Array;
  pxW: number;
  pxH: number;
  widthPt: number;
  heightPt: number;

  constructor(jpeg: Uint8Array, pxW: number, pxH: number) {
    this.jpeg = jpeg;
    this.pxW = pxW;
    this.pxH = pxH;
    const size = pdfPageSize(pxW, pxH);
    this.widthPt = size[0];
    this.heightPt = size[1];
  }
}

/**
 * The scan as a PDF: each page one JPEG filling it (DCTDecode, the bytes as they are), no text
 * layer; the core's OCR keeps the words next to the file (DOC-13).
 */
export function scanPdf(pages: PdfScanPage[], title: string): Uint8Array {
  const parts: Uint8Array[] = [];
  let length = 0;
  const offsets: number[] = [];
  const put = (bytes: Uint8Array): void => {
    parts.push(bytes);
    length += bytes.length;
  };
  const ascii = (s: string): void => put(latin1(s));
  const obj = (body: () => void): void => {
    offsets.push(length);
    ascii(offsets.length + ' 0 obj\n');
    body();
    ascii('\nendobj\n');
  };
  ascii('%PDF-1.4\n');
  put(new Uint8Array([0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]));
  const ids = pages.map((_p: PdfScanPage, i: number) => 4 + i * 3);
  obj(() => ascii('<< /Type /Catalog /Pages 2 0 R >>'));
  obj(() => ascii('<< /Type /Pages /Kids [' + ids.map((id: number) => id + ' 0 R').join(' ') + '] /Count ' + pages.length + ' >>'));
  obj(() => ascii('<< /Title ' + pdfText(title) + ' /Producer (Inkstead) >>'));
  pages.forEach((p: PdfScanPage, i: number) => {
    const id = ids[i];
    const w = pdfNum(p.widthPt);
    const h = pdfNum(p.heightPt);
    obj(() => ascii('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ' + w + ' ' + h + '] /Resources << /XObject << /Im0 ' + (id + 2) +
      ' 0 R >> >> /Contents ' + (id + 1) + ' 0 R >>'));
    const content = 'q ' + w + ' 0 0 ' + h + ' 0 0 cm /Im0 Do Q';
    obj(() => ascii('<< /Length ' + content.length + ' >>\nstream\n' + content + '\nendstream'));
    obj(() => {
      ascii('<< /Type /XObject /Subtype /Image /Width ' + p.pxW + ' /Height ' + p.pxH +
        ' /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ' + p.jpeg.length + ' >>\nstream\n');
      put(p.jpeg);
      ascii('\nendstream');
    });
  });
  const xref = length;
  let table = 'xref\n0 ' + (offsets.length + 1) + '\n0000000000 65535 f \n';
  offsets.forEach((o: number) => {
    table += ('0000000000' + o).slice(-10) + ' 00000 n \n';
  });
  ascii(table + 'trailer\n<< /Size ' + (offsets.length + 1) + ' /Root 1 0 R /Info 3 0 R >>\nstartxref\n' + xref + '\n%%EOF\n');
  const out = new Uint8Array(length);
  let at = 0;
  parts.forEach((b: Uint8Array) => {
    out.set(b, at);
    at += b.length;
  });
  return out;
}

function latin1(s: string): Uint8Array {
  const out = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) {
    out[i] = s.charCodeAt(i) & 0xff;
  }
  return out;
}

function pdfNum(v: number): string {
  return Math.round(v) === v ? String(v) : v.toFixed(1);
}

/** A PDF text string: ASCII as a literal, anything else as UTF-16 hex. */
export function pdfText(s: string): string {
  let ascii = true;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c < 32 || c > 126) {
      ascii = false;
    }
  }
  if (ascii) {
    return '(' + s.replace(/\\/g, '\\\\').replace(/\(/g, '\\(').replace(/\)/g, '\\)') + ')';
  }
  let hex = '<FEFF';
  for (let i = 0; i < s.length; i++) {
    hex += ('0000' + s.charCodeAt(i).toString(16).toUpperCase()).slice(-4);
  }
  return hex + '>';
}

// --- Scanning from a notebook (Capture A3, Save A2) ---

/** Where scanned pages go in the open notebook: before or after the open page, or at the end. */
export type ScanInsert = 'before' | 'after' | 'end';

export const SCAN_INSERTS: ScanInsert[] = ['before', 'after', 'end'];

/**
 * How many saved pages are read right after saving: every notebook page when Recognize text is on
 * and the device can read pictures, else none (the background queue reads them later where it
 * can). PDFs are read by the reader's own bar, so they count none here.
 */
export function picturesReadAtSave(dest: ScanDestination, recognize: boolean, readerAvailable: boolean, pages: number): number {
  return dest === 'notebook' && recognize && readerAvailable ? pages : 0;
}

/** The index (from 0) the first scanned page gets, for a notebook of [count] pages open at [current]. */
export function insertIndex(at: ScanInsert, current: number, count: number): number {
  const open = Math.max(0, Math.min(current, count - 1));
  if (at === 'before') {
    return count === 0 ? 0 : open;
  }
  if (at === 'after') {
    return count === 0 ? 0 : open + 1;
  }
  return Math.max(0, count);
}

/** "They become pages 49 to 52": the first and last page number (from 1) of [pages] scanned pages. */
export function insertedRange(at: ScanInsert, current: number, count: number, pages: number): number[] {
  const first = insertIndex(at, current, count) + 1;
  return [first, first + Math.max(1, pages) - 1];
}

// --- Note attachment (Save A3) ---

/** A note the scan can be attached to, as the picker lists it. */
export class NoteChoice {
  path: string;
  name: string;
  folder: string;

  constructor(path: string, name: string, folder: string) {
    this.path = path;
    this.name = name;
    this.folder = folder;
  }
}

/** The folder part of a library path ('' at the top). */
export function folderOfPath(path: string): string {
  const slash = path.lastIndexOf('/');
  return slash < 0 ? '' : path.substring(0, slash);
}

/**
 * The notes the picker shows: markdown notes only (no encrypted ones, whose folder would get a
 * plain PDF), each once, in the order given, those whose name holds [query] (any case).
 */
export function noteChoices(paths: string[], names: string[], kinds: string[], encrypted: boolean[], query: string,
  limit: number): NoteChoice[] {
  const q = query.trim().toLowerCase();
  const seen = new Set<string>();
  const out: NoteChoice[] = [];
  for (let i = 0; i < paths.length && out.length < limit; i++) {
    const path = paths[i];
    if (kinds[i] !== 'note' || encrypted[i] || !path.endsWith('.md') || seen.has(path)) {
      continue;
    }
    if (q.length > 0 && names[i].toLowerCase().indexOf(q) < 0) {
      continue;
    }
    seen.add(path);
    out.push(new NoteChoice(path, names[i], folderOfPath(path)));
  }
  return out;
}

/** Why Save cannot go ahead yet, or '' when it can. */
export function saveProblem(dest: ScanDestination, name: string, notePath: string): string {
  if (cleanScanName(name).length === 0) {
    return 'name';
  }
  if (dest === 'note' && notePath.length === 0) {
    return 'note';
  }
  return '';
}

// --- Text recognition in the reader (Result A1 to A3, DOC-13) ---

/** How many pages from the start are checked for text of their own before offering recognition. */
export const SCAN_BAR_SAMPLE = 3;

/**
 * Result A1: offer "This looks like a scan. Recognize text?" for a PDF whose first pages have no
 * text of their own and that has no recognized page yet, unless the person said Not now.
 */
export function scanBarAsks(sampledPages: number, pagesWithText: number, ocrDone: number, dismissed: boolean): boolean {
  return !dismissed && sampledPages > 0 && pagesWithText === 0 && ocrDone === 0;
}

/** How far recognition of one file is (Result A2). */
export class OcrState {
  done: number;
  total: number;
  running: boolean;
  paused: boolean;

  constructor(done: number, total: number, running: boolean, paused: boolean) {
    this.done = done;
    this.total = total;
    this.running = running;
    this.paused = paused;
  }

  finished(): boolean {
    return this.total > 0 && this.done >= this.total;
  }

  /** The page under way, counted from 1 ("Recognizing text · page 2 of 4"). */
  current(): number {
    return ocrCurrent(this.done, this.total);
  }

  /** From 0 to 1, with half a page for the one under way. */
  fraction(): number {
    if (this.total <= 0) {
      return 0;
    }
    const extra = this.running && !this.paused && !this.finished() ? 0.5 : 0;
    return Math.min(1, Math.max(0, (this.done + extra) / this.total));
  }
}

/** Pages are rendered about this long for the recognizer (about 250 dpi on a letter page). */
export const OCR_RENDER_LONG_SIDE = 2800;

/** Pixels per point to render a page of [widthPt] by [heightPt] at for recognition. */
export function ocrRenderScale(widthPt: number, heightPt: number): number {
  const long = Math.max(1, widthPt, heightPt);
  return Math.min(4, Math.max(1, OCR_RENDER_LONG_SIDE / long));
}

/** A box on the page in points, top left origin. */
export class OcrBox {
  x: number;
  y: number;
  width: number;
  height: number;

  constructor(x: number, y: number, width: number, height: number) {
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
  }
}

/** A recognized word as the core keeps it: its text, its box and its line. */
export class OcrWordBox {
  text: string;
  box: OcrBox;
  line: number;

  constructor(text: string, box: OcrBox, line: number) {
    this.text = text;
    this.box = box;
    this.line = line;
  }
}

/** One line of recognized text with a box per UTF-16 unit, like a PDF's own text run. */
export class OcrLine {
  text: string;
  boxes: OcrBox[];

  constructor(text: string, boxes: OcrBox[]) {
    this.text = text;
    this.boxes = boxes;
  }
}

/**
 * The recognized words as lines the reader selects and searches like a text layer: the words of
 * a line in order, joined by spaces, each word's box split evenly over its characters and the gap
 * between two words as the box of the space. Lines keep the core's order.
 */
export function ocrLines(words: OcrWordBox[]): OcrLine[] {
  const order: number[] = [];
  const byLine = new Map<number, OcrWordBox[]>();
  for (const w of words) {
    if (w.text.trim().length === 0) {
      continue;
    }
    const list = byLine.get(w.line);
    if (list === undefined) {
      byLine.set(w.line, [w]);
      order.push(w.line);
    } else {
      list.push(w);
    }
  }
  const out: OcrLine[] = [];
  for (const key of order) {
    const line = byLine.get(key) ?? [];
    let text = '';
    const boxes: OcrBox[] = [];
    line.forEach((w: OcrWordBox, i: number) => {
      if (i > 0) {
        // The space between two words: the gap between their boxes, whichever way the line runs.
        const prev = line[i - 1].box;
        const forward = w.box.x >= prev.x;
        const from = forward ? prev.x + prev.width : w.box.x + w.box.width;
        const to = forward ? w.box.x : prev.x;
        const top = Math.min(prev.y, w.box.y);
        const bottom = Math.max(prev.y + prev.height, w.box.y + w.box.height);
        text += ' ';
        boxes.push(new OcrBox(Math.min(from, to), top, Math.max(0, to - from), bottom - top));
      }
      const word = w.text.trim();
      const n = Math.max(1, word.length);
      const cw = w.box.width / n;
      const rtl = isRtlWord(word);
      for (let c = 0; c < word.length; c++) {
        const x = rtl ? w.box.x + w.box.width - (c + 1) * cw : w.box.x + c * cw;
        boxes.push(new OcrBox(x, w.box.y, cw, w.box.height));
      }
      text += word;
    });
    out.push(new OcrLine(text, boxes));
  }
  return out;
}

/** The languages recognition reports: the app's language, then English. */
export function ocrLanguages(appTag: string): string[] {
  const tag = appTag.length > 0 ? appTag : 'en';
  return tag.toLowerCase().startsWith('en') ? [tag] : [tag, 'en'];
}

/** True when the first letter with a direction is Arabic or Hebrew. */
export function isRtlWord(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFF)) {
      return true;
    }
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0xC0 && c <= 0x024F)) {
      return false;
    }
  }
  return false;
}
