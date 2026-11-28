// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { FontWeights, LineHeight, Radius, Spacing, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkCheckedButton, InkSelectedButton } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import {
  InkAskCardLook,
  InkAssistantMessagesLook,
  InkAudioPlayerLook,
  InkNoteViewsPanelLook,
  InkRecognitionResultLook,
  InkRecordingBarLook,
  InkTranscriptLook
} from './InkAudioLooks';

const PLAY: string = InkGlyphs.play;
const PAUSE: string = InkGlyphs.pause;
const STOP: string = InkGlyphs.stop;
const SEND: string = InkGlyphs.send;
/** The seconds on a skip arrow, in vp: inside the arrow's circle, like Android's 7.5 dp. */
const SKIP_NUMBER_VP: number = 7.5;

/** A waveform's bars: heights 0 to 1 and the share played (0 to 1). Pure, for the tests. */
export class InkWave {
  /** The bars a width holds (3 vp bar, 2 vp gap), sampled from `levels`. */
  static bars(levels: number[], width: number): number[] {
    const n = Math.max(1, Math.floor(width / 5));
    const out: number[] = [];
    for (let i = 0; i < n; i++) {
      const at = levels.length === 0 ? 0 : levels[Math.min(levels.length - 1, Math.floor(i * levels.length / n))];
      out.push(Math.min(1, Math.max(0.12, at)));
    }
    return out;
  }

  /** How many of `count` bars are played at `share`. */
  static played(count: number, share: number): number {
    return Math.round(count * Math.min(1, Math.max(0, share)));
  }
}

/**
 * A waveform with the played part, the playhead and the numbered marks (shares of the length), in
 * the colors the screen's element gives (`played`, `wave`, `head`, `mark`, `markNumber`). Decoration:
 * the time beside it and the position slider carry it.
 */
@Component
export struct InkWaveform {
  @Prop levels: number[] = [];
  @Prop share: number = 0;
  @Prop marks: number[] = [];
  @Prop waveWidth: number = 240;
  @Prop waveHeight: number = 32;
  @Prop played: string = '';
  @Prop wave: string = '';
  @Prop head: string = '';
  @Prop mark: string = '';
  @Prop markNumber: string = '';

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row({ space: 2 }) {
        ForEach(InkWave.bars(this.levels, this.waveWidth), (h: number, i: number) => {
          Column()
            .width(3)
            .height(Math.max(3, h * this.waveHeight))
            .borderRadius(Radius.full)
            .backgroundColor(i < InkWave.played(InkWave.bars(this.levels, this.waveWidth).length, this.share) ?
              this.played : this.wave)
        }, (h: number, i: number) => `${i}:${h}`)
      }
      .height(this.waveHeight)
      .alignItems(VerticalAlign.Center)
      if (this.head.length > 0) {
        Column()
          .width(2)
          .height(this.waveHeight + 6)
          .backgroundColor(this.head)
          .position({ x: this.waveWidth * Math.min(1, Math.max(0, this.share)), y: -3 })
      }
      ForEach(this.marks, (at: number, i: number) => {
        Text(`${i + 1}`)
          .fontSize(10)
          .fontWeight(FontWeights.headline)
          .fontColor(this.markNumber)
          .backgroundColor(this.mark)
          .borderRadius(3)
          .padding({ left: 3, right: 3 })
          .position({ x: this.waveWidth * Math.min(1, Math.max(0, at)) - 6, y: -16 })
      }, (at: number, i: number) => `${i}:${at}`)
    }
    .width(this.waveWidth)
    .height(this.waveHeight)
    .direction(Direction.Ltr)
    .accessibilityLevel('no')
  }
}

/**
 * Recording bar (group 8, element 1), the capsule in the title bar: while recording the danger
 * container with its 1.5 vp danger edge, the breathing dot (still in e-ink and with reduced motion)
 * and the time; paused the warning container with the two bars and "Paused". A tap opens the card.
 * The screen reader says "Recording, 12 minutes 48 seconds" (`spoken`).
 */
@Component
export struct InkRecordingCapsule {
  @Prop time: string = '';
  @Prop paused: boolean = false;
  @Prop pausedLabel: ResourceStr = '';
  @Prop spoken: string = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State breathe: number = 1;
  onOpen: () => void = () => {};

