// SPDX-License-Identifier: GPL-3.0-or-later

import { i18n } from '@kit.LocalizationKit';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { CalendarTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString, inkLocale, inkIsRtl } from '../InkText';
import { InkSelectedButton } from '../InkA11y';

/** The colors of the Calendar (design/elements/calendar.json). Pure, for the tests. */
export class InkCalendarLook {
  title: string = '';
  nav: string = '';
  weekday: string = '';
  day: string = '';
  todayRing: string = '';
  todayLabel: string = '';
  chosenFill: string = '';
  chosenLabel: string = '';
  dot: string = '';
  dotChosen: string = '';
  entry: string = '';
  entryEdge: string = '';
  line: string = '';
  study: string = '';
  empty: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkCalendarLook {
    const look = new InkCalendarLook();
    const T = CalendarTokens;
    look.title = T.title(c);
    look.nav = T.nav(c);
    look.weekday = T.weekday(c);
    look.day = T.day(c);
    look.todayRing = T.todayRing(c);
    look.todayLabel = T.todayLabel(c);
    look.chosenFill = T.chosenFill(c);
    look.chosenLabel = T.chosenLabel(c);
    look.dot = T.dot(c);
    look.dotChosen = T.dotChosen(c);
    look.entry = T.entry(c);
    look.entryEdge = T.entryEdge(c);
    look.line = T.line(c);
    look.study = T.study(c);
    look.empty = T.empty(c);
    look.disabled = T.disabled(c);
    return look;
  }
}

/** A day in a grid: its date as 'YYYY-MM-DD', its number, and whether it belongs to the month shown. */
export class InkDay {
  ymd: string = '';
  day: number = 0;
  inMonth: boolean = true;

  constructor(ymd: string, day: number, inMonth: boolean) {
    this.ymd = ymd;
    this.day = day;
    this.inMonth = inMonth;
  }
}

/** Date sums for the grids, in the Gregorian calendar. Pure, for the tests. */
export class InkCalendarMath {
  static ymd(y: number, m: number, d: number): string {
    const date = new Date(y, m, d);
    const mm = `${date.getMonth() + 1}`.padStart(2, '0');
    const dd = `${date.getDate()}`.padStart(2, '0');
    return `${date.getFullYear()}-${mm}-${dd}`;
  }

  static toDate(ymd: string): Date {
    const p = ymd.split('-');
    return new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
  }

  /**
   * The six weeks of `month` (0 to 11) of `year`, starting on `firstDay` (0 Sunday … 6 Saturday):
   * 42 days, the ones before and after the month marked as not in it.
   */
  static monthCells(year: number, month: number, firstDay: number): InkDay[] {
    const first = new Date(year, month, 1);
    const lead = (first.getDay() - firstDay + 7) % 7;
    const cells: InkDay[] = [];
    for (let i = 0; i < 42; i++) {
      const d = new Date(year, month, 1 - lead + i);
      cells.push(new InkDay(InkCalendarMath.ymd(d.getFullYear(), d.getMonth(), d.getDate()), d.getDate(),
        d.getMonth() === month));
    }
    return cells;
  }

  /** The seven days of the week that holds `ymd`. */
  static weekOf(ymd: string, firstDay: number): InkDay[] {
    const date = InkCalendarMath.toDate(ymd);
    const lead = (date.getDay() - firstDay + 7) % 7;
    const days: InkDay[] = [];
    for (let i = 0; i < 7; i++) {
      const d = new Date(date.getFullYear(), date.getMonth(), date.getDate() - lead + i);
      days.push(new InkDay(InkCalendarMath.ymd(d.getFullYear(), d.getMonth(), d.getDate()), d.getDate(), true));
    }
    return days;
  }

  /** The days of the year that ends on `ymd`, whole weeks, oldest first (columns of seven). */
  static yearOf(ymd: string, firstDay: number): InkDay[] {
    const end = InkCalendarMath.toDate(ymd);
    const start = new Date(end.getFullYear(), end.getMonth(), end.getDate() - 364);
    const lead = (start.getDay() - firstDay + 7) % 7;
    const days: InkDay[] = [];
    for (let i = -lead; i <= 364; i++) {
      const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
      days.push(new InkDay(InkCalendarMath.ymd(d.getFullYear(), d.getMonth(), d.getDate()), d.getDate(), i >= 0));
    }
    return days;
  }

