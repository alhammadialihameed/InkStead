// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { connection } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  CloudAuthRequest,
  CloudProvider,
  DeviceInfo,
  Handoff,
  InkLibrary,
  LanPeer,
  LibraryChange,
  PairingRequest,
  SyncStatus
} from 'libinkstead_ohos.so';
import { Announcer } from '../common/Accessibility';
import { AppSettings, SettingsRemote } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { DeviceSettings } from '../common/DeviceSettings';
import { appLibrary, errorText, libraryHasCloud, libraryHasLan, libraryHasWebdavSync, librarySyncs } from './CoreBridge';
import { serverLine } from '../backup/BackupModel';
import { MdnsLanAdapter } from './LanMdns';
import { normPeer } from './LanModel';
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
  statusKind,
  SYNC_VERSION_KEY,
  SyncView,
  withKeys
} from './SyncModel';
import { EncryptionCenter } from '../encryption/EncryptionCenter';
import { ENCRYPTION_SETTING } from '../encryption/EncryptionModel';
import { answerWhileUnlocked } from '../encryption/PairingAnswer';
import { MEMBERS_VERSION_KEY, PRESENCE_VERSION_KEY } from '../collab/CollabModel';
import { SafeMode } from '../crash/CrashModel';
import { WebDavAddress } from '../backup/WebDavAddress';

