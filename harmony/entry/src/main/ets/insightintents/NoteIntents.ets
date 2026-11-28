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
import { AssistantActions, NewNoteResult, runBackgroundIntent } from './IntentRun';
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

/** The open library as the background intents use it (ArkTS has no structural typing). */
class LibraryActions implements AssistantActions {
  private lib: InkLibrary;

  constructor(lib: InkLibrary) {
    this.lib = lib;
  }

  assistantNewNote(text: string, appLocked: boolean, capturesWhileLocked: boolean): NewNoteResult {
    const item = this.lib.assistantNewNote(text, appLocked, capturesWhileLocked);
    const r: NewNoteResult = { path: item.path };
    return r;
  }

  assistantAddToNote(path: string, text: string, appLocked: boolean, capturesWhileLocked: boolean): void {
    this.lib.assistantAddToNote(path, text, appLocked, capturesWhileLocked);
  }

  assistantFindNotes(query: string, limit: number, appLocked: boolean): AssistantNote[] {
    return this.lib.assistantFindNotes(query, limit, appLocked);
  }

  assistantAddTask(text: string, due: string | null, appLocked: boolean, capturesWhileLocked: boolean): string {
    return this.lib.assistantAddTask(text, due, appLocked, capturesWhileLocked);
  }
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
    let lib: InkLibrary;
    try {
      lib = this.library();
    } catch (e) {
      return failed((e as Error).message);
    }
    const o = runBackgroundIntent(new LibraryActions(lib), name, param, AppLockCenter.isLockedNow(),
      AppLockCenter.capturesWhileLocked());
    const r: insightIntent.ExecuteResult = { code: o.code, result: o.result };
    return r;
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
