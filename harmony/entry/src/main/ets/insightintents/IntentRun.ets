// SPDX-License-Identifier: GPL-3.0-or-later

import { AssistantNote } from 'libinkstead_ohos.so';

/** The library calls the background intents use (InkLibrary has them; the tests give a fake). */
export interface AssistantActions {
  assistantNewNote(text: string, appLocked: boolean, capturesWhileLocked: boolean): NewNoteResult;
  assistantAddToNote(path: string, text: string, appLocked: boolean, capturesWhileLocked: boolean): void;
  assistantFindNotes(query: string, limit: number, appLocked: boolean): AssistantNote[];
  assistantAddTask(text: string, due: string | null, appLocked: boolean, capturesWhileLocked: boolean): string;
}

/** What New note gives back (a LibraryItem has more; this is what the intent reads). */
export interface NewNoteResult {
  path: string;
}

/** An intent's outcome: code 0 with its result, or -1 with an error. */
export class IntentOutcome {
  code: number = 0;
  result: Record<string, Object> = {};

  static done(result: Record<string, Object>): IntentOutcome {
    const o = new IntentOutcome();
    o.result = result;
    return o;
  }

  static failed(message: string): IntentOutcome {
    const o = new IntentOutcome();
    o.code = -1;
    o.result = { 'error': message };
    return o;
  }
}

/** How many notes Find notes gives the system. */
export const FIND_LIMIT: number = 20;

function str(param: Record<string, Object>, key: string): string {
  const v = param[key];
  return typeof v === 'string' ? v : '';
}

/**
 * ORG-20: the intents that run in the background through the core (New note, Add to a note, Find
 * notes, Add a task). The core keeps encrypted notes and locked notebooks out, honours "Show notes to
 * the system assistant" and refuses to add while the app is locked unless quick capture while locked
 * is on; this passes the app lock's state and turns what comes back, or the error, into the result.
 */
export function runBackgroundIntent(lib: AssistantActions, name: string, param: Record<string, Object>,
  locked: boolean, captures: boolean): IntentOutcome {
  try {
    switch (name) {
      case 'NewNote':
        return IntentOutcome.done({ 'path': lib.assistantNewNote(str(param, 'text'), locked, captures).path });
      case 'AddToNote':
        lib.assistantAddToNote(str(param, 'path'), str(param, 'text'), locked, captures);
        return IntentOutcome.done({});
      case 'FindNotes': {
        const notes: AssistantNote[] = lib.assistantFindNotes(str(param, 'query'), FIND_LIMIT, locked);
        return IntentOutcome.done({ 'notes': notes.map((n: AssistantNote) => `${n.title}\n${n.firstLine}`) });
      }
      case 'AddTask': {
        const due = str(param, 'due');
        return IntentOutcome.done({ 'path': lib.assistantAddTask(str(param, 'text'), due.length > 0 ? due : null, locked,
          captures) });
      }
      default:
        return IntentOutcome.failed(`unknown intent ${name}`);
    }
  } catch (e) {
    return IntentOutcome.failed((e as Error).message);
  }
}
