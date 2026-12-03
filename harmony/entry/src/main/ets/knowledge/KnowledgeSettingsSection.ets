// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from '../components/SettingsGroups';
import { common } from '@kit.AbilityKit';
import { InkLibrary } from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { ReminderScheduler } from '../tasks/ReminderScheduler';
import {
  KnowledgeDefaults,
  KnowledgeKeys,
  setSettingBool,
  setSettingNumber,
  setSettingString,
  settingBool,
  settingNumber,
  settingString
} from './KnowledgeSettings';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkSelection, InkSwitch, InkTextField } from 'inkdesign';
import { PLAIN_DATES } from '../tasks/PlainDate';
import { LengthMetrics } from '@kit.ArkUI';

/** One row of the section: a switch, a text field, a number field or a two-way choice. */
class SettingRow {
  key: string;
  label: Resource;
  kind: string;
  fallback: string;
  choiceA: string = '';
  choiceB: string = '';
  /** A third choice, '' for a two-way one. */
  choiceC: string = '';
  labelA: Resource;
  labelB: Resource;
  labelC: Resource;

  constructor(key: string, label: Resource, kind: string, fallback: string) {
    this.key = key;
    this.label = label;
    this.kind = kind;
    this.fallback = fallback;
    this.labelA = label;
    this.labelB = label;
    this.labelC = label;
  }

  /** The words of the choice `value`. */
  labelOf(value: string): Resource {
    return value === this.choiceA ? this.labelA : value === this.choiceB ? this.labelB : this.labelC;
  }

  static choice(key: string, label: Resource, a: string, labelA: Resource, b: string, labelB: Resource): SettingRow {
    const row = new SettingRow(key, label, 'choice', a);
    row.choiceA = a;
    row.choiceB = b;
    row.labelA = labelA;
    row.labelB = labelB;
    return row;
  }

  /** A choice with a third value (Write dates as: Tasks plugin, Dataview, Plain date). */
  withThird(c: string, labelC: Resource): SettingRow {
    this.choiceC = c;
    this.labelC = labelC;
    return this;
  }
}

class SettingGroup {
  title: Resource;
  rows: SettingRow[];

  constructor(title: Resource, rows: SettingRow[]) {
    this.title = title;
    this.rows = rows;
  }
}

