// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { DeviceInfo, LanAdapter, LibraryChange } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import { BuildConfig } from '../main/ets/common/BuildConfig';
import {
  CloudOption,
  cloudOption,
  cloudOptions,
  isOAuthRedirect,
  normTransport,
  providerName,
  queryParam,
  redirectUriFor,
  transportsFrom,
  TxtEntry,
  txtEntries,
  txtRecord,
  utf8Bytes,
  utf8Text
} from '../main/ets/core/LanModel';
import { SyncView } from '../main/ets/core/SyncModel';

/** Records what the core asked for. */
class FakeAdapter implements LanAdapter {
  calls: string[] = [];

  startAdvertising(serviceName: string, port: number, txt: Record<string, string>): void {
    this.calls.push(`advertise ${port}`);
  }

  stopAdvertising(): void {
    this.calls.push('stop advertising');
  }

  startBrowsing(): void {
    this.calls.push('browse');
  }

  stopBrowsing(): void {
    this.calls.push('stop browsing');
  }
}

export default function lanTest() {
  describe('LanModel', () => {
    it('normalizesTransports', 0, () => {
      expect(normTransport('GoogleDrive')).assertEqual('googledrive');
      expect(normTransport('google_drive')).assertEqual('googledrive');
      expect(normTransport('Lan')).assertEqual('lan');
      expect(normTransport('OneDrive')).assertEqual('onedrive');
      expect(normTransport('one_drive')).assertEqual('onedrive');
      expect(normTransport('icloud')).assertEqual('icloud');
      expect(normTransport('ICloud')).assertEqual('icloud');
      expect(normTransport('carrier pigeon')).assertEqual('');
      expect(transportsFrom(['dropbox', 'lan', 'server', 'lan']).join(',')).assertEqual('server,lan,dropbox');
      expect(transportsFrom(['googledrive', 'onedrive', 'dropbox']).join(',')).assertEqual('onedrive,dropbox,googledrive');
      expect(transportsFrom(undefined).length).assertEqual(0);
    });

    it('readsTransportsInTheStatus', 0, () => {
      const v = SyncView.from({
        state: 'online', server: null, pending: 0, lastSyncedMs: 0, deviceCount: 2, message: null,
        transports: ['lan', 'googledrive'], lanPeers: 1
      });
      expect(v.uses('lan')).assertTrue();
      expect(v.uses('server')).assertFalse();
      expect(v.lanPeers).assertEqual(1);
      const old = SyncView.from({ state: 'online', server: 'x', pending: 0, lastSyncedMs: 0, deviceCount: 1 });
      expect(old.transports.length).assertEqual(0);
      expect(old.lanPeers).assertEqual(0);
    });

    it('roundTripsTxtValues', 0, () => {
      expect(utf8Bytes('h=1').join(',')).assertEqual('104,61,49');
      expect(utf8Bytes('é').join(',')).assertEqual('195,169');
      for (const s of ['', 'v1', 'a8f3c0de', 'مرحبا', 'note \u{1F58A}']) {
        expect(utf8Text(utf8Bytes(s))).assertEqual(s);
      }
      expect(utf8Text([0xe2, 0x82])).assertEqual('�');
      const entries = txtEntries({ 'v': '1', 'h': 'a8f3c0de' });
      expect(entries.map((e: TxtEntry) => e.key).join(',')).assertEqual('h,v');
      expect(txtRecord(entries)['h']).assertEqual('a8f3c0de');
    });

    it('readsTheOAuthRedirect', 0, () => {
      const base = 'org.inkstead.app:/oauth';
      expect(isOAuthRedirect('org.inkstead.app:/oauth?code=abc&state=xyz', base)).assertTrue();
      expect(isOAuthRedirect('org.inkstead.app:/oauthx', base)).assertFalse();
      expect(isOAuthRedirect('https://example.com', base)).assertFalse();
      expect(queryParam('org.inkstead.app:/oauth?code=a%2Fb&state=xyz', 'code')).assertEqual('a/b');
      expect(queryParam('org.inkstead.app:/oauth#state=s1&error=access_denied', 'error')).assertEqual('access_denied');
      expect(queryParam('org.inkstead.app:/oauth?code=1', 'state')).assertEqual('');
    });

    it('microsoftGetsTheSchemeSlashSlashRedirect', 0, () => {
      // Entra refuses org.inkstead.app:/oauth, so OneDrive signs in with org.inkstead.app://oauth.
      const base = BuildConfig.OAUTH_REDIRECT_URI;
      const ms = BuildConfig.MICROSOFT_REDIRECT_URI;
      expect(ms).assertEqual('org.inkstead.app://oauth');
      expect(redirectUriFor('onedrive', base, ms)).assertEqual(ms);
      expect(redirectUriFor('OneDrive', base, ms)).assertEqual(ms);
      expect(redirectUriFor('dropbox', base, ms)).assertEqual(base);
      expect(redirectUriFor('googledrive', base, ms)).assertEqual(base);
      expect(isOAuthRedirect('org.inkstead.app://oauth?code=abc&state=xyz', ms)).assertTrue();
      expect(isOAuthRedirect('org.inkstead.app://onenote?code=abc', ms)).assertFalse();
    });

    it('listsOneDriveAndDropboxBeforeGoogleDrive', 0, () => {
      const options = cloudOptions();
      expect(options.map((o: CloudOption) => `${o.provider}`).join(',')).assertEqual('onedrive,dropbox,googledrive');
      expect(options[0].name).assertEqual('OneDrive');
      expect(options[2].name).assertEqual('Google Drive');
      expect(cloudOption('GoogleDrive')?.provider).assertEqual('googledrive');
      expect(cloudOption('OneDrive')?.provider).assertEqual('onedrive');
      expect(providerName('onedrive')).assertEqual('OneDrive');
    });

    it('showsICloudButNeverOffersIt', 0, () => {
      expect(transportsFrom(['icloud', 'lan']).join(',')).assertEqual('lan,icloud');
      expect(providerName('icloud')).assertEqual('iCloud');
      expect(cloudOption('icloud') === undefined).assertTrue();
      expect(cloudOptions().some((o: CloudOption) => `${o.provider}` === 'icloud')).assertFalse();
    });

    it('leavesOneDriveOffWithoutAClientId', 0, () => {
      const o = cloudOption('onedrive');
      expect(o !== undefined).assertTrue();
      expect(o?.configured()).assertEqual(BuildConfig.ONEDRIVE_CLIENT_ID.trim().length > 0);
      expect(new CloudOption('onedrive', 'OneDrive', '  ').configured()).assertFalse();
      expect(new CloudOption('onedrive', 'OneDrive', 'abc').configured()).assertTrue();
    });
  });

  describe('StubLanAndCloud', () => {
    it('fakesOnePeerWithAnAdapter', 0, () => {
      const lib = new StubLibrary();
      lib.enableSync('', 'MatePad', 'harmonyos');
      expect(lib.lanPeers().length).assertEqual(0);
      const adapter = new FakeAdapter();
      lib.setLanAdapter(adapter);
      expect(lib.lanPeers().length).assertEqual(1);
      const v = SyncView.from(lib.syncStatus());
      expect(v.state).assertEqual('online');
      expect(v.uses('lan')).assertTrue();
      expect(v.server).assertEqual('');
      lib.setLanEnabled(false);
      expect(lib.lanPeers().length).assertEqual(0);
      // The stub never touches the real network.
      expect(adapter.calls.length).assertEqual(0);
    });

    it('lanContactUpdatesLastSyncedAndLastSeen', 0, () => {
      const lib = new StubLibrary();
      lib.enableSync('', 'MatePad', 'harmonyos');
      const kinds: string[] = [];
      lib.setObserver((first: LibraryChange | null | undefined, second?: LibraryChange) => {
        const c = first ?? second;
        if (c !== undefined && c !== null) {
          kinds.push(`${c.kind}`);
        }
      });
      const before = Date.now();
      lib.lanServiceFound('inkstead-peer', '192.168.1.20', 7341, {});
      // A status change goes out, so SyncCenter rereads the status and the device list.
      expect(kinds.indexOf('status') >= 0).assertTrue();
      expect(lib.syncStatus().lastSyncedMs >= before).assertTrue();
      const peer = lib.devices().find((d: DeviceInfo) => !d.thisDevice);
      expect(peer !== undefined).assertTrue();
      expect((peer?.lastSeenMs ?? 0) >= before).assertTrue();
      expect(SyncView.from(lib.syncStatus()).lanPeers).assertEqual(1);
      expect(lib.lanEnabled()).assertTrue();
    });

    it('connectsACloudWithoutANetwork', 0, () => {
      const lib = new StubLibrary();
      const request = lib.cloudAuthStart('dropbox', 'client', 'org.inkstead.app:/oauth');
      expect(request.state.length > 0).assertTrue();
      let threw = false;
      try {
        lib.cloudAuthFinish('org.inkstead.app:/oauth?code=1&state=wrong', 'Tablet', 'harmonyos');
      } catch (e) {
        threw = true;
      }
      expect(threw).assertTrue();
      lib.cloudAuthStart('dropbox', 'client', 'org.inkstead.app:/oauth');
      const again = lib.cloudAuthStart('dropbox', 'client', 'org.inkstead.app:/oauth');
      lib.cloudAuthFinish(`org.inkstead.app:/oauth?code=1&state=${again.state}`, 'Tablet', 'harmonyos');
      const v = SyncView.from(lib.syncStatus());
      expect(v.isOn()).assertTrue();
      expect(v.uses('dropbox')).assertTrue();
      lib.disableCloudSync('dropbox');
      expect(SyncView.from(lib.syncStatus()).uses('dropbox')).assertFalse();
    });

    it('connectsOneDriveWithoutANetwork', 0, () => {
      const lib = new StubLibrary();
      const request = lib.cloudAuthStart('onedrive', 'client', 'org.inkstead.app:/oauth');
      lib.cloudAuthFinish(`org.inkstead.app:/oauth?code=1&state=${request.state}`, 'Tablet', 'harmonyos');
      const v = SyncView.from(lib.syncStatus());
      expect(v.uses('onedrive')).assertTrue();
      expect(v.transports.join(',')).assertEqual('onedrive');
      lib.disableCloudSync('onedrive');
      expect(SyncView.from(lib.syncStatus()).uses('onedrive')).assertFalse();
    });
  });
}
