// SPDX-License-Identifier: GPL-3.0-or-later

import { ReplayMode, ReplaySettings } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { strArgs } from '../study/StudyText';
import { mmss, REPLAY_MODES, SPEED_STEPS, speedLabel } from './AudioModel';
import { InkButton, InkButtonVariant, InkSwitch } from 'inkdesign';

// The audio capsule under the title bar (flow 5, as on Android and the iPad): back and forward by
// the skip step, play or pause, the recording's title and time (a tap opens the recordings), the
// position as a waveform with the played part in the accent, the marked moments as numbered red
// flags and a thin playhead, the speed, the playback options and Hide. The waveform bars are the
// recording's real levels when the system codecs can read them.

/** A bar of the waveform: its height and whether it was played. */
class WaveBar {
  key: string;
  height: number;
  played: boolean;

  constructor(key: string, height: number, played: boolean) {
    this.key = key;
    this.height = height;
    this.played = played;
  }
}

/** A marked moment on the waveform: its number and where it sits, 0..1. */
class WaveMark {
  n: number;
  at: number;

  constructor(n: number, at: number) {
    this.n = n;
    this.at = at;
  }
}

function modeLabel(mode: ReplayMode): Resource {
  switch (mode) {
    case 'dimfuture':
      return $r('app.string.audio_replay_dim_future');
    case 'buildup':
      return $r('app.string.audio_replay_build_up');
    case 'off':
      return $r('app.string.audio_replay_off');
    default:
      return $r('app.string.audio_replay_follow');
  }
}

function modeHint(mode: ReplayMode): Resource {
  switch (mode) {
    case 'dimfuture':
      return $r('app.string.audio_hint_dim');
    case 'buildup':
      return $r('app.string.audio_hint_build');
    case 'off':
      return $r('app.string.audio_hint_off');
    default:
      return $r('app.string.audio_hint_follow');
  }
}

@Component
export struct PlayerCapsule {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop title: string = '';
  @Prop playing: boolean = false;
  @Prop positionMs: number = 0;
  @Prop durationMs: number = 0;
  @Prop speed: number = 1;
  @Prop skipMs: number = 15000;
  /** The waveform's bar heights, 0..1. */
  @Prop bars: number[] = [];
  /** The marked moments' times in order: the first is "Marked moment 1". */
  @Prop marks: number[] = [];
  @Prop replay: ReplaySettings = { mode: 'follow', followPage: true, futureOpacity: 0.2, highlightMs: 3000,
    showUntimestamped: true };
  @Prop skipSilence: boolean = false;
  @State optionsOpen: boolean = false;
  @State waveWidth: number = 0;
  onTogglePlay: () => void = () => {
  };
  onSkip: (deltaMs: number) => void = () => {
  };
  onSeek: (ms: number) => void = () => {
  };
  onSpeed: (speed: number) => void = () => {
  };
  onTitle: () => void = () => {
  };
  onHide: () => void = () => {
  };
  onReplayMode: (mode: ReplayMode) => void = () => {
  };
  onFollowPage: (on: boolean) => void = () => {
  };
  onSkipSilence: (on: boolean) => void = () => {
  };

