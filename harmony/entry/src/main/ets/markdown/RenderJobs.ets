// SPDX-License-Identifier: GPL-3.0-or-later

import { hashText } from './BlockModel';

// Formulas and diagrams in the reading view and on slides (MD-13, MD-14, Q-MD-3). The core's
// markdownHtml writes <span class="math" data-key="..">source</span> and
// <div class="mermaid" data-key="..">source</div>, already filled when the render cache has the
// output. This file finds the ones still holding source, describes them as jobs for the render
// service, and puts the results in. Pure code, unit tested.

export class RenderJob {
  /** 'math' or 'mermaid'. */
  kind: string;
  source: string;
  display: boolean;
  /** The cache key: the core's data-key when it wrote one, else our own. */
  key: string;

  constructor(kind: string, source: string, display: boolean, key: string) {
    this.kind = kind;
    this.source = source;
    this.display = display;
    this.key = key;
  }
}

export function unescapeHtml(s: string): string {
  return s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, '\'')
    .replace(/&#x27;/g, '\'').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&');
}

export function escapeHtml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

/** Our key for a job when the core gave none: kind, theme and a hash of the source. */
export function renderKey(kind: string, source: string, display: boolean, theme: string): string {
  return `${kind}${display ? 'D' : ''}-${theme}-${hashText(source)}`;
}

// The element, its attributes and its content. Content never holds a nested element of the
// same name before it is filled (source is escaped text).
const ELEMENT = /<(span|div)\s([^>]*class="[^"]*\b(math|mermaid)\b[^"]*"[^>]*)>([\s\S]*?)<\/\1>/g;

function attr(attrs: string, name: string): string {
  const m = new RegExp(`\\b${name}="([^"]*)"`).exec(attrs);
  return m === null ? '' : unescapeHtml(m[1]);
}

function isFilled(kind: string, inner: string): boolean {
  return kind === 'math' ? inner.indexOf('class="katex') >= 0 : inner.indexOf('<svg') >= 0;
}

/** The formulas and diagrams in `html` that still show their source. */
export function collectJobs(html: string, theme: string): RenderJob[] {
  const out: RenderJob[] = [];
  const seen = new Set<string>();
  const re = new RegExp(ELEMENT.source, 'g');
  let m = re.exec(html);
  while (m !== null) {
    const kind = m[3];
    const inner = m[4];
    if (!isFilled(kind, inner)) {
      const source = unescapeHtml(inner).trim();
      const cls = attr(m[2], 'class');
      const display = m[1] === 'div' || cls.indexOf('display') >= 0;
      const given = attr(m[2], 'data-key');
      const key = given.length > 0 ? given : renderKey(kind, source, display, theme);
      if (source.length > 0 && !seen.has(key)) {
        seen.add(key);
        out.push(new RenderJob(kind, source, display, key));
      }
    }
    m = re.exec(html);
  }
  return out;
}

/**
 * Puts rendered output in place of the source. `lookup` gets the job key (data-key or ours) and
 * returns the output, or '' to leave the source showing (the CSS shows it as code).
 */
export function fillRendered(html: string, theme: string, lookup: (key: string) => string): string {
  const re = new RegExp(ELEMENT.source, 'g');
  return html.replace(re, (whole: string, tag: string, attrs: string, kind: string, inner: string): string => {
    if (isFilled(kind, inner)) {
      return whole;
    }
    const source = unescapeHtml(inner).trim();
    const display = tag === 'div' || attr(attrs, 'class').indexOf('display') >= 0;
    const given = attr(attrs, 'data-key');
    const key = given.length > 0 ? given : renderKey(kind, source, display, theme);
    const out = lookup(key);
    if (out.length === 0) {
      return whole;
    }
    return `<${tag} ${attrs} data-rendered="1">${out}</${tag}>`;
  });
}

/** The rendered output stored in the cache: KaTeX HTML+MathML, or Mermaid SVG. */
export class RenderResult {
  ok: boolean = false;
  output: string = '';
  error: string = '';
  width: number = 0;
  height: number = 0;
}

