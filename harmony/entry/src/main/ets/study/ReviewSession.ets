// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { RatingPreview, StudyCard } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { Announcer } from '../common/Accessibility';
import { ReadingFont } from '../design/ReadingFont';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { DeviceStore } from '../knowledge/DeviceStore';
import { CardSide, OcclusionPicture } from './CardSide';
import { FOCUS_KEY, FocusMode } from './FocusMode';
import { ReviewModel } from './ReviewModel';
import { ScratchModel, ScratchPad } from './ScratchPad';
import { deckTitle, StudyColors, withAlpha } from './StudyFormat';
import { Figure, RatingBar, ratingName, StreakChip, WeekCard } from './StudyPieces';
import { parseCardSource, SourcePanel } from './SourcePanel';
import { Breakpoints } from '../common/Breakpoints';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { agoText, intervalText, plural, str, strArgs, whenDue } from './StudyText';
import { inkMenu } from '../design/SheetStyle';
import { InkMotion, InkSmall } from '../design/Motion';

const SHOW_SCRATCH = 'study.showScratch';
const SHOW_INTERVALS = 'study.showIntervals';

function kindName(card: StudyCard): Resource {
  switch (card.form) {
    case 'cloze':
      return $r('app.string.study_cloze');
    case 'occlusion':
      return $r('app.string.study_tape');
    case 'inline-both':
    case 'multi-both':
      return $r('app.string.study_both_ways');
    default:
      return card.front.indexOf('![[') >= 0 ? $r('app.string.study_handwriting') : $r('app.string.study_basic');
  }
}

/**
 * A review session over the whole window (LRN-05, flow 6 "Review" A1): the card with its
 * question, a scratch area to write the answer first, the turn, and the rating buttons with the
 * time until the card comes back. With a keyboard, Space turns, 1 to 4 rate, U undoes, E opens
 * the card in its note and S suspends. After the last card a summary shows the session and the
 * streak.
 */
@Component
export struct ReviewSession {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** Settings › Study › Show streak (flow 8). */
  @StorageProp('inkstead.showStreak') showStreak: boolean = true;
  @ObjectLink model: ReviewModel;
  @StorageProp(FOCUS_KEY) focus: boolean = false;
  @State scratch: ScratchModel = new ScratchModel();
  @State showScratch: boolean = true;
  @State showIntervals: boolean = true;
  // Review A3: the card's page beside it, for a card made from handwriting on a tablet.
  @State sourceOpen: boolean = false;
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.SM;
  onClose: () => void = () => {
  };
  onOpen: (path: string, line: number) => void = () => {
  };
  /** "Review the cards you missed": a practice round over them. */
  onMissed: (cards: StudyCard[]) => void = () => {
  };

  aboutToAppear(): void {
    const ctx = getContext(this);
    this.showScratch = DeviceStore.get(ctx, SHOW_SCRATCH, '1') === '1';
    this.showIntervals = DeviceStore.get(ctx, SHOW_INTERVALS, '1') === '1';
  }

