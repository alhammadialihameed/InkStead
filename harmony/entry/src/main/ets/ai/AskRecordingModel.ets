// SPDX-License-Identifier: GPL-3.0-or-later

import { AiRecordingQuestion } from 'libinkstead_ohos.so';
import { AiFailure, clock } from './AiModel';

// AUD-25, Ask during a recording (design f5-m12 "Recording: Ask", "Ask during the recording"): the pure parts, so the
// tests need neither the core nor the file system. The words of the panel, which notebook keeps its questions in
// memory only, and the questions that wait until the recording's transcript is made.
//
// Privacy: the questions can tell what a notebook holds. Until the transcript exists they wait in a small file of
// this device (the strictest data-protection area that works while the app records, outside the library and outside
// any backup), so a quit or a crash loses nothing; the file is deleted as soon as they are written into the
// transcript (`saveRecordingQuestions`). For an encrypted or locked notebook they stay in memory only: if the app
// quits before the transcript is made they are lost, the price of leaving nothing readable behind.

/** "at 8:12": `template` is the ask_rec_at string ("at %s"). */
export function momentText(template: string, ms: number): string {
  return template.replace('%s', clock(ms));
}

/**
 * The moment in the recording an answer refers to. The live transcript counts from where it started, so a live
 * transcript turned on during the recording is `offsetMs` behind the recording's clock.
 */
export function recordingMoment(answerMs: number | null, offsetMs: number): number | null {
  if (answerMs === null || answerMs < 0) {
    return null;
  }
  return answerMs + Math.max(0, offsetMs);
}

/** The core's "the live transcript is off" answer: the panel offers to turn it on (not for low battery). */
export function needsLiveTranscript(f: AiFailure): boolean {
  if (f.kind !== 'notAvailable') {
    return false;
  }
  const m = f.detail.toLowerCase();
  return m.indexOf('live transcript is off') >= 0 || m.indexOf('turn it on to ask') >= 0;
}

/** "From the transcript so far · on this device", or the engine it goes to. */
export function footerText(external: boolean, engine: string, onDevice: string, sentTemplate: string): string {
  return external && engine.length > 0 ? sentTemplate.replace('%s', engine) : onDevice;
}

/** What the app knows of the recording's notebook. */
export class NotebookPrivacy {
  /** False when the notebook could not be read: treated as private. */
  known: boolean = false;
  encrypted: boolean = false;
  locked: boolean = false;
}

/** An encrypted or locked notebook (or one that could not be read) keeps its questions in memory only. */
export function keepsInMemory(p: NotebookPrivacy): boolean {
  return !p.known || p.encrypted || p.locked;
}

/** One question of the panel, its answer ('' while it comes) and the moment it refers to. */
export class AskEntry {
  question: string;
  answer: string;
  atMs: number | null;

  constructor(question: string, answer: string, atMs: number | null) {
    this.question = question;
    this.answer = answer;
    this.atMs = atMs;
  }
}

/** The answered questions, as they are kept with the recording. */
export function answeredQuestions(entries: AskEntry[]): AiRecordingQuestion[] {
  return entries.filter((e: AskEntry) => e.answer.length > 0).map((e: AskEntry) => {
    const q: AiRecordingQuestion = { question: e.question, answer: e.answer, atMs: e.atMs };
    return q;
  });
}

/** The panel's entries from questions kept earlier in this recording. */
export function entriesOf(questions: AiRecordingQuestion[]): AskEntry[] {
  return questions.map((q: AiRecordingQuestion) => new AskEntry(q.question, q.answer, q.atMs));
}

/** `Lab.ink/audio/r_1.m4a` → `Lab.ink/audio/r_1.vtt`: the core's transcript next to the audio. */
export function transcriptPathOf(audioPath: string): string {
  const dot = audioPath.lastIndexOf('.');
  const slash = audioPath.lastIndexOf('/');
  return dot > slash ? `${audioPath.substring(0, dot)}.vtt` : `${audioPath}.vtt`;
}

