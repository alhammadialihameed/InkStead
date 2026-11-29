// SPDX-License-Identifier: GPL-3.0-or-later

import {
  Affine,
  FillStroke,
  InkPoint,
  PenTool,
  Rect,
  ShapeHandle,
  ShapeHandleDrag,
  StrokeStyle,
  StrokeView
} from 'libinkstead_ohos.so';
import {
  ADD_TO_SELECTION,
  FILL,
  NOTHING,
  OTHER_ERASER,
  REMOVE_FROM_SELECTION,
  STRAIGHT_LINE,
  straightenFrom
} from '../editor/InkTools';
import {
  adjustShape,
  dragShapeHandle,
  isPointShapeKind,
  panelShape,
  pointShape,
  pointShapeTap,
  recognizeShape,
  rulerOutline,
  rulerStroke,
  shapeHandleAt,
  shapeHandles
} from './CanvasBridge';
import {
  CanvasObject,
  CanvasTool,
  CommitOptions,
  emptySelection,
  EraseFilter,
  Hotspot,
  PageChangeM4,
  PenStyle,
  penStyle,
  Selection,
  selectionSize,
  ShapeFit,
  StrokeViewM4
} from './CanvasApi';
import { linkTargetOf, parseJson, tableCellAt } from './CanvasObjects';
import { StickyNote } from './StickyNote';
import { PageVideo } from './PageVideo';
import { INK_BLACK_CORE, pointInPolygon } from '../editor/InkGeometry';
import { CanvasSession } from './CanvasSession';
import {
  boxHandleDistance,
  compose,
  crossPageShift,
  flipAbout,
  HandleId,
  hitHandle,
  identity,
  isIdentity,
  pageDropDirection,
  rectOf,
  rectPolygon,
  rotationAbout,
  rotationAngle,
  scaleForHandle,
  selectionBounds,
  transformRect
} from './SelectionMath';
import { isLineShape, shapeDragRect } from './ShapeCatalog';
import { ALL_PENS, ToolSettings } from './ToolSettings';
import { LaserTrail, mirrorPoints, spaceDelta, TapeState } from './ToolsMath';

// The drawing pointer of the canvas as a state machine without UI: what a pen (or mouse, or a
// drawing finger) does with each tool, from pen-down to pen-up. PageCanvas turns touch events
// into page points and draws what this holds; this decides and calls the core. Pure code, so the
// whole flow runs against the stub in the Node tests.

/** What the pointer is doing between down and up. */
export type InputMode = 'none' | 'ink' | 'panel' | 'erase' | 'lasso' | 'drag' | 'connector' | 'laser' | 'space' |
  'tap' | 'point' | 'shapeHandle';

/** Messages for the user; PageCanvas maps them to strings. */
export type CanvasToast = 'layerBlocked' | 'pageLocked' | 'readMode' | 'scribbled' | 'measured' | 'nothingToMeasure' |
  'lockedSkipped' | 'pointsThinned';

/** What the canvas needs from the editor: the M1 stroke calls as a fallback and the M4 session. */
export interface InkHost {
  strokes: StrokeView[];
  canvas: CanvasSession;
  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView | undefined;
  erase(path: InkPoint[], radius: number, partial: boolean): void;
  selectLasso(polygon: number[]): string[];
  transform(ids: string[], m: Affine): string[];
  /** Deletes strokes and objects by id (one undo step). */
  deleteStrokes(ids: string[]): void;
}

let clipboard: string = '';

/** The canvas clipboard: an org.inkstead.inkj fragment, shared by every open notebook. */
export function canvasClipboard(): string {
  return clipboard;
}

export function setCanvasClipboard(fragment: string): void {
  clipboard = fragment;
}

/** A tap moves less than this many view units and lasts less than this. */
const TAP_MS = 300;
/** The pen must stay this still (pt) for hold-to-snap. */
const HOLD_STILL_PT = 2;
/** Default text box width in pt. */
const TEXT_BOX_W = 240;
/** Two pen taps this close in time are a double tap (finishes a point-by-point shape, PEN-33). */
const DOUBLE_TAP_MS = 350;

/**
 * A selected shape whose own handles can be dragged (PEN-33 T11, T12): its stroke, its shape fields,
 * how far it moved since it was drawn (dx, dy) and its handles in the shape's own coordinates. The
 * core keeps a shape's fields as drawn and a move in the stroke's transform, which the stroke view
 * leaves out; a shape that was scaled or turned has no target, and the box handles still work.
 */
export class ShapeTarget {
  strokeId: string;
  params: string;
  dx: number;
  dy: number;
  handles: ShapeHandle[];

  constructor(strokeId: string, params: string, dx: number, dy: number, handles: ShapeHandle[]) {
    this.strokeId = strokeId;
    this.params = params;
    this.dx = dx;
    this.dy = dy;
    this.handles = handles;
  }
}

/** How far (pt) the shape's nearest own handle within `reach` is from (x, y); undefined when none is. */
export function shapeHandleDistance(t: ShapeTarget, x: number, y: number, reach: number): number | undefined {
  let best: number | undefined = undefined;
  for (const h of t.handles) {
    const d = Math.hypot(h.x + t.dx - x, h.y + t.dy - y);
    if (d <= reach && (best === undefined || d < best)) {
      best = d;
    }
  }
  return best;
}

/**
 * Whether a pen-down takes the shape's own handle rather than the selection box's: the nearest wins,
 * so a corner-radius handle next to the box's corner never hides it (PEN-33 T12).
 */
export function shapeHandleWins(shape: number | undefined, box: number | undefined): boolean {
  return shape !== undefined && (box === undefined || shape <= box);
}

/**
 * How far a shape stroke moved since it was drawn: its drawn centerline `outline` against the box of
 * the stroke on the page (`bbox`, `width` wide). Undefined when it was scaled, so handles would miss.
 */
export function shapeOffset(outline: number[], bbox: Rect, width: number): number[] | undefined {
  if (outline.length < 4) {
    return undefined;
  }
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  for (let i = 0; i + 1 < outline.length; i += 2) {
    minX = Math.min(minX, outline[i]);
    maxX = Math.max(maxX, outline[i]);
    minY = Math.min(minY, outline[i + 1]);
    maxY = Math.max(maxY, outline[i + 1]);
  }
  const tolerance = Math.max(width, 1) + 2;
  const w = maxX - minX + width;
  const h = maxY - minY + width;
  if (Math.abs(w - bbox.width) > tolerance || Math.abs(h - bbox.height) > tolerance) {
    return undefined;
  }
  return [bbox.x + bbox.width / 2 - (minX + maxX) / 2, bbox.y + bbox.height / 2 - (minY + maxY) / 2];
}

/** The kind of ink a stroke is, for the eraser filter and selection (PEN-12). */
export function strokeKind(s: StrokeViewM4): string {
  const tool = s.style.tool as string;
  if (tool === 'highlighter') {
    return 'highlights';
  }
  if (tool === 'tape') {
    return 'tape';
  }
  if (s.shape !== undefined && s.shape !== null && s.shape.length > 0) {
    return 'shapes';
  }
  return 'ink';
}

/** True when the eraser filter lets this stroke be erased. No kind ticked means every kind. */
export function strokeMatches(s: StrokeViewM4, f: EraseFilter): boolean {
  const anyKind = f.ink || f.highlights || f.shapes || f.tape;
  if (anyKind) {
    const k = strokeKind(s);
    const ok = (k === 'ink' && f.ink) || (k === 'highlights' && f.highlights) || (k === 'shapes' && f.shapes) ||
      (k === 'tape' && f.tape);
    if (!ok) {
      return false;
    }
  }
  if (f.color !== undefined && f.color !== null && f.color.length > 0 &&
    s.style.color.substring(0, 7).toUpperCase() !== f.color.substring(0, 7).toUpperCase()) {
    return false;
  }
  if (f.layer !== undefined && f.layer !== null && f.layer.length > 0 && s.layer !== f.layer) {
    return false;
  }
  return true;
}

