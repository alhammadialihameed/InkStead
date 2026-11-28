// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { KeyCode } from '@kit.InputKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DeckCount, LibraryItem, Quiz, QuizAnswer, QuizOptions, QuizQuestion } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { edges, firstStrongIsRtl } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { DeviceStore } from '../knowledge/DeviceStore';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { CardSide } from './CardSide';
import { answerText, isDeckQuiz, QUIZ_KINDS, QuizModel, RIGHT, UNCHECKED } from './QuizModel';
import { defaultQuizOptions, Study } from './StudyCore';
import { deckTitle, StudyColors } from './StudyFormat';
import { plural, str } from './StudyText';
import { inkDialog, inkMenu } from '../design/SheetStyle';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkCheckbox, InkSwitch, InkToolbarButton } from 'inkdesign';
import { solidMix } from '../design/ColorMix';

// Quizzes (LRN-08): set up a quiz from a deck or a quiz file, answer it over the whole window
// (multiple choice, true or false, typed, mix and match), see the score and the mistakes,
// practise them, and export the quiz as an HTML file that works offline. Flow 6 has no quiz
// design, so the screens reuse the review's parts. HarmonyOS has no handwriting check here: a
// written question from a quiz file is graded by the one who wrote it, and "Write the answer"
// is not offered when setting up a quiz.

const COUNTS_AS_REVIEW = 'study.quizCountsAsReview';
const LIMITS: number[] = [0, 5, 10, 20, 30];

function kindName(kind: string): Resource {
  switch (kind) {
    case 'choice':
      return $r('app.string.study_quiz_choice');
    case 'true-false':
      return $r('app.string.study_quiz_true_false');
    case 'type':
      return $r('app.string.study_quiz_type');
    default:
      return $r('app.string.study_quiz_match');
  }
}

/** Where a quiz comes from: a deck ('' for all) or a quiz file. */
class QuizSource {
  deck: string;
  path: string;
  title: string;

  constructor(deck: string, path: string, title: string) {
    this.deck = deck;
    this.path = path;
    this.title = title;
  }
}

/** The title of a quiz: the deck, "All decks", or the quiz file's. */
export function quizTitle(context: common.Context, quiz: Quiz): string {
  if (quiz.source === 'deck:') {
    return str(context, $r('app.string.study_all_decks'));
  }
  return isDeckQuiz(quiz) ? deckTitle(quiz.source.substring(5)) : quiz.title;
}

/** Setting up a quiz, in a sheet over the Study place. */
@Component
export struct QuizSetup {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop decks: DeckCount[] = [];
  /** The list of decks and notes to quiz from, opened from the From button. */
  @State sourceMenuShown: boolean = false;
  @State source: QuizSource = new QuizSource('', '', '');
  @State files: LibraryItem[] = [];
  @State options: QuizOptions = defaultQuizOptions();
  @State countsAsReview: boolean = false;
  @State message: string = '';
  onCancel: () => void = () => {
  };
  onStart: (quiz: Quiz, countsAsReview: boolean) => void = () => {
  };

  aboutToAppear(): void {
    const ctx = getContext(this);
    const o = defaultQuizOptions();
    o.kinds = o.kinds.filter((k: string) => QUIZ_KINDS.indexOf(k) >= 0);
    this.options = o;
    this.countsAsReview = DeviceStore.get(ctx, COUNTS_AS_REVIEW, '0') === '1';
    try {
      this.files = LibraryApi.of(ctx).itemsWithTag('quiz');
    } catch (e) {
      this.files = [];
    }
  }

