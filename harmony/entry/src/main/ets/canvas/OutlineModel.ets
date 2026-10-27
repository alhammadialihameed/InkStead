// SPDX-License-Identifier: GPL-3.0-or-later

import { OutlineItem } from './CanvasApi';
import { keyBetween } from './OrderKey';

// The outline tree of a notebook (PAG-11) for the sidebar: flattened rows with their level,
// collapsing, and the moves for indent, outdent and drag. Pure code, tested in Node.

/** PAG-11: up to six levels. */
export const OUTLINE_MAX_LEVEL = 6;

export class OutlineRow {
  item: OutlineItem;
  /** 0 for the top level. */
  level: number;
  hasChildren: boolean;
  collapsed: boolean;

  constructor(item: OutlineItem, level: number, hasChildren: boolean, collapsed: boolean) {
    this.item = item;
    this.level = level;
    this.hasChildren = hasChildren;
    this.collapsed = collapsed;
  }
}

function byOrder(a: OutlineItem, b: OutlineItem): number {
  if (a.order !== b.order) {
    return a.order < b.order ? -1 : 1;
  }
  return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0);
}

/** Children of `parent` in order. Items whose parent is gone count as top level. */
export function childrenOf(items: OutlineItem[], parent: string): OutlineItem[] {
  const ids = new Set<string>(items.map((i: OutlineItem) => i.id));
  return items.filter((i: OutlineItem) => {
    const p = ids.has(i.parent) ? i.parent : '';
    return p === parent;
  }).sort(byOrder);
}

/**
 * The visible rows: depth first, children of collapsed items left out. `expandedLevels` opens
 * levels below it by default (PAG-11 setting, 2 by default; 0 or less means all); `toggled`
 * holds the items the person opened or closed against that default.
 */
export function outlineRows(items: OutlineItem[], expandedLevels: number, toggled: Set<string>): OutlineRow[] {
  const rows: OutlineRow[] = [];
  const seen = new Set<string>();
  const walk = (parent: string, level: number): void => {
    for (const item of childrenOf(items, parent)) {
      if (seen.has(item.id)) {
        continue; // a cycle from a bad merge; show each item once
      }
      seen.add(item.id);
      const kids = childrenOf(items, item.id).length > 0;
      const openByDefault = expandedLevels <= 0 || level + 1 < expandedLevels;
      const collapsed = kids && (toggled.has(item.id) ? openByDefault : !openByDefault);
      rows.push(new OutlineRow(item, Math.min(level, OUTLINE_MAX_LEVEL - 1), kids, collapsed));
      if (kids && !collapsed) {
        walk(item.id, level + 1);
      }
    }
  };
  walk('', 0);
  return rows;
}

/** A copy of an item with a new parent and order. */
export function movedItem(item: OutlineItem, parent: string, order: string): OutlineItem {
  return {
    id: item.id,
    title: item.title,
    pageId: item.pageId,
    y: item.y,
    parent: parent,
    order: order,
    pageDeleted: item.pageDeleted
  };
}

function depthOf(items: OutlineItem[], id: string): number {
  let depth = 0;
  let current = items.find((i: OutlineItem) => i.id === id);
  const seen = new Set<string>();
  while (current !== undefined && current.parent.length > 0 && !seen.has(current.id)) {
    seen.add(current.id);
    const parentId = current.parent;
    current = items.find((i: OutlineItem) => i.id === parentId);
    depth++;
  }
  return depth;
}

/** Indent: the item becomes the last child of its previous sibling. undefined when it cannot. */
export function indent(items: OutlineItem[], id: string): OutlineItem | undefined {
  const item = items.find((i: OutlineItem) => i.id === id);
  if (item === undefined || depthOf(items, id) + 1 >= OUTLINE_MAX_LEVEL) {
    return undefined;
  }
  const siblings = childrenOf(items, item.parent);
  const at = siblings.findIndex((i: OutlineItem) => i.id === id);
  if (at <= 0) {
    return undefined;
  }
  const newParent = siblings[at - 1];
  const kids = childrenOf(items, newParent.id);
  const last = kids.length > 0 ? kids[kids.length - 1].order : '';
  return movedItem(item, newParent.id, keyBetween(last, ''));
}

/** Outdent: the item goes right after its parent, one level up. */
export function outdent(items: OutlineItem[], id: string): OutlineItem | undefined {
  const item = items.find((i: OutlineItem) => i.id === id);
  if (item === undefined || item.parent.length === 0) {
    return undefined;
  }
  const parent = items.find((i: OutlineItem) => i.id === item.parent);
  if (parent === undefined) {
    return undefined;
  }
  const siblings = childrenOf(items, parent.parent);
  const at = siblings.findIndex((i: OutlineItem) => i.id === parent.id);
  const next = at + 1 < siblings.length ? siblings[at + 1].order : '';
  return movedItem(item, parent.parent, keyBetween(parent.order, next));
}

/**
 * Moves an item up (-1) or down (1) among its siblings by giving it a key past its neighbor.
 */
export function shift(items: OutlineItem[], id: string, direction: number): OutlineItem | undefined {
  const item = items.find((i: OutlineItem) => i.id === id);
  if (item === undefined) {
    return undefined;
  }
  const siblings = childrenOf(items, item.parent);
  const at = siblings.findIndex((i: OutlineItem) => i.id === id);
  const target = at + direction;
  if (target < 0 || target >= siblings.length) {
    return undefined;
  }
  let order: string;
  if (direction < 0) {
    const before = target > 0 ? siblings[target - 1].order : '';
    order = keyBetween(before, siblings[target].order);
  } else {
    const after = target + 1 < siblings.length ? siblings[target + 1].order : '';
    order = keyBetween(siblings[target].order, after);
  }
  return movedItem(item, item.parent, order);
}

/** The order key for a new last item at the top level. */
export function nextTopOrder(items: OutlineItem[]): string {
  const top = childrenOf(items, '');
  return keyBetween(top.length > 0 ? top[top.length - 1].order : '', '');
}

/** Indent in vp for a row; the app puts it on the start side, so Arabic indents from the right. */
export function rowIndent(level: number, step: number): number {
  return Math.max(0, Math.min(level, OUTLINE_MAX_LEVEL - 1)) * step;
}
