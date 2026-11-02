// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Workspace, WorkspaceTab } from 'libinkstead_ohos.so';
import { WindowEdit, WindowSync } from '../main/ets/common/WindowSync';
import { StubLibrary } from '../main/ets/core/StubCore';
import { applyEdits } from '../main/ets/core/SyncModel';
import { windowKey } from '../main/ets/editor/EditorController';
import { WindowCenter } from '../main/ets/workspace/WindowCenter';
import { closeTab, emptyWorkspace, openTab } from '../main/ets/workspace/WorkspaceModel';
import {
  forgetWindow,
  libraryHasWindows,
  loadWindowWorkspace,
  loadWorkspace,
  savedWindows,
  saveWindowWorkspace,
  saveWorkspace
} from '../main/ets/workspace/WorkspaceStore';

function paths(w: Workspace): string {
  return w.tabs.map((t: WorkspaceTab) => t.path).join(',');
}

function applied(before: string, after: string): string {
  const e: WindowEdit | undefined = WindowSync.edit(before, after);
  return e === undefined ? before : applyEdits(before, [{ start: e.start, len: e.len, text: e.text }]);
}

/** M9: a second window on tablets and 2-in-1 devices. */
export default function windowTest() {
  describe('WindowWorkspaces', () => {
    it('keepsTheTabsOfEachWindowApart', 0, () => {
      const lib = StubLibrary.withSamples();
      expect(libraryHasWindows(lib)).assertTrue();
      const a = lib.createNote('', 'Main tab');
      const b = lib.createNote('', 'Side tab');
      saveWorkspace(lib, openTab(emptyWorkspace(), a.path, null));
      saveWindowWorkspace(lib, 'w1', openTab(emptyWorkspace(), b.path, null));
      expect(paths(loadWorkspace(lib))).assertEqual(a.path);
      expect(paths(loadWindowWorkspace(lib, ''))).assertEqual(a.path);
      expect(paths(loadWindowWorkspace(lib, 'w1'))).assertEqual(b.path);
      expect(savedWindows(lib).join(',')).assertEqual('w1');
      expect(loadWindowWorkspace(lib, 'never').tabs.length).assertEqual(0);
    });

    it('movesATabToANewWindow', 0, () => {
      const lib = StubLibrary.withSamples();
      const a = lib.createNote('', 'Stays');
      const b = lib.createNote('', 'Moves');
      const main = saveWorkspace(lib, openTab(openTab(emptyWorkspace(), a.path, null), b.path, null));
      // What "Open in new window" does: the new window opens it, the main one closes it.
      saveWindowWorkspace(lib, 'w2', openTab(emptyWorkspace(), b.path, null));
      saveWorkspace(lib, closeTab(main, 1));
      expect(paths(loadWorkspace(lib))).assertEqual(a.path);
      expect(paths(loadWindowWorkspace(lib, 'w2'))).assertEqual(b.path);
    });

    it('forgetsAClosedWindow', 0, () => {
      const lib = StubLibrary.withSamples();
      const a = lib.createNote('', 'Gone with the window');
      saveWindowWorkspace(lib, 'w3', openTab(emptyWorkspace(), a.path, null));
      saveWindowWorkspace(lib, 'w4', openTab(emptyWorkspace(), a.path, null));
      forgetWindow(lib, 'w3');
      expect(savedWindows(lib).join(',')).assertEqual('w4');
      expect(loadWindowWorkspace(lib, 'w3').tabs.length).assertEqual(0);
      // Forgetting the main window does nothing here; its tabs stay.
      saveWorkspace(lib, openTab(emptyWorkspace(), a.path, null));
      forgetWindow(lib, '');
      expect(loadWorkspace(lib).tabs.length).assertEqual(1);
    });

    it('dropsTabsOfDeletedItems', 0, () => {
      const lib = StubLibrary.withSamples();
      const a = lib.createNote('', 'Kept in window');
      const b = lib.createNote('', 'Deleted in window');
      saveWindowWorkspace(lib, 'w5', openTab(openTab(emptyWorkspace(), a.path, null), b.path, null));
      lib.trashItem(b.path);
      expect(paths(loadWindowWorkspace(lib, 'w5'))).assertEqual(a.path);
    });

    it('rejectsBadWindowIds', 0, () => {
      const lib = StubLibrary.withSamples();
      // The store logs and keeps the tabs in memory only.
      expect(saveWindowWorkspace(lib, 'a/b', emptyWorkspace()).tabs.length).assertEqual(0);
      expect(savedWindows(lib).length).assertEqual(0);
      expect(/^[A-Za-z0-9_-]+$/.test(WindowCenter.newId())).assertTrue();
      expect(WindowCenter.newId() === WindowCenter.newId()).assertFalse();
    });
  });

  describe('WindowSync', () => {
    it('findsTheEditBetweenTwoTexts', 0, () => {
      expect(WindowSync.edit('same', 'same') === undefined).assertTrue();
      const e = WindowSync.edit('Hello world', 'Hello brave world');
      expect(e?.start).assertEqual(6);
      expect(e?.len).assertEqual(0);
      expect(e?.text).assertEqual('brave ');
      expect(applied('', 'x')).assertEqual('x');
      expect(applied('x', '')).assertEqual('');
      expect(applied('aaa', 'aaaa')).assertEqual('aaaa');
      expect(applied('😀a', '😃a')).assertEqual('😃a');
      expect(applied('a😀', 'a😀😀')).assertEqual('a😀😀');
    });

    it('reachesTheOtherEditorsOnly', 0, () => {
      const mine = WindowSync.token();
      const seen: string[] = [];
      const id = WindowSync.add((path: string, from: number) => {
        if (from !== mine) {
          seen.push(path);
        }
      });
      WindowSync.post('a.md', mine);
      WindowSync.post(windowKey('nb-1'), WindowSync.token());
      WindowSync.remove(id);
      WindowSync.post('c.md', WindowSync.token());
      expect(seen.join(',')).assertEqual('notebook:nb-1');
    });
  });
}
