// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { DeviceInfo } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { SyncCenter } from '../core/SyncCenter';
import { platformLabel } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { dark, FontWeights, Ink, light, paper, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { util } from '@kit.ArkTS';
import { relativeTime } from '../sync/SyncText';
import { InkIcon } from './InkIcon';
import { PenPressure } from '../common/PenPressure';
import { InkButton, InkButtonVariant } from 'inkdesign';

/*
 * Parts of the settings groups of flow 8: the theme cards, the pen test page, the shortcuts and
 * licenses lists, and the devices of Sync and devices.
 */

/** Settings › Appearance › Theme: a card per theme with a small page in its colors. */
@Component
export struct ThemeCards {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop theme: string = 'system';
  onPick: (id: string) => void = () => {
  };

  build() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s3), cross: LengthMetrics.vp(Spacing.s3) } }) {
      this.card('light', $r('app.string.theme_light'))
      this.card('paper', $r('app.string.theme_paper'))
      this.card('dark', $r('app.string.theme_dark'))
      this.card('system', $r('app.string.theme_system'))
    }
    .width('100%')
    .padding(Spacing.s3)
  }

  @Builder
  card(id: string, label: Resource) {
    Column({ space: 6 }) {
      Stack() {
        if (id === 'system') {
          Row() {
            Column() {
              this.page(light)
            }
            .width('50%')
            .height('100%')
            Column() {
              this.page(dark)
            }
            .width('50%')
            .height('100%')
          }
          .width('100%')
          .height('100%')
        } else {
          Column() {
            this.page(id === 'dark' ? dark : id === 'paper' ? paper : light)
          }
          .width('100%')
          .height('100%')
        }
      }
      .width(112)
      .height(68)
      .borderRadius(10)
      .clip(true)
      .border({ width: this.theme === id ? 2 : 1, color: this.theme === id ? this.c().accent : this.c().outline, radius: 10 })
      Row({ space: 4 }) {
        Text(label)
          .fontSize(TypeSize.subhead)
          .fontWeight(this.theme === id ? FontWeights.headline : FontWeights.body)
          .fontColor(this.theme === id ? this.c().accent : this.c().onSurface)
          .layoutWeight(1)
        if (this.theme === id) {
          Stack() {
            InkIcon({ path: IconPaths.check, iconSize: 12, color: this.c().onAccent })
          }
          .width(18)
          .height(18)
          .borderRadius(9)
          .backgroundColor(this.c().accent)
        }
      }
      .width(112)
    }
    .alignItems(HorizontalAlign.Start)
    .padding(4)
    .borderRadius(10)
    .accessibilityGroup(true)
    .accessibilitySelected(this.theme === id)
    .onClick(() => this.onPick(id))
    .id(`theme-${id}`)
  }

  /** A page with three written lines in the colors of a theme. */
  @Builder
  page(t: ThemeColors) {
    Column({ space: 8 }) {
      Divider().strokeWidth(2).color(t.onSurface).width('70%').lineCap(LineCapStyle.Round)
      Divider().strokeWidth(2).color(t.onSurface).width('70%').lineCap(LineCapStyle.Round)
      Divider().strokeWidth(2).color(t.onSurface).width('45%').lineCap(LineCapStyle.Round)
      Divider().strokeWidth(2).color(t.accent).width('30%').lineCap(LineCapStyle.Round)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 12 })
    .backgroundColor(t.surfaceRaised)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

class Segment {
  x0: number;
  y0: number;
  x1: number;
  y1: number;
  width: number;

  constructor(x0: number, y0: number, x1: number, y1: number, width: number) {
    this.x0 = x0;
    this.y0 = y0;
    this.x1 = x1;
    this.y1 = y1;
    this.width = width;
  }
}

/**
 * Settings › Pen and handwriting › Check your pen: a page to write on that shows the pressure and
 * the tilt as the pen reports them.
 */
