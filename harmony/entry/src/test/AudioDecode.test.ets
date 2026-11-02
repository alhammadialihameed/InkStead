// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  convertedPath,
  keptAsIs,
  pcmSource,
  PeaksLoader,
  placeholderBars,
  VOICE_BARS,
  WaveformCache
} from '../main/ets/audio/AudioDecodeModel';

/** Reads `id` from the cache and waits until the loader is done with it. */
function loaded(cache: WaveformCache, id: string, path: string): Promise<number[]> {
  return new Promise<number[]>((resolve) => {
    cache.onLoaded = (done: string) => {
      if (done === id) {
        resolve(cache.get(id, path));
      }
    };
    cache.get(id, path);
  });
}

function ramp(count: number): number[] {
  const out: number[] = [];
  for (let i = 0; i < count; i++) {
    out.push(0.12 + 0.88 * i / Math.max(1, count - 1));
  }
  return out;
}

export default function audioDecodeTest() {
  describe('AudioDecodeModel', () => {
    it('keepsAacImportsAndConvertsTheRest', 0, () => {
      expect(keptAsIs('Lecture.m4a')).assertTrue();
      expect(keptAsIs('Lecture.M4A')).assertTrue();
      expect(keptAsIs('voice.aac')).assertTrue();
      expect(keptAsIs('talk.mp4')).assertTrue();
      expect(keptAsIs('book.m4b')).assertTrue();
      expect(keptAsIs('song.mp3')).assertFalse();
      expect(keptAsIs('memo.wav')).assertFalse();
      expect(keptAsIs('take.flac')).assertFalse();
      expect(keptAsIs('voice.opus')).assertFalse();
      expect(keptAsIs('noextension')).assertFalse();
      expect(keptAsIs('.aac')).assertFalse();
      expect(convertedPath('/cache/import-1')).assertEqual('/cache/import-1.aac');
    });

    it('takesKeptPcmFirstThenTheDecoder', 0, () => {
      expect(pcmSource('/files/speech-pcm/v.pcm', true)).assertEqual('kept');
      expect(pcmSource('/files/speech-pcm/v.pcm', false)).assertEqual('kept');
      expect(pcmSource('', true)).assertEqual('decode');
      expect(pcmSource('', false)).assertEqual('none');
    });

    it('drawsTheSamePlaceholderForAnId', 0, () => {
      const a = placeholderBars('v_01J', VOICE_BARS);
      expect(a.length).assertEqual(VOICE_BARS);
      expect(JSON.stringify(placeholderBars('v_01J', VOICE_BARS))).assertEqual(JSON.stringify(a));
      expect(JSON.stringify(placeholderBars('v_02K', VOICE_BARS)) === JSON.stringify(a)).assertFalse();
      for (const h of a) {
        expect(h >= 0.25 && h <= 1).assertTrue();
      }
    });

    it('readsTheWaveformOnceAndKeepsIt', 0, async () => {
      let calls = 0;
      let asked = '';
      const loader: PeaksLoader = (path: string, count: number) => {
        calls++;
        asked = path;
        return Promise.resolve(ramp(count));
      };
      const cache = new WaveformCache(loader, VOICE_BARS);
      expect(cache.has('v1')).assertFalse();
      const bars = await loaded(cache, 'v1', '/lib/voice/v1.aac');
      expect(asked).assertEqual('/lib/voice/v1.aac');
      expect(cache.has('v1')).assertTrue();
      expect(JSON.stringify(bars)).assertEqual(JSON.stringify(ramp(VOICE_BARS)));
      cache.get('v1', '/lib/voice/v1.aac');
      cache.get('v1', '/lib/voice/v1.aac');
      expect(calls).assertEqual(1);
    });

    it('fallsBackWhenTheAudioCannotBeRead', 0, async () => {
      const failing: PeaksLoader = () => Promise.reject(new Error('not a container the system reads'));
      const cache = new WaveformCache(failing, VOICE_BARS);
      const bars = await loaded(cache, 'v2', '/lib/voice/v2.aac');
      expect(cache.has('v2')).assertTrue();
      expect(JSON.stringify(bars)).assertEqual(JSON.stringify(placeholderBars('v2', VOICE_BARS)));

      // A reply of the wrong length is not drawn either.
      const short: PeaksLoader = () => Promise.resolve([1, 1]);
      const other = new WaveformCache(short, VOICE_BARS);
      const fallback = await loaded(other, 'v3', '/lib/voice/v3.aac');
      expect(fallback.length).assertEqual(VOICE_BARS);
      expect(JSON.stringify(fallback)).assertEqual(JSON.stringify(placeholderBars('v3', VOICE_BARS)));
    });

    it('drawsPlaceholdersWithoutADecoder', 0, () => {
      const cache = new WaveformCache(null, VOICE_BARS);
      expect(JSON.stringify(cache.get('v4', '/lib/voice/v4.aac')))
        .assertEqual(JSON.stringify(placeholderBars('v4', VOICE_BARS)));
      expect(cache.has('v4')).assertFalse();
      // No path (a voice note without audio): nothing to read.
      let calls = 0;
      const loader: PeaksLoader = (path: string, count: number) => {
        calls++;
        return Promise.resolve(ramp(count));
      };
      new WaveformCache(loader, VOICE_BARS).get('v5', '');
      expect(calls).assertEqual(0);
    });
  });
}
