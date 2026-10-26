// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';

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
  return `${item.path}|${item.name}|${item.modifiedMs}|${item.childCount}`;
}
