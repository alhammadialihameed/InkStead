// SPDX-License-Identifier: GPL-3.0-or-later

import {
  CoreBytes,
  DiffSpan,
  DocBookmark,
  DocHit,
  DocKind,
  DocRect,
  DocSize,
  EpubLocation,
  FormField,
  Highlight,
  InkDocument,
  InkPage,
  OutlineEntry,
  OwnOutlineEntry,
  PageVersion,
  ReadingPage,
  TextRun
} from 'libinkstead_ohos.so';
import { findInRuns, snippetFor, TextSelection } from '../document/PdfText';

// The stub's documents (M3), used when the native core is not packaged: a fake three-page PDF
// with blank A4 pages, a few lines of sample text on the first page so selection and highlights
// can be tried, a small form on the second page, and a two-chapter EPUB. Everything stays in
// memory. Rendering throws, so the reader draws plain paper and the sample text instead.

const A4: DocSize = { width: 595.28, height: 841.89 };
const LINE_HEIGHT = 14;

let nextDocId = 1;

function newDocId(prefix: string): string {
  nextDocId += 1;
  return `${prefix}${Date.now().toString(36)}${nextDocId.toString(36)}`;
}

/** UTF-8 bytes of a string, without a kit (the stub also runs in the unit tests). */
export function utf8Bytes(text: string): Uint8Array {
  const out: number[] = [];
  for (let i = 0; i < text.length; i++) {
    let c = text.charCodeAt(i);
    if (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length) {
      const d = text.charCodeAt(i + 1);
      if (d >= 0xDC00 && d <= 0xDFFF) {
        c = 0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00);
        i++;
      }
    }
    if (c < 0x80) {
      out.push(c);
    } else if (c < 0x800) {
      out.push(0xC0 | (c >> 6), 0x80 | (c & 0x3F));
    } else if (c < 0x10000) {
      out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
    } else {
      out.push(0xF0 | (c >> 18), 0x80 | ((c >> 12) & 0x3F), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
    }
  }
  return new Uint8Array(out);
}

const SAMPLE_LINES: string[] = [
  'The cell is the smallest unit of life.',
  'Every living thing is made of one or more cells,',
  'and every cell comes from another cell.',
  'The membrane keeps the inside apart from the outside',
  'and lets some molecules through but not others.'
];

/** Lines of sample text on the first page, one rectangle per character (Helvetica-like widths). */
function sampleRuns(): TextRun[] {
  const runs: TextRun[] = [];
  let y = 96;
  for (const line of SAMPLE_LINES) {
    const rects: DocRect[] = [];
    let x = 72;
    for (let i = 0; i < line.length; i++) {
      const w = line.charAt(i) === ' ' ? 3.3 : 6.1;
      rects.push({ x: x, y: y, width: w, height: LINE_HEIGHT });
      x += w;
    }
    runs.push({ text: line, rects: rects });
    y += LINE_HEIGHT * 1.6;
  }
  return runs;
}

/** Makes a fresh ink page; StubLibrary passes one that uses its own stroke stub. */
export type InkPageFactory = () => InkPage;

/** Called with the note path and the Markdown an excerpt appends. */
export type ExcerptSink = (notePath: string, markdown: string) => void;

function cloneDocRects(rects: DocRect[]): DocRect[] {
  return rects.map((r: DocRect): DocRect => ({ x: r.x, y: r.y, width: r.width, height: r.height }));
}

function cloneHighlight(h: Highlight): Highlight {
  return {
    id: h.id,
    page: h.page,
    rects: cloneDocRects(h.rects),
    cfi: h.cfi,
    quote: h.quote,
    color: h.color,
    note: h.note,
    createdMs: h.createdMs,
    kind: h.kind
  };
}

class StubHighlights {
  private list: Highlight[] = [];

  all(): Highlight[] {
    return this.list.map((h: Highlight) => cloneHighlight(h));
  }

