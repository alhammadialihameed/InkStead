// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { ttsLanguage, ttsSpeed } from '../main/ets/listen/NoteSpeaker';
import { PcmFormat, silence, wavHeader, wavOf } from '../main/ets/listen/WavWriter';
import { removeAll } from '../main/ets/listen/SpokenSave';

export default function listenTest() {
  describe('Listen', () => {
    it('speedStaysInRange', 0, () => {
      expect(ttsSpeed(1)).assertEqual(1);
      expect(ttsSpeed(0.1)).assertEqual(0.5);
      expect(ttsSpeed(5)).assertEqual(2);
    });

    it('languageTags', 0, () => {
      expect(ttsLanguage('nl', 'nl')).assertEqual('nl-NL');
      expect(ttsLanguage('ar', '')).assertEqual('ar');
      expect(ttsLanguage('', 'NL')).assertEqual('');
    });
  });
}


export function wavTest() {
  describe('ListenWav', () => {
    it('writesAPcmWav', 0, () => {
      const f: PcmFormat = { sampleRate: 16000, sampleBit: 16, channels: 1 };
      const head = new DataView(wavHeader(f, 320));
      expect(String.fromCharCode(head.getUint8(0), head.getUint8(1), head.getUint8(2), head.getUint8(3))).assertEqual('RIFF');
      expect(head.getUint32(24, true)).assertEqual(16000);
      expect(head.getUint32(40, true)).assertEqual(320);
      expect(silence(f, 250).byteLength).assertEqual(8000);
      const wav = wavOf(f, [new ArrayBuffer(10), silence(f, 10)]);
      expect(wav.byteLength).assertEqual(44 + 10 + 320);
      expect(new DataView(wav).getUint32(40, true)).assertEqual(330);
    });
  });

  // AUD-26 "Save as recording": a failed save leaves neither file, even when removing one fails.
  describe('ListenSpokenFiles', () => {
    it('removesEachFileWhateverHappensToTheOther', 0, () => {
      const removed: string[] = [];
      removeAll(['/tmp/spoken-1.wav', '/tmp/spoken-1.aac'], (p: string) => {
        if (p.endsWith('.wav')) {
          throw new Error('already gone');
        }
        removed.push(p);
      });
      expect(removed.length).assertEqual(1);
      expect(removed[0]).assertEqual('/tmp/spoken-1.aac');
    });
  });
}
