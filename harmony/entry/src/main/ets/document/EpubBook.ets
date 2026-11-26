// SPDX-License-Identifier: GPL-3.0-or-later

// The EPUB package as the HarmonyOS reader needs it (DOC-08): the spine in reading order, the
// cover, the reading direction, Readium-style positions and the user settings that become
// readium-css variables. The core owns the book (it parses the OPF for the TOC, search and the
// index); the reader reads container.xml and the OPF through `epubResource` only to page through
// the spine, which the contract does not list. Pure, so the tests cover it.

import { dark } from '../design/Tokens';
import { inkDisplayColor, pagePaint, rgbaToHex } from '../editor/DarkPages';

export class SpineItem {
  /** Path in the zip, from the publication root ("OEBPS/ch1.xhtml"). */
  href: string;
  id: string;
  linear: boolean;

  constructor(href: string, id: string, linear: boolean) {
    this.href = href;
    this.id = id;
    this.linear = linear;
  }
}

export class EpubPackage {
  title: string = '';
  language: string = '';
  /** page-progression-direction rtl, or an Arabic, Persian or Hebrew book. */
  rtl: boolean = false;
  /** rendition:layout pre-paginated. */
  fixedLayout: boolean = false;
  spine: SpineItem[] = [];
  coverHref: string = '';
  opfPath: string = '';
}

/** "OEBPS/content.opf" from META-INF/container.xml, '' when it has none. */
export function rootfilePath(containerXml: string): string {
  const m = /<rootfile\b[^>]*\bfull-path\s*=\s*["']([^"']+)["']/i.exec(containerXml);
  return m === null ? '' : decodeHref(m[1]);
}

function attr(tag: string, name: string): string {
  const re = new RegExp(`\\b${name}\\s*=\\s*["']([^"']*)["']`, 'i');
  const m = re.exec(tag);
  return m === null ? '' : m[1];
}

function decodeHref(href: string): string {
  try {
    return decodeURIComponent(href);
  } catch (e) {
    return href;
  }
}

function unescapeXml(text: string): string {
  return text.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, '\'')
    .replace(/&amp;/g, '&');
}

/** Folder of a zip path, with a trailing "/" ('' at the root). */
export function dirOf(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i + 1);
}

/** A relative href resolved against a folder, with "." and ".." removed and the fragment kept. */
export function resolveHref(baseDir: string, href: string): string {
  if (/^[a-z][a-z0-9+.-]*:/i.test(href)) {
    return href;
  }
  const hash = href.indexOf('#');
  const fragment = hash >= 0 ? href.substring(hash) : '';
  const path = decodeHref(hash >= 0 ? href.substring(0, hash) : href);
  const joined = path.startsWith('/') ? path.substring(1) : baseDir + path;
  const parts: string[] = [];
  for (const part of joined.split('/')) {
    if (part === '..') {
      parts.pop();
    } else if (part !== '.' && part.length > 0) {
      parts.push(part);
    }
  }
  return parts.join('/') + fragment;
}

/** The href without its #fragment. */
export function stripFragment(href: string): string {
  const i = href.indexOf('#');
  return i < 0 ? href : href.substring(0, i);
}

export function fragmentOf(href: string): string {
  const i = href.indexOf('#');
  return i < 0 ? '' : href.substring(i + 1);
}

const RTL_LANGUAGES: string[] = ['ar', 'fa', 'he', 'ur', 'yi'];

