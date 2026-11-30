// SPDX-License-Identifier: GPL-3.0-or-later

import {
  IndexStatus,
  InkNote,
  ItemKind,
  LibraryItem,
  LinkRef,
  SearchHit,
  SortOrder,
  TagCount,
  TextEdit,
  TrashEntry
} from 'libinkstead_ohos.so';
import { naturalCompare } from '../common/TextUtil';
import { stubTagsOf } from './StubMarkdown';

// The library tree of the in-memory stub: folders, Markdown notes, notebooks and plain files,
// addressed by path like the core. Search, links and tags are simple scans over the notes.

const DAY_MS = 24 * 60 * 60 * 1000;
const RECENT_MAX = 50;
const MARK_START = '\u0002';
const MARK_END = '\u0003';

export class StubNode {
  private static made: number = 0;
  /** A note's own id, as the core's: it stays with the note when its path changes. */
  docId: string = `stub-doc-${StubNode.made++}`;
  /** Path relative to the root, "/" separated. */
  path: string;
  kind: ItemKind;
  createdMs: number = Date.now();
  modifiedMs: number = Date.now();
  text: string = '';
  notebookId: string = '';
  /** Notebook title (notebooks keep a title separate from their folder name). */
  title: string = '';
  bytes: number = 0;
  /** M8: an encrypted note or folder (SYN-23). The stub keeps the path; the core adds .age. */
  encrypted: boolean = false;
  /** M9: a folder's color and symbol, a notebook's cover ('' when unset), see StubLooks.ets. */
  color: string = '';
  symbol: string = '';
  cover: string = '';
  /** M9: the picture of an 'image:' cover. */
  coverBytes: Uint8Array | null = null;
  /** M9: when it was pinned (a counter), 0 when not pinned. */
  pinnedAt: number = 0;
  /** M9: a locked notebook (PAG-25), see StubEncryption.ets. */
  locked: boolean = false;

  constructor(path: string, kind: ItemKind) {
    this.path = path;
    this.kind = kind;
  }
}

class StubTrashed {
  entry: TrashEntry;
  nodes: StubNode[];

  constructor(entry: TrashEntry, nodes: StubNode[]) {
    this.entry = entry;
    this.nodes = nodes;
  }
}

class StubTextEdit {
  start: number;
  removed: string;
  inserted: string;

  constructor(start: number, removed: string, inserted: string) {
    this.start = start;
    this.removed = removed;
    this.inserted = inserted;
  }
}

export function parentOf(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

export function baseName(path: string): string {
  return path.substring(path.lastIndexOf('/') + 1);
}

function join(parent: string, name: string): string {
  return parent.length === 0 ? name : `${parent}/${name}`;
}

function extensionOf(name: string): string {
  const dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot);
}

function stemOf(name: string): string {
  const dot = name.lastIndexOf('.');
  return dot <= 0 ? name : name.substring(0, dot);
}

function utf8Length(s: string): number {
  let n = 0;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c < 0x80) {
      n += 1;
    } else if (c < 0x800) {
      n += 2;
    } else if (c >= 0xD800 && c <= 0xDBFF) {
      n += 4;
      i++;
    } else {
      n += 3;
    }
  }
  return n;
}

function kindRank(kind: ItemKind): number {
  switch (kind) {
    case 'folder':
      return 0;
    case 'notebook':
      return 1;
    case 'note':
      return 2;
    default:
      return 3;
  }
}

/** A Markdown note held by the stub tree, with undo of whole edits. */
export class StubNote implements InkNote {
  private node: StubNode;
  private undoStack: StubTextEdit[] = [];
  private redoStack: StubTextEdit[] = [];

  constructor(node: StubNode) {
    this.node = node;
  }

  path(): string {
    return this.node.path;
  }

  docId(): string {
    return this.node.docId;
  }

  title(): string {
    return stemOf(baseName(this.node.path));
  }

  text(): string {
    return this.node.text;
  }

  replace(start: number, len: number, text: string): void {
    const t = this.node.text;
    const s = Math.max(0, Math.min(t.length, start));
    const e = Math.max(s, Math.min(t.length, s + len));
    const edit = new StubTextEdit(s, t.substring(s, e), text);
    if (edit.removed.length === 0 && edit.inserted.length === 0) {
      return;
    }
    this.apply(edit, false);
    this.undoStack.push(edit);
    this.redoStack = [];
  }

