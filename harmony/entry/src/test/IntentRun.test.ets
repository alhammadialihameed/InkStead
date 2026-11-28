// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AssistantNote } from 'libinkstead_ohos.so';
import { AssistantActions, FIND_LIMIT, NewNoteResult, runBackgroundIntent } from '../main/ets/insightintents/IntentRun';

/** A library that remembers what the intents asked and refuses to add while locked without quick capture. */
class FakeLibrary implements AssistantActions {
  calls: string[] = [];
  shows: boolean = true;

  assistantNewNote(text: string, appLocked: boolean, capturesWhileLocked: boolean): NewNoteResult {
    this.guard(appLocked, capturesWhileLocked);
    this.calls.push(`new:${text}`);
    return { path: 'Inbox/Quick.md' };
  }

  assistantAddToNote(path: string, text: string, appLocked: boolean, capturesWhileLocked: boolean): void {
    this.guard(appLocked, capturesWhileLocked);
    this.calls.push(`add:${path}:${text}`);
  }

  assistantFindNotes(query: string, limit: number, appLocked: boolean): AssistantNote[] {
    this.calls.push(`find:${query}:${limit}:${appLocked}`);
    if (!this.shows) {
      return [];
    }
    return [{ path: 'Physics/Lab.md', title: 'Lab 4', firstLine: 'The pendulum' }];
  }

  assistantAddTask(text: string, due: string | null, appLocked: boolean, capturesWhileLocked: boolean): string {
    this.guard(appLocked, capturesWhileLocked);
    this.calls.push(`task:${text}:${due ?? 'none'}`);
    return 'todo.txt';
  }

  private guard(locked: boolean, captures: boolean): void {
    if (locked && !captures) {
      throw new Error('locked');
    }
  }
}

export default function intentRunTest() {
  describe('IntentRun', () => {
    it('newNoteAndAddTaskReturnTheirPath', 0, () => {
      const lib = new FakeLibrary();
      const n = runBackgroundIntent(lib, 'NewNote', { 'text': 'Buy chalk' }, false, false);
      expect(n.code).assertEqual(0);
      expect(n.result['path'] as string).assertEqual('Inbox/Quick.md');
      const t = runBackgroundIntent(lib, 'AddTask', { 'text': 'Lab report', 'due': '2026-12-01' }, false, false);
      expect(t.result['path'] as string).assertEqual('todo.txt');
      // No due date: null, not ''.
      runBackgroundIntent(lib, 'AddTask', { 'text': 'Read' }, false, false);
      expect(lib.calls.indexOf('task:Read:none') >= 0).assertTrue();
    });

    it('findNotesGivesTitlesAndFirstLines', 0, () => {
      const lib = new FakeLibrary();
      const r = runBackgroundIntent(lib, 'FindNotes', { 'query': 'pendulum' }, true, false);
      expect(r.code).assertEqual(0);
      expect((r.result['notes'] as string[])[0]).assertEqual('Lab 4\nThe pendulum');
      // The app lock's state goes to the core, with the limit.
      expect(lib.calls[0]).assertEqual(`find:pendulum:${FIND_LIMIT}:true`);
      lib.shows = false;
      expect((runBackgroundIntent(lib, 'FindNotes', { 'query': 'pendulum' }, false, false).result['notes'] as string[])
        .length).assertEqual(0);
    });

    it('lockedWithoutQuickCaptureFailsWithTheCoresError', 0, () => {
      const lib = new FakeLibrary();
      const r = runBackgroundIntent(lib, 'AddToNote', { 'path': 'a.md', 'text': 'x' }, true, false);
      expect(r.code).assertEqual(-1);
      expect(r.result['error'] as string).assertEqual('locked');
      expect(runBackgroundIntent(lib, 'AddToNote', { 'path': 'a.md', 'text': 'x' }, true, true).code).assertEqual(0);
    });

    it('anUnknownIntentFails', 0, () => {
      expect(runBackgroundIntent(new FakeLibrary(), 'Teleport', {}, false, false).code).assertEqual(-1);
    });
  });
}
