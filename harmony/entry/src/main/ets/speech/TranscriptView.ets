// SPDX-License-Identifier: GPL-3.0-or-later

import { InkLibrary, SpeechJob, TranscriptCue, TranscriptInfo, TranscriptMatch } from 'libinkstead_ohos.so';
import { hasAudioDecoder } from '../audio/AudioDecoder';
import { mmss } from '../audio/AudioModel';
import { edges } from '../common/Format';
import { appLibrary } from '../core/CoreBridge';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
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

  constructor(key: string, text: string, atMs: number, low: boolean, here: boolean) {
    this.key = key;
    this.text = text;
    this.atMs = atMs;
    this.low = low;
    this.here = here;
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
              Row({ space: Spacing.s2 }) {
                if (cue.speakerName !== null) {
                  Text(cue.speakerName)
                    .fontSize(TypeSize.caption)
                    .fontWeight(FontWeights.title)
                    .fontColor(this.c().accent)
                }
                Text(mmss(cue.startMs))
                  .fontSize(TypeSize.caption)
                  .fontColor(this.c().onSurfaceMuted)
              }
            }
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.wordsOf(cue), (w: CueWord) => {
                Text(w.text)
                  .fontSize(TypeSize.subhead)
                  .fontFamily(ReadingFont.REGULAR)
                  .fontColor(w.here ? this.c().onAccentContainer : this.c().onSurface)
                  .backgroundColor(w.here ? this.c().accentContainer : Color.Transparent)
                  .decoration({ type: w.low ? TextDecorationType.Underline : TextDecorationType.None,
                    color: this.c().outlineStrong })
                  .borderRadius(3)
                  .padding(edges(1, 3, 0, 0))
                  .onClick(() => this.onSeek(w.atMs))
              }, (w: CueWord) => `${w.key}:${w.here}`)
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
      Row({ space: Spacing.s2 }) {
        LoadingProgress().width(16).height(16).color(this.c().accent)
        Text($r('app.string.voice_transcribing'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
    } else if (this.jobState() === 'waitingmodel') {
      Text($r('app.string.speech_waiting_model'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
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
      out.push(new CueWord(`${cue.index}.${w}`, word.text, word.atMs, word.lowConfidence, here));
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
