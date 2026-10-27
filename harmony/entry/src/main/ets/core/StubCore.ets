// SPDX-License-Identifier: GPL-3.0-or-later

import {
  Affine,
  ChangeKind,
  CloudAuthRequest,
  CloudProvider,
  CoreBytes,
  DeviceInfo,
  Handoff,
  IndexStatus,
  InkDocument,
  InkLibrary,
  InkNote,
  InkNotebook,
  InkPage,
  InkPoint,
  JoinPending,
  LanAdapter,
  LanPeer,
  LibraryChange,
  LibraryItem,
  LibraryObserver,
  LinkRef,
  NotebookSummary,
  PageChange,
  PageSummary,
  PairingOffer,
  PairingRequest,
  PenPreset,
  Rect,
  SearchHit,
  SortOrder,
  StrokeStyle,
  StrokeView,
  SyncStatus,
  TagCount,
  Transport,
  TrashEntry
} from 'libinkstead_ohos.so';
import { applyAffine, distanceToSegment, pointInPolygon } from '../editor/InkGeometry';
import { baseName, StubNode, StubNote, StubTree } from './StubTree';
import { stubDocument } from './StubDocument';
import { stubMarkdownHtml } from './StubMarkdown';
// M6
import {
  AgendaItem,
  BaseResult,
  CalendarDay,
  CalloutType,
  InkBlockRef,
  MdBlock,
  Reminder,
  SlideDeck,
  TaskFields,
  TaskFilter,
  TaskItem,
  TemplateContext,
  TemplateResult
} from 'libinkstead_ohos.so';
import { StubKnowledge } from '../knowledge/StubKnowledge';

/** The front matter keys setDocumentMeta keeps; the core ignores the others too. */
export const DOCUMENT_META_KEYS: string[] =
  ['source-url', 'saved', 'author', 'published', 'source-original', 'conversion-method'];

/** The <title> of a page, spaces collapsed, or ''. */
function htmlTitle(html: string): string {
  const m = /<title[^>]*>([\s\S]*?)<\/title>/i.exec(html);
  return m === null ? '' : m[1].replace(/\s+/g, ' ').trim();
}

// An in-memory stand-in for the Rust core, used when libinkstead_ohos.so is not packaged (for
// example on a fresh checkout in the emulator). It implements the same interfaces with simple
// geometry so the editors can be tried end to end. Nothing is written to disk. The library tree,
// trash, search and links are in StubTree.ets, the Markdown functions in StubMarkdown.ets.

const A4_WIDTH = 595.28;
const A4_HEIGHT = 841.89;

let nextId = 1;

function newId(prefix: string): string {
  nextId += 1;
  return `${prefix}-${Date.now().toString(36)}-${nextId.toString(36)}`;
}

/** Opacity per tool, close to what the core uses. */
export function stubOpacity(tool: string): number {
  if (tool === 'highlighter') {
    return 0.35;
  }
  return tool === 'pencil' ? 0.9 : 1;
}

/** Half width at one point. Ballpoint barely reacts to pressure; the highlighter not at all. */
function halfWidth(style: StrokeStyle, p: InkPoint): number {
  const pressure = p.pressure < 0 ? 0.5 : Math.min(1, Math.max(0, p.pressure));
  switch (style.tool) {
    case 'highlighter':
      return style.width / 2;
    case 'fountain':
      return style.width / 2 * (0.45 + 1.1 * pressure);
    case 'pencil':
      return style.width / 2 * (0.6 + 0.6 * pressure);
    default:
      return style.width / 2 * (0.85 + 0.3 * pressure);
  }
}

/** A variable-width outline: left side forward, right side back, round dot for a single point. */
export function stubOutline(style: StrokeStyle, points: InkPoint[]): number[] {
  const out: number[] = [];
  if (points.length === 0) {
    return out;
  }
  if (points.length === 1) {
    const r = halfWidth(style, points[0]);
    for (let i = 0; i < 12; i++) {
      const a = i / 12 * Math.PI * 2;
      out.push(points[0].x + Math.cos(a) * r, points[0].y + Math.sin(a) * r);
    }
    return out;
  }
  const left: number[] = [];
  const right: number[] = [];
  for (let i = 0; i < points.length; i++) {
    const prev = points[Math.max(0, i - 1)];
    const next = points[Math.min(points.length - 1, i + 1)];
    let dx = next.x - prev.x;
    let dy = next.y - prev.y;
    const len = Math.hypot(dx, dy);
    if (len < 1e-6) {
      dx = 1;
      dy = 0;
    } else {
      dx /= len;
      dy /= len;
    }
    const r = halfWidth(style, points[i]);
    left.push(points[i].x - dy * r, points[i].y + dx * r);
    right.push(points[i].x + dy * r, points[i].y - dx * r);
  }
  for (let i = 0; i < left.length; i += 2) {
    out.push(left[i], left[i + 1]);
  }
  for (let i = right.length - 2; i >= 0; i -= 2) {
    out.push(right[i], right[i + 1]);
  }
  return out;
}

function boundsOf(points: InkPoint[]): Rect {
  if (points.length === 0) {
    return { x: 0, y: 0, width: 0, height: 0 };
  }
  let minX = points[0].x;
  let minY = points[0].y;
  let maxX = minX;
  let maxY = minY;
  for (const p of points) {
    minX = Math.min(minX, p.x);
    minY = Math.min(minY, p.y);
    maxX = Math.max(maxX, p.x);
    maxY = Math.max(maxY, p.y);
  }
  return { x: minX, y: minY, width: maxX - minX, height: maxY - minY };
}

