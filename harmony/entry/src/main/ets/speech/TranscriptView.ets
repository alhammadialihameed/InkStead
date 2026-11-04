// SPDX-License-Identifier: GPL-3.0-or-later

import { InkLibrary, SpeechJob, TranscriptCue, TranscriptInfo, TranscriptMatch, TranscriptSpeaker } from 'libinkstead_ohos.so';
import { hasAudioDecoder } from '../audio/AudioDecoder';
import { mmss } from '../audio/AudioModel';
import { edges } from '../common/Format';
import { appLibrary } from '../core/CoreBridge';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { hasSpeech, SpeechCenter, SpeechPrefs } from './SpeechCenter';
import { cueText, isRtl, positionAt, WordRef } from './SpeechModel';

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
  onSeek: (ms: number) => void = () => {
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
      Text($r('app.string.transcript_title'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
      if (this.lib === undefined) {
        Text($r('app.string.voice_unavailable'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      } else if (this.transcript === null || this.transcript.cues.length === 0) {
        this.empty()
      } else {
        TextInput({ text: this.query, placeholder: $r('app.string.transcript_search') })
          .height(Size.hitTarget - 8)
          .fontSize(TypeSize.subhead)
          .backgroundColor(this.c().surfaceSunken)
          .borderRadius(Radius.m)
          .onChange((v: string) => this.search(v))
          .id('transcriptSearch')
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