function groups(): SettingGroup[] {
  return [
    new SettingGroup($r('app.string.kn_set_templates'), [
      new SettingRow(KnowledgeKeys.TEMPLATES_FOLDER, $r('app.string.kn_set_folder'), 'text',
        KnowledgeDefaults.TEMPLATES_FOLDER),
      new SettingRow(KnowledgeKeys.TEMPLATES_DATE, $r('app.string.kn_set_date_format'), 'text',
        KnowledgeDefaults.DATE_FORMAT),
      new SettingRow(KnowledgeKeys.TEMPLATES_TIME, $r('app.string.kn_set_time_format'), 'text',
        KnowledgeDefaults.TIME_FORMAT),
      new SettingRow(KnowledgeKeys.TEMPLATES_DIGITS, $r('app.string.kn_set_arabic_digits'), 'toggle', 'false')
    ]),
    new SettingGroup($r('app.string.kn_set_daily'), [
      new SettingRow(KnowledgeKeys.DAILY_FOLDER, $r('app.string.kn_set_folder'), 'text', KnowledgeDefaults.DAILY_FOLDER),
      new SettingRow(KnowledgeKeys.DAILY_FORMAT, $r('app.string.kn_set_name_format'), 'text',
        KnowledgeDefaults.DAILY_FORMAT),
      new SettingRow(KnowledgeKeys.DAILY_TEMPLATE, $r('app.string.kn_set_template'), 'text', ''),
      new SettingRow(KnowledgeKeys.DAILY_ON_LAUNCH, $r('app.string.kn_set_open_on_launch'), 'toggle', 'false'),
      new SettingRow(KnowledgeKeys.DAILY_INK_BLOCK, $r('app.string.kn_set_ink_block_top'), 'toggle', 'false')
    ]),
    new SettingGroup($r('app.string.kn_set_tasks'), [
      SettingRow.choice(KnowledgeKeys.TASKS_SYNTAX, $r('app.string.kn_set_task_syntax'),
        'emoji', $r('app.string.kn_set_syntax_emoji'), 'dataview', $r('app.string.kn_set_syntax_dataview'))
        // Flow 8 (8:pick-dates): a typed date written as plain text.
        .withThird(PLAIN_DATES, $r('app.string.okr_dates_plain')),
      new SettingRow(KnowledgeKeys.TASKS_REMINDER_TIME, $r('app.string.kn_set_reminder_time'), 'text',
        KnowledgeDefaults.REMINDER_TIME),
      new SettingRow(KnowledgeKeys.TASKS_NATURAL, $r('app.string.kn_set_natural_dates'), 'toggle', 'true'),
      new SettingRow(KnowledgeKeys.CHECKLIST_MOVE, $r('app.string.kn_set_move_checked'), 'toggle', 'true')
    ]),
    new SettingGroup($r('app.string.kn_todo'), [
      new SettingRow(KnowledgeKeys.TODO_PATH, $r('app.string.kn_set_file'), 'text', KnowledgeDefaults.TODO_PATH),
      new SettingRow(KnowledgeKeys.TODO_DONE_PATH, $r('app.string.kn_set_done_file'), 'text',
        KnowledgeDefaults.DONE_PATH),
      new SettingRow(KnowledgeKeys.TODO_CREATED, $r('app.string.kn_set_creation_date'), 'toggle', 'true'),
      new SettingRow(KnowledgeKeys.TODO_HIDE_FUTURE, $r('app.string.kn_set_hide_future'), 'toggle', 'true'),
      new SettingRow(KnowledgeKeys.TODO_DUE_REMINDER, $r('app.string.kn_set_remind_due'), 'toggle', 'false')
    ]),
    new SettingGroup($r('app.string.kn_calendar'), [
      new SettingRow(KnowledgeKeys.CALENDAR_PATH, $r('app.string.kn_set_file'), 'text',
        KnowledgeDefaults.CALENDAR_PATH),
      new SettingRow(KnowledgeKeys.CALENDAR_REMINDERS, $r('app.string.kn_set_calendar_reminders'), 'toggle', 'false'),
      new SettingRow(KnowledgeKeys.CALENDAR_LEAD, $r('app.string.kn_set_lead_minutes'), 'number', '15'),
      new SettingRow(KnowledgeKeys.CALENDAR_HIJRI, $r('app.string.kn_set_hijri'), 'toggle', 'false')
    ]),
    new SettingGroup($r('app.string.kn_set_markdown_blocks'), [
      new SettingRow(KnowledgeKeys.MD_RENDER_BLOCKS, $r('app.string.kn_set_live_blocks'), 'toggle', 'true'),
      new SettingRow(KnowledgeKeys.MD_RENDER_MATH, $r('app.string.kn_set_render_math'), 'toggle', 'true'),
      new SettingRow(KnowledgeKeys.MD_RENDER_DIAGRAMS, $r('app.string.kn_set_render_diagrams'), 'toggle', 'true'),
      new SettingRow(KnowledgeKeys.MD_LINE_NUMBERS, $r('app.string.kn_set_line_numbers'), 'toggle', 'false'),
      new SettingRow(KnowledgeKeys.MD_STACK_COLUMNS, $r('app.string.kn_set_stack_columns'), 'toggle', 'false')
    ]),
    new SettingGroup($r('app.string.kn_set_slides'), [
      new SettingRow(KnowledgeKeys.SLIDES_FADE, $r('app.string.kn_set_ink_fade'), 'number', '3')
    ]),
    new SettingGroup($r('app.string.kn_set_capture'), [
      new SettingRow(KnowledgeKeys.CAPTURE_FOLDER, $r('app.string.kn_set_folder'), 'text',
        KnowledgeDefaults.CAPTURE_FOLDER)
    ])
  ];
}

/**
 * Settings › Markdown › Restore Markdown defaults (flow 8): every setting of the section back to
 * its default. The folders' own default templates are not in the section and stay.
 */
export function restoreKnowledgeDefaults(lib: InkLibrary): void {
  groups().forEach((g: SettingGroup) => {
    g.rows.forEach((row: SettingRow) => {
      if (row.kind === 'toggle') {
        setSettingBool(lib, row.key, row.fallback === 'true');
      } else if (row.kind === 'number') {
        setSettingNumber(lib, row.key, Number(row.fallback));
      } else {
        setSettingString(lib, row.key, row.fallback);
      }
    });
  });
}

/**
 * M6 settings: templates, daily notes, tasks, todo.txt, calendar.txt, rich blocks, slides and quick
 * capture. They are synced library settings (the keys of the brief), so every device follows.
 */
