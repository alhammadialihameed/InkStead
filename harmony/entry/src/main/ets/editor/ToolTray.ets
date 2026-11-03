// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { PenPreset } from 'libinkstead_ohos.so';
import { EraseFilter, LineStyle } from '../canvas/CanvasApi';
import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { InkMotion } from '../design/Motion';
import { Breakpoints } from '../common/Breakpoints';
import { DisplaySettings } from '../common/DisplaySettings';
import { coreColor, rgbPart } from './InkGeometry';
import {
  ART_PENS,
  CLASSIC_PENS,
  ERASER_RADII,
  HIGHLIGHTER_FACTOR,
  isArtPen,
  isPenTool,
  PANEL_COLORS,
  PEN_TOOLS,
  toolIcon,
  toolLabel,
  TRAY_COLORS,
  TRAY_TOOLS,
  WIDTH_LABELS_MM,
  WIDTHS_PT,
  widthStep
} from './PenState';
import { colorLabel } from '../common/Accessibility';

/** E-ink mode draws the tray without a shadow. */
const NO_SHADOW: ShadowOptions = { radius: 0 };

/**
 * The floating pen tray, bottom centre (design/app-frame.md): ballpoint, fountain pen, pencil,
 * highlighter, eraser, lasso, then three quick colors. Tapping the active pen or eraser again opens
 * its settings. In notebooks (canvasTools) the tray also has the last used art pen, the ruler
 * (flow 2) and the other tools. Since M9 the tools and their order are this device's toolbar
 * layout, and `vertical` makes the tray a rail for the left or right edge.
 */
@Component
export struct ToolTray {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.toolbar') toolbarJson: string = '';
  @StorageProp('inkstead.eink') eink: boolean = false;
  @Prop vertical: boolean = false;
  @Prop tool: string = 'ballpoint';
  /** Color of each pen, in PEN_TOOLS order, "#RRGGBBAA". */
  @Prop penColors: string[] = [];
  @Prop compact: boolean = false;
  /** The M4 tools: art pen slot, ruler and the tools button. Off in the PDF reader. */
  @Prop canvasTools: boolean = false;
  @Prop artPen: string = 'calligraphy';
  @Prop rulerOn: boolean = false;
  onPick: (tool: string) => void = () => {
  };
  onColor: (color: string) => void = () => {
  };
  onRuler: () => void = () => {
  };
  onTools: () => void = () => {
  };

