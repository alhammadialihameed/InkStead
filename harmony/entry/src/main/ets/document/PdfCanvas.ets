// SPDX-License-Identifier: GPL-3.0-or-later

import { Affine, DocHit, DocRect, FormField, Highlight, InkPoint, PenTool, StrokeStyle, StrokeView, TextRun } from
  'libinkstead_ohos.so';
import { DeviceSettings } from '../common/DeviceSettings';
import { strokeOutline } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Ink, ThemeColors } from '../design/Tokens';
import { inkDisplayColor, PagePaint, pagePaint } from '../editor/DarkPages';
import { INK_BLACK_CORE, predictTail, rectContains, tiltToAngles, translation } from '../editor/InkGeometry';
import { drawTemplate } from '../editor/TemplateRenderer';
import { clipToPage, highlightFill, rectFromPoints, rectHit } from './DocModel';
import { PageBox, PagePoint } from './PdfLayout';
import { isLineMark, MARK_HIGHLIGHT, markLine } from './MarkKinds';
import { MAX_PAGE_PX, PageBitmap, PdfSession } from './PdfSession';
import { charAt, posAt, select, TextPos, TextSelection, wordAt } from './PdfText';
import { FieldBox, PdfViewController } from './PdfViewController';
import { addLoopPoint, LoopPoint, loopArea } from './ReaderFlow4b';
import { PenPressure } from '../common/PenPressure';
import { aiTextMenu } from '../ai/AiTextMenu';
import {
  InkButton, InkButtonVariant, InkFormFieldCheck, InkFormFieldFrame, InkFormFieldRadio, InkFormFieldText
} from 'inkdesign';

// The continuous PDF view on one viewport-sized canvas pair (DOC-01, 02, 03, 05, 10, 14, 15):
// the dry canvas draws the visible pages (bitmap or tile from the core or PDF Kit, margin paper,
// highlights, search hits, ink as vectors so it stays sharp at any zoom), the wet one the live
// stroke, eraser trail, lasso, text selection and excerpt area. Fingers scroll, fling and pinch;
// the pen (or a finger with finger drawing on) uses the tool. Form fields are ArkUI controls
// placed over the page. Page content never mirrors in right-to-left layouts.

enum Mode {
  None,
  Ink,
  Erase,
  Lasso,
  MoveSelection,
  SelectText,
  DragHandle,
  Excerpt
}

const PALM_GUARD_MS = 300;
const LONG_PRESS_MS = 500;
const TAP_MAX_MS = 250;
const TAP_MOVE_VP = 10;
const HANDLE_VP = 22;
const FLING_FRICTION = 0.92;

class Finger {
  x: number;
  y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

@Component
export struct PdfCanvas {
  @StorageProp('inkstead.colorMode') @Watch('redrawAll') colorMode: number = DEFAULT_COLOR_MODE;
  controller: PdfViewController = new PdfViewController();
  /** 'text', 'excerpt', a pen tool, 'eraser' or 'lasso'. */
  @Prop @Watch('onToolChange') tool: string = 'text';
  @Prop color: string = INK_BLACK_CORE;
  /** Flow 4 P1 (Ali, 26 Nov 2026): the pen a stylus writes with while reading (tool 'text'); the stylus writes in every mode. */
  @Prop readingPen: string = 'ballpoint';
  @Prop penWidth: number = 2.2;
  @Prop eraserPartial: boolean = false;
  @Prop eraserRadius: number = 8;
  /** Settings › PDF and ePub › Two-finger tap: 'undo', 'pages' (show or hide the pages) or 'nothing'. */
  @Prop twoFingerTap: string = 'undo';
  /** Settings › PDF and ePub › Page turn: 'scroll', or 'pages' (a drag settles on the next or previous page). */
  @Prop pageTurn: string = 'scroll';
  /** Bumped by the screen when highlights, hits or margins change. */
  @Prop @Watch('redrawAll') version: number = 0;
  @Prop @Watch('updateFields') showFields: boolean = true;
  onPageChanged: (page: number) => void = () => {
  };
  /** A text selection is ready (or cleared, page -1); x and y are where to show the menu, in vp. */
  onSelection: (sel: TextSelection | undefined, page: number, x: number, y: number) => void = () => {
  };
  onExcerpt: (page: number, rect: DocRect, x: number, y: number) => void = () => {
  };
  onTapHighlight: (h: Highlight, x: number, y: number) => void = () => {
  };
  onInkChanged: () => void = () => {
  };
  onTogglePages: () => void = () => {
  };
  onPointerDown: () => void = () => {
  };
  onFieldValue: (field: FormField, value: string) => void = () => {
  };

  @State fields: FieldBox[] = [];
  @State lassoCount: number = 0;

  private dry: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private wet: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private dryReady: boolean = false;
  private wetReady: boolean = false;
  private paths: Map<string, Path2D> = new Map();
  private shownPage: number = -1;

  // Pointer
  private mode: Mode = Mode.None;
  private drawId: number = -1;
  private drawPage: number = -1;
  private drawStartNs: number = 0;
  private penDown: boolean = false;
  private penUpAt: number = 0;
  private points: InkPoint[] = [];
  private style: StrokeStyle = { tool: 'ballpoint', color: INK_BLACK_CORE, width: 2.2 };
  private lassoPoly: number[] = [];
  private selection: string[] = [];
  private selectionBox: DocRect | undefined = undefined;
  private selectionPage: number = -1;
  private dragFrom: PagePoint | undefined = undefined;
  private dragOffset: number[] = [0, 0];

  // Text selection and excerpt
  private textSel: TextSelection | undefined = undefined;
  private textPage: number = -1;
  private textAnchor: TextPos | undefined = undefined;
  private dragHandleEnd: boolean = true;
  private excerptStart: PagePoint | undefined = undefined;
  private excerptRect: DocRect | undefined = undefined;
  /** Margin A3: the loop the excerpt pen draws, in page points; empty for a dragged rectangle. */
  private excerptLoop: LoopPoint[] = [];