  add(page: number | null | undefined, rects: DocRect[], cfi: string | null | undefined, quote: string,
    color: string, note: string, kind: string = 'highlight'): Highlight {
    const h: Highlight = {
      id: newDocId('h'),
      page: page === undefined ? null : page,
      rects: cloneDocRects(rects),
      cfi: cfi === undefined ? null : cfi,
      quote: quote,
      color: color,
      note: note,
      createdMs: Date.now(),
      kind: kind
    };
    this.list.push(h);
    return cloneHighlight(h);
  }

  update(id: string, color: string, note: string): void {
    const h = this.list.find((x: Highlight) => x.id === id);
    if (h === undefined) {
      throw new Error(`no highlight ${id}`);
    }
    h.color = color;
    h.note = note;
  }

  /** As the core: the note only while it is still `expected`; false and no change otherwise. */
  updateIf(id: string, color: string, note: string, expected: string): boolean {
    const h = this.list.find((x: Highlight) => x.id === id);
    if (h === undefined) {
      throw new Error(`no highlight ${id}`);
    }
    if (h.note !== expected) {
      return false;
    }
    if (color.length > 0) {
      h.color = color;
    }
    h.note = note;
    return true;
  }

  updateColor(id: string, color: string): void {
    const h = this.list.find((x: Highlight) => x.id === id);
    if (h === undefined) {
      throw new Error(`no highlight ${id}`);
    }
    h.color = color;
  }

  remove(id: string): void {
    this.list = this.list.filter((x: Highlight) => x.id !== id);
  }

  setKind(id: string, kind: string): void {
    const h = this.list.find((x: Highlight) => x.id === id);
    if (h === undefined) {
      throw new Error(`no highlight ${id}`);
    }
    h.kind = kind;
  }
}

class StubInserted {
  after: number;
  id: string;

  constructor(after: number, id: string) {
    this.after = after;
    this.id = id;
  }
}

/** Bookmarks, the reading page, the language and the annotations Markdown, shared by both kinds. */
class StubDocExtras {
  marks: DocBookmark[] = [];
  readingPage: number | null = null;
  language: string = 'en';

  addBookmark(page: number | null | undefined, href: string | null | undefined, title: string): string {
    const id = newDocId('b');
    this.marks.push({
      id: id,
      page: page === undefined ? null : page,
      href: href === undefined ? null : href,
      title: title,
      createdMs: Date.now()
    });
    return id;
  }

  removeBookmark(id: string): void {
    this.marks = this.marks.filter((b: DocBookmark) => b.id !== id);
  }

  own: OwnOutlineEntry[] = [];
  /** Pages inserted after a PDF page, in reading order: [after, ink page id]. */
  inserted: StubInserted[] = [];

  ownOutline(): OwnOutlineEntry[] {
    return this.own.slice().sort((a: OwnOutlineEntry, b: OwnOutlineEntry) =>
      ((a.page ?? 0) - (b.page ?? 0)) || (a.createdMs - b.createdMs) || a.id.localeCompare(b.id));
  }

  setOwn(id: string | null, title: string, level: number, page: number | null, href: string | null): string {
    const clean = title.trim();
    if (clean.length === 0) {
      throw new Error('A heading needs a title');
    }
    const lv = Math.min(6, Math.max(1, Math.round(level)));
    if (id !== null) {
      const e = this.own.find((x: OwnOutlineEntry) => x.id === id);
      if (e === undefined) {
        throw new Error(`no heading ${id}`);
      }
      e.title = clean;
      e.level = lv;
      e.page = page;
      e.href = href;
      return id;
    }
    const entry: OwnOutlineEntry = { id: newDocId('o'), title: clean, level: lv, page: page, href: href, createdMs: Date.now() };
    this.own.push(entry);
    return entry.id;
  }

  removeOwn(id: string): void {
    this.own = this.own.filter((x: OwnOutlineEntry) => x.id !== id);
  }

