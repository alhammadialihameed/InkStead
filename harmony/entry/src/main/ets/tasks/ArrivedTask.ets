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
import { taskPlace } from './TaskInk';
import { appLibrary } from '../core/CoreBridge';
import { AppSettings } from '../common/AppSettings';
import { SearchJump, setSearchJump } from '../search/SearchModel';
import { ReminderScheduler } from './ReminderScheduler';
import { Arrival, ARRIVED_KEY, arrivalFor, decodeArrival, encodeArrival } from './ArrivedRules';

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
        Button($r('app.string.r2_opened_done'), { type: ButtonType.Normal })
          .height(Size.hitTarget)
          .borderRadius(12)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .onClick(() => this.done())
          .id('arrivedDone')
        Button($r('app.string.r2_opened_later'), { type: ButtonType.Normal })
          .height(Size.hitTarget)
          .borderRadius(12)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceSunken)
          .onClick(() => this.later())
          .id('arrivedLater')
        Button($r('app.string.r2_opened_tasks'), { type: ButtonType.Normal })
          .height(Size.hitTarget)
          .borderRadius(12)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.arrived = '';
            this.onTasks();
          })
          .id('arrivedTasks')
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurfaceMuted, iconSize: 16 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.r2_close'))
        .onClick(() => {
          this.arrived = '';
        })
        .id('arrivedClose')
      }
      .width('100%')
      .constraintSize({ maxWidth: 720 })
      .padding({ left: Spacing.s3, right: Spacing.s1, top: Spacing.s1, bottom: Spacing.s1 })
      .borderRadius(18)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline })
      .shadow({ radius: 16, color: '#22102022', offsetY: 4 })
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

  private later(): void {
    const a = decodeArrival(this.arrived);
    if (a === undefined) {
      return;
    }
    const ctx = getContext(this) as common.UIAbilityContext;
    try {
      const k = Knowledge.of(ctx);
      const morning = settingString(k.library(), KnowledgeKeys.TASKS_REMINDER_TIME, KnowledgeDefaults.REMINDER_TIME);
      k.snoozeTask(a.task, laterTimes(Date.now(), morning)[1]);
      bumpLibrary();
      ReminderScheduler.sync(ctx);
      promptAction.showToast({ message: $r('app.string.r2_opened_later_toast') });
    } catch (e) {
      // As above.
    }
    this.arrived = '';
  }
}