  /** The first day of the week in the person's region (0 Sunday … 6 Saturday). */
  static firstDayOfWeek(): number {
    try {
      // i18n counts 1 Sunday … 7 Saturday.
      return (i18n.getCalendar(inkLocale()).getFirstDayOfWeek() + 6) % 7;
    } catch (e) {
      return 1;
    }
  }

  static today(): string {
    const d = new Date();
    return InkCalendarMath.ymd(d.getFullYear(), d.getMonth(), d.getDate());
  }
}

/**
 * Calendar (group 1, element 14), the month grid: Pick a date…, the daily notes calendar,
 * calendar.txt. HarmonyOS ladder step: own-control, a Grid of days with the element tokens; every
 * day is a full target, says its date, whether it has something, and selected. The chosen day is
 * the filled accent circle, today the accent ring; a dot marks days in `marked`. The week starts as
 * the person's region says and runs right to left in Arabic; the arrows mirror.
 */
@Component
export struct InkCalendarMonth {
  @Prop year: number = new Date().getFullYear();
  @Prop month: number = new Date().getMonth();
  @Prop chosen: string = '';
  @Prop marked: string[] = [];
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: (ymd: string) => void = () => {};
  /** -1 or +1: the month before or after. */
  onMonth: (delta: number) => void = () => {};
  private firstDay: number = InkCalendarMath.firstDayOfWeek();
  private today: string = InkCalendarMath.today();

  build() {
    Column({ space: Spacing.s2 }) {
      Row() {
        Text(this.monthTitle())
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().title)
          .layoutWeight(1)
          .accessibilityLevel('yes')
        this.arrow(-1)
        this.arrow(1)
      }
      .width('100%')

      Row() {
        ForEach(this.weekdays(), (name: string) => {
          Text(name)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().weekday)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .accessibilityLevel('no')
        }, (name: string, i: number) => `${i}`)
      }
      .width('100%')

      Grid() {
        ForEach(InkCalendarMath.monthCells(this.year, this.month, this.firstDay), (d: InkDay) => {
          GridItem() {
            this.dayCell(d)
          }
        }, (d: InkDay) => d.ymd)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .rowsGap(Spacing.s1 / 2)
      .width('100%')
      .height(6 * (InkTheme.hitTarget(this.mode()) + Spacing.s1 / 2))
    }
    .width('100%')
    .gesture(SwipeGesture({ direction: SwipeDirection.Horizontal }).onAction((e: GestureEvent) => {
      const rtl = inkIsRtl();
      const next = e.angle > -90 && e.angle < 90 ? -1 : 1;
      this.onMonth(rtl ? 0 - next : next);
    }))
  }

  @Builder
  arrow(delta: number) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image(delta < 0 ? $r('sys.media.ohos_ic_public_arrow_left') : $r('sys.media.ohos_ic_public_arrow_right'))
        .width(TypeSize.title)
        .height(TypeSize.title)
        .fillColor(this.look().nav)
        .matchTextDirection(true)
        .accessibilityLevel('no')
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .accessibilityText(delta < 0 ? $r('app.string.ink_calendar_previous') : $r('app.string.ink_calendar_next'))
    .onClick(() => this.onMonth(delta))
  }

  @Builder
  dayCell(d: InkDay) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Column({ space: 2 }) {
        Text(`${d.day}`)
          .fontSize(TypeSize.callout)
          .fontWeight(d.ymd === this.today ? FontWeights.headline : FontWeights.body)
          .fontColor(this.dayColor(d))
        Circle({ width: 4, height: 4 })
          .fill(d.ymd === this.chosen ? this.look().dotChosen : this.look().dot)
          .visibility(this.marked.indexOf(d.ymd) >= 0 ? Visibility.Visible : Visibility.Hidden)
      }
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor(d.ymd === this.chosen ? this.look().chosenFill : '#00000000')
    .border(d.ymd === this.today && d.ymd !== this.chosen ? { width: 1.5, color: this.look().todayRing } :
      { width: 0 })
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(this.daySpoken(d))
    .attributeModifier(new InkSelectedButton(d.ymd === this.chosen))
    .onClick(() => this.onChoose(d.ymd))
  }

  private dayColor(d: InkDay): string {
    if (d.ymd === this.chosen) {
      return this.look().chosenLabel;
    }
    if (d.ymd === this.today) {
      return this.look().todayLabel;
    }
    return d.inMonth ? this.look().day : this.look().weekday;
  }

  /** "20 November, Friday, has a note". */
  private daySpoken(d: InkDay): string {
    const date = new Intl.DateTimeFormat(inkLocale(), { day: 'numeric', month: 'long', weekday: 'long' })
      .format(InkCalendarMath.toDate(d.ymd));
    if (this.marked.indexOf(d.ymd) < 0) {
      return date;
    }
    return `${date}, ${inkString(this.getUIContext().getHostContext(), $r('app.string.ink_calendar_has_item'))}`;
  }

  private monthTitle(): string {
    return new Intl.DateTimeFormat(inkLocale(), { month: 'long', year: 'numeric' })
      .format(new Date(this.year, this.month, 1));
  }

  private weekdays(): string[] {
    const f = new Intl.DateTimeFormat(inkLocale(), { weekday: 'narrow' });
    return InkCalendarMath.weekOf(InkCalendarMath.today(), this.firstDay)
      .map((d: InkDay) => f.format(InkCalendarMath.toDate(d.ymd)));
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCalendarLook {
    return InkCalendarLook.of(InkTheme.colors(this.mode()));
  }
}

