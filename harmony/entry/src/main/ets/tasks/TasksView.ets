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
import { addDays, isoOfMs, langOf } from '../knowledge/Dates';
import { DeviceStore } from '../knowledge/DeviceStore';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { KnowledgeDefaults, KnowledgeKeys, settingString } from '../knowledge/KnowledgeSettings';
import { emptyTaskFilter } from '../knowledge/KnowledgeTypes';
import { Reminder, TaskFields, TaskItem } from 'libinkstead_ohos.so';
import { ReminderScheduler } from './ReminderScheduler';
import { taskPlace, TaskInk, TaskInkShape } from './TaskInk';
import { saveCorrections, TaskWord, taskWords, wordChanges } from './TaskCorrect';
import { TaskInkView } from './TaskInkView';
import { TaskDatePicker } from './TaskDatePicker';
import { decodeViews, encodeViews, groupTasks, matchesView, TaskGroup, TaskView, VIEWS_KEY } from './TaskLine';
import { inkSheet, inkToast } from '../design/SheetStyle';
import {
  BANDS,
  bandOf,
  bandOn,
  dueLabelOf,
  laterChoices,
  weekdayDateLabel,
  parseRepeatRule,
  reminderLabelOf,
  taskExtrasOf,
  taskTextOf,
  toggleBand,
  topFolderOf,
  priorityLetter,
  viewFilters
} from './TaskFlow9';
import { TodoView } from './TodoView';
import { CalendarView } from './CalendarView';
import { InkSmall } from '../design/Motion';
import { aiTextMenu } from '../ai/AiTextMenu';
import {
  InkButton,
  InkButtonVariant,
  InkCheckbox,
  InkFilterMenuChip,
  InkFilterValue,
  InkSelection,
  InkTextField,
  InkToolbarButton
} from 'inkdesign';

/** Main's source menu order: notebooks, notes, todo.txt. */
const SOURCES: string[] = ['notebook', 'markdown', 'todotxt'];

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
      return $r('app.string.t9_source_markdown');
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
 * checkboxes, grouped Overdue, Today, Next 7 days, Later and No date. The head says how many are
 * open, with Save view while a filter is on and New task; the chips (source, folder, tag,
 * priority) open menus where several can be ticked, with counts. Saved views sit under Tasks in
 * the sidebar ('inkstead.taskView' names the open one). The date opens the date and reminder
 * picker; a tap shows the task. The notification banner and the missed-reminders summary as in
 * flow 9's Notify boards. Notebook checkboxes are read only.
 */
