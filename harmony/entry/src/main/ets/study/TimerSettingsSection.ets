// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from '../components/SettingsGroups';
import { InkLibrary } from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { strArgs } from './StudyText';
import { TimerPrefs } from './StudyTimer';
import { InkSelection, InkSwitch } from 'inkdesign';

/** A length setting with its choices in minutes. */
class Minutes {
  key: string;
  label: Resource;
  fallback: number;
  choices: number[];

  constructor(key: string, label: Resource, fallback: number, choices: number[]) {
    this.key = key;
    this.label = label;
    this.fallback = fallback;
    this.choices = choices;
  }
}

class Toggled {
  key: string;
  label: Resource;

  constructor(key: string, label: Resource) {
    this.key = key;
    this.label = label;
  }
}

const LENGTHS: Minutes[] = [
  new Minutes(TimerPrefs.FOCUS_MIN, $r('app.string.timer_set_block'), 25, [15, 25, 30, 45, 50, 60, 90]),
  new Minutes(TimerPrefs.SHORT_MIN, $r('app.string.timer_set_short'), 5, [3, 5, 10, 15]),
  new Minutes(TimerPrefs.LONG_MIN, $r('app.string.timer_set_long'), 15, [10, 15, 20, 30]),
  new Minutes(TimerPrefs.LONG_EVERY, $r('app.string.timer_set_long_every'), 4, [2, 3, 4, 5, 6])
];

// HarmonyOS lets no app change Do Not Disturb or pin the screen, so those two are not here.
const SWITCHES: Toggled[] = [
  new Toggled(TimerPrefs.AUTO_CONTINUE, $r('app.string.timer_set_auto_continue')),
  new Toggled(TimerPrefs.DAILY_LINE, $r('app.string.timer_set_daily_line')),
  new Toggled(TimerPrefs.END_SOUND, $r('app.string.timer_set_sound')),
  new Toggled(TimerPrefs.FOCUS_WITH_TIMER, $r('app.string.timer_set_focus_with_timer'))
];

/**
 * The study timer and focus settings (LRN-09, LRN-10): the lengths of a block and the breaks,
 * blocks before a long break, starting the next phase by itself, the line in the daily note, the
 * sound at the end, and focus mode with the timer. They are synced library settings.
 */
@Component
export struct TimerSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.settingsVersion') settingsVersion: number = 0;
  @State epoch: number = 0;

  build() {
    Column() {
      // Flow 8: the timer's settings are synced library settings.
      SettingsSectionHeader({ title: $r('app.string.timer_settings'), scope: 'follows' })
      Column() {
        ForEach(LENGTHS, (m: Minutes) => {
          Column({ space: Spacing.s2 }) {
            Text(m.label).fontSize(TypeSize.body).fontColor(this.c().onSurface)
            Scroll() {
              Row({ space: Spacing.s2 }) {
                ForEach(m.choices, (n: number) => {
                  Text(m.key === TimerPrefs.LONG_EVERY ? `${n}` : strArgs(getContext(this), $r('app.string.timer_minutes_short'), [n]))
                    .fontSize(TypeSize.subhead)
                    .fontColor(this.minutes(m) === n ? this.c().onAccentContainer : this.c().onSurface)
                    .backgroundColor(this.minutes(m) === n ? this.c().accentContainer : this.c().surfaceSunken)
                    .border(InkSelection.controlEdge(this.c(), this.minutes(m) === n))
                    .responseRegion([{ x: 0, y: -10, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
                    .accessibilitySelected(this.minutes(m) === n)
                    .borderRadius(Radius.full)
                    .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
                    .onClick(() => {
                      TimerPrefs.setMinutes(this.lib(), m.key, n);
                      this.epoch++;
                    })
                    .id(`timerSet:${m.key}:${n}`)
                }, (n: number) => `${m.key}:${n}:${this.epoch}:${this.settingsVersion}`)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
          Divider().color(this.c().outline)
        }, (m: Minutes) => `${m.key}:${this.epoch}:${this.settingsVersion}`)
        ForEach(SWITCHES, (t: Toggled, i: number) => {
          if (i > 0) {
            Divider().color(this.c().outline)
          }
          Row() {
            Text(t.label).fontSize(TypeSize.body).fontColor(this.c().onSurface).layoutWeight(1)
            InkSwitch({
              isOn: this.isOn(t),
              label: t.label,
              onToggle: (on: boolean) => {
                TimerPrefs.set(this.lib(), t.key, on);
                this.epoch++;
              }
            })
          }
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
        }, (t: Toggled) => `${t.key}:${this.epoch}:${this.settingsVersion}`)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      .id('timerSettings')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private lib(): InkLibrary {
    return appLibrary(getContext(this));
  }

  private minutes(m: Minutes): number {
    return TimerPrefs.minutes(this.lib(), m.key, m.fallback);
  }

  private isOn(t: Toggled): boolean {
    return TimerPrefs.get(this.lib(), t.key);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
