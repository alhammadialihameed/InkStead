// SPDX-License-Identifier: GPL-3.0-or-later

import { LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { readingFontCss } from '../design/ReadingFontCss';

/** '#AARRGGBB' (ArkUI order) to a CSS color. */
export function cssColor(token: string): string {
  const h = token.startsWith('#') ? token.substring(1) : token;
  if (h.length === 8) {
    const a = parseInt(h.substring(0, 2), 16) / 255;
    const r = parseInt(h.substring(2, 4), 16);
    const g = parseInt(h.substring(4, 6), 16);
    const b = parseInt(h.substring(6, 8), 16);
    return `rgba(${r},${g},${b},${a.toFixed(3)})`;
  }
  return `#${h}`;
}

/**
 * The reading view document: the core's HTML body wrapped with CSS from the tokens. Every block
 * takes its own direction from its first strong character (UI-08); code and math stay left to
 * right. No scripts run (JavaScript is off in the Web component too).
 */
export function readingDocument(body: string, colors: ThemeColors, lang: string, rtl: boolean): string {
  const css = `${readingFontCss()}
html, body { margin: 0; padding: 0; background: ${cssColor(colors.surface)}; }
body { color: ${cssColor(colors.onSurface)}; font-family: "Inkstead Text", serif;
  font-size: ${TypeSize.mdBody}px; line-height: ${(LineHeight.mdBody / TypeSize.mdBody).toFixed(3)};
  -webkit-text-size-adjust: 100%; }
article { max-width: 720px; margin: 0 auto; padding: ${Spacing.s4}px ${Spacing.s6}px ${Spacing.s12}px; }
p, li, h1, h2, h3, h4, h5, h6, blockquote, td, th, dt, dd, figcaption { unicode-bidi: plaintext; text-align: start; }
h1 { font-size: ${TypeSize.mdH1}px; line-height: ${LineHeight.mdH1}px; font-weight: 600; margin: 1.2em 0 0.4em; }
h2 { font-size: ${TypeSize.mdH2}px; line-height: ${LineHeight.mdH2}px; font-weight: 600; margin: 1.1em 0 0.4em; }
h3 { font-size: ${TypeSize.mdH3}px; line-height: ${LineHeight.mdH3}px; font-weight: 600; margin: 1em 0 0.3em; }
h4, h5, h6 { font-size: ${TypeSize.mdBody}px; font-weight: 600; }
a { color: ${cssColor(colors.accent)}; text-decoration: none; }
a.unresolved { opacity: 0.6; }
a.tag { background: ${cssColor(colors.accentContainer)}; color: ${cssColor(colors.onAccentContainer)};
  border-radius: ${Radius.s}px; padding: 0 4px; unicode-bidi: isolate; }
code, pre, .math { font-family: ui-monospace, "HarmonyOS Sans Mono", monospace; font-size: ${TypeSize.code}px;
  direction: ltr; unicode-bidi: isolate; }
code { background: ${cssColor(colors.surfaceSunken)}; border-radius: ${Radius.s}px; padding: 1px 4px; }
pre { background: ${cssColor(colors.surfaceSunken)}; border-radius: ${Radius.m}px; padding: ${Spacing.s3}px;
  overflow-x: auto; text-align: left; }
pre code { background: none; padding: 0; }
blockquote { margin: 1em 0; padding: 0 ${Spacing.s4}px; border-inline-start: 3px solid ${cssColor(colors.outline)};
  color: ${cssColor(colors.onSurfaceMuted)}; }
mark { background: ${cssColor(colors.warningContainer)}; color: inherit; border-radius: 2px; }
hr { border: none; border-top: 1px solid ${cssColor(colors.outline)}; margin: 2em 0; }
table { border-collapse: collapse; margin: 1em 0; display: block; overflow-x: auto; }
th, td { border: 1px solid ${cssColor(colors.outline)}; padding: 4px 8px; }
img { max-width: 100%; height: auto; border-radius: ${Radius.m}px; }
li.task, li:has(> input[type=checkbox]) { list-style: none; }
input[type=checkbox] { accent-color: ${cssColor(colors.accent)}; margin-inline-end: 6px; }
.embed, .internal-embed { display: block; border: 1px solid ${cssColor(colors.outline)}; border-radius: ${Radius.m}px;
  padding: ${Spacing.s3}px; margin: 1em 0; }
`;
  return `<!doctype html><html lang="${lang}" dir="${rtl ? 'rtl' : 'ltr'}"><head><meta charset="utf-8">` +
    `<meta name="viewport" content="width=device-width, initial-scale=1"><style>${css}</style></head>` +
    `<body><article>${body}</article></body></html>`;
}

/** What an inkstead:// link in the reading view asks for. */
export class ReadingLink {
  /** 'open', 'create', 'tag' or 'external'. */
  action: string;
  value: string;

  constructor(action: string, value: string) {
    this.action = action;
    this.value = value;
  }
}

function queryParam(url: string, name: string): string {
  const q = url.indexOf('?');
  if (q < 0) {
    return '';
  }
  for (const pair of url.substring(q + 1).split('&')) {
    const eq = pair.indexOf('=');
    const key = eq < 0 ? pair : pair.substring(0, eq);
    if (key === name) {
      return decodeURIComponent((eq < 0 ? '' : pair.substring(eq + 1)).replace(/\+/g, ' '));
    }
  }
  return '';
}

/** Parses the links the core writes into the reading view (see markdownHtml in index.d.ts). */
export function parseReadingLink(url: string): ReadingLink | undefined {
  if (url.startsWith('inkstead://open')) {
    const create = queryParam(url, 'create');
    if (create.length > 0) {
      return new ReadingLink('create', create);
    }
    return new ReadingLink('open', queryParam(url, 'path'));
  }
  if (url.startsWith('inkstead://tag/')) {
    return new ReadingLink('tag', decodeURIComponent(url.substring('inkstead://tag/'.length)));
  }
  if (url.startsWith('http://') || url.startsWith('https://') || url.startsWith('mailto:')) {
    return new ReadingLink('external', url);
  }
  return undefined;
}