/** The selection of what a change added (the new ids after a move, paste or duplicate). */
export function selectionOfChange(change: PageChangeM4): Selection {
  const sel = emptySelection();
  sel.strokes = change.added.map((s: StrokeView) => s.id);
  sel.objects = change.addedObjects.map((o: CanvasObject) => o.id);
  return sel;
}

/** A stroke as an M4 view; strokes from an M1 core get the main layer and no z. */
export function asM4(s: StrokeView): StrokeViewM4 {
  return s as StrokeViewM4;
}

export class CanvasInput {
  host: InkHost;
  settings: ToolSettings;

  // Set by the canvas before each pen-down.
  tool: string = 'ballpoint';
  color: string = INK_BLACK_CORE;
  width: number = 2.2;
  eraserPartial: boolean = false;
  eraserRadius: number = 8;
  /** How far a tap may move, in pt at the current zoom. */
  tapReach: number = 4;
  /** Hit radius of handles and anchors in pt at the current zoom. */
  handleReach: number = 10;
  /** Hit radius of a shape's own handles in pt: 24 vp, a 48 vp region (HDS, PEN-33). */
  shapeHandleReach: number = 24;
  /** Gap of the rotation handle above the box in pt at the current zoom. */
  rotateGap: number = 24;
  pageW: number = 595.28;
  pageH: number = 841.89;

  mode: InputMode = 'none';
  points: InkPoint[] = [];
  style: PenStyle = penStyle('ballpoint', INK_BLACK_CORE, 2.2);
  /** The shape the stroke snapped to (hold-to-snap or a panel shape), shown instead of the ink. */
  fit: ShapeFit | undefined = undefined;
  lassoPoly: number[] = [];
  lassoRect: Rect | undefined = undefined;

  selection: Selection = emptySelection();
  /** The selection box before the drag in progress. */
  box: Rect | undefined = undefined;
  dragMatrix: Affine = identity();
  handle: HandleId = 'none';
  /** The rotation in progress, for the angle label. */
  rotationDeg: number = 0;
  /** Strokes hidden on the dry layer: being dragged, or about to be erased. */
  hidden: Set<string> = new Set();

  connectorFrom: string[] = [];
  connectorFromId: string = '';
  connectorTo: number[] = [];
  spaceY0: number = 0;
  spaceY1: number = 0;

  laser: LaserTrail = new LaserTrail();
  tape: TapeState = new TapeState();

  onToast: (key: CanvasToast, arg: string) => void = () => {
  };
  /** A held loop selected what it holds (PEN-35); the canvas plays the snap's feedback and the tip. */
  onCircleSelect: () => void = () => {
  };
  /** The selection came from circle to lasso: the pen moves it as the lasso would, until it goes. */
  circleSelected: boolean = false;
  /** A point-by-point shape started (true) or was made or dropped (false); the canvas shows its hint. */
  onPointShape: (active: boolean) => void = () => {
  };
  onSelection: () => void = () => {
  };
  /** Open the text editor for a text box, or a table at `cell` (its key, '' for a text box). */
  onOpenObject: (o: CanvasObject, cell: string) => void = () => {
  };
  onFollowLink: (target: string, o: CanvasObject | undefined) => void = () => {
  };
  /** A planner hotspot was tapped: open that page (PAG-22). */
  onOpenPage: (pageId: string) => void = () => {
  };
  /** Planner links of the page's computed template. */
  hotspots: Hotspot[] = [];
  /** A lasso tap on an empty spot (the canvas offers Paste there). */
  onEmptyTap: (x: number, y: number) => void = () => {
  };
  /** A finger tap that hit no link, checkbox or tape; the editor checks for a stamped stroke. */
  onAudioTap: (x: number, y: number) => void = () => {
  };
  /** The dry layer must redraw (tape opened, hidden set changed). */
  onRedrawDry: () => void = () => {
  };
  /** Id of the page before (-1) or after (1) the open one, or '' at the ends of the notebook. */
  neighborPage: (direction: number) => string = () => '';

  private downX: number = 0;
  private downY: number = 0;
  private downAt: number = 0;
  private moved: boolean = false;
  private stillX: number = 0;
  private stillY: number = 0;
  private stillSince: number = 0;
  private holdTried: boolean = false;

  // M10: the second behavior of the stroke in progress (PEN-31) and its fill (PEN-32).
  behavior: string = NOTHING;
  // Where the pen is while a panel shape is dragged (pt), so a finger landing mid-drag can refit it.
  private panelX: number | undefined = undefined;
  private panelY: number | undefined = undefined;
  /** Where the straight line starts in [points]; -1 for none. */
  straightFrom: number = -1;
  fill: FillStroke | undefined = undefined;
  /** The wet fill's outline: rings separated by NaN, NaN. */
  fillOutline: number[] = [];
  private fillSent: number = 0;
  private eraserFlipped: boolean = false;
  private lassoBefore: Selection = emptySelection();
  /** "Fill within lines" in the highlighter panel (fill A1). */
  fillMode: boolean = false;
  // More shapes (PEN-33): the points of a polyline, closed polyline or curve being made tap by tap
  // (page pt, x0, y0, ...), its kind, style and page; they stay between pen-downs.
  shapePoints: number[] = [];
  private pointKind: string = '';
  private pointStyle: PenStyle | undefined = undefined;
  private pointPageId: string = '';
  private thinnedSaid: boolean = false;
  private lastPointTapAt: number = -1;
  /** Where the pen is while it is down for the next point; empty otherwise. */
  pointPen: number[] = [];
  // A shape's own handle being dragged (PEN-33 T11, T12).
  handleTarget: ShapeTarget | undefined = undefined;
  handleId: string = '';
  handleDrag: ShapeHandleDrag | undefined = undefined;
  /** A held finger while a corner is dragged: every corner takes the radius (T12). */
  allCorners: boolean = false;
  private handlePen: number[] = [];
  private targetOf: StrokeView | undefined = undefined;
  private targetCache: ShapeTarget | undefined = undefined;

  /** Starts a fill at the stroke's first point; the canvas asks the core's page. */
  startFillAt: (x: number, y: number) => FillStroke | undefined = () => undefined;
  /** Keeps a fill as one object under the ink; the canvas hands it to the core. */
  keepFill: (fill: FillStroke) => void = () => {
  };

  constructor(host: InkHost, settings: ToolSettings) {
    this.host = host;
    this.settings = settings;
    // Another page finishes a point-by-point shape on its own page, never drops it (T10).
    host.canvas.onLeavingPage = () => this.finishPointShape(false);
  }

  get session(): CanvasSession {
    return this.host.canvas;
  }

  /** Pens that write strokes, tape included. */
  isWritingTool(): boolean {
    return ALL_PENS.indexOf(this.tool) >= 0 || this.tool === 'tape' || this.tool === 'shape';
  }

  hasSelection(): boolean {
    return selectionSize(this.selection) > 0;
  }

  // Pointer