class StubStroke {
  id: string;
  style: StrokeStyle;
  points: InkPoint[];

  constructor(id: string, style: StrokeStyle, points: InkPoint[]) {
    this.id = id;
    this.style = style;
    this.points = points;
  }

  view(): StrokeView {
    return {
      id: this.id,
      style: this.style,
      bbox: boundsOf(this.points),
      outline: stubOutline(this.style, this.points),
      opacity: stubOpacity(this.style.tool)
    };
  }
}

/** One undo step: strokes it removed and strokes it added. */
class StubEdit {
  removed: StubStroke[] = [];
  added: StubStroke[] = [];
}

class StubPageData {
  id: string;
  template: string;
  bookmarked: boolean = false;
  modifiedMs: number = Date.now();
  strokes: StubStroke[] = [];

  constructor(id: string, template: string) {
    this.id = id;
    this.template = template;
  }
}

function changeOf(edit: StubEdit, reverse: boolean): PageChange {
  const removed = reverse ? edit.added : edit.removed;
  const added = reverse ? edit.removed : edit.added;
  return {
    added: added.map((s: StubStroke) => s.view()),
    removed: removed.map((s: StubStroke) => s.id)
  };
}

class StubPage implements InkPage {
  private data: StubPageData;
  private book: StubNotebook;
  private undoStack: StubEdit[] = [];
  private redoStack: StubEdit[] = [];

  constructor(book: StubNotebook, data: StubPageData) {
    this.book = book;
    this.data = data;
  }

  summary(): PageSummary {
    return this.book.summaryOf(this.data);
  }

  strokes(): StrokeView[] {
    return this.data.strokes.map((s: StubStroke) => s.view());
  }

  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView {
    const stroke = new StubStroke(newId('s'), style, points.slice());
    const edit = new StubEdit();
    edit.added.push(stroke);
    this.commit(edit);
    return stroke.view();
  }

  eraseStrokesAt(path: InkPoint[], radius: number): PageChange {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (this.touches(s, path, radius + s.style.width / 2)) {
        edit.removed.push(s);
      }
    }
    return this.commit(edit);
  }

  erasePartial(path: InkPoint[], radius: number): PageChange {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      const reach = radius + s.style.width / 2;
      if (!this.touches(s, path, reach)) {
        continue;
      }
      edit.removed.push(s);
      let run: InkPoint[] = [];
      for (const p of s.points) {
        if (this.near(p, path, reach)) {
          if (run.length > 1) {
            edit.added.push(new StubStroke(newId('s'), s.style, run));
          }
          run = [];
        } else {
          run.push(p);
        }
      }
      if (run.length > 1) {
        edit.added.push(new StubStroke(newId('s'), s.style, run));
      }
    }
    return this.commit(edit);
  }

  selectLasso(polygon: number[]): string[] {
    const ids: string[] = [];
    for (const s of this.data.strokes) {
      let inside = 0;
      for (const p of s.points) {
        if (pointInPolygon(p.x, p.y, polygon)) {
          inside++;
        }
      }
      if (s.points.length > 0 && inside / s.points.length >= 0.7) {
        ids.push(s.id);
      }
    }
    return ids;
  }

  transform(ids: string[], m: Affine): PageChange {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (ids.indexOf(s.id) < 0) {
        continue;
      }
      edit.removed.push(s);
      const moved = s.points.map((p: InkPoint): InkPoint => {
        const q = applyAffine(m, p.x, p.y);
        return {
          x: q[0],
          y: q[1],
          pressure: p.pressure,
          altitude: p.altitude,
          azimuth: p.azimuth,
          tMs: p.tMs
        };
      });
      const scale = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
      const style: StrokeStyle = { tool: s.style.tool, color: s.style.color, width: s.style.width * scale };
      edit.added.push(new StubStroke(newId('s'), style, moved));
    }
    return this.commit(edit);
  }

  delete(ids: string[]): PageChange {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (ids.indexOf(s.id) >= 0) {
        edit.removed.push(s);
      }
    }
    return this.commit(edit);
  }

  undo(): PageChange {
    const edit = this.undoStack.pop();
    if (edit === undefined) {
      return { added: [], removed: [] };
    }
    this.apply(edit, true);
    this.redoStack.push(edit);
    return changeOf(edit, true);
  }

  redo(): PageChange {
    const edit = this.redoStack.pop();
    if (edit === undefined) {
      return { added: [], removed: [] };
    }
    this.apply(edit, false);
    this.undoStack.push(edit);
    return changeOf(edit, false);
  }

  canUndo(): boolean {
    return this.undoStack.length > 0;
  }

  canRedo(): boolean {
    return this.redoStack.length > 0;
  }

  save(): void {
    // Nothing to write: the stub keeps everything in memory.
  }

  /** The stub is a single device, so nothing ever arrives from elsewhere. */
  takeRemoteChange(): PageChange {
    return { added: [], removed: [] };
  }

  private commit(edit: StubEdit): PageChange {
    if (edit.removed.length === 0 && edit.added.length === 0) {
      return { added: [], removed: [] };
    }
    this.apply(edit, false);
    this.undoStack.push(edit);
    this.redoStack = [];
    return changeOf(edit, false);
  }

  private apply(edit: StubEdit, reverse: boolean): void {
    const removed = reverse ? edit.added : edit.removed;
    const added = reverse ? edit.removed : edit.added;
    let at = this.data.strokes.length;
    if (removed.length > 0) {
      const first = this.data.strokes.indexOf(removed[0]);
      if (first >= 0) {
        at = first;
      }
    }
    const kept = this.data.strokes.filter((s: StubStroke) => removed.indexOf(s) < 0);
    at = Math.min(at, kept.length);
    this.data.strokes = kept.slice(0, at).concat(added).concat(kept.slice(at));
    this.data.modifiedMs = Date.now();
  }

  private touches(s: StubStroke, path: InkPoint[], reach: number): boolean {
    for (const p of s.points) {
      if (this.near(p, path, reach)) {
        return true;
      }
    }
    return false;
  }

  private near(p: InkPoint, path: InkPoint[], reach: number): boolean {
    if (path.length === 1) {
      return Math.hypot(p.x - path[0].x, p.y - path[0].y) <= reach;
    }
    for (let i = 1; i < path.length; i++) {
      if (distanceToSegment(p.x, p.y, path[i - 1].x, path[i - 1].y, path[i].x, path[i].y) <= reach) {
        return true;
      }
    }
    return false;
  }
}

