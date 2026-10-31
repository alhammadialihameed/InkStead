// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  assetReadResultOf,
  authResultOf,
  biometricAlias,
  BiometricFlagStore,
  BiometricKeyStore,
  BiometricLockState,
  BiometricResult,
  BiometricSecret,
  biometricToggle,
  BiometricUnlock,
  BiometricUnlockResult,
  enrolmentChanged
} from '../main/ets/encryption/BiometricUnlock';
import { StubLibrary } from '../main/ets/core/StubCore';

/** The Asset Store and the system prompt as a map, with the answers a test sets. */
class FakeKeys implements BiometricKeyStore {
  items: Map<string, string> = new Map<string, string>();
  enrolled: string = 'fp:1';
  canDo: boolean = true;
  /** What the next prompt answers. */
  prompt: BiometricResult = 'ok';
  prompts: number = 0;

  available(): boolean {
    return this.canDo;
  }

  enrolment(): string {
    return this.enrolled;
  }

  save(alias: string, key: string, reason: string): Promise<BiometricResult> {
    this.prompts++;
    if (this.prompt === 'ok') {
      this.items.set(alias, key);
    }
    return Promise.resolve(this.prompt);
  }

  read(alias: string, reason: string): Promise<BiometricSecret> {
    this.prompts++;
    if (this.prompt !== 'ok') {
      return Promise.resolve(new BiometricSecret(this.prompt));
    }
    const key = this.items.get(alias);
    return Promise.resolve(key === undefined ? new BiometricSecret('invalidated') : new BiometricSecret('ok', key));
  }

  remove(alias: string): void {
    this.items.delete(alias);
  }
}

class FakeFlags implements BiometricFlagStore {
  flags: Map<string, string> = new Map<string, string>();

  enrolmentOf(libraryId: string): string | null {
    const e = this.flags.get(libraryId);
    return e === undefined ? null : e;
  }

  setOn(libraryId: string, enrolment: string): void {
    this.flags.set(libraryId, enrolment);
  }

  setOff(libraryId: string): void {
    this.flags.delete(libraryId);
  }
}

const LIB = 'lib-1';
const ALIAS = biometricAlias(LIB);

class Setup {
  keys: FakeKeys = new FakeKeys();
  flags: FakeFlags = new FakeFlags();
  bio: BiometricUnlock;
  used: string[] = [];

  constructor() {
    this.bio = new BiometricUnlock(this.keys, this.flags);
  }

  async on(): Promise<void> {
    await this.bio.turnOn(LIB, 'the-key', 'Unlock encrypted notes');
  }

  unlock(error: string = ''): Promise<BiometricUnlockResult> {
    return this.bio.unlock(LIB, 'Unlock encrypted notes', (key: string) => {
      this.used.push(key);
      return error.length > 0 ? Promise.reject(new Error(error)) : Promise.resolve();
    });
  }
}

