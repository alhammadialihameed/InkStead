// SPDX-License-Identifier: GPL-3.0-or-later

import {
  CoreBytes,
  DiffKind,
  DiffSpan,
  InkDocument,
  InkLibrary,
  InkNote,
  InkNotebook,
  NoteVersion,
  PageVersion,
  VersionReason
} from 'libinkstead_ohos.so';

// Version history per note (M8, ORG-12) without ArkUI: records copied into plain objects, the
// timeline's days, and the stub's in-memory versions and word diff.

/** A version with plain numbers and nulls (napi may give bigint or undefined). */
export function normVersion(v: NoteVersion): NoteVersion {
  const name = v.name;
  const from = v.restoredFromMs;
  return {
    id: v.id,
    timeMs: Number(v.timeMs),
    deviceId: v.deviceId,
    deviceName: v.deviceName,
    thisDevice: v.thisDevice,
    reason: v.reason,
    name: name === undefined || name === null || name.length === 0 ? null : name,
    restoredFromMs: from === undefined || from === null ? null : Number(from),
    length: Number(v.length)
  };
}

/** One day of the timeline. `day` is local midnight in ms. */
export interface VersionDay {
  day: number;
  versions: NoteVersion[];
}

export function startOfDay(ms: number): number {
  const d = new Date(ms);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

/** Versions grouped by local day, newest day and newest version first. */
export function groupByDay(versions: NoteVersion[]): VersionDay[] {
  const sorted = versions.slice().sort((a: NoteVersion, b: NoteVersion): number => b.timeMs - a.timeMs);
  const days: VersionDay[] = [];
  for (const v of sorted) {
    const day = startOfDay(v.timeMs);
    if (days.length > 0 && days[days.length - 1].day === day) {
      days[days.length - 1].versions.push(v);
    } else {
      days.push({ day: day, versions: [v] });
    }
  }
  return days;
}

/** Words and the spaces between them, as separate tokens. */
export function diffTokens(text: string): string[] {
  const out: string[] = [];
  let current = '';
  let inSpace = false;
  for (const ch of text) {
    const space = ch.trim().length === 0;
    if (current.length > 0 && space !== inSpace) {
      out.push(current);
      current = '';
    }
    inSpace = space;
    current += ch;
  }
  if (current.length > 0) {
    out.push(current);
  }
  return out;
}

/** A word diff for the stub: longest common subsequence over words and spaces. */
export function wordDiff(oldText: string, newText: string): DiffSpan[] {
  const a = diffTokens(oldText);
  const b = diffTokens(newText);
  const lcs: number[][] = [];
  for (let i = 0; i <= a.length; i++) {
    const row: number[] = [];
    for (let j = 0; j <= b.length; j++) {
      row.push(0);
    }
    lcs.push(row);
  }
  for (let i = a.length - 1; i >= 0; i--) {
    for (let j = b.length - 1; j >= 0; j--) {
      lcs[i][j] = a[i] === b[j] ? lcs[i + 1][j + 1] + 1 : Math.max(lcs[i + 1][j], lcs[i][j + 1]);
    }
  }
  const out: DiffSpan[] = [];
  const push = (kind: DiffKind, text: string): void => {
    if (out.length > 0 && out[out.length - 1].kind === kind) {
      out[out.length - 1].text += text;
    } else {
      out.push({ kind: kind, text: text });
    }
  };
  let i = 0;
  let j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] === b[j]) {
      push('same', a[i]);
      i++;
      j++;
    } else if (i < a.length && (j === b.length || lcs[i + 1][j] >= lcs[i][j + 1])) {
      // Removed text before added text, as the core orders them.
      push('removed', a[i]);
      i++;
    } else {
      push('added', b[j]);
      j++;
    }
  }
  return out;
}

class StoredVersion {
  info: NoteVersion;
  text: string;

  constructor(info: NoteVersion, text: string) {
    this.info = info;
    this.text = text;
  }
}

/**
 * Version history without the core: versions kept in memory per note path, saved when the app
 * asks (closing a note) and when the list is asked for a note with none.
 */
export class StubHistory {
  private versions: Map<string, StoredVersion[]> = new Map<string, StoredVersion[]>();
  private counter: number = 0;
  private openNote: (path: string) => InkNote;
  private clock: () => number;

  constructor(openNote: (path: string) => InkNote, clock: () => number) {
    this.openNote = openNote;
    this.clock = clock;
  }

