// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { i18n } from '@kit.LocalizationKit';
import { textToSpeech } from '@kit.CoreSpeechKit';
import { AiAssistant, AiOutcome, AiPlan, AiVoice, InkLibrary } from 'libinkstead_ohos.so';
import { aiOf, AiKeys } from '../ai/AiDevice';
import { failureOf } from '../ai/AiModel';
import { aiShows } from '../ai/AiSwitches';
import { AppSettings } from '../common/AppSettings';
import { appLibrary } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { inkDialog, inkToast, lockedDialog } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { conversationVoices, pickVoice, scriptOfMarkdown } from './ListenCore';
import {
  baseLanguage,
  conversationVoice,
  canReadAloud,
  LISTEN_SPEEDS,
  listenClock,
  listenElapsed,
  listenFraction,
  listenSeconds,
  listenSpeedAt,
  listenSpeedIndex,
  listenSpeedLabel,
  listenSubtitle,
  listenTag,
  personOf,
  speakerNumber,
  utteranceLanguage,
  utterancesOf,
  voiceId
} from './ListenText';
import { ListenUtterance, NoteSpeaker } from './NoteSpeaker';
import { saveSpoken, SpokenTarget } from './SpokenSave';
import {
  InkButton,
  InkButtonVariant,
  InkIcon,
  InkPlayButton,
  InkSegment,
  InkSegmentedControl,
  InkSidePanelHeader,
  InkSwitchRow
} from 'inkdesign';

/**
 * Listen to a note (AUD-26; design f5-m12 "Listen to a note", "Listen as a conversation"): the note read aloud with
 * the device's own voices, at 1×, 1.25× or 1.5×. Reading aloud is not an AI feature: the core writes the script
 * (headings, lists and formulas said in words) and NoteSpeaker reads it with the voice the core picks among this
 * device's. "As a conversation" needs AI and its Listen switch: the engine writes a dialogue from the notes (after
 * the consent dialog when the engine is external), read with two system voices. "Save as recording" keeps the
 * spoken version with the notebook, or next to a Markdown note.
 *
 * Beside the page from md up, a bottom sheet on a phone (the editor decides). With `markdown`, a note view is read
 * as it is ("Key points · Pendulum lab"); the conversation is written from the whole note only.
 *
 * Provisional (as on iPad): the times are estimates at 160 words a minute; the voice row is a label only.
 */