  insertAfter(page: number, pageCount: number): string {
    if (page < 0 || page >= pageCount) {
      throw new Error(`no page ${page}`);
    }
    const id = newDocId('pi');
    let at = 0;
    for (let i = 0; i < this.inserted.length; i++) {
      if (this.inserted[i].after <= page) {
        at = i + 1;
      }
    }
    this.inserted.splice(at, 0, new StubInserted(page, id));
    return id;
  }

  readingOrder(pageCount: number): ReadingPage[] {
    const out: ReadingPage[] = [];
    for (let p = 0; p < pageCount; p++) {
      out.push({ pdfPage: p, inkPage: null });
      for (const i of this.inserted) {
        if (i.after === p) {
          out.push({ pdfPage: null, inkPage: i.id });
        }
      }
    }
    return out;
  }

  deleteInserted(id: string): void {
    this.inserted = this.inserted.filter((i: StubInserted) => i.id !== id);
  }

  annotationsMarkdown(title: string, list: Highlight[]): string {
    const heading = this.language === 'nl' ? 'Aantekeningen' : this.language === 'ar' ? 'التعليقات' : 'Annotations';
    const lines: string[] = [`# ${title}`, '', `## ${heading}`, ''];
    for (const h of list) {
      lines.push(`> ${h.quote}`);
      if (h.note.length > 0) {
        lines.push('', h.note);
      }
      lines.push('');
    }
    return lines.join('\n');
  }
}

export class StubPdfDocument implements InkDocument {
  private docPath: string;
  private makeInkPage: InkPageFactory;
  private sink: ExcerptSink;
  private inkPages: Map<number, InkPage> = new Map();
  private margins: Map<number, number> = new Map();
  private notes: StubHighlights = new StubHighlights();
  private insertedPages: Map<string, InkPage> = new Map<string, InkPage>();
  private values: Map<string, string> = new Map();
  private fields: FormField[] = [];
  private extras: StubDocExtras = new StubDocExtras();

  constructor(path: string, makeInkPage: InkPageFactory, sink: ExcerptSink) {
    this.docPath = path;
    this.makeInkPage = makeInkPage;
    this.sink = sink;
    this.fields = [
      {
        id: 'name', name: 'Name', kind: 'text', page: 1, rect: { x: 160, y: 120, width: 260, height: 22 },
        value: '', options: [], readOnly: false
      },
      {
        id: 'agree', name: 'Agree', kind: 'checkbox', page: 1, rect: { x: 72, y: 170, width: 16, height: 16 },
        value: 'false', options: [], readOnly: false
      },
      {
        id: 'size-s', name: 'Size', kind: 'radio', page: 1, rect: { x: 72, y: 210, width: 16, height: 16 },
        value: '', options: ['S', 'M'], readOnly: false
      },
      {
        id: 'size-m', name: 'Size', kind: 'radio', page: 1, rect: { x: 132, y: 210, width: 16, height: 16 },
        value: '', options: ['M', 'S'], readOnly: false
      }
    ];
  }

  kind(): DocKind {
    return 'pdf';
  }

  path(): string {
    return this.docPath;
  }

  isRtl(): boolean {
    return false;
  }

  title(): string {
    const name = this.docPath.substring(this.docPath.lastIndexOf('/') + 1);
    return name.replace(/\.pdf$/i, '');
  }

  pageCount(): number {
    return 3;
  }

  pageSize(page: number): DocSize {
    this.check(page);
    return { width: A4.width, height: A4.height };
  }

  setPageSize(page: number, width: number, height: number): void {
  }

  outline(): OutlineEntry[] {
    return [
      { title: 'Cells', level: 0, page: 0, href: null },
      { title: 'The membrane', level: 1, page: 0, href: null },
      { title: 'A short form', level: 0, page: 1, href: null },
      { title: 'Notes', level: 0, page: 2, href: null }
    ];
  }

  pageText(page: number): TextRun[] {
    this.check(page);
    return page === 0 ? sampleRuns() : [];
  }

