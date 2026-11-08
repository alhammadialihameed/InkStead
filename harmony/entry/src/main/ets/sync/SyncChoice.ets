// SPDX-License-Identifier: GPL-3.0-or-later

import { SyncView } from '../core/SyncModel';

/*
 * The logic behind the flow 7 screens that is not drawing, the same as SyncChoice.kt on Android:
 * which way can be picked in this build, what the button under "Choose how to sync" says, the rows
 * of the status popover, the pairing countdown ring, and when sync counts as stopped.
 */

/** A way picked on "Choose how to sync": 'hosted', 'cloud', 'server' or 'lan'; provider for the cloud. */
export class SyncPick {
  method: string;
  provider: string;

  constructor(method: string, provider: string = '') {
    this.method = method;
    this.provider = provider;
  }
}

/** What this build can offer: the hosted service, LAN, and the clouds with a client id. */
export class SyncOffer {
  hosted: boolean;
  lan: boolean;
  providers: string[];

  constructor(hosted: boolean, lan: boolean, providers: string[]) {
    this.hosted = hosted;
    this.lan = lan;
    this.providers = providers;
  }
}

/** Why a way is dimmed ('notYet', 'notConfigured'), or '' when it can be picked. */
export function dimmedReason(method: string, offer: SyncOffer): string {
  if (method === 'hosted') {
    return offer.hosted ? '' : 'notYet';
  }
  if (method === 'cloud') {
    return offer.providers.length > 0 ? '' : 'notConfigured';
  }
  if (method === 'lan') {
    return offer.lan ? '' : 'notConfigured';
  }
  return '';
}

/** The prototype starts on Your own cloud with its first provider; without one, Your own server. */
export function firstPick(offer: SyncOffer): SyncPick {
  return offer.providers.length > 0 ? new SyncPick('cloud', offer.providers[0]) : new SyncPick('server');
}

/** The one button: 'trial', 'cloud' (Continue with …), 'server' (Connect a server), 'lan'. */
export function continueAction(pick: SyncPick): string {
  return pick.method === 'hosted' ? 'trial' : pick.method;
}

/** "Add a device" works for five minutes (SYN-06). */
export const OFFER_MS: number = 5 * 60 * 1000;

/** How much of the countdown ring is left: 1 for a new code, 0 when it ran out. */
export function ringFraction(remainingMs: number, totalMs: number = OFFER_MS): number {
  if (totalMs <= 0) {
    return 0;
  }
  return Math.min(1, Math.max(0, remainingMs / totalMs));
}

/** "Tell me when sync stops": after a day offline with unsent changes. */
export const STALLED_AFTER_MS: number = 24 * 3600 * 1000;

export function stalled(v: SyncView, nowMs: number): boolean {
  return v.isOn() && v.pending > 0 && v.state !== 'online' && v.lastSyncedMs > 0 &&
    nowMs - v.lastSyncedMs >= STALLED_AFTER_MS;
}

/** The way in use: 'server', 'cloud' or 'lan'; '' with sync off. */
export function wayOf(v: SyncView): string {
  if (!v.isOn()) {
    return '';
  }
  if (v.server.length > 0 && v.server !== 'lan') {
    return 'server';
  }
  if (v.uses('googledrive') || v.uses('onedrive') || v.uses('dropbox') || v.uses('webdav')) {
    return 'cloud';
  }
  return 'lan';
}

/** The popover's rows in the design's order; Storage only once the app knows it. */
export function popoverRows(v: SyncView, storageKnown: boolean = false): string[] {
  if (!v.isOn()) {
    return [];
  }
  const rows = ['sync', 'connection', 'waiting'];
  if (storageKnown) {
    rows.push('storage');
  }
  return rows;
}

/** The fields of a device the lists need. */
export interface DeviceLike {
  thisDevice: boolean;
  lastSeenMs: number;
  platform: string;
}

/** This device first, then the others, most recently seen first. */
export function orderedDevices<T extends DeviceLike>(devices: T[]): T[] {
  return devices.slice().sort((a: T, b: T) => {
    if (a.thisDevice !== b.thisDevice) {
      return a.thisDevice ? -1 : 1;
    }
    return Number(b.lastSeenMs) - Number(a.lastSeenMs);
  });
}

/** One tile per platform for the devices diagram, this device's first. */
export function platformsOf<T extends DeviceLike>(devices: T[]): string[] {
  const out: string[] = [];
  orderedDevices(devices).forEach((d: T) => {
    const p = d.platform.toLowerCase();
    if (out.indexOf(p) < 0) {
      out.push(p);
    }
  });
  return out;
}
