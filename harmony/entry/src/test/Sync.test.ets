// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Handoff, LibraryChange, TextEdit } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  applyEdits,
  changeFrom,
  ChangeView,
  codeRows,
  concerns,
  isPairingPayload,
  jsonString,
  offersHandoff,
  serverAddress,
  shiftCaret,
  statusKind,
  SyncView
} from '../main/ets/core/SyncModel';

function edit(start: number, len: number, text: string): TextEdit {
  return { start: start, len: len, text: text };
}

export default function syncTest() {
  describe('SyncModel', () => {
    it('keepsTheCaretOnTheSameText', 0, () => {
      // "Hello world", caret before "world" (6).
      expect(shiftCaret(6, [edit(0, 0, 'Oh, ')])).assertEqual(10);
      expect(shiftCaret(6, [edit(0, 5, 'Hi')])).assertEqual(3);
      expect(shiftCaret(6, [edit(8, 3, 'rd!')])).assertEqual(6);
      // An edit across the caret puts it after the new text.
      expect(shiftCaret(6, [edit(4, 4, 'XY')])).assertEqual(6);
      // In order: the second edit sees the text after the first.
      expect(shiftCaret(6, [edit(0, 0, 'ab'), edit(0, 2, '')])).assertEqual(6);
    });

    it('appliesEditsInOrder', 0, () => {
      expect(applyEdits('Hello world', [edit(0, 5, 'Goodbye'), edit(8, 5, 'moon')])).assertEqual('Goodbye moon');
      expect(applyEdits('abc', [edit(10, 2, 'd')])).assertEqual('abcd');
    });

    it('mapsStatusToTheIcon', 0, () => {
      const v = new SyncView();
      expect(statusKind(v)).assertEqual('local');
      v.state = 'online';
      expect(statusKind(v)).assertEqual('upToDate');
      v.pending = 3;
      expect(statusKind(v)).assertEqual('syncing');
      v.state = 'offline';
      expect(statusKind(v)).assertEqual('offline');
      v.state = 'error';
      expect(statusKind(v)).assertEqual('attention');
      expect(statusKind(SyncView.unavailable())).assertEqual('local');
    });

    it('readsStatusFromTheCore', 0, () => {
      const v = SyncView.from({
        state: 'online',
        server: null,
        pending: 2,
        lastSyncedMs: 10,
        deviceCount: 3,
        message: undefined
      });
      expect(v.state).assertEqual('online');
      expect(v.server).assertEqual('');
      expect(v.message).assertEqual('');
      expect(v.isOn()).assertTrue();
    });

    it('acceptsBothObserverShapes', 0, () => {
      const change: LibraryChange = { kind: 'document', path: 'a.md' };
      const direct: ChangeView | undefined = changeFrom(change);
      const errorFirst: ChangeView | undefined = changeFrom(null, change);
      expect(direct?.kind).assertEqual('document');
      expect(direct?.path).assertEqual('a.md');
      expect(errorFirst?.path).assertEqual('a.md');
      expect(changeFrom(null) === undefined).assertTrue();
    });

    it('matchesDocumentsAndNotebookFolders', 0, () => {
      expect(concerns('Lab/Pendulum.md', 'Lab/Pendulum.md')).assertTrue();
      expect(concerns('Physics.ink/p001.inkj', 'Physics.ink')).assertTrue();
      expect(concerns('Physics.inkx', 'Physics.ink')).assertFalse();
      expect(concerns('', 'a.md')).assertTrue();
    });

    it('offersHandoffOnlyWhenRecent', 0, () => {
      const now = 1000 * 3600 * 48;
      const h: Handoff = { path: 'a.md', pageId: undefined, deviceName: 'iPad', atMs: now - 60000 };
      const old: Handoff = { path: 'a.md', pageId: undefined, deviceName: 'iPad', atMs: 0 };
      expect(offersHandoff(h, now, 0)).assertTrue();
      expect(offersHandoff(h, now, h.atMs)).assertFalse();
      expect(offersHandoff(old, now, 0)).assertFalse();
      expect(offersHandoff(undefined, now, 0)).assertFalse();
    });

    it('cleansInput', 0, () => {
      expect(serverAddress(' sync.example.nl ')).assertEqual('https://sync.example.nl');
      expect(serverAddress('http://10.0.2.2:8080')).assertEqual('http://10.0.2.2:8080');
      expect(serverAddress('')).assertEqual('');
      expect(isPairingPayload('inkstead://pair?v=1&s=x')).assertTrue();
      expect(isPairingPayload('K7QX-3MPA')).assertFalse();
      expect(codeRows('AAAA-BBBB-CCCC-DDDD', 3).join('|')).assertEqual('AAAA-BBBB-CCCC|DDDD');
      expect(jsonString('"dark"')).assertEqual('dark');
      expect(jsonString('3')).assertEqual('');
      expect(jsonString('not json')).assertEqual('');
    });
  });

  describe('StubSync', () => {
    it('fakesOneOnlineDevice', 0, () => {
      const lib = new StubLibrary();
      expect(SyncView.from(lib.syncStatus()).state).assertEqual('off');
      const changes: string[] = [];
      lib.setObserver((first: LibraryChange | null | undefined, second?: LibraryChange) => {
        const c = changeFrom(first, second);
        if (c !== undefined) {
          changes.push(c.kind);
        }
      });
      const status = SyncView.from(lib.enableSync('https://sync.example.com', 'MatePad', 'harmonyos'));
      expect(status.state).assertEqual('online');
      expect(status.deviceCount).assertEqual(1);
      expect(changes.indexOf('status') >= 0).assertTrue();
      expect(lib.devices().length).assertEqual(1);
      expect(lib.recoveryCode().split('-').length).assertEqual(12);
      expect(lib.pairingOffer().code.split('-').length).assertEqual(8);
      lib.setOnline(false);
      expect(SyncView.from(lib.syncStatus()).state).assertEqual('offline');
      lib.disableSync();
      expect(SyncView.from(lib.syncStatus()).state).assertEqual('off');
    });

    it('keepsSettingsAndHasNoRemoteEdits', 0, () => {
      const lib = StubLibrary.withSamples();
      lib.setSetting('theme', '"dark"');
      expect(jsonString(lib.setting('theme'))).assertEqual('dark');
      expect(lib.handoff() === undefined).assertTrue();
      expect(lib.openNote('Simple harmonic motion.md').takeRemoteEdits().length).assertEqual(0);
    });
  });
}
