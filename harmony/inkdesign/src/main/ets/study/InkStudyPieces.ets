// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { INK_PLAIN_MENU, inkNumber, inkString } from '../InkText';
import { InkCheckedButton, InkSelectedButton, InkSelectedStack } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import { InkRect } from '../tools/InkCanvasHelpers';
import {
  InkCardMarkLook,
  InkDeckTileLook,
  InkFlashcardLook,
  InkQuizLook,
  InkReviewButtonsLook,
  InkStreakLook,
  InkStudyStatisticsLook,
  InkStudyTimerLook,
  InkTaskRowLook,
  InkWritingPadLook
} from './InkStudyLooks';

/**
 * The session's segments above a Flashcard (group 7, element 1) or a Quiz (element 7): one short
 * bar per card or question, the ones done in accent, and the count beside them ("Card 4 of 7").
 */
@Component
export struct InkSessionSegments {
  @Prop total: number = 1;
  @Prop done: number = 0;
  @Prop count: string = '';
  @Prop quiz: boolean = false;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s2 }) {
      Row({ space: 3 }) {
        ForEach(InkSessionSegments.range(this.total), (i: number) => {
          Column()
            .layoutWeight(1)
            .height(4)
            .borderRadius(Radius.full)
            .backgroundColor(i < this.done ? this.segmentDone() : this.segment())
        }, (i: number) => `${i}`)
      }
      .layoutWeight(1)
      .accessibilityLevel('no')
      Text(this.count).fontSize(TypeSize.footnote).fontColor(this.countColor())
    }
    .width('100%')
  }

  static range(n: number): number[] {
    const out: number[] = [];
    for (let i = 0; i < Math.max(0, Math.min(n, 100)); i++) {
      out.push(i);
    }
    return out;
  }

  private segment(): string {
    const c = InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
    return this.quiz ? InkQuizLook.of(c).segment : InkFlashcardLook.of(c).segment;
  }

  private segmentDone(): string {
    const c = InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
    return this.quiz ? InkQuizLook.of(c).segmentDone : InkFlashcardLook.of(c).segmentDone;
  }

  private countColor(): string {
    const c = InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
    return this.quiz ? InkQuizLook.of(c).count : InkFlashcardLook.of(c).count;
  }
}

/**
 * Flashcard (group 7, element 1): the card's face with "Question" over the front and, once turned,
 * the dashed rule and "Answer" over the back. The front and back are the screen's (`front`, `back`:
 * typed text, a picture or handwriting); `spoken` reads them. HarmonyOS ladder step: none, our own
 * Column read as a button: "Card 4 of 7. Question: What does a pendulum's period depend on?".
 */
@Component
export struct InkFlashcard {
  @Prop questionLabel: ResourceStr = '';
  @Prop answerLabel: ResourceStr = '';
  @Prop question: string = '';
  @Prop answer: string = '';
  @Prop turned: boolean = false;
  @Prop spoken: string = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTurn: () => void = () => {};

