// SPDX-License-Identifier: GPL-3.0-or-later

import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { CloudAuthRequest, CloudProvider } from 'libinkstead_ohos.so';
import { BuildConfig } from '../common/BuildConfig';
import {
  cloudAuthForJoin,
  errorText,
  isInsecureTransport,
  PendingJoin,
  startInkJoinFromCloud,
  startInkJoinFromWebdav
} from './CoreBridge';
import { CLOUD_AUTH_VERSION_KEY, CloudOption, isOAuthRedirect, queryParam, redirectUriFor } from './LanModel';
import { SyncCenter } from './SyncCenter';
import { PLATFORM } from './SyncModel';

function bump(): void {
  AppStorage.setOrCreate<number>(CLOUD_AUTH_VERSION_KEY, (AppStorage.get<number>(CLOUD_AUTH_VERSION_KEY) ?? 0) + 1);
}

/**
 * Signing in to OneDrive, Dropbox or Google Drive (SYN-29), and turning on folder sync over
 * WebDAV or Nextcloud (SYN-19), which shares the phases below without the browser step. The core builds the URL (OAuth 2 with PKCE)
 * and later exchanges the code and refreshes tokens itself; the app only opens the system
 * browser and passes the redirect back. The redirect URI (BuildConfig.OAUTH_REDIRECT_URI) is
 * routed to EntryAbility by module.json5, which calls handleUri.
 *
 * Two modes: 'connect' adds the cloud to this library (and turns sync on when it was off);
 * 'join' starts bringing a library from the cloud folder to a new device: once the join request
 * is in the folder the phase is 'joining', and the join screen takes the join (takeJoin) to show
 * its code until the other device adds this one. Screens watch CLOUD_AUTH_VERSION_KEY and read
 * phase: 'idle', 'browser' (waiting for the sign-in), 'finishing', 'joining', 'done' or 'failed'
 * (see error).
 */
export class CloudAuth {
  static phase: string = 'idle';
  static mode: string = 'connect';
  static provider: CloudProvider = 'dropbox';
  /** Error text when phase is 'failed'. */
  static error: string = '';
  /** In 'failed' after a WebDAV setup or join: the core refused a plain http:// address (#877); "Edit address". */
  static needsHttps: boolean = false;
  /** In 'done' after 'connect': sync was off before, so the recovery code is new. */
  static turnedSyncOn: boolean = false;
  private static state: string = '';
  private static clientId: string = '';
  private static deviceName: string = '';
  /** In 'joining': the join the join screen has not taken yet. */
  private static joining: PendingJoin | undefined = undefined;

  /** Adds the cloud to the app's library. Throws when the sign-in cannot start. */
  static connect(context: common.UIAbilityContext, option: CloudOption): void {
    const request = SyncCenter.cloudAuthStart(option.provider, option.clientId, CloudAuth.redirectFor(option));
    CloudAuth.begin(context, 'connect', option, request, '');
  }

  /** Signs in on a new device to join the library in that cloud. Throws when it cannot start. */
  static join(context: common.UIAbilityContext, option: CloudOption, deviceName: string): void {
    const request = cloudAuthForJoin(option.provider, option.clientId, CloudAuth.redirectFor(option));
    CloudAuth.begin(context, 'join', option, request, deviceName);
  }

  /**
   * Folder sync over WebDAV or Nextcloud (SYN-19) once the person signed in (the app password
   * from Login Flow v2, or typed): no browser step, straight to 'finishing'.
   */
  static connectWebdav(url: string, user: string, password: string): void {
    CloudAuth.startWebdav('connect', '');
    const wasOn = SyncCenter.status().isOn();
    SyncCenter.enableWebdavSync(url, user, password).then(() => {
      CloudAuth.turnedSyncOn = !wasOn;
      CloudAuth.phase = 'done';
      bump();
    }).catch((e: Error) => {
      CloudAuth.needsHttps = isInsecureTransport(e);
      CloudAuth.fail(errorText(e));
    });
  }

  /** On a new device: joins the library that syncs through this WebDAV folder. */
  static joinWebdav(context: common.Context, url: string, user: string, password: string,
    deviceName: string): void {
    CloudAuth.startWebdav('join', deviceName);
    startInkJoinFromWebdav(context, url, user, password, deviceName, PLATFORM).then((pending: PendingJoin) => {
      CloudAuth.joining = pending;
      CloudAuth.phase = 'joining';
      bump();
    }).catch((e: Error) => {
      CloudAuth.needsHttps = isInsecureTransport(e);
      CloudAuth.fail(errorText(e));
    });
  }

  private static startWebdav(mode: string, deviceName: string): void {
    CloudAuth.mode = mode;
    CloudAuth.provider = 'webdav';
    CloudAuth.clientId = '';
    CloudAuth.deviceName = deviceName;
    CloudAuth.state = '';
    CloudAuth.error = '';
    CloudAuth.needsHttps = false;
    CloudAuth.turnedSyncOn = false;
    CloudAuth.phase = 'finishing';
    bump();
  }

