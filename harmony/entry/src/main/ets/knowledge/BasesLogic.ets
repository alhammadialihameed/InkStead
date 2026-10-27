// SPDX-License-Identifier: GPL-3.0-or-later

import { BaseResult, BaseRow, BaseView } from 'libinkstead_ohos.so';

// Database views (MD-19): what the screens do with a BaseResult from the core. Sorting by a
// column, the kanban columns, column widths per device, and the YAML a new view starts from.
// The query itself runs in the core. Pure code, unit tested.

/** Kanban columns in order: the result's groups, with "no value" ('') last. */
export function kanbanColumns(result: BaseResult): string[] {
  const out = result.groups.filter((g: string) => g.length > 0);
  for (const r of result.rows) {
    if (r.group.length > 0 && out.indexOf(r.group) < 0) {
      out.push(r.group);
    }
  }
  if (result.groups.indexOf('') >= 0 || result.rows.some((r: BaseRow) => r.group.length === 0)) {
    out.push('');
  }
  return out;
}

export function rowsInGroup(result: BaseResult, group: string): BaseRow[] {
  return result.rows.filter((r: BaseRow) => r.group === group);
}

function numeric(s: string): number {
  const t = s.trim();
  return /^-?\d+(?:\.\d+)?$/.test(t) ? Number(t) : NaN;
}

/** Sorts rows by a column: numbers as numbers, everything else as text; empty cells last. */
export function sortRows(rows: BaseRow[], column: number, ascending: boolean): BaseRow[] {
  const out = rows.slice();
  out.sort((a: BaseRow, b: BaseRow) => {
    const x = column < a.cells.length ? a.cells[column] : '';
    const y = column < b.cells.length ? b.cells[column] : '';
    if (x.length === 0 || y.length === 0) {
      return x.length === y.length ? 0 : (x.length === 0 ? 1 : -1);
    }
    const nx = numeric(x);
    const ny = numeric(y);
    let c = 0;
    if (!Number.isNaN(nx) && !Number.isNaN(ny)) {
      c = nx - ny;
    } else {
      c = x.localeCompare(y, undefined, { numeric: true, sensitivity: 'base' });
    }
    return ascending ? c : -c;
  });
  return out;
}

/** The view to show: by name, else the first one. */
export function pickView(views: BaseView[], name: string): BaseView | undefined {
  const found = views.find((v: BaseView) => v.name === name);
  return found !== undefined ? found : (views.length > 0 ? views[0] : undefined);
}

/** The property a kanban groups by, without "note." in front ("status" for "note.status"). */
export function groupProperty(view: BaseView): string {
  const g = view.groupBy ?? '';
  return g.startsWith('note.') ? g.substring(5) : g;
}

/** True when a column is a note property the table may edit (not file.* or formula.*). */
export function editableColumn(column: string): boolean {
  return !column.startsWith('file.') && !column.startsWith('formula.') && column.length > 0;
}

export function propertyOfColumn(column: string): string {
  return column.startsWith('note.') ? column.substring(5) : column;
}

/** Column widths per device: "120,200,90" for a base and view. */
export function encodeWidths(widths: number[]): string {
  return widths.map((w: number) => `${Math.round(w)}`).join(',');
}

export function decodeWidths(s: string, count: number, fallback: number): number[] {
  const parts = s.split(',').map((p: string) => Number(p));
  const out: number[] = [];
  for (let i = 0; i < count; i++) {
    const w = i < parts.length ? parts[i] : NaN;
    out.push(Number.isNaN(w) || w < 48 ? fallback : Math.min(w, 800));
  }
  return out;
}

/** Text for a cell that holds a list as JSON ('["a","b"]' -> "a, b"). */
export function cellText(cell: string): string {
  const t = cell.trim();
  if (t.startsWith('[') && t.endsWith(']')) {
    try {
      const list = JSON.parse(t) as string[];
      if (Array.isArray(list)) {
        return list.map((v: string) => `${v}`).join(', ');
      }
    } catch (e) {
      return cell;
    }
  }
  return cell;
}

/** The YAML a new database view starts from (MD-19 step 4); scope is "folder:X", "tag:x" or "all". */
export function newBaseYaml(scope: string, kind: string): string {
  let filter = '';
  if (scope.startsWith('folder:')) {
    filter = `filters:\n  and:\n    - file.inFolder("${scope.substring(7).replace(/"/g, '\\"')}")\n`;
  } else if (scope.startsWith('tag:')) {
    filter = `filters:\n  and:\n    - file.hasTag("${scope.substring(4).replace(/^#/, '').replace(/"/g, '\\"')}")\n`;
  }
  const view = kind === 'kanban' ?
    '  - type: kanban\n    name: Board\n    groupBy: status\n    order:\n      - file.name\n' :
    '  - type: table\n    name: Table\n    order:\n      - file.name\n      - file.mtime\n';
  return `${filter}views:\n${view}`;
}
