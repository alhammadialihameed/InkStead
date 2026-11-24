// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { InkPoint, StrokeView } from 'libinkstead_ohos.so';
import { CanvasTool, penStyle, StrokeViewM4 } from '../canvas/CanvasApi';
import { drawOrder } from '../canvas/CanvasObjects';
import { drawItems, RenderEnv } from '../canvas/CanvasRenderer';
import { ZoomFrame, ZoomTransform, ZoomWindow } from '../canvas/ZoomWindow';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { ThemeColors } from '../design/Tokens';
import { pagePaint } from './DarkPages';
import { tiltToAngles } from './InkGeometry';
import { DEFAULT_PEN_COLORS } from './PenState';
import { PenPressure } from '../common/PenPressure';
import { EditorController } from './EditorController';
import { InkZoomWindow } from 'inkdesign';

/** The frame went back to the start of its line (a new line that couldn't go lower). */
export function zoomWrapped(from: ZoomWindow, to: ZoomWindow): boolean {
  return from.rtl ? to.frame.x > from.frame.x : to.frame.x < from.frame.x;
}

/** The writing area's height in vp (Android: 220 dp). */
export const ZOOM_AREA_HEIGHT: number = 220;

/**
 * The zoom window (PEN-26) on HarmonyOS: the Zoom window element (InkZoomWindow, group 5) docked at
 * the bottom, its writing area a second view of the page with a fixed transform (as Android's
 * ZoomWindowPane). What is written there lands in the frame at page scale through the same commit
 * as the page; when the pen nears the end of the area the frame moves on (auto-advance), and at the
 * end of a line it goes to the next. The frame on the page is drawn by PageCanvas as a guide.
 */
@Component
export struct ZoomWindowPane {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.tintedPages') tintedPages: boolean = false;
  controller: EditorController | undefined = undefined;
  /** The frame on the page (pt) and the page's size. */
  @Prop @Watch('redraw') fx: number = 0;
  @Prop @Watch('redraw') fy: number = 0;
  @Prop @Watch('redraw') fw: number = 100;
  @Prop @Watch('redraw') fh: number = 30;
  @Prop pageW: number = 595;
  @Prop pageH: number = 842;
  @Prop rtl: boolean = false;
  @Prop autoAdvance: boolean = true;
  @Prop tool: string = 'ballpoint';
  @Prop color: string = DEFAULT_PEN_COLORS[0];
  @Prop penWidth: number = 1.42;
  /** Bumped by the editor when the page changed elsewhere. */
  @Prop @Watch('redraw') revision: number = 0;
  @State areaW: number = 0;
  @State areaH: number = ZOOM_AREA_HEIGHT;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;
  private points: InkPoint[] = [];
  private startNs: number = 0;
  onZoom: (z: ZoomWindow) => void = () => {};
  /** A stroke landed on the page: the editor redraws it. */
  onStroke: () => void = () => {};
  onClose: () => void = () => {};
  /** The frame wanted a new line but is on the page's last line. */
  onLastLine: () => void = () => {};

  build() {
    InkZoomWindow({
      areaLabel: $r('app.string.zoom_area'),
      backLabel: $r('app.string.zoom_move_back'),
      newLineLabel: $r('app.string.zoom_new_line'),
      closeLabel: $r('app.string.zoom_close'),
      canGoBack: this.zoom().canGoBack(),
      areaHeight: ZOOM_AREA_HEIGHT,
      controlId: 'zoomWindow',
      onBack: () => this.onZoom(this.zoom().back()),
      onNewLine: () => this.nextLine(this.zoom()),
      onClose: () => this.onClose()
    }) {
      Canvas(this.ctx)
        .width('100%')
        .height('100%')
        .direction(Direction.Ltr)
        .onReady(() => {
          this.ready = true;
          this.redraw();
        })
        .onAreaChange((_old: Area, now: Area) => {
          this.areaW = Number(now.width);
          this.areaH = Number(now.height);
          this.redraw();
        })
        .onTouch((event: TouchEvent) => this.touch(event))
        .id('zoomWindowArea')
    }
  }

  /** The window as the props say. */
  zoom(): ZoomWindow {
    return new ZoomWindow(new ZoomFrame(this.fx, this.fy, this.fw, this.fh), this.pageW, this.pageH, this.rtl);
  }