  aboutToAppear(): void {
    if (InkTheme.duration(1000, this.mode()) > 0) {
      this.breathe = 0.4;
    }
  }

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: Spacing.s2 }) {
        if (this.paused) {
          InkIcon({ path: PAUSE, color: this.look().pausedIcon, iconSize: 14 })
          Text(this.pausedLabel).fontSize(TypeSize.footnote).fontColor(this.look().pausedIcon)
        } else {
          Circle({ width: 8, height: 8 })
            .fill(this.look().dot)
            .opacity(this.breathe)
            .animation({ duration: InkTheme.duration(1000, this.mode()), iterations: -1, playMode: PlayMode.Alternate })
        }
        Text(this.time).fontSize(TypeSize.footnote).fontFeature('"tnum" on').fontColor(this.look().time)
      }
      .padding({ left: Spacing.s3, right: Spacing.s3 })
    }
    .height(36)
    .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
    .backgroundColor(this.paused ? this.look().paused : this.look().capsule)
    .border({ width: 1.5, color: this.paused ? this.look().pausedEdge : this.look().capsuleEdge })
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(this.spoken)
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkRecordingBarLook {
    return InkRecordingBarLook.of(InkTheme.colors(this.mode()));
  }
}

/** A tonal button of the recording card (Mark moment, Pause, Resume, Ask) or Stop in danger. */
@Component
export struct InkRecordingButton {
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  @Prop stop: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: this.stop ? STOP : this.icon, color: this.labelColor(), iconSize: 18 })
        Text(this.label).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.labelColor())
      }
      .padding({ left: Spacing.s4, right: Spacing.s4 })
    }
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor(this.stop ? this.look().stop : this.look().button)
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private labelColor(): string {
    if (!this.available) {
      return this.look().disabled;
    }
    return this.stop ? this.look().stopIcon : this.look().buttonLabel;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkRecordingBarLook {
    return InkRecordingBarLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Recording bar, the card that grows from the capsule: the large time, the timeline so far with
 * its numbered marks, the live transcript (settled words, then the ones still settling, muted), and
 * the screen's buttons (`buttons`: InkRecordingButton). HarmonyOS ladder step: none, the builder of
 * the capsule's bindPopup (phones: bindSheet).
 */
@Component
export struct InkRecordingCard {
  @Prop time: string = '';
  @Prop timelineLabel: ResourceStr = '';
  @Prop recorded: number = 0;
  @Prop marks: number[] = [];
  @Prop live: string = '';
  @Prop tentative: string = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam buttons: () => void = this.noButtons;

  @Builder
  noButtons() {
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Text(this.time).fontSize(TypeSize.largeTitle).fontFeature('"tnum" on').fontColor(this.look().title)
      Text(this.timelineLabel).fontSize(TypeSize.caption).fontColor(this.look().label)
      Stack({ alignContent: Alignment.Start }) {
        Column().width('100%').height(6).borderRadius(Radius.full).backgroundColor(this.look().track)
        Column()
          .width(`${Math.round(100 * Math.min(1, Math.max(0, this.recorded)))}%`)
          .height(6)
          .borderRadius(Radius.full)
          .backgroundColor(this.look().recorded)
        ForEach(this.marks, (at: number, i: number) => {
          Text(`${i + 1}`)
            .fontSize(10)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().markNumber)
            .backgroundColor(this.look().mark)
            .borderRadius(3)
            .padding({ left: 3, right: 3 })
            .position({ x: `${Math.round(100 * Math.min(1, Math.max(0, at)))}%`, y: -18 })
        }, (at: number, i: number) => `${i}:${at}`)
      }
      .width('100%')
      .margin({ top: Spacing.s3 })
      .direction(Direction.Ltr)
      .accessibilityLevel('no')
      if (this.live.length > 0 || this.tentative.length > 0) {
        Text() {
          Span(this.live).fontColor(this.look().live)
          Span(this.tentative.length > 0 ? ` ${this.tentative}` : '').fontColor(this.look().tentative)
        }
        .fontSize(TypeSize.body)
        .lineHeight(LineHeight.body)
      }
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
        this.buttons()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().cardEdge })
    .id(this.controlId)
  }

  private look(): InkRecordingBarLook {
    return InkRecordingBarLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Audio player (group 8, element 2): the title, 15 s back, Play (accent) and 15 s forward, the
 * waveform with the played part, the playhead and the marks, the time and the speed. HarmonyOS
 * ladder step: none, our player over AVPlayer. The waveform is read as "Position, 14 minutes 2
 * seconds" (`position`); off while the recording is still being fetched (`available`).
 */
@Component
export struct InkAudioPlayer {
  @Prop title: ResourceStr = '';
  @Prop playing: boolean = false;
  @Prop levels: number[] = [];
  @Prop share: number = 0;
  @Prop marks: number[] = [];
  @Prop time: string = '';
  @Prop speed: string = '1×';
  @Prop positionText: string = '';
  @Prop playLabel: ResourceStr = '';
  @Prop pauseLabel: ResourceStr = '';
  @Prop backLabel: ResourceStr = '';
  @Prop forwardLabel: ResourceStr = '';
  /** The skip time in seconds, written on the skip arrows (the setting: 5, 10, 15 or 30). */
  @Prop skipSeconds: number = 15;
  @Prop speedLabel: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onPlay: () => void = () => {};
  onBack: () => void = () => {};
  onForward: () => void = () => {};
  onSpeed: () => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.title)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().title)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Row({ space: Spacing.s2 }) {
        InkSkipButton({
          back: true,
          seconds: this.skipSeconds,
          label: this.backLabel,
          available: this.available,
          theme: this.theme,
          controlId: `${this.controlId}Back`,
          onSkip: () => this.onBack()
        })
        InkPlayButton({
          playing: this.playing,
          playLabel: this.playLabel,
          pauseLabel: this.pauseLabel,
          available: this.available,
          theme: this.theme,
          controlId: `${this.controlId}Play`,
          onPlay: () => this.onPlay()
        })
        InkSkipButton({
          back: false,
          seconds: this.skipSeconds,
          label: this.forwardLabel,
          available: this.available,
          theme: this.theme,
          controlId: `${this.controlId}Forward`,
          onSkip: () => this.onForward()
        })
        Column() {
          InkWaveform({
            levels: this.levels, share: this.share, marks: this.marks, waveWidth: 160, waveHeight: 28,
            played: this.look().played, wave: this.look().wave, head: this.look().head, mark: this.look().mark,
            markNumber: this.look().markNumber
          })
        }
        .layoutWeight(1)
        .accessibilityLevel('yes')
        .accessibilityText(this.positionText)
      }
      .width('100%')
      Row() {
        Text(this.time).fontSize(TypeSize.caption).fontFeature('"tnum" on').fontColor(this.look().time).layoutWeight(1)
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.speed).fontSize(TypeSize.footnote).fontColor(this.look().icon).padding({ left: Spacing.s2, right: Spacing.s2 })
        }
        .height(32)
        .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
        .backgroundColor('#00000000')
        .border({ width: 1, color: this.look().speedEdge })
        .accessibilityText(`${inkString(this.getUIContext().getHostContext(), this.speedLabel)}, ${this.speed}`)
        .id(`${this.controlId}Speed`)
        .onClick(() => this.onSpeed())
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().bar)
    .border({ width: 1, color: this.look().edge })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkAudioPlayerLook {
    return InkAudioPlayerLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * The Audio player's skip button (group 8, element 2): the plain skip arrow (skip-back-plain or
 * skip-forward-plain) with the chosen seconds written in it, so 5, 10, 15 or 30 shows once and as
 * set. The number is part of the icon: it keeps its size at every text size. The full touch target;
 * the screen reader hears `label` ("Back 15 seconds").
 */
