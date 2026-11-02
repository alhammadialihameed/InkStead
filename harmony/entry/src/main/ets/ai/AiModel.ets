// SPDX-License-Identifier: GPL-3.0-or-later

import { AiAssistant, AiEngineConfig, AiLocalStatus, AiPassage } from 'libinkstead_ohos.so';

// Pure helpers of the AI screens (AUD-15 to AUD-17, AUD-20), without kits, so the local unit tests
// run them. The work itself (sources, prompts, HTTP, the log) is the core's.

/** A failure of an AI call: the core throws '<kind>|<detail>'; for 'http' the detail starts with the status. */
export class AiFailure {
  kind: string;
  detail: string;
  status: number;

  constructor(kind: string, detail: string, status: number) {
    this.kind = kind;
    this.detail = detail;
    this.status = status;
  }
}

const KINDS: string[] = ['notAvailable', 'http', 'network', 'blocked', 'noConsent', 'noText', 'badResponse', 'invalid',
  'library'];

export function parseFailure(message: string): AiFailure {
  const bar = message.indexOf('|');
  if (bar <= 0) {
    return new AiFailure('other', message, 0);
  }
  const kind = message.substring(0, bar);
  const detail = message.substring(bar + 1);
  if (KINDS.indexOf(kind) < 0) {
    return new AiFailure('other', message, 0);
  }
  if (kind === 'http') {
    // The core's text is "HTTP 401: <message>".
    const m = /^(?:HTTP\s+)?(\d{3})\s*:?\s*([\s\S]*)$/.exec(detail);
    if (m !== null) {
      return new AiFailure(kind, m[2], Number.parseInt(m[1]));
    }
  }
  return new AiFailure(kind, detail, 0);
}

export function failureOf(e: Object): AiFailure {
  if (e instanceof Error) {
    return parseFailure(e.message);
  }
  return new AiFailure('other', JSON.stringify(e), 0);
}

/** Text leaves the device. */
/** Whether this build of the core knows local models (older cores do not). */
export function hasLocalModels(ai: AiAssistant | undefined): boolean {
  return ai !== undefined && typeof ai.loadLocalModels === 'function';
}

/** A local answer model is loaded, so "Local model" can answer. */
export function localReady(s: AiLocalStatus): boolean {
  return s.runtime && s.chat !== undefined && s.chat !== null && s.chat.length > 0;
}

export function isExternal(engine: string): boolean {
  return engine === 'openai-compatible' || engine === 'own-server';
}

export function emptyConfig(): AiEngineConfig {
  const c: AiEngineConfig = { engine: 'off', name: '', baseUrl: '', model: '', adapter: '' };
  return c;
}

/**
 * Where "Insert" puts a summary in a Markdown note: after the front matter and a first "# Title"
 * line, as the core does.
 */
export function insertOffset(text: string): number {
  const lines: string[] = splitKeepingEnds(text);
  let offset = 0;
  let i = 0;
  if (lines.length > 0 && trimEol(lines[0]) === '---') {
    offset += lines[0].length;
    i = 1;
    while (i < lines.length) {
      const line = lines[i];
      offset += line.length;
      i++;
      const t = trimEol(line);
      if (t === '---' || t === '...') {
        break;
      }
    }
  }
  if (i < lines.length && lines[i].startsWith('# ')) {
    offset += lines[i].length;
  }
  return offset;
}

/** The text to insert at offset of text: blank lines around the summary. */
export function insertBlock(markdown: string, text: string, offset: number): string {
  let out = '';
  if (offset > 0) {
    if (!text.substring(0, offset).endsWith('\n')) {
      out += '\n';
    }
    out += '\n';
  }
  return out + markdown.trim() + '\n\n';
}

/** The offset where zero-based line starts, or the end of the text. */
export function offsetOfLine(text: string, line: number): number {
  let at = 0;
  for (let n = 0; n < line; n++) {
    const next = text.indexOf('\n', at);
    if (next < 0) {
      return text.length;
    }
    at = next + 1;
  }
  return at;
}

function trimEol(line: string): string {
  return line.replace(/[\r\n]+$/, '');
}

function splitKeepingEnds(text: string): string[] {
  const out: string[] = [];
  let start = 0;
  for (let i = 0; i < text.length; i++) {
    if (text.charAt(i) === '\n') {
      out.push(text.substring(start, i + 1));
      start = i + 1;
    }
  }
  if (start < text.length) {
    out.push(text.substring(start));
  }
  return out;
}