/** The questions a recording keeps until its transcript is made. */
export class PendingRecording {
  notebookPath: string = '';
  recordingId: string = '';
  /** The recording's audio in the library, once it is saved (Stop); '' before. */
  audioPath: string = '';
  questions: AiRecordingQuestion[] = [];
  /** An encrypted or locked notebook's: in memory only, never on disk. */
  inMemoryOnly: boolean = false;
}

/**
 * The recording's audio: as saved at Stop, or, when the app quit before it could note that, the core's name for it
 * (`<notebook>/audio/<id>.m4a`).
 */
export function audioPathOf(p: PendingRecording): string {
  if (p.audioPath.length > 0) {
    return p.audioPath;
  }
  if (p.notebookPath.length === 0 || p.recordingId.length === 0) {
    return '';
  }
  return `${p.notebookPath}/audio/${p.recordingId}.m4a`;
}

/** Whether `p` is the recording a finished transcript job was for. */
export function pendingMatches(p: PendingRecording, audioPath: string): boolean {
  const own = p.audioPath;
  if (own.length === 0 || audioPath.length === 0) {
    return false;
  }
  return own === audioPath || own.endsWith(`/${audioPath}`) || audioPath.endsWith(`/${own}`);
}

/** The file of a recording's questions. */
export function pendingFileName(recordingId: string): string {
  return `${recordingId.replace(/[^A-Za-z0-9_-]/g, '_')}.json`;
}

/** The small protected folder of this device the questions wait in; the tests give a fake one. */
export interface PendingFiles {
  /** False when it could not be written (the device is locked, the area is missing). */
  write(name: string, text: string): boolean;
  read(name: string): string | null;
  remove(name: string): void;
  names(): string[];
}

/** The transcript's side: the questions it keeps, and writing them. `save` throws when it could not. */
export interface QuestionsWriter {
  kept(transcriptPath: string): AiRecordingQuestion[];
  save(transcriptPath: string, questions: AiRecordingQuestion[]): void;
}

/** The file's contents. `inMemoryOnly` never goes into a file. */
interface PendingJson {
  notebookPath: string;
  recordingId: string;
  audioPath: string;
  questions: AiRecordingQuestion[];
}

function sameQuestion(a: AiRecordingQuestion, b: AiRecordingQuestion): boolean {
  return a.question === b.question && a.answer === b.answer;
}

function parsePending(text: string): PendingRecording | undefined {
  try {
    const o = JSON.parse(text) as PendingJson;
    if (o === null || typeof o.recordingId !== 'string' || o.recordingId.length === 0 || !Array.isArray(o.questions)) {
      return undefined;
    }
    const p = new PendingRecording();
    p.recordingId = o.recordingId;
    p.notebookPath = typeof o.notebookPath === 'string' ? o.notebookPath : '';
    p.audioPath = typeof o.audioPath === 'string' ? o.audioPath : '';
    p.questions = o.questions
      .filter((q: AiRecordingQuestion) => typeof q.question === 'string' && typeof q.answer === 'string')
      .map((q: AiRecordingQuestion) => {
        const kept: AiRecordingQuestion = {
          question: q.question,
          answer: q.answer,
          atMs: typeof q.atMs === 'number' ? q.atMs : null
        };
        return kept;
      });
    return p;
  } catch (e) {
    return undefined;
  }
}

/**
 * The questions asked during recordings, until each recording's transcript is made. Everything is kept in memory for
 * this run; a notebook that is not encrypted also has a file, so a quit or a crash loses nothing. Without `files`
 * (no protected area on this device) everything stays in memory.
 */
export class PendingQuestions {
  private files: PendingFiles | undefined;
  private memory: Map<string, PendingRecording> = new Map<string, PendingRecording>();

  constructor(files: PendingFiles | undefined) {
    this.files = files;
  }