/** Parses what the render page reports back (JSON from the page script). */
export function parseRenderResult(json: string): RenderResult {
  const r = new RenderResult();
  try {
    const o = JSON.parse(json) as RenderResult;
    r.ok = o.ok === true;
    r.output = typeof o.output === 'string' ? o.output : '';
    r.error = typeof o.error === 'string' ? o.error : '';
    r.width = typeof o.width === 'number' ? o.width : 0;
    r.height = typeof o.height === 'number' ? o.height : 0;
  } catch (e) {
    r.error = 'unreadable result';
  }
  return r;
}

/**
 * A render cache entry as a result. The cache holds the plain KaTeX HTML or Mermaid SVG, because
 * the core inlines it into markdownHtml by data-key; entries an earlier build stored as result
 * JSON are still read.
 */
export function cachedRenderResult(value: string): RenderResult {
  if (value.startsWith('{"ok":')) {
    return parseRenderResult(value);
  }
  const r = new RenderResult();
  r.ok = value.length > 0;
  r.output = value;
  return r;
}

/** Mermaid "base" theme variables from the app's colors (MD-14 step 4), as JSON. */
export class MermaidTheme {
  // ink-content-begin: a Mermaid diagram's theme, rendered into the note as a picture
  background: string = '#FFFFFF';
  primaryColor: string = '#FFFFFF';
  primaryTextColor: string = '#1B1B1B';
  primaryBorderColor: string = '#5F6B6D';
  lineColor: string = '#5F6B6D';
  secondaryColor: string = '#F2F4F4';
  tertiaryColor: string = '#E6ECEC';
  // ink-content-end
  fontFamily: string = 'HarmonyOS Sans, sans-serif';
  fontSize: string = '15px';
}

/** '#AARRGGBB' or '#RRGGBB' to '#RRGGBB' (Mermaid wants plain CSS colors). */
export function plainHex(color: string): string {
  const h = color.startsWith('#') ? color.substring(1) : color;
  return `#${h.length === 8 ? h.substring(2) : h}`;
}

export function mermaidTheme(surface: string, onSurface: string, outline: string, accentContainer: string,
  sunken: string): MermaidTheme {
  const t = new MermaidTheme();
  t.background = plainHex(surface);
  t.primaryColor = plainHex(accentContainer);
  t.primaryTextColor = plainHex(onSurface);
  t.primaryBorderColor = plainHex(outline);
  t.lineColor = plainHex(onSurface);
  t.secondaryColor = plainHex(sunken);
  t.tertiaryColor = plainHex(surface);
  return t;
}

/** The job as the render page takes it (window.inksteadRender in tools/render-service). */
export class PageJob {
  id: string;
  kind: string;
  source: string;
  display: boolean;
  dark: boolean;
  macros: string;
  theme: MermaidTheme;
  /** Pixel width the snapshot is made at, 0 for no snapshot. */
  width: number;

  constructor(id: string, kind: string, source: string, display: boolean, dark: boolean, macros: string,
    theme: MermaidTheme, width: number) {
    this.id = id;
    this.kind = kind;
    this.source = source;
    this.display = display;
    this.dark = dark;
    this.macros = macros;
    this.theme = theme;
    this.width = width;
  }
}

/**
 * The script that starts a job in the render page. The page reports back through the
 * `inksteadHost.done(id, json)` proxy. When the page has no inksteadRender of its own (an older
 * tools/render-service), the KaTeX and Mermaid APIs are called directly.
 */
