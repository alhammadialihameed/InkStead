// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import {
  DocBookmark, DocHit, EpubLocation, Highlight, InkDocument, InkLibrary, OutlineEntry, OwnOutlineEntry
} from 'libinkstead_ohos.so';
import { appLibrary, errorText } from '../core/CoreBridge';
import { bytesOf, openInkDocument } from '../core/DocumentBridge';
import { closeDocument, freshHighlight, normHighlight, normHit, normOutline, saveHighlightEdit } from './DocModel';
import {
  cfiInner,
  cfiSpineIndex,
  EpubPackage,
  locatorJson,
  makeLocator,
  parseLocator,
  parseOpf,
  ReadiumLocator,
  positionStarts,
  clampFontScale,
  parseReaderSettings,
  ReaderSettings,
  rootfilePath,
  SpineItem,
  spineIndexOf,
  stripFragment
} from './EpubBook';

// An open EPUB (DOC-08, DOC-09): the core's InkDocument for the TOC, files, search, highlights
// and the reading position, plus the spine and positions the reader pages through.

/** The live position goes to the core at most this often; the core writes the .md rarely. */
const POSITION_EVERY_MS = 1000;
/** Synced default for all books (DOC-08 settings, SYN-10). */
const SETTINGS_KEY = 'epub.reader';
/** A book's own text size, by its path (Settings › PDF and ePub › Text size for new books). */
const BOOK_TEXT_KEY = 'epub.textSize/';

/**
 * One highlight as the reader script draws it: found by its text quote with the context around
 * it, then by its progression; `cfi` is only set for highlights stored as an EPUB CFI by early
 * builds.
 */
export class ChapterHighlight {
  id: string;
  color: string;
  note: string;
  highlight: string = '';
  before: string = '';
  after: string = '';
  progression: number = 0;
  cfi: string = '';

  constructor(id: string, color: string, note: string) {
    this.id = id;
    this.color = color;
    this.note = note;
  }
}

export class EpubSession {
  readonly path: string;
  title: string = '';
  pkg: EpubPackage = new EpubPackage();
  toc: OutlineEntry[] = [];
  highlights: Highlight[] = [];
  /** Position starts per chapter (DOC-08 step 4); empty until computed. */
  starts: number[] = [];
  onError: (message: string) => void = () => {
  };

  private lib: InkLibrary;
  private doc: InkDocument;
  private lastPositionMs: number = 0;
  private pendingPosition: EpubLocation | undefined = undefined;
  private positionTimer: number = -1;

  private constructor(lib: InkLibrary, path: string, doc: InkDocument) {
    this.lib = lib;
    this.path = path;
    this.doc = doc;
  }

  static open(context: common.Context, path: string): EpubSession {
    const lib = appLibrary(context);
    const session = new EpubSession(lib, path, openInkDocument(lib, path));
    session.load();
    return session;
  }

  private load(): void {
    try {
      this.title = this.doc.title();
    } catch (e) {
      this.title = '';
    }
    try {
      this.toc = this.doc.epubToc().map((e: OutlineEntry) => normOutline(e));
    } catch (e) {
      this.toc = [];
    }
    try {
      const opfPath = rootfilePath(this.text('META-INF/container.xml'));
      if (opfPath.length > 0) {
        this.pkg = parseOpf(this.text(opfPath), opfPath);
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'epub: no package: %{public}s', errorText(e));
    }
    if (this.pkg.spine.length === 0) {
      // Without the OPF the table of contents gives the reading order.
      const seen = new Set<string>();
      for (const entry of this.toc) {
        const href = stripFragment(entry.href ?? '');
        if (href.length > 0 && !seen.has(href)) {
          seen.add(href);
          this.pkg.spine.push(new SpineItem(href, href, true));
        }
      }
    }
    if (this.title.length === 0) {
      this.title = this.pkg.title;
    }
    this.reloadHighlights();
  }

  /** A file of the book as bytes. Throws when it is missing. */
  resource(href: string): ArrayBuffer {
    return bytesOf(this.doc.epubResource(href));
  }

  /** A file of the book as UTF-8 text. */
  text(href: string): string {
    const bytes = new Uint8Array(this.resource(href));
    return util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
  }

  /**
   * Readium-style positions from the chapters' sizes, computed a few chapters per tick after
   * opening so the first page shows first. `done` runs when they are ready.
   */
  computePositions(done: () => void): void {
    const lengths: number[] = [];
    let i = 0;
    const step = () => {
      const end = Math.min(this.pkg.spine.length, i + 8);
      for (; i < end; i++) {
        try {
          lengths.push(this.resource(this.pkg.spine[i].href).byteLength);
        } catch (e) {
          lengths.push(0);
        }
      }
      if (i < this.pkg.spine.length) {
        setTimeout(step, 0);
      } else {
        this.starts = positionStarts(lengths);
        done();
      }
    };
    setTimeout(step, 300);
  }

