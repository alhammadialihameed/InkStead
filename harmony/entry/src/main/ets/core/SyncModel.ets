// SPDX-License-Identifier: GPL-3.0-or-later

import {
  ChangeKind, DeviceInfo, Handoff, InkLibrary, LibraryChange, PairingRequest, SyncStatus, TextEdit
} from 'libinkstead_ohos.so';
import { transportsFrom } from './LanModel';

// Plain logic around the sync API, kept apart from the UI so it can be unit tested: normalizing
// the records the core sends, the status the sidebar shows, and moving a caret through edits.

/** 'inkstead.syncVersion': bumped when the sync status may have changed. */
export const SYNC_VERSION_KEY: string = 'inkstead.syncVersion';
/** 'inkstead.settingsVersion': bumped when synced settings or pen presets changed elsewhere. */
export const SETTINGS_VERSION_KEY: string = 'inkstead.settingsVersion';
/** 'inkstead.handoffVersion': bumped when another device reported a newer position. */
export const HANDOFF_VERSION_KEY: string = 'inkstead.handoffVersion';

/** The platform name this app reports to the core. */
export const PLATFORM: string = 'harmonyos';

/** How old a handoff may be and still offer "Continue" (SYN-11). */
export const HANDOFF_WINDOW_MS: number = 24 * 60 * 60 * 1000;

/** 'InlineCode', 'inline_code' and 'inlinecode' all become 'inlinecode'. */
function norm(value: string): string {
  return value.replace(/[_\-\s]/g, '').toLowerCase();
}

function text(value: string | null | undefined): string {
  return value === undefined || value === null ? '' : value;
}

/** The sync status as the screens use it: no nulls, numbers as numbers, the state lowercase. */
export class SyncView {
  /** 'off', 'connecting', 'online', 'offline' or 'error'; 'unavailable' when the core has no sync. */
  state: string = 'off';
  server: string = '';
  pending: number = 0;
  lastSyncedMs: number = 0;
  deviceCount: number = 0;
  message: string = '';
  /** Active now, normalized: 'server', 'lan', 'onedrive', 'dropbox', 'googledrive' (see LanModel). */
  transports: string[] = [];
  lanPeers: number = 0;
  /** The device whose change arrived last (flow 7, Status A2), as in DeviceInfo.id; '' until one arrived. */
  lastChangeDevice: string = '';
  /** When that change arrived, Unix ms; 0 when never. */
  lastChangeMs: number = 0;
  /** ADR 0002: set up to sync, but this device's keys are gone from the keystore; Sync offers the recovery code. */
  secretsMissing: boolean = false;
  /** ADR 0002: set up to sync, but the keys cannot be read until the device is unlocked; sync starts on return. */
  secretsUnavailable: boolean = false;

  static unavailable(): SyncView {
    const v = new SyncView();
    v.state = 'unavailable';
    return v;
  }

  static from(s: SyncStatus): SyncView {
    const v = new SyncView();
    const state = norm(`${s.state}`);
    v.state = state === 'connecting' || state === 'online' || state === 'offline' || state === 'error' ? state : 'off';
    v.server = text(s.server);
    v.pending = Number(s.pending);
    v.lastSyncedMs = Number(s.lastSyncedMs);
    v.deviceCount = Number(s.deviceCount);
    v.message = text(s.message);
    v.transports = transportsFrom(s.transports);
    const peers = s.lanPeers;
    v.lanPeers = peers === undefined || peers === null ? 0 : Number(peers);
    v.lastChangeDevice = text(s.lastChangeDevice);
    const changeMs = s.lastChangeMs;
    v.lastChangeMs = changeMs === undefined || changeMs === null ? 0 : Number(changeMs);
    return v;
  }

  /** Whether this transport is in use right now. */
  uses(transport: string): boolean {
    return this.transports.indexOf(transport) >= 0;
  }

  /** Sync is set up on this device (whatever the connection is doing). */
  isOn(): boolean {
    return this.state !== 'off' && this.state !== 'unavailable';
  }

  /**
   * The recovery code (SYN-08) brings a library back from its server. With no server, over the same Wi-Fi or only
   * a cloud, there is nothing to bring it back from, so it is not offered. Before the first unlock the keys cannot
   * be read, and the code with them.
   */
  offersRecoveryCode(): boolean {
    const server = this.server.trim().toLowerCase();
    return this.isOn() && server.length > 0 && server !== 'lan' && !this.secretsUnavailable;
  }

  /** Adding a device needs this device's running sync; with the keys missing or not readable yet there is none. */
  canAddDevice(): boolean {
    return this.isOn() && !this.secretsMissing && !this.secretsUnavailable;
  }

