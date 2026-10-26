// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import {
  InkLibrary,
  LibraryItem,
  LinkRef,
  SearchHit,
  SortOrder,
  TagCount,
  TrashEntry
} from 'libinkstead_ohos.so';
import { appLibrary, itemKindOf } from './CoreBridge';

// Library calls for the screens. Records from the native module are copied into plain objects
// with normalized kinds (the napi enums are lowercase strings, but older or newer builds might
// differ), so screens can compare `kind === 'folder'`. Errors from the core are passed on.

export function normItem(i: LibraryItem): LibraryItem {
  const id = i.notebookId;
  return {
    path: i.path,
    name: i.name,
    kind: itemKindOf(i.kind),
    parent: i.parent,
    modifiedMs: Number(i.modifiedMs),
    createdMs: Number(i.createdMs),
    size: Number(i.size),
    childCount: Number(i.childCount),
    notebookId: id === undefined || id === null ? undefined : id
  };
}

function normItems(list: LibraryItem[]): LibraryItem[] {
  return list.map((i: LibraryItem) => normItem(i));
}

function normTrash(e: TrashEntry): TrashEntry {
  return {
    id: e.id,
    name: e.name,
    kind: itemKindOf(e.kind),
    originalParent: e.originalParent,
    trashedMs: Number(e.trashedMs),
    daysLeft: Number(e.daysLeft)
  };
}

export class LibraryApi {
  private lib: InkLibrary;

  constructor(lib: InkLibrary) {
    this.lib = lib;
  }

  static of(context: common.Context): LibraryApi {
    return new LibraryApi(appLibrary(context));
  }

  raw(): InkLibrary {
    return this.lib;
  }

  list(path: string, sort: SortOrder): LibraryItem[] {
    return normItems(this.lib.listFolder(path, sort));
  }

  item(path: string): LibraryItem {
    return normItem(this.lib.item(path));
  }

  /** The item, or undefined when nothing is at that path. */
  find(path: string): LibraryItem | undefined {
    try {
      return this.item(path);
    } catch (e) {
      return undefined;
    }
  }

  createFolder(parent: string, name: string): LibraryItem {
    return normItem(this.lib.createFolder(parent, name));
  }

  createNote(parent: string, title: string): LibraryItem {
    return normItem(this.lib.createNote(parent, title));
  }

  createNotebook(parent: string, title: string): LibraryItem {
    return normItem(this.lib.createNotebookIn(parent, title));
  }

  rename(path: string, newName: string): LibraryItem {
    return normItem(this.lib.renameItem(path, newName));
  }

  move(path: string, newParent: string): LibraryItem {
    return normItem(this.lib.moveItem(path, newParent));
  }

  importFile(sourcePath: string, parent: string): LibraryItem {
    return normItem(this.lib.importFile(sourcePath, parent));
  }

  trash(path: string): TrashEntry {
    return normTrash(this.lib.trashItem(path));
  }

  listTrash(): TrashEntry[] {
    return this.lib.listTrash().map((e: TrashEntry) => normTrash(e));
  }

  restore(id: string): LibraryItem {
    return normItem(this.lib.restoreTrash(id));
  }

  deleteForever(id: string): void {
    this.lib.deleteTrash(id);
  }

  emptyTrash(): void {
    this.lib.emptyTrash();
  }

  search(query: string, limit: number): SearchHit[] {
    return this.lib.search(query, limit).map((h: SearchHit): SearchHit => {
      return {
        path: h.path,
        title: h.title,
        kind: itemKindOf(h.kind),
        snippet: h.snippet,
        line: Number(h.line)
      };
    });
  }

  quickSwitch(query: string, limit: number): LibraryItem[] {
    return normItems(this.lib.quickSwitch(query, limit));
  }

  markOpened(path: string): void {
    try {
      this.lib.markOpened(path);
    } catch (e) {
      // Recents are a convenience; never block opening.
    }
  }

  recent(limit: number): LibraryItem[] {
    return normItems(this.lib.recent(limit));
  }

  backlinks(path: string): LinkRef[] {
    return this.lib.backlinks(path);
  }

  unlinkedMentions(path: string): LinkRef[] {
    return this.lib.unlinkedMentions(path);
  }

  /** Path of the item a link points to, or '' when it is missing. */
  resolve(target: string, fromPath: string): string {
    const found = this.lib.resolveLink(target, fromPath);
    return found === undefined || found === null ? '' : found;
  }

  tags(): TagCount[] {
    return this.lib.tags().map((t: TagCount): TagCount => {
      return { tag: t.tag, count: Number(t.count) };
    });
  }

  itemsWithTag(tag: string): LibraryItem[] {
    return normItems(this.lib.itemsWithTag(tag));
  }

  /** Every folder in the library, depth first, for the move picker. */
  allFolders(sort: SortOrder): LibraryItem[] {
    const out: LibraryItem[] = [];
    this.collectFolders('', 0, sort, out);
    return out;
  }

  private collectFolders(path: string, depth: number, sort: SortOrder, out: LibraryItem[]): void {
    if (depth > 30) {
      return;
    }
    for (const item of this.list(path, sort)) {
      if (item.kind === 'folder') {
        out.push(item);
        this.collectFolders(item.path, depth + 1, sort, out);
      }
    }
  }
}