@Component
export struct InkSkipButton {
  @Prop back: boolean = true;
  @Prop seconds: number = 15;
  @Prop label: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onSkip: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack() {
        InkIcon({
          path: this.back ? InkGlyphs.skipBackPlain : InkGlyphs.skipForwardPlain,
          color: this.color(),
          iconSize: 24
        })
        Text(`${Math.round(this.seconds)}`)
          .fontSize(`${SKIP_NUMBER_VP}vp`)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.color())
          .fontFeature('"tnum" on')
          .padding({ top: 2 })
          .accessibilityLevel('no')
      }
      .width(24)
      .height(24)
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .id(this.controlId)
    .onClick(() => this.onSkip())
  }

  private color(): string {
    return this.available ? this.look().icon : this.look().disabled;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkAudioPlayerLook {
    return InkAudioPlayerLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * The Audio player's play button (group 8, element 2), on its own for players laid out by the
 * screen (the note's player capsule): the accent circle with Play or Pause, read as the action it
 * does now.
 */
@Component
export struct InkPlayButton {
  @Prop playing: boolean = false;
  @Prop playLabel: ResourceStr = '';
  @Prop pauseLabel: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onPlay: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: this.playing ? PAUSE : PLAY, color: this.available ? this.look().playIcon : this.look().disabled })
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor(this.available ? this.look().play : this.look().progressTrack)
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.playing ? this.pauseLabel : this.playLabel))
    .id(this.controlId)
    .onClick(() => this.onPlay())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkAudioPlayerLook {
    return InkAudioPlayerLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Transcript (group 8, element 3), one passage: the speaker and start time (a tap plays from
 * there), a marked moment's number, and the words. The passage playing now has its fill and 1.5 vp
 * accent edge, and its word playing now (`word`, its place in `text`) has the accent fill. The
 * screen reader says "Sam, 4 minutes 10 seconds, …, playing" (`spoken`).
 */
@Component
export struct InkTranscriptPassage {
  @Prop speaker: string = '';
  @Prop time: string = '';
  @Prop text: string = '';
  @Prop mark: number = 0;
  @Prop current: boolean = false;
  @Prop wordStart: number = -1;
  @Prop wordEnd: number = -1;
  @Prop spoken: string = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onPlay: () => void = () => {};

  build() {
    Column({ space: 4 }) {
      Row({ space: Spacing.s2 }) {
        if (this.mark > 0) {
          Text(`${this.mark}`)
            .fontSize(10)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().markNumber)
            .backgroundColor(this.look().mark)
            .borderRadius(3)
            .padding({ left: 3, right: 3 })
        }
        Text(this.speaker).fontSize(TypeSize.footnote).fontWeight(FontWeights.headline)
          .fontColor(this.current ? this.look().currentText : this.look().speaker)
        Text(this.time).fontSize(TypeSize.caption).fontFeature('"tnum" on')
          .fontColor(this.current ? this.look().currentText : this.look().time)
      }
      Text() {
        Span(this.hasWord() ? this.text.substring(0, this.wordStart) : this.text)
        Span(this.hasWord() ? this.text.substring(this.wordStart, this.wordEnd) : '')
          .fontColor(this.look().wordText)
          .textBackgroundStyle({ color: this.look().word, radius: 3 })
        Span(this.hasWord() ? this.text.substring(this.wordEnd) : '')
      }
      .fontSize(TypeSize.body)
      .lineHeight(LineHeight.body)
      .fontColor(this.current ? this.look().currentText : this.look().text)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.current ? this.look().current : '#00000000')
    .border(this.current ? { width: 1.5, color: this.look().currentEdge } : { width: 0 })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(this.spoken.length > 0 ? this.spoken : `${this.speaker}, ${this.time}, ${this.text}`)
    .id(this.controlId)
    .onClick(() => this.onPlay())
  }

  private hasWord(): boolean {
    return this.current && this.wordStart >= 0 && this.wordEnd > this.wordStart && this.wordEnd <= this.text.length;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkTranscriptLook {
    return InkTranscriptLook.of(InkTheme.colors(this.mode()));
  }
}

/** The Transcript's card while it is made: "Still transcribing, 40 % ready", its progress and Stop. */
@Component
export struct InkTranscribingCard {
  @Prop text: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  @Prop percent: number = 0;
  @Prop actionLabel: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: () => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.text).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().cardText)
      Text(this.detail).fontSize(TypeSize.footnote).fontColor(this.look().cardDetail)
      Progress({ value: this.percent, total: 100, type: ProgressType.Linear })
        .width('100%')
        .color(this.look().progress)
        .style({ strokeWidth: 4, enableScanEffect: false })
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text(this.actionLabel).fontSize(TypeSize.subhead).fontColor(this.look().cardAction)
      }
      .height(InkTheme.hitTarget(InkTheme.modeFor(this.theme, this.appColorMode)))
      .backgroundColor('#00000000')
      .id(`${this.controlId}Action`)
      .onClick(() => this.onAction())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.look().card)
    .id(this.controlId)
  }

  private look(): InkTranscriptLook {
    return InkTranscriptLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** A numbered source in an answer or a view: the number in accent on its tint; a tap opens where it comes from. */
@Component
export struct InkSourceNumber {
  @Prop numberText: string = '';
  @Prop label: ResourceStr = '';
  @Prop views: boolean = false;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};

  build() {
    Text(this.numberText)
      .fontSize(TypeSize.caption)
      .fontWeight(FontWeights.headline)
      .fontColor(this.views ? this.panel().source : this.messages().source)
      .backgroundColor(this.views ? this.panel().sourceFill : this.messages().sourceFill)
      .borderRadius(4)
      .padding({ left: 5, right: 5 })
      .responseRegion({ x: -14, y: -14, width: 48, height: 48 })
      .focusable(true)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
      .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private messages(): InkAssistantMessagesLook {
    return InkAssistantMessagesLook.of(InkTheme.colors(this.mode()));
  }

  private panel(): InkNoteViewsPanelLook {
    return InkNoteViewsPanelLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Assistant messages (group 8, element 4), one message: yours on the accent tint at the trailing
 * side, an answer or voice note in a raised bubble with its edge at the leading side, its meta line
 * ("10:42 · English · on this device") and, when it left the device, the "Leaves this device" badge
 * with its warning icon. The screen's sources, voice note or photo go in `extra`.
 */
@Component
export struct InkMessageBubble {
  @Prop text: string = '';
  @Prop mine: boolean = false;
  @Prop meta: string = '';
  @Prop badge: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam extra: () => void = this.noExtra;

  @Builder
  noExtra() {
  }

  build() {
    Column({ space: 4 }) {
      Column({ space: Spacing.s2 }) {
        Text(this.text)
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontColor(this.mine ? this.look().mineText : this.look().text)
        this.extra()
      }
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s3)
      .borderRadius(Radius.l)
      .backgroundColor(this.mine ? this.look().mine : this.look().answer)
      .border(this.mine ? { width: 0 } : { width: 1, color: this.look().answerEdge })
      .constraintSize({ maxWidth: '85%' })
      if (this.meta.length > 0) {
        Text(this.meta).fontSize(TypeSize.caption).fontColor(this.look().meta)
      }
      if (typeof this.badge !== 'string' || this.badge.length > 0) {
        Row({ space: 4 }) {
          InkIcon({ path: InkGlyphs.warning, color: this.look().badge, iconSize: 14 })
          Text(this.badge).fontSize(TypeSize.caption).fontColor(this.look().badge)
        }
        .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
        .borderRadius(Radius.full)
        .backgroundColor(this.look().badgeFill)
      }
    }
    .width('100%')
    .alignItems(this.mine ? HorizontalAlign.End : HorizontalAlign.Start)
    .id(this.controlId)
  }

  private look(): InkAssistantMessagesLook {
    return InkAssistantMessagesLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** An accent text action under a card or message (Copy, Insert, Continue in Ask, Update). */
@Component
export struct InkTextActionButton {
  @Prop label: ResourceStr = '';
  @Prop color: string = '';
  @Prop disabledColor: string = '';
  @Prop available: boolean = true;
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Text(this.label)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.available ? this.color : this.disabledColor)
        .padding({ left: Spacing.s2, right: Spacing.s2 })
    }
    .height(InkTheme.hitTarget(this.appColorMode))
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.appColorMode)))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }
}