  /**
   * With this device's keys gone (secretsMissing, sync not running) the core still names the server from the
   * library's sync settings: only then can the recovery code bring it back. Without one, sync is turned off here and
   * set up again from another device.
   */
  restoresWithRecoveryCode(): boolean {
    const server = this.server.trim().toLowerCase();
    return server.length > 0 && server !== 'lan';
  }
}

/** The keystore's two states (ADR 0002), which the status does not carry, from the core; neither from an older one. */
export function withKeys(v: SyncView, lib: InkLibrary): SyncView {
  v.secretsMissing = typeof lib.syncSecretsMissing === 'function' && lib.syncSecretsMissing();
  v.secretsUnavailable = typeof lib.syncSecretsUnavailable === 'function' && lib.syncSecretsUnavailable();
  return v;
}

/**
 * "Last change from Galaxy Tab, 2 min ago" (flow 7, Status A2): the other device whose change
 * arrived last, found in the device list by its id. Undefined with sync off, until a change
 * arrived, for this device, for a device the list does not know (a removed one) and for one
 * without a name; the card then keeps "Last sync".
 */
export function lastChangeFrom(v: SyncView, devices: DeviceInfo[]): DeviceInfo | undefined {
  if (!v.isOn() || v.lastChangeMs <= 0 || v.lastChangeDevice.length === 0) {
    return undefined;
  }
  return devices.find((d: DeviceInfo) => d.id === v.lastChangeDevice && !d.thisDevice && d.name.trim().length > 0);
}

/**
 * The five looks of the status icon (SYN-12), plus 'local' when sync is off:
 * 'upToDate', 'syncing', 'offline', 'attention', 'local'.
 */
export function statusKind(v: SyncView): string {
  switch (v.state) {
    case 'online':
      return v.pending > 0 ? 'syncing' : 'upToDate';
    case 'connecting':
      return 'syncing';
    case 'offline':
      return 'offline';
    case 'error':
      return 'attention';
    default:
      return 'local';
  }
}

/** A change from the observer with the kind normalized and the path as a string ('' for none). */
export class ChangeView {
  kind: ChangeKind;
  path: string;

  constructor(kind: ChangeKind, path: string) {
    this.kind = kind;
    this.path = path;
  }
}

/**
 * The observer's arguments as one change, or undefined. napi-rs threadsafe functions call
 * either (change) or, when error-first, (null, change); see LibraryObserver.
 */
export function changeFrom(first: LibraryChange | null | undefined, second?: LibraryChange): ChangeView | undefined {
  let c: LibraryChange | undefined = undefined;
  if (second !== undefined && second !== null) {
    c = second;
  } else if (first !== undefined && first !== null && first.kind !== undefined) {
    c = first;
  }
  if (c === undefined) {
    return undefined;
  }
  const k = norm(`${c.kind}`);
  if (k !== 'tree' && k !== 'document' && k !== 'status' && k !== 'settings' && k !== 'handoff' &&
    k !== 'presence' && k !== 'members') {
    return undefined;
  }
  return new ChangeView(k as ChangeKind, text(c.path));
}

/** Whether a document change at `changed` concerns the item at `path` (a note, or a notebook folder). */
export function concerns(changed: string, path: string): boolean {
  if (changed.length === 0 || path.length === 0) {
    return changed.length === 0;
  }
  return changed === path || changed.startsWith(`${path}/`);
}

export function normDevice(d: DeviceInfo): DeviceInfo {
  return {
    id: d.id,
    name: d.name,
    platform: norm(d.platform),
    lastSeenMs: Number(d.lastSeenMs),
    thisDevice: d.thisDevice === true
  };
}

/** A pairing request with the platform normalized, or undefined when no device is waiting. */
export function normPairingRequest(r: PairingRequest | null | undefined): PairingRequest | undefined {
  if (r === undefined || r === null || r.confirmCode === undefined || r.confirmCode.length === 0) {
    return undefined;
  }
  // Without its id (an older core) it can't be answered, so it isn't shown.
  if (r.id === undefined || r.id.length === 0) {
    return undefined;
  }
  return {
    id: r.id,
    deviceName: text(r.deviceName),
    platform: norm(text(r.platform)),
    confirmCode: r.confirmCode
  };
}

/** "482913" as "482 913"; anything else as it is. */
export function spacedCode(code: string): string {
  return code.length === 6 && /^[0-9]+$/.test(code) ? `${code.substring(0, 3)} ${code.substring(3)}` : code;
}

/**
 * The device's name as people know it (SYN-06: the system name, editable): the market name
 * ("HUAWEI MatePad Pro 13.2"), else brand and model ("HUAWEI PCE-W40"), else 'HarmonyOS'.
 */
export function friendlyDeviceName(marketName: string | undefined, brand: string | undefined,
  productModel: string | undefined): string {
  const market = text(marketName).trim();
  if (market.length > 0) {
    return market;
  }
  const b = text(brand).trim();
  const model = text(productModel).trim();
  if (model.length === 0) {
    return b.length > 0 ? b : 'HarmonyOS';
  }
  if (b.length === 0 || model.toLowerCase().startsWith(b.toLowerCase())) {
    return model;
  }
  return `${b} ${model}`;
}