class StubNotebook implements InkNotebook {
  private notebookId: string;
  private notebookTitle: string;
  private list: StubPageData[] = [];

  constructor(id: string, title: string) {
    this.notebookId = id;
    this.notebookTitle = title;
    this.list.push(new StubPageData(newId('p'), 'lined'));
  }

  id(): string {
    return this.notebookId;
  }

  title(): string {
    return this.notebookTitle;
  }

  setTitle(title: string): void {
    this.notebookTitle = title;
  }

  pages(): PageSummary[] {
    return this.list.map((p: StubPageData) => this.summaryOf(p));
  }

  addPage(at: number, template: string): PageSummary {
    const page = new StubPageData(newId('p'), template);
    const index = Math.max(0, Math.min(this.list.length, at));
    this.list.splice(index, 0, page);
    return this.summaryOf(page);
  }

  movePage(from: number, to: number): void {
    if (from < 0 || from >= this.list.length) {
      return;
    }
    const page = this.list.splice(from, 1)[0];
    this.list.splice(Math.max(0, Math.min(this.list.length, to)), 0, page);
  }

  duplicatePage(pageId: string): PageSummary {
    const index = this.indexOf(pageId);
    const source = this.list[index];
    const copy = new StubPageData(newId('p'), source.template);
    copy.strokes = source.strokes.map((s: StubStroke) => new StubStroke(newId('s'), s.style, s.points.slice()));
    this.list.splice(index + 1, 0, copy);
    return this.summaryOf(copy);
  }

  deletePage(pageId: string): void {
    this.list.splice(this.indexOf(pageId), 1);
    if (this.list.length === 0) {
      this.list.push(new StubPageData(newId('p'), 'lined'));
    }
  }

  setTemplate(pageId: string, template: string): void {
    this.list[this.indexOf(pageId)].template = template;
  }

  setBookmark(pageId: string, bookmarked: boolean): void {
    this.list[this.indexOf(pageId)].bookmarked = bookmarked;
  }

  openPage(pageId: string): InkPage {
    return new StubPage(this, this.list[this.indexOf(pageId)]);
  }

  pageSvg(pageId: string): string {
    const page = this.list[this.indexOf(pageId)];
    const paths = page.strokes.map((s: StubStroke) => {
      const o = stubOutline(s.style, s.points);
      let d = '';
      for (let i = 0; i < o.length; i += 2) {
        d += `${i === 0 ? 'M' : 'L'}${o[i].toFixed(1)} ${o[i + 1].toFixed(1)} `;
      }
      const rgb = s.style.color.substring(0, 7);
      return `<path d="${d}Z" fill="${rgb}" fill-opacity="${stubOpacity(s.style.tool)}"/>`;
    });
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${A4_WIDTH} ${A4_HEIGHT}">` +
      `<rect width="${A4_WIDTH}" height="${A4_HEIGHT}" fill="#ffffff"/>${paths.join('')}</svg>`;
  }

  summaryOf(page: StubPageData): PageSummary {
    return {
      id: page.id,
      index: this.list.indexOf(page),
      template: page.template,
      width: A4_WIDTH,
      height: A4_HEIGHT,
      bookmarked: page.bookmarked,
      modifiedMs: page.modifiedMs
    };
  }

  private indexOf(pageId: string): number {
    const index = this.list.findIndex((p: StubPageData) => p.id === pageId);
    if (index < 0) {
      throw new Error(`no page ${pageId}`);
    }
    return index;
  }
}

/** A fresh ink page for a PDF page in the stub (M3). */
export function newStubInkPage(): InkPage {
  const book = new StubNotebook(newId('d'), 'PDF ink');
  return book.openPage(book.pages()[0].id);
}

/** Crockford base32 without I, L, O and U, as in the core's codes. */
const CODE_ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/** `groups` groups of four random characters, joined with '-'. Not secure; the stub only shows it. */
export function stubCode(groups: number): string {
  const parts: string[] = [];
  for (let g = 0; g < groups; g++) {
    let part = '';
    for (let i = 0; i < 4; i++) {
      part += CODE_ALPHABET.charAt(Math.floor(Math.random() * CODE_ALPHABET.length));
    }
    parts.push(part);
  }
  return parts.join('-');
}