  build() {
    Column({ space: Spacing.s3 }) {
      Text(this.questionLabel).fontSize(TypeSize.caption).fontWeight(FontWeights.headline).fontColor(this.look().label)
      Text(this.question)
        .fontSize(TypeSize.headline)
        .lineHeight(LineHeight.headline)
        .fontColor(this.look().text)
      if (this.turned) {
        // The dashed rule the answer opens under.
        Column()
          .width('100%')
          .height(1)
          .border({ width: { bottom: 1 }, color: { bottom: this.look().rule }, style: { bottom: BorderStyle.Dashed } })
          .accessibilityLevel('no')
        Text(this.answerLabel).fontSize(TypeSize.caption).fontWeight(FontWeights.headline).fontColor(this.look().label)
        Text(this.answer)
          .fontSize(TypeSize.headline)
          .lineHeight(LineHeight.headline)
          .fontColor(this.look().text)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 200 })
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
    .borderRadius(24)
    .backgroundColor(this.look().face)
    .border({ width: 1, color: this.look().edge })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(this.spoken.length > 0 ? this.spoken : this.question)
    .id(this.controlId)
    .onClick(() => this.onTurn())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkFlashcardLook {
    return InkFlashcardLook.of(InkTheme.colors(this.mode()));
  }
}

/** A Flashcard type tile in Advanced (Simple, Both ways, Cloze): the chosen one has its 2 vp edge and the check. */
@Component
export struct InkCardTypeTile {
  @Prop title: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop chosen: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.chosen ? this.look().typeChosenText : this.look().typeTitle)
        Text(this.line).fontSize(TypeSize.caption).fontColor(this.chosen ? this.look().typeChosenText : this.look().typeLine)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s3)
      if (this.chosen) {
        Stack() {
          InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 12 })
        }
        .width(20)
        .height(20)
        .borderRadius(Radius.full)
        .backgroundColor(this.look().checkFill)
        .margin(6)
      }
    }
    .width('100%')
    .borderRadius(Radius.m)
    .backgroundColor(this.chosen ? this.look().typeChosenFill : this.look().typeFill)
    .border({ width: this.chosen ? 2 : 1, color: this.chosen ? this.look().typeChosenEdge : this.look().typeEdge })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .attributeModifier(new InkSelectedStack(this.chosen))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkFlashcardLook {
    return InkFlashcardLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Review buttons (group 7, element 2), one rating: its word and when the card comes back ("1 day").
 * Again, Hard and Easy are raised with a 3:1 edge; Good (`main`) has the accent fill and is the
 * default. HarmonyOS ladder step: native, a capsule Button. The screen reader says "Good, again in
 * 1 day" (`spoken`).
 */
@Component
export struct InkReviewButton {
  @Prop label: ResourceStr = '';
  @Prop interval: string = '';
  @Prop spoken: ResourceStr = '';
  @Prop main: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onRate: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Column({ space: 2 }) {
        Text(this.label).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.labelColor())
        Text(this.interval).fontSize(TypeSize.caption).fontColor(this.main && this.available ? this.look().mainLabel :
          (this.available ? this.look().interval : this.look().disabledLabel))
      }
    }
    .width('100%')
    .height(InkTheme.hitTarget(this.mode()) + Spacing.s3)
    .backgroundColor(!this.available ? this.look().disabledFill : (this.main ? this.look().mainFill : this.look().fill))
    .border(this.main && this.available ? { width: 0 } :
      { width: 1, color: this.available ? this.look().edge : this.look().disabledEdge })
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(),
      typeof this.spoken === 'string' && this.spoken.length === 0 ? this.label : this.spoken))
    .id(this.controlId)
    .onClick(() => this.onRate())
  }

  private labelColor(): string {
    if (!this.available) {
      return this.look().disabledLabel;
    }
    return this.main ? this.look().mainLabel : this.look().label;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkReviewButtonsLook {
    return InkReviewButtonsLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Study statistics (group 7, element 3): the chart's card with its title, the numbers in words, the
 * legend, and the screen's chart (`chart`, a Canvas drawn with InkStatsDraw). The screen reader
 * reads the title and summary ("Reviews a day, 212 this week, 86 % right"; `spoken`).
 */
@Component
export struct InkStatsCard {
  @Prop title: ResourceStr = '';
  @Prop summary: ResourceStr = '';
  @Prop legend: string[] = [];
  @Prop spoken: string = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam chart: () => void = this.noChart;

  @Builder
  noChart() {
  }

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.title).fontSize(TypeSize.headline).fontWeight(FontWeights.headline).fontColor(this.look().title)
      Text(this.summary).fontSize(TypeSize.footnote).fontColor(this.look().summary)
      this.chart()
      Row({ space: Spacing.s3 }) {
        ForEach(this.legend, (name: string, i: number) => {
          Row({ space: 4 }) {
            Column().width(10).height(10).borderRadius(2).backgroundColor(i === 0 ? this.look().right : this.look().again)
            Text(name).fontSize(TypeSize.caption).fontColor(this.look().legend)
          }
        }, (name: string) => name)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().cardEdge })
    .accessibilityGroup(true)
    .accessibilityText(this.spoken)
  }

  private look(): InkStudyStatisticsLook {
    return InkStudyStatisticsLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** Study statistics' charts on the screen's Canvas, every color from the element's tokens. */
export class InkStatsDraw {
  /**
   * Bars a day: `right` and `again` stacked, scaled to the largest day, today's column on its band
   * with its mark, the grid behind; with no reviews yet the bars are faded (`empty`).
   */
  static bars(ctx: CanvasRenderingContext2D, look: InkStudyStatisticsLook, plot: InkRect, right: number[],
    again: number[], today: number, k: number): void {
    const n = Math.max(1, right.length);
    let most = 0;
    for (let i = 0; i < right.length; i++) {
      most = Math.max(most, right[i] + (i < again.length ? again[i] : 0));
    }
    const step = plot.width / n;
    const w = step * 0.6;
    ctx.save();
    ctx.strokeStyle = look.grid;
    ctx.lineWidth = 1 * k;
    for (let g = 0; g <= 4; g++) {
      const y = plot.y + plot.height * g / 4;
      ctx.beginPath();
      ctx.moveTo(plot.x, y);
      ctx.lineTo(plot.x + plot.width, y);
      ctx.stroke();
    }
    if (today >= 0 && today < n) {
      ctx.fillStyle = look.todayBand;
      ctx.fillRect(plot.x + today * step, plot.y, step, plot.height);
    }
    for (let i = 0; i < right.length; i++) {
      const x = plot.x + i * step + (step - w) / 2;
      const r = most > 0 ? plot.height * right[i] / most : plot.height * 0.3;
      const a = most > 0 && i < again.length ? plot.height * again[i] / most : 0;
      ctx.fillStyle = most > 0 ? look.right : look.empty;
      ctx.fillRect(x, plot.y + plot.height - r, w, r);
      if (a > 0) {
        ctx.fillStyle = look.again;
        ctx.fillRect(x, plot.y + plot.height - r - a, w, a);
      }
    }
    if (today >= 0 && today < n) {
      ctx.fillStyle = look.todayMark;
      ctx.fillRect(plot.x + today * step, plot.y + plot.height + 2 * k, step, 3 * k);
    }
    ctx.restore();
  }

  /** The dashed target line (90 %) across the plot at share `target` (0 to 1), with its label. */
  static target(ctx: CanvasRenderingContext2D, look: InkStudyStatisticsLook, plot: InkRect, target: number,
    label: string, k: number): void {
    const y = plot.y + plot.height * (1 - target);
    ctx.save();
    ctx.strokeStyle = look.target;
    ctx.lineWidth = 1.5 * k;
    ctx.setLineDash([5 * k, 4 * k]);
    ctx.beginPath();
    ctx.moveTo(plot.x, y);
    ctx.lineTo(plot.x + plot.width, y);
    ctx.stroke();
    ctx.setLineDash([]);
    ctx.font = `${Math.round(11 * k)}px sans-serif`;
    ctx.fillStyle = look.axisLabel;
    ctx.fillText(label, plot.x + 4 * k, y - 4 * k);
    ctx.restore();
  }
}

/**
 * Streak (group 7, element 4): the days in a row, the week's marks (a filled mark with a check for
 * a day studied, an empty one at 3:1 otherwise, the ring around today) with their letters, and the
 * note under them. Read as one: "12 days in a row. Friday, today, studied. Goal met" (`spoken`).
 */
@Component
export struct InkStreak {
  @Prop count: string = '';
  @Prop days: boolean[] = [];
  @Prop letters: string[] = [];
  @Prop today: number = -1;
  @Prop note: ResourceStr = '';
  @Prop spoken: string = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.count).fontSize(TypeSize.title).fontWeight(FontWeights.title).fontColor(this.look().count)
      Row() {
        ForEach(this.days, (studied: boolean, i: number) => {
          Column({ space: 4 }) {
            Stack() {
              if (studied) {
                InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 14 })
              }
            }
            .width(28)
            .height(28)
            .borderRadius(Radius.full)
            .backgroundColor(studied ? this.look().dayFill : '#00000000')
            .border({ width: studied ? 0 : 1.5, color: this.look().dayEdge })
            .outline(i === this.today ? { width: 2, color: this.look().todayRing, radius: 18 } : { width: 0 })
            Text(i < this.letters.length ? this.letters[i] : '')
              .fontSize(TypeSize.caption)
              .fontWeight(i === this.today ? FontWeights.headline : FontWeights.caption)
              .fontColor(i === this.today ? this.look().todayLetter : this.look().dayLetter)
          }
          .layoutWeight(1)
        }, (studied: boolean, i: number) => `${i}:${studied}`)
      }
      .width('100%')
      Text(this.note).fontSize(TypeSize.footnote).fontColor(this.look().note)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .accessibilityGroup(true)
    .accessibilityText(this.spoken)
  }

  private look(): InkStreakLook {
    return InkStreakLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** The streak's short form in Study's header: a sunken pill with the count. */
@Component
export struct InkStreakPill {
  @Prop text: string = '';
  @Prop spoken: string = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Text(this.text)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(this.look().pillText)
      .padding({ left: Spacing.s3, right: Spacing.s3, top: 4, bottom: 4 })
      .borderRadius(Radius.full)
      .backgroundColor(this.look().pillFill)
      .accessibilityText(this.spoken.length > 0 ? this.spoken : this.text)
  }

  private look(): InkStreakLook {
    return InkStreakLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** The time in tabular figures, "18:04", in the app's language. Pure, for the tests. */
export class InkTimerText {
  static of(seconds: number): string {
    const s = Math.max(0, Math.floor(seconds));
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    const rest = s % 60;
    return h > 0 ? `${InkTimerText.two(h)}:${InkTimerText.two(m)}:${InkTimerText.two(rest)}` :
      `${InkTimerText.two(m)}:${InkTimerText.two(rest)}`;
  }

  /** Two digits in the app's language; plain digits where the language has no number format. */
  private static two(n: number): string {
    return inkNumber(n, { minimumIntegerDigits: 2, useGrouping: false });
  }
}

/**
 * Study timer (group 7, element 5): the ring of the time left (it empties clockwise; the break
 * color during a break), the time and what runs ("Focus · Block 2 of 4"). HarmonyOS ladder step:
 * native, ArkUI Progress (Ring) in our colors. The screen reader says "Study timer, 18 minutes
 * left, block 2 of 4" (`spoken`); the screen announces a break once.
 */
@Component
export struct InkStudyTimer {
  @Prop seconds: number = 0;
  @Prop total: number = 1500;
  @Prop label: ResourceStr = '';
  @Prop breakTime: boolean = false;
  @Prop spoken: string = '';
  @Prop ringSize: number = 200;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Stack() {
      Progress({ value: Math.max(0, this.seconds), total: Math.max(1, this.total), type: ProgressType.Ring })
        .width(this.ringSize)
        .height(this.ringSize)
        .color(this.breakTime ? this.look().breakColor : this.look().progress)
        .backgroundColor(this.look().track)
        .style({ strokeWidth: 10 })
        .accessibilityLevel('no')
      Column({ space: 4 }) {
        Text(InkTimerText.of(this.seconds))
          .fontSize(TypeSize.largeTitle)
          .fontWeight(FontWeights.title)
          .fontFeature('"tnum" on')
          .fontColor(this.look().time)
        Text(this.label).fontSize(TypeSize.footnote).fontColor(this.look().label)
      }
    }
    .accessibilityGroup(true)
    .accessibilityText(this.spoken)
  }

  private look(): InkStudyTimerLook {
    return InkStudyTimerLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** A Study timer preset chip (25 / 5, 50 / 10, Stopwatch): the chosen one has a check and its 1.5 vp accent edge. */
@Component
export struct InkTimerPreset {
  @Prop label: ResourceStr = '';
  @Prop chosen: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: 4 }) {
        if (this.chosen) {
          InkIcon({ path: InkGlyphs.check, color: this.look().chosenText, iconSize: 14 })
        }
        Text(this.label).fontSize(TypeSize.footnote).fontColor(this.chosen ? this.look().chosenText : this.look().chipText)
      }
      .padding({ left: Spacing.s3, right: Spacing.s3 })
    }
    .height(36)
    .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
    .backgroundColor(this.chosen ? this.look().chosenFill : '#00000000')
    .border({ width: this.chosen ? 1.5 : 1, color: this.chosen ? this.look().chosenEdge : this.look().chipEdge })
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedButton(this.chosen))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkStudyTimerLook {
    return InkStudyTimerLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Deck tile (group 7, element 6): the deck as a raised card with two behind it, its name in the
 * reading face, its size, and new, learning and due as numbers with words. `add` makes it the New
 * deck tile. The screen binds the deck's menu. The screen reader says "Physics, 48 cards, 12 new,
 * 5 learning, 17 due" (`spoken`).
 */
@Component
export struct InkDeckTile {
  @Prop name: ResourceStr = '';
  @Prop sizeText: string = '';
  @Prop newCount: string = '';
  @Prop learning: string = '';
  @Prop due: string = '';
  @Prop spoken: ResourceStr = '';
  @Prop titleFont: string = '';
  @Prop add: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (!this.add) {
        Column().width('92%').height('100%').margin({ start: LengthMetrics.vp(8), top: LengthMetrics.vp(8) }).borderRadius(Radius.m)
          .backgroundColor(this.look().cardBack).border({ width: 1, color: this.look().edge })
        Column().width('96%').height('100%').margin({ start: LengthMetrics.vp(4), top: LengthMetrics.vp(4) }).borderRadius(Radius.m)
          .backgroundColor(this.look().cardBack).border({ width: 1, color: this.look().edge })
      }
      Column({ space: Spacing.s1 }) {
        if (this.add) {
          InkIcon({ path: InkGlyphs.plus, color: this.available ? this.look().add : this.look().disabled })
          Text(this.name).fontSize(TypeSize.subhead).fontColor(this.available ? this.look().add : this.look().disabled)
        } else {
          Text(this.name)
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontFamily(this.titleFont.length > 0 ? this.titleFont : 'HarmonyOS Sans')
            .fontColor(this.look().nameColor)
            .maxLines(2)
          Text(this.sizeText).fontSize(TypeSize.caption).fontColor(this.look().meta)
          Blank()
          Row({ space: Spacing.s2 }) {
            Text(this.newCount).fontSize(TypeSize.footnote).fontWeight(FontWeights.headline).fontColor(this.look().newColor)
            Text(this.learning).fontSize(TypeSize.footnote).fontWeight(FontWeights.headline).fontColor(this.look().learning)
            Text(this.due).fontSize(TypeSize.footnote).fontWeight(FontWeights.headline).fontColor(this.look().due)
          }
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(this.add ? HorizontalAlign.Center : HorizontalAlign.Start)
      .justifyContent(this.add ? FlexAlign.Center : FlexAlign.Start)
      .padding(Spacing.s3)
      .borderRadius(Radius.m)
      .backgroundColor(this.add ? '#00000000' : this.look().card)
      .border(this.add ? { width: 1.5, color: this.available ? this.look().addEdge : this.look().disabled,
        style: BorderStyle.Dashed } : { width: 1, color: this.look().edge })
    }
    .width(160)
    .height(120)
    .padding({ end: LengthMetrics.vp(8), bottom: LengthMetrics.vp(8) })
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(),
      typeof this.spoken === 'string' && this.spoken.length === 0 ? this.name : this.spoken))
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkDeckTileLook {
    return InkDeckTileLook.of(InkTheme.colors(this.mode()));
  }
}

