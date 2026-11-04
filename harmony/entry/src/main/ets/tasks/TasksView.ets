// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { edges, isolate } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { appLibrary, errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { isoOfMs, langOf, shortDateLabel } from '../knowledge/Dates';
import { DeviceStore } from '../knowledge/DeviceStore';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { KnowledgeDefaults, KnowledgeKeys, settingString } from '../knowledge/KnowledgeSettings';
import { emptyTaskFilter } from '../knowledge/KnowledgeTypes';
import { Reminder, TaskFields, TaskItem } from 'libinkstead_ohos.so';
import { ReminderScheduler } from './ReminderScheduler';
import { TaskDatePicker } from './TaskDatePicker';
import {
  decodeViews,
  encodeViews,
  FacetCount,
  facetCounts,
  groupTasks,
  laterTimes,
  matchesView,
  TaskGroup,
  TaskView
} from './TaskLine';
import { inkContextMenu, inkSheet } from '../design/SheetStyle';
import { InkSmall } from '../design/Motion';

const VIEWS_KEY = 'tasks.views';
const SOURCES: string[] = ['markdown', 'todotxt', 'notebook'];

function groupTitle(id: string): Resource {
  switch (id) {
    case 'overdue':
      return $r('app.string.kn_group_overdue');
    case 'today':
      return $r('app.string.kn_group_today');
    case 'next7':
      return $r('app.string.kn_group_next7');
    case 'later':
      return $r('app.string.kn_group_later');
    default:
      return $r('app.string.kn_group_nodate');
  }
}

function sourceTitle(id: string): Resource {
  switch (id) {
    case 'todotxt':
      return $r('app.string.kn_source_todo');
    case 'notebook':
      return $r('app.string.kn_source_notebooks');
    default:
      return $r('app.string.kn_source_markdown');
  }
}

function priorityTitle(p: number): Resource {
  if (p === 0) {
    return $r('app.string.kn_priority_none');
  }
  return p <= 2 ? $r('app.string.kn_priority_high') : p >= 4 ? $r('app.string.kn_priority_low') :
    $r('app.string.kn_priority_medium');
}

/**
 * The Tasks screen (LRN-02, flow 9): every open task from Markdown notes, todo.txt and notebook
 * checkboxes, grouped Overdue, Today, Next 7 days, Later and No date; filters by source, folder,
 * tag and priority that can be saved as views; a detail sheet with the date and reminder picker;
 * the notification banner and the missed-reminders summary. Notebook checkboxes are read only.
 */