/** How long a pairing offer is valid (SYN-06). */
export const PAIRING_VALID_MS = 5 * 60 * 1000;

/** The stub's pretend new device answers an offer this long after it is made. */
export const STUB_REQUEST_AFTER_MS = 4000;

/** The stub's pretend other device adds a joining device this long after the code shows. */
export const STUB_JOIN_WAIT_MS = 3000;

/** Six random digits, zero-padded, like the core's confirmation code. */
export function stubConfirmCode(): string {
  return `${Math.floor(Math.random() * 1000000)}`.padStart(6, '0');
}

export class StubLibrary implements InkLibrary {
  private books: StubNotebook[] = [];
  private presets: PenPreset[] = defaultPresets();
  private tree: StubTree = new StubTree();
  // Sync: the stub fakes one device that is always online once sync is on.
  private syncServer: string = '';
  private syncDeviceName: string = '';
  private syncPlatform: string = 'harmonyos';
  private syncOnline: boolean = true;
  private syncedAt: number = 0;
  private recovery: string = '';
  private observer: LibraryObserver | null = null;
  private settings: Map<string, string> = new Map();
  // Pairing: a pretend new device answers each offer, and the ones added are listed.
  private request: PairingRequest | undefined = undefined;
  private requestTimer: number = -1;
  private added: DeviceInfo[] = [];
  // M2b part 2: sync is on with a server, LAN only, or a cloud. With LAN on and an adapter set,
  // the stub fakes one tablet nearby; a cloud sign-in finishes without a network.
  private syncOn: boolean = false;
  private lanOn: boolean = true;
  private lanAdapter: LanAdapter | null = null;
  private cloud: string = '';
  private authState: string = '';
  private authProvider: string = '';
  private documents: Map<string, InkDocument> = new Map();
  private docMeta: Map<string, Map<string, string>> = new Map();
  /** When the stub last heard from its LAN peer (lanServiceFound), 0 when never. */
  private peerSeenMs: number = 0;

  /** A stub library with a few notes, folders and a notebook to try the app with. */
  static withSamples(): StubLibrary {
    const lib = new StubLibrary();
    lib.createFolder('', 'Lab notes');
    lib.createNotebookIn('', 'Physics lectures');
    const shm = lib.createNote('', 'Simple harmonic motion');
    lib.openNote(shm.path).setText('---\ntags: [physics/mechanics, lecture]\ncourse: Physics 2\n---\n' +
      '# Simple harmonic motion\n\nMotion where the restoring force is proportional to the ' +
      'displacement and points back to the rest position.\n\n- Springs\n- Small pendulum swings\n\n' +
      'For a pendulum, see [[The pendulum]]. #physics/mechanics\n');
    const pendulum = lib.createNote('Lab notes', 'The pendulum');
    lib.openNote(pendulum.path).setText('# The pendulum\n\nSecond lab of the mechanics unit. The setup ' +
      'follows [[Simple harmonic motion]] and reuses the stand from [[Lab 3: springs]].\n\n' +
      '## Method\n\n- [x] Measure each length three times\n- [ ] Keep the swing **under 15°**\n\n' +
      '> The period depends only on the length.\n\n#lab #physics/mechanics\n');
    lib.tree.markOpened(pendulum.path);
    // M3: a PDF and an EPUB to try the readers with (the stub's documents are fakes).
    lib.tree.add(new StubNode(lib.tree.newPath('', 'Cell biology.pdf'), 'file'));
    lib.tree.add(new StubNode(lib.tree.newPath('', 'A Short History of Timekeeping.epub'), 'file'));
    return lib;
  }

  id(): string {
    return 'stub-library';
  }

  name(): string {
    return 'Inkstead';
  }

  deviceId(): string {
    return 'stub-device';
  }

  listNotebooks(): NotebookSummary[] {
    return this.tree.notebookNodes().map((n: StubNode): NotebookSummary => {
      return { id: n.notebookId, title: n.title, kind: 'ink', modifiedMs: n.modifiedMs };
    });
  }

  createNotebook(title: string): NotebookSummary {
    const item = this.createNotebookIn('', title);
    return { id: item.notebookId ?? '', title: item.name, kind: 'ink', modifiedMs: item.modifiedMs };
  }

  openNotebook(id: string): InkNotebook {
    const book = this.books.find((b: StubNotebook) => b.id() === id);
    if (book === undefined) {
      throw new Error(`no notebook ${id}`);
    }
    return book;
  }

  penPresets(): PenPreset[] {
    return this.presets.slice();
  }

  setPenPresets(presets: PenPreset[]): void {
    this.presets = presets.slice();
  }

  listFolder(path: string, sort: SortOrder): LibraryItem[] {
    return this.tree.listFolder(path, sort);
  }

  item(path: string): LibraryItem {
    return this.tree.toItem(this.tree.get(path));
  }

  createFolder(parent: string, name: string): LibraryItem {
    const node = this.tree.add(new StubNode(this.tree.newPath(parent, name), 'folder'));
    return this.tree.toItem(node);
  }

  createNote(parent: string, title: string): LibraryItem {
    const node = this.tree.add(new StubNode(this.tree.newPath(parent, `${title.trim()}.md`), 'note'));
    return this.tree.toItem(node);
  }

  createNotebookIn(parent: string, title: string): LibraryItem {
    const book = new StubNotebook(newId('n'), title);
    this.books.push(book);
    const node = new StubNode(this.tree.newPath(parent, `${title.trim()}.ink`), 'notebook');
    node.notebookId = book.id();
    node.title = title;
    return this.tree.toItem(this.tree.add(node));
  }