  setText(text: string): void {
    const old = this.node.text;
    let prefix = 0;
    while (prefix < old.length && prefix < text.length && old.charCodeAt(prefix) === text.charCodeAt(prefix)) {
      prefix++;
    }
    let suffix = 0;
    while (suffix < old.length - prefix && suffix < text.length - prefix &&
      old.charCodeAt(old.length - 1 - suffix) === text.charCodeAt(text.length - 1 - suffix)) {
      suffix++;
    }
    this.replace(prefix, old.length - prefix - suffix, text.substring(prefix, text.length - suffix));
  }

  undo(): boolean {
    const edit = this.undoStack.pop();
    if (edit === undefined) {
      return false;
    }
    this.apply(edit, true);
    this.redoStack.push(edit);
    return true;
  }

  redo(): boolean {
    const edit = this.redoStack.pop();
    if (edit === undefined) {
      return false;
    }
    this.apply(edit, false);
    this.undoStack.push(edit);
    return true;
  }

  canUndo(): boolean {
    return this.undoStack.length > 0;
  }

  canRedo(): boolean {
    return this.redoStack.length > 0;
  }

  save(): void {
    // Kept in memory.
  }

  /** The stub is a single device, so nothing ever arrives from elsewhere. */
  takeRemoteEdits(): TextEdit[] {
    return [];
  }

  private apply(edit: StubTextEdit, reverse: boolean): void {
    const t = this.node.text;
    const remove = reverse ? edit.inserted : edit.removed;
    const insert = reverse ? edit.removed : edit.inserted;
    this.node.text = t.substring(0, edit.start) + insert + t.substring(edit.start + remove.length);
    this.node.bytes = utf8Length(this.node.text);
    this.node.modifiedMs = Date.now();
  }
}

/** Parsed search query: the subset of ORG-10 the stub understands. */
class StubQuery {
  words: string[] = [];
  excluded: string[] = [];
  tags: string[] = [];
  kinds: string[] = [];
  paths: string[] = [];
  titleWords: string[] = [];

  static parse(query: string): StubQuery {
    const q = new StubQuery();
    const tokens = query.match(/-?"[^"]*"|\S+/g) ?? [];
    for (const raw of tokens) {
      const negative = raw.startsWith('-') && raw.length > 1;
      let token = negative ? raw.substring(1) : raw;
      token = token.replace(/^"|"$/g, '').toLowerCase();
      if (token.length === 0 || token === 'or') {
        continue;
      }
      if (token.startsWith('tag:')) {
        q.tags.push(token.substring(4).replace(/^#/, ''));
      } else if (token.startsWith('kind:') || token.startsWith('type:')) {
        // Flow 5 R10: type: is written, kind: still read (as the core).
        q.kinds.push(token.substring(5));
      } else if (token.startsWith('path:')) {
        q.paths.push(token.substring(5));
      } else if (token.startsWith('title:')) {
        q.titleWords.push(token.substring(6));
      } else if (negative) {
        q.excluded.push(token);
      } else {
        q.words.push(token.replace(/\*$/, ''));
      }
    }
    return q;
  }

  isEmpty(): boolean {
    return this.words.length + this.tags.length + this.kinds.length + this.paths.length +
      this.titleWords.length === 0;
  }
}

export class StubTree {
  /** M9: a closed locked notebook whose title is hidden; set by the stub's encryption. */
  hidesTitle: (path: string) => boolean = (path: string): boolean => false;
  private nodes: Map<string, StubNode> = new Map();
  private trash: StubTrashed[] = [];
  private recents: string[] = [];
  private nextTrashId: number = 1;

  // Nodes

  get(path: string): StubNode {
    const node = this.nodes.get(path);
    if (node === undefined) {
      throw new Error(`no item at ${path}`);
    }
    return node;
  }

  has(path: string): boolean {
    return path.length === 0 || this.nodes.has(path);
  }

  add(node: StubNode): StubNode {
    node.bytes = utf8Length(node.text);
    this.nodes.set(node.path, node);
    return node;
  }

  /** "Name.md", then "Name (2).md" and so on, unique in the folder. */
  uniqueName(parent: string, name: string): string {
    const ext = extensionOf(name);
    const stem = stemOf(name);
    let candidate = name;
    let n = 2;
    while (this.nodes.has(join(parent, candidate))) {
      candidate = `${stem} (${n})${ext}`;
      n++;
    }
    return candidate;
  }

  newPath(parent: string, name: string): string {
    if (!this.has(parent) || (parent.length > 0 && this.get(parent).kind !== 'folder')) {
      throw new Error(`no folder at ${parent}`);
    }
    const clean = name.trim().replace(/[\/\\]/g, '-');
    if (clean.length === 0) {
      throw new Error('empty name');
    }
    return join(parent, this.uniqueName(parent, clean));
  }

  /** The item at `path` and everything inside it; every item for ''. */
  under(path: string): StubNode[] {
    const list: StubNode[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (path.length === 0 || n.path === path || n.path.startsWith(path + '/')) {
        list.push(n);
      }
    });
    return list;
  }

  notebookNodes(): StubNode[] {
    const list: StubNode[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (n.kind === 'notebook') {
        list.push(n);
      }
    });
    return list;
  }

