// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { AiAssistant, AiChat, AiOutcome, AiPlan } from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { inkDialog, inkToast, lockedDialog } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { aiOf, AiKeys } from './AiDevice';
import { AiFailure, failureOf, isExternal } from './AiModel';
import {
  answeredQuestions,
  AskEntry,
  entriesOf,
  footerText,
  momentText,
  needsLiveTranscript,
  recordingMoment
} from './AskRecordingModel';
import { PendingQuestionsCenter } from './PendingQuestionsDisk';
import { InkButton, InkButtonVariant, InkMessageBubble, InkSidePanelHeader, InkTextField,
  InkToolbarButton } from 'inkdesign';

/**
 * "Ask during the recording" (AUD-25, design f5-m12): questions about what was said so far, from the core's live
 * transcript and the note (`prepareLive`), after the consent dialog when the engine is external. The questions are
 * one chat, so a follow-up knows the earlier ones. Each answer shows the moment it refers to ("at 8:12"); after Stop
 * the moments are links that play the recording from there. Without a live transcript the core says so, and the
 * panel offers Turn on live transcript. Beside the page on a tablet, a sheet on a phone.
 */
@Component
export struct AskRecordingPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The recording still runs: the moments are labels until Stop. */
  @Prop recording: boolean = true;
  /** In a phone's sheet the sheet has its own drag bar; the header still closes it. */
  @Prop inSheet: boolean = false;
  notebookPath: string = '';
  /** The recording's id: its questions are kept with it. */
  recordingId: string = '';
  /** An encrypted or locked notebook: its questions stay in memory only. */
  isPrivate: boolean = true;
  /** The chat of this recording, kept by the editor so closing the panel keeps the conversation. */
  chat: AiChat | undefined = undefined;
  /** Where in the recording the live transcript started. */
  offsetMs: () => number = () => 0;
  /** Turns the live transcript on; true when it runs now. */
  onTurnOnLive: () => boolean = () => false;
  /** After Stop: play the recording from a moment. */
  onPlay: (ms: number) => void = () => {
  };
  onClose: () => void = () => {
  };

  @State entries: AskEntry[] = [];
  @State question: string = '';
  @State running: boolean = false;
  @State failure: string = '';
  @State offerLive: boolean = false;
  /** The line under the questions is news, not a failure ("The live transcript is on…"). */
  @State lineIsNote: boolean = false;
  @State footer: string = '';
  private ai: AiAssistant | undefined = undefined;
  private plan: AiPlan | undefined = undefined;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    const ctx = getContext(this);
    this.ai = aiOf(appLibrary(ctx));
    if (this.chat === undefined) {
      this.chat = this.ai?.newChat();
    }
    const kept = PendingQuestionsCenter.store(ctx).load(this.recordingId);
    this.entries = kept === undefined ? [] : entriesOf(kept.questions);
    let external = false;
    let engine = '';
    try {
      const config = this.ai?.engineConfig('ask');
      if (config !== undefined && isExternal(config.engine)) {
        external = true;
        engine = config.name.length > 0 ? config.name : config.engine;
      }
    } catch (e) {
      // On this device.
    }
    this.setFooter(external, engine);
  }

  aboutToDisappear(): void {
    this.plan?.stop();
  }

  build() {
    Column() {
      InkSidePanelHeader({
        title: $r('app.string.ask_rec_title'),
        closeLabel: $r('app.string.close'),
        controlId: 'askRec',
        onClose: () => {
          this.plan?.stop();
          this.onClose();
        }
      })
        .padding({ left: Spacing.s3, right: Spacing.s3 })
      Scroll(this.scroller) {
        Column({ space: Spacing.s4 }) {
          ForEach(this.entries, (entry: AskEntry, i: number) => {
            this.entryView(entry, i)
          }, (entry: AskEntry, i: number) => `${i}:${entry.question}:${entry.answer.length}:${entry.atMs ?? -1}`)
          if (this.failure.length > 0) {
            Text(this.failure)
              .fontSize(TypeSize.footnote)
              .fontColor(this.offerLive || this.lineIsNote ? this.c().onSurfaceMuted : this.c().danger)
              .width('100%')
              .id('askRecFailure')
          }
          if (this.offerLive) {
            InkButton({
              label: $r('app.string.ask_rec_turn_on_live'),
              variant: InkButtonVariant.SECONDARY,
              controlId: 'askRecTurnOnLive',
              onTap: () => this.turnOnLive()
            })
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(Spacing.s4)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring)

      Divider().color(this.c().outline)
      Column({ space: Spacing.s2 }) {
        Text(this.footer)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .id('askRecFooter')
        Row({ space: Spacing.s1 }) {
          InkTextField({
            value: this.question,
            placeholder: $r('app.string.ask_rec_placeholder'),
            spoken: $r('app.string.ask_rec_placeholder'),
            enterKey: EnterKeyType.Send,
            focusFirst: !this.inSheet,
            available: !this.running,
            controlId: 'askRecField',
            onValue: (v: string) => {
              this.question = v;
            },
            onDone: () => this.ask()
          })
            .layoutWeight(1)
          if (this.running) {
            InkToolbarButton({
              icon: IconPaths.stop,
              label: $r('app.string.ai_stop'),
              controlId: 'askRecStop',
              onTap: () => this.plan?.stop()
            })
          } else {
            InkToolbarButton({
              icon: IconPaths.arrowUp,
              label: $r('app.string.ai_send'),
              available: this.question.trim().length > 0,
              controlId: 'askRecSend',
              onTap: () => this.ask()
            })
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding(Spacing.s4)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('askRecPanel')
  }

  /** The question, its answer (or that it is coming) and the moment it refers to. */
  @Builder
  entryView(entry: AskEntry, i: number) {
    Column({ space: Spacing.s2 }) {
      InkMessageBubble({ text: entry.question, mine: true, controlId: `askRecQuestion${i}` })
      if (entry.answer.length === 0) {
        Row() {
          LoadingProgress()
            .width(28)
            .height(28)
            .color(this.c().onSurfaceMuted)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .accessibilityText($r('app.string.ask_rec_answering'))
      } else {
        InkMessageBubble({ text: entry.answer, mine: false, controlId: `askRecAnswer${i}` })
      }
      if (entry.atMs !== null) {
        this.moment(entry.atMs as number, i)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** "at 8:12": a label while recording; after Stop, a link that plays the recording from there. */
  @Builder
  moment(ms: number, i: number) {
    Row() {
      Text(this.momentLabel(ms))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().accent)
        .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
        .borderRadius(Radius.full)
        .backgroundColor(this.c().accentContainer)
    }
    .constraintSize({ minHeight: Size.hitTarget })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.recording ? this.momentLabel(ms) : this.playLabel(ms))
    .enabled(!this.recording)
    .onClick(() => {
      if (!this.recording) {
        this.onPlay(ms);
      }
    })
    .id(`askRecMoment${i}`)
  }

  private momentLabel(ms: number): string {
    return momentText(getContext(this).resourceManager.getStringByNameSync('ask_rec_at'), ms);
  }

  private playLabel(ms: number): string {
    const ctx = getContext(this);
    return ctx.resourceManager.getStringByNameSync('ask_rec_play_at').replace('%s', this.momentClock(ms));
  }

  /** The bare clock of a moment ("8:12"), for the spoken link. */
  private momentClock(ms: number): string {
    return momentText('%s', ms);
  }

  private setFooter(external: boolean, engine: string): void {
    const ctx = getContext(this);
    this.footer = footerText(external, engine, ctx.resourceManager.getStringByNameSync('ask_rec_footer_device'),
      ctx.resourceManager.getStringByNameSync('ask_rec_footer_sent'));
  }

  private ask(): void {
    const text = this.question.trim();
    const ai = this.ai;
    const chat = this.chat;
    if (text.length === 0 || this.running || ai === undefined || chat === undefined) {
      return;
    }
    this.question = '';
    this.failure = '';
    this.lineIsNote = false;
    this.offerLive = false;
    this.running = true;
    this.entries = this.entries.concat([new AskEntry(text, '', null)]);
    this.scrollToEnd();
    try {
      if (typeof chat.prepareLive !== 'function') {
        // A core without AUD-25.
        throw new Error('notAvailable|');
      }
      const plan = chat.prepareLive(this.notebookPath, this.recordingAudio(), text, AiKeys.keyFor(ai, 'ask'));
      this.plan = plan;
      try {
        const engine = plan.engine();
        this.setFooter(engine.external, engine.name.length > 0 ? engine.name : engine.engine);
      } catch (e) {
        // The footer stays as it was.
      }
      if (plan.needsConsent) {
        this.confirm(plan);
      } else {
        this.run(plan);
      }
    } catch (e) {
      this.fail(e as Object);
    }
  }

  /** The recording as the answers' moments name it: its audio in the notebook, once saved. */
  private recordingAudio(): string {
    return `${this.notebookPath}/audio/${this.recordingId}.m4a`;
  }

  /** An external engine: what goes out, and Send or Cancel; nothing leaves before Send. */
  private confirm(plan: AiPlan): void {
    const ctx = getContext(this);
    lockedDialog(inkDialog({
      title: ctx.resourceManager.getStringByNameSync('ai_consent_intro'),
      message: `${plan.preview()}\n\n${ctx.resourceManager.getStringByNameSync('ai_tokens', plan.tokensToSend())}`,
      buttons: [
        { text: $r('app.string.ai_cancel'), color: this.c().accent },
        { text: $r('app.string.ai_send'), color: this.c().accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index === 1) {
        this.run(plan);
      } else {
        this.decline(plan);
      }
    }).catch(() => {
      this.decline(plan);
    });
  }

  private decline(plan: AiPlan): void {
    this.running = false;
    this.dropUnanswered();
    plan.run('cancel', null).catch(() => {
    });
    inkToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
  }

  private run(plan: AiPlan): void {
    plan.run('send', null).then((o: AiOutcome) => {
      const answer = o.notFound || o.text.trim().length === 0 ?
        getContext(this).resourceManager.getStringByNameSync('ask_rec_not_found') : o.text;
      let at: number | null = null;
      try {
        at = typeof plan.answerTime === 'function' && !o.notFound ? plan.answerTime() : null;
      } catch (e) {
        at = null;
      }
      const last = this.entries.length - 1;
      if (last >= 0) {
        const done = this.entries.slice();
        done[last] = new AskEntry(done[last].question, answer, recordingMoment(at, this.offsetMs()));
        this.entries = done;
      }
      this.running = false;
      this.keep();
      this.scrollToEnd();
    }).catch((e: Error) => {
      this.fail(e);
    });
  }

  /** The answered questions so far wait for the recording's transcript. */
  private keep(): void {
    PendingQuestionsCenter.store(getContext(this)).record(this.recordingId, this.notebookPath,
      answeredQuestions(this.entries), this.isPrivate);
  }

  private dropUnanswered(): void {
    const last = this.entries.length - 1;
    if (last >= 0 && this.entries[last].answer.length === 0) {
      this.entries = this.entries.slice(0, last);
    }
  }

  private fail(e: Object): void {
    this.running = false;
    this.dropUnanswered();
    const f: AiFailure = failureOf(e);
    if (f.kind === 'noConsent') {
      inkToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
      return;
    }
    this.offerLive = needsLiveTranscript(f);
    this.lineIsNote = false;
    this.failure = f.detail.length > 0 ? f.detail :
      getContext(this).resourceManager.getStringByNameSync('toast_failed');
  }

  /** The live transcript on (Settings › Speech), then the question can be asked again. */
  private turnOnLive(): void {
    this.offerLive = false;
    if (this.onTurnOnLive()) {
      this.lineIsNote = true;
      this.failure = getContext(this).resourceManager.getStringByNameSync('ask_rec_live_on');
    } else {
      this.lineIsNote = false;
      this.failure = getContext(this).resourceManager.getStringByNameSync('toast_failed');
    }
  }

  private scrollToEnd(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 0);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