/** A filled accent action (Insert into note, Put on page, Make view), off on its disabled fill. */
@Component
export struct InkPrimaryAction {
  @Prop label: ResourceStr = '';
  @Prop fill: string = '';
  @Prop labelColor: string = '';
  @Prop disabledFill: string = '';
  @Prop disabledLabel: string = '';
  @Prop available: boolean = true;
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Text(this.label)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.available ? this.labelColor : this.disabledLabel)
        .padding({ left: Spacing.s4, right: Spacing.s4 })
    }
    .height(InkTheme.hitTarget(this.appColorMode))
    .backgroundColor(this.available ? this.fill : this.disabledFill)
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.appColorMode)))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }
}

/**
 * Recognition result (group 8, element 5): "Recognized text", the text with a 2 vp wavy underline
 * under the word the recognizer isn't sure of (`unsureStart`..`unsureEnd`), the hint, the
 * alternatives as chips (the picked one with its fill, 1.5 vp edge and check, read as selected),
 * Insert into note and the text actions. Off when no text was found (`found` false).
 */
@Component
export struct InkRecognitionCard {
  @Prop title: ResourceStr = '';
  @Prop text: string = '';
  @Prop unsureStart: number = -1;
  @Prop unsureEnd: number = -1;
  @Prop hint: ResourceStr = '';
  @Prop alternatives: string[] = [];
  @Prop picked: number = -1;
  @Prop insertLabel: ResourceStr = '';
  @Prop copyLabel: ResourceStr = '';
  @Prop found: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onPick: (index: number) => void = () => {};
  onInsert: () => void = () => {};
  onCopy: () => void = () => {};