  search(query: string, limit: number): DocHit[] {
    const runs = sampleRuns();
    return findInRuns(runs, query, limit).map((sel: TextSelection): DocHit => {
      return { page: 0, href: null, rects: sel.rects, snippet: snippetFor(runs[sel.start.run], sel, 30) };
    });
  }

  renderPage(page: number, scale: number): CoreBytes {
    throw new Error('The stub has no PDF renderer');
  }

  renderTile(page: number, scale: number, rect: DocRect): CoreBytes {
    throw new Error('The stub has no PDF renderer');
  }

  openInkPage(page: number): InkPage {
    this.check(page);
    let ink = this.inkPages.get(page);
    if (ink === undefined) {
      ink = this.makeInkPage();
      this.inkPages.set(page, ink);
    }
    return ink;
  }

  margin(page: number): number {
    return this.margins.get(page) ?? 0;
  }

  setMargin(page: number, widthPt: number): void {
    this.check(page);
    this.margins.set(page, Math.max(0, Math.min(2000, widthPt)));
  }

  highlights(): Highlight[] {
    return this.notes.all();
  }

  addHighlight(page: number | null | undefined, rects: DocRect[], cfi: string | null | undefined, quote: string,
    color: string, note: string): Highlight {
    return this.notes.add(page, rects, cfi, quote, color, note);
  }

  addAnnotation(kind: string, page: number | null | undefined, rects: DocRect[], cfi: string | null | undefined,
    quote: string, color: string, note: string): Highlight {
    return this.notes.add(page, rects, cfi, quote, color, note, kind);
  }

  updateHighlight(id: string, color: string, note: string): void {
    this.notes.update(id, color, note);
  }

  updateHighlightIf(id: string, color: string, note: string, expected: string): boolean {
    return this.notes.updateIf(id, color, note, expected);
  }

  updateHighlightColor(id: string, color: string): void {
    this.notes.updateColor(id, color);
  }

  deleteHighlight(id: string): void {
    this.notes.remove(id);
  }

  formFields(page: number): FormField[] {
    return this.fields.filter((f: FormField) => f.page === page).map((f: FormField): FormField => {
      return {
        id: f.id, name: f.name, kind: f.kind, page: f.page, rect: f.rect,
        value: this.values.get(f.name) ?? f.value, options: f.options, readOnly: f.readOnly
      };
    });
  }

  setFormValue(fieldId: string, value: string): void {
    const field = this.fields.find((f: FormField) => f.id === fieldId);
    if (field === undefined) {
      throw new Error(`no field ${fieldId}`);
    }
    // Fields that share a name share a value (AcroForm).
    this.values.set(field.name, value);
  }

  exportPdf(destPath: string, flatten: boolean): void {
    throw new Error('Export needs the native core');
  }

  excerpt(page: number, rect: DocRect, png: CoreBytes, notePath: string): string {
    const name = this.docPath.substring(this.docPath.lastIndexOf('/') + 1);
    this.sink(notePath, `\n> Excerpt from p. ${page + 1}\n> Source: [[${name}#page=${page + 1}|${this.title()}, p. ${page + 1}]]\n`);
    return notePath;
  }

  epubPosition(): EpubLocation | null | undefined {
    return null;
  }

  setEpubPosition(loc: EpubLocation): void {
    throw new Error('Not an EPUB');
  }

  epubToc(): OutlineEntry[] {
    return [];
  }

  epubResource(href: string): CoreBytes {
    throw new Error('Not an EPUB');
  }

  save(): void {
    // Nothing to write: the stub keeps everything in memory.
  }

  close(): void {
    this.save();
  }

  pageLabel(page: number): string {
    return `${page + 1}`;
  }

  bookmarks(): DocBookmark[] {
    return this.extras.marks.slice();
  }

  addBookmark(page: number | null | undefined, href: string | null | undefined, title: string): string {
    return this.extras.addBookmark(page, href, title);
  }

  removeBookmark(id: string): void {
    this.extras.removeBookmark(id);
  }

  ownOutline(): OwnOutlineEntry[] {
    return this.extras.ownOutline();
  }

