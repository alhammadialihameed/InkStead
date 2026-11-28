// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { TaskItem } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { KnowledgeDefaults, KnowledgeKeys, settingString } from '../knowledge/KnowledgeSettings';
import { emptyTaskFilter } from '../knowledge/KnowledgeTypes';
import { laterTimes } from './TaskLine';
import { msOf } from '../knowledge/Dates';
import { inkDatePicker, inkMenu } from '../design/SheetStyle';
import { taskPlace } from './TaskInk';
import { appLibrary } from '../core/CoreBridge';
import { AppSettings } from '../common/AppSettings';
import { SearchJump, setSearchJump } from '../search/SearchModel';
import { ReminderScheduler } from './ReminderScheduler';
import { Arrival, ARRIVED_KEY, arrivalFor, decodeArrival, encodeArrival } from './ArrivedRules';
import { InkButton, InkButtonVariant, inkPanelShadow, InkToolbarButton } from 'inkdesign';

export { ARRIVED_KEY } from './ArrivedRules';

/*
 * The reminder the app was opened from (flow 9, Notify A4), as on Android: tapping a reminder
 * opens the task's note at its line, and a bar over it says so, with Done, Later and Tasks. The
 * bar goes when one of them is used or it is closed.
 */

/**
 * Looks the task up and keeps the arrival for the bar; undefined when Tasks should open. A
 * handwritten task's notebook opens at its page with the task's line boxed, as a search hit is.
 */
export function arrive(context: common.UIAbilityContext, id: string): Arrival | undefined {
  let tasks: TaskItem[] = [];
  try {
    tasks = Knowledge.of(context).tasks(emptyTaskFilter());
  } catch (e) {
    tasks = [];
  }
  const a = arrivalFor(tasks, id);
  const t = tasks.find((x: TaskItem) => x.id === id);
  if (a !== undefined && t !== undefined && t.source === 'notebook') {
    const place = taskPlace(appLibrary(context), t, AppSettings.isRtl());
    if (place !== undefined) {
      a.page = place.number;
      const jump = new SearchJump();
      jump.notebookPath = t.path;
      jump.pageId = a.pageId;
      jump.boxes = place.line !== undefined ? [place.line] : [];
      setSearchJump(jump);
    }
  }
  AppStorage.setOrCreate<string>(ARRIVED_KEY, encodeArrival(a));
  return a;
}

/**
 * Done from a reminder (its notification, the bar over the opened task): a notebook checkbox is
 * ticked on its page, any other task in its file. A box already ticked stays ticked.
 */
export function completeTask(context: common.UIAbilityContext, id: string): void {
  const k = Knowledge.of(context);
  let t: TaskItem | undefined = undefined;
  try {
    t = k.tasks(emptyTaskFilter()).find((x: TaskItem) => x.id === id);
  } catch (e) {
    t = undefined;
  }
  if (t !== undefined && t.source === 'notebook') {
    k.setDone(t, true);
  } else {
    k.setTaskDone(id, true);
  }
}

