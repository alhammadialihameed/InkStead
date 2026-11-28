// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { AiAssistant, AiChat, AiOutcome, AiPlan } from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { inkDialog } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Motion } from '../design/Tokens';
import { aiOf, AiKeys } from './AiDevice';
import { AiFailure, failureOf, isExternal } from './AiModel';
import { InkAskCard } from 'inkdesign';

/**
 * Ask about a selection (flow 14 S2-S4, Ali 2026-11-27): the lasso bar's Ask opens this card with
 * the selection's recognized text. Explain / Check my working / Summarize, or a question of one's
 * own; "Reads: … · on this device" says what is read and where it runs. The answer streams in;
 * Put on page (filled) ends the card, Continue in Ask carries the same chat into Ask.
 * An external engine asks before anything is sent.
 */
@Component
export struct AskSelectionCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The notebook the selection is in. */
  path: string = '';
  /** The selection's recognized text ('' when nothing was read yet). */
  text: string = '';
  onPut: (answer: string) => void = () => {
  };
  onContinue: (chat: AiChat) => void = () => {
  };
  onClose: () => void = () => {
  };

  @State answer: string = '';
  @State streaming: boolean = false;
  @State reads: string = '';
  @State suggestions: string[] = [];
  private ai: AiAssistant | undefined = undefined;
  private chat: AiChat | undefined = undefined;
  private plan: AiPlan | undefined = undefined;

  aboutToAppear(): void {
    const ctx = getContext(this);
    this.ai = aiOf(appLibrary(ctx));
    this.chat = this.ai?.newChat();
    this.suggestions = [
      ctx.resourceManager.getStringByNameSync('ask_explain'),
      ctx.resourceManager.getStringByNameSync('ask_check_working'),
      ctx.resourceManager.getStringByNameSync('ask_summarize')
    ];
    this.reads = this.readsText();
  }

  aboutToDisappear(): void {
    this.plan?.stop();
  }

  build() {
    InkAskCard({
      title: $r('app.string.ask_sel_title'),
      suggestions: this.suggestions,
      placeholder: $r('app.string.ask_sel_placeholder'),
      sendLabel: $r('app.string.ai_send'),
      reads: this.reads,
      answer: this.answer,
      streaming: this.streaming,
      primaryLabel: $r('app.string.ask_put_on_page'),
      secondaryLabel: $r('app.string.ask_continue'),
      stopLabel: $r('app.string.ai_stop'),
      closeLabel: $r('app.string.close'),
      controlId: 'askSelection',
      onAsk: (q: string) => this.ask(q),
      onPrimary: () => this.onPut(this.answer),
      onSecondary: () => {
        if (this.chat !== undefined) {
          this.onContinue(this.chat);
        }
      },
      onStop: () => this.plan?.stop(),
      onClose: () => this.onClose()
    })
  }

  /** "Reads: the selection · on this device", or the engine it goes to. */
  private readsText(): string {
    const ctx = getContext(this);
    let where = ctx.resourceManager.getStringByNameSync('ask_on_device');
    try {
      const config = this.ai?.engineConfig('ask');
      if (config !== undefined && isExternal(config.engine)) {
        where = config.name.length > 0 ? config.name : config.engine;
      }
    } catch (e) {
      // On this device.
    }
    return ctx.resourceManager.getStringByNameSync('ask_reads', ctx.resourceManager.getStringByNameSync('ask_the_selection'),
      where);
  }

  private ask(question: string): void {
    const ai = this.ai;
    const chat = this.chat;
    if (ai === undefined || chat === undefined || this.streaming) {
      return;
    }
    this.answer = '';
    this.streaming = true;
    try {
      const plan = chat.prepareSelection(this.path, this.text, null, question, AiKeys.keyFor(ai, 'ask'));
      this.plan = plan;
      if (plan.needsConsent) {
        this.confirm(plan);
      } else {
        this.run(plan);
      }
    } catch (e) {
      this.fail(e as Object);
    }
  }

  /** An external engine: what goes out, and Send or Cancel; nothing leaves before Send. */
  private confirm(plan: AiPlan): void {
    const ctx = getContext(this);
    promptAction.showDialog(inkDialog({
      title: ctx.resourceManager.getStringByNameSync('ai_consent_intro'),
      message: `${plan.preview()}\n\n${ctx.resourceManager.getStringByNameSync('ai_tokens', plan.tokensToSend())}`,
      buttons: [
        { text: $r('app.string.ai_cancel'), color: inkColors(this.colorMode).accent },
        { text: $r('app.string.ai_send'), color: inkColors(this.colorMode).accent }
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
    this.streaming = false;
    plan.run('cancel', null).catch(() => {
    });
    promptAction.showToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
  }

  private run(plan: AiPlan): void {
    plan.run('send', (text: string) => {
      this.answer += text;
    }).then((o: AiOutcome) => {
      this.answer = o.text;
      this.streaming = false;
    }).catch((e: Error) => {
      this.fail(e);
    });
  }

  private fail(e: Object): void {
    this.streaming = false;
    const f: AiFailure = failureOf(e);
    if (f.kind === 'noConsent') {
      promptAction.showToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
      return;
    }
    promptAction.showToast({ message: f.detail.length > 0 ? f.detail : getContext(this).resourceManager
      .getStringByNameSync('toast_failed'), duration: Motion.toastHold });
  }
}
