// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { InkLibrary, InkPoint, PenTool, StrokeView } from 'libinkstead_ohos.so';
import { StrokeViewM4 } from '../canvas/CanvasApi';
import { CanvasInput } from '../canvas/CanvasInput';
import { drawOrder } from '../canvas/CanvasObjects';
import { drawItems, outlinePath, RenderEnv } from '../canvas/CanvasRenderer';
import { ToolSettings } from '../canvas/ToolSettings';
import { InkIcon } from '../components/InkIcon';
import { strokeOutline } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { MIN_TOUCH } from '../common/A11yRules';
import { colorLabel } from '../common/Accessibility';
import { Ink, Radius, Size, Spacing, ThemeColors } from '../design/Tokens';
import { inkDisplayColor, PagePaint, pagePaint } from '../editor/DarkPages';
import { coreColor, tiltToAngles } from '../editor/InkGeometry';
import { DEFAULT_PEN_COLORS, DEFAULT_PEN_WIDTHS, penIndex, toolIcon, toolLabel } from '../editor/PenState';
import { InkBlockModel } from './InkBlockModel';
import { PenPressure } from '../common/PenPressure';

const BLOCK_TOOLS: string[] = ['ballpoint', 'highlighter', 'eraser', 'lasso'];
const BLOCK_COLORS: string[] = [Ink.inkBlack, Ink.inkBlue, Ink.inkRed, Ink.inkGreen];
const HANDLE_H = 20;

/**
 * A handwriting block inside a Markdown note (MD-18). The parameters are the contract with M6:
 * library handle, notePath, svgPath, inkjPath and width. The block is as wide as the note; the pen
 * draws and the finger scrolls the note (finger touches are left to the parent). It grows when
 * ink comes near the bottom, has a resize handle and writes its SVG 1 s after the last stroke.
 */
@Component
export struct InkBlockEditor {
  @StorageProp('inkstead.colorMode') @Watch('redraw') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.tintedPages') @Watch('redraw') tintedPages: boolean = false;
  library: InkLibrary | undefined = undefined;
  notePath: string = '';
  svgPath: string = '';
  inkjPath: string = '';
  /** Width of the block in the note, in vp. */
  blockWidth: number = 600;

  @State private heightVp: number = 200;
  @State private tool: string = 'ballpoint';
  @State private color: string = DEFAULT_PEN_COLORS[0];
  @State private focused: boolean = false;
  @State private failed: boolean = false;

  private model: InkBlockModel = new InkBlockModel();
  private input: CanvasInput | undefined = undefined;
  private settings: ToolSettings = new ToolSettings();
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private ready: boolean = false;
  private pxScale: number = 1;
  private drawId: number = -1;
  private drawStartNs: number = 0;
  private resizeStartH: number = 0;
  private paths: Map<string, Path2D> = new Map();

  aboutToAppear(): void {
    const lib = this.library;
    if (lib === undefined || !this.model.open(lib, this.inkjPath)) {
      this.failed = true;
      return;
    }
    this.settings.holdToShape = 'short';
    this.model.onChanged = () => this.layout();
    const input = new CanvasInput(this.model, this.settings);
    input.onRedrawDry = () => this.redraw();
    this.input = input;
    this.layout();
  }

  aboutToDisappear(): void {
    this.model.close();
  }