@Component
export struct KnowledgeSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** Bumped after each change so the rows read their values again. */
  @State epoch: number = 0;
  @State notificationsOff: boolean = false;
  /** This tablet's saved reminder list can't be read: no new reminder is set until it can (1034-6). */
  @State reminderStateUnread: boolean = false;
  private all: SettingGroup[] = groups();

  aboutToAppear(): void {
    this.reminderStateUnread = ReminderScheduler.stateUnreadable(this.ability());
    ReminderScheduler.notificationsAllowed(this.ability(), false).then((allowed: boolean) => {
      this.notificationsOff = !allowed;
    }).catch(() => {
      this.notificationsOff = false;
    });
  }

  build() {
    Column() {
      ForEach(this.all, (group: SettingGroup) => {
        // Flow 8: the notes features are synced library settings.
        SettingsSectionHeader({ title: group.title, scope: 'follows' })
        Column() {
          ForEach(group.rows, (row: SettingRow, i: number) => {
            if (i > 0) {
              Divider().color(this.c().outline)
            }
            this.settingRow(row, this.epoch)
          }, (row: SettingRow) => row.key)
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
      }, (group: SettingGroup, i: number) => `${i}`)
      if (this.notificationsOff) {
        Text($r('app.string.kn_notifications_off'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3 })
      }
      if (this.reminderStateUnread) {
        Text($r('app.string.kn_reminder_state_unread'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3 })
          .id('reminderStateUnread')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  settingRow(row: SettingRow, epoch: number) {
    if (row.kind === 'toggle') {
      Row() {
        Text(row.label)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.boolOf(row, epoch),
          label: row.label,
          onToggle: (on: boolean) => this.setBool(row, on)
        })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    } else if (row.kind === 'choice' && row.choiceC.length > 0) {
      // Three choices: the name above, the chips under it, wrapping on a narrow screen.
      Column({ space: Spacing.s2 }) {
        Text(row.label)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
          this.chip(row, row.choiceA, epoch)
          this.chip(row, row.choiceB, epoch)
          this.chip(row, row.choiceC, epoch)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ minHeight: Size.hitTarget })
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    } else if (row.kind === 'choice') {
      Row({ space: Spacing.s2 }) {
        Text(row.label)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        this.chip(row, row.choiceA, epoch)
        this.chip(row, row.choiceB, epoch)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    } else {
      Row({ space: Spacing.s3 }) {
        Text(row.label)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkTextField({
          value: this.textOf(row, epoch),
          inputType: row.kind === 'number' ? InputType.Number : InputType.Normal,
          editMenu: aiTextMenu(),
          onValue: (v: string) => this.setText(row, v),
          onDone: () => {
            this.epoch++;
          }
        })
          .width(row.kind === 'number' ? 80 : 180)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    }
  }

  @Builder
  chip(row: SettingRow, value: string, epoch: number) {
    Text(row.labelOf(value))
      .fontSize(TypeSize.subhead)
      .fontColor(this.textOf(row, epoch) === value ? this.c().onAccentContainer : this.c().onSurface)
      .backgroundColor(this.textOf(row, epoch) === value ? this.c().accentContainer : this.c().surfaceSunken)
      .border(InkSelection.controlEdge(this.c(), this.textOf(row, epoch) === value))
      .responseRegion([{ x: 0, y: -10, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .accessibilitySelected(this.textOf(row, epoch) === value)
      .borderRadius(Radius.full)
      .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
      .onClick(() => {
        this.setText(row, value);
        this.epoch++;
      })
      .id(`knSetting-${row.key}-${value}`)
  }

  private ability(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private lib(): InkLibrary {
    return appLibrary(getContext(this));
  }

  private boolOf(row: SettingRow, epoch: number): boolean {
    return epoch >= 0 && settingBool(this.lib(), row.key, row.fallback === 'true');
  }

  private textOf(row: SettingRow, epoch: number): string {
    if (epoch < 0) {
      return '';
    }
    if (row.kind === 'number') {
      return `${settingNumber(this.lib(), row.key, Number(row.fallback))}`;
    }
    return settingString(this.lib(), row.key, row.fallback);
  }

  private setBool(row: SettingRow, on: boolean): void {
    setSettingBool(this.lib(), row.key, on);
    this.epoch++;
    if (row.key === KnowledgeKeys.TODO_DUE_REMINDER || row.key === KnowledgeKeys.CALENDAR_REMINDERS) {
      ReminderScheduler.sync(this.ability());
    }
  }

  private setText(row: SettingRow, value: string): void {
    if (row.kind === 'number') {
      const n = Number(value);
      if (!isNaN(n) && value.trim().length > 0) {
        setSettingNumber(this.lib(), row.key, n);
      }
      return;
    }
    const v = value.trim();
    if (v.length === 0 && row.fallback.length > 0) {
      return;
    }
    setSettingString(this.lib(), row.key, v);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