  build() {
    Column() {
      Row() {
        InkButton({
          label: $r('app.string.study_cancel'),
          variant: InkButtonVariant.QUIET,
          onTap: () => this.onCancel()
        })
        Text($r('app.string.study_quiz'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        InkButton({
          label: $r('app.string.study_quiz_start'),
          variant: InkButtonVariant.QUIET,
          available: this.options.kinds.length > 0,
          controlId: 'quizStart',
          onTap: () => this.start()
        })
      }
      .width('100%')
      .padding(edges(Spacing.s2, Spacing.s2, Spacing.s2, Spacing.s2))

      Divider().color(this.c().outline)
      Scroll() {
        Column({ space: Spacing.s4 }) {
          this.label($r('app.string.study_quiz_from'))
          // The deck or note the quiz comes from; a tap opens the list to pick another.
          Column() {
            InkButton({
              label: this.sourceLabel(),
              variant: InkButtonVariant.SECONDARY,
              fill: true,
              controlId: 'quizSource',
              onTap: () => {
                this.sourceMenuShown = true;
              }
            })
          }
          .width('100%')
          .bindMenu(this.sourceMenuShown, this.sourceMenu(), inkMenu({
            onDisappear: () => {
              this.sourceMenuShown = false;
            }
          }))

          this.label($r('app.string.study_quiz_questions'))
          Row({ space: Spacing.s3 }) {
            Text(plural(getContext(this), $r('app.plural.study_quiz_count'), this.options.count))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
              .id('quizCount')
            this.stepButton('−', this.options.count > 3, () => this.setCount(this.options.count - 1))
            this.stepButton('+', this.options.count < 50, () => this.setCount(this.options.count + 1))
          }
          .width('100%')

          ForEach(QUIZ_KINDS, (k: string) => {
            Row({ space: Spacing.s3 }) {
              InkCheckbox({
                isOn: this.options.kinds.indexOf(k) >= 0,
                label: kindName(k),
                onToggle: (on: boolean) => this.setKind(k, on)
              })
              Text(kindName(k)).fontSize(TypeSize.body).fontColor(this.c().onSurface).layoutWeight(1)
            }
            .width('100%')
            .height(48)
            .onClick(() => this.setKind(k, this.options.kinds.indexOf(k) < 0))
            .id(`quizKind:${k}`)
          }, (k: string) => `${k}:${this.options.kinds.indexOf(k) >= 0}`)

          this.label($r('app.string.study_quiz_time_limit'))
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
            ForEach(LIMITS, (m: number) => {
              InkButton({
                label: m === 0 ? $r('app.string.study_quiz_no_limit') : $r('app.string.study_quiz_minutes', m),
                variant: InkButtonVariant.SECONDARY,
                controlId: `quizLimit:${m}`,
                onTap: () => this.setLimit(m * 60)
              })
            }, (m: number) => `${m}:${this.options.timeLimit}`)
          }

          if (this.options.timeLimit > 0) {
            Text($r('app.string.study_quiz_time_note')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
          }
          this.switchRow($r('app.string.study_quiz_hard_only'), '', this.options.hardOnly, (on: boolean) => {
            this.setOption('hardOnly', on);
          })
          this.switchRow($r('app.string.study_quiz_shuffle'), '', this.options.shuffle, (on: boolean) => {
            this.setOption('shuffle', on);
          })
          this.switchRow($r('app.string.study_quiz_counts'), str(getContext(this), $r('app.string.study_quiz_counts_body')),
            this.countsAsReview, (on: boolean) => {
              this.countsAsReview = on;
            })
          if (this.message.length > 0) {
            Text(this.message).fontSize(TypeSize.subhead).fontColor(this.c().danger).id('quizMessage')
          }
        }
        .width('100%')
        .padding(Spacing.s6)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('quizSetup')
  }

  @Builder
  label(text: Resource) {
    Text(text)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurfaceMuted)
  }

  @Builder
  stepButton(text: string, enabled: boolean, action: () => void) {
    InkButton({
      label: text,
      variant: InkButtonVariant.SECONDARY,
      available: enabled,
      onTap: action
    })
      .width(Size.hitTarget)
  }

  @Builder
  switchRow(title: Resource, body: string, on: boolean, change: (on: boolean) => void) {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Text(title).fontSize(TypeSize.body).fontColor(this.c().onSurface)
        if (body.length > 0) {
          Text(body).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      InkSwitch({
        isOn: on,
        label: title,
        hint: body,
        onToggle: change
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
  }

  @Builder
  sourceMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.study_all_decks') }).onClick(() => {
        this.source = new QuizSource('', '', '');
      })
      ForEach(this.decks, (d: DeckCount) => {
        MenuItem({ content: deckTitle(d.deck) }).onClick(() => {
          this.source = new QuizSource(d.deck, '', '');
        })
      }, (d: DeckCount) => d.deck)
      if (this.files.length > 0) {
        MenuItemGroup() {
          ForEach(this.files, (f: LibraryItem) => {
            MenuItem({ content: f.name }).onClick(() => {
              this.source = new QuizSource('', f.path, f.name);
            })
          }, (f: LibraryItem) => f.path)
        }
      }
    }
  }

  private sourceLabel(): string {
    if (this.source.path.length > 0) {
      return this.source.title;
    }
    return this.source.deck.length === 0 ? str(getContext(this), $r('app.string.study_all_decks')) :
      deckTitle(this.source.deck);
  }

  private copyOptions(): QuizOptions {
    const o = this.options;
    return { count: o.count, kinds: o.kinds.slice(), hardOnly: o.hardOnly, shuffle: o.shuffle, timeLimit: o.timeLimit,
      seed: o.seed };
  }

  private setCount(n: number): void {
    const o = this.copyOptions();
    o.count = Math.max(3, Math.min(50, n));
    this.options = o;
  }

  private setLimit(seconds: number): void {
    const o = this.copyOptions();
    o.timeLimit = seconds;
    this.options = o;
  }

  private setKind(kind: string, on: boolean): void {
    const o = this.copyOptions();
    o.kinds = QUIZ_KINDS.filter((k: string) => k === kind ? on : o.kinds.indexOf(k) >= 0);
    this.options = o;
  }

  private setOption(name: string, on: boolean): void {
    const o = this.copyOptions();
    if (name === 'hardOnly') {
      o.hardOnly = on;
    } else {
      o.shuffle = on;
    }
    this.options = o;
  }

  private start(): void {
    const ctx = getContext(this);
    const o = this.copyOptions();
    o.seed = Date.now();
    const study = Study.of(ctx);
    try {
      const quiz = this.source.path.length > 0 ? study.quizFromFile(this.source.path, o) :
        study.quizFromDeck(this.source.deck, o, Date.now());
      if (quiz.questions.length === 0) {
        this.message = str(ctx, $r('app.string.study_quiz_too_few'));
        return;
      }
      DeviceStore.put(ctx, COUNTS_AS_REVIEW, this.countsAsReview ? '1' : '0');
      this.onStart(quiz, this.countsAsReview);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'quiz failed: %{public}s', errorText(e));
      this.message = str(ctx, o.hardOnly ? $r('app.string.study_quiz_no_hard') : $r('app.string.study_quiz_too_few'));
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Leaving a quiz with answers asks first: the answers so far would be lost. */
export function confirmQuizClose(context: common.Context, model: QuizModel, colors: ThemeColors, close: () => void): void {
  if (model.finished || model.answers.length === 0) {
    close();
    return;
  }
  promptAction.showDialog(inkDialog({
    title: str(context, $r('app.string.study_quiz_stop_title')),
    message: str(context, $r('app.string.study_quiz_stop_body')),
    buttons: [
      { text: str(context, $r('app.string.study_quiz_keep_going')), color: colors.accent },
      { text: str(context, $r('app.string.study_quiz_stop')), color: colors.danger }
    ]
  })).then((r: promptAction.ShowDialogSuccessResponse) => {
    if (r.index === 1) {
      close();
    }
  }).catch(() => {
    // Dismissed: keep going.
  });
}

/** A quiz as one HTML file in the cache, handed to the system share sheet. */
function shareHtml(context: common.UIAbilityContext, name: string, html: string): void {
  try {
    const dir = `${context.cacheDir}/quiz-export`;
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir);
    }
    const path = `${dir}/${name.replace(/[\/\\:]/g, '-')}.html`;
    const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(f.fd, html);
    } finally {
      fs.closeSync(f);
    }
    const data = new systemShare.SharedData({
      utd: utd.UniformDataType.HTML,
      uri: fileUri.getUriFromPath(path),
      title: `${name}.html`
    });
    new systemShare.ShareController(data).show(context, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DEFAULT
    }).catch(() => {
      promptAction.showToast({ message: str(context, $r('app.string.toast_failed')), duration: Motion.toastHold });
    });
  } catch (e) {
    promptAction.showToast({ message: errorText(e), duration: Motion.toastHold });
  }
}