  /** The redirect registered for this provider's OAuth app. */
  private static redirectFor(option: CloudOption): string {
    return redirectUriFor(option.provider, BuildConfig.OAUTH_REDIRECT_URI, BuildConfig.MICROSOFT_REDIRECT_URI);
  }

  /** The person gave up waiting for the browser. */
  static cancel(): void {
    if (CloudAuth.phase === 'browser') {
      CloudAuth.state = '';
      CloudAuth.phase = 'idle';
      bump();
    }
  }

  /** A screen showed the result; back to idle. */
  static acknowledge(): void {
    if (CloudAuth.phase === 'done' || CloudAuth.phase === 'failed') {
      CloudAuth.phase = 'idle';
      CloudAuth.error = '';
      CloudAuth.needsHttps = false;
      bump();
    }
  }

  /** WebDAV `mode` ('connect' or 'join') failed on a plain http:// address (#877): the form offers "Edit address". */
  static webdavNeedsHttps(mode: string): boolean {
    return CloudAuth.provider === 'webdav' && CloudAuth.mode === mode && CloudAuth.phase === 'failed' &&
      CloudAuth.needsHttps;
  }

  /** Takes the join started after a 'join' sign-in; the caller shows its code and finishes it. */
  static takeJoin(): PendingJoin | undefined {
    const pending = CloudAuth.joining;
    CloudAuth.joining = undefined;
    if (CloudAuth.phase === 'joining') {
      CloudAuth.phase = 'idle';
      bump();
    }
    return pending;
  }

  static busy(): boolean {
    return CloudAuth.phase === 'browser' || CloudAuth.phase === 'finishing';
  }

  /**
   * Called with the URI that opened the app. Returns true when it was the OAuth redirect (and
   * then takes care of it), false for anything else.
   */
  static handleUri(context: common.Context, uri: string | undefined): boolean {
    if (uri === undefined || !(isOAuthRedirect(uri, BuildConfig.OAUTH_REDIRECT_URI) ||
      isOAuthRedirect(uri, BuildConfig.MICROSOFT_REDIRECT_URI))) {
      return false;
    }
    if (CloudAuth.phase !== 'browser') {
      // A late or repeated redirect: the core no longer has the verifier for it.
      hilog.info(0x0000, 'Inkstead', 'cloud: redirect without a pending sign-in');
      return true;
    }
    const denied = queryParam(uri, 'error');
    if (denied.length > 0) {
      CloudAuth.fail(denied);
      return true;
    }
    const state = queryParam(uri, 'state');
    if (state.length > 0 && CloudAuth.state.length > 0 && state !== CloudAuth.state) {
      CloudAuth.fail('the sign-in does not match');
      return true;
    }
    CloudAuth.state = '';
    CloudAuth.phase = 'finishing';
    bump();
    if (CloudAuth.mode === 'join') {
      CloudAuth.finishJoin(context, uri);
    } else {
      CloudAuth.finishConnect(uri);
    }
    return true;
  }

  // Internals

  private static begin(context: common.UIAbilityContext, mode: string, option: CloudOption,
    request: CloudAuthRequest, deviceName: string): void {
    CloudAuth.mode = mode;
    CloudAuth.provider = option.provider;
    CloudAuth.clientId = option.clientId;
    CloudAuth.deviceName = deviceName;
    CloudAuth.state = request.state;
    CloudAuth.error = '';
    CloudAuth.turnedSyncOn = false;
    CloudAuth.phase = 'browser';
    bump();
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: request.url
    };
    context.startAbility(want).catch((err: BusinessError) => {
      hilog.error(0x0000, 'Inkstead', 'cloud: opening the browser failed: %{public}d', err.code);
      CloudAuth.fail(`the browser did not open (${err.code})`);
    });
  }

  private static finishConnect(redirectUrl: string): void {
    const wasOn = SyncCenter.status().isOn();
    SyncCenter.cloudAuthFinish(redirectUrl).then(() => {
      CloudAuth.turnedSyncOn = !wasOn;
      CloudAuth.phase = 'done';
      bump();
    }).catch((e: Error) => {
      CloudAuth.fail(errorText(e));
    });
  }

  private static finishJoin(context: common.Context, redirectUrl: string): void {
    startInkJoinFromCloud(context, CloudAuth.provider, CloudAuth.clientId, redirectUrl, CloudAuth.deviceName,
      PLATFORM).then((pending: PendingJoin) => {
      CloudAuth.joining = pending;
      CloudAuth.phase = 'joining';
      bump();
    }).catch((e: Error) => {
      CloudAuth.fail(errorText(e));
    });
  }

  private static fail(message: string): void {
    hilog.error(0x0000, 'Inkstead', 'cloud: sign-in failed: %{public}s', message);
    CloudAuth.state = '';
    CloudAuth.error = message;
    CloudAuth.phase = 'failed';
    bump();
  }
}
