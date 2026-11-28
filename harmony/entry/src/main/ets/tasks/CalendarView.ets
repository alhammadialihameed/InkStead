// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from '../design/SheetStyle';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import {
  addDays,
  addMonths,
  firstDayFor,
  isoOfMs,
  isoWeekOf,
  longDateLabel,
  monthOf,
  shortDateLabel,
  startOfWeek
} from '../knowledge/Dates';
import { DeviceStore } from '../knowledge/DeviceStore';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { KnowledgeDefaults, KnowledgeKeys, settingBool, settingString } from '../knowledge/KnowledgeSettings';
import { CalendarDay, CalendarItem } from 'libinkstead_ohos.so';
import { MonthCalendar } from '../knowledge/MonthCalendar';
import { TxtSourceView } from '../knowledge/TxtSourceView';
import { datesWithItems, needsSortMerge, sortedItems, timeRange, weekDays } from './CalendarTxt';
import { aiTextMenu } from '../ai/AiTextMenu';
import {
  InkButton,
  InkButtonVariant,
  InkSegment,
  InkSegmentedControl,
  InkTextField,
  InkToolbarButton
} from 'inkdesign';
import { IconPaths } from '../design/IconPaths';

/** The views on the segments (T8); 'text' is in More. */
const CAL_VIEWS: string[] = ['list', 'week', 'month'];

class ItemRow {
  item: CalendarItem;
  key: string;

  constructor(item: CalendarItem, key: string) {
    this.item = item;
    this.key = key;
  }
}

function rows(day: CalendarDay): ItemRow[] {
  return sortedItems(day.items).map((i: CalendarItem, n: number): ItemRow => new ItemRow(i, `${day.date}:${n}`));
}

/**
 * calendar.txt (LRN-14): the days around today as a list, a week, or a month with dots; adding an
 * item to a day; the warning and fix when the file is out of order or has a day twice (Q-LRN-8);
 * generating a year of day lines; and the file itself as highlighted text.
 */