  build() {
    Column() {
      this.topBar()
      Progress({ value: this.model.done, total: Math.max(1, this.model.total), type: ProgressType.Linear })
        .width('100%')
        .height(3)
        .color(this.c().accent)
        .backgroundColor(this.c().surfaceSunken)
        .style({ strokeWidth: 3 })
      if (this.model.finished) {
        this.summaryView()
      } else if (this.model.card !== undefined) {
        Row() {
          Scroll() {
            Column({ space: Spacing.s4 }) {
              this.cardView(this.model.card as StudyCard)
              if (this.showScratch && !this.model.flipped) {
                this.scratchArea()
              }
              this.ratingRow()
            }
            .width('100%')
            .constraintSize({ maxWidth: 720 })
            .padding(Spacing.s6)
          }
          .layoutWeight(1)
          .height('100%')
          .align(Alignment.Top)

          if (this.sourceOpen && this.hasSource()) {
            Divider().vertical(true).color(this.c().outline)
            SourcePanel({
              card: this.model.card as StudyCard,
              onOpen: () => {
                const src = parseCardSource((this.model.card as StudyCard).source);
                if (src !== undefined) {
                  this.onOpen(src.notebook, 0);
                }
              },
              onClose: () => {
                this.sourceOpen = false;
              }
            })
              .layoutWeight(0.8)
              .height('100%')
          }
        }
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .padding({ top: 24 })
    .focusable(true)
    .defaultFocus(true)
    .onKeyEvent((e: KeyEvent) => this.onKey(e))
    .bindPopup(this.model.failed.length > 0, {
      message: `${str(getContext(this), $r('app.string.study_rating_failed'))}: ${this.model.failed}`,
      onStateChange: (s) => {
        if (!s.isVisible) {
          this.model.failed = '';
        }
      }
    })
    .id('studySession')
  }

  @Builder
  topBar() {
    Row({ space: Spacing.s1 }) {
      this.iconButton(IconPaths.close, $r('app.string.study_close'), true, 'studyClose', () => this.onClose())
      Column() {
        Text($r('app.string.study')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
        Text(this.model.request.title)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: Spacing.s1 })

      Text($r('app.string.study_of', Math.min(this.model.done + 1, Math.max(1, this.model.total)),
        Math.max(1, this.model.total)))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: Spacing.s2, right: Spacing.s2 })
      // Source and Focus sit in the bar with their names, as in the prototype.
      if (this.hasSource()) {
        Button({ type: ButtonType.Normal }) {
          Row({ space: 6 }) {
            InkIcon({
              path: IconPaths.link,
              color: this.sourceOpen ? this.c().onAccentContainer : this.c().onSurface,
              iconSize: 16
            })
            Text($r('app.string.study_source'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.sourceOpen ? this.c().onAccentContainer : this.c().onSurface)
          }
        }
        .height(Size.hitTarget)
        .padding({ left: Spacing.s3, right: Spacing.s3 })
        .borderRadius(Radius.m)
        .backgroundColor(this.sourceOpen ? this.c().accentContainer : Color.Transparent)
        .accessibilitySelected(this.sourceOpen)
        .onClick(() => {
          this.sourceOpen = !this.sourceOpen;
        })
        .id('studySourceButton')
      }
      Button($r('app.string.timer_focus'), { type: ButtonType.Normal })
        .height(Size.hitTarget)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .backgroundColor(Color.Transparent)
        .onClick(() => FocusMode.toggle())
        .id('studyFocusBar')
      this.iconButton(IconPaths.undo, $r('app.string.study_undo'), this.model.done > 0 && !this.model.request.practice,
        'studyUndo', () => this.model.undo())
      this.iconButton(IconPaths.rename, $r('app.string.study_edit_card'), this.model.card !== undefined, 'studyEdit',
        () => this.open())
      Button({ type: ButtonType.Circle }) {
        InkIcon({ path: IconPaths.more, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .enabled(this.model.card !== undefined)
      .accessibilityText($r('app.string.study_more'))
      .bindMenu(this.moreMenu(), inkMenu())
      .id('studyMore')
    }
    .width('100%')
    .height(60)
    .padding({ left: Spacing.s3, right: Spacing.s3 })
  }

  @Builder
  moreMenu() {
    Menu() {
      if (!this.model.request.practice) {
        MenuItem({ content: $r('app.string.study_bury') }).onClick(() => this.model.bury())
        MenuItem({ content: $r('app.string.study_suspend') })
          .onClick(() => this.model.suspendCard())
          .id('studySuspend')
      }
      MenuItem({ content: $r('app.string.study_open_source') }).onClick(() => this.open())
      if (this.model.card !== undefined && this.model.card.source !== null) {
        MenuItem({ content: $r('app.string.study_update_source') })
          .onClick(() => this.model.updateFromSource())
          .id('studyUpdateSource')
      }
      MenuItem({ content: this.focus ? $r('app.string.focus_leave') : $r('app.string.focus_mode') })
        .onClick(() => FocusMode.toggle())
        .id('studyFocus')
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.study_show_scratch') })
          .selectIcon(true)
          .selected(this.showScratch)
          .onClick(() => {
            this.showScratch = !this.showScratch;
            DeviceStore.put(getContext(this), SHOW_SCRATCH, this.showScratch ? '1' : '0');
          })
        MenuItem({ content: $r('app.string.study_show_intervals') })
          .selectIcon(true)
          .selected(this.showIntervals)
          .onClick(() => {
            this.showIntervals = !this.showIntervals;
            DeviceStore.put(getContext(this), SHOW_INTERVALS, this.showIntervals ? '1' : '0');
          })
      }
    }
  }

  @Builder
  iconButton(icon: string, label: Resource, enabled: boolean, id: string, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      InkIcon({ path: icon, color: enabled ? this.c().onSurface : this.c().outlineStrong })
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .backgroundColor(Color.Transparent)
    .enabled(enabled)
    .accessibilityText(label)
    .onClick(action)
    .id(id)
  }

  /**
   * The card itself: the question, then the answer below a rule once turned. The answer fades in
   * below the question, as on the iPad and Android; the card doesn't turn over (design/motion.md:
   * no rotation or 3D).
   */
  @Builder
  cardView(card: StudyCard) {
    Column({ space: Spacing.s4 }) {
      Row({ space: Spacing.s2 }) {
        Text(deckTitle(card.deck).split(' / ').join(' · ').toLocaleUpperCase())
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.headline)
          .letterSpacing(0.6)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        Text(`· ${str(getContext(this), kindName(card))}`)
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
        Blank()
        // Review A1: the star in the card's corner; filled in amber when the card has it.
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({
            path: IconPaths.star,
            iconSize: 20,
            color: this.model.starred() ? this.c().warning : this.c().onSurfaceMuted,
            fillColor: this.model.starred() ? this.c().warning : ''
          })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.study_star'))
        .accessibilityDescription(this.model.starred() ? str(getContext(this), $r('app.string.study_starred')) : '')
        .accessibilitySelected(this.model.starred())
        .onClick(() => {
          const on = this.model.toggleStar();
          if (on !== undefined) {
            Announcer.say(str(getContext(this), on ? $r('app.string.study_star_on') : $r('app.string.study_star_off')));
          }
        })
        .id('studyStar')
      }
      .width('100%')

      if (card.form === 'occlusion') {
        Text($r('app.string.study_occlusion_question'))
          .fontSize(TypeSize.title)
          .fontFamily(ReadingFont.SEMIBOLD)
          .fontColor(this.c().onSurface)
          .width('100%')
        OcclusionPicture({ card: card, revealed: this.model.flipped })
        // Tape A3: the answer as a chip once turned, and which cover is asked.
        Row({ space: Spacing.s3 }) {
          if (this.model.flipped) {
            Row({ space: 4 }) {
              InkIcon({ path: KIcons.check, color: this.c().onAccentContainer, iconSize: 14 })
              Text(card.back.length > 0 ? card.back : str(getContext(this), $r('app.string.study_no_label')))
                .fontSize(TypeSize.body)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onAccentContainer)
            }
            .padding({ left: Spacing.s2, right: Spacing.s2, top: 4, bottom: 4 })
            .backgroundColor(this.c().accentContainer)
            .borderRadius(Radius.s)
            .id('studyAnswer')
            .transition(InkMotion.fade(Motion.disclosure))
          }
          if (this.shapeIndex(card) > 0) {
            Text(strArgs(getContext(this), card.mode === 'hide-all-guess-one' ?
              $r('app.string.study_shape_others_stay') : $r('app.string.study_shape_of'),
              [this.shapeIndex(card), card.masks.length]))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        .width('100%')
      } else {
        // Clear of the button in the corner, as in the prototype; a right-to-left question (an
        // Arabic word) keeps the whole width.
        Column() {
          CardSide({
            markdown: this.model.flipped && card.form === 'cloze' ? card.back : card.front,
            notePath: card.path,
            cloze: card.form === 'cloze',
            revision: this.model.imageRevision
          })
        }
        .width('100%')
        .padding({ right: startsRightToLeft(card.front) ? 0 : 70 })
        if (this.model.flipped && card.form !== 'cloze') {
          Row({ space: Spacing.s2 }) {
            Text($r('app.string.study_answer_label'))
              .fontSize(TypeSize.caption)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().accent)
            Divider().layoutWeight(1).color(this.c().outline)
          }
          .width('100%')

          Column() {
            CardSide({ markdown: card.back, notePath: card.path, prominent: false, revision: this.model.imageRevision })
          }
          .width('100%')
          .id('studyAnswer')
          .transition(InkMotion.fade(Motion.disclosure))
        }
      }
      Blank()
      Row({ space: Spacing.s3 }) {
        if (card.source !== null) {
          Text($r('app.string.study_from_handwriting')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
        }
        if (this.model.state !== undefined && this.model.state.ratings > 0 && this.model.state.lastMs !== null) {
          Text(this.seenText())
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
        Blank()
        if (!this.model.flipped) {
          Text($r('app.string.study_tap_to_turn'))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ minHeight: 320 })
    .padding(edges(26, 26, Spacing.s4, 22))
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: 22 })
    .shadow({ radius: 22, color: '#14102022', offsetY: 18 })
    .onClick(() => this.flip())
    .accessibilityText($r('app.string.study_turn'))
    .id('studyCard')
  }

  /** The asked cover's number among the card's covers (from 1), or 0. */
  private shapeIndex(card: StudyCard): number {
    const ids = card.masks.map((m) => m.id).sort((a: number, b: number) => a - b);
    return ids.indexOf(card.asked) + 1;
  }

  private seenText(): string {
    const s = this.model.state;
    if (s === undefined || s.lastMs === null) {
      return '';
    }
    const ctx = getContext(this);
    return `${plural(ctx, $r('app.plural.study_seen'), s.ratings)} · ${strArgs(ctx, $r('app.string.study_last'),
      [agoText(s.lastMs)])}`;
  }

  @Builder
  scratchArea() {
    // Lined paper with its label and Clear on top of the lines and a hint in the middle until
    // something is written.
    Stack({ alignContent: Alignment.Top }) {
      ScratchPad({ model: this.scratch })
      if (this.scratch.revision >= 0 && this.scratch.isEmpty()) {
        Text($r('app.string.study_scratch_hint'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .textAlign(TextAlign.Center)
          .padding({ left: Spacing.s4, right: Spacing.s4 })
          .position({ x: 0, y: 84 })
          .width('100%')
          .hitTestBehavior(HitTestMode.Transparent)
      }
      Row() {
        Text($r('app.string.study_scratch'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .hitTestBehavior(HitTestMode.Transparent)
        Button($r('app.string.study_clear'), { type: ButtonType.Normal })
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .onClick(() => this.scratch.clear())
      }
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s1 })
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1.5, color: this.c().outline, radius: 18 })
    .clip(true)
  }

  @Builder
  ratingRow() {
    if (!this.model.flipped && !this.model.request.practice) {
      Button($r('app.string.study_show_answer'), { type: ButtonType.Normal })
        .height(58)
        .padding(edges(44, 44, 0, 0))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onAccent)
        .backgroundColor(this.c().accent)
        .borderRadius(Radius.l)
        .onClick(() => this.flip())
        .id('studyFlip')
    } else {
      Row({ space: 10 }) {
        ForEach(this.model.ratings(), (r: number) => {
          this.ratingButton(r)
        }, (r: number) => `${r}:${this.model.done}`)
      }
      .width('100%')
    }
  }

  @Builder
  ratingButton(rating: number) {
    Column() {
      Text(ratingName(rating, this.model.twoButtons()))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(StudyColors.rating(rating))
      if (this.intervalOf(rating).length > 0) {
        Text(this.intervalOf(rating))
          .fontSize(TypeSize.caption)
          .fontColor(withAlpha(StudyColors.rating(rating), 0.8))
      }
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: this.model.twoButtons() ? 64 : 60 })
    .justifyContent(FlexAlign.Center)
    .padding({ top: Spacing.s2, bottom: Spacing.s2 })
    .backgroundColor(withAlpha(StudyColors.rating(rating), 0.14))
    .border({ width: 1, color: withAlpha(StudyColors.rating(rating), 0.45), radius: this.model.twoButtons() ? 18 : Radius.l })
    .onClick(() => this.rate(rating))
    .accessibilityGroup(true)
    .id(`studyRate${rating}`)
  }

  private intervalOf(rating: number): string {
    if (!this.showIntervals) {
      return '';
    }
    const p = this.model.previews.find((x: RatingPreview) => x.rating === rating);
    return p === undefined ? '' : intervalText(getContext(this), p.intervalMs);
  }

  /**
   * After the last card (flow 6 "Stats" A2): over the dimmed session, the streak, the title and
   * when the next card comes back, the cards, time, right and new cards learned, the ratings, the
   * week, and the way on: more new cards, Done, or the cards answered Again once more.
   */
  @Builder
  summaryView() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        if (this.model.streak > 0 && this.showStreak) {
          Row({ space: Spacing.s2 }) {
            // The day's mark lands after the last card (design/motion.md, "Study streak").
            StreakChip({ days: this.model.streak })
              .transition(InkSmall.lands(Motion.streak))
            Text($r('app.string.study_one_more_day')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
          }
        }
        Column({ space: Spacing.s1 }) {
          Text($r('app.string.study_done_today', this.shortTitle()))
            .fontSize(TypeSize.title)
            .fontFamily(ReadingFont.SEMIBOLD)
            .fontColor(this.c().onSurface)
            .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
          if (this.model.nextDueMs !== null) {
            Text($r('app.string.study_next_back', whenDue(getContext(this), this.model.nextDueMs)))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        .alignItems(HorizontalAlign.Start)
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s6), cross: LengthMetrics.vp(Spacing.s2) } }) {
          Figure({ heading: $r('app.string.study_cards_label'), value: `${this.model.summary.cards}` })
          Figure({
            heading: $r('app.string.study_time'),
            value: strArgs(getContext(this), $r('app.string.study_min'),
              [Math.max(1, Math.round(this.model.summary.ms / 60000))])
          })
          Figure({ heading: $r('app.string.study_right'), value: `${this.model.summary.rightPercent} %` })
          if (!this.model.request.practice) {
            Figure({ heading: $r('app.string.study_new_learned'), value: `+${this.model.tally.newLearned}` })
          }
        }

        RatingBar({ counts: this.model.summary.byRating })
        if (this.model.week.length > 0) {
          Column() {
            WeekCard({ days: this.model.week, best: 0, showHeader: false })
          }
          .width('100%')
          .padding({ top: Spacing.s3, bottom: Spacing.s3 })
          .backgroundColor(this.c().surfaceSunken)
          .borderRadius(Radius.l)
        }
        Row({ space: Spacing.s3 }) {
          Button() {
            Row({ space: 6 }) {
              InkIcon({ path: IconPaths.plus, color: this.c().onSurface, iconSize: 16 })
              Text($r('app.string.study_more_new')).fontSize(TypeSize.body).fontColor(this.c().onSurface).maxLines(2)
            }
          }
          .type(ButtonType.Normal)
          .layoutWeight(1)
          .height(50)
          .backgroundColor(this.c().surfaceRaised)
          .border({ width: 1, color: this.c().outline, radius: 14 })
          .enabled(!this.model.request.practice)
          .opacity(this.model.request.practice ? 0.5 : 1)
          .onClick(() => this.model.studyMoreNew())
          .id('studyMoreNew')
          Button($r('app.string.study_done'), { type: ButtonType.Normal })
            .layoutWeight(1)
            .height(50)
            .fontColor(this.c().onAccent)
            .fontWeight(FontWeights.headline)
            .backgroundColor(this.c().accent)
            .borderRadius(14)
            .onClick(() => this.onClose())
            .id('studyDone')
        }
        .width('100%')
        if (this.model.tally.missedCards.length > 0) {
          Button(plural(getContext(this), $r('app.plural.study_review_missed'), this.model.tally.missedCards.length),
            { type: ButtonType.Normal })
            .height(Size.hitTarget)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .alignSelf(ItemAlign.Center)
            .onClick(() => this.onMissed(this.model.tally.missedCards))
            .id('studyMissed')
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: 480 })
      .padding(Spacing.s6)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(this.c().surfaceRaised)
      .borderRadius(Radius.xl)
      .shadow({ radius: 24, color: '#2E000000', offsetY: 8 })
      .id('studySummary')
    }
    .layoutWeight(1)
    .width('100%')
    .padding(Spacing.s8)
    .backgroundColor('#2E000000')
    .align(Alignment.Center)
  }

  /** "Oscillations" for "Physics / Oscillations", as the prototype titles the summary. */
  private shortTitle(): string {
    const t = this.model.request.title;
    const i = t.lastIndexOf(' / ');
    return i >= 0 ? t.substring(i + 3) : t;
  }

  /** A card made from handwriting, on a screen wide enough for its page beside it. */
  private hasSource(): boolean {
    const c = this.model.card;
    return c !== undefined && this.breakpoint !== Breakpoints.SM && parseCardSource(c.source) !== undefined;
  }

  private flip(): void {
    if (this.model.request.practice && this.model.flipped) {
      return;
    }
    InkMotion.animate(Motion.disclosure, () => {
      this.model.flipped = !this.model.flipped;
    });
  }

  private rate(rating: number): void {
    if (!this.model.flipped && !this.model.request.practice) {
      this.flip();
      return;
    }
    this.scratch.clear();
    this.model.rate(rating);
  }

  private open(): void {
    const c = this.model.card;
    if (c !== undefined) {
      this.onOpen(c.path, c.line);
    }
  }

  private onKey(e: KeyEvent): boolean {
    if (e.type !== KeyType.Down || this.model.finished) {
      return false;
    }
    const two = this.model.twoButtons();
    switch (e.keyCode) {
      case KeyCode.KEYCODE_SPACE:
        this.flip();
        return true;
      case KeyCode.KEYCODE_1:
        this.rate(1);
        return true;
      case KeyCode.KEYCODE_2:
        this.rate(two ? 3 : 2);
        return true;
      case KeyCode.KEYCODE_3:
        if (!two) {
          this.rate(3);
        }
        return true;
      case KeyCode.KEYCODE_4:
        if (!two) {
          this.rate(4);
        }
        return true;
      case KeyCode.KEYCODE_U:
        this.model.undo();
        return true;
      case KeyCode.KEYCODE_E:
        this.open();
        return true;
      case KeyCode.KEYCODE_S:
        this.model.suspendCard();
        return true;
      case KeyCode.KEYCODE_ESCAPE:
        this.onClose();
        return true;
      default:
        return false;
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Whether the first letter of a card side is Hebrew or Arabic. */
function startsRightToLeft(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFEFC)) {
      return true;
    }
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c >= 0xC0) {
      return false;
    }
  }
  return false;
}
