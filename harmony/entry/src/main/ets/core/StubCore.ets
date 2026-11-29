// SPDX-License-Identifier: GPL-3.0-or-later

import {
  Affine,
  PendingWebPage,
  WebNote,
  ListenLang,
  SelectionTools,
  AssistantNote,
  AuthorSpan,
  WatercolorPaint,
  HandwritingHeading,
  PagePaper,
  PaperOfPage,
  CursorRange,
  FollowTarget,
  Mount,
  PageRect,
  StrokeAuthor,
  Invite,
  JoinRequest,
  Member,
  MemberRole,
  PagePoint,
  Peer,
  BackupEntry,
  BackupSchedule,
  BackupSettings,
  ChangeKind,
  CloudAuthRequest,
  ImportOptions,
  CloudDevice,
  CloudFolderStatus,
  CloudProvider,
  CoreBytes,
  DeviceInfo,
  EncryptionStatus,
  ExportFormat,
  Handoff,
  ImportReport,
  IndexStatus,
  InkDocument,
  InkLibrary,
  Workspace,
  InkNote,
  DeletedPage,
  InkNotebook,
  NoteVersion,
  PageVersion,
  DiffSpan,
  InkPage,
  InkPoint,
  JoinPending,
  GraphOptions,
  LanAdapter,
  LanPeer,
  LibraryChange,
  LibraryItem,
  LibraryObserver,
  LinkRef,
  LocalGraph,
  NotebookImport,
  NotebookSummary,
  PageChange,
  PageSummary,
  PairingOffer,
  PairingRequest,
  PenPreset,
  PenTool,
  Rect,
  SearchHit,
  SortOrder,
  StrokeStyle,
  StrokeView,
  SyncStatus,
  TagCount,
  Transport,
  TrashEntry,
  WebDavAccount,
  OcrInput,
  OcrPageText,
  OcrProgress,
  RecognizeSettings,
  RecognizedText,
  RecognizerInfo,
  RecognizerInput,
  RecognizerWord,
  TextRecognition,
  HitSource,
  SearchResults,
  SourceHit,
  AiAssistant,
  CanvasObject as NativeCanvasObject,
  EraseFilter as NativeEraseFilter,
  FillBorderImage,
  FillStroke,
  FingerModifiers,
  LiveMathPage,
  MathSettings,
  MathModelInfo,
  MathRecognition,
  PdfExportOptions,
  ImageExportOptions
} from 'libinkstead_ohos.so';
import { closeTabsWhere, copyWorkspace, emptyWorkspace, normalizeWorkspace } from '../workspace/WorkspaceModel';
import {
  Anchor,
  CanvasLibrary,
  CanvasNotebook,
  CanvasObject,
  CanvasPage,
  CanvasTool,
  CommitOptions,
  CommitResult,
  ConnectorEnd,
  emptyChange,
  emptySelection,
  EraseFilter,
  InkBlockInfo,
  LayerInfo,
  LinkTarget,
  Measurement,
  noFilter,
  ObjectKind,
  OutlineItem,
  PageChangeM4,
  PageSummaryM4,
  PenStyle,
  PlannerSpec,
  SelectKinds,
  Selection,
  selectionSize,
  ShapeFit,
  SnapResult,
  Sticker,
  StickerPack,
  StrokeViewM4,
  TemplateArt
} from '../canvas/CanvasApi';
import { jArr, jBool, Json, jNum, jNums, jObj, jStr, parseJson, tableOf } from '../canvas/CanvasObjects';
import { keyBetween } from '../canvas/OrderKey';
import { rotationAbout } from '../canvas/SelectionMath';
import { turnedRotation } from '../canvas/PageTurn';
import { shapeOutline } from '../canvas/ShapeCatalog';
import { fitClosed, outlinePoints } from '../canvas/StubShapes';
import { paintOf, WATERCOLOR_WET_OPACITY } from '../canvas/Watercolor';
import { circleAllowedLocal, isLoopLocal } from '../canvas/CircleLasso';
import { alongRuler, mirrorPoints } from '../canvas/ToolsMath';
import { applyAffine, distanceToSegment, INK_BLACK_CORE, pointInPolygon } from '../editor/InkGeometry';
import { baseName, StubNode, StubNote, StubTree } from './StubTree';
import { StubLooks } from './StubLooks';
import { StubVault } from './StubEncryption';
import { StubCollab } from './StubCollab';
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
  TemplateResult,
  VideoTime
} from 'libinkstead_ohos.so';
import { StubKnowledge } from '../knowledge/StubKnowledge';
import {
  ModelDownload,
  LiveTranscript,
  SpeakerModel,
  SpeechJob,
  SpeechJobInput,
  SpeechJobOptions,
  SpeechModel,
  TimeRange,
  TranscriptFormat,
  TranscriptInfo,
  TranscriptMatch,
  VoiceConversation,
  VoiceMessage,
  VoiceNoteStart
} from 'libinkstead_ohos.so';
import { StubSpeech } from './StubSpeech';
import { StubHistory } from '../history/HistoryLogic';
import { stubLocalGraph } from '../graph/GraphLogic';
// M7 study
import {
  CardMark,
  CornellBlock,
  MadeCard,
  NewInkCard,
  NewOcclusionCard,
  OcclusionMask,
  FocusRecord,
  PageCardMark,
  Quiz,
  QuizAnswer,
  QuizOptions,
  QuizResult,
  CardStateInfo,
  CardSyntax,
  RatingPreview,
  StudyCard,
  StudyOverview,
  StudyPreset,
  StudyQueue,
  StudySession,
  StudyStats,
  StudySummary,
  TimerSettings,
  TimerState,
  TimerStats,
  TimerTick,
  TrainReport
} from 'libinkstead_ohos.so';
import { StubStudy } from '../study/StubStudy';
// M5
import {
  AudioHit,
  AudioStamp,
  AudioUsage,
  ItemReplay,
  PageMoment,
  RecordingInfo,
  RecordingSize,
  RecordingStart,
  RecordingStatus,
  RepairedRecording,
  ReplaySettings,
  StampedItem
} from 'libinkstead_ohos.so';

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
  if (tool === 'watercolor') {
    return WATERCOLOR_WET_OPACITY;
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

/** What one event adds to the stub's wet ink: as the core's WetInk. */
export class StubWetInk {
  restart: boolean = false;
  piece: number[] = [];
  live: number[] = [];
}

/**
 * The stub's wet stroke (#182), as the core's WetOutline: every `STUB_WET_PIECE` points become a
 * final piece, and only the points after it make the live end. Each event costs the same however
 * long the stroke is. Pieces overlap the next by one point, so they join.
 */
export class StubWetStroke {
  private style: StrokeStyle;
  /** The points after the last final piece, with the piece's last point first. */
  private open: InkPoint[] = [];

  constructor(style: StrokeStyle) {
    this.style = style;
  }

  add(points: InkPoint[], predicted: InkPoint[]): StubWetInk {
    const out = new StubWetInk();
    for (const p of points) {
      this.open.push(p);
    }
    if (this.open.length > STUB_WET_PIECE) {
      // One final piece for what this event closed; the live end starts at its last point.
      const end = this.open.length - 1;
      out.piece = stubOutline(this.style, this.open.slice(0, end + 1));
      this.open = [this.open[end]];
    }
    out.live = stubOutline(this.style, this.open.concat(predicted));
    return out;
  }
}

const STUB_WET_PIECE: number = 16;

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

// M4: the stub fakes one layer per notebook to start with, objects with the PAG-19 base fields,
// and shapes as strokes with a `shape` field. Notebooks from withSamples get one text box and one
// shape on every page, so the canvas can be tried without the core.

const MAIN_LAYER = 'l-main';

function pointsCopy(points: InkPoint[]): InkPoint[] {
  return points.map((p: InkPoint): InkPoint => {
    return { x: p.x, y: p.y, pressure: p.pressure, altitude: p.altitude, azimuth: p.azimuth, tMs: p.tMs };
  });
}

function movedPoints(points: InkPoint[], m: Affine): InkPoint[] {
  return points.map((p: InkPoint): InkPoint => {
    const q = applyAffine(m, p.x, p.y);
    return { x: q[0], y: q[1], pressure: p.pressure, altitude: p.altitude, azimuth: p.azimuth, tMs: p.tMs };
  });
}

class StubStroke {
  id: string;
  style: StrokeStyle;
  points: InkPoint[];
  tool: CanvasTool;
  layer: string = MAIN_LAYER;
  z: string = 'a0';
  shape: string | undefined = undefined;
  closedShape: boolean = false;
  fill: string | undefined = undefined;
  pattern: string | undefined = undefined;
  mirrorOf: string | undefined = undefined;
  group: string | undefined = undefined;
  /** Points before Restyle or straighten, until the notebook closes (PEN-27). */
  original: InkPoint[] | undefined = undefined;
  /** Watercolor (PEN-34): the brush's wetness and paper texture. */
  wetness: number = 0.5;
  texture: boolean = true;

  constructor(id: string, style: StrokeStyle, points: InkPoint[]) {
    this.id = id;
    this.style = style;
    this.points = points;
    this.tool = style.tool;
  }

  /** A copy with a new id, points and style, keeping the M4 fields. */
  derive(id: string, points: InkPoint[], style: StrokeStyle): StubStroke {
    const s = new StubStroke(id, style, points);
    s.tool = this.tool;
    s.layer = this.layer;
    s.z = this.z;
    s.shape = this.shape;
    s.closedShape = this.closedShape;
    s.fill = this.fill;
    s.pattern = this.pattern;
    s.mirrorOf = this.mirrorOf;
    s.group = this.group;
    s.original = this.original;
    s.wetness = this.wetness;
    s.texture = this.texture;
    return s;
  }

  isHighlight(): boolean {
    return (this.tool as string) === 'highlighter';
  }

  isTape(): boolean {
    return (this.tool as string) === 'tape';
  }

  view(): StrokeViewM4 {
    const outlineStyle: StrokeStyle = this.shape !== undefined || this.isTape() ?
      { tool: 'highlighter', color: this.style.color, width: this.style.width } : this.style;
    const pts = this.closedShape && this.points.length > 2 ?
      this.points.concat([this.points[0], this.points[1 % this.points.length]]) : this.points;
    const fillOutline: number[] = [];
    if (this.fill !== undefined) {
      for (const p of this.points) {
        fillOutline.push(p.x, p.y);
      }
    }
    return {
      id: this.id,
      style: { tool: this.tool as PenTool, color: this.style.color, width: this.style.width },
      bbox: boundsOf(this.points),
      outline: stubOutline(outlineStyle, pts),
      opacity: this.isTape() ? 0.92 : stubOpacity(this.tool),
      layer: this.layer,
      z: this.z,
      shape: this.shape ?? null,
      fillOutline: fillOutline,
      fillColor: this.fill ?? null,
      pattern: this.pattern ?? null,
      mirrorOf: this.mirrorOf ?? null,
      group: this.group ?? null
    };
  }

  /** Length of the line in pt. */
  length(): number {
    let len = 0;
    for (let i = 1; i < this.points.length; i++) {
      len += Math.hypot(this.points[i].x - this.points[i - 1].x, this.points[i].y - this.points[i - 1].y);
    }
    return len;
  }
}

/** An object (PAG-19): the whole JSON, with the base fields read from it. */
class StubObject {
  data: Json;

  constructor(data: Json) {
    this.data = data;
  }

  get id(): string {
    return jStr(this.data, 'id', '');
  }

  get layer(): string {
    return jStr(this.data, 'layer', MAIN_LAYER);
  }

  get locked(): boolean {
    return jBool(this.data, 'locked', false);
  }

  get type(): string {
    return jStr(this.data, 'type', 'unknown');
  }

  rect(): Rect {
    const h = jNum(this.data, 'h', -1);
    return { x: jNum(this.data, 'x', 0), y: jNum(this.data, 'y', 0), width: jNum(this.data, 'w', 0),
      height: h < 0 ? 24 : h };
  }

  /** A copy with fields replaced (an RFC 7386 merge patch). */
  patched(patch: Json): StubObject {
    return new StubObject(mergePatch(this.data, patch));
  }
}

function isPlainObject(v: Object | null | undefined): boolean {
  return v !== undefined && v !== null && typeof v === 'object' && !Array.isArray(v);
}

/** RFC 7386: null removes a field, objects merge, everything else replaces. */
export function mergePatch(target: Json, patch: Json): Json {
  const out: Json = {};
  const patchKeys = Object.keys(patch);
  for (const k of Object.keys(target)) {
    if (patchKeys.indexOf(k) < 0) {
      out[k] = target[k];
      continue;
    }
    const pv = patch[k];
    if (pv === null || pv === undefined) {
      continue;
    }
    const tv = target[k];
    out[k] = isPlainObject(pv) && isPlainObject(tv) ? mergePatch(tv as Json, pv as Json) : pv;
  }
  const targetKeys = Object.keys(target);
  for (const k of patchKeys) {
    const pv = patch[k];
    if (targetKeys.indexOf(k) < 0 && pv !== null && pv !== undefined) {
      const empty: Json = {};
      out[k] = isPlainObject(pv) ? mergePatch(empty, pv as Json) : pv;
    }
  }
  return out;
}

/** One undo step: strokes and objects it removed and added. */
class StubEdit {
  removed: StubStroke[] = [];
  added: StubStroke[] = [];
  removedObjects: StubObject[] = [];
  addedObjects: StubObject[] = [];

  isEmpty(): boolean {
    return this.removed.length === 0 && this.added.length === 0 && this.removedObjects.length === 0 &&
      this.addedObjects.length === 0;
  }
}

class StubPageData {
  id: string;
  template: string;
  bookmarked: boolean = false;
  modifiedMs: number = Date.now();
  strokes: StubStroke[] = [];
  objects: StubObject[] = [];
  /** paper or whiteboard */
  kind: string = 'paper';
  locked: boolean = false;
  plannerDate: string | undefined = undefined;
  /** PAG-28: 0, 90, 180 or 270. */
  rotation: number = 0;
  width: number = A4_WIDTH;
  height: number = A4_HEIGHT;
  /** Paper options (flow 2): size name, orientation and color ('' for white). */
  sizeName: string = 'A4';
  orientation: string = 'portrait';
  paperColor: string = '';

  constructor(id: string, template: string) {
    this.id = id;
    this.template = template;
  }

  /** The highest z on the page, '' when empty. */
  topZ(): string {
    let top = '';
    for (const s of this.strokes) {
      top = s.z > top ? s.z : top;
    }
    for (const o of this.objects) {
      const z = jStr(o.data, 'z', '');
      top = z > top ? z : top;
    }
    return top;
  }

  bottomZ(): string {
    let bottom = '';
    for (const s of this.strokes) {
      bottom = bottom.length === 0 || s.z < bottom ? s.z : bottom;
    }
    for (const o of this.objects) {
      const z = jStr(o.data, 'z', '');
      bottom = bottom.length === 0 || (z.length > 0 && z < bottom) ? z : bottom;
    }
    return bottom;
  }
}

function changeOf(edit: StubEdit, reverse: boolean, page: StubPage): PageChangeM4 {
  const removed = reverse ? edit.added : edit.removed;
  const added = reverse ? edit.removed : edit.added;
  const removedObjects = reverse ? edit.addedObjects : edit.removedObjects;
  const addedObjects = reverse ? edit.removedObjects : edit.addedObjects;
  return {
    added: added.map((s: StubStroke) => s.view()),
    removed: removed.map((s: StubStroke) => s.id),
    addedObjects: addedObjects.map((o: StubObject) => page.objectView(o)),
    removedObjects: removedObjects.map((o: StubObject) => o.id)
  };
}

/** Anchor points of a rectangle: side midpoints and corners (PAG-21). */
function rectAnchors(r: Rect): Anchor[] {
  const x1 = r.x + r.width;
  const y1 = r.y + r.height;
  const mx = r.x + r.width / 2;
  const my = r.y + r.height / 2;
  return [
    { name: 'top', x: mx, y: r.y }, { name: 'right', x: x1, y: my }, { name: 'bottom', x: mx, y: y1 },
    { name: 'left', x: r.x, y: my }, { name: 'topLeft', x: r.x, y: r.y }, { name: 'topRight', x: x1, y: r.y },
    { name: 'bottomRight', x: x1, y: y1 }, { name: 'bottomLeft', x: r.x, y: y1 }
  ];
}

function routePath(ax: number, ay: number, bx: number, by: number, route: string): number[] {
  if (route === 'straight') {
    return [ax, ay, bx, by];
  }
  if (route === 'curved') {
    const out: number[] = [];
    const mx = (ax + bx) / 2;
    for (let i = 0; i <= 16; i++) {
      const t = i / 16;
      const u = 1 - t;
      // Cubic with handles at the middle x, level with each end.
      out.push(u * u * u * ax + 3 * u * u * t * mx + 3 * u * t * t * mx + t * t * t * bx,
        u * u * u * ay + 3 * u * u * t * ay + 3 * u * t * t * by + t * t * t * by);
    }
    return out;
  }
  const mx = (ax + bx) / 2;
  return [ax, ay, mx, ay, mx, by, bx, by];
}

/** Simple color distance on "#RRGGBB": close colors count as the same (PEN-11, about ΔE 5). */
function sameColor(a: string, b: string): boolean {
  const ch = (s: string, i: number): number => parseInt(s.substring(i, i + 2), 16);
  const x = a.startsWith('#') ? a.substring(1) : a;
  const y = b.startsWith('#') ? b.substring(1) : b;
  return Math.abs(ch(x, 0) - ch(y, 0)) + Math.abs(ch(x, 2) - ch(y, 2)) + Math.abs(ch(x, 4) - ch(y, 4)) <= 24;
}

/** A fill the stub can't paint (PEN-32 needs the core). */
class StubFillStroke implements FillStroke {
  addPoints(points: InkPoint[]): number[] {
    return [];
  }

  outline(): number[] {
    return [];
  }

  canPaint(): boolean {
    return false;
  }
}

class StubPage implements InkPage, CanvasPage {
  prepareSelection(ids: string[], input: RecognizerInput, settings: RecognizeSettings): TextRecognition {
    throw new Error('Text recognition needs the Inkstead core.');
  }

  /** No math model without the core: "Math" falls back to Core Vision Kit. */
  recognizeMathWithModel(ids: string[], settings: MathSettings): Promise<MathRecognition | null> {
    return Promise.resolve(null);
  }

  prepareForSearch(input: RecognizerInput, settings: RecognizeSettings): TextRecognition | null {
    return null;
  }

  recognizedText(ignoreMarks: boolean): RecognizedText | null {
    return null;
  }

  /** The stub never recognizes a page, so it has no word to correct. */
  correctRecognizedWord(strokes: string[], text: string): RecognizedText | null {
    return null;
  }

  /** Fill within lines needs the core (PEN-32): the stub paints nothing. */
  beginFill(x: number, y: number, view: Rect, widthMm: number, gapMm: number, pdf: FillBorderImage | null): FillStroke {
    return new StubFillStroke();
  }

  commitFill(fill: FillStroke, color: string, opacity: number): NativeCanvasObject | null {
    return null;
  }

  eraseFills(path: InkPoint[], radius: number, precise: boolean, filter: NativeEraseFilter): PageChange {
    const none: PageChange = { added: [], removed: [], addedObjects: [], removedObjects: [] };
    return none;
  }

  /** Live math needs the core (AUD-21): the stub reads no lines. */
  liveMath(settings: MathSettings): LiveMathPage {
    const off: LiveMathPage = { on: false, lines: [], variables: [], changed: [], updated: [] };
    return off;
  }
  private data: StubPageData;
  private book: StubNotebook;
  private undoStack: StubEdit[] = [];
  private redoStack: StubEdit[] = [];
  private activeLayer: string = MAIN_LAYER;

  constructor(book: StubNotebook, data: StubPageData) {
    this.book = book;
    this.data = data;
    this.activeLayer = book.topLayerId();
  }

  summary(): PageSummary {
    return this.book.summaryOf(this.data);
  }

  strokes(): StrokeView[] {
    return this.data.strokes.map((s: StubStroke) => s.view());
  }

  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView {
    const stroke = this.newStroke(style.tool, style, points.slice());
    const edit = new StubEdit();
    edit.added.push(stroke);
    this.commitEdit(edit);
    return stroke.view();
  }

  eraseStrokesAt(path: InkPoint[], radius: number): PageChange {
    return this.eraseStrokesFiltered(path, radius, noFilter());
  }

  erasePartial(path: InkPoint[], radius: number): PageChange {
    return this.erasePartialFiltered(path, radius, noFilter());
  }

  selectLasso(polygon: number[]): string[] {
    const ids: string[] = [];
    for (const s of this.data.strokes) {
      if (this.editable(s.layer) && this.mostlyInside(s, polygon)) {
        ids.push(s.id);
      }
    }
    return ids;
  }

  transform(ids: string[], m: Affine): PageChange {
    return this.transformItems({ strokes: ids, objects: [], lockedSkipped: 0 }, m);
  }

  delete(ids: string[]): PageChange {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (ids.indexOf(s.id) >= 0) {
        edit.removed.push(s);
      }
    }
    for (const o of this.data.objects) {
      if (ids.indexOf(o.id) >= 0 && !o.locked) {
        edit.removedObjects.push(o);
      }
    }
    return this.commitEdit(edit);
  }

  undo(): PageChange {
    const edit = this.undoStack.pop();
    if (edit === undefined) {
      return emptyChange();
    }
    this.apply(edit, true);
    this.redoStack.push(edit);
    return changeOf(edit, true, this);
  }

  redo(): PageChange {
    const edit = this.redoStack.pop();
    if (edit === undefined) {
      return emptyChange();
    }
    this.apply(edit, false);
    this.undoStack.push(edit);
    return changeOf(edit, false, this);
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
    return emptyChange();
  }

  // M4: commit, shapes and measuring

  commit(style: PenStyle, points: InkPoint[], opts: CommitOptions): CommitResult {
    const edit = new StubEdit();
    let kind = 'stroke';
    let pts = pointsCopy(points);
    const ruler = opts.ruler;
    if (ruler !== undefined && ruler !== null && pts.length > 1) {
      const ruled = alongRuler(pts, ruler);
      if (ruled.length > 0) {
        pts = ruled;
        kind = 'ruled';
      }
    }
    if (kind === 'stroke' && opts.scribble && (style.tool as string) !== 'highlighter' && this.isScribble(pts)) {
      for (const s of this.data.strokes) {
        if (this.editable(s.layer) && this.coveredBy(s, pts, Math.max(4, style.width * 2)) >= 0.3) {
          edit.removed.push(s);
        }
      }
      if (edit.removed.length > 0) {
        const change = this.commitEdit(edit);
        return { change: change, kind: 'scribble', lengthPt: 0 };
      }
    }
    const stroke = this.newStroke(style.tool, this.strokeStyleOf(style), pts);
    stroke.pattern = (style.tool as string) === 'tape' ? style.pattern : undefined;
    if ((style.tool as string) === 'watercolor') {
      stroke.wetness = style.wetness ?? 0.5;
      stroke.texture = style.texture ?? true;
    }
    if (kind === 'ruled') {
      const n = pts.length - 1;
      stroke.shape = `{"type":"line","points":[[${pts[0].x},${pts[0].y}],[${pts[n].x},${pts[n].y}]]}`;
    }
    edit.added.push(stroke);
    const mirror = opts.mirror;
    if (mirror !== undefined && mirror !== null) {
      const group = newId('g');
      stroke.group = group;
      const copies: InkPoint[][] = [[], [], []];
      for (const p of pts) {
        const q = mirrorPoints(mirror, p.x, p.y);
        for (let i = 0; i * 2 + 1 < q.length; i++) {
          copies[i].push({ x: q[2 * i], y: q[2 * i + 1], pressure: p.pressure, altitude: p.altitude,
            azimuth: p.azimuth, tMs: p.tMs });
        }
      }
      for (const c of copies) {
        if (c.length > 0) {
          const twin = stroke.derive(newId('s'), c, stroke.style);
          twin.mirrorOf = stroke.id;
          twin.z = keyBetween(this.data.topZ() > stroke.z ? this.data.topZ() : stroke.z, '');
          edit.added.push(twin);
        }
      }
    }
    const change = this.commitEdit(edit);
    return { change: change, kind: kind, lengthPt: stroke.length() };
  }

  addShape(style: PenStyle, fit: ShapeFit): PageChangeM4 {
    const closed = fitClosed(fit);
    const stroke = this.newStroke(style.tool, this.strokeStyleOf(style), outlinePoints(fit.outline, false));
    stroke.shape = fit.params;
    stroke.closedShape = closed;
    stroke.fill = closed && style.fill !== undefined && style.fill !== null ? style.fill : undefined;
    const edit = new StubEdit();
    edit.added.push(stroke);
    return this.commitEdit(edit);
  }

  /** The paint of a watercolor stroke, from the app's port of the core's numbers (PEN-34). */
  watercolorPaint(id: string, darkPage: boolean, eInk: boolean): WatercolorPaint | null {
    const s = this.data.strokes.find((x: StubStroke) => x.id === id);
    if (s === undefined || (s.tool as string) !== 'watercolor') {
      return null;
    }
    return paintOf(s.style.color, s.style.width, s.wetness, s.texture, 1, s.id, s.view().outline, darkPage, eInk);
  }

  /** Circle to lasso (PEN-35): a closed loop that holds something selects it by the lasso's rule. */
  circleToLasso(tool: CanvasTool, fillMode: boolean, points: number[], mostly: boolean,
    kinds: SelectKinds): Selection | null {
    if (!circleAllowedLocal(tool as string, fillMode) || !isLoopLocal(points)) {
      return null;
    }
    const sel = this.select(points, mostly, kinds);
    return sel.strokes.length + sel.objects.length > 0 ? sel : null;
  }

  /** The core's reference render needs the core; the stub has none. */
  watercolorReference(id: string, x: number, y: number, width: number, height: number, scale: number,
    darkPage: boolean): number[] | null {
    return null;
  }

  /** The stub has no coordinate axes to put a wave on: the shape stays as it is. */
  fitShapeToPage(fit: ShapeFit): ShapeFit {
    return fit;
  }

  /** A shape stroke takes the shape of a handle drag (PEN-33); same id, one undo step. */
  reshape(id: string, fit: ShapeFit): PageChangeM4 {
    const before = this.data.strokes.find((s: StubStroke) => s.id === id);
    if (before === undefined || before.shape === undefined) {
      throw new Error(`stroke ${id} is no shape`);
    }
    if (!this.editable(before.layer)) {
      throw new Error(`stroke ${id} is on a locked or hidden layer`);
    }
    const after = before.derive(id, outlinePoints(fit.outline, false), before.style);
    after.shape = fit.params;
    after.closedShape = fitClosed(fit);
    const edit = new StubEdit();
    edit.removed.push(before);
    edit.added.push(after);
    return this.commitEdit(edit);
  }

  measure(ids: string[], scale: number): Measurement | null {
    const picked = this.data.strokes.filter((s: StubStroke) => ids.indexOf(s.id) >= 0);
    if (picked.length === 0) {
      return null;
    }
    const s = picked[0];
    const k = Math.max(1e-6, scale);
    if (s.closedShape) {
      let area = 0;
      const p = s.points;
      for (let i = 0; i < p.length; i++) {
        const q = p[(i + 1) % p.length];
        area += p[i].x * q.y - q.x * p[i].y;
      }
      const cm2 = Math.abs(area) / 2 / (CM_PT * CM_PT) * k * k;
      return { kind: 'area', value: cm2, label: `${cm2.toFixed(1)} cm²` };
    }
    const cm = s.length() / CM_PT * k;
    return { kind: 'length', value: cm, label: `${cm.toFixed(1)} cm` };
  }

  // M4: objects

  objects(): CanvasObject[] {
    return this.data.objects.map((o: StubObject) => this.objectView(o));
  }

  objectsIn(rect: Rect): CanvasObject[] {
    return this.data.objects.filter((o: StubObject) => rectsMeet(o.rect(), rect))
      .map((o: StubObject) => this.objectView(o));
  }

  strokesIn(rect: Rect): StrokeViewM4[] {
    return this.data.strokes.filter((s: StubStroke) => rectsMeet(boundsOf(s.points), rect))
      .map((s: StubStroke) => s.view());
  }

  addObject(json: string): CanvasObject {
    const data = parseJson(json);
    const fresh: Json = {};
    fresh['id'] = newId('o');
    fresh['layer'] = this.activeLayer;
    fresh['z'] = keyBetween(this.data.topZ(), '');
    fresh['rot'] = 0;
    const o = new StubObject(mergePatch(mergePatch(fresh, data), this.idPatch(fresh)));
    const edit = new StubEdit();
    edit.addedObjects.push(o);
    this.commitEdit(edit);
    return this.objectView(o);
  }

  updateObject(id: string, patch: string): PageChangeM4 {
    const o = this.objectById(id);
    if (o === undefined || (o.locked && patch.indexOf('"locked"') < 0)) {
      return emptyChange();
    }
    const edit = new StubEdit();
    edit.removedObjects.push(o);
    edit.addedObjects.push(o.patched(parseJson(patch)));
    return this.commitEdit(edit);
  }

  objectText(id: string, cell: string | null | undefined): string {
    const o = this.objectById(id);
    if (o === undefined) {
      return '';
    }
    if (cell !== undefined && cell !== null) {
      return tableOf(o.data).cells.get(cell) ?? '';
    }
    return jStr(o.data, 'md', jStr(o.data, 'label', ''));
  }

  editObjectText(id: string, cell: string | null | undefined, start: number, len: number,
    text: string): PageChangeM4 {
    const o = this.objectById(id);
    if (o === undefined || o.locked) {
      return emptyChange();
    }
    const old = this.objectText(id, cell);
    const s = Math.max(0, Math.min(old.length, start));
    const next = old.substring(0, s) + text + old.substring(Math.min(old.length, s + len));
    const patch: Json = {};
    if (cell !== undefined && cell !== null) {
      const cells: Json = {};
      const value: Json = {};
      value['md'] = next;
      cells[cell] = value;
      patch['cells'] = cells;
    } else {
      patch[o.type === 'connector' ? 'label' : 'md'] = next;
    }
    const edit = new StubEdit();
    edit.removedObjects.push(o);
    edit.addedObjects.push(o.patched(patch));
    return this.commitEdit(edit);
  }

  /** The stub has no video clock: ink is never tied to a video here. */
  setVideoPlaying(media: string | null, atMs: number): void {
  }

  videoTimeAt(x: number, y: number, r: number): VideoTime | null {
    return null;
  }

  /** The stub keeps a note's text in `md`: Ungroup leaves it as a text box in the note's place. */
  ungroupSticky(id: string): PageChangeM4 {
    const o = this.objectById(id);
    if (o === undefined || o.type !== 'sticky' || o.locked) {
      return emptyChange();
    }
    const edit = new StubEdit();
    edit.removedObjects.push(o);
    const text = jStr(o.data, 'md', '');
    if (text.length > 0) {
      const box: Json = {};
      box['id'] = newId('o');
      box['type'] = 'text';
      box['layer'] = jStr(o.data, 'layer', this.activeLayer);
      box['z'] = keyBetween(this.data.topZ(), '');
      box['x'] = jNum(o.data, 'x', 0) + 8;
      box['y'] = jNum(o.data, 'y', 0) + 8;
      box['w'] = jNum(o.data, 'w', 170) - 16;
      box['h'] = null;
      box['rot'] = jNum(o.data, 'rot', 0);
      box['md'] = text;
      edit.addedObjects.push(new StubObject(box));
    }
    return this.commitEdit(edit);
  }

  toggleCheckbox(id: string): PageChangeM4 {
    const o = this.objectById(id);
    if (o === undefined || o.type !== 'checkbox' || o.locked) {
      return emptyChange();
    }
    const patch: Json = {};
    patch['checked'] = !jBool(o.data, 'checked', false);
    const edit = new StubEdit();
    edit.removedObjects.push(o);
    edit.addedObjects.push(o.patched(patch));
    return this.commitEdit(edit);
  }

  tableEdit(id: string, op: string, index: number, to: number): PageChangeM4 {
    const o = this.objectById(id);
    if (o === undefined || o.type !== 'table' || o.locked) {
      return emptyChange();
    }
    const rows: Object[] = jArr(o.data, 'rows').slice();
    const cols: Object[] = jArr(o.data, 'cols').slice();
    const cells = jObj(o.data, 'cells');
    const keep: Json = {};
    const isRow = op.endsWith('Row');
    const list = isRow ? rows : cols;
    const at = Math.max(0, Math.min(list.length, index));
    if (op.startsWith('insert')) {
      const entry: Json = {};
      entry['id'] = newId(isRow ? 'r' : 'c');
      entry[isRow ? 'h' : 'w'] = isRow ? 28 : 120;
      list.splice(at, 0, entry);
    } else if (op.startsWith('delete')) {
      if (list.length <= 1 || at >= list.length) {
        return emptyChange();
      }
      const gone = jStr(list[at] as Json, 'id', '');
      list.splice(at, 1);
      for (const k of Object.keys(cells)) {
        const parts = k.split(':');
        if ((isRow ? parts[0] : parts[1]) !== gone) {
          keep[k] = cells[k];
        }
      }
    } else if (op.startsWith('move')) {
      if (at >= list.length) {
        return emptyChange();
      }
      const moved = list.splice(at, 1)[0];
      list.splice(Math.max(0, Math.min(list.length, to)), 0, moved);
    }
    const next: Json = {};
    for (const k of Object.keys(o.data)) {
      next[k] = o.data[k];
    }
    next['rows'] = rows;
    next['cols'] = cols;
    next['cells'] = op.startsWith('delete') ? keep : cells;
    const t = tableOf(next);
    next['w'] = t.width();
    next['h'] = t.height();
    const edit = new StubEdit();
    edit.removedObjects.push(o);
    edit.addedObjects.push(new StubObject(next));
    return this.commitEdit(edit);
  }

  tableMarkdown(id: string): string {
    const o = this.objectById(id);
    if (o === undefined) {
      return '';
    }
    const t = tableOf(o.data);
    const lines: string[] = [];
    for (let r = 0; r < t.rows.length; r++) {
      const cells: string[] = [];
      for (let c = 0; c < t.cols.length; c++) {
        cells.push(t.text(r, c).replace(/\|/g, '\\|').replace(/\n/g, ' '));
      }
      lines.push(`| ${cells.join(' | ')} |`);
      if (r === 0) {
        lines.push(`|${t.cols.map(() => ' --- ').join('|')}|`);
      }
    }
    return lines.join('\n');
  }

  tableTsv(id: string): string {
    const o = this.objectById(id);
    if (o === undefined) {
      return '';
    }
    const t = tableOf(o.data);
    const lines: string[] = [];
    for (let r = 0; r < t.rows.length; r++) {
      const cells: string[] = [];
      for (let c = 0; c < t.cols.length; c++) {
        cells.push(t.text(r, c).replace(/[\t\n]/g, ' '));
      }
      lines.push(cells.join('\t'));
    }
    return lines.join('\n');
  }

  anchors(id: string): Anchor[] {
    const o = this.objectById(id);
    if (o !== undefined) {
      return rectAnchors(o.rect());
    }
    const s = this.data.strokes.find((st: StubStroke) => st.id === id);
    return s === undefined ? [] : rectAnchors(boundsOf(s.points));
  }

  connect(from: ConnectorEnd, to: ConnectorEnd, route: string, heads: string): CanvasObject {
    const end = (e: ConnectorEnd): Json => {
      const j: Json = {};
      if (e.objectId !== undefined && e.objectId !== null && e.objectId.length > 0) {
        j['object'] = e.objectId;
        j['anchor'] = e.anchor;
      } else {
        j['point'] = [e.x, e.y];
      }
      return j;
    };
    const data: Json = {};
    data['type'] = 'connector';
    data['from'] = end(from);
    data['to'] = end(to);
    data['route'] = route;
    data['radius'] = 6;
    data['heads'] = heads;
    data['waypoints'] = [] as Object[];
    data['x'] = Math.min(from.x, to.x);
    data['y'] = Math.min(from.y, to.y);
    data['w'] = Math.abs(to.x - from.x);
    data['h'] = Math.abs(to.y - from.y);
    return this.addObject(JSON.stringify(data));
  }

  mermaid(sel: Selection): string {
    const lines: string[] = ['flowchart LR'];
    const names = new Map<string, string>();
    const node = (id: string): string => {
      const known = names.get(id);
      if (known !== undefined) {
        return known;
      }
      const name = `n${names.size + 1}`;
      names.set(id, name);
      const o = this.objectById(id);
      const label = o === undefined ? name : jStr(o.data, 'md', name).split('\n')[0].replace(/"/g, '\'');
      lines.push(`  ${name}["${label.length > 0 ? label : name}"]`);
      return name;
    };
    for (const id of sel.objects) {
      const o = this.objectById(id);
      if (o === undefined || o.type !== 'connector') {
        continue;
      }
      const a = jStr(jObj(o.data, 'from'), 'object', '');
      const b = jStr(jObj(o.data, 'to'), 'object', '');
      if (a.length > 0 && b.length > 0) {
        const label = jStr(o.data, 'label', '');
        const arrow = jStr(o.data, 'heads', 'end') === 'none' ? '---' : '-->';
        lines.push(`  ${node(a)} ${arrow}${label.length > 0 ? `|${label}|` : ''} ${node(b)}`);
      }
    }
    return lines.join('\n');
  }

  // M4: selecting

  select(polygon: number[], mostly: boolean, kinds: SelectKinds): Selection {
    const sel = emptySelection();
    for (const s of this.data.strokes) {
      if (this.editable(s.layer) && this.kindAllowed(s, kinds) &&
        (mostly ? this.mostlyInside(s, polygon) : this.anyInside(s, polygon))) {
        sel.strokes.push(s.id);
      }
    }
    for (const o of this.data.objects) {
      if (!this.editable(o.layer) || !this.objectKindAllowed(o, kinds)) {
        continue;
      }
      const r = o.rect();
      if (pointInPolygon(r.x + r.width / 2, r.y + r.height / 2, polygon)) {
        if (o.locked) {
          sel.lockedSkipped++;
        } else {
          sel.objects.push(o.id);
        }
      }
    }
    return this.withGroups(sel);
  }

  selectRect(rect: Rect, mostly: boolean, kinds: SelectKinds): Selection {
    const x1 = rect.x + rect.width;
    const y1 = rect.y + rect.height;
    return this.select([rect.x, rect.y, x1, rect.y, x1, y1, rect.x, y1], mostly, kinds);
  }

  hit(x: number, y: number, r: number): Selection {
    const sel = emptySelection();
    for (let i = this.data.objects.length - 1; i >= 0; i--) {
      const o = this.data.objects[i];
      const b = o.rect();
      if (this.editable(o.layer) && x >= b.x - r && x <= b.x + b.width + r && y >= b.y - r && y <= b.y + b.height + r) {
        if (o.locked) {
          sel.lockedSkipped++;
          return sel;
        }
        sel.objects.push(o.id);
        return this.withGroups(sel);
      }
    }
    for (let i = this.data.strokes.length - 1; i >= 0; i--) {
      const s = this.data.strokes[i];
      if (this.editable(s.layer) && this.touches(s, [{ x: x, y: y, pressure: 0, altitude: 0, azimuth: 0, tMs: 0 }],
        r + s.style.width / 2)) {
        sel.strokes.push(s.id);
        return this.withGroups(sel);
      }
    }
    return sel;
  }

  mirrorGroup(id: string): Selection {
    const s = this.data.strokes.find((st: StubStroke) => st.id === id);
    const sel = emptySelection();
    if (s === undefined || s.group === undefined) {
      if (s !== undefined) {
        sel.strokes.push(s.id);
      }
      return sel;
    }
    sel.strokes = this.data.strokes.filter((st: StubStroke) => st.group === s.group).map((st: StubStroke) => st.id);
    return sel;
  }

  // M4: arranging

  transformItems(sel: Selection, m: Affine): PageChangeM4 {
    const edit = new StubEdit();
    const scale = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
    for (const s of this.data.strokes) {
      if (sel.strokes.indexOf(s.id) < 0 || !this.editable(s.layer)) {
        continue;
      }
      edit.removed.push(s);
      const style: StrokeStyle = { tool: s.style.tool, color: s.style.color, width: s.style.width * scale };
      edit.added.push(s.derive(newId('s'), movedPoints(s.points, m), style));
    }
    const turn = Math.atan2(m.b, m.a) * 180 / Math.PI;
    const flipped = m.a * m.d - m.b * m.c < 0;
    for (const o of this.data.objects) {
      if (sel.objects.indexOf(o.id) < 0 || o.locked || !this.editable(o.layer)) {
        continue;
      }
      const r = o.rect();
      const c = applyAffine(m, r.x + r.width / 2, r.y + r.height / 2);
      const patch: Json = {};
      const w = jNum(o.data, 'w', 0) * scale;
      const h = jNum(o.data, 'h', -1);
      patch['w'] = w;
      patch['h'] = h < 0 ? h : h * scale;
      patch['x'] = c[0] - w / 2;
      patch['y'] = c[1] - (h < 0 ? r.height : h * scale) / 2;
      patch['rot'] = Math.round((jNum(o.data, 'rot', 0) + turn) * 100) / 100;
      if (flipped) {
        patch['flip'] = !jBool(o.data, 'flip', false);
      }
      edit.removedObjects.push(o);
      edit.addedObjects.push(o.patched(patch));
    }
    return this.commitEdit(edit);
  }

  reorder(sel: Selection, op: string): PageChangeM4 {
    const edit = new StubEdit();
    let z = op === 'back' || op === 'backward' ? this.data.bottomZ() : this.data.topZ();
    const toBack = op === 'back' || op === 'backward';
    for (const s of this.data.strokes) {
      if (sel.strokes.indexOf(s.id) >= 0) {
        z = toBack ? keyBetween('', z.length > 0 ? z : 'a0') : keyBetween(z, '');
        const moved = s.derive(s.id, s.points, s.style);
        moved.z = z;
        edit.removed.push(s);
        edit.added.push(moved);
      }
    }
    for (const o of this.data.objects) {
      if (sel.objects.indexOf(o.id) >= 0 && !o.locked) {
        z = toBack ? keyBetween('', z.length > 0 ? z : 'a0') : keyBetween(z, '');
        const patch: Json = {};
        patch['z'] = z;
        edit.removedObjects.push(o);
        edit.addedObjects.push(o.patched(patch));
      }
    }
    return this.commitEdit(edit);
  }

  group(sel: Selection): string {
    const id = newId('g');
    this.setGroup(sel, id);
    return id;
  }

  ungroup(id: string): PageChangeM4 {
    const sel = emptySelection();
    sel.strokes = this.data.strokes.filter((s: StubStroke) => s.group === id).map((s: StubStroke) => s.id);
    sel.objects = this.data.objects.filter((o: StubObject) => jStr(o.data, 'group', '') === id)
      .map((o: StubObject) => o.id);
    return this.setGroup(sel, '');
  }

  setLocked(sel: Selection, locked: boolean): PageChangeM4 {
    const edit = new StubEdit();
    for (const o of this.data.objects) {
      if (sel.objects.indexOf(o.id) >= 0 && o.locked !== locked) {
        const patch: Json = {};
        patch['locked'] = locked;
        edit.removedObjects.push(o);
        edit.addedObjects.push(o.patched(patch));
      }
    }
    return this.commitEdit(edit);
  }

  setStyle(sel: Selection, color: string | null | undefined, width: number | null | undefined): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (sel.strokes.indexOf(s.id) < 0) {
        continue;
      }
      const style: StrokeStyle = {
        tool: s.style.tool,
        color: color !== undefined && color !== null ? color : s.style.color,
        width: width !== undefined && width !== null ? width : s.style.width
      };
      edit.removed.push(s);
      edit.added.push(s.derive(newId('s'), s.points, style));
    }
    if (color !== undefined && color !== null) {
      for (const o of this.data.objects) {
        if (sel.objects.indexOf(o.id) >= 0 && !o.locked) {
          const style: Json = {};
          style['color'] = color;
          const patch: Json = {};
          patch['style'] = style;
          edit.removedObjects.push(o);
          edit.addedObjects.push(o.patched(patch));
        }
      }
    }
    return this.commitEdit(edit);
  }

  moveToLayer(sel: Selection, layerId: string): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (sel.strokes.indexOf(s.id) >= 0 && s.layer !== layerId) {
        const moved = s.derive(s.id, s.points, s.style);
        moved.layer = layerId;
        edit.removed.push(s);
        edit.added.push(moved);
      }
    }
    for (const o of this.data.objects) {
      if (sel.objects.indexOf(o.id) >= 0 && o.layer !== layerId && !o.locked) {
        const patch: Json = {};
        patch['layer'] = layerId;
        edit.removedObjects.push(o);
        edit.addedObjects.push(o.patched(patch));
      }
    }
    return this.commitEdit(edit);
  }

  setActiveLayer(layerId: string): void {
    this.activeLayer = layerId;
  }

  snap(sel: Selection, dx: number, dy: number, grid: boolean, objects: boolean): SnapResult {
    // The stub snaps to a 5 mm grid only; the core also snaps to template lines and objects.
    if (!grid) {
      return { dx: dx, dy: dy, guides: [], spacing: null };
    }
    const box = this.selectionRect(sel);
    if (box === undefined) {
      return { dx: dx, dy: dy, guides: [], spacing: null };
    }
    const step = 5 * CM_PT / 10;
    const nx = Math.round((box.x + dx) / step) * step;
    const ny = Math.round((box.y + dy) / step) * step;
    const sdx = Math.abs(nx - box.x - dx) <= 2 * CM_PT / 10 ? nx - box.x : dx;
    const sdy = Math.abs(ny - box.y - dy) <= 2 * CM_PT / 10 ? ny - box.y : dy;
    const guides: number[] = [];
    if (sdx !== dx) {
      guides.push(nx, 0, nx, this.data.height);
    }
    if (sdy !== dy) {
      guides.push(0, ny, this.data.width, ny);
    }
    return { dx: sdx, dy: sdy, guides: guides, spacing: null };
  }

  align(sel: Selection, how: string): PageChangeM4 {
    const box = this.selectionRect(sel);
    if (box === undefined) {
      return emptyChange();
    }
    const edit = new StubEdit();
    this.forEachItem(sel, (r: Rect): Affine => {
      let dx = 0;
      let dy = 0;
      if (how === 'left') {
        dx = box.x - r.x;
      } else if (how === 'right') {
        dx = box.x + box.width - r.x - r.width;
      } else if (how === 'center') {
        dx = box.x + box.width / 2 - r.x - r.width / 2;
      } else if (how === 'top') {
        dy = box.y - r.y;
      } else if (how === 'bottom') {
        dy = box.y + box.height - r.y - r.height;
      } else {
        dy = box.y + box.height / 2 - r.y - r.height / 2;
      }
      return { a: 1, b: 0, c: 0, d: 1, tx: dx, ty: dy };
    }, edit);
    return this.commitEdit(edit);
  }

  distribute(sel: Selection, axis: string): PageChangeM4 {
    const rects: Rect[] = [];
    this.forEachItem(sel, (r: Rect): Affine => {
      rects.push(r);
      return { a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0 };
    }, new StubEdit());
    if (rects.length < 3) {
      return emptyChange();
    }
    const horizontal = axis === 'horizontal';
    const sorted = rects.slice().sort((a: Rect, b: Rect) => horizontal ? a.x - b.x : a.y - b.y);
    const first = sorted[0];
    const last = sorted[sorted.length - 1];
    let total = 0;
    for (const r of sorted) {
      total += horizontal ? r.width : r.height;
    }
    const span = horizontal ? last.x + last.width - first.x : last.y + last.height - first.y;
    const gap = (span - total) / (sorted.length - 1);
    const targets = new Map<Rect, number>();
    let at = horizontal ? first.x : first.y;
    for (const r of sorted) {
      targets.set(r, at);
      at += (horizontal ? r.width : r.height) + gap;
    }
    const edit = new StubEdit();
    let i = 0;
    this.forEachItem(sel, (r: Rect): Affine => {
      const own = rects[i];
      i++;
      const target = targets.get(own) ?? (horizontal ? r.x : r.y);
      return horizontal ? { a: 1, b: 0, c: 0, d: 1, tx: target - r.x, ty: 0 } :
        { a: 1, b: 0, c: 0, d: 1, tx: 0, ty: target - r.y };
    }, edit);
    return this.commitEdit(edit);
  }

  // M4: Smart Ink and Restyle. The stub only levels each stroke and smooths it; the core does
  // word segmentation, reflow and per-word Restyle.

  straighten(sel: Selection): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.selectedStrokes(sel)) {
      const n = s.points.length;
      if (n < 2) {
        continue;
      }
      const angle = Math.atan2(s.points[n - 1].y - s.points[0].y, s.points[n - 1].x - s.points[0].x);
      if (Math.abs(angle) > Math.PI / 4) {
        continue;
      }
      const b = boundsOf(s.points);
      const turn = rotationAbout(-angle * 180 / Math.PI, b.x + b.width / 2, b.y + b.height / 2);
      const moved = s.derive(newId('s'), movedPoints(s.points, turn), s.style);
      moved.original = s.original ?? s.points;
      edit.removed.push(s);
      edit.added.push(moved);
    }
    return this.commitEdit(edit);
  }

  reflow(sel: Selection, width: number, rtl: boolean | null | undefined): PageChangeM4 {
    const strokes = this.selectedStrokes(sel).sort((a: StubStroke, b: StubStroke) =>
      boundsOf(a.points).x - boundsOf(b.points).x);
    if (strokes.length === 0) {
      return emptyChange();
    }
    const box = this.selectionRect(sel) as Rect;
    const lineH = Math.max(...strokes.map((s: StubStroke) => boundsOf(s.points).height)) * 1.6;
    const right = rtl === true;
    let x = right ? box.x + width : box.x;
    let y = box.y;
    const edit = new StubEdit();
    const ordered = right ? strokes.slice().reverse() : strokes;
    for (const s of ordered) {
      const b = boundsOf(s.points);
      if (right ? x - b.width < box.x : x + b.width > box.x + width) {
        x = right ? box.x + width : box.x;
        y += lineH;
      }
      const tx = (right ? x - b.width : x) - b.x;
      const ty = y - box.y;
      const moved = s.derive(newId('s'), movedPoints(s.points, { a: 1, b: 0, c: 0, d: 1, tx: tx, ty: ty }), s.style);
      edit.removed.push(s);
      edit.added.push(moved);
      x = right ? x - b.width - 6 : x + b.width + 6;
    }
    return this.commitEdit(edit);
  }

  restyle(sel: Selection, amount: number): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.selectedStrokes(sel)) {
      const moved = s.derive(newId('s'), this.smoothed(s.points, amount), s.style);
      moved.original = s.original ?? s.points;
      edit.removed.push(s);
      edit.added.push(moved);
    }
    return this.commitEdit(edit);
  }

  restoreOriginal(sel: Selection): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.selectedStrokes(sel)) {
      const original = s.original;
      if (original !== undefined) {
        const back = s.derive(newId('s'), original, s.style);
        back.original = undefined;
        edit.removed.push(s);
        edit.added.push(back);
      }
    }
    return this.commitEdit(edit);
  }

  restylePreview(sel: Selection, amount: number): StrokeViewM4[] {
    return this.selectedStrokes(sel).map((s: StubStroke) =>
      s.derive(s.id, this.smoothed(s.points, amount), s.style).view());
  }

  // M4: filtered erasing (PEN-11)

  eraseStrokesFiltered(path: InkPoint[], radius: number, filter: EraseFilter): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (this.erasable(s, filter) && this.touches(s, path, radius + s.style.width / 2)) {
        edit.removed.push(s);
      }
    }
    if (noKindFilter(filter)) {
      for (const o of this.data.objects) {
        const r = o.rect();
        if (!o.locked && this.editable(o.layer) && path.some((p: InkPoint) =>
          p.x >= r.x && p.x <= r.x + r.width && p.y >= r.y && p.y <= r.y + r.height) && o.type === 'connector') {
          edit.removedObjects.push(o);
        }
      }
    }
    return this.commitEdit(edit);
  }

  erasePartialFiltered(path: InkPoint[], radius: number, filter: EraseFilter): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      const reach = radius + s.style.width / 2;
      if (!this.erasable(s, filter) || !this.touches(s, path, reach)) {
        continue;
      }
      edit.removed.push(s);
      let run: InkPoint[] = [];
      for (const p of s.points) {
        if (this.near(p, path, reach)) {
          if (run.length > 1) {
            const piece = s.derive(newId('s'), run, s.style);
            // Precise erasing on a filled shape leaves an open line (PEN-19).
            piece.fill = undefined;
            piece.closedShape = false;
            piece.shape = undefined;
            edit.added.push(piece);
          }
          run = [];
        } else {
          run.push(p);
        }
      }
      if (run.length > 1) {
        const piece = s.derive(newId('s'), run, s.style);
        piece.fill = undefined;
        piece.closedShape = false;
        piece.shape = undefined;
        edit.added.push(piece);
      }
    }
    return this.commitEdit(edit);
  }

  eraseAll(filter: EraseFilter): PageChangeM4 {
    const edit = new StubEdit();
    edit.removed = this.data.strokes.filter((s: StubStroke) => this.erasable(s, filter));
    return this.commitEdit(edit);
  }

  countMatching(filter: EraseFilter): number {
    return this.data.strokes.filter((s: StubStroke) => this.erasable(s, filter)).length;
  }

  // M4: clipboard

  copy(sel: Selection): string {
    const strokes = this.data.strokes.filter((s: StubStroke) => sel.strokes.indexOf(s.id) >= 0)
      .map((s: StubStroke): Json => {
        const j: Json = {};
        j['tool'] = s.tool as string;
        j['color'] = s.style.color;
        j['width'] = s.style.width;
        j['pts'] = s.points.map((p: InkPoint) => [p.x, p.y, p.pressure]);
        if (s.shape !== undefined) {
          j['shape'] = s.shape;
        }
        if (s.fill !== undefined) {
          j['fill'] = s.fill;
        }
        return j;
      });
    const objects = this.data.objects.filter((o: StubObject) => sel.objects.indexOf(o.id) >= 0)
      .map((o: StubObject) => o.data);
    const frag: Json = {};
    frag['format'] = 'org.inkstead.inkj';
    frag['version'] = 1;
    frag['strokes'] = strokes;
    frag['objects'] = objects;
    return JSON.stringify(frag);
  }

  paste(fragment: string, x: number, y: number): PageChangeM4 {
    const frag = parseJson(fragment);
    const strokes = jArr(frag, 'strokes');
    const objects = jArr(frag, 'objects');
    let minX = Infinity;
    let minY = Infinity;
    for (const so of strokes) {
      for (const p of jArr(so as Json, 'pts')) {
        const q = p as number[];
        minX = Math.min(minX, q[0]);
        minY = Math.min(minY, q[1]);
      }
    }
    for (const oo of objects) {
      minX = Math.min(minX, jNum(oo as Json, 'x', 0));
      minY = Math.min(minY, jNum(oo as Json, 'y', 0));
    }
    if (!Number.isFinite(minX)) {
      return emptyChange();
    }
    const dx = x - minX;
    const dy = y - minY;
    const edit = new StubEdit();
    for (const so of strokes) {
      const j = so as Json;
      const pts: InkPoint[] = jArr(j, 'pts').map((p: Object): InkPoint => {
        const q = p as number[];
        return { x: q[0] + dx, y: q[1] + dy, pressure: q.length > 2 ? q[2] : 0.5, altitude: Math.PI / 2,
          azimuth: 0, tMs: 0 };
      });
      const tool = jStr(j, 'tool', 'ballpoint');
      const style: StrokeStyle = { tool: (PEN_TOOLS_STUB.indexOf(tool) >= 0 ? tool : 'ballpoint') as PenTool,
        color: jStr(j, 'color', INK_BLACK_CORE), width: jNum(j, 'width', 2.2) };
      const s = this.newStroke(tool as CanvasTool, style, pts);
      const fill = jStr(j, 'fill', '');
      s.fill = fill.length > 0 ? fill : undefined;
      s.closedShape = fill.length > 0;
      edit.added.push(s);
    }
    for (const oo of objects) {
      const patch: Json = {};
      patch['id'] = newId('o');
      patch['layer'] = this.activeLayer;
      patch['x'] = jNum(oo as Json, 'x', 0) + dx;
      patch['y'] = jNum(oo as Json, 'y', 0) + dy;
      patch['z'] = keyBetween(this.data.topZ(), '');
      patch['locked'] = false;
      edit.addedObjects.push(new StubObject(mergePatch(oo as Json, patch)));
    }
    return this.commitEdit(edit);
  }

  contentBounds(): Rect {
    let r: Rect | undefined = undefined;
    for (const s of this.data.strokes) {
      r = unionOf(r, boundsOf(s.points));
    }
    for (const o of this.data.objects) {
      r = unionOf(r, o.rect());
    }
    return r ?? { x: 0, y: 0, width: 0, height: 0 };
  }

  minimapSvg(): string {
    const b = this.contentBounds();
    const paths = this.data.strokes.map((s: StubStroke) => {
      const d = s.points.filter((p: InkPoint, i: number) => i % 4 === 0 || i === s.points.length - 1)
        .map((p: InkPoint, i: number) => `${i === 0 ? 'M' : 'L'}${p.x.toFixed(0)} ${p.y.toFixed(0)}`).join(' ');
      return `<path d="${d}" fill="none" stroke="${s.style.color.substring(0, 7)}" stroke-width="${s.style.width}"/>`;
    });
    const rects = this.data.objects.map((o: StubObject) => {
      const r = o.rect();
      return `<rect x="${r.x.toFixed(0)}" y="${r.y.toFixed(0)}" width="${r.width.toFixed(0)}" ` +
        `height="${r.height.toFixed(0)}" fill="#D3DCDC"/>`; // ink-content: stub core sample data (the real core gives it)
    });
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${b.x} ${b.y} ${Math.max(1, b.width)} ` +
      `${Math.max(1, b.height)}">${rects.join('')}${paths.join('')}</svg>`;
  }

  // Shared with the notebook (moveItems, insertSpace) and changeOf.

  objectView(o: StubObject): CanvasObject {
    const type = o.type;
    const known = ['text', 'table', 'image', 'sticker', 'link', 'linkcard', 'frame', 'connector', 'checkbox'];
    const kind: ObjectKind = known.indexOf(type) >= 0 ? type as ObjectKind : 'unknown';
    const group = jStr(o.data, 'group', '');
    const link = jStr(o.data, 'link', '');
    return {
      id: o.id,
      kind: kind,
      layer: o.layer,
      z: jStr(o.data, 'z', ''),
      x: jNum(o.data, 'x', 0),
      y: jNum(o.data, 'y', 0),
      w: jNum(o.data, 'w', 0),
      h: jNum(o.data, 'h', -1),
      rot: jNum(o.data, 'rot', 0),
      locked: o.locked,
      group: group.length > 0 ? group : null,
      link: link.length > 0 ? link : null,
      json: JSON.stringify(o.data),
      path: kind === 'connector' ? this.connectorPath(o) : []
    };
  }

  /** Takes items out of this page without an undo step (the notebook moves them). */
  takeItems(sel: Selection): StubEdit {
    const edit = new StubEdit();
    edit.removed = this.data.strokes.filter((s: StubStroke) => sel.strokes.indexOf(s.id) >= 0 &&
      this.editable(s.layer));
    edit.removedObjects = this.data.objects.filter((o: StubObject) => sel.objects.indexOf(o.id) >= 0 &&
      !o.locked && this.editable(o.layer));
    this.apply(edit, false);
    return edit;
  }

  /** Puts items taken from another page here, moved by m. */
  putItems(taken: StubEdit, m: Affine): void {
    const edit = new StubEdit();
    for (const s of taken.removed) {
      const moved = s.derive(s.id, movedPoints(s.points, m), s.style);
      moved.z = keyBetween(this.data.topZ(), '');
      edit.added.push(moved);
    }
    for (const o of taken.removedObjects) {
      const r = o.rect();
      const c = applyAffine(m, r.x, r.y);
      const patch: Json = {};
      patch['x'] = c[0];
      patch['y'] = c[1];
      patch['z'] = keyBetween(this.data.topZ(), '');
      edit.addedObjects.push(o.patched(patch));
    }
    this.apply(edit, false);
  }

  /** Every item whose top is at or below y. */
  itemsBelow(y: number): Selection {
    const sel = emptySelection();
    sel.strokes = this.data.strokes.filter((s: StubStroke) => boundsOf(s.points).y >= y)
      .map((s: StubStroke) => s.id);
    sel.objects = this.data.objects.filter((o: StubObject) => o.rect().y >= y && !o.locked)
      .map((o: StubObject) => o.id);
    return sel;
  }

  /** Items whose bottom ends past the page, after a shift. */
  overflowing(): Selection {
    const sel = emptySelection();
    sel.strokes = this.data.strokes.filter((s: StubStroke) => {
      const b = boundsOf(s.points);
      return b.y + b.height > this.data.height;
    }).map((s: StubStroke) => s.id);
    sel.objects = this.data.objects.filter((o: StubObject) => {
      const r = o.rect();
      return r.y + r.height > this.data.height && !o.locked;
    }).map((o: StubObject) => o.id);
    return sel;
  }

  /** Seeds the sample text box and shape (withSamples notebooks). */
  seed(): void {
    const box: Json = {};
    box['type'] = 'text';
    box['id'] = newId('o');
    box['layer'] = this.activeLayer;
    box['z'] = 'a1';
    box['x'] = 72;
    box['y'] = 96;
    box['w'] = 300;
    box['h'] = -1;
    box['rot'] = 0;
    box['md'] = '## Text box\nTap with the text tool to edit. **Bold** and *italic* work.';
    const style: Json = {};
    style['font'] = 'system';
    style['size'] = 14;
    style['color'] = INK_BLACK_CORE;
    box['style'] = style;
    this.data.objects.push(new StubObject(box));
    const shape = this.newStroke('ballpoint', { tool: 'ballpoint', color: '#1F5FBFFF', width: 1.42 }, // ink-content: stub core sample data (the real core gives it)
      outlinePoints(shapeOutline('roundedRectangle', { x: 380, y: 92, width: 140, height: 72 }), false));
    shape.z = 'a2';
    shape.shape = '{"type":"roundedRectangle","x":380,"y":92,"w":140,"h":72,"rot":0}';
    shape.closedShape = true;
    shape.fill = '#D2EDF1FF'; // ink-content: stub core sample data (the real core gives it)
    this.data.strokes.push(shape);
  }

  private commitEdit(edit: StubEdit): PageChangeM4 {
    if (edit.isEmpty()) {
      return emptyChange();
    }
    this.apply(edit, false);
    this.undoStack.push(edit);
    this.redoStack = [];
    return changeOf(edit, false, this);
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
    const removedObjects = reverse ? edit.addedObjects : edit.removedObjects;
    const addedObjects = reverse ? edit.removedObjects : edit.addedObjects;
    let oat = this.data.objects.length;
    if (removedObjects.length > 0) {
      const first = this.data.objects.indexOf(removedObjects[0]);
      if (first >= 0) {
        oat = first;
      }
    }
    const keptObjects = this.data.objects.filter((o: StubObject) => removedObjects.indexOf(o) < 0);
    oat = Math.min(oat, keptObjects.length);
    this.data.objects = keptObjects.slice(0, oat).concat(addedObjects).concat(keptObjects.slice(oat));
    this.data.modifiedMs = Date.now();
  }

  private newStroke(tool: CanvasTool, style: StrokeStyle, points: InkPoint[]): StubStroke {
    const stroke = new StubStroke(newId('s'), style, points);
    stroke.tool = tool;
    stroke.layer = this.activeLayer;
    stroke.z = keyBetween(this.data.topZ(), '');
    return stroke;
  }

  private strokeStyleOf(style: PenStyle): StrokeStyle {
    const tool = style.tool as string;
    return { tool: (PEN_TOOLS_STUB.indexOf(tool) >= 0 ? tool : 'ballpoint') as PenTool, color: style.color,
      width: style.width };
  }

  private idPatch(fresh: Json): Json {
    const p: Json = {};
    p['id'] = fresh['id'];
    p['layer'] = fresh['layer'];
    p['z'] = fresh['z'];
    return p;
  }

  private objectById(id: string): StubObject | undefined {
    return this.data.objects.find((o: StubObject) => o.id === id);
  }

  private editable(layer: string): boolean {
    return !this.data.locked && this.book.layerEditable(layer, this.data.id);
  }

  private kindAllowed(s: StubStroke, kinds: SelectKinds): boolean {
    if (s.isTape()) {
      return kinds.tape;
    }
    if (s.isHighlight()) {
      return kinds.highlights;
    }
    return s.shape !== undefined ? kinds.shapes : kinds.ink;
  }

  private objectKindAllowed(o: StubObject, kinds: SelectKinds): boolean {
    switch (o.type) {
      case 'image':
        return kinds.images;
      case 'sticker':
        return kinds.stickers;
      case 'text':
      case 'table':
        return kinds.text;
      default:
        return kinds.shapes || kinds.text;
    }
  }

  private erasable(s: StubStroke, f: EraseFilter): boolean {
    if (!this.editable(s.layer)) {
      return false;
    }
    if (!noKindFilter(f)) {
      const ok = (f.tape && s.isTape()) || (f.highlights && s.isHighlight()) ||
        (f.shapes && s.shape !== undefined && !s.isTape()) ||
        (f.ink && s.shape === undefined && !s.isHighlight() && !s.isTape());
      if (!ok) {
        return false;
      }
    }
    if (f.color !== undefined && f.color !== null && !sameColor(f.color, s.style.color)) {
      return false;
    }
    return f.layer === undefined || f.layer === null || f.layer === s.layer;
  }

  private mostlyInside(s: StubStroke, polygon: number[]): boolean {
    let inside = 0;
    for (const p of s.points) {
      if (pointInPolygon(p.x, p.y, polygon)) {
        inside++;
      }
    }
    return s.points.length > 0 && inside / s.points.length >= 0.7;
  }

  private anyInside(s: StubStroke, polygon: number[]): boolean {
    return s.points.some((p: InkPoint) => pointInPolygon(p.x, p.y, polygon));
  }

  private withGroups(sel: Selection): Selection {
    const groups = new Set<string>();
    for (const s of this.data.strokes) {
      if (sel.strokes.indexOf(s.id) >= 0 && s.group !== undefined && s.mirrorOf === undefined) {
        groups.add(s.group);
      }
    }
    for (const o of this.data.objects) {
      const g = jStr(o.data, 'group', '');
      if (sel.objects.indexOf(o.id) >= 0 && g.length > 0) {
        groups.add(g);
      }
    }
    if (groups.size === 0) {
      return sel;
    }
    for (const s of this.data.strokes) {
      if (s.group !== undefined && groups.has(s.group) && sel.strokes.indexOf(s.id) < 0 && s.mirrorOf === undefined) {
        sel.strokes.push(s.id);
      }
    }
    for (const o of this.data.objects) {
      if (groups.has(jStr(o.data, 'group', '')) && sel.objects.indexOf(o.id) < 0 && !o.locked) {
        sel.objects.push(o.id);
      }
    }
    return sel;
  }

  private setGroup(sel: Selection, id: string): PageChangeM4 {
    const edit = new StubEdit();
    for (const s of this.data.strokes) {
      if (sel.strokes.indexOf(s.id) >= 0) {
        const moved = s.derive(s.id, s.points, s.style);
        moved.group = id.length > 0 ? id : undefined;
        edit.removed.push(s);
        edit.added.push(moved);
      }
    }
    for (const o of this.data.objects) {
      if (sel.objects.indexOf(o.id) >= 0) {
        const patch: Json = {};
        patch['group'] = id.length > 0 ? id : null;
        edit.removedObjects.push(o);
        edit.addedObjects.push(o.patched(patch));
      }
    }
    return this.commitEdit(edit);
  }

  private selectedStrokes(sel: Selection): StubStroke[] {
    return this.data.strokes.filter((s: StubStroke) => sel.strokes.indexOf(s.id) >= 0 && this.editable(s.layer));
  }

  private selectionRect(sel: Selection): Rect | undefined {
    let r: Rect | undefined = undefined;
    for (const s of this.data.strokes) {
      if (sel.strokes.indexOf(s.id) >= 0) {
        r = unionOf(r, boundsOf(s.points));
      }
    }
    for (const o of this.data.objects) {
      if (sel.objects.indexOf(o.id) >= 0) {
        r = unionOf(r, o.rect());
      }
    }
    return r;
  }

  /** Moves every selected stroke and object by the affine `move` gives for its bounds. */
  private forEachItem(sel: Selection, move: (r: Rect) => Affine, edit: StubEdit): void {
    for (const s of this.selectedStrokes(sel)) {
      const m = move(boundsOf(s.points));
      if (m.tx !== 0 || m.ty !== 0) {
        edit.removed.push(s);
        edit.added.push(s.derive(newId('s'), movedPoints(s.points, m), s.style));
      }
    }
    for (const o of this.data.objects) {
      if (sel.objects.indexOf(o.id) < 0 || o.locked) {
        continue;
      }
      const r = o.rect();
      const m = move(r);
      if (m.tx !== 0 || m.ty !== 0) {
        const patch: Json = {};
        patch['x'] = r.x + m.tx;
        patch['y'] = r.y + m.ty;
        edit.removedObjects.push(o);
        edit.addedObjects.push(o.patched(patch));
      }
    }
  }

  private smoothed(points: InkPoint[], amount: number): InkPoint[] {
    const k = Math.max(0, Math.min(1, amount));
    return points.map((p: InkPoint, i: number): InkPoint => {
      const a = points[Math.max(0, i - 1)];
      const b = points[Math.min(points.length - 1, i + 1)];
      const mx = (a.x + p.x + b.x) / 3;
      const my = (a.y + p.y + b.y) / 3;
      return { x: p.x + (mx - p.x) * k, y: p.y + (my - p.y) * k, pressure: p.pressure, altitude: p.altitude,
        azimuth: p.azimuth, tMs: p.tMs };
    });
  }

  private isScribble(pts: InkPoint[]): boolean {
    if (pts.length < 8 || pts[pts.length - 1].tMs - pts[0].tMs > 800) {
      return false;
    }
    let turns = 0;
    let lastSign = 0;
    for (let i = 1; i < pts.length; i++) {
      const dx = pts[i].x - pts[i - 1].x;
      if (Math.abs(dx) < 0.5) {
        continue;
      }
      const sign = dx > 0 ? 1 : -1;
      if (lastSign !== 0 && sign !== lastSign) {
        turns++;
      }
      lastSign = sign;
    }
    const b = boundsOf(pts);
    return turns >= 4 && b.height < Math.max(30, b.width * 1.5);
  }

  private coveredBy(s: StubStroke, path: InkPoint[], reach: number): number {
    if (s.points.length === 0) {
      return 0;
    }
    let hit = 0;
    for (const p of s.points) {
      if (this.near(p, path, reach)) {
        hit++;
      }
    }
    return hit / s.points.length;
  }

  private connectorPath(o: StubObject): number[] {
    const end = (j: Json): number[] => {
      const obj = jStr(j, 'object', '');
      if (obj.length > 0) {
        const anchor = jStr(j, 'anchor', 'right');
        const found = this.anchors(obj).find((a: Anchor) => a.name === anchor);
        if (found !== undefined) {
          return [found.x, found.y];
        }
      }
      const p = jNums(j, 'point');
      return p.length === 2 ? p : [jNum(o.data, 'x', 0), jNum(o.data, 'y', 0)];
    };
    const a = end(jObj(o.data, 'from'));
    const b = end(jObj(o.data, 'to'));
    return routePath(a[0], a[1], b[0], b[1], jStr(o.data, 'route', 'elbow'));
  }

  private touches(s: StubStroke, path: InkPoint[], reach: number): boolean {
    if (path.length === 1 && s.points.length > 1) {
      // A tap: distance to the stroke's segments, so long straight strokes (tape, shapes) hit too.
      return this.near(path[0], s.points, reach);
    }
    for (const p of s.points) {
      if (this.near(p, path, reach)) {
        return true;
      }
    }
    // An eraser crossing a long straight segment (tape, a shape's side) between its points hits it
    // too, as in the core.
    if (s.points.length > 1) {
      for (const p of path) {
        if (this.near(p, s.points, reach)) {
          return true;
        }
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

  // Audio (M5): the stub records no audio, so nothing is stamped and a tap never hits.

  stampedItems(): StampedItem[] {
    return [];
  }

  audioHit(x: number, y: number, leadMs: number): AudioHit | null {
    return null;
  }

  audioReplay(rec: string, tMs: number, settings: ReplaySettings): ItemReplay[] {
    return [];
  }

  // Speech (M5): nothing is stamped, so no ink has a stretch of a recording.

  transcriptRange(ids: string[], rec: string): TimeRange | null {
    return null;
  }
}

const PEN_TOOLS_STUB: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter'];
const CM_PT = 72 / 2.54;

function noKindFilter(f: EraseFilter): boolean {
  return !f.ink && !f.highlights && !f.shapes && !f.tape;
}

function rectsMeet(a: Rect, b: Rect): boolean {
  return a.x <= b.x + b.width && b.x <= a.x + a.width && a.y <= b.y + b.height && b.y <= a.y + a.height;
}

function unionOf(a: Rect | undefined, b: Rect): Rect {
  if (a === undefined) {
    return { x: b.x, y: b.y, width: b.width, height: b.height };
  }
  const x = Math.min(a.x, b.x);
  const y = Math.min(a.y, b.y);
  return { x: x, y: y, width: Math.max(a.x + a.width, b.x + b.width) - x,
    height: Math.max(a.y + a.height, b.y + b.height) - y };
}

/** A notebook layer in the stub (PEN-20). */
class StubLayer {
  id: string;
  name: string;
  order: string;
  visible: boolean = true;
  locked: boolean = false;
  opacity: number = 1;
  hiddenOn: string[] = [];
  deletedAtMs: number | undefined = undefined;

  constructor(id: string, name: string, order: string) {
    this.id = id;
    this.name = name;
    this.order = order;
  }

  info(pageId: string): LayerInfo {
    return {
      id: this.id,
      name: this.name,
      order: this.order,
      visible: this.visible,
      locked: this.locked,
      opacity: this.opacity,
      hiddenOnPage: this.hiddenOn.indexOf(pageId) >= 0,
      deletedAtMs: this.deletedAtMs ?? null
    };
  }
}

/** A paper color as the core stores it: '#RRGGBBAA', '' for white. */
function stubPaperColor(color: string): string {
  const presets: string[][] = [['white', '#FFFFFFFF'], ['cream', '#FBF6EAFF'], ['gray', '#EEF1F1FF'], ['dark', '#1E2526FF']]; // ink-content: stub core sample data (the real core gives it)
  const c = color.trim();
  for (const p of presets) {
    if (p[0] === c.toLowerCase()) {
      return p[0] === 'white' ? '' : p[1];
    }
  }
  let hex = c.toUpperCase();
  if (!hex.startsWith('#')) {
    hex = '#' + hex;
  }
  if (hex.length === 7) {
    hex += 'FF';
  }
  return hex.length !== 9 || hex === '#FFFFFFFF' ? '' : hex; // ink-content: stub core sample data (the real core gives it)
}

/** A page in the stub's Deleted pages, with its old place (PAG-08). */
interface StubDeleted {
  page: StubPageData;
  index: number;
  at: number;
}

class StubNotebook implements InkNotebook, CanvasNotebook {
  pagesToRecognize(ignoreMarks: boolean): string[] {
    return [];
  }

  // Paper options, notebook settings and headings (flow 2): the core's rules, kept in memory.
  private paperDefaults: PagePaper | null = null;
  private readingDirection: string = 'ltr';
  /** Headings the tests give the notebook; the core reads them from recognized text. */
  stubHeadings: HandwritingHeading[] = [];

  private paperOf(p: StubPageData): PagePaper {
    const paper: PagePaper = { template: p.template, size: p.sizeName, orientation: p.orientation, color: p.paperColor };
    return paper;
  }

  pagePaper(pageId: string): PagePaper {
    return this.paperOf(this.list[this.indexOf(pageId)]);
  }

  pagePapers(): PaperOfPage[] {
    return this.list.map((p: StubPageData) => {
      const of: PaperOfPage = { pageId: p.id, paper: this.paperOf(p) };
      return of;
    });
  }

  pageDefaults(): PagePaper | null {
    return this.paperDefaults;
  }

  setPageDefaults(paper: PagePaper | null): void {
    if (paper === null) {
      this.paperDefaults = null;
      return;
    }
    const endless = paper.size === 'endless-v';
    const kept: PagePaper = {
      template: paper.template,
      size: paper.size,
      orientation: endless ? 'portrait' : paper.orientation,
      color: stubPaperColor(paper.color)
    };
    this.paperDefaults = kept;
  }

  newPagePaper(at: number): PagePaper {
    if (this.paperDefaults !== null) {
      return this.paperDefaults;
    }
    const i = Math.max(0, Math.min(this.list.length, at));
    const near = i > 0 ? this.list[i - 1] : this.list[0];
    if (near === undefined) {
      const plain: PagePaper = { template: 'lined', size: 'A4', orientation: 'portrait', color: '' };
      return plain;
    }
    return this.paperOf(near);
  }

  addPageWith(at: number, paper: PagePaper): PageSummary {
    if (['A4', 'Letter', 'A5', 'endless-v'].indexOf(paper.size) < 0) {
      throw new Error(`unknown paper size ${paper.size}`);
    }
    const page = this.newPage(paper.template);
    const endless = paper.size === 'endless-v';
    page.sizeName = paper.size;
    page.orientation = endless ? 'portrait' : paper.orientation;
    page.paperColor = stubPaperColor(paper.color);
    let w = A4_WIDTH;
    let h = A4_HEIGHT;
    if (paper.size === 'Letter') {
      w = 612;
      h = 792;
    } else if (paper.size === 'A5') {
      w = 419.53;
      h = 595.28;
    }
    const landscape = !endless && paper.orientation === 'landscape';
    page.width = landscape ? h : w;
    page.height = landscape ? w : h;
    const index = Math.max(0, Math.min(this.list.length, at));
    this.list.splice(index, 0, page);
    return this.summaryOf(page);
  }

  setPagePaper(pageId: string, template: string, color: string): void {
    const page = this.list[this.indexOf(pageId)];
    page.template = template;
    page.paperColor = stubPaperColor(color);
    page.modifiedMs = Date.now();
  }

  direction(): string {
    return this.readingDirection;
  }

  setDirection(direction: string): void {
    if (direction !== 'ltr' && direction !== 'rtl') {
      throw new Error(`unknown direction ${direction}`);
    }
    this.readingDirection = direction;
  }

  fitEndlessPage(pageId: string, trim: boolean): PageSummary | null {
    const page = this.list[this.indexOf(pageId)];
    if (page.sizeName !== 'endless-v') {
      return null;
    }
    const room = A4_HEIGHT / 2;
    let bottom = 0;
    for (const s of page.strokes) {
      const b = boundsOf(s.points);
      bottom = Math.max(bottom, b.y + b.height);
    }
    const want = Math.max(A4_HEIGHT, bottom + room);
    if (want > page.height + 0.5) {
      page.height = page.height + Math.max(1, Math.ceil((want - page.height) / room)) * room;
    } else if (trim && want < page.height - 0.5) {
      page.height = want;
    } else {
      return null;
    }
    return this.summaryOf(page);
  }

  handwritingHeadings(): HandwritingHeading[] {
    const found: HandwritingHeading[] = [];
    for (const h of this.stubHeadings) {
      const at = this.list.findIndex((p: StubPageData) => p.id === h.pageId);
      if (at >= 0) {
        const moved: HandwritingHeading = { pageId: h.pageId, pageIndex: at, y: h.y, title: h.title, level: h.level };
        found.push(moved);
      }
    }
    return found;
  }

  // Live math switch (AUD-21): the core's rules, kept in memory.
  private livePages: Map<string, boolean> = new Map();
  private liveBook: boolean = false;

  liveMathMode(pageId: string): string {
    const own = this.livePages.get(pageId);
    if (own === true) {
      return 'page';
    }
    if (own === false || !this.liveBook) {
      return 'off';
    }
    return 'notebook';
  }

  setLiveMathMode(pageId: string, mode: string): void {
    const current = this.liveMathMode(pageId);
    if (mode === 'page') {
      this.livePages.set(pageId, true);
    } else if (mode === 'notebook') {
      this.livePages.delete(pageId);
      this.liveBook = true;
    } else if (current === 'notebook') {
      this.liveBook = false;
    } else if (this.liveBook) {
      this.livePages.set(pageId, false);
    } else {
      this.livePages.delete(pageId);
    }
  }
  private notebookId: string;
  private notebookTitle: string;
  private list: StubPageData[] = [];
  private layerList: StubLayer[] = [new StubLayer(MAIN_LAYER, 'Layer 1', 'a0')];
  private outlineItems: OutlineItem[] = [];
  private readMode: boolean = false;
  private assets: Map<string, CoreBytes> = new Map();
  /** Pages shown in this session, so moves between pages see the same data. */
  private openPages: Map<string, StubPage> = new Map();
  /** withSamples notebooks: each new page gets a text box and a shape. */
  private seedPages: boolean;

  constructor(id: string, title: string, seed: boolean = false) {
    this.notebookId = id;
    this.notebookTitle = title;
    this.seedPages = seed;
    this.list.push(this.newPage('lined'));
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
    const page = this.newPage(template);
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
    copy.kind = source.kind;
    copy.sizeName = source.sizeName;
    copy.orientation = source.orientation;
    copy.paperColor = source.paperColor;
    copy.rotation = source.rotation;
    copy.width = source.width;
    copy.height = source.height;
    copy.strokes = source.strokes.map((s: StubStroke) => s.derive(newId('s'), s.points.slice(), s.style));
    copy.objects = source.objects.map((o: StubObject) => {
      const patch: Json = {};
      patch['id'] = newId('o');
      return o.patched(patch);
    });
    this.list.splice(index + 1, 0, copy);
    return this.summaryOf(copy);
  }

  /** Move to (PAG-08): a copy of a page, with new ids, at the end of `target`; returns its id. */
  copyPageTo(pageId: string, target: StubNotebook): string {
    this.duplicatePage(pageId);
    const copy = this.list.splice(this.indexOf(pageId) + 1, 1)[0];
    target.appendCopy(copy);
    return copy.id;
  }

  appendCopy(page: StubPageData): void {
    this.list.push(page);
  }

  /** Undo of Move to: the copies go for good. */
  removePagesForGood(ids: string[]): void {
    this.list = this.list.filter((p: StubPageData) => ids.indexOf(p.id) < 0);
  }

  deletePage(pageId: string): void {
    const index = this.indexOf(pageId);
    const page = this.list[index];
    this.list.splice(index, 1);
    this.openPages.delete(pageId);
    const entry: StubDeleted = { page: page, index: index, at: Date.now() };
    this.deleted.unshift(entry);
    if (this.list.length === 0) {
      const empty = this.newPage('lined');
      this.list.push(empty);
      this.replacedLast = [pageId, empty.id];
    }
  }

  /** Deleted pages, newest first, with their old place (PAG-08). */
  private deleted: StubDeleted[] = [];
  /** The empty page that replaced the deleted last page: [deleted, empty]. */
  private replacedLast: string[] = [];

  deletedPages(): DeletedPage[] {
    const now = Date.now();
    const day = 86400000;
    return this.deleted.map((d: StubDeleted): DeletedPage => {
      const left = Math.max(0, d.at + 30 * day - now);
      const summary = this.summaryOf(d.page);
      summary.index = Math.min(d.index, this.list.length);
      const out: DeletedPage = { page: summary, deletedMs: d.at, daysLeft: Math.ceil(left / day) };
      return out;
    });
  }

  restorePage(pageId: string): PageSummary {
    const at = this.deleted.findIndex((d: StubDeleted) => d.page.id === pageId);
    if (at < 0) {
      throw new Error(`no deleted page ${pageId}`);
    }
    const entry = this.deleted[at];
    this.deleted.splice(at, 1);
    if (this.replacedLast.length === 2 && this.replacedLast[0] === pageId && this.list.length === 1 &&
      this.list[0].id === this.replacedLast[1] && this.list[0].strokes.length === 0 && this.list[0].objects.length === 0) {
      this.list = [];
    }
    this.replacedLast = [];
    this.list.splice(Math.min(entry.index, this.list.length), 0, entry.page);
    return this.summaryOf(entry.page);
  }

  setTemplate(pageId: string, template: string): void {
    this.list[this.indexOf(pageId)].template = template;
  }

  setBookmark(pageId: string, bookmarked: boolean): void {
    this.list[this.indexOf(pageId)].bookmarked = bookmarked;
  }

  rotatePages(pageIds: string[], quarters: number): PageSummary[] {
    const out: PageSummary[] = [];
    for (const id of pageIds) {
      const page = this.list[this.indexOf(id)];
      if (page.kind === 'whiteboard') {
        continue;
      }
      page.rotation = turnedRotation(page.rotation, quarters);
      page.modifiedMs = Date.now();
      out.push(this.summaryOf(page));
    }
    return out;
  }

  openPage(pageId: string): InkPage {
    return this.stubPage(pageId);
  }

  pageSvg(pageId: string): string {
    // Deleted pages have a thumbnail too (PAG-08).
    const gone = this.deleted.find((d: StubDeleted) => d.page.id === pageId);
    const page = gone !== undefined ? gone.page : this.list[this.indexOf(pageId)];
    const paths = page.strokes.map((s: StubStroke) => {
      const o = s.view().outline;
      let d = '';
      for (let i = 0; i < o.length; i += 2) {
        d += `${i === 0 ? 'M' : 'L'}${o[i].toFixed(1)} ${o[i + 1].toFixed(1)} `;
      }
      const rgb = s.style.color.substring(0, 7);
      return `<path d="${d}Z" fill="${rgb}" fill-opacity="${stubOpacity(s.tool)}"/>`;
    });
    const boxes = page.objects.map((o: StubObject) => {
      const r = o.rect();
      return `<rect x="${r.x.toFixed(1)}" y="${r.y.toFixed(1)}" width="${r.width.toFixed(1)}" ` +
        `height="${r.height.toFixed(1)}" fill="#E9EEEE"/>`; // ink-content: stub core sample data (the real core gives it)
    });
    const w = page.kind === 'whiteboard' ? A4_WIDTH : page.width;
    const h = page.kind === 'whiteboard' ? A4_HEIGHT : page.height;
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}">` +
      `<rect width="${w}" height="${h}" fill="#ffffff"/>${boxes.join('')}${paths.join('')}</svg>`; // ink-content: stub core sample data (the real core gives it)
  }

  // Version history of pages (ORG-12) is the core's; the stub keeps none.
  pageVersions(): PageVersion[] {
    return [];
  }

  pageVersionPng(pageId: string, version: string, scale: number, changes: boolean): CoreBytes {
    throw new Error('Version history needs the core');
  }

  restorePageVersion(pageId: string, version: string): void {
    throw new Error('Version history needs the core');
  }

  namePageVersion(pageId: string, version: string, name: string): void {
    throw new Error('Version history needs the core');
  }

  checkpointPages(): boolean {
    return false;
  }

  summaryOf(page: StubPageData): PageSummaryM4 {
    const board = page.kind === 'whiteboard';
    return {
      id: page.id,
      index: this.list.indexOf(page),
      template: page.template,
      width: board ? 0 : page.width,
      height: board ? 0 : page.height,
      bookmarked: page.bookmarked,
      modifiedMs: page.modifiedMs,
      kind: page.kind,
      locked: page.locked,
      plannerDate: page.plannerDate ?? null,
      rotation: board ? 0 : page.rotation
    };
  }

  // M4: layers (PEN-20)

  layers(pageId: string): LayerInfo[] {
    return this.layerList.map((l: StubLayer) => l.info(pageId));
  }

  addLayer(name: string, above: string | null | undefined): LayerInfo {
    const live = this.liveLayers();
    let order = keyBetween(live.length > 0 ? live[0].order : '', '');
    if (above !== undefined && above !== null) {
      const at = live.findIndex((l: StubLayer) => l.id === above);
      if (at >= 0) {
        order = keyBetween(live[at].order, at > 0 ? live[at - 1].order : '');
      }
    }
    const layer = new StubLayer(newId('l'), name, order);
    this.layerList.push(layer);
    return layer.info('');
  }

  updateLayer(info: LayerInfo): void {
    const l = this.layerById(info.id);
    if (l === undefined) {
      return;
    }
    l.name = info.name;
    l.visible = info.visible;
    l.locked = info.locked;
    l.opacity = Math.max(0, Math.min(1, info.opacity));
  }

  setLayerHiddenOn(id: string, pageId: string, hidden: boolean): void {
    const l = this.layerById(id);
    if (l === undefined) {
      return;
    }
    l.hiddenOn = l.hiddenOn.filter((p: string) => p !== pageId);
    if (hidden) {
      l.hiddenOn.push(pageId);
    }
  }

  moveLayer(id: string, to: number): void {
    const live = this.liveLayers().filter((l: StubLayer) => l.id !== id);
    const layer = this.layerById(id);
    if (layer === undefined) {
      return;
    }
    const at = Math.max(0, Math.min(live.length, to));
    const upper = at > 0 ? live[at - 1].order : '';
    const lower = at < live.length ? live[at].order : '';
    layer.order = keyBetween(lower, upper);
  }

  duplicateLayer(id: string): LayerInfo {
    const source = this.layerById(id);
    if (source === undefined) {
      throw new Error(`no layer ${id}`);
    }
    const copy = this.addLayer(`${source.name} 2`, id);
    for (const page of this.list) {
      for (const s of page.strokes.filter((st: StubStroke) => st.layer === id)) {
        const twin = s.derive(newId('s'), s.points.slice(), s.style);
        twin.layer = copy.id;
        page.strokes.push(twin);
      }
      for (const o of page.objects.filter((ob: StubObject) => ob.layer === id)) {
        const patch: Json = {};
        patch['id'] = newId('o');
        patch['layer'] = copy.id;
        page.objects.push(o.patched(patch));
      }
    }
    return copy;
  }

  deleteLayer(id: string): void {
    const l = this.layerById(id);
    if (l !== undefined && this.liveLayers().length > 1) {
      l.deletedAtMs = Date.now();
    }
  }

  restoreLayer(id: string): void {
    const l = this.layerById(id);
    if (l !== undefined) {
      l.deletedAtMs = undefined;
    }
  }

  mergeLayerDown(id: string): void {
    const live = this.liveLayers();
    const at = live.findIndex((l: StubLayer) => l.id === id);
    if (at < 0 || at + 1 >= live.length) {
      return;
    }
    const below = live[at + 1].id;
    for (const page of this.list) {
      page.strokes.forEach((s: StubStroke) => {
        if (s.layer === id) {
          s.layer = below;
        }
      });
      page.objects = page.objects.map((o: StubObject) => {
        if (o.layer !== id) {
          return o;
        }
        const patch: Json = {};
        patch['layer'] = below;
        return o.patched(patch);
      });
    }
    this.layerList = this.layerList.filter((l: StubLayer) => l.id !== id);
  }

  moveItems(fromPage: string, sel: Selection, toPage: string, m: Affine): PageChangeM4 {
    const from = this.stubPage(fromPage);
    const to = this.stubPage(toPage);
    const taken = from.takeItems(sel);
    to.putItems(taken, m);
    return {
      added: [],
      removed: taken.removed.map((s: StubStroke) => s.id),
      addedObjects: [],
      removedObjects: taken.removedObjects.map((o: StubObject) => o.id)
    };
  }

  insertSpace(pageId: string, y: number, dy: number, pushToNext: boolean): string[] {
    const index = this.indexOf(pageId);
    const page = this.stubPage(pageId);
    const below = page.itemsBelow(y);
    if (dy === 0 || selectionSize(below) === 0) {
      return [];
    }
    const shift: Affine = { a: 1, b: 0, c: 0, d: 1, tx: 0, ty: dy };
    page.putItems(page.takeItems(below), shift);
    const changed: string[] = [pageId];
    if (pushToNext && dy > 0) {
      const over = page.overflowing();
      if (selectionSize(over) > 0) {
        if (index + 1 >= this.list.length) {
          this.list.push(this.newPage(this.list[index].template));
        }
        const next = this.list[index + 1];
        const height = this.list[index].height;
        // What runs past the bottom lands at the top of the next page, below its margin.
        this.stubPage(next.id).putItems(page.takeItems(over), { a: 1, b: 0, c: 0, d: 1, tx: 0, ty: -height + 36 });
        changed.push(next.id);
      }
    }
    return changed;
  }

  setPageLocked(pageId: string, locked: boolean): void {
    this.list[this.indexOf(pageId)].locked = locked;
  }

  openInRead(): boolean {
    return this.readMode;
  }

  setOpenInRead(read: boolean): void {
    this.readMode = read;
  }

  private flow: string = 'vertical';

  pageFlow(): string {
    return this.flow;
  }

  setPageFlow(flow: string): void {
    this.flow = flow === 'horizontal' ? 'horizontal' : 'vertical';
  }

  addWhiteboardPage(at: number): PageSummaryM4 {
    const page = this.newPage('dots');
    page.kind = 'whiteboard';
    const index = Math.max(0, Math.min(this.list.length, at));
    this.list.splice(index, 0, page);
    return this.summaryOf(page);
  }

  // M4: outline (PAG-11)

  outline(): OutlineItem[] {
    const ids = this.list.map((p: StubPageData) => p.id);
    return this.outlineItems.map((i: OutlineItem): OutlineItem => {
      return { id: i.id, title: i.title, pageId: i.pageId, y: i.y, parent: i.parent, order: i.order,
        pageDeleted: ids.indexOf(i.pageId) < 0 };
    });
  }

  addOutline(title: string, pageId: string, y: number, parent: string): OutlineItem {
    const siblings = this.outlineItems.filter((i: OutlineItem) => i.parent === parent)
      .sort((a: OutlineItem, b: OutlineItem) => a.order < b.order ? -1 : 1);
    const last = siblings.length > 0 ? siblings[siblings.length - 1].order : '';
    const item: OutlineItem = { id: newId('t'), title: title, pageId: pageId, y: y, parent: parent,
      order: keyBetween(last, ''), pageDeleted: false };
    this.outlineItems.push(item);
    return item;
  }

  updateOutline(item: OutlineItem): void {
    this.outlineItems = this.outlineItems.map((i: OutlineItem) => i.id === item.id ? item : i);
  }

  deleteOutline(id: string): void {
    const parent = this.outlineItems.find((i: OutlineItem) => i.id === id)?.parent ?? '';
    this.outlineItems = this.outlineItems.filter((i: OutlineItem) => i.id !== id)
      .map((i: OutlineItem): OutlineItem => {
        return i.parent === id ? { id: i.id, title: i.title, pageId: i.pageId, y: i.y, parent: parent,
          order: i.order, pageDeleted: i.pageDeleted } : i;
      });
  }

  sortOutlineByPage(): void {
    const index = (pageId: string): number => this.list.findIndex((p: StubPageData) => p.id === pageId);
    const parents = new Set<string>(this.outlineItems.map((i: OutlineItem) => i.parent));
    parents.forEach((parent: string) => {
      const kids = this.outlineItems.filter((i: OutlineItem) => i.parent === parent)
        .sort((a: OutlineItem, b: OutlineItem) => {
          const d = index(a.pageId) - index(b.pageId);
          return d !== 0 ? d : a.y - b.y;
        });
      let key = '';
      for (const k of kids) {
        key = keyBetween(key, '');
        k.order = key;
      }
    });
  }

  // M4: assets, export, planners, stickers

  addAsset(bytes: CoreBytes, ext: string): string {
    let h1 = 0x811c9dc5;
    let h2 = 0x01000193;
    for (let i = 0; i < bytes.length; i++) {
      h1 = Math.imul(h1 ^ bytes[i], 16777619) >>> 0;
      h2 = Math.imul(h2 ^ bytes[i], 2246822519) >>> 0;
    }
    const src = `assets/${h1.toString(16).padStart(8, '0')}${h2.toString(16).padStart(8, '0')}.${ext}`;
    this.assets.set(src, bytes);
    return src;
  }

  assetPath(src: string): string {
    // Nothing is on disk in the stub; images draw as a gray box.
    return '';
  }

  exportPdf(dest: string, pageIds: string[], layerIds: string[], tape: boolean): void {
    throw new Error('PDF export needs the Inkstead core.');
  }

  exportPdfWith(dest: string, options: PdfExportOptions): void {
    throw new Error('PDF export needs the Inkstead core.');
  }

  exportPngs(destDir: string, options: ImageExportOptions): string[] {
    throw new Error('Image export needs the Inkstead core.');
  }

  estimatePdfSize(options: PdfExportOptions): number {
    return 0;
  }

  estimatePngSize(options: ImageExportOptions): number {
    return 0;
  }

  plannerPage(date: string): string | null {
    const exact = this.list.find((p: StubPageData) => p.plannerDate === date);
    if (exact !== undefined) {
      return exact.id;
    }
    const month = this.list.find((p: StubPageData) => p.plannerDate === date.substring(0, 7));
    return month?.id ?? null;
  }

  /** The stub draws no vector art for assets; the canvas shows the asset file itself. */
  assetArt(src: string): TemplateArt | null {
    return null;
  }

  templateArt(pageId: string): TemplateArt | null {
    const page = this.list[this.indexOf(pageId)];
    const date = page.plannerDate;
    if (date === undefined) {
      return null;
    }
    return stubPlannerArt(date, page.width, (d: string): string => this.plannerPage(d) ?? '');
  }

  placeSticker(packId: string, stickerId: string): string {
    return `assets/${packId}-${stickerId}.svg`;
  }

  // Shared with the pages and the library

  layerEditable(layer: string, pageId: string): boolean {
    const l = this.layerById(layer);
    if (l === undefined) {
      return true;
    }
    return !l.locked && l.visible && l.deletedAtMs === undefined && l.hiddenOn.indexOf(pageId) < 0;
  }

  topLayerId(): string {
    const live = this.liveLayers();
    return live.length > 0 ? live[0].id : MAIN_LAYER;
  }

  /** Marks the first page a whiteboard (createWhiteboard). */
  makeWhiteboard(): void {
    this.list[0].kind = 'whiteboard';
    this.list[0].template = 'dots';
  }

  /** Planner pages for each date, replacing the first blank page (createPlanner). */
  setPlannerPages(dates: string[], template: string): void {
    this.list = dates.map((d: string) => {
      const p = new StubPageData(newId('p'), template);
      p.plannerDate = d;
      p.locked = false;
      return p;
    });
  }

  /** The page size of an ink block (setInkBlockSize). */
  setFirstPageSize(width: number, height: number): void {
    this.list[0].width = width;
    this.list[0].height = height;
  }

  private stubPage(pageId: string): StubPage {
    const known = this.openPages.get(pageId);
    if (known !== undefined) {
      return known;
    }
    const page = new StubPage(this, this.list[this.indexOf(pageId)]);
    this.openPages.set(pageId, page);
    return page;
  }

  private newPage(template: string): StubPageData {
    const data = new StubPageData(newId('p'), template);
    if (this.seedPages) {
      new StubPage(this, data).seed();
    }
    return data;
  }

  private liveLayers(): StubLayer[] {
    return this.layerList.filter((l: StubLayer) => l.deletedAtMs === undefined)
      .sort((a: StubLayer, b: StubLayer) => a.order > b.order ? -1 : 1);
  }

  private layerById(id: string): StubLayer | undefined {
    return this.layerList.find((l: StubLayer) => l.id === id);
  }

  private indexOf(pageId: string): number {
    const index = this.list.findIndex((p: StubPageData) => p.id === pageId);
    if (index < 0) {
      throw new Error(`no page ${pageId}`);
    }
    return index;
  }

  // Audio (M5): the stub keeps no recordings, so the lists are empty and playback never starts.

  recordings(): RecordingInfo[] {
    return [];
  }

  recordingSizes(): RecordingSize[] {
    return [];
  }

  audioPath(rec: string): string {
    return '';
  }

  renameRecording(rec: string, title: string): RecordingInfo {
    throw new Error('This build of the core has no audio recordings.');
  }

  labelMark(rec: string, atMs: number, label: string): RecordingInfo {
    throw new Error('This build of the core has no audio recordings.');
  }

  audioReplay(): ReplaySettings {
    return { mode: 'follow', followPage: true, futureOpacity: 0.2, highlightMs: 3000, showUntimestamped: true };
  }

  setAudioReplay(settings: ReplaySettings): void {
  }

  clearAudioTimestamps(rec: string): number {
    return 0;
  }

  recordingMoments(rec: string): PageMoment[] {
    return [];
  }
}

const STUB_MONTHS: string[] = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'];

/** A simple computed planner page for the stub: a title, month or day cells and their links. */
function stubPlannerArt(date: string, width: number, pageOf: (d: string) => string): TemplateArt {
  const art: TemplateArt = { paths: [], texts: [], hotspots: [], slots: [] };
  const year = date.substring(0, 4);
  const margin = 48;
  if (date.length === 4) {
    art.texts.push({ x: margin, y: 72, size: 28, text: year, weight: 600, align: 'start', rtl: false });
    const cw = (width - 2 * margin) / 3;
    for (let m = 0; m < 12; m++) {
      const x = margin + (m % 3) * cw;
      const y = 110 + Math.floor(m / 3) * 170;
      const key = `${year}-${(m + 1).toString().padStart(2, '0')}`;
      art.paths.push({ outline: [x + 4, y, x + cw - 4, y, x + cw - 4, y + 156, x + 4, y + 156], color: '#D3DCDCFF', // ink-content: stub core sample data (the real core gives it)
        fill: false });
      art.texts.push({ x: x + 12, y: y + 24, size: 14, text: STUB_MONTHS[m], weight: 600, align: 'start', rtl: false });
      const target = pageOf(key);
      if (target.length > 0) {
        art.hotspots.push({ rect: { x: x + 4, y: y, width: cw - 8, height: 156 }, pageId: target });
      }
    }
    return art;
  }
  const month = parseInt(date.substring(5, 7), 10);
  art.texts.push({ x: margin, y: 72, size: 28, text: `${STUB_MONTHS[Math.max(0, month - 1)]} ${year}`, weight: 600,
    align: 'start', rtl: false });
  const yearPage = pageOf(year);
  if (yearPage.length > 0) {
    art.hotspots.push({ rect: { x: width - margin - 80, y: 48, width: 80, height: 32 }, pageId: yearPage });
    art.texts.push({ x: width - margin, y: 70, size: 13, text: year, weight: 500, align: 'end', rtl: false });
  }
  const days = new Date(parseInt(year, 10), month, 0).getDate();
  const cw = (width - 2 * margin) / 7;
  const first = (new Date(parseInt(year, 10), month - 1, 1).getDay() + 6) % 7;
  for (let d = 1; d <= days; d++) {
    const cell = first + d - 1;
    const x = margin + (cell % 7) * cw;
    const y = 110 + Math.floor(cell / 7) * 110;
    art.paths.push({ outline: [x, y, x + cw, y, x + cw, y + 110, x, y + 110], color: '#D3DCDCFF', fill: false }); // ink-content: stub core sample data (the real core gives it)
    art.texts.push({ x: x + 6, y: y + 16, size: 11, text: `${d}`, weight: 500, align: 'start', rtl: false });
    art.slots.push({ date: `${date.substring(0, 7)}-${d.toString().padStart(2, '0')}`,
      rect: { x: x, y: y + 22, width: cw, height: 88 } });
  }
  return art;
}

/**
 * UI-28: a search address without the native core, only so the app runs on the stub. The rules (one line, at most 300
 * characters, the encoding) are the core's selection_search_url.
 */
export function stubSelectionSearchUrl(template: string, text: string): string {
  return template.split('%s').join(encodeURIComponent(text.trim()));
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

/** The text of the first line when it is an ATX heading (after front matter). */
function firstHeading(text: string): string | undefined {
  let lines = text.replace(/^\uFEFF/, '').split('\n');
  if (lines.length > 0 && lines[0].trim() === '---') {
    const end = lines.findIndex((l: string, i: number) => i > 0 && (l.trim() === '---' || l.trim() === '...'));
    lines = end < 0 ? [] : lines.slice(end + 1);
  }
  const first = lines.find((l: string) => l.trim().length > 0);
  const m = first === undefined ? null : /^\s*#{1,6}(?:[ \t]+(.*?))?(?:[ \t]+#+)?\s*$/.exec(first);
  const title = m === null || m[1] === undefined ? '' : m[1].trim();
  return title.length > 0 ? title : undefined;
}

/** `untitled` or `untitled (N)`, ignoring case. */
function isUntitled(stem: string, untitled: string): boolean {
  const s = stem.toLowerCase();
  const u = untitled.trim().toLowerCase();
  return u.length > 0 && (s === u || (s.startsWith(u + ' (') && /^ \(\d+\)$/.test(s.substring(u.length))));
}

/** The stub has no recognized text or transcripts: its hits are names and typed text. */
function stubSearchResults(hits: SearchHit[]): SearchResults {
  const out: SourceHit[] = hits.map((h: SearchHit): SourceHit => {
    const source: HitSource = h.kind === 'note' ? 'text' : 'title';
    const hit: SourceHit = {
      path: h.path,
      title: h.title,
      kind: h.kind,
      source: source,
      snippet: h.snippet,
      line: h.line,
      boxes: [],
      likely: false
    };
    return hit;
  });
  const results: SearchResults = { hits: out, pendingPages: 0 };
  return results;
}

export class StubLibrary implements InkLibrary, CanvasLibrary {
  private cloudDeviceName: string = '';
  private cloudDevicePlatform: string = 'harmonyos';
  // Finger modifiers (PEN-31) and fill gap closing (PEN-32), kept in memory.
  private fingers: FingerModifiers = {
    enabled: true,
    highlighter: 'fill',
    pen: 'straightLine',
    eraser: 'otherEraser',
    lasso: 'addToSelection',
    shapes: 'keepProportions'
  };
  private gapMm: number = 2;

  fingerModifiers(): FingerModifiers {
    const copy: FingerModifiers = {
      enabled: this.fingers.enabled,
      highlighter: this.fingers.highlighter,
      pen: this.fingers.pen,
      eraser: this.fingers.eraser,
      lasso: this.fingers.lasso,
      shapes: this.fingers.shapes
    };
    return copy;
  }

  setFingerModifiers(modifiers: FingerModifiers): void {
    this.fingers = modifiers;
  }

  fillGapMm(): number {
    return this.gapMm;
  }

  setFillGapMm(mm: number): void {
    this.gapMm = Math.max(0, Math.min(5, mm));
  }

  searchAll(query: string, limit: number): SearchResults {
    return stubSearchResults(this.tree.search(query, limit));
  }

  searchIn(path: string, query: string, limit: number): SearchResults {
    const hits: SearchHit[] = this.tree.search(query, limit).filter((h: SearchHit) => h.path === path);
    return stubSearchResults(hits);
  }

  refreshSearchSources(path: string): void {
    // Nothing is indexed apart from what search reads directly.
  }

  searchPendingPages(): number {
    return 0;
  }

  finishOcrPage(input: OcrInput, pixels: CoreBytes, engine: RecognizerInfo, words: RecognizerWord[],
    langs: string[]): OcrPageText {
    throw new Error('Text recognition needs the Inkstead core.');
  }

  ocrPlan(path: string, pageCount: number, openPage: number, textLayer: number[]): number[] {
    return [];
  }

  ocrProgress(path: string, pageCount: number, textLayer: number[]): OcrProgress {
    const progress: OcrProgress = { done: 0, total: 0 };
    return progress;
  }

  ocrText(path: string, page: number): OcrPageText | null {
    return null;
  }
  private books: StubNotebook[] = [];
  /** M4: notebooks from withSamples get a sample text box and shape on every page. */
  private seedPages: boolean = false;
  private packs: StickerPack[] = [
    { id: 'school', name: 'School', builtin: true, hidden: false },
    { id: 'planner', name: 'Planner', builtin: true, hidden: false },
    { id: 'emoji', name: 'Emoji', builtin: true, hidden: false }
  ];
  private blocks: Map<string, StubNotebook> = new Map();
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
  // M8: a pretend WebDAV server that keeps its backups in memory.
  private backup: BackupSettings = {
    url: '', user: '', schedule: 'daily', lastBackupMs: 0, lastError: '', encrypt: false,
    folder: '', folderLabel: '', folderDirect: false
  };
  /** SYN-19: the WebDAV folder sync goes through; '' when off. */
  private webdavUrl: string = '';
  private webdavUser: string = '';
  private backupFailedMs: number = 0;
  private backups: BackupEntry[] = [];
  // M8: per-file encryption (SYN-23); flags only, see StubEncryption.ets.
  private vault: StubVault = new StubVault(this.tree, () => this.notifyPath('settings', 'encryption'));
  // M8: real-time collaboration; the stub is alone in its library, see StubCollab.ets.
  private collab: StubCollab = new StubCollab((kind: ChangeKind) => this.notify(kind));
  // M9: folder colors and symbols, covers and pins, see StubLooks.ets.
  private looks: StubLooks = new StubLooks(this.tree);

  /** A stub library with a few notes, folders and a notebook to try the app with. */
  static withSamples(): StubLibrary {
    const lib = new StubLibrary();
    lib.seedPages = true;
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

  /** The performance notebook needs the core; the stub gives an empty notebook of that name. */
  seedPerfNotebook(pages: number): NotebookSummary {
    const found = this.listNotebooks().find((n: NotebookSummary) => n.title === 'Performance notebook');
    return found !== undefined ? found : this.createNotebook('Performance notebook');
  }

  createNotebook(title: string): NotebookSummary {
    const item = this.createNotebookIn('', title);
    return { id: item.notebookId ?? '', title: item.name, kind: 'ink', modifiedMs: item.modifiedMs };
  }

  movePages(from: string, pageIds: string[], to: string): string[] {
    const source = this.books.find((b: StubNotebook) => b.id() === from);
    const target = this.books.find((b: StubNotebook) => b.id() === to);
    if (source === undefined || target === undefined || from === to) {
      throw new Error(`cannot move to ${to}`);
    }
    const copies: string[] = [];
    for (const id of pageIds) {
      copies.push(source.copyPageTo(id, target));
      source.deletePage(id);
    }
    return copies;
  }

  undoMovePages(from: string, pageIds: string[], to: string, copies: string[]): void {
    const source = this.books.find((b: StubNotebook) => b.id() === from);
    const target = this.books.find((b: StubNotebook) => b.id() === to);
    if (source === undefined || target === undefined) {
      return;
    }
    for (const id of pageIds) {
      source.restorePage(id);
    }
    target.removePagesForGood(copies);
  }

  openNotebook(id: string): InkNotebook {
    const book = this.books.find((b: StubNotebook) => b.id() === id);
    if (book === undefined) {
      throw new Error(`no notebook ${id}`);
    }
    // An encrypted notebook needs the library unlocked, like a note.
    const node = this.tree.under('').find((n: StubNode) => n.kind === 'notebook' && n.notebookId === id);
    if (node !== undefined) {
      this.vault.opening(node);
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

  // M9: looks and pins; each change is a Tree change, like in the core.

  setFolderColor(path: string, color: string | null): LibraryItem {
    return this.treeChanged(this.looks.setFolderColor(path, color));
  }

  setFolderSymbol(path: string, symbol: string | null): LibraryItem {
    return this.treeChanged(this.looks.setFolderSymbol(path, symbol));
  }

  setPinned(path: string, pinned: boolean): LibraryItem {
    return this.treeChanged(this.looks.setPinned(path, pinned));
  }

  pinnedItems(): LibraryItem[] {
    return this.looks.pinnedItems();
  }

  setNotebookCover(path: string, cover: string | null): LibraryItem {
    return this.treeChanged(this.looks.setNotebookCover(path, cover));
  }

  setNotebookCoverImage(path: string, bytes: Uint8Array, ext: string): LibraryItem {
    return this.treeChanged(this.looks.setNotebookCoverImage(path, bytes, ext));
  }

  notebookCover(path: string, widthPx: number): Uint8Array | null {
    return this.looks.notebookCover(path, widthPx);
  }

  private treeChanged(item: LibraryItem): LibraryItem {
    this.notify('tree');
    return item;
  }

  createFolder(parent: string, name: string): LibraryItem {
    const node = this.tree.add(new StubNode(this.tree.newPath(parent, name), 'folder'));
    return this.tree.toItem(node);
  }

  createNote(parent: string, title: string): LibraryItem {
    const encrypt = this.vault.encryptsNewNote(parent);
    const node = this.tree.add(new StubNode(this.tree.newPath(parent, `${title.trim()}.md`), 'note'));
    node.encrypted = encrypt;
    return this.tree.toItem(node);
  }

  createNotebookIn(parent: string, title: string): LibraryItem {
    const encrypt = this.vault.encryptsNewNote(parent);
    const book = new StubNotebook(newId('n'), title, this.seedPages);
    this.books.push(book);
    const node = new StubNode(this.tree.newPath(parent, `${title.trim()}.ink`), 'notebook');
    node.notebookId = book.id();
    node.title = title;
    node.encrypted = encrypt;
    return this.tree.toItem(this.tree.add(node));
  }

  renameItem(path: string, newName: string): LibraryItem {
    const item = this.tree.rename(path, newName);
    const book = this.books.find((b: StubNotebook) => b.id() === item.notebookId);
    book?.setTitle(item.name);
    return item;
  }

  /** The stub keeps no links, so both choices rename alike. */
  renameItemWith(path: string, newName: string, updateLinks: boolean): LibraryItem {
    return this.renameItem(path, newName);
  }

  moveItem(path: string, newParent: string): LibraryItem {
    return this.tree.move(path, newParent);
  }

  /** The stub has no sample files to adopt; Settings offers this only with the core. */
  addSampleNotebook(parent: string, sampleJson: string): LibraryItem {
    throw new Error('The Welcome notebook needs the core');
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

  // M8: export and import need the core; the app hides them with the stub.
  exportItem(path: string, format: ExportFormat, destDir: string, dpi: number, withHistory: boolean): string[] {
    throw new Error('Export needs the core');
  }

  exportEncrypted(path: string, destDir: string, withHistory: boolean, passphrase: string): string[] {
    throw new Error('Export needs the core');
  }

  importArchive(zipPath: string, parent: string): ImportReport {
    throw new Error('Import needs the core');
  }

  importFolder(sourcePath: string, parent: string): ImportReport {
    throw new Error('Import needs the core');
  }

  importAppExport(path: string, parent: string): ImportReport {
    throw new Error('Import needs the core');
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
    this.vault.opening(node);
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

  // M9: the local graph (MD-22)

  localGraph(path: string, options: GraphOptions): LocalGraph {
    return stubLocalGraph(this, path, options);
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

  /** The stub has no notebook importer; the app copies the file instead. */
  importNotebook(sourcePath: string, parent: string): NotebookImport {
    throw new Error('Importing notebooks needs the native core');
  }

  /** ORG-19: the stub has no notebook importer either way. */
  importNotebookWith(sourcePath: string, parent: string, options: ImportOptions): NotebookImport {
    throw new Error('Importing notebooks needs the native core');
  }

  /** ORG-19: without the core a PDF export comes in as it is, ink and all. */
  importPdfExport(sourcePath: string, parent: string, options: ImportOptions): NotebookImport {
    throw new Error('Recovering ink from a PDF needs the native core');
  }

  importAppExportWith(path: string, parent: string, options: ImportOptions): ImportReport {
    return this.importAppExport(path, parent);
  }

  importBackup(path: string, parent: string, options: ImportOptions): ImportReport {
    throw new Error('Importing a backup needs the native core');
  }

  /** The stub reads OneNote through StubOneNote in ImportOptions.ets, not here. */
  importOnenote(handle: string, ids: string[], parent: string, options: ImportOptions): Promise<ImportReport> {
    return Promise.reject(new Error('Reading OneNote needs the native core'));
  }

  /** The stub has no Office conversion; the app copies the file instead. */
  importOffice(path: string, parent: string): LibraryItem {
    throw new Error('Converting Office files needs the native core');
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
    // Over the LAN only the QR code works, as in the core.
    const words = this.syncServer.length > 0 ? stubWords() : [];
    StubPairingWords.latest = words;
    this.requestTimer = setTimeout(() => {
      this.requestTimer = -1;
      this.simulatePairingRequest('Galaxy Tab S9', 'android');
    }, STUB_REQUEST_AFTER_MS);
    return {
      qrPayload: `inkstead://pair?v=1&s=${encodeURIComponent(this.syncServer)}&p=${code.replace(/-/g, '')}`,
      code: code,
      words: words,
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

  // M8: a library in a cloud folder. The stub keeps everything in memory, so a folder
  // library is never waiting for anything.

  /** Set by the app when the stub stands in for a library in a folder (Settings › Library location). */
  inCloudFolder: boolean = false;

  isCloudFolder(): boolean {
    return this.inCloudFolder;
  }

  rescan(): CloudFolderStatus {
    return this.cloudFolderStatus();
  }

  cloudFolderStatus(): CloudFolderStatus {
    const s: CloudFolderStatus = { notLocal: [], waiting: [] };
    return s;
  }

  /** The stub has no cloud folder: it knows only itself. */
  setCloudDeviceInfo(name: string, platform: string): void {
    this.cloudDeviceName = name;
    this.cloudDevicePlatform = platform;
  }

  cloudFolderDevices(): CloudDevice[] {
    const me: CloudDevice = {
      id: 'd-stub', name: this.cloudDeviceName, platform: this.cloudDevicePlatform, lastWriteMs: Date.now(),
      thisDevice: true
    };
    return [me];
  }

  // M8: WebDAV and Nextcloud backups. Errors carry the core's "sync: " prefix, as the core's do.
  // The password "wrong" is refused, so the error text can be tried out.

  backupSettings(): BackupSettings {
    const s: BackupSettings = {
      url: this.backup.url,
      user: this.backup.user,
      schedule: this.backup.schedule,
      lastBackupMs: this.backup.lastBackupMs,
      lastError: this.backup.lastError,
      encrypt: this.backup.encrypt,
      folder: this.backup.folder ?? '',
      folderLabel: this.backup.folderLabel ?? '',
      folderDirect: this.backup.folderDirect === true
    };
    return s;
  }

  /** SYN-19: backups to a folder; the stub makes no files, a path with "readonly" in it is refused. */
  setBackupFolder(folder: string, label: string): BackupSettings {
    const path = folder.trim();
    if (path.length === 0) {
      throw new Error('invalid argument: no backup folder is chosen');
    }
    if (path.indexOf('readonly') >= 0) {
      throw new Error("sync: Inkstead can't write to this folder (Permission denied). Choose another one.");
    }
    if (this.backup.folder !== path || this.backup.url.length > 0) {
      this.backup.lastBackupMs = 0;
      this.backup.lastError = '';
    }
    this.backup.url = '';
    this.backup.user = '';
    this.backup.folder = path;
    this.backup.folderLabel = label.trim();
    this.backup.folderDirect = true;
    return this.backupSettings();
  }

  /** SYN-19: folder sync over WebDAV; the password "wrong" is refused. */
  enableWebdavSync(url: string, user: string, password: string, deviceName: string,
    platform: string): Promise<SyncStatus> {
    if (url.trim().length === 0 || user.trim().length === 0) {
      return Promise.reject(new Error('invalid argument: the user name is empty'));
    }
    if (password.length === 0 || password === 'wrong') {
      return Promise.reject(new Error('sync: The server refused the user name or app password.'));
    }
    this.webdavUrl = url.trim();
    this.webdavUser = user.trim();
    this.cloud = 'webdav';
    if (!this.syncOn) {
      this.enableSync('', deviceName, platform);
    }
    this.syncedAt = Date.now();
    this.notify('status');
    return Promise.resolve(this.syncStatus());
  }

  webdavSyncAccount(): WebDavAccount | null {
    if (this.cloud !== 'webdav') {
      return null;
    }
    const a: WebDavAccount = { url: this.webdavUrl, user: this.webdavUser };
    return a;
  }

  connectWebdav(url: string, user: string, password: string): Promise<BackupSettings> {
    const address = url.trim();
    if (address.length === 0 || user.trim().length === 0) {
      return Promise.reject(new Error('sync: enter the server address and the user name'));
    }
    if (password.length === 0 || password === 'wrong') {
      return Promise.reject(new Error('sync: the server refused the user name or password (401)'));
    }
    const withScheme = /^[a-z][a-z0-9+.-]*:\/\//i.test(address) ? address : `https://${address}`;
    this.backup.url = withScheme.endsWith('/') ? withScheme : `${withScheme}/`;
    this.backup.user = user.trim();
    this.backup.lastError = '';
    return Promise.resolve(this.backupSettings());
  }

  disconnectWebdav(): void {
    this.backup = {
      url: '', user: '', schedule: 'daily', lastBackupMs: 0, lastError: '', encrypt: false,
      folder: '', folderLabel: '', folderDirect: false
    };
    this.backupFailedMs = 0;
  }

  setBackupSchedule(schedule: BackupSchedule): void {
    this.backup.schedule = schedule;
  }

  setBackupEncryption(on: boolean): void {
    if (!this.hasBackupPlace()) {
      throw new Error('invalid argument: no backup server is set up');
    }
    if (on && !this.vault.status().setUp) {
      throw new Error('invalid argument: choose a password for encrypted notes first');
    }
    this.backup.encrypt = on;
  }

  private hasBackupPlace(): boolean {
    return this.backup.url.length > 0 || (this.backup.folder ?? '').length > 0;
  }

  backupDue(): boolean {
    if (!this.hasBackupPlace() || `${this.backup.schedule}` === 'off') {
      return false;
    }
    const hour = 3600 * 1000;
    const now = Date.now();
    if (this.backupFailedMs > 0 && now - this.backupFailedMs < hour) {
      return false;
    }
    const every = `${this.backup.schedule}` === 'weekly' ? 7 * 24 * hour : 24 * hour;
    return now - this.backup.lastBackupMs >= every - hour;
  }

  backUpNow(password: string): Promise<BackupEntry> {
    if (!this.hasBackupPlace()) {
      return Promise.reject(new Error('sync: no backup server is set up'));
    }
    if (this.backup.url.length > 0 && (password.length === 0 || password === 'wrong')) {
      this.backup.lastError = 'the server refused the user name or password (401)';
      this.backupFailedMs = Date.now();
      return Promise.reject(new Error(`sync: ${this.backup.lastError}`));
    }
    return new Promise<BackupEntry>((resolve: (entry: BackupEntry) => void) => {
      setTimeout(() => {
        const now = Date.now();
        const stamp = new Date(now).toISOString().substring(0, 16).replace(':', '');
        const encrypted = this.backup.encrypt;
        const entry: BackupEntry = {
          name: `Inkstead-${this.name()}-${stamp}.zip${encrypted ? '.age' : ''}`, library: this.name(),
          size: 245760 + this.backups.length * 4096, createdMs: now, encrypted: encrypted
        };
        this.backups = [entry].concat(this.backups.filter((b: BackupEntry) => b.name !== entry.name));
        this.backup.lastBackupMs = now;
        this.backup.lastError = '';
        this.backupFailedMs = 0;
        resolve(entry);
      }, 400);
    });
  }

  listBackups(password: string): Promise<BackupEntry[]> {
    if (!this.hasBackupPlace()) {
      return Promise.reject(new Error('sync: no backup server is set up'));
    }
    if (this.backup.url.length > 0 && (password.length === 0 || password === 'wrong')) {
      return Promise.reject(new Error('sync: the server refused the user name or password (401)'));
    }
    return Promise.resolve(this.backups.slice());
  }

  // M8: per-file encryption (SYN-23). The slow calls resolve after a short wait, like scrypt.

  encryptionStatus(): EncryptionStatus {
    return this.vault.status();
  }

  setUpEncryption(password: string, recoveryCode: boolean): Promise<string | null> {
    return this.vault.setUpEncryption(password, recoveryCode);
  }

  unlockEncryption(password: string): Promise<void> {
    return this.vault.unlock(password);
  }

  unlockEncryptionWithKey(key: string): Promise<void> {
    return this.vault.unlockWithKey(key);
  }

  encryptionKey(): string {
    return this.vault.encryptionKey();
  }

  recoverEncryption(code: string, newPassword: string): Promise<void> {
    return this.vault.recover(code, newPassword);
  }

  changeEncryptionPassword(oldPassword: string, newPassword: string): Promise<void> {
    return this.vault.changePassword(oldPassword, newPassword);
  }

  newEncryptionRecoveryCode(): Promise<string> {
    return this.vault.newRecoveryCode();
  }

  removeEncryptionRecoveryCode(): void {
    this.vault.removeRecoveryCode();
  }

  setEncryptionAutoLock(minutes: number): void {
    this.vault.setAutoLock(minutes);
  }

  lockEncryption(): void {
    this.vault.lock();
  }

  lockEncryptionIfIdle(inBackground: boolean): boolean {
    return this.vault.lockIfIdle(inBackground);
  }

  isEncrypted(path: string): boolean {
    return this.vault.isEncrypted(path);
  }

  encryptItem(path: string): Promise<LibraryItem> {
    return this.vault.encrypt(path).then((item: LibraryItem) => {
      this.notify('tree');
      return item;
    });
  }

  decryptItem(path: string): Promise<LibraryItem> {
    return this.vault.decrypt(path).then((item: LibraryItem) => {
      this.notify('tree');
      return item;
    });
  }

  // M9: locked notebooks (PAG-25).

  notebookAccess(path: string): 'open' | 'authenticate' | 'unlock' {
    return this.vault.access(path);
  }

  grantNotebook(path: string): void {
    this.vault.grant(path);
  }

  lockNotebook(path: string): Promise<LibraryItem> {
    return this.vault.lockNotebook(path).then((item: LibraryItem) => {
      this.notify('tree');
      return item;
    });
  }

  removeNotebookLock(path: string): Promise<LibraryItem> {
    return this.vault.removeLock(path).then((item: LibraryItem) => {
      this.notify('tree');
      return item;
    });
  }

  lockNotebooks(): void {
    this.vault.lockAll();
    this.notify('tree');
  }

  setShowLockedTitles(show: boolean): void {
    this.vault.setShowTitles(show);
    this.notify('tree');
  }

  // --- M4 ---
  // Links, whiteboards, stickers, planners and handwriting blocks: the InkLibrary calls of the M4
  // block of index.d.ts.

  resolveInkLink(target: string, fromPath: string): LinkTarget {
    const t = target.replace(/^\[\[/, '').replace(/\]\]$/, '').trim();
    if (/^[a-z][a-z0-9+.-]*:\/\//i.test(t)) {
      return { kind: 'web', path: '', url: t };
    }
    const hash = t.indexOf('#');
    const file = hash >= 0 ? t.substring(0, hash) : t;
    const fragment = hash >= 0 ? t.substring(hash + 1) : '';
    const path = this.tree.resolveLink(file, fromPath);
    if (path === undefined || path === null) {
      return { kind: 'missing', path: file };
    }
    if (path.endsWith('.ink')) {
      return { kind: 'page', path: path, pageId: fragment.startsWith('p-') ? fragment : undefined };
    }
    if (path.endsWith('.md')) {
      return { kind: 'note', path: path, heading: fragment.length > 0 ? fragment : undefined };
    }
    const page = /^page=(\d+)$/.exec(fragment);
    return { kind: 'document', path: path, page: page === null ? undefined : parseInt(page[1], 10) };
  }

  pageBacklinks(notebookPath: string, pageId: string): LinkRef[] {
    return [];
  }

  createWhiteboard(parent: string, title: string): LibraryItem {
    const item = this.createNotebookIn(parent, title);
    this.books.find((b: StubNotebook) => b.id() === item.notebookId)?.makeWhiteboard();
    return item;
  }

  stickerPacks(): StickerPack[] {
    return this.packs.slice();
  }

  stickers(packId: string, query: string, lang: string): Sticker[] {
    const q = query.trim().toLowerCase();
    const all = STUB_STICKERS.filter((s: string[]) => packId.length === 0 || s[0] === packId);
    return all.filter((s: string[]) => q.length === 0 || s[2].indexOf(q) >= 0 || s[3].indexOf(q) >= 0)
      .map((s: string[]): Sticker => {
        return { id: s[1], name: s[2], keywords: s[3].split(' '), kind: 'svg', path: '' };
      });
  }

  setPackHidden(id: string, hidden: boolean): void {
    this.packs = this.packs.map((p: StickerPack): StickerPack => {
      return p.id === id ? { id: p.id, name: p.name, builtin: p.builtin, hidden: hidden } : p;
    });
  }

  exportPack(id: string, dest: string): void {
    throw new Error('Exporting sticker packs needs the Inkstead core.');
  }

  importPack(zip: string): StickerPack {
    throw new Error('Importing sticker packs needs the Inkstead core.');
  }

  stickerFromSelection(notebookId: string, pageId: string, sel: Selection, name: string, packId: string): Sticker {
    return this.customSticker(name, packId, 'inkj');
  }

  stickerFromImage(png: CoreBytes, name: string, packId: string): Sticker {
    return this.customSticker(name, packId, 'png');
  }

  createPlanner(parent: string, spec: PlannerSpec): LibraryItem {
    const item = this.createNotebookIn(parent, spec.title);
    const book = this.books.find((b: StubNotebook) => b.id() === item.notebookId);
    const dates: string[] = [];
    const year = spec.from.substring(0, 4);
    if (spec.pages.indexOf('year') >= 0) {
      dates.push(year);
    }
    if (spec.pages.indexOf('month') >= 0) {
      let y = parseInt(year, 10);
      let m = parseInt(spec.from.substring(5, 7), 10);
      const endY = parseInt(spec.to.substring(0, 4), 10);
      const endM = parseInt(spec.to.substring(5, 7), 10);
      while (y < endY || (y === endY && m <= endM)) {
        dates.push(`${y}-${m.toString().padStart(2, '0')}`);
        m++;
        if (m > 12) {
          m = 1;
          y++;
        }
      }
    }
    book?.setPlannerPages(dates.length > 0 ? dates : [year], 'blank');
    return item;
  }

  createInkBlock(notePath: string, width: number, height: number, background: string): InkBlockInfo {
    const slash = notePath.lastIndexOf('/');
    const folder = slash >= 0 ? notePath.substring(0, slash + 1) : '';
    const stem = notePath.substring(slash + 1).replace(/\.md$/i, '');
    const tag = Math.random().toString(36).substring(2, 8).padEnd(6, '0');
    const base = `${folder}_ink/${stem}-${tag}`;
    const book = new StubNotebook(newId('b'), stem);
    book.setFirstPageSize(width, height);
    book.setTemplate(book.pages()[0].id, background);
    this.blocks.set(`${base}.inkj`, book);
    return {
      svgPath: `${base}.svg`,
      inkjPath: `${base}.inkj`,
      embed: `![[${stem}-${tag}.svg]]`,
      width: width,
      height: height
    };
  }

  openInkBlock(inkjPath: string): InkPage {
    let book = this.blocks.get(inkjPath);
    if (book === undefined) {
      book = new StubNotebook(newId('b'), 'Block');
      book.setFirstPageSize(600, 300);
      this.blocks.set(inkjPath, book);
    }
    return book.openPage(book.pages()[0].id);
  }

  setInkBlockSize(inkjPath: string, width: number, height: number): void {
    this.blocks.get(inkjPath)?.setFirstPageSize(width, height);
  }

  /** A sticker's vector art; the stub draws a rounded square with its name. */
  stickerArt(packId: string, stickerId: string, size: number): TemplateArt {
    const r = size / 2;
    const outline: number[] = [];
    for (let i = 0; i < 24; i++) {
      const a = (i / 24) * Math.PI * 2;
      outline.push(r + Math.cos(a) * r * 0.9, r + Math.sin(a) * r * 0.9);
    }
    return {
      paths: [{ outline: outline, color: '#F2B705FF', fill: true }], // ink-content: stub core sample data (the real core gives it)
      texts: [{ x: r, y: r, size: size / 6, text: stickerId, weight: 600, align: 'center', rtl: false }],
      hotspots: [],
      slots: []
    };
  }

  private customSticker(name: string, packId: string, kind: string): Sticker {
    const id = newId('k');
    if (this.packs.find((p: StickerPack) => p.id === packId) === undefined) {
      this.packs.push({ id: packId, name: packId, builtin: false, hidden: false });
    }
    STUB_STICKERS.push([packId, id, name.toLowerCase(), '']);
    return { id: id, name: name, keywords: [], kind: kind, path: '' };
  }

  // --- end M4 ---

  private notify(kind: ChangeKind): void {
    this.notifyPath(kind, null);
  }

  private notifyPath(kind: ChangeKind, path: string | null): void {
    const observer = this.observer;
    if (observer === null) {
      return;
    }
    const change: LibraryChange = { kind: kind, path: path };
    observer(change);
  }

  /** A note still called `untitled` (or `untitled (2)`) takes its first heading as its name. */
  titleFromHeading(path: string, untitled: string): LibraryItem | null {
    if (!this.tree.has(path) || this.tree.get(path).kind !== 'note') {
      return null;
    }
    const stem = baseName(path).replace(/\.md$/i, '');
    const heading = firstHeading(this.tree.get(path).text);
    if (!isUntitled(stem, untitled) || heading === undefined || isUntitled(heading, untitled)) {
      return null;
    }
    return this.renameItem(path, heading.replace(/[\\/:*?"<>|]/g, '-'));
  }

  // --- M6 ---
  // The knowledge calls, declared on InkLibrary by the M6 block of index.d.ts. The app reaches
  // them through knowledge/KnowledgeCore.ets, which uses StubKnowledge for the stub directly;
  // these forward to the same object so the stub stays a complete InkLibrary.

  private m6Stub: StubKnowledge | undefined = undefined;

  // M8: version history (ORG-12), in memory.
  private historyStub: StubHistory | undefined = undefined;

  private history(): StubHistory {
    if (this.historyStub === undefined) {
      this.historyStub = new StubHistory((path: string): InkNote => this.openNote(path), () => Date.now());
    }
    return this.historyStub as StubHistory;
  }

  noteVersions(path: string): NoteVersion[] {
    return this.history().noteVersions(path);
  }

  versionText(path: string, version: string): string {
    return this.history().versionText(path, version);
  }

  versionChanges(path: string, version: string): DiffSpan[] {
    return this.history().versionChanges(path, version);
  }

  restoreVersion(path: string, version: string): void {
    this.history().restoreVersion(path, version);
  }

  nameVersion(path: string, version: string, name: string): void {
    this.history().nameVersion(path, version, name);
  }

  checkpointNote(path: string): boolean {
    return this.history().checkpointNote(path);
  }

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

  // Audio (M5): the stub does not record, so the calls no-op or report no active recording.

  startRecording(notebookId: string, title: string, bitrate: number, pageId: string | null): RecordingStart {
    throw new Error('This build of the core cannot record audio.');
  }

  pauseRecording(): RecordingStatus {
    throw new Error('No recording is running.');
  }

  resumeRecording(): RecordingStatus {
    throw new Error('No recording is running.');
  }

  recordingStatus(): RecordingStatus | null {
    return null;
  }

  markRecording(label: string): number {
    return 0;
  }

  labelRecordingMark(atMs: number, label: string): void {
  }

  recordingPage(pageId: string): number {
    return 0;
  }

  interruptRecording(reason: string): RecordingStatus {
    throw new Error('No recording is running.');
  }

  recordingRouteChange(to: string): number {
    return 0;
  }

  nextRecordingChunk(): string {
    return '';
  }

  stopRecording(): RecordingInfo {
    throw new Error('No recording is running.');
  }

  cancelRecording(): void {
  }

  repairRecordings(): RepairedRecording[] {
    return [];
  }

  audioStamp(notebookId: string, durationMs: number): AudioStamp | null {
    return null;
  }

  startWriteAlong(notebookId: string, rec: string, positionMs: number): void {
  }

  updateWriteAlong(positionMs: number, playing: boolean, rate: number): void {
  }

  stopWriteAlong(): void {
  }

  deleteRecording(notebookId: string, rec: string, removeTimestamps: boolean): TrashEntry {
    throw new Error('Recording not found.');
  }

  // AUD-26: "Save as recording" keeps the spoken version like an imported file.
  importSpokenRecording(notebookId: string, path: string, title: string): RecordingInfo {
    return this.importRecording(notebookId, path, title);
  }

  saveSpokenForNote(notePath: string, path: string): string {
    throw new Error('This build of the core keeps no spoken versions.');
  }

  private listenLangs: ListenLang[] = [];

  listenSettings(): ListenLang[] {
    return this.listenLangs.slice();
  }

  setListenSettings(langs: ListenLang[]): void {
    this.listenLangs = langs.slice();
  }

  importRecording(notebookId: string, path: string, title: string): RecordingInfo {
    throw new Error('This build of the core cannot import audio.');
  }

  audioUsage(): AudioUsage[] {
    return [];
  }

  playbackPosition(rec: string): number | null {
    return null;
  }

  setPlaybackPosition(rec: string, atMs: number): void {
  }

  // Speech (M5): typed voice notes in memory; recording and transcription need the core.

  private speechStub: StubSpeech = new StubSpeech();

  voiceInbox(): string {
    return this.speechStub.voiceInbox();
  }

  voiceConversations(): VoiceConversation[] {
    return this.speechStub.voiceConversations();
  }

  createVoiceConversation(title: string): VoiceConversation {
    return this.speechStub.createVoiceConversation(title);
  }

  voiceMessages(conversation: string): VoiceMessage[] {
    return this.speechStub.voiceMessages(conversation);
  }

  startVoiceNote(conversation: string): VoiceNoteStart {
    return this.speechStub.startVoiceNote(conversation);
  }

  finishVoiceNote(): VoiceMessage | null {
    return null;
  }

  cancelVoiceNote(): void {
  }

  voiceNoteRecording(): boolean {
    return false;
  }

  repairVoiceNotes(): VoiceMessage[] {
    return [];
  }

  addVoiceText(conversation: string, text: string): VoiceMessage {
    return this.speechStub.addVoiceText(conversation, text);
  }

  addVoicePhoto(conversation: string, sourcePath: string, caption: string): VoiceMessage {
    return this.speechStub.addVoicePhoto(conversation, sourcePath, caption);
  }

  editVoiceMessage(conversation: string, id: string, text: string): VoiceMessage {
    return this.speechStub.editVoiceMessage(conversation, id, text);
  }

  deleteVoiceMessage(conversation: string, id: string): void {
    this.speechStub.deleteVoiceMessage(conversation, id);
  }

  moveVoiceMessage(conversation: string, id: string, notePath: string | null, newTitle: string): string {
    return this.speechStub.moveVoiceMessage(conversation, id, notePath, newTitle);
  }

  transcript(audioPath: string, pauseMs: number): TranscriptInfo | null {
    return null;
  }

  editTranscriptCue(audioPath: string, cue: number, text: string, pauseMs: number): TranscriptInfo {
    return this.speechStub.noTranscript();
  }

  renameTranscriptSpeaker(audioPath: string, key: string, name: string, pauseMs: number): TranscriptInfo {
    return this.speechStub.noTranscript();
  }

  assignTranscriptSpeaker(audioPath: string, cue: number, key: string, pauseMs: number): TranscriptInfo {
    return this.speechStub.noTranscript();
  }

  searchTranscript(audioPath: string, query: string): TranscriptMatch[] {
    return this.speechStub.searchTranscript(audioPath, query);
  }

  exportTranscript(audioPath: string, format: TranscriptFormat, pauseMs: number): string {
    return this.speechStub.exportTranscript(audioPath, format, pauseMs);
  }

  deleteTranscript(audioPath: string): void {
  }

  queueTranscription(audioPath: string, options: SpeechJobOptions, user: boolean): SpeechJob {
    return this.speechStub.queueTranscription(audioPath, options, user);
  }

  speechJobs(): SpeechJob[] {
    return [];
  }

  speechJobFor(audioPath: string): SpeechJob | null {
    return null;
  }

  nextSpeechJob(): SpeechJob | null {
    return null;
  }

  speechJobInput(id: string): SpeechJobInput {
    return this.speechStub.speechJobInput(id);
  }

  runSpeechJob(id: string): Promise<SpeechJob> {
    return this.speechStub.runSpeechJob(id);
  }

  pauseSpeechJobs(): void {
  }

  resumeSpeechJobs(): void {
  }

  speechJobsPaused(): boolean {
    return false;
  }

  cancelSpeechJob(id: string): void {
  }

  speechModels(ramMb: number): SpeechModel[] {
    return this.speechStub.speechModels(ramMb);
  }

  refreshSpeechManifest(baseUrl: string | null): Promise<number> {
    return this.speechStub.refreshSpeechManifest(baseUrl);
  }

  setSpeechManifest(json: string, signature: string): number {
    throw new Error('The model list needs the Inkstead core.');
  }

  downloadSpeechModel(id: string, ramMb: number, baseUrl: string | null): Promise<number> {
    return this.speechStub.downloadSpeechModel(id, ramMb, baseUrl);
  }

  installSpeechModel(id: string, path: string): void {
    throw new Error('Installing models needs the Inkstead core.');
  }

  speechModelDownload(id: string): ModelDownload | null {
    return this.speechStub.speechModelDownload(id);
  }

  stopSpeechModelDownload(id: string): void {
  }

  deleteSpeechModel(id: string): void {
  }

  speechModelsDir(): string {
    return '';
  }

  speakerModels(): SpeakerModel[] {
    return [];
  }

  downloadSpeakerModel(id: string, baseUrl: string | null): Promise<number> {
    return Promise.reject(new Error('Speaker models need the Inkstead core.'));
  }

  deleteSpeakerModel(id: string): void {
  }

  speakerLabelsAvailable(): boolean {
    return false;
  }

  mathModels(): MathModelInfo[] {
    return [];
  }

  downloadMathModel(id: string, baseUrl: string | null): Promise<number> {
    return Promise.reject(new Error('Math models need the Inkstead core.'));
  }

  deleteMathModel(id: string): void {
  }

  mathModelInstalled(): boolean {
    return false;
  }

  startLiveTranscript(lang: string, rate: number): string {
    throw new Error('The live transcript needs the Inkstead core.');
  }

  pushLiveAudio(pcm: Uint8Array, rate: number): void {
  }

  stepLiveTranscript(): Promise<LiveTranscript | null> {
    return Promise.resolve(null);
  }

  liveTranscript(): LiveTranscript | null {
    return null;
  }

  setLiveLowPower(low: boolean): void {
  }

  stopLiveTranscript(): LiveTranscript | null {
    return null;
  }

  // M8: real-time collaboration (docs/collaboration.md), see StubCollab.ets.

  isShared(): boolean {
    return this.collab.isShared();
  }

  displayName(): string {
    return this.collab.displayName();
  }

  setDisplayName(name: string): void {
    this.collab.setDisplayName(name);
  }

  members(): Member[] {
    return this.collab.members();
  }

  myRole(): MemberRole | null {
    return this.collab.myRole();
  }

  refreshMembers(): Promise<void> {
    return this.collab.refreshMembers();
  }

  createInvite(role: MemberRole, confirm: boolean, validHours: number, maxUses: number): Promise<Invite> {
    return this.collab.createInvite(role, confirm, validHours, maxUses);
  }

  invites(): Promise<Invite[]> {
    return this.collab.invites();
  }

  revokeInvite(id: string): Promise<void> {
    return this.collab.revokeInvite(id);
  }

  joinRequests(): JoinRequest[] {
    return this.collab.joinRequests();
  }

  checkJoinRequests(): Promise<void> {
    return this.collab.checkJoinRequests();
  }

  answerJoinRequest(id: string, accept: boolean): Promise<void> {
    return this.collab.answerJoinRequest(id, accept);
  }

  setMemberRole(personId: string, role: MemberRole): Promise<void> {
    return this.collab.setMemberRole(personId, role);
  }

  removeMember(personId: string): Promise<void> {
    return this.collab.removeMember(personId);
  }

  /** The item goes to the trash here; the new library is a sample one with sync on. */
  shareItem(path: string, targetDir: string, personName: string): Promise<InkLibrary> {
    return new Promise<InkLibrary>((resolve: (lib: InkLibrary) => void, reject: (reason: Error) => void) => {
      setTimeout(() => {
        try {
          this.trashItem(path);
          const lib = StubLibrary.withSamples();
          lib.enableSync(this.syncServer.length > 0 ? this.syncServer : 'https://sync.example.com',
            this.syncDeviceName, this.syncPlatform);
          lib.setDisplayName(personName);
          resolve(lib);
        } catch (e) {
          reject(e as Error);
        }
      }, 300);
    });
  }

  presenceView(item: string | null, page: string | null): void {
    // Nobody else is here to see it.
  }

  presenceCursor(cursor: CursorRange | null): void {
  }

  presencePointer(point: PagePoint | null, tool: string | null): void {
  }

  presenceStrokeBegin(color: number, width: number): void {
  }

  presenceStrokePoints(points: number[]): void {
  }

  presenceStrokeEnd(): void {
  }

  presenceLeave(): void {
  }

  setPresenceVisible(visible: boolean): void {
    this.collab.setPresenceVisible(visible);
  }

  peers(): Peer[] {
    return this.collab.peers();
  }

  // M7 study: a sample deck in memory (study/StubStudy.ets).

  private studyStub: StubStudy = new StubStudy();

  cardMarks(path: string): CardMark[] {
    return this.studyStub.cardMarks(path);
  }

  cardYamlError(path: string): boolean {
    return this.studyStub.cardYamlError(path);
  }

  cardSyntax(): CardSyntax {
    return this.studyStub.cardSyntax();
  }

  writesSrComments(): boolean {
    return this.studyStub.writesSrComments();
  }

  studyOverview(nowMs: number): StudyOverview {
    return this.studyStub.studyOverview(nowMs);
  }

  studyQueue(deck: string, extraNew: number, nowMs: number): StudyQueue {
    return this.studyStub.studyQueue(deck, extraNew, nowMs);
  }

  studyPractice(deck: string, count: number, nowMs: number): StudyCard[] {
    return this.studyStub.studyPractice(deck, count, nowMs);
  }

  studyPreview(card: string, nowMs: number): RatingPreview[] {
    return this.studyStub.studyPreview(card, nowMs);
  }

  studyCardState(card: string, nowMs: number): CardStateInfo {
    return this.studyStub.studyCardState(card, nowMs);
  }

  studyRate(card: string, rating: number, ms: number, nowMs: number): CardStateInfo {
    return this.studyStub.studyRate(card, rating, ms, nowMs);
  }

  studyUndo(nowMs: number): string | null {
    return this.studyStub.studyUndo(nowMs);
  }

  studySuspend(card: string, suspend: boolean, nowMs: number): void {
    this.studyStub.studySuspend(card, suspend, nowMs);
  }

  studyStar(card: string, starred: boolean, nowMs: number): void {
    this.studyStub.studyStar(card, starred, nowMs);
  }

  studyBury(card: string, nowMs: number): void {
    this.studyStub.studyBury(card, nowMs);
  }

  studyReset(card: string, nowMs: number): void {
    this.studyStub.studyReset(card, nowMs);
  }

  studySpreadBacklog(deck: string, days: number, nowMs: number): number {
    return this.studyStub.studySpreadBacklog(deck, days, nowMs);
  }

  studySummary(deck: string, sinceMs: number): StudySummary {
    return this.studyStub.studySummary(deck, sinceMs);
  }

  studyStats(deck: string, days: number, nowMs: number): StudyStats {
    return this.studyStub.studyStats(deck, days, nowMs);
  }

  studyPresets(): StudyPreset[] {
    return this.studyStub.studyPresets();
  }

  setStudyPreset(preset: StudyPreset): void {
    this.studyStub.setStudyPreset(preset);
  }

  removeStudyPreset(name: string): void {
    this.studyStub.removeStudyPreset(name);
  }

  studyTrainingDue(preset: string, nowMs: number): boolean {
    return this.studyStub.studyTrainingDue(preset, nowMs);
  }

  studyTrain(preset: string, nowMs: number): TrainReport {
    return this.studyStub.studyTrain(preset, nowMs);
  }

  studyResetParameters(preset: string): void {
    this.studyStub.studyResetParameters(preset);
  }

  makeInkCard(card: NewInkCard, questionPng: Uint8Array | null, answerPng: Uint8Array | null): MadeCard {
    return this.studyStub.makeInkCard(card, questionPng, answerPng);
  }

  removeCard(deckFile: string, block: string): boolean {
    return this.studyStub.removeCard(deckFile, block);
  }

  defaultDeckFile(notebook: string): string {
    return this.studyStub.defaultDeckFile(notebook);
  }

  updateInkCard(deckFile: string, block: string): void {
    this.studyStub.updateInkCard(deckFile, block);
  }

  pageCardMarks(notebook: string, page: string): PageCardMark[] {
    return this.studyStub.pageCardMarks(notebook, page);
  }

  cornellCards(notebook: string, page: string, cue: number, summary: number): CornellBlock[] {
    return this.studyStub.cornellCards(notebook, page, cue, summary);
  }

  makeOcclusionCard(card: NewOcclusionCard, png: Uint8Array | null): MadeCard {
    return this.studyStub.makeOcclusionCard(card, png);
  }

  setOcclusionMasks(deckFile: string, block: string, masks: OcclusionMask[], mode: string): void {
    this.studyStub.setOcclusionMasks(deckFile, block, masks, mode);
  }

  pageTapeMasks(notebook: string, page: string, area: number[]): OcclusionMask[] {
    return this.studyStub.pageTapeMasks(notebook, page, area);
  }

  occlusionFromTape(notebook: string, page: string, deckFile: string, png: Uint8Array | null): MadeCard {
    return this.studyStub.occlusionFromTape(notebook, page, deckFile, png);
  }

  quizFromDeck(deck: string, options: QuizOptions, nowMs: number): Quiz {
    return this.studyStub.quizFromDeck(deck, options, nowMs);
  }

  quizFromFile(path: string, options: QuizOptions): Quiz {
    return this.studyStub.quizFromFile(path, options);
  }

  quizFinish(quiz: string, answers: QuizAnswer[], countsAsReview: boolean, nowMs: number): QuizResult {
    return this.studyStub.quizFinish(quiz, answers, countsAsReview, nowMs);
  }

  quizResults(quiz: string): QuizResult[] {
    return this.studyStub.quizResults(quiz);
  }

  quizHtml(quiz: Quiz, lang: string): string {
    return this.studyStub.quizHtml(quiz, lang);
  }

  timerSettings(): TimerSettings {
    return this.studyStub.timerSettings();
  }

  timer(nowMs: number): TimerState {
    return this.studyStub.timer(nowMs);
  }

  timerStart(phase: string, subject: string, nowMs: number): TimerState {
    return this.studyStub.timerStart(phase, subject, nowMs);
  }

  timerPause(nowMs: number): TimerState {
    return this.studyStub.timerPause(nowMs);
  }

  timerResume(nowMs: number): TimerState {
    return this.studyStub.timerResume(nowMs);
  }

  timerStop(nowMs: number): StudySession | null {
    return this.studyStub.timerStop(nowMs);
  }

  timerSkip(nowMs: number): TimerState {
    return this.studyStub.timerSkip(nowMs);
  }

  timerTick(nowMs: number): TimerTick {
    return this.studyStub.timerTick(nowMs);
  }

  studySessions(): StudySession[] {
    return this.studyStub.studySessions();
  }

  timerStats(days: number, nowMs: number): TimerStats {
    return this.studyStub.timerStats(days, nowMs);
  }

  focusBegin(dndBefore: number | null, nowMs: number): void {
    this.studyStub.focusBegin(dndBefore, nowMs);
  }

  focusEnd(): FocusRecord | null {
    return this.studyStub.focusEnd();
  }

  focusStatus(): FocusRecord | null {
    return this.studyStub.focusStatus();
  }

  presenceViewport(viewport: PageRect | null): void {
  }

  presenceScroll(top: number | null): void {
  }

  /** Nobody else is here to follow. */
  follow(personId: string): void {
    throw new Error('invalidArgument|That person isn\'t here right now.');
  }

  unfollow(): void {
  }

  following(): string | null {
    return null;
  }

  followTarget(): FollowTarget | null {
    return null;
  }

  followers(): Peer[] {
    return [];
  }

  /** All text here is this person's; the core leaves unshared libraries out. */
  textAuthors(path: string): AuthorSpan[] {
    return [];
  }

  strokeAuthors(pageId: string): StrokeAuthor[] {
    return [];
  }

  showAuthors(): boolean {
    return this.collab.showAuthors();
  }

  setShowAuthors(show: boolean): void {
    this.collab.setShowAuthors(show);
  }

  mounts(): Mount[] {
    return this.collab.mounts();
  }

  mountsIn(folder: string): Mount[] {
    return this.collab.mounts().filter((m: Mount) => m.parent === folder);
  }

  addMount(folder: string, shared: InkLibrary, item: string, name: string | null): Mount {
    return this.collab.addMount(folder, shared.id(), name ?? shared.name(), item, item.length === 0 ? 'library' : 'folder');
  }

  addLibraryMount(folder: string, libraryId: string, name: string): Mount {
    return this.collab.addMount(folder, libraryId, name, '', 'library');
  }

  moveMount(id: string, folder: string, name: string | null): Mount {
    return this.collab.moveMount(id, folder, name);
  }

  removeMount(id: string): void {
    this.collab.removeMount(id);
  }

  // AI (M5, AUD-15 to AUD-20): the stub has no engines, so the app hides every AI entry point.

  // DOC-16: the stub fetches nothing; the core's tests cover saved pages.
  saveWebNote(url: string, parent: string): Promise<WebNote> {
    return Promise.reject(new Error('network: this build of the core does not fetch web pages'));
  }

  refreshWebNote(path: string): Promise<string> {
    return Promise.reject(new Error('network: this build of the core does not fetch web pages'));
  }

  queueWebPage(url: string, parent: string): void {
  }

  pendingWebPages(): PendingWebPage[] {
    return [];
  }

  webPictures(): boolean {
    return true;
  }

  setWebPictures(on: boolean): void {
  }

  // UI-28: the stub offers every tool for text, and Replace where the text is the person's own.
  selectionTools(path: string, text: string, kind: string): SelectionTools {
    const clean = text.trim().split(/\s+/).join(' ');
    const has = clean.length > 0;
    const tools: SelectionTools = {
      lookUp: has && clean.split(' ').length <= 4,
      translate: has,
      replace: has && (kind === 'markdown' || kind === 'text-box' || kind === 'sticky-note'),
      searchWeb: has,
      confirmWeb: has && path.toLowerCase().endsWith('.md.age'),
      text: clean
    };
    return tools;
  }

  // ORG-20: the system assistant's actions on the stub library.

  // ORG-08: "Titles in system search" on the stub library.
  private titlesInSystemSearch: boolean = true;

  systemSearchOn(): boolean {
    return this.titlesInSystemSearch;
  }

  setSystemSearchOn(on: boolean): void {
    this.titlesInSystemSearch = on;
  }

  assistantShowsNotes(): boolean {
    return true;
  }

  setAssistantShowsNotes(on: boolean): void {
  }

  assistantFindNotes(query: string, limit: number, appLocked: boolean): AssistantNote[] {
    if (appLocked) {
      throw new Error('locked');
    }
    return this.search(query, limit).map((h: SearchHit) => {
      const n: AssistantNote = { path: h.path, title: h.title, firstLine: h.snippet };
      return n;
    });
  }

  assistantOpenNote(path: string, appLocked: boolean): AssistantNote {
    const item = this.item(path);
    const n: AssistantNote = { path: item.path, title: item.name, firstLine: '' };
    return n;
  }

  assistantNewNote(text: string, appLocked: boolean, capturesWhileLocked: boolean): LibraryItem {
    if (appLocked && !capturesWhileLocked) {
      throw new Error('locked');
    }
    return this.quickCapture('note', 'assistant');
  }

  assistantAddToNote(path: string, text: string, appLocked: boolean, capturesWhileLocked: boolean): void {
    if (appLocked && !capturesWhileLocked) {
      throw new Error('locked');
    }
  }

  assistantAddTask(text: string, due: string | null, appLocked: boolean, capturesWhileLocked: boolean): string {
    return this.assistantNewNote(text, appLocked, capturesWhileLocked).path;
  }

  aiAssistant(): AiAssistant {
    throw new Error('notAvailable|This build of the core has no AI.');
  }

  // M9 tabs: kept in memory, repaired like the core does; tabs of deleted items drop out on read.

  private openTabs: Workspace = emptyWorkspace();

  workspace(): Workspace {
    return normalizeWorkspace(closeTabsWhere(this.openTabs, (path: string) => !this.tree.has(path)));
  }

  setWorkspace(workspace: Workspace): Workspace {
    this.openTabs = normalizeWorkspace(workspace);
    return copyWorkspace(this.openTabs);
  }

  // M9: the other windows' tabs, by window id; '' is the main window.

  private windowTabs: Map<string, Workspace> = new Map();
  private windowOrder: string[] = [];

  windowWorkspace(window: string): Workspace {
    if (window.length === 0) {
      return this.workspace();
    }
    checkWindowId(window);
    const saved = this.windowTabs.get(window) ?? emptyWorkspace();
    return normalizeWorkspace(closeTabsWhere(saved, (path: string) => !this.tree.has(path)));
  }

  setWindowWorkspace(window: string, workspace: Workspace): Workspace {
    if (window.length === 0) {
      return this.setWorkspace(workspace);
    }
    checkWindowId(window);
    const saved = normalizeWorkspace(workspace);
    this.windowTabs.set(window, saved);
    if (this.windowOrder.indexOf(window) < 0) {
      this.windowOrder.push(window);
    }
    return copyWorkspace(saved);
  }

  workspaceWindows(): string[] {
    return this.windowOrder.slice();
  }

  closeWorkspaceWindow(window: string): void {
    if (window.length === 0) {
      this.openTabs = emptyWorkspace();
      return;
    }
    checkWindowId(window);
    this.windowTabs.delete(window);
    this.windowOrder = this.windowOrder.filter((w: string) => w !== window);
  }
}

/** Window ids as the core takes them: letters, digits, '-' and '_', at most 64. */
function checkWindowId(window: string): void {
  if (window.length > 64 || !/^[A-Za-z0-9_-]+$/.test(window)) {
    throw new Error(`invalidArgument|"${window}" is not a window id`);
  }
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

/** The stub's stickers: pack, id, name and keywords. The core embeds the real packs. */
const STUB_STICKERS: string[][] = [
  ['school', 'star', 'star', 'gold favourite ster'], ['school', 'check', 'check mark', 'done tick vinkje'],
  ['school', 'pencil', 'pencil', 'write potlood'], ['school', 'book', 'book', 'read boek'],
  ['planner', 'pin', 'pin', 'important punaise'], ['planner', 'flag', 'flag', 'deadline vlag'],
  ['planner', 'calendar', 'calendar', 'date kalender'], ['emoji', 'smile', 'smiling face', 'happy blij'],
  ['emoji', 'heart', 'red heart', 'love hart'], ['emoji', 'thumbs', 'thumbs up', 'ok good duim']
];

/** The pen box of the flow 2 prototype. The core seeds the same set on first run. */
export function defaultPresets(): PenPreset[] {
  return [
    { id: 'black', name: 'Black', style: { tool: 'ballpoint', color: INK_BLACK_CORE, width: 2.2 } },
    // ink-content-begin: stub core sample data (the real core gives it)
    { id: 'blue', name: 'Blue', style: { tool: 'ballpoint', color: '#1F5FBFFF', width: 2.2 } },
    { id: 'red', name: 'Red', style: { tool: 'ballpoint', color: '#D62828FF', width: 2.2 } },
    { id: 'ink', name: 'Ink', style: { tool: 'fountain', color: '#1F5FBFFF', width: 3.4 } },
    { id: 'sketch', name: 'Sketch', style: { tool: 'pencil', color: '#6B6B6BFF', width: 2.6 } },
    { id: 'mark', name: 'Mark', style: { tool: 'highlighter', color: '#FFE14DFF', width: 16 } }
    // ink-content-end
  ];
}

/** The words of the stub's latest pairing offer; the stub's join refuses other words. */
export class StubPairingWords {
  static latest: string[] = [];
}

const STUB_WORDS: string[] = ['acid', 'bacon', 'cider', 'donut', 'elbow', 'fable', 'gecko', 'hula', 'icing', 'jolly',
  'kiwi', 'lunar', 'mango', 'oasis', 'quiet', 'seven', 'tulip', 'oval', 'yoyo', 'zoom'];

/** Six words like the core's (all from its list). */
export function stubWords(): string[] {
  const out: string[] = [];
  for (let i = 0; i < 6; i++) {
    out.push(STUB_WORDS[Math.floor(Math.random() * STUB_WORDS.length)]);
  }
  return out;
}