  spineIndex(href: string): number {
    return spineIndexOf(this.pkg.spine, href);
  }

  // Position

  position(): EpubLocation | undefined {
    try {
      const loc = this.doc.epubPosition();
      if (loc === undefined || loc === null) {
        return undefined;
      }
      return { href: loc.href, cfi: loc.cfi, progression: Number(loc.progression) };
    } catch (e) {
      return undefined;
    }
  }

  /** The stored position as a locator, or undefined (none yet, or an old CFI). */
  positionLocator(): ReadiumLocator | undefined {
    const loc = this.position();
    return loc === undefined ? undefined : parseLocator(loc.cfi);
  }

  /** The chapter a highlight belongs to, or -1. */
  highlightChapter(h: Highlight): number {
    const l = parseLocator(h.cfi);
    return l !== undefined ? this.spineIndex(l.href) : cfiSpineIndex(h.cfi ?? '');
  }

  /**
   * The live position (CRDT) as a Readium locator; sent at most once a second. `inChapter` is
   * the progression inside the chapter, `total` in the book, `position` 1-based or 0.
   */
  setPosition(chapter: number, inChapter: number, total: number, position: number, text: string): void {
    const item = this.pkg.spine[chapter];
    if (item === undefined) {
      return;
    }
    const locator = makeLocator(item.href, inChapter, total, position, text, '', '');
    this.pendingPosition = { href: item.href, cfi: locatorJson(locator), progression: Math.max(0, Math.min(1, total)) };
    const wait = POSITION_EVERY_MS - (Date.now() - this.lastPositionMs);
    if (wait <= 0) {
      this.flushPosition();
    } else if (this.positionTimer < 0) {
      this.positionTimer = setTimeout(() => this.flushPosition(), wait);
    }
  }

