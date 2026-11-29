// SPDX-License-Identifier: GPL-3.0-or-later

import { BuiltinCover, LibraryItem } from 'libinkstead_ohos.so';
import { InkTheme } from 'inkdesign';
import { Ink } from '../design/Tokens';
import { contrastOf } from '../editor/DarkPages';

// M9 (folder colors, covers, pinned notes): the pure part. Palette names to theme colors, symbol
// names to HarmonyOS symbols, cover values, cache keys and picture sizes. Tested in Looks.test.ets.

/** One palette color with its light and dark theme values. */
class PaletteColor {
  name: string;
  light: string;
  dark: string;

  constructor(name: string, light: string, dark: string) {
    this.name = name;
    this.light = light;
    this.dark = dark;
  }
}

// ink-content-begin: the folder and notebook colors a person picks from (looks.md), light and dark
const PALETTE: PaletteColor[] = [
  new PaletteColor('red', '#D62828', '#F06A6A'),
  new PaletteColor('orange', '#E8740F', '#F59A4A'),
  new PaletteColor('yellow', '#D9A300', '#F2C94C'),
  new PaletteColor('green', '#2A9D4B', '#5CC27A'),
  new PaletteColor('teal', '#14968C', '#4CC4BA'),
  new PaletteColor('blue', '#1F5FBF', '#6A9BEF'),
  new PaletteColor('purple', '#7B3FB8', '#A97AE0'),
  new PaletteColor('pink', '#D94690', '#EE85BA'),
  new PaletteColor('brown', '#8A5A2B', '#C08A5A'),
  new PaletteColor('gray', '#6B6B6B', '#A0A0A0')
];
// ink-content-end

/** The palette names in picker order (the core's folderColors()). */
export const PALETTE_NAMES: string[] = PALETTE.map((c: PaletteColor) => c.name);

/** Symbol names in picker order (the core's folderSymbols()). */
export const SYMBOL_NAMES: string[] =
  ['star', 'heart', 'book', 'briefcase', 'school', 'science', 'lightbulb', 'music', 'home', 'globe', 'calendar',
    'pencil'];

/**
 * The symbol or check drawn on a colored folder or swatch: the palette's black or the light page's
 * white, whichever contrasts more with that color (a light yellow gets black, a deep blue white).
 */
export function onSwatch(color: string): string {
  const hex = color.startsWith('#') ? color.substring(1) : color;
  const rgb = `#${hex.length === 8 ? hex.substring(2) : hex}`;
  const light = InkTheme.colors(InkTheme.LIGHT).page;
  return contrastOf(rgb, Ink.inkBlack) >= contrastOf(rgb, light) ? Ink.inkBlack : light;
}

/** Width of a notebook cover in a grid tile, in pixels (about twice the tile width). */
export const COVER_TILE_PX: number = 480;
/** Width of a built-in cover in the cover sheet. */
export const COVER_SHEET_PX: number = 240;
/** A picked picture is scaled down to this on its long side, then saved as JPEG. */
export const COVER_PICTURE_MAX_PX: number = 1200;
/** JPEG quality of a picked picture, 0 to 100 (the spec's 0.85). */
export const COVER_PICTURE_QUALITY: number = 85;

/** The theme color for a palette name, or undefined for none or an unknown name. */
export function folderColorHex(name: string | null | undefined, dark: boolean): string | undefined {
  if (name === null || name === undefined) {
    return undefined;
  }
  const c = PALETTE.find((p: PaletteColor) => p.name === name);
  return c === undefined ? undefined : (dark ? c.dark : c.light);
}

/**
 * The HarmonyOS system symbol (sys.symbol.<name>) closest to the spec's icon for a symbol name,
 * '' for none or an unknown name. LooksViews maps these to $r literals.
 */
