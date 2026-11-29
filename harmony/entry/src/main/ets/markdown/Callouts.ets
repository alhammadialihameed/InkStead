// SPDX-License-Identifier: GPL-3.0-or-later

import { CalloutType } from 'libinkstead_ohos.so';

// Callout types and aliases as in Obsidian (MD-16), and how a `[!type|meta]` resolves. The core
// returns the same list from calloutTypes() (built-ins plus the library's custom types); this
// table is the fallback for the stub and for a core without M6. Pure code, unit tested.

function t(name: string, aliases: string[], icon: string, color: string): CalloutType {
  return { name: name, aliases: aliases, icon: icon, color: color };
}

export const BUILTIN_CALLOUTS: CalloutType[] = [
  // ink-content-begin: Obsidian callout colors, part of the note's Markdown
  t('note', [], 'pencil', '#027AFF'),
  t('abstract', ['summary', 'tldr'], 'clipboard', '#2DB8B5'),
  t('info', [], 'info', '#027AFF'),
  t('todo', [], 'checkCircle', '#027AFF'),
  t('tip', ['hint', 'important'], 'flame', '#2DB8B5'),
  t('success', ['check', 'done'], 'check', '#2E9E57'),
  t('question', ['help', 'faq'], 'help', '#D86A00'),
  t('warning', ['caution', 'attention'], 'alert', '#D86A00'),
  t('failure', ['fail', 'missing'], 'cross', '#D9304A'),
  t('danger', ['error'], 'zap', '#D9304A'),
  t('bug', [], 'bug', '#D9304A'),
  t('example', [], 'list', '#8A63E8'),
  t('quote', ['cite'], 'quote', '#8E8E8E')
  // ink-content-end
];

/** Flow 3 M6 (Ali, 26 Nov 2026): the callout list shows the design's six first; the rest under "More types…". */
export const MAIN_CALLOUTS: string[] = ['note', 'tip', 'warning', 'danger', 'example', 'quote'];

/** The callouts shown first (in MAIN_CALLOUTS order) or the rest, from `all`. */
export function calloutsShown(all: CalloutType[], main: boolean): CalloutType[] {
  if (main) {
    return MAIN_CALLOUTS.map((n: string) => all.find((t: CalloutType) => t.name === n))
      .filter((t: CalloutType | undefined) => t !== undefined) as CalloutType[];
  }
  return all.filter((t: CalloutType) => MAIN_CALLOUTS.indexOf(t.name) < 0);
}

/** Color names `[!note|yellow]` may use as metadata. */
const NAMED_COLORS: Map<string, string> = new Map<string, string>([
  ['red', '#D9304A'], ['orange', '#D86A00'], ['yellow', '#C9A100'], ['green', '#2E9E57'], ['cyan', '#2DB8B5'], // ink-content: Obsidian callout colors, part of the note's Markdown
  ['blue', '#027AFF'], ['purple', '#8A63E8'], ['pink', '#D94F9B'], ['gray', '#8E8E8E'], ['grey', '#8E8E8E'] // ink-content: Obsidian callout colors, part of the note's Markdown
]);

export class ResolvedCallout {
  /** The canonical type, after aliases; unknown types become note. */
  type: CalloutType;
  /** What was written, lowercased, without metadata. */
  written: string;
  /** Text after '|', unchanged. */
  meta: string;
  /** The color to draw: the metadata color when it is a known color name, else the type's. */
  color: string;
  /** The title to show when the callout has none of its own. */
  defaultTitle: string;
  known: boolean;

  constructor(type: CalloutType, written: string, meta: string, color: string, defaultTitle: string, known: boolean) {
    this.type = type;
    this.written = written;
    this.meta = meta;
    this.color = color;
    this.defaultTitle = defaultTitle;
    this.known = known;
  }
}

function capitalize(s: string): string {
  return s.length === 0 ? s : s.charAt(0).toUpperCase() + s.substring(1);
}

/** Finds a type by name or alias, case-insensitive. Custom types come first in `types`. */
export function findCallout(name: string, types: CalloutType[]): CalloutType | undefined {
  const n = name.trim().toLowerCase();
  for (const c of types) {
    if (c.name.toLowerCase() === n || c.aliases.some((a: string) => a.toLowerCase() === n)) {
      return c;
    }
  }
  return undefined;
}

/** Resolves "warning", "NOTE", "note|yellow" or "my-type" against `types` (built-ins as fallback). */
export function resolveCallout(info: string, types: CalloutType[]): ResolvedCallout {
  const bar = info.indexOf('|');
  const written = (bar < 0 ? info : info.substring(0, bar)).trim().toLowerCase();
  const meta = bar < 0 ? '' : info.substring(bar + 1).trim();
  let found = findCallout(written, types);
  if (found === undefined && types !== BUILTIN_CALLOUTS) {
    found = findCallout(written, BUILTIN_CALLOUTS);
  }
  const known = found !== undefined;
  const type = found ?? BUILTIN_CALLOUTS[0];
  const metaColor = NAMED_COLORS.get(meta.toLowerCase());
  const color = metaColor ?? (/^#[0-9a-fA-F]{6}$/.test(meta) ? meta : type.color);
  return new ResolvedCallout(type, written, meta, color, capitalize(written.length > 0 ? written : type.name), known);
}

/**
 * Custom types from the synced setting `markdown.callouts`: a JSON array of
 * { name, icon, color, aliases }. Malformed entries are skipped.
 */
export function parseCustomCallouts(json: string): CalloutType[] {
  const out: CalloutType[] = [];
  if (json.trim().length === 0) {
    return out;
  }
  try {
    const list = JSON.parse(json) as CalloutType[];
    if (!Array.isArray(list)) {
      return out;
    }
    for (const c of list) {
      if (typeof c.name !== 'string' || c.name.trim().length === 0) {
        continue;
      }
      const aliases: string[] = Array.isArray(c.aliases) ? c.aliases.filter((a: string) => typeof a === 'string') : [];
      out.push({
        name: c.name.trim().toLowerCase(),
        aliases: aliases,
        icon: typeof c.icon === 'string' && c.icon.length > 0 ? c.icon : 'pencil',
        color: typeof c.color === 'string' && /^#[0-9a-fA-F]{6}$/.test(c.color) ? c.color : '#8E8E8E' // ink-content: Obsidian callout colors, part of the note's Markdown
      });
    }
  } catch (e) {
    return [];
  }
  return out;
}

/** The text a new callout of this type starts with, for the formatting bar. */
export function calloutSnippet(type: string, title: string, foldable: boolean = false): string {
  // Flow 3 (owner-kept row): a foldable callout starts folded, `[!type]-`.
  const mark = `[!${type}]${foldable ? '-' : ''}`;
  const head = title.length > 0 ? `> ${mark} ${title}` : `> ${mark}`;
  return `${head}\n> `;
}

/** Flow 3, Insert › Embed a note or file: `![[` on a line of its own, where the note picker opens. */
export const EMBED_START: string = '![[';

