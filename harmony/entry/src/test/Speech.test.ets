// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { SpeechModel, TranscriptCue, TranscriptWord, VoiceMessage } from 'libinkstead_ohos.so';
import { StubSpeech } from '../main/ets/core/StubSpeech';
import { transcribeWhen } from '../main/ets/speech/SpeechModel';
import {
  cleanSpeechError,
  DayGroup,
  downsample48to16,
  effectiveModel,
  groupByDay,
  isMissingModelList,
  isRtl,
  jobOptions,
  modelListNotOnline,
  pcmNameOf,
  plainText,
  positionAt,
  pressOf,
  recordingAudioPath,
  wordsBetween
} from '../main/ets/speech/SpeechModel';

function word(text: string, atMs: number, conf: number): TranscriptWord {
  const w: TranscriptWord = { text: text, atMs: atMs, conf: conf, lowConfidence: conf < 0.5 };
  return w;
}

function cue(index: number, startMs: number, endMs: number, newParagraph: boolean, words: TranscriptWord[]): TranscriptCue {
  const c: TranscriptCue = {
    index: index,
    startMs: startMs,
    endMs: endMs,
    speaker: null,
    speakerName: null,
    lang: null,
    approximate: false,
    newParagraph: newParagraph,
    words: words
  };
  return c;
}

function cues(): TranscriptCue[] {
  return [
    cue(0, 0, 1500, true, [word('Goedemorgen', 0, 0.9), word('allemaal', 800, 0.3)]),
    cue(1, 1600, 2400, false, [word('vandaag', 1600, 0.9)]),
    cue(2, 3000, 5000, true, [word('صباح', 3000, 0.9), word('الخير', 3600, 0.9)])
  ];
}

function textMessage(id: string, atMs: number): VoiceMessage {
  const m: VoiceMessage = {
    id: id, kind: 'text', atMs: atMs, heading: '', audioPath: null, photoPath: null, durationMs: 0, lang: '',
    model: '', text: id, transcript: 'notstarted', doneMs: 0, message: ''
  };
  return m;
}

function model(id: string, recommended: boolean, installed: boolean): SpeechModel {
  const m: SpeechModel = {
    id: id, tier: 'standard', file: `ggml-${id}.bin`, sizeMb: 190, ramMb: 700, englishOnly: false,
    recommended: recommended, fits: true, available: true, installed: installed, downloadBytes: 0, version: null,
    newerVersion: null, lastUsedMs: 0, unused: false, license: 'MIT'
  };
  return m;
}