  down(p: InkPoint, nowMs: number): void {
    this.reset();
    this.lassoBefore = this.selection;
    this.downX = p.x;
    this.downY = p.y;
    this.downAt = nowMs;
    this.moved = false;
    this.stillX = p.x;
    this.stillY = p.y;
    this.stillSince = nowMs;
    this.holdTried = false;
    const s = this.session;
    const locked = s.available && s.pageLocked;
    if (s.readMode || locked) {
      // Read mode and locked pages: the pen only taps (links, tape, checkboxes).
      this.mode = this.tool === 'laser' ? 'laser' : 'tap';
      if (this.mode === 'laser') {
        this.laser.trail = this.settings.laserTrail;
        this.laser.fadeMs = this.settings.laserFadeMs;
        this.laser.add(p.x, p.y, nowMs);
      }
      return;
    }
    switch (this.tool) {
      case 'lasso':
        this.startLasso(p);
        return;
      case 'eraser':
        this.mode = 'erase';
        this.points.push(p);
        return;
      case 'laser':
        this.mode = 'laser';
        this.laser.trail = this.settings.laserTrail;
        this.laser.fadeMs = this.settings.laserFadeMs;
        this.laser.add(p.x, p.y, nowMs);
        return;
      case 'space':
        this.mode = 'space';
        this.spaceY0 = p.y;
        this.spaceY1 = p.y;
        return;
      case 'connector':
        this.startConnector(p);
        return;
      case 'text':
      case 'measure':
        this.mode = 'tap';
        return;
      default:
        break;
    }
    if (this.circleSelected && this.isWritingTool() && this.box !== undefined && this.hasSelection()) {
      // A selection made by circling (PEN-35) moves, scales and turns with the pen as after a lasso loop;
      // a pen-down elsewhere lets it go and writes.
      if (hitHandle(this.box, this.rotateGap, p.x, p.y, this.handleReach) !== 'none') {
        this.startLasso(p);
        return;
      }
      this.clearSelection();
    }
    if (this.isWritingTool() && s.available && s.activeLayerBlocked()) {
      this.mode = 'tap';
      return;
    }
    this.style = this.styleFor();
    this.points.push(p);
    if (this.tool === 'shape' && this.settings.shapeKind !== 'auto' && isPointShapeKind(this.settings.shapeKind)) {
      // Polyline, closed polyline and curve: each pen tap puts a point down (PEN-33 T10).
      this.mode = 'point';
      this.pointPen = [p.x, p.y];
      return;
    }
    if (this.tool === 'shape' && this.settings.shapeKind !== 'auto') {
      this.mode = 'panel';
      this.panelX = undefined;
      this.panelY = undefined;
      this.fit = panelShape(this.settings.shapeKind, rectOf(p.x, p.y, p.x, p.y));
      return;
    }
    this.mode = 'ink';
    if (this.tool === 'highlighter' && this.fillMode) {
      this.applyBehavior(FILL);
    }
  }

  /**
   * A held finger switched the stroke to [b] (PEN-31). A fill turns the whole stroke into a fill;
   * a straight line starts where the finger landed; the eraser and the lasso change for this stroke.
   */
  applyBehavior(b: string): void {
    this.behavior = b;
    if (this.mode === 'ink') {
      if (b === FILL) {
        this.startFill();
      } else if (b === STRAIGHT_LINE) {
        this.straightFrom = Math.max(0, this.points.length - 1);
      }
    } else if (this.mode === 'erase' && b === OTHER_ERASER && !this.eraserFlipped) {
      this.eraserPartial = !this.eraserPartial;
      this.eraserFlipped = true;
    } else if (this.mode === 'panel') {
      // Keep proportions or grow from the center, from now on (PEN-31).
      this.fitPanel();
    }
  }

  /** A held finger while a shape's corner is dragged: every corner takes the radius (PEN-33 T12). */
  holdAllCorners(): void {
    if (this.mode !== 'shapeHandle' || this.allCorners) {
      return;
    }
    this.allCorners = true;
    if (this.handlePen.length === 2) {
      this.moveShapeHandle(this.handlePen[0], this.handlePen[1]);
    }
  }

  /** Whether a held finger changes the stroke in progress: panel shapes take it, lines don't. */
  takesFinger(): boolean {
    return this.mode !== 'panel' || !isLineShape(this.settings.shapeKind);
  }

  /** The panel shape from pen-down to the pen, in the box the held finger asks for. */
  private fitPanel(): void {
    if (this.panelX === undefined || this.panelY === undefined) {
      return;
    }
    const fit = panelShape(this.settings.shapeKind,
      shapeDragRect(this.settings.shapeKind, this.downX, this.downY, this.panelX, this.panelY, this.behavior));
    // A wave started on coordinate axes lies on them while it is drawn, as when it is kept (T13).
    this.fit = fit.kind === 'sine' ? this.session.fitShapeToPage(fit) : fit;
  }

  /** The finger moved off: the stroke goes on as it was, without its second behavior. */
  dropBehavior(): void {
    this.behavior = NOTHING;
    this.fill = undefined;
    this.fillOutline = [];
    this.straightFrom = -1;
    if (this.mode === 'panel') {
      this.fitPanel();
    }
  }

  private startFill(): void {
    const first = this.points[0];
    if (first === undefined) {
      return;
    }
    const f = this.startFillAt(first.x, first.y);
    if (f === undefined || !f.canPaint()) {
      this.behavior = NOTHING;
      return;
    }
    this.fill = f;
    this.fillSent = 0;
    this.feedFill();
  }

  private feedFill(): void {
    const f = this.fill;
    if (f === undefined || this.points.length <= this.fillSent) {
      return;
    }
    this.fillOutline = f.addPoints(this.points.slice(this.fillSent));
    this.fillSent = this.points.length;
  }

  /** The stroke's points with its straight part from the core, a sample every 2 pt. */
  private straightened(pts: InkPoint[]): InkPoint[] {
    return straightenFrom(pts, this.straightFrom, 2);
  }

  move(p: InkPoint, nowMs: number): void {
    if (Math.hypot(p.x - this.downX, p.y - this.downY) > this.tapReach) {
      this.moved = true;
    }
    switch (this.mode) {
      case 'ink':
        this.moveInk(p, nowMs);
        break;
      case 'panel':
        this.panelX = p.x;
        this.panelY = p.y;
        this.fitPanel();
        break;
      case 'erase':
        this.addErasePoint(p);
        break;
      case 'point':
        this.pointPen = [p.x, p.y];
        break;
      case 'shapeHandle':
        this.moveShapeHandle(p.x, p.y);
        break;
      case 'lasso':
        if (this.lassoRect !== undefined) {
          this.lassoRect = rectOf(this.downX, this.downY, p.x, p.y);
        } else {
          this.lassoPoly.push(p.x, p.y);
        }
        break;
      case 'drag':
        this.moveDrag(p);
        break;
      case 'connector':
        this.connectorTo = [p.x, p.y];
        break;
      case 'laser':
        this.laser.add(p.x, p.y, nowMs);
        break;
      case 'space':
        this.spaceY1 = p.y;
        break;
      default:
        break;
    }
  }

  /**
   * Called on a timer while a drawing stroke is down. `shapeDue`: the core's touch model says the
   * stroke has rested at its end for the hold to shape time (PEN-18, #203); then it snaps to a
   * shape. True when the shape changed and the wet layer must redraw.
   */
  tick(nowMs: number, shapeDue: boolean): boolean {
    if (this.mode !== 'ink' || this.fit !== undefined || this.holdTried || !shapeDue) {
      return false;
    }
    if (this.points.length < 3) {
      return false;
    }
    this.holdTried = true;
    // Circle to lasso first (PEN-35): a closed loop around ink or objects selects it instead.
    if (this.circleSelect()) {
      return true;
    }
    if (this.style.tool === 'tape' || this.style.tool === 'calligraphy' || this.style.tool === 'brush' ||
      this.style.tool === 'softpaint') {
      return false;
    }
    const fit = recognizeShape(this.style, this.points, false);
    if (fit === undefined) {
      return false;
    }
    this.fit = fit;
    return true;
  }

