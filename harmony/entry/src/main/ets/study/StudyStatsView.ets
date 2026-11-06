// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { intl } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DeckCount, StudyPreset, StudyStats, SubjectTime, TimerStats } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { Study } from './StudyCore';
import { deckTitle, StudyColors, withAlpha } from './StudyFormat';
import { HeatLegend, Heatmap } from './StudyPieces';
import { amountText, plural, str, strArgs, studyLocale } from './StudyText';
import { subjectName } from './StudyTimer';
import { inkMenu } from '../design/SheetStyle';
import { forecastTotals, reviewTotals, STAT_RANGES, statRange } from './StatsMath';

class StatTile {
  key: string;
  title: Resource;
  value: string;
  note: string;

  constructor(key: string, title: Resource, value: string, note: string) {
    this.key = key;
    this.title = title;
    this.value = value;
    this.note = note;
  }
}

class Bar {
  key: string;
  /** Share of the chart's height, 0 to 1. */
  total: number;
  lower: number;
  first: boolean;
  last: boolean;

  constructor(key: string, total: number, lower: number, first: boolean, last: boolean) {
    this.key = key;
    this.total = total;
    this.lower = lower;
    this.first = first;
    this.last = last;
  }
}

function bars(values: number[], lower: number[]): Bar[] {
  let top = 1;
  for (const v of values) {
    top = Math.max(top, v);
  }
  return values.map((v: number, i: number) => new Bar(`${i}:${v}`, v / top, (lower[i] ?? 0) / top, i === 0,
    i === values.length - 1));
}

/**
 * The deck filter and the range, "All decks" and 7 days / 30 days: at the end of the row of the
 * Decks and Statistics tabs, as in the prototype (flow 6 "Stats" A1).
 */
@Component
export struct StatsControls {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop days: number = 30;
  @Prop deck: string = '';
  @Prop decks: DeckCount[] = [];
  onDays: (days: number) => void = () => {
  };
  onDeck: (deck: string) => void = () => {
  };

  build() {
    Row({ space: Spacing.s2 }) {
      Button() {
        Row({ space: 4 }) {
          Text(this.deck.length === 0 ? $r('app.string.study_all_decks') : deckTitle(this.deck))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          InkIcon({ path: IconPaths.chevronDown, color: this.c().onSurfaceMuted, iconSize: 14 })
        }
      }
      .type(ButtonType.Normal)
      .height(40)
      .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
      .borderRadius(Radius.m)
      .backgroundColor(Color.Transparent)
      .bindMenu(this.deckMenu(), inkMenu())
      .id('studyStatsDeck')

      Row({ space: 2 }) {
        ForEach(STAT_RANGES, (d: number) => {
          Button(d === 7 ? $r('app.string.study_7_days') : $r('app.string.study_30_days'), { type: ButtonType.Normal })
            .height(34)
            .padding(edges(12, 12, 0, 0))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.days === d ? this.c().accent : this.c().onSurface)
            .backgroundColor(this.days === d ? this.c().surfaceRaised : Color.Transparent)
            .borderRadius(10)
            .shadow(this.days === d ? { radius: 3, color: '#14000000', offsetY: 1 } : { radius: 0, color: Color.Transparent })
            .accessibilitySelected(this.days === d)
            .onClick(() => this.onDays(d))
            .id(`studyDays${d}`)
        }, (d: number) => `${d}:${this.days}`)
      }
      .padding(3)
      .backgroundColor(this.c().surfaceSunken)
      .borderRadius(12)
    }
  }

  @Builder
  deckMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.study_all_decks') }).onClick(() => this.onDeck(''))
      ForEach(this.decks, (d: DeckCount) => {
        MenuItem({ content: deckTitle(d.deck) }).onClick(() => this.onDeck(d.deck))
      }, (d: DeckCount) => d.deck)
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * Progress and statistics (LRN-05 step 9, flow 6 "Stats" A1): the streak, reviews, retention
 * and time a day, study days over the year, reviews a day split into right and Again, the next
 * 30 days, and a note when the scheduler was trained on the user's own reviews.
 */