/** Today's week strip: seven days, today filled, dots on days with items; a tap opens the day. */
@Component
export struct InkWeekStrip {
  @Prop day: string = InkCalendarMath.today();
  @Prop marked: string[] = [];
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: (ymd: string) => void = () => {};
  private firstDay: number = InkCalendarMath.firstDayOfWeek();

  build() {
    Row() {
      ForEach(InkCalendarMath.weekOf(this.day, this.firstDay), (d: InkDay) => {
        Column({ space: 2 }) {
          Text(this.weekday(d))
            .fontSize(TypeSize.caption)
            .fontColor(this.look().weekday)
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Text(`${d.day}`)
              .fontSize(TypeSize.callout)
              .fontColor(d.ymd === this.day ? this.look().chosenLabel : this.look().day)
          }
          .width(InkTheme.hitTarget(this.mode()))
          .height(InkTheme.hitTarget(this.mode()))
          .backgroundColor(d.ymd === this.day ? this.look().chosenFill : '#00000000')
          .accessibilityText(this.spoken(d))
          .accessibilitySelected(d.ymd === this.day)
          .onClick(() => this.onOpen(d.ymd))
          Circle({ width: 4, height: 4 })
            .fill(this.look().dot)
            .visibility(this.marked.indexOf(d.ymd) >= 0 ? Visibility.Visible : Visibility.Hidden)
        }
        .layoutWeight(1)
      }, (d: InkDay) => d.ymd)
    }
    .width('100%')
  }

  private weekday(d: InkDay): string {
    return new Intl.DateTimeFormat(inkLocale(), { weekday: 'short' }).format(InkCalendarMath.toDate(d.ymd));
  }

  private spoken(d: InkDay): string {
    const date = new Intl.DateTimeFormat(inkLocale(), { day: 'numeric', month: 'long', weekday: 'long' })
      .format(InkCalendarMath.toDate(d.ymd));
    return this.marked.indexOf(d.ymd) < 0 ? date :
      `${date}, ${inkString(this.getUIContext().getHostContext(), $r('app.string.ink_calendar_has_item'))}`;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCalendarLook {
    return InkCalendarLook.of(InkTheme.colors(this.mode()));
  }
}

/** An item in the week columns. */
export class InkCalendarEntry {
  ymd: string = '';
  time: string = '';
  title: string = '';

  constructor(ymd: string, time: string, title: string) {
    this.ymd = ymd;
    this.time = time;
    this.title = title;
  }
}