/** The package from the OPF text at `opfPath`. */
export function parseOpf(opfXml: string, opfPath: string): EpubPackage {
  const pkg = new EpubPackage();
  pkg.opfPath = opfPath;
  const base = dirOf(opfPath);
  const title = /<dc:title\b[^>]*>([\s\S]*?)<\/dc:title>/i.exec(opfXml);
  pkg.title = title === null ? '' : unescapeXml(title[1].trim());
  const lang = /<dc:language\b[^>]*>([\s\S]*?)<\/dc:language>/i.exec(opfXml);
  pkg.language = lang === null ? '' : lang[1].trim();

  const manifest = new Map<string, string>();
  let coverId = '';
  const itemRe = /<item\b[^>]*>/gi;
  let m = itemRe.exec(opfXml);
  while (m !== null) {
    const tag = m[0];
    const id = attr(tag, 'id');
    const href = resolveHref(base, attr(tag, 'href'));
    manifest.set(id, href);
    if (attr(tag, 'properties').split(/\s+/).indexOf('cover-image') >= 0) {
      pkg.coverHref = href;
    }
    m = itemRe.exec(opfXml);
  }
  const metaRe = /<meta\b[^>]*>/gi;
  m = metaRe.exec(opfXml);
  while (m !== null) {
    const tag = m[0];
    if (attr(tag, 'name') === 'cover') {
      coverId = attr(tag, 'content');
    }
    if (attr(tag, 'property') === 'rendition:layout') {
      const end = opfXml.indexOf('</meta>', m.index);
      const value = end > 0 ? opfXml.substring(m.index + tag.length, end).trim() : '';
      pkg.fixedLayout = value === 'pre-paginated';
    }
    m = metaRe.exec(opfXml);
  }
  if (pkg.coverHref.length === 0 && coverId.length > 0) {
    pkg.coverHref = manifest.get(coverId) ?? '';
  }

  const spineTag = /<spine\b[^>]*>/i.exec(opfXml);
  const direction = spineTag === null ? '' : attr(spineTag[0], 'page-progression-direction');
  const primary = pkg.language.toLowerCase().split('-')[0];
  pkg.rtl = direction === 'rtl' || (direction !== 'ltr' && RTL_LANGUAGES.indexOf(primary) >= 0);

  const refRe = /<itemref\b[^>]*>/gi;
  m = refRe.exec(opfXml);
  while (m !== null) {
    const idref = attr(m[0], 'idref');
    const href = manifest.get(idref);
    if (href !== undefined) {
      pkg.spine.push(new SpineItem(href, idref, attr(m[0], 'linear') !== 'no'));
    }
    m = refRe.exec(opfXml);
  }
  return pkg;
}

/**
 * Index of the spine item for an href from the TOC, a link or a stored location. Hrefs are
 * compared without fragments; an href relative to the OPF folder also matches.
 */
export function spineIndexOf(spine: SpineItem[], href: string): number {
  const target = stripFragment(decodeHref(href));
  if (target.length === 0) {
    return -1;
  }
  for (let i = 0; i < spine.length; i++) {
    if (spine[i].href === target) {
      return i;
    }
  }
  for (let i = 0; i < spine.length; i++) {
    if (spine[i].href.endsWith(`/${target}`) || target.endsWith(`/${spine[i].href}`)) {
      return i;
    }
  }
  return -1;
}

// Positions (DOC-08 step 4): one per 1,024 bytes of each chapter, as Readium computes them, so
// "page x of y" is the same on every device and at every font size.

export const POSITION_BYTES: number = 1024;

/** First position of each chapter (0-based) and the total, from the chapters' byte lengths. */
export function positionStarts(lengths: number[]): number[] {
  const starts: number[] = [];
  let at = 0;
  for (const len of lengths) {
    starts.push(at);
    at += Math.max(1, Math.ceil(Math.max(0, len) / POSITION_BYTES));
  }
  starts.push(at);
  return starts;
}

/** 0..1 in the book from the chapter index and the progression inside it. */
export function bookProgression(chapter: number, inChapter: number, starts: number[]): number {
  const total = starts.length > 0 ? starts[starts.length - 1] : 0;
  if (total <= 0 || chapter < 0 || chapter + 1 >= starts.length) {
    return 0;
  }
  const span = starts[chapter + 1] - starts[chapter];
  const pos = starts[chapter] + Math.max(0, Math.min(1, inChapter)) * span;
  return Math.max(0, Math.min(1, pos / total));
}

/** Position number (1-based) shown as "page x". */
export function positionNumber(chapter: number, inChapter: number, starts: number[]): number {
  if (chapter < 0 || chapter + 1 >= starts.length) {
    return 1;
  }
  const span = starts[chapter + 1] - starts[chapter];
  return starts[chapter] + Math.min(span - 1, Math.floor(Math.max(0, Math.min(1, inChapter)) * span)) + 1;
}

/** Chapter and progression inside it for a progression in the book (going back to a location). */
export function chapterForProgression(progression: number, starts: number[]): number[] {
  const total = starts.length > 0 ? starts[starts.length - 1] : 0;
  if (total <= 0) {
    return [0, 0];
  }
  const pos = Math.max(0, Math.min(1, progression)) * total;
  for (let i = 0; i + 1 < starts.length; i++) {
    if (pos < starts[i + 1] || i + 2 === starts.length) {
      const span = starts[i + 1] - starts[i];
      return [i, span > 0 ? Math.max(0, Math.min(1, (pos - starts[i]) / span)) : 0];
    }
  }
  return [0, 0];
}

// CFI. The reader script builds the in-document part; the spine step is added here.

