// SPDX-License-Identifier: GPL-3.0-or-later

import { pasteboard } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import {
  AiAssistant,
  AiChat,
  AiNotice,
  AiOutcome,
  AiPart,
  AiPassage,
  AiPlan,
  AiSummaryFormat,
  AiTurn
} from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { aiOf, AiKeys } from './AiDevice';
import { AiFailure, failureOf, isExternal, isMostlyRtl, passageName, stem } from './AiModel';
import { aiTextMenu } from './AiTextMenu';
import { InkButton, InkButtonVariant, InkCheckbox, InkTextField } from 'inkdesign';

/** One choice of a segmented row. */
class AiChoice {
  id: string;
  label: Resource;

  constructor(id: string, label: Resource) {
    this.id = id;
    this.label = label;
  }
}

const FORMATS: AiChoice[] = [
  new AiChoice('short', $r('app.string.ai_short')),
  new AiChoice('key-points', $r('app.string.ai_key_points')),
  new AiChoice('detailed', $r('app.string.ai_detailed')),
  new AiChoice('action-items', $r('app.string.ai_action_items'))
];

const SCOPES: AiChoice[] = [
  new AiChoice('note', $r('app.string.ai_this_note')),
  new AiChoice('folder', $r('app.string.ai_this_folder')),
  new AiChoice('library', $r('app.string.ai_everything'))
];

/** One question of a chat. */
export class AskEntry {
  id: number;
  question: string;
  outcome: AiOutcome | null = null;
  error: string = '';
  external: boolean = false;

  constructor(id: number, question: string) {
    this.id = id;
    this.question = question;
  }
}

/**
 * The AI panel in a sheet (AUD-16, AUD-17, AUD-20): mode 'summary' summarizes the item at path,
 * mode 'ask' chats about it, its folder or the library. Before text leaves the device the panel
 * shows the consent step: the connection, the tokens, the passages and the exact text.
 */