/** Where a Quiz option stands after answering. */
export enum InkQuizState {
  OPEN = 'open',
  RIGHT = 'right',
  WRONG = 'wrong',
  DIMMED = 'dimmed'
}

/** A Quiz option's colors in its state. Pure, for the tests. */
export class InkQuizOptionLook {
  fill: string = '';
  edge: string = '';
  edgeWidth: number = 1;
  text: string = '';
  mark: string = '';

  static of(look: InkQuizLook, state: InkQuizState): InkQuizOptionLook {
    const o = new InkQuizOptionLook();
    o.text = look.optionText;
    if (state === InkQuizState.RIGHT) {
      o.fill = look.rightFill;
      o.edge = look.rightEdge;
      o.edgeWidth = 2;
      o.mark = look.rightMark;
    } else if (state === InkQuizState.WRONG) {
      o.fill = look.wrongFill;
      o.edge = look.wrongEdge;
      o.edgeWidth = 2;
      o.mark = look.wrongMark;
    } else if (state === InkQuizState.DIMMED) {
      o.fill = look.optionFill;
      o.edge = look.disabled;
      o.text = look.disabled;
    } else {
      o.fill = look.optionFill;
      o.edge = look.optionEdge;
    }
    return o;
  }
}

/**
 * Quiz (group 7, element 7), one answer option: its letter and words on a raised row with its 3:1
 * edge; after answering the right one has its 2 vp success edge and a check, a wrong choice its 2 vp
 * danger edge and a cross, the others dimmed. The screen reader says "B, The mass of the bob" and,
 * after answering, `spoken` ("Wrong. Right answer: …").
 */
