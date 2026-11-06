// SPDX-License-Identifier: GPL-3.0-or-later

// Small text edits the stub makes on notes, and the checklist move the editor shows: a front
// matter value (MD-10, keys and order kept), and checking a checklist item, which sinks it with
// its subitems to the bottom (LRN-01). The core does the same on the real library. Pure code.

function eolOf(text: string): string {
  return text.indexOf('\r\n') >= 0 ? '\r\n' : '\n';
}

function yamlScalar(value: string): string {
  if (value.length === 0) {
    return '""';
  }
  if (/^[\w ./@+-]+$/.test(value) && !/^(true|false|null|yes|no|\d.*)$/i.test(value.trim()) &&
    value.trim() === value) {
    return value;
  }
  return JSON.stringify(value);
}

/**
 * Sets `key: value` in the front matter: the line is replaced in place (a block list under the
 * key goes too), or added at the end; a note without front matter gets one. An empty value
 * removes the key.
 */
export function setFrontmatterValue(text: string, key: string, value: string): string {
  return setFrontmatterLine(text, key, value.length === 0 ? '' : `${key}: ${yamlScalar(value)}`);
}

/** Sets a list in the front matter as a flow list ("tags: [lab, physics]"); an empty list removes the key. */
export function setFrontmatterList(text: string, key: string, values: string[]): string {
  const items = values.map((v: string) => /^[\w./@+-]+$/.test(v) && !/^(true|false|null|yes|no|\d.*)$/i.test(v) ? v :
    JSON.stringify(v));
  return setFrontmatterLine(text, key, values.length === 0 ? '' : `${key}: [${items.join(', ')}]`);
}

