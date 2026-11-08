// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { NextcloudCredentials, NextcloudLogin, SyncStatus } from 'libinkstead_ohos.so';
import {
  BackupView,
  backupWorkPlan,
  canStartNextcloud,
  lastFolderName,
  NEXTCLOUD_POLL_MS,
  NEXTCLOUD_TIMED_OUT,
  NEXTCLOUD_TIMEOUT_MS,
  nextcloudTimedOut
} from '../main/ets/backup/BackupModel';
import { NextcloudSignIn } from '../main/ets/backup/NextcloudSignIn';
import { normTransport, providerName, transportsFrom } from '../main/ets/core/LanModel';
import { StubLibrary } from '../main/ets/core/StubCore';

function login(): NextcloudLogin {
  const l: NextcloudLogin = {
    loginUrl: 'https://cloud.example.org/index.php/login/v2/flow/abc',
    pollEndpoint: 'https://cloud.example.org/index.php/login/v2/poll',
    pollToken: 'tok'
  };
  return l;
}

function creds(): NextcloudCredentials {
  const c: NextcloudCredentials = {
    server: 'https://cloud.example.org/',
    loginName: 'ali',
    appPassword: 'app-pass',
    webdavUrl: 'https://cloud.example.org/remote.php/dav/files/ali/'
  };
  return c;
}

/** A Login Flow v2 with pretend steps: the poll answers `answers` in turn, then credentials. */
class Fake {
  opened: string[] = [];
  polls: number = 0;
  changes: number = 0;
  answers: number = 1;
  failStart: boolean = false;
  failOpen: boolean = false;
  flow: NextcloudSignIn;

  constructor() {
    this.flow = new NextcloudSignIn(
      (server: string): Promise<NextcloudLogin> => this.failStart ?
        Promise.reject(new Error('sync: The server could not be reached (dns).')) : Promise.resolve(login()),
      (l: NextcloudLogin): Promise<NextcloudCredentials | null> => {
        this.polls++;
        return Promise.resolve(this.polls > this.answers ? creds() : null);
      },
      (url: string): Promise<void> => {
        this.opened.push(url);
        return this.failOpen ? Promise.reject(new Error('the browser did not open (16000050)')) : Promise.resolve();
      },
      () => {
        this.changes++;
      });
  }
}

