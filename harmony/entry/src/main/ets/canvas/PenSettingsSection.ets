// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from '../components/SettingsGroups';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { inkMenu } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CanvasPrefs } from './CanvasPrefs';
import { ToolSettings } from './ToolSettings';
import { InkSelection, InkSwitch } from 'inkdesign';

/** One choice of a setting with a menu. */
export class PrefOption {
  id: string;
  label: ResourceStr;

  constructor(id: string, label: ResourceStr) {
    this.id = id;
    this.label = label;
  }
}

const HOLD_TO_SHAPE: PrefOption[] = [
  new PrefOption('off', $r('app.string.hold_off')),
  new PrefOption('short', $r('app.string.hold_short')),
  new PrefOption('long', $r('app.string.hold_long'))
];
const ROUTES: PrefOption[] = [
  new PrefOption('straight', $r('app.string.pen_route_straight')),
  new PrefOption('elbow', $r('app.string.pen_route_elbow')),
  new PrefOption('curved', $r('app.string.pen_route_curved'))
];
const UNITS: PrefOption[] = [new PrefOption('cm', 'cm'), new PrefOption('in', 'in')];
const MAGNIFY: PrefOption[] = [2, 3, 4, 6].map((v: number) => new PrefOption(`${v}`, `${v}×`));

/**
 * Settings › Pen and canvas on HarmonyOS, with the groups and words of Android and the iPad: pen
 * and shapes, erasing and selecting, ruler, tape and laser, text and images. Kept on this tablet
 * (CanvasPrefs); an editor applies them when it opens.
 */
