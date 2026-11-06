// SPDX-License-Identifier: GPL-3.0-or-later

// What the database screens (flow 3, Views A1 to A4) read from and write into a `.base` file: a
// view's columns (`order`), sort, filters and grouping. The core runs the query and never
// rewrites the file; these edits change only the lines of the key they are about, so keys
// Inkstead does not know stay as they were. The same rules as Android's BaseFile and the iPad's.
// Pure code, unit tested.

/** One key and its value in a YAML mapping. */
export class BaseYamlPair {
  key: string;
  value: BaseYaml;

  constructor(key: string, value: BaseYaml) {
    this.key = key;
    this.value = value;
  }
}

/** A small YAML value: what the keys of a view hold. kind is 'scalar', 'items' or 'pairs'. */
export class BaseYaml {
  kind: string;
  value: string = '';
  list: BaseYaml[] = [];
  pairs: BaseYamlPair[] = [];

  constructor(kind: string) {
    this.kind = kind;
  }

  static scalar(value: string): BaseYaml {
    const y = new BaseYaml('scalar');
    y.value = value;
    return y;
  }

  static items(list: BaseYaml[]): BaseYaml {
    const y = new BaseYaml('items');
    y.list = list;
    return y;
  }

  static pairsOf(pairs: BaseYamlPair[]): BaseYaml {
    const y = new BaseYaml('pairs');
    y.pairs = pairs;
    return y;
  }

  /** The scalar's text; undefined for a list or a mapping. */
  scalarValue(): string | undefined {
    return this.kind === 'scalar' ? this.value : undefined;
  }

  /** A list's items; a scalar is a list of one (none when empty), a mapping a list of itself. */
  itemsOf(): BaseYaml[] {
    if (this.kind === 'items') {
      return this.list;
    }
    if (this.kind === 'scalar') {
      return this.value.length === 0 ? [] : [this as BaseYaml];
    }
    return [this as BaseYaml];
  }

  get(key: string): BaseYaml | undefined {
    if (this.kind !== 'pairs') {
      return undefined;
    }
    const p = this.pairs.find((x: BaseYamlPair) => x.key === key);
    return p !== undefined ? p.value : undefined;
  }
}

/** A view's lines: start until end, the dash at indent, its keys at keyIndent. */
export class ViewSpan {
  start: number;
  end: number;
  indent: number;
  keyIndent: number;

  constructor(start: number, end: number, indent: number, keyIndent: number) {
    this.start = start;
    this.end = end;
    this.indent = indent;
    this.keyIndent = keyIndent;
  }
}

/** A view's first sort: the property and whether it runs Z to A. */
export class BaseSortKey {
  property: string;
  descending: boolean;

  constructor(property: string, descending: boolean) {
    this.property = property;
    this.descending = descending;
  }
}

