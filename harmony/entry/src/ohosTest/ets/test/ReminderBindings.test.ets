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
        const both = library.reminders(0, 2);
        expect(both.length).assertEqual(2);
        expect(both[0].scopedId).assertEqual(reminder.scopedId);
        expect(both[1].id).assertEqual('r-7b5146f18b31526968a120b3');
        expect(both[1].scopedId).assertEqual('r2-14f64b82e58c54120f304ef1');

        library.setTaskDone(reminder.taskId, true);
        const found = library.reminderTask?.(library.id(), reminder.taskId);
        expect(found?.state).assertEqual('found');
        expect(found?.task?.id).assertEqual(reminder.taskId);
        expect(found?.task?.done).assertTrue();
        const wrong = library.reminderTask?.('another-library', reminder.taskId);
        expect(wrong?.state).assertEqual('wrongLibrary');
        expect(wrong?.task === undefined || wrong?.task === null).assertTrue();
        const gone = library.reminderTask?.(library.id(), 't-gone');
        expect(gone?.state).assertEqual('gone');
        expect(gone?.task === undefined || gone?.task === null).assertTrue();

        const damaged = fs.openSync(`${root}/${item.path}`, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(damaged.fd, new Uint8Array([0xff]).buffer);
        } finally {
          fs.closeSync(damaged);
        }
        const unknown = library.reminderTask?.(library.id(), reminder.taskId);
        expect(unknown?.state).assertEqual('unknown');
        expect(unknown?.task === undefined || unknown?.task === null).assertTrue();

        fs.mkdirSync(`${root}/Lab.ink`);
        const sealed = fs.openSync(`${root}/Private.md.AGE`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
        try {
          fs.writeSync(sealed.fd, 'sealed bytes');
        } finally {
          fs.closeSync(sealed);
        }
        const unread = library.remindersChecked?.(0, 10);
        if (unread === undefined) {
          throw new Error('Expected a checked reminder list');
        }
        expect(unread.reminders.length).assertEqual(0);
        expect(unread.unread.length).assertEqual(3);
        expect(unread.unread.find((part) => part.path === item.path)?.reason).assertEqual('unreadable');
        expect(unread.unread.find((part) => part.path === 'Lab.ink')?.reason).assertEqual('partial');
        expect(unread.unread.find((part) => part.path === 'Private.md.AGE')?.reason).assertEqual('protected');

        const unavailable = `${root}-unavailable`;
        fs.renameSync(root, unavailable);
        try {
          const wholeLibrary = library.remindersChecked?.(0, 10);
          if (wholeLibrary === undefined) {
            throw new Error('Expected the unavailable library to be reported');
          }
          expect(wholeLibrary.reminders.length).assertEqual(0);
          expect(wholeLibrary.unread.length).assertEqual(1);
          expect(wholeLibrary.unread[0].path).assertEqual('');
          expect(wholeLibrary.unread[0].reason).assertEqual('folder');
        } finally {
          fs.renameSync(unavailable, root);
        }
      } finally {
        fs.rmdirSync(root);
      }
    });
  });
}