@Component
export struct TasksView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.SM;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  onOpenHit: (path: string, line: number) => void = () => {
  };

  /** The task whose reminder was just set, and its bell's angle. */
  @State bellTask: string = '';
  @State bellAngle: number = 0;
  @State all: TaskItem[] = [];
  @State groups: TaskGroup[] = [];
  @State views: TaskView[] = [];
  @State current: TaskView = new TaskView();
  @State currentName: string = '';
  @State filterSheet: boolean = false;
  @State detail: TaskItem | undefined = undefined;
  @State detailSheet: boolean = false;
  @State pickerSheet: boolean = false;
  @State pickerFields: TaskFields = { priority: 0 };
  @State notificationsOff: boolean = false;
  @State missed: Reminder[] = [];
  @State newTask: string = '';
  @State saveName: string = '';
  /** Flow 9: Later and No date start folded. */
  @State folded: string[] = ['later', 'nodate'];
  private today: string = '';

  aboutToAppear(): void {
    this.today = isoOfMs(Date.now());
    this.views = decodeViews(DeviceStore.get(getContext(this), VIEWS_KEY, ''));
    this.reload();
    const ctx = getContext(this) as common.UIAbilityContext;
    this.missed = ReminderScheduler.missed(ctx);
    ReminderScheduler.checked(ctx);
    ReminderScheduler.notificationsAllowed(ctx, false).then((on: boolean) => {
      this.notificationsOff = !on && this.all.some((t: TaskItem) => t.reminder !== undefined && t.reminder !== null);
    });
    ReminderScheduler.sync(ctx);
  }

  reload(): void {
    try {
      const filter = emptyTaskFilter();
      filter.includeDone = this.current.includeDone;
      this.all = Knowledge.of(getContext(this)).tasks(filter);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'tasks failed: %{public}s', errorText(e));
      this.all = [];
    }
    this.regroup();
  }

  private regroup(): void {
    const shown = this.all.filter((t: TaskItem) => matchesView(t, this.current));
    this.groups = groupTasks(shown, this.today, this.current.byPriority);
  }

  build() {
    Column() {
      this.toolBar()
      this.summaryBar()
      if (this.notificationsOff) {
        this.banner($r('app.string.kn_notifications_off'), $r('app.string.kn_turn_on'), () => this.askNotifications())
      }
      if (this.missed.length > 0) {
        this.missedCard()
      }
      if (this.groups.length === 0) {
        Column({ space: Spacing.s2 }) {
          InkIcon({ path: KIcons.checkCircle, color: this.c().onSurfaceMuted, iconSize: 40 })
          Text(this.hasFilters() ? $r('app.string.kn_no_open_match') : $r('app.string.kn_nothing_left'))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().onSurface)
            .textAlign(TextAlign.Center)
          Text(this.hasFilters() ? $r('app.string.kn_try_other_filter') : $r('app.string.kn_checkboxes_show_here'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.groups, (g: TaskGroup) => {
            ListItemGroup({ header: this.groupHeader(g) }) {
              ForEach(this.folded.indexOf(g.id) >= 0 ? [] : g.tasks, (t: TaskItem) => {
                ListItem() {
                  this.taskRow(t, g.id)
                }
              }, (t: TaskItem) => `${t.id}:${t.done}:${t.due}:${t.reminder}:${t.priority}`)
            }
          }, (g: TaskGroup) => `${g.id}:${g.tasks.length}:${this.folded.indexOf(g.id) >= 0}`)
        }
        .sticky(StickyStyle.Header)
        .layoutWeight(1)
        .width('100%')
        .padding(edges(Spacing.s6, Spacing.s6, 0, Spacing.s12))
        .id('taskList')
      }
    }
    .width('100%')
    .layoutWeight(1)
    .bindSheet($$this.filterSheet, this.filterContent(), inkSheet({
      height: SheetSize.LARGE,
      title: { title: $r('app.string.kn_filters') },
      onDisappear: () => {
        this.filterSheet = false;
      }
    }))
    .bindSheet($$this.detailSheet, this.detailContent(), inkSheet({
      height: SheetSize.MEDIUM,
      onDisappear: () => {
        this.detailSheet = false;
      }
    }))
    .bindSheet($$this.pickerSheet, this.pickerContent(), inkSheet({
      height: SheetSize.LARGE,
      onDisappear: () => {
        this.pickerSheet = false;
      }
    }))
  }

  @Builder
  toolBar() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        TextInput({ text: this.newTask, placeholder: $r('app.string.kn_new_task_hint') })
          .layoutWeight(1)
          .height(Size.hitTarget)
          .onChange((v: string) => {
            this.newTask = v;
          })
          .onSubmit(() => this.addTask())
          .id('newTask')
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: KIcons.list, color: this.c().onSurface, iconSize: 22 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(this.hasFilters() ? this.c().accentContainer : Color.Transparent)
        .accessibilityText($r('app.string.kn_filters'))
        .onClick(() => {
          this.filterSheet = true;
        })
        .id('taskFilters')
      }
      .width('100%')
      Scroll() {
        Row({ space: Spacing.s2 }) {
          this.viewChip('', $r('app.string.kn_all_tasks'), this.all.filter((t: TaskItem) => !t.done).length)
          ForEach(this.views, (v: TaskView) => {
            this.namedChip(v)
          }, (v: TaskView) => v.name)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  @Builder
  viewChip(name: string, label: Resource, count: number) {
    Row({ space: Spacing.s1 }) {
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.currentName === name ? this.c().onAccentContainer : this.c().onSurface)
      Text(`${count}`)
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
    .borderRadius(Radius.full)
    .backgroundColor(this.currentName === name ? this.c().accentContainer : this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .onClick(() => this.useView(name))
  }

  @Builder
  namedChip(v: TaskView) {
    Row({ space: Spacing.s1 }) {
      Text(v.name)
        .fontSize(TypeSize.subhead)
        .fontColor(this.currentName === v.name ? this.c().onAccentContainer : this.c().onSurface)
      Text(`${this.all.filter((t: TaskItem) => matchesView(t, v)).length}`)
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
    .borderRadius(Radius.full)
    .backgroundColor(this.currentName === v.name ? this.c().accentContainer : this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .onClick(() => this.useView(v.name))
    .bindContextMenu(this.viewMenu(v.name), ResponseType.LongPress, inkContextMenu())
  }

  @Builder
  viewMenu(name: string) {
    Menu() {
      MenuItem({ content: $r('app.string.kn_delete_view') })
        .onClick(() => this.deleteView(name))
    }
  }

  @Builder
  banner(message: Resource, action: Resource, onAction: () => void) {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: KIcons.bell, color: this.c().warning, iconSize: 20 })
      Text(message)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(action)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().accent)
        .onClick(onAction)
    }
    .width('100%')
    .padding(Spacing.s3)
    .margin(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
    .borderRadius(Radius.m)
    .backgroundColor(this.c().warningContainer)
  }

  @Builder
  missedCard() {
    Column({ space: Spacing.s2 }) {
      Row() {
        Text($r('app.string.kn_missed_reminders', this.missed.length))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text($r('app.string.kn_dismiss'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .onClick(() => this.dismissMissed())
      }
      .width('100%')
      ForEach(this.missed.slice(0, 5), (r: Reminder) => {
        Row({ space: Spacing.s2 }) {
          Text(r.title)
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text($r('app.string.kn_done'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().accent)
            .onClick(() => this.missedDone(r))
          Text($r('app.string.kn_later'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().accent)
            .onClick(() => this.missedLater(r))
        }
        .width('100%')
        .height(Size.hitTarget)
      }, (r: Reminder) => r.id)
    }
    .width('100%')
    .padding(Spacing.s3)
    .margin(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
  }

  /** Flow 9: how many are open and where from, and how the groups are sorted. */
  @Builder
  summaryBar() {
    Row({ space: Spacing.s2 }) {
      Text(this.summary())
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
      Text(this.current.byPriority ? $r('app.string.kn_sorted_by_priority') : $r('app.string.kn_sorted_by_date'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        InkIcon({ path: IconPaths.sort, color: this.c().onSurface, iconSize: 18 })
      }
      .width(36)
      .height(36)
      .borderRadius(Radius.m)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline })
      .accessibilityText(this.current.byPriority ? $r('app.string.kn_sort_by_date') : $r('app.string.kn_sort_by_priority'))
      .responseRegion({ x: -4, y: -4, width: Size.hitTarget, height: Size.hitTarget })
      .onClick(() => {
        const v = this.copyView();
        v.byPriority = !v.byPriority;
        this.current = v;
        this.regroup();
      })
      .id('taskSort')
    }
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s6, 0, Spacing.s2))
  }

  /** A group's head: the fold chevron, the name (Overdue in red), the count, and Move to today. */
  @Builder
  groupHeader(g: TaskGroup) {
    Row({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({
          path: this.folded.indexOf(g.id) >= 0 ? IconPaths.chevronRight : IconPaths.chevronDown,
          color: this.c().onSurfaceMuted,
          iconSize: 16
        })
        Text(groupTitle(g.id))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(g.id === 'overdue' ? this.c().danger : this.c().onSurface)
        Text(`${g.tasks.length}`)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .height(36)
      .accessibilityGroup(true)
      .accessibilityDescription(this.folded.indexOf(g.id) >= 0 ? $r('app.string.kn_folded') : $r('app.string.kn_unfolded'))
      .onClick(() => {
        this.folded = this.folded.indexOf(g.id) >= 0 ? this.folded.filter((x: string) => x !== g.id) :
          this.folded.concat([g.id]);
      })
      Blank()
      if (g.id === 'overdue') {
        Text($r('app.string.kn_move_to_today'))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().accent)
          .height(36)
          .onClick(() => this.moveToToday(g.tasks))
          .id('moveToToday')
      }
    }
    .width('100%')
    .padding(edges(0, 0, Spacing.s2, Spacing.s1))
    .backgroundColor(this.c().surface)
  }

  /** One task as a flow 9 card: the box, the text and where it lives, then repeat, reminder, date and flag. */
  @Builder
  taskRow(t: TaskItem, group: string) {
    Row({ space: Spacing.s2 }) {
      Checkbox({ name: t.id })
        .select(t.done)
        .selectedColor(this.c().accent)
        .unselectedColor(this.c().outlineStrong)
        .shape(CheckBoxShape.ROUNDED_SQUARE)
        .width(22)
        .height(22)
        .margin(edges(Spacing.s3, Spacing.s2, 0, 0))
        .enabled(t.source !== 'notebook')
        .onChange((on: boolean) => this.setDone(t, on))
      Column({ space: 1 }) {
        // A notebook checkbox with nothing written beside it has no text.
        Text(t.text.length === 0 && t.source === 'notebook' ? $r('app.string.kn_notebook_checkbox') : t.text)
          .fontSize(TypeSize.body)
          .fontColor(t.done ? this.c().onSurfaceMuted : this.c().onSurface)
          .decoration({ type: t.done ? TextDecorationType.LineThrough : TextDecorationType.None })
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 4 }) {
          InkIcon({
            path: t.source === 'notebook' ? KIcons.ink : t.source === 'todotxt' ? IconPaths.text : IconPaths.note,
            color: this.c().onSurfaceMuted,
            iconSize: 13
          })
          Text(this.whereLabel(t))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .padding(edges(0, 0, Spacing.s2, Spacing.s2))
      Row({ space: Spacing.s3 }) {
        if (t.recurrence !== undefined && t.recurrence !== null) {
          InkIcon({ path: KIcons.repeat, color: this.c().onSurfaceMuted, iconSize: 14 })
        }
        if (t.reminder !== undefined && t.reminder !== null) {
          Row({ space: 4 }) {
            // Swings when this reminder was just set (design/motion.md, "Reminder").
            InkIcon({ path: KIcons.bell, color: this.c().accent, iconSize: 14 })
              .rotate({ angle: t.id === this.bellTask ? this.bellAngle : 0, centerX: '50%', centerY: 0 })
            Text(this.reminderTime(t))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurface)
          }
        }
        if ((t.due ?? t.scheduled) !== undefined && (t.due ?? t.scheduled) !== null) {
          Row({ space: 4 }) {
            InkIcon({ path: KIcons.calendar, color: this.dueColor(group), iconSize: 14 })
            Text(this.dueLabel(t))
              .fontSize(TypeSize.footnote)
              .fontWeight(group === 'overdue' || group === 'today' ? FontWeights.title : FontWeights.body)
              .fontColor(this.dueColor(group))
          }
        }
        Row() {
          if (t.priority > 0) {
            InkIcon({ path: KIcons.flag, color: this.priorityColor(t.priority), iconSize: 14 })
          }
        }
        .width(18)
      }
      .padding(edges(0, Spacing.s3, 0, 0))
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceRaised)
    .margin(edges(0, 0, 3, 3))
    .onClick(() => this.openDetail(t))
  }

  private summary(): string {
    const open = this.groups.reduce((n: number, g: TaskGroup) => n + g.tasks.filter((t: TaskItem) => !t.done).length, 0);
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (this.currentName.length > 0) {
      return ctx.resourceManager.getStringByNameSync('kn_saved_view_open', open);
    }
    if (this.hasFilters()) {
      return ctx.resourceManager.getStringByNameSync('kn_open_filtered', open);
    }
    const paths = new Set<string>();
    this.groups.forEach((g: TaskGroup) => g.tasks.forEach((t: TaskItem) => {
      if (!t.done) {
        paths.add(t.path);
      }
    }));
    return ctx.resourceManager.getStringByNameSync('kn_open_from_sources', open, paths.size);
  }

  /** "School · The pendulum, line 19": the folder, then the note or file. */
  private whereLabel(t: TaskItem): string {
    const parts = t.path.split('/');
    const name = parts[parts.length - 1];
    const folder = parts.length > 1 ? parts[parts.length - 2] : '';
    const stem = t.source === 'todotxt' ? name : name.replace(/\.(md|ink|inkstead)$/, '');
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const file = t.source === 'notebook' ? stem : ctx.resourceManager.getStringByNameSync('kn_file_line', stem, t.line + 1);
    return isolate(folder.length > 0 ? `${folder} · ${file}` : file);
  }

  private dueColor(group: string): ResourceColor {
    if (group === 'overdue') {
      return this.c().danger;
    }
    return group === 'today' ? this.c().accent : this.c().onSurface;
  }

  private priorityColor(p: number): ResourceColor {
    return p <= 2 ? this.c().danger : p === 3 ? this.c().warning : Ink.inkBlue;
  }

  /** "Move to today" on Overdue: the date (and a reminder's day) becomes today. */
  private moveToToday(tasks: TaskItem[]): void {
    tasks.forEach((t: TaskItem) => {
      const fields: TaskFields = {
        due: this.today,
        scheduled: t.scheduled,
        start: t.start,
        recurrence: t.recurrence,
        reminder: t.reminder !== undefined && t.reminder !== null && t.reminder.length >= 16 ?
          `${this.today} ${t.reminder.substring(11, 16)}` : t.reminder,
        priority: t.priority
      };
      try {
        Knowledge.of(getContext(this)).setTaskFields(t.id, fields);
      } catch (e) {
        this.fail(e);
      }
    });
    this.changed();
  }

  @Builder
  filterContent() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        this.facetSection($r('app.string.kn_sources'), 'source')
        this.facetSection($r('app.string.kn_folder'), 'folder')
        this.facetSection($r('app.string.kn_tag'), 'tag')
        this.facetSection($r('app.string.kn_priority'), 'priority')
        Row() {
          Text($r('app.string.kn_show_done'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.current.includeDone })
            .selectedColor(this.c().accent)
            .onChange((on: boolean) => {
              const v = this.copyView();
              v.includeDone = on;
              this.current = v;
              this.reload();
            })
        }
        .width('100%')
        Row() {
          Text($r('app.string.kn_sort_priority'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.current.byPriority })
            .selectedColor(this.c().accent)
            .onChange((on: boolean) => {
              const v = this.copyView();
              v.byPriority = on;
              this.current = v;
              this.regroup();
            })
        }
        .width('100%')
        Row({ space: Spacing.s2 }) {
          TextInput({ text: this.saveName, placeholder: $r('app.string.kn_view_name') })
            .layoutWeight(1)
            .onChange((v: string) => {
              this.saveName = v;
            })
          Button($r('app.string.kn_save_view'), { type: ButtonType.Capsule })
            .backgroundColor(this.c().accent)
            .fontColor(this.c().onAccent)
            .enabled(this.saveName.trim().length > 0)
            .onClick(() => this.saveView())
        }
        .width('100%')
        Button($r('app.string.kn_clear_filters'), { type: ButtonType.Capsule })
          .backgroundColor(Color.Transparent)
          .fontColor(this.c().accent)
          .onClick(() => {
            this.current = new TaskView();
            this.currentName = '';
            this.reload();
          })
      }
      .width('100%')
      .padding(Spacing.s4)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  facetSection(title: Resource, facet: string) {
    Column({ space: Spacing.s2 }) {
      Text(title)
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.facetValues(facet), (f: FacetCount) => {
          Row({ space: Spacing.s1 }) {
            if (facet === 'source') {
              Text(sourceTitle(f.value)).fontSize(TypeSize.subhead).fontColor(this.c().onSurface)
            } else if (facet === 'priority') {
              Text(priorityTitle(Number(f.value))).fontSize(TypeSize.subhead).fontColor(this.c().onSurface)
            } else {
              Text(f.value.length > 0 ? f.value : '/').fontSize(TypeSize.subhead).fontColor(this.c().onSurface)
            }
            Text(`${f.count}`).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
          }
          .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
          .margin({ right: Spacing.s2, bottom: Spacing.s2 })
          .borderRadius(Radius.full)
          .backgroundColor(this.facetOn(facet, f.value) ? this.c().accentContainer : this.c().surfaceRaised)
          .border({ width: 1, color: this.facetOn(facet, f.value) ? this.c().accent : this.c().outline })
          .onClick(() => this.toggleFacet(facet, f.value))
        }, (f: FacetCount) => `${facet}:${f.value}:${this.facetOn(facet, f.value)}`)
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  detailContent() {
    Column({ space: Spacing.s3 }) {
      if (this.detail !== undefined) {
        Text((this.detail as TaskItem).text.length === 0 && (this.detail as TaskItem).source === 'notebook' ?
          $r('app.string.kn_notebook_checkbox') : (this.detail as TaskItem).text)
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .width('100%')
        this.detailRow(KIcons.calendar, $r('app.string.kn_due'), this.detailDue())
        this.detailRow(KIcons.bell, $r('app.string.kn_reminder'), (this.detail as TaskItem).reminder ?? '—')
        this.detailRow(KIcons.repeat, $r('app.string.kn_repeat'), (this.detail as TaskItem).recurrence ?? '—')
        this.detailRow(KIcons.flag, $r('app.string.kn_priority'), (this.detail as TaskItem).priority > 0 ?
          `${(this.detail as TaskItem).priority}` : '—')
        this.detailRow(KIcons.list, $r('app.string.kn_tags'), (this.detail as TaskItem).tags
          .concat((this.detail as TaskItem).projects).concat((this.detail as TaskItem).contexts).join(' '))
        Row({ space: Spacing.s2 }) {
          Button($r('app.string.kn_open_source'), { type: ButtonType.Capsule })
            .backgroundColor(this.c().surfaceRaised)
            .fontColor(this.c().onSurface)
            .onClick(() => this.openSource())
          Blank()
          if ((this.detail as TaskItem).source !== 'notebook') {
            Button($r('app.string.kn_edit_dates'), { type: ButtonType.Capsule })
              .backgroundColor(this.c().accent)
              .fontColor(this.c().onAccent)
              .onClick(() => this.editDates())
          } else {
            Text($r('app.string.kn_notebook_read_only'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(Spacing.s4)
  }

  @Builder
  detailRow(icon: string, label: Resource, value: string) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.c().onSurfaceMuted, iconSize: 18 })
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .width(96)
      Text(value.length > 0 ? value : '—')
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
    }
    .width('100%')
  }

  @Builder
  pickerContent() {
    TaskDatePicker({
      fields: this.pickerFields,
      onDone: (fields: TaskFields) => this.saveFields(fields),
      onCancel: () => {
        this.pickerSheet = false;
      }
    })
  }

  // Data

  private facetValues(facet: string): FacetCount[] {
    if (facet === 'source') {
      const counts = facetCounts(this.all, 'source');
      return SOURCES.map((s: string): FacetCount => {
        const f = counts.find((c: FacetCount) => c.value === s);
        return new FacetCount(s, f === undefined ? 0 : f.count);
      });
    }
    return facetCounts(this.all, facet).slice(0, 30);
  }

  private facetOn(facet: string, value: string): boolean {
    const v = this.current;
    switch (facet) {
      case 'source':
        return v.sources.indexOf(value) >= 0;
      case 'folder':
        return v.folders.indexOf(value) >= 0;
      case 'tag':
        return v.tags.indexOf(value) >= 0;
      default:
        return v.priorities.indexOf(Number(value)) >= 0;
    }
  }

  private copyView(): TaskView {
    const v = new TaskView();
    const c = this.current;
    v.name = c.name;
    v.sources = c.sources.slice();
    v.folders = c.folders.slice();
    v.tags = c.tags.slice();
    v.priorities = c.priorities.slice();
    v.byPriority = c.byPriority;
    v.includeDone = c.includeDone;
    v.query = c.query;
    return v;
  }

  private toggleFacet(facet: string, value: string): void {
    const v = this.copyView();
    const flip = (list: string[]): string[] => list.indexOf(value) >= 0 ? list.filter((x: string) => x !== value) :
      list.concat([value]);
    if (facet === 'source') {
      v.sources = flip(v.sources);
    } else if (facet === 'folder') {
      v.folders = flip(v.folders);
    } else if (facet === 'tag') {
      v.tags = flip(v.tags);
    } else {
      const p = Number(value);
      v.priorities = v.priorities.indexOf(p) >= 0 ? v.priorities.filter((x: number) => x !== p) :
        v.priorities.concat([p]);
    }
    this.current = v;
    this.currentName = '';
    this.regroup();
  }

  private hasFilters(): boolean {
    const v = this.current;
    return v.sources.length + v.folders.length + v.tags.length + v.priorities.length > 0 || v.includeDone;
  }

  private useView(name: string): void {
    this.currentName = name;
    const found = this.views.find((v: TaskView) => v.name === name);
    this.current = found !== undefined ? found : new TaskView();
    this.reload();
  }

  private saveView(): void {
    const v = this.copyView();
    v.name = this.saveName.trim();
    this.views = this.views.filter((x: TaskView) => x.name !== v.name).concat([v]);
    DeviceStore.put(getContext(this), VIEWS_KEY, encodeViews(this.views));
    this.currentName = v.name;
    this.current = v;
    this.saveName = '';
    this.filterSheet = false;
  }

  private deleteView(name: string): void {
    this.views = this.views.filter((x: TaskView) => x.name !== name);
    DeviceStore.put(getContext(this), VIEWS_KEY, encodeViews(this.views));
    if (this.currentName === name) {
      this.useView('');
    }
  }

  private dueLabel(t: TaskItem): string {
    const d = t.due ?? t.scheduled;
    return d !== undefined && d !== null ? shortDateLabel(d, AppSettings.languageTag()) : '';
  }

  private reminderTime(t: TaskItem): string {
    const r = t.reminder;
    return r !== undefined && r !== null && r.length >= 16 ? r.substring(11, 16) : '';
  }

  private detailDue(): string {
    const t = this.detail;
    if (t === undefined) {
      return '';
    }
    const d = t.due ?? t.scheduled;
    return d !== undefined && d !== null ? shortDateLabel(d, AppSettings.languageTag()) : '';
  }

  // Actions

  private ctx(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private changed(): void {
    bumpLibrary();
    ReminderScheduler.sync(this.ctx());
  }

  private setDone(t: TaskItem, done: boolean): void {
    try {
      Knowledge.of(getContext(this)).setDone(t, done);
      this.changed();
    } catch (e) {
      this.fail(e);
    }
    this.reload();
  }

  private openDetail(t: TaskItem): void {
    this.detail = t;
    this.detailSheet = true;
  }

  private openSource(): void {
    const t = this.detail;
    this.detailSheet = false;
    if (t !== undefined) {
      this.onOpenHit(t.path, t.line);
    }
  }

  private editDates(): void {
    const t = this.detail;
    if (t === undefined) {
      return;
    }
    this.pickerFields = {
      due: t.due,
      scheduled: t.scheduled,
      start: t.start,
      recurrence: t.recurrence,
      reminder: t.reminder,
      priority: t.priority
    };
    this.detailSheet = false;
    this.pickerSheet = true;
  }

  private saveFields(fields: TaskFields): void {
    this.pickerSheet = false;
    const t = this.detail;
    if (t === undefined) {
      return;
    }
    try {
      Knowledge.of(getContext(this)).setTaskFields(t.id, fields);
      this.changed();
    } catch (e) {
      this.fail(e);
    }
    this.reload();
    if (fields.reminder !== undefined && fields.reminder !== null && fields.reminder !== t.reminder) {
      this.bellTask = t.id;
      InkSmall.swingBell(this.getUIContext(), (angle: number) => {
        this.bellAngle = angle;
      });
    }
  }

  /** New tasks go to todo.txt (LRN-13), the one task file every app shares. */
  private addTask(): void {
    const text = this.newTask.trim();
    if (text.length === 0) {
      return;
    }
    const k = Knowledge.of(getContext(this));
    try {
      k.todoAdd(settingString(k.library(), KnowledgeKeys.TODO_PATH, KnowledgeDefaults.TODO_PATH), text);
      this.newTask = '';
      this.changed();
    } catch (e) {
      this.fail(e);
    }
    this.reload();
  }

  private askNotifications(): void {
    ReminderScheduler.notificationsAllowed(this.ctx(), true).then((on: boolean) => {
      this.notificationsOff = !on;
      if (on) {
        ReminderScheduler.sync(this.ctx());
      }
    });
  }

  private missedDone(r: Reminder): void {
    try {
      Knowledge.of(getContext(this)).setTaskDone(r.taskId, true);
    } catch (e) {
      this.fail(e);
    }
    ReminderScheduler.handled(this.ctx(), r.id);
    this.missed = this.missed.filter((x: Reminder) => x.id !== r.id);
    this.changed();
    this.reload();
  }

  private missedLater(r: Reminder): void {
    const k = Knowledge.of(getContext(this));
    try {
      const morning = settingString(k.library(), KnowledgeKeys.TASKS_REMINDER_TIME, KnowledgeDefaults.REMINDER_TIME);
      k.snoozeTask(r.taskId, laterTimes(Date.now(), morning)[2]);
    } catch (e) {
      this.fail(e);
    }
    ReminderScheduler.handled(this.ctx(), r.id);
    this.missed = this.missed.filter((x: Reminder) => x.id !== r.id);
    this.changed();
    this.reload();
  }

  private dismissMissed(): void {
    for (const r of this.missed) {
      ReminderScheduler.handled(this.ctx(), r.id);
    }
    this.missed = [];
  }

  private fail(e: Object): void {
    hilog.error(0x0000, 'Inkstead', 'task change failed: %{public}s', errorText(e));
    try {
      promptAction.showToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    } catch (err) {
      // Nothing more to do.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Short language code of the app. */
export function tasksLang(): string {
  return langOf(AppSettings.languageTag());
}

/** The library handle, for screens that only need settings. */
export function tasksLibraryOf(context: common.Context): string {
  return settingString(appLibrary(context), KnowledgeKeys.TODO_PATH, KnowledgeDefaults.TODO_PATH);
}