@Component
export struct CalendarView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @Prop path: string = '';

  /** 'list', 'week', 'month' or 'text'. */
  @State view: string = 'list';
  @State selected: string = '';
  @State month: string = '';
  @State days: CalendarDay[] = [];
  @State marked: string[] = [];
  @State unsorted: boolean = false;
  @State input: string = '';
  @State showHijri: boolean = false;
  private today: string = '';

  aboutToAppear(): void {
    this.today = isoOfMs(Date.now());
    this.selected = this.today;
    this.month = monthOf(this.today);
    const k = Knowledge.of(getContext(this));
    if (this.path.length === 0) {
      this.path = settingString(k.library(), KnowledgeKeys.CALENDAR_PATH, KnowledgeDefaults.CALENDAR_PATH);
    }
    this.showHijri = settingBool(k.library(), KnowledgeKeys.CALENDAR_HIJRI, false);
    this.view = DeviceStore.get(getContext(this), 'calendar.view', 'list');
    this.reload();
  }

  reload(): void {
    const k = Knowledge.of(getContext(this));
    try {
      const from = this.view === 'month' ? `${this.month}-01` : addDays(this.selected, -7);
      const to = this.view === 'month' ? addDays(addMonths(`${this.month}-01`, 1), -1) : addDays(this.selected, 30);
      this.days = k.calendarDays(this.path, from, to);
      const set = datesWithItems(this.days);
      const list: string[] = [];
      set.forEach((d: string) => {
        list.push(d);
      });
      this.marked = list;
      this.unsorted = needsSortMerge(k.openText(this.path).text());
    } catch (e) {
      this.days = [];
    }
  }

  build() {
    Column() {
      this.toolBar()
      if (this.unsorted) {
        Row({ space: Spacing.s2 }) {
          Text($r('app.string.kn_calendar_unsorted'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Text($r('app.string.kn_sort_merge'))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().accent)
            .onClick(() => this.sortMerge())
        }
        .width('100%')
        .padding(Spacing.s3)
        .margin(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
        .borderRadius(Radius.m)
        .backgroundColor(this.c().warningContainer)
      }
      if (this.view === 'text') {
        TxtSourceView({
          path: this.path,
          kind: 'calendar',
          onChanged: () => bumpLibrary()
        })
      } else {
        Scroll() {
          Column({ space: Spacing.s3 }) {
            if (this.view === 'month') {
              MonthCalendar({
                month: this.month,
                selected: this.selected,
                today: this.today,
                marked: this.marked,
                onPick: (d: string) => {
                  this.selected = d;
                },
                onMonth: (m: string) => {
                  this.month = m;
                  this.reload();
                }
              })
              .constraintSize({ maxWidth: 480 })
              this.dayBlock(this.dayOf(this.selected))
            } else if (this.view === 'week') {
              Row({ space: Spacing.s2 }) {
                this.navButton(KIcons.prev, $r('app.string.cal_previous_week'), () => this.moveWeek(-7))
                Text(shortDateLabel(this.weekStart(), AppSettings.languageTag()) + ' – ' +
                  shortDateLabel(addDays(this.weekStart(), 6), AppSettings.languageTag()))
                  .fontSize(TypeSize.headline)
                  .fontColor(this.c().onSurface)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                this.navButton(KIcons.next, $r('app.string.cal_next_week'), () => this.moveWeek(7))
              }
              .width('100%')
              ForEach(weekDays(this.days, this.weekStart()), (d: CalendarDay) => {
                this.dayBlock(d)
              }, (d: CalendarDay) => `${d.date}:${d.items.length}`)
            } else {
              // T8: readable day blocks under a header per week.
              ForEach(this.listDays(), (d: CalendarDay, i: number) => {
                if (i === 0 || isoWeekOf(d.date).week !== isoWeekOf(this.listDays()[i - 1].date).week) {
                  Text($r('app.string.t9_week_n', isoWeekOf(d.date).week))
                    .fontSize(TypeSize.footnote)
                    .fontWeight(FontWeights.headline)
                    .fontColor(this.c().onSurfaceMuted)
                    .width('100%')
                    .padding({ top: i === 0 ? 0 : Spacing.s2 })
                }
                this.dayBlock(d)
              }, (d: CalendarDay) => `${d.date}:${d.items.length}`)
            }
          }
          .width('100%')
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s4))
        }
        .layoutWeight(1)
        .align(Alignment.Top)
        this.inputBar()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  toolBar() {
    Row({ space: Spacing.s2 }) {
      // T8 (Ali 2026-11-27): List, Week and Month are the segments; the file as text is a More item.
      if (this.view !== 'text') {
        Column() {
          InkSegmentedControl({
            segments: [new InkSegment($r('app.string.kn_list')), new InkSegment($r('app.string.kn_week')),
              new InkSegment($r('app.string.kn_month'))],
            selected: Math.max(0, CAL_VIEWS.indexOf(this.view)),
            onSelect: (index: number) => this.setView(CAL_VIEWS[index])
          })
        }
        .layoutWeight(1)
        .constraintSize({ maxWidth: 360 })
        .id('calendarViews')
      } else {
        InkToolbarButton({
          icon: IconPaths.back,
          label: $r('app.string.kn_list'),
          directional: true,
          controlId: 'calendarBackToList',
          onTap: () => this.setView('list')
        })
      }
      Blank()
      InkToolbarButton({
        icon: KIcons.today,
        label: $r('app.string.kn_back_to_today'),
        onTap: () => {
          this.selected = this.today;
          this.month = monthOf(this.today);
          this.reload();
        }
      })
      InkToolbarButton({
        icon: IconPaths.more,
        label: $r('app.string.t9_more'),
        controlId: 'calendarMore',
        hasMenu: true,
        menu: (): void => this.moreMenu()
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.kn_text') })
        .selected(this.view === 'text')
        .selectIcon(true)
        .onClick(() => this.setView(this.view === 'text' ? 'list' : 'text'))
        .id('calendarTextView')
      MenuItem({ content: $r('app.string.kn_generate_year_n', new Date().getFullYear()) })
        .onClick(() => this.generate(new Date().getFullYear()))
      MenuItem({ content: $r('app.string.kn_generate_year_n', new Date().getFullYear() + 1) })
        .onClick(() => this.generate(new Date().getFullYear() + 1))
    }
  }

  private listDays(): CalendarDay[] {
    return this.days.filter((d: CalendarDay) => d.items.length > 0 || d.date === this.today);
  }

  private setView(id: string): void {
    this.view = id;
    DeviceStore.put(getContext(this), 'calendar.view', id);
    this.reload();
  }

  @Builder
  navButton(icon: string, label: Resource, action: () => void) {
    InkToolbarButton({
      icon: icon,
      label: label,
      directional: true,
      onTap: action
    })
  }

  @Builder
  dayBlock(d: CalendarDay) {
    Column({ space: Spacing.s1 }) {
      Row({ space: Spacing.s2 }) {
        Text(longDateLabel(d.date, AppSettings.languageTag()))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(d.date === this.today ? this.c().accent : this.c().onSurface)
        Text(d.week)
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
        if (this.showHijri && d.hijri !== undefined && d.hijri !== null) {
          Text(this.hijriOf(d))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .width('100%')
      if (d.items.length === 0) {
        Text('—')
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
      }
      ForEach(rows(d), (r: ItemRow) => {
        Row({ space: Spacing.s3 }) {
          Text(timeRange(r.item))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().accent)
            .width(88)
            .direction(Direction.Ltr)
          Column() {
            Text(r.item.text)
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
            if (r.item.place !== undefined && r.item.place !== null) {
              Text(this.placeOf(r.item))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().success)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
      }, (r: ItemRow) => r.key)
    }
    .width('100%')
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(d.date === this.selected ? this.c().surfaceRaised : Color.Transparent)
    .border({ width: d.date === this.selected ? 1.5 : 1,
      color: d.date === this.today || d.date === this.selected ? this.c().accent : this.c().outlineStrong })
    .onClick(() => {
      this.selected = d.date;
    })
  }

  @Builder
  inputBar() {
    Row({ space: Spacing.s2 }) {
      Text(shortDateLabel(this.selected, AppSettings.languageTag()))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().accent)
      InkTextField({
        value: this.input,
        placeholder: $r('app.string.kn_calendar_hint'),
        controlId: 'calendarInput',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.input = v;
        },
        onDone: () => this.add()
      })
        .layoutWeight(1)
      InkButton({
        label: $r('app.string.kn_add'),
        variant: InkButtonVariant.PRIMARY,
        available: this.input.trim().length > 0,
        onTap: () => this.add()
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s3))
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: { top: 1 }, color: this.c().outline })
  }

  private dayOf(date: string): CalendarDay {
    const found = this.days.find((d: CalendarDay) => d.date === date);
    if (found !== undefined) {
      return found;
    }
    return weekDays([], date)[0];
  }

  private hijriOf(d: CalendarDay): string {
    const h = d.hijri;
    return h !== undefined && h !== null ? h : '';
  }

  private placeOf(i: CalendarItem): string {
    const p = i.place;
    return p !== undefined && p !== null ? `@${p}` : '';
  }

  private weekStart(): string {
    return startOfWeek(this.selected, firstDayFor(AppSettings.localeTag()));
  }

  private moveWeek(n: number): void {
    this.selected = addDays(this.selected, n);
    this.reload();
  }

  private add(): void {
    const text = this.input.trim();
    if (text.length === 0) {
      return;
    }
    try {
      Knowledge.of(getContext(this)).calendarAdd(this.path, this.selected, text);
      this.input = '';
      bumpLibrary();
      this.reload();
    } catch (e) {
      this.fail(e);
    }
  }

  private sortMerge(): void {
    try {
      Knowledge.of(getContext(this)).calendarSortMerge(this.path);
      bumpLibrary();
      this.reload();
    } catch (e) {
      this.fail(e);
    }
  }

  private generate(year: number): void {
    try {
      Knowledge.of(getContext(this)).calendarGenerateYear(this.path, year);
      bumpLibrary();
      this.reload();
      inkToast({ message: $r('app.string.kn_year_generated', year), duration: Motion.toastHold });
    } catch (e) {
      this.fail(e);
    }
  }

  private fail(e: Object): void {
    hilog.error(0x0000, 'Inkstead', 'calendar.txt change failed: %{public}s', errorText(e));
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
