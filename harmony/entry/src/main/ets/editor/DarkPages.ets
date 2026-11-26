// SPDX-License-Identifier: GPL-3.0-or-later

import { ThemeColors } from '../design/Tokens';
import { canvasColor } from './InkGeometry';

// Pages in the dark theme (PAG-23, design/dark-pages.md). With "Tinted" the page turns dark gray
// and ink is adjusted for display only; stored colors never change. With "Paper" (the default)
// and in the light theme, pages and ink are drawn as they are.

/** How the page itself is painted. */
export class PagePaint {
  page: string;
  templateLine: string;
  /** Hairline around the page. */
  edge: string;
  tinted: boolean;

  constructor(page: string, templateLine: string, edge: string, tinted: boolean) {
    this.page = page;
    this.templateLine = templateLine;
    this.edge = edge;
    this.tinted = tinted;
  }
}

export function pagePaint(colors: ThemeColors, darkTheme: boolean, tintedSetting: boolean): PagePaint {
  if (darkTheme && tintedSetting) {
    return new PagePaint(colors.pageTinted, colors.templateLineTinted, colors.pageEdgeTinted, true);
  }
  return new PagePaint(colors.page, colors.templateLine, colors.outline, false);
}

class Rgb {
  r: number;
  g: number;
  b: number;

  constructor(r: number, g: number, b: number) {
    this.r = r;
    this.g = g;
    this.b = b;
  }
}

class Hsl {
  h: number;
  s: number;
  l: number;

  constructor(h: number, s: number, l: number) {
    this.h = h;
    this.s = s;
    this.l = l;
  }
}

/** Parses '#RRGGBB', '#RRGGBBAA' (core) or '#AARRGGBB' (tokens, when `alphaFirst`). */
function parseRgb(hex: string, alphaFirst: boolean): Rgb {
  let h = hex.startsWith('#') ? hex.substring(1) : hex;
  if (h.length === 8 && alphaFirst) {
    h = h.substring(2);
  }
  return new Rgb(parseInt(h.substring(0, 2), 16) / 255, parseInt(h.substring(2, 4), 16) / 255,
    parseInt(h.substring(4, 6), 16) / 255);
}

/** The ink's own alpha from its core color ('#RRGGBBAA'): content that shows through, not a token. */
function inkAlpha(coreHex: string): number {
  const h = coreHex.startsWith('#') ? coreHex.substring(1) : coreHex;
  return h.length >= 8 ? parseInt(h.substring(6, 8), 16) / 255 : 1;
}

function toHsl(c: Rgb): Hsl {
  const max = Math.max(c.r, c.g, c.b);
  const min = Math.min(c.r, c.g, c.b);
  const l = (max + min) / 2;
  const d = max - min;
  if (d === 0) {
    return new Hsl(0, 0, l);
  }
  const s = d / (1 - Math.abs(2 * l - 1));
  let h = 0;
  if (max === c.r) {
    h = ((c.g - c.b) / d) % 6;
  } else if (max === c.g) {
    h = (c.b - c.r) / d + 2;
  } else {
    h = (c.r - c.g) / d + 4;
  }
  return new Hsl(h * 60 < 0 ? h * 60 + 360 : h * 60, s, l);
}

function fromHsl(c: Hsl): Rgb {
  const chroma = (1 - Math.abs(2 * c.l - 1)) * c.s;
  const hp = c.h / 60;
  const x = chroma * (1 - Math.abs(hp % 2 - 1));
  let r = 0;
  let g = 0;
  let b = 0;
  if (hp < 1) {
    r = chroma;
    g = x;
  } else if (hp < 2) {
    r = x;
    g = chroma;
  } else if (hp < 3) {
    g = chroma;
    b = x;
  } else if (hp < 4) {
    g = x;
    b = chroma;
  } else if (hp < 5) {
    r = x;
    b = chroma;
  } else {
    r = chroma;
    b = x;
  }
  const m = c.l - chroma / 2;
  return new Rgb(r + m, g + m, b + m);
}

