// SPDX-License-Identifier: GPL-3.0-or-later

import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import {
  ANSWER_SELECT,
  ANSWER_TYPE,
  ANSWER_WRITE,
  CardDraft,
  LassoSide,
  NotebookCards,
  writtenInk
} from './NotebookCards';
import { ScratchModel, ScratchPad } from './ScratchPad';
import { DECK_FOLDER } from './StudyFormat';
import { plural, str } from './StudyText';
import { inkMenu } from '../design/SheetStyle';
import { aiTextMenu } from '../ai/AiTextMenu';

let previewCount = 0;

/** A lassoed side as an SVG file in the cache, for the Image component; '' when it cannot be written. */
export function previewUri(cacheDir: string, side: LassoSide | undefined): string {
  if (side === undefined || side.svg.length === 0) {
    return '';
  }
  previewCount++;
  const path = `${cacheDir}/card-preview-${previewCount % 8}.svg`;
  try {
    const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    fs.writeSync(f.fd, side.svg);
    fs.closeSync(f);
    return `file://${path}?v=${previewCount}`;
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'card preview failed: %{public}s', errorText(e));
    return '';
  }
}

class Choice {
  id: string;
  label: Resource;

  constructor(id: string, label: Resource) {
    this.id = id;
    this.label = label;
  }
}

/**
 * The flashcard panel (flow 6 "Make" A1/A2): the question from the lasso, the answer (the next
 * lasso, typed, or written in a small pad), the deck, one way or both, and quick mode, which
 * saves a card for every two lassos. It sits beside the page on a tablet and over its lower part
 * on a phone, so the page stays usable for the answer's lasso.
 */
