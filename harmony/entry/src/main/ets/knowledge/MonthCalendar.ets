// SPDX-License-Identifier: GPL-3.0-or-later

import { AppSettings } from '../common/AppSettings';
import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { addMonthToMonth, dayName, firstDayFor, langOf, monthCells, monthLabel, weekOrder } from './Dates';
import { KIcons } from './KnowledgeIcons';

class DayCell {
  date: string;
  key: string;

  constructor(date: string, key: string) {
    this.date = date;
    this.key = key;
  }
}

class WeekdayLabel {
  text: string;
  key: string;

  constructor(text: string, key: string) {
    this.text = text;
    this.key = key;
  }
}

/**
 * A month of days with dots on the marked ones (MD-12 daily notes, the task date picker, the
 * calendar.txt month view). The grid follows the layout direction, so weeks read right to left in
 * Arabic; the week starts on the locale's first day.
 */
@Component
export struct MonthCalendar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop month: string = '';
  @Prop selected: string = '';
  @Prop today: string = '';
  @Prop marked: string[] = [];
  /** Smaller cells for the date picker. */
  @Prop compact: boolean = false;
  onPick: (date: string) => void = () => {
  };
  onMonth: (month: string) => void = () => {
  };

  private cells(): DayCell[] {
    const first = firstDayFor(AppSettings.localeTag());
    return monthCells(this.month, first).map((d: string, i: number): DayCell => new DayCell(d, `${i}-${d}`));
  }

  private weekdays(): WeekdayLabel[] {
    const lang = langOf(AppSettings.languageTag());
    return weekOrder(firstDayFor(AppSettings.localeTag())).map((wd: number, i: number): WeekdayLabel =>
      new WeekdayLabel(dayName(lang, wd, 'min'), `w${i}`));
  }

  build() {
    Column({ space: Spacing.s1 }) {
      Row() {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: KIcons.prev, color: this.c().onSurface, iconSize: 20, directional: true })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.kn_previous_month'))
        .onClick(() => this.onMonth(addMonthToMonth(this.month, -1)))
        Text(monthLabel(this.month, AppSettings.languageTag()))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: KIcons.next, color: this.c().onSurface, iconSize: 20, directional: true })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.kn_next_month'))
        .onClick(() => this.onMonth(addMonthToMonth(this.month, 1)))
      }
      .width('100%')

      Grid() {
        ForEach(this.weekdays(), (w: WeekdayLabel) => {
          GridItem() {
            Text(w.text)
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
              .textAlign(TextAlign.Center)
              .width('100%')
          }
        }, (w: WeekdayLabel) => w.key)
        ForEach(this.cells(), (cell: DayCell) => {
          GridItem() {
            this.dayCell(cell.date)
          }
        }, (cell: DayCell) => `${cell.key}|${cell.date === this.selected}|${this.marked.indexOf(cell.date) >= 0}`)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .rowsGap(2)
      .width('100%')
      .height(this.gridHeight())
    }
    .width('100%')
  }

  @Builder
  dayCell(date: string) {
    if (date.length === 0) {
      Blank()
    } else {
      Column({ space: 2 }) {
        Text(`${Number(date.substring(8))}`)
          .fontSize(this.compact ? TypeSize.subhead : TypeSize.body)
          .fontWeight(date === this.today ? FontWeights.title : FontWeights.body)
          .fontColor(date === this.selected ? this.c().onAccent :
            (date === this.today ? this.c().accent : this.c().onSurface))
        Circle()
          .width(4)
          .height(4)
          .fill(date === this.selected ? this.c().onAccent : this.c().accent)
          .visibility(this.marked.indexOf(date) >= 0 ? Visibility.Visible : Visibility.Hidden)
      }
      .justifyContent(FlexAlign.Center)
      .width(this.cellSize())
      .height(this.cellSize())
      .borderRadius(Radius.full)
      .backgroundColor(date === this.selected ? this.c().accent : Color.Transparent)
      .accessibilityText(date)
      .onClick(() => this.onPick(date))
    }
  }

  private cellSize(): number {
    return this.compact ? 36 : Size.hitTarget;
  }

  private gridHeight(): number {
    const rows = this.cells().length / 7 + 1;
    return rows * (this.cellSize() + 2);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
