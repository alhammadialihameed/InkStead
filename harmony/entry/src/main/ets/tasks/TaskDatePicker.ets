// SPDX-License-Identifier: GPL-3.0-or-later

import { AppSettings } from '../common/AppSettings';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { isoOfMs, langOf, longDateLabel, monthOf, timeOfMs } from '../knowledge/Dates';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { KnowledgeDefaults, KnowledgeKeys, settingString } from '../knowledge/KnowledgeSettings';
import { TaskFields } from 'libinkstead_ohos.so';
import { MonthCalendar } from '../knowledge/MonthCalendar';
import { QuickTime, quickTimes, stepTime } from './TaskLine';

class Choice {
  id: string;
  label: Resource;

  constructor(id: string, label: Resource) {
    this.id = id;
    this.label = label;
  }
}

const REPEATS: Choice[] = [
  new Choice('', $r('app.string.kn_repeat_never')),
  new Choice('every day', $r('app.string.kn_repeat_daily')),
  new Choice('every week', $r('app.string.kn_repeat_weekly')),
  new Choice('every month', $r('app.string.kn_repeat_monthly')),
  new Choice('every year', $r('app.string.kn_repeat_yearly'))
];

/** 1 highest .. 5 lowest; the screen offers High (2), Medium (3), Low (4) and None as in flow 9. */
const PRIORITIES: Choice[] = [
  new Choice('2', $r('app.string.kn_priority_high')),
  new Choice('3', $r('app.string.kn_priority_medium')),
  new Choice('4', $r('app.string.kn_priority_low')),
  new Choice('0', $r('app.string.kn_priority_none'))
];

function quickLabel(id: string): Resource {
  switch (id) {
    case 'in10':
      return $r('app.string.kn_quick_in10');
    case 'evening':
      return $r('app.string.kn_quick_evening');
    case 'tomorrow':
      return $r('app.string.kn_quick_tomorrow');
    default:
      return $r('app.string.kn_quick_nextweek');
  }
}

/**
 * The date and reminder picker of flow 9: quick choices, a month, the reminder time in steps of
 * 15 minutes, repeat and priority. Returns the fields to write into the task line.
 */
@Component
export struct TaskDatePicker {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop fields: TaskFields = { priority: 0 };
  onDone: (fields: TaskFields) => void = () => {
  };
  onCancel: () => void = () => {
  };

  @State date: string = '';
  @State month: string = '';
  @State time: string = '';
  @State remind: boolean = false;
  @State repeat: string = '';
  @State priority: number = 0;
  @State customRepeat: string = '';
  private today: string = '';
  private morning: string = KnowledgeDefaults.REMINDER_TIME;