export default function backupFolderSyncTest() {
  describe('BackupFolderModel', () => {
    it('readsAFolderSetup', 0, () => {
      const v = BackupView.from({
        url: '', user: '', schedule: 'daily', lastBackupMs: 0, lastError: '', encrypt: false,
        folder: '/storage/Users/currentUser/Documents/Backups', folderLabel: 'Huawei Drive › Backups',
        folderDirect: true
      });
      expect(v.connected()).assertTrue();
      expect(v.isFolder()).assertTrue();
      expect(v.server()).assertEqual('Huawei Drive › Backups');
      // Without a label: the folder's own name.
      const bare = BackupView.from({
        url: '', user: '', schedule: 'daily', lastBackupMs: 0, lastError: '', encrypt: false,
        folder: '/storage/Users/currentUser/Documents/Backups/', folderLabel: '', folderDirect: true
      });
      expect(bare.server()).assertEqual('Backups');
      // A server wins over a folder from an older setup; an older core sends no folder at all.
      const server = BackupView.from({
        url: 'https://cloud.example.org/', user: 'ali', schedule: 'daily', lastBackupMs: 0, lastError: '',
        encrypt: false, folder: '/x', folderLabel: 'x', folderDirect: true
      });
      expect(server.isFolder()).assertFalse();
      const old = BackupView.from({
        url: 'https://cloud.example.org/', user: 'ali', schedule: 'daily', lastBackupMs: 0, lastError: '',
        encrypt: false
      });
      expect(old.isFolder()).assertFalse();
      expect(lastFolderName('/a/b/c')).assertEqual('c');
      expect(lastFolderName('/')).assertEqual('/');
    });

    it('plansTheBackgroundWork', 0, () => {
      const none = BackupView.from(undefined);
      expect(backupWorkPlan(none) === null).assertTrue();
      const folder = BackupView.from({
        url: '', user: '', schedule: 'daily', lastBackupMs: 0, lastError: '', encrypt: false,
        folder: '/storage/Backups', folderLabel: '', folderDirect: true
      });
      const daily = backupWorkPlan(folder);
      expect(daily !== null).assertTrue();
      expect(daily?.repeatMs).assertEqual(12 * 3600 * 1000);
      // A folder on the tablet needs no Wi-Fi; every backup waits for the charger.
      expect(daily?.wifi).assertFalse();
      expect(daily?.charging).assertTrue();
      const server = BackupView.from({
        url: 'https://cloud.example.org/', user: 'ali', schedule: 'weekly', lastBackupMs: 0, lastError: '',
        encrypt: false
      });
      const weekly = backupWorkPlan(server);
      expect(weekly?.repeatMs).assertEqual(24 * 3600 * 1000);
      expect(weekly?.wifi).assertTrue();
      server.schedule = 'off';
      expect(backupWorkPlan(server) === null).assertTrue();
    });

    it('checksNextcloudAddresses', 0, () => {
      expect(canStartNextcloud('cloud.example.org')).assertTrue();
      expect(canStartNextcloud('https://nas.local:8443')).assertTrue();
      expect(canStartNextcloud('nas')).assertFalse();
      expect(canStartNextcloud('my cloud.org')).assertFalse();
      expect(nextcloudTimedOut(0, NEXTCLOUD_TIMEOUT_MS - 1)).assertFalse();
      expect(nextcloudTimedOut(0, NEXTCLOUD_TIMEOUT_MS)).assertTrue();
      expect(NEXTCLOUD_POLL_MS >= 1000).assertTrue();
    });

    it('knowsTheWebdavWay', 0, () => {
      expect(normTransport('WebDav')).assertEqual('webdav');
      expect(providerName('webdav')).assertEqual('WebDAV');
      expect(transportsFrom(['lan', 'webdav']).join(',')).assertEqual('lan,webdav');
    });
  });

  describe('NextcloudSignIn', () => {
    it('opensTheBrowserAndPollsUntilAccessIsGranted', 0, async () => {
      const f = new Fake();
      await f.flow.start('cloud.example.org', 1000);
      expect(f.flow.phase).assertEqual('browser');
      expect(f.opened.join(',')).assertEqual(login().loginUrl);
      expect(await f.flow.tick(4000)).assertFalse();
      expect(f.flow.phase).assertEqual('browser');
      expect(await f.flow.tick(7000)).assertTrue();
      expect(f.flow.phase).assertEqual('done');
      const c = f.flow.take();
      expect(c?.appPassword).assertEqual('app-pass');
      expect(c?.webdavUrl).assertEqual(creds().webdavUrl);
      // Handed over once.
      expect(f.flow.take() === null).assertTrue();
      expect(f.flow.phase).assertEqual('idle');
      expect(f.changes > 0).assertTrue();
    });

    it('stopsAfterTwentyMinutes', 0, async () => {
      const f = new Fake();
      f.answers = 1000;
      await f.flow.start('cloud.example.org', 0);
      expect(await f.flow.tick(NEXTCLOUD_TIMEOUT_MS)).assertFalse();
      expect(f.flow.phase).assertEqual('failed');
      expect(f.flow.error).assertEqual(NEXTCLOUD_TIMED_OUT);
      // No more polls once failed.
      const polls = f.polls;
      await f.flow.tick(NEXTCLOUD_TIMEOUT_MS + 5000);
      expect(f.polls).assertEqual(polls);
    });

    it('dropsAnAnswerAfterCancel', 0, async () => {
      const f = new Fake();
      f.answers = 0;
      await f.flow.start('cloud.example.org', 0);
      f.flow.cancel();
      expect(f.flow.phase).assertEqual('idle');
      expect(await f.flow.tick(3000)).assertFalse();
      expect(f.flow.take() === null).assertTrue();
    });

    it('failsWhenTheServerOrBrowserDoes', 0, async () => {
      const f = new Fake();
      f.failStart = true;
      await f.flow.start('cloud.example.org', 0);
      expect(f.flow.phase).assertEqual('failed');
      expect(f.flow.error.indexOf('could not be reached') >= 0).assertTrue();
      expect(f.opened.length).assertEqual(0);
      const g = new Fake();
      g.failOpen = true;
      await g.flow.start('cloud.example.org', 0);
      expect(g.flow.phase).assertEqual('failed');
      expect(g.flow.error.indexOf('browser') >= 0).assertTrue();
    });
  });

  describe('StubBackupFolder', () => {
    it('backsUpToAFolderWithoutAPassword', 0, async () => {
      const lib = new StubLibrary();
      expect(lib.backupDue()).assertFalse();
      let refused = '';
      try {
        lib.setBackupFolder?.('/storage/readonly/Backups', 'Backups');
      } catch (e) {
        refused = (e as Error).message;
      }
      expect(refused.indexOf("can't write") >= 0).assertTrue();
      const s = lib.setBackupFolder?.('/storage/Users/currentUser/Documents/Backups', 'Documents › Backups');
      expect(s?.folder).assertEqual('/storage/Users/currentUser/Documents/Backups');
      const v = BackupView.from(lib.backupSettings());
      expect(v.isFolder()).assertTrue();
      expect(lib.backupDue()).assertTrue();
      const made = await lib.backUpNow('');
      expect(made.name.startsWith('Inkstead-')).assertTrue();
      expect(lib.backupDue()).assertFalse();
      expect((await lib.listBackups('')).length).assertEqual(1);
      // Encrypt works for a folder too, once a password is chosen.
      let needsPassword = false;
      try {
        lib.setBackupEncryption(true);
      } catch (e) {
        needsPassword = true;
      }
      expect(needsPassword).assertTrue();
      // A server replaces the folder.
      await lib.connectWebdav('cloud.example.org', 'ali', 'abcd-efgh');
      expect(BackupView.from(lib.backupSettings()).isFolder()).assertFalse();
    });

    it('syncsThroughWebdav', 0, async () => {
      const lib = new StubLibrary();
      let refused = false;
      try {
        await lib.enableWebdavSync?.('https://cloud.example.org/', 'ali', 'wrong', 'MatePad', 'harmonyos');
      } catch (e) {
        refused = true;
      }
      expect(refused).assertTrue();
      expect(lib.webdavSyncAccount?.() === null).assertTrue();
      const status: SyncStatus | undefined = await lib.enableWebdavSync?.('https://cloud.example.org/remote.php/dav/files/ali/',
        'ali', 'app-pass', 'MatePad', 'harmonyos');
      expect(status !== undefined).assertTrue();
      expect(transportsFrom(lib.syncStatus().transports).indexOf('webdav') >= 0).assertTrue();
      expect(lib.webdavSyncAccount?.()?.user).assertEqual('ali');
      lib.disableCloudSync('webdav');
      expect(lib.webdavSyncAccount?.() === null).assertTrue();
    });
  });
}