/**
 * The week columns (planners, the calendar.txt week): seven columns with the day on top and its
 * entries in time order, each with a 2 vp accent edge at its start; today's number filled. Narrow
 * windows and large text list the days one under the other instead.
 */
@Component
export struct InkWeekColumns {
  @Prop day: string = InkCalendarMath.today();
  @Prop entries: InkCalendarEntry[] = [];
  /** Days under each other (a phone, or large text). */
  @Prop stacked: boolean = false;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: (ymd: string) => void = () => {};
  private firstDay: number = InkCalendarMath.firstDayOfWeek();
  private today: string = InkCalendarMath.today();

  build() {
    Flex({ direction: this.stacked ? FlexDirection.Column : FlexDirection.Row }) {
      ForEach(InkCalendarMath.weekOf(this.day, this.firstDay), (d: InkDay, i: number) => {
        Column({ space: Spacing.s1 }) {
          Row({ space: Spacing.s1 }) {
            Text(this.weekday(d))
              .fontSize(TypeSize.caption)
              .fontColor(this.look().weekday)
            Text(`${d.day}`)
              .fontSize(TypeSize.callout)
              .fontColor(d.ymd === this.today ? this.look().chosenLabel : this.look().day)
              .backgroundColor(d.ymd === this.today ? this.look().chosenFill : '#00000000')
              .borderRadius(Radius.full)
              .padding({ left: Spacing.s1, right: Spacing.s1 })
          }
          ForEach(this.entries.filter((e: InkCalendarEntry) => e.ymd === d.ymd), (e: InkCalendarEntry) => {
            Column() {
              Text(e.time)
                .fontSize(TypeSize.caption)
                .fontColor(this.look().weekday)
              Text(e.title)
                .fontSize(TypeSize.footnote)
                .lineHeight(LineHeight.footnote)
                .fontColor(this.look().entry)
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding({ left: Spacing.s1 })
            .border({ width: { left: 2 }, color: { left: this.look().entryEdge } })
            .accessibilityGroup(true)
          }, (e: InkCalendarEntry, j: number) => `${j}-${e.time}-${e.title}`)
        }
        .alignItems(HorizontalAlign.Start)
        .flexGrow(1)
        .flexBasis(0)
        .padding(Spacing.s1)
        .border(i > 0 ? (this.stacked ? { width: { top: 1 }, color: { top: this.look().line } } :
          { width: { left: 1 }, color: { left: this.look().line } }) : { width: 0 })
        .onClick(() => this.onOpen(d.ymd))
      }, (d: InkDay) => d.ymd)
    }
    .width('100%')
  }

  private weekday(d: InkDay): string {
    return new Intl.DateTimeFormat(inkLocale(), { weekday: 'short' }).format(InkCalendarMath.toDate(d.ymd));
  }

  private look(): InkCalendarLook {
    return InkCalendarLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * A year of study days (Statistics): every day of the year as a square, filled on days with
 * reviews, today ringed. The chart is one element for the screen reader with `summary` (how many
 * days, the streak); the counts per day are in the statistics' table.
 */
@Component
export struct InkStudyYear {
  @Prop studied: string[] = [];
  @Prop summary: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  private firstDay: number = InkCalendarMath.firstDayOfWeek();
  private today: string = InkCalendarMath.today();

  build() {
    Scroll() {
      Grid() {
        ForEach(InkCalendarMath.yearOf(this.today, this.firstDay), (d: InkDay) => {
          GridItem() {
            Row()
              .width(10)
              .height(10)
              .borderRadius(2)
              .backgroundColor(!d.inMonth ? '#00000000' :
                this.studied.indexOf(d.ymd) >= 0 ? this.look().study : this.look().empty)
              .border(d.ymd === this.today ? { width: 1.5, color: this.look().todayRing } : { width: 0 })
          }
        }, (d: InkDay) => d.ymd)
      }
      .rowsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .columnsGap(3)
      .rowsGap(3)
      .height(7 * 13)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.summary))
  }

  private look(): InkCalendarLook {
    return InkCalendarLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}