  private stored(path: string): StoredVersion[] {
    return this.versions.get(path) ?? [];
  }

  private save(path: string, text: string, reason: VersionReason, from: number | null): void {
    const list = this.stored(path);
    const last = list.length > 0 ? list[list.length - 1].info.timeMs : 0;
    this.counter++;
    const info: NoteVersion = {
      id: `v-stub${this.counter}`,
      timeMs: Math.max(this.clock(), last + 1),
      deviceId: 'd-stub',
      deviceName: '',
      thisDevice: true,
      reason: list.length === 0 ? 'first' : reason,
      name: null,
      restoredFromMs: from,
      length: text.length
    };
    list.push(new StoredVersion(info, text));
    this.versions.set(path, list);
  }

  private find(path: string, version: string): StoredVersion {
    const found = this.stored(path).find((s: StoredVersion): boolean => s.info.id === version);
    if (found === undefined) {
      throw new Error(`No version ${version}`);
    }
    return found;
  }

  noteVersions(path: string): NoteVersion[] {
    if (this.stored(path).length === 0) {
      this.save(path, this.openNote(path).text(), 'first', null);
    }
    return this.stored(path).map((s: StoredVersion): NoteVersion => s.info).reverse();
  }

  versionText(path: string, version: string): string {
    return this.find(path, version).text;
  }

  versionChanges(path: string, version: string): DiffSpan[] {
    const list = this.stored(path);
    const at = list.findIndex((s: StoredVersion): boolean => s.info.id === version);
    if (at < 0) {
      throw new Error(`No version ${version}`);
    }
    return wordDiff(at > 0 ? list[at - 1].text : list[at].text, list[at].text);
  }

  restoreVersion(path: string, version: string): void {
    const old = this.find(path, version);
    const note = this.openNote(path);
    const now = note.text();
    if (now === old.text) {
      return;
    }
    const list = this.stored(path);
    if (list.length === 0 || list[list.length - 1].text !== now) {
      this.save(path, now, 'before-change', null);
    }
    note.setText(old.text);
    note.save();
    this.save(path, old.text, 'restored', old.info.timeMs);
  }

  nameVersion(path: string, version: string, name: string): void {
    const found = this.find(path, version);
    const trimmed = name.trim();
    found.info.name = trimmed.length > 0 ? trimmed : null;
  }

  checkpointNote(path: string): boolean {
    const text = this.openNote(path).text();
    const list = this.stored(path);
    if (list.length > 0 && list[list.length - 1].text === text) {
      return false;
    }
    this.save(path, text, 'edited', null);
    return true;
  }
}

/** The version history calls of the app's library, with plain records. */
export class HistoryApi {
  private lib: InkLibrary;

  constructor(lib: InkLibrary) {
    this.lib = lib;
  }

  noteVersions(path: string): NoteVersion[] {
    return this.lib.noteVersions(path).map((v: NoteVersion): NoteVersion => normVersion(v));
  }

  versionText(path: string, version: string): string {
    return this.lib.versionText(path, version);
  }

  versionChanges(path: string, version: string): DiffSpan[] {
    return this.lib.versionChanges(path, version).map((s: DiffSpan): DiffSpan => {
      return { kind: s.kind, text: s.text };
    });
  }

  restoreVersion(path: string, version: string): void {
    this.lib.restoreVersion(path, version);
  }

  nameVersion(path: string, version: string, name: string): void {
    this.lib.nameVersion(path, version, name);
  }

  checkpointNote(path: string): boolean {
    return this.lib.checkpointNote(path);
  }
}

// --- Notebooks and documents (ORG-12) ---

/**
 * A version with what it is of: a note (`pageId` empty, not `annotations`), a notebook page or
 * the ink on a PDF page, or a document's annotations.
 */
export interface PartVersion extends NoteVersion {
  pageId: string;
  /** The page's position, from 0; -1 when it is not a page or unknown. */
  page: number;
  annotations: boolean;
}

export function noteVersion(v: NoteVersion): PartVersion {
  const n = normVersion(v);
  return {
    id: n.id,
    timeMs: n.timeMs,
    deviceId: n.deviceId,
    deviceName: n.deviceName,
    thisDevice: n.thisDevice,
    reason: n.reason,
    name: n.name,
    restoredFromMs: n.restoredFromMs,
    length: n.length,
    pageId: '',
    page: -1,
    annotations: false
  };
}