/** Puts `line` in place of the key's line (and a block list under it); '' removes the key. */
export function setFrontmatterLine(text: string, key: string, line: string): string {
  const eol = eolOf(text);
  const lines = text.split(/\r?\n/);
  if (lines.length > 1 && lines[0].trimEnd() === '---') {
    let end = -1;
    for (let i = 1; i < lines.length; i++) {
      const t = lines[i].trimEnd();
      if (t === '---' || t === '...') {
        end = i;
        break;
      }
    }
    if (end > 0) {
      for (let i = 1; i < end; i++) {
        const m = /^([^\s:#][^:]*):/.exec(lines[i]);
        if (m !== null && m[1].trim() === key) {
          let j = i + 1;
          while (j < end && /^(\s+-|\s{2,}\S)/.test(lines[j])) {
            j++;
          }
          const replacement = line.length === 0 ? [] : [line];
          const out = lines.slice(0, i).concat(replacement).concat(lines.slice(j));
          return out.join(eol);
        }
      }
      if (line.length === 0) {
        return text;
      }
      const out = lines.slice(0, end).concat([line]).concat(lines.slice(end));
      return out.join(eol);
    }
  }
  if (line.length === 0) {
    return text;
  }
  return `---${eol}${line}${eol}---${eol}${text}`;
}

const ITEM = /^(\s*)[-*+]\s+\[([ xX])\]\s?/;

function indentOf(line: string): number {
  const m = /^(\s*)/.exec(line);
  return m === null ? 0 : m[1].replace(/\t/g, '    ').length;
}

/**
 * Toggles the checklist item on `line` (0-based). Checking moves the item and its subitems to the
 * end of its list; unchecking moves it to the end of the open items (LRN-01 steps 4 and 5).
 * Subitems keep their own state. Returns the new text; other lines keep their order.
 */
export function toggleChecklistLine(text: string, line: number, moveChecked: boolean): string {
  const eol = eolOf(text);
  const lines = text.split(/\r?\n/);
  if (line < 0 || line >= lines.length) {
    return text;
  }
  const m = ITEM.exec(lines[line]);
  if (m === null) {
    return text;
  }
  const checking = m[2] === ' ';
  const toggled = lines[line].replace(/\[([ xX])\]/, checking ? '[x]' : '[ ]');
  const ind = indentOf(lines[line]);
  // The item's subtree: following lines indented deeper.
  let end = line + 1;
  while (end < lines.length && lines[end].trim().length > 0 && indentOf(lines[end]) > ind) {
    end++;
  }
  const block = [toggled].concat(lines.slice(line + 1, end));
  if (!moveChecked || ind > 0) {
    return lines.slice(0, line).concat(block).concat(lines.slice(end)).join(eol);
  }
  // The list around it: consecutive top-level items (with their subitems) at this indent.
  let first = line;
  while (first > 0 && lines[first - 1].trim().length > 0 &&
    (ITEM.test(lines[first - 1]) || indentOf(lines[first - 1]) > ind)) {
    first--;
  }
  let last = end;
  while (last < lines.length && lines[last].trim().length > 0 &&
    (ITEM.test(lines[last]) || indentOf(lines[last]) > ind)) {
    last++;
  }
  const rest = lines.slice(first, line).concat(lines.slice(end, last));
  // Split the rest into top-level items with their subitems.
  const open: string[] = [];
  const done: string[] = [];
  let i = 0;
  while (i < rest.length) {
    const mm = ITEM.exec(rest[i]);
    let j = i + 1;
    while (j < rest.length && indentOf(rest[j]) > ind) {
      j++;
    }
    const chunk = rest.slice(i, j);
    const target = mm !== null && mm[2] !== ' ' ? done : open;
    for (const c of chunk) {
      target.push(c);
    }
    i = j;
  }
  const list = checking ? open.concat(done).concat(block) : open.concat(block).concat(done);
  return lines.slice(0, first).concat(list).concat(lines.slice(last)).join(eol);
}

/** True when the note is a checklist (`type: checklist` in the front matter). */
export function isChecklist(text: string): boolean {
  if (!text.startsWith('---')) {
    return false;
  }
  const end = text.indexOf('\n---', 3);
  const fm = end < 0 ? '' : text.substring(0, end);
  return /(^|\n)type:\s*["']?checklist["']?\s*(\n|$)/.test(fm);
}

/** The text a new checklist starts with (LRN-01 step 1). */
export function checklistTemplate(title: string): string {
  return `---\ntype: checklist\n---\n# ${title}\n\n- [ ] `;
}

/** Checklist menu: "Uncheck all" and "Delete checked items" (LRN-01 step 8). */
export function uncheckAll(text: string): string {
  return text.split('\n').map((l: string) => ITEM.test(l) ? l.replace(/\[[xX]\]/, '[ ]') : l).join('\n');
}

export function deleteChecked(text: string): string {
  const lines = text.split('\n');
  const out: string[] = [];
  let skipDeeper = -1;
  for (const l of lines) {
    if (skipDeeper >= 0 && l.trim().length > 0 && indentOf(l) > skipDeeper) {
      continue;
    }
    skipDeeper = -1;
    const m = ITEM.exec(l);
    if (m !== null && m[2] !== ' ') {
      skipDeeper = indentOf(l);
      continue;
    }
    out.push(l);
  }
  return out.join('\n');
}

/** Pasting several lines into a checklist makes each one an item (LRN-01 step 7). */
export function linesAsItems(pasted: string): string {
  return pasted.split(/\r?\n/).map((l: string) => l.trim()).filter((l: string) => l.length > 0)
    .map((l: string) => ITEM.test(l) ? l : `- [ ] ${l.replace(/^[-*+]\s+/, '')}`).join('\n');
}

/** The smallest single replacement that turns `before` into `after`. */
export class TextChange {
  start: number;
  removed: number;
  insert: string;

  constructor(start: number, removed: number, insert: string) {
    this.start = start;
    this.removed = removed;
    this.insert = insert;
  }
}

export function diffText(before: string, after: string): TextChange {
  let s = 0;
  const max = Math.min(before.length, after.length);
  while (s < max && before.charCodeAt(s) === after.charCodeAt(s)) {
    s++;
  }
  let e = 0;
  while (e < max - s && before.charCodeAt(before.length - 1 - e) === after.charCodeAt(after.length - 1 - e)) {
    e++;
  }
  return new TextChange(s, before.length - s - e, after.substring(s, after.length - e));
}

/** 0-based line number of an offset. */
export function lineOfOffset(text: string, offset: number): number {
  let n = 0;
  let i = text.indexOf('\n');
  while (i >= 0 && i < offset) {
    n++;
    i = text.indexOf('\n', i + 1);
  }
  return n;
}

/** Start and end offsets of the line holding `offset`. */
export function lineBounds(text: string, offset: number): number[] {
  const start = text.lastIndexOf('\n', Math.max(0, offset - 1)) + 1;
  const s = offset === 0 ? 0 : start;
  let end = text.indexOf('\n', s);
  if (end < 0) {
    end = text.length;
  }
  return [s, end];
}
