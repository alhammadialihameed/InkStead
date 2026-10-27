// SPDX-License-Identifier: GPL-3.0-or-later

import { CalloutType, CodeSpan, MdBlock } from 'libinkstead_ohos.so';
import { blockSource, calloutBody } from './BlockModel';
import { resolveCallout, ResolvedCallout } from './Callouts';
import { escapeHtml } from './RenderJobs';

// HTML for rich blocks in the reading view and on slides (MD-13 to MD-17), in the shape the core's
// markdownHtml writes: Obsidian's callout classes, Pandoc's column divs, highlighted code with a
// line-number gutter, and math or Mermaid elements that RenderJobs fills from the render cache.
// Used by the stub renderer and kept in step with ReadingPage's CSS. Pure code, unit tested.

/** Code with highlight spans as <span style="color">, one <span class="line"> per line. */
export function codeHtml(lang: string, code: string, spans: CodeSpan[], numbered: boolean): string {
  const sorted = spans.slice().sort((a: CodeSpan, b: CodeSpan) => a.start - b.start);
  let body = '';
  let at = 0;
  for (const s of sorted) {
    if (s.start < at || s.end <= s.start) {
      continue;
    }
    body += escapeHtml(code.substring(at, s.start));
    const style = `color:${s.color}${s.bold ? ';font-weight:600' : ''}${s.italic ? ';font-style:italic' : ''}`;
    body += `<span style="${style}">${escapeHtml(code.substring(s.start, s.end))}</span>`;
    at = s.end;
  }
  body += escapeHtml(code.substring(at));
  // Spans never cross lines in what we write, so splitting the HTML on newlines is safe enough;
  // a span that does cross is closed and reopened by the browser's own repair.
  const lines = body.split('\n').map((l: string) => `<span class="line">${l}</span>`).join('\n');
  const label = lang.length > 0 ? ` data-lang="${escapeHtml(lang)}"` : '';
  return `<pre class="code${numbered ? ' numbered' : ''}"${label}><code>${lines}</code></pre>`;
}

/** A callout as Obsidian writes it; a foldable one is a <details>. */
export function calloutHtml(c: ResolvedCallout, title: string, fold: number, bodyHtml: string): string {
  const shown = title.trim().length > 0 ? escapeHtml(title.trim()) : escapeHtml(c.defaultTitle);
  const attrs = `class="callout" data-callout="${escapeHtml(c.type.name)}" data-callout-metadata="` +
    `${escapeHtml(c.meta)}" style="--callout-color:${c.color}"`;
  const head = `<span class="callout-icon" data-icon="${escapeHtml(c.type.icon)}"></span>` +
    `<span class="callout-title-inner">${shown}</span>`;
  const content = bodyHtml.trim().length > 0 ? `<div class="callout-content">${bodyHtml}</div>` : '';
  if (fold !== 0) {
    return `<details ${attrs}${fold > 0 ? ' open' : ''}><summary class="callout-title">${head}</summary>` +
      `${content}</details>`;
  }
  return `<div ${attrs}><div class="callout-title">${head}</div>${content}</div>`;
}

/** Pandoc columns: a flex row whose children take the given shares (MD-17). */
export function columnsHtml(widths: number[], columnHtml: string[]): string {
  let out = '<div class="columns">';
  for (let i = 0; i < columnHtml.length; i++) {
    const w = i < widths.length && widths[i] > 0 ? widths[i] : 1 / Math.max(1, columnHtml.length);
    out += `<div class="column" style="flex:${(w * 100).toFixed(2)} 1 0">${columnHtml[i]}</div>`;
  }
  return out + '</div>';
}

export function mathHtml(source: string, display: boolean): string {
  return display ? `<div class="math display">${escapeHtml(source)}</div>` :
    `<span class="math">${escapeHtml(source)}</span>`;
}

export function mermaidHtml(source: string): string {
  return `<div class="mermaid">${escapeHtml(source)}</div>`;
}

/** Inline `$…$` in already escaped HTML to math spans; `\$` stays a dollar sign. */
export function inlineMathHtml(escaped: string): string {
  return escaped.replace(/(^|[^\\$])\$([^$\s](?:[^$\n]*[^$\s\\])?)\$(?!\d)/g,
    (whole: string, lead: string, src: string) => `${lead}<span class="math">${src}</span>`);
}

/** Renders one top-level block; `inner` renders nested Markdown (callout bodies, columns). */
export function blockHtml(text: string, b: MdBlock, types: CalloutType[], dark: boolean, numbered: boolean,
  highlight: (lang: string, code: string, dark: boolean) => CodeSpan[], inner: (md: string) => string): string {
  switch (b.kind) {
    case 'math':
      return mathHtml(blockSource(text, b).trim(), true);
    case 'mermaid':
      return mermaidHtml(blockSource(text, b));
    case 'code': {
      const code = blockSource(text, b);
      const lang = b.info.trim().split(/\s+/)[0];
      return codeHtml(lang, code, highlight(lang, code, dark), numbered);
    }
    case 'callout': {
      const c = resolveCallout(b.info, types);
      return calloutHtml(c, b.title, b.fold, inner(calloutBody(text, b)));
    }
    case 'columns': {
      const widths: number[] = [];
      const parts: string[] = [];
      for (const col of b.columns) {
        widths.push(col.width);
        parts.push(inner(text.substring(col.start, col.end)));
      }
      return columnsHtml(widths, parts);
    }
    case 'div': {
      const cls = b.info.trim().length > 0 ? ` ${escapeHtml(b.info.trim())}` : '';
      return `<div class="fenced-div${cls}">${inner(blockSource(text, b))}</div>`;
    }
    case 'base':
    case 'dataview':
      return `<div class="base-block" data-kind="${b.kind}"><pre><code>${escapeHtml(blockSource(text, b))}` +
        '</code></pre></div>';
    default:
      return '';
  }
}

/** Markdown as plain lines for a block's picture in the live view: markers dropped, links as text. */
export function plainPreview(md: string, maxLines: number): string[] {
  const out: string[] = [];
  for (const raw of md.split('\n')) {
    if (out.length >= maxLines) {
      break;
    }
    let l = raw.replace(/^\s{0,3}#{1,6}\s+/, '').replace(/^\s{0,3}>\s?/, '');
    l = l.replace(/^(\s*)[-*+]\s+\[[ ]\]\s+/, '$1☐ ').replace(/^(\s*)[-*+]\s+\[[xX]\]\s+/, '$1☑ ');
    l = l.replace(/^(\s*)[-*+]\s+/, '$1• ');
    l = l.replace(/!?\[\[([^\]|]+)\|([^\]]+)\]\]/g, '$2').replace(/!?\[\[([^\]]+)\]\]/g, '$1');
    l = l.replace(/!?\[([^\]]*)\]\([^)]*\)/g, '$1');
    l = l.replace(/(\*\*|__|~~|==)(.+?)\1/g, '$2').replace(/(^|[^*])\*([^*\n]+)\*/g, '$1$2').replace(/`([^`]+)`/g, '$1');
    out.push(l);
  }
  while (out.length > 0 && out[out.length - 1].trim().length === 0) {
    out.pop();
  }
  return out;
}
