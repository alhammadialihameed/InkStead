// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { AiAssistant, AiCardDraft, AiCardDrafts, AiOutcome, AiPlan, LibraryItem } from 'libinkstead_ohos.so';
import {
  InkButton, InkButtonVariant, InkCheckbox, InkProgress, InkRadioRow, InkSearchField, InkTextField, InkTextFieldKind
} from 'inkdesign';
import { aiOf, AiKeys } from '../ai/AiDevice';
import { AiFailure, failureOf } from '../ai/AiModel';
import { edges } from '../common/Format';
import { isolate } from '../common/TextUtil';
import { InkIcon } from '../components/InkIcon';
import { appLibrary } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { inkDialog, inkMenu, inkToast } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { ItemGlyph } from '../looks/LooksViews';
import {
  addedLine, amountLine, canMakeCards, CardDraftList, CardsWords, CARD_KINDS_CLOZE, CARD_KINDS_QUESTIONS, countLine,
  detailLine, folderName, keepLabel, KeepStep, keepStep, NOTE_KIND_MARKDOWN, NOTE_KIND_NOTEBOOK, noteKind,
  shownQuestion
} from './CardsFromNote';
import { deckFileName, FIRST_DECK } from './NewCardModel';
import { recognizeFirst } from './RecognizeFirst';
import { plural, str, strArgs } from './StudyText';

// Make cards from a note (LRN-16, f6-m12 and f6-m12-phone): pick a note, the deck and how many cards; a notebook's
// handwriting that isn't read yet is read first, with progress; the engine for cards runs, after the consent dialog
// when it is external; then "Cards from this note", the drafts to go through: a tick per card, Keep all, a tap edits,
// a swipe deletes. Drop the rest closes with nothing kept; Keep N in the deck writes the ticked cards, and "Cards kept"
// offers Study now. One sheet over Study: a bottom sheet on a phone, a centred one on a tablet.

const STEP_PICK: string = 'pick';
const STEP_READING: string = 'reading';
const STEP_MAKING: string = 'making';
const STEP_DRAFTS: string = 'drafts';
const STEP_EDIT: string = 'edit';
const STEP_KEPT: string = 'kept';

/** How many notes the search shows. */
const NOTES_SHOWN: number = 60;

/** The words of the sheet from the app's strings; a deck's name is isolated so it keeps its own direction. */
export class ResourceCardsWords implements CardsWords {
  private ctx: common.Context;

  constructor(ctx: common.Context) {
    this.ctx = ctx;
  }

  cards(n: number): string {
    return plural(this.ctx, $r('app.plural.study_card_count'), n);
  }

  countLine(cards: string, kept: number): string {
    return strArgs(this.ctx, $r('app.string.study_cards_count'), [cards, kept]);
  }

  keepIn(kept: number, deck: string): string {
    return strArgs(this.ctx, $r('app.string.study_cards_keep_in'), [kept, isolate(deck)]);
  }

  added(cards: string, deck: string): string {
    return strArgs(this.ctx, $r('app.string.study_cards_added'), [cards, isolate(deck)]);
  }

  alreadyIn(deck: string): string {
    return strArgs(this.ctx, $r('app.string.study_cards_already_in'), [isolate(deck)]);
  }

  cloze(): string {
    return str(this.ctx, $r('app.string.study_cards_cloze'));
  }

  amount(perThousand: number, kinds: string): string {
    return strArgs(this.ctx, $r('app.string.study_cards_amount'), [perThousand, kinds]);
  }

  kinds(kinds: string): string {
    if (kinds === CARD_KINDS_QUESTIONS) {
      return str(this.ctx, $r('app.string.study_cards_kinds_questions'));
    }
    if (kinds === CARD_KINDS_CLOZE) {
      return str(this.ctx, $r('app.string.study_cards_kinds_cloze'));
    }
    return str(this.ctx, $r('app.string.study_cards_kinds_both'));
  }
}

