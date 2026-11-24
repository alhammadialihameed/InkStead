// SPDX-License-Identifier: GPL-3.0-or-later

import { RecordingEvent, RecordingInfo, ReplayMode, ReplaySettings } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { formatDateTime } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { recordingAudioPath } from '../speech/SpeechModel';
import { TranscriptView } from '../speech/TranscriptView';
import { mmss, REPLAY_MODES, speedLabel, SPEED_STEPS } from './AudioModel';
import { inkMenu } from '../design/SheetStyle';
import { InkSlider, InkSwitch } from 'inkdesign';

// The audio panel (AUD-01, AUD-02, AUD-05, AUD-06): the list of a notebook's recordings and, for
// the selected one, the player with back/forward 15 s, the speed step, the timeline, the marks,
// the replay mode and import, rename and delete. The panel is a sheet the editor shows from the
// waveform button.

/** The replay mode names in the UI, in REPLAY_MODES order. */
function replayLabel(mode: ReplayMode): Resource {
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

@Component
export struct AudioPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop recordings: RecordingInfo[] = [];
  @Prop selectedRec: string = '';
  /** M5: the notebook's library path, for the recording's transcript (AUD-11). */
  @Prop notebookPath: string = '';
  @Prop playing: boolean = false;
  @Prop positionMs: number = 0;
  @Prop durationMs: number = 0;
  @Prop speed: number = 1;
  /** Settings › Playing recordings › Skip step. */
  @Prop skipMs: number = 15000;
  @Prop replay: ReplaySettings = { mode: 'follow', followPage: true, futureOpacity: 0.2, highlightMs: 3000,
    showUntimestamped: true };
  onSelect: (rec: string) => void = () => {
  };
  onTogglePlay: () => void = () => {
  };
  onSkip: (deltaMs: number) => void = () => {
  };
  onSpeed: (speed: number) => void = () => {
  };
  onSeek: (ms: number) => void = () => {
  };
  onImport: () => void = () => {
  };
  onRename: (rec: string) => void = () => {
  };
  onDelete: (rec: string) => void = () => {
  };
  onReplayMode: (mode: ReplayMode) => void = () => {
  };
  onFollowPage: (on: boolean) => void = () => {
  };
  onClose: () => void = () => {
  };

  private locale: string = AppSettings.localeTag();

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        Text($r('app.string.audio_panel_title'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        this.textButton($r('app.string.audio_import'), 'importAudio', () => this.onImport())
        this.iconButton(IconPaths.close, 'close', $r('app.string.back'), () => this.onClose())
      }
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s4 })

      Divider().color(this.c().outline)

      if (this.recordings.length === 0) {
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.audio_empty'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurfaceMuted)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Row() {
          // The recordings list.
          Column() {
            ForEach(this.recordings, (rec: RecordingInfo) => {
              this.recordingRow(rec)
            }, (rec: RecordingInfo) => rec.id)
          }
          .width(220)
          .layoutWeight(0)

          Divider().vertical(true).color(this.c().outline)

          // The selected recording: player, timeline, marks, replay and manage.
          Scroll() {
            Column() {
              this.playerSection()
              if (this.selectedAudioPath().length > 0) {
                TranscriptView({
                  audioPath: this.selectedAudioPath(),
                  positionMs: this.positionMs,
                  playing: this.playing,
                  onSeek: (ms: number) => this.onSeek(ms)
                })
                  .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s4 })
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .align(Alignment.Top)
        }
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  recordingRow(rec: RecordingInfo) {
    Row({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        Text(rec.title)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.recordingSubtitle(rec))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(rec.id === this.selectedRec ? this.c().accentContainer : Color.Transparent)
    .id(`recording-${rec.id}`)
    .onClick(() => this.onSelect(rec.id))
  }

  /** The library path of the selected recording's audio, '' when none is selected. */
  private selectedAudioPath(): string {
    const rec = this.recordings.find((r: RecordingInfo) => r.id === this.selectedRec);
    return rec === undefined || this.notebookPath.length === 0 ? '' : recordingAudioPath(this.notebookPath, rec.file);
  }

  private recordingSubtitle(rec: RecordingInfo): string {
    const started = new Date(rec.started).getTime();
    const when = Number.isFinite(started) ? formatDateTime(started, this.locale) : rec.started;
    return `${when} · ${mmss(rec.durationMs)}`;
  }

  @Builder
  playerSection() {
    Column({ space: Spacing.s3 }) {
      Text(this.selectedTitle())
        .fontSize(TypeSize.body)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      // Transport: back, play/pause, forward (the skip step, 15 s unless changed), speed.
      Row({ space: Spacing.s2 }) {
        this.skipButton(IconPaths.restore, $r('app.string.aud_back_s', this.skipMs / 1000), -this.skipMs, 'back15')
        this.roundButton(this.playing ? IconPaths.pause : IconPaths.play,
          this.playing ? $r('app.string.audio_pause') : $r('app.string.audio_play'), 'toggle', () => this.onTogglePlay())
        this.skipButton(IconPaths.skipForward, $r('app.string.aud_forward_s', this.skipMs / 1000), this.skipMs, 'fwd15')
        Button(speedLabel(this.speed))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surface)
          .border({ width: 1, color: this.c().outline })
          .height(Size.hitTarget)
          .padding({ left: Spacing.s3, right: Spacing.s3 })
          .id('speedButton')
          .bindMenu(this.speedMenu(), inkMenu())
      }
      .width('100%')

      // Timeline with a marker per bookmark, and the position readout.
      InkSlider({
        value: this.sliderValue(),
        min: 0,
        max: Math.max(1, this.durationMs),
        step: 100,
        label: $r('app.string.audio_position'),
        onValue: (v: number) => {
          this.onSeek(v);
        }
      })
        .layoutWeight(1)
      Row() {
        Text(mmss(this.positionMs))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        Blank().layoutWeight(1)
        Text(mmss(this.durationMs))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')

      if (this.marks().length > 0) {
        Divider().color(this.c().outline)
        Text($r('app.string.audio_marks'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        ForEach(this.marks(), (m: RecordingEvent) => {
          Row({ space: Spacing.s2 }) {
            Text(mmss(m.atMs))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
            Text(m.detail.length > 0 ? m.detail : $r('app.string.audio_mark'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurface)
          }
          .width('100%')
          .padding({ top: Spacing.s1, bottom: Spacing.s1 })
        }, (m: RecordingEvent) => `${m.atMs}-${m.detail}`)
      }

      Divider().color(this.c().outline)

      // Replay modes (AUD-03).
      Row({ space: Spacing.s2 }) {
        Text($r('app.string.audio_replay'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Button(replayLabel(this.replay.mode))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surface)
          .border({ width: 1, color: this.c().outline })
          .height(36)
          .padding({ left: Spacing.s3, right: Spacing.s3 })
          .id('replayMode')
          .bindMenu(this.replayMenu(), inkMenu())
      }
      .width('100%')
      Row() {
        Text($r('app.string.audio_follow_page'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.replay.followPage,
          label: $r('app.string.audio_follow_page'),
          onToggle: (on: boolean) => this.onFollowPage(on)
        })
      }
      .width('100%')

      Divider().color(this.c().outline)

      Row({ space: Spacing.s2 }) {
        this.textButton($r('app.string.rename'), 'renameRecording', () => this.onRename(this.selectedRec))
        this.textButton($r('app.string.delete'), 'deleteRecording', () => this.onDelete(this.selectedRec))
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s4 })
  }

  @Builder
  speedMenu() {
    Menu() {
      ForEach(SPEED_STEPS, (s: number) => {
        MenuItem({ content: speedLabel(s) })
          .selected(this.speed === s)
          .selectIcon(true)
          .onClick(() => this.onSpeed(s))
      }, (s: number) => `${s}`)
    }
  }

  @Builder
  replayMenu() {
    Menu() {
      ForEach(REPLAY_MODES, (m: ReplayMode) => {
        MenuItem({ content: replayLabel(m) })
          .selected(this.replay.mode === m)
          .selectIcon(true)
          .onClick(() => this.onReplayMode(m))
      }, (m: ReplayMode) => m)
    }
  }

  @Builder
  skipButton(icon: string, label: Resource, delta: number, id: string) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: icon, color: this.c().onSurface, iconSize: 20 })
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .backgroundColor(this.c().surface)
    .border({ width: 1, color: this.c().outline })
    .accessibilityText(label)
    .id(id)
    .onClick(() => this.onSkip(delta))
  }

  @Builder
  roundButton(icon: string, label: Resource, id: string, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: icon, color: this.c().onAccent, iconSize: 22 })
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .backgroundColor(this.c().accent)
    .accessibilityText(label)
    .id(id)
    .onClick(action)
  }

  @Builder
  textButton(label: Resource, id: string, action: () => void) {
    Button(label)
      .fontSize(TypeSize.callout)
      .fontWeight(FontWeights.callout)
      .fontColor(this.c().accent)
      .backgroundColor(Color.Transparent)
      .height(Size.hitTarget)
      .id(id)
      .onClick(action)
  }

  @Builder
  iconButton(icon: string, id: string, label: Resource, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: icon, color: this.c().onSurface })
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .backgroundColor(Color.Transparent)
    .accessibilityText(label)
    .id(id)
    .onClick(action)
  }

  private selected(): RecordingInfo | undefined {
    return this.recordings.find((r: RecordingInfo) => r.id === this.selectedRec);
  }

  private selectedTitle(): string {
    const rec = this.selected();
    return rec === undefined ? '' : rec.title;
  }

  private marks(): RecordingEvent[] {
    const rec = this.selected();
    if (rec === undefined) {
      return [];
    }
    return rec.events.filter((e: RecordingEvent) => e.kind === 'marker');
  }

  private sliderValue(): number {
    return Math.max(0, Math.min(this.durationMs, this.positionMs));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
