// SPDX-License-Identifier: GPL-3.0-or-later

import { NoteProperty } from 'libinkstead_ohos.so';
import { isStatusKey, nextStatus, parseDate } from '../knowledge/Flow3Logic';
import { setFrontmatterList, setFrontmatterValue } from '../knowledge/TextEdits';

// Flow 3 (Write A1): the note's properties as a line of chips under its title, in place of the
// front matter, which shows again when the cursor goes into it. The status chip moves the status
// on (Planned, Draft, In review, Done); Note info adds a property or a tag. Pure code, unit
// tested (the same rules as Android's PropertyChipLine and BlockSegments).

/** One chip of the line: kind is 'status', 'tag', 'date' or 'plain'; value as the note has it. */
export class PropChip {
  key: string;
  value: string;
  kind: string;

  constructor(key: string, value: string, kind: string) {
    this.key = key;
    this.value = value;
    this.kind = kind;
  }
}

/** A property's values: a list's items, or the value itself (none when empty). */
export function propertyValues(value: string): string[] {
  const v = value.trim();
  if (v.startsWith('[') && v.endsWith(']')) {
    try {
      const list = JSON.parse(v) as string[];
      if (Array.isArray(list)) {
        return list.map((x: string) => `${x}`.trim()).filter((x: string) => x.length > 0);
      }
    } catch (e) {
      return v.substring(1, v.length - 1).split(',').map((x: string) => x.trim()).filter((x: string) => x.length > 0);
    }
  }
  return v.length > 0 ? [v] : [];
}

/** The chips in the properties' order: the status, each tag, each value (dates as dates). */
export function propertyChips(props: NoteProperty[]): PropChip[] {
  const out: PropChip[] = [];
  for (const p of props) {
    const key = p.key.toLowerCase();
    if (isStatusKey(p.key)) {
      if (p.value.trim().length > 0) {
        out.push(new PropChip(p.key, p.value.trim(), 'status'));
      }
    } else if (key === 'tags' || key === 'tag') {
      propertyValues(p.value).forEach((t: string) => out.push(new PropChip(p.key, t.replace(/^#/, ''), 'tag')));
    } else {
      propertyValues(p.value).forEach((v: string) => out.push(new PropChip(p.key, v, parseDate(v).length > 0 ? 'date' :
        'plain')));
    }
  }
  return out;
}

/** Where the front matter ends: the offset of the line break after its closing line; -1 without one. */
export function frontMatterEnd(text: string): number {
  if (!text.startsWith('---\n') && !text.startsWith('---\r\n')) {
    return -1;
  }
  let pos = text.indexOf('\n') + 1;
  while (pos > 0 && pos <= text.length) {
    let nl = text.indexOf('\n', pos);
    if (nl < 0) {
      nl = text.length;
    }
    const line = text.substring(pos, nl).replace(/\r$/, '');
    if (line === '---' || line === '...') {
      return nl;
    }
    if (nl >= text.length) {
      return -1;
    }
    pos = nl + 1;
  }
  return -1;
}

/**
 * Where the chip line goes: at the end of the `# Title` line right after the front matter, else
 * at the end of the front matter; -1 for a note without front matter.
 */
export function chipLineAt(text: string): number {
  const end = frontMatterEnd(text);
  if (end < 0 || end >= text.length) {
    return end;
  }
  let nl = text.indexOf('\n', end + 1);
  if (nl < 0) {
    nl = text.length;
  }
  return /^#[ \t]/.test(text.substring(end + 1, nl)) ? nl : end;
}

/** The text with the status moved on, and the new status. */
export function cycleStatus(text: string, current: string): string[] {
  const next = nextStatus(current);
  return [setFrontmatterValue(text, 'status', next), next];
}

/** A property name as a YAML key: spaces become underscores; '' when it cannot be one. */
export function propertyKey(name: string): string {
  const key = name.trim().replace(/\s+/g, '_');
  return key.length > 0 && !/[:#{}\[\],"']/.test(key) ? key : '';
}

/** A tag as typed, without its "#"; '' when it cannot be one. */
export function cleanTag(raw: string): string {
  const t = raw.trim().replace(/^#+/, '');
  return t.length > 0 && !/[\s,\[\]{}]/.test(t) ? t : '';
}

/** The text with the tag added to the `tags` list; the same text when the note has it. */
export function withTag(text: string, props: NoteProperty[], tag: string): string {
  const p = props.find((x: NoteProperty) => x.key === 'tags');
  const now = p !== undefined ? propertyValues(p.value).map((t: string) => t.replace(/^#/, '')) : [];
  if (now.some((t: string) => t.toLowerCase() === tag.toLowerCase())) {
    return text;
  }
  return setFrontmatterList(text, 'tags', now.concat([tag]));
}