  private flushPosition(): void {
    if (this.positionTimer >= 0) {
      clearTimeout(this.positionTimer);
      this.positionTimer = -1;
    }
    const loc = this.pendingPosition;
    this.pendingPosition = undefined;
    if (loc === undefined) {
      return;
    }
    this.lastPositionMs = Date.now();
    try {
      this.doc.setEpubPosition(loc);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'epub: setEpubPosition: %{public}s', errorText(e));
    }
  }

  // Highlights (DOC-09)

  reloadHighlights(): void {
    try {
      this.highlights = this.doc.highlights().map((h: Highlight) => normHighlight(h));
    } catch (e) {
      this.highlights = [];
    }
  }

  forChapter(chapter: number, fill: (color: string) => string): ChapterHighlight[] {
    const out: ChapterHighlight[] = [];
    for (const h of this.highlights) {
      if (this.highlightChapter(h) !== chapter) {
        continue;
      }
      const c = new ChapterHighlight(h.id, fill(h.color), h.note);
      const l = parseLocator(h.cfi);
      if (l !== undefined) {
        c.highlight = l.text.highlight.length > 0 ? l.text.highlight : h.quote;
        c.before = l.text.before;
        c.after = l.text.after;
        c.progression = l.locations.progression;
      } else {
        c.highlight = h.quote;
        c.cfi = cfiInner(h.cfi ?? '');
      }
      out.push(c);
    }
    return out;
  }

  /** DOC-09: a highlight stored as a Readium locator with its text quote and context. */
  addHighlight(chapter: number, quote: string, before: string, after: string, progression: number, total: number,
    color: string, note: string): Highlight | undefined {
    const item = this.pkg.spine[chapter];
    if (item === undefined) {
      return undefined;
    }
    try {
      const locator = locatorJson(makeLocator(item.href, progression, total, 0, quote, before, after));
      const h = normHighlight(this.doc.addHighlight(null, [], locator, quote, color, note));
      this.reloadHighlights();
      return h;
    } catch (e) {
      this.fail('addHighlight', e);
      return undefined;
    }
  }

  updateHighlight(id: string, color: string, note: string): void {
    try {
      this.doc.updateHighlight(id, color, note);
      this.reloadHighlights();
    } catch (e) {
      this.fail('updateHighlight', e);
    }
  }

  /**
   * Saves an edit from the highlight popup: only the fields changed there are written, the rest
   * stay as the document has them now (a note changed on another device is not put back), and a
   * changed note only while the stored one is still the one the popup started from (CMT-8).
   * 'saved', 'changed' (nothing written) or 'failed'.
   */
  saveHighlightEdit(shown: Highlight, color: string, note: string): string {
    try {
      if (!saveHighlightEdit(this.doc, shown, color, note)) {
        return 'changed';
      }
      this.reloadHighlights();
    } catch (e) {
      this.fail('updateHighlight', e);
      return 'failed';
    }
    return 'saved';
  }

  /** [h] as the document has it now, for opening the popup with the current note. */
  freshHighlight(h: Highlight): Highlight {
    return freshHighlight(this.doc, h);
  }

  deleteHighlight(id: string): void {
    try {
      this.doc.deleteHighlight(id);
      this.reloadHighlights();
    } catch (e) {
      this.fail('deleteHighlight', e);
    }
  }

  // Bookmarks (flow 4, ePub A1 and A3)

  bookmarks(): DocBookmark[] {
    try {
      return this.doc.bookmarks();
    } catch (e) {
      return [];
    }
  }

  /** Bookmarks the place [title] names in [href], or removes that bookmark; true when bookmarked after. */
  toggleBookmark(href: string, title: string): boolean {
    try {
      const existing = this.bookmarks().filter((b: DocBookmark) => (b.href ?? '') === href && b.title === title);
      if (existing.length > 0) {
        existing.forEach((b: DocBookmark) => this.doc.removeBookmark(b.id));
        this.save();
        return false;
      }
      this.doc.addBookmark(null, href, title);
      this.save();
      return true;
    } catch (e) {
      return false;
    }
  }

  // "Your outline" (flow 4, Nav A1): your own headings, by chapter href.

  ownOutline(): OwnOutlineEntry[] {
    try {
      return this.doc.ownOutline();
    } catch (e) {
      return [];
    }
  }

  /** Adds a heading at [href] (id ''), or renames it or makes it a (sub)heading. False when it failed. */
  setOwnOutline(id: string, title: string, level: number, href: string): boolean {
    try {
      this.doc.setOwnOutlineEntry(id.length > 0 ? id : null, title, level, null, href);
      this.save();
      return true;
    } catch (e) {
      this.fail('ownOutline', e);
      return false;
    }
  }

  removeOwnOutline(id: string): boolean {
    try {
      this.doc.removeOwnOutlineEntry(id);
      this.save();
      return true;
    } catch (e) {
      this.fail('ownOutline', e);
      return false;
    }
  }

  search(query: string, limit: number): DocHit[] {
    try {
      return this.doc.search(query, limit).map((h: DocHit) => normHit(h));
    } catch (e) {
      this.fail('search', e);
      return [];
    }
  }

  // Settings

  /**
   * The reader's settings, with this book's own text size: the size it was last read at, or `newBookScale` (Settings ›
   * PDF and ePub › Text size for new books) the first time it opens.
   */
  loadSettings(newBookScale: number = 1): ReaderSettings {
    let s: ReaderSettings;
    try {
      s = parseReaderSettings(this.lib.setting(SETTINGS_KEY));
    } catch (e) {
      s = new ReaderSettings();
    }
    let own = 0;
    try {
      own = Number(this.lib.setting(this.textSizeKey()));
    } catch (e) {
      own = 0;
    }
    s.fontScale = clampFontScale(own > 0 ? own : newBookScale);
    return s;
  }

  saveSettings(s: ReaderSettings): void {
    try {
      this.lib.setSetting(SETTINGS_KEY, JSON.stringify(s));
      // Each book keeps its own text size from now on.
      this.lib.setSetting(this.textSizeKey(), `${s.fontScale}`);
    } catch (e) {
      // Settings are a convenience; the book still reads.
    }
  }

  private textSizeKey(): string {
    return `${BOOK_TEXT_KEY}${this.path}`;
  }

  library(): InkLibrary {
    return this.lib;
  }

  /** Writes Book.epub.md (position, highlights); on pause and close. */
  save(): void {
    this.flushPosition();
    try {
      this.doc.save();
    } catch (e) {
      this.fail('save', e);
    }
  }

  /** Like save, and the core always writes the reading position (Book.epub.md). */
  close(): void {
    this.flushPosition();
    try {
      closeDocument(this.doc);
    } catch (e) {
      this.fail('close', e);
    }
  }

  private fail(call: string, e: Object): void {
    const message = errorText(e);
    hilog.error(0x0000, 'Inkstead', 'epub: %{public}s failed: %{public}s', call, message);
    this.onError(message);
  }
}
