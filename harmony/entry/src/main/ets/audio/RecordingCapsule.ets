// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Radius, Spacing, TypeSize } from '../design/Tokens';
import { mmss } from './AudioModel';

// The recording capsule (AUD-01, design variant A3): a red bar under the title bar with the
// elapsed time, a small level meter and the Mark, Pause and Stop actions. It turns gray while
// paused and shows Resume instead of Pause.

/** The white the capsule text uses in both themes. */
const CAPSULE_ON = '#FFFFFF';
/** The red of an active recording (the design's #c8312b). */
const CAPSULE_RED = '#C8312B';
/** The gray of a paused recording. */
const CAPSULE_PAUSED = '#5A6A6C';

@Component
export struct RecordingCapsule {
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop paused: boolean = false;
  onMark: () => void = () => {
  };
  onTogglePause: () => void = () => {
  };
  onStop: () => void = () => {
  };

  build() {
    Row({ space: Spacing.s2 }) {
      Circle()
        .width(10)
        .height(10)
        .fill(CAPSULE_ON)

      Text(mmss(this.elapsedMs))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.subhead)
        .fontColor(CAPSULE_ON)

      // Level meter: four bars that rise with the input level.
      Row({ space: 2 }) {
        ForEach([0, 1, 2, 3], (i: number) => {
          Row()
            .width(3)
            .height(this.barHeight(i))
            .borderRadius(1)
            .backgroundColor(CAPSULE_ON)
        }, (i: number) => `${i}`)
      }
      .height(16)
      .alignItems(VerticalAlign.Center)
      .margin({ start: LengthMetrics.vp(Spacing.s2) })

      Blank().layoutWeight(1)

      this.capsuleButton(IconPaths.flag, 'mark', $r('app.string.audio_mark'), () => this.onMark())
      this.capsuleButton(IconPaths.pause, 'pause',
        this.paused ? $r('app.string.audio_resume') : $r('app.string.audio_pause'), () => this.onTogglePause())
      this.capsuleButton(IconPaths.stop, 'stop', $r('app.string.audio_stop'), () => this.onStop())
    }
    .width('100%')
    .height(40)
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .backgroundColor(this.paused ? CAPSULE_PAUSED : CAPSULE_RED)
    .borderRadius(Radius.m)
    .id('recordingCapsule')
  }

  private barHeight(i: number): number {
    // A static envelope so the four bars differ, scaled by the level.
    const envelope = [4, 9, 13, 7];
    return Math.max(3, Math.round((envelope[i] + 3) * (0.35 + this.level * 0.65)));
  }

  @Builder
  capsuleButton(icon: string, id: string, label: Resource, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: icon, color: CAPSULE_ON, iconSize: 20 })
    }
    .width(36)
    .height(36)
    // A 48 vp touch target around the smaller visual (design/accessibility.md).
    .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
    .backgroundColor(Color.Transparent)
    .accessibilityText(label)
    .id(`capsule-${id}`)
    .onClick(action)
  }
}
