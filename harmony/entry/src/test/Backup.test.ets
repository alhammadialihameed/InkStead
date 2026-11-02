// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { BackupEntry } from 'libinkstead_ohos.so';
import {
  BACKUP_SCHEDULES,
  backupErrorText,
  backupPasswordAlias,
  BackupView,
  canConnect,
  isEncryptedBackup,
  newestFirst,
  normSchedule,
  serverHost,
  serverLine
} from '../main/ets/backup/BackupModel';
import { StubLibrary } from '../main/ets/core/StubCore';

function entry(name: string, createdMs: number): BackupEntry {
  const e: BackupEntry = { name: name, library: 'Physics', size: 1024, createdMs: createdMs, encrypted: false };
  return e;
}

export default function backupTest() {
  describe('BackupModel', () => {
    it('stripsTheCorePrefix', 0, () => {
      expect(backupErrorText('sync: the server refused the sign-in (401)'))
        .assertEqual('the server refused the sign-in (401)');
      expect(backupErrorText('Error: sync: timed out')).assertEqual('timed out');
      expect(backupErrorText('  no network  ')).assertEqual('no network');
      expect(backupErrorText('async: kept')).assertEqual('async: kept');
      expect(backupErrorText('')).assertEqual('');
    });

    it('normalizesSchedules', 0, () => {
      expect(normSchedule('Daily')).assertEqual('daily');
      expect(normSchedule('WEEKLY')).assertEqual('weekly');
      expect(normSchedule('off')).assertEqual('off');
      expect(normSchedule('monthly')).assertEqual('off');
      expect(BACKUP_SCHEDULES.join(',')).assertEqual('off,daily,weekly');
    });

    it('showsTheServerAndUser', 0, () => {
      expect(serverHost('https://cloud.example.org/remote.php/dav/files/ali/')).assertEqual('cloud.example.org');
      expect(serverHost('https://ali@cloud.example.org:8443/dav')).assertEqual('cloud.example.org:8443');
      expect(serverHost('cloud.example.org')).assertEqual('cloud.example.org');
      expect(serverHost('http://nas.local?x=1')).assertEqual('nas.local');
      expect(serverLine('https://cloud.example.org/remote.php/dav/files/ali/', 'ali'))
        .assertEqual('cloud.example.org · ali');
      expect(serverLine('https://cloud.example.org/', ' ')).assertEqual('cloud.example.org');
    });

    it('connectsOnlyWithAllFields', 0, () => {
      expect(canConnect('cloud.example.org', 'ali', 'abcd-efgh')).assertTrue();
      expect(canConnect('  ', 'ali', 'abcd-efgh')).assertFalse();
      expect(canConnect('cloud.example.org', '', 'abcd-efgh')).assertFalse();
      expect(canConnect('cloud.example.org', 'ali', '')).assertFalse();
    });

    it('keysThePasswordPerLibrary', 0, () => {
      expect(backupPasswordAlias('01HZX')).assertEqual('backup-webdav-01HZX');
      expect(backupPasswordAlias('')).assertEqual('');
      expect(backupPasswordAlias('a') === backupPasswordAlias('b')).assertFalse();
    });

    it('readsTheSettings', 0, () => {
      const none = BackupView.from(undefined);
      expect(none.connected()).assertFalse();
      expect(none.hasBackup()).assertFalse();
      const v = BackupView.from({
        url: 'https://cloud.example.org/remote.php/dav/files/ali/', user: 'ali', schedule: 'weekly',
        lastBackupMs: 1730000000000, lastError: 'sync: the server is full (507)', encrypt: true
      });
      expect(v.connected()).assertTrue();
      expect(v.hasBackup()).assertTrue();
      expect(v.schedule).assertEqual('weekly');
      expect(v.lastError).assertEqual('the server is full (507)');
      expect(v.server()).assertEqual('cloud.example.org · ali');
      expect(v.encrypt).assertTrue();
      expect(none.encrypt).assertFalse();
    });

    it('knowsEncryptedBackups', 0, () => {
      expect(isEncryptedBackup(entry('Inkstead-A-2026-11-01T1200.zip', 1))).assertFalse();
      // By the flag, or by the name from a core that sends no flag.
      expect(isEncryptedBackup(entry('Inkstead-A-2026-11-01T1200.zip.age', 1))).assertTrue();
      const flagged = entry('x', 1);
      flagged.encrypted = true;
      expect(isEncryptedBackup(flagged)).assertTrue();
    });

    it('sortsNewestFirst', 0, () => {
      const list = newestFirst([entry('a', 1), entry('c', 3), entry('b', 2)]);
      expect(list.map((e: BackupEntry) => e.name).join(',')).assertEqual('c,b,a');
    });
  });

  describe('StubBackup', () => {
    it('connectsAndRefusesAWrongPassword', 0, async () => {
      const lib = new StubLibrary();
      let message = '';
      try {
        await lib.connectWebdav('cloud.example.org', 'ali', 'wrong');
      } catch (e) {
        message = (e as Error).message;
      }
      expect(message.startsWith('sync: ')).assertTrue();
      expect(BackupView.from(lib.backupSettings()).connected()).assertFalse();
      const s = await lib.connectWebdav('cloud.example.org', 'ali', 'abcd-efgh');
      expect(s.url).assertEqual('https://cloud.example.org/');
      expect(BackupView.from(lib.backupSettings()).server()).assertEqual('cloud.example.org · ali');
    });

    it('backsUpListsAndSchedules', 0, async () => {
      const lib = new StubLibrary();
      expect(lib.backupDue()).assertFalse();
      await lib.connectWebdav('https://cloud.example.org', 'ali', 'abcd-efgh');
      expect(lib.backupDue()).assertTrue();
      const made = await lib.backUpNow('abcd-efgh');
      expect(made.name.startsWith('Inkstead-')).assertTrue();
      expect(lib.backupDue()).assertFalse();
      const v = BackupView.from(lib.backupSettings());
      expect(v.hasBackup()).assertTrue();
      expect(v.lastError).assertEqual('');
      const list = await lib.listBackups('abcd-efgh');
      expect(list.length).assertEqual(1);
      lib.setBackupSchedule('off');
      expect(BackupView.from(lib.backupSettings()).schedule).assertEqual('off');
      expect(lib.backupDue()).assertFalse();
    });

    it('encryptsBackupsOnceAPasswordIsChosen', 0, async () => {
      const lib = new StubLibrary();
      await lib.connectWebdav('cloud.example.org', 'ali', 'abcd-efgh');
      let refused = false;
      try {
        lib.setBackupEncryption(true);
      } catch (e) {
        refused = true;
      }
      expect(refused).assertTrue();
      expect(BackupView.from(lib.backupSettings()).encrypt).assertFalse();
      await lib.setUpEncryption('violet cormorant sings at noon', false);
      lib.setBackupEncryption(true);
      expect(BackupView.from(lib.backupSettings()).encrypt).assertTrue();
      const made = await lib.backUpNow('abcd-efgh');
      expect(made.name.endsWith('.zip.age')).assertTrue();
      expect(isEncryptedBackup(made)).assertTrue();
      lib.setBackupEncryption(false);
      const plain = await lib.backUpNow('abcd-efgh');
      expect(isEncryptedBackup(plain)).assertFalse();
    });

    it('keepsTheLastError', 0, async () => {
      const lib = new StubLibrary();
      await lib.connectWebdav('cloud.example.org', 'ali', 'abcd-efgh');
      try {
        await lib.backUpNow('wrong');
      } catch (e) {
        // Expected.
      }
      const v = BackupView.from(lib.backupSettings());
      expect(v.lastError.length > 0).assertTrue();
      expect(v.lastError.startsWith('sync:')).assertFalse();
      // A failed attempt waits an hour before the schedule tries again.
      expect(lib.backupDue()).assertFalse();
      lib.disconnectWebdav();
      expect(BackupView.from(lib.backupSettings()).connected()).assertFalse();
    });
  });
}
