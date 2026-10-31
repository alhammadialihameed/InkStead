// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, Peer } from 'libinkstead_ohos.so';
import { errorText, libraryHasCollab } from '../core/CoreBridge';
import { SyncCenter } from '../core/SyncCenter';
import { LIBRARY_SWITCH_KEY, normPeer, PRESENCE_VERSION_KEY, SHARE_SHEET_KEY } from './CollabModel';

function bump(key: string): void {
  AppStorage.setOrCreate<number>(key, (AppStorage.get<number>(key) ?? 0) + 1);
}

/**
 * The app side of real-time collaboration (M8): what this device shows and where its pen is goes
 * to the core (which rates, seals and sends it), and the screens read who else is here. Every
 * core call is caught, so presence never takes an editor down. Presence calls return at once and
 * may be made for every pen sample.
 */
export class CollabCenter {
  private static peerCache: Peer[] = [];
  private static peerVersion: number = -1;
  private static strokeOn: boolean = false;
  private static pendingLink: string = '';

  /** The open library, when it can be shared (a native core from M8 on, or the stub). */
  static library(): InkLibrary | undefined {
    const lib = SyncCenter.library();
    return lib !== undefined && libraryHasCollab(lib) ? lib : undefined;
  }

  static available(): boolean {
    return CollabCenter.library() !== undefined;
  }

  /** Sharing needs sync with a server; presence only goes out then. */
  static canShare(): boolean {
    return CollabCenter.available() && SyncCenter.isOn();
  }

  /** The name others see, '' when none was set yet. */
  static displayName(): string {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return '';
    }
    try {
      return lib.displayName();
    } catch (e) {
      return '';
    }
  }

  // Who else is here

  /** The other people in this library now (read again after each presence change). */
  static peers(): Peer[] {
    const version = AppStorage.get<number>(PRESENCE_VERSION_KEY) ?? 0;
    if (version === CollabCenter.peerVersion) {
      return CollabCenter.peerCache;
    }
    CollabCenter.peerVersion = version;
    const lib = CollabCenter.library();
    let peers: Peer[] = [];
    if (lib !== undefined) {
      try {
        peers = lib.peers().map((p: Peer) => normPeer(p));
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'collab: peers failed: %{public}s', errorText(e));
      }
    }
    CollabCenter.peerCache = peers;
    return peers;
  }

  // What this device shows

  /** A note or notebook page opened (item and page), or closed (both null). */
  static view(item: string | null, page: string | null): void {
    CollabCenter.call('presenceView', (lib: InkLibrary) => lib.presenceView(item, page));
  }

  /** The Markdown cursor and selection, UTF-16 offsets in the note's text; null when none. */
  static cursor(anchor: number, head: number): void {
    CollabCenter.call('presenceCursor', (lib: InkLibrary) => lib.presenceCursor({ anchor: anchor, head: head }));
  }

  static clearCursor(): void {
    CollabCenter.call('presenceCursor', (lib: InkLibrary) => lib.presenceCursor(null));
  }

  /** Where the pen or finger is, in page points. */
  static pointer(x: number, y: number, tool: string): void {
    CollabCenter.call('presencePointer', (lib: InkLibrary) => lib.presencePointer({ x: x, y: y }, tool));
  }

  static clearPointer(): void {
    CollabCenter.call('presencePointer', (lib: InkLibrary) => lib.presencePointer(null, null));
  }

  /** A stroke in progress: begin, then every sample as x, y, pressure, then end. */
  static strokeBegin(argb: number, width: number): void {
    CollabCenter.strokeOn = true;
    CollabCenter.call('presenceStrokeBegin', (lib: InkLibrary) => lib.presenceStrokeBegin(argb, width));
  }

  static strokePoints(points: number[]): void {
    if (!CollabCenter.strokeOn || points.length === 0) {
      return;
    }
    CollabCenter.call('presenceStrokePoints', (lib: InkLibrary) => lib.presenceStrokePoints(points));
  }

  static strokeEnd(): void {
    if (!CollabCenter.strokeOn) {
      return;
    }
    CollabCenter.strokeOn = false;
    CollabCenter.call('presenceStrokeEnd', (lib: InkLibrary) => lib.presenceStrokeEnd());
  }

  // Requests between screens

  /** Opens the share sheet of the open library (Index shows it). */
  static openShareSheet(): void {
    bump(SHARE_SHEET_KEY);
  }

  /**
   * Another library is the app's library now (switched, joined or made by sharing an item): sync
   * restarts with it and the app goes back to its root.
   */
  static librarySwitched(context: common.Context): void {
    CollabCenter.strokeOn = false;
    CollabCenter.peerVersion = -1;
    CollabCenter.peerCache = [];
    SyncCenter.restart(context);
    bump(PRESENCE_VERSION_KEY);
    bump(LIBRARY_SWITCH_KEY);
  }

  /** An inkstead://join link the app was opened with, for the join page. */
  static setPendingLink(link: string): void {
    CollabCenter.pendingLink = link;
  }

  static takePendingLink(): string {
    const link = CollabCenter.pendingLink;
    CollabCenter.pendingLink = '';
    return link;
  }

  private static call(what: string, fn: (lib: InkLibrary) => void): void {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return;
    }
    try {
      fn(lib);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'collab: %{public}s failed: %{public}s', what, errorText(e));
    }
  }
}
