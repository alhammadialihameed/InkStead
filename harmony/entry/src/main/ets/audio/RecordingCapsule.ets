// SPDX-License-Identifier: GPL-3.0-or-later

import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { mmss } from './AudioModel';

// The recording capsule (AUD-01, flow 5): a red pill with the dot, the time and the level; a tap
// opens the recording card under it with the time, Mark, Pause and Stop and the timeline so far,
// as on the iPad and Android. It turns gray while paused and the card shows Resume.

/** The white the capsule text uses in both themes. */
const CAPSULE_ON = '#FFFFFF';
/** The red of an active recording (the design's #c8312b). */
const CAPSULE_RED = '#C8312B';
/** The gray of a paused recording. */
const CAPSULE_PAUSED = '#5A6A6C';

@Component
export struct RecordingCapsule {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop paused: boolean = false;
  /** The marks so far, as times in ms. */
  @Prop marks: number[] = [];
  @State cardOpen: boolean = false;
  onMark: () => void = () => {
  };
  onTogglePause: () => void = () => {
  };
  onStop: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: 8 }) {
        Circle()
          .width(8)
          .height(8)
          .fill(CAPSULE_ON)
        Text(mmss(this.elapsedMs))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.subhead)
          .fontColor(CAPSULE_ON)
        this.levelBars(CAPSULE_ON, 2, 16)
      }
      .height(36)
      .padding({ left: 10, right: 12 })
      .borderRadius(18)
      .backgroundColor(this.paused ? CAPSULE_PAUSED : CAPSULE_RED)
      .accessibilityText($r('app.string.audio_capsule_label'))
      .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
      .onClick(() => {
        this.cardOpen = !this.cardOpen;
      })
      .id('recordingCapsule')

      if (this.cardOpen) {
        this.card()
      }
    }
    .alignItems(HorizontalAlign.End)
    .width('100%')
  }

  @Builder
  card() {
    Column() {
      Row({ space: 10 }) {
        Circle().width(10).height(10).fill(this.c().danger)
        Text(this.paused ? $r('app.string.audio_state_paused') : $r('app.string.audio_record'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurfaceMuted, iconSize: 18 })
        }
        .width(34)
        .height(34)
        .responseRegion({ x: -7, y: -7, width: 48, height: 48 })
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.audio_hide'))
        .onClick(() => {
          this.cardOpen = false;
        })
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 4, bottom: 12 })

      Row({ space: 12 }) {
        Text(mmss(this.elapsedMs))
          .fontSize(26)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.c().onSurface)
          .constraintSize({ minWidth: 76 })
        this.levelBars(this.c().danger, 3, 34)
      }
      .width('100%')
      .padding(12)
      .borderRadius(14)
      .backgroundColor(this.c().surface)

      Row({ space: Spacing.s2 }) {
        this.cardButton($r('app.string.audio_mark'), IconPaths.flag, this.c().dangerContainer, this.c().danger,
          'capsule-mark', () => this.onMark())
        this.cardButton(this.paused ? $r('app.string.audio_resume') : $r('app.string.audio_pause'), '',
          this.c().surfaceSunken, this.c().onSurface, 'capsule-pause', () => this.onTogglePause())
        this.cardButton($r('app.string.audio_stop'), IconPaths.stop, this.c().danger, this.c().onDanger,
          'capsule-stop', () => {
            this.cardOpen = false;
            this.onStop();
          })
      }
      .width('100%')
      .padding({ top: 12, bottom: 10 })

      Divider().color(this.c().outline)
      Text($r('app.string.audio_timeline_so_far'))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: 4, top: 12, bottom: 4 })
        .width('100%')
      this.timelineRow(mmss(0), $r('app.string.audio_started'), false)
      ForEach(this.marks, (m: number, i: number) => {
        this.timelineRow(mmss(m), $r('app.string.audio_mark'), true)
      }, (m: number, i: number) => `${i}:${m}`)
      this.timelineRow(mmss(this.elapsedMs), this.paused ? $r('app.string.audio_paused') : $r('app.string.audio_now'), true)
    }
    .width(380)
    .padding(14)
    .borderRadius(18)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow({ radius: 24, color: '#29102022', offsetY: 12 })
    .id('recordingCard')
  }

  @Builder
  timelineRow(time: string, label: ResourceStr, strong: boolean) {
    Row({ space: 10 }) {
      Text(time)
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .constraintSize({ minWidth: 44 })
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontWeight(strong ? FontWeights.title : FontWeights.body)
        .fontColor(strong ? this.c().danger : this.c().onSurface)
    }
    .width('100%')
    .constraintSize({ minHeight: 32 })
    .padding({ left: 4, right: 4 })
  }

  @Builder
  cardButton(label: Resource, icon: string, container: string, content: string, id: string,
    action: () => void) {
    Row({ space: 6 }) {
      if (icon.length > 0) {
        InkIcon({ path: icon, color: content, iconSize: 17 })
      }
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.title)
        .fontColor(content)
    }
    .layoutWeight(1)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .borderRadius(12)
    .backgroundColor(container)
    .accessibilityText(label)
    .id(id)
    .onClick(action)
  }

  /** Eight bars that rise with the input level. */
  @Builder
  levelBars(color: string, barWidth: number, height: number) {
    Row({ space: 2 }) {
      ForEach([0, 1, 2, 3, 4, 5, 6, 7], (i: number) => {
        Row()
          .width(barWidth)
          .height(this.barHeight(i, height))
          .borderRadius(barWidth)
          .backgroundColor(color)
      }, (i: number) => `${i}`)
    }
    .height(height)
    .alignItems(VerticalAlign.Bottom)
    .accessibilityLevel('no')
  }

  private barHeight(i: number, height: number): number {
    // A static envelope so the bars differ, scaled by the level.
    const envelope = [0.55, 1, 0.7, 0.9, 0.5, 1, 0.65, 0.85];
    const level = this.paused ? 0 : this.level;
    return Math.max(3, Math.round(height * (0.3 + 0.7 * level * envelope[i])));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
