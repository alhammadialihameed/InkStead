// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { PenPreset, PenTool } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { coreColor, rgbPart } from './InkGeometry';
import {
  ERASER_RADII,
  HIGHLIGHTER_FACTOR,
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

/**
 * The floating pen tray, bottom centre (design/app-frame.md): ballpoint, fountain pen, pencil,
 * highlighter, eraser, lasso, then three quick colors. Tapping the active pen or eraser again opens
 * its settings.
 */
@Component
export struct ToolTray {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop tool: string = 'ballpoint';
  /** Color of each pen, in PEN_TOOLS order, "#RRGGBBAA". */
  @Prop penColors: string[] = [];
  @Prop compact: boolean = false;
  onPick: (tool: string) => void = () => {
  };
  onColor: (color: string) => void = () => {
  };

  build() {
    Row({ space: this.compact ? 0 : Spacing.s1 }) {
      ForEach(TRAY_TOOLS, (tool: string) => {
        this.toolButton(tool)
      }, (tool: string) => tool)

      Divider()
        .vertical(true)
        .height(24)
        .color(this.c().outline)
        .margin({ left: Spacing.s1, right: Spacing.s1 })

      ForEach(TRAY_COLORS, (color: string) => {
        this.colorDot(color)
      }, (color: string) => color)
    }
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .height(Size.toolButton + Spacing.s3)
    .borderRadius(Radius.full)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow(ShadowStyle.OUTER_DEFAULT_SM)
    .id('toolTray')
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
    .width(this.compact ? Size.toolButton - 6 : Size.toolButton)
    .height(Size.toolButton)
    .borderRadius(Radius.m)
    .backgroundColor(this.tool === tool ? this.c().accentContainer : Color.Transparent)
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
    .onClick(() => this.onColor(coreColor(color)))
  }

  private colorOf(tool: string): string {
    const i = PEN_TOOLS.indexOf(tool as PenTool);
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
  onPreset: (preset: PenPreset) => void = () => {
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

      Row({ space: Spacing.s2 }) {
        ForEach(PEN_TOOLS, (t: string) => {
          Text(toolLabel(t))
            .fontSize(TypeSize.subhead)
            .fontColor(this.tool === t ? this.c().onAccentContainer : this.c().onSurface)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
            .height(36)
            .borderRadius(Radius.full)
            .backgroundColor(this.tool === t ? this.c().accentContainer : this.c().surfaceRaised)
            .border({ width: 1, color: this.tool === t ? this.c().accentContainer : this.c().outline })
            .onClick(() => this.onTool(t))
        }, (t: string) => t)
      }
      .width('100%')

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
  onPartial: (partial: boolean) => void = () => {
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
  choice(label: Resource, partial: boolean) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.partial === partial ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .height(36)
      .borderRadius(Radius.full)
      .backgroundColor(this.partial === partial ? this.c().accentContainer : this.c().surfaceRaised)
      .border({ width: 1, color: this.partial === partial ? this.c().accentContainer : this.c().outline })
      .onClick(() => this.onPartial(partial))
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
