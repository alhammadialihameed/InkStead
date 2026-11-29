// SPDX-License-Identifier: GPL-3.0-or-later

import { InkButton, InkButtonVariant, InkSegment, InkSegmentedControl, InkTextField } from 'inkdesign';
import { inkMenu } from '../design/SheetStyle';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { KIcons } from '../knowledge/KnowledgeIcons';
import {
  CARD_TYPES, FACE_INK, FACE_TEXT, FIELD_BACK, FIELD_FRONT, MODE_ADVANCED, MODE_SIMPLE, NewCardModel, TYPE_BLANK,
  TYPE_BOTH, TYPE_INK, TYPE_PICTURE, TYPE_QA, TYPE_TYPED, typeIsBuilt
} from './NewCardModel';
import { ScratchPad } from './ScratchPad';
import { plural, strArgs } from './StudyText';

// The New flashcard sheet (flow 6, screens card-simple, card-simple-next and card-advanced, and
// their -phone variants; #185), in a half-modal bindSheet opened from + in the Study title bar.
// Simple: Front, Back, Deck, Add card, and the sheet stays for the next card. Advanced: the card
// type first, then Save card. Each side is typed words or handwriting (F9, as on the iPad). A HarmonyOS toast
// has no buttons, so after Add card the sheet's footer shows "Added to …" with Undo for a few seconds instead.

/** + in the title bar asks for the sheet through this key; the Study screen opens it. */
export const NEW_CARD_REQUEST: string = 'inkstead.newFlashcard';

/** How long Undo stays in the footer. */
const UNDO_MS: number = 6000;

export function requestNewCard(): void {
  AppStorage.setOrCreate<number>(NEW_CARD_REQUEST, (AppStorage.get<number>(NEW_CARD_REQUEST) ?? 0) + 1);
}