@Component
export struct AiPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop mode: string = 'summary';
  @Prop path: string = '';
  @Prop folder: string = '';
  /** A Markdown note open in an editor: Insert puts the summary there. */
  @Prop canInsert: boolean = false;
  onOpen: (p: AiPassage) => void = () => {
  };
  onInsert: (markdown: string) => void = () => {
  };
  onClose: () => void = () => {
  };

  /** idle, preparing, consent, running, done or failed. */
  @State stage: string = 'idle';
  @State format: string = 'key-points';
  @State scope: string = 'note';
  @State streamed: string = '';
  @State outcome: AiOutcome | null = null;
  @State notices: AiNotice[] = [];
  @State failure: string = '';
  @State failedExternally: boolean = false;
  @State engineLabel: string = '';
  @State external: boolean = false;
  @State passages: AiPassage[] = [];
  @State left: string[] = [];
  @State tokens: number = 0;
  @State preview: string = '';
  @State showsText: boolean = false;
  @State question: string = '';
  @State entries: AskEntry[] = [];
  @State savedAs: string = '';
  @State partsDone: number = 0;
  private ai: AiAssistant | undefined = undefined;
  private plan: AiPlan | undefined = undefined;
  private chat: AiChat | undefined = undefined;
  /** Continue in Ask (flow 14 S4): the chat the Ask card began, carried on here. */
  startChat: AiChat | undefined = undefined;
  private nextId: number = 1;
  private off: boolean = true;

  aboutToAppear(): void {
    this.ai = aiOf(appLibrary(getContext(this)));
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      const s = ai.settings();
      this.format = s.summaryFormat;
      this.scope = this.path.length === 0 && s.askScope === 'note' ? 'folder' : s.askScope;
      const config = ai.engineConfig(this.mode === 'ask' ? 'ask' : 'summarize');
      this.off = config.engine === 'off';
      this.external = isExternal(config.engine);
      this.engineLabel = config.name.length > 0 ? config.name : config.engine;
      this.chat = this.startChat ?? ai.newChat();
      if (this.startChat !== undefined) {
        // The questions and answers so far, as if asked here.
        this.entries = this.startChat.turns().map((t: AiTurn) => {
          const e = new AskEntry(this.nextId++, t.question);
          e.outcome = t.outcome;
          e.external = t.outcome.engine.external;
          return e;
        });
      }
    } catch (e) {
      this.fail(e as Object);
    }
    if (this.mode === 'summary' && !this.off) {
      this.summarize();
    }
  }

  aboutToDisappear(): void {
    this.plan?.stop();
  }

  build() {
    Column({ space: Spacing.s4 }) {
      Row({ space: Spacing.s2 }) {
        Text(this.mode === 'ask' ? $r('app.string.ai_ask') : $r('app.string.ai_summary'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        if (this.mode === 'ask') {
          InkButton({
            label: $r('app.string.ai_new_chat'),
            variant: InkButtonVariant.QUIET,
            onTap: () => this.newChat()
          })
          InkButton({
            label: $r('app.string.ai_save_as_note'),
            variant: InkButtonVariant.QUIET,
            available: this.entries.length > 0,
            onTap: () => this.saveChat()
          })
        }
      }
      .width('100%')

      // Flow 5 R13 (Ali, 26 Nov 2026): the engine shows only when a key or server is set up (the work leaves the
      // device); on-device answers need no chip.
      if (this.external) {
        this.engineChip()
      }

      if (this.ai === undefined || this.off) {
        this.banner($r('app.string.ai_is_off'), false)
      } else if (this.stage === 'consent') {
        this.consentStep()
      } else if (this.mode === 'summary') {
        this.summaryBody()
      } else {
        this.askBody()
      }
    }
    .width('100%')
    .padding({ left: Spacing.s6, right: Spacing.s6, top: Spacing.s4, bottom: Spacing.s6 })
    .alignItems(HorizontalAlign.Start)
  }

  // Parts

  @Builder
  engineChip() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: this.external ? IconPaths.cloud : IconPaths.device, iconSize: 18,
        color: this.external ? this.c().accent : this.c().onSurfaceMuted })
      Text(this.engineLabel)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.external) {
        Text($r('app.string.ai_leaves_device'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .padding({ left: Spacing.s3, right: Spacing.s3, top: 6, bottom: 6 })
    .borderRadius(Radius.full)
    .border({ width: 1, color: this.c().outline })
    .backgroundColor(this.c().surfaceRaised)
    .id('aiEngine')
  }

  @Builder
  banner(text: ResourceStr, danger: boolean) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.info, iconSize: 22, color: danger ? this.c().danger : this.c().onSurfaceMuted })
      Text(text)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
    .borderRadius(Radius.l)
    .backgroundColor(danger ? this.c().dangerContainer : this.c().surfaceSunken)
  }

  @Builder
  segments(choices: AiChoice[], current: string, enabled: boolean, onPick: (id: string) => void) {
    Row({ space: 2 }) {
      ForEach(choices, (choice: AiChoice) => {
        Text(choice.label)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.callout)
          .fontColor(current === choice.id ? this.c().onAccentContainer : this.c().onSurface)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .layoutWeight(1)
          .height(Size.hitTarget - 8)
          .borderRadius(Radius.m)
          .backgroundColor(current === choice.id ? this.c().accentContainer : Color.Transparent)
          .opacity(enabled ? 1 : 0.5)
          .onClick(() => {
            if (enabled) {
              onPick(choice.id);
            }
          })
          .id(`ai-${choice.id}`)
      }, (choice: AiChoice) => choice.id)
    }
    .width('100%')
    .padding(2)
    .borderRadius(Radius.m + 2)
    .backgroundColor(this.c().surfaceSunken)
  }

  @Builder
  noticeRows() {
    ForEach(this.notices, (n: AiNotice) => {
      if (n.kind === 'shortText') {
        this.banner($r('app.string.ai_short_text'), false)
      } else if (n.kind === 'keywordsOnly') {
        this.banner($r('app.string.ai_keywords_only'), false)
      } else if (n.kind === 'excluded') {
        this.banner($r('app.string.ai_private_left_out', n.count), false)
      } else if (n.kind === 'inParts' && this.mode === 'summary') {
        this.banner($r('app.string.ai_in_parts', n.count), false)
      }
    }, (n: AiNotice) => `${n.kind}-${n.count}`)
  }

  @Builder
  primaryButton(label: Resource, enabled: boolean, id: string, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.PRIMARY,
      available: enabled,
      controlId: id,
      onTap: action
    })
  }

  @Builder
  secondaryButton(label: Resource, enabled: boolean, id: string, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.SECONDARY,
      available: enabled,
      controlId: id,
      onTap: action
    })
  }

  @Builder
  progress(label: Resource) {
    Row({ space: Spacing.s3 }) {
      LoadingProgress().width(22).height(22).color(this.c().accent)
      Text(label).fontSize(TypeSize.body).fontColor(this.c().onSurface)
    }
  }

  @Builder
  summaryBody() {
    this.segments(FORMATS, this.format, this.stage !== 'running' && this.stage !== 'preparing',
      (id: string) => this.pickFormat(id))
    this.noticeRows()
    if (this.stage === 'preparing') {
      this.progress($r('app.string.ai_gathering'))
    } else if (this.stage === 'running') {
      if (this.partsDone > 0) {
        this.progress($r('app.string.ai_part_of', this.partsDone, this.partsTotal()))
      } else {
        this.progress($r('app.string.ai_writing'))
      }
      if (this.streamed.length > 0) {
        Text(this.streamed)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .width('100%')
      }
    } else if (this.stage === 'failed') {
      this.banner(this.failure, true)
      Row({ space: Spacing.s2 }) {
        this.secondaryButton($r('app.string.ai_try_again'), true, 'aiRetry', () => this.summarize())
      }
    } else if (this.stage === 'done' && this.outcome !== null) {
      if (this.outcome.notFound || this.outcome.parts.length === 0) {
        Text(this.format === 'action-items' ? $r('app.string.ai_no_action_items') : $r('app.string.ai_no_summary'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
      } else {
        this.answer(this.outcome)
      }
      Row({ space: Spacing.s2 }) {
        this.secondaryButton($r('app.string.ai_copy'), true, 'aiCopy', () => this.copy())
        Blank()
        this.secondaryButton($r('app.string.ai_insert_new'), true, 'aiInsertNew', () => this.insertAsNote())
        if (this.canInsert) {
          this.primaryButton($r('app.string.ai_insert'), true, 'aiInsert', () => this.insert())
        }
      }
      .width('100%')
    } else if (this.stage === 'idle') {
      Text($r('app.string.ai_nothing_sent'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurfaceMuted)
      this.primaryButton($r('app.string.ai_summarize'), true, 'aiSummarize', () => this.summarize())
    }
    if (this.stage === 'running') {
      this.secondaryButton($r('app.string.ai_stop'), true, 'aiStop', () => this.plan?.stop())
    }
    if (this.savedAs.length > 0) {
      this.banner($r('app.string.ai_saved_as', stem(this.savedAs)), false)
    }
  }

  @Builder
  askBody() {
    this.segments(this.path.length === 0 ? SCOPES.slice(1) : SCOPES, this.scope, this.stage !== 'running',
      (id: string) => {
        this.scope = id;
      })
    this.noticeRows()
    if (this.entries.length === 0) {
      Text($r('app.string.ai_ask_intro'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
    }
    ForEach(this.entries, (entry: AskEntry, i: number) => {
      Column({ space: Spacing.s3 }) {
        Row() {
          Blank()
          Text(entry.question)
            .fontSize(TypeSize.body)
            .fontColor(this.c().onAccentContainer)
            .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
            .borderRadius(Radius.l)
            .backgroundColor(this.c().accentContainer)
            .constraintSize({ maxWidth: '85%' })
        }
        .width('100%')
        Row({ space: Spacing.s2 }) {
          InkIcon({ path: entry.external ? IconPaths.cloud : IconPaths.device, iconSize: 20,
            color: entry.external ? this.c().accent : this.c().onSurfaceMuted })
            .accessibilityText(entry.external ? $r('app.string.ai_answered_external') :
            $r('app.string.ai_answered_local'))
          Column() {
            if (entry.error.length > 0) {
              this.banner(entry.error, true)
            } else if (entry.outcome !== null && entry.outcome.notFound) {
              Text($r('app.string.ai_not_in_notes'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurfaceMuted)
            } else if (entry.outcome !== null) {
              this.answer(entry.outcome)
            } else if (i === this.entries.length - 1 && this.streamed.length > 0) {
              Text(this.streamed)
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
            } else {
              LoadingProgress().width(20).height(20).color(this.c().accent)
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }
      .width('100%')
    }, (entry: AskEntry) => `${entry.id}-${entry.outcome === null ? 0 : 1}-${entry.error.length}`)
    if (this.savedAs.length > 0) {
      this.banner($r('app.string.ai_saved_as', stem(this.savedAs)), false)
    }
    Row({ space: Spacing.s2 }) {
      InkTextField({
        value: this.question,
        placeholder: $r('app.string.ai_ask_question'),
        controlId: 'aiQuestion',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.question = v;
        },
        onDone: () => this.ask()
      })
        .layoutWeight(1)
      if (this.stage === 'running' || this.stage === 'preparing') {
        this.secondaryButton($r('app.string.ai_stop'), true, 'aiStop', () => this.plan?.stop())
      } else {
        this.primaryButton($r('app.string.ai_ask'), this.question.trim().length > 0, 'aiAskSend', () => this.ask())
      }
    }
    .width('100%')
  }

  @Builder
  answer(o: AiOutcome) {
    Column({ space: Spacing.s3 }) {
      ForEach(o.parts, (part: AiPart, i: number) => {
        Row({ space: Spacing.s2 }) {
          if (part.style === 'bullet') {
            Text('•').fontColor(this.c().onSurfaceMuted)
          } else if (part.style === 'task') {
            Text('☐').fontColor(this.c().onSurfaceMuted)
          }
          Column({ space: 2 }) {
            Text(part.text)
              .fontSize(part.style === 'heading' ? TypeSize.headline : TypeSize.body)
              .fontWeight(part.style === 'heading' ? FontWeights.headline : FontWeights.body)
              .fontColor(this.c().onSurface)
              .width('100%')
            if (part.refs.length > 0 && this.showRefs()) {
              Row({ space: Spacing.s1 }) {
                ForEach(part.refs, (n: number) => {
                  Text(`${n}`)
                    .fontSize(TypeSize.caption)
                    .fontColor(this.c().onAccentContainer)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(Radius.full)
                    .backgroundColor(this.c().accentContainer)
                    .accessibilityText($r('app.string.ai_source_n', n))
                    .onClick(() => this.openRef(o, n))
                }, (n: number) => `${n}`)
              }
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (part: AiPart, i: number) => `${i}`)
      if (o.finish === 'interrupted') {
        Text($r('app.string.ai_interrupted')).fontSize(TypeSize.footnote).fontColor(this.c().warning)
      } else if (o.finish === 'stopped') {
        Text($r('app.string.ai_stopped')).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      }
      if (o.noSource) {
        this.banner($r('app.string.ai_no_source'), false)
      }
      if (o.sources.length > 0) {
        Text($r('app.string.ai_sources'))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.caption)
          .fontColor(this.c().onSurfaceMuted)
        ForEach(o.sources, (p: AiPassage) => {
          Row({ space: Spacing.s3 }) {
            Text(`${p.n}`)
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onAccentContainer)
              .textAlign(TextAlign.Center)
              .width(24)
              .height(24)
              .borderRadius(12)
              .backgroundColor(this.c().accentContainer)
            Column({ space: 2 }) {
              Text(this.passageLabel(p))
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.callout)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(p.text)
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(Spacing.s3)
          .borderRadius(Radius.m)
          .border({ width: 1, color: this.c().outline })
          .backgroundColor(this.c().surfaceRaised)
          .accessibilityDescription($r('app.string.ai_opens_spot'))
          .onClick(() => this.onOpen(p))
        }, (p: AiPassage) => p.id)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .direction(isMostlyRtl(o.text) ? Direction.Rtl : Direction.Ltr)
  }

  @Builder
  consentStep() {
    Text($r('app.string.ai_send_q'))
      .fontSize(TypeSize.headline)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurface)
    Text($r('app.string.ai_consent_intro'))
      .fontSize(TypeSize.subhead)
      .fontColor(this.c().onSurfaceMuted)
    Column({ space: 2 }) {
      Text($r('app.string.ai_about_tokens', this.tokens))
        .fontSize(TypeSize.headline)
        .fontColor(this.c().onSurface)
        .id('aiConsentTokens')
      Text($r('app.string.ai_may_charge'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
    .alignItems(HorizontalAlign.Start)
    if (this.passages.length > 1) {
      Text($r('app.string.ai_passages'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
      Column() {
        ForEach(this.passages, (p: AiPassage, i: number) => {
          if (i > 0) {
            Divider().color(this.c().outline)
          }
          Row({ space: Spacing.s3 }) {
            InkCheckbox({
              isOn: this.left.indexOf(p.id) < 0,
              label: this.passageLabel(p),
              onToggle: (on: boolean) => this.include(p.id, on)
            })
            Column({ space: 2 }) {
              Text(this.passageLabel(p))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(p.text)
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text($r('app.string.ai_tokens', p.tokens))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
          }
          .width('100%')
          .padding(Spacing.s3)
        }, (p: AiPassage) => p.id)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surface)
    }
    Text($r('app.string.ai_show_text'))
      .fontSize(TypeSize.subhead)
      .fontColor(this.c().accent)
      .onClick(() => {
        this.showsText = !this.showsText;
      })
      .id('aiConsentPreview')
    if (this.showsText) {
      Text(this.preview)
        .fontSize(TypeSize.footnote)
        .fontFamily('monospace')
        .fontColor(this.c().onSurface)
        .width('100%')
        .padding(Spacing.s3)
        .borderRadius(Radius.m)
        .backgroundColor(this.c().surfaceSunken)
    }
    Text($r('app.string.ai_no_local'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
    Row({ space: Spacing.s2 }) {
      this.secondaryButton($r('app.string.ai_cancel'), true, 'aiConsentCancel', () => this.decline())
      Blank()
      // Flow 5 R12 (Ali, 26 Nov 2026): no "Do it locally" until the core can run this one locally on request; it
      // did the same as Cancel.
      this.primaryButton($r('app.string.ai_send'), this.left.length < this.passages.length || this.passages.length === 0,
        'aiConsentSend', () => this.send())
    }
    .width('100%')
  }

  // Actions

  private pickFormat(id: string): void {
    if (this.format === id) {
      return;
    }
    this.format = id;
    if (this.stage !== 'consent') {
      this.summarize();
    }
  }

  private summarize(): void {
    const ai = this.ai;
    if (ai === undefined || this.path.length === 0) {
      return;
    }
    this.stage = 'preparing';
    this.streamed = '';
    this.outcome = null;
    this.partsDone = 0;
    this.savedAs = '';
    try {
      const plan = ai.prepareSummary(this.path, null, null, this.format as AiSummaryFormat,
        AiKeys.keyFor(ai, 'summarize'));
      this.takePlan(plan);
    } catch (e) {
      this.fail(e as Object);
    }
  }

  private ask(): void {
    const ai = this.ai;
    const chat = this.chat;
    const q = this.question.trim();
    if (ai === undefined || chat === undefined || q.length === 0 || this.stage === 'running') {
      return;
    }
    this.question = '';
    this.streamed = '';
    this.savedAs = '';
    const entry = new AskEntry(this.nextId++, q);
    this.entries = this.entries.concat([entry]);
    this.stage = 'preparing';
    const path = this.scope === 'note' ? this.path : this.scope === 'folder' ? this.folder : '';
    chat.prepare(q, this.scope, path, AiKeys.keyFor(ai, 'ask')).then((plan: AiPlan) => {
      this.takePlan(plan);
    }).catch((e: Error) => {
      this.fail(e);
    });
  }

  private takePlan(plan: AiPlan): void {
    this.plan = plan;
    try {
      this.notices = plan.notices();
      const info = plan.engine();
      this.external = info.external;
      this.engineLabel = info.name.length > 0 ? info.name : info.engine;
      if (plan.needsConsent) {
        this.passages = plan.passages();
        this.left = [];
        this.tokens = plan.tokensToSend();
        this.preview = plan.preview();
        this.showsText = false;
        this.stage = 'consent';
      } else {
        this.send();
      }
    } catch (e) {
      this.fail(e as Object);
    }
  }

  private include(id: string, on: boolean): void {
    const plan = this.plan;
    if (plan === undefined) {
      return;
    }
    plan.setIncluded(id, on);
    this.left = on ? this.left.filter((x: string) => x !== id) : this.left.concat([id]);
    this.tokens = plan.tokensToSend();
    this.preview = plan.preview();
  }

  /** "Send", or the run of a local engine. */
  private send(): void {
    const plan = this.plan;
    if (plan === undefined) {
      return;
    }
    this.stage = 'running';
    this.streamed = '';
    const external = this.external;
    plan.run('send', (text: string) => {
      this.streamed += text;
    }).then((o: AiOutcome) => {
      this.finish(o, external);
    }).catch((e: Error) => {
      this.failedExternally = external;
      this.fail(e);
    });
  }

  /** "Cancel" on the consent step: nothing is sent, and the log says so. */
  private decline(): void {
    const plan = this.plan;
    this.stage = 'idle';
    if (plan !== undefined) {
      plan.run('cancel', null).catch(() => {
      });
    }
    if (this.mode === 'ask' && this.entries.length > 0) {
      this.entries = this.entries.slice(0, this.entries.length - 1);
    }
    promptAction.showToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
  }

  private finish(o: AiOutcome, external: boolean): void {
    if (this.mode === 'ask') {
      const last = this.entries.length - 1;
      if (last >= 0) {
        const done = new AskEntry(this.entries[last].id, this.entries[last].question);
        done.outcome = o;
        done.external = external;
        const next = this.entries.slice(0, last);
        next.push(done);
        this.entries = next;
      }
      this.streamed = '';
      this.stage = 'idle';
      try {
        if (this.ai !== undefined && this.ai.settings().saveChats) {
          this.saveChat();
        }
      } catch (e) {
        // Saving is a convenience; the chat is still on screen.
      }
    } else {
      this.outcome = o;
      this.stage = 'done';
    }
  }

  private fail(e: Object): void {
    const f: AiFailure = failureOf(e);
    const text = this.failureText(f);
    if (this.mode === 'ask' && this.entries.length > 0) {
      const last = this.entries.length - 1;
      const failed = new AskEntry(this.entries[last].id, this.entries[last].question);
      failed.error = text;
      const next = this.entries.slice(0, last);
      next.push(failed);
      this.entries = next;
      this.stage = 'idle';
    } else {
      this.failure = text;
      this.stage = 'failed';
    }
  }

  private failureText(f: AiFailure): string {
    const ctx = getContext(this);
    try {
      if (f.kind === 'noConsent') {
        return ctx.resourceManager.getStringByNameSync('ai_nothing_sent');
      }
      if (f.kind === 'http') {
        return ctx.resourceManager.getStringByNameSync('ai_http_error', f.status, f.detail);
      }
      if (f.kind === 'network') {
        return ctx.resourceManager.getStringByNameSync('ai_cant_reach', f.detail);
      }
    } catch (e) {
      // Fall back to the core's text.
    }
    return f.detail;
  }

  private newChat(): void {
    this.chat?.clear();
    this.chat = this.ai?.newChat();
    this.entries = [];
    this.notices = [];
    this.savedAs = '';
  }

  private saveChat(): void {
    const chat = this.chat;
    if (chat === undefined || this.entries.length === 0) {
      return;
    }
    try {
      const notFound = getContext(this).resourceManager.getStringByNameSync('ai_not_in_notes');
      this.savedAs = chat.save(this.entries[0].question.substring(0, 60), notFound);
    } catch (e) {
      promptAction.showToast({ message: failureOf(e as Object).detail, duration: Motion.toastHold });
    }
  }

  private copy(): void {
    const o = this.outcome;
    if (o === null) {
      return;
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, o.text);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      promptAction.showToast({ message: $r('app.string.ai_copied'), duration: Motion.toastHold });
    }).catch(() => {
    });
  }

  private summaryTitle(): string {
    try {
      return getContext(this).resourceManager.getStringByNameSync('ai_summary');
    } catch (e) {
      return 'Summary';
    }
  }

  private insert(): void {
    const plan = this.plan;
    if (plan === undefined) {
      return;
    }
    try {
      const md = plan.summaryMarkdown(this.summaryTitle(), this.showRefs());
      if (md !== null) {
        this.onInsert(md);
        this.onClose();
      }
    } catch (e) {
      promptAction.showToast({ message: failureOf(e as Object).detail, duration: Motion.toastHold });
    }
  }

  private insertAsNote(): void {
    const plan = this.plan;
    if (plan === undefined) {
      return;
    }
    try {
      const title = getContext(this).resourceManager.getStringByNameSync('ai_summary_of', stem(this.path));
      this.savedAs = plan.summaryNote(this.path, title);
    } catch (e) {
      promptAction.showToast({ message: failureOf(e as Object).detail, duration: Motion.toastHold });
    }
  }

  private openRef(o: AiOutcome, n: number): void {
    const p = o.sources.find((s: AiPassage) => s.n === n);
    if (p !== undefined) {
      this.onOpen(p);
    }
  }

  private passageLabel(p: AiPassage): string {
    if (p.anchor.kind === 'page' || p.anchor.kind === 'docPage') {
      try {
        return getContext(this).resourceManager.getStringByNameSync('ai_page_of_name', stem(p.path), p.anchor.page + 1);
      } catch (e) {
        return stem(p.path);
      }
    }
    return passageName(p);
  }

  private partsTotal(): number {
    const n = this.notices.find((x: AiNotice) => x.kind === 'inParts');
    return n === undefined ? 0 : n.count;
  }

  private showRefs(): boolean {
    try {
      return this.ai === undefined ? true : this.ai.settings().showSourceRefs;
    } catch (e) {
      return true;
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