  build() {
    Column() {
      if (this.failed) {
        Image(`file://${this.svgPath}`)
          .width('100%')
          .objectFit(ImageFit.Contain)
      } else {
        Stack({ alignContent: Alignment.TopEnd }) {
          Canvas(this.ctx)
            .width('100%')
            .height(this.heightVp)
            .onReady(() => {
              this.ready = true;
              this.redraw();
            })
            .onTouch((e: TouchEvent) => this.touch(e))
            // A pan of our own wins over the note's scroll for the pen; fingers are rejected so
            // they scroll the note.
            .gesture(PanGesture({ fingers: 1, distance: 1 }))
            .onGestureJudgeBegin((info: GestureInfo, event: BaseGestureEvent) =>
              event.sourceTool === SourceTool.Pen || event.source === SourceType.Mouse ?
              GestureJudgeResult.CONTINUE : GestureJudgeResult.REJECT)
            .id('inkBlockCanvas')

          if (this.focused) {
            this.toolRow()
          }
        }
        .width('100%')
        .borderRadius(Radius.m)
        .border({ width: 1, color: this.focused ? this.c().accent : this.c().outline })
        .clip(true)

        Row() {
          Row()
            .width(36)
            .height(4)
            .borderRadius(Radius.full)
            .backgroundColor(this.c().outlineStrong)
        }
        .width('100%')
        .height(HANDLE_H)
        .justifyContent(FlexAlign.Center)
        .responseRegion({ x: 0, y: (HANDLE_H - MIN_TOUCH) / 2, width: '100%', height: MIN_TOUCH })
        .accessibilityText($r('app.string.ink_block_resize'))
        .gesture(PanGesture({ direction: PanDirection.Vertical })
          .onActionStart(() => {
            this.resizeStartH = this.model.height;
          })
          .onActionUpdate((e: GestureEvent) => {
            this.model.resize(this.resizeStartH + e.offsetY / this.pxScale);
          }))
        .id('inkBlockResize')
      }
    }
    .width(this.blockWidth)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const w = newArea.width as number;
      if (w > 0) {
        this.pxScale = w / Math.max(1, this.model.width);
        this.layout();
      }
    })
  }

  @Builder
  toolRow() {
    // Wraps in a narrow block: nine 48 vp controls.
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(BLOCK_TOOLS, (t: string) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          InkIcon({ path: toolIcon(t), color: this.tool === t ? this.c().onAccentContainer : this.c().onSurface,
            iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .borderRadius(Radius.s)
        .backgroundColor(this.tool === t ? this.c().accentContainer : Color.Transparent)
        .accessibilityText(toolLabel(t))
        .onClick(() => {
          this.tool = t;
          if (t === 'ballpoint' || t === 'highlighter') {
            this.color = DEFAULT_PEN_COLORS[penIndex(t)];
          }
        })
      }, (t: string) => t)
      ForEach(BLOCK_COLORS, (color: string) => {
        Stack() {
          Circle()
            .width(16)
            .height(16)
            .fill(color)
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        // A pen color reads as its name (UI-20 item 12).
        .accessibilityText(colorLabel(getContext(this), color))
        .onClick(() => {
          this.color = coreColor(color);
          if (this.tool !== 'ballpoint') {
            this.tool = 'ballpoint';
          }
        })
      }, (color: string) => color)
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        InkIcon({ path: IconPaths.undo, color: this.c().onSurface, iconSize: 20 })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.undo'))
      .onClick(() => this.model.undo())
    }
    .padding(2)
    .margin(Spacing.s1)
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
  }

  // Input: pen and mouse only; fingers scroll the note.

  private touch(e: TouchEvent): void {
    const input = this.input;
    if (input === undefined || e.changedTouches.length === 0) {
      return;
    }
    const t = e.changedTouches[0];
    const pen = e.sourceTool === SourceTool.Pen || e.source === SourceType.Mouse;
    switch (t.type) {
      case TouchType.Down:
        if (!pen || this.drawId >= 0) {
          return;
        }
        this.focused = true;
        this.drawId = t.id;
        this.drawStartNs = e.timestamp;
        input.tool = this.tool;
        input.color = this.color;
        input.width = this.tool === 'highlighter' ? DEFAULT_PEN_WIDTHS[3] : DEFAULT_PEN_WIDTHS[0];
        input.eraserRadius = 8;
        input.tapReach = 8 / this.pxScale;
        input.handleReach = 14 / this.pxScale;
        input.rotateGap = 28 / this.pxScale;
        input.pageW = this.model.width;
        input.pageH = this.model.height;
        input.down(this.point(e, t.x, t.y, e.timestamp, e.pressure), Date.now());
        this.redraw();
        break;
      case TouchType.Move:
        if (t.id !== this.drawId) {
          return;
        }
        for (const h of e.getHistoricalPoints()) {
          if (h.touchObject.id === this.drawId) {
            input.move(this.point(e, h.touchObject.x, h.touchObject.y, h.timestamp, h.force), Date.now());
          }
        }
        input.move(this.point(e, t.x, t.y, e.timestamp, e.pressure), Date.now());
        this.redraw();
        break;
      case TouchType.Up:
      case TouchType.Cancel:
        if (t.id !== this.drawId) {
          return;
        }
        this.drawId = -1;
        if (t.type === TouchType.Up) {
          input.up(Date.now());
        } else {
          input.cancel();
        }
        this.model.growFor(this.model.inkBottom());
        this.layout();
        break;
      default:
        break;
    }
  }

  private point(e: TouchEvent, x: number, y: number, ts: number, pressure: number): InkPoint {
    const pen = e.sourceTool === SourceTool.Pen;
    const angles = pen ? tiltToAngles(e.tiltX ?? 0, e.tiltY ?? 0) : [Math.PI / 2, 0];
    return {
      x: x / this.pxScale,
      y: y / this.pxScale,
      pressure: pen ? PenPressure.map(Math.max(0, Math.min(1, pressure))) : -1,
      altitude: angles[0],
      azimuth: angles[1],
      tMs: Math.max(0, Math.round((ts - this.drawStartNs) / 1e6))
    };
  }

  // Drawing

  private layout(): void {
    this.heightVp = Math.max(40, this.model.height * this.pxScale);
    this.redraw();
  }

  redraw(): void {
    if (!this.ready) {
      return;
    }
    const ctx = this.ctx;
    const w = this.model.width * this.pxScale;
    const h = this.model.height * this.pxScale;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, w + 2, h + 2);
    const paint = this.paint();
    ctx.fillStyle = paint.page;
    ctx.fillRect(0, 0, w, h);
    ctx.setTransform(this.pxScale, 0, 0, this.pxScale, 0, 0);
    const env = new RenderEnv(paint, this.c());
    env.scale = this.pxScale;
    env.paths = this.paths;
    env.layers = this.model.canvas.layers;
    const input = this.input;
    if (input !== undefined) {
      env.hidden = input.hidden;
      env.tape = input.tape;
    }
    const strokes = this.model.strokes.map((s: StrokeView) => s as StrokeViewM4);
    drawItems(ctx, drawOrder(strokes, this.model.canvas.objects, this.model.canvas.layers), env);
    if (input !== undefined && input.mode === 'ink') {
      const fit = input.fit;
      const st = input.style;
      if (fit !== undefined) {
        ctx.fillStyle = inkDisplayColor(st.color, 1, st.tool, paint, this.c());
        ctx.fill(outlinePath(strokeOutline({ tool: 'ballpoint', color: st.color, width: st.width },
          fit.outline.length >= 2 ? this.ptsOf(fit.outline) : [])));
      } else if (input.points.length > 0) {
        const outline = strokeOutline({ tool: st.tool as PenTool, color: st.color, width: st.width }, input.points);
        ctx.fillStyle = inkDisplayColor(st.color, st.tool === 'highlighter' ? 0.35 : 1, st.tool, paint, this.c());
        ctx.fill(outlinePath(outline));
      }
    }
    if (input !== undefined && input.mode === 'lasso' && input.lassoPoly.length >= 4) {
      ctx.strokeStyle = this.c().lasso;
      ctx.lineWidth = 1 / this.pxScale;
      ctx.beginPath();
      ctx.moveTo(input.lassoPoly[0], input.lassoPoly[1]);
      for (let i = 2; i + 1 < input.lassoPoly.length; i += 2) {
        ctx.lineTo(input.lassoPoly[i], input.lassoPoly[i + 1]);
      }
      ctx.closePath();
      ctx.stroke();
    }
  }

  private ptsOf(outline: number[]): InkPoint[] {
    const out: InkPoint[] = [];
    for (let i = 0; i + 1 < outline.length; i += 2) {
      out.push({ x: outline[i], y: outline[i + 1], pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: i });
    }
    return out;
  }

  private paint(): PagePaint {
    return pagePaint(this.c(), this.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK, this.tintedPages);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
