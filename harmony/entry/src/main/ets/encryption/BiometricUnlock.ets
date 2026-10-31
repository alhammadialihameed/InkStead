// SPDX-License-Identifier: GPL-3.0-or-later

import { encryptionErrorKind } from './EncryptionModel';

// Unlocking encrypted notes with a fingerprint or face (M8, SYN-23), the part that can be tested:
// what the stores answer and what that means for the toggle in Settings and for the lock screen.
// The key is the core's encryptionKey(), kept per library in the Asset Store behind user
// authentication (see SystemBiometrics); a device-local flag per library says it is on, and keeps
// what was enrolled when it was turned on, so a new fingerprint or face is noticed.

/** The Asset Store alias of a library's key. */
export function biometricAlias(libraryId: string): string {
  return `inkstead-encryption-key-${libraryId}`;
}

/** What a store call ended in. 'invalidated': the key can't be read any more (new enrolment, gone). */
export type BiometricResult = 'ok' | 'cancelled' | 'invalidated' | 'failed';

export class BiometricSecret {
  result: BiometricResult;
  key: string;

  constructor(result: BiometricResult, key: string = '') {
    this.result = result;
    this.key = key;
  }
}

/** The key behind fingerprint or face. SystemBiometrics has the real one; tests use a fake. */
export interface BiometricKeyStore {
  /** A fingerprint or face that is strong enough (ATL3) is enrolled. */
  available(): boolean;
  /** What is enrolled now, as an opaque text; '' when the system can't tell. */
  enrolment(): string;
  /** Asks for the fingerprint or face, then keeps the key. */
  save(alias: string, key: string, reason: string): Promise<BiometricResult>;
  /** Asks for the fingerprint or face, then reads the key. */
  read(alias: string, reason: string): Promise<BiometricSecret>;
  remove(alias: string): void;
}

/** The device-local "on" flag per library, with the enrolment it was turned on with. */
export interface BiometricFlagStore {
  /** null when off. */
  enrolmentOf(libraryId: string): string | null;
  setOn(libraryId: string, enrolment: string): void;
  setOff(libraryId: string): void;
}

/** A new (or removed) fingerprint or face since the key was saved. Unknown on either side is no change. */
export function enrolmentChanged(saved: string, now: string): boolean {
  return saved.length > 0 && now.length > 0 && saved !== now;
}

// User Authentication Kit result codes (userAuth.UserAuthResultCode) and Asset Store error codes
// (asset.ErrorCode), as numbers so this file needs neither kit.
const AUTH_SUCCESS = 12500000;
const AUTH_CANCELED = 12500003;
const AUTH_TIMEOUT = 12500004;
const AUTH_NOT_ENROLLED = 12500010;
const AUTH_CANCELED_FROM_WIDGET = 12500011;
const ASSET_NOT_FOUND = 24000002;
const ASSET_ACCESS_DENIED = 24000004;
const ASSET_DATA_CORRUPTED = 24000007;
const ASSET_CRYPTO_ERROR = 24000009;

/** A userAuth result code. No fingerprint or face enrolled any more means the key is of no use. */
export function authResultOf(code: number): BiometricResult {
  switch (code) {
    case AUTH_SUCCESS:
      return 'ok';
    case AUTH_CANCELED:
    case AUTH_CANCELED_FROM_WIDGET:
    case AUTH_TIMEOUT:
      return 'cancelled';
    case AUTH_NOT_ENROLLED:
      return 'invalidated';
    default:
      return 'failed';
  }
}

/** An Asset Store error while reading the key: gone or no longer readable is 'invalidated'. */
export function assetReadResultOf(code: number): BiometricResult {
  switch (code) {
    case ASSET_NOT_FOUND:
    case ASSET_ACCESS_DENIED:
    case ASSET_DATA_CORRUPTED:
    case ASSET_CRYPTO_ERROR:
      return 'invalidated';
    default:
      return 'failed';
  }
}

/** How an unlock with the fingerprint or face went. 'off': not turned on for this library. */
export type BiometricUnlockResult = 'unlocked' | 'cancelled' | 'invalidated' | 'failed' | 'off';

/** Turning on, turning off and unlocking, for the library with the given id. */
export class BiometricUnlock {
  private keys: BiometricKeyStore;
  private flags: BiometricFlagStore;

  constructor(keys: BiometricKeyStore, flags: BiometricFlagStore) {
    this.keys = keys;
    this.flags = flags;
  }