  build() {
    Column({ space: Spacing.s3 }) {
      Text(this.title).fontSize(TypeSize.footnote).fontWeight(FontWeights.headline).fontColor(this.look().title)
      Text() {
        Span(this.unsure() ? this.text.substring(0, this.unsureStart) : this.text)
        Span(this.unsure() ? this.text.substring(this.unsureStart, this.unsureEnd) : '')
          .decoration({ type: TextDecorationType.Underline, color: this.look().unsure, style: TextDecorationStyle.WAVY })
        Span(this.unsure() ? this.text.substring(this.unsureEnd) : '')
      }
      .fontSize(TypeSize.body)
      .lineHeight(LineHeight.body)
      .fontColor(this.look().text)
      if (typeof this.hint !== 'string' || this.hint.length > 0) {
        Text(this.hint).fontSize(TypeSize.footnote).fontColor(this.look().hint)
      }
      if (this.alternatives.length > 0) {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
          ForEach(this.alternatives, (alt: string, i: number) => {
            Button({ type: ButtonType.Capsule, stateEffect: true }) {
              Row({ space: 4 }) {
                if (i === this.picked) {
                  InkIcon({ path: InkGlyphs.check, color: this.look().pickedLabel, iconSize: 14 })
                }
                Text(alt).fontSize(TypeSize.footnote)
                  .fontColor(i === this.picked ? this.look().pickedLabel : this.look().altLabel)
              }
              .padding({ left: Spacing.s3, right: Spacing.s3 })
            }
            .height(36)
            .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
            .backgroundColor(i === this.picked ? this.look().picked : '#00000000')
            .border({ width: i === this.picked ? 1.5 : 1, color: i === this.picked ? this.look().pickedEdge : this.look().altEdge })
            .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
            .accessibilityText(alt)
            .attributeModifier(new InkSelectedButton(i === this.picked))
            .id(`${this.controlId}-alt-${i}`)
            .onClick(() => this.onPick(i))
          }, (alt: string, i: number) => `${i}:${alt}`)
        }
      }
      Row({ space: Spacing.s2 }) {
        InkPrimaryAction({ label: this.insertLabel, fill: this.look().insert, labelColor: this.look().insertLabel,
          disabledFill: this.look().disabledFill, disabledLabel: this.look().disabled, available: this.found,
          controlId: `${this.controlId}Insert`, onTap: () => this.onInsert() })
        InkTextActionButton({ label: this.copyLabel, color: this.look().action, disabledColor: this.look().disabled,
          available: this.found, controlId: `${this.controlId}Copy`, onTap: () => this.onCopy() })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().edge })
    .id(this.controlId)
  }

  private unsure(): boolean {
    return this.unsureStart >= 0 && this.unsureEnd > this.unsureStart && this.unsureEnd <= this.text.length;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkRecognitionResultLook {
    return InkRecognitionResultLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Ask card (group 8, element 6): "Ask about this", suggested questions as chips, the question
 * field with Send (accent; off while the field is empty), what will be read and where it runs, the
 * answer as it streams in with its caret, its source, Put on page and the text actions. HarmonyOS
 * ladder step: none, the builder of the screen's bindPopup (phones: bindSheet); the screen reader
 * says "Ask about this, dialog".
 */
@Component
export struct InkAskCard {
  @Prop title: ResourceStr = '';
  @Prop suggestions: string[] = [];
  @Prop placeholder: ResourceStr = '';
  @Prop sendLabel: ResourceStr = '';
  @Prop reads: ResourceStr = '';
  @Prop answer: string = '';
  @Prop streaming: boolean = false;
  @Prop source: string = '';
  @Prop primaryLabel: ResourceStr = '';
  /** "Continue in Ask": a text button beside the filled action, once there is an answer. */
  @Prop secondaryLabel: ResourceStr = '';
  /** "Stop", shown while the answer streams in. */
  @Prop stopLabel: ResourceStr = '';
  /** The close button's name; no close button when empty. */
  @Prop closeLabel: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State question: string = '';
  onAsk: (question: string) => void = () => {};
  onPrimary: () => void = () => {};
  onSecondary: () => void = () => {};
  onStop: () => void = () => {};
  onClose: () => void = () => {};
  onSource: () => void = () => {};

  build() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        Text(this.title).fontSize(TypeSize.headline).fontWeight(FontWeights.headline).fontColor(this.look().title)
          .layoutWeight(1)
        if (InkAskCard.isSet(this.closeLabel)) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            InkIcon({ path: InkGlyphs.close, color: this.look().meta, iconSize: 18 })
          }
          .width(InkTheme.hitTarget(this.mode()))
          .height(InkTheme.hitTarget(this.mode()))
          .backgroundColor('#00000000')
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .accessibilityText(inkString(this.getUIContext().getHostContext(), this.closeLabel))
          .id(`${this.controlId}Close`)
          .onClick(() => this.onClose())
        }
      }
      .width('100%')
      if (this.answer.length === 0 && this.suggestions.length > 0) {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
          ForEach(this.suggestions, (q: string, i: number) => {
            Button({ type: ButtonType.Capsule, stateEffect: true }) {
              Text(q).fontSize(TypeSize.footnote).fontColor(this.look().chipLabel).padding({ left: Spacing.s3, right: Spacing.s3 })
            }
            .height(36)
            .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
            .backgroundColor('#00000000')
            .border({ width: 1, color: this.look().chipEdge })
            .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
            .id(`${this.controlId}-suggestion-${i}`)
            .onClick(() => this.onAsk(q))
          }, (q: string) => q)
        }
      }
      Row({ space: Spacing.s2 }) {
        TextInput({ text: this.question, placeholder: this.placeholder })
          .layoutWeight(1)
          .height(InkTheme.hitTarget(this.mode()))
          .backgroundColor(this.look().field)
          .border({ width: 1, color: this.look().fieldEdge })
          .borderRadius(Radius.full)
          .fontColor(this.look().value)
          .placeholderColor(this.look().placeholder)
          .caretColor(this.look().caret)
          .enterKeyType(EnterKeyType.Send)
          .id(`${this.controlId}Field`)
          .onChange((v: string) => {
            this.question = v;
          })
          .onSubmit(() => this.send())
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: SEND, color: this.ready() ? this.look().sendIcon : this.look().sendDisabledIcon, iconSize: 20 })
        }
        .width(InkTheme.hitTarget(this.mode()))
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor(this.ready() ? this.look().send : this.look().sendDisabled)
        .enabled(this.ready())
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.sendLabel))
        .id(`${this.controlId}Send`)
        .onClick(() => this.send())
      }
      .width('100%')
      Text(this.reads).fontSize(TypeSize.caption).fontColor(this.look().meta)
      if (this.answer.length > 0) {
        Text() {
          Span(this.answer)
          Span(this.streaming ? ' ▍' : '').fontColor(this.look().caret)
        }
        .fontSize(TypeSize.body)
        .lineHeight(LineHeight.body)
        .fontColor(this.look().answer)
        if (this.source.length > 0) {
          Text(this.source)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().source)
            .decoration({ type: TextDecorationType.Underline })
            .responseRegion({ x: 0, y: -12, width: '100%', height: 44 })
            .onClick(() => this.onSource())
        }
        if (this.streaming && InkAskCard.isSet(this.stopLabel)) {
          this.textAction(this.stopLabel, `${this.controlId}Stop`, () => this.onStop())
        }
        Row({ space: Spacing.s2 }) {
          InkPrimaryAction({ label: this.primaryLabel, fill: this.look().primary, labelColor: this.look().primaryLabel,
            disabledFill: this.look().sendDisabled, disabledLabel: this.look().sendDisabledIcon, available: !this.streaming,
            controlId: `${this.controlId}Primary`, onTap: () => this.onPrimary() })
          if (InkAskCard.isSet(this.secondaryLabel) && !this.streaming) {
            this.textAction(this.secondaryLabel, `${this.controlId}Secondary`, () => this.onSecondary())
          }
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().edge })
    .id(this.controlId)
  }

  /** A text button in the card's accent (Stop, Continue in Ask), 48 vp tall. */
  @Builder
  textAction(label: ResourceStr, id: string, action: () => void) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Text(label).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().caret)
        .padding({ left: Spacing.s3, right: Spacing.s3 })
    }
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .id(id)
    .onClick(action)
  }

  private static isSet(s: ResourceStr): boolean {
    return typeof s !== 'string' || s.length > 0;
  }

  private ready(): boolean {
    return this.question.trim().length > 0;
  }

  private send(): void {
    if (this.ready()) {
      this.onAsk(this.question.trim());
      this.question = '';
    }
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkAskCardLook {
    return InkAskCardLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Note views panel (group 8, element 7), a view's tab: its name; the open view has its fill and
 * 1.5 vp accent edge and reads "Key points, tab, selected".
 */
@Component
export struct InkViewTab {
  @Prop label: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Text(this.label)
        .fontSize(TypeSize.footnote)
        .fontWeight(this.selected ? FontWeights.headline : FontWeights.body)
        .fontColor(this.selected ? this.look().tabSelectedLabel : this.look().tab)
        .padding({ left: Spacing.s3, right: Spacing.s3 })
    }
    .height(36)
    .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
    .backgroundColor(this.selected ? this.look().tabSelected : '#00000000')
    .border(this.selected ? { width: 1.5, color: this.look().tabMark } : { width: 0 })
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedButton(this.selected))
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkNoteViewsPanelLook {
    return InkNoteViewsPanelLook.of(InkTheme.colors(this.mode()));
  }
}