@Component
export struct CardsFromNoteSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** A phone: the sheet's own close drops the drafts (f6-m12-phone has no Drop the rest). */
  @Prop phone: boolean = false;
  /** The deck files to keep cards in, as New flashcard lists them, and their names by file. */
  decks: string[] = [];
  deckNames: Map<string, string> = new Map<string, string>();
  /** The deck chosen first. */
  firstDeck: string = '';
  /**
   * Make cards from this note (Apple #873): the note is chosen and the drafts are made at once; the
   * picker shows only if that stops or fails, with the note still chosen. '' for Study's own picker.
   */
  fixedNote: string = '';
  /** Study now, with the deck file the cards went into and its name. */
  onStudy: (deckFile: string, deckName: string) => void = () => {
  };
  /** Cancel, Drop the rest, or a failure that ends the sheet. */
  onClose: () => void = () => {
  };

  @State step: string = STEP_PICK;
  @State query: string = '';
  @State notes: LibraryItem[] = [];
  @State notePath: string = '';
  @State deckFile: string = FIRST_DECK;
  @State deckMenuShown: boolean = false;
  @State amount: string = '';
  @State readDone: number = 0;
  @State readTotal: number = 0;
  @State external: boolean = false;
  @State drafts: CardDraftList = new CardDraftList([]);
  @State dropped: number = 0;
  @State failure: string = '';
  @State added: number = 0;
  @State editIndex: number = -1;
  @State editQuestion: string = '';
  @State editAnswer: string = '';
  private ai: AiAssistant | undefined = undefined;
  private plan: AiPlan | undefined = undefined;
  private picked: LibraryItem | undefined = undefined;
  /** Each make counts up; an answer for an older one (stopped, or the sheet gone) is dropped. */
  private run: number = 0;
  private words: ResourceCardsWords | undefined = undefined;
  private editHint: string = '';

  aboutToAppear(): void {
    const ctx = getContext(this);
    this.words = new ResourceCardsWords(ctx);
    this.editHint = str(ctx, $r('app.string.study_cards_edit_hint'));
    this.ai = aiOf(appLibrary(ctx));
    if (this.decks.length === 0) {
      this.decks = [FIRST_DECK];
    }
    this.deckFile = this.decks.indexOf(this.firstDeck) >= 0 ? this.firstDeck : this.decks[0];
    try {
      const ai = this.ai;
      if (ai !== undefined) {
        this.amount = amountLine(ai.cardsSettings(), this.w());
      }
    } catch (e) {
      this.amount = '';
    }
    this.search('');
    if (this.fixedNote.length > 0) {
      this.startWith(this.fixedNote);
    }
  }

  /** Chooses the note at `path` and makes its cards. */
  private startWith(path: string): void {
    let item: LibraryItem | undefined = undefined;
    try {
      item = LibraryApi.of(getContext(this)).find(path);
    } catch (e) {
      item = undefined;
    }
    if (item === undefined || !canMakeCards(item)) {
      return;
    }
    const chosen: LibraryItem = item;
    if (!this.notes.some((n: LibraryItem) => n.path === chosen.path)) {
      this.notes = [chosen].concat(this.notes);
    }
    this.notePath = chosen.path;
    this.picked = chosen;
    this.make();
  }

  aboutToDisappear(): void {
    this.run++;
    this.plan?.stop();
  }

  build() {
    Column() {
      Text(this.title())
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
      if (this.step === STEP_PICK) {
        this.picker()
      } else if (this.step === STEP_READING || this.step === STEP_MAKING) {
        this.progress()
      } else if (this.step === STEP_DRAFTS) {
        this.draftList()
      } else if (this.step === STEP_EDIT) {
        this.editor()
      } else {
        this.keptView()
      }
    }
    .width('100%')
    .height('100%')
    .id('cardsFromNote')
  }

  // Pick a note.

  @Builder
  picker() {
    Column({ space: Spacing.s3 }) {
      InkSearchField({
        value: this.query,
        placeholder: $r('app.string.study_cards_search_notes'),
        label: $r('app.string.study_cards_search_notes'),
        controlId: 'cardsSearch',
        onQuery: (q: string) => {
          this.query = q;
          this.search(q);
        },
        onSearch: (q: string) => {
          this.query = q;
          this.search(q);
        }
      })
      List() {
        ForEach(this.notes, (item: LibraryItem) => {
          ListItem() {
            this.noteRow(item)
          }
        }, (item: LibraryItem) => item.path)
      }
      .layoutWeight(1)
      .width('100%')
      .id('cardsNotes')
      if (this.notes.length === 0) {
        Text($r('app.string.sc_no_notes'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      Row({ space: Spacing.s3 }) {
        Text($r('app.string.study_deck'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
        // The deck: a button with the decks as a menu, as in New flashcard (InkDesign has no picker; HDS menu).
        Column() {
          InkButton({
            label: this.deckName(),
            variant: InkButtonVariant.SECONDARY,
            controlId: 'cardsDeck',
            onTap: () => {
              this.deckMenuShown = true;
            }
          })
        }
        .bindMenu(this.deckMenuShown, this.deckMenu(), inkMenu({
          onDisappear: () => {
            this.deckMenuShown = false;
          }
        }))
      }
      .width('100%')
      if (this.amount.length > 0) {
        Row({ space: Spacing.s3 }) {
          Text($r('app.string.study_cards_cards'))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
          Text(this.amount)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .textAlign(TextAlign.End)
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .accessibilityGroup(true)
      }
      if (this.failure.length > 0) {
        Text(this.failure)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().danger)
          .id('cardsFailure')
      }
    }
    .layoutWeight(1)
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, 0))

    this.pickFooter()
  }

  @Builder
  pickFooter() {
    Column() {
      Divider().color(this.c().outline)
      Row({ space: Spacing.s2 }) {
        Blank()
        InkButton({
          label: $r('app.string.study_cancel'),
          variant: InkButtonVariant.QUIET,
          controlId: 'cardsCancel',
          onTap: () => this.onClose()
        })
        InkButton({
          label: $r('app.string.study_make_cards'),
          variant: InkButtonVariant.PRIMARY,
          available: this.notePath.length > 0,
          controlId: 'cardsMake',
          onTap: () => {
            this.make();
          }
        })
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s4))
    }
    .backgroundColor(this.c().surface)
  }

  @Builder
  noteRow(item: LibraryItem) {
    Row({ space: Spacing.s3 }) {
      ItemGlyph({ item: item, fallback: this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text(item.name)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.noteLine(item))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (item.path === this.notePath) {
        InkIcon({ path: IconPaths.check, color: this.c().onAccentContainer })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 4 })
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
    .backgroundColor(item.path === this.notePath ? this.c().accentContainer : Color.Transparent) // selected-edge: the check icon marks it
    .attributeModifier(new InkRadioRow(item.path === this.notePath))
    .accessibilityGroup(true)
    .onClick(() => {
      this.notePath = item.path;
      this.picked = item;
      this.failure = '';
    })
    .id(`cardsNote-${item.path}`)
  }

  @Builder
  deckMenu() {
    Menu() {
      ForEach(this.decks, (f: string) => {
        MenuItem({ content: this.nameOf(f) })
          .selected(f === this.deckFile)
          .selectIcon(true)
          .onClick(() => {
            this.deckFile = f;
          })
      }, (f: string) => f)
    }
  }

  // Reading the handwriting, then making the cards.

  @Builder
  progress() {
    Column() {
      InkProgress({
        label: this.progressText(),
        value: this.step === STEP_READING && this.readTotal > 0 ? Math.round(100 * this.readDone / this.readTotal) : -1,
        actionLabel: $r('app.string.ai_stop'),
        controlId: 'cardsProgress',
        onAction: () => this.stop()
      })
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding(Spacing.s6)
  }

  // Cards from this note.

  @Builder
  draftList() {
    Row({ space: Spacing.s2 }) {
      Text(countLine(this.drafts, this.w()))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
        .id('cardsCount')
      InkButton({
        label: $r('app.string.study_cards_keep_all'),
        variant: InkButtonVariant.QUIET,
        available: !this.drafts.allKept(),
        controlId: 'cardsKeepAll',
        onTap: () => {
          this.drafts = this.drafts.keepAll();
        }
      })
    }
    .width('100%')
    .padding(edges(Spacing.s6, Spacing.s4, 0, Spacing.s1))

    List() {
      ForEach(this.drafts.cards, (d: AiCardDraft, i: number) => {
        ListItem() {
          this.draftRow(d, i)
        }
        .swipeAction({
          end: {
            builder: () => {
              this.swipeDelete(i)
            },
            actionAreaDistance: 56,
            onAction: () => this.remove(i)
          }
        })
      }, (d: AiCardDraft, i: number) => `${i}:${d.keep}:${d.question}:${d.answer}`)
    }
    .layoutWeight(1)
    .width('100%')
    .divider({ strokeWidth: 1, color: this.c().outline, startMargin: Spacing.s6, endMargin: Spacing.s6 })
    .id('cardsDrafts')

    if (this.dropped > 0) {
      Text(strArgs(getContext(this), $r('app.string.study_cards_left_out'), [this.w().cards(this.dropped)]))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s6, Spacing.s6, Spacing.s2, 0))
    }
    if (this.failure.length > 0) {
      Text(this.failure)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().danger)
        .width('100%')
        .padding(edges(Spacing.s6, Spacing.s6, Spacing.s2, 0))
    }
    this.draftFooter()
  }

  @Builder
  draftFooter() {
    Column() {
      Divider().color(this.c().outline)
      Row({ space: Spacing.s2 }) {
        if (!this.phone) {
          InkButton({
            label: $r('app.string.study_cards_drop_rest'),
            variant: InkButtonVariant.SECONDARY,
            controlId: 'cardsDrop',
            onTap: () => this.onClose()
          })
          Blank()
        }
        InkButton({
          label: keepLabel(this.drafts, this.deckName(), this.w()),
          variant: InkButtonVariant.PRIMARY,
          available: this.drafts.kept() > 0,
          fill: this.phone,
          controlId: 'cardsKeep',
          onTap: () => this.keep(false)
        })
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s4))
    }
    .backgroundColor(this.c().surface)
  }

  @Builder
  draftRow(d: AiCardDraft, i: number) {
    Row({ space: Spacing.s3 }) {
      InkCheckbox({
        isOn: d.keep,
        label: shownQuestion(d),
        controlId: `cardsTick-${i}`,
        onToggle: () => {
          this.drafts = this.drafts.toggle(i);
        }
      })
        .margin({ top: 2 })
      Column({ space: 2 }) {
        Text(shownQuestion(d))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(detailLine(d, this.deckName(), this.w()))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .accessibilityGroup(true)
      .accessibilityDescription(this.editHint)
      .onClick(() => this.startEdit(i))
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, Spacing.s3))
    .id(`cardsDraft-${i}`)
  }

  @Builder
  swipeDelete(i: number) {
    InkButton({
      label: $r('app.string.delete'),
      variant: InkButtonVariant.DANGER,
      controlId: `cardsDelete-${i}`,
      onTap: () => this.remove(i)
    })
  }

  // Editing a card: the question (or the cloze sentence) and the answer; Delete is there for those who can't swipe.

  @Builder
  editor() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        InkTextField({
          label: this.editingCloze() ? $r('app.string.study_cards_sentence') : $r('app.string.study_cards_question'),
          value: this.editQuestion,
          kind: InkTextFieldKind.MULTI_LINE,
          controlId: 'cardsEditQuestion',
          onValue: (v: string) => {
            this.editQuestion = v;
          }
        })
        InkTextField({
          label: $r('app.string.study_answer'),
          value: this.editAnswer,
          kind: InkTextFieldKind.MULTI_LINE,
          controlId: 'cardsEditAnswer',
          onValue: (v: string) => {
            this.editAnswer = v;
          }
        })
      }
      .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, Spacing.s3))
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)

    this.editFooter()
  }

  @Builder
  editFooter() {
    Column() {
      Divider().color(this.c().outline)
      Row({ space: Spacing.s2 }) {
        InkButton({
          label: $r('app.string.delete'),
          variant: InkButtonVariant.QUIET_DANGER,
          controlId: 'cardsEditDelete',
          onTap: () => this.remove(this.editIndex)
        })
        Blank()
        InkButton({
          label: $r('app.string.study_cancel'),
          variant: InkButtonVariant.QUIET,
          controlId: 'cardsEditCancel',
          onTap: () => this.endEdit()
        })
        InkButton({
          label: $r('app.string.study_done'),
          variant: InkButtonVariant.PRIMARY,
          available: this.editQuestion.trim().length > 0 && this.editAnswer.trim().length > 0,
          controlId: 'cardsEditDone',
          onTap: () => this.saveEdit()
        })
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s4))
    }
    .backgroundColor(this.c().surface)
  }

  // Cards kept.

  @Builder
  keptView() {
    Column({ space: Spacing.s4 }) {
      Text(addedLine(this.added, this.deckName(), this.w()))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
        .id('cardsKept')
      InkButton({
        label: $r('app.string.study_cards_study_now'),
        variant: InkButtonVariant.PRIMARY,
        controlId: 'cardsStudyNow',
        onTap: () => this.onStudy(this.deckFile, this.deckName())
      })
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding(Spacing.s6)
  }

  private title(): Resource {
    if (this.step === STEP_PICK) {
      return $r('app.string.study_cards_from_note');
    }
    return this.step === STEP_EDIT ? $r('app.string.study_edit_card') : $r('app.string.study_cards_this_note');
  }

  /** "Physics · notebook", "Lab notes · Markdown" or "Physics · PDF". */
  private noteLine(item: LibraryItem): string {
    const ctx = getContext(this);
    const kind = noteKind(item);
    const kindText = kind === NOTE_KIND_NOTEBOOK ? str(ctx, $r('app.string.study_cards_kind_notebook')) :
      kind === NOTE_KIND_MARKDOWN ? str(ctx, $r('app.string.study_cards_kind_markdown')) :
      str(ctx, $r('app.string.study_cards_kind_pdf'));
    const folder = folderName(item);
    return folder.length > 0 ? `${isolate(folder)} · ${kindText}` : kindText;
  }

  private progressText(): string {
    const ctx = getContext(this);
    if (this.step === STEP_READING) {
      return this.readTotal > 0 ?
        strArgs(ctx, $r('app.string.study_cards_reading_page'), [Math.min(this.readDone + 1, this.readTotal), this.readTotal]) :
        str(ctx, $r('app.string.study_cards_reading'));
    }
    return this.external ? str(ctx, $r('app.string.study_cards_making')) :
      str(ctx, $r('app.string.study_cards_making_here'));
  }

  private search(q: string): void {
    try {
      this.notes = LibraryApi.of(getContext(this)).quickSwitch(q.trim(), NOTES_SHOWN)
        .filter((i: LibraryItem) => canMakeCards(i));
    } catch (e) {
      this.notes = [];
    }
  }

  private nameOf(file: string): string {
    return this.deckNames.get(file) ?? deckFileName(file);
  }

  private deckName(): string {
    return this.nameOf(this.deckFile);
  }

  private w(): CardsWords {
    const words = this.words ?? new ResourceCardsWords(getContext(this));
    this.words = words;
    return words;
  }

  /** Make cards: unread handwriting first, then the engine (after the consent dialog when it is external). */
  private async make(): Promise<void> {
    const ai = this.ai;
    const note = this.picked;
    if (ai === undefined || note === undefined || this.step !== STEP_PICK) {
      return;
    }
    const run = ++this.run;
    this.failure = '';
    const id = note.notebookId;
    if (note.kind === 'notebook' && id !== undefined && id !== null) {
      this.readDone = 0;
      this.readTotal = 0;
      this.step = STEP_READING;
      await recognizeFirst(appLibrary(getContext(this)), id, (done: number, total: number) => {
        if (run === this.run) {
          this.readDone = done;
          this.readTotal = total;
        }
      });
      if (run !== this.run) {
        return;
      }
    }
    this.step = STEP_MAKING;
    try {
      const plan = ai.prepareCards(note.path, AiKeys.keyFor(ai, 'quiz'));
      this.plan = plan;
      this.external = plan.engine().external;
      if (plan.needsConsent) {
        this.confirm(plan, run);
      } else {
        this.send(plan, run);
      }
    } catch (e) {
      this.fail(e as Object);
    }
  }

  /** An external engine: what goes out, and Send or Cancel; nothing leaves before Send. */
  private confirm(plan: AiPlan, run: number): void {
    const ctx = getContext(this);
    promptAction.showDialog(inkDialog({
      title: ctx.resourceManager.getStringByNameSync('ai_consent_intro'),
      message: `${plan.preview()}\n\n${ctx.resourceManager.getStringByNameSync('ai_tokens', plan.tokensToSend())}`,
      buttons: [
        { text: $r('app.string.ai_cancel'), color: this.c().accent },
        { text: $r('app.string.ai_send'), color: this.c().accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index === 1 && run === this.run) {
        this.send(plan, run);
      } else {
        this.decline(plan);
      }
    }).catch(() => {
      this.decline(plan);
    });
  }

  private decline(plan: AiPlan): void {
    this.run++;
    this.step = STEP_PICK;
    plan.run('cancel', null).catch(() => {
    });
    inkToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
  }

  /** Runs the plan; the drafts come from its answer, checked against the note and the deck. */
  private send(plan: AiPlan, run: number): void {
    const deck = this.deckFile;
    plan.run('send', null).then((o: AiOutcome) => {
      if (run !== this.run) {
        return;
      }
      if (o.finish === 'stopped') {
        this.step = STEP_PICK;
        return;
      }
      const ai = this.ai;
      if (ai === undefined) {
        return;
      }
      try {
        const made: AiCardDrafts = ai.cardDrafts(plan, deck.length > 0 ? deck : null);
        this.drafts = new CardDraftList(made.cards);
        this.dropped = Number(made.dropped);
        this.step = STEP_DRAFTS;
      } catch (e) {
        this.fail(e as Object);
      }
    }).catch((e: Error) => {
      if (run === this.run) {
        this.fail(e);
      }
    });
  }

  /** Stop: back to the picker; nothing was made. */
  private stop(): void {
    this.run++;
    this.plan?.stop();
    this.step = STEP_PICK;
  }

  private fail(e: Object): void {
    const ctx = getContext(this);
    const f: AiFailure = failureOf(e);
    this.failure = f.kind === 'noConsent' ? ctx.resourceManager.getStringByNameSync('ai_nothing_sent') :
      (f.detail.length > 0 ? f.detail : ctx.resourceManager.getStringByNameSync('toast_failed'));
    if (this.step !== STEP_DRAFTS) {
      this.step = STEP_PICK;
    }
  }

  private remove(index: number): void {
    if (index < 0 || index >= this.drafts.total()) {
      return;
    }
    this.drafts = this.drafts.remove(index);
    this.endEdit();
  }

  private startEdit(index: number): void {
    if (index < 0 || index >= this.drafts.total()) {
      return;
    }
    const d = this.drafts.cards[index];
    this.editIndex = index;
    this.editQuestion = d.question;
    this.editAnswer = d.answer;
    this.step = STEP_EDIT;
  }

  private editingCloze(): boolean {
    return this.editIndex >= 0 && this.editIndex < this.drafts.total() && this.drafts.cards[this.editIndex].cloze;
  }

  private saveEdit(): void {
    if (this.editIndex >= 0) {
      this.drafts = this.drafts.edit(this.editIndex, this.editQuestion.trim(), this.editAnswer.trim());
    }
    this.endEdit();
  }

  private endEdit(): void {
    this.editIndex = -1;
    this.step = STEP_DRAFTS;
  }

  /** Keep N in the deck. Cards from an encrypted note into a plain deck ask first. */
  private keep(anyway: boolean): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    const ticked = this.drafts.ticked();
    let leaves = false;
    if (!anyway && ticked.length > 0) {
      try {
        leaves = ai.cardsLeaveEncryption(this.deckFile, ticked);
      } catch (e) {
        // keepCards refuses them then, and the question comes after all.
        leaves = false;
      }
    }
    const step = keepStep(ticked.length, this.deckFile, leaves, anyway);
    if (step === KeepStep.NOTHING) {
      return;
    }
    if (step === KeepStep.ASK) {
      this.askAnyway();
      return;
    }
    try {
      const n = step === KeepStep.KEEP_ANYWAY ?
        ai.keepCardsFromPrivate(this.deckFile, this.deckName(), ticked) :
        ai.keepCards(this.deckFile, this.deckName(), ticked);
      this.added = Number(n);
      this.failure = '';
      this.step = STEP_KEPT;
    } catch (e) {
      const f = failureOf(e as Object);
      if (f.kind === 'blocked' && step === KeepStep.KEEP) {
        this.askAnyway();
        return;
      }
      this.failure = f.detail.length > 0 ? f.detail : getContext(this).resourceManager.getStringByNameSync('toast_failed');
    }
  }

  /** "Keep in this deck anyway?": the person's own step before cards from an encrypted note go into a plain deck. */
  private askAnyway(): void {
    const ctx = getContext(this);
    promptAction.showDialog(inkDialog({
      title: str(ctx, $r('app.string.study_cards_anyway_title')),
      message: str(ctx, $r('app.string.study_cards_anyway_body')),
      buttons: [
        { text: $r('app.string.study_cancel'), color: this.c().accent },
        { text: $r('app.string.study_cards_anyway'), color: this.c().accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index === 1) {
        this.keep(true);
      }
    }).catch(() => {
      // Nothing kept.
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