@Component
export struct TasksView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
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
  /** The saved view the sidebar opened ('' for all tasks). */
  @StorageLink('inkstead.taskView') @Watch('viewPicked') taskView: string = '';
  @State menu: string = '';
  @State saveSheet: boolean = false;
  @State newOpen: boolean = false;
  @State newDue: string = 'today';
  @State pickerLine: string = '';
  /** A handwritten task: "Saved with page 3 of Physics lab. The ink stays exactly as you wrote it." */
  @State pickerNote: string = '';
  @State detail: TaskItem | undefined = undefined;
  @State detailSheet: boolean = false;
  /** The inspector's todo.txt line and where the task is kept. */
  @State detailLine: string = '';
  @State detailKept: string = '';
  @State pickerSheet: boolean = false;
  /** Flow 9, Main: "Correct" under "Read as" for a handwritten task. */
  @State correctSheet: boolean = false;
  @State correctWords: TaskWord[] = [];
  @State correctTyped: string[] = [];
  @State correctBusy: boolean = false;
  @State correctFailed: boolean = false;
  @State pickerFields: TaskFields = { priority: 0 };
  /** T4: 'todo' or 'calendar' while that file view shows inside Tasks; '' for the tasks. */
  @State fileView: string = '';
  @State notificationsOff: boolean = false;
  @State missed: Reminder[] = [];
  @State newTask: string = '';
  @State notificationsClosed: boolean = false;
  @State saveName: string = '';
  /** Flow 9: Later and No date start folded. */
  @State folded: string[] = ['later', 'nodate'];
  private today: string = '';

  aboutToAppear(): void {
    this.today = isoOfMs(Date.now());
    this.views = decodeViews(DeviceStore.get(getContext(this), VIEWS_KEY, ''));
    if (this.taskView.length > 0) {
      this.useView(this.taskView);
    }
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
    TaskInk.clear();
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

  viewPicked(): void {
    if (this.taskView !== this.currentName) {
      this.views = decodeViews(DeviceStore.get(getContext(this), VIEWS_KEY, ''));
      this.useView(this.taskView);
    }
  }

  private regroup(): void {
    const shown = this.all.filter((t: TaskItem) => matchesView(t, this.current));
    this.groups = groupTasks(shown, this.today, this.current.byPriority);
  }

  build() {
    Column() {
      // Flow 9 T4 (Ali, 27 Nov 2026): todo.txt and calendar.txt open from the Views menu, inside Tasks, with Back.
      if (this.fileView.length > 0) {
        this.fileViewHead()
        if (this.fileView === 'todo') {
          TodoView()
        } else {
          CalendarView()
        }
      } else {
      this.headBar()
      if (this.notificationsOff && !this.notificationsClosed) {
        this.notificationsBanner()
      }
      this.chipRow()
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
    }
    .width('100%')
    .layoutWeight(1)
    .bindSheet($$this.saveSheet, this.saveContent(), inkSheet({
      height: SheetSize.MEDIUM,
      title: { title: $r('app.string.t9_save_view') },
      onDisappear: () => {
        this.saveSheet = false;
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
    .bindSheet($$this.correctSheet, this.correctContent(), inkSheet({
      height: SheetSize.MEDIUM,
      title: { title: $r('app.string.cg_correct_title') },
      onDisappear: () => {
        this.correctSheet = false;
      }
    }))
  }

  /**
   * Flow 9's head: how many are open and where from; Save view while a filter is on (not in a
   * saved view); New task, which asks for the words and a date and adds it to todo.txt.
   */
  @Builder
  headBar() {
    Row({ space: Spacing.s2 }) {
      Text(this.summary())
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
        .id('tasksSubtitle')
      if (viewFilters(this.current) && this.currentName.length === 0) {
        InkButton({
          label: $r('app.string.t9_save_view'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'saveView',
          onTap: () => {
            this.saveName = this.chipNames().join(', ');
            this.saveSheet = true;
          }
        })
      }
      InkToolbarButton({
        icon: IconPaths.listView,
        label: $r('app.string.t9_views'),
        controlId: 'tasksViews',
        hasMenu: true,
        menu: (): void => this.filesMenu()
      })
      if (this.currentName.length > 0) {
        InkToolbarButton({
          icon: IconPaths.more,
          label: $r('app.string.kn_delete_view'),
          controlId: 'viewMenu',
          hasMenu: true,
          menu: (): void => this.viewMenu()
        })
      }
      Column() {
        InkButton({
          label: $r('app.string.t9_new_task'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'newTask',
          onTap: () => {
            this.newTask = '';
            this.newDue = 'today';
            this.newOpen = true;
          }
        })
      }
      .bindPopup(this.newOpen, {
        builder: this.newTaskPopup(),
        placement: Placement.BottomRight,
        popupColor: this.c().surfaceRaised,
        onStateChange: (e) => {
          if (!e.isVisible) {
            this.newOpen = false;
          }
        }
      })
    }
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s2, Spacing.s2))
  }

  /** The file views' head: Back to Tasks and the file's name. */
  @Builder
  fileViewHead() {
    Row({ space: Spacing.s2 }) {
      InkToolbarButton({
        icon: IconPaths.back,
        label: $r('app.string.back'),
        controlId: 'tasksFileBack',
        onTap: () => {
          this.fileView = '';
        }
      })
      Text(this.fileView === 'todo' ? $r('app.string.kn_todo') : $r('app.string.kn_calendar'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s1, Spacing.s1))
  }

  /** T4: the Views menu: the plain-text files the tasks also live in. */
  @Builder
  filesMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.kn_todo') })
        .onClick(() => {
          this.fileView = 'todo';
        })
        .id('viewsTodo')
      MenuItem({ content: $r('app.string.kn_calendar') })
        .onClick(() => {
          this.fileView = 'calendar';
        })
        .id('viewsCalendar')
    }
  }

  @Builder
  viewMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.kn_delete_view') })
        .onClick(() => this.deleteView(this.currentName))
    }
  }

  /** Main's New task: the words, Today, Tomorrow or No date, and where it goes. */
  @Builder
  newTaskPopup() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.t9_new_task'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      InkTextField({
        value: this.newTask,
        placeholder: $r('app.string.t9_what'),
        spoken: $r('app.string.t9_new_task'),
        controlId: 'newTaskText',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.newTask = v;
        },
        onDone: () => this.addTask()
      })
        .width('100%')
      Row({ space: Spacing.s2 }) {
        this.dueChip($r('app.string.t9_today'), 'today')
        this.dueChip($r('app.string.t9_tomorrow'), 'tomorrow')
        this.dueChip($r('app.string.t9_no_date'), '')
      }
      Text($r('app.string.t9_new_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s2 }) {
        Blank()
        InkButton({
          label: $r('app.string.t9_cancel'),
          variant: InkButtonVariant.QUIET,
          onTap: () => {
            this.newOpen = false;
          }
        })
        InkButton({
          label: $r('app.string.t9_add_task'),
          variant: InkButtonVariant.PRIMARY,
          available: this.newTask.trim().length > 0,
          controlId: 'addTask',
          onTap: () => this.addTask()
        })
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 360 })
    .padding(Spacing.s4)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  dueChip(label: Resource, value: string) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.newDue === value ? this.c().onAccentContainer : this.c().onSurface)
      .height(Size.hitTarget)
      .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
      .borderRadius(Radius.m)
      .backgroundColor(this.newDue === value ? this.c().accentContainer : this.c().surfaceRaised)
      .border(InkSelection.controlEdge(this.c(), this.newDue === value))
      .accessibilityChecked(this.newDue === value)
      .onClick(() => {
        this.newDue = value;
      })
  }

  /** Save view: the name (the chips' names to start with); it then sits under Tasks in the sidebar. */
  @Builder
  saveContent() {
    Column({ space: Spacing.s3 }) {
      InkTextField({
        value: this.saveName,
        placeholder: $r('app.string.t9_view_name'),
        spoken: $r('app.string.t9_view_name'),
        controlId: 'viewName',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.saveName = v;
        }
      })
        .width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.chipNames(), (n: string) => {
          Text(isolate(n))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onAccentContainer)
            .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
            .margin({ right: Spacing.s2, bottom: Spacing.s2 })
            .borderRadius(Radius.full)
            .backgroundColor(this.c().accentContainer)
        }, (n: string) => n)
      }
      .width('100%')
      Row({ space: Spacing.s2 }) {
        Blank()
        InkButton({
          label: $r('app.string.t9_cancel'),
          variant: InkButtonVariant.QUIET,
          onTap: () => {
            this.saveSheet = false;
          }
        })
        InkButton({
          label: $r('app.string.t9_save_view'),
          variant: InkButtonVariant.PRIMARY,
          available: this.saveName.trim().length > 0,
          controlId: 'confirmSaveView',
          onTap: () => this.saveView()
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(Spacing.s4)
  }

  /** Notify A3: reminders cannot ring; Turn on asks the system again. */
  @Builder
  notificationsBanner() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: KIcons.bell, color: this.c().warning, iconSize: 20 })
      Column({ space: 2 }) {
        Text($r('app.string.t9_notif_title'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
        Text($r('app.string.t9_notif_body'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkButton({
        label: $r('app.string.t9_turn_on'),
        variant: InkButtonVariant.SECONDARY,
        onTap: () => this.askNotifications()
      })
      InkToolbarButton({
        icon: IconPaths.close,
        label: $r('app.string.t9_close'),
        onTap: () => {
          this.notificationsClosed = true;
        }
      })
    }
    .width('100%')
    .padding(edges(Spacing.s3, Spacing.s1, Spacing.s2, Spacing.s2))
    .margin(edges(Spacing.s6, Spacing.s6, 0, Spacing.s2))
    .borderRadius(Radius.l)
    .backgroundColor(this.c().warningContainer)
    .id('notificationsOff')
  }

  /**
   * Flow 9's chips (Filters A1): each opens its menu, where several can be ticked, with the open
   * count beside each; a picked chip says what it shows and has its own ×. Then Show done, and at
   * the end the sort, or while filtering Clear and "4 of 11".
   */
  @Builder
  chipRow() {
    Row({ space: Spacing.s2 }) {
      Scroll() {
        Row({ space: Spacing.s2 }) {
          this.filterChip('source')
          this.filterChip('folder')
          this.filterChip('tag')
          this.filterChip('priority')
          Text($r('app.string.t9_show_done'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.current.includeDone ? this.c().onAccentContainer : this.c().onSurface)
            .height(36)
            .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
            .borderRadius(Radius.m)
            .backgroundColor(this.current.includeDone ? this.c().accentContainer : this.c().surfaceRaised)
            .border(InkSelection.controlEdge(this.c(), this.current.includeDone))
            .accessibilityChecked(this.current.includeDone)
            .responseRegion({ x: 0, y: -6, width: '100%', height: Size.hitTarget })
            .onClick(() => {
              const v = this.copyView();
              v.includeDone = !v.includeDone;
              this.current = v;
              this.reload();
            })
            .id('showDone')
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      if (viewFilters(this.current)) {
        Text($r('app.string.t9_clear'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().accent)
          .height(Size.hitTarget)
          .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
          .onClick(() => this.clearFilters())
          .id('clearFilters')
        Text(this.countText())
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      } else {
        Text(this.current.byPriority ? $r('app.string.kn_sorted_by_priority') : $r('app.string.kn_sorted_by_date'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
        InkToolbarButton({
          icon: IconPaths.sort,
          label: $r('app.string.t9_change_sort'),
          controlId: 'taskSort',
          onTap: () => {
            const v = this.copyView();
            v.byPriority = !v.byPriority;
            this.current = v;
            this.regroup();
          }
        })
      }
    }
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s4, 0, Spacing.s2))
  }

  /** A facet's Filter menu chip: its values with their counts; set, it names them and can be cleared. */
  @Builder
  filterChip(facet: string) {
    InkFilterMenuChip({
      name: this.facetTitle(facet),
      values: this.facetValues(facet).map((value: string) =>
        new InkFilterValue(this.facetValueLabel(facet, value), this.facetCount(facet, value), this.facetOn(facet, value))),
      controlId: `filter-${facet}`,
      onToggle: (index: number, _checked: boolean) => this.toggleFacet(facet, this.facetValues(facet)[index]),
      onClear: () => this.clearFacet(facet)
    })
  }

  @Builder
  missedCard() {
    Column({ space: Spacing.s2 }) {
      Row() {
        Column({ space: 2 }) {
          Text($r('app.string.t9_missed_title', this.missed.length))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().onSurface)
          Text($r('app.string.t9_missed_body'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text($r('app.string.t9_all_later'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .height(Size.hitTarget)
          .onClick(() => this.allLater())
        Text($r('app.string.kn_dismiss'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .height(Size.hitTarget)
          .margin({ left: Spacing.s3 })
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
      .height(Size.hitTarget)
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
          .responseRegion({ x: 0, y: -6, width: '100%', height: Size.hitTarget })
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
      // A handwritten task is ticked on its page, as a tap on its box would.
      InkCheckbox({
        isOn: t.done,
        label: t.text.length > 0 ? t.text : $r('app.string.kn_notebook_checkbox'),
        // For the flow 9 walk (ohosTest TasksTrashFlow).
        controlId: `task-${t.text}`,
        onToggle: (on: boolean) => this.setDone(t, on)
      })
        .margin(edges(Spacing.s3, Spacing.s2, 0, 0))
      Column({ space: 1 }) {
        // Flow 9: a handwritten task shows its ink, as written, with "Read as" under it.
        if (this.inkOf(t) !== null) {
          TaskInkView({
            shape: this.inkOf(t) as TaskInkShape,
            dim: t.done,
            label: t.text.length > 0 ? this.strOf('r2_read_as', t.text) : ''
          })
        } else {
        // A notebook checkbox with nothing written beside it has no text.
        Text() {
          if (t.text.length === 0 && t.source === 'notebook') {
            Span($r('app.string.kn_notebook_checkbox'))
          } else {
            Span(taskTextOf(t))
          }
          ForEach(taskExtrasOf(t), (e: string) => {
            Span(` ${isolate(e)}`).fontColor(e.startsWith('+') ? Ink.inkBlue : this.c().success)
          }, (e: string) => e)
        }
          .fontSize(TypeSize.body)
          .fontColor(t.done ? this.c().onSurfaceMuted : this.c().onSurface)
          .decoration({ type: t.done ? TextDecorationType.LineThrough : TextDecorationType.None })
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Row({ space: 4 }) {
          InkIcon({
            path: t.source === 'notebook' ? KIcons.ink : t.source === 'todotxt' ? IconPaths.text : IconPaths.note,
            color: this.c().onSurfaceMuted,
            iconSize: 13
          })
          Text(this.inkOf(t) !== null && t.text.length > 0 ?
            `${this.strOf('r2_read_as', isolate(t.text))} · ${this.whereLabel(t)}` : this.whereLabel(t))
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
          Row({ space: 4 }) {
            InkIcon({ path: KIcons.repeat, color: this.c().onSurfaceMuted, iconSize: 14 })
            Text(this.repeatLabel(t))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        if (t.reminder !== undefined && t.reminder !== null) {
          Row({ space: 4 }) {
            // Swings when this reminder was just set (design/motion.md, "Reminder").
            InkIcon({ path: KIcons.bell, color: this.notificationsOff ? this.c().onSurfaceMuted : this.c().accent, iconSize: 14 })
              .rotate({ angle: t.id === this.bellTask ? this.bellAngle : 0, centerX: '50%', centerY: 0 })
            Text(this.reminderTime(t))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurface)
          }
        }
        // The date opens the picker.
        Row({ space: 4 }) {
          InkIcon({ path: KIcons.calendar, color: this.dueColor(group), iconSize: 14 })
          Text(this.dueLabel(t).length > 0 ? this.dueLabel(t) : this.addDateText())
            .fontSize(TypeSize.footnote)
            .fontWeight(group === 'overdue' || group === 'today' ? FontWeights.title : FontWeights.body)
            .fontColor(this.dueColor(group))
        }
        .height(Size.hitTarget)
        // A handwritten task keeps its date with its checkbox on the page (flow 9).
        .accessibilityText(this.changeDateText(this.dueLabel(t)))
        .onClick(() => {
          this.detail = t;
          this.editDates();
        })
        Row() {
          if (t.priority > 0) {
            // Flow 9 T1: the priority as its letter, in the band's colour (the letter, not the colour, says it).
            Text(priorityLetter(t.priority))
              .fontSize(TypeSize.caption)
              .fontWeight(FontWeights.headline)
              .fontColor(this.priorityColor(t.priority))
              .textAlign(TextAlign.Center)
              .width(18)
              .height(18)
              .borderRadius(Radius.s)
              .border({ width: 1, color: this.priorityColor(t.priority) })
          }
        }
        .width(22)
        .accessibilityText(t.priority > 0 ? this.priorityText(t.priority) : '')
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

  private dueColor(group: string): string {
    if (group === 'overdue') {
      return this.c().danger;
    }
    return group === 'today' ? this.c().accent : this.c().onSurfaceMuted;
  }

  private priorityColor(p: number): string {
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

  /**
   * The task inspector (flow 9 T2, Ali 2026-11-27): tapping a task opens it here instead of jumping
   * to its note. Its ink and reading with Correct the reading, Date / Remind me / Repeat / Priority
   * (each opens the picker), tags and projects, the todo.txt line, where it is kept, and Open +
   * Mark as done.
   */
  @Builder
  detailContent() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        if (this.detail !== undefined) {
          if (this.inkOf(this.detail) !== null) {
            TaskInkView({
              shape: this.inkOf(this.detail) as TaskInkShape,
              lineHeight: 40,
              dim: (this.detail as TaskItem).done,
              label: ''
            })
              .accessibilityText($r('app.string.cg_correct_ink'))
              .id('taskInspectorInk')
          } else {
            Text((this.detail as TaskItem).text.length === 0 && (this.detail as TaskItem).source === 'notebook' ?
              $r('app.string.kn_notebook_checkbox') : (this.detail as TaskItem).text)
              .fontSize(TypeSize.title)
              .fontWeight(FontWeights.title)
              .fontColor(this.c().onSurface)
              .width('100%')
          }
          // What the handwriting was read as, and Correct the reading (T3).
          if ((this.detail as TaskItem).source === 'notebook' && (this.detail as TaskItem).text.length > 0 &&
            (this.detail as TaskItem).objectId !== undefined && (this.detail as TaskItem).objectId !== null) {
            Row({ space: Spacing.s2 }) {
              Text(this.strOf('r2_read_as', (this.detail as TaskItem).text))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
                .layoutWeight(1)
                .id('taskReadAs')
              InkButton({
                label: $r('app.string.cg_correct_title'),
                variant: InkButtonVariant.QUIET,
                controlId: 'taskCorrect',
                onTap: () => this.openCorrect()
              })
            }
            .width('100%')
            .padding(Spacing.s2)
            .borderRadius(Radius.m)
            .backgroundColor(this.c().surfaceSunken)
          }
          Column() {
            this.inspectorRow(KIcons.calendar, $r('app.string.t9_date'), this.detailDue(), 'taskInspectorDate')
            this.inspectorRow(KIcons.bell, $r('app.string.t9_remind_me'), this.detailReminder(), 'taskInspectorRemind')
            this.inspectorRow(KIcons.repeat, $r('app.string.kn_repeat'), (this.detail as TaskItem).recurrence ?? '',
              'taskInspectorRepeat')
            this.inspectorRow(KIcons.flag, $r('app.string.kn_priority'), (this.detail as TaskItem).priority > 0 ?
              `${priorityLetter((this.detail as TaskItem).priority)} · ${this.priorityText((this.detail as TaskItem).priority)}` :
              '', 'taskInspectorPriority')
          }
          .width('100%')
          .borderRadius(Radius.m)
          .backgroundColor(this.c().surfaceRaised)
          if (this.detailTags().length > 0) {
            this.detailRow(KIcons.list, $r('app.string.t9_tags_projects'), this.detailTags())
          }
          // The todo.txt line as written, or where a note's task is kept.
          if ((this.detail as TaskItem).source === 'todotxt' && this.detailLine.length > 0) {
            Column({ space: 2 }) {
              Text($r('app.string.t9_written_todo'))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
              Text(this.detailLine)
                .fontSize(TypeSize.footnote)
                .fontFamily('monospace')
                .fontColor(this.c().onSurface)
                .direction(Direction.Ltr)
                .id('taskInspectorLine')
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
          }
          Text(this.detailKept)
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
            .id('taskInspectorKept')
          Row({ space: Spacing.s2 }) {
            InkButton({
              label: this.openLabel(),
              variant: InkButtonVariant.SECONDARY,
              controlId: 'taskInspectorOpen',
              onTap: () => this.openSource()
            })
            Blank()
            InkButton({
              label: (this.detail as TaskItem).done ? $r('app.string.t9_mark_open') : $r('app.string.t9_mark_done'),
              variant: InkButtonVariant.PRIMARY,
              controlId: 'taskInspectorDone',
              onTap: () => {
                const t = this.detail as TaskItem;
                this.detailSheet = false;
                this.setDone(t, !t.done);
              }
            })
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding(Spacing.s4)
    }
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.None)
  }

  /** One of Date, Remind me, Repeat and Priority: a 48 vp row that opens the picker. */
  @Builder
  inspectorRow(icon: string, label: Resource, value: string, id: string) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.c().onSurfaceMuted, iconSize: 18 })
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(value.length > 0 ? value : '—')
        .fontSize(TypeSize.subhead)
        .fontColor(value.length > 0 ? this.c().onSurface : this.c().onSurfaceMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '55%' })
      InkIcon({ path: IconPaths.chevronRight, color: this.c().onSurfaceMuted, iconSize: 16, directional: true })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
    .accessibilityGroup(true)
    .onClick(() => this.editDates())
    .id(id)
  }

  /** The words the task was read as, each to type again; the ink stays as written. */
  @Builder
  correctContent() {
    Column({ space: Spacing.s3 }) {
      // T3 (Ali 2026-11-27): the ink on top, as written, so the reading can be checked against it.
      if (this.detail !== undefined && this.inkOf(this.detail) !== null) {
        TaskInkView({
          shape: this.inkOf(this.detail) as TaskInkShape,
          lineHeight: 40,
          label: ''
        })
          .accessibilityText($r('app.string.cg_correct_ink'))
          .id('taskCorrectInk')
      }
      if (this.correctWords.length === 0) {
        Text($r('app.string.cg_correct_unknown'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .width('100%')
          .id('taskCorrectNone')
      } else {
        ForEach(this.correctWords, (w: TaskWord, i: number) => {
          InkTextField({
            value: this.correctTyped[i] ?? w.text,
            placeholder: this.correctWords.length === 1 ?
            $r('app.string.cg_correct_read_as') : $r('app.string.cg_correct_word', i + 1),
            spoken: this.correctWords.length === 1 ? $r('app.string.cg_correct_read_as') :
              $r('app.string.cg_correct_word', i + 1),
            controlId: `taskCorrectField${i}`,
            editMenu: aiTextMenu(),
            onValue: (v: string) => {
              const next = this.correctTyped.slice();
              next[i] = v;
              this.correctTyped = next;
            }
          })
            .width('100%')
        }, (w: TaskWord, i: number) => `${i}/${w.strokes.join(',')}`)
        Text($r('app.string.cg_correct_was', this.correctWords.map((w: TaskWord) => w.text).join(' ')))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .id('taskCorrectWas')
        Text($r('app.string.cg_correct_empty'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
      }
      // The design's hint under the fields.
      Text($r('app.string.cg_correct_hint'))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
      if (this.correctFailed) {
        Text($r('app.string.toast_failed'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().danger)
          .width('100%')
      }
      Row({ space: Spacing.s2 }) {
        Blank()
        InkButton({
          label: $r('app.string.cancel'),
          variant: InkButtonVariant.SECONDARY,
          onTap: () => {
            this.correctSheet = false;
          }
        })
        InkButton({
          label: $r('app.string.cg_correct_save'),
          variant: InkButtonVariant.PRIMARY,
          available: !this.correctBusy && this.correctWords.length > 0,
          controlId: 'taskCorrectSave',
          onTap: () => this.saveCorrect()
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(Spacing.s4)
  }

  private openCorrect(): void {
    const t = this.detail;
    if (t === undefined) {
      return;
    }
    this.correctWords = taskWords(appLibrary(getContext(this)), t);
    this.correctTyped = this.correctWords.map((w: TaskWord) => w.text);
    this.correctFailed = false;
    this.detailSheet = false;
    this.correctSheet = true;
  }

  private saveCorrect(): void {
    const t = this.detail;
    const changes = wordChanges(this.correctWords, this.correctTyped);
    if (t === undefined || changes.length === 0) {
      this.correctSheet = false;
      return;
    }
    this.correctBusy = true;
    saveCorrections(appLibrary(getContext(this)), t, changes).then(() => {
      this.correctBusy = false;
      this.correctSheet = false;
      TaskInk.clear();
      this.changed();
      this.reload();
    }).catch(() => {
      this.correctBusy = false;
      this.correctFailed = true;
    });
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
      title: this.detail !== undefined ? taskTextOf(this.detail as TaskItem) : '',
      todo: this.detail !== undefined && (this.detail as TaskItem).source === 'todotxt',
      line: this.pickerLine,
      note: this.pickerNote,
      dataview: this.dataview(),
      marked: this.all.filter((x: TaskItem) => !x.done && x.due !== undefined && x.due !== null)
        .map((x: TaskItem) => (x.due as string).substring(0, 10)),
      onDone: (fields: TaskFields) => this.saveFields(fields),
      onCancel: () => {
        this.pickerSheet = false;
      }
    })
  }

  // Data

  private open(): TaskItem[] {
    return this.all.filter((t: TaskItem) => !t.done);
  }

  private facetValues(facet: string): string[] {
    const open = this.open();
    if (facet === 'source') {
      return SOURCES;
    }
    if (facet === 'priority') {
      return BANDS;
    }
    const out: string[] = [];
    for (const t of open) {
      const values: string[] = facet === 'folder' ? [topFolderOf(t.path)] :
        t.tags.map((g: string) => `#${g}`).concat(t.projects.map((p: string) => `+${p}`))
          .concat(t.contexts.map((c: string) => `@${c}`));
      for (const v of values) {
        if (v.length > 0 && out.indexOf(v) < 0) {
          out.push(v);
        }
      }
    }
    if (facet === 'tag') {
      const order = (v: string): number => v.startsWith('#') ? 0 : v.startsWith('+') ? 1 : 2;
      return out.sort((a: string, b: string) => order(a) !== order(b) ? order(a) - order(b) : a.localeCompare(b));
    }
    return out.sort((a: string, b: string) => a.localeCompare(b));
  }

  private facetCount(facet: string, value: string): number {
    return this.open().filter((t: TaskItem) => {
      switch (facet) {
        case 'source':
          return t.source === value;
        case 'folder':
          return topFolderOf(t.path) === value;
        case 'tag':
          return t.tags.map((g: string) => `#${g}`).concat(t.projects.map((p: string) => `+${p}`))
            .concat(t.contexts.map((c: string) => `@${c}`)).indexOf(value) >= 0;
        default:
          return bandOf(t.priority) === value;
      }
    }).length;
  }

  /** Tags are kept without their mark in a view; the menu shows "#lab", "+Arabic", "@store". */
  private facetOn(facet: string, value: string): boolean {
    const v = this.current;
    switch (facet) {
      case 'source':
        return v.sources.indexOf(value) >= 0;
      case 'folder':
        return v.folders.indexOf(value) >= 0;
      case 'tag':
        return v.tags.indexOf(value.substring(1)) >= 0;
      default:
        return bandOn(v, value);
    }
  }

  private facetActive(facet: string): boolean {
    const v = this.current;
    switch (facet) {
      case 'source':
        return v.sources.length > 0;
      case 'folder':
        return v.folders.length > 0;
      case 'tag':
        return v.tags.length > 0;
      default:
        return v.priorities.length > 0;
    }
  }

  private str(name: string): string {
    return getContext(this).resourceManager.getStringByNameSync(name);
  }

  private strOf(name: string, arg: string): string {
    return getContext(this).resourceManager.getStringByNameSync(name, arg);
  }

  /** A notebook task's ink, cut from its page once per reload (flow 9). */
  private inkOf(t: TaskItem): TaskInkShape | null {
    if (t.source !== 'notebook') {
      return null;
    }
    return TaskInk.of(appLibrary(getContext(this)), t, AppSettings.isRtl());
  }

  private facetTitle(facet: string): string {
    switch (facet) {
      case 'source':
        return this.str('t9_show_from');
      case 'folder':
        return this.str('kn_folder');
      case 'tag':
        return this.str('t9_tags_projects');
      default:
        return this.str('kn_priority');
    }
  }

  private facetValueLabel(facet: string, value: string): string {
    if (facet === 'source') {
      return this.str(value === 'notebook' ? 'kn_source_notebooks' : value === 'todotxt' ? 'kn_source_todo' : 't9_source_markdown');
    }
    if (facet === 'priority') {
      return this.str(value === 'high' ? 'kn_priority_high' : value === 'medium' ? 'kn_priority_medium' :
        value === 'low' ? 'kn_priority_low' : 'kn_priority_none');
    }
    return isolate(value);
  }

  /** The names of the picked filters, for Save view. */
  private chipNames(): string[] {
    const v = this.current;
    const rm = getContext(this).resourceManager;
    return v.sources.map((x: string) => rm.getStringByNameSync('t9_from', this.facetValueLabel('source', x)))
      .concat(v.folders)
      .concat(this.facetValues('tag').filter((x: string) => this.facetOn('tag', x)))
      .concat(BANDS.filter((b: string) => bandOn(v, b))
        .map((b: string) => rm.getStringByNameSync('t9_priority_named', this.facetValueLabel('priority', b))));
  }

  private countText(): string {
    const shown = this.groups.reduce((n: number, g: TaskGroup) => n + g.tasks.filter((t: TaskItem) => !t.done).length, 0);
    return getContext(this).resourceManager.getStringByNameSync('t9_n_of_m', shown, this.open().length);
  }

  private clearFacet(facet: string): void {
    const v = this.copyView();
    if (facet === 'source') {
      v.sources = [];
    } else if (facet === 'folder') {
      v.folders = [];
    } else if (facet === 'tag') {
      v.tags = [];
    } else {
      v.priorities = [];
    }
    this.current = v;
    this.leaveView();
    this.regroup();
  }

  private clearFilters(): void {
    const v = new TaskView();
    v.includeDone = this.current.includeDone;
    v.byPriority = this.current.byPriority;
    this.current = v;
    this.leaveView();
    this.reload();
  }

  /** A change by hand leaves the saved view. */
  private leaveView(): void {
    this.currentName = '';
    this.taskView = '';
  }

  private addDateText(): string {
    return this.str('t9_add_date');
  }

  private changeDateText(label: string): string {
    return label.length > 0 ? `${this.str('t9_change_date')}, ${label}` : this.str('t9_add_date');
  }

  private priorityText(p: number): string {
    const b = bandOf(p);
    return getContext(this).resourceManager.getStringByNameSync('t9_priority_named',
      this.facetValueLabel('priority', b));
  }

  /** "Every week", "Every 2 weeks"; a rule the app cannot read as it is written. */
  private repeatLabel(t: TaskItem): string {
    const rule = t.recurrence ?? '';
    const r = parseRepeatRule(t.source === 'todotxt', rule);
    if (r === undefined) {
      return rule;
    }
    const rm = getContext(this).resourceManager;
    if (r.n === 1) {
      return rm.getStringByNameSync(`t9_every_${r.unit}`);
    }
    return rm.getStringByNameSync(`t9_every_n_${r.unit}s`, r.n);
  }

  private dataview(): boolean {
    try {
      return settingString(Knowledge.of(getContext(this)).library(), KnowledgeKeys.TASKS_SYNTAX, '') === 'dataview';
    } catch (e) {
      return false;
    }
  }

  /** "Later" on every missed reminder: an hour from now, written into each file. */
  private allLater(): void {
    const k = Knowledge.of(getContext(this));
    const at = laterChoices(Date.now())[1];
    for (const r of this.missed) {
      try {
        k.snoozeTask(r.taskId, at);
      } catch (e) {
        this.fail(e);
      }
      ReminderScheduler.handled(this.ctx(), r.id);
    }
    this.missed = [];
    this.changed();
    this.reload();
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
    const flip = (list: string[], x: string): string[] => list.indexOf(x) >= 0 ? list.filter((y: string) => y !== x) :
      list.concat([x]);
    if (facet === 'source') {
      v.sources = flip(v.sources, value);
    } else if (facet === 'folder') {
      v.folders = flip(v.folders, value);
    } else if (facet === 'tag') {
      v.tags = flip(v.tags, value.substring(1));
    } else {
      v.priorities = toggleBand(v, value);
    }
    this.current = v;
    this.leaveView();
    this.regroup();
  }

  private hasFilters(): boolean {
    return viewFilters(this.current);
  }

  private useView(name: string): void {
    this.currentName = name;
    this.taskView = name;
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
    this.taskView = v.name;
    this.current = v;
    this.saveName = '';
    this.saveSheet = false;
    bumpLibrary();
    try {
      inkToast({
        message: getContext(this).resourceManager.getStringByNameSync('t9_saved_sidebar', v.name),
        duration: Motion.toastHold
      });
    } catch (err) {
      // Nothing more to do.
    }
  }

  private deleteView(name: string): void {
    this.views = this.views.filter((x: TaskView) => x.name !== name);
    DeviceStore.put(getContext(this), VIEWS_KEY, encodeViews(this.views));
    if (this.currentName === name) {
      this.useView('');
    }
    bumpLibrary();
  }

  /** Today, Tomorrow, or "Fri, Oct 23" as Main writes it. */
  private dueLabel(t: TaskItem): string {
    const d = t.due ?? t.scheduled;
    return d !== undefined && d !== null ? dueLabelOf(d.substring(0, 10), this.today, this.str('t9_today'),
      this.str('t9_tomorrow'), AppSettings.languageTag()) : '';
  }

  /** "16:00", or "Fri 19:00" when the reminder rings on another day than the date. */
  private reminderTime(t: TaskItem): string {
    const r = t.reminder;
    const d = t.due ?? t.scheduled;
    return r !== undefined && r !== null ? reminderLabelOf(r, d !== undefined && d !== null ? d.substring(0, 10) : '',
      AppSettings.languageTag()) : '';
  }

  private detailDue(): string {
    const t = this.detail;
    if (t === undefined) {
      return '';
    }
    const d = t.due ?? t.scheduled;
    return d !== undefined && d !== null ? weekdayDateLabel(d.substring(0, 10), AppSettings.languageTag()) : '';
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
    this.detailLine = t.source === 'todotxt' ? this.lineOf(t) : '';
    this.detailKept = this.keptText(t);
    this.detailSheet = true;
  }

  private lineOf(t: TaskItem): string {
    try {
      const lines = Knowledge.of(getContext(this)).openText(t.path).text().split('\n');
      return t.line >= 0 && t.line < lines.length ? lines[t.line].replace(/\r$/, '') : '';
    } catch (e) {
      return '';
    }
  }

  /** Where the task is kept: with page N of a notebook, or the note or file and its line. */
  private keptText(t: TaskItem): string {
    if (t.source === 'notebook') {
      const place = taskPlace(appLibrary(getContext(this)), t, AppSettings.isRtl());
      const book = t.path.split('/').pop() ?? t.path;
      const name = book.toLowerCase().endsWith('.ink') ? book.substring(0, book.length - 4) : book;
      return place !== undefined && place.number > 0 ?
        getContext(this).resourceManager.getStringByNameSync('cg_saved_with_page', place.number, name) :
        getContext(this).resourceManager.getStringByNameSync('cg_saved_with_notebook', name);
    }
    return getContext(this).resourceManager.getStringByNameSync('t9_kept_in', this.whereLabel(t));
  }

  /** Open page N, Open note, or Show in todo.txt. */
  private openLabel(): Resource {
    const t = this.detail;
    if (t !== undefined && t.source === 'todotxt') {
      return $r('app.string.t9_show_in_todo');
    }
    if (t !== undefined && t.source === 'notebook') {
      const place = taskPlace(appLibrary(getContext(this)), t, AppSettings.isRtl());
      if (place !== undefined && place.number > 0) {
        return $r('app.string.t9_open_page', place.number);
      }
    }
    return $r('app.string.kn_open_source');
  }

  private detailReminder(): string {
    const r = this.detail?.reminder;
    if (r === undefined || r === null || r.length < 10) {
      return '';
    }
    const day = weekdayDateLabel(r.substring(0, 10), AppSettings.languageTag());
    return r.length >= 16 ? `${day}, ${r.substring(11, 16)}` : day;
  }

  private detailTags(): string {
    const t = this.detail;
    return t === undefined ? '' : t.tags.concat(t.projects).concat(t.contexts).join(' ');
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
    this.pickerLine = '';
    this.pickerNote = '';
    if (t.source === 'notebook') {
      // Kept with the checkbox on its page, where every device reads it.
      const place = taskPlace(appLibrary(getContext(this)), t, AppSettings.isRtl());
      const book = t.path.split('/').pop() ?? t.path;
      const name = book.toLowerCase().endsWith('.ink') ? book.substring(0, book.length - 4) : book;
      this.pickerNote = place !== undefined && place.number > 0 ?
        getContext(this).resourceManager.getStringByNameSync('cg_saved_with_page', place.number, name) :
        getContext(this).resourceManager.getStringByNameSync('cg_saved_with_notebook', name);
    } else {
      try {
        const lines = Knowledge.of(getContext(this)).openText(t.path).text().split('\n');
        this.pickerLine = t.line >= 0 && t.line < lines.length ? lines[t.line].replace(/\r$/, '') : '';
      } catch (e) {
        this.pickerLine = '';
      }
    }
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
    const due = this.newDue === 'today' ? this.today : this.newDue === 'tomorrow' ? addDays(this.today, 1) : '';
    const k = Knowledge.of(getContext(this));
    try {
      k.todoAdd(settingString(k.library(), KnowledgeKeys.TODO_PATH, KnowledgeDefaults.TODO_PATH),
        due.length > 0 ? `${text} due:${due}` : text);
      this.newTask = '';
      this.newOpen = false;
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
      k.snoozeTask(r.taskId, laterChoices(Date.now())[1]);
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
      inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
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