/** A quiz as one HTML file, saved where the person picks; false when cancelled or failed. */
async function saveHtml(context: common.UIAbilityContext, name: string, html: string): Promise<boolean> {
  const options = new picker.DocumentSaveOptions();
  options.newFileNames = [`${name.replace(/[\/\\:]/g, '-')}.html`];
  options.fileSuffixChoices = ['.html'];
  const uris = await new picker.DocumentViewPicker(context).save(options);
  if (uris.length === 0) {
    return false;
  }
  const f = fs.openSync(uris[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(f.fd, html);
  } finally {
    fs.closeSync(f);
  }
  return true;
}

/** The quiz over the whole window. */
@Component
export struct QuizRun {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @ObjectLink model: QuizModel;
  @State now: number = Date.now();
  onClose: () => void = () => {
  };
  private ticker: number = -1;

  aboutToAppear(): void {
    if (this.model.quiz.timeLimit > 0) {
      this.ticker = setInterval(() => {
        this.now = Date.now();
        if (!this.model.finished && this.model.remaining(this.now) === 0) {
          this.model.end(this.now);
        }
        if (this.model.finished) {
          clearInterval(this.ticker);
          this.ticker = -1;
        }
      }, 1000);
    }
  }

  aboutToDisappear(): void {
    clearInterval(this.ticker);
  }

  /** Image embeds of a quiz file sit next to it. */
  private notePath(): string {
    return isDeckQuiz(this.model.quiz) ? '' : this.model.quiz.source;
  }

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.study_close'),
          controlId: 'quizClose',
          onTap: () => this.askClose()
        })

        Column() {
          Text($r('app.string.study_quiz')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
          Text(quizTitle(getContext(this), this.model.quiz))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (!this.model.finished) {
          Text($r('app.string.study_of', Math.min(this.model.index + 1, this.model.quiz.questions.length),
            this.model.quiz.questions.length))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
          if (this.model.remaining(this.now) >= 0) {
            Row({ space: Spacing.s1 }) {
              InkIcon({ path: KIcons.timer, color: this.timeColor(), iconSize: 18 })
              Text(this.clock())
                .fontSize(TypeSize.subhead)
                .fontColor(this.timeColor())
                .fontFeature('"tnum" on')
            }
            .padding({ left: Spacing.s2, right: Spacing.s2 })
            .id('quizTimer')
          }
        }
      }
      .width('100%')
      .height(60)
      .padding({ left: Spacing.s3, right: Spacing.s3 })

      Progress({ value: this.model.index, total: Math.max(1, this.model.quiz.questions.length), type: ProgressType.Linear })
        .width('100%')
        .height(3)
        .color(this.c().accent)
        .backgroundColor(this.c().surfaceSunken)
        .style({ strokeWidth: 3 })

      if (this.model.finished || this.model.question() === undefined) {
        this.results()
      } else {
        Scroll() {
          Column({ space: Spacing.s6 }) {
            CardSide({
              markdown: (this.model.question() as QuizQuestion).prompt,
              notePath: this.notePath(),
              cloze: (this.model.question() as QuizQuestion).prompt.indexOf('[...]') >= 0
            })
              .id('quizPrompt')
            this.body(this.model.question() as QuizQuestion)
            this.footer(this.model.question() as QuizQuestion)
          }
          .width('100%')
          .constraintSize({ maxWidth: 760 })
          .padding(Spacing.s8)
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .padding({ top: 24 })
    .focusable(true)
    .defaultFocus(true)
    .onKeyEvent((e: KeyEvent) => {
      // Enter goes on to the next question once this one is graded, not to the close button.
      if (e.type === KeyType.Down && (e.keyCode === KeyCode.KEYCODE_ENTER || e.keyCode === KeyCode.KEYCODE_NUMPAD_ENTER) &&
        this.model.checked !== UNCHECKED && !this.model.finished) {
        this.model.next(Date.now());
        e.stopPropagation();
      }
    })
    .id('quizRun')
  }

  @Builder
  body(q: QuizQuestion) {
    if (q.kind === 'choice') {
      Column({ space: Spacing.s3 }) {
        ForEach(q.options, (o: string, i: number) => {
          this.option(o, i, q.correct.indexOf(i) >= 0, false)
        }, (o: string, i: number) => `${this.model.index}:${i}:${this.model.checked}:${this.model.chosen}`)
      }
      .width('100%')
    } else if (q.kind === 'true-false') {
      Column({ space: Spacing.s3 }) {
        if (q.statement !== null) {
          Column() {
            CardSide({ markdown: q.statement, notePath: this.notePath(), prominent: false })
          }
          .width('100%')
          .padding(Spacing.s4)
          .backgroundColor(this.c().surfaceRaised)
          .borderRadius(Radius.m)
        }
        Row({ space: Spacing.s3 }) {
          this.option(str(getContext(this), $r('app.string.study_quiz_true')), 0, q.correct[0] === 0, true)
          this.option(str(getContext(this), $r('app.string.study_quiz_false')), 1, q.correct[0] === 1, true)
        }
        .width('100%')
      }
      .width('100%')
    } else if (q.kind === 'match') {
      Row({ space: Spacing.s6 }) {
        Column({ space: Spacing.s2 }) {
          ForEach(q.left, (t: string, i: number) => {
            this.matchCell(t, this.model.pickedLeft === i, this.model.pairs[i] >= 0,
              this.model.checked !== UNCHECKED && this.model.pairs[i] !== q.pairOf[i], `quizLeft:${i}`, () => {
                this.model.pickedLeft = i;
              }, this.model.pairs[i] >= 0 ? `${this.model.pairs[i] + 1}` : '')
          }, (t: string, i: number) => `${this.model.index}:${i}:${this.model.pickedLeft}:${this.model.pairs[i]}:${this.model.checked}`)
        }
        .layoutWeight(1)

        Column({ space: Spacing.s2 }) {
          ForEach(q.right, (t: string, j: number) => {
            this.matchCell(t, false, this.model.pairs.indexOf(j) >= 0, false, `quizRight:${j}`, () => {
              this.model.pairWith(j);
            }, `${j + 1}`)
          }, (t: string, j: number) => `${this.model.index}:${j}:${this.model.pairs.indexOf(j)}`)
        }
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    } else if (q.kind === 'write') {
      Text($r('app.string.study_quiz_grade_self'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
    } else {
      TextInput({ text: this.model.typed, placeholder: $r('app.string.study_quiz_your_answer') })
        .editMenuOptions(aiTextMenu())
        .width('100%')
        .height(56)
        .fontSize(TypeSize.title)
        .fontFamily(ReadingFont.REGULAR)
        .fontColor(this.c().onSurface)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(Radius.m)
        .direction(firstStrongIsRtl(this.model.typed) ? Direction.Rtl : (AppSettings.languageTag().startsWith('ar') &&
          this.model.typed.length === 0 ? Direction.Rtl : Direction.Ltr))
        .enabled(this.model.checked === UNCHECKED)
        .enterKeyType(EnterKeyType.Done)
        .onChange((v: string) => {
          this.model.typed = v;
        })
        .onSubmit(() => this.model.check())
        .defaultFocus(true)
        .id('quizAnswer')
    }
  }

  @Builder
  option(text: string, index: number, right: boolean, inRow: boolean) {
    Column() {
      CardSide({ markdown: text, notePath: this.notePath(), prominent: false })
    }
    .layoutWeight(inRow ? 1 : 0)
    .width(inRow ? undefined : '100%')
    .padding(Spacing.s4)
    .backgroundColor(this.optionState(index, right).length > 0 ? solidMix(this.optionState(index, right), this.c().surfaceRaised, 0.15) :
      this.c().surfaceRaised)
    .border({
      width: this.optionState(index, right).length > 0 || this.model.chosen === index ? 2 : 1,
      color: this.optionState(index, right).length > 0 ? this.optionState(index, right) :
        (this.model.chosen === index ? this.c().accent : this.c().outline),
      radius: Radius.m
    })
    .onClick(() => this.model.choose(index))
    .id(`quizOption:${index}`)
  }

  private optionState(index: number, right: boolean): string {
    if (this.model.checked === UNCHECKED) {
      return '';
    }
    if (right) {
      return StudyColors.of(this.c()).good;
    }
    return this.model.chosen === index ? StudyColors.of(this.c()).again : '';
  }

  @Builder
  matchCell(text: string, selected: boolean, paired: boolean, wrong: boolean, id: string, action: () => void,
    tag: string) {
    Row({ space: Spacing.s2 }) {
      Column() {
        CardSide({ markdown: text, notePath: this.notePath(), prominent: false, cloze: text.indexOf('[...]') >= 0 })
      }
      .layoutWeight(1)

      if (tag.length > 0) {
        Text(tag)
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.headline)
          .fontColor(paired ? this.c().onAccentContainer : this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .padding(Spacing.s3)
    .backgroundColor(paired ? this.c().accentContainer : this.c().surfaceRaised) // selected-edge: accent edge below
    .border({
      width: selected ? 2 : (paired ? 1.5 : 1),
      color: wrong ? StudyColors.of(this.c()).again : (selected || paired ? this.c().accent : this.c().outlineStrong),
      radius: Radius.m
    })
    .enabled(this.model.checked === UNCHECKED)
    .onClick(action)
    .id(id)
  }

  @Builder
  footer(q: QuizQuestion) {
    if (this.model.almost) {
      this.verdictRow($r('app.string.study_quiz_almost'), $r('app.string.study_quiz_no'), $r('app.string.study_quiz_yes'))
    } else if (this.model.checked !== UNCHECKED) {
      Column({ space: Spacing.s3 }) {
        Row({ space: Spacing.s2 }) {
          InkIcon({
            path: this.model.checked === RIGHT ? KIcons.check : IconPaths.close,
            color: this.model.checked === RIGHT ? StudyColors.of(this.c()).good : StudyColors.of(this.c()).again,
            iconSize: 22
          })
          Text(this.model.checked === RIGHT ? $r('app.string.study_right') : $r('app.string.study_wrong'))
            .fontSize(TypeSize.headline)
            .fontColor(this.model.checked === RIGHT ? StudyColors.of(this.c()).good : StudyColors.of(this.c()).again)
        }
        .id('quizVerdict')

        if (this.model.checked !== RIGHT && q.accepted.length > 0 && q.kind !== 'write') {
          Text($r('app.string.study_quiz_the_answer', q.accepted.join(' | ')))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
        }
        this.wideButton($r('app.string.study_quiz_next'), 'quizNext', () => this.model.next(Date.now()))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else if (q.kind === 'write' && this.model.revealed) {
      Column({ space: Spacing.s3 }) {
        if (q.accepted.length > 0) {
          Text($r('app.string.study_quiz_the_answer', q.accepted.join(' | ')))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
        }
        this.verdictRow($r('app.string.study_quiz_grade_self'), $r('app.string.study_wrong'), $r('app.string.study_right'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else if (q.kind === 'write') {
      this.wideButton($r('app.string.study_show_answer'), 'quizReveal', () => this.model.check())
    } else if (q.kind === 'type' || q.kind === 'match') {
      this.wideButton($r('app.string.study_quiz_check'), 'quizCheck', () => this.model.check())
    }
  }

  @Builder
  wideButton(label: Resource, id: string, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.PRIMARY,
      fill: true,
      controlId: id,
      onTap: action
    })
      .width('100%')
  }

  /** A question to the user with a no and a yes, as "Almost right: count it?". */
  @Builder
  verdictRow(text: Resource, no: Resource, yes: Resource) {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s3), cross: LengthMetrics.vp(Spacing.s2) } }) {
      Text(text).fontSize(TypeSize.body).fontColor(this.c().onSurface).flexGrow(1)
      InkButton({
        label: no,
        variant: InkButtonVariant.SECONDARY,
        controlId: 'quizVerdictNo',
        onTap: () => this.model.finish(false)
      })
      InkButton({
        label: yes,
        variant: InkButtonVariant.PRIMARY,
        controlId: 'quizVerdictYes',
        onTap: () => this.model.finish(true)
      })
    }
    .width('100%')
  }

  @Builder
  results() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        Text($r('app.string.study_quiz_score', this.model.rightCount(), this.model.answers.length))
          .fontSize(34)
          .fontFamily(ReadingFont.SEMIBOLD)
          .fontColor(this.c().onSurface)
          .id('quizScore')
        if (this.model.wrongAnswers().length > 0) {
          Text($r('app.string.study_quiz_answered_wrong'))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          ForEach(this.model.wrongAnswers(), (a: QuizAnswer, i: number) => {
            Column({ space: Spacing.s1 }) {
              if (this.questionOf(a)?.kind === 'match') {
                Text($r('app.string.study_quiz_match'))
                  .fontSize(TypeSize.body)
                  .fontWeight(FontWeights.headline)
                  .fontFamily(ReadingFont.SEMIBOLD)
                  .fontColor(this.c().onSurface)
              } else {
                CardSide({ markdown: a.question, notePath: this.notePath(), prominent: false })
              }
              Text(this.answerOf(a))
                .fontSize(TypeSize.body)
                .fontColor(StudyColors.of(this.c()).good)
                .width('100%')
                .textAlign(TextAlign.Start)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(Spacing.s3)
            .backgroundColor(this.c().surfaceRaised)
            .borderRadius(Radius.m)
          }, (a: QuizAnswer, i: number) => `${i}:${a.question}`)
        }
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s3), cross: LengthMetrics.vp(Spacing.s2) } }) {
          if (this.model.wrongAnswers().length > 0) {
            this.outlineButton(KIcons.repeat, $r('app.string.study_quiz_practice_mistakes'), 'quizPractice',
              () => this.model.practiceMistakes())
          }
          this.outlineButton(IconPaths.importFile, $r('app.string.study_quiz_export'), 'quizExport', () => this.exportHtml())
          Blank().flexGrow(1)
          InkButton({
            label: $r('app.string.study_done'),
            variant: InkButtonVariant.PRIMARY,
            controlId: 'quizDone',
            onTap: () => this.onClose()
          })
            .constraintSize({ minWidth: 100 })
        }
        .width('100%')
        .padding({ top: Spacing.s2 })
      }
      .width('100%')
      .constraintSize({ maxWidth: 760 })
      .padding(Spacing.s8)
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.Top)
  }

  @Builder
  outlineButton(icon: string, label: Resource, id: string, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.SECONDARY,
      controlId: id,
      onTap: action
    })
  }

  private questionOf(a: QuizAnswer): QuizQuestion | undefined {
    return this.model.quiz.questions.find((q: QuizQuestion) => q.prompt === a.question);
  }

  private answerOf(a: QuizAnswer): string {
    const q = this.questionOf(a);
    if (q === undefined) {
      return '';
    }
    const ctx = getContext(this);
    return answerText(q, str(ctx, $r('app.string.study_quiz_true')), str(ctx, $r('app.string.study_quiz_false')));
  }

  private clock(): string {
    const left = this.model.remaining(this.now);
    return `${Math.floor(left / 60)}:${(left % 60).toString().padStart(2, '0')}`;
  }

  private timeColor(): string {
    return this.model.remaining(this.now) < 60 ? this.c().danger : this.c().onSurface;
  }

  askClose(): void {
    confirmQuizClose(getContext(this), this.model, this.c(), () => this.onClose());
  }

  private exportHtml(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    const tag = AppSettings.languageTag();
    const lang = tag.startsWith('ar') ? 'ar' : tag.startsWith('nl') ? 'nl' : 'en';
    let html = '';
    try {
      html = Study.of(ctx).quizHtml(this.model.quiz, lang);
    } catch (e) {
      promptAction.showToast({ message: errorText(e), duration: Motion.toastHold });
      return;
    }
    // F7 (Ali 2026-11-26): the share sheet, with Save to Files beside it.
    const name = quizTitle(ctx, this.model.quiz);
    promptAction.showActionMenu({
      buttons: [
        { text: str(ctx, $r('app.string.study_quiz_share')), color: this.c().accent },
        { text: str(ctx, $r('app.string.study_quiz_save_files')), color: this.c().accent }
      ]
    }).then((r: promptAction.ActionMenuSuccessResponse) => {
      if (r.index === 0) {
        shareHtml(ctx, name, html);
      } else {
        saveHtml(ctx, name, html).catch((e: Error) => {
          promptAction.showToast({ message: errorText(e), duration: Motion.toastHold });
        });
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
