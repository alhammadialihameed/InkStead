// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { DEFAULT_BITRATE, DEFAULT_LEAD_IN_S, SKIP_MS } from './AudioModel';

/** Recording quality in bit/s, as on Android: speech, standard, high (AUD-01). */
export const AUDIO_BITRATES: number[] = [48000, 64000, 128000];
/** Lead-in on tap (AUD-02), seconds. */
export const AUDIO_LEAD_INS: number[] = [0, 1, 2, 3, 5, 10];
/** Skip step (AUD-05), seconds. */
export const AUDIO_SKIP_STEPS: number[] = [5, 10, 15, 30];

/**
 * Settings › Audio, speech and AI › Recording and Playing recordings, kept on this device as on
 * Android (AudioPrefs): the recording quality, the lead-in when you tap a stroke, the skip step and
 * the speed a recording starts at.
 */
export class AudioPrefs {
  private static store: preferences.Preferences | undefined = undefined;

  static load(context: common.Context): void {
    if (AudioPrefs.store !== undefined) {
      return;
    }
    try {
      AudioPrefs.store = preferences.getPreferencesSync(context, { name: 'audio' });
    } catch (e) {
      // Defaults only, for this session.
    }
  }

  private static read(key: string, fallback: number): number {
    try {
      return AudioPrefs.store !== undefined ? AudioPrefs.store.getSync(key, fallback) as number : fallback;
    } catch (e) {
      return fallback;
    }
  }

  static set(key: string, value: number): void {
    const store = AudioPrefs.store;
    if (store === undefined) {
      return;
    }
    try {
      store.putSync(key, value);
      store.flush();
    } catch (e) {
      // Kept for this session only.
    }
  }

  static bitrate(): number {
    return AudioPrefs.read('audio.bitrate', DEFAULT_BITRATE);
  }

  static leadInS(): number {
    return AudioPrefs.read('audio.leadInS', DEFAULT_LEAD_IN_S);
  }

  static skipMs(): number {
    return AudioPrefs.read('audio.skipS', SKIP_MS / 1000) * 1000;
  }

  static speed(): number {
    return AudioPrefs.read('audio.speed', 1);
  }

  /** Settings › Audio and AI › Restore defaults (flow 8): recording and playback as they came. */
  static restoreDefaults(): void {
    AudioPrefs.set('audio.bitrate', DEFAULT_BITRATE);
    AudioPrefs.set('audio.leadInS', DEFAULT_LEAD_IN_S);
    AudioPrefs.set('audio.skipS', SKIP_MS / 1000);
    AudioPrefs.set('audio.speed', 1);
    AudioPrefs.set('audio.skipSilence', 0);
    AudioPrefs.set('audio.keepPlaying', 1);
  }

  /** Flow 5 R11: playback goes on after leaving the notebook, with the library's mini player. On by default. */
  static keepPlaying(): boolean {
    return AudioPrefs.read('audio.keepPlaying', 1) === 1;
  }

  /** Skip silence in the player's options (flow 5), off until turned on. */
  static skipSilence(): boolean {
    return AudioPrefs.read('audio.skipSilence', 0) === 1;
  }
}
