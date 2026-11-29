// SPDX-License-Identifier: GPL-3.0-or-later

import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { mmss } from './AudioModel';
import { inkPanelShadow, InkRecordingBarLook, InkToolbarButton } from 'inkdesign';

// The recording capsule (AUD-01, flow 5): a red pill with the dot, the time and the level; a tap
// opens the recording card under it with the time, Mark, Pause and Stop and the timeline so far,
// as on the iPad and Android. It turns gray while paused and the card shows Resume. Its colors are
// the Recording bar element's (InkRecordingBarLook): the capsule, its dot and time, paused.
// AUD-25 (f5-m12 "Recording: Ask"): with AI and its "Ask during a recording" switch on, Ask comes
// before Mark moment, in the card and in the phone's bar.

@Component
export struct RecordingCapsule {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop paused: boolean = false;
  /** The marks so far, as times in ms. */
  @Prop marks: number[] = [];
  /** Flow 5 R1 (Ali 2026-11-27): on a phone, the bar above the home bar with Mark moment, Pause and Stop. */
  @Prop phoneBar: boolean = false;
  /** AUD-25: Ask about what was said so far shows (AI and its switch on). */
  @Prop askShown: boolean = false;
  @State cardOpen: boolean = false;
  onAsk: () => void = () => {
  };
  onMark: () => void = () => {
  };
  onTogglePause: () => void = () => {
  };
  onStop: () => void = () => {
  };

  build() {
    if (this.phoneBar) {
      this.bottomBar()
    } else {
      this.capsule()
    }
  }

  /** The phone's recording bar: the dot, the time and the level, then Mark moment, Pause and Stop. */
  @Builder
  bottomBar() {
    Row({ space: Spacing.s1 }) {
      Circle()
        .width(10)
        .height(10)
        .fill(this.bar().dot)
        .margin({ left: Spacing.s2 })
      Text(mmss(this.elapsedMs))
        .fontSize(TypeSize.callout)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .constraintSize({ minWidth: 52 })
      this.levelBars(this.c().danger, 2, 20)
      Blank()
      if (this.askShown) {
        InkToolbarButton({
          icon: IconPaths.sparkle,
          label: $r('app.string.ai_ask'),
          controlId: 'recordingAsk',
          onTap: () => this.onAsk()
        })
      }
      InkToolbarButton({
        icon: IconPaths.flag,
        label: $r('app.string.audio_mark'),
        controlId: 'recordingMark',
        onTap: () => this.onMark()
      })
      InkToolbarButton({
        icon: this.paused ? IconPaths.play : IconPaths.pause,
        label: this.paused ? $r('app.string.audio_resume') : $r('app.string.audio_pause'),
        controlId: 'recordingPause',
        onTap: () => this.onTogglePause()
      })
      InkToolbarButton({
        icon: IconPaths.stop,
        label: $r('app.string.audio_stop'),
        controlId: 'recordingStop',
        onTap: () => this.onStop()
      })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s2, right: Spacing.s1 })
    .borderRadius(Size.hitTarget / 2 + 4)
    .backgroundColor(this.paused ? this.bar().paused : this.c().surfaceRaised)
    .border({ width: 1, color: this.paused ? this.bar().pausedEdge : this.bar().capsuleEdge })
    .shadow(inkPanelShadow(false, 12))
    .accessibilityGroup(false)
    .id('recordingBar')
  }

  @Builder
  capsule() {
    Column({ space: Spacing.s2 }) {
      Row({ space: 8 }) {
        Circle()
          .width(8)
          .height(8)
          .fill(this.bar().dot)
        Text(mmss(this.elapsedMs))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.subhead)
          .fontColor(this.bar().time)
        this.levelBars(this.bar().time, 2, 16)
      }
      .height(36)
      .padding({ left: 10, right: 12 })
      .borderRadius(18)
      .backgroundColor(this.paused ? this.bar().paused : this.bar().capsule)
      .border({ width: 1, color: this.paused ? this.bar().pausedEdge : this.bar().capsuleEdge })
      .accessibilityText($r('app.string.audio_capsule_label'))
      .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
      .onClick(() => {
        this.cardOpen = !this.cardOpen;
      })
      // Flow 5 R3: the capsule sits in the title bar, so its card opens as a popover under it.
      .bindPopup(this.cardOpen, {
        builder: this.card(),
        placement: Placement.BottomRight,
        popupColor: this.c().surfaceRaised,
        onStateChange: (e) => {
          if (!e.isVisible) {
            this.cardOpen = false;
          }
        }
      })
      .id('recordingCapsule')
    }
    .alignItems(HorizontalAlign.End)
  }

  private bar(): InkRecordingBarLook {
    return InkRecordingBarLook.of(inkColors(this.colorMode));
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
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.audio_hide'),
          onTap: () => {
            this.cardOpen = false;
          }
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
        if (this.askShown) {
          this.cardButton($r('app.string.ai_ask'), IconPaths.sparkle, this.c().accentContainer,
            this.c().onAccentContainer, 'capsule-ask', () => {
              // The panel opens once the popover has gone.
              this.cardOpen = false;
              this.onAsk();
            })
        }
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
    .shadow(inkPanelShadow(false, 24))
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
    .responseRegion([{ x: 0, y: -2, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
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
