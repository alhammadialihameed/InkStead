// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { PenPreset } from 'libinkstead_ohos.so';
import { EraseFilter, LineStyle } from '../canvas/CanvasApi';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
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
  widthFactor,
  widthStep
} from './PenState';
import { watercolorWetnessSteps } from '../canvas/CanvasBridge';
import { wetnessStep } from '../canvas/Watercolor';
import { colorLabel } from '../common/Accessibility';
import { showsLargeToolbarLabel } from '../common/A11yRules';
import { AppSettings } from '../common/AppSettings';
import { drawsTrayObjects, hasTrayObject, TrayObject } from './TrayObject';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkSlider, InkSwitch } from 'inkdesign';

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
  /** The tool whose name a long press shows large, at the largest text sizes (UI-21 item 3). */
  @State largeLabel: string = '';
  onPick: (tool: string) => void = () => {
  };
  onColor: (color: string) => void = () => {
  };
  onRuler: () => void = () => {
  };
  onTools: () => void = () => {
  };
  onOpenPenBox: () => void = () => {
  };

  build() {
    Scroll() {
      if (this.vertical) {
        Column({ space: Spacing.s1 }) {
          this.trayItems()
        }
        .padding({ top: Spacing.s2, bottom: Spacing.s2 })
        .width(this.side() + Spacing.s3)
      } else if (this.objects()) {
        // The prototype's tray (flow 2, Writing A2): 86 high, the tools standing in it.
        Row({ space: this.compact ? 8 : 14 }) {
          this.trayItems()
        }
        .alignItems(VerticalAlign.Bottom)
        .padding({ left: this.compact ? 12 : 20, right: this.compact ? 12 : 20 })
        .height(86)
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
    .borderRadius(this.objects() ? 30 : Radius.full)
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
      .alignSelf(ItemAlign.Center)

    ForEach(TRAY_COLORS, (color: string) => {
      this.colorDot(color)
    }, (color: string) => color)
    // The color wheel: more colors and the pen's settings (the pen box).
    Stack() {
      Column()
        .width(30)
        .height(30)
        .borderRadius(Radius.full)
        .sweepGradient({
          center: [15, 15],
          colors: [['#D62828', 0], ['#F07F1A', 0.17], ['#FFE14D', 0.34], ['#2A9D4B', 0.5], ['#3FA7E0', 0.67],
            ['#7B3FB8', 0.84], ['#D62828', 1]]
        })
      Circle()
        .width(12)
        .height(12)
        .fill(this.c().surfaceRaised)
    }
    .width(this.compact ? Size.swatch + 4 : Size.hitTarget)
    .height(Size.hitTarget)
    .alignSelf(ItemAlign.Center)
    .accessibilityText($r('app.string.pen_box'))
    .id('tool-penBox')
    .onClick(() => this.onOpenPenBox())
  }

  /** The floating row shows the tools as the prototype's objects; e-ink and the rails keep icons. */
  private objects(): boolean {
    return drawsTrayObjects(this.vertical, this.eink);
  }

  /**
   * UI-21 item 3: the tray's buttons don't grow with the text, so at the largest sizes a long
   * press shows the tool's name large above it, as a tooltip.
   */
  private largeLabelPress(tool: string): LongPressGestureInterface {
    return LongPressGesture().onAction(() => {
      if (showsLargeToolbarLabel(AppSettings.fontScale())) {
        this.largeLabel = tool;
      }
    });
  }

  private largeLabelPopup(tool: string): PopupOptions {
    return {
      message: getContext(this).resourceManager.getStringSync(toolLabel(tool).id),
      messageOptions: { font: { size: TypeSize.largeTitle, weight: FontWeight.Medium } },
      placementOnTop: !this.vertical,
      placement: this.vertical ? Placement.Right : Placement.Top,
      onStateChange: (e) => {
        if (!e.isVisible && this.largeLabel === tool) {
          this.largeLabel = '';
        }
      }
    };
  }

  /** Tool buttons grow in e-ink mode. */
  private side(): number {
    return this.eink ? Size.hitTargetEink : Size.toolButton;
  }

  // Builder parameters do not update, so the on state is read from the component's own props.
  @Builder
  toggleButton(id: string) {
    if (this.objects() && id === 'ruler') {
      Stack({ alignContent: Alignment.Top }) {
        TrayObject({ tool: 'ruler', color: this.c().accent })
          .offset({ y: this.rulerOn ? 0 : 14 })
          .animation(InkMotion.param(Motion.select))
      }
      .width(34)
      .height(84)
      .clip(true)
      .borderRadius({ topLeft: 4, topRight: 4 })
      .accessibilityText(toolLabel(id))
      .id(`tool-${id}`)
      .gesture(this.largeLabelPress(id))
      .bindPopup(this.largeLabel === id, this.largeLabelPopup(id))
      .onClick(() => this.onRuler())
    } else {
      this.toggleIcon(id)
    }
  }

  @Builder
  toggleIcon(id: string) {
    Column() {
      InkIcon({ path: toolIcon(id), color: this.toggleOn(id) ? this.c().onAccentContainer : this.c().onSurface })
    }
    .justifyContent(FlexAlign.Center)
    .width(this.compact ? this.side() - 6 : this.side())
    .height(this.side())
    .borderRadius(Radius.m)
    .backgroundColor(this.toggleOn(id) ? this.c().accentContainer : Color.Transparent)
    .alignSelf(ItemAlign.Center)
    .accessibilityText(toolLabel(id))
    .id(`tool-${id}`)
      .gesture(this.largeLabelPress(id))
      .bindPopup(this.largeLabel === id, this.largeLabelPopup(id))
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
    if (this.objects() && hasTrayObject(tool)) {
      Stack({ alignContent: Alignment.Top }) {
        TrayObject({ tool: tool, color: this.objectColor(tool) })
          .offset({ y: this.tool === tool ? 0 : 14 })
          // Tool select (design/motion.md): the chosen tool rises.
          .animation(InkMotion.param(Motion.select))
      }
      .width(34)
      .height(84)
      .clip(true)
      .borderRadius({ topLeft: 4, topRight: 4 })
      .accessibilityText(toolLabel(tool))
      .id(`tool-${tool}`)
      .gesture(this.largeLabelPress(tool))
      .bindPopup(this.largeLabel === tool, this.largeLabelPopup(tool))
      .onClick(() => this.onPick(tool))
    } else {
      this.iconButton(tool)
    }
  }

  /** The band color of a tray object: the pen's color, the accent for the other tools. */
  private objectColor(tool: string): string {
    return isPenTool(tool) ? rgbPart(this.colorOf(tool)) : this.c().accent;
  }

  @Builder
  iconButton(tool: string) {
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
      .gesture(this.largeLabelPress(tool))
      .bindPopup(this.largeLabel === tool, this.largeLabelPopup(tool))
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
    .alignSelf(ItemAlign.Center)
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
  /** Fill within lines for the highlighter (PEN-32, fill A1); false hides it (no M10 core). */
  @Prop canFill: boolean = false;
  @Prop fillMode: boolean = false;
  @Prop fillGapMm: number = 2;
  /** The watercolor brush's wetness, 0 Dry to 1 Wet (PEN-34, flow 12 "Watercolor: the brush"). */
  @Prop wetness: number = 0.5;
  onWetness: (wetness: number) => void = () => {
  };
  onFillMode: (fill: boolean) => void = () => {
  };
  onFillGapMm: (mm: number) => void = () => {
  };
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
  onClose: () => void = () => {
  };
  /** Flow 2, Pen settings A4: the trash deletes the chosen saved pen; hold one to move it. */
  onDeletePreset: (id: string) => void = () => {
  };
  onMovePreset: (from: number, to: number) => void = () => {
  };
  onRenamePreset: (id: string, name: string) => void = () => {
  };

  build() {
    // The panel above the tray (flow 2, Pen settings A2 and A4).
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        Text($r('app.string.pen_box'))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text($r('app.string.pen_box_hint'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Column() {
          InkIcon({ path: IconPaths.trash, color: this.activePreset.length > 0 ? this.c().onSurface : this.c().outlineStrong,
            iconSize: 18 })
        }
        .justifyContent(FlexAlign.Center)
        .width(36)
        .height(36)
        .borderRadius(10)
        .enabled(this.activePreset.length > 0)
        .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
        .accessibilityText($r('app.string.delete_preset'))
        .id('deletePreset')
        .onClick(() => this.onDeletePreset(this.activePreset))
        Column() {
          InkIcon({ path: IconPaths.close, color: this.c().onSurface, iconSize: 18 })
        }
        .justifyContent(FlexAlign.Center)
        .width(36)
        .height(36)
        .borderRadius(10)
        .backgroundColor(this.c().surface)
        .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
        .accessibilityText($r('app.string.canvas_close'))
        .id('penBoxClose')
        .onClick(() => this.onClose())
      }
      .width('100%')

      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(this.presets, (p: PenPreset, i: number) => {
            this.presetChip(p, i)
          }, (p: PenPreset, i: number) => `${p.id}-${i}-${p.name}-${p.style.color}-${p.style.width}-${p.style.tool}`)
          Column() {
            InkIcon({ path: IconPaths.plus, color: this.c().onSurfaceMuted, iconSize: 18 })
          }
          .justifyContent(FlexAlign.Center)
          .width(52)
          .height(58)
          .borderRadius(12)
          .border({ width: 1.5, color: this.c().outline, style: BorderStyle.Dashed })
          .accessibilityText($r('app.string.save_preset'))
          .id('savePreset')
          .onClick(() => this.onSavePreset())
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      Divider().color(this.c().surfaceSunken)

      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(Spacing.s2) } }) {
        // The pen's name before its kinds, as in the prototype (flow 2, Pen settings A2): the chosen
        // saved pen's name to edit, or the kind's name while no saved pen is chosen.
        if (this.activePresetName().length > 0) {
          TextInput({ text: this.activePresetName() })
            .editMenuOptions(aiTextMenu())
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .width(110)
            .height(34)
            .maxLength(24)
            .borderRadius(8)
            .border({ width: 1.5, color: this.c().accent })
            .backgroundColor(this.c().surfaceRaised)
            .accessibilityText($r('app.string.pen_name'))
            .id('penName')
            .onChange((v: string) => this.onRenamePreset(this.activePreset, v))
        } else {
          Text(toolLabel(this.tool))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .constraintSize({ minWidth: 110 })
        }
        ForEach(this.canvasTools ? CLASSIC_PENS.concat(ART_PENS) : CLASSIC_PENS, (t: string) => {
          Text(toolLabel(t))
            .fontSize(TypeSize.footnote)
            .fontColor(this.tool === t ? this.c().onAccentContainer : this.c().onSurface)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
            .constraintSize({ minHeight: 32 })
            // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
            .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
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
      if (this.canFill && this.tool === 'highlighter') {
        this.fillRows()
      }
      if (this.canvasTools && this.tool === 'watercolor') {
        this.wetnessRow()
      }
      if (this.canvasTools && this.tool !== 'highlighter') {
        Row({ space: Spacing.s2 }) {
          ForEach(['solid', 'dashed', 'dotted'], (st: string) => {
            Text(this.lineStyleLabel(st))
              .fontSize(TypeSize.subhead)
              .fontColor(this.lineStyle === st ? this.c().onAccentContainer : this.c().onSurface)
              .padding({ left: Spacing.s3, right: Spacing.s3 })
              .constraintSize({ minHeight: 32 })
              // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
              .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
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
              .width(30)
              .height(30)
              .fill(color)
              .stroke(this.c().outline)
              .strokeWidth(1)
          }
          .width(38)
          .height(38)
          .borderRadius(Radius.full)
          .border({ width: 2, color: rgbPart(this.color) === rgbPart(color) ? this.c().accent : Color.Transparent })
          .margin({ end: LengthMetrics.vp(4) })
          .responseRegion({ x: -5, y: -5, width: 48, height: 48 })
          .accessibilityText(colorLabel(getContext(this), color))
          .onClick(() => this.onColor(coreColor(color)))
        }, (color: string) => color)
      }
      .width('100%')
    }
    .width(this.panelWidth)
    .padding({ left: 18, right: 18, top: Spacing.s4, bottom: Spacing.s4 })
    .borderRadius(22)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('penBox')
  }

  private activePresetName(): string {
    const p = this.presets.find((x: PenPreset) => x.id === this.activePreset);
    return p === undefined ? '' : p.name;
  }

  /** Hold a saved pen for Move earlier and Move later (ArkUI has no drag in a row of chips here). */
  @Builder
  presetMenu(i: number) {
    Menu() {
      if (i > 0) {
        MenuItem({ content: $r('app.string.move_earlier') })
          .onClick(() => this.onMovePreset(i, i - 1))
      }
      if (i < this.presets.length - 1) {
        MenuItem({ content: $r('app.string.move_later') })
          .onClick(() => this.onMovePreset(i, i + 1))
      }
      MenuItem({ content: $r('app.string.delete_preset') })
        .contentFontColor(this.c().danger)
        .onClick(() => this.onDeletePreset(this.presets[i].id))
    }
  }

  @Builder
  presetChip(p: PenPreset, i: number) {
    Column({ space: 2 }) {
      this.wave(rgbPart(p.style.color), Math.max(1.2, Math.min(p.style.width, 9)), true)
      Text(p.name)
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(68)
    .padding({ top: 6, bottom: 6, left: 2, right: 2 })
    .borderRadius(12)
    .backgroundColor(p.id === this.activePreset ? this.c().accentContainer : this.c().surface)
    .border({ width: 2, color: p.id === this.activePreset ? this.c().accent : Color.Transparent })
    .accessibilityText(p.name)
    .bindContextMenu(this.presetMenu(i), ResponseType.LongPress)
    .id(`preset-${i}`)
    .onClick(() => this.onPreset(p))
  }

  /** The prototype's wave: a pen in the 44 by 22 box, a width in the 40 by 30 box. */
  @Builder
  wave(color: ResourceColor, width: number, preset: boolean) {
    Shape() {
      Path()
        .commands(preset ? 'M4 14 C10 6 14 6 18 12 C22 18 26 18 30 10 C34 2 38 4 40 8' :
          'M5 22 C9 8 15 6 17 16 C19 26 23 28 27 18 C31 8 33 8 35 12')
    }
    .viewPort({ x: 0, y: 0, width: preset ? 44 : 40, height: preset ? 22 : 30 })
    .width(preset ? 44 : 36)
    .height(preset ? 20 : 26)
    .fill(Color.Transparent)
    .stroke(color)
    .strokeWidth(width)
    .strokeLineCap(LineCapStyle.Round)
  }

  @Builder
  widthButton(w: number, i: number) {
    Stack() {
      this.wave(widthStep(this.tool, this.penWidth) === i ? this.c().surface : rgbPart(this.color),
        Math.max(1.2, Math.min(w * 1.6, 9)), false)
    }
    .width(56)
    .height(48)
    .borderRadius(12)
    .backgroundColor(widthStep(this.tool, this.penWidth) === i ? this.c().onSurface : this.c().surface)
    .accessibilityText(`${WIDTH_LABELS_MM[i]} mm`)
    .onClick(() => this.onWidth(w * widthFactor(this.tool)))
  }

  @Builder
  sliderRow(label: Resource, angle: boolean) {
    Row({ space: Spacing.s2 }) {
      Text(label)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .constraintSize({ minWidth: 96 })
      InkSlider({
        value: angle ? this.nibAngle : this.ratio,
        min: angle ? 0 : 1,
        max: angle ? 90 : 12,
        step: angle ? 5 : 1,
        label: label,
        onValue: (v: number) => {
          if (angle) {
            this.onNib(v, this.ratio);
          } else {
            this.onNib(this.nibAngle, v);
          }
        }
      })
        .layoutWeight(1)
      Text(angle ? `${Math.round(this.nibAngle)}°` : `${Math.round(this.ratio)}:1`)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurface)
        .constraintSize({ minWidth: 40 })
    }
    .width('100%')
  }

  /** Wetness: Dry · Medium · Wet, the core's three steps (PEN-34 T4); the same chips as the line styles. */
  @Builder
  wetnessRow() {
    Row({ space: Spacing.s2 }) {
      Text($r('app.string.watercolor_wetness'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .margin({ end: LengthMetrics.vp(Spacing.s2) })
      ForEach(watercolorWetnessSteps(), (w: number, i: number) => {
        Text(this.wetnessLabel(i))
          .fontSize(TypeSize.subhead)
          .fontColor(this.wetnessIs(i) ? this.c().onAccentContainer : this.c().onSurface)
          .padding({ left: Spacing.s3, right: Spacing.s3 })
          .constraintSize({ minHeight: 32 })
          // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
          .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
          .borderRadius(Radius.full)
          .backgroundColor(this.wetnessIs(i) ? this.c().accentContainer : this.c().surface)
          .border({ width: 1, color: this.wetnessIs(i) ? this.c().accentContainer : this.c().outline })
          .onClick(() => this.onWetness(w))
      }, (w: number) => `${w}`)
    }
    .width('100%')
    .id('watercolorWetness')
  }

  private wetnessIs(i: number): boolean {
    return wetnessStep(this.wetness, watercolorWetnessSteps()) === i;
  }

  private wetnessLabel(i: number): Resource {
    if (i === 0) {
      return $r('app.string.watercolor_dry');
    }
    return i === 1 ? $r('app.string.watercolor_medium') : $r('app.string.watercolor_wet');
  }

  /** Stroke | Fill within lines, then Close gaps 0 to 5 mm (flow 12, fill A1). */
  @Builder
  fillRows() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        ForEach([false, true], (fill: boolean) => {
          Text(fill ? $r('app.string.fill_mode_fill') : $r('app.string.fill_mode_stroke'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.fillMode === fill ? this.c().onAccentContainer : this.c().onSurface)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
            .constraintSize({ minHeight: 32 })
            .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .borderRadius(Radius.full)
            .backgroundColor(this.fillMode === fill ? this.c().accentContainer : this.c().surface)
            .border({ width: 1, color: this.fillMode === fill ? this.c().accentContainer : this.c().outline })
            .onClick(() => this.onFillMode(fill))
            .id(fill ? 'fillModeFill' : 'fillModeStroke')
        }, (fill: boolean) => `${fill}`)
      }
      .width('100%')
      if (this.fillMode) {
        Row({ space: Spacing.s2 }) {
          Text($r('app.string.fill_close_gaps')).fontSize(TypeSize.subhead).fontColor(this.c().onSurface)
          InkSlider({
            value: this.fillGapMm,
            min: 0,
            max: 5,
            step: 0.5,
            label: $r('app.string.fill_close_gaps'),
            controlId: 'fillGapSlider',
            onValue: (v: number) => this.onFillGapMm(v)
          })
            .layoutWeight(1)
          Text($r('app.string.fill_gap_mm', `${Math.round(this.fillGapMm * 10) / 10}`))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
        }
        .width('100%')
        Text($r('app.string.fill_under_ink')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      } else {
        Text($r('app.string.fill_tip_finger')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      }
    }
    .alignItems(HorizontalAlign.Start)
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
    if (this.tool === 'watercolor') {
      // A broad brush: its width in whole mm (14 mm by default, PEN-34).
      return `${Math.round(WIDTHS_PT[widthStep(this.tool, this.penWidth)] * widthFactor(this.tool) / (72 / 25.4))} mm`;
    }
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
          InkSwitch({
            isOn: this.scribble,
            label: $r('app.string.eraser_scribble'),
            onToggle: (on: boolean) => this.onScribble(on)
          })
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
      .constraintSize({ minHeight: 32 })
      // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
      .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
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
      .constraintSize({ minHeight: 36 })
      // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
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
