// SPDX-License-Identifier: GPL-3.0-or-later

import { AppSettings } from '../common/AppSettings';
import { Breakpoints } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { appLibrary } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { dayName, firstDayFor, isoOfMs, langOf, monthOf, weekdayOf } from '../knowledge/Dates';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { KnowledgeDefaults, KnowledgeKeys, settingString } from '../knowledge/KnowledgeSettings';
import { TaskFields } from 'libinkstead_ohos.so';
import { MonthCalendar } from '../knowledge/MonthCalendar';
import { rewriteTaskLine, stepTime } from './TaskLine';
import { InkButton, InkButtonVariant, InkSelection, InkToolbarButton } from 'inkdesign';
import {
  clockOf,
  dueLabelOf,
  parseRepeatRule,
  pickerFields,
  priorityChoiceOf,
  quickDaysOf,
  RepeatRule,
  repeatChoiceOf,
  repeatFor,
  repeatRuleOf,
  todoLineWith,
  UNITS,
  weekdayDateLabel
} from './TaskFlow9';

class Choice {
  id: string;
  label: Resource;

  constructor(id: string, label: Resource) {
    this.id = id;
    this.label = label;
  }
}

const REPEATS: Choice[] = [
  new Choice('never', $r('app.string.kn_repeat_never')),
  new Choice('daily', $r('app.string.kn_repeat_daily')),
  new Choice('weekly', $r('app.string.kn_repeat_weekly')),
  new Choice('monthly', $r('app.string.kn_repeat_monthly')),
  new Choice('custom', $r('app.string.t9_custom'))
];

/** None and Main's three: High (2, ⏫), Medium (3, 🔼), Low (4, 🔽). */
const PRIORITIES: Choice[] = [
  new Choice('0', $r('app.string.kn_priority_none')),
  new Choice('2', $r('app.string.kn_priority_high')),
  new Choice('3', $r('app.string.kn_priority_medium')),
  new Choice('4', $r('app.string.kn_priority_low'))
];

const TIMES: string[] = ['09:00', '13:00', '18:00'];

/**
 * The date and reminder picker of flow 9 (Reminder A1): the quick days (Today, Tomorrow, the day
 * after, Next week), the month, Remind me (None, 9:00, 13:00, 18:00, Other in steps of 15 minutes),
 * Repeat (Never, Daily, Weekly, Monthly, Custom) and Priority (None, High, Medium, Low), then the
 * task line as it will be written, Clear and Done. Returns the fields to write into the task line.
 */
@Component
export struct TaskDatePicker {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  /** The workspace pane's breakpoint, passed on by the editor; '' to follow the window. */
  @Prop paneBreakpoint: string = '';
  @Prop fields: TaskFields = { priority: 0 };
  /** The task's words, for the head. */
  @Prop title: string = '';
  /** todo.txt writes repeats as "1w", a note as "every week". */
  @Prop todo: boolean = false;
  /** The task's line in its file, for the preview; '' hides it. */
  @Prop line: string = '';
  /** A handwritten task: where its fields are kept ("Saved with page 3 of Physics lab …"), instead of the line. */
  @Prop note: string = '';
  @Prop dataview: boolean = false;
  @Prop marked: string[] = [];
  onDone: (fields: TaskFields) => void = () => {
  };
  onCancel: () => void = () => {
  };

  @State date: string = '';
  @State month: string = '';
  @State time: string = '';
  @State remindDay: string = '';
  @State other: boolean = false;
  @State repeat: string = '';
  @State priority: number = 0;
  private today: string = '';
  private morning: string = KnowledgeDefaults.REMINDER_TIME;

  aboutToAppear(): void {
    this.today = isoOfMs(Date.now());
    this.morning = settingString(appLibrary(getContext(this)), KnowledgeKeys.TASKS_REMINDER_TIME,
      KnowledgeDefaults.REMINDER_TIME);
    const due = this.fields.due;
    this.date = due !== undefined && due !== null ? due.substring(0, 10) : '';
    this.month = monthOf(this.date.length > 0 ? this.date : this.today);
    const r = this.fields.reminder;
    if (r !== undefined && r !== null && r.length >= 16) {
      this.time = r.substring(11, 16);
      const day = r.substring(0, 10);
      if (this.date.length === 0) {
        this.date = day;
      } else if (day !== this.date) {
        this.remindDay = day;
      }
      this.other = TIMES.indexOf(this.time) < 0;
    }
    const rec = this.fields.recurrence;
    this.repeat = rec !== undefined && rec !== null ? rec : '';
    this.priority = this.fields.priority;
  }