  /**
   * At the hold: when "Circle to select" is on and the stroke is a closed loop that holds ink or
   * objects, selects them by the lasso's own rule, as after a lasso loop. The wet stroke goes and
   * nothing is committed, so there is nothing to undo. False: hold to shape goes on as before.
   */
  private circleSelect(): boolean {
    const s = this.session;
    if (!this.settings.circleToSelect || !s.available || this.behavior !== NOTHING || this.fill !== undefined ||
      this.straightFrom >= 0 || this.settings.ruler !== undefined) {
      return false;
    }
    const flat: number[] = [];
    for (const p of this.points) {
      flat.push(p.x, p.y);
    }
    const fillMode = this.style.tool === 'highlighter' && this.fillMode;
    const sel = s.circleToLasso(this.style.tool, fillMode, flat, this.settings.lassoKinds);
    if (sel === undefined) {
      return false;
    }
    this.mode = 'none';
    this.points = [];
    this.setSelection(sel);
    this.circleSelected = true;
    this.onCircleSelect();
    return true;
  }

  up(nowMs: number): void {
    const tap = !this.moved && nowMs - this.downAt <= TAP_MS;
    const mode = this.mode;
    if (tap && (mode === 'tap' || mode === 'ink' || mode === 'lasso' || mode === 'panel')) {
      const handled = this.tap(this.downX, this.downY);
      if (handled || mode === 'tap' || mode === 'lasso') {
        this.finish();
        return;
      }
    }
    switch (mode) {
      case 'ink':
        this.finishInk();
        break;
      case 'laser':
        this.laser.lift();
        break;
      case 'panel':
        if (this.fit !== undefined && this.moved) {
          this.session.addShape(this.style, this.fit);
        }
        break;
      case 'erase':
        this.finishErase();
        break;
      case 'point':
        this.pointTap(nowMs);
        break;
      case 'shapeHandle':
        this.finishShapeHandle();
        break;
      case 'lasso':
        this.finishLasso();
        break;
      case 'drag':
        this.finishDrag();
        break;
      case 'connector':
        this.finishConnector();
        break;
      case 'space':
        this.finishSpace();
        break;
      default:
        break;
    }
    this.finish();
  }

  /**
   * Takes back the stroke in progress without writing it: a second finger came too soon, so the
   * stroke was the start of a two-finger scroll (SECOND_FINGER_MS).
   */
  discard(): void {
    this.laser.lift();
    this.finish();
  }

  /** The pen was cancelled: drop what is in progress (ink that was written stays, PEN-01). */
  cancel(): void {
    if (this.mode === 'ink') {
      this.finishInk();
    }
    this.laser.lift();
    this.finish();
  }

  // Selection

  setSelection(sel: Selection): void {
    this.selection = sel;
    this.box = this.boundsOf(sel);
    this.onSelection();
    if (sel.lockedSkipped > 0) {
      this.onToast('lockedSkipped', `${sel.lockedSkipped}`);
    }
  }

  clearSelection(): void {
    this.circleSelected = false;
    if (!this.hasSelection()) {
      return;
    }
    this.selection = emptySelection();
    this.box = undefined;
    this.onSelection();
  }

  /** After undo, redo or a remote change: drop ids that are gone and recompute the box. */
  refreshSelection(): void {
    if (!this.hasSelection()) {
      return;
    }
    const strokes = this.host.strokes;
    const objects = this.session.objects;
    const sel = emptySelection();
    sel.strokes = this.selection.strokes.filter((id: string) => strokes.find((s: StrokeView) => s.id === id) !==
      undefined);
    sel.objects = this.selection.objects.filter((id: string) => objects.find((o: CanvasObject) => o.id === id) !==
      undefined);
    this.selection = sel;
    this.box = this.boundsOf(sel);
    if (!this.hasSelection()) {
      this.box = undefined;
    }
    this.onSelection();
  }

  /** The box while dragging: moved along with the drag. */
  boundsOf(sel: Selection): Rect | undefined {
    if (selectionSize(sel) === 0) {
      return undefined;
    }
    return selectionBounds(sel, this.host.strokes.map((s: StrokeView) => asM4(s)), this.session.objects);
  }

  /** Applies a selection-wide edit and keeps the edited items selected. */
  applyToSelection(edit: (sel: Selection) => PageChangeM4): void {
    const change = edit(this.selection);
    const next = selectionOfChange(change);
    this.setSelection(selectionSize(next) > 0 ? next : this.selection);
  }

  // Selection commands (the lasso bar, PEN-13)

  copySelection(): void {
    if (this.hasSelection()) {
      setCanvasClipboard(this.session.copy(this.selection));
    }
  }

  cutSelection(): void {
    this.copySelection();
    this.deleteSelection();
  }

  deleteSelection(): void {
    const ids = this.selection.strokes.concat(this.selection.objects);
    this.selection = emptySelection();
    this.box = undefined;
    this.onSelection();
    if (ids.length > 0) {
      this.host.deleteStrokes(ids);
    }
  }

  /** Pastes the clipboard with its top left corner at a point and selects what came in. */
  paste(x: number, y: number): void {
    const fragment = canvasClipboard();
    if (fragment.length === 0 || !this.session.available) {
      return;
    }
    const sel = selectionOfChange(this.session.paste(fragment, x, y));
    if (selectionSize(sel) > 0) {
      this.setSelection(sel);
    }
  }

  duplicateSelection(): void {
    const box = this.box;
    if (!this.hasSelection() || box === undefined) {
      return;
    }
    const fragment = this.session.copy(this.selection);
    const sel = selectionOfChange(this.session.paste(fragment, box.x + 16, box.y + 16));
    if (selectionSize(sel) > 0) {
      this.setSelection(sel);
    }
  }

  setSelectionColor(color: string): void {
    this.applyToSelection((sel: Selection) => this.session.setStyle(sel, color, undefined));
  }

  straightenSelection(): void {
    this.applyToSelection((sel: Selection) => this.session.straighten(sel));
  }

  /** front, back, forward or backward */
  arrange(op: string): void {
    this.applyToSelection((sel: Selection) => this.session.reorder(sel, op));
  }

  /** left, center, right, top, middle or bottom */
  align(how: string): void {
    this.applyToSelection((sel: Selection) => this.session.align(sel, how));
  }

  /** horizontal or vertical */
  distribute(axis: string): void {
    this.applyToSelection((sel: Selection) => this.session.distribute(sel, axis));
  }

  groupSelection(): void {
    const sel = this.selection;
    if (selectionSize(sel) < 2) {
      return;
    }
    this.session.group(sel);
    this.setSelection(sel);
  }

  ungroupSelection(): void {
    const first = this.selection.objects.length > 0 ? this.selection.objects[0] :
      (this.selection.strokes.length > 0 ? this.selection.strokes[0] : '');
    if (first.length > 0) {
      this.applyToSelection((sel: Selection) => this.session.ungroup(first));
    }
  }

  lockSelection(locked: boolean): void {
    this.applyToSelection((sel: Selection) => this.session.setLocked(sel, locked));
  }

  flipSelection(horizontal: boolean): void {
    const box = this.box;
    if (box === undefined) {
      return;
    }
    const m = flipAbout(horizontal, box.x + box.width / 2, box.y + box.height / 2);
    this.applyToSelection((sel: Selection) => this.session.transform(sel, m));
  }

  /** Neatens the selected handwriting (PEN-27); amount 0 to 1. */
  tidySelection(amount: number): void {
    this.applyToSelection((sel: Selection) => this.session.restyle(sel, amount));
  }

  restoreSelection(): void {
    this.applyToSelection((sel: Selection) => this.session.restoreOriginal(sel));
  }

  moveSelectionToLayer(layerId: string): void {
    this.applyToSelection((sel: Selection) => this.session.moveToLayer(sel, layerId));
  }

  /** Inserts space above the selection (the lasso menu's "Insert space above"). */
  insertSpaceAbove(dy: number): void {
    const box = this.box;
    if (box === undefined) {
      return;
    }
    this.clearSelection();
    this.session.insertSpace(Math.max(0, box.y - 1), dy, this.settings.pushToNextPage);
  }