@Component
export struct PenTestPage {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State pressure: number = -1;
  @State tilt: number = -1;
  /** '', 'pen' or 'finger'. */
  @State tool: string = '';
  @State empty: boolean = true;
  private segments: Segment[] = [];
  private lastX: number = -1;
  private lastY: number = -1;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Column({ space: Spacing.s3 }) {
      Row() {
        Text($r('app.string.pen_test_hint'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
        InkButton({
          label: $r('app.string.pen_test_clear'),
          variant: InkButtonVariant.QUIET,
          controlId: 'penTestClear',
          onTap: () => this.clear()
        })
      }
      .width('100%')
      Stack() {
        Canvas(this.ctx)
          .width('100%')
          .height('100%')
          .onTouch((e: TouchEvent) => this.touch(e))
        if (this.empty) {
          Text($r('app.string.pen_test_area'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurfaceMuted)
            .hitTestBehavior(HitTestMode.None)
        }
      }
      .width('100%')
      .height(280)
      .borderRadius(12)
      .clip(true)
      .backgroundColor('#FFFFFF') // ink-content: the pen test is a sheet of white paper in every theme
      .border({ width: 1, color: this.c().outline, radius: 12 })
      .accessibilityText($r('app.string.pen_test_area'))
      .id('penTestArea')
      Row({ space: Spacing.s6 }) {
        this.meter($r('app.string.pen_test_pressure'), this.pressure < 0 || this.tool !== 'pen' ? '–' :
          `${Math.round(this.pressure * 100)} %`)
        this.meter($r('app.string.pen_test_tilt'), this.tilt < 0 ? '–' : `${Math.round(this.tilt)}°`)
        this.meterRes($r('app.string.pen_test_tool'), this.tool === 'pen' ? $r('app.string.pen_test_tool_pen') :
          (this.tool === 'finger' ? $r('app.string.pen_test_tool_finger') : $r('app.string.pen_test_none')))
      }
      .width('100%')
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s6))
    .id('penTest')
  }

  @Builder
  meter(label: Resource, value: string) {
    Column() {
      Text(label).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      Text(value).fontSize(TypeSize.headline).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
    }
    .alignItems(HorizontalAlign.Start)
    .accessibilityGroup(true)
  }

  @Builder
  meterRes(label: Resource, value: Resource) {
    Column() {
      Text(label).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      Text(value).fontSize(TypeSize.headline).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
    }
    .alignItems(HorizontalAlign.Start)
    .accessibilityGroup(true)
  }

  private touch(e: TouchEvent): void {
    const t = e.touches.length > 0 ? e.touches[0] : e.changedTouches[0];
    if (t === undefined) {
      return;
    }
    const pen = e.sourceTool === SourceTool.Pen;
    this.tool = pen ? 'pen' : 'finger';
    const p = Math.max(0, Math.min(1, e.pressure ?? 0));
    this.pressure = p;
    // The angle between the pen and the screen's normal, from the two tilts.
    const tx = (e.tiltX ?? 0) * Math.PI / 180;
    const ty = (e.tiltY ?? 0) * Math.PI / 180;
    this.tilt = pen ? Math.atan(Math.sqrt(Math.tan(tx) * Math.tan(tx) + Math.tan(ty) * Math.tan(ty))) * 180 / Math.PI : -1;
    if (e.type === TouchType.Down) {
      this.lastX = t.x;
      this.lastY = t.y;
    } else if (e.type === TouchType.Move && this.lastX >= 0) {
      // The line follows this tablet's pressure curve, as new strokes do.
      const width = 1 + 5 * (pen ? PenPressure.map(p) : 0.5);
      this.segments.push(new Segment(this.lastX, this.lastY, t.x, t.y, width));
      this.ctx.lineCap = 'round';
      this.ctx.strokeStyle = Ink.inkBlack;
      this.ctx.lineWidth = width;
      this.ctx.beginPath();
      this.ctx.moveTo(this.lastX, this.lastY);
      this.ctx.lineTo(t.x, t.y);
      this.ctx.stroke();
      this.lastX = t.x;
      this.lastY = t.y;
      this.empty = false;
    } else {
      this.lastX = -1;
      this.lastY = -1;
    }
  }

  private clear(): void {
    this.segments = [];
    this.ctx.clearRect(0, 0, this.ctx.width, this.ctx.height);
    this.empty = true;
    this.pressure = -1;
    this.tilt = -1;
    this.tool = '';
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** One keyboard shortcut of the app: where it works, its keys and what it does. */
export class Shortcut {
  place: Resource;
  keys: string;
  action: Resource;

  constructor(place: Resource, keys: string, action: Resource) {
    this.place = place;
    this.keys = keys;
    this.action = action;
  }
}

/** The shortcuts the app handles (keyboardShortcut in Index, the editors and the readers). */
export function shortcuts(): Shortcut[] {
  return [
    new Shortcut($r('app.string.shortcuts_library'), 'Ctrl O', $r('app.string.shortcut_quick_open')),
    new Shortcut($r('app.string.shortcuts_notebook'), 'Ctrl Shift F', $r('app.string.shortcut_focus')),
    new Shortcut($r('app.string.shortcuts_note'), 'Ctrl E', $r('app.string.shortcut_source_view')),
    new Shortcut($r('app.string.shortcuts_note'), 'Ctrl T', $r('app.string.shortcut_template')),
    new Shortcut($r('app.string.shortcuts_reader'), 'Ctrl F', $r('app.string.shortcut_find')),
    new Shortcut($r('app.string.shortcuts_today'), 'Ctrl D', $r('app.string.shortcut_today'))
  ];
}

/** Settings › Gestures and keyboard › Keyboard shortcuts. */
@Component
export struct ShortcutsList {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;

  build() {
    Scroll() {
      Column() {
        ForEach(shortcuts(), (s: Shortcut, i: number) => {
          Row() {
            Column({ space: 2 }) {
              Text(s.action).fontSize(TypeSize.body).fontColor(this.c().onSurface)
              Text(s.place).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            // Keys read left to right in every language.
            Text(s.keys)
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.callout)
              .fontColor(this.c().onSurface)
              .direction(Direction.Ltr)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(this.c().surfaceSunken)
          }
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
          .accessibilityGroup(true)
        }, (s: Shortcut, i: number) => `${i}`)
      }
      .width('100%')
      .padding({ bottom: Spacing.s6 })
    }
    .width('100%')
    .id('shortcuts')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** One library or font the app ships, with its license. */
export class ThirdParty {
  name: string;
  license: string;

  constructor(name: string, license: string) {
    this.name = name;
    this.license = license;
  }
}

/**
 * What the HarmonyOS app ships besides its own code: it has no third-party ArkTS packages
 * (oh-package.json5), only the fonts of design/fonts and the core's pairing word list.
 */
export function thirdParties(): ThirdParty[] {
  return [
    new ThirdParty('Literata (font)', 'OFL-1.1'),
    new ThirdParty('Markazi Text (font)', 'OFL-1.1'),
    new ThirdParty('Caveat (font)', 'OFL-1.1'),
    // The six pairing words (SYN-06), kept in the core.
    new ThirdParty('EFF short word list', 'CC-BY-3.0-US')
  ];
}

/**
 * The core's Rust crates (flow 8), from rawfile/licenses/core-crates.json, which
 * tools/licenses/write-licenses.py makes from core/Cargo.lock.
 */
export function coreCrates(context: Context): ThirdParty[] {
  try {
    const bytes = context.resourceManager.getRawFileContentSync('licenses/core-crates.json');
    return parseCoreCrates(new util.TextDecoder('utf-8').decodeToString(bytes));
  } catch (e) {
    return [];
  }
}

interface CrateEntry {
  name: string;
  version: string;
  license: string;
}

interface CrateList {
  crates: CrateEntry[];
}

export function parseCoreCrates(json: string): ThirdParty[] {
  try {
    const list = JSON.parse(json) as CrateList;
    return (list.crates ?? []).map((c: CrateEntry) =>
      new ThirdParty(`${c.name} ${c.version}`, c.license.length > 0 ? c.license : '–'));
  } catch (e) {
    return [];
  }
}

/** Settings › About Inkstead › Licenses: what the app ships, then the core's Rust crates. */
@Component
export struct LicensesList {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  private crates: ThirdParty[] = coreCrates(getContext(this));

  build() {
    Column() {
      Text($r('app.string.about_licenses_detail'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
      ForEach(thirdParties(), (p: ThirdParty, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        Column({ space: 2 }) {
          Text(p.name).fontSize(TypeSize.body).fontColor(this.c().onSurface)
          Text(p.license).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted).direction(Direction.Ltr)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
        .accessibilityGroup(true)
      }, (p: ThirdParty) => p.name)
      if (this.crates.length > 0) {
        Text($r('app.plural.about_licenses_core', this.crates.length, this.crates.length))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s4, Spacing.s1))
          .id('licensesCore')
        ForEach(this.crates, (p: ThirdParty) => {
          Column({ space: 2 }) {
            Text(p.name).fontSize(TypeSize.body).fontColor(this.c().onSurface).direction(Direction.Ltr)
            Text(p.license).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted).direction(Direction.Ltr)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
          .border({ width: { top: 1 }, color: this.c().outline })
          .accessibilityGroup(true)
        }, (p: ThirdParty) => p.name)
      }
    }
    .width('100%')
    .padding({ bottom: Spacing.s6 })
    .id('licenses')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Settings › Sync and devices: this library's devices, read again when the sync status changes. */
@Component
export struct SyncDevicesCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.syncVersion') @Watch('reload') syncVersion: number = 0;
  @State devices: DeviceInfo[] = [];
  onAddDevice: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.devices = SyncCenter.devices();
  }

  build() {
    Column() {
      ForEach(this.devices, (d: DeviceInfo, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.device, color: d.thisDevice ? this.c().accent : this.c().onSurfaceMuted })
          Column({ space: 2 }) {
            Text(d.name)
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text() {
              Span(`${platformLabel(d.platform)} · `)
              if (d.thisDevice) {
                Span($r('app.string.device_this'))
              } else {
                Span($r('app.string.device_last_seen', d.lastSeenMs > 0 ? relativeTime(d.lastSeenMs) : '-'))
              }
            }
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget + 12 })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
        .accessibilityGroup(true)
      }, (d: DeviceInfo) => `${d.id}|${d.lastSeenMs}`)
      if (this.devices.length > 0) {
        Divider().color(this.c().outline)
      }
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.plus, color: this.c().accent })
        Text($r('app.string.add_device'))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().accent)
          .layoutWeight(1)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .onClick(() => this.onAddDevice())
      .id('settingsAddDevice')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