export function partVersion(p: PageVersion): PartVersion {
  const v = noteVersion(p.version);
  const id = p.pageId;
  const page = p.page;
  v.pageId = id === undefined || id === null ? '' : id;
  v.page = page === undefined || page === null ? -1 : Number(page);
  v.annotations = v.pageId.length === 0;
  return v;
}

/** True when two versions are of the same part (the same page, or the annotations). */
export function samePart(a: PartVersion, b: PartVersion): boolean {
  return a.pageId === b.pageId && a.annotations === b.annotations;
}

/** What the preview of a version shows: text, changes, or a page (PNG). */
export interface VersionContent {
  text: string;
  changes: DiffSpan[];
  png: ArrayBuffer | null;
}

function textContent(text: string): VersionContent {
  return { text: text, changes: [], png: null };
}

function changesContent(changes: DiffSpan[]): VersionContent {
  const plain = changes.map((s: DiffSpan): DiffSpan => {
    return { kind: s.kind, text: s.text };
  });
  return { text: '', changes: plain, png: null };
}

function pngContent(bytes: CoreBytes): VersionContent {
  const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
  return { text: '', changes: [], png: buffer };
}

export type VersionSourceKind = 'note' | 'notebook' | 'document';

/** Pixels per point of page previews. */
const PREVIEW_SCALE = 2;

/** The versions, previews and actions one history sheet shows. */
export interface VersionSource {
  kind(): VersionSourceKind;
  /** Newest first. */
  versions(): PartVersion[];
  content(v: PartVersion, changes: boolean): VersionContent;
  restore(v: PartVersion): void;
  name(v: PartVersion, name: string): void;
}

/** The versions of a note. */
export class NoteVersionSource implements VersionSource {
  private api: HistoryApi;
  private path: string;

  constructor(api: HistoryApi, path: string) {
    this.api = api;
    this.path = path;
  }

  kind(): VersionSourceKind {
    return 'note';
  }

  versions(): PartVersion[] {
    return this.api.noteVersions(this.path).map((v: NoteVersion): PartVersion => noteVersion(v));
  }

  content(v: PartVersion, changes: boolean): VersionContent {
    return changes ? changesContent(this.api.versionChanges(this.path, v.id))
      : textContent(this.api.versionText(this.path, v.id));
  }

  restore(v: PartVersion): void {
    this.api.restoreVersion(this.path, v.id);
  }

  name(v: PartVersion, name: string): void {
    this.api.nameVersion(this.path, v.id, name);
  }
}

/** The versions of a notebook's pages. */
export class NotebookVersionSource implements VersionSource {
  private book: InkNotebook;

  constructor(book: InkNotebook) {
    this.book = book;
  }

  kind(): VersionSourceKind {
    return 'notebook';
  }

  versions(): PartVersion[] {
    return this.book.pageVersions().map((p: PageVersion): PartVersion => partVersion(p));
  }

  content(v: PartVersion, changes: boolean): VersionContent {
    return pngContent(this.book.pageVersionPng(v.pageId, v.id, PREVIEW_SCALE, changes));
  }

  restore(v: PartVersion): void {
    this.book.restorePageVersion(v.pageId, v.id);
  }

  name(v: PartVersion, name: string): void {
    this.book.namePageVersion(v.pageId, v.id, name);
  }
}

/** The versions of a document's annotations and ink. */
export class DocumentVersionSource implements VersionSource {
  private doc: InkDocument;

  constructor(doc: InkDocument) {
    this.doc = doc;
  }

  kind(): VersionSourceKind {
    return 'document';
  }

  versions(): PartVersion[] {
    return this.doc.versions().map((p: PageVersion): PartVersion => partVersion(p));
  }

  content(v: PartVersion, changes: boolean): VersionContent {
    if (!v.annotations) {
      return pngContent(this.doc.pageVersionPng(v.pageId, v.id, PREVIEW_SCALE, changes));
    }
    return changes ? changesContent(this.doc.annotationsVersionChanges(v.id))
      : textContent(this.doc.annotationsVersionText(v.id));
  }

  restore(v: PartVersion): void {
    this.doc.restoreVersion(v.annotations ? null : v.pageId, v.id);
  }

  name(v: PartVersion, name: string): void {
    this.doc.nameVersion(v.annotations ? null : v.pageId, v.id, name);
  }
}
