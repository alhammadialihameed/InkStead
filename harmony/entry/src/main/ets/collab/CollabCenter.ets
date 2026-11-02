// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AuthorSpan, FollowTarget, InkLibrary, Mount, PageRect, Peer, StrokeAuthor } from 'libinkstead_ohos.so';
import { errorText, libraryHasCollab } from '../core/CoreBridge';
import { SyncCenter } from '../core/SyncCenter';
import { LIBRARY_SWITCH_KEY, normMount, normPeer, normSpan, normTarget, peopleChanged, PRESENCE_VERSION_KEY,
  SHARE_SHEET_KEY, sharesOverLan } from './CollabModel';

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
  private static strokeColors: Map<string, number> = new Map<string, number>();
  private static strokeColorsKey: string = '';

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

  /** No server: people join over this network, by hand (docs/collaboration.md 3.3). */
  static overLan(): boolean {
    return CollabCenter.canShare() && sharesOverLan(true, SyncCenter.status().server);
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

  /**
   * Reads the people again outside a presence change: someone not heard from for 30 s has left
   * and nothing announces that. When someone came or went, the screens read peers() again.
   */
  static checkPeers(): void {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return;
    }
    try {
      const now = lib.peers().map((p: Peer) => normPeer(p));
      if (peopleChanged(CollabCenter.peerCache, now)) {
        bump(PRESENCE_VERSION_KEY);
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'collab: peers failed: %{public}s', errorText(e));
    }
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

  // Follow and "Show authors" (SYN-26)

  /** The part of the notebook page on screen, in page points. */
  static viewport(rect: PageRect | null): void {
    CollabCenter.call('presenceViewport', (lib: InkLibrary) => lib.presenceViewport(rect));
  }

  /** The first visible place of the Markdown note on screen (UTF-16). */
  static scroll(top: number | null): void {
    CollabCenter.call('presenceScroll', (lib: InkLibrary) => lib.presenceScroll(top));
  }

  static follow(personId: string): string {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return '';
    }
    try {
      lib.follow(personId);
      bump(PRESENCE_VERSION_KEY);
      return '';
    } catch (e) {
      return errorText(e);
    }
  }

  static unfollow(): void {
    if (CollabCenter.followTarget() === null) {
      return;
    }
    CollabCenter.call('unfollow', (lib: InkLibrary) => lib.unfollow());
    bump(PRESENCE_VERSION_KEY);
  }

  /** What the person followed shows; null when following nobody (or they left). */
  static followTarget(): FollowTarget | null {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return null;
    }
    try {
      return normTarget(lib.followTarget());
    } catch (e) {
      return null;
    }
  }

  static followers(): Peer[] {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return [];
    }
    try {
      return lib.followers().map((p: Peer) => normPeer(p));
    } catch (e) {
      return [];
    }
  }

  static isShared(): boolean {
    const lib = CollabCenter.library();
    try {
      return lib !== undefined && lib.isShared();
    } catch (e) {
      return false;
    }
  }

  static showAuthors(): boolean {
    const lib = CollabCenter.library();
    try {
      return lib !== undefined && lib.isShared() && lib.showAuthors();
    } catch (e) {
      return false;
    }
  }

  static setShowAuthors(show: boolean): void {
    CollabCenter.call('setShowAuthors', (lib: InkLibrary) => lib.setShowAuthors(show));
    CollabCenter.strokeColorsKey = '';
    bump(PRESENCE_VERSION_KEY);
  }

  static textAuthors(path: string): AuthorSpan[] {
    const lib = CollabCenter.library();
    if (lib === undefined || !CollabCenter.showAuthors()) {
      return [];
    }
    try {
      return lib.textAuthors(path).map((a: AuthorSpan) => normSpan(a));
    } catch (e) {
      return [];
    }
  }

  /** Stroke id to its author's color, read again when `version` changes (a sync or a toggle). */
  static strokeAuthorColors(pageId: string, version: number): Map<string, number> {
    const key = `${pageId}|${version}`;
    if (key === CollabCenter.strokeColorsKey) {
      return CollabCenter.strokeColors;
    }
    CollabCenter.strokeColorsKey = key;
    const colors = new Map<string, number>();
    const lib = CollabCenter.library();
    if (lib !== undefined && pageId.length > 0 && CollabCenter.showAuthors()) {
      try {
        lib.strokeAuthors(pageId).forEach((a: StrokeAuthor) => colors.set(`${a.strokeId}`, Number(a.color)));
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'collab: strokeAuthors failed: %{public}s', errorText(e));
      }
    }
    CollabCenter.strokeColors = colors;
    return colors;
  }

  // Mounts (docs/collaboration.md 2.1)

  static mountsIn(folder: string): Mount[] {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return [];
    }
    try {
      return lib.mountsIn(folder).map((m: Mount) => normMount(m));
    } catch (e) {
      return [];
    }
  }

  /** '' when done, else the error. */
  static addLibraryMount(folder: string, libraryId: string, name: string): string {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return 'unavailable';
    }
    try {
      lib.addLibraryMount(folder, libraryId, name);
      return '';
    } catch (e) {
      return errorText(e);
    }
  }

  static removeMount(id: string): void {
    CollabCenter.call('removeMount', (lib: InkLibrary) => lib.removeMount(id));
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