/** A Note views action item: its box (checked: accent fill with the check) and its words; read as a checkbox. */
@Component
export struct InkViewActionItem {
  @Prop text: string = '';
  @Prop done: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: () => void = () => {};

  build() {
    Row({ space: Spacing.s1 }) {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Stack() {
          if (this.done) {
            InkIcon({ path: InkGlyphs.check, color: this.look().checkIcon, iconSize: 14 })
          }
        }
        .width(20)
        .height(20)
        .borderRadius(4)
        .backgroundColor(this.done ? this.look().check : '#00000000')
        .border({ width: 1.5, color: this.done ? this.look().check : this.look().checkEdge })
      }
      .width(InkTheme.hitTarget(this.mode()))
      .height(InkTheme.hitTarget(this.mode()))
      .backgroundColor('#00000000')
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .accessibilityText(this.text)
      .attributeModifier(new InkCheckedButton(this.done))
      .id(this.controlId)
      .onClick(() => this.onToggle())
      Text(this.text).fontSize(TypeSize.body).fontColor(this.look().text).layoutWeight(1).accessibilityLevel('no')
    }
    .width('100%')
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkNoteViewsPanelLook {
    return InkNoteViewsPanelLook.of(InkTheme.colors(this.mode()));
  }
}

/** The Note views notice when the notes changed: the warning icon and words on its fill, with Update. */
@Component
export struct InkViewStaleNotice {
  @Prop text: ResourceStr = '';
  @Prop actionLabel: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: () => void = () => {};

  build() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: InkGlyphs.warning, color: this.look().staleIcon, iconSize: 18 })
      Text(this.text).fontSize(TypeSize.footnote).fontColor(this.look().staleText).layoutWeight(1)
      InkTextActionButton({ label: this.actionLabel, color: this.look().action, disabledColor: this.look().disabled,
        controlId: `${this.controlId}Action`, onTap: () => this.onAction() })
    }
    .width('100%')
    .padding({ left: Spacing.s3, right: Spacing.s1 })
    .borderRadius(Radius.m)
    .backgroundColor(this.look().stale)
    .id(this.controlId)
  }

  private look(): InkNoteViewsPanelLook {
    return InkNoteViewsPanelLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}