@Component
export struct NewCardSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @ObjectLink @Watch('modelChanged') model: NewCardModel;
  /** Done, Cancel or Save card. */
  onClose: () => void = () => {
  };
  @State undoShown: boolean = false;
  @State deckMenuShown: boolean = false;
  /** A finger or the pen is on a written side: the sheet's scroll holds still. */
  @State drawing: boolean = false;
  @State undoText: string = '';
  private shownFocus: string = '';
  private undoTimer: number = -1;

  aboutToDisappear(): void {
    if (this.undoTimer >= 0) {
      clearTimeout(this.undoTimer);
    }
  }

  modelChanged(): void {
    if (this.model.focus !== this.shownFocus) {
      this.shownFocus = this.model.focus;
      if (this.model.focus.length > 0) {
        focusControl.requestFocus(this.model.focus === FIELD_BACK ? 'newCardBack' : 'newCardFront');
      }
    }
  }

  build() {
    Column() {
      Text($r('app.string.study_new_flashcard'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
      Scroll() {
        Column({ space: Spacing.s4 }) {
          Column() {
            InkSegmentedControl({
              segments: [new InkSegment($r('app.string.study_newcard_simple')),
                new InkSegment($r('app.string.study_newcard_advanced'))],
              selected: this.model.mode === MODE_ADVANCED ? 1 : 0,
              onSelect: (i: number) => {
                this.model.selectMode(i === 1 ? MODE_ADVANCED : MODE_SIMPLE);
              }
            })
          }
          .width('100%')
          .id('newCardMode')
          if (this.model.mode === MODE_ADVANCED) {
            this.typeTiles()
          }
          this.side(FIELD_FRONT)
          this.side(FIELD_BACK)
          if (this.model.mode === MODE_SIMPLE && this.model.frontFace === FACE_TEXT &&
            this.model.backFace === FACE_TEXT) {
            Text($r('app.string.study_newcard_return_hint'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          Row({ space: Spacing.s3 }) {
            Text($r('app.string.study_deck'))
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurfaceMuted)
              .layoutWeight(1)
            // The deck: a button with the decks as a menu (InkDesign has no picker; HDS menu).
            Column() {
              InkButton({
                label: this.model.deckFile.length > 0 ? this.model.deckName() : $r('app.string.study_deck'),
                variant: InkButtonVariant.SECONDARY,
                controlId: 'newCardDeck',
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
          if (this.model.errorMessage.length > 0) {
            Text(this.model.errorMessage)
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().danger)
          }
        }
        .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, Spacing.s3))
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .enableScrollInteraction(!this.drawing)

      this.footer()
    }
    .width('100%')
    .height('100%')
    .onAppear(() => {
      // The sheet is up once it has drawn; the keyboard comes with the focus.
      setTimeout(() => this.modelChanged(), 300);
    })
    .id('newCardSheet')
  }

  @Builder
  deckMenu() {
    Menu() {
      ForEach(this.model.decks, (f: string) => {
        MenuItem({ content: this.model.nameOf(f) })
          .selected(f === this.model.deckFile)
          .selectIcon(true)
          .onClick(() => this.model.selectDeck(f))
      }, (f: string) => f)
    }
  }

  @Builder
  footer() {
    Column() {
      Divider().color(this.c().outline)
      if (this.undoShown) {
        Row({ space: Spacing.s2 }) {
          Text(this.undoText)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          InkButton({
            label: $r('app.string.study_undo'),
            controlId: 'newCardUndo',
            variant: InkButtonVariant.QUIET,
            onTap: () => {
              this.model.undo();
              this.hideUndo();
            }
          })
        }
        .width('100%')
        .padding(edges(Spacing.s6, Spacing.s4, Spacing.s2, 0))
      }
      Row({ space: Spacing.s2 }) {
        if (this.model.mode === MODE_SIMPLE) {
          Text(this.countLine())
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
            .id('newCardCount')
          InkButton({
            label: $r('app.string.study_done'),
            controlId: 'newCardDone',
            variant: InkButtonVariant.QUIET,
            onTap: () => this.onClose()
          })
          InkButton({
            label: $r('app.string.study_newcard_add_card'),
            controlId: 'newCardAdd',
            variant: InkButtonVariant.PRIMARY,
            available: this.model.inkRevision >= 0 && this.model.canAdd(),
            onTap: () => this.add(false)
          })
        } else {
          Blank()
          InkButton({
            label: $r('app.string.study_cancel'),
            controlId: 'newCardCancel',
            variant: InkButtonVariant.QUIET,
            onTap: () => this.onClose()
          })
          InkButton({
            label: $r('app.string.study_save_card'),
            controlId: 'newCardSave',
            variant: InkButtonVariant.PRIMARY,
            available: this.model.inkRevision >= 0 && this.model.canAdd(),
            onTap: () => this.add(true)
          })
        }
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s4))
    }
    .backgroundColor(this.c().surface)
  }

  /** F9: a side's name, Text or Handwriting, and the field or the writing area under them. */
  @Builder
  side(field: string) {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s3 }) {
        Text(field === FIELD_FRONT ? $r('app.string.study_newcard_front') : $r('app.string.study_newcard_back'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Column() {
          InkSegmentedControl({
            segments: [new InkSegment($r('app.string.study_face_text')),
              new InkSegment($r('app.string.study_face_handwriting'))],
            selected: this.model.face(field) === FACE_INK ? 1 : 0,
            onSelect: (i: number) => {
              this.model.setFace(i === 1 ? FACE_INK : FACE_TEXT, field);
              this.modelChanged();
            }
          })
        }
        .id(field === FIELD_FRONT ? 'newCardFrontFace' : 'newCardBackFace')
      }
      .width('100%')
      if (this.model.face(field) === FACE_INK) {
        this.writingArea(field)
      } else if (field === FIELD_FRONT) {
        InkTextField({
          label: $r('app.string.study_newcard_front'),
          placeholder: $r('app.string.study_newcard_front_hint'),
          value: this.model.front,
          enterKey: EnterKeyType.Next,
          controlId: 'newCardFront',
          onValue: (v: string) => {
            this.model.front = v;
          },
          onDone: () => {
            this.model.submitFront();
          }
        })
      } else {
        InkTextField({
          label: $r('app.string.study_newcard_back'),
          placeholder: $r('app.string.study_answer'),
          value: this.model.back,
          enterKey: EnterKeyType.Done,
          controlId: 'newCardBack',
          onValue: (v: string) => {
            this.model.back = v;
          },
          onDone: () => {
            this.add(this.model.mode === MODE_ADVANCED);
          }
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** A side written with the pen or a finger: lined paper, Clear, and the strokes as the card's picture. */
  @Builder
  writingArea(field: string) {
    Stack({ alignContent: Alignment.TopEnd }) {
      ScratchPad({
        model: this.model.ink(field),
        padHeight: 180,
        padId: field === FIELD_FRONT ? 'newCardFrontInk' : 'newCardBackInk',
        spokenName: field === FIELD_FRONT ? $r('app.string.study_front_ink') : $r('app.string.study_back_ink'),
        onWritten: () => this.model.wrote(),
        onDrawing: (down: boolean) => {
          this.drawing = down;
        }
      })
      if (this.model.inkRevision >= 0 && this.model.ink(field).isEmpty()) {
        Text($r('app.string.study_write_hint'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .textAlign(TextAlign.Center)
          .width('100%')
          .height(180)
          .padding({ left: Spacing.s4, right: Spacing.s4 })
          .hitTestBehavior(HitTestMode.Transparent)
          .accessibilityLevel('no')
      }
      InkButton({
        label: $r('app.string.study_clear'),
        variant: InkButtonVariant.QUIET,
        available: this.model.inkRevision >= 0 && !this.model.ink(field).isEmpty(),
        controlId: field === FIELD_FRONT ? 'newCardFrontClear' : 'newCardBackClear',
        onTap: () => this.model.clearInk(field)
      })
        .margin(Spacing.s1)
    }
    .width('100%')
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outlineStrong, radius: Radius.m })
    .clip(true)
  }

  /** Advanced: the card types as tiles, one picked; the ones made elsewhere are dimmed. */
  @Builder
  typeTiles() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.study_newcard_card_type'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurfaceMuted)
      GridRow({ columns: { xs: 1, sm: 1, md: 2, lg: 2 }, gutter: Spacing.s2 }) {
        ForEach(CARD_TYPES, (type: string) => {
          GridCol() {
            this.tile(type)
          }
        }, (type: string) => type)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  tile(type: string) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: type === TYPE_BOTH ? IconPaths.study : KIcons.cards, color: typeIsBuilt(type) ? this.c().accent : this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text(this.title(type))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(typeIsBuilt(type) ? this.c().onSurface : this.c().onSurfaceMuted)
        Text(this.detail(type))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.model.type === type ? this.c().accentContainer : this.c().surfaceRaised)
    .borderWidth(this.model.type === type ? 2 : 1)
    .borderColor(this.model.type === type ? this.c().accent : this.c().outlineStrong)
    .onClick(() => this.model.selectType(type))
    .accessibilityGroup(true)
    .accessibilityChecked(this.model.type === type)
    .id(`newCardType:${type}`)
  }

  private title(type: string): Resource {
    switch (type) {
      case TYPE_QA:
        return $r('app.string.study_newcard_type_qa');
      case TYPE_BOTH:
        return $r('app.string.study_both_ways');
      case TYPE_BLANK:
        return $r('app.string.study_newcard_type_blank');
      case TYPE_TYPED:
        return $r('app.string.study_newcard_type_typed');
      case TYPE_PICTURE:
        return $r('app.string.study_newcard_type_picture');
      default:
        return $r('app.string.study_newcard_type_ink');
    }
  }

  private detail(type: string): Resource {
    switch (type) {
      case TYPE_QA:
        return $r('app.string.study_newcard_type_qa_detail');
      case TYPE_BOTH:
        return $r('app.string.study_newcard_type_both_detail');
      case TYPE_PICTURE:
        return $r('app.string.study_newcard_type_picture_detail');
      case TYPE_INK:
        return $r('app.string.study_newcard_type_ink_detail');
      default:
        return $r('app.string.study_newcard_not_yet');
    }
  }

  /** "3 cards added to Cell biology", "No cards in Genetics yet" or "12 cards in Genetics". */
  private countLine(): string {
    const ctx = getContext(this);
    const deck = this.model.deckName();
    if (this.model.added > 0) {
      return strArgs(ctx, $r('app.string.study_newcard_added_count'),
        [plural(ctx, $r('app.plural.study_card_count'), this.model.added), deck]);
    }
    if (this.model.deckCards === 0) {
      return strArgs(ctx, $r('app.string.study_newcard_none_yet'), [deck]);
    }
    return strArgs(ctx, $r('app.string.study_newcard_in_deck'),
      [plural(ctx, $r('app.plural.study_card_count'), this.model.deckCards), deck]);
  }

  private add(thenClose: boolean): void {
    const deck = this.model.deckName();
    if (this.model.add() === undefined) {
      return;
    }
    if (thenClose) {
      this.onClose();
      return;
    }
    this.undoText = strArgs(getContext(this), $r('app.string.study_newcard_added_to'), [deck]);
    this.undoShown = true;
    if (this.undoTimer >= 0) {
      clearTimeout(this.undoTimer);
    }
    this.undoTimer = setTimeout(() => {
      this.undoTimer = -1;
      this.model.forgetLast();
      this.hideUndo();
    }, UNDO_MS);
  }

  private hideUndo(): void {
    if (this.undoTimer >= 0) {
      clearTimeout(this.undoTimer);
      this.undoTimer = -1;
    }
    this.undoShown = false;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
