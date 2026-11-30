// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { avSession } from '@kit.AVSessionKit';
import { media } from '@kit.MediaKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LockState } from '../encryption/LockState';

// The playback side of AUD-05: one AVPlayer per notebook editor, with the fixed speed steps, the
// 15-second skip, a position tick for the timeline and an AVSession so the lock screen and
// headphones can control it. Speed and position are the core's millisecond clock.

const TAG = 'Inkstead';

/** The PlaybackSpeed for a fixed step; anything unknown plays at 1x. */
function playbackSpeed(speed: number): media.PlaybackSpeed {
  switch (speed) {
    case 0.5:
      return media.PlaybackSpeed.SPEED_FORWARD_0_50_X;
    case 0.75:
      return media.PlaybackSpeed.SPEED_FORWARD_0_75_X;
    case 1.25:
      return media.PlaybackSpeed.SPEED_FORWARD_1_25_X;
    case 1.5:
      return media.PlaybackSpeed.SPEED_FORWARD_1_50_X;
    case 1.75:
      return media.PlaybackSpeed.SPEED_FORWARD_1_75_X;
    case 2:
      return media.PlaybackSpeed.SPEED_FORWARD_2_00_X;
    case 3:
      return media.PlaybackSpeed.SPEED_FORWARD_3_00_X;
    default:
      return media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
  }
}

/**
 * Plays one recording with AVPlayer. The panel drives it; the notebook editor reads the position
 * for the timeline and the replay modes. All calls are async and caught, so a player error never
 * takes the panel down.
 */
export class AudioPlayer {
  /** Playing, paused or duration changed; the panel refreshes. */
  onState: () => void = () => {
  };
  /** The end of the recording was reached. */
  onEnded: () => void = () => {
  };
  onError: (message: string) => void = () => {
  };

  playing: boolean = false;
  durationMs: number = 0;
  positionMs: number = 0;
  speed: number = 1;
  /** The recording id currently loaded, or ''. */
  currentRec: string = '';

  private player: media.AVPlayer | undefined = undefined;
  private session: avSession.AVSession | undefined = undefined;
  private context: common.UIAbilityContext | undefined = undefined;
  private title: string = '';
  private path: string = '';
  private seekPending: boolean = false;

  /** True when a recording is loaded and ready to play. */
  isLoaded(): boolean {
    return this.player !== undefined && this.currentRec.length > 0;
  }

  /** Loads a recording file. The path is absolute; the core resolves it with audioPath. */
  async open(path: string, rec: string, title: string, context: common.UIAbilityContext): Promise<void> {
    await this.close();
    this.context = context;
    this.path = path;
    this.title = title;
    this.currentRec = rec;
    this.positionMs = 0;
    this.durationMs = 0;
    this.playing = false;
    try {
      const player = await media.createAVPlayer();
      player.on('stateChange', (_state: media.AVPlayerState, reason: media.StateChangeReason) => {
        if (_state === 'completed') {
          this.playing = false;
          this.onEnded();
          this.onState();
        }
      });
      player.on('timeUpdate', (time: number) => {
        this.positionMs = time;
        this.onState();
      });
      player.on('error', (err: Object) => {
        hilog.warn(0x0000, TAG, 'player error: %{public}s', JSON.stringify(err));
        this.onError('Could not play this recording');
      });
      player.url = `file://${path}`;
      await player.prepare();
      this.player = player;
      this.durationMs = player.duration;
      this.setupSession(context);
      this.onState();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'open recording failed: %{public}s', JSON.stringify(e));
      this.onError('Could not play this recording');
      this.currentRec = '';
    }
  }

  async play(): Promise<void> {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    try {
      await player.play();
      this.playing = true;
      this.applySpeed();
      this.updateSession();
      this.onState();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'play failed: %{public}s', JSON.stringify(e));
    }
  }

  async pause(): Promise<void> {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    try {
      await player.pause();
      this.playing = false;
      this.updateSession();
      this.onState();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'pause failed: %{public}s', JSON.stringify(e));
    }
  }

  /** Plays or pauses. */
  toggle(): void {
    if (this.playing) {
      this.pause();
    } else {
      this.play();
    }
  }

  /** Seeks to a position; keeps playing when it was playing. */
  async seek(ms: number): Promise<void> {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    const target = Math.max(0, Math.min(this.durationMs, ms));
    this.seekPending = true;
    try {
      player.seek(target, media.SeekMode.SEEK_CLOSEST);
      this.positionMs = target;
      this.onState();
      this.updateSession();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'seek failed: %{public}s', JSON.stringify(e));
    } finally {
      this.seekPending = false;
    }
  }

  /** Back or forward by the skip step (15 seconds). */
  skip(deltaMs: number): void {
    this.seek(this.positionMs + deltaMs);
  }

  /** Sets the playback speed (a fixed step). */
  setSpeed(speed: number): void {
    this.speed = speed;
    this.applySpeed();
    this.updateSession();
    this.onState();
  }

  private applySpeed(): void {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    try {
      player.setSpeed(playbackSpeed(this.speed));
    } catch (e) {
      hilog.warn(0x0000, TAG, 'setSpeed failed: %{public}s', JSON.stringify(e));
    }
  }

  async close(): Promise<void> {
    const player = this.player;
    this.player = undefined;
    this.currentRec = '';
    this.playing = false;
    this.teardownSession();
    if (player !== undefined) {
      try {
        await player.release();
      } catch (e) {
        hilog.warn(0x0000, TAG, 'release failed: %{public}s', JSON.stringify(e));
      }
    }
    this.onState();
  }

  // AVSession (lock screen and headphones, AUD-05 step 5)

  private onNames: () => void = () => {
    this.publishSession();
  };

  private setupSession(context: common.UIAbilityContext): void {
    try {
      avSession.createAVSession(context, 'inkstead-audio', 'audio').then((s: avSession.AVSession) => {
        this.session = s;
        LockState.watchNames(this.onNames);
        s.on('play', () => {
          this.play();
        });
        s.on('pause', () => {
          this.pause();
        });
        s.on('seek', (time: number) => {
          this.seek(time);
        });
        s.activate().then(() => {
          this.publishSession();
        }).catch(() => {
        });
      }).catch(() => {
        this.session = undefined;
      });
    } catch (e) {
      this.session = undefined;
    }
  }

  private publishSession(): void {
    const session = this.session;
    if (session === undefined) {
      return;
    }
    try {
      const meta: avSession.AVMetadata = {
        assetId: this.currentRec,
        // With the app lock on, the media controls don't name the recording.
        title: LockState.hidesNames() ? 'Inkstead' : this.title,
        artist: 'Inkstead',
        duration: this.durationMs
      };
      session.setAVMetadata(meta).catch(() => {
      });
      this.updateSession();
    } catch (e) {
      // Metadata is best effort.
    }
  }

  private updateSession(): void {
    const session = this.session;
    if (session === undefined) {
      return;
    }
    try {
      const state: avSession.AVPlaybackState = {
        state: this.playing ? avSession.PlaybackState.PLAYBACK_STATE_PLAY :
          avSession.PlaybackState.PLAYBACK_STATE_PAUSE,
        speed: this.speed,
        position: { elapsedTime: this.positionMs, updateTime: Date.now() }
      };
      session.setAVPlaybackState(state).catch(() => {
      });
    } catch (e) {
      // Playback state is best effort.
    }
  }

  private teardownSession(): void {
    const session = this.session;
    this.session = undefined;
    LockState.unwatchNames(this.onNames);
    if (session !== undefined) {
      try {
        session.deactivate().catch(() => {
        });
      } catch (e) {
        // Already gone.
      }
    }
  }
}
