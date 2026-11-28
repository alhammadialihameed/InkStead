// SPDX-License-Identifier: GPL-3.0-or-later

import { AudioPlayer } from './AudioPlayer';

/** AppStorage keys the library's mini player reads. */
export const NOW_PLAYING_TITLE = 'inkstead.nowPlayingTitle';
export const NOW_PLAYING_ON = 'inkstead.nowPlayingOn';

/**
 * Flow 5 R11 (Ali 2026-11-27): "Keep playing after leaving the notebook" (Audio › Playback, on by
 * default). When a notebook closes while its recording plays, its player moves here and the library
 * shows a mini player; opening that notebook again takes the player back, so playback goes on.
 */
export class NowPlaying {
  private static player: AudioPlayer | undefined = undefined;
  private static path: string = '';

  /** The notebook whose recording plays on, or ''. */
  static notebook(): string {
    return NowPlaying.player !== undefined ? NowPlaying.path : '';
  }

  /** Takes over a playing player when its notebook closes. */
  static keep(player: AudioPlayer, notebookPath: string, title: string): void {
    NowPlaying.stop();
    NowPlaying.player = player;
    NowPlaying.path = notebookPath;
    player.onState = () => NowPlaying.publish();
    player.onEnded = () => NowPlaying.stop();
    player.onError = () => NowPlaying.stop();
    AppStorage.setOrCreate<string>(NOW_PLAYING_TITLE, title);
    NowPlaying.publish();
  }

  /** The player for this notebook when it plays on, handed back to its editor; undefined otherwise. */
  static take(notebookPath: string): AudioPlayer | undefined {
    const p = NowPlaying.player;
    if (p === undefined || NowPlaying.path !== notebookPath) {
      return undefined;
    }
    NowPlaying.player = undefined;
    NowPlaying.path = '';
    AppStorage.setOrCreate<string>(NOW_PLAYING_TITLE, '');
    AppStorage.setOrCreate<boolean>(NOW_PLAYING_ON, false);
    return p;
  }

  static toggle(): void {
    NowPlaying.player?.toggle();
  }

  /** The mini player's close: playback stops and the player is released. */
  static stop(): void {
    const p = NowPlaying.player;
    NowPlaying.player = undefined;
    NowPlaying.path = '';
    AppStorage.setOrCreate<string>(NOW_PLAYING_TITLE, '');
    AppStorage.setOrCreate<boolean>(NOW_PLAYING_ON, false);
    if (p !== undefined) {
      p.close().catch(() => {
      });
    }
  }

  private static publish(): void {
    AppStorage.setOrCreate<boolean>(NOW_PLAYING_ON, NowPlaying.player?.playing ?? false);
  }
}
