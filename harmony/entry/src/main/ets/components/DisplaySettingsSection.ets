// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from './SettingsGroups';
import { EyeComfort, ToolbarLayout } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { Breakpoints } from '../common/Breakpoints';
import { DisplaySettings, TOOLBAR_OFFER } from '../common/DisplaySettings';
import { sunTimesHere } from '../common/SunTimes';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { toolIcon, toolLabel } from '../editor/PenState';
import { InkIcon } from './InkIcon';
import { inkSheet, inkTimePicker } from '../design/SheetStyle';
import { InkSegment, InkSegmentedControl, InkSlider, InkSwitch } from 'inkdesign';

const POSITIONS: string[] = ['top', 'left', 'right', 'floating'];

function positionLabel(p: string): Resource {
  switch (p) {
    case 'top':
      return $r('app.string.display_top');
    case 'left':
      return $r('app.string.display_left');
    case 'right':
      return $r('app.string.display_right');
    default:
      return $r('app.string.display_floating');
  }
}

function label(tool: string): Resource {
  return tool === 'more' ? $r('app.string.display_more_tools') : toolLabel(tool);
}

function clock(minute: number): string {
  const h = Math.floor(minute / 60);
  const m = minute % 60;
  return `${h < 10 ? '0' : ''}${h}:${m < 10 ? '0' : ''}${m}`;
}

/**
 * Settings › Eye comfort (Appearance, follows you), the toolbar (its own group) and e-ink mode
 * (Appearance, this tablet only) (M9). Each group of flow 8 shows the parts it holds.
 */
@Component
export struct DisplaySettingsSection {
  @Prop showEyeComfort: boolean = true;
  @Prop showToolbar: boolean = true;
  @Prop showEink: boolean = true;
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.toolbar') toolbarJson: string = '';
  @StorageProp('inkstead.eink') eink: boolean = false;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  @State comfort: EyeComfort = DisplaySettings.eyeComfort();
  @State sunset: boolean = DisplaySettings.eyeComfortSunset();
  @State editing: boolean = false;

