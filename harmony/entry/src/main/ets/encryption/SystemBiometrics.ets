// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { asset } from '@kit.AssetStoreKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { userAuth } from '@kit.UserAuthenticationKit';
import { util } from '@kit.ArkTS';
import {
  assetReadResultOf,
  authResultOf,
  BiometricFlagStore,
  BiometricKeyStore,
  BiometricResult,
  BiometricSecret
} from './BiometricUnlock';

// The system side of unlocking with a fingerprint or face: User Authentication Kit (fingerprint
// or face at ATL3) and an Asset Store item with AUTH_TYPE ANY, readable after the first unlock,
// only with a lock screen password set, on this device only. Reading goes preQuery (challenge),
// the system prompt (auth token for that challenge), query, postQuery.
// Needs ohos.permission.ACCESS_BIOMETRIC.

const TYPES: userAuth.UserAuthType[] = [userAuth.UserAuthType.FINGERPRINT, userAuth.UserAuthType.FACE];

function bytes(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function text(data: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(data);
}

function codeOf(e: Object): number {
  const code = (e as BusinessError).code;
  return typeof code === 'number' ? code : -1;
}

function randomChallenge(): Uint8Array {
  try {
    return cryptoFramework.createRandom().generateRandomSync(32).data;
  } catch (e) {
    const data = new Uint8Array(32);
    for (let i = 0; i < data.length; i++) {
      data[i] = Math.floor(Math.random() * 256);
    }
    return data;
  }
}

class AuthCallback implements userAuth.IAuthCallback {
  private done: (result: userAuth.UserAuthResult) => void;

  constructor(done: (result: userAuth.UserAuthResult) => void) {
    this.done = done;
  }

  onResult(result: userAuth.UserAuthResult): void {
    this.done(result);
  }
}

class AuthOutcome {
  result: BiometricResult;
  token: Uint8Array;

  constructor(result: BiometricResult, token: Uint8Array = new Uint8Array(0)) {
    this.result = result;
    this.token = token;
  }
}

/** The system prompt for a fingerprint or face (ATL3); resolves with the auth token on success. */
function authenticate(challenge: Uint8Array, types: userAuth.UserAuthType[], title: string): Promise<AuthOutcome> {
  return new Promise<AuthOutcome>((resolve: (o: AuthOutcome) => void) => {
    if (types.length === 0) {
      resolve(new AuthOutcome('invalidated'));
      return;
    }
    try {
      const authParam: userAuth.AuthParam = {
        challenge: challenge,
        authType: types,
        authTrustLevel: userAuth.AuthTrustLevel.ATL3
      };
      const widgetParam: userAuth.WidgetParam = { title: title };
      const instance = userAuth.getUserAuthInstance(authParam, widgetParam);
      instance.on('result', new AuthCallback((r: userAuth.UserAuthResult) => {
        try {
          instance.off('result');
        } catch (e) {
          // Already off.
        }
        const result = authResultOf(r.result);
        if (result === 'ok' && r.token !== undefined) {
          resolve(new AuthOutcome('ok', r.token));
        } else {
          resolve(new AuthOutcome(result === 'ok' ? 'failed' : result));
        }
      }));
      instance.start();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'biometrics: prompt failed: %{public}d', codeOf(e));
      resolve(new AuthOutcome(authResultOf(codeOf(e))));
    }
  });
}

export class SystemKeyStore implements BiometricKeyStore {
  available(): boolean {
    return this.types().length > 0;
  }

  enrolment(): string {
    const parts: string[] = [];
    for (const type of TYPES) {
      try {
        const state = userAuth.getEnrolledState(type);
        parts.push(`${type}:${state.credentialDigest}:${state.credentialCount}`);
      } catch (e) {
        if (codeOf(e) !== userAuth.UserAuthResultCode.NOT_ENROLLED) {
          // The system can't tell; never call that a change.
          return '';
        }
        parts.push(`${type}:none`);
      }
    }
    return parts.join('|');
  }