  build() {
    Column({ space: Spacing.s2 }) {
      this.capsule()
      if (this.optionsOpen) {
        this.options()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  capsule() {
    Row({ space: 6 }) {
      this.skipButton(true)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: this.playing ? IconPaths.pause : IconPaths.play, color: this.c().onAccent, iconSize: 18 })
      }
      .width(40)
      .height(40)
      .backgroundColor(this.c().accent)
      .accessibilityText(this.playing ? $r('app.string.audio_pause') : $r('app.string.audio_play'))
      .id('capsulePlay')
      .onClick(() => this.onTogglePlay())
      this.skipButton(false)

      Column({ space: 1 }) {
        Text(this.title)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${mmss(this.positionMs)} / ${mmss(this.durationMs)}`)
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 200 })
      .padding({ left: 4, right: 6 })
      .accessibilityGroup(true)
      .id('capsuleTitle')
      .onClick(() => this.onTitle())

      this.waveform()

      InkButton({
        label: speedLabel(this.speed),
        variant: InkButtonVariant.SECONDARY,
        controlId: 'capsuleSpeed',
        onTap: () => this.onSpeed(this.nextSpeed())
      })
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.filter, color: this.c().onSurface, iconSize: 20 })
      }
      .width(36)
      .height(36)
      .backgroundColor(this.optionsOpen ? this.c().accentContainer : Color.Transparent)
      .accessibilityText($r('app.string.audio_options'))
      .id('capsuleOptions')
      .onClick(() => {
        this.optionsOpen = !this.optionsOpen;
      })
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Stack() {
          InkIcon({ path: IconPaths.chevronDown, color: this.c().onSurfaceMuted, iconSize: 20 })
        }
        .rotate({ angle: 180 })
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.audio_hide_player'))
      .id('capsuleHide')
      .onClick(() => this.onHide())
    }
    .width('100%')
    .constraintSize({ maxWidth: 680, minHeight: 52 })
    .padding({ left: 6, right: 8 })
    .borderRadius(26)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow({ radius: 16, color: '#22102022', offsetY: 4 })
    .id('playerCapsule')
  }

  /** The design's 15 s icons for the 15 s skip; plain arrows for other skip times. */
  private skipIcon(back: boolean): string {
    if (this.skipMs === 15000) {
      return back ? IconPaths.skipBack15 : IconPaths.skipForward15;
    }
    return back ? IconPaths.restore : IconPaths.skipForward;
  }

  @Builder
  skipButton(back: boolean) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: this.skipIcon(back), color: this.c().onSurface, iconSize: 22 })
    }
    .width(36)
    .height(36)
    .backgroundColor(Color.Transparent)
    .accessibilityText(back ? $r('app.string.aud_back_s', this.skipMs / 1000) : $r('app.string.aud_forward_s', this.skipMs / 1000))
    .id(back ? 'capsuleBack' : 'capsuleForward')
    .onClick(() => this.onSkip(back ? -this.skipMs : this.skipMs))
  }

  /** The bars, the numbered flags above them and the playhead; a tap seeks. */
  @Builder
  waveform() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row({ space: 2 }) {
        ForEach(this.waveBars(), (b: WaveBar) => {
          Column()
            .layoutWeight(1)
            .height(Math.max(3, 20 * b.height))
            .borderRadius(2)
            .backgroundColor(b.played ? this.c().accent : this.c().outlineStrong)
            .opacity(b.played ? 1 : 0.55)
        }, (b: WaveBar) => `${b.key}:${b.played}`)
      }
      .width('100%')
      .height(36)
      .padding({ top: 6 })
      .alignItems(VerticalAlign.Center)

      ForEach(this.waveMarks(), (m: WaveMark) => {
        Row({ space: 1 }) {
          InkIcon({ path: IconPaths.flag, color: this.c().danger, iconSize: 10 })
          Text(`${m.n}`)
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.c().danger)
        }
        .position({ x: Math.max(0, this.waveWidth * m.at - 2), y: -2 })
        .hitTestBehavior(HitTestMode.None)
      }, (m: WaveMark) => `${m.n}:${m.at}`)

      Column()
        .width(2)
        .height(26)
        .borderRadius(1)
        .backgroundColor(this.c().onSurface)
        .position({ x: Math.max(0, this.waveWidth * this.fraction(this.positionMs) - 1), y: 8 })
        .hitTestBehavior(HitTestMode.None)
    }
    .layoutWeight(1)
    .height(36)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      this.waveWidth = newArea.width as number;
    })
    .accessibilityText(this.waveLabel())
    .id('capsuleWaveform')
    .onClick((e: ClickEvent) => {
      if (this.waveWidth > 0 && this.durationMs > 0) {
        this.onSeek(Math.round(Math.min(1, Math.max(0, e.x / this.waveWidth)) * this.durationMs));
      }
    })
  }

  /** How ink shows while playing, Skip silence and Follow page (Main's options popover). */
  @Builder
  options() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.audio_show_ink'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: 2 }) {
        ForEach(REPLAY_MODES, (m: ReplayMode) => {
          Text(modeLabel(m))
            .fontSize(13)
            .fontWeight(FontWeights.title)
            .fontColor(this.replay.mode === m ? this.c().accent : this.c().onSurface)
            .textAlign(TextAlign.Center)
            .maxLines(2)
            .layoutWeight(1)
            .padding({ top: 6, bottom: 6, left: 2, right: 2 })
            .borderRadius(8)
            .backgroundColor(this.replay.mode === m ? this.c().surfaceRaised : Color.Transparent)
            .id(`capsuleMode-${m}`)
            .onClick(() => this.onReplayMode(m))
        }, (m: ReplayMode) => m)
      }
      .width('100%')
      .padding(3)
      .borderRadius(11)
      .backgroundColor(this.c().surfaceSunken)
      Text(modeHint(this.replay.mode))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      this.switchRow($r('app.string.audio_skip_silence'), this.skipSilence, 'capsuleSkipSilence',
        (on: boolean) => this.onSkipSilence(on))
      this.switchRow($r('app.string.audio_follow_page'), this.replay.followPage, 'capsuleFollowPage',
        (on: boolean) => this.onFollowPage(on))
    }
    .width(360)
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .borderRadius(18)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow({ radius: 24, color: '#29102022', offsetY: 8 })
    .id('capsuleOptionsPanel')
  }

  @Builder
  switchRow(label: Resource, on: boolean, id: string, action: (on: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: on,
        label: label,
        controlId: id,
        onToggle: (v: boolean) => action(v)
      })
    }
    .width('100%')
  }

  private fraction(ms: number): number {
    return this.durationMs <= 0 ? 0 : Math.min(1, Math.max(0, ms / this.durationMs));
  }

  private waveBars(): WaveBar[] {
    const played = this.fraction(this.positionMs);
    const n = this.bars.length;
    return this.bars.map((h: number, i: number) => new WaveBar(`${i}`, h, (i + 0.5) / n < played));
  }

  private waveMarks(): WaveMark[] {
    return this.marks.map((t: number, i: number) => new WaveMark(i + 1, this.fraction(t)));
  }

  /** "Position. Marked moment 1 at 0:34. Marked moment 2 at 1:10", for screen readers. */
  private waveLabel(): string {
    const ctx = getContext(this);
    const parts: string[] = [strArgs(ctx, $r('app.string.audio_position'), [])];
    this.marks.forEach((t: number, i: number) => {
      parts.push(strArgs(ctx, $r('app.string.audio_mark_at'), [i + 1, mmss(t)]));
    });
    return parts.join('. ');
  }

  private nextSpeed(): number {
    const i = SPEED_STEPS.indexOf(this.speed);
    return SPEED_STEPS[(i + 1) % SPEED_STEPS.length];
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