@Component
export struct InkQuizOption {
  @Prop letter: string = '';
  @Prop text: ResourceStr = '';
  @Prop state: InkQuizState = InkQuizState.OPEN;
  @Prop spoken: string = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: Spacing.s3 }) {
        Text(this.letter).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().optionKey)
        Text(this.text).fontSize(TypeSize.body).fontColor(this.option().text).layoutWeight(1)
        if (this.state === InkQuizState.RIGHT || this.state === InkQuizState.WRONG) {
          InkIcon({ path: this.state === InkQuizState.RIGHT ? InkGlyphs.check : InkGlyphs.close,
            color: this.option().mark, iconSize: 20 })
        }
      }
      .width('100%')
      .padding({ left: Spacing.s3, right: Spacing.s3 })
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) + Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(this.option().fill)
    .border({ width: this.option().edgeWidth, color: this.option().edge })
    .enabled(this.state === InkQuizState.OPEN)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(this.spoken.length > 0 ? this.spoken :
      `${this.letter}, ${inkString(this.getUIContext().getHostContext(), this.text)}`)
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private option(): InkQuizOptionLook {
    return InkQuizOptionLook.of(this.look(), this.state);
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkQuizLook {
    return InkQuizLook.of(InkTheme.colors(this.mode()));
  }
}