  build() {
    Column() {
      if (this.showEyeComfort) {
        this.eyeComfortGroup()
      }
      if (this.showToolbar) {
        this.groupTitle($r('app.string.display_toolbar'), 'device')
        Column() {
          Row() {
            Text($r('app.string.display_toolbar'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
            Text(positionLabel(this.layout().position))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurfaceMuted)
          }
          .width('100%')
          .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
          .id('settingsToolbar')
          .onClick(() => {
            this.editing = true;
          })
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
        .bindSheet($$this.editing, this.toolbarEditor(), inkSheet({
          height: SheetSize.LARGE,
          title: { title: $r('app.string.display_customize_toolbar') }
        }))
      }
      if (this.showEink) {
        this.groupTitle($r('app.string.settings_text_and_display'), 'device')
        Column() {
          this.switchRow($r('app.string.display_eink'), this.eink, 'einkMode', (on: boolean) => {
            DisplaySettings.setEink(on);
          })
          this.hint($r('app.string.display_eink_hint'))
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
      }
    }
    .width('100%')
  }

  @Builder
  eyeComfortGroup() {
    Column() {
      this.groupTitle($r('app.string.display_eye_comfort'), 'follows')
      Column() {
        this.switchRow($r('app.string.display_eye_comfort'), this.comfort.on, 'eyeComfortOn', (on: boolean) => {
          this.update({
            on: on, strength: this.comfort.strength, scheduled: this.comfort.scheduled,
            fromMinute: this.comfort.fromMinute, toMinute: this.comfort.toMinute
          });
        })
        if (this.comfort.on) {
          Divider().color(this.c().outline)
          Column({ space: Spacing.s1 }) {
            Row() {
              Text($r('app.string.display_strength'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              Text(`${Math.round(this.comfort.strength * 100)} %`)
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurfaceMuted)
            }
            .width('100%')
            InkSlider({
              value: this.comfort.strength * 100,
              min: 10,
              max: 100,
              step: 5,
              label: $r('app.string.display_strength'),
              controlId: 'eyeComfortStrength',
              onValueEnd: (value: number) => {
                this.update({
                  on: true, strength: value / 100, scheduled: this.comfort.scheduled,
                  fromMinute: this.comfort.fromMinute, toMinute: this.comfort.toMinute
                });
              }
            })
          }
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s2 })
          Divider().color(this.c().outline)
          this.switchRow($r('app.string.display_schedule'), this.comfort.scheduled, 'eyeComfortScheduled',
            (on: boolean) => {
              this.update({
                on: true, strength: this.comfort.strength, scheduled: on,
                fromMinute: this.comfort.fromMinute, toMinute: this.comfort.toMinute
              });
            })
          if (this.comfort.scheduled) {
            // Flow 8 (pick-schedule): set times, or sunset to sunrise estimated from the time zone.
            Divider().color(this.c().outline)
            InkSegmentedControl({
              segments: [new InkSegment($r('app.string.okr_schedule_times')),
                new InkSegment($r('app.string.okr_schedule_sunset'))],
              selected: this.sunset ? 1 : 0,
              onSelect: (index: number) => {
                this.sunset = index === 1;
                DisplaySettings.setEyeComfortSunset(this.sunset);
              }
            })
              .margin({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
              .id('eyeComfortSchedule')
            Divider().color(this.c().outline)
            if (this.sunset) {
              Text($r('app.string.okr_sunset_line', clock(sunTimesHere().sunset), clock(sunTimesHere().sunrise)))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurfaceMuted)
                .width('100%')
                .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
                .id('eyeComfortSunset')
            } else {
              this.timeRow($r('app.string.display_from'), this.comfort.fromMinute, true)
              Divider().color(this.c().outline)
              this.timeRow($r('app.string.display_to'), this.comfort.toMinute, false)
            }
          }
        }
        this.hint($r('app.string.display_eye_comfort_hint'))
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
  }

  private layout(): ToolbarLayout {
    return DisplaySettings.parseToolbar(this.toolbarJson);
  }

  private update(c: EyeComfort): void {
    this.comfort = c;
    DisplaySettings.setEyeComfort(c, AppSettings.syncedRemote());
  }

  @Builder
  toolbarEditor() {
    Column() {
      Text($r('app.string.display_position'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding({ left: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
      // M9: a phone keeps the floating tray, so the position would do nothing there.
      if (Breakpoints.isPhone(this.breakpoint)) {
        Text($r('app.string.display_phone_toolbar', Breakpoints.PHONE_TRAY_TOOLS))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding({ left: Spacing.s4, right: Spacing.s4 })
          .id('toolbarPhoneNote')
      } else {
      // InkSegmentedControl: the accent pill reads on the track (harmony-contrast.md, 1c).
      InkSegmentedControl({
        segments: POSITIONS.map((p: string): InkSegment => new InkSegment(positionLabel(p))),
        selected: Math.max(0, POSITIONS.indexOf(this.layout().position)),
        onSelect: (index: number) => DisplaySettings.setPosition(POSITIONS[index])
      })
      .id('toolbarPosition')
      .margin({ left: Spacing.s4, right: Spacing.s4 })
      }

      Text($r('app.string.display_on_toolbar'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding({ left: Spacing.s4, top: Spacing.s4, bottom: Spacing.s2 })
      List() {
        ForEach(this.layout().tools, (tool: string, i: number) => {
          ListItem() {
            this.toolRow(tool, i)
          }
        }, (tool: string) => tool)
          .onMove((from: number, to: number) => DisplaySettings.moveTool(from, to))
      }
      .width('100%')
      .id('toolbarList')

      Text($r('app.string.display_add_tool'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding({ left: Spacing.s4, top: Spacing.s4, bottom: Spacing.s2 })
      ForEach(TOOLBAR_OFFER.available.filter((t: string) => this.layout().tools.indexOf(t) < 0), (tool: string) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: toolIcon(tool), color: this.c().onSurface })
          Text(label(tool))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Text('+')
            .fontSize(TypeSize.title)
            .fontColor(this.c().accent)
        }
        .width('100%')
        .height(Size.hitTarget + 8)
        .padding({ left: Spacing.s4, right: Spacing.s4 })
        .id(`toolbarAdd-${tool}`)
        .onClick(() => DisplaySettings.addTool(tool))
      }, (tool: string) => tool)

      Text($r('app.string.display_reset_toolbar'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().danger)
        .height(Size.hitTarget)
        .margin({ left: Spacing.s4, top: Spacing.s3 })
        .id('toolbarReset')
        .onClick(() => DisplaySettings.resetToolbar())
      this.hint($r('app.string.display_toolbar_hint'))
    }
    .width('100%')
  }

  @Builder
  toolRow(tool: string, i: number) {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: toolIcon(tool), color: this.c().onSurface })
      Text(label(tool))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      // Buttons that do what the drag does, for screen readers.
      Text('↑')
        .fontSize(TypeSize.headline)
        .fontColor(i > 0 ? this.c().onSurface : this.c().outline)
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .textAlign(TextAlign.Center)
        .accessibilityText($r('app.string.display_move_up'))
        .onClick(() => DisplaySettings.moveTool(i, i - 1))
      Text('↓')
        .fontSize(TypeSize.headline)
        .fontColor(i < this.layout().tools.length - 1 ? this.c().onSurface : this.c().outline)
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .textAlign(TextAlign.Center)
        .accessibilityText($r('app.string.display_move_down'))
        .onClick(() => DisplaySettings.moveTool(i, i + 1))
      if (TOOLBAR_OFFER.required.indexOf(tool) < 0) {
        Text('×')
          .fontSize(TypeSize.title)
          .fontColor(this.c().onSurface)
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .textAlign(TextAlign.Center)
          .accessibilityText($r('app.string.display_remove'))
          .id(`toolbarRemove-${tool}`)
          .onClick(() => DisplaySettings.removeTool(tool))
      } else {
        Blank().width(Size.hitTarget)
      }
    }
    .width('100%')
    .height(Size.hitTarget + 8)
    .padding({ left: Spacing.s4, right: Spacing.s2 })
    .backgroundColor(this.c().surfaceRaised)
    .id(`toolbarTool-${tool}`)
  }

  @Builder
  timeRow(title: Resource, minute: number, from: boolean) {
    Row() {
      Text(title)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(clock(minute))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
    .id(from ? 'eyeComfortFrom' : 'eyeComfortTo')
    .onClick(() => {
      const selected = new Date();
      selected.setHours(Math.floor(minute / 60), minute % 60, 0, 0);
      TimePickerDialog.show(inkTimePicker({
        selected: selected,
        useMilitaryTime: true,
        onAccept: (value: TimePickerResult) => {
          const m = (value.hour ?? 0) * 60 + (value.minute ?? 0);
          const c = this.comfort;
          this.update({
            on: c.on, strength: c.strength, scheduled: c.scheduled,
            fromMinute: from ? m : c.fromMinute, toMinute: from ? c.toMinute : m
          });
        }
      }));
    })
  }

  @Builder
  switchRow(title: Resource, on: boolean, id: string, onChange: (on: boolean) => void) {
    Row() {
      Text(title)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: on,
        label: title,
        controlId: id,
        onToggle: (value: boolean) => onChange(value)
      })
    }
    .width('100%')
    .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
  }

  @Builder
  groupTitle(title: Resource, scope: string) {
    // Flow 8: where these settings live.
    SettingsSectionHeader({ title: title, scope: scope })
  }

  @Builder
  hint(text: Resource) {
    Text(text)
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s3 })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