@Component
export struct ListenPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The note or notebook read. */
  @Prop path: string = '';
  @Prop title: string = '';
  /** The notebook's id for Save as recording; empty for a Markdown note. */
  @Prop notebookId: string = '';
  /** A note view's Markdown to read instead of the note (Listen in the Views panel), and its name. */
  @Prop markdown: string = '';
  @Prop viewName: string = '';
  /** Bumped by the editor when Listen opens again with another note or view: start over. */
  @Prop @Watch('reset') openCount: number = 0;
  onClose: () => void = () => {
  };
  /** A spoken version was kept as a recording of the notebook (its id), or next to the note (its path). */
  onSaved: (idOrPath: string) => void = () => {
  };

  @State script: ListenUtterance[] = [];
  /** The piece being read, or read next. */
  @State index: number = 0;
  @State playing: boolean = false;
  @State speed: number = 1;
  @State conversation: boolean = false;
  @State preparing: boolean = false;
  @State saving: boolean = false;
  @State failure: string = '';
  @State voiceLine: string = '';
  private ai: AiAssistant | undefined = undefined;
  private library: InkLibrary | undefined = undefined;
  private plan: AiPlan | undefined = undefined;
  private speaker: NoteSpeaker = new NoteSpeaker();
  /** Where speak() started in the script; the speaker counts from there. */
  private startIndex: number = 0;
  private noteLang: string = 'en';
  private region: string = '';
  /** This device's voices per language of the script, read before it is spoken. */
  private voices: Map<string, AiVoice[]> = new Map();

  aboutToAppear(): void {
    const ctx = getContext(this);
    this.library = appLibrary(ctx);
    this.ai = aiOf(this.library);
    this.noteLang = baseLanguage(AppSettings.localeTag());
    if (this.noteLang.length === 0) {
      this.noteLang = 'en';
    }
    try {
      this.region = i18n.System.getSystemRegion();
    } catch (e) {
      this.region = '';
    }
    this.voiceLine = this.systemVoiceLine();
    this.speaker.onUtterance = (i: number) => {
      this.index = Math.min(this.script.length, this.startIndex + i);
    };
    this.speaker.onFinish = () => {
      this.playing = false;
      this.index = 0;
    };
    this.speaker.onNoVoice = () => {
      this.playing = false;
      this.failure = this.str('listen_no_voice');
    };
  }

  aboutToDisappear(): void {
    this.plan?.stop();
    this.speaker.shutdown();
  }

  /** Listen opened again (another note or view): what was read before is dropped. */
  reset(): void {
    this.speaker.stop();
    this.plan?.stop();
    this.plan = undefined;
    this.script = [];
    this.index = 0;
    this.playing = false;
    this.conversation = false;
    this.preparing = false;
    this.failure = '';
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }

  build() {
    Column() {
      InkSidePanelHeader({
        title: $r('app.string.listen_title'),
        closeLabel: $r('app.string.close'),
        controlId: 'listenClose',
        onClose: () => this.close()
      })
      Scroll() {
        Column({ space: Spacing.s4 }) {
          if (this.conversation) {
            this.conversationBody()
          } else {
            this.player()
            this.options()
          }
          if (this.failure.length > 0) {
            Text(this.failure)
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().danger)
              .width('100%')
              .id('listenFailure')
          }
          InkButton({
            label: $r('app.string.listen_save'),
            variant: InkButtonVariant.SECONDARY,
            available: !this.saving && !this.preparing,
            fill: true,
            controlId: 'listenSave',
            onTap: () => this.saveAsRecording()
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s4 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .id('listenPanel')
  }

  /** The note's title, how far along and how long, and Play or Pause (f5-m12's card). */
  @Builder
  player() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.speaker, color: this.c().onSurfaceMuted, iconSize: 18 })
        Text(listenSubtitle(this.title, this.viewName))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .id('listenSubtitle')
      }
      .width('100%')
      Progress({ value: this.fraction() * 100, total: 100, type: ProgressType.Linear })
        .color(this.c().accent)
        .backgroundColor(this.c().outline)
        .width('100%')
        .direction(Direction.Ltr)
        .accessibilityLevel('no')
      // Times read left to right in Arabic too, as the progress bar does.
      Row() {
        Text(listenClock(this.elapsed()))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
        Blank()
        Text(listenClock(this.total()))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      .direction(Direction.Ltr)
      .accessibilityGroup(true)
      .accessibilityText(this.str2('listen_of', listenClock(this.elapsed()), listenClock(this.total())))
      .id('listenTimes')
      Row({ space: Spacing.s3 }) {
        InkPlayButton({
          playing: this.playing,
          playLabel: $r('app.string.audio_play'),
          pauseLabel: $r('app.string.audio_pause'),
          available: !this.preparing,
          controlId: 'listenPlay',
          onPlay: () => this.toggle()
        })
        if (this.preparing) {
          LoadingProgress().width(24).height(24).color(this.c().accent)
        }
      }
      .justifyContent(FlexAlign.Center)
      .width('100%')
    }
    .width('100%')
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceSunken)
  }

  /** Speed, As a conversation and the voice (f5-m12's rows). */
  @Builder
  options() {
    Column({ space: Spacing.s3 }) {
      this.speedRow()
      if (this.conversationAllowed()) {
        InkSwitchRow({
          title: $r('app.string.listen_conversation'),
          hint: $r('app.string.listen_conversation_hint'),
          isOn: this.conversation,
          available: !this.preparing,
          controlId: 'listenConversation',
          onToggle: (on: boolean) => {
            if (on) {
              this.makeConversation();
            }
          }
        })
        if (this.preparing) {
          Text($r('app.string.listen_writing'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
            .id('listenWriting')
        }
      }
      Row({ space: Spacing.s3 }) {
        Text($r('app.string.listen_voice'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Blank()
        Text(this.voiceLine)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .accessibilityGroup(true)
      .id('listenVoice')
    }
    .width('100%')
  }

  @Builder
  speedRow() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.listen_speed'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
      InkSegmentedControl({
        segments: LISTEN_SPEEDS.map((s: number) => new InkSegment(listenSpeedLabel(s))),
        selected: listenSpeedIndex(this.speed),
        onSelect: (i: number) => this.setSpeed(listenSpeedAt(i))
      })
        .id('listenSpeed')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** "Playing · 1:12 of 4:30", the lines as Voice 1 and Voice 2, and how it was written (f5-m12). */
  @Builder
  conversationBody() {
    Row({ space: Spacing.s3 }) {
      InkPlayButton({
        playing: this.playing,
        playLabel: $r('app.string.audio_play'),
        pauseLabel: $r('app.string.audio_pause'),
        available: !this.preparing,
        controlId: 'listenPlay',
        onPlay: () => this.toggle()
      })
      Text(this.str2('listen_playing', listenClock(this.elapsed()), listenClock(this.total())))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
        .id('listenPlaying')
    }
    .width('100%')
    Column({ space: Spacing.s3 }) {
      ForEach(this.script, (u: ListenUtterance, i: number) => {
        Column({ space: 2 }) {
          Text(this.speakerLabel(u))
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.headline)
            .fontColor(i === this.index ? this.c().accent : this.c().onSurfaceMuted)
          Text(u.text)
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .accessibilityGroup(true)
        .id(`listenLine${i}`)
      }, (u: ListenUtterance, i: number) => `${i}:${u.speaker}:${u.text}`)
    }
    .width('100%')
    .id('listenConversationText')
    Text($r('app.string.listen_footnote'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
    this.speedRow()
    if (this.conversationAllowed()) {
      InkSwitchRow({
        title: $r('app.string.listen_conversation'),
        hint: $r('app.string.listen_conversation_hint'),
        isOn: true,
        available: !this.preparing,
        controlId: 'listenConversation',
        onToggle: (on: boolean) => {
          if (!on) {
            this.readTheNote();
          }
        }
      })
    }
  }

  // Times

  private total(): number {
    return listenSeconds(this.script, this.speed);
  }

  private elapsed(): number {
    return listenElapsed(this.script, this.index, this.speed);
  }

  private fraction(): number {
    return listenFraction(this.elapsed(), this.total());
  }

  private speakerLabel(u: ListenUtterance): string {
    return getContext(this).resourceManager.getStringByNameSync('listen_speaker', speakerNumber(u));
  }

  /** "System, English": the voice of the note's language. */
  private systemVoiceLine(): string {
    let name = this.noteLang;
    try {
      name = i18n.System.getDisplayLanguage(this.noteLang, AppSettings.languageTag(), true);
    } catch (e) {
      name = this.noteLang;
    }
    return getContext(this).resourceManager.getStringByNameSync('listen_voice_system', name);
  }

  // Play

  private close(): void {
    this.speaker.stop();
    this.playing = false;
    this.onClose();
  }

  private async toggle(): Promise<void> {
    if (this.playing) {
      this.speaker.stop();
      this.playing = false;
      return;
    }
    if (this.script.length === 0) {
      this.load();
    }
    if (this.script.length === 0) {
      return;
    }
    await this.start(this.index);
  }

  /** The script: the note's (the core's `listenScript`), or the view's Markdown. */
  private load(): void {
    this.failure = '';
    let script: ListenUtterance[] = [];
    try {
      if (this.markdown.length > 0) {
        script = scriptOfMarkdown(this.markdown, this.noteLang);
      } else if (this.ai !== undefined && typeof this.ai.listenScript === 'function') {
        script = utterancesOf(this.ai.listenScript(this.path));
      }
    } catch (e) {
      this.failure = this.failureText(e as Object);
      return;
    }
    this.index = 0;
    this.script = script;
    if (script.length === 0) {
      this.failure = this.str('listen_nothing');
    }
  }

  private async start(at: number): Promise<void> {
    this.failure = '';
    if (!canReadAloud(this.script, this.noteLang)) {
      this.failure = this.str('listen_no_voice');
      return;
    }
    this.startIndex = Math.max(0, Math.min(at, this.script.length - 1));
    this.index = this.startIndex;
    await this.readVoices(this.script);
    this.playing = true;
    const lang = this.noteLang;
    const region = this.region;
    await this.speaker.speak(this.script.slice(this.startIndex), this.speed,
      (l: string) => listenTag(l, lang, region), (u: ListenUtterance) => this.personFor(u));
  }

  private setSpeed(value: number): void {
    this.speed = value;
    if (this.playing) {
      this.start(this.index);
    }
  }

  /** The device's voices of each language in `script`, once per language. */
  private async readVoices(script: ListenUtterance[]): Promise<void> {
    const langs: string[] = [];
    for (const u of script) {
      const l = utteranceLanguage(u, this.noteLang);
      if (langs.indexOf(l) < 0 && !this.voices.has(l)) {
        langs.push(l);
      }
    }
    for (const l of langs) {
      const infos = await this.speaker.voices(listenTag(l, this.noteLang, this.region));
      this.voices.set(l, infos.map((v: textToSpeech.VoiceInfo) => {
        const voice: AiVoice = { id: voiceId(v.language, Number(v.person)), lang: v.language, quality: 1 };
        return voice;
      }));
    }
  }

  /** The engine's voice for a piece: the core's pick for its language, two voices in a conversation. */
  private personFor(u: ListenUtterance): number {
    const lang = utteranceLanguage(u, this.noteLang);
    const voices = this.voices.get(lang) ?? [];
    if (voices.length === 0) {
      return 0;
    }
    if (this.conversation) {
      return personOf(conversationVoice(conversationVoices(lang, voices, this.region), u.speaker));
    }
    return personOf(pickVoice(lang, voices, null, this.region) ?? '');
  }

  // As a conversation

  /** AI on and its Listen switch on, an engine chosen, and the whole note (a view is read as it is). */
  private conversationAllowed(): boolean {
    const ai = this.ai;
    if (ai === undefined || this.markdown.length > 0 || typeof ai.prepareListenConversation !== 'function') {
      return false;
    }
    try {
      return aiShows(ai.aiState(), 'listen') && ai.engineConfig('summarize').engine !== 'off';
    } catch (e) {
      return false;
    }
  }

  private makeConversation(): void {
    const ai = this.ai;
    if (ai === undefined || this.preparing || !this.conversationAllowed()) {
      return;
    }
    this.speaker.stop();
    this.playing = false;
    this.preparing = true;
    this.failure = '';
    try {
      const plan = ai.prepareListenConversation(this.path, AiKeys.keyFor(ai, 'summarize'));
      this.plan = plan;
      if (plan.needsConsent) {
        this.confirm(plan);
      } else {
        this.write(plan);
      }
    } catch (e) {
      this.fail(e as Object);
    }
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
        this.write(plan);
      } else {
        this.decline(plan);
      }
    }).catch(() => {
      this.decline(plan);
    });
  }

  private decline(plan: AiPlan): void {
    this.preparing = false;
    plan.run('cancel', null).catch(() => {
    });
    inkToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
  }

  /** The engine writes the dialogue; then it is read with two voices. */
  private write(plan: AiPlan): void {
    plan.run('send', null).then((o: AiOutcome) => {
      this.preparing = false;
      const ai = this.ai;
      if (o.finish === 'stopped' || ai === undefined) {
        return;
      }
      const lines = utterancesOf(ai.conversationScript(plan, this.noteLang));
      if (lines.length === 0) {
        return;
      }
      this.script = lines;
      this.conversation = true;
      this.index = 0;
      this.start(0);
    }).catch((e: Error) => {
      this.fail(e);
    });
  }

  /** As a conversation turned off: back to the note as it is. */
  private readTheNote(): void {
    this.speaker.stop();
    this.playing = false;
    this.conversation = false;
    this.script = [];
    this.index = 0;
  }

  // Save as recording

  private async saveAsRecording(): Promise<void> {
    const lib = this.library;
    if (lib === undefined || this.saving) {
      return;
    }
    if (this.script.length === 0) {
      this.load();
    }
    if (this.script.length === 0) {
      return;
    }
    if (!canReadAloud(this.script, this.noteLang)) {
      this.failure = this.str('listen_no_voice');
      return;
    }
    this.saving = true;
    this.failure = '';
    const target: SpokenTarget = { notebookId: this.notebookId, title: this.title, notePath: this.path };
    const lang = this.noteLang;
    const region = this.region;
    try {
      await this.readVoices(this.script);
      const kept = await saveSpoken(lib, this.script, this.speed, (l: string) => listenTag(l, lang, region), target,
        getContext(this).cacheDir, (u: ListenUtterance) => this.personFor(u));
      this.onSaved(kept);
      inkToast({ message: $r('app.string.listen_saved'), duration: Motion.toastHold });
    } catch (e) {
      this.failure = this.failureText(e as Object);
    }
    this.saving = false;
  }

  // Failures and strings

  private fail(e: Object): void {
    this.preparing = false;
    const f = failureOf(e);
    if (f.kind === 'noConsent') {
      inkToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
      return;
    }
    this.failure = f.detail.length > 0 ? f.detail : this.str('toast_failed');
  }

  private failureText(e: Object): string {
    const m = e instanceof Error ? e.message : '';
    return m.length > 0 ? m : this.str('toast_failed');
  }

  private str(name: string): string {
    return getContext(this).resourceManager.getStringByNameSync(name);
  }

  private str2(name: string, a: string, b: string): string {
    return getContext(this).resourceManager.getStringByNameSync(name, a, b);
  }
}