/** The bar over the opened task: "Opened at the task", its words, Done, Later, Tasks and close. */
@Component
export struct ArrivedTaskBar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageLink(ARRIVED_KEY) arrived: string = '';
  onTasks: () => void = () => {
  };

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }

  build() {
    if (decodeArrival(this.arrived) !== undefined) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: KIcons.bell, color: this.c().accent, iconSize: 18 })
        Column({ space: 1 }) {
          Text(this.where(decodeArrival(this.arrived) as Arrival))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          Text((decodeArrival(this.arrived) as Arrival).title)
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        InkButton({
          label: $r('app.string.r2_opened_done'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'arrivedDone',
          onTap: () => this.done()
        })
        // T7 (Ali 2026-11-27): the notification keeps its Later; in the app, Later is a menu that
        // ends with "Pick a date…".
        InkButton({
          label: $r('app.string.r2_opened_later'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'arrivedLater'
        })
          .bindMenu(this.laterMenu(), inkMenu())
        InkButton({
          label: $r('app.string.r2_opened_tasks'),
          variant: InkButtonVariant.QUIET,
          controlId: 'arrivedTasks',
          onTap: () => {
            this.arrived = '';
            this.onTasks();
          }
        })
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.r2_close'),
          controlId: 'arrivedClose',
          onTap: () => {
            this.arrived = '';
          }
        })
      }
      .width('100%')
      .constraintSize({ maxWidth: 720 })
      .padding({ left: Spacing.s3, right: Spacing.s1, top: Spacing.s1, bottom: Spacing.s1 })
      .borderRadius(18)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline })
      .shadow(inkPanelShadow(false, 16))
      .id('arrivedBar')
    }
  }

  /** "Opened at the task", or for a handwritten task "Opened at the task on page 3". */
  private where(a: Arrival): Resource {
    if (a.pageId.length > 0 && a.page > 0) {
      return $r('app.string.cg_opened_at_page', a.page);
    }
    return $r('app.string.r2_opened_at');
  }

  private done(): void {
    const a = decodeArrival(this.arrived);
    if (a === undefined) {
      return;
    }
    const ctx = getContext(this) as common.UIAbilityContext;
    try {
      completeTask(ctx, a.task);
      bumpLibrary();
      ReminderScheduler.sync(ctx);
      promptAction.showToast({ message: $r('app.string.r2_opened_done_toast') });
    } catch (e) {
      // The task may have changed meanwhile; the bar goes either way.
    }
    this.arrived = '';
  }

  @Builder
  laterMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.kn_quick_in10') })
        .onClick(() => this.later(0))
        .id('arrivedLater10')
      MenuItem({ content: $r('app.string.t9_in_an_hour') })
        .onClick(() => this.later(1))
        .id('arrivedLaterHour')
      MenuItem({ content: $r('app.string.kn_quick_tomorrow') })
        .onClick(() => this.later(2))
        .id('arrivedLaterTomorrow')
      MenuItem({ content: $r('app.string.t9_pick_date') })
        .onClick(() => this.pickDate())
        .id('arrivedLaterPick')
    }
  }

  private morning(k: Knowledge): string {
    return settingString(k.library(), KnowledgeKeys.TASKS_REMINDER_TIME, KnowledgeDefaults.REMINDER_TIME);
  }

  /** Later: in 10 minutes (0), in an hour (1) or tomorrow morning (2). */
  private later(choice: number): void {
    const a = decodeArrival(this.arrived);
    if (a === undefined) {
      return;
    }
    const ctx = getContext(this) as common.UIAbilityContext;
    try {
      const k = Knowledge.of(ctx);
      this.moveTo(ctx, k, a.task, laterTimes(Date.now(), this.morning(k))[choice]);
    } catch (e) {
      // As above.
    }
    this.arrived = '';
  }

  /** "Pick a date…": the morning reminder time on the day picked. */
  private pickDate(): void {
    const a = decodeArrival(this.arrived);
    if (a === undefined) {
      return;
    }
    const ctx = getContext(this) as common.UIAbilityContext;
    const today = new Date();
    const tomorrow = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1);
    DatePickerDialog.show(inkDatePicker({
      start: tomorrow,
      selected: tomorrow,
      onDateAccept: (value: Date) => {
        try {
          const k = Knowledge.of(ctx);
          const iso = `${value.getFullYear()}-${pad2(value.getMonth() + 1)}-${pad2(value.getDate())}`;
          this.moveTo(ctx, k, a.task, msOf(iso, this.morning(k)));
        } catch (e) {
          // As above.
        }
        this.arrived = '';
      }
    }));
  }

  private moveTo(ctx: common.UIAbilityContext, k: Knowledge, task: string, at: number): void {
    k.snoozeTask(task, at);
    bumpLibrary();
    ReminderScheduler.sync(ctx);
    promptAction.showToast({ message: $r('app.string.t9_reminder_moved') });
  }
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}