  setOwnOutlineEntry(id: string | null, title: string, level: number, page: number | null, href: string | null): string {
    return this.extras.setOwn(id, title, level, page, href);
  }

  removeOwnOutlineEntry(id: string): void {
    this.extras.removeOwn(id);
  }

  insertPageAfter(page: number, paper: string): string {
    return this.extras.insertAfter(page, this.pageCount());
  }

  readingOrder(): ReadingPage[] {
    return this.extras.readingOrder(this.pageCount());
  }

  deleteInsertedPage(inkPage: string): void {
    this.extras.deleteInserted(inkPage);
  }

  openInsertedPage(inkPage: string): InkPage {
    if (!this.extras.inserted.some((x: StubInserted) => x.id === inkPage)) {
      throw new Error(`no inserted page ${inkPage}`);
    }
    let page = this.insertedPages.get(inkPage);
    if (page === undefined) {
      page = this.makeInkPage();
      this.insertedPages.set(inkPage, page);
    }
    return page;
  }

  setHighlightKind(id: string, kind: string): void {
    this.notes.setKind(id, kind);
  }

  readingPage(): number | null | undefined {
    return this.extras.readingPage;
  }

  setReadingPage(page: number): void {
    this.extras.readingPage = page;
  }

  setLanguage(lang: string): void {
    this.extras.language = lang;
  }

  annotationsMarkdown(): string {
    return this.extras.annotationsMarkdown(this.title(), this.highlights());
  }

  // Version history (ORG-12) is the core's; the stub keeps none.
  versions(): PageVersion[] {
    return [];
  }

  annotationsVersionText(version: string): string {
    throw new Error('Version history needs the core');
  }

  annotationsVersionChanges(version: string): DiffSpan[] {
    throw new Error('Version history needs the core');
  }

  pageVersionPng(pageId: string, version: string, scale: number, changes: boolean): CoreBytes {
    throw new Error('Version history needs the core');
  }

  restoreVersion(pageId: string | null, version: string): void {
    throw new Error('Version history needs the core');
  }

  nameVersion(pageId: string | null, version: string, name: string): void {
    throw new Error('Version history needs the core');
  }

  private check(page: number): void {
    if (page < 0 || page >= this.pageCount()) {
      throw new Error(`no page ${page}`);
    }
  }
}

const STUB_CONTAINER = '<?xml version="1.0"?><container version="1.0" ' +
  'xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles>' +
  '<rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>' +
  '</rootfiles></container>';

const STUB_OPF = '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0">' +
  '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>A Short History of Timekeeping</dc:title>' +
  '<dc:language>en</dc:language></metadata><manifest>' +
  '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>' +
  '<item id="ch1" href="text/ch1.xhtml" media-type="application/xhtml+xml"/>' +
  '<item id="ch2" href="text/ch2.xhtml" media-type="application/xhtml+xml"/>' +
  '</manifest><spine><itemref idref="ch1"/><itemref idref="ch2"/></spine></package>';

function chapter(title: string, paragraphs: string[]): string {
  const body = paragraphs.map((p: string) => `<p>${p}</p>`).join('\n');
  return `<?xml version="1.0" encoding="utf-8"?>\n<html xmlns="http://www.w3.org/1999/xhtml" lang="en">` +
    `<head><title>${title}</title></head><body><h1>${title}</h1>\n${body}\n</body></html>`;
}

const STUB_CH1 = chapter('The pendulum clock', [
  'For most of the Middle Ages a good town clock was expected to drift by a quarter of an hour a day. ' +
    'Nobody minded much. The bells rang for prayers and markets, and the sun settled any argument about noon.',
  'That changed on Christmas Day in 1656, when Christiaan Huygens finished the first clock governed by a ' +
    'pendulum. Its error was closer to fifteen seconds a day.',
  'The idea itself was not new. Galileo had noticed that a swinging weight keeps time, and late in his life ' +
    'he sketched an escapement for it with his son Vincenzio.',
  'The trouble lies in the size of the swing. A pendulum that swings wide takes slightly longer than one ' +
    'that swings narrow, so a clock slows down as its spring unwinds.'
]);