export function symbolGlyphName(name: string | null | undefined): string {
  switch (name) {
    case 'star':
      return 'star_fill';
    case 'heart':
      return 'heart_fill';
    case 'book':
      return 'book_pages_fill';
    case 'briefcase':
      return 'briefcase_fill';
    case 'school':
      return 'graduationcap_fill';
    case 'science':
      return 'laboratories';
    case 'lightbulb':
      return 'lightbulb_fill';
    case 'music':
      return 'music_fill';
    case 'home':
      return 'house_fill';
    case 'globe':
      return 'map';
    case 'calendar':
      return 'calendar';
    case 'pencil':
      return 'square_and_pencil';
    default:
      return '';
  }
}

/** What a notebook's cover value is. */
export type CoverChoice = 'plain' | 'page' | 'builtin' | 'image';

export function coverChoiceOf(cover: string | null | undefined): CoverChoice {
  if (cover === null || cover === undefined || cover.length === 0) {
    return 'plain';
  }
  if (cover === 'page') {
    return 'page';
  }
  if (cover.startsWith('builtin:')) {
    return 'builtin';
  }
  return cover.startsWith('image:') ? 'image' : 'plain';
}

/** The id of a 'builtin:<id>' cover, '' for anything else. */
export function builtinCoverIdOf(cover: string | null | undefined): string {
  return coverChoiceOf(cover) === 'builtin' ? (cover as string).substring('builtin:'.length) : '';
}

export function builtinCoverValue(id: string): string {
  return `builtin:${id}`;
}

/** The string resource name of a built-in cover ('navy-linen' → 'looks_cover_navy_linen'). */
export function coverStringName(id: string): string {
  return `looks_cover_${id.replace(/-/g, '_')}`;
}

/** Whether a tile draws the notebook's cover picture instead of the plain cover. */
export function showsCover(item: LibraryItem): boolean {
  return item.kind === 'notebook' && item.encrypted !== true && coverChoiceOf(item.cover) !== 'plain';
}

/** Cache key of a cover picture: the cover and the notebook's version, so a change draws again. */
export function coverKey(path: string, cover: string | null | undefined, modifiedMs: number, widthPx: number): string {
  return `${path}|${cover ?? ''}|${modifiedMs}|${widthPx}`;
}

/** The main color of a built-in cover, '' when the id is unknown. */
export function builtinCoverColor(covers: BuiltinCover[], id: string): string {
  const c = covers.find((b: BuiltinCover) => b.id === id);
  return c === undefined ? '' : c.color;
}

/**
 * The tint of an item's small icon: a folder's color, or a notebook's built-in cover color.
 * undefined keeps the icon as it was.
 */
export function smallIconTint(item: LibraryItem, covers: BuiltinCover[], dark: boolean): string | undefined {
  if (item.kind === 'folder') {
    return folderColorHex(item.color, dark);
  }
  if (item.kind === 'notebook' && item.encrypted !== true) {
    const color = builtinCoverColor(covers, builtinCoverIdOf(item.cover));
    return color.length > 0 ? color : undefined;
  }
  return undefined;
}

/** A width and a height in pixels. */
export interface PixelSize {
  width: number;
  height: number;
}

/** The size that fits `maxSide` on the long side, keeping the aspect; never larger than the original. */
export function fitWithin(width: number, height: number, maxSide: number): PixelSize {
  const longest = Math.max(width, height);
  if (longest <= maxSide || longest <= 0) {
    const same: PixelSize = { width: Math.round(width), height: Math.round(height) };
    return same;
  }
  const k = maxSide / longest;
  const size: PixelSize = { width: Math.max(1, Math.round(width * k)), height: Math.max(1, Math.round(height * k)) };
  return size;
}

/** Menu entries of M9 for an item: pin or unpin always, color for folders, cover for open notebooks. */
export interface LooksMenu {
  pinLabel: 'pin' | 'unpin';
  colorAndSymbol: boolean;
  cover: boolean;
}

export function looksMenuFor(item: LibraryItem): LooksMenu {
  const menu: LooksMenu = {
    pinLabel: item.pinned === true ? 'unpin' : 'pin',
    colorAndSymbol: item.kind === 'folder',
    cover: item.kind === 'notebook' && item.encrypted !== true
  };
  return menu;
}