@Component
export struct StudyStatsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @StorageProp('inkstead.settingsVersion') @Watch('reload') settingsVersion: number = 0;
  @Prop @Watch('reload') reloadKey: number = 0;
  /** The range and deck, chosen in the Study header beside the tabs. */
  @Prop @Watch('reload') days: number = 30;
  @Prop @Watch('reload') deck: string = '';
  @State stats: StudyStats | undefined = undefined;
  @State trained: StudyPreset | undefined = undefined;
  @State time: TimerStats | undefined = undefined;
  @State areaWidth: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const study = Study.of(getContext(this));
    const now = Date.now();
    try {
      this.stats = study.stats(this.deck, statRange(this.days), now);
      this.trained = study.trainedPreset();
      this.time = study.timerStats(this.days, now);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'study stats failed: %{public}s', errorText(e));
    }
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        if (this.stats !== undefined) {
          this.tiles(this.stats as StudyStats)
          Column({ space: Spacing.s3 }) {
            Row() {
              Text($r('app.string.study_study_days'))
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              HeatLegend()
            }
            .width('100%')

            Heatmap({
              counts: (this.stats as StudyStats).heatmap,
              maxSide: 18,
              start: (this.stats as StudyStats).heatmapStart,
              months: true
            })
          }
          .width('100%')
          .padding(Spacing.s4)
          .backgroundColor(this.c().surfaceRaised)
          .border({ width: 1, color: this.c().outline, radius: Radius.l })

          Flex({ direction: this.areaWidth > 600 ? FlexDirection.Row : FlexDirection.Column, space: { main: LengthMetrics.vp(Spacing.s4) } }) {
            this.reviewsChart(this.stats as StudyStats)
            this.forecastChart(this.stats as StudyStats)
          }
          .width('100%')

          if (this.time !== undefined && (this.time as TimerStats).minutes > 0) {
            this.studyTime(this.time as TimerStats)
          }

          if (this.trainedNote().length > 0) {
            Row({ space: Spacing.s3 }) {
              InkIcon({ path: IconPaths.sparkle, color: this.c().onAccentContainer, iconSize: 20 })
              Text(this.trainedNote())
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onAccentContainer)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(Spacing.s4)
            .backgroundColor(this.c().accentContainer)
            .borderRadius(Radius.l)
          }
        }
      }
      .width('100%')
      .padding(Spacing.s6)
      .onAreaChange((o: Area, n: Area) => {
        this.areaWidth = Number(n.width);
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .id('studyStats')
  }

  @Builder
  tiles(s: StudyStats) {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s4), cross: LengthMetrics.vp(Spacing.s4) } }) {
      ForEach(this.tileList(s), (t: StatTile) => {
        Column({ space: 2 }) {
          Text(t.title).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.c().onSurface)
          Text(t.value)
            .fontSize(TypeSize.largeTitle)
            .fontWeight(FontWeights.largeTitle)
            .fontColor(this.c().onSurface)
            .maxLines(1)
          Text(t.note).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .width(this.tileWidth())
        .padding(Spacing.s4)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline, radius: Radius.l })
      }, (t: StatTile) => `${t.key}:${t.value}:${t.note}`)
    }
    .width('100%')
  }

  private tileWidth(): number {
    const inner = Math.max(0, this.areaWidth - 2 * Spacing.s6);
    const cols = inner > 720 ? 4 : 2;
    return Math.max(120, Math.floor((inner - (cols - 1) * Spacing.s4) / cols) - 1);
  }

  private tileList(s: StudyStats): StatTile[] {
    const ctx = getContext(this);
    const locale = studyLocale();
    const one: intl.NumberOptions = { minimumFractionDigits: 1, maximumFractionDigits: 1 };
    const decimal = new intl.NumberFormat(locale, one);
    return [
      new StatTile('streak', $r('app.string.study_streak'), plural(ctx, $r('app.plural.study_days_count'), s.streak),
        plural(ctx, $r('app.plural.study_best_days'), s.bestStreak)),
      new StatTile('reviews', $r('app.string.study_reviews'), `${s.ratingsPeriod}`,
        strArgs(ctx, $r('app.string.study_a_day_avg'), [amountText(ctx, s.ratingsPerDay)])),
      new StatTile('retention', $r('app.string.study_retention'),
        s.retentionPeriod === null ? '–' : `${Math.round(s.retentionPeriod)} %`,
        strArgs(ctx, $r('app.string.study_target'), [Math.round(s.targetRetention)])),
      new StatTile('time', $r('app.string.study_time_a_day'),
        strArgs(ctx, $r('app.string.study_min_text'), [amountText(ctx, s.minutesPerDay)]),
        strArgs(ctx, $r('app.string.study_s_per_card'), [decimal.format(s.msPerCard / 1000)]))
    ];
  }

  @Builder
  legend(color: string, text: Resource) {
    Row({ space: 4 }) {
      Column().width(8).height(8).backgroundColor(color).borderRadius(2)
      Text(text).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
    }
  }

  @Builder
  reviewsChart(s: StudyStats) {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        Text($r('app.string.study_reviews_a_day'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        this.legend(this.c().accent, $r('app.string.study_right'))
        this.legend(withAlpha(this.c().accent, 0.35), $r('app.string.study_again'))
      }
      .width('100%')

      // Today is marked, in the highlighter's yellow.
      this.barChart(bars(s.rightPerDay.map((r: number, i: number) => r + (s.againPerDay[i] ?? 0)), s.rightPerDay),
        withAlpha(this.c().accent, 0.35), this.c().accent, '', StudyColors.TODAY, this.reviewsLabel(s))
      this.axis([-(s.rightPerDay.length - 1), -Math.floor(s.rightPerDay.length / 2), 0])
    }
    .flexGrow(1)
    .flexBasis(0)
    .width(this.areaWidth > 600 ? undefined : '100%')
    .padding(Spacing.s4)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.l })
  }

  @Builder
  forecastChart(s: StudyStats) {
    Column({ space: Spacing.s3 }) {
      Row() {
        Text(this.days === 7 ? $r('app.string.study_next_7') : $r('app.string.study_next_30'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text($r('app.string.study_cards_due')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')

      // The forecast follows the range: the next 7 or 30 days.
      this.barChart(bars(this.forecast(s), []), withAlpha(this.c().accent, 0.45), withAlpha(this.c().accent, 0.45),
        StudyColors.TODAY, '', this.forecastLabel(s))
      this.axis([0, Math.floor((this.forecast(s).length - 1) / 2), Math.max(0, this.forecast(s).length - 1)])
    }
    .flexGrow(1)
    .flexBasis(0)
    .width(this.areaWidth > 600 ? undefined : '100%')
    .padding(Spacing.s4)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.l })
  }

  /** Minutes a day with the study timer, and the subjects with the most time (LRN-09). */
  @Builder
  studyTime(t: TimerStats) {
    Column({ space: Spacing.s3 }) {
      Row() {
        Text($r('app.string.timer_study_time'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text(this.minutesBlocks(t.minutes, t.blocks)).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')

      this.barChart(bars(t.minutesPerDay, []), withAlpha(this.c().accent, 0.6), this.c().accent, '', '',
        this.minutesBlocks(t.minutes, t.blocks))
      this.axis([-(t.minutesPerDay.length - 1), -Math.floor(t.minutesPerDay.length / 2), 0])
      ForEach(t.subjects.slice().sort((a: SubjectTime, b: SubjectTime) => b.minutes - a.minutes).slice(0, 5),
        (x: SubjectTime) => {
          Row() {
            Text(x.subject.length > 0 ? subjectName(x.subject) : '–')
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.minutesBlocks(x.minutes, x.blocks)).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
          }
          .width('100%')
        }, (x: SubjectTime) => `${x.subject}:${x.minutes}`)
    }
    .width('100%')
    .padding(Spacing.s4)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.l })
    .id('studyTimeCard')
  }

  /** "95 min in 4 blocks". */
  private minutesBlocks(minutes: number, blocks: number): string {
    const ctx = getContext(this);
    return `${strArgs(ctx, $r('app.string.timer_minutes_short'), [minutes])} ${plural(ctx, $r('app.plural.timer_in_blocks'),
      blocks)}`;
  }

  /** Bars from the start edge; the lower part of each is drawn in its own color. */
  @Builder
  barChart(list: Bar[], upper: string, lower: string, first: string, last: string, label: string) {
    Row({ space: 1 }) {
      ForEach(list, (b: Bar) => {
        Column() {
          if (b.last && last.length > 0) {
            // The marked bar is one color, top to bottom.
            Column()
              .width('70%')
              .height(`${Math.round(100 * b.total)}%`)
              .backgroundColor(last)
              .borderRadius({ topLeft: 2, topRight: 2 })
          } else {
            Column()
              .width('70%')
              .height(`${Math.round(100 * (b.total - b.lower))}%`)
              .backgroundColor(b.first && first.length > 0 ? first : upper)
              .borderRadius({ topLeft: 2, topRight: 2 })
            Column()
              .width('70%')
              .height(`${Math.round(100 * b.lower)}%`)
              .backgroundColor(lower)
          }
        }
        .layoutWeight(1)
        .height('100%')
        .justifyContent(FlexAlign.End)
      }, (b: Bar) => b.key)
    }
    .width('100%')
    .height(160)
    .alignItems(VerticalAlign.Bottom)
    .border({ width: { bottom: 1 }, color: this.c().outline })
    .accessibilityText(label)
    .accessibilityGroup(true)
  }

  private forecast(s: StudyStats): number[] {
    return s.forecast.slice(0, statRange(this.days));
  }

  private reviewsLabel(s: StudyStats): string {
    const t = reviewTotals(s.rightPerDay, s.againPerDay);
    const n = s.rightPerDay.length;
    const today = n > 0 ? s.rightPerDay[n - 1] + (s.againPerDay[n - 1] ?? 0) : 0;
    return strArgs(getContext(this), $r('app.string.study_reviews_chart'), [n, t.right, t.again, today]);
  }

  private forecastLabel(s: StudyStats): string {
    const f = this.forecast(s);
    return strArgs(getContext(this), $r('app.string.study_forecast_chart'),
      [f.length, forecastTotals(f).cards, f.length > 0 ? f[0] : 0]);
  }

  @Builder
  axis(offsets: number[]) {
    Row() {
      ForEach(offsets, (d: number, i: number) => {
        Text(this.dayLabel(d))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .textAlign(i === 0 ? TextAlign.Start : i === offsets.length - 1 ? TextAlign.End : TextAlign.Center)
      }, (d: number, i: number) => `${i}:${d}`)
    }
    .width('100%')
  }

  private dayLabel(offset: number): string {
    if (offset === 0) {
      return str(getContext(this), $r('app.string.study_today'));
    }
    const now = new Date();
    const day = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset);
    const options: intl.DateTimeOptions = { month: 'short', day: 'numeric' };
    return new intl.DateTimeFormat(studyLocale(), options).format(day);
  }

  private trainedNote(): string {
    const t = this.trained;
    if (t === undefined || t.errorBefore === null || t.errorAfter === null || t.errorAfter >= t.errorBefore) {
      return '';
    }
    const one: intl.NumberOptions = { minimumFractionDigits: 1, maximumFractionDigits: 1 };
    const f = new intl.NumberFormat(studyLocale(), one);
    return strArgs(getContext(this), $r('app.string.study_trained'),
      [f.format(Number(t.errorBefore)), f.format(Number(t.errorAfter))]);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
