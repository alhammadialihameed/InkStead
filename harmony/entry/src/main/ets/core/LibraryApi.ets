// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import {
  GraphOptions,
  InkLibrary,
  LibraryItem,
  LinkRef,
  LocalGraph,
  Rect,
  SearchHit,
  SearchResults,
  SortOrder,
  SourceHit,
  TagCount,
  TrashEntry
} from 'libinkstead_ohos.so';
import { appLibrary, itemKindOf } from './CoreBridge';
import { GRAPH_SETTING, graphOptionsFrom, graphSettingJson, normGraph } from '../graph/GraphLogic';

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
    notebookId: id === undefined || id === null ? undefined : id,
    encrypted: i.encrypted === true,
    color: optStr(i.color),
    symbol: optStr(i.symbol),
    cover: optStr(i.cover),
    pinned: i.pinned === true
  };
}

function optNum(v: number | undefined | null): number | undefined {
  return v === undefined || v === null ? undefined : Number(v);
}

function optStr(v: string | undefined | null): string | undefined {
  return v === undefined || v === null ? undefined : v;
}

/** A search hit with plain numbers and a normalized kind (M5). */
export function normSourceHit(h: SourceHit): SourceHit {
  const hit: SourceHit = {
    path: h.path,
    title: h.title,
    kind: itemKindOf(h.kind),
    source: h.source,
    snippet: h.snippet,
    line: Number(h.line),
    page: optNum(h.page),
    pageId: optStr(h.pageId),
    target: optStr(h.target),
    atMs: optNum(h.atMs),
    endMs: optNum(h.endMs),
    speaker: optStr(h.speaker),
    boxes: h.boxes.map((b: Rect): Rect => {
      const r: Rect = { x: Number(b.x), y: Number(b.y), width: Number(b.width), height: Number(b.height) };
      return r;
    }),
    likely: h.likely === true
  };
  return hit;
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

  // M9: folder colors and symbols, notebook covers, pins. Check libraryHasLooks first.

  setFolderColor(path: string, color: string | null): LibraryItem {
    return normItem(this.lib.setFolderColor(path, color));
  }

  setFolderSymbol(path: string, symbol: string | null): LibraryItem {
    return normItem(this.lib.setFolderSymbol(path, symbol));
  }

  setPinned(path: string, pinned: boolean): LibraryItem {
    return normItem(this.lib.setPinned(path, pinned));
  }

  /** The pinned items in the order they were pinned; empty on a core without pins. */
  pinnedItems(): LibraryItem[] {
    if (typeof this.lib.pinnedItems !== 'function') {
      return [];
    }
    return normItems(this.lib.pinnedItems());
  }

  setNotebookCover(path: string, cover: string | null): LibraryItem {
    return normItem(this.lib.setNotebookCover(path, cover));
  }

  setNotebookCoverImage(path: string, bytes: Uint8Array, ext: string): LibraryItem {
    return normItem(this.lib.setNotebookCoverImage(path, bytes, ext));
  }

  /** The encoded cover picture, or undefined for the default cover (and on any failure). */
  notebookCover(path: string, widthPx: number): Uint8Array | undefined {
    if (typeof this.lib.notebookCover !== 'function') {
      return undefined;
    }
    try {
      const bytes = this.lib.notebookCover(path, Math.round(widthPx));
      return bytes === undefined || bytes === null || bytes.byteLength === 0 ? undefined : bytes;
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

  /**
   * M5 (AUD-14): typed text, names, handwriting, scans, PDF text and transcripts, with where each
   * hit is. A core without the M5 search answers with its text hits.
   */
  searchAll(query: string, limit: number): SearchResults {
    let found: SearchResults | undefined = undefined;
    try {
      found = this.lib.searchAll(query, limit);
    } catch (e) {
      // An older core has no searchAll; its text search still works.
      found = undefined;
    }
    if (found === undefined || found === null) {
      const hits: SourceHit[] = this.search(query, limit).map((h: SearchHit): SourceHit => {
        const hit: SourceHit = {
          path: h.path,
          title: h.title,
          kind: h.kind,
          source: h.snippet.length > 0 ? 'text' : 'title',
          snippet: h.snippet,
          line: h.line,
          boxes: [],
          likely: false
        };
        return hit;
      });
      const fallback: SearchResults = { hits: hits, pendingPages: 0 };
      return fallback;
    }
    const out: SearchResults = {
      hits: found.hits.map((h: SourceHit): SourceHit => normSourceHit(h)),
      pendingPages: Number(found.pendingPages)
    };
    return out;
  }

  /** Reads the item that path belongs to into the index again; quiet on an older core. */
  refreshSearchSources(path: string): void {
    try {
      this.lib.refreshSearchSources(path);
    } catch (e) {
      // Nothing to refresh without the M5 index.
    }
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

  /** M9: the note's local graph (MD-22), laid out by the core. */
  localGraph(path: string, options: GraphOptions): LocalGraph {
    return normGraph(this.lib.localGraph(path, options));
  }

  /** Depth and dead links of the graph, from the synced setting. */
  graphOptions(): GraphOptions {
    try {
      return graphOptionsFrom(this.lib.setting(GRAPH_SETTING));
    } catch (e) {
      return graphOptionsFrom(null);
    }
  }

  saveGraphOptions(options: GraphOptions): void {
    try {
      this.lib.setSetting(GRAPH_SETTING, graphSettingJson(options));
    } catch (e) {
      // A preference; the graph works without it.
    }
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