@Component
export struct PenSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.eink') eink: boolean = false;
  /** Bumped on every change, so the rows read the stored values again. */
  @State rev: number = 0;
  private defaults: ToolSettings = new ToolSettings();

  aboutToAppear(): void {
    CanvasPrefs.load(getContext(this));
  }

  build() {
    Column() {
      this.groupTitle($r('app.string.pen_settings_pen'))
      Column() {
        this.choice($r('app.string.pen_set_hold_to_shape'), 'holdToShape', HOLD_TO_SHAPE, CanvasPrefs.holdToShape())
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_snap_angles'), 'snapAngles', this.defaults.snapAngles, false)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_diagram_mode'), 'diagramMode', this.defaults.diagramMode, false)
        Divider().color(this.c().outline)
        this.choice($r('app.string.pen_set_connector_route'), 'connectorRoute', ROUTES, this.defaults.connectorRoute)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      this.groupTitle($r('app.string.pen_settings_erase_select'))
      Column() {
        this.toggle($r('app.string.pen_set_scribble'), 'scribble', this.defaults.scribble, false)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_lasso_rect'), 'lassoRect', this.defaults.lassoRect, false)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_scale_width'), 'scaleWidth', this.defaults.scaleWidth, false)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_smart_align'), 'smartAlign', this.defaults.smartAlign, false)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_push_space'), 'pushToNextPage', this.defaults.pushToNextPage, false)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      this.groupTitle($r('app.string.pen_settings_ruler_tape'))
      Column() {
        this.unitChoice()
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_eastern_digits'), 'easternDigits', this.defaults.easternDigits, false)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_tape_straight'), 'tapeFreehand', this.defaults.tapeFreehand, true)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_laser_trail'), 'laserTrail', this.defaults.laserTrail, false)
        Divider().color(this.c().outline)
        this.choice($r('app.string.pen_set_zoom_magnification'), 'magnify', MAGNIFY, `${this.defaults.magnify}`)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_zoom_advance'), 'autoAdvance', this.defaults.autoAdvance, false)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      this.groupTitle($r('app.string.pen_settings_text_images'))
      Column() {
        this.toggle($r('app.string.pen_set_typing_text_box'), 'typingStartsTextBox', this.defaults.typingStartsTextBox,
          false)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_keep_original'), 'optimizeImages', this.defaults.optimizeImages, true)
        Divider().color(this.c().outline)
        this.toggle($r('app.string.pen_set_strip_location'), 'stripLocation', this.defaults.stripLocation, false)
        Divider().color(this.c().outline)
        this.linksToggle()
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** A switch for a boolean of ToolSettings; `inverted` when the words say the opposite. */
  @Builder
  toggle(title: Resource, key: string, fallback: boolean, inverted: boolean) {
    Row() {
      Text(title)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: this.rev >= 0 && CanvasPrefs.bool(key, fallback) !== inverted,
        label: title,
        onToggle: (on: boolean) => {
          CanvasPrefs.set(key, on !== inverted);
          this.rev++;
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .id(`pen-${key}`)
  }

  /** A setting with a few choices, in a menu. Number settings keep numbers. */
  @Builder
  choice(title: Resource, key: string, options: PrefOption[], fallback: string) {
    Row({ space: Spacing.s2 }) {
      Text(title)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(this.labelOf(options, this.rev >= 0 ? this.current(key, fallback) : fallback))
        .fontSize(TypeSize.body)
        .fontColor(this.c().accent)
      InkIcon({ path: IconPaths.chevronDown, iconSize: 16, color: this.c().onSurfaceMuted })
    }
    .width('100%')
    .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .bindMenu(this.menu(key, options, fallback), inkMenu())
    .id(`pen-${key}`)
  }

  @Builder
  menu(key: string, options: PrefOption[], fallback: string) {
    Menu() {
      ForEach(options, (o: PrefOption) => {
        MenuItem({ content: o.label })
          .selected(this.current(key, fallback) === o.id)
          .selectIcon(true)
          .onClick(() => {
            if (key === 'connectorRoute') {
              CanvasPrefs.set(key, o.id);
            } else {
              CanvasPrefs.set(key, Number(o.id));
            }
            this.rev++;
          })
      }, (o: PrefOption) => o.id)
    }
  }

  /** Units: the ruler's inches switch shown as cm or in, as on Android. */
  @Builder
  unitChoice() {
    Row({ space: Spacing.s2 }) {
      Text($r('app.string.pen_set_ruler_unit'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      ForEach(UNITS, (o: PrefOption) => {
        Text(o.label)
          .fontSize(TypeSize.subhead)
          .fontColor(this.unit() === o.id ? this.c().onAccentContainer : this.c().onSurface)
          .textAlign(TextAlign.Center)
          .constraintSize({ minWidth: 56 })
          .height(Size.hitTarget - 8)
          .borderRadius(Radius.m)
          .backgroundColor(this.unit() === o.id ? this.c().accentContainer : this.c().surfaceSunken)
          .border(InkSelection.controlEdge(this.c(), this.unit() === o.id))
          .responseRegion([{ x: 0, y: -4, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
          .accessibilitySelected(this.unit() === o.id)
          .onClick(() => {
            CanvasPrefs.set('inches', o.id === 'in');
            this.rev++;
          })
      }, (o: PrefOption) => o.id)
    }
    .width('100%')
    .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .id('pen-inches')
  }

  /** "Follow links with the pen": always, or only in read mode (the default). */
  @Builder
  linksToggle() {
    Row() {
      Text($r('app.string.pen_set_follow_links_pen'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: this.rev >= 0 && CanvasPrefs.str('penFollowsLinks', this.defaults.penFollowsLinks) === 'always',
        label: $r('app.string.pen_set_follow_links_pen'),
        onToggle: (on: boolean) => {
          CanvasPrefs.set('penFollowsLinks', on ? 'always' : 'read');
          this.rev++;
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .id('pen-penFollowsLinks')
  }

  @Builder
  groupTitle(title: Resource) {
    // Flow 8: where these settings live.
    SettingsSectionHeader({ title: title, scope: 'device' })
  }

  private unit(): string {
    return this.rev >= 0 && CanvasPrefs.bool('inches', this.defaults.inches) ? 'in' : 'cm';
  }

  private current(key: string, fallback: string): string {
    return key === 'connectorRoute' ? CanvasPrefs.str(key, fallback) : `${CanvasPrefs.num(key, Number(fallback))}`;
  }

  private labelOf(options: PrefOption[], id: string): ResourceStr {
    const found = options.find((o: PrefOption) => o.id === id);
    return found !== undefined ? found.label : id;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