const STUB_CH2 = chapter('Weighing the planet', [
  'In 1672 Jean Richer took a carefully adjusted pendulum clock from Paris to Cayenne, close to the ' +
    'equator, and found that it lost about two and a half minutes a day.',
  'Gravity, it turned out, is slightly weaker near the equator, partly because the Earth bulges there and ' +
    'partly because of its spin. A clock had become an instrument for weighing the planet.'
]);

export class StubEpubDocument implements InkDocument {
  private docPath: string;
  private notes: StubHighlights = new StubHighlights();
  private position: EpubLocation | null = null;
  private files: Map<string, string> = new Map();
  private extras: StubDocExtras = new StubDocExtras();

  constructor(path: string) {
    this.docPath = path;
    this.files.set('META-INF/container.xml', STUB_CONTAINER);
    this.files.set('OEBPS/content.opf', STUB_OPF);
    this.files.set('OEBPS/text/ch1.xhtml', STUB_CH1);
    this.files.set('OEBPS/text/ch2.xhtml', STUB_CH2);
  }

  kind(): DocKind {
    return 'epub';
  }

  path(): string {
    return this.docPath;
  }

  isRtl(): boolean {
    return false;
  }

  title(): string {
    return 'A Short History of Timekeeping';
  }

  pageCount(): number {
    return 0;
  }

  pageSize(page: number): DocSize {
    return { width: A4.width, height: A4.height };
  }

  setPageSize(page: number, width: number, height: number): void {
  }

  outline(): OutlineEntry[] {
    return this.epubToc();
  }

  pageText(page: number): TextRun[] {
    return [];
  }

  search(query: string, limit: number): DocHit[] {
    const hits: DocHit[] = [];
    const q = query.trim().toLowerCase();
    if (q.length === 0) {
      return hits;
    }
    this.files.forEach((text: string, href: string) => {
      if (!href.endsWith('.xhtml')) {
        return;
      }
      const plain = text.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ');
      let at = plain.toLowerCase().indexOf(q);
      while (at >= 0 && hits.length < limit) {
        const from = Math.max(0, at - 30);
        const to = Math.min(plain.length, at + q.length + 30);
        hits.push({
          page: null,
          href: href,
          rects: [],
          snippet: `${plain.substring(from, at)}\u0002${plain.substring(at, at + q.length)}\u0003${plain.substring(at + q.length, to)}`
        });
        at = plain.toLowerCase().indexOf(q, at + q.length);
      }
    });
    return hits;
  }

  renderPage(page: number, scale: number): CoreBytes {
    throw new Error('Not a PDF');
  }

  renderTile(page: number, scale: number, rect: DocRect): CoreBytes {
    throw new Error('Not a PDF');
  }

  openInkPage(page: number): InkPage {
    throw new Error('Not a PDF');
  }

  margin(page: number): number {
    return 0;
  }

  setMargin(page: number, widthPt: number): void {
    throw new Error('Not a PDF');
  }

  highlights(): Highlight[] {
    return this.notes.all();
  }

  addHighlight(page: number | null | undefined, rects: DocRect[], cfi: string | null | undefined, quote: string,
    color: string, note: string): Highlight {
    return this.notes.add(null, [], cfi, quote, color, note);
  }

  addAnnotation(kind: string, page: number | null | undefined, rects: DocRect[], cfi: string | null | undefined,
    quote: string, color: string, note: string): Highlight {
    return this.notes.add(null, [], cfi, quote, color, note);
  }

  updateHighlight(id: string, color: string, note: string): void {
    this.notes.update(id, color, note);
  }

  updateHighlightIf(id: string, color: string, note: string, expected: string): boolean {
    return this.notes.updateIf(id, color, note, expected);
  }

  updateHighlightColor(id: string, color: string): void {
    this.notes.updateColor(id, color);
  }

