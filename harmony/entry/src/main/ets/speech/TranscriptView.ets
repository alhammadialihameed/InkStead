// SPDX-License-Identifier: GPL-3.0-or-later

import { InkLibrary, SpeechJob, TranscriptCue, TranscriptInfo, TranscriptMatch, TranscriptSpeaker } from 'libinkstead_ohos.so';
import { hasAudioDecoder } from '../audio/AudioDecoder';
import { markNumbersBetween, mmss } from '../audio/AudioModel';
import { plural, strArgs } from '../study/StudyText';
import { edges } from '../common/Format';
import { appLibrary } from '../core/CoreBridge';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { hasSpeech, SpeechCenter, SpeechPrefs } from './SpeechCenter';
import { cueText, isRtl, positionAt, WordRef } from './SpeechModel';
import { aiTextMenu } from '../ai/AiTextMenu';

// The transcript of a notebook recording in the audio panel (AUD-11): the cues with their times
// and speakers, the word spoken now during playback, a tap on a word plays from it, and search.
// With no transcript yet the panel offers to make one here, where the system codecs decode the
// recording; without them (the stub core) it says the transcript comes from another device.

class CueWord {
  key: string;
  text: string;
  atMs: number;
  low: boolean;
  here: boolean;
  future: boolean;

  constructor(key: string, text: string, atMs: number, low: boolean, here: boolean, future: boolean) {
    this.key = key;
    this.text = text;
    this.atMs = atMs;
    this.low = low;
    this.here = here;
    this.future = future;
  }
}

