// SPDX-License-Identifier: GPL-3.0-or-later

import { CalloutType } from 'libinkstead_ohos.so';

// Callout types and aliases as in Obsidian (MD-16), and how a `[!type|meta]` resolves. The core
// returns the same list from calloutTypes() (built-ins plus the library's custom types); this
// table is the fallback for the stub and for a core without M6. Pure code, unit tested.

function t(name: string, aliases: string[], icon: string, color: string): CalloutType {
  return { name: name, aliases: aliases, icon: icon, color: color };
}

export const BUILTIN_CALLOUTS: CalloutType[] = [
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
];

/** Color names `[!note|yellow]` may use as metadata. */
const NAMED_COLORS: Map<string, string> = new Map<string, string>([
  ['red', '#D9304A'], ['orange', '#D86A00'], ['yellow', '#C9A100'], ['green', '#2E9E57'], ['cyan', '#2DB8B5'],
  ['blue', '#027AFF'], ['purple', '#8A63E8'], ['pink', '#D94F9B'], ['gray', '#8E8E8E'], ['grey', '#8E8E8E']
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
        color: typeof c.color === 'string' && /^#[0-9a-fA-F]{6}$/.test(c.color) ? c.color : '#8E8E8E'
      });
    }
  } catch (e) {
    return [];
  }
  return out;
}

/** The text a new callout of this type starts with, for the formatting bar. */
export function calloutSnippet(type: string, title: string): string {
  const head = title.length > 0 ? `> [!${type}] ${title}` : `> [!${type}]`;
  return `${head}\n> `;
}

/** '#RRGGBB' with an alpha (0..1) in ArkUI order, '#AARRGGBB'. */
export function withAlpha(color: string, alpha: number): string {
  const hex = color.startsWith('#') ? color.substring(1) : color;
  const rgb = hex.length === 8 ? hex.substring(2) : hex;
  const a = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).toUpperCase();
  return `#${a.length < 2 ? '0' + a : a}${rgb.toUpperCase()}`;
}