/** The Quiz results' ring: the share right on its sunken track, and "7 of 10 right" in it. */
@Component
export struct InkQuizScore {
  @Prop right: number = 0;
  @Prop total: number = 1;
  @Prop text: string = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Stack() {
      Progress({ value: this.right, total: Math.max(1, this.total), type: ProgressType.Ring })
        .width(140)
        .height(140)
        .color(this.look().scoreRing)
        .backgroundColor(this.look().scoreTrack)
        .style({ strokeWidth: 10 })
        .accessibilityLevel('no')
      Text(this.text)
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().scoreText)
        .textAlign(TextAlign.Center)
        .width(110)
    }
    .accessibilityGroup(true)
    .accessibilityText(this.text)
  }

  private look(): InkQuizLook {
    return InkQuizLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Quiz (group 7, element 7), the typed answer: a sunken field in the reading face at title size. The
 * screen gives the face, the text direction (the answer's first strong letter, else the app's
 * language) and its edit menu; Done checks the answer (`onDone`).
 */
@Component
export struct InkQuizAnswerField {
  @Prop value: string = '';
  @Prop placeholder: ResourceStr = '';
  @Prop fontFamily: string = 'Inkstead Text';
  @Prop rtl: boolean = false;
  @Prop available: boolean = true;
  @Prop focusFirst: boolean = false;
  @Prop theme: string = '';
  /** The id of the field inside, for tests (a custom component's own id is not the control's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  editMenu: EditMenuOptions = INK_PLAIN_MENU;
  onValue: (value: string) => void = () => {};
  onDone: () => void = () => {};

  build() {
    TextInput({ text: this.value, placeholder: this.placeholder })
      .editMenuOptions(this.editMenu)
      .width('100%')
      .height(56)
      .fontSize(TypeSize.title)
      .fontFamily(this.fontFamily)
      .fontColor(this.colors().onSurface)
      .backgroundColor(this.colors().surfaceSunken)
      .borderRadius(Radius.m)
      .direction(this.rtl ? Direction.Rtl : Direction.Ltr)
      .enabled(this.available)
      .enterKeyType(EnterKeyType.Done)
      .onChange((v: string) => this.onValue(v))
      .onSubmit(() => this.onDone())
      .defaultFocus(this.focusFirst)
      .id(this.controlId)
  }

  private colors(): ThemeColors {
    return InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
  }
}

/**
 * Card mark (group 7, element 8): the 26 vp rounded square with the card glyph in the page's margin
 * at a line that made a card; the 2 vp ring while its popover is open. `untinted` on a tinted page.
 * HarmonyOS ladder step: none, a mark the canvas overlay places, read as "Flashcard, Physics, due
 * tomorrow" (`spoken`).
 */
@Component
export struct InkCardMark {
  @Prop spoken: ResourceStr = '';
  @Prop open: boolean = false;
  @Prop untinted: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Stack() {
        Path()
          .commands('M 4 6 L 18 6 L 18 18 L 4 18 Z M 7 3 L 21 3 L 21 15')
          .stroke(this.untinted ? this.look().iconUntinted : this.look().icon)
          .strokeWidth(1.5)
          .fill('#00000000')
          .width(16)
          .height(16)
      }
      .width(26)
      .height(26)
      .borderRadius(Radius.s)
      .backgroundColor(this.untinted ? this.look().fillUntinted : this.look().fill)
      .outline(this.open ? { width: 2, color: this.untinted ? this.look().ringUntinted : this.look().ring,
        radius: Radius.s + 2 } : { width: 0 })
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.spoken))
    .attributeModifier(new InkSelectedButton(this.open))
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkCardMarkLook {
    return InkCardMarkLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Writing pad (group 7, element 9): the paper in a tinted page's color with its 3:1 edge and ruled
 * lines, the screen's ink surface (`pad`), the placeholder until the first stroke, the title with
 * "Not saved", and Clear (off while empty). HarmonyOS ladder step: none, around the screen's ink
 * canvas. The screen reader says "Scratch area, not saved".
 */
@Component
export struct InkWritingPad {
  @Prop title: ResourceStr = '';
  @Prop notSaved: ResourceStr = '';
  @Prop placeholder: ResourceStr = '';
  @Prop clearLabel: ResourceStr = '';
  @Prop empty: boolean = true;
  @Prop padHeight: number = 160;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam pad: () => void = this.noPad;
  onClear: () => void = () => {};

  @Builder
  noPad() {
  }

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        Text(this.title).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().title)
        Text(this.notSaved).fontSize(TypeSize.caption).fontColor(this.look().note).layoutWeight(1)
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(this.clearLabel).fontSize(TypeSize.footnote).fontColor(this.empty ? this.look().disabled : this.look().clear)
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .enabled(!this.empty)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}Clear`)
        .onClick(() => this.onClear())
      }
      .width('100%')
      .accessibilityGroup(false)
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          ForEach([1, 2, 3], (i: number) => {
            Column().width('100%').height(1).backgroundColor(this.look().line).margin({ top: this.padHeight / 4 - 1 })
          }, (i: number) => `${i}`)
        }
        .width('100%')
        .height('100%')
        .accessibilityLevel('no')
        if (this.empty) {
          Text(this.placeholder).fontSize(TypeSize.body).fontColor(this.look().placeholder).padding(Spacing.s3)
            .accessibilityLevel('no')
        }
        this.pad()
      }
      .width('100%')
      .height(this.padHeight)
      .clip(true)
      .borderRadius(Radius.m)
      .backgroundColor(this.look().paper)
      .border({ width: 1, color: this.look().edge })
      .accessibilityText(`${inkString(this.getUIContext().getHostContext(), this.title)}, ${inkString(
        this.getUIContext().getHostContext(), this.notSaved)}`)
    }
    .width('100%')
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkWritingPadLook {
    return InkWritingPadLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Task row (group 7, element 10): the round box (its edge at 3:1; filled with the check when done:
 * the mark), the task's words (wrapping, struck through when done), and under them the date (an
 * overdue date with its warning icon), the priority and tags. HarmonyOS ladder step: own-style, a
 * row in the screen's List; the box is a 48 vp target read as "Hand in the lab report, Friday 21
 * November, priority A, checkbox, not checked" (`spoken`).
 */
@Component
export struct InkTaskRow {
  @Prop title: ResourceStr = '';
  @Prop done: boolean = false;
  @Prop date: string = '';
  @Prop overdue: boolean = false;
  @Prop priority: string = '';
  @Prop tags: string = '';
  @Prop spoken: string = '';
  @Prop divider: boolean = true;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: () => void = () => {};
  onOpen: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack() {
            if (this.done) {
              InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 14 })
            }
          }
          .width(22)
          .height(22)
          .borderRadius(Radius.full)
          .backgroundColor(this.done ? (this.available ? this.look().boxOn : this.look().disabled) : '#00000000')
          .border({ width: this.done ? 0 : 1.5, color: this.available ? this.look().boxEdge : this.look().disabled })
        }
        .width(InkTheme.hitTarget(this.mode()))
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .enabled(this.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(this.spoken.length > 0 ? this.spoken :
          inkString(this.getUIContext().getHostContext(), this.title))
        .attributeModifier(new InkCheckedButton(this.done))
        .id(this.controlId)
        .onClick(() => this.onToggle())
        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(TypeSize.body)
            .lineHeight(LineHeight.body)
            .fontColor(this.done ? this.look().titleDone : this.look().title)
            .decoration({ type: this.done ? TextDecorationType.LineThrough : TextDecorationType.None })
          if (this.date.length > 0 || this.priority.length > 0 || this.tags.length > 0) {
            Row({ space: Spacing.s2 }) {
              if (this.overdue) {
                InkIcon({ path: InkGlyphs.warning, color: this.look().overdue, iconSize: 14 })
              }
              if (this.date.length > 0) {
                Text(this.date).fontSize(TypeSize.caption).fontColor(this.overdue ? this.look().overdue : this.look().meta)
              }
              if (this.priority.length > 0) {
                Text(this.priority).fontSize(TypeSize.caption).fontWeight(FontWeights.headline)
                  .fontColor(this.look().priority)
              }
              if (this.tags.length > 0) {
                Text(this.tags).fontSize(TypeSize.caption).fontColor(this.look().tag)
              }
            }
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .padding({ top: Spacing.s3, bottom: Spacing.s3 })
        .accessibilityLevel('no')
        .onClick(() => this.onOpen())
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      if (this.divider) {
        Divider().color(this.look().divider).margin({ start: LengthMetrics.vp(InkTheme.hitTarget(this.mode())) })
      }
    }
    .width('100%')
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkTaskRowLook {
    return InkTaskRowLook.of(InkTheme.colors(this.mode()));
  }
}
