// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { coreColor, rgbPart } from '../editor/InkGeometry';
import { PANEL_COLORS, toolIcon, toolLabel } from '../editor/PenState';
import { ShapePanelGroup } from 'libinkstead_ohos.so';
import { MirrorAxis } from './CanvasApi';
import { shapeNewKinds, shapePanelGroups } from './CanvasBridge';
import { isOpenShape, shapeIconPath } from './ShapeCatalog';
import { ToolSettings } from './ToolSettings';
import { CanvasPrefs } from './CanvasPrefs';
import { laserColor, TAPE_COLORS, TAPE_PATTERNS, TAPE_WIDTHS_MM } from './ToolsMath';
import { InkButton, InkButtonVariant, InkSelection, InkSlider, InkSwitch } from 'inkdesign';

// The option panels of the M4 tools, in the style of the pen box (design/components.css: raised
// surface, l radius, outline border, md shadow). Each edits the editor's ToolSettings in place and
// reports the change; `v` makes the panel redraw after a change, since the settings object is
// not observed.

const PANEL_W = 328;
/** The shape panel's tallest; it scrolls beyond (PEN-33: 32 shapes in three groups). */
const SHAPE_PANEL_MAX_H = 560;

@Component
struct PanelTitle {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop title: ResourceStr = '';

  build() {
    Text(this.title)
      .fontSize(TypeSize.headline)
      .fontWeight(FontWeights.headline)
      .fontColor(inkColors(this.colorMode).onSurface)
  }
}

/**
 * The shape panel (PEN-19, PEN-33): "Always shapes", the shapes in the core's three groups (the eight
 * new ones ringed, with the hint), fill, arrow heads and hold-to-snap.
 */