  deleteHighlight(id: string): void {
    this.notes.remove(id);
  }

  formFields(page: number): FormField[] {
    return [];
  }

  setFormValue(fieldId: string, value: string): void {
    throw new Error('Not a PDF');
  }

  exportPdf(destPath: string, flatten: boolean): void {
    throw new Error('Not a PDF');
  }

  excerpt(page: number, rect: DocRect, png: CoreBytes, notePath: string): string {
    throw new Error('Not a PDF');
  }

  epubPosition(): EpubLocation | null | undefined {
    return this.position;
  }

  setEpubPosition(loc: EpubLocation): void {
    this.position = { href: loc.href, cfi: loc.cfi, progression: loc.progression };
  }

  epubToc(): OutlineEntry[] {
    return [
      { title: 'The pendulum clock', level: 0, page: null, href: 'OEBPS/text/ch1.xhtml' },
      { title: 'Weighing the planet', level: 0, page: null, href: 'OEBPS/text/ch2.xhtml' }
    ];
  }

  epubResource(href: string): CoreBytes {
    const text = this.files.get(href);
    if (text === undefined) {
      throw new Error(`no resource ${href}`);
    }
    return utf8Bytes(text);
  }

  save(): void {
    // Nothing to write.
  }

  close(): void {
    this.save();
  }

  pageLabel(page: number): string {
    return `${page + 1}`;
  }

  bookmarks(): DocBookmark[] {
    return this.extras.marks.slice();
  }

  addBookmark(page: number | null | undefined, href: string | null | undefined, title: string): string {
    return this.extras.addBookmark(page, href, title);
  }

  removeBookmark(id: string): void {
    this.extras.removeBookmark(id);
  }

  ownOutline(): OwnOutlineEntry[] {
    return this.extras.ownOutline();
  }

  setOwnOutlineEntry(id: string | null, title: string, level: number, page: number | null, href: string | null): string {
    return this.extras.setOwn(id, title, level, page, href);
  }

  removeOwnOutlineEntry(id: string): void {
    this.extras.removeOwn(id);
  }

  insertPageAfter(page: number, paper: string): string {
    return this.extras.insertAfter(page, this.pageCount());
  }

  readingOrder(): ReadingPage[] {
    return this.extras.readingOrder(this.pageCount());
  }

  deleteInsertedPage(inkPage: string): void {
    this.extras.deleteInserted(inkPage);
  }

  openInsertedPage(inkPage: string): InkPage {
    throw new Error('An ePub has no inserted pages');
  }

  setHighlightKind(id: string, kind: string): void {
    this.notes.setKind(id, kind);
  }

  readingPage(): number | null | undefined {
    return this.extras.readingPage;
  }

  setReadingPage(page: number): void {
    this.extras.readingPage = page;
  }

  setLanguage(lang: string): void {
    this.extras.language = lang;
  }

  annotationsMarkdown(): string {
    return this.extras.annotationsMarkdown(this.title(), this.highlights());
  }

  // Version history (ORG-12) is the core's; the stub keeps none.
  versions(): PageVersion[] {
    return [];
  }

  annotationsVersionText(version: string): string {
    throw new Error('Version history needs the core');
  }

  annotationsVersionChanges(version: string): DiffSpan[] {
    throw new Error('Version history needs the core');
  }

  pageVersionPng(pageId: string, version: string, scale: number, changes: boolean): CoreBytes {
    throw new Error('Version history needs the core');
  }

  restoreVersion(pageId: string | null, version: string): void {
    throw new Error('Version history needs the core');
  }

  nameVersion(pageId: string | null, version: string, name: string): void {
    throw new Error('Version history needs the core');
  }
}

/** The stub's document for a library path. */
export function stubDocument(path: string, makeInkPage: InkPageFactory, sink: ExcerptSink): InkDocument {
  if (path.toLowerCase().endsWith('.epub')) {
    return new StubEpubDocument(path);
  }
  return new StubPdfDocument(path, makeInkPage, sink);
}