  private areaTransform(): ZoomTransform {
    return this.zoom().transform(Math.max(1, this.areaW), Math.max(1, this.areaH));
  }

  private touch(event: TouchEvent): void {
    const t = event.touches.length > 0 ? event.touches[0] : undefined;
    if (t === undefined) {
      return;
    }
    const tr = this.areaTransform();
    // As on the page: a pen's pressure through this tablet's curve and its tilt; a finger lets the
    // core simulate pressure from speed (-1).
    const pen = event.sourceTool === SourceTool.Pen;
    const angles = pen ? tiltToAngles(event.tiltX ?? 0, event.tiltY ?? 0) : [Math.PI / 2, 0];
    if (event.type === TouchType.Down) {
      this.startNs = event.timestamp;
    }
    const pt: InkPoint = {
      x: tr.toPageX(t.x),
      y: tr.toPageY(t.y),
      pressure: pen ? PenPressure.map(Math.max(0, Math.min(1, event.pressure))) : -1,
      altitude: angles[0],
      azimuth: angles[1],
      tMs: Math.max(0, Math.round((event.timestamp - this.startNs) / 1e6))
    };
    if (event.type === TouchType.Down) {
      this.points = [pt];
    } else if (event.type === TouchType.Move) {
      this.points.push(pt);
      this.drawLive();
    } else if (event.type === TouchType.Up) {
      this.points.push(pt);
      this.commit();
    } else {
      this.points = [];
      this.redraw();
    }
    event.stopPropagation();
  }

  private commit(): void {
    const c = this.controller;
    const pts = this.points;
    this.points = [];
    if (c === undefined || pts.length === 0 || !c.canvas.available) {
      this.redraw();
      return;
    }
    const tool: CanvasTool = (this.tool === 'eraser' || this.tool === 'lasso' ? 'ballpoint' : this.tool) as CanvasTool;
    c.canvas.commit(penStyle(tool, this.color, this.penWidth), pts, { scribble: false, mirror: null, ruler: null });
    this.onStroke();
    const z = this.zoom();
    const last = pts[pts.length - 1];
    if (this.autoAdvance && z.nearEnd(last.x)) {
      const next = z.advance();
      if (next.frame.y === z.frame.y && z.onLastLine() && zoomWrapped(z, next)) {
        this.onLastLine();
      }
      this.onZoom(next);
    } else {
      this.redraw();
    }
  }

  private nextLine(z: ZoomWindow): void {
    if (z.onLastLine()) {
      this.onLastLine();
    }
    this.onZoom(z.newLine());
  }

  /** The stroke being written, drawn as a line until it lands. */
  private drawLive(): void {
    if (!this.ready || this.points.length < 2) {
      return;
    }
    const tr = this.areaTransform();
    const ctx = this.ctx;
    const a = this.points[this.points.length - 2];
    const b = this.points[this.points.length - 1];
    ctx.save();
    ctx.strokeStyle = this.color.length >= 7 ? this.color.substring(0, 7) : this.color;
    ctx.lineWidth = Math.max(1, this.penWidth * tr.scale);
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(a.x * tr.scale + tr.dx, a.y * tr.scale + tr.dy);
    ctx.lineTo(b.x * tr.scale + tr.dx, b.y * tr.scale + tr.dy);
    ctx.stroke();
    ctx.restore();
  }

  /** The page under the frame, magnified: the strokes in it at the area's scale. */
  redraw(): void {
    if (!this.ready || this.areaW <= 0) {
      return;
    }
    const ctx = this.ctx;
    ctx.clearRect(0, 0, this.areaW, this.areaH);
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    const tr = this.areaTransform();
    const env = new RenderEnv(pagePaint(this.c(), this.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK,
      this.tintedPages), this.c());
    env.scale = tr.scale;
    env.layers = c.canvas.layers;
    ctx.save();
    ctx.setTransform(tr.scale, 0, 0, tr.scale, tr.dx, tr.dy);
    const strokes = c.strokes.map((s: StrokeView) => s as StrokeViewM4);
    drawItems(ctx, drawOrder(strokes, c.canvas.objects, c.canvas.layers), env);
    ctx.restore();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