/** Right to left when most letters are Arabic or Hebrew (AUD-16). */
export function isMostlyRtl(text: string): boolean {
  let rtl = 0;
  let ltr = 0;
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    const ch = text.charAt(i);
    if ((c >= 0x05D0 && c <= 0x05EA) || (c >= 0x0620 && c <= 0x064A) || (c >= 0x0671 && c <= 0x06D3) ||
      (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFC)) {
      rtl++;
    } else if (ch.toLowerCase() !== ch.toUpperCase()) {
      ltr++;
    }
  }
  return rtl > ltr;
}

/** The name of an item path: the file name without .md or .ink. */
export function stem(path: string): string {
  const name = path.substring(path.lastIndexOf('/') + 1);
  if (name.endsWith('.md')) {
    return name.substring(0, name.length - 3);
  }
  if (name.endsWith('.ink')) {
    return name.substring(0, name.length - 4);
  }
  return name;
}

/** Folder of an item path, '' for the root. */
export function parentOf(path: string): string {
  const at = path.lastIndexOf('/');
  return at < 0 ? '' : path.substring(0, at);
}

/** m:ss (or h:mm:ss) for a moment in a recording. */
export function clock(ms: number): string {
  const s = Math.max(0, Math.floor(ms / 1000));
  const two = (n: number): string => n < 10 ? `0${n}` : `${n}`;
  if (s >= 3600) {
    return `${Math.floor(s / 3600)}:${two(Math.floor((s % 3600) / 60))}:${two(s % 60)}`;
  }
  return `${Math.floor(s / 60)}:${two(s % 60)}`;
}

/** Tags typed as "#private, #work" become private, work. */
export function parseTags(text: string): string[] {
  const out: string[] = [];
  text.split(/[\s,]+/).forEach((t: string) => {
    const tag = t.trim().replace(/^#+/, '');
    if (tag.length > 0 && out.indexOf(tag) < 0) {
      out.push(tag);
    }
  });
  return out;
}

export function parseFolders(text: string): string[] {
  const out: string[] = [];
  text.split(/[,\n]+/).forEach((t: string) => {
    const folder = t.trim().replace(/^\/+/, '').replace(/\/+$/, '');
    if (folder.length > 0 && out.indexOf(folder) < 0) {
      out.push(folder);
    }
  });
  return out;
}

/** The notebook a recording belongs to: Biology.ink/audio/r_1.m4a gives Biology.ink. */
export function notebookOfRecording(path: string): string {
  const at = path.indexOf('.ink/');
  return at < 0 ? '' : path.substring(0, at + 4);
}

/** Where a source card opens: the item path and, for a notebook, the page id. */
export class SourceTarget {
  path: string;
  pageId: string;
  line: number;
  page: number;

  constructor(path: string, pageId: string, line: number, page: number) {
    this.path = path;
    this.pageId = pageId;
    this.line = line;
    this.page = page;
  }
}

export function targetOf(p: AiPassage): SourceTarget {
  const a = p.anchor;
  const pageId = a.pageId === undefined || a.pageId === null ? '' : a.pageId;
  switch (a.kind) {
    case 'page':
      return new SourceTarget(p.path, pageId, -1, -1);
    case 'docPage':
      return new SourceTarget(p.path, '', -1, a.page);
    case 'time': {
      const rec = a.recording === undefined || a.recording === null ? p.path : a.recording;
      const notebook = notebookOfRecording(rec);
      return new SourceTarget(notebook.length > 0 ? notebook : p.path, pageId, -1, -1);
    }
    case 'line':
      return new SourceTarget(p.path, '', a.line, -1);
    default:
      return new SourceTarget(p.path, '', -1, -1);
  }
}

/** "Biology › Cells", "Lab, page 2" (pageLabel fills in the page), "Lecture, 12:34". */
export function passageName(p: AiPassage): string {
  const name = stem(p.path);
  const a = p.anchor;
  if (a.kind === 'line' && a.heading !== undefined && a.heading !== null && a.heading !== name) {
    return `${name} › ${a.heading}`;
  }
  if (a.kind === 'time') {
    return `${name}, ${clock(a.atMs)}`;
  }
  return name;
}
