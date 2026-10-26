// SPDX-License-Identifier: GPL-3.0-or-later

import { Affine, InkPoint, PenTool, Rect, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { LengthMetrics } from '@kit.ArkUI';
import { DeviceSettings } from '../common/DeviceSettings';
import { strokeOutline } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { inkDisplayColor, PagePaint, pagePaint } from './DarkPages';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { EditorController } from './EditorController';
import {
  applyAffine,
  insetRect,
  predictTail,
  rectContains,
  scaleAbout,
  tiltToAngles,
  translation,
  unionRect
} from './InkGeometry';
import { drawTemplate } from './TemplateRenderer';

/** What the drawing pointer is doing. */
enum PointerMode {
  None,
  Ink,
  Erase,
  Lasso,
  Move,
  Scale
}

interface ScreenPoint {
  x: number;
  y: number;
}

/** PEN-04: finger touches are ignored this long after the pen lifts. */
const PALM_GUARD_MS = 300;
/** PEN-05: a two- or three-finger tap must land and lift within this time and move less. */
const TAP_MAX_MS = 250;
const TAP_MAX_MOVE_VP = 10;
const DOUBLE_TAP_MS = 300;
const MIN_ZOOM = 0.5;
const MAX_ZOOM = 6;
/** Space around the page at the fitted zoom. */
const PAGE_MARGIN_VP = 16;
const HANDLE_VP = 14;

/**
 * One page of the notebook on two canvases: the dry layer (paper, template, committed strokes)
 * and the wet layer on top (the live stroke, eraser trail, lasso and selection). Only the wet
 * layer is redrawn while the pen moves. Pen (and mouse, and fingers while finger drawing is on)
 * use the current tool; fingers otherwise pan and zoom, and two- and three-finger taps undo and
 * redo.
 */
@Component
export struct PageCanvas {
  @StorageProp('inkstead.colorMode') @Watch('onColorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.tintedPages') @Watch('onColorMode') tintedPages: boolean = false;
  controller: EditorController | undefined = undefined;
  @Prop @Watch('onToolChange') tool: string = 'ballpoint';
  @Prop color: string = '#1A1A1AFF';
  @Prop penWidth: number = 2.2;
  @Prop eraserPartial: boolean = false;
  @Prop eraserRadius: number = 8;
  onToast: (message: ResourceStr) => void = () => {
  };
  onStateChanged: () => void = () => {
  };
  /** Any touch on the page; the editor closes open tool panels. */
  onPointerDown: () => void = () => {
  };

  @State private selectionCount: number = 0;

  private dry: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private wet: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private dryReady: boolean = false;
  private wetReady: boolean = false;

  // View: page pt to canvas vp is (x * viewScale + ox, y * viewScale + oy).
  private viewW: number = 0;
  private viewH: number = 0;
  private viewScale: number = 1;
  private fitScale: number = 1;
  private ox: number = 0;
  private oy: number = 0;
  private pageW: number = 595.28;
  private pageH: number = 841.89;
  private template: string = 'blank';
  private shownPageId: string = '';

  private paths: Map<string, Path2D> = new Map();
  private hidden: Set<string> = new Set();

  // Drawing pointer
  private mode: PointerMode = PointerMode.None;
  private drawId: number = -1;
  private drawStartNs: number = 0;
  private points: InkPoint[] = [];
  private strokeStyle: StrokeStyle = { tool: 'ballpoint', color: '#1A1A1AFF', width: 2.2 };
  private lassoPoly: number[] = [];
  private penDown: boolean = false;
  private penUpAt: number = 0;

  // Selection (lasso)
  private selection: string[] = [];
  private selectionBox: Rect | undefined = undefined;
  private dragStart: ScreenPoint = { x: 0, y: 0 };
  private dragMatrix: Affine = translation(0, 0);

  // Fingers
  private fingers: Map<number, ScreenPoint> = new Map();
  private gestureStart: Map<number, ScreenPoint> = new Map();
  private gestureScale: number = 1;
  private gestureOx: number = 0;
  private gestureOy: number = 0;
  private gestureDist: number = 0;
  private gestureMid: ScreenPoint = { x: 0, y: 0 };
  private tapStartMs: number = 0;
  private tapMaxFingers: number = 0;
  private tapMoved: boolean = false;
  private lastTwoTapMs: number = 0;
  private twoTapTimer: number = -1;

  aboutToAppear(): void {
    const c = this.controller;
    if (c !== undefined) {
      c.onStrokesChanged = () => this.onStrokesChanged();
      // The controller opened its first page before this canvas existed.
      this.onStrokesChanged();
    }
  }

  aboutToDisappear(): void {
    if (this.twoTapTimer >= 0) {
      clearTimeout(this.twoTapTimer);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Canvas(this.dry)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.dryReady = true;
          this.redrawAll();
        })

      Canvas(this.wet)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.wetReady = true;
          this.redrawWet();
        })
        .onTouch((event: TouchEvent) => this.handleTouch(event))
        .id('pageCanvas')

      if (this.selectionCount > 0) {
        this.selectionBar()
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .direction(Direction.Ltr) // page content never mirrors (UI-08)
    .backgroundColor(this.c().surfaceSunken)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const first = this.viewW <= 0 || this.viewH <= 0;
      this.viewW = newArea.width as number;
      this.viewH = newArea.height as number;
      this.fitPage(first);
      this.redrawAll();
    })
  }

  @Builder
  selectionBar() {
    Row({ space: Spacing.s2 }) {
      Text($r('app.string.selection_count', this.selectionCount))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ start: LengthMetrics.vp(Spacing.s3), end: LengthMetrics.vp(Spacing.s2) })
      Button($r('app.string.delete'))
        .fontSize(TypeSize.callout)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().danger)
        .backgroundColor(Color.Transparent)
        .height(Size.hitTarget)
        .id('selectionDelete')
        .onClick(() => this.deleteSelection())
      Button($r('app.string.done'))
        .fontSize(TypeSize.callout)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().accent)
        .backgroundColor(Color.Transparent)
        .height(Size.hitTarget)
        .id('selectionDone')
        .onClick(() => this.clearSelection())
    }
    .padding({ left: Spacing.s1, right: Spacing.s1 })
    .margin({ top: Spacing.s3 })
    .borderRadius(Radius.full)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
  }

  // Controller events

  private onStrokesChanged(): void {
    const c = this.controller;
    const page = c?.currentPage;
    if (c === undefined || page === undefined) {
      this.redrawAll();
      return;
    }
    this.template = page.template;
    this.pageW = page.width > 0 ? page.width : 595.28;
    this.pageH = page.height > 0 ? page.height : 841.89;
    if (page.id !== this.shownPageId) {
      this.shownPageId = page.id;
      this.paths.clear();
      this.cancelPointer();
      this.clearSelection();
      this.fitPage(true);
    } else if (this.selection.length > 0) {
      // Undo or redo may have removed the selected strokes.
      const alive = c.strokesById(this.selection).map((s: StrokeView) => s.id);
      if (alive.length !== this.selection.length) {
        this.clearSelection();
      }
    }
    this.redrawAll();
  }

  onColorMode(): void {
    this.redrawAll();
  }

  onToolChange(): void {
    if (this.tool !== 'lasso') {
      this.clearSelection();
    }
  }

  // View

  /** Fit the page width to the view (PEN-05 "zoom back to page width"). */
  private fitPage(reset: boolean): void {
    if (this.viewW <= 0 || this.viewH <= 0) {
      return;
    }
    const fit = Math.max(0.05, (this.viewW - 2 * PAGE_MARGIN_VP) / this.pageW);
    const zoom = reset ? 1 : this.viewScale / this.fitScale;
    this.fitScale = fit;
    this.viewScale = fit * (Number.isFinite(zoom) && zoom > 0 ? zoom : 1);
    if (reset) {
      this.ox = (this.viewW - this.pageW * this.viewScale) / 2;
      this.oy = PAGE_MARGIN_VP;
    }
    this.clampView();
  }

  /** Keeps the page in view: centered when it is narrower than the view, never dragged off. */
  private clampView(): void {
    const w = this.pageW * this.viewScale;
    const h = this.pageH * this.viewScale;
    if (w + 2 * PAGE_MARGIN_VP <= this.viewW) {
      this.ox = (this.viewW - w) / 2;
    } else {
      this.ox = Math.min(PAGE_MARGIN_VP, Math.max(this.viewW - w - PAGE_MARGIN_VP, this.ox));
    }
    if (h + 2 * PAGE_MARGIN_VP <= this.viewH) {
      this.oy = Math.min(Math.max(this.oy, PAGE_MARGIN_VP), this.viewH - h - PAGE_MARGIN_VP);
    } else {
      this.oy = Math.min(PAGE_MARGIN_VP, Math.max(this.viewH - h - PAGE_MARGIN_VP, this.oy));
    }
  }

  private toPage(x: number, y: number): ScreenPoint {
    return { x: (x - this.ox) / this.viewScale, y: (y - this.oy) / this.viewScale };
  }

  // Drawing

  private redrawAll(): void {
    this.redrawDry();
    this.redrawWet();
  }

  private redrawDry(): void {
    if (!this.dryReady || this.viewW <= 0) {
      return;
    }
    const ctx = this.dry;
    const colors = this.c();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    if (this.controller?.currentPage === undefined) {
      return;
    }
    // Paper with a hairline edge.
    ctx.setTransform(this.viewScale, 0, 0, this.viewScale, this.ox, this.oy);
    const paint = this.paint();
    ctx.fillStyle = paint.page;
    ctx.fillRect(0, 0, this.pageW, this.pageH);
    const hair = px2vp(1) / this.viewScale;
    ctx.strokeStyle = paint.edge;
    ctx.lineWidth = hair;
    ctx.strokeRect(0, 0, this.pageW, this.pageH);
    ctx.save();
    ctx.beginPath();
    ctx.rect(0, 0, this.pageW, this.pageH);
    ctx.clip();
    drawTemplate(ctx, this.template, this.pageW, this.pageH, paint.templateLine, hair);
    const strokes = this.controller?.strokes ?? [];
    const live = new Set<string>();
    // Highlighters go under the ink.
    for (const s of strokes) {
      live.add(s.id);
      if (s.style.tool === 'highlighter' && !this.hidden.has(s.id)) {
        this.fillStroke(ctx, s);
      }
    }
    for (const s of strokes) {
      if (s.style.tool !== 'highlighter' && !this.hidden.has(s.id)) {
        this.fillStroke(ctx, s);
      }
    }
    ctx.restore();
    // Drop cached paths of strokes that are gone.
    const stale: string[] = [];
    this.paths.forEach((_: Path2D, id: string) => {
      if (!live.has(id)) {
        stale.push(id);
      }
    });
    stale.forEach((id: string) => this.paths.delete(id));
  }

  private fillStroke(ctx: CanvasRenderingContext2D, s: StrokeView): void {
    let path = this.paths.get(s.id);
    if (path === undefined) {
      path = this.outlinePath(s.outline);
      this.paths.set(s.id, path);
    }
    ctx.fillStyle = inkDisplayColor(s.style.color, s.opacity, s.style.tool, this.paint(), this.c());
    ctx.fill(path);
  }

  private outlinePath(outline: number[]): Path2D {
    const path = new Path2D();
    if (outline.length >= 2) {
      path.moveTo(outline[0], outline[1]);
      for (let i = 2; i + 1 < outline.length; i += 2) {
        path.lineTo(outline[i], outline[i + 1]);
      }
      path.closePath();
    }
    return path;
  }

  private redrawWet(): void {
    if (!this.wetReady || this.viewW <= 0) {
      return;
    }
    const ctx = this.wet;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    ctx.setTransform(this.viewScale, 0, 0, this.viewScale, this.ox, this.oy);
    const colors = this.c();
    const hair = px2vp(1) / this.viewScale;
    switch (this.mode) {
      case PointerMode.Ink:
        this.drawLiveStroke(ctx);
        break;
      case PointerMode.Erase:
        this.drawEraserTrail(ctx, colors);
        break;
      case PointerMode.Lasso:
        this.drawLasso(ctx, colors, hair);
        break;
      case PointerMode.Move:
      case PointerMode.Scale:
        this.drawDragPreview(ctx);
        break;
      default:
        break;
    }
    this.drawSelectionBox(ctx, colors, hair);
  }

  private drawLiveStroke(ctx: CanvasRenderingContext2D): void {
    if (this.points.length === 0) {
      return;
    }
    const tail = predictTail(this.points);
    const pts = tail === undefined ? this.points : this.points.concat([tail]);
    const outline = strokeOutline(this.strokeStyle, pts);
    ctx.fillStyle = inkDisplayColor(this.strokeStyle.color, this.liveOpacity(this.strokeStyle.tool),
      this.strokeStyle.tool, this.paint(), this.c());
    ctx.fill(this.outlinePath(outline));
  }

  private liveOpacity(tool: PenTool): number {
    if (tool === 'highlighter') {
      return 0.35;
    }
    return tool === 'pencil' ? 0.9 : 1;
  }

  private drawEraserTrail(ctx: CanvasRenderingContext2D, colors: ThemeColors): void {
    const n = this.points.length;
    if (n === 0) {
      return;
    }
    const r = this.eraserRadius;
    if (this.eraserPartial) {
      // Preview the cut by painting the trail in the paper color; the core decides on pen-up.
      ctx.strokeStyle = this.paint().page;
      ctx.lineWidth = r * 2;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(this.points[0].x, this.points[0].y);
      for (let i = 1; i < n; i++) {
        ctx.lineTo(this.points[i].x, this.points[i].y);
      }
      if (n === 1) {
        ctx.lineTo(this.points[0].x + 0.01, this.points[0].y);
      }
      ctx.stroke();
    }
    const last = this.points[n - 1];
    ctx.strokeStyle = colors.outlineStrong;
    ctx.lineWidth = px2vp(1) / this.viewScale;
    ctx.beginPath();
    ctx.arc(last.x, last.y, r, 0, Math.PI * 2);
    ctx.stroke();
  }

  private drawLasso(ctx: CanvasRenderingContext2D, colors: ThemeColors, hair: number): void {
    if (this.lassoPoly.length < 4) {
      return;
    }
    ctx.strokeStyle = colors.lasso;
    ctx.lineWidth = hair * 1.5;
    ctx.setLineDash([6 * hair, 4 * hair]);
    ctx.beginPath();
    ctx.moveTo(this.lassoPoly[0], this.lassoPoly[1]);
    for (let i = 2; i + 1 < this.lassoPoly.length; i += 2) {
      ctx.lineTo(this.lassoPoly[i], this.lassoPoly[i + 1]);
    }
    ctx.closePath();
    ctx.stroke();
    ctx.setLineDash([]);
  }

  private drawDragPreview(ctx: CanvasRenderingContext2D): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    const m = this.dragMatrix;
    ctx.save();
    ctx.transform(m.a, m.b, m.c, m.d, m.tx, m.ty);
    for (const s of c.strokesById(this.selection)) {
      this.fillStroke(ctx, s);
    }
    ctx.restore();
  }

  private drawSelectionBox(ctx: CanvasRenderingContext2D, colors: ThemeColors, hair: number): void {
    const box = this.currentSelectionBox();
    if (box === undefined) {
      return;
    }
    ctx.strokeStyle = colors.lasso;
    ctx.lineWidth = hair * 1.5;
    ctx.setLineDash([6 * hair, 4 * hair]);
    ctx.strokeRect(box.x, box.y, box.width, box.height);
    ctx.setLineDash([]);
    // Scale handle, bottom right.
    const r = HANDLE_VP / 2 / this.viewScale;
    ctx.fillStyle = colors.surfaceRaised;
    ctx.beginPath();
    ctx.arc(box.x + box.width, box.y + box.height, r, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
  }

  /** The selection box, moved along while it is dragged. */
  private currentSelectionBox(): Rect | undefined {
    const box = this.selectionBox;
    if (box === undefined) {
      return undefined;
    }
    if (this.mode !== PointerMode.Move && this.mode !== PointerMode.Scale) {
      return box;
    }
    const p0 = applyAffine(this.dragMatrix, box.x, box.y);
    const p1 = applyAffine(this.dragMatrix, box.x + box.width, box.y + box.height);
    return { x: Math.min(p0[0], p1[0]), y: Math.min(p0[1], p1[1]), width: Math.abs(p1[0] - p0[0]),
      height: Math.abs(p1[1] - p0[1]) };
  }

  // Input

  private handleTouch(event: TouchEvent): void {
    if (event.changedTouches.length === 0) {
      return;
    }
    const touch = event.changedTouches[0];
    const isPen = event.sourceTool === SourceTool.Pen;
    const isMouse = event.source === SourceType.Mouse;
    switch (touch.type) {
      case TouchType.Down:
        this.onPointerDown();
        if (isPen) {
          if (DeviceSettings.markPenSeen() && DeviceSettings.fingerDrawing() === 'auto') {
            this.onToast($r('app.string.toast_pen_found'));
          }
          this.abandonFingers();
          this.startDrawing(event, touch, true);
        } else if (isMouse) {
          this.startDrawing(event, touch, false);
        } else {
          this.fingerDown(event, touch);
        }
        break;
      case TouchType.Move:
        if (touch.id === this.drawId || (this.drawId >= 0 && (isPen || isMouse))) {
          this.moveDrawing(event);
        } else {
          this.fingerMove(event);
        }
        break;
      case TouchType.Up:
        if (touch.id === this.drawId) {
          this.endDrawing(false);
        } else {
          this.fingerUp(event, touch);
        }
        break;
      case TouchType.Cancel:
        // Treat a cancelled pen like a lifted one: what was written stays (PEN-01).
        if (touch.id === this.drawId) {
          this.endDrawing(this.mode !== PointerMode.Ink);
        }
        this.fingers.clear();
        break;
      default:
        break;
    }
  }

  private fingerDown(event: TouchEvent, touch: TouchObject): void {
    const now = Date.now();
    // PEN-04: no finger input while the pen is down or just lifted.
    if (this.penDown || now - this.penUpAt < PALM_GUARD_MS) {
      return;
    }
    const drawsWithFinger = DeviceSettings.fingerDraws();
    // One finger draws when finger drawing is on, or moves a lasso selection it lands on.
    if (this.fingers.size === 0 && this.drawId < 0 &&
      (drawsWithFinger || this.hitsSelection(touch.x, touch.y))) {
      this.startDrawing(event, touch, false);
      return;
    }
    if (this.drawId >= 0 && !this.penDown) {
      // A second finger joins a finger stroke: it was the start of a gesture after all.
      this.cancelPointer();
      this.redrawAll();
    }
    if (this.fingers.size === 0) {
      this.tapStartMs = now;
      this.tapMaxFingers = 0;
      this.tapMoved = false;
    }
    for (const t of event.touches) {
      if (t.id !== this.drawId) {
        this.fingers.set(t.id, { x: t.x, y: t.y });
      }
    }
    this.fingers.set(touch.id, { x: touch.x, y: touch.y });
    this.tapMaxFingers = Math.max(this.tapMaxFingers, this.fingers.size);
    this.beginGesture();
  }

  private beginGesture(): void {
    this.gestureStart = new Map(this.fingers);
    this.gestureScale = this.viewScale;
    this.gestureOx = this.ox;
    this.gestureOy = this.oy;
    const pts = Array.from(this.fingers.values());
    this.gestureMid = this.midpoint(pts);
    this.gestureDist = pts.length >= 2 ? Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y) : 0;
  }

  private fingerMove(event: TouchEvent): void {
    if (this.fingers.size === 0) {
      return;
    }
    for (const t of event.touches) {
      if (this.fingers.has(t.id)) {
        const start = this.gestureStart.get(t.id);
        if (start !== undefined && Math.hypot(t.x - start.x, t.y - start.y) > TAP_MAX_MOVE_VP) {
          this.tapMoved = true;
        }
        this.fingers.set(t.id, { x: t.x, y: t.y });
      }
    }
    const pts = Array.from(this.fingers.values());
    const mid = this.midpoint(pts);
    let k = 1;
    if (pts.length >= 2 && this.gestureDist > 0) {
      k = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y) / this.gestureDist;
    }
    const newScale = Math.max(this.fitScale * MIN_ZOOM, Math.min(this.fitScale * MAX_ZOOM, this.gestureScale * k));
    const real = newScale / this.gestureScale;
    // Zoom around the starting midpoint, then follow the midpoint (pan).
    this.ox = mid.x - (this.gestureMid.x - this.gestureOx) * real;
    this.oy = mid.y - (this.gestureMid.y - this.gestureOy) * real;
    this.viewScale = newScale;
    this.clampView();
    this.redrawAll();
  }

  private fingerUp(event: TouchEvent, touch: TouchObject): void {
    if (!this.fingers.has(touch.id)) {
      return;
    }
    this.fingers.delete(touch.id);
    if (this.fingers.size > 0) {
      this.beginGesture();
      return;
    }
    const quick = Date.now() - this.tapStartMs <= TAP_MAX_MS && !this.tapMoved;
    if (quick && this.tapMaxFingers === 2) {
      this.twoFingerTap();
    } else if (quick && this.tapMaxFingers === 3) {
      this.controller?.redo();
      this.onStateChanged();
    }
  }

  /** Two-finger tap undoes; a second one right after zooms back to page width instead. */
  private twoFingerTap(): void {
    const now = Date.now();
    if (this.twoTapTimer >= 0 && now - this.lastTwoTapMs <= DOUBLE_TAP_MS) {
      clearTimeout(this.twoTapTimer);
      this.twoTapTimer = -1;
      this.fitPage(true);
      this.redrawAll();
      return;
    }
    this.lastTwoTapMs = now;
    this.twoTapTimer = setTimeout(() => {
      this.twoTapTimer = -1;
      const c = this.controller;
      if (c !== undefined && c.canUndo) {
        c.undo();
        this.onToast($r('app.string.toast_undone'));
      }
      this.onStateChanged();
    }, DOUBLE_TAP_MS);
  }

  private abandonFingers(): void {
    this.fingers.clear();
    this.gestureStart.clear();
  }

  private midpoint(pts: ScreenPoint[]): ScreenPoint {
    if (pts.length === 0) {
      return { x: 0, y: 0 };
    }
    let x = 0;
    let y = 0;
    for (const p of pts) {
      x += p.x;
      y += p.y;
    }
    return { x: x / pts.length, y: y / pts.length };
  }

  private startDrawing(event: TouchEvent, touch: TouchObject, isPen: boolean): void {
    if (this.drawId >= 0) {
      return;
    }
    this.drawId = touch.id;
    this.penDown = isPen;
    this.drawStartNs = event.timestamp;
    this.points = [];
    const p = this.toPage(touch.x, touch.y);
    if (this.tool === 'lasso') {
      this.startLasso(touch, p);
    } else if (this.tool === 'eraser') {
      this.mode = PointerMode.Erase;
      this.points.push(this.inkPoint(event, touch.x, touch.y, event.timestamp, event.pressure));
    } else {
      this.mode = PointerMode.Ink;
      this.strokeStyle = { tool: this.tool as PenTool, color: this.color, width: this.penWidth };
      this.points.push(this.inkPoint(event, touch.x, touch.y, event.timestamp, event.pressure));
    }
    this.redrawWet();
  }

  private startLasso(touch: TouchObject, p: ScreenPoint): void {
    const box = this.selectionBox;
    if (box !== undefined) {
      const handle = HANDLE_VP / this.viewScale;
      const hx = box.x + box.width;
      const hy = box.y + box.height;
      if (Math.hypot(p.x - hx, p.y - hy) <= handle) {
        this.beginDrag(PointerMode.Scale, p);
        return;
      }
      if (rectContains(box, p.x, p.y)) {
        this.beginDrag(PointerMode.Move, p);
        return;
      }
      this.clearSelection();
    }
    this.mode = PointerMode.Lasso;
    this.lassoPoly = [p.x, p.y];
  }

  private beginDrag(mode: PointerMode, p: ScreenPoint): void {
    this.mode = mode;
    this.dragStart = p;
    this.dragMatrix = translation(0, 0);
    this.selection.forEach((id: string) => this.hidden.add(id));
    this.redrawDry();
  }

  private moveDrawing(event: TouchEvent): void {
    if (this.drawId < 0) {
      return;
    }
    // Every sample counts (PEN-01): the batched historical points first, then the current one.
    const history = event.getHistoricalPoints();
    for (const h of history) {
      if (h.touchObject.id === this.drawId) {
        this.addSample(event, h.touchObject.x, h.touchObject.y, h.timestamp, h.force);
      }
    }
    let current: TouchObject | undefined = undefined;
    for (const t of event.touches) {
      if (t.id === this.drawId) {
        current = t;
      }
    }
    if (current === undefined && event.changedTouches.length > 0) {
      current = event.changedTouches[0];
    }
    if (current !== undefined) {
      this.addSample(event, current.x, current.y, event.timestamp, event.pressure);
    }
    this.redrawWet();
  }

  private addSample(event: TouchEvent, x: number, y: number, timestampNs: number, pressure: number): void {
    const p = this.toPage(x, y);
    switch (this.mode) {
      case PointerMode.Ink:
      case PointerMode.Erase: {
        const last = this.points[this.points.length - 1];
        if (last !== undefined && last.x === p.x && last.y === p.y) {
          return; // exact duplicate
        }
        this.points.push(this.inkPoint(event, x, y, timestampNs, pressure));
        if (this.mode === PointerMode.Erase && !this.eraserPartial) {
          this.previewWholeErase(p);
        }
        break;
      }
      case PointerMode.Lasso:
        this.lassoPoly.push(p.x, p.y);
        break;
      case PointerMode.Move:
        this.dragMatrix = translation(p.x - this.dragStart.x, p.y - this.dragStart.y);
        break;
      case PointerMode.Scale: {
        const box = this.selectionBox;
        if (box !== undefined) {
          const startSpan = (this.dragStart.x - box.x) + (this.dragStart.y - box.y);
          const span = (p.x - box.x) + (p.y - box.y);
          const k = startSpan > 0 ? Math.max(0.1, Math.min(10, span / startSpan)) : 1;
          this.dragMatrix = scaleAbout(k, box.x, box.y);
        }
        break;
      }
      default:
        break;
    }
  }

  /** Hides strokes the whole-stroke eraser has touched, until the core confirms on pen-up. */
  private previewWholeErase(p: ScreenPoint): void {
    const strokes = this.controller?.strokes ?? [];
    let changed = false;
    for (const s of strokes) {
      if (this.hidden.has(s.id) || !rectContains(insetRect(s.bbox, this.eraserRadius + s.style.width), p.x, p.y)) {
        continue;
      }
      const reach = this.eraserRadius + s.style.width / 2;
      for (let i = 0; i + 1 < s.outline.length; i += 2) {
        if (Math.hypot(s.outline[i] - p.x, s.outline[i + 1] - p.y) <= reach) {
          this.hidden.add(s.id);
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      this.redrawDry();
    }
  }

  private endDrawing(discard: boolean): void {
    const c = this.controller;
    const mode = this.mode;
    if (c !== undefined && !discard) {
      switch (mode) {
        case PointerMode.Ink:
          c.addStroke(this.strokeStyle, this.points);
          break;
        case PointerMode.Erase:
          c.erase(this.points, this.eraserRadius, this.eraserPartial);
          break;
        case PointerMode.Lasso:
          this.finishLasso(c);
          break;
        case PointerMode.Move:
        case PointerMode.Scale:
          this.finishDrag(c);
          break;
        default:
          break;
      }
    }
    if (this.penDown) {
      this.penUpAt = Date.now();
    }
    this.resetPointer();
    this.hidden.clear();
    this.redrawAll();
    this.onStateChanged();
  }

  private finishLasso(c: EditorController): void {
    const ids = c.selectLasso(this.lassoPoly);
    this.lassoPoly = [];
    this.setSelection(ids);
  }

  private finishDrag(c: EditorController): void {
    const m = this.dragMatrix;
    const moved = Math.abs(m.tx) > 0.01 || Math.abs(m.ty) > 0.01 || Math.abs(m.a - 1) > 0.001;
    if (!moved) {
      return;
    }
    // One drag is one undo step.
    const ids = c.transform(this.selection, m);
    this.setSelection(ids);
  }

  private setSelection(ids: string[]): void {
    const c = this.controller;
    this.selection = ids;
    let box: Rect | undefined = undefined;
    if (c !== undefined) {
      for (const s of c.strokesById(ids)) {
        box = unionRect(box, insetRect(s.bbox, s.style.width / 2 + 2));
      }
    }
    this.selectionBox = ids.length > 0 ? box : undefined;
    this.selectionCount = ids.length;
  }

  private clearSelection(): void {
    this.selection = [];
    this.selectionBox = undefined;
    this.selectionCount = 0;
    this.redrawWet();
  }

  private deleteSelection(): void {
    const ids = this.selection;
    this.clearSelection();
    this.controller?.deleteStrokes(ids);
    this.onStateChanged();
  }

  private hitsSelection(x: number, y: number): boolean {
    const box = this.selectionBox;
    if (box === undefined || this.tool !== 'lasso') {
      return false;
    }
    const p = this.toPage(x, y);
    return rectContains(insetRect(box, HANDLE_VP / this.viewScale), p.x, p.y);
  }

  private cancelPointer(): void {
    this.resetPointer();
    if (this.hidden.size > 0) {
      this.hidden.clear();
      this.redrawDry();
    }
  }

  private resetPointer(): void {
    this.mode = PointerMode.None;
    this.drawId = -1;
    this.penDown = false;
    this.points = [];
    this.lassoPoly = [];
    this.dragMatrix = translation(0, 0);
  }

  private inkPoint(event: TouchEvent, x: number, y: number, timestampNs: number, pressure: number): InkPoint {
    const p = this.toPage(x, y);
    const angles = this.penDown ? tiltToAngles(event.tiltX ?? 0, event.tiltY ?? 0) : [Math.PI / 2, 0];
    // Fingers and mice have no pressure: -1 tells the core to simulate it from speed (PEN-03).
    const force = this.penDown ? Math.max(0, Math.min(1, pressure)) : -1;
    return {
      x: p.x,
      y: p.y,
      pressure: force,
      altitude: angles[0],
      azimuth: angles[1],
      tMs: Math.max(0, Math.round((timestampNs - this.drawStartNs) / 1e6))
    };
  }

  /** Page, template lines and edge; dark gray with Tinted pages in the dark theme (PAG-23). */
  private paint(): PagePaint {
    return pagePaint(this.c(), this.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK, this.tintedPages);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
