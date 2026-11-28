// SPDX-License-Identifier: GPL-3.0-or-later

import { CatalogFont, KeptFont, NoteProperty } from 'libinkstead_ohos.so';
import { formatSize } from '../common/Format';
import { fontNameOf } from '../core/CoreBridge';

// More fonts (UI-27), the pure parts: the font menu's choices (f2-m12 "Text box: font", f3-m12 "Markdown: font"),
// the catalog's groups, search and previews (f3-m12 "More fonts"), whether a font may download now, and the
// "Serif · 412 KB · Used in 3 notes" line of Settings › Fonts in this library (f8-m12). Unit tested.

export const FONT_SYSTEM: string = 'system';
export const FONT_MONOSPACE: string = 'monospace';
export const FONT_HANDWRITING: string = 'handwriting';

/** The built-in fonts in the menu's order (f2-m12: System, Monospace, Handwriting). */
export const BUILT_IN_FONTS: string[] = [FONT_SYSTEM, FONT_MONOSPACE, FONT_HANDWRITING];

/** The interface font, for the System row and for names whose font is not here. */
export const SYSTEM_FAMILY: string = 'HarmonyOS Sans';

/** A font a text style can name: a built-in one by its name, a kept one by its catalog id. */
export class FontOption {
  id: string;
  name: string;
  /** The family to draw the name in. */
  family: string;
  builtIn: boolean;

  constructor(id: string, name: string, family: string, builtIn: boolean) {
    this.id = id;
    this.name = name;
    this.family = family;
    this.builtIn = builtIn;
  }
}

/**
 * The menu's name for the font a style or note names. The core's `fontName` turns older built-in names
 * into today's (`mono` → `monospace`); `namer` is it, or a stand-in in tests. Two rules are the menu's own:
 * no name is System, and `caveat`, which HarmonyOS draws in the same family as Handwriting, ticks that row.
 */
export function normalizedFont(id: string, namer: (name: string) => string = fontNameOf): string {
  if (id.length === 0) {
    return FONT_SYSTEM;
  }
  const name = namer(id);
  return name === 'caveat' ? FONT_HANDWRITING : name;
}

/** The family a built-in font draws in; '' for a name that is not built in. */
export function builtInFamily(id: string): string {
  switch (normalizedFont(id)) {
    case FONT_SYSTEM:
      return SYSTEM_FAMILY;
    case FONT_MONOSPACE:
      return 'monospace';
    case FONT_HANDWRITING:
      return 'Caveat';
    default:
      return '';
  }
}

/** The built-in choices with their names in the person's language, in `BUILT_IN_FONTS` order. */
export function builtInOptions(names: string[]): FontOption[] {
  return BUILT_IN_FONTS.map((id: string, i: number): FontOption =>
    new FontOption(id, i < names.length ? names[i] : id, builtInFamily(id), true));
}

/**
 * The fonts the library keeps, by name. A family registered for this run draws its name in itself (it is
 * registered under its id); one that is not draws it in the system font.
 */
export function keptOptions(kept: KeptFont[], registered: (id: string) => boolean): FontOption[] {
  return kept
    .map((f: KeptFont): FontOption => new FontOption(f.id, f.name, registered(f.id) ? f.id : SYSTEM_FAMILY, false))
    .sort((a: FontOption, b: FontOption) => a.name.localeCompare(b.name));
}

/** The menu's rows: the built-in fonts on top, then the kept ones (More fonts… comes after them). */
export function menuOptions(builtIn: FontOption[], kept: FontOption[]): FontOption[] {
  return builtIn.concat(kept.filter((k: FontOption) => BUILT_IN_FONTS.indexOf(k.id) < 0));
}

/** The menu row of the font a style names: a font not in the menu (not kept here) marks System. */
export function optionFor(options: FontOption[], current: string): FontOption | undefined {
  const id = normalizedFont(current);
  const found = options.find((o: FontOption) => o.id === id);
  return found ?? options.find((o: FontOption) => o.id === FONT_SYSTEM);
}

/** The JSON merge patch that puts `font` in a text box's style, keeping the rest of it (one undo step). */
export function fontStylePatch(font: string): string {
  return `{"style":{"font":${JSON.stringify(font)}}}`;
}

/**
 * The family a Markdown note's `font` property draws in: a built-in font, a kept font registered under its id,
 * else `reading` (the reading font; also for a note without the property).
 */
export function noteFontFamily(font: string, registered: (id: string) => boolean, reading: string): string {
  const id = font.trim();
  if (id.length === 0) {
    return reading;
  }
  const builtIn = builtInFamily(id);
  if (builtIn.length > 0) {
    return builtIn;
  }
  return registered(id) ? id : reading;
}

/**
 * A Markdown note's `font` property, without quotes and through the core's `fontName` (an old `mono` reads as
 * `monospace`); '' when it has none. `namer` is the core's, or a stand-in in tests.
 */