  private bp(): string {
    return Breakpoints.effective(this.paneBreakpoint, this.breakpoint);
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: KIcons.calendar, color: this.c().accent, iconSize: 16 })
        Text(`${this.title} · ${this.summary()}`)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.t9_close'),
          onTap: () => this.onCancel()
        })
      }
      .width('100%')

      Scroll() {
        Flex({ direction: this.bp() === Breakpoints.SM ? FlexDirection.Column : FlexDirection.Row }) {
          Column() {
            MonthCalendar({
              month: this.month,
              selected: this.date,
              today: this.today,
              marked: this.marked,
              compact: true,
              onPick: (d: string) => {
                this.date = d;
                this.remindDay = '';
              },
              onMonth: (m: string) => {
                this.month = m;
              }
            })
          }
          .width(this.bp() === Breakpoints.SM ? '100%' : 280)
          .margin({ right: Spacing.s4, bottom: Spacing.s3 })

          Column({ space: Spacing.s3 }) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(quickDaysOf(this.today, firstDayFor(AppSettings.languageTag())), (d: string, i: number) => {
                this.dayCard(d, i)
              }, (d: string, i: number) => `${i}:${d}:${this.date === d}`)
            }
            .width('100%')

            this.smallCaps($r('app.string.t9_remind_me'))
            Flex({ wrap: FlexWrap.Wrap }) {
              this.option($r('app.string.kn_priority_none'), '', this.time.length === 0, () => {
                this.time = '';
                this.remindDay = '';
                this.other = false;
              })
              ForEach(TIMES, (t: string) => {
                this.option(undefined, clockOf(t), this.time === t && !this.other, () => {
                  this.time = t;
                  this.other = false;
                  this.needDate();
                })
              }, (t: string) => `${t}:${this.time === t && !this.other}`)
              this.option($r('app.string.t9_other'), '', this.other, () => {
                this.other = true;
                if (this.time.length === 0) {
                  this.time = this.morning;
                }
                this.needDate();
              })
            }
            .width('100%')
            if (this.other && this.time.length > 0) {
              Row({ space: Spacing.s3 }) {
                this.stepButton('−', $r('app.string.t9_earlier'), () => {
                  this.time = stepTime(this.time, -15);
                })
                Text(clockOf(this.time))
                  .fontSize(TypeSize.title)
                  .fontWeight(FontWeights.title)
                  .fontColor(this.c().onSurface)
                  .direction(Direction.Ltr)
                this.stepButton('+', $r('app.string.t9_later_time'), () => {
                  this.time = stepTime(this.time, 15);
                })
                Text($r('app.string.t9_steps'))
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .width('100%')
            }

            this.smallCaps($r('app.string.kn_repeat'))
            this.segmented(REPEATS, repeatChoiceOf(this.todo, this.repeat), (id: string) => {
              this.repeat = repeatFor(this.todo, id, this.repeat);
              if (this.repeat.length > 0) {
                this.needDate();
              }
            })
            if (repeatChoiceOf(this.todo, this.repeat) === 'custom') {
              this.customRow()
            }

            this.smallCaps($r('app.string.kn_priority'))
            this.segmented(PRIORITIES, `${priorityChoiceOf(this.priority)}`, (id: string) => {
              const pick = Number(id);
              this.priority = priorityChoiceOf(this.priority) === pick ? this.priority : pick;
            })
          }
          .layoutWeight(this.bp() === Breakpoints.SM ? 0 : 1)
          .width(this.bp() === Breakpoints.SM ? '100%' : undefined)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Divider().color(this.c().outline)
      Row({ space: Spacing.s2 }) {
        Column({ space: 2 }) {
          if (this.line.length > 0) {
            Text(this.todo ? $r('app.string.t9_written_todo') : $r('app.string.t9_written_file'))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
            Text(this.preview())
              .fontSize(TypeSize.footnote)
              .fontFamily('monospace')
              .fontColor(this.c().onSurface)
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding(edges(Spacing.s2, Spacing.s2, Spacing.s1, Spacing.s1))
              .borderRadius(Radius.s)
              .backgroundColor(this.c().surfaceSunken)
              .id('pickerLine')
          } else if (this.note.length > 0) {
            Text(this.note)
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .id('pickerNote')
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        InkButton({
          label: $r('app.string.t9_clear'),
          variant: InkButtonVariant.QUIET,
          controlId: 'pickerClear',
          onTap: () => {
            this.date = '';
            this.time = '';
            this.remindDay = '';
            this.other = false;
            this.repeat = '';
          }
        })
        InkButton({
          label: $r('app.string.kn_done'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'dateDone',
          onTap: () => this.onDone(this.result())
        })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s4))
    .backgroundColor(this.c().surfaceRaised)
  }

  /** A quick day as a card: its name over the date ("Tomorrow" over "Mon 26"). */
  @Builder
  dayCard(d: string, i: number) {
    Column({ space: 2 }) {
      Text(i === 0 ? $r('app.string.t9_today') : i === 1 ? $r('app.string.t9_tomorrow') : i === 3 ?
        $r('app.string.t9_next_week') : dayName(AppSettings.languageTag(), weekdayOf(d), 'full'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.title)
        .fontColor(this.date === d ? this.c().onAccentContainer : this.c().onSurface)
      Text(i < 2 ? `${dayName(AppSettings.languageTag(), weekdayOf(d), 'short')} ${Number(d.substring(8))}` :
        weekdayDateLabel(d, AppSettings.languageTag()))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .alignItems(HorizontalAlign.Start)
    .constraintSize({ minWidth: 96, minHeight: Size.hitTarget })
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
    .margin({ right: Spacing.s2, bottom: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(this.date === d ? this.c().accentContainer : this.c().surfaceRaised)
    .border(InkSelection.controlEdge(this.c(), this.date === d))
    .accessibilityChecked(this.date === d)
    .onClick(() => {
      this.date = d;
      this.remindDay = '';
      this.month = monthOf(d);
    })
  }

  @Builder
  smallCaps(text: Resource) {
    Text(text)
      .fontSize(TypeSize.caption)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .textCase(TextCase.UpperCase)
      .width('100%')
  }

  @Builder
  option(label: Resource | undefined, text: string, on: boolean, action: () => void) {
    Row({ space: 4 }) {
      if (label !== undefined) {
        Text(label)
          .fontSize(TypeSize.subhead)
          .fontColor(on ? this.c().onAccentContainer : this.c().onSurface)
      } else {
        Text(text)
          .fontSize(TypeSize.subhead)
          .fontColor(on ? this.c().onAccentContainer : this.c().onSurface)
          .direction(Direction.Ltr)
      }
    }
    .height(Size.hitTarget)
    .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
    .margin({ right: Spacing.s2, bottom: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(on ? this.c().accentContainer : this.c().surfaceRaised)
    .border(InkSelection.controlEdge(this.c(), on))
    .accessibilityChecked(on)
    .onClick(action)
  }

  /** Choices on a sunken track, the picked one raised (Main's Repeat and Priority). */
  @Builder
  segmented(choices: Choice[], selected: string, onPick: (id: string) => void) {
    Row() {
      ForEach(choices, (c: Choice) => {
        Text(c.label)
          .fontSize(TypeSize.footnote)
          .fontColor(c.id === selected ? this.c().accent : this.c().onSurface)
          .fontWeight(c.id === selected ? FontWeights.title : FontWeights.body)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .layoutWeight(1)
          .height(40)
          .borderRadius(Radius.s)
          .backgroundColor(c.id === selected ? this.c().surfaceRaised : Color.Transparent)
          .border(InkSelection.edge(this.c(), c.id === selected))
          .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
          .accessibilitySelected(c.id === selected)
          .accessibilityChecked(c.id === selected)
          .onClick(() => onPick(c.id))
      }, (c: Choice) => `${c.id}:${c.id === selected}`)
    }
    .width('100%')
    .padding(3)
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceSunken)
  }

  /** Custom: every N days, weeks, months or years. */
  @Builder
  customRow() {
    if (parseRepeatRule(this.todo, this.repeat) === undefined) {
      Text(this.repeat)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
    } else {
      Row({ space: Spacing.s2 }) {
        this.stepButton('−', $r('app.string.t9_fewer'), () => this.stepCustom(-1, ''))
        Text(`${(parseRepeatRule(this.todo, this.repeat) as RepeatRule).n}`)
          .fontSize(TypeSize.title)
          .fontColor(this.c().onSurface)
        this.stepButton('+', $r('app.string.t9_more'), () => this.stepCustom(1, ''))
        ForEach(UNITS, (u: string) => {
          this.option(this.unitLabel(u), '', (parseRepeatRule(this.todo, this.repeat) as RepeatRule).unit === u,
            () => this.stepCustom(0, u))
        }, (u: string) => `${u}:${this.repeat}`)
      }
      .width('100%')
    }
  }

  @Builder
  stepButton(label: string, a11y: Resource, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.SECONDARY,
      onTap: action
    })
      .width(Size.hitTarget)
  }

  private unitLabel(u: string): Resource {
    switch (u) {
      case 'day':
        return $r('app.string.t9_unit_day');
      case 'week':
        return $r('app.string.t9_unit_week');
      case 'month':
        return $r('app.string.t9_unit_month');
      default:
        return $r('app.string.t9_unit_year');
    }
  }

  private stepCustom(dn: number, unit: string): void {
    const r = parseRepeatRule(this.todo, this.repeat);
    if (r === undefined) {
      return;
    }
    const n = Math.max(1, Math.min(99, r.n + dn));
    this.repeat = repeatRuleOf(this.todo, n, unit.length > 0 ? unit : r.unit);
  }

  /** A reminder or a repeat needs a date: today when there is none. */
  private needDate(): void {
    if (this.date.length === 0) {
      this.date = this.today;
      this.month = monthOf(this.today);
    }
  }

  private summary(): string {
    const ctx = getContext(this);
    const day = this.date.length === 0 ? ctx.resourceManager.getStringByNameSync('t9_no_date') :
      dueLabelOf(this.date, this.today, ctx.resourceManager.getStringByNameSync('t9_today'),
        ctx.resourceManager.getStringByNameSync('t9_tomorrow'), AppSettings.languageTag());
    return this.time.length > 0 ? `${day}, ${clockOf(this.time)}` : day;
  }

  private result(): TaskFields {
    return pickerFields(this.fields, this.date, this.time, this.remindDay, this.repeat, this.priority);
  }

  private preview(): string {
    return this.todo ? todoLineWith(this.line, this.result()) : rewriteTaskLine(this.line, this.result(), this.dataview);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The app language, short. */
export function pickerLang(): string {
  return langOf(AppSettings.languageTag());
}