  toItem(node: StubNode): LibraryItem {
    let children = 0;
    let size = node.bytes;
    if (node.kind === 'folder') {
      const prefix = node.path + '/';
      this.nodes.forEach((n: StubNode) => {
        if (parentOf(n.path) === node.path) {
          children++;
        }
        if (n.path.startsWith(prefix)) {
          size += n.bytes;
        }
      });
    }
    const name = baseName(node.path);
    return {
      path: node.path,
      name: node.kind === 'notebook' ? node.title : (node.kind === 'note' ? stemOf(name) : name),
      kind: node.kind,
      parent: parentOf(node.path),
      modifiedMs: node.modifiedMs,
      createdMs: node.createdMs,
      size: size,
      childCount: children,
      notebookId: node.kind === 'notebook' ? node.notebookId : undefined,
      encrypted: node.encrypted,
      color: node.color.length > 0 ? node.color : undefined,
      symbol: node.symbol.length > 0 ? node.symbol : undefined,
      cover: node.cover.length > 0 ? node.cover : undefined,
      pinned: node.pinnedAt > 0,
      locked: node.locked,
      titleHidden: node.kind === 'notebook' && this.hidesTitle(node.path)
    };
  }

  // Folders

  listFolder(path: string, sort: SortOrder): LibraryItem[] {
    if (!this.has(path)) {
      throw new Error(`no folder at ${path}`);
    }
    const items: LibraryItem[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (parentOf(n.path) === path) {
        items.push(this.toItem(n));
      }
    });
    // Pinned items first (M9), each group in the chosen order, like the core.
    const sorted = sortItems(items, sort);
    return sorted.filter((i: LibraryItem) => i.pinned === true)
      .concat(sorted.filter((i: LibraryItem) => i.pinned !== true));
  }

  rename(path: string, newName: string): LibraryItem {
    const node = this.get(path);
    let name = newName.trim().replace(/[\/\\]/g, '-');
    if (name.length === 0) {
      throw new Error('empty name');
    }
    if (node.kind === 'notebook') {
      node.title = name;
      node.modifiedMs = Date.now();
      return this.toItem(node);
    }
    const oldStem = stemOf(baseName(path));
    if (node.kind === 'note') {
      name = name + extensionOf(baseName(path));
    }
    const target = join(parentOf(path), name);
    if (target !== path && this.nodes.has(target)) {
      throw new Error(`${name} already exists`);
    }
    this.relocate(path, target);
    if (node.kind === 'note') {
      this.updateLinks(oldStem, stemOf(name));
    }
    return this.toItem(this.get(target));
  }

  move(path: string, newParent: string): LibraryItem {
    if (newParent === path || newParent.startsWith(path + '/')) {
      throw new Error('cannot move a folder into itself');
    }
    if (!this.has(newParent) || (newParent.length > 0 && this.get(newParent).kind !== 'folder')) {
      throw new Error(`no folder at ${newParent}`);
    }
    const target = join(newParent, baseName(path));
    if (target === path) {
      return this.toItem(this.get(path));
    }
    if (this.nodes.has(target)) {
      throw new Error(`${baseName(path)} already exists there`);
    }
    this.relocate(path, target);
    return this.toItem(this.get(target));
  }

  private relocate(from: string, to: string): void {
    const moved: StubNode[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (n.path === from || n.path.startsWith(from + '/')) {
        moved.push(n);
      }
    });
    for (const n of moved) {
      this.nodes.delete(n.path);
      n.path = to + n.path.substring(from.length);
      this.nodes.set(n.path, n);
    }
    this.recents = this.recents.map((p: string) =>
      p === from || p.startsWith(from + '/') ? to + p.substring(from.length) : p);
  }

  /** [[Old]], [[Old|alias]] and [[Old#heading]] become the new name. */
  private updateLinks(oldStem: string, newStem: string): void {
    if (oldStem === newStem) {
      return;
    }
    const escaped = oldStem.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const re = new RegExp(`(!?\\[\\[)${escaped}(?=[\\]|#])`, 'gi');
    this.nodes.forEach((n: StubNode) => {
      if (n.kind === 'note' && re.test(n.text)) {
        re.lastIndex = 0;
        n.text = n.text.replace(re, `$1${newStem}`);
        n.bytes = utf8Length(n.text);
      }
      re.lastIndex = 0;
    });
  }

  // Trash

  trashItem(path: string): TrashEntry {
    const node = this.get(path);
    const nodes: StubNode[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (n.path === path || n.path.startsWith(path + '/')) {
        nodes.push(n);
      }
    });
    nodes.forEach((n: StubNode) => this.nodes.delete(n.path));
    this.recents = this.recents.filter((p: string) => this.nodes.has(p));
    const item = this.toItem(node);
    const entry: TrashEntry = {
      id: `t${this.nextTrashId++}`,
      name: item.name,
      kind: node.kind,
      originalParent: parentOf(path),
      trashedMs: Date.now(),
      daysLeft: 30
    };
    this.trash.push(new StubTrashed(entry, nodes));
    return entry;
  }

  listTrash(): TrashEntry[] {
    const now = Date.now();
    return this.trash.map((t: StubTrashed): TrashEntry => {
      const e = t.entry;
      return {
        id: e.id,
        name: e.name,
        kind: e.kind,
        originalParent: e.originalParent,
        trashedMs: e.trashedMs,
        daysLeft: Math.max(0, 30 - Math.floor((now - e.trashedMs) / DAY_MS))
      };
    }).sort((a: TrashEntry, b: TrashEntry) => b.trashedMs - a.trashedMs);
  }

  restoreTrash(id: string): LibraryItem {
    const index = this.trash.findIndex((t: StubTrashed) => t.entry.id === id);
    if (index < 0) {
      throw new Error(`no trash entry ${id}`);
    }
    const t = this.trash[index];
    this.trash.splice(index, 1);
    const root = t.nodes[0];
    const oldPath = root.path;
    let parent = t.entry.originalParent;
    if (!this.has(parent)) {
      parent = '';
    }
    const target = join(parent, this.uniqueName(parent, baseName(oldPath)));
    for (const n of t.nodes) {
      n.path = target + n.path.substring(oldPath.length);
      this.nodes.set(n.path, n);
    }
    return this.toItem(this.get(target));
  }

  deleteTrash(id: string): void {
    this.trash = this.trash.filter((t: StubTrashed) => t.entry.id !== id);
  }

  emptyTrash(): void {
    this.trash = [];
  }

  purgeTrash(retentionDays: number): number {
    const cutoff = Date.now() - retentionDays * DAY_MS;
    const before = this.trash.length;
    this.trash = this.trash.filter((t: StubTrashed) => t.entry.trashedMs > cutoff);
    return before - this.trash.length;
  }

  // Index, search, recents

  status(): IndexStatus {
    return { indexed: this.nodes.size, total: this.nodes.size, ready: true };
  }

  search(query: string, limit: number): SearchHit[] {
    const q = StubQuery.parse(query);
    const hits: SearchHit[] = [];
    if (q.isEmpty()) {
      return hits;
    }
    this.nodes.forEach((n: StubNode) => {
      if (hits.length >= limit || n.kind === 'folder') {
        return;
      }
      const item = this.toItem(n);
      if (item.titleHidden === true) {
        // As in the core: a hidden title isn't found by its name either.
        return;
      }
      const title = item.name.toLowerCase();
      const body = n.text.toLowerCase();
      const all = `${title}\n${body}`;
      if (q.kinds.length > 0 && q.kinds.indexOf(n.kind) < 0) {
        return;
      }
      if (q.paths.some((p: string) => !n.path.toLowerCase().startsWith(p.replace(/\/$/, '') + '/'))) {
        return;
      }
      if (q.titleWords.some((w: string) => title.indexOf(w) < 0)) {
        return;
      }
      if (q.words.some((w: string) => all.indexOf(w) < 0) || q.excluded.some((w: string) => all.indexOf(w) >= 0)) {
        return;
      }
      if (q.tags.length > 0) {
        const tags = stubTagsOf(n.text);
        if (!q.tags.every((t: string) => tags.some((x: string) => x === t || x.startsWith(t + '/')))) {
          return;
        }
      }
      hits.push(snippetHit(item, n.text, q.words));
    });
    return hits;
  }

  quickSwitch(query: string, limit: number): LibraryItem[] {
    const q = query.trim().toLowerCase();
    if (q.length === 0) {
      return this.recent(limit);
    }
    const scored: ScoredItem[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (n.kind === 'folder') {
        return;
      }
      const item = this.toItem(n);
      if (item.titleHidden === true) {
        return;
      }
      const score = fuzzyScore(item.name.toLowerCase(), q);
      if (score > 0) {
        const recentBonus = this.recents.indexOf(n.path) >= 0 ? 5 : 0;
        scored.push(new ScoredItem(item, score + recentBonus));
      }
    });
    scored.sort((a: ScoredItem, b: ScoredItem) => b.score - a.score || naturalCompare(a.item.name, b.item.name));
    return scored.slice(0, limit).map((s: ScoredItem) => s.item);
  }

  markOpened(path: string): void {
    this.recents = [path].concat(this.recents.filter((p: string) => p !== path)).slice(0, RECENT_MAX);
  }

  recent(limit: number): LibraryItem[] {
    return this.recents.filter((p: string) => this.nodes.has(p)).slice(0, limit)
      .map((p: string) => this.toItem(this.get(p)));
  }

  // Links and tags

  resolveLink(target: string, fromPath: string): string | undefined {
    let t = target.split('|')[0].split('#')[0].trim();
    if (t.length === 0) {
      return fromPath;
    }
    t = t.normalize('NFC');
    const lower = t.toLowerCase();
    const candidates: StubNode[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (n.kind === 'folder') {
        return;
      }
      const p = n.path.toLowerCase();
      if (lower.indexOf('/') >= 0) {
        if (p === lower || p === `${lower}.md` || p.endsWith(`/${lower}`) || p.endsWith(`/${lower}.md`)) {
          candidates.push(n);
        }
      } else {
        const name = baseName(p);
        if (name === `${lower}.md` || (n.kind !== 'note' && name === lower) ||
          (n.kind === 'notebook' && n.title.toLowerCase() === lower)) {
          candidates.push(n);
        }
      }
    });
    if (candidates.length === 0) {
      return undefined;
    }
    const folder = parentOf(fromPath);
    candidates.sort((a: StubNode, b: StubNode) => {
      const sameA = parentOf(a.path) === folder ? 0 : 1;
      const sameB = parentOf(b.path) === folder ? 0 : 1;
      return sameA - sameB || a.path.length - b.path.length || naturalCompare(a.path, b.path);
    });
    return candidates[0].path;
  }

  backlinks(path: string): LinkRef[] {
    const refs: LinkRef[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (n.kind !== 'note' || n.path === path) {
        return;
      }
      const lines = n.text.split('\n');
      lines.forEach((line: string, i: number) => {
        const re = /\[\[([^\]]+)\]\]/g;
        let m = re.exec(line);
        while (m !== null) {
          if (this.resolveLink(m[1], n.path) === path) {
            refs.push(linkRef(n, i, line));
            break;
          }
          m = re.exec(line);
        }
      });
    });
    return refs;
  }

  unlinkedMentions(path: string): LinkRef[] {
    const refs: LinkRef[] = [];
    const title = this.toItem(this.get(path)).name;
    if (title.length < 3 || /^[0-9]+$/.test(title)) {
      return refs;
    }
    const needle = title.toLowerCase();
    this.nodes.forEach((n: StubNode) => {
      if (n.kind !== 'note' || n.path === path) {
        return;
      }
      n.text.split('\n').forEach((line: string, i: number) => {
        const bare = line.replace(/\[\[[^\]]*\]\]/g, ' ').replace(/`[^`]*`/g, ' ').toLowerCase();
        const at = bare.indexOf(needle);
        if (at >= 0 && isWordEdge(bare, at - 1) && isWordEdge(bare, at + needle.length)) {
          refs.push(linkRef(n, i, line));
        }
      });
    });
    return refs;
  }

  tags(): TagCount[] {
    const counts: Map<string, number> = new Map();
    this.nodes.forEach((n: StubNode) => {
      if (n.kind === 'note') {
        stubTagsOf(n.text).forEach((t: string) => counts.set(t, (counts.get(t) ?? 0) + 1));
      }
    });
    const list: TagCount[] = [];
    counts.forEach((count: number, tag: string) => list.push({ tag: tag, count: count }));
    return list.sort((a: TagCount, b: TagCount) => naturalCompare(a.tag, b.tag));
  }

  itemsWithTag(tag: string): LibraryItem[] {
    const want = tag.replace(/^#/, '').toLowerCase();
    const items: LibraryItem[] = [];
    this.nodes.forEach((n: StubNode) => {
      if (n.kind === 'note' && stubTagsOf(n.text).some((t: string) => t === want || t.startsWith(want + '/'))) {
        items.push(this.toItem(n));
      }
    });
    return items.sort((a: LibraryItem, b: LibraryItem) => naturalCompare(a.name, b.name));
  }
}

class ScoredItem {
  item: LibraryItem;
  score: number;

  constructor(item: LibraryItem, score: number) {
    this.item = item;
    this.score = score;
  }
}

function isWordEdge(s: string, i: number): boolean {
  return i < 0 || i >= s.length || /[\s.,;:!?()\[\]"'-]/.test(s.charAt(i));
}

function linkRef(n: StubNode, line: number, context: string): LinkRef {
  return { sourcePath: n.path, sourceTitle: stemOf(baseName(n.path)), line: line, context: context };
}

/** Subsequence match: consecutive and word-start characters score higher; 0 is no match. */
export function fuzzyScore(name: string, query: string): number {
  let score = 0;
  let at = 0;
  let last = -2;
  for (let i = 0; i < query.length; i++) {
    const c = query.charAt(i);
    if (c === ' ') {
      continue;
    }
    const found = name.indexOf(c, at);
    if (found < 0) {
      return 0;
    }
    score += 1;
    if (found === last + 1) {
      score += 2;
    }
    if (found === 0 || name.charAt(found - 1) === ' ') {
      score += 3;
    }
    last = found;
    at = found + 1;
  }
  if (name.startsWith(query)) {
    score += 10;
  }
  return score;
}

function snippetHit(item: LibraryItem, text: string, words: string[]): SearchHit {
  const lines = text.split('\n');
  let line = 0;
  let snippet = lines.length > 0 ? lines[0] : '';
  for (let i = 0; i < lines.length && words.length > 0; i++) {
    const lower = lines[i].toLowerCase();
    if (words.some((w: string) => lower.indexOf(w) >= 0)) {
      line = i;
      snippet = lines[i];
      break;
    }
  }
  if (snippet.length > 160) {
    snippet = snippet.substring(0, 160) + '…';
  }
  for (const w of words) {
    const at = snippet.toLowerCase().indexOf(w);
    if (at >= 0 && w.length > 0) {
      snippet = snippet.substring(0, at) + MARK_START + snippet.substring(at, at + w.length) + MARK_END +
        snippet.substring(at + w.length);
    }
  }
  return { path: item.path, title: item.name, kind: item.kind, snippet: snippet, line: line };
}

/** Sorts like the core: folders first when asked, then the field, natural order for names. */
export function sortItems(items: LibraryItem[], sort: SortOrder): LibraryItem[] {
  const dir = sort.ascending ? 1 : -1;
  return items.sort((a: LibraryItem, b: LibraryItem) => {
    if (sort.foldersFirst) {
      const fa = a.kind === 'folder' ? 0 : 1;
      const fb = b.kind === 'folder' ? 0 : 1;
      if (fa !== fb) {
        return fa - fb;
      }
    }
    let c = 0;
    switch (sort.field) {
      case 'modified':
        c = a.modifiedMs - b.modifiedMs;
        break;
      case 'created':
        c = a.createdMs - b.createdMs;
        break;
      case 'size':
        c = a.size - b.size;
        break;
      case 'kind':
        c = kindRank(a.kind) - kindRank(b.kind);
        break;
      default:
        c = 0;
    }
    if (c === 0) {
      c = naturalCompare(a.name, b.name);
    }
    return c * dir;
  });
}