  aboutToAppear(): void {
    this.today = isoOfMs(Date.now());
    this.morning = settingString(appLibrary(getContext(this)), KnowledgeKeys.TASKS_REMINDER_TIME,
      KnowledgeDefaults.REMINDER_TIME);
    const due = this.fields.due;
    this.date = due !== undefined && due !== null ? due : '';
    this.month = monthOf(this.date.length > 0 ? this.date : this.today);
    const r = this.fields.reminder;
    if (r !== undefined && r !== null && r.length >= 16) {
      this.remind = true;
      this.time = r.substring(11, 16);
      if (this.date.length === 0) {
        this.date = r.substring(0, 10);
      }
    } else {
      this.time = this.morning;
    }
    const rec = this.fields.recurrence;
    this.repeat = rec !== undefined && rec !== null ? rec : '';
    if (this.repeat.length > 0 && !REPEATS.some((c: Choice) => c.id === this.repeat)) {
      this.customRepeat = this.repeat;
    }
    this.priority = this.fields.priority;
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Row() {
        Button($r('app.string.cancel'), { type: ButtonType.Normal })
          .backgroundColor(Color.Transparent)
          .fontColor(this.c().accent)
          .onClick(() => this.onCancel())
        Text(this.date.length > 0 ? longDateLabel(this.date, AppSettings.languageTag()) : '')
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
        Button($r('app.string.kn_done'), { type: ButtonType.Normal })
          .backgroundColor(Color.Transparent)
          .fontColor(this.c().accent)
          .fontWeight(FontWeights.title)
          .onClick(() => this.finish())
          .id('dateDone')
      }
      .width('100%')

      Scroll() {
        Column({ space: Spacing.s4 }) {
          // Quick choices.
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(quickTimes(Date.now(), this.morning), (q: QuickTime) => {
              this.chip(quickLabel(q.id), false, () => this.pickQuick(q.ms))
            }, (q: QuickTime) => q.id)
            this.chip($r('app.string.kn_no_date'), this.date.length === 0, () => {
              this.date = '';
              this.remind = false;
            })
          }
          .width('100%')

          MonthCalendar({
            month: this.month,
            selected: this.date,
            today: this.today,
            compact: true,
            onPick: (d: string) => {
              this.date = d;
            },
            onMonth: (m: string) => {
              this.month = m;
            }
          })

          // Reminder time.
          Row({ space: Spacing.s2 }) {
            InkIcon({ path: KIcons.bell, color: this.c().onSurface, iconSize: 20 })
            Text($r('app.string.kn_reminder'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.remind })
              .selectedColor(this.c().accent)
              .onChange((on: boolean) => {
                this.remind = on;
                if (on && this.date.length === 0) {
                  this.date = this.today;
                }
              })
          }
          .width('100%')
          if (this.remind) {
            Row({ space: Spacing.s3 }) {
              this.stepButton('−', () => {
                this.time = stepTime(this.time, -15);
              })
              Text(this.time)
                .fontSize(TypeSize.title)
                .fontWeight(FontWeights.title)
                .fontColor(this.c().onSurface)
                .direction(Direction.Ltr)
              this.stepButton('+', () => {
                this.time = stepTime(this.time, 15);
              })
            }
            .justifyContent(FlexAlign.Center)
            .width('100%')
          }

          // Repeat.
          this.label(KIcons.repeat, $r('app.string.kn_repeat'))
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(REPEATS, (c: Choice) => {
              this.chip(c.label, this.repeat === c.id, () => {
                this.repeat = c.id;
                this.customRepeat = '';
              })
            }, (c: Choice) => c.id)
          }
          .width('100%')
          TextInput({ text: this.customRepeat, placeholder: $r('app.string.kn_repeat_custom') })
            .width('100%')
            .onChange((v: string) => {
              this.customRepeat = v;
              if (v.trim().length > 0) {
                this.repeat = v.trim();
              }
            })

          // Priority.
          this.label(KIcons.flag, $r('app.string.kn_priority'))
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(PRIORITIES, (c: Choice) => {
              this.chip(c.label, this.priorityChoice() === c.id, () => {
                this.priority = Number(c.id);
              })
            }, (c: Choice) => c.id)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ bottom: Spacing.s8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, 0))
    .backgroundColor(this.c().surface)
  }

  @Builder
  chip(label: Resource, on: boolean, action: () => void) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(on ? this.c().onAccentContainer : this.c().onSurface)
      .backgroundColor(on ? this.c().accentContainer : this.c().surfaceRaised)
      .border({ width: 1, color: on ? this.c().accent : this.c().outline })
      .borderRadius(Radius.full)
      .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
      .margin({ right: Spacing.s2, bottom: Spacing.s2 })
      .onClick(action)
  }

  @Builder
  stepButton(label: string, action: () => void) {
    Button(label, { type: ButtonType.Circle })
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .fontSize(TypeSize.title)
      .fontColor(this.c().onSurface)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline })
      .onClick(action)
  }

  @Builder
  label(icon: string, text: Resource) {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: icon, color: this.c().onSurface, iconSize: 20 })
      Text(text)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
    }
    .width('100%')
  }

  private priorityChoice(): string {
    if (this.priority === 0) {
      return '0';
    }
    return this.priority <= 2 ? '2' : this.priority >= 4 ? '4' : '3';
  }

  private pickQuick(ms: number): void {
    this.date = isoOfMs(ms);
    this.month = monthOf(this.date);
    this.time = timeOfMs(ms);
    this.remind = true;
  }

  private finish(): void {
    const reminder = this.remind && this.date.length > 0 ? `${this.date} ${this.time}` : null;
    this.onDone({
      due: this.date.length > 0 ? this.date : null,
      scheduled: this.fields.scheduled,
      start: this.fields.start,
      recurrence: this.repeat.length > 0 ? this.repeat : null,
      reminder: reminder,
      priority: this.priority
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The app language, short. */
export function pickerLang(): string {
  return langOf(AppSettings.languageTag());
}
