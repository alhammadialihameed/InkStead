// SPDX-License-Identifier: GPL-3.0-or-later

import { common, contextConstant } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AiAssistant, AiRecordingQuestion, InkLibrary } from 'libinkstead_ohos.so';
import { aiOf } from './AiDevice';
import { PendingFiles, PendingQuestions, QuestionsWriter } from './AskRecordingModel';

// AUD-25: where the questions asked during a recording wait for its transcript, on this device only.
//
// The folder is in the EL4 data-protection area: user-level encryption whose files can be neither read nor written
// while the screen is locked (HarmonyOS's counterpart of Data Protection "complete"; questions are only asked with the
// screen on). When EL4 is missing, EL3. It is the app's own sandbox, outside the library (so it never syncs) and
// outside el2, the area the system backup would take if the app ever declared one (check_harmony_backup). Each file
// is deleted as soon as its questions are in the recording's transcript.

const TAG = 'Inkstead';
const FOLDER = 'pending-questions';

/** The files folder of `area`, without changing the area the app keeps using. */
function filesDirIn(context: common.Context, area: contextConstant.AreaMode): string {
  const app = context.getApplicationContext();
  const before = app.area;
  try {
    app.area = area;
    return app.filesDir;
  } finally {
    app.area = before;
  }
}

/** The protected folder, made the first time; '' when this device has neither EL4 nor EL3. */
function protectedFolder(context: common.Context): string {
  const areas: contextConstant.AreaMode[] = [contextConstant.AreaMode.EL4, contextConstant.AreaMode.EL3];
  for (const area of areas) {
    try {
      const dir = `${filesDirIn(context, area)}/${FOLDER}`;
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      return dir;
    } catch (e) {
      // Not available here (or locked right now): the next area.
    }
  }
  return '';
}

class ProtectedFiles implements PendingFiles {
  private context: common.Context;
  private dir: string = '';

  constructor(context: common.Context) {
    this.context = context;
  }

  /** Looked up when first needed, so a locked device at launch can still write later. */
  private folder(): string {
    if (this.dir.length === 0) {
      this.dir = protectedFolder(this.context);
    }
    return this.dir;
  }

  write(name: string, text: string): boolean {
    const dir = this.folder();
    if (dir.length === 0) {
      return false;
    }
    const part = `${dir}/${name}.part`;
    try {
      const file = fs.openSync(part, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, text);
      } finally {
        fs.closeSync(file);
      }
      fs.renameSync(part, `${dir}/${name}`);
      return true;
    } catch (e) {
      hilog.warn(0x0000, TAG, 'pending questions: not written: %{public}s', (e as Error).message);
      try {
        fs.unlinkSync(part);
      } catch (gone) {
        // Never made.
      }
      return false;
    }
  }

  read(name: string): string | null {
    const dir = this.folder();
    if (dir.length === 0) {
      return null;
    }
    try {
      const path = `${dir}/${name}`;
      return fs.accessSync(path) ? fs.readTextSync(path) : null;
    } catch (e) {
      return null;
    }
  }

  remove(name: string): void {
    const dir = this.folder();
    if (dir.length === 0) {
      return;
    }
    try {
      const path = `${dir}/${name}`;
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (e) {
      hilog.warn(0x0000, TAG, 'pending questions: not removed: %{public}s', (e as Error).message);
    }
  }

  names(): string[] {
    const dir = this.folder();
    if (dir.length === 0) {
      return [];
    }
    try {
      return fs.listFileSync(dir);
    } catch (e) {
      return [];
    }
  }
}

/** The core's side: the questions a recording's `.vtt` keeps, and writing them there. */
class CoreQuestionsWriter implements QuestionsWriter {
  private ai: AiAssistant;

  constructor(ai: AiAssistant) {
    this.ai = ai;
  }

  kept(transcriptPath: string): AiRecordingQuestion[] {
    try {
      return this.ai.recordingQuestions(transcriptPath);
    } catch (e) {
      return [];
    }
  }

  save(transcriptPath: string, questions: AiRecordingQuestion[]): void {
    this.ai.saveRecordingQuestions(transcriptPath, questions);
  }
}

/** The app's store of waiting questions, and the moments it writes them into transcripts. */
export class PendingQuestionsCenter {
  private static shared: PendingQuestions | undefined = undefined;

  static store(context: common.Context): PendingQuestions {
    if (PendingQuestionsCenter.shared === undefined) {
      PendingQuestionsCenter.shared = new PendingQuestions(new ProtectedFiles(context));
    }
    return PendingQuestionsCenter.shared;
  }

  /** The writer of the library's assistant; undefined for a core without AUD-25. */
  private static writer(lib: InkLibrary): QuestionsWriter | undefined {
    const ai = aiOf(lib);
    if (ai === undefined || typeof ai.saveRecordingQuestions !== 'function' ||
      typeof ai.recordingQuestions !== 'function') {
      return undefined;
    }
    return new CoreQuestionsWriter(ai);
  }

  /** A transcript job ended well: the recording's questions go into its transcript. */
  static transcriptMade(context: common.Context, lib: InkLibrary, audioPath: string): void {
    const writer = PendingQuestionsCenter.writer(lib);
    if (writer !== undefined) {
      PendingQuestionsCenter.store(context).transcriptMade(audioPath, writer);
    }
  }

  /** At launch: a transcript made while the app was away (on this device, or synced from another). */
  static catchUp(context: common.Context, lib: InkLibrary): void {
    const writer = PendingQuestionsCenter.writer(lib);
    if (writer === undefined) {
      return;
    }
    PendingQuestionsCenter.store(context).catchUp(writer, (audioPath: string) => {
      try {
        const t = lib.transcript(audioPath, 2000);
        return t !== null && t.complete;
      } catch (e) {
        return false;
      }
    });
  }
}
