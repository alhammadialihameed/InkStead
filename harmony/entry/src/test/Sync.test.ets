// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Handoff, InkLibrary, LibraryChange, PairingRequest, TextEdit } from 'libinkstead_ohos.so';
import { StubJoinPending, StubLibrary, StubPairingWords } from '../main/ets/core/StubCore';
import {
  applyEdits,
  changeFrom,
  ChangeView,
  codeRows,
  concerns,
  friendlyDeviceName,
  isPairingPayload,
  joinedWords,
  jsonString,
  looksLikePairingWord,
  normPairingRequest,
  offersHandoff,
  serverAddress,
  shiftCaret,
  spacedCode,
  splitWords,
  statusKind,
  SyncView,
  typeWord,
  withKeys
} from '../main/ets/core/SyncModel';

/** A library whose keystore was reset (ADR 0002): set up to sync, the keys gone. */
class KeysGoneLibrary extends StubLibrary {
  syncSecretsMissing(): boolean {
    return true;
  }

  syncSecretsUnavailable(): boolean {
    return false;
  }
}

/** A library opened before the first unlock: the keys are there but cannot be read yet. */
class KeysLockedLibrary extends StubLibrary {
  syncSecretsMissing(): boolean {
    return false;
  }

  syncSecretsUnavailable(): boolean {
    return true;
  }
}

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

    it('offersTheRecoveryCodeOnlyWithAServer', 0, () => {
      const v = new SyncView();
      expect(v.offersRecoveryCode()).assertFalse();
      v.state = 'offline';
      v.transports = ['lan'];
      expect(v.offersRecoveryCode()).assertFalse();
      v.server = 'lan';
      expect(v.offersRecoveryCode()).assertFalse();
      v.server = '';
      v.transports = ['dropbox'];
      expect(v.offersRecoveryCode()).assertFalse();
      v.server = 'https://sync.example.nl';
      v.transports = ['server', 'lan'];
      expect(v.offersRecoveryCode()).assertTrue();
      // Keys not readable yet (before the first unlock): the code cannot be read either.
      v.secretsUnavailable = true;
      expect(v.offersRecoveryCode()).assertFalse();
      v.secretsUnavailable = false;
      v.state = 'off';
      expect(v.offersRecoveryCode()).assertFalse();
    });

    it('addsADeviceOnlyWithReadableKeys', 0, () => {
      const v = new SyncView();
      expect(v.canAddDevice()).assertFalse();
      v.state = 'online';
      expect(v.canAddDevice()).assertTrue();
      v.secretsUnavailable = true;
      expect(v.canAddDevice()).assertFalse();
      v.secretsUnavailable = false;
      v.secretsMissing = true;
      expect(v.canAddDevice()).assertFalse();
    });

    it('restoresWithTheRecoveryCodeOnlyWithAServer', 0, () => {
      const v = new SyncView();
      v.state = 'error';
      v.secretsMissing = true;
      expect(v.restoresWithRecoveryCode()).assertFalse();
      v.server = 'lan';
      expect(v.restoresWithRecoveryCode()).assertFalse();
      v.server = 'https://sync.example.nl';
      expect(v.restoresWithRecoveryCode()).assertTrue();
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

    it('readsTheKeystoreStatesFromTheCore', 0, () => {
      // ADR 0002: missing keys send Sync to the recovery code; locked ones wait for the unlock.
      const gone = withKeys(SyncView.from(new KeysGoneLibrary().syncStatus()), new KeysGoneLibrary());
      expect(gone.secretsMissing).assertTrue();
      expect(gone.secretsUnavailable).assertFalse();
      const locked = withKeys(SyncView.from(new KeysLockedLibrary().syncStatus()), new KeysLockedLibrary());
      expect(locked.secretsMissing).assertFalse();
      expect(locked.secretsUnavailable).assertTrue();
      // A core without the calls: neither.
      const older = withKeys(SyncView.from(new StubLibrary().syncStatus()), new StubLibrary());
      expect(older.secretsMissing || older.secretsUnavailable).assertFalse();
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

    it('namesTheDeviceAsPeopleKnowIt', 0, () => {
      expect(friendlyDeviceName('HUAWEI MatePad Pro 13.2', 'HUAWEI', 'PCE-W40')).assertEqual('HUAWEI MatePad Pro 13.2');
      expect(friendlyDeviceName(' ', 'HUAWEI', 'PCE-W40')).assertEqual('HUAWEI PCE-W40');
      expect(friendlyDeviceName(undefined, 'HUAWEI', 'HUAWEI PCE-W40')).assertEqual('HUAWEI PCE-W40');
      expect(friendlyDeviceName('', '', 'PCE-W40')).assertEqual('PCE-W40');
      expect(friendlyDeviceName('', 'HUAWEI', '')).assertEqual('HUAWEI');
      expect(friendlyDeviceName(undefined, undefined, undefined)).assertEqual('HarmonyOS');
    });

    it('showsTheConfirmationCode', 0, () => {
      expect(spacedCode('482913')).assertEqual('482 913');
      expect(spacedCode('012345')).assertEqual('012 345');
      expect(spacedCode('12345')).assertEqual('12345');
      expect(normPairingRequest(null) === undefined).assertTrue();
      expect(normPairingRequest({ deviceName: 'iPad', platform: 'iPadOS', confirmCode: '' }) === undefined).assertTrue();
      const r = normPairingRequest({ deviceName: 'iPad', platform: 'iPadOS', confirmCode: '482913' });
      expect(r?.platform).assertEqual('ipados');
      expect(r?.deviceName).assertEqual('iPad');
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

    it('readsSixTypedWords', 0, () => {
      expect(splitWords('1. Bacon, 2. cider\n3 yo-yo  ').join(' ')).assertEqual('bacon cider yo-yo');
      expect(splitWords('  ').length).assertEqual(0);
      expect(joinedWords([' Bacon', 'cider ', 'QUIET'])).assertEqual('bacon cider quiet');
      const empty: string[] = ['', '', '', '', '', ''];
      // One word replaces the field; a pasted list fills it and the next ones.
      expect(typeWord(empty, 1, 'Bacon ').join(',')).assertEqual(',Bacon,,,,');
      expect(typeWord(empty, 4, 'bacon cider quiet').join(',')).assertEqual(',,,,bacon,cider');
      expect(typeWord(empty, 0, 'bacon cider quiet lunar seven oasis').join(' '))
        .assertEqual('bacon cider quiet lunar seven oasis');
      expect(looksLikePairingWord('Bacon')).assertTrue();
      expect(looksLikePairingWord('inkstead')).assertFalse();
      expect(looksLikePairingWord('x1')).assertFalse();
    });

    it('offersSixWordsOnlyWithAServer', 0, () => {
      const lib = new StubLibrary();
      lib.enableSync('https://sync.example.com', 'MatePad', 'harmonyos');
      const offer = lib.pairingOffer();
      expect(offer.words.length).assertEqual(6);
      expect(offer.words.every((w: string) => looksLikePairingWord(w))).assertTrue();
      expect(StubPairingWords.latest.join(' ')).assertEqual(offer.words.join(' '));
      lib.disableSync();
    });

    it('addsADeviceOnlyWhenAnswered', 0, () => {
      const lib = new StubLibrary();
      lib.enableSync('https://sync.example.com', 'MatePad', 'harmonyos');
      const changes: string[] = [];
      lib.setObserver((first: LibraryChange | null | undefined, second?: LibraryChange) => {
        const c = changeFrom(first, second);
        if (c !== undefined) {
          changes.push(c.kind);
        }
      });
      lib.pairingOffer();
      expect(lib.pairingRequest() === undefined).assertTrue();
      lib.simulatePairingRequest('Galaxy Tab S9', 'android');
      expect(changes.indexOf('status') >= 0).assertTrue();
      const r: PairingRequest | undefined = normPairingRequest(lib.pairingRequest());
      expect(r?.deviceName).assertEqual('Galaxy Tab S9');
      expect(/^[0-9]{6}$/.test(r === undefined ? '' : r.confirmCode)).assertTrue();
      // Nothing is added before the answer.
      expect(lib.devices().length).assertEqual(1);
      const first = r === undefined ? '' : r.id;
      expect(first.length > 0).assertTrue();
      lib.answerPairing(first, true);
      expect(lib.pairingState(first)).assertEqual('answered');
      expect(lib.pairingRequest() === undefined).assertTrue();
      expect(lib.devices().length).assertEqual(2);
      expect(lib.devices()[1].name).assertEqual('Galaxy Tab S9');
      expect(SyncView.from(lib.syncStatus()).deviceCount).assertEqual(2);

      lib.pairingOffer();
      lib.simulatePairingRequest('Stranger', 'ios');
      const second = normPairingRequest(lib.pairingRequest())?.id ?? '';
      expect(second !== first).assertTrue();
      // A yes for an earlier request adds nothing, and the waiting one still waits.
      const refused = (id: string): boolean => {
        try {
          lib.answerPairing(id, true);
          return false;
        } catch (e) {
          return true;
        }
      };
      expect(refused(first)).assertTrue();
      expect(refused('')).assertTrue();
      expect(lib.pairingState(second)).assertEqual('waiting');
      lib.answerPairing(second, false);
      expect(lib.pairingRequest() === undefined).assertTrue();
      expect(refused(second)).assertTrue();
      expect(lib.devices().length).assertEqual(2);

      // A new offer drops a request nobody answered.
      lib.pairingOffer();
      lib.simulatePairingRequest('Other', 'ios');
      lib.pairingOffer();
      expect(lib.pairingRequest() === undefined).assertTrue();
      lib.disableSync();
    });

    it('joinsOnceTheOtherDeviceAdds', 0, async () => {
      const pending = new StubJoinPending('https://sync.example.com', 'MatePad', 'harmonyos', 0);
      expect(/^[0-9]{6}$/.test(pending.confirmCode())).assertTrue();
      const lib: InkLibrary = await pending.finish();
      const v = SyncView.from(lib.syncStatus());
      expect(v.state).assertEqual('online');
      expect(v.server).assertEqual('https://sync.example.com');
      expect(lib.devices()[0].name).assertEqual('MatePad');
    });

    it('cancelsAJoin', 0, async () => {
      const pending = new StubJoinPending('https://sync.example.com', 'MatePad', 'harmonyos', 60000);
      const waiting = pending.finish();
      pending.cancel();
      let message = '';
      try {
        await waiting;
      } catch (e) {
        message = (e as Error).message;
      }
      expect(message.length > 0).assertTrue();
      let again = '';
      try {
        await pending.finish();
      } catch (e) {
        again = (e as Error).message;
      }
      expect(again).assertEqual(message);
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