function channel(v: number): number {
  return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

function luminance(c: Rgb): number {
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

/** WCAG 2 contrast ratio. */
function contrast(a: Rgb, b: Rgb): number {
  const la = luminance(a);
  const lb = luminance(b);
  return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

/** WCAG 2 contrast ratio of two '#RRGGBB' colors. */
export function contrastOf(a: string, b: string): number {
  return contrast(parseRgb(a, false), parseRgb(b, false));
}

/** Parses the rgba() string this file produces, back to '#RRGGBB'. */
export function rgbaToHex(rgba: string): string {
  const m = /rgba\((\d+),(\d+),(\d+)/.exec(rgba);
  if (m === null) {
    return '#000000'; // ink-content: an unreadable ink color is read as black ink
  }
  const hex = (v: string) => Number(v).toString(16).padStart(2, '0');
  return `#${hex(m[1])}${hex(m[2])}${hex(m[3])}`.toUpperCase();
}

/** a + (b - a) * t per channel. */
function mix(a: Rgb, b: Rgb, t: number): Rgb {
  return new Rgb(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);
}

function css(c: Rgb, alpha: number): string {
  const r = Math.round(Math.min(1, Math.max(0, c.r)) * 255);
  const g = Math.round(Math.min(1, Math.max(0, c.g)) * 255);
  const b = Math.round(Math.min(1, Math.max(0, c.b)) * 255);
  return `rgba(${r},${g},${b},${alpha.toFixed(3)})`;
}

const cache: Map<string, string> = new Map();

/**
 * The canvas color for a stroke. `coreHex` is the stored '#RRGGBBAA'; `opacity` the tool's
 * opacity from the core. On a tinted page the rules of design/dark-pages.md apply:
 * neutral ink flips its lightness, white ink stays near white, colored ink is lifted to 5:1,
 * highlighters are dimmed.
 */
export function inkDisplayColor(coreHex: string, opacity: number, tool: string, paint: PagePaint,
  colors: ThemeColors): string {
  if (!paint.tinted) {
    return canvasColor(coreHex, opacity);
  }
  const key = `${coreHex}|${opacity}|${tool}|${paint.page}`;
  const hit = cache.get(key);
  if (hit !== undefined) {
    return hit;
  }
  const page = parseRgb(paint.page, true);
  const ink = parseRgb(coreHex, false);
  const alpha = inkAlpha(coreHex) * opacity;
  const hsl = toHsl(ink);
  const chroma = Math.max(ink.r, ink.g, ink.b) - Math.min(ink.r, ink.g, ink.b);
  let result = '';
  if (tool === 'highlighter' || (hsl.l >= 0.72 && chroma >= 0.10)) {
    // Rule 4: a translucent highlighter keeps its color and is dimmed through alpha.
    result = alpha < 1 ? css(ink, alpha * 0.62) : css(mix(ink, page, 0.62), alpha);
  } else if (chroma < 0.10 && hsl.l >= 0.9) {
    // Rule 2: white ink.
    result = css(parseRgb('#F4F6F6', false), alpha); // ink-content: white ink on a dark page (dark-pages.md rule 2)
  } else if (chroma < 0.10) {
    // Rule 1: neutral ink flips its lightness onto the page.
    result = css(mix(parseRgb(colors.inkDisplayCap, true), page, hsl.l), alpha);
  } else {
    // Rule 3: colored ink keeps its hue; lightness rises until 5:1 against the page.
    let lifted = ink;
    let l = hsl.l;
    while (contrast(lifted, page) < 5 && l < 0.97) {
      l = Math.min(0.97, l + 0.01);
      lifted = fromHsl(new Hsl(hsl.h, hsl.s, l));
    }
    result = css(lifted, alpha);
  }
  cache.set(key, result);
  return result;
}