  async save(alias: string, key: string, reason: string): Promise<BiometricResult> {
    const auth = await authenticate(randomChallenge(), this.types(), reason);
    if (auth.result !== 'ok') {
      return auth.result === 'invalidated' ? 'failed' : auth.result;
    }
    try {
      const attrs: asset.AssetMap = new Map();
      attrs.set(asset.Tag.ALIAS, bytes(alias));
      attrs.set(asset.Tag.SECRET, bytes(key));
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attrs.set(asset.Tag.REQUIRE_PASSWORD_SET, true);
      attrs.set(asset.Tag.AUTH_TYPE, asset.AuthType.ANY);
      attrs.set(asset.Tag.SYNC_TYPE, asset.SyncType.THIS_DEVICE);
      attrs.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      await asset.add(attrs);
      return 'ok';
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'biometrics: saving the key failed: %{public}d', codeOf(e));
      return 'failed';
    }
  }

  async read(alias: string, reason: string): Promise<BiometricSecret> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, bytes(alias));
    let challenge: Uint8Array = new Uint8Array(0);
    try {
      challenge = await asset.preQuery(query);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'biometrics: preQuery failed: %{public}d', codeOf(e));
      return new BiometricSecret(assetReadResultOf(codeOf(e)));
    }
    try {
      const auth = await authenticate(challenge, this.types(), reason);
      if (auth.result !== 'ok') {
        return new BiometricSecret(auth.result);
      }
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      query.set(asset.Tag.AUTH_CHALLENGE, challenge);
      query.set(asset.Tag.AUTH_TOKEN, auth.token);
      const found: asset.AssetMap[] = await asset.query(query);
      const secret = found.length > 0 ? found[0].get(asset.Tag.SECRET) as Uint8Array : undefined;
      if (secret === undefined) {
        return new BiometricSecret('invalidated');
      }
      return new BiometricSecret('ok', text(secret));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'biometrics: query failed: %{public}d', codeOf(e));
      return new BiometricSecret(assetReadResultOf(codeOf(e)));
    } finally {
      try {
        const handle: asset.AssetMap = new Map();
        handle.set(asset.Tag.AUTH_CHALLENGE, challenge);
        await asset.postQuery(handle);
      } catch (e) {
        // The challenge runs out by itself.
      }
    }
  }

  remove(alias: string): void {
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, bytes(alias));
      asset.removeSync(query);
    } catch (e) {
      // Nothing to remove.
    }
  }

  /** Fingerprint and face, where enrolled and strong enough (ATL3). */
  private types(): userAuth.UserAuthType[] {
    return TYPES.filter((type: userAuth.UserAuthType) => {
      try {
        userAuth.getAvailableStatus(type, userAuth.AuthTrustLevel.ATL3);
        return true;
      } catch (e) {
        return false;
      }
    });
  }
}

/** The "on" flags in the app's preferences ('biometrics'), per library id. Stays on this device. */
export class SystemFlagStore implements BiometricFlagStore {
  private store: preferences.Preferences | undefined = undefined;

  constructor(context: common.Context) {
    try {
      this.store = preferences.getPreferencesSync(context, { name: 'biometrics' });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'biometrics: preferences unavailable: %{public}d', codeOf(e));
    }
  }

  enrolmentOf(libraryId: string): string | null {
    const store = this.store;
    if (store === undefined) {
      return null;
    }
    try {
      const key = SystemFlagStore.keyOf(libraryId);
      return store.hasSync(key) ? store.getSync(key, '') as string : null;
    } catch (e) {
      return null;
    }
  }

  setOn(libraryId: string, enrolment: string): void {
    this.write(libraryId, enrolment);
  }

  setOff(libraryId: string): void {
    this.write(libraryId, null);
  }

  private write(libraryId: string, enrolment: string | null): void {
    const store = this.store;
    if (store === undefined) {
      return;
    }
    try {
      const key = SystemFlagStore.keyOf(libraryId);
      if (enrolment === null) {
        store.deleteSync(key);
      } else {
        store.putSync(key, enrolment);
      }
      store.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'biometrics: preferences write failed: %{public}d', codeOf(e));
    }
  }

  private static keyOf(libraryId: string): string {
    return `on.${libraryId}`;
  }
}
