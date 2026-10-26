// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { connection } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DeviceInfo, Handoff, InkLibrary, LibraryChange, PairingRequest } from 'libinkstead_ohos.so';
import { AppSettings, SettingsRemote } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { DeviceSettings } from '../common/DeviceSettings';
import { appLibrary, errorText, librarySyncs } from './CoreBridge';
import {
  ChangeView,
  changeFrom,
  friendlyDeviceName,
  HANDOFF_VERSION_KEY,
  normDevice,
  normHandoff,
  normPairingRequest,
  PLATFORM,
  SETTINGS_VERSION_KEY,
  SYNC_VERSION_KEY,
  SyncView
} from './SyncModel';

/** Lists reload at most this often while content streams in from another device. */
const TREE_DEBOUNCE_MS = 150;

/** Listener for document changes from other devices; receives the changed path. */
export type DocumentListener = (path: string) => void;

class Listener {
  id: number;
  fn: DocumentListener;

  constructor(id: number, fn: DocumentListener) {
    this.id = id;
    this.fn = fn;
  }
}

function bump(key: string): void {
  AppStorage.setOrCreate<number>(key, (AppStorage.get<number>(key) ?? 0) + 1);
}

/** Synced settings through the library (SYN-10). */
class LibrarySettings implements SettingsRemote {
  private lib: InkLibrary;

  constructor(lib: InkLibrary) {
    this.lib = lib;
  }

  get(key: string): string | undefined {
    const v = this.lib.setting(key);
    return v === undefined || v === null ? undefined : v;
  }

  set(key: string, value: string): void {
    this.lib.setSetting(key, value);
  }
}

/**
 * The app side of sync: installs the core's observer and turns changes into what the screens
 * watch (list reloads, status, settings, handoff, open documents), feeds the network state and
 * the app lifecycle to the core, and keeps the synced settings in step with AppSettings.
 * Every core call is caught: a sync failure never takes a screen down.
 */
export class SyncCenter {
  private static lib: InkLibrary | undefined = undefined;
  private static view: SyncView = new SyncView();
  private static listeners: Listener[] = [];
  private static nextListener: number = 1;
  private static treeTimer: number = -1;
  private static net: connection.NetConnection | undefined = undefined;

  /** Starts sync for the app's library. Safe to call more than once. */
  static start(context: common.Context): void {
    const lib = appLibrary(context);
    if (SyncCenter.lib === lib) {
      return;
    }
    SyncCenter.attach(lib);
    SyncCenter.watchNetwork();
  }

  /** Call after the app's library was replaced (join, recover). */
  static restart(context: common.Context): void {
    SyncCenter.lib = undefined;
    SyncCenter.start(context);
    bumpLibrary();
  }

  /** The library has the sync API (a native core from M2b on, or the stub). */
  static available(): boolean {
    return SyncCenter.lib !== undefined && librarySyncs(SyncCenter.lib);
  }

  static status(): SyncView {
    return SyncCenter.view;
  }