@Component
export struct FlashcardPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @ObjectLink cards: NotebookCards;
  @ObjectLink @Watch('refreshPreviews') draft: CardDraft;
  @State written: ScratchModel = new ScratchModel();
  @State decks: string[] = [];
  @State questionUri: string = '';
  @State answerUri: string = '';
  @State failed: string = '';
  onClose: (made: number) => void = () => {
  };
  onSaved: () => void = () => {
  };

  aboutToAppear(): void {
    this.decks = this.deckFiles();
    this.refreshPreviews();
  }

  private questionKey: string = '';
  private answerKey: string = '';

  /** A lasso went into the draft: draw its preview again. */
  refreshPreviews(): void {
    const dir = getContext(this).cacheDir;
    const q = this.draft.question === undefined ? '' : this.draft.question.selection.strokes.join(',');
    const a = this.draft.answer === undefined ? '' : this.draft.answer.selection.strokes.join(',');
    if (q !== this.questionKey) {
      this.questionKey = q;
      this.questionUri = previewUri(dir, this.draft.question);
    }
    if (a !== this.answerKey) {
      this.answerKey = a;
      this.answerUri = previewUri(dir, this.draft.answer);
    }
  }

  build() {
    Column({ space: Spacing.s4 }) {
      Row({ space: Spacing.s2 }) {
        Text($r('app.string.study_new_flashcard'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Button({ type: ButtonType.Circle }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurface, iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.study_close'))
        .onClick(() => this.onClose(this.cards.end()))
        .id('cardClose')
      }
      .width('100%')

      if (this.draft.quick) {
        Row({ space: Spacing.s2 }) {
          Text(this.quickStatus())
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onAccentContainer)
            .layoutWeight(1)
          Text(plural(getContext(this), $r('app.plural.study_made'), this.cards.quickMade))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onAccentContainer)
        }
        .width('100%')
        .padding(Spacing.s3)
        .backgroundColor(this.c().accentContainer)
        .borderRadius(Radius.m)

        Text($r('app.string.study_quick_hint')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      }

      Scroll() {
        Column({ space: Spacing.s4 }) {
          this.sectionTitle($r('app.string.study_question_from_lasso'))
          // "Ink, kept as drawn": the card keeps the handwriting, not a reading of it.
          if (this.questionUri.length > 0) {
            Column({ space: 2 }) {
              Text($r('app.string.study_ink_kept')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
              this.sidePreview(this.questionUri, $r('app.string.study_lasso_question'))
            }
            .alignItems(HorizontalAlign.End)
            .width('100%')
          } else {
            this.sidePreview(this.questionUri, $r('app.string.study_lasso_question'))
          }

          if (!this.draft.quick) {
            this.sectionTitle($r('app.string.study_answer'))
            // Type, Write and Select on page on one track, as the prototype draws them.
            this.segments([new Choice(ANSWER_TYPE, $r('app.string.study_type')),
              new Choice(ANSWER_WRITE, $r('app.string.study_write')),
              new Choice(ANSWER_SELECT, $r('app.string.study_select_on_page'))], this.draft.answerMode, (id: string) => {
              this.cards.setAnswerMode(id);
            })
            if (this.draft.answerMode === ANSWER_SELECT) {
              this.sidePreview(this.answerUri, $r('app.string.study_lasso_answer'))
            } else if (this.draft.answerMode === ANSWER_TYPE) {
              TextArea({ text: this.draft.answerText })
                .editMenuOptions(aiTextMenu())
                .width('100%')
                .constraintSize({ minHeight: 96 })
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .backgroundColor(this.c().surfaceSunken)
                .borderRadius(Radius.m)
                .onChange((v: string) => {
                  this.draft.answerText = v;
                })
                .id('cardAnswerText')
            } else {
              Column() {
                ScratchPad({ model: this.written })
              }
              .width('100%')
              .backgroundColor(this.c().page)
              .border({ width: 1, color: this.c().outline, radius: Radius.m })
              .clip(true)
            }
          } else {
            this.sectionTitle($r('app.string.study_answer'))
            this.sidePreview(this.answerUri, $r('app.string.study_lasso_answer'))
          }

          this.sectionTitle($r('app.string.study_deck'))
          Button() {
            Row({ space: Spacing.s2 }) {
              InkIcon({ path: KIcons.cards, color: this.c().onSurfaceMuted, iconSize: 18 })
              Text(this.deckLabel())
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              InkIcon({ path: IconPaths.chevronDown, color: this.c().onSurfaceMuted, iconSize: 16 })
            }
            .width('100%')
          }
          .type(ButtonType.Normal)
          .width('100%')
          .height(Size.hitTarget)
          .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
          .backgroundColor(this.c().surfaceRaised)
          .border({ width: 1, color: this.c().outline, radius: Radius.m })
          .bindMenu(this.deckMenu(), inkMenu())
          .id('cardDeck')

          // The direction on one line: its name, then One way / Both ways.
          Row({ space: Spacing.s3 }) {
            Text($r('app.string.study_direction'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
            Column() {
              this.segments([new Choice('one', $r('app.string.study_one_way')),
                new Choice('both', $r('app.string.study_both_ways'))], this.draft.bothWays ? 'both' : 'one',
                (id: string) => {
                  this.draft.bothWays = id === 'both';
                })
            }
            .width(200)
          }
          .width('100%')

          Row({ space: Spacing.s3 }) {
            Column({ space: 2 }) {
              Text($r('app.string.study_quick_mode')).fontSize(TypeSize.body).fontColor(this.c().onSurface)
              Text($r('app.string.study_quick_hint')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.draft.quick })
              .selectedColor(this.c().accent)
              .accessibilityText($r('app.string.study_quick_mode'))
              .onChange((on: boolean) => {
                this.cards.setQuick(on);
              })
              .id('cardQuick')
          }
          .width('100%')

          if (this.failed.length > 0) {
            Text(this.failed).fontSize(TypeSize.footnote).fontColor(this.c().danger)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .align(Alignment.Top)

      Row({ space: Spacing.s3 }) {
        // Cancel keeps its own width, so Save has room for longer labels; quick mode ends with Done.
        Button(this.draft.quick ? $r('app.string.study_done') : $r('app.string.study_cancel'), { type: ButtonType.Normal })
          .height(48)
          .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceRaised)
          .border({ width: 1, color: this.c().outline, radius: Radius.m })
          .onClick(() => this.onClose(this.cards.end()))
          .id('cardCancel')
        if (!this.draft.quick) {
          Button() {
            Row({ space: 6 }) {
              InkIcon({ path: KIcons.check, color: this.c().onAccent, iconSize: 16 })
              Text(this.draft.bothWays ? $r('app.string.study_save_two') : $r('app.string.study_save_card'))
                .fontSize(TypeSize.body)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onAccent)
                .maxLines(1)
            }
          }
          .type(ButtonType.Normal)
          .layoutWeight(1)
          .height(48)
          .backgroundColor(this.c().accent)
          .borderRadius(Radius.m)
          .enabled(this.draft.ready(!this.written.isEmpty()) && !this.draft.saving)
          .opacity(this.draft.ready(!this.written.isEmpty()) ? 1 : 0.5)
          .onClick(() => this.save())
          .id('cardSave')
        }
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.s4)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.l })
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .id('flashcardPanel')
  }

  @Builder
  sectionTitle(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurfaceMuted)
  }

  @Builder
  sidePreview(uri: string, empty: Resource) {
    if (uri.length > 0) {
      Image(uri)
        .objectFit(ImageFit.Contain)
        .width('100%')
        .constraintSize({ maxHeight: 160 })
        .backgroundColor(Color.White)
        .border({ width: 1, color: this.c().outline, radius: Radius.m })
    } else {
      Text(empty)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(Spacing.s4)
        .textAlign(TextAlign.Center)
        .border({ width: 1, color: this.c().outlineStrong, radius: Radius.m, style: BorderStyle.Dashed })
    }
  }

  @Builder
  segments(choices: Choice[], selected: string, pick: (id: string) => void) {
    Row({ space: 2 }) {
      ForEach(choices, (ch: Choice) => {
        Button(ch.label, { type: ButtonType.Normal })
          .layoutWeight(1)
          .height(34)
          .padding(edges(4, 4, 0, 0))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.headline)
          .fontColor(selected === ch.id ? this.c().accent : this.c().onSurface)
          .backgroundColor(selected === ch.id ? this.c().surfaceRaised : Color.Transparent)
          .shadow(selected === ch.id ? { radius: 3, color: '#14000000', offsetY: 1 } : { radius: 0, color: Color.Transparent })
          .borderRadius(10)
          .accessibilitySelected(selected === ch.id)
          .onClick(() => pick(ch.id))
          .id(`cardChoice:${ch.id}`)
      }, (ch: Choice) => `${ch.id}:${selected === ch.id}`)
    }
    .width('100%')
    .padding(3)
    .backgroundColor(this.c().surfaceSunken)
    .borderRadius(12)
  }

  @Builder
  deckMenu() {
    Menu() {
      ForEach(this.decks, (d: string, i: number) => {
        MenuItem({ content: i === 0 ? str(getContext(this), $r('app.string.study_notebook_deck')) : this.leaf(d) })
          .selectIcon(true)
          .selected(this.draft.deckFile === d)
          .onClick(() => {
            this.draft.deckFile = d;
          })
      }, (d: string) => d)
    }
  }

  private leaf(path: string): string {
    return path.substring(path.lastIndexOf('/') + 1).replace(/\.md$/, '');
  }

  private deckLabel(): string {
    if (this.decks.length > 0 && this.draft.deckFile === this.decks[0]) {
      return `${str(getContext(this), $r('app.string.study_notebook_deck'))} · ${this.leaf(this.draft.deckFile)}`;
    }
    return this.leaf(this.draft.deckFile);
  }

  /** Deck files in Flashcards/, the notebook's own first. */
  private deckFiles(): string[] {
    const out: string[] = [];
    if (this.draft.deckFile.length > 0) {
      out.push(this.draft.deckFile);
    }
    try {
      const items = LibraryApi.of(getContext(this)).list(DECK_FOLDER, { field: 'name', ascending: true, foldersFirst: true });
      for (const i of items) {
        const p = i.path;
        if (p.endsWith('.md') && out.indexOf(p) < 0) {
          out.push(p);
        }
      }
    } catch (e) {
      // No Flashcards folder yet: only the notebook's deck.
    }
    return out;
  }

  private quickStatus(): Resource {
    return this.draft.question === undefined ? $r('app.string.study_lasso_a_question') :
      $r('app.string.study_now_answer');
  }

  private save(): void {
    this.failed = this.cards.save(writtenInk(this.written.strokes));
    if (this.failed.length === 0) {
      this.written.clear();
      this.onSaved();
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
