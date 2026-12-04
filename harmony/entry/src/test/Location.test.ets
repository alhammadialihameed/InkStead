// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CloudFolderStatus } from 'libinkstead_ohos.so';
import {
  DEFAULT_LIBRARY_NAME,
  FolderPermission,
  folderName,
  indexDirName,
  libraryFolderName,
  LocationView,
  pathFromFileUri,
  providerOf,
  RESCAN_INTERVAL_MS,
  statusLine,
  subfolderPath
} from '../main/ets/location/LocationModel';
import { StubLibrary } from '../main/ets/core/StubCore';
import { ClosedLibraryRecovery } from '../main/ets/location/ClosedLibraryRecovery';

function status(notLocal: string[], waiting: string[]): CloudFolderStatus {
  const s: CloudFolderStatus = { notLocal: notLocal, waiting: waiting };
  return s;
}

export default function locationTest() {
  describe('ClosedLibraryRecovery', () => {
    it('retryWaitsForFolderPermissionAndIgnoresConcurrentActions', 0, async () => {
      const recovery = new ClosedLibraryRecovery();
      const calls: string[] = [];
      let finishActivation: () => void = () => {};
      const activate = (): Promise<void> => {
        calls.push('activate');
        return new Promise<void>((resolve) => {
          finishActivation = () => resolve();
        });
      };
      const reopen = (): void => {
        calls.push('reopen');
      };
      const retry = recovery.retry(activate, reopen);
      await recovery.retry(activate, reopen);
      await recovery.run(() => {
        calls.push('tablet');
      });
      expect(calls.join()).assertEqual('activate');
      finishActivation();
      await retry;
      expect(calls.join()).assertEqual('activate,reopen');
      await recovery.retry(undefined, reopen);
      expect(calls.join()).assertEqual('activate,reopen,reopen');
    });
  });

  describe('LocationModel', () => {
    it('goingBackKeepsActivatedPermissionOnlyAfterOpeningTheFolder', 0, async () => {
      const permission = new FolderPermission();
      permission.kept = false;
      const library = new StubLibrary();
      let activated = false;
      const activate = async (): Promise<boolean> => {
        activated = true;
        return true;
      };
      const missing = await permission.restore(activate, () => undefined);
      expect(missing === undefined).assertTrue();
      expect(permission.kept).assertFalse();
      activated = false;
      const opened = await permission.restore(activate, () => activated ? library : undefined);
      expect(opened === library).assertTrue();
      expect(permission.kept).assertTrue();
      const temporary = await permission.restore(async () => false, () => library);
      expect(temporary === library).assertTrue();
      expect(permission.kept).assertFalse();
    });

    it('readsThePathOfAPickerUri', 0, () => {
      expect(pathFromFileUri('file://docs/storage/Users/currentUser/Documents/Inkstead'))
        .assertEqual('/storage/Users/currentUser/Documents/Inkstead');
      expect(pathFromFileUri('file://docs/storage/Users/currentUser/My%20Notes/'))
        .assertEqual('/storage/Users/currentUser/My Notes');
      expect(pathFromFileUri('FILE://docs/storage/a?x=1')).assertEqual('/storage/a');
      expect(pathFromFileUri('https://example.com/a')).assertEqual('');
      expect(pathFromFileUri('file://docs')).assertEqual('');
      expect(pathFromFileUri('')).assertEqual('');
    });

    it('namesTheFolder', 0, () => {
      expect(folderName('/storage/Users/currentUser/Documents/Inkstead')).assertEqual('Inkstead');
      expect(folderName('/storage/Notes/')).assertEqual('Notes');
      expect(folderName('Notes')).assertEqual('Notes');
    });

    it('cleansTheNameOfANewLibrary', 0, () => {
      expect(libraryFolderName('  Physics  ')).assertEqual('Physics');
      expect(libraryFolderName('')).assertEqual(DEFAULT_LIBRARY_NAME);
      expect(libraryFolderName('   ')).assertEqual('Inkstead');
      expect(libraryFolderName('a/b\\c')).assertEqual('a b c');
      expect(libraryFolderName('..hidden')).assertEqual('hidden');
      expect(libraryFolderName('...')).assertEqual('Inkstead');
      expect(libraryFolderName('دفتر')).assertEqual('دفتر');
      expect(libraryFolderName('x'.repeat(300)).length).assertEqual(120);
    });

    it('makesTheSubfolderPath', 0, () => {
      expect(subfolderPath('/storage/Users/currentUser/Documents', 'Inkstead'))
        .assertEqual('/storage/Users/currentUser/Documents/Inkstead');
      expect(subfolderPath('/storage/Docs/', 'My/Notes')).assertEqual('/storage/Docs/My Notes');
      expect(subfolderPath('/storage/Docs', '')).assertEqual('/storage/Docs/Inkstead');
      expect(subfolderPath('/', 'Inkstead')).assertEqual('/Inkstead');
    });

    it('findsTheProvider', 0, () => {
      expect(providerOf('/storage/Users/currentUser/HuaweiDrive/Inkstead')).assertEqual('Huawei Drive');
      expect(providerOf('/storage/Users/currentUser/Huawei Drive/Inkstead')).assertEqual('Huawei Drive');
      expect(providerOf('/storage/Users/currentUser/OneDrive - Personal/Inkstead')).assertEqual('OneDrive');
      expect(providerOf('/storage/Users/currentUser/google_drive/x')).assertEqual('Google Drive');
      expect(providerOf('/storage/Users/currentUser/Documents/Inkstead')).assertEqual('');
    });

    it('keepsOneIndexPerFolder', 0, () => {
      const a = indexDirName('/storage/Users/currentUser/Documents/Inkstead');
      expect(a).assertEqual(indexDirName('/storage/Users/currentUser/Documents/Inkstead'));
      expect(a === indexDirName('/storage/Users/currentUser/Documents/Physics')).assertFalse();
      expect(a.startsWith('index-folder-')).assertTrue();
      expect(/^[a-z0-9-]+$/.test(a)).assertTrue();
    });

    it('writesTheStatusLine', 0, () => {
      expect(statusLine(undefined, 'Huawei Drive').kind).assertEqual('upToDate');
      expect(statusLine(status([], []), '').kind).assertEqual('upToDate');
      const waiting = statusLine(status(['a.md', 'b.md'], ['c.md']), 'Huawei Drive');
      expect(waiting.kind).assertEqual('waiting');
      expect(waiting.count).assertEqual(2);
      expect(waiting.provider).assertEqual('Huawei Drive');
      const checking = statusLine(status([], ['c.md', 'd.md', 'e.md']), 'OneDrive');
      expect(checking.kind).assertEqual('checking');
      expect(checking.count).assertEqual(3);
    });

    it('describesTheLocation', 0, () => {
      const device = LocationView.of(false, '/storage/x', true, true, undefined);
      expect(device.inFolder).assertFalse();
      const v = LocationView.of(true, '/storage/Users/currentUser/HuaweiDrive/Inkstead', true, false,
        status(['a.md'], []));
      expect(v.inFolder).assertTrue();
      expect(v.name).assertEqual('Inkstead');
      expect(v.provider).assertEqual('Huawei Drive');
      expect(v.hasProvider()).assertTrue();
      expect(v.permissionKept).assertFalse();
      expect(v.status.kind).assertEqual('waiting');
      const lost = LocationView.of(true, '/storage/Users/currentUser/Documents/Inkstead', false, true, undefined);
      expect(lost.reachable).assertFalse();
      expect(lost.hasProvider()).assertFalse();
      expect(LocationView.of(true, '', true, true, undefined).inFolder).assertFalse();
      expect(RESCAN_INTERVAL_MS).assertEqual(30000);
    });
  });

  describe('StubCloudFolder', () => {
    it('isUpToDateInMemory', 0, () => {
      const lib = StubLibrary.withSamples();
      expect(lib.isCloudFolder()).assertFalse();
      lib.inCloudFolder = true;
      expect(lib.isCloudFolder()).assertTrue();
      const s = lib.rescan();
      expect(s.notLocal.length).assertEqual(0);
      expect(s.waiting.length).assertEqual(0);
      expect(statusLine(lib.cloudFolderStatus(), '').kind).assertEqual('upToDate');
    });
  });
}