export function noteFontOf(props: NoteProperty[], namer: (name: string) => string = fontNameOf): string {
  const p = props.find((x: NoteProperty) => x.key.trim().toLowerCase() === 'font');
  const font = p !== undefined ? p.value.trim().replace(/^["']|["']$/g, '').trim() : '';
  return font.length > 0 ? namer(font) : '';
}

// The catalog (f3-m12 "More fonts")

/**
 * The group chips: All ('') and the core's group ids in the core's order (fonts.rs `GROUPS`, which the bindings
 * don't expose). The core searches and filters (`fontCatalog(query, group)`). The core also has `display`; the
 * board's More fonts (f3-m12) has no Display chip, so it is left out here (a display font shows under All).
 */
export const CATALOG_GROUPS: string[] = ['', 'serif', 'sans', 'handwriting', 'mono', 'arabic', 'cjk'];

/** A line in Arabic and one in Japanese, for fonts of those scripts when the person's words have none. */
export const ARABIC_SAMPLE: string = 'البندول البسيط';
export const CJK_SAMPLE: string = '振り子の周期';

const CJK_SCRIPTS: string[] = ['cjk', 'han', 'hani', 'hans', 'hant', 'jpan', 'japanese', 'chinese', 'kore', 'korean'];

export function hasArabic(text: string): boolean {
  return /[؀-ۿݐ-ݿࢠ-ࣿ]/.test(text);
}

export function hasCjk(text: string): boolean {
  return /[぀-ヿ㐀-䶿一-鿿가-힯]/.test(text);
}

export function isArabicFont(f: CatalogFont): boolean {
  return f.group === 'arabic' || f.scripts.some((s: string) => s.toLowerCase() === 'arabic' || s.toLowerCase() === 'arab');
}

export function isCjkFont(f: CatalogFont): boolean {
  return f.group === 'cjk' || f.scripts.some((s: string) => CJK_SCRIPTS.indexOf(s.toLowerCase()) >= 0);
}

/** The person's own words for the previews: the first line with letters, without Markdown marks, at most 60. */
export function previewWords(text: string): string {
  for (const raw of text.split('\n')) {
    const line = raw.replace(/^\s*(#{1,6}\s+|[-*+]\s+(\[[ xX]\]\s+)?|\d+[.)]\s+|>\s*)/, '')
      .replace(/[*_~=`]/g, '')
      .trim();
    if (line.length > 0) {
      return line.length > 60 ? line.substring(0, 60).trim() : line;
    }
  }
  return '';
}

/**
 * A catalog font's preview: the person's own words, except that an Arabic or CJK font shows a line in its own
 * script when the words have none of it; the font's name when there are no words.
 */
export function previewLine(words: string, f: CatalogFont): string {
  if (isArabicFont(f) && !hasArabic(words)) {
    return ARABIC_SAMPLE;
  }
  if (isCjkFont(f) && !hasCjk(words)) {
    return CJK_SAMPLE;
  }
  return words.length > 0 ? words : f.name;
}

// Downloading

/** Why a catalog font can't download now: '' it can, 'offline' (Needs a connection), 'wifi' (Needs Wi-Fi). */
export const DOWNLOAD_OK: string = '';
export const DOWNLOAD_OFFLINE: string = 'offline';
export const DOWNLOAD_WIFI: string = 'wifi';

/**
 * Whether a font may download now. With "Download over mobile data" off, only over Wi-Fi or a cable: `mobileOnly`
 * is a connection that is mobile data and not Wi-Fi or Ethernet.
 */
export function downloadBlock(online: boolean, mobileOnly: boolean, overMobileData: boolean): string {
  if (!online) {
    return DOWNLOAD_OFFLINE;
  }
  return mobileOnly && !overMobileData ? DOWNLOAD_WIFI : DOWNLOAD_OK;
}

/** From the default network's bearers: mobile data and neither Wi-Fi nor Ethernet. */
export function isMobileOnly(cellular: boolean, wifi: boolean, ethernet: boolean): boolean {
  return cellular && !wifi && !ethernet;
}

// Settings › Fonts in this library (f8-m12)

/** "Serif · 412 KB · Used in 3 notes": the group (when the catalog knows it), the size, the use. */
export function keptFontLine(group: string, size: string, usage: string): string {
  return [group, size, usage].filter((s: string) => s.length > 0).join(' · ');
}

/** The line of one kept font; `usedIn(n)` says "Used in n notes" in the person's language. */
export function keptFontDetails(font: KeptFont, groupTitle: string, locale: string, usedIn: (n: number) => string,
  notUsed: string): string {
  const notes = notesOf(font);
  // A core without the counts says only whether a note uses it: then the line leaves the use out.
  const usage = notes > 0 ? usedIn(notes) : (font.used ? '' : notUsed);
  return keptFontLine(groupTitle, formatSize(font.size, locale), usage);
}

/** How many notes use a kept font; 0 from a core without the counts. */
export function notesOf(font: KeptFont): number {
  return typeof font.notes === 'number' ? font.notes : 0;
}

/** A kept font can be removed when no note uses it ("Not used"); a used one stays. */
export function canRemove(font: KeptFont): boolean {
  return notesOf(font) <= 0 && !font.used;
}

/** The catalog's group of each family, by id. */
export function groupOf(catalog: CatalogFont[], id: string): string {
  const found = catalog.find((f: CatalogFont) => f.id === id);
  return found ? found.group : '';
}