  renameItem(path: string, newName: string): LibraryItem {
    const item = this.tree.rename(path, newName);
    const book = this.books.find((b: StubNotebook) => b.id() === item.notebookId);
    book?.setTitle(item.name);
    return item;
  }

  moveItem(path: string, newParent: string): LibraryItem {
    return this.tree.move(path, newParent);
  }

  importFile(sourcePath: string, parent: string): LibraryItem {
    const name = baseName(sourcePath);
    const lower = name.toLowerCase();
    const isText = lower.endsWith('.md') || lower.endsWith('.markdown') || lower.endsWith('.txt');
    const fileName = isText ? name.replace(/\.(markdown|txt)$/i, '.md') : name;
    const node = new StubNode(this.tree.newPath(parent, fileName), isText ? 'note' : 'file');
    node.text = isText ? `Imported from ${name}.\n` : '';
    return this.tree.toItem(this.tree.add(node));
  }

  trashItem(path: string): TrashEntry {
    return this.tree.trashItem(path);
  }

  listTrash(): TrashEntry[] {
    return this.tree.listTrash();
  }

  restoreTrash(id: string): LibraryItem {
    return this.tree.restoreTrash(id);
  }

  deleteTrash(id: string): void {
    this.tree.deleteTrash(id);
  }

  emptyTrash(): void {
    this.tree.emptyTrash();
  }

  purgeTrash(retentionDays: number): number {
    return this.tree.purgeTrash(retentionDays);
  }

  openNote(path: string): InkNote {
    const node = this.tree.get(path);
    if (node.kind !== 'note') {
      throw new Error(`${path} is not a note`);
    }
    return new StubNote(node);
  }

  attachIndex(cacheDir: string): IndexStatus {
    return this.tree.status();
  }

  reindex(): IndexStatus {
    return this.tree.status();
  }

  indexStatus(): IndexStatus {
    return this.tree.status();
  }

  markdownHtml(text: string, notePath: string): string {
    return stubMarkdownHtml(text);
  }

  search(query: string, limit: number): SearchHit[] {
    return this.tree.search(query, limit);
  }

  quickSwitch(query: string, limit: number): LibraryItem[] {
    return this.tree.quickSwitch(query, limit);
  }

  markOpened(path: string): void {
    this.tree.markOpened(path);
  }

  recent(limit: number): LibraryItem[] {
    return this.tree.recent(limit);
  }

  backlinks(path: string): LinkRef[] {
    return this.tree.backlinks(path);
  }

  unlinkedMentions(path: string): LinkRef[] {
    return this.tree.unlinkedMentions(path);
  }

  resolveLink(target: string, fromPath: string): string | null | undefined {
    return this.tree.resolveLink(target, fromPath);
  }

  tags(): TagCount[] {
    return this.tree.tags();
  }

  itemsWithTag(tag: string): LibraryItem[] {
    return this.tree.itemsWithTag(tag);
  }

  // M3: documents

  openDocument(path: string): InkDocument {
    this.tree.get(path);
    let doc = this.documents.get(path);
    if (doc === undefined) {
      doc = stubDocument(path, () => newStubInkPage(), (notePath: string, markdown: string) => {
        const note = this.tree.get(notePath);
        note.text = note.text + markdown;
        note.modifiedMs = Date.now();
      });
      this.documents.set(path, doc);
    }
    return doc;
  }

