// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { intl } from '@kit.LocalizationKit';
import { DeckCount, StudyCard } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { edges } from '../common/Format';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { CardSide } from './CardSide';
import { waitingIn } from './StudyCore';
import { heatLevel, lastN, StudyColors } from './StudyFormat';
import { heatStart, monthStarts, MonthStart } from './StatsMath';
import { plural, str, studyLocale } from './StudyText';
import { RollingCount } from '../design/Motion';
import { solidMix } from '../design/ColorMix';
import { inkPanelShadow } from 'inkdesign';

// Pieces of the Study place (flow 6): the streak, the daily goal, the week, the heat map, the
// rating bar and the deck tiles.

export function heatColor(level: number, c: ThemeColors): string {
  switch (level) {
    case 0:
      return c.surfaceSunken;
    case 1:
      return solidMix(c.accent, c.surfaceRaised, 0.25);
    case 2:
      return solidMix(c.accent, c.surfaceRaised, 0.45);
    case 3:
      return solidMix(c.accent, c.surfaceRaised, 0.7);
    default:
      return c.accent;
  }
}

/** The streak as a small chip with a flame. */
@Component
export struct StreakChip {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop days: number = 0;

  build() {
    Row({ space: 4 }) {
      InkIcon({ path: KIcons.flame, color: this.c().onSurface, iconSize: 14 })
      Text(plural(getContext(this), $r('app.plural.study_days_count'), this.days))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
    }
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
    .backgroundColor(this.c().warningContainer)
    .borderRadius(Radius.full)
    .accessibilityText(plural(getContext(this), $r('app.plural.study_streak_of'), this.days))
    .accessibilityGroup(true)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Again, Hard, Good and Easy as one bar with a legend. */
@Component
export struct RatingBar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop counts: number[] = [0, 0, 0, 0];

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: 2 }) {
        if (this.total() === 0) {
          Column().layoutWeight(1).height('100%').backgroundColor(this.c().surfaceSunken)
        } else {
          ForEach(this.counts, (n: number, i: number) => {
            if (n > 0) {
              Column().layoutWeight(n).height('100%').backgroundColor(StudyColors.of(this.c()).rating(i + 1))
            }
          }, (n: number, i: number) => `${i}:${n}`)
        }
      }
      .width('100%')
      .height(8)
      .borderRadius(Radius.full)
      .clip(true)

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach([1, 2, 3, 4], (r: number) => {
          Row({ space: 4 }) {
            Column().width(8).height(8).backgroundColor(StudyColors.of(this.c()).rating(r)).borderRadius(2)
            Text(`${str(getContext(this), ratingName(r, false))} ${this.counts[r - 1] ?? 0}`)
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
          }
          .margin({ right: Spacing.s3, bottom: Spacing.s1 })
        }, (r: number) => `${r}`)
      }
    }
    .width('100%')
  }

  private total(): number {
    let n = 0;
    for (const v of this.counts) {
      n += v;
    }
    return n;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The name of a rating button: Again, Hard, Good, Easy, or Wrong and Right with two buttons. */
export function ratingName(rating: number, twoButtons: boolean): Resource {
  if (twoButtons) {
    return rating === 1 ? $r('app.string.study_wrong') : $r('app.string.study_right');
  }
  switch (rating) {
    case 1:
      return $r('app.string.study_again');
    case 2:
      return $r('app.string.study_hard');
    case 4:
      return $r('app.string.study_easy');
    default:
      return $r('app.string.study_good');
  }
}

/** The raised card the study screens put their pieces on. */
@Extend(Column)
function studyCardStyle(c: ThemeColors) {
  .width('100%')
  .padding(Spacing.s4)
  .backgroundColor(c.surfaceRaised)
  .border({ width: 1, color: c.outline, radius: Radius.l })
}

@Component
export struct GoalCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop done: number = 0;
  @Prop goal: number = 0;

  build() {
    Column() {
      Row({ space: Spacing.s4 }) {
        Stack() {
          Progress({ value: Math.min(this.done, this.goal), total: Math.max(1, this.goal), type: ProgressType.Ring })
            .width(56)
            .height(56)
            .color(this.c().accent)
            .backgroundColor(this.c().surfaceSunken)
            .style({ strokeWidth: 7 })
          Text(`${Math.floor(100 * Math.min(1, this.done / Math.max(1, this.goal)))} %`)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurface)
        }

        Column({ space: 2 }) {
          Text($r('app.string.study_daily_goal'))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          Text($r('app.string.study_goal_done', this.done, this.goal))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

class WeekDay {
  key: string;
  count: number;
  label: string;
  today: boolean;

  constructor(key: string, count: number, label: string, today: boolean) {
    this.key = key;
    this.count = count;
    this.label = label;
    this.today = today;
  }
}

/** Ratings on each of the last 7 days, today last. */
@Component
export struct WeekCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop days: number[] = [];
  @Prop best: number = 0;
  /** "This week" and the best streak above the days; the session summary shows the days alone. */
  @Prop showHeader: boolean = true;

  build() {
    Column({ space: Spacing.s3 }) {
      if (this.showHeader) {
      Row() {
        Text($r('app.string.study_this_week'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text(plural(getContext(this), $r('app.plural.study_best_colon'), this.best))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      }

      Row() {
        ForEach(this.week(), (d: WeekDay) => {
          Column({ space: 6 }) {
            Stack() {
              if (d.count > 0) {
                // Today, once studied, is marked like the streak: in the highlight yellow.
                Circle().width(30).height(30).fill(d.today ? Ink.hlYellow : this.c().accent)
                InkIcon({ path: KIcons.check, color: d.today ? Ink.inkBlack : this.c().onAccent, iconSize: 14 })
              } else {
                Circle()
                  .width(30)
                  .height(30)
                  .fill(Color.Transparent)
                  .stroke(this.c().accent)
                  .strokeWidth(d.today ? 2 : 1.2)
                  .strokeDashArray([3, 2])
              }
            }
            .width(30)
            .height(30)

            Text(d.label)
              .fontSize(TypeSize.caption)
              .fontWeight(d.today ? FontWeights.headline : FontWeights.body)
              .fontColor(d.today ? this.c().onSurface : this.c().onSurfaceMuted)
          }
          .layoutWeight(1)
        }, (d: WeekDay) => d.key)
      }
      .width('100%')
      .accessibilityText($r('app.string.study_heat_label', lastN(this.days, 7).filter((n: number) => n > 0).length, 7))
      .accessibilityGroup(true)
    }
    .width('100%')
  }

  private week(): WeekDay[] {
    const counts = lastN(this.days, 7);
    const options: intl.DateTimeOptions = { weekday: 'narrow' };
    const fmt = new intl.DateTimeFormat(studyLocale(), options);
    const now = new Date();
    return counts.map((n: number, i: number) => {
      const day = new Date(now.getFullYear(), now.getMonth(), now.getDate() - (6 - i));
      return new WeekDay(`${i}:${n}`, n, fmt.format(day), i === counts.length - 1);
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

class HeatColumn {
  key: string;
  levels: number[];

  constructor(key: string, levels: number[]) {
    this.key = key;
    this.levels = levels;
  }
}

/** Days as squares in columns of a week, today at the end of the last column. */
@Component
export struct Heatmap {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop counts: number[] = [];
  /** The largest square; the statistics tab lets the year fill the card (flow 6 "Stats" A1). */
  @Prop maxSide: number = 14;
  /** With [months], the first day (YYYY-MM-DD) for the month names under the squares. */
  @Prop start: string = '';
  @Prop months: boolean = false;
  @State side: number = 10;

  build() {
    Column({ space: 6 }) {
      Row({ space: 3 }) {
        ForEach(this.columns(), (col: HeatColumn) => {
          Column({ space: 3 }) {
            ForEach(col.levels, (level: number, i: number) => {
              Column()
                .width(this.side)
                .height(this.side)
                .backgroundColor(level < 0 ? Color.Transparent : heatColor(level, this.c()))
                .borderRadius(2)
            }, (level: number, i: number) => `${i}:${level}`)
          }
        }, (col: HeatColumn) => `${col.key}:${this.side}`)
      }
      .width('100%')
      .onAreaChange((o: Area, n: Area) => {
        const cols = Math.max(1, Math.ceil(this.counts.length / 7));
        const w = Number(n.width);
        this.side = Math.max(4, Math.min(this.maxSide, Math.floor((w - 3 * (cols - 1)) / cols)));
      })
      .accessibilityText($r('app.string.study_heat_label', this.counts.filter((n: number) => n > 0).length,
        this.counts.length))
      .accessibilityGroup(true)

      if (this.months) {
        // Every other month named under the week it starts in, from the reading direction's start.
        Stack({ alignContent: Alignment.TopStart }) {
          ForEach(this.monthLabels(), (m: MonthStart) => {
            Text(this.monthName(m.day))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
              .maxLines(1)
              .margin({ start: LengthMetrics.vp(m.col * (this.side + 3)) })
          }, (m: MonthStart) => `${m.col}:${m.day.getTime()}:${this.side}`)
        }
        .width('100%')
        .height(16)
        .accessibilityLevel('no')
      }
    }
    .width('100%')
  }

  private monthLabels(): MonthStart[] {
    return monthStarts(heatStart(this.start, this.counts.length, new Date()), this.counts.length);
  }

  private monthName(day: Date): string {
    const options: intl.DateTimeOptions = { month: 'short' };
    return new intl.DateTimeFormat(studyLocale(), options).format(day);
  }

  private columns(): HeatColumn[] {
    let top = 0;
    for (const n of this.counts) {
      top = Math.max(top, n);
    }
    const out: HeatColumn[] = [];
    for (let start = 0; start < this.counts.length; start += 7) {
      const levels: number[] = [];
      for (let r = 0; r < 7; r++) {
        const i = start + r;
        levels.push(i < this.counts.length ? heatLevel(this.counts[i], top) : -1);
      }
      out.push(new HeatColumn(`${start}`, levels));
    }
    return out;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

@Component
export struct HeatLegend {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;

  build() {
    Row({ space: 3 }) {
      Text($r('app.string.study_less')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
      ForEach([0, 1, 2, 3, 4], (level: number) => {
        Column().width(9).height(9).backgroundColor(heatColor(level, this.c())).borderRadius(2)
      }, (level: number) => `${level}`)
      Text($r('app.string.study_more')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

@Component
export struct HeatmapCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop counts: number[] = [];
  @Prop heading: ResourceStr = '';

  build() {
    Column({ space: Spacing.s3 }) {
      Row() {
        Text(this.heading)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        HeatLegend()
      }
      .width('100%')

      Heatmap({ counts: this.counts })
    }
    .studyCardStyle(this.c())
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

class LegendItem {
  color: string;
  name: Resource;

  constructor(color: string, name: Resource) {
    this.color = color;
    this.name = name;
  }
}

@Component
export struct CountLegend {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;

  build() {
    Row({ space: Spacing.s3 }) {
      ForEach([new LegendItem(StudyColors.of(this.c()).newColor, $r('app.string.study_new')),
        new LegendItem(StudyColors.of(this.c()).learning, $r('app.string.study_learning')),
        new LegendItem(StudyColors.of(this.c()).due, $r('app.string.study_due'))], (l: LegendItem) => {
        Row({ space: 4 }) {
          Circle().width(7).height(7).fill(l.color)
          Text(l.name).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
        }
      }, (l: LegendItem) => l.color)
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** A deck on the shelf: a small stack of cards showing one of its questions. */
@Component
export struct DeckTile {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop deck: DeckCount;
  @Prop sample: StudyCard | undefined = undefined;

  build() {
    Column({ space: 2 }) {
      // A small stack of three cards, 128 high, as in the prototype.
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          Column()
            .width('100%')
            .height(110)
            .backgroundColor(this.c().surfaceRaised)
            .border({ width: 1, color: this.c().outline, radius: Radius.l })
        }
        .width('100%')
        .padding({ left: 18, right: 18 })
        .position({ x: 0, y: 0 })
        Column() {
          Column()
            .width('100%')
            .height(110)
            .backgroundColor(this.c().surfaceRaised)
            .border({ width: 1, color: this.c().outline, radius: Radius.l })
        }
        .width('100%')
        .padding({ left: 9, right: 9 })
        .position({ x: 0, y: 7 })
        Column() {
          if (this.sample !== undefined && this.sample.form !== 'occlusion') {
            CardSide({
              markdown: this.sample.front,
              notePath: this.sample.path,
              prominent: false,
              cloze: this.sample.form === 'cloze',
              tile: true
            })
          } else {
            InkIcon({ path: KIcons.cards, color: this.c().onSurfaceMuted, iconSize: 32 })
          }
        }
        .width('100%')
        .height(114)
        .position({ x: 0, y: 14 })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline, radius: Radius.l })
        .shadow(inkPanelShadow(false, 22))
        .clip(true)
        .accessibilityLevel('no-hide-descendants')

        if (this.deck.due > 0) {
          Text(`${this.deck.due}`)
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().surface)
            .textAlign(TextAlign.Center)
            .constraintSize({ minWidth: 26 })
            .height(22)
            .padding(edges(7, 7, 0, 0))
            .backgroundColor(StudyColors.of(this.c()).due)
            .borderRadius(Radius.full)
            .margin({ top: 26, right: 10 })
        }
      }
      .width('100%')
      .height(128)
      .margin({ bottom: 8 })

      Text(this.deck.name)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Row({ space: Spacing.s2 }) {
        Text(this.subtitle())
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (waitingIn(this.deck) === 0) {
          Row({ space: 4 }) {
            InkIcon({ path: KIcons.check, color: StudyColors.of(this.c()).due, iconSize: 14 })
            Text($r('app.string.study_deck_done')).fontSize(TypeSize.caption).fontColor(StudyColors.of(this.c()).due)
          }
        } else {
          Row({ space: 10 }) {
            this.count(this.deck.new, StudyColors.of(this.c()).newColor)
            this.count(this.deck.learning, StudyColors.of(this.c()).learning)
            this.count(this.deck.due, StudyColors.of(this.c()).due)
          }
          .accessibilityText($r('app.string.study_counts', this.deck.new, this.deck.learning, this.deck.due))
          .accessibilityGroup(true)
        }
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .id(`studyDeck:${this.deck.deck}`)
  }

  @Builder
  count(n: number, color: string) {
    RollingCount({
      value: n,
      label: n === 0 ? '–' : `${n}`,
      fontSize: TypeSize.footnote,
      fontWeight: FontWeights.headline,
      fontColor: n === 0 ? this.c().onSurfaceMuted : color
    })
  }

  private subtitle(): string {
    const i = this.deck.deck.lastIndexOf('/');
    const parent = i > 0 ? this.deck.deck.substring(0, i) : '';
    const name = parent.substring(parent.lastIndexOf('/') + 1);
    const cards = plural(getContext(this), $r('app.plural.study_card_count'), this.deck.total);
    return parent.length > 0 ? `${name} · ${cards}` : cards;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** A figure of the summary and the statistics: a title over a big number. */
@Component
export struct Figure {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop heading: ResourceStr = '';
  @Prop value: string = '';
  @Prop note: string = '';

  build() {
    Column({ space: 2 }) {
      Text(this.heading).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      Text(this.value)
        .fontSize(TypeSize.largeTitle)
        .fontWeight(FontWeights.largeTitle)
        .fontColor(this.c().onSurface)
      if (this.note.length > 0) {
        Text(this.note).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
      }
    }
    .alignItems(HorizontalAlign.Start)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