@Component
export struct TranscriptView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.speechVersion') @Watch('reload') speechVersion: number = 0;
  @Prop @Watch('reload') audioPath: string = '';
  @Prop positionMs: number = 0;
  @Prop playing: boolean = false;
  @State transcript: TranscriptInfo | null = null;
  @State query: string = '';
  @State hits: number[] = [];
  @State job: SpeechJob | null = null;
  /** Flow 5: the panel beside the page, with its own header, the speaker chips and naming. */
  @Prop panel: boolean = false;
  /** The recording's marked moments in time order, numbered on the passages they fall in. */
  @Prop marks: number[] = [];
  @State naming: TranscriptSpeaker | null = null;
  @State nameValue: string = '';
  onSeek: (ms: number) => void = () => {
  };
  onClose: () => void = () => {
  };
  private lib: InkLibrary | undefined = undefined;

  aboutToAppear(): void {
    const lib = appLibrary(getContext(this));
    if (hasSpeech(lib)) {
      this.lib = lib;
    }
    this.reload();
  }

  reload(): void {
    const lib = this.lib;
    if (lib === undefined || this.audioPath.length === 0) {
      this.transcript = null;
      this.job = null;
      return;
    }
    try {
      this.transcript = lib.transcript(this.audioPath, SpeechPrefs.load(getContext(this)).pauseMs());
    } catch (e) {
      this.transcript = null;
    }
    try {
      this.job = lib.speechJobFor(this.audioPath);
    } catch (e) {
      this.job = null;
    }
  }

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.panel) {
        this.panelHeader()
      } else {
        Text($r('app.string.transcript_title'))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
      if (this.lib === undefined) {
        Text($r('app.string.voice_unavailable'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      } else if (this.transcript === null || this.transcript.cues.length === 0) {
        this.empty()
      } else {
        TextInput({ text: this.query, placeholder: $r('app.string.transcript_search') })
          .editMenuOptions(aiTextMenu())
          .height(Size.hitTarget - 8)
          .fontSize(TypeSize.subhead)
          .backgroundColor(this.c().surfaceSunken)
          .borderRadius(Radius.m)
          .onChange((v: string) => this.search(v))
          .id('transcriptSearch')
        if (this.panel && this.speakers().length > 0) {
          this.speakerRow()
        }
        if (this.naming !== null) {
          this.nameDialog(this.naming as TranscriptSpeaker)
        }
        ForEach(this.cues(), (cue: TranscriptCue) => {
          Column({ space: 2 }) {
            if (cue.newParagraph) {
              // Flow 5: the speaker's dot and name, then the time at the end.
              Row({ space: Spacing.s2 }) {
                if (cue.speakerName !== null) {
                  Circle().width(8).height(8).fill(this.speakerColor(cue.speaker))
                  Text(cue.speakerName)
                    .fontSize(TypeSize.caption)
                    .fontWeight(FontWeights.title)
                    .fontColor(this.speakerColor(cue.speaker))
                }
                // Flow 5: the marked moments said in this passage, numbered as on the waveform.
                ForEach(this.marksOf(cue), (n: number) => {
                  Row({ space: 2 }) {
                    InkIcon({ path: IconPaths.flag, color: this.c().danger, iconSize: 12 })
                    Text(`${n}`)
                      .fontSize(TypeSize.caption)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.c().danger)
                  }
                  .padding({ left: 4, right: 6, top: 1, bottom: 1 })
                  .borderRadius(7)
                  .backgroundColor(this.c().dangerContainer)
                  .accessibilityGroup(true)
                  .accessibilityText(strArgs(getContext(this), $r('app.string.audio_mark_at'), [n, mmss(this.marks[n - 1])]))
                  .onClick(() => this.onSeek(this.marks[n - 1]))
                }, (n: number) => `${cue.index}:m${n}`)
                Blank().layoutWeight(1)
                Text(mmss(cue.startMs))
                  .fontSize(TypeSize.caption)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .width('100%')
            }
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.wordsOf(cue), (w: CueWord) => {
                Text(w.text)
                  .fontSize(16)
                  .lineHeight(26)
                  .fontFamily(ReadingFont.REGULAR)
                  .fontColor(w.here ? this.c().onAccent : (w.future ? this.c().onSurfaceMuted : this.c().onSurface))
                  .backgroundColor(w.here ? this.c().accent : Color.Transparent)
                  .decoration({ type: w.low ? TextDecorationType.Underline : TextDecorationType.None,
                    color: this.c().warning })
                  .borderRadius(5)
                  .padding(edges(w.here ? 3 : 1, 3, 0, 0))
                  .onClick(() => this.onSeek(w.atMs))
              }, (w: CueWord) => `${w.key}:${w.here}:${w.future}`)
            }
            .direction(isRtl(cueText(cue)) ? Direction.Rtl : Direction.Ltr)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding(Spacing.s1)
          .borderRadius(Radius.s)
          .backgroundColor(this.hits.indexOf(cue.index) >= 0 ? this.c().warningContainer : Color.Transparent)
        }, (cue: TranscriptCue) => `${cue.index}:${cue.words.length}`)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: Spacing.s4 })
  }

  /** "Transcript", how and where it was made (or how far it is), and Close (flow 5, Transcript A1). */
  @Builder
  panelHeader() {
    Row({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        Text($r('app.string.transcript_title'))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
        if (this.subtitle().length > 0) {
          Text(this.subtitle())
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.close, color: this.c().onSurface, iconSize: 20 })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.transcript_close'))
      .id('transcriptClose')
      .onClick(() => this.onClose())
    }
    .width('100%')
  }

  /** A chip per speaker with its dot; a tap names it (flow 5, Main). */
  @Builder
  speakerRow() {
    Row({ space: 6 }) {
      Text($r('app.string.transcript_speakers'))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurfaceMuted)
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.speakers(), (sp: TranscriptSpeaker) => {
            Row({ space: 6 }) {
              Circle().width(8).height(8).fill(this.speakerColor(sp.key))
              Text(sp.name)
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.title)
                .fontColor(this.speakerColor(sp.key))
                .maxLines(1)
            }
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(14)
            .backgroundColor(this.c().surfaceRaised)
            .border({ width: 1, color: this.naming !== null && this.naming.key === sp.key ? this.c().accent : this.c().outline })
            .accessibilityGroup(true)
            .id(`speakerChip-${sp.key}`)
            .onClick(() => {
              this.naming = sp;
              this.nameValue = sp.name.startsWith('Speaker') ? '' : sp.name;
            })
          }, (sp: TranscriptSpeaker) => `${sp.key}:${sp.name}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      Text($r('app.string.transcript_tap_to_name'))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
    }
    .width('100%')
  }

  /** "Name this speaker": the field, Teacher, Me and Guest, Cancel and "Rename all N" (Main). */
  @Builder
  nameDialog(sp: TranscriptSpeaker) {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.transcript_name_speaker'))
        .fontSize(TypeSize.body)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Text(strArgs(getContext(this), $r('app.string.transcript_speaker_talks'),
        [sp.name, plural(getContext(this), $r('app.plural.transcript_parts'), this.partsOf(sp.key))]))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      TextInput({ text: this.nameValue, placeholder: $r('app.string.transcript_speaker_name') })
        .editMenuOptions(aiTextMenu())
        .height(Size.hitTarget)
        .fontSize(TypeSize.subhead)
        .backgroundColor(this.c().surface)
        .border({ width: 1.5, color: this.c().accent })
        .borderRadius(11)
        .accessibilityText($r('app.string.transcript_speaker_name'))
        .id('speakerNameField')
        .onChange((v: string) => {
          this.nameValue = v;
        })
        .onSubmit(() => this.rename(sp))
      Row({ space: 6 }) {
        this.suggestion($r('app.string.transcript_suggest_teacher'))
        this.suggestion($r('app.string.transcript_suggest_me'))
        this.suggestion($r('app.string.transcript_suggest_guest'))
      }
      Row({ space: Spacing.s2 }) {
        Blank().layoutWeight(1)
        Button($r('app.string.cancel'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceSunken)
          .height(Size.hitTarget - 4)
          .id('speakerCancel')
          .onClick(() => {
            this.naming = null;
          })
        Button(plural(getContext(this), $r('app.plural.transcript_rename_all'), this.partsOf(sp.key)))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .height(Size.hitTarget - 4)
          .id('speakerRename')
          .onClick(() => this.rename(sp))
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .borderRadius(16)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow({ radius: 24, color: '#29102022', offsetY: 8 })
    .id('nameSpeaker')
  }

  @Builder
  suggestion(label: Resource) {
    Button(label)
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurface)
      .backgroundColor(this.c().surfaceSunken)
      .height(32)
      .onClick(() => {
        this.nameValue = strArgs(getContext(this), label, []);
      })
  }

  @Builder
  empty() {
    if (this.jobState() === 'queued' || this.jobState() === 'running' || this.jobState() === 'paused') {
      // Flow 5: what is being transcribed here, how far it is, and that nothing leaves the device.
      Column({ space: Spacing.s2 }) {
        Row({ space: 10 }) {
          InkIcon({ path: IconPaths.waveform, color: this.c().accent, iconSize: 18 })
          Text($r('app.string.transcript_transcribing_here'))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().onAccentContainer)
            .layoutWeight(1)
          Text(`${this.percent()}%`)
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onAccentContainer)
        }
        .width('100%')
        Progress({ value: this.percent(), total: 100, type: ProgressType.Linear })
          .color(this.c().accent)
          .width('100%')
        Text($r('app.string.transcript_read_ready'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onAccentContainer)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(edges(14, 14, 12, 12))
      .borderRadius(14)
      .backgroundColor(this.c().accentContainer)
      .id('transcribingCard')
    } else if (this.jobState() === 'waitingmodel') {
      WaitingForModel()
    } else if (hasAudioDecoder()) {
      Row({ space: Spacing.s2 }) {
        Text($r('app.string.transcript_none'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
        Button($r('app.string.transcript_start'))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .height(Size.hitTarget)
          .id('transcriptStart')
          .onClick(() => this.transcribe())
      }
      .width('100%')
    } else {
      Text($r('app.string.transcript_elsewhere'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
  }

  /** "On this device · model · language", or how far a running transcription is. */
  private subtitle(): string {
    const t = this.transcript;
    const ctx = getContext(this);
    if (this.jobState() === 'running' || this.jobState() === 'queued' || this.jobState() === 'paused') {
      return strArgs(ctx, $r('app.string.transcript_still'), [`${this.percent()}%`]);
    }
    if (t === null) {
      return '';
    }
    return strArgs(ctx, $r('app.string.transcript_made'), [t.model, t.lang]);
  }

  private speakers(): TranscriptSpeaker[] {
    const t = this.transcript;
    return t === null ? [] : t.speakers;
  }

  /** The passages of a speaker: cues that start a paragraph with their key. */
  private partsOf(key: string): number {
    return this.cues().filter((c: TranscriptCue) => c.newParagraph && c.speaker === key).length;
  }

  /** The numbers of the marks said from this paragraph's start until the next one's. */
  private marksOf(cue: TranscriptCue): number[] {
    if (!cue.newParagraph || this.marks.length === 0) {
      return [];
    }
    const cues = this.cues();
    const i = cues.indexOf(cue);
    let next = Number.MAX_SAFE_INTEGER;
    for (let k = i + 1; k < cues.length; k++) {
      if (cues[k].newParagraph) {
        next = cues[k].startMs;
        break;
      }
    }
    return markNumbersBetween(this.marks, i === 0 ? 0 : cue.startMs, next);
  }

  private rename(sp: TranscriptSpeaker): void {
    const lib = this.lib;
    const name = this.nameValue.trim();
    this.naming = null;
    if (lib === undefined || name.length === 0) {
      return;
    }
    try {
      this.transcript = lib.renameTranscriptSpeaker(this.audioPath, sp.key, name, SpeechPrefs.load(getContext(this)).pauseMs());
    } catch (e) {
      // The names stay as they were.
    }
  }

  private percent(): number {
    const j = this.job;
    return j === null || j.durationMs <= 0 ? 0 : Math.min(100, Math.max(0, Math.round(j.doneMs * 100 / j.durationMs)));
  }

  /** The speaker colors in order: the accent, then the warning hue (the prototype's brown). */
  private speakerColor(key: string | null): ResourceColor {
    const t = this.transcript;
    const i = t === null || key === null ? 0 : Math.max(0, t.speakers.findIndex((s: TranscriptSpeaker) => s.key === key));
    const colors: ResourceColor[] = [this.c().accent, this.c().warning, this.c().success, this.c().danger];
    return colors[i % colors.length];
  }

  private jobState(): string {
    return this.job === null ? '' : this.job.state;
  }

  private transcribe(): void {
    const lib = this.lib;
    if (lib === undefined || this.audioPath.length === 0) {
      return;
    }
    SpeechCenter.queue(getContext(this), lib, this.audioPath, this.job !== null, true, '');
    this.reload();
  }

  private cues(): TranscriptCue[] {
    const t = this.transcript;
    return t === null ? [] : t.cues;
  }

  private wordsOf(cue: TranscriptCue): CueWord[] {
    const t = this.transcript;
    const now: WordRef | null = t !== null && (this.playing || this.positionMs > 0) ?
      positionAt(t.cues, this.positionMs) : null;
    const c = t === null ? -1 : t.cues.indexOf(cue);
    const out: CueWord[] = [];
    for (let w = 0; w < cue.words.length; w++) {
      const word = cue.words[w];
      const here = now !== null && now.cue === c && now.word === w;
      const future = this.playing && now !== null && c > now.cue;
      out.push(new CueWord(`${cue.index}.${w}`, word.text, word.atMs, word.lowConfidence, here, future));
    }
    return out;
  }

  private search(q: string): void {
    this.query = q;
    const lib = this.lib;
    if (lib === undefined || q.trim().length === 0) {
      this.hits = [];
      return;
    }
    try {
      const found = lib.searchTranscript(this.audioPath, q);
      this.hits = found.map((m: TranscriptMatch) => m.cue);
      if (found.length > 0) {
        this.onSeek(found[0].atMs);
      }
    } catch (e) {
      this.hits = [];
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * "Transcription is waiting for a speech model" on the warning container (flow 5, Voice A4): the
 * audio is kept, and Open settings leads to the model list. Shared with the voice notes.
 */
@Component
export struct WaitingForModel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;

  build() {
    Row({ space: 10 }) {
      InkIcon({ path: IconPaths.info, color: this.c().onSurface, iconSize: 18 })
      Column({ space: 4 }) {
        Text($r('app.string.voice_waiting_title'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
        Text($r('app.string.voice_waiting_body'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
        Button($r('app.string.speech_open_settings'))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .borderRadius(11)
          .height(Size.hitTarget - 4)
          .margin({ top: 6 })
          .id('transcriptOpenSettings')
          .onClick(() => {
            AppStorage.setOrCreate('inkstead.openSettings', Date.now());
          })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(edges(14, 14, 12, 12))
    .borderRadius(14)
    .backgroundColor(this.c().warningContainer)
    .id('waitingModel')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
