// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AiUtterance, AiVoice } from 'libinkstead_ohos.so';
import { ListenUtterance, runOfRequest } from '../main/ets/listen/NoteSpeaker';
import {
  canReadAloud,
  mainLanguage,
  baseLanguage,
  conversationVoice,
  fallbackConversationVoices,
  fallbackPickVoice,
  fallbackScriptOf,
  listenClock,
  listenElapsed,
  listenFraction,
  listenSeconds,
  listenSpeedAt,
  listenSpeedIndex,
  listenSpeedLabel,
  listenSubtitle,
  listenTag,
  LISTEN_SPEEDS,
  personOf,
  speakerNumber,
  utteranceLanguage,
  utterancesOf,
  voiceId
} from '../main/ets/listen/ListenText';

function words(n: number): string {
  const w: string[] = [];
  for (let i = 0; i < n; i++) {
    w.push('word');
  }
  return w.join(' ');
}

function piece(text: string, lang: string, speaker: number): ListenUtterance {
  const u: ListenUtterance = { text: text, lang: lang, speaker: speaker, heading: false };
  return u;
}

function voice(id: string, lang: string, quality: number): AiVoice {
  const v: AiVoice = { id: id, lang: lang, quality: quality };
  return v;
}

// AUD-26, Listen to a note (f5-m12): the panel's times, speeds, languages, voices and the conversation's lines.
export default function listenTextTest() {
  describe('ListenText', () => {
    const script: ListenUtterance[] = [piece(words(160), '', 0), piece(words(80), 'nl', 1)];

    it('timesFollowTheWordsAndTheSpeed', 0, () => {
      // 160 words a minute at 1×.
      expect(Math.round(listenSeconds(script, 1))).assertEqual(90);
      expect(Math.round(listenSeconds(script, 1.5))).assertEqual(60);
      expect(Math.round(listenElapsed(script, 1, 1))).assertEqual(60);
      expect(listenElapsed(script, 0, 1)).assertEqual(0);
      expect(Math.round(listenElapsed(script, 9, 1))).assertEqual(90);
      expect(listenSeconds([], 1)).assertEqual(0);
      expect(listenSeconds([piece('  ', '', 0)], 1)).assertEqual(0);
    });

    it('progressReadsAsMinutesAndSeconds', 0, () => {
      expect(listenClock(115)).assertEqual('1:55');
      expect(listenClock(42.4)).assertEqual('0:42');
      expect(listenClock(270)).assertEqual('4:30');
      expect(listenClock(-3)).assertEqual('0:00');
      expect(listenFraction(30, 60)).assertEqual(0.5);
      expect(listenFraction(90, 60)).assertEqual(1);
      expect(listenFraction(0, 0)).assertEqual(0);
    });

    it('speedStepsAreOneOneQuarterAndOneHalf', 0, () => {
      expect(LISTEN_SPEEDS.length).assertEqual(3);
      expect(listenSpeedLabel(1)).assertEqual('1×');
      expect(listenSpeedLabel(1.25)).assertEqual('1.25×');
      expect(listenSpeedIndex(1.5)).assertEqual(2);
      expect(listenSpeedIndex(2)).assertEqual(0);
      expect(listenSpeedAt(1)).assertEqual(1.25);
      expect(listenSpeedAt(7)).assertEqual(1);
    });

    it('aPieceWithoutALanguageTakesTheNotes', 0, () => {
      expect(utteranceLanguage(script[0], 'en')).assertEqual('en');
      expect(utteranceLanguage(script[1], 'en')).assertEqual('nl');
      expect(baseLanguage('en-Latn-US')).assertEqual('en');
      expect(baseLanguage('nl_BE')).assertEqual('nl');
      // The system region goes with the note's own language only.
      expect(listenTag('', 'en', 'us')).assertEqual('en-US');
      expect(listenTag('nl', 'en', 'US')).assertEqual('nl');
    });

    it('voicesFallBackToTheBestOfTheLanguage', 0, () => {
      const voices: AiVoice[] = [voice('en-basic', 'en-US', 1), voice('en-premium', 'en-GB', 3), voice('nl', 'nl-NL', 2)];
      expect(fallbackPickVoice('en', voices, null, '')).assertEqual('en-premium');
      expect(fallbackPickVoice('nl-BE', voices, null, '')).assertEqual('nl');
      expect(fallbackPickVoice('en', voices, 'en-basic', '')).assertEqual('en-basic');
      // A chosen voice of another language is passed over.
      expect(fallbackPickVoice('en', voices, 'nl', '')).assertEqual('en-premium');
      // The system region first.
      expect(fallbackPickVoice('en', voices, null, 'US')).assertEqual('en-basic');
      expect(fallbackPickVoice('ar', voices, null, '')).assertNull();
      expect(fallbackPickVoice('', voices, null, '')).assertNull();
    });

    it('aConversationGetsTwoVoicesWhenThereAreTwo', 0, () => {
      const voices: AiVoice[] = [voice('a', 'en-US', 1), voice('b', 'en-GB', 3)];
      const pair = fallbackConversationVoices('en', voices, '');
      expect(pair.join(',')).assertEqual('b,a');
      expect(fallbackConversationVoices('en', [voice('a', 'en-US', 1)], '').join(',')).assertEqual('a,a');
      expect(fallbackConversationVoices('ar', voices, '').length).assertEqual(0);
      expect(conversationVoice(pair, 0)).assertEqual('b');
      expect(conversationVoice(pair, 1)).assertEqual('a');
      expect(conversationVoice([], 1)).assertEqual('');
    });

    it('voiceIdsCarryTheEnginesPerson', 0, () => {
      expect(personOf(voiceId('en-US', 3))).assertEqual(3);
      expect(personOf('')).assertEqual(0);
      expect(personOf('x|en')).assertEqual(0);
    });

    it('conversationLinesAreVoiceOneAndVoiceTwo', 0, () => {
      expect(speakerNumber(script[0])).assertEqual(1);
      expect(speakerNumber(script[1])).assertEqual(2);
      const core: AiUtterance[] = [{ text: 'So the whole lab comes down to one formula?', lang: '', speaker: 1, heading: false }];
      const lines = utterancesOf(core);
      expect(lines[0].speaker).assertEqual(1);
      expect(lines[0].text).assertEqual('So the whole lab comes down to one formula?');
    });

    it('theTitleOfAViewNamesTheView', 0, () => {
      expect(listenSubtitle('Pendulum lab', 'Key points')).assertEqual('Key points · Pendulum lab');
      expect(listenSubtitle('Pendulum lab', '')).assertEqual('Pendulum lab');
    });

    it('aViewIsReadWithoutTheCore', 0, () => {
      const s = fallbackScriptOf('---\nview: key-points\n---\n# Key points\n- The **length** sets the period\n\n1. Mass\n- [x] Done');
      expect(s.length).assertEqual(4);
      expect(s[0].text).assertEqual('Key points');
      expect(s[0].heading).assertTrue();
      expect(s[1].text).assertEqual('The length sets the period');
      expect(s[2].text).assertEqual('Mass');
      expect(s[3].text).assertEqual('Done');
    });

    it('aStoppedRunDoesNotGoOn', 0, () => {
      expect(runOfRequest('u-4-2-1700000000000')).assertEqual(4);
      expect(runOfRequest('w-1700000000000')).assertEqual(-1);
      expect(runOfRequest('u-x-1-2')).assertEqual(-1);
    });

    // HarmonyOS reads Chinese and English only (Core Speech Kit): Listen says so before it starts.
    it('saysSoBeforeReadingALanguageItCannot', 0, () => {
      const piece = (text: string, lang: string): ListenUtterance => {
        const u: ListenUtterance = { text: text, lang: lang, speaker: 0, heading: false };
        return u;
      };
      // A Dutch note (its pieces in the note's language): not read.
      const dutch = [piece('De slinger zwaait heen en weer', ''), piece('Meer over de periode', '')];
      expect(mainLanguage(dutch, 'nl')).assertEqual('nl');
      expect(canReadAloud(dutch, 'nl')).assertFalse();
      // Arabic, tagged per piece.
      expect(canReadAloud([piece('البندول يتأرجح', 'ar')], 'en')).assertFalse();
      // English and Chinese are read, with region tags too.
      expect(canReadAloud([piece('The pendulum swings', 'en-GB')], 'nl')).assertTrue();
      expect(canReadAloud([piece('单摆的周期', 'zh-CN')], 'en')).assertTrue();
      // An English note with one Dutch quote: the main language decides.
      const mixed = [piece('The period depends on the length of the string', 'en'), piece('slinger', 'nl')];
      expect(mainLanguage(mixed, 'en')).assertEqual('en');
      expect(canReadAloud(mixed, 'en')).assertTrue();
      // Nothing to read: no language to refuse.
      expect(canReadAloud([], 'nl')).assertTrue();
    });
  });
}
