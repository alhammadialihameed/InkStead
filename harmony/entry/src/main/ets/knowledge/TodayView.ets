// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from '../design/SheetStyle';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AgendaItem, LibraryItem, TaskItem } from 'libinkstead_ohos.so';
import { notebookWithPhoto } from '../capture/PhotoCapture';
import { AppSettings } from '../common/AppSettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { edges, isolate } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { addDays, firstDayFor, isoOfMs, langOf, longDateLabel, monthOf, startOfWeek } from './Dates';
import { KIcons } from './KnowledgeIcons';
import { Knowledge } from './KnowledgeCore';
import { emptyTaskFilter } from './KnowledgeTypes';
import { MonthCalendar } from './MonthCalendar';
import { InkCheckbox, InkToolbarButton, InkWeekStrip } from 'inkdesign';

/**
 * Today (MD-12 and the agenda of LRN-14): the day's daily note, created from the daily template on
 * first open, the previous and next days, a month calendar with a dot on each day that has a note,
 * and what is planned that day in calendar.txt and in tasks.
 */
@Component
export struct TodayView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  onOpenHit: (path: string, line: number) => void = () => {
  };

  @State date: string = '';
  @State month: string = '';
  @State marked: string[] = [];
  @State agenda: AgendaItem[] = [];
  @State due: TaskItem[] = [];
  @State showCalendar: boolean = false;
  /** Days with a daily note in the week the strip shows (it can span two months). */
  @State weekMarked: string[] = [];
  private today: string = '';

  aboutToAppear(): void {
    this.today = isoOfMs(Date.now());
    this.date = this.today;
    this.month = monthOf(this.today);
    this.reload();
  }

  reload(): void {
    const k = Knowledge.of(getContext(this));
    try {
      this.marked = k.dailyNoteDates(this.month);
      const first = startOfWeek(this.date, firstDayFor(AppSettings.languageTag()));
      const months = [monthOf(first), monthOf(addDays(first, 6))];
      this.weekMarked = months[0] === months[1] ? k.dailyNoteDates(months[0]) :
        k.dailyNoteDates(months[0]).concat(k.dailyNoteDates(months[1]));
      this.agenda = k.agenda(this.date, this.date);
      this.due = k.tasks(emptyTaskFilter()).filter((t: TaskItem) => {
        const d = t.due ?? t.scheduled ?? '';
        return !t.done && d.length > 0 && (d === this.date || (this.date === this.today && d < this.today));
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'today failed: %{public}s', errorText(e));
    }
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        // T9 (Ali 2026-11-27): this week as a strip at the top; a day opens it here.
        InkWeekStrip({
          day: this.date,
          marked: this.weekMarked,
          onOpen: (d: string) => this.goTo(d)
        })
          .id('todayWeek')
        this.dayHeader()
        // The month behind "Go to a date…" (T9).
        if (this.showCalendar) {
          MonthCalendar({
            month: this.month,
            selected: this.date,
            today: this.today,
            marked: this.marked,
            onPick: (d: string) => {
              this.showCalendar = false;
              this.goTo(d);
            },
            onMonth: (m: string) => {
              this.month = m;
              this.reload();
            }
          })
          .constraintSize({ maxWidth: 420 })
        }
        this.noteCard()
        if (this.agenda.length > 0) {
          this.sectionTitle($r('app.string.kn_planned'))
          ForEach(this.agenda, (a: AgendaItem) => {
            this.agendaRow(a)
          }, (a: AgendaItem) => `${a.path}:${a.line}:${a.title}`)
        }
        if (this.due.length > 0) {
          this.sectionTitle($r('app.string.kn_tasks_due'))
          ForEach(this.due, (t: TaskItem) => {
            this.taskRow(t)
          }, (t: TaskItem) => `${t.id}:${t.done}`)
        }
        if (this.agenda.length === 0 && this.due.length === 0) {
          Text($r('app.string.kn_nothing_planned'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding(Spacing.s6)
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: 720 })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s12))
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .id('todayView')
  }

  @Builder
  dayHeader() {
    Row({ space: Spacing.s1 }) {
      this.roundButton(KIcons.prev, $r('app.string.kn_previous_day'), () => this.goTo(addDays(this.date, -1)))
      Column() {
        Text(longDateLabel(this.date, AppSettings.languageTag()))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.date !== this.today) {
          Text($r('app.string.kn_back_to_today'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().accent)
            .onClick(() => this.goTo(this.today))
        }
      }
      .layoutWeight(1)
      this.roundButton(KIcons.next, $r('app.string.kn_next_day'), () => this.goTo(addDays(this.date, 1)))
      this.roundButton(KIcons.calendar, $r('app.string.t9_go_to_date'), () => {
        this.showCalendar = !this.showCalendar;
      })
      this.roundButton(IconPaths.image, $r('app.string.kn_capture_photo'), () => this.capturePhoto())
    }
    .width('100%')
  }

  @Builder
  roundButton(icon: string, label: Resource, action: () => void) {
    InkToolbarButton({
      icon: icon,
      label: label,
      directional: icon === KIcons.prev || icon === KIcons.next,
      onTap: action
    })
  }

  @Builder
  noteCard() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: KIcons.today, color: this.c().accent, iconSize: 28 })
      Column({ space: 2 }) {
        Text($r('app.string.kn_daily_note'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text(this.marked.indexOf(this.date) >= 0 ? $r('app.string.kn_open_daily') : $r('app.string.kn_create_daily'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkIcon({ path: KIcons.next, color: this.c().onSurfaceMuted, iconSize: 18, directional: true })
    }
    .width('100%')
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .onClick(() => this.openDaily())
    .keyboardShortcut('d', [ModifierKey.CTRL], () => {
      this.date = this.today;
      this.openDaily();
    })
    .id('todayNote')
  }

  @Builder
  sectionTitle(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
  }

  @Builder
  agendaRow(a: AgendaItem) {
    Row({ space: Spacing.s3 }) {
      Text(a.start !== undefined && a.start !== null ? a.start : '·')
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().accent)
        .width(48)
      Text(a.title)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
        .maxLines(2)
      Text(isolate(a.path))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .onClick(() => this.onOpenHit(a.path, a.line))
  }

  @Builder
  taskRow(t: TaskItem) {
    Row({ space: Spacing.s3 }) {
      InkCheckbox({
        isOn: t.done,
        available: t.source !== 'notebook',
        label: t.text,
        onToggle: (on: boolean) => this.setDone(t, on)
      })
      Column() {
        Text(t.text)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .maxLines(2)
        Text(isolate(t.path))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => this.onOpenHit(t.path, t.line))
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
  }

  private goTo(date: string): void {
    this.date = date;
    if (monthOf(date) !== this.month) {
      this.month = monthOf(date);
    }
    this.reload();
  }

  private openDaily(): void {
    try {
      const item = Knowledge.of(getContext(this)).dailyNote(this.date === this.today ? '' : this.date);
      bumpLibrary();
      this.onOpenItem(item);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'daily note failed: %{public}s', errorText(e));
      try {
        inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
      } catch (err) {
        // Nothing more to do.
      }
    }
  }

  /** Quick capture "Photo": a new notebook with the photo on its first page. */
  private capturePhoto(): void {
    notebookWithPhoto(getContext(this) as common.UIAbilityContext).then((item: LibraryItem | undefined) => {
      if (item !== undefined) {
        bumpLibrary();
        this.onOpenItem(item);
      }
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'photo capture failed: %{public}s', errorText(e));
      inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    });
  }

  private setDone(t: TaskItem, done: boolean): void {
    try {
      Knowledge.of(getContext(this)).setDone(t, done);
      bumpLibrary();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'task toggle failed: %{public}s', errorText(e));
    }
    this.reload();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The language of the app as a short code, for date words. */
export function appLang(): string {
  return langOf(AppSettings.languageTag());
}