/** Lists reload at most this often while content streams in from another device. */
const TREE_DEBOUNCE_MS = 150;
/** Other people's cursors and pens redraw at most this often (the core sends up to 30 per second). */
const PRESENCE_DEBOUNCE_MS = 30;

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
  private static presenceTimer: number = -1;
  private static net: connection.NetConnection | undefined = undefined;
  private static lan: MdnsLanAdapter | undefined = undefined;
  private static context: common.Context | undefined = undefined;

  /** Sync is set up on this device (whatever the connection is doing). */
  static isOn(): boolean {
    return SyncCenter.view.isOn();
  }

  /** Starts sync for the app's library. Safe to call more than once. */
  static start(context: common.Context): void {
    const lib = appLibrary(context);
    SyncCenter.context = context.getApplicationContext();
    if (SyncCenter.lib === lib) {
      return;
    }
    SyncCenter.attach(lib);
    // M9: safe mode (PLT-14) keeps sync paused for this run.
    if (SafeMode.active) {
      SyncCenter.onBackground();
      return;
    }
    SyncCenter.attachLan(context, lib);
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
        SyncCenter.view = withKeys(SyncView.from(lib.syncStatus()), lib);
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'sync: status failed: %{public}s', errorText(e));
      }
    }
    bump(SYNC_VERSION_KEY);
    if (SyncCenter.context !== undefined) {
      // The screen reader hears going offline, a problem, and the way back (UI-20).
      Announcer.sync(SyncCenter.context, statusKind(SyncCenter.view), SyncCenter.view.message);
    }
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
  /** Add a device is open and answers pairingRequest() itself; else the app frame asks. */
  static addDeviceOpen: boolean = false;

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

  /**
   * Adds the waiting device, or turns it away. While Inkstead is locked it does neither, also when its screen opened
   * before the lock (UI-26): false, and the device still waits.
   */
  static answerPairing(accept: boolean, where: Object): boolean {
    const answered = answerWhileUnlocked(() => SyncCenter.required(), accept, where);
    if (answered) {
      SyncCenter.refreshStatus();
    }
    return answered;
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

  // LAN sync (SYN-09)

  /** The library can sync over the local network. */
  static hasLan(): boolean {
    return SyncCenter.lib !== undefined && libraryHasLan(SyncCenter.lib);
  }

  static lanPeers(): LanPeer[] {
    const lib = SyncCenter.lib;
    if (lib === undefined || !libraryHasLan(lib) || !SyncCenter.view.isOn()) {
      return [];
    }
    try {
      return lib.lanPeers().map((p: LanPeer) => normPeer(p));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sync: lanPeers failed: %{public}s', errorText(e));
      return [];
    }
  }

  static setLanEnabled(enabled: boolean): void {
    DeviceSettings.setLanEnabled(enabled);
    const lib = SyncCenter.lib;
    if (lib !== undefined && libraryHasLan(lib)) {
      lib.setLanEnabled(enabled);
    }
    SyncCenter.refreshStatus();
  }

  /** "Same Wi-Fi only": sync on without a server; devices find each other on the network. */
  static enableLanOnly(deviceName: string): SyncView {
    const lib = SyncCenter.required();
    if (!libraryHasLan(lib)) {
      throw new Error('This build of the core has no LAN sync.');
    }
    DeviceSettings.setLanEnabled(true);
    lib.setLanEnabled(true);
    SyncCenter.view = SyncView.from(lib.enableSync('', deviceName, PLATFORM));
    bump(SYNC_VERSION_KEY);
    SyncCenter.pushSettings();
    return SyncCenter.view;
  }

  // Your own cloud (SYN-29)

  /** The library can sync through OneDrive, Dropbox or Google Drive. */
  static hasCloud(): boolean {
    return SyncCenter.lib !== undefined && libraryHasCloud(SyncCenter.lib);
  }

  static cloudAuthStart(provider: CloudProvider, clientId: string, redirectUri: string): CloudAuthRequest {
    const lib = SyncCenter.required();
    if (!libraryHasCloud(lib)) {
      throw new Error('This build of the core cannot sync through a cloud.');
    }
    return lib.cloudAuthStart(provider, clientId, redirectUri);
  }

  /**
   * Exchanges the code; cloud sync starts. When sync was off it turns on under this device's name
   * and brings the settings along.
   */
  static async cloudAuthFinish(redirectUrl: string): Promise<SyncView> {
    const lib = SyncCenter.required();
    const wasOn = SyncCenter.view.isOn();
    const status: SyncStatus =
      await Promise.resolve<SyncStatus>(lib.cloudAuthFinish(redirectUrl, SyncCenter.deviceName(), PLATFORM));
    SyncCenter.view = SyncView.from(status);
    bump(SYNC_VERSION_KEY);
    if (!wasOn) {
      SyncCenter.pushSettings();
    }
    return SyncCenter.view;
  }

  /** Folder sync over WebDAV or Nextcloud (SYN-19) is in this build. */
  static hasWebdav(): boolean {
    return SyncCenter.lib !== undefined && libraryHasWebdavSync(SyncCenter.lib);
  }

  /**
   * Starts folder sync over WebDAV or Nextcloud, or signs in again with a new app password.
   * Turns sync on when it was off. The app password goes to the core, which keeps it with the
   * other providers' tokens.
   */
  static async enableWebdavSync(url: string, user: string, password: string): Promise<SyncView> {
    const lib = SyncCenter.required();
    if (!libraryHasWebdavSync(lib) || lib.enableWebdavSync === undefined) {
      throw new Error('This build of the core cannot sync through WebDAV.');
    }
    const wasOn = SyncCenter.view.isOn();
    const status: SyncStatus = await lib.enableWebdavSync(url.trim(), user.trim(), password,
      SyncCenter.deviceName(), PLATFORM);
    SyncCenter.view = SyncView.from(status);
    bump(SYNC_VERSION_KEY);
    if (!wasOn) {
      SyncCenter.pushSettings();
    }
    return SyncCenter.view;
  }

  /** The WebDAV folder sync goes through (address and user name), or undefined. */
  static webdavAccount(): WebDavAddress | undefined {
    const lib = SyncCenter.lib;
    if (lib === undefined || !libraryHasWebdavSync(lib) || lib.webdavSyncAccount === undefined) {
      return undefined;
    }
    try {
      const a = lib.webdavSyncAccount();
      return a === null ? undefined : new WebDavAddress(a.url, a.user);
    } catch (e) {
      return undefined;
    }
  }

  /** #877: WebDAV folder sync stopped on a plain http:// address outside the person's own network. */
  static webdavNeedsHttps(): boolean {
    const lib = SyncCenter.lib;
    if (lib === undefined || typeof lib.webdavNeedsHttps !== 'function') {
      return false;
    }
    try {
      return lib.webdavNeedsHttps();
    } catch (e) {
      return false;
    }
  }

  /** "cloud.example.org · ali" of the WebDAV folder sync goes through; '' when none. */
  static webdavLine(): string {
    const lib = SyncCenter.lib;
    if (lib === undefined || !libraryHasWebdavSync(lib) || lib.webdavSyncAccount === undefined) {
      return '';
    }
    try {
      const a = lib.webdavSyncAccount();
      return a === null ? '' : serverLine(a.url, a.user);
    } catch (e) {
      return '';
    }
  }

  static disableCloud(provider: CloudProvider): void {
    const lib = SyncCenter.required();
    if (libraryHasCloud(lib)) {
      lib.disableCloudSync(provider);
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
    if (lib !== undefined && librarySyncs(lib) && !SafeMode.active) {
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

  /** Gives the library the mDNS adapter and this device's LAN switch; the old adapter stops. */
  private static attachLan(context: common.Context, lib: InkLibrary): void {
    const old = SyncCenter.lan;
    if (old !== undefined) {
      old.shutdown();
      SyncCenter.lan = undefined;
    }
    if (!libraryHasLan(lib)) {
      return;
    }
    const adapter = new MdnsLanAdapter(context, {
      found: (serviceName: string, host: string, port: number, txt: Record<string, string>) => {
        if (SyncCenter.lib !== lib) {
          return;
        }
        try {
          lib.lanServiceFound(serviceName, host, port, txt);
        } catch (e) {
          hilog.warn(0x0000, 'Inkstead', 'sync: lanServiceFound failed: %{public}s', errorText(e));
        }
      },
      lost: (serviceName: string) => {
        if (SyncCenter.lib !== lib) {
          return;
        }
        try {
          lib.lanServiceLost(serviceName);
        } catch (e) {
          hilog.warn(0x0000, 'Inkstead', 'sync: lanServiceLost failed: %{public}s', errorText(e));
        }
      }
    });
    try {
      lib.setLanAdapter(adapter);
      lib.setLanEnabled(DeviceSettings.lanEnabled());
      SyncCenter.lan = adapter;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'sync: setLanAdapter failed: %{public}s', errorText(e));
    }
    SyncCenter.refreshStatus();
  }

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
        // Encrypted notes (SYN-23) report a lock, an unlock or a change of their setting here.
        if (change.path === ENCRYPTION_SETTING) {
          EncryptionCenter.onChange();
        } else {
          SyncCenter.pullSettings();
        }
        break;
      case 'handoff':
        bump(HANDOFF_VERSION_KEY);
        break;
      case 'presence':
        // M8: other people moved, typed or wrote; the screens read peers().
        SyncCenter.schedulePresence();
        break;
      case 'members':
        // M8: members or join requests changed; the share sheet reads them again.
        bump(MEMBERS_VERSION_KEY);
        break;
      default:
        break;
    }
  }

  private static schedulePresence(): void {
    if (SyncCenter.presenceTimer >= 0) {
      return;
    }
    SyncCenter.presenceTimer = setTimeout(() => {
      SyncCenter.presenceTimer = -1;
      bump(PRESENCE_VERSION_KEY);
    }, PRESENCE_DEBOUNCE_MS);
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
    `transports: ${v.transports.length > 0 ? v.transports.join(', ') : '-'}`,
    `lan peers: ${v.lanPeers}`,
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
