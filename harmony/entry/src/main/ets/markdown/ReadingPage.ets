// SPDX-License-Identifier: GPL-3.0-or-later

import { LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { readingFontCss } from '../design/ReadingFontCss';
import { calloutIcon } from '../knowledge/KnowledgeIcons';
import { BUILTIN_CALLOUTS } from './Callouts';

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
 * right. No scripts run (JavaScript is off in the Web component too). `lineNumbers` is the setting
 * "Line numbers in code" (MD-15).
 */
export function readingDocument(body: string, colors: ThemeColors, lang: string, rtl: boolean,
  extraCss: string = '', lineNumbers: boolean = false): string {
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
${richBlocksCss(colors)}
${extraCss}
`;
  return `<!doctype html><html lang="${lang}" dir="${rtl ? 'rtl' : 'ltr'}"><head><meta charset="utf-8">` +
    `<meta name="viewport" content="width=device-width, initial-scale=1"><style>${css}</style></head>` +
    `<body${lineNumbers ? ' class="code-ln"' : ''}><article>${body}</article></body></html>`;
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

function iconMask(path: string): string {
  const svg = `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='black' ` +
    `stroke-width='1.8' stroke-linecap='round' stroke-linejoin='round'><path d='${path}'/></svg>`;
  return `url("data:image/svg+xml,${encodeURIComponent(svg)}")`;
}

/**
 * Callouts, columns, highlighted code, formulas and diagrams (MD-13 to MD-17), for the classes
 * BlocksHtml and the core write. Code and formulas stay left to right in every language; columns
 * follow the page direction; the callout icon sits at the start (the right in Arabic).
 */
export function richBlocksCss(colors: ThemeColors): string {
  const icons: string[] = [];
  const seen = new Set<string>();
  for (const c of BUILTIN_CALLOUTS) {
    if (!seen.has(c.icon)) {
      seen.add(c.icon);
      const mask = iconMask(calloutIcon(c.icon));
      icons.push(`.callout-icon[data-icon="${c.icon}"] { -webkit-mask-image: ${mask}; mask-image: ${mask}; }`);
    }
  }
  return `
.callout { --callout-color: #027AFF; margin: 1em 0; border-radius: ${Radius.m}px; overflow: hidden;
  border-inline-start: 3px solid var(--callout-color);
  background: color-mix(in srgb, var(--callout-color) 10%, ${cssColor(colors.surface)}); }
.callout-title { display: flex; align-items: center; gap: 8px; padding: ${Spacing.s2}px ${Spacing.s3}px;
  font-weight: 600; color: var(--callout-color); cursor: default; list-style: none; unicode-bidi: plaintext; }
summary.callout-title { cursor: pointer; }
summary.callout-title::-webkit-details-marker { display: none; }
summary.callout-title::after { content: ''; margin-inline-start: auto; width: 8px; height: 8px;
  border-inline-end: 2px solid currentColor; border-bottom: 2px solid currentColor; transform: rotate(-45deg);
  transition: transform 120ms; }
[dir="rtl"] summary.callout-title::after { transform: rotate(45deg); }
details[open] > summary.callout-title::after { transform: rotate(45deg); }
.callout-icon { flex: none; width: 18px; height: 18px; background: var(--callout-color);
  -webkit-mask-size: contain; mask-size: contain; -webkit-mask-repeat: no-repeat; mask-repeat: no-repeat; }
${icons.join('\n')}
.callout-content { padding: 0 ${Spacing.s3}px ${Spacing.s2}px; }
.callout-content > :first-child { margin-top: 0; }
.callout-content > :last-child { margin-bottom: 0; }
.columns { display: flex; gap: ${Spacing.s4}px; margin: 1em 0; }
.column { min-width: 0; }
.column > :first-child { margin-top: 0; }
@media (max-width: 480px) { .columns { flex-direction: column; } }
.fenced-div { margin: 1em 0; }
pre.code { position: relative; direction: ltr; text-align: left; }
pre.code code { display: block; white-space: pre; }
pre.code.numbered code { counter-reset: line; }
pre.code.numbered .line::before { counter-increment: line; content: counter(line); display: inline-block;
  width: 2.5em; margin-inline-end: 1em; text-align: right; color: ${cssColor(colors.onSurfaceMuted)};
  opacity: 0.7; user-select: none; -webkit-user-select: none; }
pre.code > .ln { display: none; }
body.code-ln pre.code { display: flex; gap: 1em; }
body.code-ln pre.code > .ln { display: block; flex: none; text-align: right; color: ${cssColor(colors.onSurfaceMuted)};
  user-select: none; -webkit-user-select: none; }
body.code-ln pre.code > .ln > span { display: block; }
body.code-ln pre.code > code { flex: 1; }
pre.code[data-lang]::before { content: attr(data-lang); position: absolute; top: 4px; right: 8px;
  font-size: ${TypeSize.caption}px; color: ${cssColor(colors.onSurfaceMuted)}; }
pre.code.wrap code { white-space: pre-wrap; }
.math:not([data-rendered]) { color: ${cssColor(colors.onSurfaceMuted)}; }
div.math { display: block; text-align: center; margin: 1em 0; overflow-x: auto; }
div.math:not([data-rendered]) { white-space: pre-wrap; text-align: left; }
.math .katex { font-size: 1.1em; }
.katex-error { color: ${cssColor(colors.danger)}; }
.mermaid { margin: 1em 0; text-align: center; direction: ltr; overflow-x: auto; }
.mermaid:not([data-rendered]) { white-space: pre-wrap; text-align: left; font-family: ui-monospace, monospace;
  font-size: ${TypeSize.code}px; background: ${cssColor(colors.surfaceSunken)}; border-radius: ${Radius.m}px;
  padding: ${Spacing.s3}px; }
.mermaid svg { max-width: 100%; height: auto; }
.base-block { border: 1px dashed ${cssColor(colors.outline)}; border-radius: ${Radius.m}px; padding: ${Spacing.s2}px; }
`;
}
