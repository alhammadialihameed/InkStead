// SPDX-License-Identifier: GPL-3.0-or-later

import { InkPage, InkPoint, PenTool, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { strokeOutline } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { canvasColor, INK_BLACK_CORE } from '../editor/InkGeometry';
import { drawTemplate } from '../editor/TemplateRenderer';
import { INSERTED_PAPER } from './MarkKinds';

/*
 * A page inserted after a PDF page ("Insert page after", flow 4 Main), written on with the
 * reader's pens and eraser like a PDF page. Its ink lives in the companion notebook; the core
 * opens it with openInsertedPage. The pages of the reader share one canvas, so the inserted page
 * has a canvas of its own over them: its lined paper at the PDF page's size, and its ink.
 */

const PEN_TOOLS: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter'];

@Component
export struct InsertedInk {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The inserted page's ink, from InkDocument.openInsertedPage. */
  page: InkPage | undefined = undefined;
  @Prop pageWidth: number = 595;
  @Prop pageHeight: number = 842;
  /** The reader's tool: a pen, 'eraser', or anything else (no ink). */
  @Prop tool: string = 'ballpoint';
  @Prop color: string = INK_BLACK_CORE;
  @Prop penWidth: number = 2.2;
  @Prop eraserRadius: number = 8;
  @Prop eraserPartial: boolean = false;
  onChanged: () => void = () => {
  };
  private strokes: StrokeView[] = [];
  private points: InkPoint[] = [];
  private startMs: number = 0;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  aboutToAppear(): void {
    try {
      this.strokes = this.page?.strokes() ?? [];
    } catch (e) {
      this.strokes = [];
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .aspectRatio(Math.min(3, Math.max(0.3, this.pageWidth / Math.max(1, this.pageHeight))))
      .backgroundColor('#FFFFFF') // ink-content: the white paper behind ink inserted into a PDF
      .onReady(() => this.draw())
      .onAreaChange(() => this.draw())
      .onTouch((event: TouchEvent) => this.touch(event))
      .id('insertedInk')
  }

  private pageScale(): number {
    return this.ctx.width / Math.max(1, this.pageWidth);
  }

  private style(): StrokeStyle {
    const tool = PEN_TOOLS.indexOf(this.tool) >= 0 ? this.tool : 'ballpoint';
    return { tool: tool as PenTool, color: this.color, width: this.penWidth };
  }

  private touch(event: TouchEvent): void {
    const t = event.touches.length > 0 ? event.touches[0] : event.changedTouches[0];
    if (t === undefined || this.page === undefined) {
      return;
    }
    const writes = PEN_TOOLS.indexOf(this.tool) >= 0 || this.tool === 'eraser';
    if (!writes) {
      return;
    }
    event.stopPropagation();
    const k = this.pageScale();
    const p: InkPoint = {
      x: t.x / k,
      y: t.y / k,
      pressure: -1,
      altitude: Math.PI / 2,
      azimuth: 0,
      tMs: this.points.length === 0 ? 0 : Date.now() - this.startMs
    };
    if (event.type === TouchType.Down) {
      this.startMs = Date.now();
      p.tMs = 0;
      this.points = [p];
    } else if (event.type === TouchType.Move) {
      this.points.push(p);
    } else if (event.type === TouchType.Up) {
      this.points.push(p);
      this.finish();
      return;
    } else {
      this.points = [];
    }
    this.draw();
  }

  private finish(): void {
    const page = this.page;
    const points = this.points;
    this.points = [];
    if (page === undefined || points.length === 0) {
      this.draw();
      return;
    }
    try {
      if (this.tool === 'eraser') {
        if (this.eraserPartial) {
          page.erasePartial(points, this.eraserRadius);
        } else {
          page.eraseStrokesAt(points, this.eraserRadius);
        }
        this.strokes = page.strokes();
      } else {
        this.strokes = this.strokes.concat([page.addStroke(this.style(), points)]);
      }
      page.save();
      this.onChanged();
    } catch (e) {
      // The page keeps what it had.
    }
    this.draw();
  }

  private fill(outline: number[], color: string): void {
    if (outline.length < 6) {
      return;
    }
    const ctx = this.ctx;
    ctx.beginPath();
    ctx.moveTo(outline[0], outline[1]);
    for (let i = 2; i + 1 < outline.length; i += 2) {
      ctx.lineTo(outline[i], outline[i + 1]);
    }
    ctx.closePath();
    ctx.fillStyle = color;
    ctx.fill();
  }

  private draw(): void {
    const ctx = this.ctx;
    const w = ctx.width;
    if (w <= 0) {
      return;
    }
    const k = this.pageScale();
    ctx.clearRect(0, 0, w, ctx.height);
    ctx.save();
    ctx.scale(k, k);
    drawTemplate(ctx, INSERTED_PAPER, this.pageWidth, this.pageHeight, inkColors(this.colorMode).templateLine, 1 / k);
    for (const s of this.strokes) {
      this.fill(s.outline, canvasColor(s.style.color, 1));
    }
    if (this.points.length > 0 && this.tool !== 'eraser') {
      try {
        this.fill(strokeOutline(this.style(), this.points), canvasColor(this.color, 1));
      } catch (e) {
        // The live stroke shows once it is added.
      }
    }
    ctx.restore();
  }
}
