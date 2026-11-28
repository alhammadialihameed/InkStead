// SPDX-License-Identifier: GPL-3.0-or-later

import { intl } from '@kit.LocalizationKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DeckCount, LibraryItem, Quiz, StudyCard, StudyOverview, StudyStats } from 'libinkstead_ohos.so';
import { aiOf, cardsFromNoteShows } from '../ai/AiDevice';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { EmptyState, NamePrompt } from '../components/Overlays';
import { appLibrary, errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { ReviewModel, StudyRequest } from './ReviewModel';
import { QuizModel } from './QuizModel';
import { confirmQuizClose, QuizRun, QuizSetup } from './QuizView';
import { ReviewSession } from './ReviewSession';
import { StudyTimer } from './StudyTimer';
import { emptyOverview, shelfOf, Study, waitingToday } from './StudyCore';
import { DECK_FOLDER, deckName, deckTitle, firstLine, lastN, minutesFor, newDeckText, StudyColors } from './StudyFormat';
import { CountLegend, DeckTile, GoalCard, HeatmapCard, StreakChip, WeekCard } from './StudyPieces';
import { StatsControls, StudyStatsView } from './StudyStatsView';
import { CardPicking, notebookForCards } from './NotebookCards';
import { LeaveFocusButton, StudyTimerOverlay } from './StudyTimerViews';
import { plural, str, strArgs, studyLocale, whenDue } from './StudyText';
import { ComfortTintLayer, inkCover, inkMenu, inkSheet, inkToast } from '../design/SheetStyle';
import { InkButton, InkButtonVariant, InkToolbarButton, inkPanelShadow } from 'inkdesign';
import { NewCardModel, StoredNewCardPrefs, StudyCardMaker } from './NewCardModel';
import { NewCardSheet } from './NewCardSheet';
import { CardsFromNoteSheet } from './CardsFromNoteSheet';

class UpNext {
  card: StudyCard;
  phase: string;

  constructor(card: StudyCard, phase: string) {
    this.card = card;
    this.phase = phase;
  }
}

class ShelfDeck {
  deck: DeckCount;
  sample: StudyCard | undefined;

  constructor(deck: DeckCount, sample: StudyCard | undefined) {
    this.deck = deck;
    this.sample = sample;
  }
}

/**
 * The Study place of flow 6 (LRN-05): today's plan with the cards up next, the daily goal, the
 * week and the last three months, and the decks as a shelf with their new, learning and due
 * counts. Statistics are the second tab. A session runs over the whole window.
 */
@Component
export struct StudyView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** Settings › Study › Show streak (flow 8). */
  @StorageProp('inkstead.showStreak') showStreak: boolean = true;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @StorageProp('inkstead.settingsVersion') @Watch('reload') settingsVersion: number = 0;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  onOpenHit: (path: string, line: number) => void = () => {
  };

  @State loaded: boolean = false;
  @State overview: StudyOverview = emptyOverview();
  @State upNext: UpNext[] = [];
  @State shelf: ShelfDeck[] = [];
  @State week: number[] = [];
  @State months: number[] = [];
  @State msPerCard: number = 0;
  @State tab: number = 0;
  // The statistics' range and deck, set in the header row beside the tabs.
  @State statsDays: number = 30;
  @State statsDeck: string = '';
  @State naming: boolean = false;
  @State sessionShown: boolean = false;
  @State session: ReviewModel | undefined = undefined;
  @State areaWidth: number = 0;
  @State statsKey: number = 0;
  @State quizSetupShown: boolean = false;
  @State quizShown: boolean = false;
  @State quiz: QuizModel | undefined = undefined;
  /** + in the title bar (#185): each new request opens the New flashcard sheet. */
  @StorageProp('inkstead.newFlashcard') @Watch('openNewCard') newCardRequest: number = 0;
  @State newCardShown: boolean = false;
  @State newCard: NewCardModel | undefined = undefined;
  /**
   * Flow 6 F11 (Ali, 26 Nov 2026): a typed card survives a swipe-away of the sheet (front, back and deck) until Done,
   * Cancel or Close; no confirm.
   */
  private cardDraft: string[] = [];
  private cardClosedOnPurpose: boolean = false;
  /** LRN-16: AI and its card switch are on, so Make cards also offers "Make cards from a note". */
  @State cardsFromNote: boolean = false;
  @State makeMenuShown: boolean = false;
  @State cardsShown: boolean = false;
  @State cardsDecks: string[] = [];
  private cardsNames: Map<string, string> = new Map<string, string>();
  private cardsFirstDeck: string = '';
  /** Study now after keeping: the deck file and its name; the session starts once the sheet has gone. */
  private studyAfterCards: string[] = [];

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const study = Study.of(getContext(this));
    try {
      this.cardsFromNote = cardsFromNoteShows(aiOf(appLibrary(getContext(this))));
    } catch (e) {
      this.cardsFromNote = false;
    }
    const now = Date.now();
    try {
      const o = study.overview(now);
      let stats: StudyStats | undefined = undefined;
      try {
        stats = study.stats('', 91, now);
      } catch (e) {
        stats = undefined;
      }
      const queue = study.queue('', 0, now).cards.slice(0, 5);
      this.upNext = queue.map((c: StudyCard) => {
        let phase = 'new';
        try {
          phase = study.cardState(c.id, now).phase;
        } catch (e) {
          phase = 'new';
        }
        return new UpNext(c, phase);
      });
      this.shelf = shelfOf(o).map((d: DeckCount) => {
        let sample: StudyCard | undefined = undefined;
        try {
          const q = study.queue(d.deck, 0, now).cards;
          sample = q.length > 0 ? q[0] : study.practice(d.deck, 1, now)[0];
        } catch (e) {
          sample = undefined;
        }
        return new ShelfDeck(d, sample);
      });
      if (stats !== undefined) {
        const s = stats as StudyStats;
        this.week = lastN(s.rightPerDay.map((r: number, i: number) => r + (s.againPerDay[i] ?? 0)), 7);
        this.months = lastN(s.heatmap, 91);
        this.msPerCard = s.msPerCard;
      }
      this.overview = o;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'study overview failed: %{public}s', errorText(e));
      this.overview = emptyOverview();
    }
    this.loaded = true;
    this.statsKey++;
  }

  build() {
    Stack() {
      Column() {
        this.header()
        if (this.tab === 1) {
          StudyStatsView({ reloadKey: this.statsKey, days: this.statsDays, deck: this.statsDeck }).layoutWeight(1)
        } else if (!this.loaded) {
          Blank().layoutWeight(1)
        } else if (this.overview.decks.length === 0) {
          // The Empty state carries the title itself.
          Column({ space: Spacing.s3 }) {
            EmptyState({
              icon: KIcons.cards,
              message: $r('app.string.study_no_cards'),
              detail: $r('app.string.study_no_cards_body'),
              primaryLabel: $r('app.string.study_new_deck'),
              onPrimary: () => {
                this.naming = true;
              }
            })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding(Spacing.s6)
        } else {
          this.home()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surface)
      .bindSheet($$this.newCardShown, this.newCardSheet(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.newCardShown = false;
          const m = this.newCard;
          this.cardDraft = !this.cardClosedOnPurpose && m !== undefined &&
            (m.front.trim().length > 0 || m.back.trim().length > 0) ? [m.front, m.back, m.deckFile] : [];
          this.newCard = undefined;
          bumpLibrary();
          this.reload();
        }
      }))
      .bindSheet($$this.cardsShown, this.cardsSheet(), inkSheet({
        // f6-m12-phone: a bottom sheet on a phone; a centred sheet on a tablet.
        preferType: Breakpoints.isPhone(this.breakpoint) ? SheetType.BOTTOM : SheetType.CENTER,
        height: SheetSize.LARGE,
        dragBar: Breakpoints.isPhone(this.breakpoint),
        onDisappear: () => {
          this.cardsShown = false;
          bumpLibrary();
          this.reload();
          const after = this.studyAfterCards;
          this.studyAfterCards = [];
          if (after.length === 2) {
            this.startSession(this.deckOfFile(after[0], after[1]), after[1], false);
          }
        }
      }))
      .bindSheet($$this.quizSetupShown, this.quizSetupSheet(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.quizSetupShown = false;
        }
      }))
      .bindContentCover($$this.quizShown, this.quizCover(), inkCover({
        modalTransition: ModalTransition.DEFAULT,
        onWillDismiss: (action: DismissContentCoverAction) => {
          const q = this.quiz;
          if (q === undefined) {
            action.dismiss();
            return;
          }
          confirmQuizClose(getContext(this), q, this.c(), () => action.dismiss());
        },
        onDisappear: () => {
          this.quiz = undefined;
          this.reload();
        }
      }))

      if (this.naming) {
        NamePrompt({
          heading: $r('app.string.study_new_deck'),
          message: $r('app.string.study_new_deck_body'),
          confirmLabel: $r('app.string.study_create'),
          onDone: (name: string) => {
            this.naming = false;
            this.newDeck(name);
          },
          onCancel: () => {
            this.naming = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((o: Area, n: Area) => {
      this.areaWidth = Number(n.width);
    })
    .bindContentCover($$this.sessionShown, this.sessionCover(), inkCover({
      modalTransition: ModalTransition.DEFAULT,
      onDisappear: () => {
        this.session = undefined;
        this.reload();
      }
    }))
    .id('studyScreen')
  }

  @Builder
  sessionCover() {
    Stack() {
      if (this.session !== undefined) {
        ReviewSession({
          model: this.session,
          onClose: () => {
            this.sessionShown = false;
          },
          onOpen: (path: string, line: number) => {
            this.sessionShown = false;
            this.onOpenHit(path, line);
          },
          onMissed: (cards: StudyCard[]) => {
            const r = (this.session as ReviewModel).request;
            const m = new ReviewModel(Study.of(getContext(this)), new StudyRequest(r.deck, r.title, true, cards),
              () => Date.now());
            m.start();
            this.session = m;
          }
        })
      }
      // The cover is above the window's own timer.
      StudyTimerOverlay()
      LeaveFocusButton()
      ComfortTintLayer()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  newCardSheet() {
    if (this.newCard) {
      NewCardSheet({
        model: this.newCard,
        onClose: () => {
          this.cardClosedOnPurpose = true;
          this.newCardShown = false;
        }
      })
    }
  }

  @Builder
  cardsSheet() {
    if (this.cardsShown) {
      CardsFromNoteSheet({
        phone: Breakpoints.isPhone(this.breakpoint),
        decks: this.cardsDecks,
        deckNames: this.cardsNames,
        firstDeck: this.cardsFirstDeck,
        onStudy: (deckFile: string, deckName: string) => {
          this.studyAfterCards = [deckFile, deckName];
          this.cardsShown = false;
        },
        onClose: () => {
          this.cardsShown = false;
        }
      })
    }
  }

  /** "Make cards from a note" (LRN-16): the decks as New flashcard lists them, the one it used last first. */
  private openCardsFromNote(): void {
    const ctx = getContext(this);
    const names = new Map<string, string>();
    this.cardsDecks = this.deckFiles(names);
    this.cardsNames = names;
    this.cardsFirstDeck = new StoredNewCardPrefs(ctx).deck();
    this.studyAfterCards = [];
    this.cardsShown = true;
  }

  /**
   * The deck a deck file holds: by the file of its first card, else by its name; all decks when it is not on the
   * shelf.
   */
  private deckOfFile(file: string, name: string): string {
    try {
      const study = Study.of(getContext(this));
      const now = Date.now();
      const shelf = shelfOf(study.overview(now));
      for (const d of shelf) {
        const cards = study.practice(d.deck, 1, now);
        if (cards.length > 0 && cards[0].path === file) {
          return d.deck;
        }
      }
      const named = shelf.find((d: DeckCount) => d.name === name);
      if (named !== undefined) {
        return named.deck;
      }
    } catch (e) {
      // All decks.
    }
    return '';
  }

  /** Opens the New flashcard sheet with the deck files of `Flashcards/`. */
  openNewCard(): void {
    const ctx = getContext(this);
    const names = new Map<string, string>();
    const files = this.deckFiles(names);
    const model = new NewCardModel(new StudyCardMaker(Study.of(ctx)), files, new StoredNewCardPrefs(ctx));
    model.names = names;
    // A card swiped away half typed comes back as it was (F11).
    if (this.cardDraft.length === 3) {
      model.front = this.cardDraft[0];
      model.back = this.cardDraft[1];
      if (this.cardDraft[2].length > 0 && files.indexOf(this.cardDraft[2]) >= 0) {
        model.selectDeck(this.cardDraft[2]);
      }
    }
    this.cardDraft = [];
    this.cardClosedOnPurpose = false;
    this.newCard = model;
    this.newCardShown = true;
  }

  /** The deck files cards can go into, with the shelf decks' names by file in `names`. */
  private deckFiles(names: Map<string, string>): string[] {
    const ctx = getContext(this);
    let files: string[] = [];
    try {
      files = LibraryApi.of(ctx).list(DECK_FOLDER, { field: 'name', ascending: true, foldersFirst: true })
        .map((i: LibraryItem) => i.path)
        .filter((p: string) => p.endsWith('.md'));
    } catch (e) {
      files = [];
    }
    // F8 (Ali 2026-11-26): the shelf decks first, each by the note that holds its cards (any tagged
    // note), then Flashcards/.
    const shelf: string[] = [];
    try {
      const study = Study.of(ctx);
      const now = Date.now();
      for (const d of shelfOf(study.overview(now))) {
        const cards = study.practice(d.deck, 1, now);
        if (cards.length > 0 && shelf.indexOf(cards[0].path) < 0) {
          shelf.push(cards[0].path);
          names.set(cards[0].path, d.name);
        }
      }
    } catch (e) {
      // Flashcards/ only.
    }
    return shelf.concat(files.filter((f: string) => shelf.indexOf(f) < 0));
  }

  @Builder
  quizSetupSheet() {
    QuizSetup({
      decks: this.overview.decks,
      onCancel: () => {
        this.quizSetupShown = false;
      },
      onStart: (quiz: Quiz, countsAsReview: boolean) => {
        this.quizSetupShown = false;
        this.quiz = new QuizModel(Study.of(getContext(this)), quiz, countsAsReview, Date.now());
        this.quizShown = true;
      }
    })
  }

  @Builder
  quizCover() {
    Stack() {
      if (this.quiz !== undefined) {
        QuizRun({
          model: this.quiz,
          onClose: () => {
            this.quizShown = false;
          }
        })
      }
      StudyTimerOverlay()
      LeaveFocusButton()
      ComfortTintLayer()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  header() {
    // The prototype's header is the two tabs alone: the frame's title bar already says "Study",
    // and starting a session is the first button of the plan.
    Row() {
      Row({ space: 2 }) {
        this.tabButton($r('app.string.study_decks'), this.tab === 0, 'studyTabDecks', () => {
          this.tab = 0;
        })
        this.tabButton($r('app.string.study_statistics'), this.tab === 1, 'studyTabStats', () => {
          this.tab = 1;
        })
      }
      .padding(3)
      .backgroundColor(this.c().surfaceSunken)
      .borderRadius(12)

      Blank()
      if (this.tab === 1) {
        StatsControls({
          days: this.statsDays,
          deck: this.statsDeck,
          decks: this.overview.decks,
          onDays: (d: number) => {
            this.statsDays = d;
          },
          onDeck: (d: string) => {
            this.statsDeck = d;
          }
        })
      }
    }
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s4, Spacing.s2))
  }

  /** One of the two tabs on their sunken track, the open one raised. */
  @Builder
  tabButton(label: Resource, selected: boolean, id: string, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET,
      controlId: id,
      onTap: action
    })
      .shadow(inkPanelShadow(!selected, 3))
      .accessibilitySelected(selected)
  }

  /** The buttons of today's plan: 40 high with 11 corners, the others raised with an outline. */
  @Builder
  actionButton(label: Resource, icon: string, id: string, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.SECONDARY,
      controlId: id,
      onTap: action
    })
  }

  @Builder
  startButton(label: Resource, id: string, height: number) {
    InkButton({
      label: label,
      variant: InkButtonVariant.PRIMARY,
      available: waitingToday(this.overview) > 0,
      controlId: id,
      onTap: () => this.startSession('', str(getContext(this), $r('app.string.study_all_decks')), false)
    })
  }

  @Builder
  home() {
    Scroll() {
      Column({ space: Spacing.s8 }) {
        if (this.areaWidth > 760) {
          Row({ space: Spacing.s6 }) {
            Column() {
              this.today()
            }
            .layoutWeight(1)

            Column() {
              this.sideColumn()
            }
            .width(280)
          }
          .alignItems(VerticalAlign.Top)
          .width('100%')
        } else {
          this.today()
          this.sideColumn()
        }
        Column({ space: Spacing.s3 }) {
          Row() {
            Text($r('app.string.study_decks'))
              .fontSize(TypeSize.caption)
              .fontWeight(FontWeights.headline)
              .letterSpacing(0.6)
              .textCase(TextCase.UpperCase)
              .fontColor(this.c().onSurfaceMuted)
              .layoutWeight(1)
              .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
            CountLegend()
          }
          .width('100%')

          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(26), cross: LengthMetrics.vp(22) } }) {
            ForEach(this.shelf, (s: ShelfDeck) => {
              DeckTile({ deck: s.deck, sample: s.sample })
                .width(this.tileWidth())
                .onClick(() => this.startSession(s.deck.deck, deckTitle(s.deck.deck), false))
            }, (s: ShelfDeck) => `${s.deck.deck}:${s.deck.new}:${s.deck.learning}:${s.deck.due}:${s.sample?.id ?? ''}`)
          }
          .width('100%')
        }
        .width('100%')
      }
      .width('100%')
      .padding(Spacing.s6)
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.Top)
  }

  private tileWidth(): number {
    const inner = Math.max(0, this.areaWidth - 2 * Spacing.s6);
    const cols = Math.max(1, Math.floor((inner + 26) / (230 + 26)));
    return Math.floor((inner - (cols - 1) * 26) / cols) - 1;
  }

  @Builder
  today() {
    Column({ space: Spacing.s4 }) {
      Row({ space: Spacing.s3 }) {
        Text(this.dateLine())
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
        if (this.overview.streak > 0 && this.showStreak) {
          StreakChip({ days: this.overview.streak })
        }
      }
      Text(this.waitingLine())
        .fontSize(TypeSize.largeTitle)
        .fontFamily(ReadingFont.SEMIBOLD)
        .fontColor(this.c().onSurface)
        .id('studyToday')
      if (waitingToday(this.overview) === 0 && this.overview.nextDueMs !== null) {
        Text($r('app.string.study_next_back', whenDue(getContext(this), this.overview.nextDueMs)))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
      }
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s3), cross: LengthMetrics.vp(Spacing.s2) } }) {
        this.startButton($r('app.string.study_start'), 'studyStart', 40)
        this.actionButton($r('app.string.timer_study_timer'), KIcons.timer, 'studyTimer', () => StudyTimer.start('focus', ''))
        if (this.cardsFromNote) {
          // LRN-16 (f6-m12): from a whole note as drafts first, or with the lasso as before.
          Column() {
            this.actionButton($r('app.string.study_make_cards'), IconPaths.lasso, 'studyMakeCards', () => {
              this.makeMenuShown = true;
            })
          }
          .bindMenu(this.makeMenuShown, this.makeCardsMenu(), inkMenu({
            onDisappear: () => {
              this.makeMenuShown = false;
            }
          }))
        } else {
          this.actionButton($r('app.string.study_make_cards'), IconPaths.lasso, 'studyMakeCards', () => this.makeCards())
        }
        if (waitingToday(this.overview) === 0) {
          this.actionButton($r('app.string.study_practice_more'), KIcons.repeat, 'studyPractice',
            () => this.startSession('', str(getContext(this), $r('app.string.study_practice')), true))
        }
        // Quiz and New deck stay a tap away, in More.
        InkToolbarButton({
          icon: IconPaths.more,
          label: $r('app.string.study_more_actions'),
          controlId: 'studyMoreActions',
          hasMenu: true,
          menu: (): void => this.moreMenu()
        })
      }

      if (this.upNext.length > 0) {
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.study_up_next'))
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
          ForEach(this.upNext, (u: UpNext) => {
            Row({ space: Spacing.s3 }) {
              Circle().width(7).height(7).fill(StudyColors.of(this.c()).phase(u.phase))
              Text(firstLine(u.card.front, str(getContext(this), $r('app.string.study_handwriting'))))
                .fontSize(TypeSize.body)
                .fontFamily(ReadingFont.REGULAR)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text(deckName(u.card.deck)).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
              Text(this.phaseLabel(u.phase))
                .fontSize(TypeSize.caption)
                .fontWeight(FontWeights.headline)
                .fontColor(StudyColors.of(this.c()).phase(u.phase))
                .textAlign(TextAlign.End)
                .constraintSize({ minWidth: 56 })
            }
            .width('100%')
            .padding(edges(Spacing.s4, Spacing.s4, 10, 10))
            .backgroundColor(this.c().surfaceRaised)
            .border({ width: 1, color: this.c().outline, radius: Radius.m })
          }, (u: UpNext) => `${u.card.id}:${u.phase}`)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: Spacing.s4 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  sideColumn() {
    Column({ space: Spacing.s4 }) {
      // The goal and the week share one card, as in the prototype.
      Column() {
        if (this.overview.dailyGoal > 0) {
          GoalCard({ done: this.overview.studiedToday, goal: this.overview.dailyGoal })
          Divider().color(this.c().outline).margin({ top: 14, bottom: 14 })
        }
        WeekCard({ days: this.week, best: this.overview.bestStreak })
      }
      .width('100%')
      .padding(Spacing.s4)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline, radius: Radius.l })
      HeatmapCard({ counts: this.months, heading: $r('app.string.study_last_3_months') })
    }
    .width('100%')
  }

  @Builder
  makeCardsMenu() {
    Menu() {
      MenuItem((): void => this.twoLineMenuRow($r('app.string.study_cards_from_note'),
        $r('app.string.study_cards_drafts_first')))
        .onClick(() => this.openCardsFromNote())
        .id('studyCardsFromNote')
      MenuItem((): void => this.twoLineMenuRow($r('app.string.study_from_handwriting'), undefined))
        .onClick(() => this.makeCards())
        .id('studyCardsLasso')
    }
  }

  @Builder
  twoLineMenuRow(label: Resource, detail: Resource | undefined) {
    Column({ space: 2 }) {
      Text(label)
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurface)
      if (detail !== undefined) {
        Text(detail)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .constraintSize({ minWidth: 200, minHeight: 48 })
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
  }

  @Builder
  moreMenu() {
    Menu() {
      if (this.overview.decks.length > 0) {
        MenuItem({ content: $r('app.string.study_quiz') })
          .onClick(() => {
            this.quizSetupShown = true;
          })
          .id('studyQuiz')
      }
      MenuItem({ content: $r('app.string.study_new_deck') })
        .onClick(() => {
          this.naming = true;
        })
        .id('studyNewDeck')
    }
  }

  /**
   * "Make cards" (flow 6, Home A2): the last notebook opened, or the first one in the library,
   * opens with the lasso picking cards; a library without a notebook gets a new deck to type in.
   */
  private makeCards(): void {
    const item = notebookForCards(LibraryApi.of(getContext(this)));
    if (item === undefined) {
      this.naming = true;
      return;
    }
    CardPicking.pendingPath = item.path;
    this.onOpenItem(item);
  }

  private phaseLabel(phase: string): Resource {
    if (phase === 'new') {
      return $r('app.string.study_new');
    }
    return phase === 'learning' || phase === 'relearning' ? $r('app.string.study_learning') : $r('app.string.study_due');
  }

  private dateLine(): string {
    const options: intl.DateTimeOptions = { dateStyle: 'full' };
    return new intl.DateTimeFormat(studyLocale(), options).format(new Date());
  }

  private waitingLine(): string {
    const ctx = getContext(this);
    const n = waitingToday(this.overview);
    if (n === 0) {
      return str(ctx, $r('app.string.study_all_done'));
    }
    return strArgs(ctx, $r('app.string.study_waiting_line'), [plural(ctx, $r('app.plural.study_cards_waiting'), n),
      plural(ctx, $r('app.plural.study_about_minutes'), minutesFor(n, this.msPerCard))]);
  }

  private startSession(deck: string, title: string, practice: boolean): void {
    const m = new ReviewModel(Study.of(getContext(this)), new StudyRequest(deck, title, practice), () => Date.now());
    m.start();
    this.session = m;
    this.sessionShown = true;
  }

  /** Makes `Flashcards/<name>.md` with the deck tag and a first card, and opens it. */
  private newDeck(name: string): void {
    if (name.trim().length === 0) {
      return;
    }
    const ctx = getContext(this);
    try {
      const api = LibraryApi.of(ctx);
      if (api.find(DECK_FOLDER) === undefined) {
        api.createFolder('', DECK_FOLDER);
      }
      const item = api.createNote(DECK_FOLDER, name.trim());
      const note = appLibrary(ctx).openNote(item.path);
      note.setText(newDeckText(name));
      note.save();
      bumpLibrary();
      this.onOpenItem(item);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'new deck failed: %{public}s', errorText(e));
      inkToast({ message: errorText(e), duration: Motion.toastHold });
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
