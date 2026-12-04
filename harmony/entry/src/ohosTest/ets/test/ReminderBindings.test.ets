// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { fileIo as fs } from '@kit.CoreFileKit';
import inkstead from 'libinkstead_ohos.so';
import { appCacheFolder } from './GateSupport';

export default function reminderBindingsTest() {
  describe('ReminderBindings', () => {
    it('keepsTheSchedulingIdAndResolvesActions', 0, async () => {
      const root = `${await appCacheFolder()}/reminder-bindings-${Date.now()}`;
      fs.mkdirSync(`${root}/.inkstead`, true);
      try {
        const info = fs.openSync(`${root}/.inkstead/library.json`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
        try {
          fs.writeSync(info.fd, '{"id":"r15-tie-fixture","name":"Reminders","format":1,"created":"2026-01-01T00:00:00Z"}');
        } finally {
          fs.closeSync(info);
        }

        const library = inkstead.openLibrary(root);
        const item = library.createNote('', 'Home');
        const note = library.openNote(item.path);
        note.setText('- [ ] Water plants (@2030-01-01 09:00 UTC)\n- [ ] Buy milk (@2030-01-01 09:00 UTC)\n');
        note.save();
        const list = library.remindersChecked?.(0, 1);
        if (list === undefined || list.reminders.length !== 1) {
          throw new Error('Expected one checked reminder');
        }
        const reminder = list.reminders[0];
        expect(library.reminders(0, 1)[0].id).assertEqual('r-7008a37314d565877c6e29e7');
        expect(reminder.id).assertEqual('r-7008a37314d565877c6e29e7');
        expect(reminder.legacyId).assertEqual(reminder.id);
        expect(reminder.scopedId).assertEqual('r2-5467135347c87beb3dd01603');
        expect(reminder.libraryId).assertEqual(library.id());

        library.setTaskDone(reminder.taskId, true);
        const found = library.reminderTask?.(library.id(), reminder.taskId);
        expect(found?.state).assertEqual('found');
        expect(found?.task?.id).assertEqual(reminder.taskId);
        expect(found?.task?.done).assertTrue();
        expect(library.reminderTask?.('another-library', reminder.taskId)?.state).assertEqual('wrongLibrary');
        expect(library.reminderTask?.(library.id(), 't-gone')?.state).assertEqual('gone');

        const damaged = fs.openSync(`${root}/${item.path}`, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(damaged.fd, new Uint8Array([0xff]).buffer);
        } finally {
          fs.closeSync(damaged);
        }
        expect(library.reminderTask?.(library.id(), reminder.taskId)?.state).assertEqual('unknown');
      } finally {
        fs.rmdirSync(root);
      }
    });
  });
}