  // Fingers
  private fingers: Map<number, Finger> = new Map();
  private gestureDist: number = 0;
  private gestureZoom: number = 1;
  private lastMid: Finger = new Finger(0, 0);
  private downAt: number = 0;
  private downPoint: Finger = new Finger(0, 0);
  private moved: boolean = false;
  private maxFingers: number = 0;
  private longPressTimer: number = -1;
  private velocity: number[] = [0, 0];
  private lastMoveMs: number = 0;
  private flingTimer: number = -1;
  /** The page in view when the finger went down (page by page). */
  private downPage: number = 0;
  private renderTimer: number = -1;

  aboutToAppear(): void {
    this.controller.redraw = () => this.redrawAll();
    this.controller.clearSelection = () => this.clearTextSelection(true);
  }

  aboutToDisappear(): void {
    this.stopFling();
    clearTimeout(this.longPressTimer);
    clearTimeout(this.renderTimer);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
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
        .id('pdfCanvas')

      ForEach(this.fields, (box: FieldBox) => {
        PdfFormField({
          box: box,
          shown: this.showFields,
          onValue: (field: FormField, value: string) => this.onFieldValue(field, value),
          onNext: (field: FormField) => this.focusFieldAfter(field)
        })
      }, (box: FieldBox) => box.field.id)

      if (this.lassoCount > 0) {
        Row() {
          InkButton({
            label: $r('app.string.delete'),
            variant: InkButtonVariant.QUIET_DANGER,
            onTap: () => this.deleteLassoSelection()
          })
          InkButton({
            label: $r('app.string.done'),
            variant: InkButtonVariant.QUIET,
            onTap: () => this.clearLasso()
          })
        }
        .borderRadius(999)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline })
        .margin({ top: 12 })
        .position({ x: '50%', y: 0 })
        .translate({ x: '-50%' })
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .direction(Direction.Ltr)
    .backgroundColor(this.c().surfaceSunken)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      this.controller.layout.setView(newArea.width as number, newArea.height as number);
      this.redrawAll();
    })
  }

  // Drawing

  redrawAll(): void {
    this.redrawDry();
    this.redrawWet();
    this.updateFields();
    const page = this.controller.layout.currentPage();
    if (page !== this.shownPage) {
      this.shownPage = page;
      this.onPageChanged(page);
    }
    this.controller.viewMoved();
  }

  onToolChange(): void {
    if (this.tool !== 'lasso') {
      this.clearLasso();
    }
    if (this.tool !== 'excerpt') {
      this.excerptRect = undefined;
      this.excerptLoop = [];
    }
    this.redrawWet();
  }

  private session(): PdfSession | undefined {
    return this.controller.session;
  }

  private redrawDry(): void {
    const l = this.controller.layout;
    if (!this.dryReady || l.viewW <= 0) {
      return;
    }
    const ctx = this.dry;
    const colors = this.c();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, l.viewW, l.viewH);
    const s = this.session();
    if (s === undefined) {
      return;
    }
    const paint = this.paperPaint();
    const visible = l.visiblePages();
    for (const page of visible) {
      this.paintPage(ctx, s, l.boxes[page], paint, colors);
    }
    s.trimBitmaps(visible);
    this.scheduleRenders(visible);
  }

  private paintPage(ctx: CanvasRenderingContext2D, s: PdfSession, b: PageBox, paint: PagePaint, colors: ThemeColors): void {
    const l = this.controller.layout;
    const k = l.scale();
    const vx = l.toViewX(b.x);
    const vy = l.toViewY(b.y);
    const hair = px2vp(1);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    // Paper for the page and its margin.
    ctx.fillStyle = paint.page;
    ctx.fillRect(vx, vy, (b.width + b.margin) * k, b.height * k);
    if (b.margin > 0) {
      ctx.save();
      ctx.setTransform(k, 0, 0, k, vx + b.width * k, vy);
      ctx.beginPath();
      ctx.rect(0, 0, b.margin, b.height);
      ctx.clip();
      drawTemplate(ctx, 'lined', b.margin, b.height, paint.templateLine, hair / k);
      ctx.restore();
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.strokeStyle = paint.templateLine;
      ctx.lineWidth = hair;
      ctx.beginPath();
      ctx.moveTo(vx + b.width * k, vy);
      ctx.lineTo(vx + b.width * k, vy + b.height * k);
      ctx.stroke();
    }
    // The page itself: a bitmap, a sharp tile when zoomed in, or sample text in the stub.
    const bmp = s.cachedBitmap(b.page, this.wantedScale(b));
    if (bmp !== undefined) {
      ctx.drawImage(bmp.map, vx, vy, b.width * k, b.height * k);
    } else if (!s.canRender()) {
      this.drawStubText(ctx, s.pageText(b.page), vx, vy, k, colors);
    }
    const visible = l.visibleRect(b.page);
    if (visible !== undefined && s.canTile()) {
      const tile = s.cachedTile(b.page, visible, this.tileScale());
      if (tile !== undefined) {
        ctx.drawImage(tile.map, vx + tile.rect.x * k, vy + tile.rect.y * k, tile.rect.width * k, tile.rect.height * k);
      }
    }
    // Highlights under the ink, then search hits.
    ctx.setTransform(k, 0, 0, k, vx, vy);
    for (const h of s.highlightsOn(b.page)) {
      const kind = h.kind ?? MARK_HIGHLIGHT;
      // Mark A1: an underline or strikethrough is a line in its own color, at full strength.
      ctx.fillStyle = isLineMark(kind) ? highlightFill(h.color, 0.95) : highlightFill(h.color, 0.38);
      for (const r of h.rects) {
        const d = isLineMark(kind) ? markLine(r, kind) : r;
        ctx.fillRect(d.x, d.y, d.width, d.height);
      }
      if (h.note.length > 0 && h.rects.length > 0) {
        this.drawNoteMark(ctx, b, h.rects[0], k, colors);
      }
    }
    this.drawHits(ctx, b.page, k, colors);
    // Ink: highlighter strokes first so pen ink sits on top.
    // Only pages in view load their ink file (DOC-14).
    const strokes = s.strokes(b.page);
    for (const st of strokes) {
      if (st.style.tool === 'highlighter') {
        this.fillStroke(ctx, st, paint, colors);
      }
    }
    for (const st of strokes) {
      if (st.style.tool !== 'highlighter') {
        this.fillStroke(ctx, st, paint, colors);
      }
    }
    // Hairline edge of the page.
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.strokeStyle = paint.edge;
    ctx.lineWidth = hair;
    ctx.strokeRect(vx, vy, b.width * k, b.height * k);
  }

  private drawStubText(ctx: CanvasRenderingContext2D, runs: TextRun[], vx: number, vy: number, k: number,
    colors: ThemeColors): void {
    ctx.save();
    ctx.setTransform(k, 0, 0, k, vx, vy);
    ctx.fillStyle = '#202020'; // ink-content: the text of a stub PDF page, as printed
    ctx.textBaseline = 'top';
    for (const run of runs) {
      if (run.rects.length === 0) {
        continue;
      }
      const r = run.rects[0];
      ctx.font = `${(r.height * 0.8 * vp2px(1)).toFixed(1)}px sans-serif`;
      if (run.rects.length === run.text.length) {
        for (let i = 0; i < run.text.length; i++) {
          ctx.fillText(run.text.charAt(i), run.rects[i].x, run.rects[i].y + r.height * 0.1);
        }
      } else {
        ctx.fillText(run.text, r.x, r.y + r.height * 0.1);
      }
    }
    ctx.restore();
  }

  private drawNoteMark(ctx: CanvasRenderingContext2D, b: PageBox, r: DocRect, k: number, colors: ThemeColors): void {
    // A small note icon in the page's right margin, level with the highlight (DOC-03 step 5).
    const x = b.width - 14;
    const y = r.y;
    ctx.fillStyle = colors.accent;
    ctx.fillRect(x, y, 9, 9);
    ctx.fillStyle = colors.onAccent;
    ctx.fillRect(x + 2, y + 3, 5, 0.9);
    ctx.fillRect(x + 2, y + 5.5, 5, 0.9);
  }

  private drawHits(ctx: CanvasRenderingContext2D, page: number, k: number, colors: ThemeColors): void {
    const hits = this.controller.hits;
    for (let i = 0; i < hits.length; i++) {
      const h: DocHit = hits[i];
      if (h.page !== page) {
        continue;
      }
      const active = i === this.controller.activeHit;
      ctx.fillStyle = active ? 'rgba(255,149,0,0.45)' : 'rgba(255,204,0,0.30)';
      ctx.strokeStyle = active ? colors.warning : 'rgba(0,0,0,0)';
      ctx.lineWidth = 1 / k;
      for (const r of h.rects) {
        ctx.fillRect(r.x, r.y, r.width, r.height);
        if (active) {
          ctx.strokeRect(r.x, r.y, r.width, r.height);
        }
      }
    }
    const flash = this.controller.flash;
    if (flash !== undefined && flash.page === page && Date.now() < flash.untilMs) {
      ctx.strokeStyle = colors.accent;
      ctx.lineWidth = 2 / k;
      ctx.setLineDash([6 / k, 4 / k]);
      ctx.strokeRect(flash.rect.x, flash.rect.y, flash.rect.width, flash.rect.height);
      ctx.setLineDash([]);
    }
  }

  private fillStroke(ctx: CanvasRenderingContext2D, st: StrokeView, paint: PagePaint, colors: ThemeColors): void {
    let path = this.paths.get(st.id);
    if (path === undefined) {
      path = this.outlinePath(st.outline);
      this.paths.set(st.id, path);
    }
    ctx.fillStyle = inkDisplayColor(st.style.color, st.opacity, st.style.tool, paint, colors);
    if (this.selectionPage >= 0 && this.selection.indexOf(st.id) >= 0 && this.mode === Mode.MoveSelection) {
      ctx.save();
      ctx.translate(this.dragOffset[0], this.dragOffset[1]);
      ctx.fill(path);
      ctx.restore();
      return;
    }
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
    const l = this.controller.layout;
    if (!this.wetReady || l.viewW <= 0) {
      return;
    }
    const ctx = this.wet;
    const colors = this.c();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, l.viewW, l.viewH);
    const k = l.scale();
    const box = (page: number): PageBox | undefined => page >= 0 && page < l.boxes.length ? l.boxes[page] : undefined;
    // Live stroke, eraser, lasso on the page they started on.
    const b = box(this.drawPage);
    if (b !== undefined) {
      ctx.setTransform(k, 0, 0, k, l.toViewX(b.x), l.toViewY(b.y));
      if (this.mode === Mode.Ink && this.points.length > 0) {
        const tail = predictTail(this.points);
        const pts = tail === undefined ? this.points : this.points.concat([tail]);
        ctx.fillStyle = inkDisplayColor(this.style.color, this.style.tool === 'highlighter' ? 0.35 : 1,
          this.style.tool, this.paperPaint(), colors);
        ctx.fill(this.outlinePath(strokeOutline(this.style, pts)));
      } else if (this.mode === Mode.Erase && this.points.length > 0) {
        const last = this.points[this.points.length - 1];
        ctx.strokeStyle = colors.outlineStrong;
        ctx.lineWidth = 1 / k;
        ctx.beginPath();
        ctx.arc(last.x, last.y, this.eraserRadius, 0, Math.PI * 2);
        ctx.stroke();
      } else if (this.mode === Mode.Lasso && this.lassoPoly.length >= 4) {
        ctx.strokeStyle = colors.lasso;
        ctx.lineWidth = 1.5 / k;
        ctx.setLineDash([6 / k, 4 / k]);
        ctx.beginPath();
        ctx.moveTo(this.lassoPoly[0], this.lassoPoly[1]);
        for (let i = 2; i + 1 < this.lassoPoly.length; i += 2) {
          ctx.lineTo(this.lassoPoly[i], this.lassoPoly[i + 1]);
        }
        ctx.closePath();
        ctx.stroke();
        ctx.setLineDash([]);
      }
    }
    // Lasso selection box.
    const sb = box(this.selectionPage);
    const selBox = this.selectionBox;
    if (sb !== undefined && selBox !== undefined) {
      ctx.setTransform(k, 0, 0, k, l.toViewX(sb.x), l.toViewY(sb.y));
      ctx.strokeStyle = colors.lasso;
      ctx.lineWidth = 1.5 / k;
      ctx.setLineDash([6 / k, 4 / k]);
      ctx.strokeRect(selBox.x + this.dragOffset[0], selBox.y + this.dragOffset[1], selBox.width, selBox.height);
      ctx.setLineDash([]);
    }
    // Text selection with its two handles.
    const tb = box(this.textPage);
    const sel = this.textSel;
    if (tb !== undefined && sel !== undefined && sel.rects.length > 0) {
      ctx.setTransform(k, 0, 0, k, l.toViewX(tb.x), l.toViewY(tb.y));
      ctx.fillStyle = 'rgba(0,104,122,0.22)';
      for (const r of sel.rects) {
        ctx.fillRect(r.x, r.y, r.width, r.height);
      }
      const first = sel.rects[0];
      const last = sel.rects[sel.rects.length - 1];
      ctx.fillStyle = colors.accent;
      this.handle(ctx, first.x, first.y, first.height, k);
      this.handle(ctx, last.x + last.width, last.y, last.height, k);
    }
    // Excerpt area: the loop as drawn (Margin A3), or the rectangle.
    const eb = box(this.textPage);
    const ex = this.excerptRect;
    const loop = this.excerptLoop;
    if (eb !== undefined && loop.length > 1 && this.controller.excerptLoop) {
      ctx.setTransform(k, 0, 0, k, l.toViewX(eb.x), l.toViewY(eb.y));
      const path = new Path2D();
      path.moveTo(loop[0].x, loop[0].y);
      for (let i = 1; i < loop.length; i++) {
        path.lineTo(loop[i].x, loop[i].y);
      }
      if (this.mode !== Mode.Excerpt) {
        path.closePath();
        ctx.fillStyle = 'rgba(0,104,122,0.08)';
        ctx.fill(path);
      }
      ctx.strokeStyle = colors.accent;
      ctx.lineWidth = 1.5 / k;
      ctx.setLineDash([6 / k, 4 / k]);
      ctx.stroke(path);
      ctx.setLineDash([]);
    } else if (eb !== undefined && ex !== undefined) {
      ctx.setTransform(k, 0, 0, k, l.toViewX(eb.x), l.toViewY(eb.y));
      ctx.fillStyle = 'rgba(0,104,122,0.08)';
      ctx.fillRect(ex.x, ex.y, ex.width, ex.height);
      ctx.strokeStyle = colors.accent;
      ctx.lineWidth = 1.5 / k;
      ctx.setLineDash([6 / k, 4 / k]);
      ctx.strokeRect(ex.x, ex.y, ex.width, ex.height);
      ctx.setLineDash([]);
    }
  }

  private handle(ctx: CanvasRenderingContext2D, x: number, y: number, h: number, k: number): void {
    ctx.fillRect(x - 1 / k, y, 2 / k, h);
    ctx.beginPath();
    ctx.arc(x, y + h + 4 / k, 4 / k, 0, Math.PI * 2);
    ctx.fill();
  }

  // Bitmaps (DOC-14): one bitmap per visible page at the view's resolution (capped), and a tile
  // for the visible part when zoomed in beyond that. Renders start when scrolling and zooming
  // pause, so a fling does not queue work for pages it passes.

  private wantedScale(b: PageBox): number {
    const k = this.controller.layout.scale() * vp2px(1);
    const long = Math.max(b.width, b.height);
    const capped = Math.min(k, MAX_PAGE_PX / Math.max(1, long));
    // Steps of about 1.4 so small zoom changes reuse the bitmap.
    const step = Math.pow(2, Math.round(Math.log2(Math.max(0.05, capped)) * 2) / 2);
    return Math.min(step, MAX_PAGE_PX / Math.max(1, long));
  }

  private tileScale(): number {
    return this.controller.layout.scale() * vp2px(1);
  }

  private scheduleRenders(visible: number[]): void {
    clearTimeout(this.renderTimer);
    this.renderTimer = setTimeout(() => this.requestRenders(visible), this.fingers.size > 0 ? 160 : 60);
  }

  private requestRenders(visible: number[]): void {
    const s = this.session();
    const l = this.controller.layout;
    if (s === undefined || !s.canRender()) {
      return;
    }
    for (const page of visible) {
      const b = l.boxes[page];
      const want = this.wantedScale(b);
      const have = s.cachedBitmap(page, want);
      if (have === undefined || Math.abs(have.scale - want) / want > 0.2) {
        s.requestBitmap(page, want, () => this.redrawDry());
      }
      const wantTile = this.tileScale();
      const rect = l.visibleRect(page);
      if (rect !== undefined && s.canTile() && wantTile > want * 1.3) {
        // A little extra around the visible part so small pans stay sharp.
        const pad = 64 / l.scale();
        const area = clipToPage({
          x: rect.x - pad, y: rect.y - pad, width: rect.width + 2 * pad, height: rect.height + 2 * pad
        }, { width: b.width, height: b.height });
        if (s.cachedTile(page, rect, wantTile) === undefined) {
          s.requestTile(page, wantTile, area, () => this.redrawDry());
        }
      }
    }
  }

  // Form fields (DOC-15)

  /** Next on the keyboard: the field after this one on the page, in the form's order. */
  private focusFieldAfter(field: FormField): void {
    const i = this.fields.findIndex((b: FieldBox) => b.field.id === field.id);
    const next = i >= 0 && i + 1 < this.fields.length ? this.fields[i + 1] : undefined;
    if (next !== undefined) {
      focusControl.requestFocus(pdfFieldId(next.field));
    }
  }

  updateFields(): void {
    const s = this.session();
    const l = this.controller.layout;
    // Highlight fields only draws the edges; the fields stay fillable either way (pdf-form-field.json).
    if (s === undefined || l.viewW <= 0) {
      if (this.fields.length > 0) {
        this.fields = [];
      }
      return;
    }
    const k = l.scale();
    const next: FieldBox[] = [];
    const known = new Map<string, FieldBox>();
    this.fields.forEach((f: FieldBox) => known.set(f.field.id, f));
    for (const page of l.visiblePages()) {
      const b = l.boxes[page];
      for (const field of s.formFields(page)) {
        let box = known.get(field.id);
        if (box === undefined) {
          box = new FieldBox(field);
        } else {
          box.field = field;
        }
        box.x = l.toViewX(b.x + field.rect.x);
        box.y = l.toViewY(b.y + field.rect.y);
        box.width = Math.max(12, field.rect.width * k);
        box.height = Math.max(12, field.rect.height * k);
        box.fontSize = Math.max(9, Math.min(28, field.rect.height * k * 0.6));
        next.push(box);
      }
    }
    const same = next.length === this.fields.length &&
      next.every((b: FieldBox, i: number) => this.fields[i] === b);
    if (!same) {
      this.fields = next;
    }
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
        this.stopFling();
        if (isPen) {
          DeviceSettings.markPenSeen();
          this.fingers.clear();
          this.startTool(event, touch, true);
        } else if (isMouse || (this.fingers.size === 0 && this.fingerUsesTool(touch))) {
          this.startTool(event, touch, false);
        } else {
          this.fingerDown(event, touch);
        }
        break;
      case TouchType.Move:
        if (this.drawId >= 0 && (touch.id === this.drawId || isPen || isMouse)) {
          this.moveTool(event);
        } else {
          this.fingerMove(event);
        }
        break;
      case TouchType.Up:
        if (touch.id === this.drawId) {
          this.endTool(false);
        } else {
          this.fingerUp(touch);
        }
        break;
      case TouchType.Cancel:
        if (touch.id === this.drawId) {
          this.endTool(this.mode !== Mode.Ink);
        }
        this.fingers.clear();
        clearTimeout(this.longPressTimer);
        break;
      default:
        break;
    }
  }

  /** A finger uses the tool when finger drawing is on, or when it grabs a handle or selection. */
  private fingerUsesTool(touch: TouchObject): boolean {
    if (this.penDown || Date.now() - this.penUpAt < PALM_GUARD_MS) {
      return false;
    }
    if (this.nearHandle(touch.x, touch.y) >= 0 || this.inLassoBox(touch.x, touch.y)) {
      return true;
    }
    return DeviceSettings.fingerDraws() && this.tool !== 'text';
  }

  private startTool(event: TouchEvent, touch: TouchObject, isPen: boolean): void {
    const l = this.controller.layout;
    const handle = this.nearHandle(touch.x, touch.y);
    if (handle >= 0 && this.textSel !== undefined) {
      this.drawId = touch.id;
      this.penDown = isPen;
      this.mode = Mode.DragHandle;
      this.drawPage = this.textPage;
      this.dragHandleEnd = handle === 1;
      // Keep the other end fixed.
      this.textAnchor = this.dragHandleEnd ? this.textSel.start : this.textSel.end;
      return;
    }
    const hit = l.hit(touch.x, touch.y, 0);
    if (hit === undefined) {
      return;
    }
    this.drawId = touch.id;
    this.drawPage = hit.page;
    this.penDown = isPen;
    this.drawStartNs = event.timestamp;
    this.points = [];
    // A stylus writes even while reading; a finger selects text there.
    const tool = isPen && this.tool === 'text' ? this.readingPen : this.tool;
    switch (tool) {
      case 'text': {
        this.clearTextSelection(false);
        const runs = this.session()?.pageText(hit.page) ?? [];
        const pos = posAt(runs, hit.x, hit.y);
        if (pos === undefined) {
          this.mode = Mode.None;
          this.drawId = -1;
          this.onSelection(undefined, -1, 0, 0);
          return;
        }
        this.mode = Mode.SelectText;
        this.textPage = hit.page;
        this.textAnchor = pos;
        break;
      }
      case 'excerpt':
        this.clearTextSelection(false);
        this.mode = Mode.Excerpt;
        this.textPage = hit.page;
        this.excerptStart = hit;
        this.excerptRect = rectFromPoints(hit.x, hit.y, hit.x, hit.y);
        this.excerptLoop = this.controller.excerptLoop ? [{ x: hit.x, y: hit.y }] : [];
        break;
      case 'lasso':
        if (this.selectionPage === hit.page && this.selectionBox !== undefined &&
          rectContains(this.selectionBox, hit.x, hit.y)) {
          this.mode = Mode.MoveSelection;
          this.dragFrom = hit;
          this.dragOffset = [0, 0];
        } else {
          this.clearLasso();
          this.mode = Mode.Lasso;
          this.lassoPoly = [hit.x, hit.y];
        }
        break;
      case 'eraser':
        this.mode = Mode.Erase;
        this.session()?.strokes(hit.page);
        this.points.push(this.inkPoint(event, touch.x, touch.y, event.timestamp, event.pressure));
        break;
      default:
        this.mode = Mode.Ink;
        this.session()?.strokes(hit.page);
        this.style = { tool: tool as PenTool, color: this.color, width: this.penWidth };
        this.points.push(this.inkPoint(event, touch.x, touch.y, event.timestamp, event.pressure));
        break;
    }
    this.redrawWet();
  }

  private moveTool(event: TouchEvent): void {
    for (const h of event.getHistoricalPoints()) {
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

  private addSample(event: TouchEvent, x: number, y: number, ns: number, pressure: number): void {
    if (this.drawPage < 0) {
      return;
    }
    const p = this.controller.layout.onPage(this.drawPage, x, y);
    switch (this.mode) {
      case Mode.Ink:
      case Mode.Erase: {
        const last = this.points[this.points.length - 1];
        if (last !== undefined && last.x === p.x && last.y === p.y) {
          return;
        }
        this.points.push(this.inkPoint(event, x, y, ns, pressure));
        break;
      }
      case Mode.Lasso:
        this.lassoPoly.push(p.x, p.y);
        break;
      case Mode.MoveSelection: {
        const from = this.dragFrom;
        if (from !== undefined) {
          this.dragOffset = [p.x - from.x, p.y - from.y];
          this.redrawDry();
        }
        break;
      }
      case Mode.SelectText:
      case Mode.DragHandle: {
        const runs = this.session()?.pageText(this.drawPage) ?? [];
        const pos = posAt(runs, p.x, p.y);
        const anchor = this.textAnchor;
        if (pos !== undefined && anchor !== undefined) {
          this.textSel = select(runs, anchor, pos);
        }
        break;
      }
      case Mode.Excerpt: {
        const start = this.excerptStart;
        if (this.controller.excerptLoop) {
          this.excerptLoop = addLoopPoint(this.excerptLoop, { x: p.x, y: p.y });
          this.excerptRect = loopArea(this.excerptLoop, 0);
        } else if (start !== undefined) {
          this.excerptRect = rectFromPoints(start.x, start.y, p.x, p.y);
        }
        break;
      }
      default:
        break;
    }
  }

  private endTool(discard: boolean): void {
    const s = this.session();
    const page = this.drawPage;
    const mode = this.mode;
    if (s !== undefined && page >= 0 && !discard) {
      switch (mode) {
        case Mode.Ink:
          s.addStroke(page, this.style, this.points);
          this.onInkChanged();
          break;
        case Mode.Erase:
          s.erase(page, this.points, this.eraserRadius, this.eraserPartial);
          this.onInkChanged();
          break;
        case Mode.Lasso:
          this.finishLasso(s, page);
          break;
        case Mode.MoveSelection:
          this.finishMove(s, page);
          break;
        case Mode.SelectText:
        case Mode.DragHandle:
          this.reportSelection();
          break;
        case Mode.Excerpt:
          this.finishExcerpt(s, page);
          break;
        default:
          break;
      }
    }
    if (this.penDown) {
      this.penUpAt = Date.now();
    }
    this.mode = Mode.None;
    this.drawId = -1;
    this.penDown = false;
    this.points = [];
    this.lassoPoly = [];
    this.redrawAll();
  }

  private finishLasso(s: PdfSession, page: number): void {
    const ids = s.selectLasso(page, this.lassoPoly);
    this.setLasso(s, page, ids);
  }

  private setLasso(s: PdfSession, page: number, ids: string[]): void {
    this.selection = ids;
    this.selectionPage = ids.length > 0 ? page : -1;
    let box: DocRect | undefined = undefined;
    for (const st of s.strokes(page)) {
      if (ids.indexOf(st.id) < 0) {
        continue;
      }
      const r = st.bbox;
      const pad = st.style.width / 2 + 2;
      const x0 = r.x - pad;
      const y0 = r.y - pad;
      const x1 = r.x + r.width + pad;
      const y1 = r.y + r.height + pad;
      box = box === undefined ? { x: x0, y: y0, width: x1 - x0, height: y1 - y0 } :
        rectFromPoints(Math.min(box.x, x0), Math.min(box.y, y0), Math.max(box.x + box.width, x1),
          Math.max(box.y + box.height, y1));
    }
    this.selectionBox = ids.length > 0 ? box : undefined;
    this.dragOffset = [0, 0];
    this.lassoCount = ids.length;
  }

  private finishMove(s: PdfSession, page: number): void {
    const dx = this.dragOffset[0];
    const dy = this.dragOffset[1];
    this.dragFrom = undefined;
    if (Math.abs(dx) < 0.01 && Math.abs(dy) < 0.01) {
      this.dragOffset = [0, 0];
      return;
    }
    const m: Affine = translation(dx, dy);
    const ids = s.transform(page, this.selection, m);
    this.paths.clear();
    this.setLasso(s, page, ids);
    this.onInkChanged();
  }

  private deleteLassoSelection(): void {
    const s = this.session();
    if (s !== undefined && this.selectionPage >= 0) {
      s.deleteStrokes(this.selectionPage, this.selection);
      this.onInkChanged();
    }
    this.clearLasso();
    this.redrawAll();
  }

  private clearLasso(): void {
    this.selection = [];
    this.selectionBox = undefined;
    this.selectionPage = -1;
    this.dragOffset = [0, 0];
    this.lassoCount = 0;
    this.redrawWet();
  }

  private inLassoBox(vx: number, vy: number): boolean {
    const box = this.selectionBox;
    if (box === undefined || this.selectionPage < 0) {
      return false;
    }
    const p = this.controller.layout.onPage(this.selectionPage, vx, vy);
    return rectContains(box, p.x, p.y);
  }

  private finishExcerpt(s: PdfSession, page: number): void {
    const rect = this.excerptRect;
    const b = this.controller.layout.boxes[page];
    if (rect === undefined || b === undefined) {
      return;
    }
    const clipped = clipToPage(rect, { width: b.width, height: b.height });
    if (clipped.width < 8 || clipped.height < 8) {
      this.excerptRect = undefined;
      this.excerptLoop = [];
      return;
    }
    this.excerptRect = clipped;
    const l = this.controller.layout;
    this.onExcerpt(page, clipped, l.toViewX(b.x + clipped.x + clipped.width / 2), l.toViewY(b.y + clipped.y));
  }

  private reportSelection(): void {
    const sel = this.textSel;
    const page = this.textPage;
    const l = this.controller.layout;
    if (sel === undefined || sel.rects.length === 0 || page < 0) {
      this.onSelection(undefined, -1, 0, 0);
      return;
    }
    const b = l.boxes[page];
    const first = sel.rects[0];
    this.onSelection(sel, page, l.toViewX(b.x + first.x + first.width / 2), l.toViewY(b.y + first.y));
  }

  clearTextSelection(notify: boolean): void {
    const had = this.textSel !== undefined || this.excerptRect !== undefined;
    this.textSel = undefined;
    this.textAnchor = undefined;
    this.excerptRect = undefined;
    this.excerptLoop = [];
    if (notify && had) {
      this.onSelection(undefined, -1, 0, 0);
    }
    this.redrawWet();
  }

  /** 0 for the start handle, 1 for the end handle, -1 for neither. */
  private nearHandle(vx: number, vy: number): number {
    const sel = this.textSel;
    const l = this.controller.layout;
    if (sel === undefined || sel.rects.length === 0 || this.textPage < 0) {
      return -1;
    }
    const b = l.boxes[this.textPage];
    const first = sel.rects[0];
    const last = sel.rects[sel.rects.length - 1];
    const sx = l.toViewX(b.x + first.x);
    const sy = l.toViewY(b.y + first.y + first.height);
    const ex = l.toViewX(b.x + last.x + last.width);
    const ey = l.toViewY(b.y + last.y + last.height);
    if (Math.hypot(vx - ex, vy - ey) <= HANDLE_VP) {
      return 1;
    }
    return Math.hypot(vx - sx, vy - sy) <= HANDLE_VP ? 0 : -1;
  }

  // Fingers: scroll with fling, pinch to zoom, long press selects a word, tap on a highlight.

  private fingerDown(event: TouchEvent, touch: TouchObject): void {
    if (this.penDown || Date.now() - this.penUpAt < PALM_GUARD_MS) {
      return;
    }
    if (this.fingers.size === 0) {
      this.downAt = Date.now();
      this.downPoint = new Finger(touch.x, touch.y);
      this.downPage = this.controller.layout.currentPage();
      this.moved = false;
      this.maxFingers = 0;
      this.velocity = [0, 0];
      this.lastMoveMs = Date.now();
      clearTimeout(this.longPressTimer);
      this.longPressTimer = setTimeout(() => this.longPress(), LONG_PRESS_MS);
    } else {
      clearTimeout(this.longPressTimer);
    }
    for (const t of event.touches) {
      this.fingers.set(t.id, new Finger(t.x, t.y));
    }
    this.fingers.set(touch.id, new Finger(touch.x, touch.y));
    this.maxFingers = Math.max(this.maxFingers, this.fingers.size);
    this.beginGesture();
  }

  private beginGesture(): void {
    const pts = Array.from(this.fingers.values());
    this.lastMid = this.mid(pts);
    this.gestureDist = pts.length >= 2 ? Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y) : 0;
    this.gestureZoom = this.controller.layout.zoom;
  }

  private fingerMove(event: TouchEvent): void {
    if (this.fingers.size === 0) {
      return;
    }
    for (const t of event.touches) {
      if (this.fingers.has(t.id)) {
        this.fingers.set(t.id, new Finger(t.x, t.y));
      }
    }
    const pts = Array.from(this.fingers.values());
    const m = this.mid(pts);
    if (Math.hypot(m.x - this.downPoint.x, m.y - this.downPoint.y) > TAP_MOVE_VP) {
      this.moved = true;
      clearTimeout(this.longPressTimer);
    }
    const l = this.controller.layout;
    if (pts.length >= 2 && this.gestureDist > 0) {
      const dist = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y);
      l.zoomAround(this.gestureZoom * dist / this.gestureDist, m.x, m.y);
    }
    const dx = this.lastMid.x - m.x;
    const dy = this.lastMid.y - m.y;
    l.scrollBy(dx, dy);
    const now = Date.now();
    const dt = Math.max(1, now - this.lastMoveMs);
    this.velocity = [dx / dt * 16, dy / dt * 16];
    this.lastMoveMs = now;
    this.lastMid = m;
    this.redrawAll();
  }

  private fingerUp(touch: TouchObject): void {
    if (!this.fingers.has(touch.id)) {
      return;
    }
    this.fingers.delete(touch.id);
    if (this.fingers.size > 0) {
      this.beginGesture();
      return;
    }
    clearTimeout(this.longPressTimer);
    const quick = Date.now() - this.downAt <= TAP_MAX_MS && !this.moved;
    if (quick && this.maxFingers === 2) {
      // Settings › PDF and ePub: a two-finger tap shows or hides the pages, or does nothing.
      if (this.twoFingerTap === 'pages') {
        this.onTogglePages();
        return;
      }
      if (this.twoFingerTap === 'nothing') {
        return;
      }
      // PEN-05: a two-finger tap undoes.
      const page = this.session()?.undo() ?? -1;
      if (page >= 0) {
        this.paths.clear();
        this.onInkChanged();
        this.redrawAll();
      }
      return;
    }
    if (!this.moved && this.maxFingers === 1) {
      this.tap(touch.x, touch.y);
      return;
    }
    if (this.pageTurn === 'pages' && this.maxFingers === 1 && this.controller.layout.zoom <= 1.01) {
      this.turnPage(touch.y);
      return;
    }
    if (Date.now() - this.lastMoveMs < 80 && Math.hypot(this.velocity[0], this.velocity[1]) > 2) {
      this.fling();
    } else {
      this.redrawAll();
    }
  }

  private tap(vx: number, vy: number): void {
    const s = this.session();
    const l = this.controller.layout;
    const hit = l.hit(vx, vy, 0);
    if (s === undefined || hit === undefined) {
      this.clearTextSelection(true);
      return;
    }
    const slop = 4 / l.scale();
    for (const h of s.highlightsOn(hit.page)) {
      if (h.rects.some((r: DocRect) => rectHit(r, hit.x, hit.y, slop))) {
        this.onTapHighlight(h, vx, vy);
        return;
      }
    }
    this.clearTextSelection(true);
  }

  /** DOC-03: a long press selects the word under the finger. */
  private longPress(): void {
    if (this.moved || this.fingers.size !== 1) {
      return;
    }
    const s = this.session();
    const hit = this.controller.layout.hit(this.downPoint.x, this.downPoint.y, 0);
    if (s === undefined || hit === undefined) {
      return;
    }
    const runs = s.pageText(hit.page);
    const ch = charAt(runs, hit.x, hit.y, 2);
    const sel = ch === undefined ? undefined : wordAt(runs, ch);
    this.fingers.clear();
    if (sel === undefined) {
      return;
    }
    this.textSel = sel;
    this.textPage = hit.page;
    this.redrawWet();
    this.reportSelection();
  }

  private fling(): void {
    this.stopFling();
    this.flingTimer = setInterval(() => {
      this.velocity = [this.velocity[0] * FLING_FRICTION, this.velocity[1] * FLING_FRICTION];
      if (Math.hypot(this.velocity[0], this.velocity[1]) < 0.5) {
        this.stopFling();
        this.redrawAll();
        return;
      }
      this.controller.layout.scrollBy(this.velocity[0], this.velocity[1]);
      this.redrawAll();
    }, 16);
  }

  /**
   * Page by page: a drag of an eighth of the view, or a flick, turns to the next or the previous page; a shorter one
   * puts the page back. The page's top comes to the top of the view.
   */
  private turnPage(upY: number): void {
    this.stopFling();
    const l = this.controller.layout;
    const pulled = this.downPoint.y - upY;
    const flick = Date.now() - this.lastMoveMs < 80 ? this.velocity[1] : 0;
    let target = this.downPage;
    if (pulled > l.viewH / 8 || flick > 2) {
      target = this.downPage + 1;
    } else if (pulled < -l.viewH / 8 || flick < -2) {
      target = this.downPage - 1;
    }
    this.controller.goToPage(Math.max(0, Math.min(this.pageCountNow() - 1, target)), 0);
  }

  private pageCountNow(): number {
    return this.session()?.pageCount ?? 1;
  }

  private stopFling(): void {
    if (this.flingTimer >= 0) {
      clearInterval(this.flingTimer);
      this.flingTimer = -1;
    }
  }

  private mid(pts: Finger[]): Finger {
    if (pts.length === 0) {
      return new Finger(0, 0);
    }
    let x = 0;
    let y = 0;
    for (const p of pts) {
      x += p.x;
      y += p.y;
    }
    return new Finger(x / pts.length, y / pts.length);
  }

  private inkPoint(event: TouchEvent, x: number, y: number, ns: number, pressure: number): InkPoint {
    const p = this.controller.layout.onPage(this.drawPage, x, y);
    const angles = this.penDown ? tiltToAngles(event.tiltX ?? 0, event.tiltY ?? 0) : [Math.PI / 2, 0];
    return {
      x: p.x,
      y: p.y,
      pressure: this.penDown ? PenPressure.map(Math.max(0, Math.min(1, pressure))) : -1,
      altitude: angles[0],
      azimuth: angles[1],
      tMs: Math.max(0, Math.round((ns - this.drawStartNs) / 1e6))
    };
  }

  /** PDF pages are always paper colored; the PDF's own colors are never changed. */
  private paperPaint(): PagePaint {
    return pagePaint(this.c(), false, false);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The id of a form field's control, for Next and tests. */
export function pdfFieldId(field: FormField): string {
  return `pdfField-${field.id}`;
}

/**
 * One AcroForm field over the page: text input, checkbox or radio button (DOC-15). It keeps the
 * PDF's box and a font size from it; InkFormFieldFrame draws the lasso edge while Highlight fields
 * is on and the doubled edge with its ring on the field you are in (pdf-form-field.json). The
 * check, the dot and the caret are in the element's mark and caret colors.
 */
@Component
struct PdfFormField {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @ObjectLink box: FieldBox;
  @Prop shown: boolean = true;
  @State private focused: boolean = false;
  onValue: (field: FormField, value: string) => void = () => {
  };
  onNext: (field: FormField) => void = () => {
  };
  @State private text: string = '';

  aboutToAppear(): void {
    this.text = this.box.field.value;
  }

  build() {
    Stack() {
      InkFormFieldFrame({ focused: this.focused, shown: this.shown }) {
        if (this.box.field.kind === 'checkbox') {
          InkFormFieldCheck({
            on: this.box.field.value === 'true' || this.box.field.value === 'Yes' || this.box.field.value === 'On',
            name: this.box.field.id,
            boxSize: this.box.height,
            available: !this.box.field.readOnly,
            controlId: pdfFieldId(this.box.field),
            onFocusChange: (focused: boolean) => {
              this.focused = focused;
            },
            onToggle: (on: boolean) => this.onValue(this.box.field, on ? 'true' : 'false')
          })
        } else if (this.box.field.kind === 'radio') {
          InkFormFieldRadio({
            checked: this.box.field.value.length > 0 && this.box.field.value === this.optionValue(),
            value: this.optionValue(),
            group: this.box.field.name,
            boxSize: this.box.height,
            available: !this.box.field.readOnly,
            controlId: pdfFieldId(this.box.field),
            onFocusChange: (focused: boolean) => {
              this.focused = focused;
            },
            onChecked: () => this.onValue(this.box.field, this.optionValue())
          })
        } else {
          InkFormFieldText({
            value: this.text,
            textSize: this.box.fontSize,
            // The typed text sits on the PDF's white paper, not on the app's surface: the palette's
            // black in every theme (as Android), since the core gives no field text color.
            textColor: Ink.inkBlack,
            available: !this.box.field.readOnly,
            controlId: pdfFieldId(this.box.field),
            editMenu: aiTextMenu(),
            onValue: (value: string) => {
              this.text = value;
            },
            onNext: () => {
              this.onValue(this.box.field, this.text);
              this.onNext(this.box.field);
            },
            onEditChange: (editing: boolean) => {
              this.focused = editing;
              if (!editing && this.text !== this.box.field.value) {
                this.onValue(this.box.field, this.text);
              }
            }
          })
        }
      }
    }
    .position({ x: this.box.x, y: this.box.y })
    .width(this.box.width)
    .height(this.box.height)
    .accessibilityText(this.box.field.name)
  }

  /** The export value of this radio button: the first option, else the field id. */
  private optionValue(): string {
    return this.box.field.options.length > 0 ? this.box.field.options[0] : this.box.field.id;
  }
}