export function jobScript(job: PageJob): string {
  const payload = JSON.stringify(job);
  return `(function(){var job=${payload};` +
    `function send(r){try{inksteadHost.done(job.id, JSON.stringify(r));}catch(e){}}` +
    `function fail(e){send({ok:false,output:'',error:String(e&&e.message||e),width:0,height:0});}` +
    `try{if(window.inksteadRender){Promise.resolve(window.inksteadRender(job)).then(send,fail);return;}` +
    `var box=document.getElementById('out');if(!box){box=document.createElement('div');box.id='out';` +
    `document.body.appendChild(box);}box.style.cssText='display:inline-block;padding:4px;font-size:18px;';` +
    `if(job.kind==='math'){var macros={};try{macros=JSON.parse(job.macros||'{}');}catch(e){}` +
    `var html=katex.renderToString(job.source,{displayMode:job.display,output:'htmlAndMathml',` +
    `throwOnError:true,macros:macros,trust:false});box.innerHTML=html;` +
    `var kd=box.querySelector('.katex-display');if(kd){kd.style.margin='0';}var r=box.getBoundingClientRect();` +
    `send({ok:true,output:html,error:'',width:Math.ceil(r.width),height:Math.ceil(r.height)});}` +
    `else{mermaid.initialize({startOnLoad:false,securityLevel:'strict',theme:'base',` +
    `themeVariables:job.theme,htmlLabels:false,flowchart:{htmlLabels:false}});` +
    `mermaid.render('m'+job.id.replace(/[^a-z0-9]/gi,''),job.source).then(function(o){box.innerHTML=o.svg;` +
    `var r=box.getBoundingClientRect();send({ok:true,output:o.svg,error:'',width:Math.ceil(r.width),` +
    `height:Math.ceil(r.height)});},fail);}}catch(e){fail(e);}})();`;
}

/**
 * The origin the render page is served from: RenderHost answers every request under it from
 * rawfile/render, so the page's policy ('self') covers exactly the packaged files, as on the
 * other platforms (a URL scheme handler on iOS, WebViewAssetLoader on Android).
 */
export const RENDER_ORIGIN = 'https://render.inkstead.invalid/';

/** The rawfile path ('render/...') for a URL under RENDER_ORIGIN, or '' for any other URL. */
export function renderAssetPath(url: string): string {
  if (!url.startsWith(RENDER_ORIGIN)) {
    return '';
  }
  let path = url.substring(RENDER_ORIGIN.length).split('#')[0].split('?')[0];
  try {
    path = decodeURIComponent(path);
  } catch (e) {
    return '';
  }
  if (path.length === 0 || path.startsWith('/') || path.split('/').indexOf('..') >= 0) {
    return '';
  }
  return `render/${path}`;
}

/** Content type of a packaged render file, from its extension. */
export function renderMime(path: string): string {
  const dot = path.lastIndexOf('.');
  const ext = dot >= 0 ? path.substring(dot + 1).toLowerCase() : '';
  switch (ext) {
    case 'html':
      return 'text/html';
    case 'js':
      return 'text/javascript';
    case 'css':
      return 'text/css';
    case 'json':
      return 'application/json';
    case 'svg':
      return 'image/svg+xml';
    case 'woff2':
      return 'font/woff2';
    case 'woff':
      return 'font/woff';
    case 'ttf':
      return 'font/ttf';
    default:
      return 'application/octet-stream';
  }
}

/**
 * The fallback page when tools/render-service is not packaged in rawfile/render: loads the vendor
 * copies of KaTeX and Mermaid from the same folder. It is loaded with RENDER_ORIGIN as its base;
 * requests to anything else are blocked by the Web component (see RenderHost.ets).
 */
export function fallbackRenderPage(dark: boolean): string {
  const bg = dark ? '#1B1F20' : '#FFFFFF'; // ink-content: a Mermaid diagram's theme, rendered into the note as a picture
  return '<!doctype html><html><head><meta charset="utf-8">' +
    '<link rel="stylesheet" href="vendor/katex/katex.min.css">' +
    '<script src="vendor/katex/katex.min.js"></script>' +
    '<script src="vendor/mermaid/mermaid.min.js"></script>' +
    `<style>html,body{margin:0;padding:0;background:${bg};}#out{display:inline-block;padding:4px;}</style>` +
    '</head><body><div id="out"></div></body></html>';
}