  /** True when one of the selected objects is a connector (offers "Copy as Mermaid"). */
  selectionHasConnectors(): boolean {
    return this.selection.objects.some((id: string) => {
      const o = this.session.objectById(id);
      return o !== undefined && o.kind === 'connector';
    });
  }

  // Previews for the wet layer

  /** The live stroke points: ruled along the ruler when drawn against it. */
  livePoints(): InkPoint[] {
    if (this.straightFrom >= 0) {
      return this.straightened(this.points);
    }
    const ruler = this.settings.ruler;
    if (ruler !== undefined && this.points.length > 1) {
      const ruled = rulerStroke(this.points, ruler);
      if (ruled.length > 0) {
        return ruled;
      }
    }
    return this.points;
  }

  /** Mirrored copies of the live stroke (PEN-29), each as its own point list. */
  mirroredPoints(): InkPoint[][] {
    const axis = this.settings.mirror;
    if (axis === undefined || this.mode !== 'ink') {
      return [];
    }
    const copies: InkPoint[][] = [];
    const pts = this.livePoints();
    for (let i = 0; i < pts.length; i++) {
      const m = mirrorPoints(axis, pts[i].x, pts[i].y);
      for (let k = 0; k * 2 + 1 < m.length; k++) {
        if (copies.length <= k) {
          copies.push([]);
        }
        const p = pts[i];
        copies[k].push({ x: m[k * 2], y: m[k * 2 + 1], pressure: p.pressure, altitude: p.altitude,
          azimuth: p.azimuth, tMs: p.tMs });
      }
    }
    return copies;
  }

  /** True when the pen is on the ruler itself (the ruler swallows the touch). */
  onRuler(x: number, y: number): boolean {
    const ruler = this.settings.ruler;
    if (ruler === undefined) {
      return false;
    }
    return pointInPoly(rulerOutline(ruler), x, y);
  }

  // Internals

  private styleFor(): PenStyle {
    const set = this.settings;
    const tool: CanvasTool = this.tool === 'shape' ? 'ballpoint' : this.tool as CanvasTool;
    if (this.tool === 'tape') {
      const st = penStyle('tape', set.tapeColor, set.tapeWidthPt());
      st.pattern = set.tapePattern;
      return st;
    }
    const st = penStyle(tool, this.color, this.width);
    st.lineStyle = set.lineStyle;
    st.nibAngle = set.nibAngle;
    st.ratio = set.ratio;
    if (this.tool === 'shape') {
      st.fill = set.shapeFill.length > 0 ? set.shapeFill : null;
      st.heads = set.heads;
    }
    if (this.tool === 'watercolor') {
      // The brush's wetness and paper texture go with the stroke (PEN-34 T9).
      st.wetness = set.watercolorWetness;
      st.texture = set.watercolorTexture;
    }
    return st;
  }

  private moveInk(p: InkPoint, nowMs: number): void {
    if (this.fit !== undefined) {
      // Snapped: the pen now resizes and turns the shape (PEN-18 step 3).
      this.fit = adjustShape(this.fit, p.x, p.y);
      return;
    }
    const last = this.points[this.points.length - 1];
    if (last !== undefined && last.x === p.x && last.y === p.y) {
      return;
    }
    if (this.style.tool === 'tape' && !this.settings.tapeFreehand) {
      // Straight tape: from the start to the pen.
      this.points = [this.points[0], p];
    } else {
      this.points.push(p);
    }
    if (this.fill !== undefined) {
      this.feedFill();
    }
    if (Math.hypot(p.x - this.stillX, p.y - this.stillY) > HOLD_STILL_PT) {
      this.stillX = p.x;
      this.stillY = p.y;
      this.stillSince = nowMs;
      this.holdTried = false;
    }
  }

  private finishInk(): void {
    const s = this.session;
    if (this.points.length === 0) {
      return;
    }
    const fill = this.fill;
    if (fill !== undefined) {
      // The fill becomes one object under the ink (PEN-32).
      this.feedFill();
      this.keepFill(fill);
      return;
    }
    if (this.straightFrom >= 0) {
      this.points = this.straightened(this.points);
    }
    if (this.fit !== undefined) {
      s.addShape(this.style, this.fit);
      return;
    }
    if (this.tool === 'shape') {
      // "Always shapes": every stroke becomes the shape it looks like, or stays ink.
      const fit = recognizeShape(this.style, this.points, true);
      if (fit !== undefined) {
        s.addShape(this.style, fit);
        return;
      }
    }
    if (!s.available) {
      if (this.isM1Pen(this.style.tool)) {
        this.host.addStroke({ tool: this.style.tool as PenTool, color: this.style.color, width: this.style.width },
          this.points);
      }
      return;
    }
    const opts: CommitOptions = {
      scribble: this.settings.scribble && this.style.tool !== 'tape',
      mirror: this.settings.mirror ?? null,
      ruler: this.settings.ruler ?? null
    };
    const result = s.commit(this.style, this.points, opts);
    if (result !== undefined && result.kind === 'scribble') {
      this.onToast('scribbled', '');
    }
  }

  private isM1Pen(tool: string): boolean {
    return tool === 'ballpoint' || tool === 'fountain' || tool === 'pencil' || tool === 'highlighter';
  }