/** The platform as people know it. */
export function platformLabel(platform: string): string {
  switch (norm(platform)) {
    case 'ipados':
      return 'iPadOS';
    case 'ios':
      return 'iOS';
    case 'android':
      return 'Android';
    case 'harmonyos':
      return 'HarmonyOS';
    default:
      return platform;
  }
}

export function normHandoff(h: Handoff | null | undefined): Handoff | undefined {
  if (h === undefined || h === null || h.path === undefined || h.path.length === 0) {
    return undefined;
  }
  const page = h.pageId;
  return {
    path: h.path,
    pageId: page === undefined || page === null || page.length === 0 ? undefined : page,
    deviceName: h.deviceName,
    atMs: Number(h.atMs)
  };
}

/** Whether to show the "Continue where you left off" bar for this handoff. */
export function offersHandoff(h: Handoff | undefined, nowMs: number, dismissedAtMs: number): boolean {
  return h !== undefined && nowMs - h.atMs <= HANDOFF_WINDOW_MS && h.atMs > dismissedAtMs;
}

/**
 * Where a caret ends up after edits from another device, applied in order. An edit before the
 * caret moves it by the length difference; an edit that covers the caret puts it after the
 * inserted text; an edit after it leaves it alone.
 */
export function shiftCaret(caret: number, edits: TextEdit[]): number {
  let c = caret;
  for (const e of edits) {
    const start = Number(e.start);
    const len = Number(e.len);
    if (start + len <= c) {
      c += e.text.length - len;
    } else if (start < c) {
      c = start + e.text.length;
    }
  }
  return Math.max(0, c);
}

/** Applies edits to a string in order, clamped to its length. */
export function applyEdits(value: string, edits: TextEdit[]): string {
  let t = value;
  for (const e of edits) {
    const start = Math.max(0, Math.min(t.length, Number(e.start)));
    const end = Math.max(start, Math.min(t.length, start + Number(e.len)));
    t = t.substring(0, start) + e.text + t.substring(end);
  }
  return t;
}

/** A server address as typed, with https:// added when no scheme is given. */
export function serverAddress(typed: string): string {
  const t = typed.trim();
  if (t.length === 0) {
    return '';
  }
  return /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(t) ? t : `https://${t}`;
}

/** Whether a scanned or pasted text is a pairing QR payload rather than a typed code. */
export function isPairingPayload(value: string): boolean {
  return value.trim().toLowerCase().startsWith('inkstead://pair');
}

/** The words of pasted or typed text, without numbering and punctuation ("1. Bacon, 2. cider" is [bacon, cider]). */
export function splitWords(text: string): string[] {
  return text.split(/[^\p{L}-]+/u)
    .map((w: string) => w.replace(/^-+|-+$/g, '').toLowerCase())
    .filter((w: string) => w.length > 0);
}

/** The six words as the core takes them, one space apart. */
export function joinedWords(words: string[]): string {
  return words.map((w: string) => w.trim().toLowerCase()).join(' ');
}

/**
 * The words after `typed` went into field `index`: several words at once (pasted, or a word and
 * a space) fill this field and the next ones; one word replaces the field.
 */
export function typeWord(words: string[], index: number, typed: string): string[] {
  const parts = splitWords(typed);
  const out = words.slice();
  if (parts.length > 1) {
    parts.slice(0, words.length - index).forEach((w: string, i: number) => {
      out[index + i] = w;
    });
  } else {
    out[index] = typed.trim();
  }
  return out;
}

/** Whether a word could be a pairing word: what the stub accepts (3 to 5 letters). */
export function looksLikePairingWord(word: string): boolean {
  const w = word.trim();
  const letters = w.replace(/[^\p{L}]/gu, '').length;
  return letters >= 3 && letters <= 5 && /^[\p{L}-]+$/u.test(w);
}

/** Groups of a code for display, one per line pair, e.g. a recovery code in rows of three groups. */
export function codeRows(code: string, perRow: number): string[] {
  const groups = code.split('-').filter((g: string) => g.length > 0);
  const rows: string[] = [];
  for (let i = 0; i < groups.length; i += perRow) {
    rows.push(groups.slice(i, i + perRow).join('-'));
  }
  return rows;
}

/** Synced setting values are JSON strings; this reads one string value, or '' when it is not one. */
export function jsonString(value: string | null | undefined): string {
  if (value === undefined || value === null || value.length === 0) {
    return '';
  }
  try {
    const parsed: Object | null = JSON.parse(value) as Object | null;
    return typeof parsed === 'string' ? parsed as string : '';
  } catch (e) {
    return '';
  }
}
