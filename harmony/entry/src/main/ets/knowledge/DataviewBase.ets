// SPDX-License-Identifier: GPL-3.0-or-later

// Block options › Make a base instead (flow 3 `3:md-code`, owner-kept row; as Apple #982): a Dataview query, which
// Inkstead keeps as text, as a base. `TABLE a, b FROM #tag` or `FROM "folder"` becomes the base's filter and columns;
// WHERE, SORT and the rest are left to set in the base. Pure code, for the tests.

const CLAUSES: string[] = ['FROM', 'WHERE', 'SORT', 'GROUP', 'LIMIT', 'FLATTEN'];

function quoted(value: string): string {
  return `"${value.replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"`;
}

/** A column as a YAML list entry: quoted when plain YAML could read it as something else. */
function column(name: string): string {
  return /^[A-Za-z_][\w.\- ]*$/.test(name) ? name : quoted(name);
}

/** The base's text for a query, or '' when it is no TABLE or LIST query. */
export function dataviewBase(query: string): string {
  const words = query.split(/\s+/).filter((w: string) => w.length > 0);
  const kind = words.length > 0 ? words[0].toUpperCase() : '';
  if (kind !== 'TABLE' && kind !== 'LIST') {
    return '';
  }
  let i = 1;
  if (words.length > 2 && words[1].toUpperCase() === 'WITHOUT' && words[2].toUpperCase() === 'ID') {
    i = 3;
  }
  const columnWords: string[] = [];
  while (i < words.length && CLAUSES.indexOf(words[i].toUpperCase()) < 0) {
    columnWords.push(words[i]);
    i++;
  }
  // Each column without its "AS name"; a LIST's value is no column.
  const columns = kind === 'LIST' ? [] : columnWords.join(' ').split(',')
    .map((c: string) => c.split(/\s+as\s+/i)[0].trim())
    .filter((c: string) => c.length > 0 && c.toLowerCase() !== 'file.name');
  // The source: one tag or one folder. A folder with spaces in its name runs to the closing quote.
  let filter = '';
  if (i + 1 < words.length && words[i].toUpperCase() === 'FROM') {
    const rest = words.slice(i + 1).join(' ');
    const folder = /^"([^"]+)"/.exec(rest);
    const tag = /^#([^\s,()]+)/.exec(rest);
    if (folder !== null) {
      filter = `file.inFolder(${quoted(folder[1])})`;
    } else if (tag !== null) {
      filter = `file.hasTag(${quoted(tag[1])})`;
    }
  }
  const head = filter.length > 0 ? `filters:\n  and:\n    - ${filter}\n` : '';
  const order = ['file.name'].concat(columns.map(column)).map((c: string) => `      - ${c}\n`).join('');
  return `${head}views:\n  - type: table\n    name: Table\n    order:\n${order}`;
}