const VIEWS = /^views\s*:\s*(#.*)?$/;
const RESERVED: string[] = ['true', 'false', 'null', 'yes', 'no', 'on', 'off', '~'];

function indentOf(line: string): number {
  let n = 0;
  while (n < line.length && line.charAt(n) === ' ') {
    n++;
  }
  return n;
}

function isBlankLine(line: string): boolean {
  const t = line.trim();
  return t.length === 0 || t.startsWith('#');
}

function isItem(line: string): boolean {
  const t = line.trim();
  return t === '-' || t.startsWith('- ');
}

function escapeRegex(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function spaces(n: number): string {
  return n > 0 ? ' '.repeat(n) : '';
}

/** The text before a comment (a # after a space, outside quotes). */
export function stripComment(text: string): string {
  let quote = '';
  let previous = ' ';
  for (let i = 0; i < text.length; i++) {
    const c = text.charAt(i);
    if (quote.length > 0) {
      if (c === quote) {
        quote = '';
      }
    } else if (c === '\'' || c === '"') {
      quote = c;
    } else if (c === '#' && previous === ' ') {
      return text.substring(0, i);
    }
    previous = c;
  }
  return text;
}

export function unquote(raw: string): string {
  const v = raw.trim();
  if (v.length >= 2 && v.startsWith('\'') && v.endsWith('\'')) {
    return v.substring(1, v.length - 1).replace(/''/g, '\'');
  }
  if (v.length >= 2 && v.startsWith('"') && v.endsWith('"')) {
    return v.substring(1, v.length - 1).replace(/\\"/g, '"').replace(/\\\\/g, '\\');
  }
  return v;
}

/** Splits a flow list's items at top-level commas. */
function splitFlow(body: string): string[] {
  const parts: string[] = [];
  let current = '';
  let quote = '';
  let depth = 0;
  for (let i = 0; i < body.length; i++) {
    const c = body.charAt(i);
    if (quote.length > 0) {
      if (c === quote) {
        quote = '';
      }
    } else if (c === '\'' || c === '"') {
      quote = c;
    } else if (c === '[' || c === '{' || c === '(') {
      depth++;
    } else if (c === ']' || c === '}' || c === ')') {
      depth--;
    } else if (c === ',' && depth === 0) {
      parts.push(current);
      current = '';
      continue;
    }
    current += c;
  }
  if (current.trim().length > 0) {
    parts.push(current);
  }
  return parts.map((p: string) => p.trim());
}

/** The colon that ends a mapping key (outside quotes, followed by a space or the end); -1 if none. */
function mapColon(line: string): number {
  let quote = '';
  for (let i = 0; i < line.length; i++) {
    const c = line.charAt(i);
    if (quote.length > 0) {
      if (c === quote) {
        quote = '';
      }
    } else if (c === '\'' || c === '"') {
      quote = c;
    } else if (c === ':' && (i + 1 === line.length || line.charAt(i + 1) === ' ')) {
      return i;
    }
  }
  return -1;
}

export function parseInline(text: string): BaseYaml {
  const v = text.trim();
  if (v.startsWith('[') && v.endsWith(']')) {
    return BaseYaml.items(splitFlow(v.substring(1, v.length - 1)).map((p: string) => parseInline(p)));
  }
  if (v.startsWith('{') && v.endsWith('}')) {
    const pairs: BaseYamlPair[] = [];
    for (const part of splitFlow(v.substring(1, v.length - 1))) {
      const colon = mapColon(part);
      if (colon >= 0) {
        pairs.push(new BaseYamlPair(unquote(part.substring(0, colon)), parseInline(part.substring(colon + 1))));
      }
    }
    return BaseYaml.pairsOf(pairs);
  }
  return BaseYaml.scalar(unquote(v));
}

function parseBlock(lines: string[], index: number[], indent: number): BaseYaml {
  if (index[0] >= lines.length) {
    return BaseYaml.scalar('');
  }
  if (isItem(lines[index[0]])) {
    const items: BaseYaml[] = [];
    while (index[0] < lines.length && indentOf(lines[index[0]]) === indent && isItem(lines[index[0]])) {
      const line = lines[index[0]];
      const after = line.substring(indent + 1);
      const rest = after.trim();
      const restIndent = indent + 1 + indentOf(after);
      index[0]++;
      if (rest.length === 0) {
        if (index[0] < lines.length && indentOf(lines[index[0]]) > indent) {
          items.push(parseBlock(lines, index, indentOf(lines[index[0]])));
        } else {
          items.push(BaseYaml.scalar(''));
        }
      } else if (mapColon(stripComment(rest)) >= 0 && !rest.startsWith('\'') && !rest.startsWith('"')) {
        // A map item: "- property: x" and keys under it.
        const nested: string[] = [spaces(restIndent) + rest];
        while (index[0] < lines.length && indentOf(lines[index[0]]) >= restIndent &&
          !(indentOf(lines[index[0]]) === indent && isItem(lines[index[0]]))) {
          nested.push(lines[index[0]]);
          index[0]++;
        }
        items.push(parseBlock(nested, [0], restIndent));
      } else {
        items.push(parseInline(stripComment(rest)));
      }
    }
    return BaseYaml.items(items);
  }
  const pairs: BaseYamlPair[] = [];
  while (index[0] < lines.length && indentOf(lines[index[0]]) === indent && !isItem(lines[index[0]])) {
    const line = lines[index[0]].substring(indent);
    index[0]++;
    const colon = mapColon(line);
    if (colon < 0) {
      continue;
    }
    const key = unquote(line.substring(0, colon));
    const inline = stripComment(line.substring(colon + 1)).trim();
    if (inline.length > 0) {
      pairs.push(new BaseYamlPair(key, parseInline(inline)));
    } else if (index[0] < lines.length && (indentOf(lines[index[0]]) > indent ||
      (indentOf(lines[index[0]]) === indent && isItem(lines[index[0]])))) {
      pairs.push(new BaseYamlPair(key, parseBlock(lines, index, indentOf(lines[index[0]]))));
    } else {
      pairs.push(new BaseYamlPair(key, BaseYaml.scalar('')));
    }
  }
  return BaseYaml.pairsOf(pairs);
}

/** A scalar as YAML: plain when that reads back the same, else in single quotes. */
export function quoted(value: string): string {
  const plain = /^[A-Za-z0-9_][A-Za-z0-9_. /()-]*$/.test(value) && RESERVED.indexOf(value.toLowerCase()) < 0 &&
    !value.endsWith(' ');
  return plain ? value : `'${value.replace(/'/g, '\'\'')}'`;
}

export function emitYaml(key: string, value: BaseYaml, indent: number): string[] {
  const pad = spaces(indent);
  if (value.kind === 'scalar') {
    return [`${pad}${quoted(key)}: ${quoted(value.value)}`];
  }
  if (value.kind === 'items') {
    if (value.list.length === 0) {
      return [`${pad}${quoted(key)}: []`];
    }
    return [`${pad}${quoted(key)}:`].concat(emitItems(value.list, indent + 2));
  }
  let out: string[] = [`${pad}${quoted(key)}:`];
  for (const p of value.pairs) {
    out = out.concat(emitYaml(p.key, p.value, indent + 2));
  }
  return out;
}

function emitItems(items: BaseYaml[], indent: number): string[] {
  const pad = spaces(indent);
  let out: string[] = [];
  for (const item of items) {
    if (item.kind === 'scalar') {
      out.push(`${pad}- ${quoted(item.value)}`);
    } else if (item.kind === 'pairs') {
      let lines: string[] = [];
      for (const p of item.pairs) {
        lines = lines.concat(emitYaml(p.key, p.value, indent + 2));
      }
      if (lines.length > 0) {
        lines[0] = `${pad}- ${lines[0].substring(indent + 2)}`;
      }
      out = out.concat(lines);
    } else {
      out.push(`${pad}-`);
      out = out.concat(emitItems(item.list, indent + 2));
    }
  }
  return out;
}

/** A `.base` file's text with the edits the database screens make. */
export class BaseFile {
  text: string;

  constructor(text: string) {
    this.text = text;
  }

  copy(): BaseFile {
    return new BaseFile(this.text);
  }

  private lines(): string[] {
    return this.text.split('\n');
  }

  viewSpans(): ViewSpan[] {
    const lines = this.lines();
    const header = lines.findIndex((l: string) => VIEWS.test(l));
    if (header < 0) {
      return [];
    }
    const spans: ViewSpan[] = [];
    let i = header + 1;
    while (i < lines.length && isBlankLine(lines[i])) {
      i++;
    }
    if (i >= lines.length || !isItem(lines[i])) {
      return [];
    }
    const itemIndent = indentOf(lines[i]);
    while (i < lines.length) {
      const line = lines[i];
      if (isBlankLine(line)) {
        i++;
        continue;
      }
      if (indentOf(line) !== itemIndent || !isItem(line)) {
        break;
      }
      let end = i + 1;
      while (end < lines.length) {
        const next = lines[end];
        if (!isBlankLine(next) && indentOf(next) <= itemIndent) {
          break;
        }
        end++;
      }
      let last = end;
      while (last > i + 1 && isBlankLine(lines[last - 1])) {
        last--;
      }
      const afterDash = line.substring(itemIndent + 1);
      const keyIndent = afterDash.trim().length === 0 && i + 1 < last ? indentOf(lines[i + 1]) :
        itemIndent + 1 + indentOf(afterDash);
      spans.push(new ViewSpan(i, last, itemIndent, keyIndent));
      i = end;
    }
    return spans;
  }

  /** The view's name as the core gives it ("View 2" when it has none). */
  viewName(index: number): string {
    const v = this.value(index, 'name');
    const s = v !== undefined ? v.scalarValue() : undefined;
    return s !== undefined ? s : `View ${index + 1}`;
  }

  /** The index of the view with this name (the first view for ''), -1 when there is none. */
  viewIndex(name: string): number {
    const count = this.viewSpans().length;
    for (let i = 0; i < count; i++) {
      if (this.viewName(i) === name) {
        return i;
      }
    }
    return name.length === 0 && count > 0 ? 0 : -1;
  }

  /** The line where key starts in the view and the end of its value; undefined when it is not there. */
  private keyRange(view: number, key: string): number[] | undefined {
    const spans = this.viewSpans();
    if (view < 0 || view >= spans.length) {
      return undefined;
    }
    const span = spans[view];
    const lines = this.lines();
    const pattern = new RegExp(`^${escapeRegex(key)}\\s*:(\\s|$)`);
    for (let i = span.start; i < span.end; i++) {
      const line = lines[i];
      let content = '';
      if (i === span.start) {
        content = line.substring(Math.min(line.length, span.keyIndent));
      } else if (indentOf(line) === span.keyIndent) {
        content = line.substring(span.keyIndent);
      } else {
        continue;
      }
      if (pattern.test(content)) {
        let end = i + 1;
        while (end < span.end) {
          const next = lines[end];
          if (!isBlankLine(next)) {
            const nextIndent = indentOf(next);
            if (nextIndent < span.keyIndent || (nextIndent === span.keyIndent && !isItem(next))) {
              break;
            }
          }
          end++;
        }
        while (end > i + 1 && isBlankLine(lines[end - 1])) {
          end--;
        }
        return [i, end];
      }
    }
    return undefined;
  }

  /** The value of key in the view. */
  value(view: number, key: string): BaseYaml | undefined {
    const range = this.keyRange(view, key);
    if (range === undefined) {
      return undefined;
    }
    const lines = this.lines();
    const first = lines[range[0]].substring(this.viewSpans()[view].keyIndent);
    const colon = first.indexOf(':');
    if (colon < 0) {
      return undefined;
    }
    const inline = stripComment(first.substring(colon + 1)).trim();
    if (inline.length > 0) {
      return parseInline(inline);
    }
    const block = lines.slice(range[0] + 1, range[1]).filter((l: string) => !isBlankLine(l));
    if (block.length === 0) {
      return BaseYaml.scalar('');
    }
    return parseBlock(block, [0], indentOf(block[0]));
  }

  /** Sets (or with undefined removes) key in the view. */
  set(view: number, key: string, value: BaseYaml | undefined): void {
    const lines = this.lines();
    const spans = this.viewSpans();
    if (view < 0 || view >= spans.length) {
      return;
    }
    const span = spans[view];
    const lines2: string[] = value !== undefined ? emitYaml(key, value, span.keyIndent) : [];
    const range = this.keyRange(view, key);
    if (range !== undefined) {
      const line = range[0];
      const end = range[1];
      if (line === span.start) {
        // The key sits on the dash line: keep the dash on what follows.
        const dash = `${spaces(span.indent)}-${spaces(Math.max(1, span.keyIndent - span.indent - 1))}`;
        if (lines2.length > 0) {
          lines2[0] = dash + lines2[0].substring(span.keyIndent);
        } else if (end < span.end && indentOf(lines[end]) === span.keyIndent) {
          lines[end] = dash + lines[end].substring(span.keyIndent);
        }
        if (lines2.length === 0 && end >= span.end) {
          lines.splice(span.start, span.end - span.start);
        } else {
          replaceLines(lines, line, end, lines2);
        }
      } else {
        replaceLines(lines, line, end, lines2);
      }
    } else if (lines2.length > 0) {
      replaceLines(lines, span.end, span.end, lines2);
    }
    this.text = lines.join('\n');
  }

  // The view's settings

  /** The view's columns. */
  order(view: number): string[] {
    const v = this.value(view, 'order');
    if (v === undefined) {
      return [];
    }
    const out: string[] = [];
    for (const item of v.itemsOf()) {
      const s = item.scalarValue();
      if (s !== undefined) {
        out.push(s);
      }
    }
    return out;
  }

  setOrder(view: number, columns: string[]): void {
    this.set(view, 'order', BaseYaml.items(columns.map((c: string) => BaseYaml.scalar(c))));
  }

  /** The view's first sort; undefined when it has none. */
  sort(view: number): BaseSortKey | undefined {
    const v = this.value(view, 'sort');
    if (v === undefined) {
      return undefined;
    }
    const items = v.itemsOf();
    if (items.length === 0) {
      return undefined;
    }
    const first = items[0];
    const s = first.scalarValue();
    if (s !== undefined) {
      return new BaseSortKey(s, false);
    }
    const p = first.get('property');
    const property = p !== undefined ? p.scalarValue() : undefined;
    if (property === undefined) {
      return undefined;
    }
    const d = first.get('direction');
    const direction = d !== undefined ? d.scalarValue() : undefined;
    return new BaseSortKey(property, direction !== undefined && direction.toUpperCase() === 'DESC');
  }

  setSort(view: number, property: string | undefined, descending: boolean): void {
    if (property === undefined) {
      this.set(view, 'sort', undefined);
      return;
    }
    this.set(view, 'sort', BaseYaml.items([BaseYaml.pairsOf([
      new BaseYamlPair('property', BaseYaml.scalar(property)),
      new BaseYamlPair('direction', BaseYaml.scalar(descending ? 'DESC' : 'ASC'))
    ])]));
  }

  /** The property the view groups by; undefined when it does not. */
  groupBy(view: number): string | undefined {
    let v = this.value(view, 'groupBy');
    if (v === undefined) {
      v = this.value(view, 'group_by');
    }
    if (v === undefined) {
      return undefined;
    }
    const s = v.scalarValue();
    if (s !== undefined) {
      return s;
    }
    const p = v.get('property');
    return p !== undefined ? p.scalarValue() : undefined;
  }

  setGroupBy(view: number, property: string | undefined): void {
    this.set(view, 'group_by', undefined);
    this.set(view, 'groupBy', property !== undefined ? BaseYaml.scalar(property) : undefined);
  }

  /**
   * The view's filters as expressions joined by "and"; undefined when they use `or`, `not` or
   * nesting, which these screens leave alone.
   */
  filterExpressions(view: number): string[] | undefined {
    const v = this.value(view, 'filters');
    if (v === undefined) {
      return [];
    }
    if (v.kind === 'scalar') {
      return v.value.length === 0 ? [] : [v.value];
    }
    let items: BaseYaml[] = [];
    if (v.kind === 'items') {
      items = v.list;
    } else {
      if (v.pairs.length !== 1 || v.pairs[0].key !== 'and') {
        return undefined;
      }
      items = v.pairs[0].value.itemsOf();
    }
    if (!items.every((i: BaseYaml) => i.kind === 'scalar')) {
      return undefined;
    }
    return items.map((i: BaseYaml) => i.value);
  }

  setFilterExpressions(view: number, expressions: string[]): void {
    this.set(view, 'filters', expressions.length === 0 ? undefined :
      BaseYaml.pairsOf([new BaseYamlPair('and', BaseYaml.items(expressions.map((e: string) => BaseYaml.scalar(e))))]));
  }
}

function replaceLines(lines: string[], from: number, to: number, withLines: string[]): void {
  lines.splice(from, to - from);
  for (let i = 0; i < withLines.length; i++) {
    lines.splice(from + i, 0, withLines[i]);
  }
}

/** How a filter chip compares: "is", "is not", or "has" for lists. */
export enum FilterOp { Equals, NotEquals, Contains }

const NAME = '([A-Za-z_][A-Za-z0-9_]*(?:\\.[A-Za-z_][A-Za-z0-9_]*)?)';
const STRING = '"((?:[^"\\\\]|\\\\.)*)"';

function unescapeLiteral(s: string): string {
  return s.replace(/\\"/g, '"').replace(/\\\\/g, '\\');
}

/**
 * A view filter as a chip: "Course is Physics 2", "Status is not Planned", "Tags has lab". The
 * same expressions as Android and the iPad write.
 */
export class BaseFilterChip {
  property: string;
  op: FilterOp;
  value: string;

  constructor(property: string, op: FilterOp, value: string) {
    this.property = property;
    this.op = op;
    this.value = value;
  }

  expression(): string {
    const literal = `"${this.value.replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"`;
    switch (this.op) {
      case FilterOp.Equals:
        return `${this.property} == ${literal}`;
      case FilterOp.NotEquals:
        return `${this.property} != ${literal}`;
      default:
        return `${this.property}.contains(${literal})`;
    }
  }

  equals(other: BaseFilterChip): boolean {
    return this.property === other.property && this.op === other.op && this.value === other.value;
  }

  /** Property names the expression language reads as they are. */
  static canFilter(property: string): boolean {
    return new RegExp(`^${NAME}$`).test(property);
  }

  /** The chip for an expression these screens write; undefined for any other. */
  static parse(expression: string): BaseFilterChip | undefined {
    const t = expression.trim();
    let m = new RegExp(`^${NAME}\\s*(==|!=)\\s*${STRING}$`).exec(t);
    if (m !== null) {
      return new BaseFilterChip(m[1], m[2] === '==' ? FilterOp.Equals : FilterOp.NotEquals, unescapeLiteral(m[3]));
    }
    m = new RegExp(`^${NAME}\\.contains\\(\\s*${STRING}\\s*\\)$`).exec(t);
    if (m !== null) {
      return new BaseFilterChip(m[1], FilterOp.Contains, unescapeLiteral(m[2]));
    }
    m = new RegExp(`^${NAME}\\s*(==|!=)\\s*(-?[0-9]+(?:\\.[0-9]+)?)$`).exec(t);
    if (m !== null) {
      return new BaseFilterChip(m[1], m[2] === '==' ? FilterOp.Equals : FilterOp.NotEquals, m[3]);
    }
    return undefined;
  }
}