  /** Reads the status from the core and tells the screens. */
  static refreshStatus(): SyncView {
    const lib = SyncCenter.lib;
    if (lib === undefined || !librarySyncs(lib)) {
      SyncCenter.view = SyncView.unavailable();
    } else {
      try {
        SyncCenter.view = SyncView.from(lib.syncStatus());
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'sync: status failed: %{public}s', errorText(e));
      }
    }
    bump(SYNC_VERSION_KEY);
    return SyncCenter.view;
  }

  // Calls the screens make. Each returns normally or throws the core's error for the screen to show.

  static library(): InkLibrary | undefined {
    return SyncCenter.lib;
  }

  static enable(serverUrl: string, deviceName: string): SyncView {
    const lib = SyncCenter.required();
    SyncCenter.view = SyncView.from(lib.enableSync(serverUrl, deviceName, PLATFORM));
    bump(SYNC_VERSION_KEY);
    SyncCenter.pushSettings();
    return SyncCenter.view;
  }

  static disable(): void {
    SyncCenter.required().disableSync();
    SyncCenter.refreshStatus();
  }

  static devices(): DeviceInfo[] {
    const lib = SyncCenter.lib;
    if (lib === undefined || !librarySyncs(lib) || !SyncCenter.view.isOn()) {
      return [];
    }
    try {
      return lib.devices().map((d: DeviceInfo) => normDevice(d));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: devices failed: %{public}s', errorText(e));
      return [];
    }
  }

  /** The new device waiting to be added after an offer (SYN-06 step 7), if one answered. */
  static pairingRequest(): PairingRequest | undefined {
    const lib = SyncCenter.lib;
    if (lib === undefined || !librarySyncs(lib) || typeof lib.pairingRequest !== 'function') {
      return undefined;
    }
    try {
      return normPairingRequest(lib.pairingRequest());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: pairingRequest failed: %{public}s', errorText(e));
      return undefined;
    }
  }

  /** Adds the waiting device, or turns it away. */
  static answerPairing(accept: boolean): void {
    SyncCenter.required().answerPairing(accept);
    SyncCenter.refreshStatus();
  }

  static revoke(id: string): void {
    SyncCenter.required().revokeDevice(id);
    SyncCenter.refreshStatus();
  }

  static syncNow(): void {
    const lib = SyncCenter.lib;
    if (lib !== undefined && librarySyncs(lib)) {
      try {
        lib.syncNow();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'sync: syncNow failed: %{public}s', errorText(e));
      }
    }
    SyncCenter.refreshStatus();
  }

  // Positions and handoff (SYN-11)

  static setPosition(path: string, pageId: string | undefined): void {
    const lib = SyncCenter.lib;
    if (lib === undefined || !librarySyncs(lib) || path.length === 0) {
      return;
    }
    try {
      lib.setPosition(path, pageId === undefined || pageId.length === 0 ? null : pageId);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: setPosition failed: %{public}s', errorText(e));
    }
  }

  static handoff(): Handoff | undefined {
    const lib = SyncCenter.lib;
    if (lib === undefined || !librarySyncs(lib)) {
      return undefined;
    }
    try {
      return normHandoff(lib.handoff());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: handoff failed: %{public}s', errorText(e));
      return undefined;
    }
  }

  // Open documents subscribe to changes from other devices.

  static addDocumentListener(fn: DocumentListener): number {
    const id = SyncCenter.nextListener++;
    SyncCenter.listeners.push(new Listener(id, fn));
    return id;
  }

  static removeDocumentListener(id: number): void {
    SyncCenter.listeners = SyncCenter.listeners.filter((l: Listener) => l.id !== id);
  }

  // Lifecycle, from EntryAbility

  static onBackground(): void {
    const lib = SyncCenter.lib;
    if (lib !== undefined && librarySyncs(lib)) {
      try {
        lib.pause();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'sync: pause failed: %{public}s', errorText(e));
      }
    }
  }

  static onForeground(): void {
    const lib = SyncCenter.lib;
    if (lib !== undefined && librarySyncs(lib)) {
      try {
        lib.resume();
        lib.setOnline(SyncCenter.hasNetwork());
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'sync: resume failed: %{public}s', errorText(e));
      }
      SyncCenter.refreshStatus();
      bump(HANDOFF_VERSION_KEY);
    }
  }

  /** The device's name as people know it, for "Turn on sync" and joining. */
  static deviceName(): string {
    try {
      return friendlyDeviceName(deviceInfo.marketName, deviceInfo.brand, deviceInfo.productModel);
    } catch (e) {
      return friendlyDeviceName(undefined, undefined, undefined);
    }
  }

  // Internals

  private static required(): InkLibrary {
    const lib = SyncCenter.lib;
    if (lib === undefined || !librarySyncs(lib)) {
      throw new Error('This build of the core has no sync.');
    }
    return lib;
  }

  private static attach(lib: InkLibrary): void {
    SyncCenter.lib = lib;
    if (!librarySyncs(lib)) {
      AppSettings.setRemote(undefined);
      SyncCenter.refreshStatus();
      return;
    }
    try {
      lib.setObserver((first: LibraryChange | null | undefined, second?: LibraryChange) => {
        // Only the library that is current may reach the screens.
        if (SyncCenter.lib === lib) {
          SyncCenter.dispatch(changeFrom(first, second));
        }
      });
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'sync: setObserver failed: %{public}s', errorText(e));
    }
    try {
      lib.setOnline(SyncCenter.hasNetwork());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: setOnline failed: %{public}s', errorText(e));
    }
    AppSettings.setRemote(new LibrarySettings(lib));
    SyncCenter.refreshStatus();
    if (SyncCenter.view.isOn()) {
      SyncCenter.pullSettings();
    }
  }

  private static dispatch(change: ChangeView | undefined): void {
    if (change === undefined) {
      return;
    }
    switch (change.kind) {
      case 'tree':
        SyncCenter.scheduleTreeReload();
        break;
      case 'document':
        for (const l of SyncCenter.listeners.slice()) {
          try {
            l.fn(change.path);
          } catch (e) {
            hilog.error(0x0000, 'Inkstead', 'sync: document listener failed: %{public}s', errorText(e));
          }
        }
        // Names, sizes and dates in the lists may have changed too.
        SyncCenter.scheduleTreeReload();
        break;
      case 'status':
        SyncCenter.refreshStatus();
        break;
      case 'settings':
        SyncCenter.pullSettings();
        break;
      case 'handoff':
        bump(HANDOFF_VERSION_KEY);
        break;
      default:
        break;
    }
  }

  private static scheduleTreeReload(): void {
    if (SyncCenter.treeTimer >= 0) {
      return;
    }
    SyncCenter.treeTimer = setTimeout(() => {
      SyncCenter.treeTimer = -1;
      bumpLibrary();
    }, TREE_DEBOUNCE_MS);
  }

  /** Settings changed on another device: apply them here, and let editors reload pen presets. */
  private static pullSettings(): void {
    AppSettings.applyRemote();
    bump(SETTINGS_VERSION_KEY);
  }

  /** The first device to sync brings its local settings along. */
  private static pushSettings(): void {
    AppSettings.pushAll();
  }

  private static hasNetwork(): boolean {
    try {
      return connection.hasDefaultNetSync();
    } catch (e) {
      // Without the answer, assume online: the core finds out soon enough.
      return true;
    }
  }

  private static setOnline(online: boolean): void {
    const lib = SyncCenter.lib;
    if (lib === undefined || !librarySyncs(lib)) {
      return;
    }
    try {
      lib.setOnline(online);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: setOnline failed: %{public}s', errorText(e));
    }
  }

  /** Network monitor (needs ohos.permission.GET_NETWORK_INFO). */
  private static watchNetwork(): void {
    if (SyncCenter.net !== undefined) {
      return;
    }
    try {
      const net = connection.createNetConnection();
      net.on('netAvailable', (handle: connection.NetHandle) => {
        SyncCenter.setOnline(true);
      });
      net.on('netLost', (handle: connection.NetHandle) => {
        // Another network may still be up (Wi-Fi lost, mobile data still there).
        SyncCenter.setOnline(SyncCenter.hasNetwork());
      });
      net.on('netUnavailable', () => {
        SyncCenter.setOnline(false);
      });
      net.register((err: BusinessError) => {
        if (err !== undefined && err !== null && err.code !== 0) {
          hilog.warn(0x0000, 'Inkstead', 'sync: network monitor failed: %{public}d', err.code);
        }
      });
      SyncCenter.net = net;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: network monitor unavailable: %{public}s', errorText(e));
    }
  }
}

/** Plain text about the sync state for "Copy diagnostics": no names, paths, keys or content. */
export function diagnosticsText(v: SyncView, devices: DeviceInfo[], coreVersion: string, appVersion: string): string {
  const lines: string[] = [
    `Inkstead ${appVersion} on HarmonyOS, core ${coreVersion}`,
    `state: ${v.state}`,
    `server: ${v.server.length > 0 ? v.server : '-'}`,
    `pending: ${v.pending}`,
    `last synced: ${v.lastSyncedMs > 0 ? new Date(v.lastSyncedMs).toISOString() : 'never'}`,
    `devices: ${v.deviceCount}`,
    `message: ${v.message.length > 0 ? v.message : '-'}`,
    `time: ${new Date().toISOString()}`
  ];
  for (const d of devices) {
    lines.push(`device ${d.id.substring(0, 8)} ${d.platform}${d.thisDevice ? ' (this)' : ''} last seen ` +
      `${d.lastSeenMs > 0 ? new Date(d.lastSeenMs).toISOString() : '-'}`);
  }
  return lines.join('\n');
}

/** Remembers that the person closed the handoff bar for this position. */
export function dismissHandoff(h: Handoff): void {
  DeviceSettings.setHandoffDismissedAt(h.atMs);
}