  build() {
    Scroll() {
      if (this.vertical) {
        Column({ space: Spacing.s1 }) {
          this.trayItems()
        }
        .padding({ top: Spacing.s2, bottom: Spacing.s2 })
        .width(this.side() + Spacing.s3)
      } else {
        Row({ space: this.compact ? 0 : Spacing.s1 }) {
          this.trayItems()
        }
        .padding({ left: Spacing.s2, right: Spacing.s2 })
        .height(this.side() + Spacing.s3)
      }
    }
    .scrollable(this.vertical ? ScrollDirection.Vertical : ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .constraintSize({ maxWidth: '100%', maxHeight: '100%' })
    .borderRadius(Radius.full)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: this.eink ? 2 : 1, color: this.c().outline })
    // No shadow on e-ink: gray gradients are what the panel shows worst.
    .shadow(this.eink ? NO_SHADOW : ShadowStyle.OUTER_DEFAULT_SM)
    .id('toolTray')
  }

  @Builder
  trayItems() {
    ForEach(this.trayTools(), (tool: string) => {
      this.toolButton(tool)
    }, (tool: string) => tool)

    if (this.canvasTools) {
      this.toggleButton('ruler')
      this.toggleButton('tools')
    }

    Divider()
      .vertical(!this.vertical)
      .width(this.vertical ? 24 : 1)
      .height(this.vertical ? 1 : 24)
      .color(this.c().outline)
      .margin({
        top: this.vertical ? Spacing.s1 : 0,
        bottom: this.vertical ? Spacing.s1 : 0,
        left: this.vertical ? 0 : Spacing.s1,
        right: this.vertical ? 0 : Spacing.s1
      })

    ForEach(TRAY_COLORS, (color: string) => {
      this.colorDot(color)
    }, (color: string) => color)
  }

  /** Tool buttons grow in e-ink mode. */
  private side(): number {
    return this.eink ? Size.hitTargetEink : Size.toolButton;
  }

  // Builder parameters do not update, so the on state is read from the component's own props.
  @Builder
  toggleButton(id: string) {
    Column() {
      InkIcon({ path: toolIcon(id), color: this.toggleOn(id) ? this.c().onAccentContainer : this.c().onSurface })
    }
    .justifyContent(FlexAlign.Center)
    .width(this.compact ? this.side() - 6 : this.side())
    .height(this.side())
    .borderRadius(Radius.m)
    .backgroundColor(this.toggleOn(id) ? this.c().accentContainer : Color.Transparent)
    .accessibilityText(toolLabel(id))
    .id(`tool-${id}`)
    .onClick(() => {
      if (id === 'ruler') {
        this.onRuler();
      } else {
        this.onTools();
      }
    })
  }

  private toggleOn(id: string): boolean {
    return id === 'ruler' ? this.rulerOn : this.trayTools().indexOf(this.tool) < 0;
  }

  /**
   * This device's tools (M9), without "more", which is the tools button. Without the canvas only
   * the M1 tools work. An art pen picked in the pen box takes the place of the first art pen on
   * the tray while it is the current pen (PEN-28). A phone keeps the first seven (M9).
   */
  private trayTools(): string[] {
    const layout = DisplaySettings.parseToolbar(this.toolbarJson);
    let tools = Breakpoints.trayTools(layout.tools, this.compact);
    if (!this.canvasTools) {
      tools = tools.filter((t: string) => CLASSIC_PENS.indexOf(t) >= 0 || t === 'eraser' || t === 'lasso');
      return tools.length > 0 ? tools : TRAY_TOOLS.filter((t: string) => t !== 'art');
    }
    if (isArtPen(this.tool) && tools.indexOf(this.tool) < 0) {
      const slot = tools.findIndex((t: string) => isArtPen(t));
      if (slot >= 0) {
        tools[slot] = this.tool;
      }
    }
    return tools;
  }

  @Builder
  toolButton(tool: string) {
    Column({ space: 2 }) {
      InkIcon({ path: toolIcon(tool), color: this.tool === tool ? this.c().onAccentContainer : this.c().onSurface })
      if (isPenTool(tool)) {
        Row()
          .width(14)
          .height(3)
          .borderRadius(Radius.full)
          .backgroundColor(rgbPart(this.colorOf(tool)))
      }
    }
    .justifyContent(FlexAlign.Center)
    .width(this.compact ? this.side() - 6 : this.side())
    .height(this.side())
    .borderRadius(Radius.m)
    .backgroundColor(this.tool === tool ? this.c().accentContainer : Color.Transparent)
    // Tool select (design/motion.md): the selected background fades in.
    .animation(InkMotion.param(Motion.select))
    .accessibilityText(toolLabel(tool))
    .id(`tool-${tool}`)
    .onClick(() => this.onPick(tool))
  }

  @Builder
  colorDot(color: string) {
    Stack() {
      Circle()
        .width(Size.swatch - 6)
        .height(Size.swatch - 6)
        .fill(color)
        .stroke(this.isCurrentColor(color) ? this.c().accent : this.c().outline)
        .strokeWidth(this.isCurrentColor(color) ? 2 : 1)
    }
    .width(this.compact ? Size.swatch + 4 : Size.hitTarget)
    .height(Size.hitTarget)
    .accessibilityText(colorLabel(getContext(this), color))
    .onClick(() => this.onColor(coreColor(color)))
  }

  private colorOf(tool: string): string {
    const i = PEN_TOOLS.indexOf(tool);
    return i >= 0 && i < this.penColors.length ? this.penColors[i] : '#1A1A1AFF';
  }

  private isCurrentColor(color: string): boolean {
    return isPenTool(this.tool) && rgbPart(this.colorOf(this.tool)) === rgbPart(color);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Pen box (PEN-08, PEN-09): presets, pen type, width and color for the active pen. */
@Component
export struct PenBox {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop tool: string = 'ballpoint';
  @Prop color: string = '#1A1A1AFF';
  @Prop penWidth: number = 2.2;
  @Prop presets: PenPreset[] = [];
  @Prop activePreset: string = '';
  @Prop panelWidth: number = 400;
  /** The art pens, line style and the calligraphy nib (PEN-28). Off in the PDF reader. */
  @Prop canvasTools: boolean = false;
  @Prop nibAngle: number = 30;
  @Prop ratio: number = 6;
  @Prop lineStyle: string = 'solid';
  onPreset: (preset: PenPreset) => void = () => {
  };
  onNib: (angle: number, ratio: number) => void = () => {
  };
  onLineStyle: (style: LineStyle) => void = () => {
  };
  onTool: (tool: string) => void = () => {
  };
  onWidth: (width: number) => void = () => {
  };
  onColor: (color: string) => void = () => {
  };
  onSavePreset: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s4 }) {
      Row() {
        Column({ space: 2 }) {
          Text($r('app.string.pen_box'))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          Text($r('app.string.pen_box_hint'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button($r('app.string.save_preset'))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .height(Size.hitTarget)
          .id('savePreset')
          .onClick(() => this.onSavePreset())
      }
      .width('100%')

      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(this.presets, (p: PenPreset) => {
            this.presetChip(p)
          }, (p: PenPreset) => `${p.id}-${p.style.color}-${p.style.width}-${p.style.tool}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
        ForEach(this.canvasTools ? CLASSIC_PENS.concat(ART_PENS) : CLASSIC_PENS, (t: string) => {
          Text(toolLabel(t))
            .fontSize(TypeSize.subhead)
            .fontColor(this.tool === t ? this.c().onAccentContainer : this.c().onSurface)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
            .height(36)
            // A 48 vp touch target around the smaller visual (design/accessibility.md).
            .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
            .borderRadius(Radius.full)
            .backgroundColor(this.tool === t ? this.c().accentContainer : this.c().surfaceRaised)
            .border({ width: 1, color: this.tool === t ? this.c().accentContainer : this.c().outline })
            .onClick(() => this.onTool(t))
        }, (t: string) => t)
      }
      .width('100%')

      if (this.canvasTools && this.tool === 'calligraphy') {
        this.sliderRow($r('app.string.pen_nib_angle'), true)
        this.sliderRow($r('app.string.pen_nib_ratio'), false)
      }
      if (this.canvasTools && this.tool !== 'highlighter') {
        Row({ space: Spacing.s2 }) {
          ForEach(['solid', 'dashed', 'dotted'], (st: string) => {
            Text(this.lineStyleLabel(st))
              .fontSize(TypeSize.subhead)
              .fontColor(this.lineStyle === st ? this.c().onAccentContainer : this.c().onSurface)
              .padding({ left: Spacing.s3, right: Spacing.s3 })
              .height(32)
              // A 48 vp touch target around the smaller visual (design/accessibility.md).
              .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
              .borderRadius(Radius.full)
              .backgroundColor(this.lineStyle === st ? this.c().accentContainer : this.c().surface)
              .border({ width: 1, color: this.lineStyle === st ? this.c().accentContainer : this.c().outline })
              .onClick(() => this.onLineStyle(st as LineStyle))
          }, (st: string) => st)
        }
        .width('100%')
      }

      Row({ space: Spacing.s2 }) {
        ForEach(WIDTHS_PT, (w: number, i: number) => {
          this.widthButton(w, i)
        }, (w: number) => w.toString())
        Text(this.widthLabel())
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .margin({ start: LengthMetrics.vp(Spacing.s2) })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(PANEL_COLORS, (color: string) => {
          Stack() {
            Circle()
              .width(Size.swatch)
              .height(Size.swatch)
              .fill(color)
              .stroke(rgbPart(this.color) === rgbPart(color) ? this.c().accent : this.c().outline)
              .strokeWidth(rgbPart(this.color) === rgbPart(color) ? 3 : 1)
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .accessibilityText(colorLabel(getContext(this), color))
          .onClick(() => this.onColor(coreColor(color)))
        }, (color: string) => color)
      }
      .width('100%')
    }
    .width(this.panelWidth)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('penBox')
  }

  @Builder
  presetChip(p: PenPreset) {
    Row({ space: Spacing.s2 }) {
      Circle()
        .width(12)
        .height(12)
        .fill(rgbPart(p.style.color))
      Text(p.name)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
    }
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .height(36)
    .borderRadius(Radius.full)
    .backgroundColor(p.id === this.activePreset ? this.c().accentContainer : this.c().surface)
    .border({ width: p.id === this.activePreset ? 2 : 1,
      color: p.id === this.activePreset ? this.c().accent : this.c().outline })
    .onClick(() => this.onPreset(p))
  }

  @Builder
  widthButton(w: number, i: number) {
    Stack() {
      Circle()
        .width(Math.min(26, w * 2 + 2))
        .height(Math.min(26, w * 2 + 2))
        .fill(widthStep(this.tool, this.penWidth) === i ? this.c().onAccent : rgbPart(this.color))
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .borderRadius(Radius.full)
    .backgroundColor(widthStep(this.tool, this.penWidth) === i ? this.c().onSurface : this.c().surface)
    .accessibilityText(`${WIDTH_LABELS_MM[i]} mm`)
    .onClick(() => this.onWidth(this.tool === 'highlighter' ? w * HIGHLIGHTER_FACTOR : w))
  }

  @Builder
  sliderRow(label: Resource, angle: boolean) {
    Row({ space: Spacing.s2 }) {
      Text(label)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width(96)
      Slider({ value: angle ? this.nibAngle : this.ratio, min: angle ? 0 : 1, max: angle ? 90 : 12,
        step: angle ? 5 : 1 })
        .layoutWeight(1)
        .selectedColor(this.c().accent)
        .onChange((v: number) => {
          if (angle) {
            this.onNib(v, this.ratio);
          } else {
            this.onNib(this.nibAngle, v);
          }
        })
      Text(angle ? `${Math.round(this.nibAngle)}°` : `${Math.round(this.ratio)}:1`)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurface)
        .width(40)
    }
    .width('100%')
  }

  private lineStyleLabel(st: string): Resource {
    if (st === 'dashed') {
      return $r('app.string.line_dashed');
    }
    return st === 'dotted' ? $r('app.string.line_dotted') : $r('app.string.line_solid');
  }

  private widthLabel(): string {
    const label = `${WIDTH_LABELS_MM[widthStep(this.tool, this.penWidth)]} mm`;
    return this.tool === 'highlighter' ? `${label} x ${HIGHLIGHTER_FACTOR}` : label;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Eraser settings (PEN-10): whole stroke or precise, and the size. */
@Component
export struct EraserPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop partial: boolean = false;
  @Prop radius: number = 8;
  /** PEN-11 and PEN-12 in notebooks: the kind filter, scribble to erase, erase all of a kind. */
  @Prop canvasTools: boolean = false;
  @Prop filter: EraseFilter = { ink: false, highlights: false, shapes: false, tape: false };
  @Prop scribble: boolean = true;
  /** How many strokes "Erase all of this kind" would erase. */
  @Prop matchCount: number = 0;
  onPartial: (partial: boolean) => void = () => {
  };
  onFilter: (kind: string) => void = () => {
  };
  onScribble: (on: boolean) => void = () => {
  };
  onEraseAll: () => void = () => {
  };
  onRadius: (radius: number) => void = () => {
  };

  build() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.tool_eraser'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
      Row({ space: Spacing.s2 }) {
        this.choice($r('app.string.eraser_whole'), false)
        this.choice($r('app.string.eraser_precise'), true)
      }
      Row({ space: Spacing.s2 }) {
        ForEach(ERASER_RADII, (r: number) => {
          Stack() {
            Circle()
              .width(r + 6)
              .height(r + 6)
              .fill(Color.Transparent)
              .stroke(this.radius === r ? this.c().onAccentContainer : this.c().outlineStrong)
              .strokeWidth(1.5)
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .borderRadius(Radius.full)
          .backgroundColor(this.radius === r ? this.c().accentContainer : this.c().surface)
          .onClick(() => this.onRadius(r))
        }, (r: number) => r.toString())
      }
      if (this.canvasTools) {
        Text($r('app.string.eraser_only'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
          this.kindChip('ink')
          this.kindChip('highlights')
          this.kindChip('shapes')
          this.kindChip('tape')
          this.kindChip('layer')
        }
        .width(280)
        Row() {
          Text($r('app.string.eraser_scribble'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.scribble })
            .selectedColor(this.c().accent)
            .onChange((on: boolean) => this.onScribble(on))
        }
        .width(280)
        Button($r('app.string.eraser_erase_all', this.matchCount))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().danger)
          .backgroundColor(this.c().surface)
          .border({ width: 1, color: this.c().outline })
          .height(Size.hitTarget)
          .enabled(this.matchCount > 0)
          .id('eraseAll')
          .onClick(() => this.onEraseAll())
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('eraserPanel')
  }

  @Builder
  kindChip(kind: string) {
    Text(this.kindLabel(kind))
      .fontSize(TypeSize.subhead)
      .fontColor(this.kindOn(kind) ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .height(32)
      // A 48 vp touch target around the smaller visual (design/accessibility.md).
      .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
      .borderRadius(Radius.full)
      .backgroundColor(this.kindOn(kind) ? this.c().accentContainer : this.c().surfaceRaised)
      .border({ width: 1, color: this.kindOn(kind) ? this.c().accentContainer : this.c().outline })
      .onClick(() => this.onFilter(kind))
  }

  private kindOn(kind: string): boolean {
    const f = this.filter;
    switch (kind) {
      case 'ink':
        return f.ink;
      case 'highlights':
        return f.highlights;
      case 'shapes':
        return f.shapes;
      case 'tape':
        return f.tape;
      default:
        return f.layer !== undefined && f.layer !== null && f.layer.length > 0;
    }
  }

  private kindLabel(kind: string): Resource {
    switch (kind) {
      case 'ink':
        return $r('app.string.kind_ink');
      case 'highlights':
        return $r('app.string.kind_highlights');
      case 'shapes':
        return $r('app.string.kind_shapes');
      case 'tape':
        return $r('app.string.kind_tape');
      default:
        return $r('app.string.kind_this_layer');
    }
  }

  @Builder
  choice(label: Resource, partial: boolean) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.partial === partial ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .height(36)
      // A 48 vp touch target around the smaller visual (design/accessibility.md).
      .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
      .borderRadius(Radius.full)
      .backgroundColor(this.partial === partial ? this.c().accentContainer : this.c().surfaceRaised)
      .border({ width: 1, color: this.partial === partial ? this.c().accentContainer : this.c().outline })
      .onClick(() => this.onPartial(partial))
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