  /** The device can do it (Settings shows the toggle). */
  offered(): boolean {
    try {
      return this.keys.available();
    } catch (e) {
      return false;
    }
  }

  isOn(libraryId: string): boolean {
    return libraryId.length > 0 && this.flags.enrolmentOf(libraryId) !== null;
  }

  /** Keeps `key` (encryptionKey(), so only while unlocked) once the fingerprint or face is given. */
  async turnOn(libraryId: string, key: string, reason: string): Promise<BiometricResult> {
    if (libraryId.length === 0 || key.length === 0) {
      return 'failed';
    }
    const alias = biometricAlias(libraryId);
    this.keys.remove(alias);
    const result = await this.keys.save(alias, key, reason);
    if (result === 'ok') {
      this.flags.setOn(libraryId, this.enrolmentNow());
    } else {
      this.keys.remove(alias);
    }
    return result;
  }

  /** Deletes the key and the flag. */
  turnOff(libraryId: string): void {
    if (libraryId.length === 0) {
      return;
    }
    this.keys.remove(biometricAlias(libraryId));
    this.flags.setOff(libraryId);
  }

  /**
   * Reads the key with the fingerprint or face and hands it to `withKey` (the core's
   * unlockEncryptionWithKey). A key that can't be read any more, or that the core no longer takes
   * (`wrong password`), is deleted with the flag: the password is needed again.
   */
  async unlock(libraryId: string, reason: string,
    withKey: (key: string) => Promise<void>): Promise<BiometricUnlockResult> {
    const saved = libraryId.length > 0 ? this.flags.enrolmentOf(libraryId) : null;
    if (saved === null) {
      return 'off';
    }
    if (enrolmentChanged(saved, this.enrolmentNow())) {
      this.turnOff(libraryId);
      return 'invalidated';
    }
    const secret = await this.keys.read(biometricAlias(libraryId), reason);
    if (secret.result === 'invalidated' || (secret.result === 'ok' && secret.key.length === 0)) {
      this.turnOff(libraryId);
      return 'invalidated';
    }
    if (secret.result !== 'ok') {
      return secret.result === 'cancelled' ? 'cancelled' : 'failed';
    }
    try {
      await withKey(secret.key);
      return 'unlocked';
    } catch (e) {
      const message = e instanceof Error ? e.message : `${e}`;
      if (encryptionErrorKind(message) === 'wrongPassword') {
        this.turnOff(libraryId);
        return 'invalidated';
      }
      return 'failed';
    }
  }

  private enrolmentNow(): string {
    try {
      return this.keys.enrolment();
    } catch (e) {
      return '';
    }
  }
}

/** The footer under the toggle in Settings. */
export type BiometricFooter = 'enrolment' | 'unlockFirst';

/** The toggle "Unlock with fingerprint or face" in Settings › Encrypted notes. */
export class BiometricToggle {
  /** Shown when the device can do it, or when it is on (so it can be turned off). */
  visible: boolean = false;
  on: boolean = false;
  /** Turning on needs the key, so the library unlocked; turning off always works. */
  enabled: boolean = false;
  footer: BiometricFooter = 'enrolment';
}

export function biometricToggle(offered: boolean, on: boolean, unlocked: boolean): BiometricToggle {
  const t = new BiometricToggle();
  t.visible = offered || on;
  t.on = on;
  t.enabled = on || unlocked;
  t.footer = !on && !unlocked ? 'unlockFirst' : 'enrolment';
  return t;
}

/**
 * The fingerprint or face part of the unlock screen: asks once by itself when the screen opens,
 * shows the "Use fingerprint or face" button while it is on, and the notice once it stopped working.
 */
export class BiometricLockState {
  button: boolean;
  notice: boolean = false;
  busy: boolean = false;
  private asked: boolean = false;

  constructor(on: boolean) {
    this.button = on;
  }

  /** True only the first time, and only when it is on. */
  autoAsk(): boolean {
    if (!this.button || this.asked) {
      return false;
    }
    this.asked = true;
    return true;
  }

  /** True when the screen is done (unlocked). Cancel or a failure just leaves the password field. */
  apply(result: BiometricUnlockResult): boolean {
    this.busy = false;
    switch (result) {
      case 'unlocked':
        return true;
      case 'invalidated':
        this.button = false;
        this.notice = true;
        return false;
      case 'off':
        this.button = false;
        return false;
      default:
        return false;
    }
  }
}