/** "epubcfi(/6/4!/4/2/1:0)" for spine index 1 and an in-document path. */
export function cfiFor(spineIndex: number, inner: string): string {
  return `epubcfi(/6/${(spineIndex + 1) * 2}!${inner})`;
}

/** The spine index of a CFI, or -1. */
export function cfiSpineIndex(cfi: string): number {
  const m = /^epubcfi\(\/6\/(\d+)/.exec(cfi.trim());
  if (m === null) {
    return -1;
  }
  const step = parseInt(m[1], 10);
  return step >= 2 && step % 2 === 0 ? step / 2 - 1 : -1;
}

/** The in-document part of a CFI (after "!"), without the closing parenthesis. */
export function cfiInner(cfi: string): string {
  const bang = cfi.indexOf('!');
  if (bang < 0) {
    return '';
  }
  const body = cfi.substring(bang + 1);
  return body.endsWith(')') ? body.substring(0, body.length - 1) : body;
}

// Reader settings (DOC-08 step 3) and the readium-css variables for them.

/** Version of the stored settings. Before 2 the theme was always written, as 'light' by default. */
export const READER_SETTINGS_VERSION: number = 2;

export class ReaderSettings {
  /** 0.5 to 3.0 in steps of 0.1. */
  fontScale: number = 1;
  /**
   * 'auto' (follow the app: light pages, or the "Pages in dark theme" choice in the dark theme),
   * or a theme the reader picked: 'light', 'sepia', 'dark' or 'black'.
   */
  theme: string = 'auto';
  /** 'publisher', 'serif', 'sans', 'dyslexic' or 'arabic'. */
  font: string = 'publisher';
  /** 1.2 to 2.0; 0 keeps the publisher's. */
  lineHeight: number = 0;
  /** 'narrow', 'normal' or 'wide'. */
  margins: string = 'normal';
  /** Justified text and hyphenation are on by default (flow 4, ePub A1). */
  justify: boolean = true;
  hyphens: boolean = true;
  paginated: boolean = true;
  twoColumns: boolean = true;
  version: number = READER_SETTINGS_VERSION;
}

/** The theme choices in the reader settings, 'auto' first. */
export const READER_THEMES: string[] = ['auto', 'light', 'sepia', 'dark', 'black'];

function isReaderTheme(v: string): boolean {
  return READER_THEMES.indexOf(v) >= 0;
}

/**
 * Stored reader settings. Settings written before version 2 always carried a theme, 'light' when
 * the reader never chose one, so a stored 'light' without a version means "not chosen" and
 * follows the app. Sepia, dark and black were real choices and stay.
 */
export function parseReaderSettings(raw: string | undefined | null): ReaderSettings {
  const s = new ReaderSettings();
  if (raw === undefined || raw === null || raw.length === 0) {
    return s;
  }
  try {
    const o = JSON.parse(raw) as Record<string, Object>;
    const num = (k: string): number => Number(o[k] as number);
    const str = (k: string, d: string): string => typeof o[k] === 'string' ? o[k] as string : d;
    s.fontScale = num('fontScale') > 0 ? num('fontScale') : 1;
    const version = num('version') > 0 ? num('version') : 1;
    const theme = str('theme', 'auto');
    s.theme = !isReaderTheme(theme) || (version < 2 && theme === 'light') ? 'auto' : theme;
    s.font = str('font', 'publisher');
    s.lineHeight = num('lineHeight') > 0 ? num('lineHeight') : 0;
    s.margins = str('margins', 'normal');
    s.justify = o['justify'] !== false;
    s.hyphens = o['hyphens'] !== false;
    s.paginated = o['paginated'] !== false;
    s.twoColumns = o['twoColumns'] !== false;
  } catch (e) {
    // Defaults.
  }
  return s;
}

/**
 * The page theme the reader shows (design/dark-pages.md). A theme the reader picked always wins.
 * Otherwise pages follow the app: light in the light themes; in the dark theme the "Pages in dark
 * theme" choice decides, white pages for Paper (the default) and 'tinted' pages for Tinted.
 */
export function resolveReaderTheme(theme: string, darkApp: boolean, tintedPages: boolean): string {
  if (theme !== 'auto' && isReaderTheme(theme)) {
    return theme;
  }
  return darkApp && tintedPages ? 'tinted' : 'light';
}

/** A resolved page theme ('tinted' included); 'auto' that was not resolved shows light pages. */
function shownTheme(theme: string): string {
  return theme === 'tinted' || (theme !== 'auto' && isReaderTheme(theme)) ? theme : 'light';
}

export function clampFontScale(scale: number): number {
  return Math.round(Math.max(0.5, Math.min(3, scale)) * 10) / 10;
}

export class ThemeColorsPair {
  background: string;
  text: string;

  constructor(background: string, text: string) {
    this.background = background;
    this.text = text;
  }
}

/** The book's text color, before a tinted page adjusts it. */
export const READER_TEXT: string = '#121212'; // ink-content: the ePub reader's page colors (paper, sepia, night), the book's look

/**
 * Page and text colors per theme (readium-css defaults for sepia and night, black for OLED).
 * 'tinted' is the page-tinted token with the text shown as neutral ink on it (dark-pages.md
 * rule 1: its lightness flips onto the page).
 */
export function readerThemeColors(theme: string): ThemeColorsPair {
  switch (theme) {
    case 'sepia':
      return new ThemeColorsPair('#faf4e8', READER_TEXT); // ink-content: the ePub reader's page colors (paper, sepia, night), the book's look
    case 'black':
      return new ThemeColorsPair('#000000', '#fefefe'); // ink-content: the ePub reader's page colors (paper, sepia, night), the book's look
    // Dark is the tinted page of dark-pages.md, like on iPad and Android.
    case 'dark':
    case 'tinted': {
      const paint = pagePaint(dark, true, true);
      const text = rgbaToHex(inkDisplayColor(`${READER_TEXT}FF`, 1, 'ballpoint', paint, dark)).toLowerCase();
      return new ThemeColorsPair(dark.pageTinted.toLowerCase(), text);
    }
    default:
      return new ThemeColorsPair('#ffffff', READER_TEXT); // ink-content: the ePub reader's page colors (paper, sepia, night), the book's look
  }
}

function fontStack(font: string): string {
  switch (font) {
    case 'serif':
      return '"Charis SIL", "Noto Serif", Georgia, serif';
    case 'sans':
      return '"HarmonyOS Sans", "Noto Sans", sans-serif';
    case 'dyslexic':
      return 'OpenDyslexic, "Noto Sans", sans-serif';
    case 'arabic':
      return '"HarmonyOS Sans Naskh Arabic", "Noto Naskh Arabic", serif';
    default:
      return '';
  }
}

/**
 * The readium-css user settings as one inline style for the root element. readium-css reads
 * them from `:root[style*=...]`, so they must be on the element's style attribute.
 */
export function readiumStyle(s: ReaderSettings, landscape: boolean, pageTheme?: string): string {
  const parts: string[] = [];
  const theme = shownTheme(pageTheme ?? s.theme);
  const colors = readerThemeColors(theme);
  parts.push(s.paginated ? '--USER__view: readium-paged-on' : '--USER__view: readium-scroll-on');
  parts.push(`--USER__colCount: ${s.paginated && s.twoColumns && landscape ? 2 : 1}`);
  parts.push(`--USER__fontSize: ${Math.round(clampFontScale(s.fontScale) * 100)}%`);
  if (theme !== 'light') {
    parts.push(`--USER__backgroundColor: ${colors.background}`);
    parts.push(`--USER__textColor: ${colors.text}`);
  }
  const stack = fontStack(s.font);
  if (stack.length > 0) {
    parts.push('--USER__fontOverride: readium-font-on');
    parts.push(`--USER__fontFamily: ${stack}`);
  }
  if (s.lineHeight > 0) {
    parts.push(`--USER__lineHeight: ${Math.max(1.2, Math.min(2, s.lineHeight)).toFixed(1)}`);
  }
  parts.push(s.justify ? '--USER__textAlign: justify' : '--USER__textAlign: start');
  parts.push(s.hyphens ? '--USER__bodyHyphens: auto' : '--USER__bodyHyphens: none');
  const gap = s.margins === 'narrow' ? 0.5 : (s.margins === 'wide' ? 2 : 1);
  parts.push(`--USER__pageMargins: ${gap}`);
  return parts.join('; ');
}

/**
 * Settings as JSON for the reader script. `pageTheme` is the theme after resolveReaderTheme;
 * without it 'auto' shows light pages.
 */
export function settingsJson(s: ReaderSettings, landscape: boolean, pageTheme?: string): string {
  const theme = shownTheme(pageTheme ?? s.theme);
  const colors = readerThemeColors(theme);
  const o: Record<string, Object> = {
    'style': readiumStyle(s, landscape, theme),
    'paginated': s.paginated,
    'background': colors.background,
    'text': colors.text,
    'fontScale': clampFontScale(s.fontScale),
    'font': fontStack(s.font),
    'lineHeight': s.lineHeight,
    'justify': s.justify,
    'hyphens': s.hyphens,
    'columns': s.paginated && s.twoColumns && landscape ? 2 : 1,
    'margins': s.margins
  };
  return JSON.stringify(o);
}

// Serving the book to the web view.

/** Content type of a file in the book, from its extension. */
export function mimeFor(path: string): string {
  const lower = stripFragment(path).toLowerCase();
  const dot = lower.lastIndexOf('.');
  const ext = dot >= 0 ? lower.substring(dot + 1) : '';
  switch (ext) {
    case 'xhtml':
    case 'xht':
    case 'html':
    case 'htm':
      return 'text/html';
    case 'css':
      return 'text/css';
    case 'js':
      return 'text/javascript';
    case 'svg':
      return 'image/svg+xml';
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'gif':
      return 'image/gif';
    case 'webp':
      return 'image/webp';
    case 'ttf':
      return 'font/ttf';
    case 'otf':
      return 'font/otf';
    case 'woff':
      return 'font/woff';
    case 'woff2':
      return 'font/woff2';
    case 'xml':
    case 'opf':
    case 'ncx':
      return 'application/xml';
    default:
      return 'application/octet-stream';
  }
}

export function isHtmlPath(path: string): boolean {
  return mimeFor(path) === 'text/html';
}

/**
 * Mixed-direction text: every text block takes its base direction from its first strong
 * character, so an English paragraph in an Arabic book reads left to right (its full stop at the
 * end on the right) and an Arabic paragraph in an English book right to left. Only the
 * paragraphs change: the root keeps the book's direction, and with it the right-to-left column
 * and page progression. A block with its own dir attribute keeps it.
 */
export const BIDI_CSS: string = [
  'p', 'div', 'li', 'dt', 'dd', 'blockquote', 'figcaption', 'caption', 'td', 'th',
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'pre', 'summary'
].map((tag: string) => `${tag}:not([dir])`).join(',') + '{unicode-bidi:plaintext}';

/**
 * A chapter as the reader shows it: the book's own scripts removed (DOC-08: JavaScript in the
 * book is off), then the stylesheets (and BIDI_CSS after them) and the reader script added at
 * the end of the head. The
 * XML prolog is dropped because the chapter is served as HTML (forgiving parsing).
 */
export function injectReader(html: string, stylesheets: string[], script: string): string {
  let out = html.replace(/<\?xml[^>]*\?>/i, '');
  out = out.replace(/<script\b[\s\S]*?<\/script\s*>/gi, '').replace(/<script\b[^>]*\/>/gi, '');
  const links = stylesheets.map((href: string) => `<link rel="stylesheet" type="text/css" href="${href}"/>`).join('');
  const head = `<meta name="viewport" content="width=device-width, initial-scale=1"/>${links}` +
    `<style>${BIDI_CSS}</style><script src="${script}"></script>`;
  const close = out.search(/<\/head\s*>/i);
  if (close >= 0) {
    return out.substring(0, close) + head + out.substring(close);
  }
  const body = out.search(/<body\b/i);
  if (body >= 0) {
    return out.substring(0, body) + `<head>${head}</head>` + out.substring(body);
  }
  return `<head>${head}</head>${out}`;
}

/** Minutes of reading per position: a position is about 1024 characters (flow 4, ePub A1). */
export const MINUTES_PER_POSITION: number = 0.75;

/** Reading time left from position [pos] to the end of [total] positions, in minutes. */
export function minutesLeft(pos: number, total: number): number {
  return Math.round(Math.max(0, total - pos + 1) * MINUTES_PER_POSITION);
}

/** "Page 12 of 340 · 3%" parts: position, total, percent. */
export function progressParts(chapter: number, inChapter: number, starts: number[]): number[] {
  const total = starts.length > 0 ? starts[starts.length - 1] : 0;
  const pos = positionNumber(chapter, inChapter, starts);
  const pct = Math.round(bookProgression(chapter, inChapter, starts) * 100);
  return [pos, total, pct];
}

// Readium locators. All apps store EPUB positions and highlights in the `cfi` field as a
// Readium Locator JSON string, as the Readium Swift and Kotlin toolkits write them:
// {"href","type","locations":{"progression","totalProgression","position"},"text":{"highlight","before","after"}}.
// A highlight is found again by its href and text quote; the progression is the fallback.

export const LOCATOR_TYPE: string = 'application/xhtml+xml';

export class LocatorLocations {
  /** 0..1 inside the resource. */
  progression: number = 0;
  /** 0..1 in the book; -1 when unknown. */
  totalProgression: number = -1;
  /** 1-based position in the book; 0 when unknown. */
  position: number = 0;
}

export class LocatorText {
  highlight: string = '';
  before: string = '';
  after: string = '';
}

export class ReadiumLocator {
  href: string = '';
  type: string = LOCATOR_TYPE;
  locations: LocatorLocations = new LocatorLocations();
  text: LocatorText = new LocatorText();
}

function clamp01(n: number): number {
  return Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0;
}

export function makeLocator(href: string, progression: number, totalProgression: number, position: number,
  highlight: string, before: string, after: string): ReadiumLocator {
  const l = new ReadiumLocator();
  l.href = href;
  l.locations.progression = clamp01(progression);
  l.locations.totalProgression = totalProgression < 0 ? -1 : clamp01(totalProgression);
  l.locations.position = position > 0 ? Math.floor(position) : 0;
  l.text.highlight = highlight;
  l.text.before = before;
  l.text.after = after;
  return l;
}

/** The locator as JSON, with Readium's key order; unknown values and empty texts are left out. */
export function locatorJson(l: ReadiumLocator): string {
  const locations: Record<string, number> = { 'progression': clamp01(l.locations.progression) };
  if (l.locations.totalProgression >= 0) {
    locations['totalProgression'] = clamp01(l.locations.totalProgression);
  }
  if (l.locations.position > 0) {
    locations['position'] = l.locations.position;
  }
  const text: Record<string, string> = {};
  let hasText = false;
  if (l.text.highlight.length > 0) {
    text['highlight'] = l.text.highlight;
    hasText = true;
  }
  if (l.text.before.length > 0) {
    text['before'] = l.text.before;
    hasText = true;
  }
  if (l.text.after.length > 0) {
    text['after'] = l.text.after;
    hasText = true;
  }
  const o: Record<string, Object> = { 'href': l.href, 'type': l.type.length > 0 ? l.type : LOCATOR_TYPE };
  o['locations'] = locations;
  if (hasText) {
    o['text'] = text;
  }
  return JSON.stringify(o);
}

function str(v: Object | null | undefined): string {
  return typeof v === 'string' ? v : '';
}

function num(v: Object | null | undefined, fallback: number): number {
  const n = typeof v === 'number' ? v : (typeof v === 'string' ? parseFloat(v) : NaN);
  return Number.isFinite(n) ? n : fallback;
}

/**
 * A stored locator, or undefined for anything else (an old EPUB CFI or damaged text). Hrefs
 * lose a leading slash so they compare with the spine's zip paths.
 */
export function parseLocator(value: string | null | undefined): ReadiumLocator | undefined {
  const text = (value ?? '').trim();
  if (!text.startsWith('{')) {
    return undefined;
  }
  try {
    const o = JSON.parse(text) as Record<string, Object>;
    const href = str(o['href']);
    if (href.length === 0) {
      return undefined;
    }
    const l = new ReadiumLocator();
    l.href = href.startsWith('/') ? href.substring(1) : href;
    l.type = str(o['type']).length > 0 ? str(o['type']) : LOCATOR_TYPE;
    const locs = o['locations'];
    if (locs !== undefined && locs !== null && typeof locs === 'object') {
      const r = locs as Record<string, Object>;
      l.locations.progression = clamp01(num(r['progression'], 0));
      const total = num(r['totalProgression'], -1);
      l.locations.totalProgression = total < 0 ? -1 : clamp01(total);
      l.locations.position = Math.max(0, Math.floor(num(r['position'], 0)));
    }
    const t = o['text'];
    if (t !== undefined && t !== null && typeof t === 'object') {
      const r = t as Record<string, Object>;
      l.text.highlight = str(r['highlight']);
      l.text.before = str(r['before']);
      l.text.after = str(r['after']);
    }
    return l;
  } catch (e) {
    return undefined;
  }
}

/** What the reader script needs to find a locator in its chapter. */
export class LocatorTarget {
  highlight: string = '';
  before: string = '';
  after: string = '';
  progression: number = 0;
}

export function locatorTarget(l: ReadiumLocator): LocatorTarget {
  const t = new LocatorTarget();
  t.highlight = l.text.highlight;
  t.before = l.text.before;
  t.after = l.text.after;
  t.progression = l.locations.progression;
  return t;
}
