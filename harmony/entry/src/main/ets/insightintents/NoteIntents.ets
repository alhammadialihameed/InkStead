// SPDX-License-Identifier: GPL-3.0-or-later

// ORG-20: the actions Inkstead offers Celia and the system (Intents Kit, `insight_intent.json`):
// New note, Add to a note, Find notes and Add a task run in the background through the core;
// Open a note and Start a recording open the app, which asks to unlock when app lock is on. The
// core keeps encrypted notes and locked notebooks out and honours "Show notes to the system
// assistant".
//
// Privacy: the system sees the titles and first lines of the notes it finds, on the device.

import { insightIntent, InsightIntentExecutor } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AssistantNote, InkLibrary } from 'libinkstead_ohos.so';
import { openedLibrary } from '../core/CoreBridge';
import { AppIntent, encodeIntent, INTENT_KEY } from '../capture/IntentRouter';
import { AppLockCenter } from '../encryption/AppLockCenter';

function done(result: Record<string, Object>): insightIntent.ExecuteResult {
  const r: insightIntent.ExecuteResult = { code: 0, result: result };
  return r;
}

function failed(message: string): insightIntent.ExecuteResult {
  const r: insightIntent.ExecuteResult = { code: -1, result: { 'error': message } };
  return r;
}

function str(param: Record<string, Object>, key: string): string {
  const v = param[key];
  return typeof v === 'string' ? v : '';
}

/** Hands an action that opens the app to Index, through the same key as shortcuts. */
function request(kind: string, value: string): void {
  const intent = new AppIntent();
  intent.kind = kind;
  intent.value = value;
  AppStorage.setOrCreate<string>(INTENT_KEY, encodeIntent(intent));
}

export default class NoteIntents extends InsightIntentExecutor {
  private library(): InkLibrary {
    const lib = openedLibrary();
    if (lib === undefined) {
      throw new Error('Open Inkstead once first.');
    }
    return lib;
  }

  onExecuteInUIAbilityBackgroundMode(name: string, param: Record<string, Object>): insightIntent.ExecuteResult {
    try {
      const lib = this.library();
      const locked = AppLockCenter.isLockedNow();
      const captures = AppLockCenter.capturesWhileLocked();
      switch (name) {
        case 'NewNote':
          return done({ 'path': lib.assistantNewNote(str(param, 'text'), locked, captures).path });
        case 'AddToNote':
          lib.assistantAddToNote(str(param, 'path'), str(param, 'text'), locked, captures);
          return done({});
        case 'FindNotes': {
          const notes: AssistantNote[] = lib.assistantFindNotes(str(param, 'query'), 20, locked);
          return done({ 'notes': notes.map((n: AssistantNote) => `${n.title}\n${n.firstLine}`) });
        }
        case 'AddTask': {
          const due = str(param, 'due');
          return done({ 'path': lib.assistantAddTask(str(param, 'text'), due.length > 0 ? due : null, locked, captures) });
        }
        default:
          return failed(`unknown intent ${name}`);
      }
    } catch (e) {
      return failed((e as Error).message);
    }
  }

  onExecuteInUIAbilityForegroundMode(name: string, param: Record<string, Object>,
    pageLoader: window.WindowStage): insightIntent.ExecuteResult {
    switch (name) {
      case 'OpenNote':
        request('open', str(param, 'path'));
        return done({});
      case 'StartRecording':
        request('record', '');
        return done({});
      default:
        return failed(`unknown intent ${name}`);
    }
  }
}