export default function biometricTest() {
  describe('BiometricUnlock', () => {
    it('turnsOnAndOff', 0, async () => {
      const s = new Setup();
      expect(s.bio.offered()).assertTrue();
      expect(s.bio.isOn(LIB)).assertFalse();
      expect(await s.bio.turnOn(LIB, 'the-key', 'Unlock encrypted notes')).assertEqual('ok');
      expect(s.bio.isOn(LIB)).assertTrue();
      expect(s.keys.items.get(ALIAS)).assertEqual('the-key');
      expect(s.flags.enrolmentOf(LIB)).assertEqual('fp:1');
      // Another library on this device is separate.
      expect(s.bio.isOn('lib-2')).assertFalse();
      s.bio.turnOff(LIB);
      expect(s.bio.isOn(LIB)).assertFalse();
      expect(s.keys.items.has(ALIAS)).assertFalse();
    });

    it('staysOffWhenThePromptIsCancelled', 0, async () => {
      const s = new Setup();
      s.keys.prompt = 'cancelled';
      expect(await s.bio.turnOn(LIB, 'the-key', 'x')).assertEqual('cancelled');
      expect(s.bio.isOn(LIB)).assertFalse();
      expect(s.keys.items.size).assertEqual(0);
      expect(await s.bio.turnOn(LIB, '', 'x')).assertEqual('failed');
      expect(await s.bio.turnOn('', 'the-key', 'x')).assertEqual('failed');
    });

    it('unlocksWithTheKeptKey', 0, async () => {
      const s = new Setup();
      expect(await s.unlock()).assertEqual('off');
      expect(s.keys.prompts).assertEqual(0);
      await s.on();
      expect(await s.unlock()).assertEqual('unlocked');
      expect(s.used.join(',')).assertEqual('the-key');
      s.keys.prompt = 'cancelled';
      expect(await s.unlock()).assertEqual('cancelled');
      s.keys.prompt = 'failed';
      expect(await s.unlock()).assertEqual('failed');
      // Neither turns it off.
      expect(s.bio.isOn(LIB)).assertTrue();
    });

    it('forgetsAKeyThatCanNoLongerBeRead', 0, async () => {
      const s = new Setup();
      await s.on();
      s.keys.prompt = 'invalidated';
      expect(await s.unlock()).assertEqual('invalidated');
      expect(s.bio.isOn(LIB)).assertFalse();
      expect(s.keys.items.has(ALIAS)).assertFalse();
      expect(s.used.length).assertEqual(0);
    });

    it('forgetsTheKeyAfterANewEnrolment', 0, async () => {
      const s = new Setup();
      await s.on();
      s.keys.enrolled = 'fp:2';
      const prompts = s.keys.prompts;
      expect(await s.unlock()).assertEqual('invalidated');
      // Not even asked: the password is needed.
      expect(s.keys.prompts).assertEqual(prompts);
      expect(s.bio.isOn(LIB)).assertFalse();
      expect(s.keys.items.has(ALIAS)).assertFalse();
    });

    it('forgetsAKeyTheCoreRefuses', 0, async () => {
      const s = new Setup();
      await s.on();
      expect(await s.unlock('Error: wrong password')).assertEqual('invalidated');
      expect(s.bio.isOn(LIB)).assertFalse();
      await s.on();
      expect(await s.unlock('io: disk full')).assertEqual('failed');
      expect(s.bio.isOn(LIB)).assertTrue();
    });

    it('worksWithTheStubCore', 0, async () => {
      const lib = new StubLibrary();
      await lib.setUpEncryption('correct horse battery staple', false);
      const s = new Setup();
      expect(await s.bio.turnOn(lib.id(), lib.encryptionKey(), 'x')).assertEqual('ok');
      lib.lockEncryption();
      const result = await s.bio.unlock(lib.id(), 'x', (key: string) => lib.unlockEncryptionWithKey(key));
      expect(result).assertEqual('unlocked');
      expect(lib.encryptionStatus().unlocked).assertTrue();
    });

    it('comparesEnrolments', 0, () => {
      expect(enrolmentChanged('fp:1', 'fp:1')).assertFalse();
      expect(enrolmentChanged('fp:1', 'fp:2')).assertTrue();
      // Unknown on either side is no change.
      expect(enrolmentChanged('', 'fp:2')).assertFalse();
      expect(enrolmentChanged('fp:1', '')).assertFalse();
    });

    it('readsTheSystemCodes', 0, () => {
      expect(authResultOf(12500000)).assertEqual('ok');
      expect(authResultOf(12500003)).assertEqual('cancelled');
      expect(authResultOf(12500011)).assertEqual('cancelled');
      expect(authResultOf(12500004)).assertEqual('cancelled');
      expect(authResultOf(12500010)).assertEqual('invalidated');
      expect(authResultOf(12500009)).assertEqual('failed');
      expect(assetReadResultOf(24000002)).assertEqual('invalidated');
      expect(assetReadResultOf(24000004)).assertEqual('invalidated');
      expect(assetReadResultOf(24000005)).assertEqual('failed');
      expect(biometricAlias('abc')).assertEqual('inkstead-encryption-key-abc');
    });
  });

  describe('BiometricScreens', () => {
    it('showsTheToggle', 0, () => {
      // No fingerprint or face, and off: no toggle.
      expect(biometricToggle(false, false, true).visible).assertFalse();
      // On but no longer enrolled: still there, to turn it off.
      expect(biometricToggle(false, true, false).visible).assertTrue();
      const unlocked = biometricToggle(true, false, true);
      expect(unlocked.enabled).assertTrue();
      expect(unlocked.footer).assertEqual('enrolment');
      // Locked and off: turning on needs the key.
      const locked = biometricToggle(true, false, false);
      expect(locked.enabled).assertFalse();
      expect(locked.footer).assertEqual('unlockFirst');
      // Locked and on: it can still be turned off.
      const lockedOn = biometricToggle(true, true, false);
      expect(lockedOn.enabled).assertTrue();
      expect(lockedOn.on).assertTrue();
      expect(lockedOn.footer).assertEqual('enrolment');
    });

    it('asksOnceOnTheLockScreen', 0, () => {
      const off = new BiometricLockState(false);
      expect(off.button).assertFalse();
      expect(off.autoAsk()).assertFalse();
      const on = new BiometricLockState(true);
      expect(on.autoAsk()).assertTrue();
      expect(on.autoAsk()).assertFalse();
      // Cancel leaves the password field and the button.
      expect(on.apply('cancelled')).assertFalse();
      expect(on.button).assertTrue();
      expect(on.notice).assertFalse();
      expect(on.apply('unlocked')).assertTrue();
    });

    it('explainsAnInvalidatedKey', 0, () => {
      const on = new BiometricLockState(true);
      expect(on.apply('invalidated')).assertFalse();
      expect(on.button).assertFalse();
      expect(on.notice).assertTrue();
      const gone = new BiometricLockState(true);
      gone.apply('off');
      expect(gone.button).assertFalse();
      expect(gone.notice).assertFalse();
    });
  });
}