  importWebPage(url: string, html: string, parent: string): LibraryItem {
    let title = htmlTitle(html);
    if (title.length === 0) {
      title = url.replace(/^[a-z]+:\/\//i, '').split('/')[0];
    }
    const safe = title.replace(/[\/\\:*?"<>|]/g, '-').substring(0, 120);
    const node = new StubNode(this.tree.newPath(parent, `${safe}.pdf`), 'file');
    node.bytes = html.length;
    const item = this.tree.toItem(this.tree.add(node));
    // Like the core: the PDF's front matter names where it came from.
    this.setDocumentMeta(item.path, ['source-url', 'saved'], [url, new Date().toISOString().replace(/\.\d+Z$/, 'Z')]);
    return item;
  }

  setDocumentMeta(path: string, keys: string[], values: string[]): void {
    if (keys.length !== values.length) {
      throw new Error('keys and values differ in length');
    }
    const lower = path.toLowerCase();
    if (!lower.endsWith('.pdf') && !lower.endsWith('.epub')) {
      throw new Error(`not a PDF or EPUB: ${path}`);
    }
    this.tree.get(path);
    let meta = this.docMeta.get(path);
    if (meta === undefined) {
      meta = new Map<string, string>();
      this.docMeta.set(path, meta);
    }
    for (let i = 0; i < keys.length; i++) {
      if (DOCUMENT_META_KEYS.indexOf(keys[i]) >= 0) {
        meta.set(keys[i], values[i]);
      }
    }
  }

  /** Stub only: what setDocumentMeta wrote for a document, or undefined. */
  documentMeta(path: string): Map<string, string> | undefined {
    return this.docMeta.get(path);
  }

  documentThumbnail(path: string, maxPx: number): CoreBytes {
    throw new Error('The stub has no thumbnails');
  }

  webPageMarkdown(url: string, html: string): string {
    const title = htmlTitle(html);
    const body = html.replace(/<(script|style|head)[^>]*>[\s\S]*?<\/\1>/gi, '')
      .replace(/<\/(p|div|h[1-6]|li|blockquote)>/gi, '\n\n')
      .replace(/<[^>]+>/g, '')
      .split('\n')
      .map((line: string) => line.replace(/\s+/g, ' ').trim())
      .filter((line: string) => line.length > 0);
    const head = title.length > 0 ? [`# ${title}`, ''] : [];
    return head.concat([`Source: <${url}>`, ''], body.join('\n\n').split('\n')).join('\n');
  }

  // Sync

  setObserver(observer: LibraryObserver | null): void {
    this.observer = observer;
  }

  syncStatus(): SyncStatus {
    if (!this.syncOn) {
      return {
        state: 'off', server: null, pending: 0, lastSyncedMs: 0, deviceCount: 0, message: null,
        transports: [], lanPeers: 0
      };
    }
    const lanPeers = this.lanPeers().length;
    const transports: Transport[] = [];
    if (this.syncServer.length > 0 && this.syncOnline) {
      transports.push('server');
    }
    if (lanPeers > 0) {
      transports.push('lan');
    }
    if (this.cloud.length > 0 && this.syncOnline) {
      transports.push(this.cloud as Transport);
    }
    return {
      state: this.syncOnline || lanPeers > 0 ? 'online' : 'offline',
      server: this.syncServer.length > 0 ? this.syncServer : null,
      pending: 0,
      lastSyncedMs: this.syncedAt,
      deviceCount: 1 + this.added.length + lanPeers,
      message: null,
      transports: transports,
      lanPeers: lanPeers
    };
  }

  /** An empty address turns on sync without a server (LAN only, or a cloud added later). */
  enableSync(serverUrl: string, deviceName: string, platform: string): SyncStatus {
    this.syncOn = true;
    this.syncServer = serverUrl.trim();
    this.syncDeviceName = deviceName;
    this.syncPlatform = platform;
    this.syncedAt = Date.now();
    if (this.recovery.length === 0) {
      this.recovery = stubCode(12);
    }
    this.notify('status');
    return this.syncStatus();
  }

  disableSync(): void {
    this.syncOn = false;
    this.syncServer = '';
    this.endOffer();
    this.cloud = '';
    this.notify('status');
  }

  /** A new offer replaces the old one; a pretend tablet answers it a few seconds later. */
  pairingOffer(): PairingOffer {
    if (!this.syncOn) {
      throw new Error('sync is off');
    }
    const hadRequest = this.request !== undefined;
    this.endOffer();
    if (hadRequest) {
      this.notify('status');
    }
    const code = stubCode(8);
    this.requestTimer = setTimeout(() => {
      this.requestTimer = -1;
      this.simulatePairingRequest('Galaxy Tab S9', 'android');
    }, STUB_REQUEST_AFTER_MS);
    return {
      qrPayload: `inkstead://pair?v=1&s=${encodeURIComponent(this.syncServer)}&p=${code.replace(/-/g, '')}`,
      code: code,
      expiresMs: Date.now() + PAIRING_VALID_MS
    };
  }

  /** Stub only: a new device answers the current offer now. */
  simulatePairingRequest(deviceName: string, platform: string): void {
    clearTimeout(this.requestTimer);
    this.requestTimer = -1;
    this.request = { deviceName: deviceName, platform: platform, confirmCode: stubConfirmCode() };
    this.notify('status');
  }

  pairingRequest(): PairingRequest | null | undefined {
    return this.request;
  }

  answerPairing(accept: boolean): void {
    const r = this.request;
    if (r === undefined) {
      throw new Error('No device is waiting to be added.');
    }
    this.request = undefined;
    if (accept) {
      this.added.push({
        id: `stub-device-${this.added.length + 2}`,
        name: r.deviceName,
        platform: r.platform,
        lastSeenMs: Date.now(),
        thisDevice: false
      });
    }
    this.notify('status');
  }

  devices(): DeviceInfo[] {
    if (!this.syncOn) {
      return [];
    }
    const own: DeviceInfo = {
      id: 'stub-device',
      name: this.syncDeviceName,
      platform: this.syncPlatform,
      lastSeenMs: Date.now(),
      thisDevice: true
    };
    const list: DeviceInfo[] = [own].concat(this.added);
    for (const p of this.lanPeers()) {
      list.push({
        id: p.deviceId, name: p.name, platform: 'android',
        lastSeenMs: this.peerSeenMs > 0 ? this.peerSeenMs : Date.now(), thisDevice: false
      });
    }
    return list;
  }

  revokeDevice(id: string): void {
    const left = this.added.filter((d: DeviceInfo) => d.id !== id);
    if (left.length === this.added.length) {
      throw new Error('This device cannot revoke itself');
    }
    this.added = left;
    this.notify('status');
  }

  recoveryCode(): string {
    if (this.recovery.length === 0) {
      throw new Error('sync is off');
    }
    return this.recovery;
  }

  setOnline(online: boolean): void {
    if (this.syncOnline !== online) {
      this.syncOnline = online;
      if (online) {
        this.syncedAt = Date.now();
      }
      this.notify('status');
    }
  }

  pause(): void {
    // Nothing runs in the background.
  }

  resume(): void {
    // Nothing to rescan: the stub has no folder on disk.
  }

  syncNow(): void {
    if (this.syncOn && this.syncOnline) {
      this.syncedAt = Date.now();
      this.notify('status');
    }
  }

  setting(key: string): string | null | undefined {
    return this.settings.get(key);
  }

  setSetting(key: string, value: string): void {
    this.settings.set(key, value);
  }

  setPosition(path: string, pageId: string | null | undefined): void {
    // One device: there is nobody to hand off to.
  }

  handoff(): Handoff | null | undefined {
    return undefined;
  }

  private endOffer(): void {
    clearTimeout(this.requestTimer);
    this.requestTimer = -1;
    this.request = undefined;
  }

  // LAN and own cloud

  /** Kept, never called: the stub does not put a service on the real network. */
  setLanAdapter(adapter: LanAdapter | null): void {
    this.lanAdapter = adapter;
  }

  /**
   * The stub has no network: a found service stands for contact with its one LAN peer. Like the
   * core, contact counts as a sync: last synced and the peer's last seen move to now.
   */
  lanServiceFound(serviceName: string, host: string, port: number, txt: Record<string, string>): void {
    if (!this.syncOn || !this.lanOn) {
      return;
    }
    const now = Date.now();
    this.peerSeenMs = now;
    this.syncedAt = now;
    this.notify('status');
  }

  lanServiceLost(serviceName: string): void {
    // See lanServiceFound.
  }

  setLanEnabled(enabled: boolean): void {
    if (this.lanOn !== enabled) {
      this.lanOn = enabled;
      this.notify('status');
    }
  }

  lanEnabled(): boolean {
    return this.lanOn;
  }

  lanPeers(): LanPeer[] {
    // Without discovery (no adapter and no service found, as in unit tests) nobody is nearby.
    if (!this.syncOn || !this.lanOn || (this.lanAdapter === null && this.peerSeenMs === 0)) {
      return [];
    }
    return [{ deviceId: 'stub-peer', name: 'Living room tablet', connected: true }];
  }

  cloudAuthStart(provider: CloudProvider, clientId: string, redirectUri: string): CloudAuthRequest {
    if (clientId.trim().length === 0) {
      throw new Error('no OAuth client id');
    }
    this.authState = stubCode(4).replace(/-/g, '');
    this.authProvider = `${provider}`;
    return {
      url: `https://auth.example.com/authorize?client_id=${encodeURIComponent(clientId)}&state=${this.authState}` +
        `&redirect_uri=${encodeURIComponent(redirectUri)}`,
      state: this.authState
    };
  }

  cloudAuthFinish(redirectUrl: string, deviceName: string, platform: string): SyncStatus | Promise<SyncStatus> {
    if (this.authState.length === 0 || redirectUrl.indexOf(`state=${this.authState}`) < 0) {
      throw new Error('sign-in does not match');
    }
    this.authState = '';
    this.cloud = this.authProvider;
    if (!this.syncOn) {
      this.enableSync('', deviceName, platform);
    }
    this.syncedAt = Date.now();
    this.notify('status');
    return this.syncStatus();
  }

  disableCloudSync(provider: CloudProvider): void {
    if (this.cloud === `${provider}`) {
      this.cloud = '';
      this.notify('status');
    }
  }

  private notify(kind: ChangeKind): void {
    const observer = this.observer;
    if (observer === null) {
      return;
    }
    const change: LibraryChange = { kind: kind, path: null };
    observer(change);
  }

  // --- M6 ---
  // The knowledge calls, declared on InkLibrary by the M6 block of index.d.ts. The app reaches
  // them through knowledge/KnowledgeCore.ets, which uses StubKnowledge for the stub directly;
  // these forward to the same object so the stub stays a complete InkLibrary.

  private m6Stub: StubKnowledge | undefined = undefined;

  private m6(): StubKnowledge {
    if (this.m6Stub === undefined) {
      this.m6Stub = new StubKnowledge(this, () => Date.now());
    }
    return this.m6Stub as StubKnowledge;
  }

  markdownBlocks(text: string): MdBlock[] {
    return this.m6().markdownBlocks(text);
  }

  renderCacheGet(key: string): string | null {
    return this.m6().renderCacheGet(key);
  }

  renderCachePut(key: string, value: string): void {
    this.m6().renderCachePut(key, value);
  }

  renderKey(kind: string, source: string, theme: string): string {
    return this.m6().renderKey(kind, source, theme);
  }

  markdownHtmlThemed(text: string, notePath: string, theme: string): string {
    return this.m6().markdownHtmlThemed(text, notePath, theme);
  }

  calloutTypes(): CalloutType[] {
    return this.m6().calloutTypes();
  }

  setCustomCallouts(json: string): void {
    this.m6().setCustomCallouts(json);
  }

  katexMacros(): string {
    return this.m6().katexMacros();
  }

  setKatexMacros(json: string): void {
    this.m6().setKatexMacros(json);
  }

  templates(): LibraryItem[] {
    return this.m6().templates();
  }

  expandTemplate(templatePath: string, ctx: TemplateContext): TemplateResult {
    return this.m6().expandTemplate(templatePath, ctx);
  }

  createNoteFromTemplate(parent: string, title: string, templatePath: string, ctx: TemplateContext): LibraryItem {
    return this.m6().createNoteFromTemplate(parent, title, templatePath, ctx);
  }

  insertTemplate(notePath: string, at: number, templatePath: string, ctx: TemplateContext): TemplateResult {
    return this.m6().insertTemplate(notePath, at, templatePath, ctx);
  }

  setFolderTemplate(folder: string, templatePath: string): void {
    this.m6().setFolderTemplate(folder, templatePath);
  }

  dailyNote(date: string): LibraryItem {
    return this.m6().dailyNote(date);
  }

  dailyNoteDates(month: string): string[] {
    return this.m6().dailyNoteDates(month);
  }

  adjacentDaily(path: string, step: number): LibraryItem | null {
    return this.m6().adjacentDaily(path, step);
  }

  baseQuery(source: string, view: string, offset: number, limit: number): BaseResult {
    return this.m6().baseQuery(source, view, offset, limit);
  }

  setNoteProperty(path: string, key: string, value: string): void {
    this.m6().setNoteProperty(path, key, value);
  }

  createNoteInGroup(source: string, view: string, group: string, title: string): LibraryItem {
    return this.m6().createNoteInGroup(source, view, group, title);
  }

  newBase(parent: string, name: string, scope: string): LibraryItem {
    return this.m6().newBase(parent, name, scope);
  }

  quickCapture(kind: string, via: string): LibraryItem {
    return this.m6().quickCapture(kind, via);
  }

  inkBlockRefs(notePath: string, text: string): InkBlockRef[] {
    return this.m6().inkBlockRefs(notePath, text);
  }

  tasks(filter: TaskFilter): TaskItem[] {
    return this.m6().tasks(filter);
  }

  setTaskDone(id: string, done: boolean): TaskItem | null {
    return this.m6().setTaskDone(id, done);
  }

  setTaskFields(id: string, fields: TaskFields): void {
    this.m6().setTaskFields(id, fields);
  }

  snoozeTask(id: string, untilMs: number): void {
    this.m6().snoozeTask(id, untilMs);
  }

  reminders(fromMs: number, limit: number): Reminder[] {
    return this.m6().reminders(fromMs, limit);
  }

  todoAdd(path: string, text: string): void {
    this.m6().todoAdd(path, text);
  }

  todoComplete(path: string, line: number): void {
    this.m6().todoComplete(path, line);
  }

  todoArchive(path: string, donePath: string): number {
    return this.m6().todoArchive(path, donePath);
  }

  calendarDays(path: string, from: string, to: string): CalendarDay[] {
    return this.m6().calendarDays(path, from, to);
  }

  calendarAdd(path: string, date: string, text: string): void {
    this.m6().calendarAdd(path, date, text);
  }

  calendarGenerateYear(path: string, year: number): void {
    this.m6().calendarGenerateYear(path, year);
  }

  calendarSortMerge(path: string): void {
    this.m6().calendarSortMerge(path);
  }

  agenda(from: string, to: string): AgendaItem[] {
    return this.m6().agenda(from, to);
  }

  newChecklist(parent: string, title: string): LibraryItem {
    return this.m6().newChecklist(parent, title);
  }

  checklistToggle(path: string, line: number): void {
    this.m6().checklistToggle(path, line);
  }

  slides(notePath: string, text: string): SlideDeck {
    return this.m6().slides(notePath, text);
  }
  // --- end M6 ---
}

/**
 * A join in the stub: shows a code, and the pretend other device adds this one after `waitMs`
 * with a sample library that has sync on. cancel() makes finish() reject.
 */
export class StubJoinPending implements JoinPending {
  private code: string = stubConfirmCode();
  private server: string;
  private deviceName: string;
  private platform: string;
  private waitMs: number;
  private cancelled: boolean = false;
  private timer: number = -1;
  private rejectWait: ((reason: Error) => void) | undefined = undefined;

  constructor(server: string, deviceName: string, platform: string, waitMs: number = STUB_JOIN_WAIT_MS) {
    this.server = server;
    this.deviceName = deviceName;
    this.platform = platform;
    this.waitMs = waitMs;
  }

  confirmCode(): string {
    return this.code;
  }

  finish(): Promise<InkLibrary> {
    return new Promise<InkLibrary>((resolve: (lib: InkLibrary) => void, reject: (reason: Error) => void) => {
      if (this.cancelled) {
        reject(new Error('Joining was cancelled.'));
        return;
      }
      this.rejectWait = reject;
      this.timer = setTimeout(() => {
        this.timer = -1;
        this.rejectWait = undefined;
        const lib = StubLibrary.withSamples();
        lib.enableSync(this.server, this.deviceName, this.platform);
        resolve(lib);
      }, this.waitMs);
    });
  }

  cancel(): void {
    this.cancelled = true;
    clearTimeout(this.timer);
    this.timer = -1;
    const reject = this.rejectWait;
    this.rejectWait = undefined;
    if (reject !== undefined) {
      reject(new Error('Joining was cancelled.'));
    }
  }
}

/** The pen box of the flow 2 prototype. The core seeds the same set on first run. */
export function defaultPresets(): PenPreset[] {
  return [
    { id: 'black', name: 'Black', style: { tool: 'ballpoint', color: '#1A1A1AFF', width: 2.2 } },
    { id: 'blue', name: 'Blue', style: { tool: 'ballpoint', color: '#1F5FBFFF', width: 2.2 } },
    { id: 'red', name: 'Red', style: { tool: 'ballpoint', color: '#D62828FF', width: 2.2 } },
    { id: 'ink', name: 'Ink', style: { tool: 'fountain', color: '#1F5FBFFF', width: 3.4 } },
    { id: 'sketch', name: 'Sketch', style: { tool: 'pencil', color: '#6B6B6BFF', width: 2.6 } },
    { id: 'mark', name: 'Mark', style: { tool: 'highlighter', color: '#FFE14DFF', width: 16 } }
  ];
}