  private addErasePoint(p: InkPoint): void {
    const last = this.points[this.points.length - 1];
    if (last !== undefined && last.x === p.x && last.y === p.y) {
      return;
    }
    this.points.push(p);
    if (this.eraserPartial) {
      return;
    }
    // Hide the strokes the whole-stroke eraser touched until the core confirms on pen-up.
    const filter = this.settings.eraseFilter;
    let changed = false;
    for (const view of this.host.strokes) {
      const st = asM4(view);
      if (this.hidden.has(st.id) || !strokeMatches(st, filter)) {
        continue;
      }
      const b = st.bbox;
      const r = this.eraserRadius + st.style.width;
      if (p.x < b.x - r || p.x > b.x + b.width + r || p.y < b.y - r || p.y > b.y + b.height + r) {
        continue;
      }
      const reach = this.eraserRadius + st.style.width / 2;
      for (let i = 0; i + 1 < st.outline.length; i += 2) {
        if (Math.hypot(st.outline[i] - p.x, st.outline[i + 1] - p.y) <= reach) {
          this.hidden.add(st.id);
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      this.onRedrawDry();
    }
  }

  private finishErase(): void {
    const s = this.session;
    if (s.available) {
      s.erase(this.points, this.eraserRadius, this.eraserPartial, this.settings.eraseFilter);
    } else {
      this.host.erase(this.points, this.eraserRadius, this.eraserPartial);
    }
    if (this.eraserFlipped) {
      this.eraserPartial = !this.eraserPartial;
      this.eraserFlipped = false;
    }
  }

  private startLasso(p: InkPoint): void {
    const box = this.box;
    if (box !== undefined && this.hasSelection()) {
      const h = hitHandle(box, this.rotateGap, p.x, p.y, this.handleReach);
      // The nearest handle wins: the shape's own, or the box's (PEN-33 T12).
      const t = this.shapeTarget();
      const shapeD = t === undefined ? undefined : shapeHandleDistance(t, p.x, p.y, this.shapeHandleReach);
      const boxD = boxHandleDistance(box, this.rotateGap, p.x, p.y, this.handleReach);
      if (shapeHandleWins(shapeD, boxD) && this.startShapeHandle(p.x, p.y)) {
        return;
      }
      if (h !== 'none') {
        this.mode = 'drag';
        this.handle = h;
        this.dragMatrix = identity();
        this.rotationDeg = 0;
        this.selection.strokes.forEach((id: string) => this.hidden.add(id));
        this.selection.objects.forEach((id: string) => this.hidden.add(id));
        this.onRedrawDry();
        return;
      }
      this.clearSelection();
    }
    this.mode = 'lasso';
    if (this.settings.lassoRect) {
      this.lassoRect = rectOf(p.x, p.y, p.x, p.y);
    } else {
      this.lassoPoly = [p.x, p.y];
    }
  }

  private moveDrag(p: InkPoint): void {
    const box = this.box;
    if (box === undefined) {
      return;
    }
    const sx = this.downX;
    const sy = this.downY;
    if (this.handle === 'move') {
      this.dragMatrix = { a: 1, b: 0, c: 0, d: 1, tx: p.x - sx, ty: p.y - sy };
    } else if (this.handle === 'rotate') {
      const cx = box.x + box.width / 2;
      const cy = box.y + box.height / 2;
      const r = rotationAngle(cx, cy, sx, sy, p.x, p.y, false);
      this.rotationDeg = r[0];
      this.dragMatrix = rotationAbout(r[0], cx, cy);
    } else {
      this.dragMatrix = scaleForHandle(box, this.handle, sx, sy, p.x, p.y);
    }
  }

  private finishDrag(): void {
    const m = this.dragMatrix;
    if (isIdentity(m)) {
      return;
    }
    const s = this.session;
    if (!s.available) {
      const ids = this.host.transform(this.selection.strokes, m);
      const sel = emptySelection();
      sel.strokes = ids;
      this.setSelection(sel);
      return;
    }
    const box = this.box;
    if (this.handle === 'move' && box !== undefined) {
      // Dragged past the top or bottom edge: the items go to the neighboring page (PEN-13).
      const dir = pageDropDirection(transformRect(m, box), this.pageH);
      const target = dir === 0 ? '' : this.neighborPage(dir);
      if (target.length > 0) {
        s.moveItemsTo(this.selection, target, compose(crossPageShift(dir, this.pageH), m));
        this.selection = emptySelection();
        this.box = undefined;
        this.onSelection();
        return;
      }
    }
    // One drag is one undo step.
    this.applyToSelection((sel: Selection) => s.transform(sel, m));
  }

  private finishLasso(): void {
    const s = this.session;
    let sel: Selection;
    if (this.lassoRect !== undefined) {
      const r = this.lassoRect;
      if (r.width < 1 || r.height < 1) {
        return;
      }
      sel = s.available ? s.selectRect(r, this.settings.lassoKinds) : this.legacyLasso(
        rectPolygon(r.x, r.y, r.x + r.width, r.y + r.height));
    } else {
      if (this.lassoPoly.length < 6) {
        return;
      }
      sel = s.available ? s.select(this.lassoPoly, this.settings.lassoKinds) : this.legacyLasso(this.lassoPoly);
    }
    const before = this.lassoBefore;
    if (this.behavior === ADD_TO_SELECTION || this.behavior === REMOVE_FROM_SELECTION) {
      // The lasso's finger modifier (PEN-31): add to, or take away from, what was selected.
      const add = this.behavior === ADD_TO_SELECTION;
      const strokes = add ? before.strokes.concat(sel.strokes.filter((id: string) => before.strokes.indexOf(id) < 0)) :
        before.strokes.filter((id: string) => sel.strokes.indexOf(id) < 0);
      const objects = add ? before.objects.concat(sel.objects.filter((id: string) => before.objects.indexOf(id) < 0)) :
        before.objects.filter((id: string) => sel.objects.indexOf(id) < 0);
      const combined: Selection = { strokes: strokes, objects: objects, lockedSkipped: sel.lockedSkipped };
      sel = combined;
    }
    this.setSelection(sel);
  }

  private legacyLasso(polygon: number[]): Selection {
    const sel = emptySelection();
    sel.strokes = this.host.selectLasso(polygon);
    return sel;
  }

  private startConnector(p: InkPoint): void {
    this.mode = 'connector';
    this.connectorFromId = '';
    this.connectorFrom = ['', `${p.x}`, `${p.y}`];
    const hit = this.anchorAt(p.x, p.y);
    if (hit.length > 0) {
      this.connectorFromId = hit[0];
      this.connectorFrom = [hit[1], hit[2], hit[3]];
    }
    this.connectorTo = [p.x, p.y];
  }

  /** [objectId, anchor, x, y] of the anchor nearest to a point, or empty. */
  anchorAt(x: number, y: number): string[] {
    const s = this.session;
    for (const o of s.objectsAt(x, y)) {
      const a = s.nearestAnchor(o.id, x, y, Math.max(o.w, Math.abs(o.h)) + this.handleReach);
      if (a !== undefined) {
        return [o.id, a[0], a[1], a[2]];
      }
    }
    const hit = s.hit(x, y, this.handleReach);
    for (const id of hit.strokes) {
      const a = s.nearestAnchor(id, x, y, this.handleReach * 4);
      if (a !== undefined) {
        return [id, a[0], a[1], a[2]];
      }
    }
    return [];
  }

  private finishConnector(): void {
    if (!this.moved || this.connectorTo.length < 2) {
      return;
    }
    const to = this.anchorAt(this.connectorTo[0], this.connectorTo[1]);
    const toId = to.length > 0 ? to[0] : '';
    const toAnchor = to.length > 0 ? to[1] : '';
    const tx = to.length > 0 ? Number(to[2]) : this.connectorTo[0];
    const ty = to.length > 0 ? Number(to[3]) : this.connectorTo[1];
    this.session.connect(this.connectorFromId, this.connectorFrom[0], Number(this.connectorFrom[1]),
      Number(this.connectorFrom[2]), toId, toAnchor, tx, ty, this.settings.connectorRoute,
      this.settings.connectorHeads);
  }

  private finishSpace(): void {
    const dy = spaceDelta(this.spaceY0, this.spaceY1);
    if (Math.abs(dy) < 2) {
      return;
    }
    this.session.insertSpace(this.spaceY0, dy, this.settings.pushToNextPage);
  }

  /** A one-finger tap: fingers follow links and planner tabs (PAG-12 step 4), tick boxes, open tape. */
  /**
   * Whether a tap at (x, y) would act on something: a text box, table, link, checkbox, image, tape or
   * a planner link. The touch model reads it when a touch lands (#203): a finger tap on one is an
   * object tap, also while one finger scrolls.
   */
  hasTapTarget(x: number, y: number): boolean {
    const s = this.session;
    if (!s.available) {
      return false;
    }
    for (const h of this.hotspots) {
      const r = h.rect;
      if (x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height) {
        return true;
      }
    }
    if (s.objectsAt(x, y).length > 0) {
      return true;
    }
    // Ink written while a video played: a finger tap on it plays the video from there (#401).
    const t = s.videoTimeAt(x, y, this.tapReach);
    if (t !== undefined && s.objects.some((o: CanvasObject) => o.id === t.media)) {
      return true;
    }
    const hit = s.hit(x, y, this.tapReach);
    return hit.strokes.some((id: string) => {
      const st = this.host.strokes.find((v: StrokeView) => v.id === id);
      return st !== undefined && (st.style.tool as string) === 'tape';
    });
  }

  /**
   * A finger tap: on an object it acts on it whatever the tool (#203): edits a text box or table,
   * follows a link, ticks a checkbox, selects an image, opens or closes tape. Elsewhere it ends a
   * selection, or plays the recording from there when the audio panel is open.
   */
  fingerTap(x: number, y: number): boolean {
    const s = this.session;
    if (!s.available) {
      return false;
    }
    // Tape is drawn over everything, so a tap on it is for the tape, not what it covers (#169).
    if (this.toggleTapeAt(x, y)) {
      return true;
    }
    for (const h of this.hotspots) {
      const r = h.rect;
      if (x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height) {
        this.onOpenPage(h.pageId);
        return true;
      }
    }
    const objects = s.objectsAt(x, y);
    if (this.stickyTap(objects.length > 0 ? objects[0] : undefined, !s.readMode && !s.pageLocked) ||
      this.videoTap(objects.length > 0 ? objects[0] : undefined, x, y)) {
      return true;
    }
    if (objects.length > 0) {
      const top = objects[0];
      const target = linkTargetOf(top, parseJson(top.json));
      if (target.length > 0) {
        this.onFollowLink(target, top);
        return true;
      }
      if (top.kind === 'checkbox' && !s.pageLocked) {
        s.toggleCheckbox(top.id);
        return true;
      }
      const editing = !s.readMode && !s.pageLocked;
      if (editing && (top.kind === 'text' || top.kind === 'table')) {
        this.onOpenObject(top, top.kind === 'table' ? tableCellAt(top, x, y) : '');
        return true;
      }
      if (editing && top.kind === 'image' && !top.locked) {
        const sel = emptySelection();
        sel.objects = [top.id];
        this.setSelection(sel);
        return true;
      }
    }
    // A tap on empty paper ends a selection, whatever the tool, as with the lasso (an image or
    // table selected with the pen in hand).
    if (this.hasSelection()) {
      this.clearSelection();
      return true;
    }
    this.onAudioTap(x, y);
    return false;
  }

  /** Opens or closes the tape under (x, y) (PEN-22); false when there is none. */
  private toggleTapeAt(x: number, y: number): boolean {
    const id = this.tapeAt(x, y);
    if (id === '') {
      return false;
    }
    this.tape.toggle(id);
    this.onRedrawDry();
    return true;
  }

  /**
   * The id of the top strip of tape under page point (x, y), or ''. Tape lies over everything, a live
   * math answer too, so a tap there is for the tape (Ali's beta notes 2026-11-27, Apple #169).
   */
  tapeAt(x: number, y: number): string {
    // Not through the hit test: it gives the object on top of the page, and tape is drawn over
    // objects. The strip's own outline decides, so a tap beside a slanted strip isn't taken.
    const r = this.tapReach;
    for (let i = this.host.strokes.length - 1; i >= 0; i--) {
      const st = this.host.strokes[i];
      if ((st.style.tool as string) !== 'tape') {
        continue;
      }
      const b = st.bbox;
      if (x < b.x - r || x > b.x + b.width + r || y < b.y - r || y > b.y + b.height + r) {
        continue;
      }
      if (st.outline.length >= 6 && !pointInPolygon(x, y, st.outline)) {
        continue;
      }
      return st.id;
    }
    return '';
  }

  /** A video to play in place from `fromMs` (-1: where it was), or to stop when it plays (PAG-27). */
  onVideo: (o: CanvasObject, fromMs: number) => void = () => {
  };

  /**
   * Videos (PAG-27): a tap on a frame plays or stops it, a tap on ink written while one played plays it
   * from there. True when the tap was for a video.
   */
  videoTap(top: CanvasObject | undefined, x: number, y: number): boolean {
    const s = this.session;
    if (top !== undefined && PageVideo.of(top) !== undefined) {
      this.onVideo(top, -1);
      return true;
    }
    const t = s.videoTimeAt(x, y, this.tapReach);
    if (t === undefined) {
      return false;
    }
    const video = s.objects.find((o: CanvasObject) => o.id === t.media);
    if (video === undefined) {
      return false;
    }
    this.onVideo(video, t.atMs);
    return true;
  }

  /** The sticky note a tap opened: the next tap elsewhere folds it back (PAG-26). */
  stickyOpenedByTap: string = '';

  /**
   * Sticky notes (PAG-26): a folded note opens, the one a tap opened folds back on a tap elsewhere, and
   * an open note types like a text box (#203). True when the tap was for a note.
   */
  stickyTap(top: CanvasObject | undefined, editing: boolean): boolean {
    const s = this.session;
    const note = top !== undefined ? StickyNote.of(top) : undefined;
    const opened = this.stickyOpenedByTap;
    if (opened.length > 0 && (note === undefined || note.id !== opened)) {
      this.stickyOpenedByTap = '';
      const before = s.objects.find((o: CanvasObject) => o.id === opened);
      const state = before !== undefined ? StickyNote.of(before) : undefined;
      if (state !== undefined && !state.folded) {
        s.updateObject(opened, '{"folded":true}');
      }
    }
    if (note === undefined || top === undefined || !editing || top.locked) {
      return false;
    }
    if (note.folded) {
      this.stickyOpenedByTap = note.id;
      s.updateObject(note.id, '{"folded":false}');
      return true;
    }
    this.onOpenObject(top, '');
    return true;
  }

  /** A tap on the page; true when it did something. */
  tap(x: number, y: number): boolean {
    const s = this.session;
    if (!s.available) {
      return false;
    }
    const objects = s.objectsAt(x, y);
    const top: CanvasObject | undefined = objects.length > 0 ? objects[0] : undefined;
    const editing = !s.readMode && !s.pageLocked;
    if (this.stickyTap(top, editing) || this.videoTap(top, x, y)) {
      return true;
    }
    if (this.tool === 'text' && editing) {
      if (top !== undefined && (top.kind === 'text' || top.kind === 'table')) {
        this.onOpenObject(top, top.kind === 'table' ? tableCellAt(top, x, y) : '');
        return true;
      }
      const o = s.addObject(newTextBox(x, y));
      if (o !== undefined) {
        this.onOpenObject(o, '');
      }
      return true;
    }
    if (this.tool === 'measure') {
      const hit = s.hit(x, y, this.tapReach * 2);
      const m = hit.strokes.length > 0 ? s.measure([hit.strokes[0]], this.settings.rulerScale) : undefined;
      if (m === undefined) {
        this.onToast('nothingToMeasure', '');
      } else {
        this.onToast('measured', m.label);
      }
      return true;
    }
    // Tape opens and closes with a tap (PEN-22); it covers what is under it, so it goes first (#169).
    if (this.toggleTapeAt(x, y)) {
      return true;
    }
    // Checkboxes tick with any tool (and in read mode, PAG-19).
    if (top !== undefined && top.kind === 'checkbox' && !s.pageLocked) {
      s.toggleCheckbox(top.id);
      return true;
    }
    // Planner tabs and dates link to their pages, with every tool but the lasso (PAG-22).
    if (this.tool !== 'lasso') {
      for (const h of this.hotspots) {
        const r = h.rect;
        if (x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height) {
          this.onOpenPage(h.pageId);
          return true;
        }
      }
    }
    // Links: in read mode, or always when the setting says so (PAG-12).
    const follows = s.readMode || this.settings.penFollowsLinks === 'always';
    if (top !== undefined && follows) {
      const target = linkTargetOf(top, parseJson(top.json));
      if (target.length > 0) {
        this.onFollowLink(target, top);
        return true;
      }
    }
    const hit = s.hit(x, y, this.tapReach);
    if (this.tool === 'lasso') {
      // A tap with the lasso selects what is under it.
      const sel = emptySelection();
      sel.strokes = hit.strokes.slice(0, 1);
      sel.objects = sel.strokes.length === 0 && top !== undefined && !top.locked ? [top.id] : [];
      if (selectionSize(sel) > 0) {
        this.setSelection(sel);
        return true;
      }
      this.onEmptyTap(x, y);
      return true;
    }
    if (s.readMode) {
      return true;
    }
    if (s.pageLocked && this.isWritingTool()) {
      this.onToast('pageLocked', '');
      return true;
    }
    if (this.isWritingTool() && s.activeLayerBlocked()) {
      this.onToast('layerBlocked', '');
      return true;
    }
    return false;
  }

  // More shapes (PEN-33)

  /** True while a polyline, closed polyline or curve is being made tap by tap. */
  makingPointShape(): boolean {
    return this.shapePoints.length > 0;
  }

  /** A pen tap while the point-by-point shape is made: add a point, close it or finish it (T10). */
  private pointTap(nowMs: number): void {
    if (this.pointPen.length < 2) {
      return;
    }
    const x = this.pointPen[0];
    const y = this.pointPen[1];
    if (this.shapePoints.length > 0 && (this.session.pageId !== this.pointPageId ||
      this.settings.shapeKind !== this.pointKind)) {
      this.finishPointShape(false);
    }
    const n = this.shapePoints.length;
    const double = n >= 2 && this.lastPointTapAt >= 0 && nowMs - this.lastPointTapAt <= DOUBLE_TAP_MS &&
      Math.hypot(this.shapePoints[n - 2] - x, this.shapePoints[n - 1] - y) <= this.shapeHandleReach;
    this.lastPointTapAt = nowMs;
    const what = n === 0 ? 'add' : pointShapeTap(this.shapePoints, x, y, double);
    if (what === 'close') {
      this.finishPointShape(true);
    } else if (what === 'finish') {
      this.finishPointShape(false);
    } else {
      if (n === 0) {
        this.pointKind = this.settings.shapeKind;
        this.pointStyle = this.style;
        this.pointPageId = this.session.pageId;
      }
      this.shapePoints = this.shapePoints.concat([x, y]);
      if (n === 0) {
        this.onPointShape(true);
      }
    }
  }

  /**
   * Makes the point-by-point shape at its last point (`closed`: joined to its first). One point makes
   * nothing; over 500 points the core thins them and this says so once (T10).
   */
  finishPointShape(closed: boolean): void {
    const pts = this.shapePoints;
    if (pts.length === 0) {
      return;
    }
    this.shapePoints = [];
    this.lastPointTapAt = -1;
    this.onPointShape(false);
    const s = this.session;
    if (pts.length < 4 || !s.available || s.pageId !== this.pointPageId) {
      return;
    }
    const shape = pointShape(this.pointKind, pts, closed);
    const style = this.pointStyle;
    if (shape === undefined || style === undefined) {
      return;
    }
    s.addShape(style, shape.fit);
    // Said once while the canvas is open, as on iOS and Android (T10).
    if (shape.thinned && !this.thinnedSaid) {
      this.thinnedSaid = true;
      this.onToast('pointsThinned', '');
    }
  }

  /** Switching tools or shapes finishes a point-by-point shape at its last point, never drops it (T10). */
  syncPointShape(tool: string): void {
    if (this.shapePoints.length > 0 && (tool !== 'shape' || this.settings.shapeKind !== this.pointKind)) {
      this.finishPointShape(false);
    }
  }

  /** The shape the points make so far, with the pen as the next point while it is down. */
  pointPreview(): ShapeFit | undefined {
    if (this.shapePoints.length === 0) {
      return undefined;
    }
    const pts = this.mode === 'point' && this.pointPen.length === 2 ?
      this.shapePoints.concat(this.pointPen) : this.shapePoints;
    if (pts.length < 4) {
      return undefined;
    }
    const shape = pointShape(this.pointKind, pts, false);
    return shape === undefined ? undefined : shape.fit;
  }

  /** The style the point-by-point shape is drawn in. */
  pointShapeStyle(): PenStyle {
    return this.pointStyle ?? this.style;
  }

  /** The selected shape whose own handles can be dragged, or undefined (T11, T12). */
  shapeTarget(): ShapeTarget | undefined {
    const sel = this.selection;
    if (sel.strokes.length !== 1 || sel.objects.length > 0) {
      return undefined;
    }
    const view = this.host.strokes.find((s: StrokeView) => s.id === sel.strokes[0]);
    if (view === undefined) {
      return undefined;
    }
    if (view === this.targetOf) {
      return this.targetCache;
    }
    this.targetOf = view;
    this.targetCache = this.shapeTargetOf(asM4(view));
    return this.targetCache;
  }

  private shapeTargetOf(view: StrokeViewM4): ShapeTarget | undefined {
    const params = view.shape;
    if (params === undefined || params === null || params.length === 0) {
      return undefined;
    }
    const handles = shapeHandles(params);
    if (handles.length === 0) {
      return undefined;
    }
    // The shape as drawn, in its own coordinates: a drag of a handle to where it is.
    const h = handles[0];
    const drawn = dragShapeHandle(params, h.id, h.x, h.y, false);
    if (drawn === undefined) {
      return undefined;
    }
    const off = shapeOffset(drawn.fit.outline, view.bbox, view.style.width);
    if (off === undefined) {
      return undefined;
    }
    return new ShapeTarget(view.id, params, off[0], off[1], handles);
  }

  /** A pen-down on one of the selected shape's own handles starts dragging it. */
  private startShapeHandle(x: number, y: number): boolean {
    const t = this.shapeTarget();
    if (t === undefined) {
      return false;
    }
    const id = shapeHandleAt(t.params, x - t.dx, y - t.dy, this.shapeHandleReach);
    if (id === undefined) {
      return false;
    }
    this.mode = 'shapeHandle';
    this.handleTarget = t;
    this.handleId = id;
    this.handleDrag = undefined;
    this.allCorners = false;
    this.handlePen = [x, y];
    this.hidden.add(t.strokeId);
    this.onRedrawDry();
    return true;
  }

  private moveShapeHandle(x: number, y: number): void {
    const t = this.handleTarget;
    if (t === undefined) {
      return;
    }
    this.handlePen = [x, y];
    const drag = dragShapeHandle(t.params, this.handleId, x - t.dx, y - t.dy, this.allCorners);
    if (drag !== undefined) {
      this.handleDrag = drag;
    }
  }

  /** The handle drag becomes the shape in one undo step; the shape stays selected. */
  private finishShapeHandle(): void {
    const t = this.handleTarget;
    const drag = this.handleDrag;
    if (t === undefined || drag === undefined || !this.moved) {
      return;
    }
    this.session.reshape(t.strokeId, drag.fit);
    this.targetOf = undefined;
    const sel = emptySelection();
    sel.strokes = [t.strokeId];
    this.setSelection(sel);
  }

  /** Where the pen is during a handle drag, for the value next to it (pie share, corner radius). */
  handlePenAt(): number[] {
    return this.handlePen;
  }

  private finish(): void {
    const hadHidden = this.hidden.size > 0;
    this.mode = 'none';
    this.points = [];
    this.pointPen = [];
    this.handleTarget = undefined;
    this.handleId = '';
    this.handleDrag = undefined;
    this.allCorners = false;
    this.handlePen = [];
    this.dropBehavior();
    this.fit = undefined;
    this.lassoPoly = [];
    this.lassoRect = undefined;
    this.dragMatrix = identity();
    this.handle = 'none';
    this.connectorTo = [];
    this.hidden.clear();
    if (this.selection.strokes.length > 0 || this.selection.objects.length > 0) {
      this.box = this.boundsOf(this.selection);
    }
    if (hadHidden) {
      this.onRedrawDry();
    }
  }

  private reset(): void {
    this.mode = 'none';
    this.points = [];
    this.dropBehavior();
    this.fit = undefined;
    this.lassoPoly = [];
    this.lassoRect = undefined;
    this.dragMatrix = identity();
    this.handle = 'none';
  }
}

/** The JSON of a new, empty text box at a point (PAG-15). */
export function newTextBox(x: number, y: number): string {
  return `{"type":"text","x":${Math.round(x)},"y":${Math.round(y)},"w":${TEXT_BOX_W},"h":-1,"md":"",` +
    `"style":{"font":"system","size":14}}`;
}

function pointInPoly(poly: number[], x: number, y: number): boolean {
  let inside = false;
  const n = poly.length / 2;
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const xi = poly[i * 2];
    const yi = poly[i * 2 + 1];
    const xj = poly[j * 2];
    const yj = poly[j * 2 + 1];
    if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}