  load(recordingId: string): PendingRecording | undefined {
    const kept = this.memory.get(recordingId);
    if (kept !== undefined) {
      return kept;
    }
    const files = this.files;
    if (files === undefined) {
      return undefined;
    }
    const text = files.read(pendingFileName(recordingId));
    return text === null ? undefined : parsePending(text);
  }

  /** The waiting recordings, this run's and those in files from earlier runs. */
  all(): PendingRecording[] {
    const out: PendingRecording[] = Array.from(this.memory.values());
    const files = this.files;
    if (files === undefined) {
      return out;
    }
    files.names().filter((n: string) => n.endsWith('.json')).forEach((n: string) => {
      const text = files.read(n);
      const p = text === null ? undefined : parsePending(text);
      if (p !== undefined && !this.memory.has(p.recordingId)) {
        out.push(p);
      }
    });
    return out;
  }

  /** The recording's questions so far, after each answer. `isPrivate` for an encrypted or locked notebook. */
  record(recordingId: string, notebookPath: string, questions: AiRecordingQuestion[], isPrivate: boolean): void {
    if (recordingId.length === 0 || questions.length === 0) {
      return;
    }
    let p = this.load(recordingId);
    if (p === undefined) {
      p = new PendingRecording();
      p.recordingId = recordingId;
      p.notebookPath = notebookPath;
    }
    p.questions = questions.slice();
    p.inMemoryOnly = p.inMemoryOnly || isPrivate;
    this.store(p);
  }

  /** Stop: the recording's audio is known. */
  recordingSaved(recordingId: string, audioPath: string): void {
    const p = this.load(recordingId);
    if (p === undefined) {
      return;
    }
    p.audioPath = audioPath;
    this.store(p);
  }

  remove(recordingId: string): void {
    this.memory.delete(recordingId);
    this.files?.remove(pendingFileName(recordingId));
  }

  /** A transcript was made: its recording's questions go into it. Returns how many recordings were written. */
  transcriptMade(audioPath: string, writer: QuestionsWriter): number {
    let n = 0;
    this.all().filter((p: PendingRecording) => pendingMatches(p, audioPath)).forEach((p: PendingRecording) => {
      if (this.write(p, audioPathOf(p), writer)) {
        n++;
      }
    });
    return n;
  }

  /** At launch: questions whose transcript was made while the app was away. Returns how many were written. */
  catchUp(writer: QuestionsWriter, transcriptReady: (audioPath: string) => boolean): number {
    let n = 0;
    this.all().forEach((p: PendingRecording) => {
      const audio = audioPathOf(p);
      if (audio.length > 0 && transcriptReady(audio) && this.write(p, audio, writer)) {
        n++;
      }
    });
    return n;
  }

  private store(p: PendingRecording): void {
    this.memory.set(p.recordingId, p);
    const files = this.files;
    if (files === undefined) {
      return;
    }
    const name = pendingFileName(p.recordingId);
    if (p.inMemoryOnly) {
      files.remove(name);
      return;
    }
    const json: PendingJson = {
      notebookPath: p.notebookPath,
      recordingId: p.recordingId,
      audioPath: p.audioPath,
      questions: p.questions
    };
    // A failed write (the device locked) keeps them in memory for this run.
    files.write(name, JSON.stringify(json));
  }

  /** Into the transcript after the ones it already keeps; then nothing readable stays behind. */
  private write(p: PendingRecording, audioPath: string, writer: QuestionsWriter): boolean {
    if (audioPath.length === 0) {
      return false;
    }
    const vtt = transcriptPathOf(audioPath);
    try {
      const before = writer.kept(vtt);
      const added = p.questions.filter((q: AiRecordingQuestion) =>
        !before.some((b: AiRecordingQuestion) => sameQuestion(b, q)));
      writer.save(vtt, before.concat(added));
    } catch (e) {
      // Kept for the next try.
      return false;
    }
    this.remove(p.recordingId);
    return true;
  }
}
