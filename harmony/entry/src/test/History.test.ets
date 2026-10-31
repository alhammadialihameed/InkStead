// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { DiffSpan, NoteVersion } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import { groupByDay, wordDiff } from '../main/ets/history/HistoryLogic';

function version(id: string, ms: number): NoteVersion {
  return {
    id: id, timeMs: ms, deviceId: 'd', deviceName: '', thisDevice: true, reason: 'edited', name: null,
    restoredFromMs: null, length: 0
  };
}

function joined(spans: DiffSpan[], kind: string): string {
  return spans.filter((s: DiffSpan): boolean => s.kind === kind).map((s: DiffSpan): string => s.text).join('');
}

/** Version history (ORG-12) through the stub, and the timeline's grouping by day. */
export default function historyTest() {
  describe('VersionHistory', () => {
    it('saves, lists, diffs and restores versions', 0, () => {
      const lib = new StubLibrary();
      const item = lib.createNote('', 'Essay');
      const note = lib.openNote(item.path);
      note.setText('one two');
      note.save();
      const first = lib.noteVersions(item.path);
      expect(first.length).assertEqual(1);
      expect(first[0].reason).assertEqual('first');

      note.setText('one three four');
      note.save();
      expect(lib.checkpointNote(item.path)).assertTrue();
      expect(lib.checkpointNote(item.path)).assertFalse();
      const versions = lib.noteVersions(item.path);
      expect(versions[0].reason).assertEqual('edited');
      const changes = lib.versionChanges(item.path, versions[0].id);
      expect(joined(changes, 'removed')).assertEqual('two');
      expect(joined(changes, 'added')).assertEqual('three four');

      lib.restoreVersion(item.path, versions[1].id);
      expect(lib.openNote(item.path).text()).assertEqual('one two');
      const after = lib.noteVersions(item.path);
      expect(after[0].reason).assertEqual('restored');
      expect(after[0].restoredFromMs).assertEqual(versions[1].timeMs);
    });

    it('names versions', 0, () => {
      const lib = new StubLibrary();
      const item = lib.createNote('', 'Essay');
      const v = lib.noteVersions(item.path)[0];
      lib.nameVersion(item.path, v.id, '  Before the exam ');
      expect(lib.noteVersions(item.path)[0].name).assertEqual('Before the exam');
      lib.nameVersion(item.path, v.id, '');
      expect(lib.noteVersions(item.path)[0].name).assertNull();
    });

    it('groups the timeline by day, newest first', 0, () => {
      const noon = new Date(2025, 9, 31, 13, 0, 0).getTime();
      const day = 86400000;
      const days = groupByDay([version('a', noon - day), version('b', noon), version('c', noon + 60000),
        version('d', noon - 3 * day)]);
      expect(days.length).assertEqual(3);
      expect(days[0].versions.map((v: NoteVersion): string => v.id).join(',')).assertEqual('c,b');
      expect(days[1].versions[0].id).assertEqual('a');
      expect(days[2].versions[0].id).assertEqual('d');
    });

    it('diffs words and keeps the spaces', 0, () => {
      const spans = wordDiff('a b c', 'a x c');
      expect(spans.map((s: DiffSpan): string => s.text).join('')).assertEqual('a bx c');
      expect(joined(spans, 'removed')).assertEqual('b');
      expect(joined(spans, 'added')).assertEqual('x');
    });
  });
}
