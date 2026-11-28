// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AiRecordingQuestion } from 'libinkstead_ohos.so';
import { AiFailure } from '../main/ets/ai/AiModel';
import {
  AskEntry,
  answeredQuestions,
  audioPathOf,
  footerText,
  keepsInMemory,
  momentText,
  needsLiveTranscript,
  NotebookPrivacy,
  pendingFileName,
  pendingMatches,
  PendingFiles,
  PendingQuestions,
  PendingRecording,
  QuestionsWriter,
  recordingMoment,
  transcriptPathOf
} from '../main/ets/ai/AskRecordingModel';

/** The protected folder, in memory. */
class FakeFiles implements PendingFiles {
  files: Map<string, string> = new Map<string, string>();
  /** The device is locked: nothing can be written. */
  locked: boolean = false;

  write(name: string, text: string): boolean {
    if (this.locked) {
      return false;
    }
    this.files.set(name, text);
    return true;
  }

  read(name: string): string | null {
    const text = this.files.get(name);
    return text === undefined ? null : text;
  }

  remove(name: string): void {
    this.files.delete(name);
  }

  names(): string[] {
    return Array.from(this.files.keys());
  }
}

/** A transcript's `NOTE Questions`, in memory. */
class FakeWriter implements QuestionsWriter {
  saved: Map<string, AiRecordingQuestion[]> = new Map<string, AiRecordingQuestion[]>();
  fails: boolean = false;

  kept(transcriptPath: string): AiRecordingQuestion[] {
    const kept = this.saved.get(transcriptPath);
    return kept === undefined ? [] : kept;
  }

  save(transcriptPath: string, questions: AiRecordingQuestion[]): void {
    if (this.fails) {
      throw new Error('library|no transcript');
    }
    this.saved.set(transcriptPath, questions);
  }
}

function question(q: string, a: string, atMs: number | null): AiRecordingQuestion {
  const out: AiRecordingQuestion = { question: q, answer: a, atMs: atMs };
  return out;
}

function privacy(known: boolean, encrypted: boolean, locked: boolean): NotebookPrivacy {
  const p = new NotebookPrivacy();
  p.known = known;
  p.encrypted = encrypted;
  p.locked = locked;
  return p;
}