@Component
export struct ShapePanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  settings: ToolSettings = new ToolSettings();
  onChanged: () => void = () => {
  };
  @State private v: number = 0;
  private groups: ShapePanelGroup[] = shapePanelGroups();
  private newKinds: string[] = shapeNewKinds();

  build() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        PanelTitle({ title: $r('app.string.tool_shapes') })
        Text($r('app.string.shape_auto'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.isKind(this.v, 'auto') ? this.c().onAccentContainer : this.c().onSurface)
          .padding({ left: Spacing.s3, right: Spacing.s3 })
          .constraintSize({ minHeight: 36 })
          // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
          .responseRegion([{ x: 0, y: -6, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
          .borderRadius(Radius.full)
          .backgroundColor(this.isKind(this.v, 'auto') ? this.c().accentContainer : this.c().surface)
          .border(InkSelection.controlEdge(this.c(), this.isKind(this.v, 'auto')))
          .onClick(() => this.set(() => {
            this.settings.shapeKind = 'auto';
          }))
        // The core's groups (PEN-33 T9): Basic, Lines and curves, Marks; new shapes have a ring.
        ForEach(this.groups, (g: ShapePanelGroup) => {
          Text(this.groupName(g.id))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .accessibilityLevel('yes')
          Grid() {
            ForEach(g.kinds, (kind: string) => {
              GridItem() {
                Stack() {
                  if (this.newKinds.indexOf(kind) >= 0) {
                    Circle()
                      .width(Size.hitTarget - 6)
                      .height(Size.hitTarget - 6)
                      .fillOpacity(0)
                      .stroke(this.c().accent)
                      .strokeWidth(1.5)
                  }
                  InkIcon({ path: shapeIconPath(kind),
                    color: this.isKind(this.v, kind) ? this.c().onAccentContainer : this.c().onSurface })
                }
                .width(Size.hitTarget)
                .height(Size.hitTarget)
                .borderRadius(Radius.m)
                .backgroundColor(this.isKind(this.v, kind) ? this.c().accentContainer : Color.Transparent)
                .border(InkSelection.edge(this.c(), this.isKind(this.v, kind)))
                .accessibilityText(this.shapeName(kind))
                .accessibilityDescription(this.newMark(kind))
                .onClick(() => this.set(() => {
                  this.settings.shapeKind = kind;
                }))
              }
            }, (kind: string) => kind)
          }
          .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr')
          .rowsGap(Spacing.s1)
          .height(Math.ceil(g.kinds.length / 6) * (Size.hitTarget + Spacing.s1))
          .width('100%')
        }, (g: ShapePanelGroup) => g.id)
        Text($r('app.string.shape_new_hint'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)

        Text($r('app.string.shape_fill'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        Flex({ wrap: FlexWrap.Wrap }) {
          Stack() {
            InkIcon({ path: 'M 6 6 L 18 18', color: this.c().onSurfaceMuted })
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .borderRadius(Radius.full)
          .border({ width: this.fillIs(this.v, '') ? 2 : 1,
            color: this.fillIs(this.v, '') ? this.c().accent : this.c().outlineStrong })
          .accessibilityText($r('app.string.shape_no_fill'))
          .onClick(() => this.set(() => {
            this.settings.shapeFill = '';
          }))
          ForEach(PANEL_COLORS.slice(0, 9), (color: string) => {
            Stack() {
              Circle()
                .width(Size.swatch)
                .height(Size.swatch)
                .fill(color)
                .fillOpacity(0.35)
                .stroke(this.fillIs(this.v, coreColor(color)) ? this.c().accent : this.c().outline)
                .strokeWidth(this.fillIs(this.v, coreColor(color)) ? 3 : 1)
            }
            .width(Size.hitTarget)
            .height(Size.hitTarget)
            .onClick(() => this.set(() => {
              this.settings.shapeFill = this.fillOf(color);
            }))
          }, (color: string) => color)
        }
        .width('100%')

        if (this.showsHeads(this.v)) {
          Row({ space: Spacing.s2 }) {
            this.chip($r('app.string.heads_none'), 'none')
            this.chip($r('app.string.heads_end'), 'end')
            this.chip($r('app.string.heads_both'), 'both')
          }
        }

        Row() {
          Text($r('app.string.shape_hold_to_snap'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          InkSwitch({
            isOn: this.settings.holdToShape !== 'off',
            label: $r('app.string.shape_hold_to_snap'),
            onToggle: (on: boolean) => this.set(() => {
              this.settings.holdToShape = on ? 'short' : 'off';
              CanvasPrefs.set('holdToShape', this.settings.holdToShape);
            })
          })
        }
        .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(Spacing.s4)
    }
    // Thirty-two shapes in three groups can be taller than a phone in landscape: the panel scrolls.
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.None)
    .constraintSize({ maxHeight: SHAPE_PANEL_MAX_H })
    .width(PANEL_W)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a panel container
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('shapePanel')
  }

  /** "New" for the screen reader on a ringed shape. */
  private newMark(kind: string): string {
    if (this.newKinds.indexOf(kind) < 0) {
      return '';
    }
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.shape_new').id);
    } catch (e) {
      return '';
    }
  }

  private groupName(id: string): Resource {
    if (id === 'lines') {
      return $r('app.string.shape_group_lines');
    }
    return id === 'marks' ? $r('app.string.shape_group_marks') : $r('app.string.shape_group_basic');
  }

  @Builder
  chip(label: Resource, heads: string) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.headsIs(this.v, heads) ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .constraintSize({ minHeight: 32 })
      // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
      .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(Radius.full)
      .backgroundColor(this.headsIs(this.v, heads) ? this.c().accentContainer : this.c().surface)
      .border(InkSelection.controlEdge(this.c(), this.headsIs(this.v, heads)))
      .onClick(() => this.set(() => {
        this.settings.heads = heads;
      }))
  }

  private set(change: () => void): void {
    change();
    this.v++;
    this.onChanged();
  }

  // The version argument ties each read to `v`, so the attribute updates after a change.
  private isKind(v: number, kind: string): boolean {
    return v >= 0 && this.settings.shapeKind === kind;
  }

  private fillIs(v: number, color: string): boolean {
    return v >= 0 && rgbPart(this.settings.shapeFill) === rgbPart(color);
  }

  private headsIs(v: number, heads: string): boolean {
    return v >= 0 && this.settings.heads === heads;
  }

  private showsHeads(v: number): boolean {
    return v >= 0 && (this.settings.shapeKind === 'auto' || isOpenShape(this.settings.shapeKind));
  }

  /** Fills are the color at 35 % opacity, so ink under them stays readable. */
  private fillOf(color: string): string {
    return `${coreColor(color).substring(0, 7)}59`;
  }

  private shapeName(kind: string): Resource {
    switch (kind) {
      case 'line':
        return $r('app.string.shape_line');
      case 'arrow':
        return $r('app.string.shape_arrow');
      case 'doubleArrow':
        return $r('app.string.shape_double_arrow');
      case 'curvedArrow':
        return $r('app.string.shape_curved_arrow');
      case 'rectangle':
        return $r('app.string.shape_rectangle');
      case 'roundedRectangle':
        return $r('app.string.shape_rounded_rectangle');
      case 'square':
        return $r('app.string.shape_square');
      case 'circle':
        return $r('app.string.shape_circle');
      case 'ellipse':
        return $r('app.string.shape_ellipse');
      case 'triangle':
        return $r('app.string.shape_triangle');
      case 'rightTriangle':
        return $r('app.string.shape_right_triangle');
      case 'diamond':
        return $r('app.string.shape_diamond');
      case 'parallelogram':
        return $r('app.string.shape_parallelogram');
      case 'trapezoid':
        return $r('app.string.shape_trapezoid');
      case 'pentagon':
        return $r('app.string.shape_pentagon');
      case 'hexagon':
        return $r('app.string.shape_hexagon');
      case 'octagon':
        return $r('app.string.shape_octagon');
      case 'star':
        return $r('app.string.shape_star');
      case 'heart':
        return $r('app.string.shape_heart');
      case 'cloud':
        return $r('app.string.shape_cloud');
      case 'speechBubble':
        return $r('app.string.shape_speech_bubble');
      case 'cylinder':
        return $r('app.string.shape_cylinder');
      case 'cube':
        return $r('app.string.shape_cube');
      case 'polyline':
        return $r('app.string.shape_polyline');
      case 'polygon':
        return $r('app.string.shape_polygon');
      case 'curve':
        return $r('app.string.shape_curve');
      case 'arc':
        return $r('app.string.shape_arc');
      case 'sine':
        return $r('app.string.shape_sine');
      case 'pie':
        return $r('app.string.shape_pie');
      case 'brace':
        return $r('app.string.shape_brace');
      case 'callout':
        return $r('app.string.shape_callout');
      default:
        return $r('app.string.shape_axes');
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Tape (PEN-22, flow 6 A1): color, pattern, width, straight or freehand, show or hide all. */
@Component
export struct TapePanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  settings: ToolSettings = new ToolSettings();
  onChanged: () => void = () => {
  };
  onShowAll: (open: boolean) => void = () => {
  };
  @State private v: number = 0;

  build() {
    Column({ space: Spacing.s3 }) {
      PanelTitle({ title: $r('app.string.tool_tape') })
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(TAPE_COLORS, (color: string) => {
          Stack() {
            Circle()
              .width(Size.swatch)
              .height(Size.swatch)
              .fill(rgbPart(color))
              .stroke(this.colorIs(this.v, color) ? this.c().accent : this.c().outline)
              .strokeWidth(this.colorIs(this.v, color) ? 3 : 1)
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .onClick(() => this.set(() => {
            this.settings.tapeColor = color;
          }))
        }, (color: string) => color)
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
        ForEach(TAPE_PATTERNS, (p: string) => {
          Text(this.patternLabel(p))
            .fontSize(TypeSize.subhead)
            .fontColor(this.patternIs(this.v, p) ? this.c().onAccentContainer : this.c().onSurface)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
            .constraintSize({ minHeight: 32 })
            // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
            .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .borderRadius(Radius.full)
            .backgroundColor(this.patternIs(this.v, p) ? this.c().accentContainer : this.c().surface)
            .border(InkSelection.controlEdge(this.c(), this.patternIs(this.v, p)))
            .onClick(() => this.set(() => {
              this.settings.tapePattern = p;
            }))
        }, (p: string) => p)
      }
      .width('100%')

      Row({ space: Spacing.s2 }) {
        Text($r('app.string.tape_width'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        InkSlider({
          value: TAPE_WIDTHS_MM.indexOf(this.settings.tapeWidthMm),
          min: 0,
          max: TAPE_WIDTHS_MM.length - 1,
          step: 1,
          stops: true,
          label: $r('app.string.tape_width'),
          onValue: (i: number) => this.set(() => {
            this.settings.tapeWidthMm = TAPE_WIDTHS_MM[Math.round(i)];
          })
        })
          .layoutWeight(1)
        Text(this.widthText(this.v))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
          .constraintSize({ minWidth: 48 })
      }
      .width('100%')

      Row() {
        Text($r('app.string.tape_freehand'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.settings.tapeFreehand,
          label: $r('app.string.tape_freehand'),
          onToggle: (on: boolean) => this.set(() => {
            this.settings.tapeFreehand = on;
          })
        })
      }
      .width('100%')

      Row({ space: Spacing.s2 }) {
        InkButton({
          label: $r('app.string.tape_show_all'),
          variant: InkButtonVariant.SECONDARY,
          onTap: () => this.onShowAll(true)
        })
        InkButton({
          label: $r('app.string.tape_hide_all'),
          variant: InkButtonVariant.SECONDARY,
          onTap: () => this.onShowAll(false)
        })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width(PANEL_W)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a panel container
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('tapePanel')
  }

  private set(change: () => void): void {
    change();
    this.v++;
    this.onChanged();
  }

  private colorIs(v: number, color: string): boolean {
    return v >= 0 && rgbPart(this.settings.tapeColor) === rgbPart(color);
  }

  private patternIs(v: number, p: string): boolean {
    return v >= 0 && this.settings.tapePattern === p;
  }

  private widthText(v: number): string {
    return v >= 0 ? `${this.settings.tapeWidthMm} mm` : '';
  }

  private patternLabel(p: string): Resource {
    switch (p) {
      case 'stripes':
        return $r('app.string.tape_stripes');
      case 'dots':
        return $r('app.string.tape_dots');
      case 'checks':
        return $r('app.string.tape_checks');
      case 'washi':
        return $r('app.string.tape_washi');
      default:
        return $r('app.string.tape_solid');
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Laser (PEN-23): trail or dot, and the color. Nothing is saved. */
@Component
export struct LaserPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  settings: ToolSettings = new ToolSettings();
  onChanged: () => void = () => {
  };
  @State private v: number = 0;
  private colors: string[] = ['red', 'green', 'blue', 'yellow', 'white'];

  build() {
    Column({ space: Spacing.s3 }) {
      PanelTitle({ title: $r('app.string.tool_laser') })
      Row() {
        Text($r('app.string.laser_trail'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.settings.laserTrail,
          label: $r('app.string.laser_trail'),
          onToggle: (on: boolean) => this.set(() => {
            this.settings.laserTrail = on;
            CanvasPrefs.set('laserTrail', on);
          })
        })
      }
      .width('100%')
      Row({ space: Spacing.s1 }) {
        ForEach(this.colors, (name: string) => {
          Stack() {
            Circle()
              .width(Size.swatch)
              .height(Size.swatch)
              .fill(this.swatch(name))
              .stroke(this.colorIs(this.v, name) ? this.c().accent : this.c().outline)
              .strokeWidth(this.colorIs(this.v, name) ? 3 : 1)
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .onClick(() => this.set(() => {
            this.settings.laserColor = name;
          }))
        }, (name: string) => name)
      }
      Text($r('app.string.laser_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
    .alignItems(HorizontalAlign.Start)
    .width(PANEL_W)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a panel container
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('laserPanel')
  }

  private set(change: () => void): void {
    change();
    this.v++;
    this.onChanged();
  }

  private colorIs(v: number, name: string): boolean {
    return v >= 0 && this.settings.laserColor === name;
  }

  /** The laser's own colors (PEN-23), as the canvas draws them on a light page. */
  private swatch(name: string): string {
    return laserColor(name, false);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * The tools popover from the tray: tape, laser, connector, measure and insert space as tools;
 * the ruler kinds and the mirror axis as switches (PEN-21, PEN-29); scale and units for measuring.
 */
@Component
export struct MoreToolsPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  settings: ToolSettings = new ToolSettings();
  @Prop tool: string = '';
  /** Pens the phone's tray had no room for (HDS sizes), shown first. */
  @Prop trayHidden: string[] = [];
  @Prop pageW: number = 595.28;
  @Prop pageH: number = 841.89;
  onPick: (tool: string) => void = () => {
  };
  /** A ruler kind to show, or '' to put it away. */
  onRuler: (kind: string) => void = () => {
  };
  onMirror: (axis: MirrorAxis | undefined) => void = () => {
  };
  /** The zoom window (PEN-26) on or off. */
  onZoomWindow: (on: boolean) => void = () => {
  };
  onChanged: () => void = () => {
  };
  @State private v: number = 0;

  /** A tool as the panel's tiles show it; a tap picks it. */
  @Builder
  toolTile(t: string) {
    Column({ space: 2 }) {
      InkIcon({ path: toolIcon(t), color: this.tool === t ? this.c().onAccentContainer : this.c().onSurface })
      Text(toolLabel(t))
        .fontSize(TypeSize.caption)
        .fontColor(this.tool === t ? this.c().onAccentContainer : this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height(Size.hitTarget + 16)
    .borderRadius(Radius.m)
    .backgroundColor(this.tool === t ? this.c().accentContainer : Color.Transparent)
    .border(InkSelection.edge(this.c(), this.tool === t))
    .id(`tool-${t}`)
    .onClick(() => this.onPick(t))
  }

  build() {
    Column({ space: Spacing.s3 }) {
      PanelTitle({ title: $r('app.string.tool_more_tools') })
      if (this.trayHidden.length > 0) {
        Grid() {
          ForEach(this.trayHidden, (t: string) => {
            GridItem() {
              this.toolTile(t)
            }
          }, (t: string) => t)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr 1fr')
        .rowsGap(Spacing.s1)
        .height((Size.hitTarget + 16) * Math.ceil(this.trayHidden.length / 5) + Spacing.s1 *
          (Math.ceil(this.trayHidden.length / 5) - 1))
        .width('100%')
        .id('moreTrayTools')
      }
      Grid() {
        ForEach(['tape', 'laser', 'connector', 'measure', 'space'], (t: string) => {
          GridItem() {
            Column({ space: 2 }) {
              InkIcon({ path: toolIcon(t), color: this.tool === t ? this.c().onAccentContainer : this.c().onSurface })
              Text(toolLabel(t))
                .fontSize(TypeSize.caption)
                .fontColor(this.tool === t ? this.c().onAccentContainer : this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .justifyContent(FlexAlign.Center)
            .width('100%')
            .height(Size.hitTarget + 16)
            .borderRadius(Radius.m)
            .backgroundColor(this.tool === t ? this.c().accentContainer : Color.Transparent)
            .border(InkSelection.edge(this.c(), this.tool === t))
            .id(`tool-${t}`)
            .onClick(() => this.onPick(t))
          }
        }, (t: string) => t)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr')
      .height(Size.hitTarget + 16)
      .width('100%')

      Text($r('app.string.ruler_kind'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s2 }) {
        this.rulerChip($r('app.string.ruler_ruler'), 'ruler')
        this.rulerChip($r('app.string.ruler_setsquare'), 'setsquare')
        this.rulerChip($r('app.string.ruler_protractor'), 'protractor')
      }

      Text($r('app.string.mirror'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s2 }) {
        this.mirrorChip($r('app.string.mirror_off'), '')
        this.mirrorChip($r('app.string.mirror_vertical'), 'vertical')
        this.mirrorChip($r('app.string.mirror_horizontal'), 'horizontal')
        this.mirrorChip($r('app.string.mirror_both'), 'both')
      }

      Row() {
        Text($r('app.string.zoom_window'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.settings.zoomWindow,
          label: $r('app.string.zoom_window'),
          controlId: 'zoomWindowSwitch',
          onToggle: (on: boolean) => this.onZoomWindow(on)
        })
      }
      .width('100%')
      Row() {
        Text($r('app.string.measure_inches'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.settings.inches,
          label: $r('app.string.measure_inches'),
          onToggle: (on: boolean) => this.set(() => {
            this.settings.inches = on;
          })
        })
      }
      .width('100%')
      Row({ space: Spacing.s2 }) {
        Text($r('app.string.measure_scale'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        ForEach([1, 10, 100], (k: number) => {
          Text(`1:${k}`)
            .fontSize(TypeSize.subhead)
            .fontColor(this.scaleIs(this.v, k) ? this.c().onAccentContainer : this.c().onSurface)
            .padding({ left: Spacing.s2, right: Spacing.s2 })
            .constraintSize({ minHeight: 32 })
            // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
            .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .borderRadius(Radius.full)
            .backgroundColor(this.scaleIs(this.v, k) ? this.c().accentContainer : this.c().surface)
            .border(InkSelection.controlEdge(this.c(), this.scaleIs(this.v, k)))
            .onClick(() => this.set(() => {
              this.settings.rulerScale = k;
            }))
        }, (k: number) => `${k}`)
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width(PANEL_W + 32)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a panel container
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('moreToolsPanel')
  }

  @Builder
  rulerChip(label: Resource, kind: string) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.rulerIs(this.v, kind) ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .constraintSize({ minHeight: 32 })
      // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
      .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(Radius.full)
      .backgroundColor(this.rulerIs(this.v, kind) ? this.c().accentContainer : this.c().surface)
      .border(InkSelection.controlEdge(this.c(), this.rulerIs(this.v, kind)))
      .onClick(() => {
        this.onRuler(this.rulerIs(this.v, kind) ? '' : kind);
        this.v++;
      })
  }

  @Builder
  mirrorChip(label: Resource, kind: string) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.mirrorIs(this.v, kind) ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .constraintSize({ minHeight: 32 })
      // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
      .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(Radius.full)
      .backgroundColor(this.mirrorIs(this.v, kind) ? this.c().accentContainer : this.c().surface)
      .border(InkSelection.controlEdge(this.c(), this.mirrorIs(this.v, kind)))
      .onClick(() => {
        const axis: MirrorAxis | undefined = kind.length === 0 ? undefined :
          { kind: kind, x: this.pageW / 2, y: this.pageH / 2, angleDeg: 0 };
        this.onMirror(axis);
        this.v++;
      })
  }

  private set(change: () => void): void {
    change();
    this.v++;
    this.onChanged();
  }

  private rulerIs(v: number, kind: string): boolean {
    const r = this.settings.ruler;
    return v >= 0 && r !== undefined && r.kind === kind;
  }

  private mirrorIs(v: number, kind: string): boolean {
    const m = this.settings.mirror;
    return v >= 0 && (m === undefined ? kind.length === 0 : m.kind === kind);
  }

  private scaleIs(v: number, k: number): boolean {
    return v >= 0 && this.settings.rulerScale === k;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
