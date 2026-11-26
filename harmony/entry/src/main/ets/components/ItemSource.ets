// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';

/** The pinned items first, each group in its own order (flow 1: pinned items on top of the grid, with a badge). */
export function pinnedFirst(items: LibraryItem[]): LibraryItem[] {
  const pinned = items.filter((i: LibraryItem) => i.pinned === true);
  return pinned.length === 0 ? items : pinned.concat(items.filter((i: LibraryItem) => i.pinned !== true));
}

/** The next free name for `name` among `taken` (case does not count): "Biology (2)", "Biology (3)"… (flow 1). */
export function freeName(name: string, taken: string[]): string {
  const used = taken.map((t: string) => t.toLowerCase());
  for (let n = 2; ; n++) {
    const candidate = `${name} (${n})`;
    if (used.indexOf(candidate.toLowerCase()) < 0) {
      return candidate;
    }
  }
}

/** Folder contents for LazyForEach, so a folder with thousands of items builds only what shows. */
export class ItemSource implements IDataSource {
  private items: LibraryItem[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): LibraryItem {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const i = this.listeners.indexOf(listener);
    if (i >= 0) {
      this.listeners.splice(i, 1);
    }
  }

  setItems(items: LibraryItem[]): void {
    this.items = items;
    this.listeners.forEach((l: DataChangeListener) => l.onDataReloaded());
  }
}

/** Key for LazyForEach: changes when anything shown on the tile changes. */
export function itemKey(item: LibraryItem): string {
  // M9: colors, symbols, covers and pins change a tile without changing the item's date.
  return `${item.path}|${item.name}|${item.modifiedMs}|${item.childCount}|${item.encrypted === true}|` +
    `${item.color ?? ''}|${item.symbol ?? ''}|${item.cover ?? ''}|${item.pinned === true}`;
}

/** No folder chosen yet in the Move sheet (no path starts with '/'). */
export const NO_MOVE_TARGET: string = '/';

/**
 * Whether `path` can take the items at `movingPaths` from `currentParent`: not where they are now, nor into one of
 * them or its folders.
 */
export function moveAllowed(path: string, movingPaths: string[], currentParent: string): boolean {
  if (path === NO_MOVE_TARGET || path === currentParent) {
    return false;
  }
  return !movingPaths.some((m: string) => m.length > 0 && (path === m || path.startsWith(m + '/')));
}

/** The parent folder of a library path ('' at the top). */
export function parentOf(path: string): string {
  const cut = path.lastIndexOf('/');
  return cut < 0 ? '' : path.substring(0, cut);
}

/**
 * Flow 1 `drag-move`: what is being dragged from the library onto a side bar folder (the selection, or the one tile).
 * Kept here, not in the drag's data, so nothing leaves the app.
 */
export class LibraryDrag {
  static paths: string[] = [];

  /** The dragged paths that `target` can take: not into their own folder, nor into themselves. */
  static movableInto(target: string): string[] {
    return LibraryDrag.paths.filter((p: string) => moveAllowed(target, [p], parentOf(p)));
  }
}