export default function askRecordingTest() {
  describe('AskRecording', () => {
    it('theMomentReadsAsAClock', 0, () => {
      expect(momentText('at %s', 492000)).assertEqual('at 8:12');
      expect(momentText('at %s', 0)).assertEqual('at 0:00');
      expect(momentText('om %s', 3723000)).assertEqual('om 1:02:03');
    });

    it('aLiveTranscriptTurnedOnLaterCountsFromTheRecordingsStart', 0, () => {
      expect(recordingMoment(30000, 0)).assertEqual(30000);
      expect(recordingMoment(30000, 462000)).assertEqual(492000);
      expect(recordingMoment(null, 462000)).assertNull();
    });

    it('theCoresLiveTranscriptMessageOffersToTurnItOn', 0, () => {
      expect(needsLiveTranscript(new AiFailure('notAvailable', 'The live transcript is off. Turn it on to ask.', 0)))
        .assertTrue();
      expect(needsLiveTranscript(new AiFailure('notAvailable', 'The live transcript is paused for low battery.', 0)))
        .assertFalse();
      expect(needsLiveTranscript(new AiFailure('network', 'timed out', 0))).assertFalse();
    });

    it('theFooterSaysWhereTheQuestionGoes', 0, () => {
      const device = 'From the transcript so far · on this device';
      const sent = 'From the transcript so far · sent to %s';
      expect(footerText(false, 'Local model', device, sent)).assertEqual(device);
      expect(footerText(true, 'My server', device, sent)).assertEqual('From the transcript so far · sent to My server');
    });

    it('anEncryptedOrLockedNotebookKeepsItsQuestionsInMemory', 0, () => {
      expect(keepsInMemory(privacy(true, false, false))).assertFalse();
      expect(keepsInMemory(privacy(true, true, false))).assertTrue();
      expect(keepsInMemory(privacy(true, false, true))).assertTrue();
      expect(keepsInMemory(privacy(false, false, false))).assertTrue();
    });

    it('onlyAnsweredQuestionsAreKept', 0, () => {
      const kept = answeredQuestions([new AskEntry('Deadline?', 'Friday.', 492000), new AskEntry('Length?', '', null)]);
      expect(kept.length).assertEqual(1);
      expect(kept[0].question).assertEqual('Deadline?');
      expect(kept[0].atMs).assertEqual(492000);
    });

    it('theTranscriptSitsNextToTheAudio', 0, () => {
      expect(transcriptPathOf('Lab.ink/audio/r_1.m4a')).assertEqual('Lab.ink/audio/r_1.vtt');
      expect(transcriptPathOf('Lab.ink/audio/r_1')).assertEqual('Lab.ink/audio/r_1.vtt');
      expect(pendingFileName('r_1/../x')).assertEqual('r_1____x.json');
    });

    it('aFinishedJobFindsItsRecordingsQuestions', 0, () => {
      const p = new PendingRecording();
      p.notebookPath = 'Lab.ink';
      p.recordingId = 'r_1';
      expect(pendingMatches(p, 'Lab.ink/audio/r_1.m4a')).assertFalse();
      expect(audioPathOf(p)).assertEqual('Lab.ink/audio/r_1.m4a');
      p.audioPath = 'Lab.ink/audio/r_1.m4a';
      expect(pendingMatches(p, 'Lab.ink/audio/r_1.m4a')).assertTrue();
      expect(pendingMatches(p, 'Physics/Lab.ink/audio/r_1.m4a')).assertTrue();
      expect(pendingMatches(p, 'Lab.ink/audio/r_2.m4a')).assertFalse();
    });
  });

  describe('AskRecordingPending', () => {
    it('questionsWaitInTheirFileUntilWritten', 0, () => {
      const files = new FakeFiles();
      const store = new PendingQuestions(files);
      store.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', 492000)], false);
      store.recordingSaved('r_1', 'Lab.ink/audio/r_1.m4a');
      expect(files.read(pendingFileName('r_1')) !== null).assertTrue();
      // A new run reads them back from the file.
      const next = new PendingQuestions(files);
      const kept = next.load('r_1');
      expect(kept !== undefined).assertTrue();
      expect((kept as PendingRecording).questions.length).assertEqual(1);
      expect((kept as PendingRecording).questions[0].atMs).assertEqual(492000);
      expect((kept as PendingRecording).audioPath).assertEqual('Lab.ink/audio/r_1.m4a');
      expect((kept as PendingRecording).inMemoryOnly).assertFalse();
    });

    it('noPlainFileRemainsAfterTheQuestionsAreWritten', 0, () => {
      const files = new FakeFiles();
      const store = new PendingQuestions(files);
      const writer = new FakeWriter();
      writer.saved.set('Lab.ink/audio/r_1.vtt', [question('Earlier?', 'Yes.', null)]);
      store.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', 492000), question('Earlier?', 'Yes.', null)],
        false);
      store.recordingSaved('r_1', 'Lab.ink/audio/r_1.m4a');
      expect(store.transcriptMade('Lab.ink/audio/r_2.m4a', writer)).assertEqual(0);
      expect(store.transcriptMade('Lab.ink/audio/r_1.m4a', writer)).assertEqual(1);
      const written = writer.kept('Lab.ink/audio/r_1.vtt');
      expect(written.length).assertEqual(2);
      expect(written[0].question).assertEqual('Earlier?');
      expect(written[1].question).assertEqual('Deadline?');
      expect(files.names().length).assertEqual(0);
      expect(store.load('r_1') === undefined).assertTrue();
    });

    it('aFailedWriteKeepsThemForTheNextTry', 0, () => {
      const files = new FakeFiles();
      const store = new PendingQuestions(files);
      const writer = new FakeWriter();
      writer.fails = true;
      store.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', 492000)], false);
      store.recordingSaved('r_1', 'Lab.ink/audio/r_1.m4a');
      expect(store.transcriptMade('Lab.ink/audio/r_1.m4a', writer)).assertEqual(0);
      expect(files.names().length).assertEqual(1);
      writer.fails = false;
      expect(store.transcriptMade('Lab.ink/audio/r_1.m4a', writer)).assertEqual(1);
      expect(files.names().length).assertEqual(0);
    });

    it('anEncryptedNotebooksQuestionsNeverReachTheDisk', 0, () => {
      const files = new FakeFiles();
      const store = new PendingQuestions(files);
      store.record('r_9', 'Journal.ink', [question('Diagnosis?', 'Private.', null)], true);
      store.recordingSaved('r_9', 'Journal.ink/audio/r_9.m4a');
      expect(files.names().length).assertEqual(0);
      const kept = store.load('r_9');
      expect(kept !== undefined).assertTrue();
      expect((kept as PendingRecording).inMemoryOnly).assertTrue();
      expect((kept as PendingRecording).questions.length).assertEqual(1);
      // A later answer in the same recording stays in memory too.
      store.record('r_9', 'Journal.ink', [question('Diagnosis?', 'Private.', null), question('Dose?', 'Low.', null)],
        false);
      expect(files.names().length).assertEqual(0);
      const writer = new FakeWriter();
      expect(store.transcriptMade('Journal.ink/audio/r_9.m4a', writer)).assertEqual(1);
      expect(writer.kept('Journal.ink/audio/r_9.vtt').length).assertEqual(2);
      expect(store.load('r_9') === undefined).assertTrue();
    });

    it('aNotebookEncryptedDuringTheRecordingLeavesNoFile', 0, () => {
      const files = new FakeFiles();
      const store = new PendingQuestions(files);
      store.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', null)], false);
      expect(files.names().length).assertEqual(1);
      store.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', null), question('Late?', 'A grade.', null)],
        true);
      expect(files.names().length).assertEqual(0);
    });

    it('aLockedDeviceKeepsThemInMemoryForThisRun', 0, () => {
      const files = new FakeFiles();
      files.locked = true;
      const store = new PendingQuestions(files);
      store.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', null)], false);
      expect(files.names().length).assertEqual(0);
      expect(store.load('r_1') !== undefined).assertTrue();
    });

    it('theLaunchCatchesUpATranscriptMadeWhileAway', 0, () => {
      const files = new FakeFiles();
      const earlier = new PendingQuestions(files);
      earlier.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', 492000)], false);
      earlier.recordingSaved('r_1', 'Lab.ink/audio/r_1.m4a');
      // The app quit before Stop could note the audio: the core's name for it.
      earlier.record('r_2', 'Lab.ink', [question('Length?', '0.30 m.', 775000)], false);
      earlier.record('r_3', 'Lab.ink', [question('Mass?', 'No.', null)], false);
      earlier.recordingSaved('r_3', 'Lab.ink/audio/r_3.m4a');

      const launch = new PendingQuestions(files);
      const writer = new FakeWriter();
      const ready = ['Lab.ink/audio/r_1.m4a', 'Lab.ink/audio/r_2.m4a'];
      const n = launch.catchUp(writer, (audio: string) => ready.indexOf(audio) >= 0);
      expect(n).assertEqual(2);
      expect(writer.kept('Lab.ink/audio/r_1.vtt')[0].atMs).assertEqual(492000);
      expect(writer.kept('Lab.ink/audio/r_2.vtt')[0].question).assertEqual('Length?');
      // r_3 has no transcript yet: it waits.
      expect(files.names().length).assertEqual(1);
      expect(files.read(pendingFileName('r_3')) !== null).assertTrue();
    });

    it('withoutAProtectedAreaEverythingStaysInMemory', 0, () => {
      const store = new PendingQuestions(undefined);
      store.record('r_1', 'Lab.ink', [question('Deadline?', 'Friday.', null)], false);
      store.recordingSaved('r_1', 'Lab.ink/audio/r_1.m4a');
      const writer = new FakeWriter();
      expect(store.transcriptMade('Lab.ink/audio/r_1.m4a', writer)).assertEqual(1);
    });
  });
}