export default function speechTest() {
  describe('SpeechModel', () => {
    // Flow 5 R2 (Ali, 26 Nov 2026): Ask (default), Always, Never; the values before it read on.
    it('readsWhenToTranscribe', 0, () => {
      expect(transcribeWhen('')).assertEqual('ask');
      expect(transcribeWhen('ask')).assertEqual('ask');
      expect(transcribeWhen('now')).assertEqual('always');
      expect(transcribeWhen('charging')).assertEqual('always');
      expect(transcribeWhen('manual')).assertEqual('never');
    });

    it('keepsParagraphsInPlainText', 0, () => {
      expect(plainText(cues())).assertEqual('Goedemorgen allemaal vandaag\n\nصباح الخير');
    });

    it('findsTheWordUnderThePlayhead', 0, () => {
      expect(positionAt(cues().slice(2), 100) === null).assertTrue();
      const a = positionAt(cues(), 900);
      expect(a !== null && a.cue === 0 && a.word === 1).assertTrue();
      const b = positionAt(cues(), 9000);
      expect(b !== null && b.cue === 2 && b.word === 1).assertTrue();
    });

    it('findsTheWordsOfALassoStretch', 0, () => {
      const words = wordsBetween(cues(), 700, 3100).map((w: TranscriptWord) => w.text);
      expect(words.join(' ')).assertEqual('allemaal vandaag صباح');
      expect(wordsBetween(cues(), 6000, 7000).length).assertEqual(0);
    });

    it('takesTheDirectionOfTheFirstStrongCharacter', 0, () => {
      expect(isRtl('صباح الخير, Ali')).assertTrue();
      expect(isRtl('12 Goedemorgen صباح')).assertFalse();
      expect(isRtl('123')).assertFalse();
    });

    it('groupsMessagesByLocalDay', 0, () => {
      const day = new Date(2026, 9, 25, 9, 0, 0).getTime();
      const groups: DayGroup[] = groupByDay([textMessage('b', day + 3600000), textMessage('c', day + 86400000),
        textMessage('a', day)]);
      expect(groups.length).assertEqual(2);
      expect(groups[0].messages.map((m: VoiceMessage) => m.id).join(',')).assertEqual('a,b');
      expect(groups[1].messages[0].id).assertEqual('c');
    });

    it('slidesToCancelOrLockInBothDirections', 0, () => {
      expect(pressOf(-40, -20, false)).assertEqual('keep');
      expect(pressOf(-120, 0, false)).assertEqual('cancel');
      expect(pressOf(0, -80, false)).assertEqual('lock');
      expect(pressOf(120, 0, true)).assertEqual('cancel');
      expect(pressOf(-120, 0, true)).assertEqual('keep');
    });

    it('prefersAnInstalledRecommendedModel', 0, () => {
      const list = [model('tiny', true, false), model('small', true, true), model('large', false, true)];
      expect(effectiveModel('', list)).assertEqual('small');
      expect(effectiveModel('large', list)).assertEqual('large');
      expect(effectiveModel('', [model('tiny', true, false)])).assertEqual('tiny');
      expect(effectiveModel('', [])).assertEqual('');
    });

    it('downsamplesTo16kHz', 0, () => {
      const input = new Int16Array([3, 3, 3, 9, 0, 0, 5]);
      const out = downsample48to16(input);
      expect(out.length).assertEqual(2);
      expect(out[0]).assertEqual(3);
      expect(out[1]).assertEqual(3);
    });

    it('namesFilesAndPaths', 0, () => {
      expect(pcmNameOf('Voice notes/audio/2026-10-25 091402.m4a')).assertEqual('2026-10-25 091402.pcm');
      expect(recordingAudioPath('Courses/Biology.ink', 'r_1.m4a')).assertEqual('Courses/Biology.ink/audio/r_1.m4a');
      const o = jobOptions('nl', 'small-q5_1', false, true, true);
      expect(o.lang).assertEqual('nl');
      expect(o.again).assertTrue();
      expect(o.speakers).assertFalse();
      // "Identify speakers" on a transcript that is there labels it only.
      const labels = jobOptions('auto', '', false, true, false, false, true);
      expect(labels.speakers).assertTrue();
      expect(labels.speakersOnly).assertTrue();
      expect(jobOptions('auto', '', false, true, false, true).speakersOnly).assertFalse();
    });
  });

  describe('StubSpeech', () => {
    it('keepsTypedVoiceNotes', 0, () => {
      const s = new StubSpeech();
      const inbox = s.voiceInbox();
      expect(inbox).assertEqual('Voice notes/Inbox.md');
      const m = s.addVoiceText(inbox, '  Report due Friday ');
      expect(m.text).assertEqual('Report due Friday');
      expect(s.voiceMessages(inbox).length).assertEqual(1);
      s.editVoiceMessage(inbox, m.id, 'Report due Thursday');
      expect(s.voiceMessages(inbox)[0].text).assertEqual('Report due Thursday');
      s.deleteVoiceMessage(inbox, m.id);
      expect(s.voiceMessages(inbox).length).assertEqual(0);
    });

    it('namesConversationsUniquely', 0, () => {
      const s = new StubSpeech();
      expect(s.createVoiceConversation('Biology').path).assertEqual('Voice notes/Biology.md');
      expect(s.createVoiceConversation('Biology').path).assertEqual('Voice notes/Biology (2).md');
      expect(s.voiceConversations()[0].path).assertEqual('Voice notes/Inbox.md');
    });

    it('listsTheModelCatalog', 0, () => {
      const s = new StubSpeech();
      const list = s.speechModels(3000);
      expect(list.length).assertEqual(7);
      expect(list.filter((m: SpeechModel) => m.recommended).length).assertEqual(3);
      expect(list.filter((m: SpeechModel) => m.id === 'large-v3-turbo-q5_0')[0].fits).assertFalse();
    });
    it('speech errors read without the core prefixes', 0, () => {
      expect(cleanSpeechError('invalid argument: transcription: speech recognition is off')).assertEqual('Speech recognition is off');
      expect(isMissingModelList('not found: the model list is not available; connect and try again')).assertTrue();
      expect(modelListNotOnline('not found: model manifest not available (https://x/manifest.json: HTTP 404)')).assertTrue();
      expect(modelListNotOnline('not found: model manifest not available (error sending request)')).assertFalse();
    });
});
}
